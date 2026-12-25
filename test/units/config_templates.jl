@CMD_MAIN ConfigTemplateCoverage begin
    @CMD_VERSION "1.2.3"
    @ARG_OPT String host "--host" default = "localhost"
    @ARG_FLAG verbose "--verbose"
    @ARG_COUNT quiet "-q"
end

@testset "configuration templates and overwrite protection" begin
    definition = CliDef(;
        args=[
            ArgDef(; kind=OraCLI.AK_FLAG, name=:flag, T=Bool),
            ArgDef(; kind=OraCLI.AK_COUNT, name=:count, T=Int),
            ArgDef(; kind=OraCLI.AK_OPTION_MULTI, name=:items, T=String),
            ArgDef(; kind=OraCLI.AK_POS_REST, name=:rest, T=String),
            ArgDef(; kind=OraCLI.AK_POS_REQUIRED, name=:input, T=String),
            ArgDef(; kind=OraCLI.AK_OPTION, name=:limit, T=Int, default=7),
        ],
        subcommands=[
            SubcommandDef(;
                name="run",
                version="2.0",
                args=[ArgDef(; kind=OraCLI.AK_OPTION, name=:jobs, T=Int, default=2)],
            ),
            SubcommandDef(; name="inspect"),
        ],
        julia_args=[JuliaLaunchOption(; name=:threads, mode=:OPT, julia_arg="--threads")],
    )
    parsed = OraCLI.TOML.parse(generate_default_config(definition))
    @test parsed == Dict(
        "flag" => false,
        "count" => 0,
        "items" => [],
        "rest" => [],
        "input" => "",
        "limit" => 7,
        "run.jobs" => 2,
        "run.version" => "2.0",
    )
    @test OraCLI.TOML.parse(generate_default_config(CliDef())) == Dict()
    expected = Dict(
        "host" => "localhost", "verbose" => false, "quiet" => 0, "version" => "1.2.3"
    )
    @test OraCLI.TOML.parse(generate_default_config(ConfigTemplateCoverage)) == expected
    mktempdir() do directory
        path = joinpath(directory, "defaults.toml")
        @test save_default_config(path, ConfigTemplateCoverage) == path
        original = read(path, String)
        @test OraCLI.TOML.parse(original) == expected
        options = parse_cli(
            ConfigTemplateCoverage, String[]; config_file=path, env=Dict{String,String}()
        )
        @test (options.host, options.verbose, options.quiet) == ("localhost", false, 0)
        @test_throws ArgParseError save_default_config(path, definition)
        @test read(path, String) == original
        @test save_default_config(path, definition; force=true) == path
        @test OraCLI.TOML.parsefile(path) == parsed
        @test save_default_config(path, ConfigTemplateCoverage; force=true) == path
        @test OraCLI.TOML.parsefile(path) == expected
    end
end
