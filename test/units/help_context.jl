module HelpContextTests

using Oracli
using Test

@CMD_MAIN WidthDemo begin
    @CMD_AUTOHELP
    @CMD_DESC "A long description with enough separate words to wrap across multiple lines when the output context has a narrow terminal width."
    @ARG_OPT String value "--value" help = "A long option description with several words that should wrap according to the actual destination rather than an unrelated buffer."
    @ARG_JULIA OPT jobs "--jobs" julia_arg = "--threads" default = 2 help = "A long launch option description that follows the same fixed or dynamic help width as ordinary option descriptions."
end

@testset "help output context and static width" begin
    narrow = IOContext(IOBuffer(), :displaysize => (24, 45))
    wide = IOContext(IOBuffer(), :displaysize => (24, 110))
    narrow_text = render_help(clidef(WidthDemo); context=narrow)
    wide_text = render_help(clidef(WidthDemo); context=wide)
    @test narrow_text != wide_text
    @test count(==('\n'), narrow_text) > count(==('\n'), wide_text)
    fixed = build_help_template(HelpTemplateOptions(wrap_width=70))
    @test render_help(clidef(WidthDemo); template=fixed, context=narrow) ==
        render_help(clidef(WidthDemo); template=fixed, context=wide)
    buffer = IOBuffer()
    destination = IOContext(buffer, :displaysize => (24, 45))
    @test run_app(identity, WidthDemo, ["-h"]; io=destination) == 0
    @test String(take!(buffer)) == narrow_text
    try
        parse_cli(WidthDemo, ["--help"]; help_io=wide)
        @test false
    catch error
        @test error isa ArgHelpRequested
        @test error.message == wide_text
    end
    @test run_cli(
        () -> throw(ArgHelpRequested(clidef(WidthDemo), "WidthDemo")); io=destination
    ) == 0
    @test String(take!(buffer)) == narrow_text
    automatic = HelpTemplateOptions(style=HELP_COLORED)
    fixed80 = HelpTemplateOptions(style=HELP_COLORED, wrap_width=80)
    @test generate_static_help(WidthDemo; help=automatic) ==
        generate_static_help(WidthDemo; help=fixed80)
    @test occursin("\\e[", generate_static_help(WidthDemo; help=fixed80))
    custom = HelpTemplateOptions(
        style=HELP_COLORED, wrap_width=64, title_options="Custom options:"
    )
    mktempdir() do directory
        generate_app(
            WidthDemo;
            name="width",
            app_module="WidthFixture",
            output=directory,
            startup_launcher=false,
            help=custom,
        )
        literal = Meta.parse(read(joinpath(directory, "width-help.jl"), String)).args[1].args[2]
        styled = read(joinpath(directory, "width-help-color.txt"), String)
        plain = read(joinpath(directory, "width-help.txt"), String)
        @test literal == styled
        @test Oracli._plain_help(styled) == plain
        @test occursin("Custom options:", plain)
        @test styled == Oracli._static_help_text(WidthDemo, custom, "width")
    end
end
end
