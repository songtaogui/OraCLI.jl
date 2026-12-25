struct CoverageTryParsed
    value::Int
end
function Base.tryparse(::Type{CoverageTryParsed}, text::String)
    return text == "valid" ? CoverageTryParsed(1) : nothing
end
Base.parse(::Type{CoverageTryParsed}, text::String) = CoverageTryParsed(parse(Int, text))

struct CoverageConstructed
    value::String
end

struct CoverageParseFailure
    value::Int
end
Base.parse(::Type{CoverageParseFailure}, ::String) = error("parse rejected input")

struct CoverageConstructorFailure
    value::Int
end

struct CoverageBrokenDisplay <: IO end
Base.displaysize(::CoverageBrokenDisplay) = error("no display available")

@testset "value conversion fallbacks and diagnostics" begin
    @test OraCLI.parse_value(Symbol, "jobs", "name") == :jobs
    @test OraCLI.parse_value(String, " unchanged ", "name") == " unchanged "
    for text in ("1", "TRUE", "t", " yes ", "Y", "on")
        @test OraCLI.parse_value(Bool, text, "enabled")
    end
    for text in ("0", "FALSE", "f", " no ", "N", "off")
        @test !OraCLI.parse_value(Bool, text, "enabled")
    end
    @test_throws ArgParseError OraCLI.parse_value(Int8, "128", "count")
    @test_throws ArgParseError OraCLI.parse_value(Float64, "bad", "ratio")
    @test OraCLI.parse_value(CoverageTryParsed, "valid", "custom").value == 1
    @test OraCLI.parse_value(CoverageTryParsed, "2", "custom").value == 2
    @test OraCLI.parse_value(CoverageConstructed, "value", "custom").value == "value"
    for (value_type, fragment) in (
        (CoverageParseFailure, "parse: parse rejected input; ctor:"),
        (CoverageConstructorFailure, "Invalid value for custom"),
    )
        failure = try
            OraCLI.parse_value(value_type, "bad", "custom")
        catch exception
            exception
        end
        @test failure isa ArgParseError
        @test occursin(fragment, failure.message)
        @test occursin("bad", failure.message)
    end
    @test OraCLI.convert_default(Int, 3, "jobs") === 3
    @test OraCLI.convert_default(Float64, 3, "jobs") === 3.0
    @test_throws ArgParseError OraCLI.convert_default(Int, "bad", "jobs")
end

@testset "global option extraction and delimiter boundaries" begin
    definitions = [
        ArgDef(; kind=OraCLI.AK_OPTION, name=:number, T=Int, flags=["-n", "--number"]),
        ArgDef(; kind=OraCLI.AK_OPTION_MULTI, name=:item, T=String, flags=["--item"]),
        ArgDef(; kind=OraCLI.AK_FLAG, name=:verbose, T=Bool, flags=["-v"]),
        ArgDef(; kind=OraCLI.AK_COUNT, name=:quiet, T=Int, flags=["-q"]),
        ArgDef(; kind=OraCLI.AK_POS_REQUIRED, name=:input, T=String),
    ]
    needs_value, no_value = OraCLI.build_main_flag_sets(definitions)
    @test needs_value == Set(["-n", "--number", "--item"])
    @test no_value == Set(["-v", "-q"])
    for (tokens, sub_index, main, sub) in (
        (
            ["-v", "run", "--number=2", "--local", "file"],
            2,
            ["-v", "--number=2"],
            ["--local", "file"],
        ),
        (
            ["run", "-n", "-2", "-vq", "--", "-v", "tail"],
            1,
            ["-n", "-2", "-v", "-q"],
            ["--", "-v", "tail"],
        ),
        (["run", "-vn", "3", "-vx", "-"], 1, ["-v", "-n", "3"], ["-vx", "-"]),
    )
        original = copy(tokens)
        @test OraCLI.extract_global_options(tokens, sub_index, needs_value, no_value) ==
            (main, sub)
        @test tokens == original
    end
    for tokens in (["run", "-n"], ["run", "-n", "--"], ["run", "-vn"], ["run", "-vn", "--"])
        @test_throws ArgParseError OraCLI.extract_global_options(
            tokens, 1, needs_value, no_value
        )
    end
end

@testset "help display width and styling helpers" begin
    for enabled in (false, true)
        expected = enabled ? "<style>text<reset>" : "text"
        @test sprint(io -> OraCLI.paint(io, "text", "<style>", enabled, "<reset>")) ==
            expected
        @test OraCLI.styled_text("text", "<style>", enabled, "<reset>") == expected
    end
    @test OraCLI.rpad_display("界", 4) == "界  "
    @test OraCLI.rpad_display("界", 1) == "界"
    @test OraCLI.wrap_inline_text_lines("one\ntwo", 0) == ["one", "two"]
    @test OraCLI.wrap_inline_text_lines("", 0) == [""]
    @test OraCLI.wrap_inline_text_lines("one two three", 7) == ["one two", "three"]
    @test sprint(io -> OraCLI.print_wrapped(io, "one two three"; width=7)) ==
        "one two\nthree\n"
    @test sprint(io -> OraCLI.print_wrapped(io, "short")) == "short\n"
    context = IOContext(IOBuffer(), :displaysize => (24, 43))
    @test OraCLI.effective_wrap_width(context, nothing) == 43
    @test OraCLI.effective_wrap_width(context, 12) == 12
    @test OraCLI.effective_wrap_width(
        IOContext(IOBuffer(), :displaysize => (24, 0)), 0; fallback=65
    ) == 65
    @test OraCLI.effective_wrap_width(CoverageBrokenDisplay(), nothing; fallback=66) == 66
end
