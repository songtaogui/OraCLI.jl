@CMD_MAIN MergeSourceRegression begin
    @ARG_OPT String host "--host" env = "OraCLI_TEST_HOST" default = "default"
    @ARG_OPT String text "--text"
    @ARG_MULTI String tag "--tag"
    @ARG_FLAG verbose "--verbose"
    @POS_OPT String input
    @POS_REST String files
end

@CMD_MAIN MergeFallbackRegression begin
    @ARG_OPT String first "--first" fallback = second
    @ARG_OPT String second "--second" fallback = third
    @ARG_OPT String third "--third" default = "final"
    @ARG_TEST first vfun = value -> value == "final"
end

@CMD_MAIN MergeHygieneRegression begin
    @ARG_OPT String _cli_raw "--first"
    @ARG_OPT String _state "--state"
    @ARG_OPT String argv "--argv"
    @ARG_OPT String env "--env"
    @ARG_OPT String get "--get"
    @ARG_OPT String second "--second"
    @ARG_TEST _cli_raw vfun = value -> value == "A"
end

@CMD_MAIN MergeSubcommandRegression begin
    @ARG_OPT String root "--root"
    @CMD_SUB "child" begin
        @ARG_OPT String text "--text" env = "OraCLI_TEST_CHILD"
        @POS_OPT String input
    end
end

@CMD_MAIN MergePresenceRegression begin
    @ARG_FLAG enabled "--enabled"
    @ARG_OPT String target "--target"
    @ARGREL_DEPENDS enabled target
end

merge_bound_check(value; limit) = value <= limit

@CMD_MAIN MergeExpressionRegression begin
    @ARG_OPT Int limit "--limit" default = 3
    @ARG_OPT Int value "--value" default = 2
    @ARG_OPT NamedTuple payload "--payload" default = (limit=3,)
    @ARG_TEST value vfun = item -> item <= (; limit).limit
    @ARG_TEST value vfun = item -> item <= (limit=limit,).limit
    @ARG_TEST value vfun = item -> merge_bound_check(item; limit)
end

@testset "merged parser semantic regressions" begin
    @testset "delimiters and direct source resolution" begin
        original = ["--", "file", "--host", "literal"]
        saved = copy(original)
        config = Dict("host" => "cfg")
        result = parse_cli(MergeSourceRegression, original; config, env=Dict())
        @test result.host == "cfg"
        @test result.input == "file"
        @test result.files == ["--host", "literal"]
        @test original == saved
        @test config == Dict("host" => "cfg")
        @test parse_cli(MergeSourceRegression, ["--", "file"]).files == String[]
        @test parse_cli(MergeSourceRegression, ["--", "--"]).input == "--"
        @test parse_cli(MergeSourceRegression, ["--"]).input === nothing
        result = parse_cli(
            MergeSourceRegression,
            ["cli"];
            config=Dict("input" => "ignored", "files" => ["fallback", "--help"]),
        )
        @test result.input == "cli"
        @test result.files == ["fallback", "--help"]
        result = parse_cli(
            MergeSourceRegression,
            String[];
            config=Dict("text" => "--help", "tag" => ["--", "--version", "a=b"]),
        )
        @test result.text == "--help"
        @test result.tag == ["--", "--version", "a=b"]
    end

    @testset "bound values are never control tokens" begin
        for value in ("--help", "--version", "--verbose", "--", "a=b", "-abc", "λ", "")
            for arguments in
                (["--text=" * value, "--verbose"], ["--verbose", "--text=" * value])
                result = parse_cli(
                    MergeSourceRegression, arguments; allow_empty_option_value=true
                )
                @test result.text == value
                @test result.verbose
            end
        end
        @test_throws ArgParseError parse_cli(MergeSourceRegression, ["--text="])
        @test_throws ArgParseError parse_cli(MergeSourceRegression, ["--text", "--verbose"])
        @test_throws ArgHelpRequested parse_cli(
            MergeSourceRegression, ["--text=--", "--help"]
        )
    end

    @testset "fallback and hygienic bindings" begin
        expression_result = parse_cli(MergeExpressionRegression, String[])
        @test expression_result.payload == (limit=3,)
        @test expression_result.value == 2
        @test_throws ArgParseError parse_cli(MergeExpressionRegression, ["--value", "4"])
        result = parse_cli(MergeFallbackRegression, String[])
        @test (result.first, result.second, result.third) == ("final", "final", "final")
        result = parse_cli(
            MergeHygieneRegression,
            [
                "--first",
                "A",
                "--state",
                "state",
                "--argv",
                "argv",
                "--env",
                "env",
                "--get",
                "get",
                "--second",
                "B",
            ],
        )
        @test result._cli_raw == "A"
        @test result._state == "state"
        @test result.argv == "argv"
        @test result.env == "env"
        @test result.get == "get"
        @test result.second == "B"
    end

    @testset "explicit environments and subcommand sources" begin
        withenv("OraCLI_TEST_HOST" => "process", "OraCLI_TEST_CHILD" => "process-child") do
            @test parse_cli(MergeSourceRegression, String[]; env=Dict()).host == "default"
            @test parse_cli(MergeSourceRegression, String[]).host == "process"
            result = parse_cli(MergeSubcommandRegression, ["child"]; env=Dict())
            @test result.subcommand_args.text === nothing
            result = parse_cli(
                MergeSubcommandRegression,
                ["child"];
                env=Dict("OraCLI_TEST_CHILD" => "explicit"),
            )
            @test result.subcommand_args.text == "explicit"
        end
        result = parse_cli(
            MergeSubcommandRegression, ["child", "--text="]; allow_empty_option_value=true
        )
        @test result.subcommand_args.text == ""
        result = parse_cli(MergeSubcommandRegression, ["child", "--text=--root"])
        @test result.root === nothing
        @test result.subcommand_args.text == "--root"
        result = parse_cli(
            MergeSubcommandRegression,
            ["child", "cli"];
            config=Dict(
                "root" => "global",
                "child" => Dict("text" => "configured", "input" => "ignored"),
            ),
        )
        @test result.root == "global"
        @test result.subcommand_args == (text="configured", input="cli")
        @test_throws ArgParseError parse_cli(
            MergeSubcommandRegression, ["child"]; config=Dict("child" => 42)
        )
    end

    @testset "presence, metadata, and path contracts" begin
        @test_throws ArgParseError parse_cli(
            MergePresenceRegression, String[]; config=Dict("enabled" => true)
        )
        @test !parse_cli(MergePresenceRegression, String[]; config=Dict("enabled" => false)).enabled
        @test CliDef(MergeSourceRegression) === clidef(MergeSourceRegression)
        @test CliDef(parse_cli(MergeSourceRegression, String[])) ===
            clidef(MergeSourceRegression)
        @test !validator_fn(V_path_nottraversal())("safe/../secret")
        @test !validator_fn(V_path_nottraversal())("../secret")
        @test validator_fn(V_path_nottraversal())("safe/secret")
        values = fetch.([
            Threads.@spawn(parse_cli(MergeSourceRegression, ["--text=$index"])) for
            index in 1:16
        ])
        @test [value.text for value in values] == string.(1:16)
    end
end
