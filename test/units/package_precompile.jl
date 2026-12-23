@testset "application package survives precompile and restart" begin
    mktempdir() do directory
        package_path = dirname(dirname(@__DIR__))
        fixture_path = joinpath(dirname(@__DIR__), "fixtures", "PrecompileProbe")
        setup = """
        using Pkg
        Pkg.activate($(repr(directory)))
        Pkg.develop([
            PackageSpec(path=$(repr(package_path))),
            PackageSpec(path=$(repr(fixture_path))),
        ])
        Pkg.precompile(; strict=true)
        """
        setup_command = `$(Base.julia_cmd()) --startup-file=no -e $setup`
        run(addenv(setup_command, "JULIA_PKG_PRECOMPILE_AUTO" => "0"))
        verification = """
        using OraCLI
        using PrecompileProbe
        @assert CliDef(PrecompileProbe.Options) === clidef(PrecompileProbe.Options)
        options = parse_cli(PrecompileProbe.Options, String[])
        @assert options.first == options.second == "final"
        @assert CliDef(options) === clidef(PrecompileProbe.Options)
        child = parse_cli(PrecompileProbe.Options, ["child", "--text=--help"])
        @assert child.subcommand_args.text == "--help"
        println("precompile-regression-ok")
        """
        command = `$(Base.julia_cmd()) --startup-file=no --project=$directory -e $verification`
        @test occursin("precompile-regression-ok", read(command, String))
    end
end
