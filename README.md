<p align="center">
  <img src="assets/logo.svg" alt="OraCLI.jl logo" width="256" height="256">
</p>

# OraCLI.jl

[![Docs dev][docs-img]](https://songtaogui.github.io/OraCLI.jl/dev/) [![Documentation][documentation-img]](https://github.com/songtaogui/OraCLI.jl/actions/workflows/Documentation.yml)

[![CI][ci-img]](https://github.com/songtaogui/OraCLI.jl/actions/workflows/CI.yml) [![Coverage][coverage-img]](https://codecov.io/gh/songtaogui/OraCLI.jl)

[![Version][version-img]](Project.toml) [![License MIT][license-img]](License) [![Lifecycle Stable][lifecycle-img]](https://www.tidyverse.org/lifecycle/)

[docs-img]: https://img.shields.io/badge/docs-dev-informational?style=for-the-badge&logo=Read%20The%20Docs&logoColor=white&labelColor=black
[documentation-img]: https://img.shields.io/github/actions/workflow/status/songtaogui/OraCLI.jl/Documentation.yml?branch=master&style=for-the-badge&label=documentation&logo=Read%20The%20Docs&logoColor=white&labelColor=black
[ci-img]: https://img.shields.io/github/actions/workflow/status/songtaogui/OraCLI.jl/CI.yml?branch=master&style=for-the-badge&label=CI&logo=Julia&logoColor=white&labelColor=darkgreen&color=C7E9C0
[coverage-img]: https://img.shields.io/codecov/c/github/songtaogui/OraCLI.jl/master?style=for-the-badge&logo=Codecov&logoColor=C7E9C0&labelColor=darkgreen&color=C7E9C0
[version-img]: https://img.shields.io/badge/version-1.0.0-blue?style=for-the-badge&logo=Julia&logoColor=white&labelColor=black
[license-img]: https://img.shields.io/badge/license-MIT-purple?style=for-the-badge&logo=coursera&labelColor=purple&color=EFEDF5
[lifecycle-img]: https://img.shields.io/badge/lifecycle-stable-EFEDF5?style=for-the-badge&logo=stagetimer&logoColor=white&labelColor=6A51A3

A macro-based, strongly typed CLI framework for Julia. Define arguments once,
then reuse their schema for parsing, validation, help, completion, configuration
templates, and application launchers.

OraCLI is a single package containing the declaration compiler, runtime, help system,
source handling, validators, launchers, and utilities. The former OracliRuntime
implementation is included here; its separate repository is no longer published.
Migrate existing applications to `using OraCLI`. The design is inspired by
[ArgMacros.jl](https://github.com/zachmatson/ArgMacros.jl).

## Documentation

- [Get Started](docs/src/man/getstarted.md)
- [Cheat Sheet](docs/src/man/cheatsheet.md)
- [Tutorial and Core Concepts](docs/src/index.md)
- [Help, Templates, and Styling](docs/src/man/help.md)
- [Runtime Guide](docs/src/man/runtime.md)
- [Validation](docs/src/man/validation.md)
- [Building Validators](docs/src/man/validators.md)
- [Validator Catalogue](docs/src/man/validator_catalogue.md)
- [Architecture and Migration](docs/src/man/architecture.md)
- [Building Launchers](docs/src/man/launchers.md)
- [API Index](docs/src/lib/public.md)
- [Contributing](CONTRIBUTING.md) and [AI-assisted development disclosure](AI_USAGE.md)

The online manual is organized for Documenter and DocumenterVitepress.
See [documentation build instructions](docs/README.md).

## Contributions and AI assistance

OraCLI is authored and maintained by Songtao Gui. ChatGPT and Codex assisted with
design discussions, review, implementation, tests, documentation, and automation.
Human maintainers remain responsible for review and releases. See [AI_USAGE.md](AI_USAGE.md)
for scope and limitations, and [AGENTS.md](AGENTS.md) for repository agent instructions.
OraCLI is distributed under the [MIT license](License).

## Features

- Typed required/optional options, boolean flags, counters, and repeated values.
- Required/optional/rest positionals and subcommand-specific results.
- Composable value validators and presence-based argument relations.
- Field-level configuration/environment sources, including nested subcommand tables.
- Dependency-ordered optional-value fallback and isolated explicit environments.
- Help grouping, custom templates/themes, and destination-aware dynamic width.
- Early root help and optional deferred business loading.
- Native or compiled C launchers with user-facing Julia startup aliases.
- Fixed-width static help with plain/styled assets and terminal color selection.
- Bash, Zsh, and Fish completion snippets.

## Install

Requires Julia 1.11 or later:

```julia
using Pkg
Pkg.add(url="https://github.com/songtaogui/OraCLI.jl")

# Or if registered:
Pkg.add("OraCLI")
```

## Define and parse a command

```julia
using OraCLI

@CMD_MAIN ToolOptions begin
    @CMD_USAGE "mytool [OPTIONS] INPUT"
    @CMD_DESC "Process a dataset."
    @CMD_VERSION "1.0.0"
    @CMD_AUTOHELP

    @ARG_OPT Int attempts "-n" "--attempts" default=3 help="Maximum attempts"
    @ARG_FLAG verbose "-v" "--verbose" help="Report progress"
    @ARG_MULTI String tag "--tag" help="Attach a tag"
    @POS_REQ String input help="Input dataset"
    @ARG_TEST attempts vfun=V_num_positive()
end

options = parse_cli(ToolOptions, ["--attempts", "5", "--verbose", "data.csv"])
options.attempts == 5
options.verbose == true
options.input == "data.csv"
```

The result is a concrete Julia object with named fields. `parse_cli` throws
`ArgParseError` for invalid input and `ArgHelpRequested` for help/version output;
it does not print or exit.

## Add a help-aware application entry

```julia
handle(options) = println("Processing ", options.input)
main(args) = run_app(handle, ToolOptions, args)
```

Use `exit(main(ARGS))` in a standalone script. `run_app` returns 0 on success/help
and 2 on argument errors. Exact root help and eligible empty invocation bypass
parsing, sources, validators, and business callbacks.

For expensive application dependencies, pass `loader=load_backend` to `run_app`
and move those imports into the loader. See
[Application Entry Points](docs/src/man/entrypoints.md).

## Configure Julia before startup

Declare launcher-only options inside the root command:

```julia
@ARG_JULIA OPT jobs "-j" "--jobs" julia_arg="--threads" default=4 help="Julia threads"
@ARG_JULIA FLAG clean "--clean" julia_arg="--startup-file=no" default=false
```

These declarations do not add business fields. In an importable application
package exposing `main(args)`, build from the active application project:

```julia
generate_app(MyTool.ToolOptions;
    name="mytool",
    launcher_language=:C,
    compiler="clang",
    help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=80)
)
```

This compiles `bin/mytool` or `bin/mytool.exe`. Users can invoke
`mytool --jobs 8 input.csv`; the launcher supplies `--threads 8` before the Julia
entry script. Explicit values replace launch defaults, and repeated launch
options use the last value. Julia validates its startup settings.

The default `launcher_language=:native` requires no compiler and emits Bash on
Unix or a batch/PowerShell pair on Windows. Prefer C for lower launcher overhead
and exact Windows argument forwarding. The `compiler` keyword accepts an
executable path or a `Cmd`, such as ``compiler=`zig cc` ``.

By default, standalone root or subcommand help tokens (such as `cli inspect -h`) print prebuilt assets without starting
Julia. Static layout is fixed at generation time; redirected output and
`NO_COLOR` select plain help. Set `static_help=false` for dynamic Julia-rendered
help. These launchers reference a Julia executable and application project;
they are not bundled or relocatable Julia distributions.

## Architecture and development

The implementation is organized into `src/Compiler`, `src/Runtime`, `src/Help`,
`src/Sources`, `src/Validators`, `src/Launchers`, and a separate `src/Utils` directory.
These are maintenance layers within one public module. Parsing uses cached plans and
field-level source resolution; fallback chains resolve before validation. See
[Architecture and Migration](docs/src/man/architecture.md) for compatibility notes.

From the package root, run `julia --project -e 'using Pkg; Pkg.test()'`. The tests include
an application package precompiled and reloaded in a fresh process. Formatting follows
Julia BlueStyle via `.JuliaFormatter.toml`; install `tools` dependencies and run
`julia --project=tools tools/format.jl` (or add `--check` for a read-only check).

[Performance and Precompilation](docs/src/man/performance.md) explains the runnable
`examples/PrecompiledCLI` workload and `benchmark/run.jl`. Package workloads improve
first execution but do not eliminate Julia startup; retain static launchers when
very cheap help output or pre-startup Julia aliases are important.
