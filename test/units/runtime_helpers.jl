struct CoverageRegistryCommand end

@testset "legacy option operations preserve unrelated tokens" begin
    flags = ["-n", "--number"]
    tokens = ["input", "-v", "--verbose", "tail", "-v"]
    @test OraCLI.pop_flag!(tokens, ["-v", "--verbose"])
    @test tokens == ["input", "tail"]
    @test !OraCLI.pop_flag!(tokens, ["-v"])
    tokens = ["-q", "input", "-q", "tail"]
    @test OraCLI.pop_count!(tokens, "-q") == 2
    @test tokens == ["input", "tail"]
    @test OraCLI.pop_count!(tokens, "-q") == 0
    for (operation, expected) in
        ((OraCLI.pop_value_last!, ("-2", true)), (OraCLI.pop_multi_values!, ["1", "-2"]))
        tokens = ["input", "-n", "1", "tail", "--number", "-2"]
        @test operation(tokens, flags, false) == expected
        @test tokens == ["input", "tail"]
    end
    @test OraCLI.pop_value_last!(String[], flags, false) == (nothing, false)
    @test OraCLI.pop_value_once!(String[], flags, "number", false) == (nothing, false)
    tokens = ["input", "-n", "3", "tail"]
    @test OraCLI.pop_value_once!(tokens, flags, "number", false) == ("3", true)
    @test tokens == ["input", "tail"]
    @test_throws ArgParseError OraCLI.pop_value_once!(
        ["-n", "1", "-n", "2"], flags, "number", false
    )
    for tokens in (["-n"], ["-n", ""], ["-n", "--other"])
        original = copy(tokens)
        @test_throws ArgParseError OraCLI.pop_value!(tokens, flags, false)
        @test tokens == original
    end
    @test OraCLI.pop_value!(["-n", ""], flags, true) == ""
    @test OraCLI.pop_value!(["-n", "-"], flags, false) == "-"
    @test OraCLI.pop_value!(["-n", "-1.5"], flags, false) == "-1.5"
    @test OraCLI.reject_unknown_option_tokens(["input", "-1", "-", "--", "--unknown"]) ===
        nothing
    @test OraCLI.reject_unknown_option_tokens(["input", "-2.5"]) === nothing
    @test_throws ArgParseError OraCLI.reject_unknown_option_tokens(["input", "--unknown"])
end

@testset "legacy tokenizer subcommand boundaries" begin
    needs_value = Set(["-n", "--number"])
    no_value = Set(["-v", "-q"])
    @test OraCLI.locate_subcommand(["run"], String[], needs_value, no_value) == (nothing, 0)
    @test OraCLI.locate_subcommand(["-vn", "run", "run"], ["run"], needs_value, no_value) ==
        ("run", 3)
    @test OraCLI.locate_subcommand(["-vx", "run"], ["run"], needs_value, no_value) ==
        (nothing, 0)
    @test OraCLI.locate_subcommand(
        ["-vx", "run"], ["run"], needs_value, no_value; strict_unknown_option=false
    ) == ("run", 2)
    @test OraCLI.locate_subcommand(
        ["--other", "run"], ["run"], needs_value, no_value; strict_unknown_option=false
    ) == ("run", 2)
    @test OraCLI.locate_subcommand(["--number=2", "run"], ["run"], needs_value, no_value) ==
        ("run", 2)
    @test OraCLI.locate_subcommand(["other", "run"], ["run"], needs_value, no_value) ==
        (nothing, 0)
    @test OraCLI.locate_subcommand(["-v"], ["run"], needs_value, no_value) == (nothing, 0)
    @test OraCLI.split_arguments(["-n12", "--number=3"]) == ["-n", "12", "--number", "3"]
    @test OraCLI.split_arguments(["-vq"]; allow_short_bundle=false) == ["-vq"]
    @test_throws ArgParseError OraCLI.analyze_short_bundle("-nv", needs_value, no_value)
end

@testset "runtime diagnostics and metadata lookup" begin
    for (hint, suffix) in (("", ""), ("Use a positive number", ". Use a positive number"))
        failure = try
            OraCLI.throw_arg_error_ctx("jobs", "an integer", "bad"; hint=hint)
        catch exception
            exception
        end
        @test failure isa ArgParseError
        @test failure.message ==
            "Invalid value for jobs: expected an integer, got \"bad\"" * suffix
        @test sprint(showerror, failure) == "Argument parsing error: " * failure.message
    end
    @test sprint(showerror, ArgHelpRequested("version 1")) == "version 1"
    @test sprint(showerror, ArgHelpRequested(CliDef())) == ""
    definition = CliDef(;
        cmd_name="helper",
        args=[ArgDef(; kind=OraCLI.AK_FLAG, name=:verbose, T=Bool, flags=["--verbose"])],
    )
    @test sprint(showerror, ArgHelpRequested(definition)) == render_help(definition)
    @test_throws ArgumentError clidef(CoverageRegistryCommand)
    OraCLI.CLIDEFREGISTRY[CoverageRegistryCommand] = definition
    try
        @test clidef(CoverageRegistryCommand) === definition
        @test clidef(CoverageRegistryCommand()) === definition
        @test CliDef(CoverageRegistryCommand()) === definition
    finally
        delete!(OraCLI.CLIDEFREGISTRY, CoverageRegistryCommand)
    end
    @test_throws ArgumentError clidef(CoverageRegistryCommand)
    for (expression, members, text) in (
        (
            RelAll(; members=[:first, :second, :first]),
            [:first, :second],
            "all(first, second, first)",
        ),
        (RelAny(; members=[:first, :second]), [:first, :second], "any(first, second)"),
        (RelNot(; inner=RelAny(; members=[:first])), [:first], "not(any(first))"),
        (RelAll(), Symbol[], "all()"),
    )
        @test OraCLI.relation_expr_members(expression) == members
        @test OraCLI.relation_expr_string(expression) == text
    end
    @test OraCLI.msg_unknown_or_unexpected_arguments(["one", "two"], "; try --help") ==
        "Unknown or unexpected arguments: one two; try --help"
    @test OraCLI.msg_mutually_exclusive_args(["a", "b"], ["a=1", "b=2"]) ==
        "Mutually exclusive arguments provided together: a, b. Details: a=1; b=2"
    @test OraCLI.msg_at_least_one_required(["a", "b"]) ==
        "At least one of the following arguments must be provided: a, b"
    @test OraCLI.msg_arg_requires("a", ["b", "c"]) ==
        "Argument a requires at least one of: b, c"
    @test OraCLI.msg_arg_conflicts("a", ["b"]) == "Argument a conflicts with: b"
    for token in ("abc", "-a", "-éx")
        @test_throws ArgParseError OraCLI.split_multiflag(token)
    end
end
