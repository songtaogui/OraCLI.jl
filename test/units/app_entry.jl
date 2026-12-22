module AppEntryTests

using Oracli
using Test

const DEFAULT_CALLS = Ref(0)
const VALIDATOR_CALLS = Ref(0)

function counted_default()
    DEFAULT_CALLS[] += 1
    return 1
end

function counted_validator(value)
    VALIDATOR_CALLS[] += 1
    return value > 0
end

@CMD_MAIN AppOptions begin
    @CMD_USAGE "app [OPTIONS]"
    @CMD_DESC "Application entry test"
    @CMD_EPILOG "Quotes: \"value\"; path: C:\\data; literal: \$value"
    @CMD_VERSION "1.2.3"
    @CMD_AUTOHELP
    @ARG_REQ Int threads "--threads" help = "Worker count"
    @ARG_OPT Int retries "--retries" default = counted_default() help = "Retries"
    @ARG_TEST threads vfun = counted_validator vmsg = "threads must be positive"

    @CMD_SUB "inspect" "Inspect data" begin
        @CMD_AUTOHELP
        @CMD_VERSION "2.0.0"
        @ARG_FLAG verbose "--verbose" help = "Verbose inspection"
    end
end

@CMD_MAIN EmptyOptions begin
    @CMD_USAGE "empty [OPTIONS]"
    @ARG_FLAG verbose "--verbose" help = "Verbose output"
end

@CMD_MAIN RequiredOptions begin
    @ARG_REQ Int count "--count" help = "Required count"
end

@CMD_MAIN ValueOptions begin
    @ARG_OPT String name "--name" help = "Optional name"
end

module DeferredBackend end

@testset "early root help" begin
    defaults_before = DEFAULT_CALLS[]
    validators_before = VALIDATOR_CALLS[]
    for args in (String[], ["-h"], ["--help"])
        for parser in (
            AppOptions,
            argv -> parse_cli(AppOptions, argv; config_file="missing-config.invalid"),
        )
            request = try
                parser(args)
                nothing
            catch exception
                exception
            end
            @test request isa ArgHelpRequested
            @test request.def === clidef(AppOptions)
        end
        @test_throws ArgHelpRequested AppOptions(args; config_file="missing-config.invalid")
    end
    @test DEFAULT_CALLS[] == defaults_before
    @test VALIDATOR_CALLS[] == validators_before
    @test_throws ArgParseError parse_cli(RequiredOptions, String[])
    @test parse_cli(EmptyOptions, String[]).verbose == false
    @test_throws ArgumentError parse_cli(Int, ["-h"])
end

@testset "static root help and callback isolation" begin
    calls = Symbol[]
    handler = options -> push!(calls, :handler)
    loader = () -> push!(calls, :loader)
    defaults_before = DEFAULT_CALLS[]
    for args in (String[], ["-h"], ["--help"])
        out = IOBuffer()
        err = IOBuffer()
        original = copy(args)
        @test run_app(
            handler,
            AppOptions,
            args;
            loader,
            static_help="PREBUILT",
            io=out,
            err_io=err,
            config_file="missing-config.invalid",
            env=Dict(),
            config=Dict("threads" => "invalid"),
        ) == 0
        @test String(take!(out)) == "PREBUILT\n"
        @test isempty(String(take!(err)))
        @test args == original
    end
    @test isempty(calls)
    @test DEFAULT_CALLS[] == defaults_before

    for text in ("", "already terminated\n")
        out = IOBuffer()
        @test run_app(handler, AppOptions, ["-h"]; static_help=text, io=out) == 0
        @test String(take!(out)) == text
    end

    out = IOBuffer()
    @test run_app(
        handler,
        AppOptions,
        ["--help"];
        static_help="PREBUILT",
        help=HelpTemplateOptions(title_usage="CUSTOM:"),
        io=out,
    ) == 0
    @test occursin("CUSTOM:", String(take!(out)))
    @test isempty(calls)

    out = IOBuffer()
    @test run_app(handler, AppOptions, ["--help"]; io=out) == 0
    expected = render_help(clidef(AppOptions); path=clidef(AppOptions).cmd_name)
    @test String(take!(out)) == (endswith(expected, '\n') ? expected : expected * "\n")
end

@testset "ordinary parsing and deferred loading" begin
    events = Symbol[]
    loader = () -> push!(events, :loader)
    handler = options -> begin
        @test options.threads == 3
        push!(events, :handler)
        return 9
    end
    @test run_app(handler, AppOptions, ["--threads", "3"]; loader) == 0
    @test events == [:loader, :handler]
    empty!(events)
    @test run_app(handler, AppOptions, ["--threads", "3"]) == 0
    @test events == [:handler]
    empty!(events)

    args = ["--retries", "2"]
    config = Dict("threads" => 3)
    @test run_app(handler, AppOptions, args; loader, config) == 0
    @test events == [:loader, :handler]
    @test args == ["--retries", "2"]
    @test config == Dict("threads" => 3)
    empty!(events)

    @test run_app(
        options -> (@test options.name == ""),
        ValueOptions,
        ["--name", ""];
        allow_empty_option_value=true,
    ) == 0

    err = IOBuffer()
    seen = Ref(false)
    @test run_app(
        handler,
        AppOptions,
        ["--threads", "0"];
        loader,
        err_io=err,
        on_error=exception -> (seen[] = exception isa ArgParseError),
    ) == 2
    @test seen[]
    @test occursin("threads must be positive", String(take!(err)))
    @test isempty(events)

    seen_error = Ref{Any}(nothing)
    failure = ErrorException("loader failed")
    @test_throws ErrorException run_app(
        handler,
        AppOptions,
        ["--threads", "3"];
        loader=() -> throw(failure),
        on_error=exception -> (seen_error[] = exception),
    )
    @test seen_error[] === failure
    @test isempty(events)

    @test_throws ErrorException run_app(
        options -> error("handler failed"), EmptyOptions, String[]
    )
    status = run_app(EmptyOptions, String[]) do options
        @test !options.verbose
    end
    @test status == 0

    deferred_calls = Int[]
    deferred_loader =
        () -> Core.eval(DeferredBackend, :(execute(options) = options.threads))
    deferred_handler = options -> push!(deferred_calls, DeferredBackend.execute(options))
    @test run_app(
        deferred_handler, AppOptions, ["--threads", "3"]; loader=deferred_loader
    ) == 0
    @test deferred_calls == [3]
end

@testset "dynamic fallback boundaries" begin
    forbidden = () -> error("loader must not run")
    handler = options -> error("handler must not run")
    for args in (
        ["--version"], ["-h", "--version"], ["inspect", "--help"], ["inspect", "--version"]
    )
        out = IOBuffer()
        @test run_app(
            handler, AppOptions, args; loader=forbidden, static_help="PREBUILT", io=out
        ) == 0
        text = String(take!(out))
        @test !occursin("PREBUILT", text)
        @test !isempty(text)
    end
    out = IOBuffer()
    @test run_app(
        handler,
        AppOptions,
        ["--", "-h"];
        loader=forbidden,
        static_help="PREBUILT",
        io=out,
        err_io=IOBuffer(),
    ) == 2
    @test isempty(String(take!(out)))

    @test run_app(
        handler, RequiredOptions, String[]; static_help="PREBUILT", err_io=IOBuffer()
    ) == 2
    @test run_app(options -> nothing, EmptyOptions, String[]; static_help="PREBUILT") == 0
end

@testset "build-time string source" begin
    source = generate_static_help(AppOptions; name=:APP_HELP, path="app")
    expression = Meta.parse(source)
    @test expression.head == :const
    assignment = only(expression.args)
    @test assignment.head == :(=)
    @test assignment.args[1] == :APP_HELP
    @test assignment.args[2] isa String
    @test assignment.args[2] == render_help(
        clidef(AppOptions); template=build_help_template(wrap_width=80), path="app"
    )

    custom_help = HelpTemplateOptions(title_usage="BUILD USAGE:", wrap_width=72)
    custom_source = generate_static_help(AppOptions; help=custom_help)
    custom_text = Meta.parse(custom_source).args[1].args[2]
    @test occursin("BUILD USAGE:", custom_text)

    for name in (
        Symbol("bad name"), Symbol("end"), Symbol("true"), Symbol("_"), Symbol("x; error()")
    )
        @test_throws ArgumentError generate_static_help(AppOptions; name)
    end

    mktempdir() do directory
        path = joinpath(directory, "help.jl")
        write(path, source)
        target = Module(gensym(:StaticHelpFixture))
        Base.include(target, path)
        @test Base.invokelatest(getfield, target, :APP_HELP) == assignment.args[2]
        @test Base.invokelatest(getfield, target, :APP_HELP) isa String
    end
end

end
