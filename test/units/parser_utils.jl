
@testset "parser utilities" begin
    @testset "split multiflag and arguments" begin
        @test Oracli.split_multiflag("-abc") == ["-a", "-b", "-c"]
        @test_throws Oracli.ArgParseError Oracli.split_multiflag("-a1")

        v = Oracli.split_arguments(["-abc", "--name=tom", "file"])
        @test v == ["-a", "-b", "-c", "--name", "tom", "file"]

        v2 = Oracli.split_arguments(["--", "-abc", "--x=1"])
        @test v2 == ["--", "-abc", "--x=1"]

        @test_throws Oracli.ArgParseError Oracli.split_arguments(["-ab=1"])
    end

    @testset "help flag detection before --" begin
        @test Oracli.has_help_flag_before_dd(["--help"]) == true
        @test Oracli.has_help_flag_before_dd(["-h"]) == true
        @test Oracli.has_help_flag_before_dd(["--", "--help"]) == false
        @test Oracli.has_help_flag_before_dd(["run", "--help"]) == true
    end

    @testset "value parsing primitives" begin
        @test Oracli.parse_value(Int, "42", "n") == 42
        @test Oracli.parse_value(Float64, "1.5", "x") == 1.5
        @test Oracli.parse_value(Bool, "yes", "b") == true
        @test Oracli.parse_value(Bool, "off", "b") == false
        @test_throws Oracli.ArgParseError Oracli.parse_value(Bool, "maybe", "b")
    end

    @testset "subcommand location logic" begin
        sub_names = ["run", "echo"]
        needv = Set(["-p", "--port"])
        nov = Set(["-v", "--verbose"])

        @test Oracli.locate_subcommand(["run"], sub_names, needv, nov) == ("run", 1)
        @test Oracli.locate_subcommand(["-v", "run"], sub_names, needv, nov) == ("run", 2)
        @test Oracli.locate_subcommand(["--port", "8080", "run"], sub_names, needv, nov) ==
            ("run", 3)
        @test Oracli.locate_subcommand(["--", "run"], sub_names, needv, nov) == (nothing, 0)
        @test Oracli.locate_subcommand(["--unknown", "run"], sub_names, needv, nov) ==
            (nothing, 0)
    end
end
