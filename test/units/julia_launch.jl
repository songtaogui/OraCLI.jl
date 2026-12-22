
@CMD_MAIN JuliaLaunchDemo begin
    @CMD_USAGE "launch-demo [OPTIONS] INPUT"
    @CMD_DESC "Command with launcher-only Julia options."
    @CMD_AUTOHELP
    @ARG_JULIA OPT threads "-t" "--threads" "--jobs" julia_arg = "--threads" default = 8 help = "Julia compute threads"
    @ARG_JULIA FLAG no_startup "--no-startup" julia_arg = "--startup-file=no" default =
        false help = "Disable Julia startup files"
    @ARG_FLAG verbose "-v" "--verbose" help = "Verbose output"
    @ARG_OPT String label "--label" help = "A business value"
    @POS_REQ String input help = "Input file"
end

@testset "Julia launch declarations" begin
    def = clidef(JuliaLaunchDemo)
    @test length(def.julia_args) == 2
    @test def.julia_args[1].mode == :OPT
    @test def.julia_args[1].julia_arg == "--threads"
    @test def.julia_args[1].default == 8
    @test def.julia_args[2].mode == :FLAG
    @test isempty(fieldnames(JuliaLaunchDemo)) || !(:threads in fieldnames(JuliaLaunchDemo))
    text = render_help(def; path="launch-demo")
    @test occursin("Julia Launch Options:", text)
    @test occursin("--threads", text)
    @test occursin("--startup-file=no", text) == false
    try
        parse_cli(JuliaLaunchDemo, ["--verbose", "--help"])
        @test false
    catch error
        @test error isa ArgHelpRequested
        @test occursin("Julia Launch Options:", error.message)
    end
end

@testset "Julia launch declarations reject relations and validators" begin
    @test_throws Exception macroexpand(
        Main, quote
            @CMD_MAIN InvalidJuliaLaunch begin
                @ARG_JULIA OPT threads "--threads" vfun = (x -> x > 0)
            end
        end
    )
    @test_throws Exception macroexpand(Main, quote
        @CMD_MAIN InvalidSubLaunch begin
            @CMD_SUB "sub" begin
                @ARG_JULIA OPT jobs "--jobs"
            end
        end
    end)
    @test_logs (:warn, r"Julia launch options ignored") parse_cli(
        JuliaLaunchDemo, ["-t", "2", "input"]
    )
    @test occursin("--jobs", generate_completion(JuliaLaunchDemo))
end

@testset "application launcher generation" begin
    mktempdir() do directory
        files = generate_app(
            JuliaLaunchDemo;
            name="launch-demo",
            output=directory,
            app_module="LauncherFixture",
            startup_launcher=true,
            static_help=true,
            force=true,
        )
        @test all(isfile, files)
        @test isfile(joinpath(directory, "launch-demo-help.txt"))
        launcher = if Sys.iswindows()
            joinpath(directory, "launch-demo.bat")
        else
            joinpath(directory, "launch-demo")
        end
        text = read(
            Sys.iswindows() ? joinpath(directory, "launch-demo.ps1") : launcher, String
        )
        @test occursin("--threads", text)
        @test occursin("--help", text)
        @test occursin("launch-demo-help.txt", text)
        @test occursin("--project", text)
        @test occursin(
            "launch-demo-julia.jl",
            read(joinpath(directory, "launch-demo.oracli.toml"), String),
        )

        csource = Oracli._launcher_c(
            clidef(JuliaLaunchDemo), directory, joinpath(directory, "entry.jl")
        )
        @test occursin("#include", csource)
        @test occursin("CreateProcessW", csource)
        @test occursin("execv", csource)
        @test_throws ArgumentError generate_app(
            JuliaLaunchDemo; output=directory, app_module=Main
        )
        @test_throws ArgumentError generate_app(
            JuliaLaunchDemo; name="../escape", app_module="LauncherFixture"
        )
        @test_throws ArgumentError generate_app(
            JuliaLaunchDemo;
            name="launch-demo",
            output=directory,
            app_module="LauncherFixture",
        )
        @test_throws ArgumentError generate_app(
            JuliaLaunchDemo; output=directory, app_module="LauncherFixture", compiler="cc"
        )
    end
end

@CMD_MAIN LaunchNoAutoHelp begin
    @ARG_FLAG verbose "--verbose"
end

@CMD_MAIN LaunchSubcommand begin
    @ARG_JULIA OPT threads "-t" "--threads" default = 2
    @ARG_OPT String label "--label"
    @CMD_SUB "inspect" "Inspect inputs" begin
        @ARG_OPT String threads "--threads"
        @ARG_OPT String title "--title"
    end
    @CMD_SUB "plot" "Plot inputs" begin
        @CMD_AUTOHELP
        @ARG_FLAG verbose "--verbose"
    end
end

function launcher_compiler()
    haskey(ENV, "ORACLI_TEST_COMPILER") && return Cmd(
        vcat(
            [ENV["ORACLI_TEST_COMPILER"]],
            split(get(ENV, "ORACLI_TEST_COMPILER_ARGS", "")),
        ),
    )
    for name in ("cc", "gcc", "clang")
        path = Sys.which(name)
        path === nothing || return Cmd([path])
    end
    return nothing
end

function launcher_command(directory, name, language)
    if Sys.iswindows()
        return if language == :C
            `$(joinpath(directory, name * ".exe"))`
        else
            `powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $(joinpath(directory, name * ".ps1"))`
        end
    end
    return `$(joinpath(directory, name))`
end

function fixture_result(command)
    lines = split(chomp(read(command, String)), '\n')
    threads = parse(Int, strip(lines[1]))
    args = [String(hex2bytes(strip(line))) for line in lines[2:end]]
    return threads, args
end

@testset "executable launcher integration" begin
    compiler = launcher_compiler()
    languages = compiler === nothing ? (:native,) : (:native, :C)
    compiler === nothing && @test_skip "C compiler unavailable; set ORACLI_TEST_COMPILER"
    mktempdir() do root
        fixture = joinpath(root, "LauncherFixture", "src")
        mkpath(fixture)
        write(
            joinpath(fixture, "LauncherFixture.jl"),
            "module LauncherFixture\nfunction main(args)\nprintln(Threads.nthreads())\nforeach(arg -> println(bytes2hex(codeunits(arg))), args)\nreturn isempty(args) || args[1] != \"__fail__\" ? nothing : 7\nend\nend\n",
        )
        separator = Sys.iswindows() ? ';' : ':'
        withenv("JULIA_LOAD_PATH" => string(root, separator, "@", separator, "@stdlib")) do
            for language in languages
                @testset "$language" begin
                    directory = joinpath(
                        root, "output with spaces-\u03bb", string(language)
                    )
                    build_args = language == :C ? (; compiler) : (;)
                    files = generate_app(
                        JuliaLaunchDemo;
                        name="demo",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=64),
                        build_args...,
                    )
                    @test all(isfile, files)
                    command = launcher_command(directory, "demo", language)
                    plain = read(joinpath(directory, "demo-help.txt"), String)
                    colored = read(joinpath(directory, "demo-help-color.txt"), String)
                    @test !occursin('\e', plain)
                    @test occursin('\e', colored)
                    @test Oracli._plain_help(colored) == plain
                    for help_args in (
                        String[],
                        ["-h"],
                        ["--help"],
                        ["--other_args", "-h"],
                        ["input", "--verbose", "--help"],
                        ["--jobs", "invalid", "-h"],
                        ["--label", "value", "--help"],
                        ["-h", "--", "input"],
                    )
                        @test read(`$command $help_args`, String) == plain
                        @test read(
                            addenv(`$command $help_args`, "NO_COLOR" => "1"), String
                        ) == plain
                    end
                    if Sys.iswindows() && language == :native
                        batch = joinpath(directory, "demo.bat")
                        @test fixture_result(`cmd.exe /d /c $batch -t 2 input`) ==
                            (2, ["input"])
                    elseif !Sys.iswindows() && Sys.which("script") !== nothing
                        shell_command =
                            join(Oracli._shell_quote.(command.exec), " ") * " --help"
                        tty_command = if Sys.isapple()
                            `script -q /dev/null $command --help`
                        else
                            `script -q -e -c $shell_command /dev/null`
                        end
                        styled_tty = read(
                            addenv(tty_command, "TERM" => "xterm", "NO_COLOR" => ""), String
                        )
                        plain_tty = read(
                            addenv(tty_command, "TERM" => "xterm", "NO_COLOR" => "1"),
                            String,
                        )
                        @test occursin('\e', styled_tty)
                        @test !occursin('\e', plain_tty)
                    end
                    for (args, expected_threads, expected_args) in (
                        (["input"], 8, ["input"]),
                        (["-t", "2", "input"], 2, ["input"]),
                        (["--jobs=3", "input"], 3, ["input"]),
                        (["--threads", "4", "-t", "2", "input"], 2, ["input"]),
                        (["-t", "2", "--no-startup", "input"], 2, ["input"]),
                        (
                            ["--label", "--threads", "input"],
                            8,
                            ["--label", "--threads", "input"],
                        ),
                        (["--", "--threads", "2"], 8, ["--", "--threads", "2"]),
                        (["--", "-h"], 8, ["--", "-h"]),
                        (["-vh"], 8, ["-vh"]),
                        (["--title=-h"], 8, ["--title=-h"]),
                        (["--label", "-h"], 8, ["--label", "-h"]),
                        (
                            [
                                "-t",
                                "2",
                                "space value",
                                "quote\"value",
                                "trailing\\",
                                "a&b|c%PATH%!",
                                "\u03bb-data",
                            ],
                            2,
                            [
                                "space value",
                                "quote\"value",
                                "trailing\\",
                                "a&b|c%PATH%!",
                                "\u03bb-data",
                            ],
                        ),
                        (["-t", "2", "", "sentinel"], 2, ["", "sentinel"]),
                    )
                        @test fixture_result(`$command $args`) ==
                            (expected_threads, expected_args)
                    end
                    missing = run(
                        pipeline(
                            ignorestatus(`$command --threads`),
                            stdout=devnull,
                            stderr=devnull,
                        ),
                    )
                    @test missing.exitcode == 2
                    failed = run(
                        pipeline(
                            ignorestatus(`$command -t 2 __fail__`),
                            stdout=devnull,
                            stderr=devnull,
                        ),
                    )
                    @test failed.exitcode == 7
                    generate_app(
                        LaunchNoAutoHelp;
                        name="no-auto",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        build_args...,
                    )
                    no_auto = launcher_command(directory, "no-auto", language)
                    @test !occursin("Options:", read(no_auto, String))
                    @test last(fixture_result(`$no_auto "" sentinel`)) == ["", "sentinel"]
                    generate_app(
                        LaunchSubcommand;
                        name="sub",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        build_args...,
                    )
                    sub = launcher_command(directory, "sub", language)
                    @test fixture_result(`$sub inspect --threads business`) ==
                        (2, ["inspect", "--threads", "business"])
                    subhelp = read(joinpath(directory, "sub-help-sub-1.txt"), String)
                    @test occursin("Inspect inputs", subhelp)
                    @test occursin("sub inspect", subhelp)
                    for args in (
                        ["inspect", "-h"],
                        ["inspect", "--title", "plot", "--help"],
                        ["--threads", "invalid", "inspect", "--help"],
                        ["--label=inspect", "inspect", "--help"],
                        ["inspect", "--label", "plot", "-h"],
                        ["inspect", "--title=-h", "--help"],
                    )
                        @test read(`$sub $args`, String) == subhelp
                    end
                    @test read(`$sub plot -h`, String) ==
                        read(joinpath(directory, "sub-help-sub-2.txt"), String)
                    for args in (
                        ["inspect", "--", "-h"],
                        ["inspect", "-vh"],
                        ["inspect", "--title=-h"],
                        ["inspect", "--title", "-h"],
                        ["inspect", "--version", "-h"],
                        ["plot"],
                        ["--unknown", "inspect", "-h"],
                        ["not-a-command", "inspect", "-h"],
                    )
                        @test fixture_result(`$sub $args`) == (2, args)
                    end
                    @test fixture_result(`$sub -h inspect`) == (2, ["-h", "inspect"])
                    fake_julia = joinpath(
                        directory, "not-julia" * (Sys.iswindows() ? ".exe" : "")
                    )
                    write(fake_julia, "not an executable")
                    generate_app(
                        JuliaLaunchDemo;
                        name="help-only",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        julia=fake_julia,
                        build_args...,
                    )
                    help_only = launcher_command(directory, "help-only", language)
                    @test occursin("Julia Launch Options:", read(`$help_only -h`, String))
                    @test occursin(
                        "Julia Launch Options:", read(`$help_only --other_args -h`, String)
                    )
                    @test occursin(
                        "Julia Launch Options:",
                        read(`$help_only --jobs invalid --help`, String),
                    )
                    generate_app(
                        LaunchSubcommand;
                        name="sub-help-only",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        julia=fake_julia,
                        help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=64),
                        build_args...,
                    )
                    sub_only = launcher_command(directory, "sub-help-only", language)
                    @test occursin(
                        "Inspect inputs", read(`$sub_only inspect --title plot -h`, String)
                    )
                    @test occursin("Plot inputs", read(`$sub_only plot --help`, String))
                    @test !occursin('\e', read(`$sub_only inspect -h`, String))
                    @test occursin(
                        '\e',
                        read(
                            joinpath(directory, "sub-help-only-help-sub-1-color.txt"),
                            String,
                        ),
                    )
                    generate_app(
                        LaunchSubcommand;
                        name="sub-dynamic",
                        app_module="LauncherFixture",
                        output=directory,
                        launcher_language=language,
                        static_help=false,
                        build_args...,
                    )
                    dynamic_sub = launcher_command(directory, "sub-dynamic", language)
                    @test fixture_result(`$dynamic_sub inspect -h`) ==
                        (2, ["inspect", "-h"])
                end
            end
        end
    end
end

@testset "workload execution and build failures" begin
    mktempdir() do root
        marker = joinpath(root, "workload-ran")
        workload = joinpath(root, "precompile.jl")
        write(workload, "write(" * repr(marker) * ", \"done\")")
        directory = joinpath(root, "output")
        generate_app(
            JuliaLaunchDemo;
            name="workload",
            app_module="LauncherFixture",
            output=directory,
            startup_launcher=false,
            precompile=workload,
        )
        @test read(marker, String) == "done"
        @test_throws ArgumentError generate_app(
            JuliaLaunchDemo;
            name="workload",
            app_module="LauncherFixture",
            output=directory,
            precompile=workload,
        )
        failure_dir = joinpath(root, "failed")
        @test_throws Exception generate_app(
            JuliaLaunchDemo;
            name="failed",
            app_module="LauncherFixture",
            output=failure_dir,
            launcher_language=:C,
            compiler=joinpath(root, "missing-compiler"),
        )
        @test isempty(readdir(failure_dir))
    end
end

@testset "application build progress logging" begin
    mktempdir() do directory
        @test_logs (:info, "Validating application build configuration") (
            :info, "Generating Julia application entry"
        ) (:info, "Checking application output paths") (
            :info, "Writing staged application assets"
        ) (:info, "Publishing application files") (:info, "Application build completed") generate_app(
            JuliaLaunchDemo;
            name="progress",
            app_module="LauncherFixture",
            output=directory,
            startup_launcher=false,
            static_help=false,
        )
    end
end
