# Get Started

## Install

Install the unified package (Julia 1.11 or later):

```julia
using Pkg
Pkg.add(url="https://github.com/songtaogui/OraCLI.jl")
```

For a local checkout, develop only OraCLI:

```julia
Pkg.develop(path="/path/to/OraCLI")
```

## Define a command

The following example is complete and can be run in a Julia session:

```@example getting_started
using OraCLI

@CMD_MAIN CopyOptions begin
    @CMD_USAGE "copytool [OPTIONS] INPUT"
    @CMD_DESC "Copy a dataset with a configurable number of attempts."
    @CMD_VERSION "1.0.0"
    @CMD_AUTOHELP

    @ARG_OPT Int attempts "-n" "--attempts" default=3 help="Maximum attempts"
    @ARG_FLAG verbose "-v" "--verbose" help="Report progress"
    @POS_REQ String input help="Input dataset"
    @ARG_TEST attempts vfun=V_num_positive()
end

options = parse_cli(CopyOptions, ["--attempts", "5", "--verbose", "data.csv"])
(options.attempts, options.verbose, options.input)
```

`CopyOptions` is a concrete Julia type. Access options through fields, not string
keys. A conversion or validation failure throws `ArgParseError`. A help request
throws `ArgHelpRequested`; it is not an ordinary parsed result.

## Add an entry point

```julia
function perform_copy(options)
    println("Processing ", options.input, " with ", options.attempts, " attempts")
end

main(args) = run_app(perform_copy, CopyOptions, args)
```

In a standalone `cli.jl` script, call `exit(main(ARGS))`. For a package, export
`main` if desired and let a generated entry script call it. `run_app` returns
`0` for success/help and `2` for argument errors. It does not terminate Julia.

```text
julia --project=. cli.jl --help
julia --project=. cli.jl --attempts 5 data.csv
```

`@CMD_AUTOHELP` makes empty invocation show help. Without it, empty input is
parsed normally and may either succeed or report a missing required argument.

## Keep expensive imports out of help

Use a lightweight schema module and load the processing implementation only
after parsing succeeds:

```julia
load_backend() = (@eval using MyProcessingBackend; nothing)
handle(options) = MyProcessingBackend.process(options.input)
main(args) = run_app(handle, CopyOptions, args; loader=load_backend)
```

`MyProcessingBackend` is your own dependency, not an OraCLI package. The loader
does not run on help or argument errors. With a loader, `run_app` invokes the
handler through `Base.invokelatest` so newly loaded methods are visible.

## Generate an executable command

Inside an application package named `CopyTool`, after defining `CopyOptions` and
`main`, build from the application's activated project:

```julia
using CopyTool
generate_app(CopyTool.CopyOptions; name="copytool", output="bin")
```

Run `./bin/copytool --help` on Unix or `.\bin\copytool.bat --help` on Windows.
The default static help path reads a prebuilt asset without starting Julia.
See [Building Launchers](launchers.md) before distributing generated files.
