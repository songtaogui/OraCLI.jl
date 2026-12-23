_shell_quote(value::AbstractString) = "'" * replace(value, "'" => "'\"'\"'") * "'"
_ps_quote(value::AbstractString) = "'" * replace(value, "'" => "''") * "'"
function _c_quote(value::AbstractString)
    return "\"" *
           join(("\\" * string(byte; base=8, pad=3) for byte in codeunits(value))) *
           "\""
end

function _launch_default(option::JuliaLaunchOption)
    option.has_default && option.default !== nothing || return nothing
    if option.mode == :FLAG
        option.default isa Bool ||
            throw(ArgumentError("FLAG launch defaults must be Bool or nothing"))
        return option.default ? option.julia_arg : nothing
    end
    return string(option.default)
end

function _launcher_options(def::CliDef)
    options = Tuple{String,Int,Int}[]
    for (index, option) in enumerate(def.julia_args)
        for flag in option.flags
            push!(options, (flag, option.mode == :OPT ? 1 : 0, index - 1))
        end
    end
    for option in def.args, flag in option.flags
        push!(options, (flag, option.kind in (AK_OPTION, AK_OPTION_MULTI) ? 1 : 0, -1))
    end
    for command in def.subcommands
        push!(options, (command.name, 0, -2))
    end
    return options
end

function _help_rules(def::CliDef)
    rules = Tuple{Int,String,Int,Int}[]
    for (flag, arity, owner) in _launcher_options(def)
        target = if owner == -2
            something(findfirst(command -> command.name == flag, def.subcommands))
        else
            0
        end
        push!(rules, (0, flag, arity, target))
    end
    for (state, command) in enumerate(def.subcommands)
        seen = Set{String}()
        for option in vcat(def.args, command.args), flag in option.flags
            flag in seen && continue
            push!(seen, flag)
            push!(
                rules,
                (state, flag, option.kind in (AK_OPTION, AK_OPTION_MULTI) ? 1 : 0, state),
            )
        end
    end
    return rules
end

function _launcher_c(
    def::CliDef,
    project::String,
    real_entry::String,
    help_file::String="",
    color_file::String="",
    julia::String="julia";
    help_pages=Tuple{String,String}[],
)
    rows = [
        _c_quote(flag) * ", $arity, $index" for
        (flag, arity, index) in _launcher_options(def)
    ]
    options = join(("{" * row * "}," for row in rows), "\n") * "\n{NULL, 0, -1}"
    launch =
        join(
            (
                "{" *
                _c_quote(option.julia_arg) *
                ", " *
                (
                    if _launch_default(option) === nothing
                        "NULL"
                    else
                        _c_quote(_launch_default(option))
                    end
                ) *
                ", " *
                (option.mode == :OPT ? "1" : "0") *
                "}," for option in def.julia_args
            ),
            "\n",
        ) * "\n{NULL, NULL, 0}"
    replacements = Dict(
        "OPTIONS" => options,
        "LAUNCH" => launch,
        "COUNT" => string(length(def.julia_args)),
        "PROJECT" => _c_quote("--project=" * project),
        "ENTRY" => _c_quote(real_entry),
        "JULIA" => _c_quote(julia),
        "HELP" => _c_quote(help_file),
        "COLOR" => _c_quote(color_file),
        "AUTOHELP" => def.auto_help ? "1" : "0",
        "STRICTROOT" => isempty(def.subcommands) ? "0" : "1",
        "HELPRULES" =>
            join(
                (
                    "{$state, " * _c_quote(flag) * ", $arity, $target}," for
                    (state, flag, arity, target) in _help_rules(def)
                ),
                "\n",
            ) * "\n{0, NULL, 0, 0}",
        "HELPPAGES" => join(
            (
                "{" * _c_quote(plain) * ", " * _c_quote(color) * "}," for
                (plain, color) in vcat([(help_file, color_file)], help_pages)
            ),
            "\n",
        ),
    )
    text = read(joinpath(@__DIR__, "launcher.c"), String)
    return replace(text, r"@@([A-Z]+)@@" => token -> replacements[token[3:(end - 2)]])
end

function _ignore_launch_options(argv::Vector{String}, def::CliDef)
    candidate = false
    for token in argv, option in def.julia_args, flag in option.flags
        if token == flag ||
            (option.mode == :OPT && startswith(flag, "--") && startswith(token, flag * "="))
            candidate = true
            break
        end
    end
    candidate || return copy(argv)
    output = String[]
    ignored = String[]
    options = _launcher_options(def)
    index = 1
    while index <= length(argv)
        token = argv[index]
        if token == "--"
            append!(output, @view argv[index:end])
            break
        end
        matched = findfirst(options) do (flag, arity, _)
            return token == flag ||
                   (arity == 1 && startswith(flag, "--") && startswith(token, flag * "="))
        end
        if matched === nothing
            push!(output, token)
            index += 1
            continue
        end
        flag, arity, owner = options[matched]
        if owner == -2
            append!(output, @view argv[index:end])
            break
        end
        owner < 0 ? push!(output, token) : push!(ignored, flag)
        if arity == 1 && token == flag
            index += 1
            index <= length(argv) || throw(ArgParseError("Missing value for $flag"))
            owner < 0 && push!(output, argv[index])
        end
        index += 1
    end
    if !isempty(ignored)
        @warn "Julia launch options ignored in an already running Julia process; use the generated launcher" options = unique(
            ignored
        )
    end
    return output
end

function _launcher_shell(
    def::CliDef,
    project::String,
    real_entry::String,
    help_file::String="",
    color_file::String="",
    julia::String="julia";
    help_pages=Tuple{String,String}[],
)
    lines = ["#!/usr/bin/env bash", "set -euo pipefail", "rest=()", "julia_args=()"]
    if !isempty(help_file)
        push!(lines, "help_requested=0", "skip_value=0", "help_state=0")
        def.auto_help && push!(lines, "if [ \$# -eq 0 ]; then help_requested=1; fi")
        push!(
            lines,
            "for token in \"\$@\"; do",
            "  if [ \$skip_value -eq 1 ]; then skip_value=0; continue; fi",
            "  case \"\$token\" in",
            "    --) break ;;",
            "    -V|--version) help_requested=0; break ;;",
            "    -h|--help) help_requested=1; continue ;;",
            "  esac",
            "  case \"\$help_state:\$token\" in",
        )
        for (state, flag, arity, target) in _help_rules(def)
            pattern = _shell_quote("$state:$flag")
            if target != state
                push!(
                    lines,
                    "    $pattern) if [ \$help_requested -eq 1 ]; then help_requested=0; break; fi; help_state=$target ;;",
                )
            else
                push!(lines, "    $pattern) skip_value=$arity ;;")
                arity == 1 && startswith(flag, "--") && push!(lines, "    $pattern=*) ;; ")
            end
        end
        !isempty(def.subcommands) && push!(lines, "    0:*) help_requested=0; break ;;")
        push!(
            lines,
            "  esac",
            "done",
            "if [ \$help_requested -eq 1 ]; then",
            "  case \$help_state in",
        )
        for (page, (plain, color)) in enumerate(vcat([(help_file, color_file)], help_pages))
            push!(
                lines,
                "    $(page - 1)) help_file=" *
                _shell_quote(plain) *
                "; color_file=" *
                _shell_quote(color) *
                " ;;",
            )
        end
        push!(
            lines,
            "  esac",
            "  if [ -n \"\$color_file\" ] && [ -t 1 ] && [ -z \"\${NO_COLOR:-}\" ] && [ \"\${TERM:-}\" != dumb ]; then help_file=\$color_file; fi",
        )
        push!(lines, "  cat -- \"\$help_file\"", "  exit 0", "fi")
    end
    for (index, option) in enumerate(def.julia_args)
        default = _launch_default(option)
        push!(
            lines,
            "active_$index=" * (default === nothing ? "0" : "1"),
            "value_$index=" * _shell_quote(something(default, "")),
        )
    end
    push!(
        lines,
        "while [ \$# -gt 0 ]; do",
        "  token=\$1; shift",
        "  case \"\$token\" in",
        "    --) rest+=(\"\$token\" \"\$@\"); break ;;",
    )
    for (flag, arity, zero_index) in _launcher_options(def)
        pattern = _shell_quote(flag)
        index = zero_index + 1
        if zero_index == -2
            push!(lines, "    $pattern) rest+=(\"\$token\" \"\$@\"); break ;;")
        elseif arity == 1
            push!(
                lines,
                "    $pattern)",
                "      if [ \$# -eq 0 ]; then printf '%s\\n' \"Missing value for \$token\" >&2; exit 2; fi",
            )
            if zero_index >= 0
                push!(lines, "      value_$index=\$1; active_$index=1; shift ;;")
            else
                push!(lines, "      rest+=(\"\$token\" \"\$1\"); shift ;;")
            end
            if startswith(flag, "--")
                action = if zero_index >= 0
                    "value_$index=\${token#*=}; active_$index=1"
                else
                    "rest+=(\"\$token\")"
                end
                push!(lines, "    $pattern=*) $action ;;")
            end
        elseif zero_index >= 0
            push!(lines, "    $pattern) active_$index=1 ;;")
        end
    end
    push!(lines, "    *) rest+=(\"\$token\") ;;", "  esac", "done")
    for (index, option) in enumerate(def.julia_args)
        value = option.mode == :OPT ? " \"\$value_$index\"" : ""
        push!(
            lines,
            "if [ \$active_$index -eq 1 ]; then julia_args+=(" *
            _shell_quote(option.julia_arg) *
            value *
            "); fi",
        )
    end
    push!(
        lines,
        "exec " *
        _shell_quote(julia) *
        " " *
        _shell_quote("--project=" * project) *
        " \${julia_args[@]+\"\${julia_args[@]}\"} " *
        _shell_quote(real_entry) *
        " \${rest[@]+\"\${rest[@]}\"}",
        "",
    )
    return join(lines, "\n")
end

function _launcher_powershell(
    def::CliDef,
    project::String,
    real_entry::String,
    help_file::String,
    color_file::String,
    julia::String;
    help_pages=Tuple{String,String}[],
)
    options = join(
        (
            "@{Flag=" * _ps_quote(flag) * "; Arity=$arity; Index=$index}" for
            (flag, arity, index) in _launcher_options(def)
        ),
        ",\n",
    )
    launch = join(
        (
            "@{Target=" *
            _ps_quote(option.julia_arg) *
            "; Value=" *
            (
                if _launch_default(option) === nothing
                    "\$null"
                else
                    _ps_quote(_launch_default(option))
                end
            ) *
            "; Opt=" *
            (option.mode == :OPT ? "\$true" : "\$false") *
            "}" for option in def.julia_args
        ),
        ",\n",
    )
    replacements = Dict(
        "OPTIONS" => options,
        "LAUNCH" => launch,
        "PROJECT" => _ps_quote("--project=" * project),
        "ENTRY" => _ps_quote(real_entry),
        "HELP" => _ps_quote(help_file),
        "COLOR" => _ps_quote(color_file),
        "JULIA" => _ps_quote(julia),
        "AUTOHELP" => def.auto_help ? "\$true" : "\$false",
        "STRICTROOT" => isempty(def.subcommands) ? "\$false" : "\$true",
        "HELPRULES" => join(
            (
                "@{State=$state; Flag=" *
                _ps_quote(flag) *
                "; Arity=$arity; Target=$target}" for
                (state, flag, arity, target) in _help_rules(def)
            ),
            ",\n",
        ),
        "HELPPAGES" => join(
            (
                "@{Plain=" * _ps_quote(plain) * "; Color=" * _ps_quote(color) * "}" for
                (plain, color) in vcat([(help_file, color_file)], help_pages)
            ),
            ",\n",
        ),
    )
    return replace(
        read(joinpath(@__DIR__, "launcher.ps1"), String),
        r"@@([A-Z]+)@@" => token -> replacements[token[3:(end - 2)]],
    )
end

function _compile_launcher(
    compiler::Union{Nothing,AbstractString,Cmd}, source::String, binary::String
)
    selected =
        compiler === nothing ? get(ENV, "CC", Sys.iswindows() ? "gcc" : "cc") : compiler
    command = selected isa Cmd ? selected : Cmd([String(selected)])
    isempty(command.exec) && throw(ArgumentError("compiler command must not be empty"))
    output_path = binary
    if Sys.iswindows()
        command = deepcopy(command)
        executable = command.exec[1]
        if !isabspath(executable) &&
            (occursin('/', executable) || occursin('\\', executable))
            command.exec[1] = abspath(command.dir, executable)
        end
        command = Cmd(command; dir=dirname(source))
        source = basename(source)
        binary = relpath(output_path, command.dir)
    end
    driver = lowercase(basename(command.exec[1]))
    if driver in ("cl", "cl.exe", "clang-cl", "clang-cl.exe")
        run(
            `$command /nologo /O2 $source /Fe:$binary /Fo:$(binary * ".obj") /link shell32.lib`,
        )
    else
        libraries = Sys.iswindows() ? ["-lshell32"] : String[]
        run(`$command -std=c99 -O2 -Wall -Wextra $source -o $binary $libraries`)
    end
    return isfile(output_path) ||
           throw(ErrorException("compiler did not produce the launcher: $output_path"))
end

"""
    generate_app(CommandType; name=string(CommandType), app_module=nothing,
                 output="bin", startup_launcher=true, static_help=true,
                 help=HelpTemplateOptions(wrap_width=80), precompile=nothing,
                 launcher_language=:native, compiler=nothing,
                 julia=joinpath(Sys.BINDIR, Base.julia_exename()), force=false)

Build an application entry and return all generated paths. `app_module` is an
importable package module or its name; it must provide `main(args)` returning an
exit code or `nothing`. The active project and Julia executable are captured as
absolute paths. This is a local installation, not a relocatable Julia bundle.

`:native` writes Bash on Unix, or a `.bat` shim with a PowerShell helper on Windows.
`:C` writes C source and compiles an executable. `compiler` accepts an executable
path or `Cmd` with driver arguments; otherwise `CC` or `cc` (`gcc` on Windows) is
used. GCC/Clang and MSVC-compatible driver conventions are supported. Compilation
errors propagate; there is no silent source-only fallback.
On Windows, the compiler runs in the staging directory with relative source/output
paths to support Unicode output directories with MinGW. Relative compiler paths are
resolved before changing the subprocess directory; use absolute paths for custom
driver arguments such as include or library directories.

Static help uses `help` for all assets, freezes automatic widths at 80 columns,
and renders both root and subcommand help pages. Standalone `-h`/`--help` after
a recognized subcommand selects its page without starting Julia, including
mixed arguments. Empty root input uses static help with auto-help enabled.
The scan stops at `--` and skips declared option values. Short clusters and
attached values do not trigger static help. Bare subcommands, version requests,
help preceding a subcommand, and ambiguous root routing fall back to Julia.
Subcommand assets use numeric filenames, preserving arbitrary command names
in help text without interpreting those names as filesystem paths.
The plain asset has ANSI sequences removed; the styled asset is used only on a
color-capable terminal without a nonempty `NO_COLOR`. No runtime reflow occurs.
Custom templates are authoritative and must implement their own width handling.

Declared launch options are consumed before Julia starts. Repetitions use the
last value and replace defaults; `--` and subcommand names stop launch scanning.
Business option values are preserved. Use separate short values (`-t 4`) or long
equals values (`--threads=4`); short clusters are not launch syntax.

`precompile` names a trusted Julia workload executed once during generation in
the active project, with startup files disabled. It is not a sysimage builder
and ordinary JIT compilation is not made persistent automatically. Output files
are staged; existing files are checked before workloads or compilers are run.
Use a driver calling `Pkg.precompile(; strict=true)` and define representative
workloads inside the application/backend packages for persistent method coverage.
Cache reuse depends on Julia's validity checks and the invocation's depot,
preferences, dependencies, and code-generation settings. Launch options are not
automatically applied to the workload process. Build steps emit standard `@info`
messages; these add no logging to the generated launcher's invocation path.
"""
function generate_app(
    ::Type{T};
    name::String=string(T),
    app_module=nothing,
    output::AbstractString="bin",
    startup_launcher::Bool=true,
    static_help::Bool=true,
    help::HelpTemplateOptions=HelpTemplateOptions(; wrap_width=80),
    precompile::Union{Nothing,String}=nothing,
    launcher_language::Symbol=:native,
    compiler::Union{Nothing,AbstractString,Cmd}=nothing,
    julia::AbstractString=joinpath(Sys.BINDIR, Base.julia_exename()),
    force::Bool=false,
) where {T}
    @info "Validating application build configuration" name
    _check_cli_type(T)
    occursin(r"^[A-Za-z0-9][A-Za-z0-9_.-]*$", name) ||
        throw(ArgumentError("name must be a safe executable basename"))
    launcher_language in (:native, :C) ||
        throw(ArgumentError("launcher_language must be :native or :C"))
    compiler !== nothing &&
        !(startup_launcher && launcher_language == :C) &&
        throw(ArgumentError("compiler requires a C startup launcher"))
    mod = app_module === nothing ? parentmodule(T) : app_module
    module_name = mod isa Module ? string(nameof(mod)) : String(mod)
    Base.isidentifier(module_name) && !(module_name in ("Main", "Base", "Core")) ||
        throw(ArgumentError("app_module must name an importable application package"))
    julia_path = isabspath(julia) ? String(julia) : Sys.which(String(julia))
    julia_path === nothing && throw(ArgumentError("Julia executable not found: $julia"))
    isfile(julia_path) || throw(ArgumentError("Julia executable not found: $julia_path"))
    precompile !== nothing &&
        !isfile(precompile) &&
        throw(ArgumentError("precompile script not found: $precompile"))
    project_file = Base.active_project()
    project = project_file === nothing ? pwd() : dirname(project_file)
    def = clidef(T)
    foreach(_launch_default, def.julia_args)
    output_dir = abspath(output)
    real_path = joinpath(output_dir, name * "-julia.jl")
    @info "Generating Julia application entry" name app_module = module_name project
    content = Dict{String,String}(
        name * "-julia.jl" => "using $module_name\nstatus = $module_name.main(ARGS)\nexit(status === nothing ? 0 : status)\n",
    )
    help_path = ""
    color_path = ""
    help_pages = Tuple{String,String}[]
    if static_help
        @info "Rendering static help with the configured template" name
        styled = _static_help_text(T, help, name)
        plain = _plain_help(styled)
        @info "Generating static help assets" name styled_asset = (styled != plain)
        content[name * "-help.jl"] = "const ROOT_HELP = " * repr(styled) * "\n"
        content[name * "-help.txt"] = plain
        help_path = joinpath(output_dir, name * "-help.txt")
        if styled != plain
            content[name * "-help-color.txt"] = styled
            color_path = joinpath(output_dir, name * "-help-color.txt")
        end
        for (index, command) in enumerate(def.subcommands)
            subdef = CliDef(;
                cmd_name=command.name,
                usage=command.usage,
                description=command.description,
                epilog=command.epilog,
                version=command.version,
                args=command.args,
                allow_extra=command.allow_extra,
                auto_help=command.auto_help,
                relations=command.relations,
                arg_groups=command.arg_groups,
            )
            context = IOContext(IOBuffer(), :displaysize => (24, 80), :color => true)
            substyled = render_help(
                subdef;
                template=build_help_template(help),
                path=name * " " * command.name,
                context,
            )
            subplain = _plain_help(substyled)
            filename = name * "-help-sub-$index.txt"
            content[filename] = subplain
            subcolor = ""
            if substyled != subplain
                colorname = name * "-help-sub-$index-color.txt"
                content[colorname] = substyled
                subcolor = joinpath(output_dir, colorname)
            end
            push!(help_pages, (joinpath(output_dir, filename), subcolor))
        end
    end
    launcher_name =
        Sys.iswindows() ? name * (launcher_language == :C ? ".exe" : ".bat") : name
    if startup_launcher
        @info "Generating startup launcher" name language = launcher_language
        if launcher_language == :C
            content[name * ".c"] = _launcher_c(
                def, project, real_path, help_path, color_path, julia_path; help_pages
            )
        elseif Sys.iswindows()
            content[name * ".ps1"] =
                "\ufeff" * _launcher_powershell(
                    def, project, real_path, help_path, color_path, julia_path; help_pages
                )
            content[launcher_name] = "@echo off\r\nsetlocal DisableDelayedExpansion\r\npowershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"%~dp0$name.ps1\" %*\r\nexit /b %ERRORLEVEL%\r\n"
        else
            content[launcher_name] = _launcher_shell(
                def, project, real_path, help_path, color_path, julia_path; help_pages
            )
        end
    end
    manifest = Dict(
        "format_version" => 2,
        "name" => name,
        "module" => module_name,
        "project" => project,
        "real_entry" => real_path,
        "julia" => julia_path,
        "startup_launcher" => startup_launcher,
        "static_help" => static_help,
        "launcher_language" => string(launcher_language),
        "precompile" => precompile === nothing ? "" : abspath(precompile),
    )
    content[name * ".OraCLI.toml"] = sprint(io -> TOML.print(io, manifest))
    filenames = sort!(collect(keys(content)))
    startup_launcher && launcher_language == :C && push!(filenames, launcher_name)
    @info "Checking application output paths" output = output_dir files = length(filenames)
    for filename in filenames
        target = joinpath(output_dir, filename)
        ispath(target) &&
            !force &&
            throw(ArgumentError("refusing to overwrite $target; pass force=true"))
        isdir(target) && throw(ArgumentError("output is a directory: $target"))
    end
    mkpath(output_dir)
    mktempdir(output_dir) do staging
        @info "Writing staged application assets" name
        for (filename, text) in content
            write(joinpath(staging, filename), text)
        end
        if precompile !== nothing
            @info "Running precompile workload" script = abspath(precompile) julia =
                julia_path project
            run(`$julia_path --startup-file=no --project=$project $(abspath(precompile))`)
            @info "Precompile workload completed" name
        end
        if startup_launcher && launcher_language == :C
            @info "Compiling C startup launcher" name compiler = something(
                compiler, get(ENV, "CC", Sys.iswindows() ? "gcc" : "cc")
            )
            _compile_launcher(
                compiler, joinpath(staging, name * ".c"), joinpath(staging, launcher_name)
            )
        end
        if startup_launcher && !Sys.iswindows()
            chmod(joinpath(staging, launcher_name), 0o755)
        end
        @info "Publishing application files" output = output_dir
        for filename in filenames
            mv(joinpath(staging, filename), joinpath(output_dir, filename); force)
        end
    end
    @info "Application build completed" name output = output_dir files = length(filenames)
    return joinpath.(output_dir, filenames)
end
