# Runtime Guide

## Inspect metadata

`clidef(CommandType)` returns a `CliDef` for an Oracli-generated type.
`CliDef` contains `args`, `subcommands`, command text, `relations`, `arg_groups`,
and root-only `julia_args`. `ArgDef` describes a business field;
`JuliaLaunchOption` describes a pre-Julia option and does not represent a parsed
business value. Treat registered definitions as read-only because mutating them
does not regenerate parser code.

You can construct standalone definitions for rendering tools:

```@example runtime
using Oracli
definition = CliDef(
    cmd_name="report",
    description="Generate a report.",
    args=[ArgDef(kind=AK_FLAG, name=:verbose, T=Bool,
        flags=["--verbose"], help="Report progress")]
)
print(render_help(definition))
```

## Customize help

```julia
help = HelpTemplateOptions(style=HELP_COLORED, wrap_width=96)
template = build_help_template(help)
text = render_help(definition; template, context=stdout)
```

`HelpTemplateOptions` combines a style, `HelpTheme`, `HelpFormatOptions`, and
optional overrides. Passing `template` uses that template unchanged. A custom
`ArgHelpTemplate` supplies all eight section callbacks, each writing to
`(io, def, path)`.

`render_help` returns text instead of printing it. Its `context` supplies display
size and IO properties to section buffers. Positive widths are fixed; automatic
width uses that context, falling back to 80. Dynamic colored rendering explicitly
inserts ANSI sequences; the application decides whether to select colored style.

## Execute a command

`parse_cli(CommandType, args)` returns typed options or throws `ArgParseError`
or `ArgHelpRequested`. `run_cli` handles those exceptions and returns 0 or 2;
other errors remain exceptions. With custom output streams, pass `help_io` to
`parse_cli` and `io` to `run_cli` consistently.

`run_app(handler, CommandType, args; loader=nothing)` handles exact root help
before normal parsing. The optional loader runs only after parsing succeeds;
the handler then uses `Base.invokelatest` to access newly loaded methods. Keep
business dependencies out of schema construction to benefit from this separation.

## Generate assets

`generate_static_help` returns Julia source containing a string constant.
`generate_app` writes entry/help assets and an optional launcher. Static assets
use a deterministic 80-column context unless configured otherwise; they are not
reflowed later. The app generator creates plain and styled variants from the same
rendering, choosing plain output on redirection or when `NO_COLOR` is nonempty.
Root and subcommand pages are generated automatically. A recognized
`cli subcommand -h` selects the subcommand page before Julia starts. Scanning
skips declared option values and stops at `--`; short clusters and attached
values are not help triggers. Bare subcommands, version requests, help before
a subcommand, and ambiguous root routing retain Julia-side handling.

In `launcher_language=:C` mode, `generate_app` compiles the executable using
`compiler=nothing`, an executable path, or a `Cmd`. Native mode uses Bash or a
Windows batch/PowerShell pair. Launch options replace declaration defaults,
preserve business values, and stop scanning at `--` or a subcommand. Generated
paths reference the selected Julia and active application project; these assets
are not a self-contained or relocatable Julia distribution.

`precompile` accepts a trusted script path executed during generation with
startup files disabled. It does not produce a sysimage or persist ordinary JIT
compilation automatically. The Oracli launcher tutorial contains the complete
build contract and examples.

For a build driver, use `using Pkg; Pkg.precompile(; strict=true)` after preparing
dependencies. Define persistent representative workloads inside the owning
application/backend packages (for example with PrecompileTools), not only in the
external script. A successful script alone does not guarantee cache coverage.
Julia reuses valid accessible package caches on import; a changed depot, Julia
version, dependency graph, preferences, or compilation flags can prevent reuse.
The launcher inherits the runtime depot environment and does not bundle caches.
Measure fresh-process business invocations, not just static help or repeated calls
within one Julia session. `generate_app` reports each enabled build stage with
standard `@info` messages, including workload execution and C compilation.

## Other schema consumers

`generate_completion` supports Bash, Zsh, and Fish name-completion snippets.
`generate_default_config` produces a TOML template, and `save_default_config`
writes it with overwrite protection. `load_config_file` reads TOML;
`merge_cli_sources` is a compatibility adapter that returns canonical root argv.
Generated parsers instead merge values directly by field, preserving provenance and
boundaries. See [Sources and Relations](sources.md) for nested subcommand tables,
positionals, effective presence, and explicit environment isolation.


## Metadata after precompilation

`clidef(T)`, `CliDef(T)`, and `CliDef(instance)` use the same generated method.
Metadata and parse plans are constant bindings serialized with the application package.
Generated commands no longer register themselves by mutating `CLIDEFREGISTRY`; that
export remains only as a fallback for legacy manually registered types.
