# Cheat Sheet

All declarations below belong inside `@CMD_MAIN Name begin ... end`, or inside
a `@CMD_SUB` block where supported. Types and names are Julia expressions and
identifiers; flag spellings and help strings are string literals.

## Command structure

| Declaration | Purpose |
|:--|:--|
| `@CMD_MAIN Options begin ... end` | Define a typed root parser |
| `@CMD_SUB "inspect" "Inspect inputs" begin ... end` | Define a subcommand |
| `@CMD_USAGE "tool [OPTIONS] INPUT"` | Supply usage text |
| `@CMD_DESC "Description"` | Supply a description |
| `@CMD_EPILOG "Examples and notes"` | Supply closing text |
| `@CMD_VERSION "1.0.0"` | Enable version output |
| `@CMD_AUTOHELP` | Show help for empty input in this scope |
| `@ALLOW_EXTRA` | Relax unexpected-input rejection in this scope |
| `@ARG_GROUP "Input" input format` | Group declared business arguments in help |

## Arguments

| Declaration | Parsed field |
|:--|:--|
| `@ARG_REQ Int port "-p" "--port"` | Required `Int` |
| `@ARG_OPT Int port "--port" default=8080` | `Int`, default 8080 |
| `@ARG_OPT String config "--config"` | `Union{String,Nothing}` |
| `@ARG_FLAG verbose "-v" "--verbose"` | `Bool` |
| `@ARG_COUNT verbosity "-v"` | `Int`, number of occurrences |
| `@ARG_MULTI String tag "--tag"` | `Vector{String}` |
| `@POS_REQ String input` | Required `String` |
| `@POS_OPT String output` | `Union{String,Nothing}` |
| `@POS_REST String files` | `Vector{String}` |
| `@ARG_JULIA OPT jobs "-j" "--jobs" julia_arg="--threads" default=4` | Launcher-only; no business field |
| `@ARG_JULIA FLAG clean "--clean" julia_arg="--startup-file=no" default=false` | Launcher-only switch |

Use `help="..."` for descriptions and `help_name="PATH"` for display names.
Optional business arguments support `env="NAME"`, `default=...`, and
`fallback=other_name`. See [Sources and Relations](sources.md) for source rules.
Launch declarations support `default`, `help`, `help_name`, and `julia_arg`, but
not business validators, environment sources, groups, relations, or subcommands.

## Validation and relations

```julia
@ARG_TEST port vfun=V_num_range(1, 65535)
@ARG_STREAM files vfun=V_file_readable()
@ARG_TEST port vfun=(value -> value > 0) vmsg="Port must be positive"
@ARGREL_DEPENDS upload any(force, dryrun)
@ARGREL_CONFLICTS json yaml
@ARGREL_ATMOSTONE json yaml
@ARGREL_ATLEASTONE json yaml
@ARGREL_ONLYONE json yaml
@ARGREL_ALLORNONE certificate key
```

Compose predicates with `V_AND`, `V_OR`, `V_NOT`. Compose presence expressions
with `all(...)`, `any(...)`, `not(...)` inside relation declarations. These are
different mechanisms: one examines values; the other examines supplied arguments.

## Runtime and build functions

```julia
options = parse_cli(Options, args)
status = run_app(handler, Options, args; loader=nothing)
definition = clidef(Options)
text = render_help(definition; context=stdout)
help = HelpTemplateOptions(style=HELP_COLORED, wrap_width=100)
template = build_help_template(help)
source = generate_static_help(Options; help=help)
files = generate_app(Options; name="tool", app_module="MyTool")
files = generate_app(Options; name="tool", app_module="MyTool",
    launcher_language=:C, compiler="clang", help=help)
completion = generate_completion(Options; shell=:bash, prog="tool")
config_text = generate_default_config(Options)
save_default_config("defaults.toml", Options)
```

`generate_static_help` returns source text; `generate_app` writes assets and,
in C mode, compiles the executable. `help` is a configuration object, not a Bool.
`static_help` on `generate_app` is a Bool; `static_help` on `run_app` is a string
or `nothing`.
