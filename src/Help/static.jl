_root_auto_help(::Type{T}) where {T} = clidef(T).auto_help

@inline function _root_help_requested(::Type{T}, args::Vector{String}) where {T}
    if length(args) == 1
        return args[1] == "-h" || args[1] == "--help"
    end
    return isempty(args) && _root_auto_help(T)
end

@inline function _check_cli_type(::Type{T}) where {T}
    if !(hasfield(T, :subcommand) && hasfield(T, :subcommand_args))
        throw(ArgumentError("expected a @CMD_MAIN generated type"))
    end
    return nothing
end

function _print_help(io::IO, text::String)
    if !isempty(text)
        print(io, text)
        endswith(text, '\n') || println(io)
    end
    return nothing
end

"""
    generate_static_help(CommandType; name=:ROOT_HELP, path=clidef(CommandType).cmd_name,
                         help=HelpTemplateOptions(wrap_width=80)) -> String

Render root help at build time and return Julia source defining a string constant.
Write the source to a file, include that file in the application module, and pass
the constant to `run_app(...; static_help=ROOT_HELP)`. The generated file contains
a string literal, not a call to the help renderer. Quotes, interpolation markers,
backslashes, and newlines are escaped using Julia's string representation.

This function neither writes files nor installs launchers. Regenerate the source
when the schema, executable path, defaults, or formatting changes. Use only
deterministic, non-sensitive defaults and formatters when building release assets.
An explicit `help` configuration passed to `run_app` overrides static help.
The default build uses plain help with a fixed width of 80 columns. Julia and the
schema module still load at invocation time.
"""
function generate_static_help(
    ::Type{T};
    name::Symbol=:ROOT_HELP,
    path::String=clidef(T).cmd_name,
    help::HelpTemplateOptions=HelpTemplateOptions(; wrap_width=80),
) where {T}
    _check_cli_type(T)
    binding = string(name)
    if !Base.isidentifier(binding) ||
        Meta.parse(binding; raise=false) !== name ||
        all(==('_'), binding)
        throw(ArgumentError("static help name must be a readable Julia identifier"))
    end
    text = _static_help_text(T, help, path)
    return "const " * binding * " = " * repr(text) * "\n"
end

function _static_help_text(::Type{T}, help::HelpTemplateOptions, path::String) where {T}
    context = IOContext(IOBuffer(), :displaysize => (24, 80), :color => true)
    return render_help(clidef(T); template=build_help_template(help), path, context)
end

function _plain_help(text::String)
    return replace(text, r"\e\[[0-?]*[ -/]*[@-~]" => "", r"\e\][^\a\e]*(?:\a|\e\\)" => "")
end
