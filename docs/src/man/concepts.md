# Design and Core Concepts

## From declaration to execution

`@CMD_MAIN` reads a restricted block of DSL macros. It generates a result
`struct`, a constructor accepting argument tokens, and a `clidef` method. The
generated constructor delegates scanning and source resolution to a constant parse
plan, then performs typed conversion, dependency-ordered fallback, and validation.
All shared runtime operations live inside OraCLI; no separate runtime package is loaded.

There are three useful layers:

| Layer | Main objects | Responsibility |
|:--|:--|:--|
| Declaration | `@CMD_MAIN`, argument macros | Define names, types, flags, rules |
| Runtime | `parse_cli`, `run_app`, `CliDef` | Parse, report help/errors, call business code |
| Packaging | `generate_app`, `generate_static_help` | Freeze assets and generate process launchers |

Build tools execute during packaging. Their compiler, shell-template, or help
generation work does not run when an already generated C launcher prints help.

## The parsed command object

Each business argument becomes a field. Optional arguments without defaults
use `Union{T,Nothing}`, including declarations with defaults; required arguments
use their declared type. A successfully applied default produces a value of `T`. Repeated and rest arguments become vectors.

Every root result also has `subcommand` and `subcommand_args`. Without a selected
subcommand, both are `nothing`. With one selected, `subcommand` is its string
name and `subcommand_args` is a `NamedTuple` of that subcommand's fields.
Launch-only declarations never add fields to this result.

## `CliDef`: the interface model

Obtain metadata with `clidef(Options)`, `clidef(options)`, or `CliDef(Options)`.
Important fields are:

| Field | Meaning |
|:--|:--|
| `cmd_name`, `usage`, `description`, `epilog`, `version` | Command identity and help content |
| `args::Vector{ArgDef}` | Business argument definitions |
| `subcommands::Vector{SubcommandDef}` | Subcommand metadata |
| `relations`, `arg_groups` | Presence constraints and help grouping |
| `julia_args::Vector{JuliaLaunchOption}` | Root startup-option declarations |
| `auto_help`, `allow_extra` | Command-scope behavior switches |

An `ArgDef` records its `kind`, `name`, `T`, aliases in `flags`, default,
description, display name, and optional source metadata. `ArgKind` distinguishes
flags, counters, single/multiple options, and the three positional forms.
`JuliaLaunchOption` records mode, name, aliases, target Julia option, default,
and help metadata without a business value type.

Treat the metadata returned by `clidef` as read-only. Some contained collections
are mutable, but mutating help metadata does not regenerate the parser. Construct
a separate `CliDef` for specialized rendering tools instead of trying to patch
a live command by editing its schema.

## `ArgHelpTemplate`: section callbacks

An `ArgHelpTemplate` holds callbacks named `header`, `section_usage`,
`section_version`, `section_description`, `section_positionals`,
`section_options`, `section_subcommands`, and `section_epilog`. Each callback
accepts `(io, def, path)` and writes its section. Returning a string alone is not
enough; the callback must print it.

`render_help` captures those sections in order and returns one string. It passes
the destination's display-size context to the capture buffers. A template is a
rendering policy, not a parsed result or terminal object. See
[Help, Templates, and Styling](help.md) for customization.

## Exceptions and application boundaries

`ArgParseError` carries a human-readable error message. `ArgHelpRequested`
carries metadata and a command path, or an already rendered message. `parse_cli`
does not print or exit. `run_cli` and `run_app` convert these exceptions into
output and status codes. Unexpected exceptions remain exceptions rather than
being disguised as input mistakes.
