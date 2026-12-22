@CMD_MAIN SourceAdapterOptions begin
    @ARG_OPT String text "--text" env = "ORACLI_ADAPTER_TEXT"
    @ARG_FLAG verbose "--verbose"
    @ARG_COUNT count "-v"
    @ARG_MULTI String tag "--tag"
    @POS_OPT String input
    @POS_REST String files
end

@testset "source adapter preserves canonical argument boundaries" begin
    definitions = clidef(SourceAdapterOptions).args
    arguments = ["--text=--help", "--", "-input", "--version"]
    config = Dict{String,Any}(
        "text" => "ignored", "verbose" => true, "count" => 2, "tag" => ["--", "a=b"]
    )
    original_config = deepcopy(config)
    merged = merge_cli_sources(arguments, definitions; config, env=Dict())
    @test arguments == ["--text=--help", "--", "-input", "--version"]
    @test config == original_config
    options = parse_cli(SourceAdapterOptions, merged; env=Dict())
    @test options.text == "--help"
    @test options.verbose
    @test options.count == 2
    @test options.tag == ["--", "a=b"]
    @test options.input == "-input"
    @test options.files == ["--version"]
    @test merge_cli_sources(String[], definitions; env=Dict()) == String[]
    @test merge_cli_sources(
        String[], definitions; env=Dict("ORACLI_ADAPTER_TEXT" => "from-env")
    ) == ["--text=from-env"]
    @test merge_cli_sources(
        String[], definitions; config=Dict(:text => "", :verbose => false), env=Dict()
    ) == ["--text="]
    @test merge_cli_sources(
        String[], definitions; config=Dict("tag" => "single"), env=Dict()
    ) == ["--tag=single"]
    @test merge_cli_sources(["--help"], definitions; env=Dict()) == ["--help"]
    @test merge_cli_sources(["--version"], definitions; env=Dict()) == ["--version"]
    @test_throws ArgParseError merge_cli_sources(
        String[], definitions; config=Dict("count" => -1), env=Dict()
    )
    @test_throws ArgParseError merge_cli_sources(["--unknown"], definitions; env=Dict())
end

@testset "configuration file failures and key normalization" begin
    mktempdir() do directory
        valid = joinpath(directory, "settings.TOML")
        write(valid, "text = \"configured\"\n[child]\ncount = 2\n")
        config = load_config_file(valid)
        @test config["text"] == "configured"
        @test config["child"]["count"] == 2
        @test_throws ArgParseError load_config_file(joinpath(directory, "settings.json"))
        invalid = joinpath(directory, "invalid.toml")
        write(invalid, "invalid = [")
        @test_throws Oracli.TOML.ParserError load_config_file(invalid)
    end
end
