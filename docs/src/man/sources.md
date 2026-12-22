# Sources and Relations

## Optional values

An optional declaration without a default represents omission with `nothing`.
Optional fields have type `Union{T,Nothing}` even with a default; the default is
converted to `T` when selected during parsing. Use deterministic, inexpensive defaults when the same schema will
also be used to generate release help or configuration files.

```@example sources
using Oracli
@CMD_MAIN SourceOptions begin
    @ARG_OPT Int port "--port" env="MYTOOL_PORT" default=8080
    @ARG_OPT String primary "--primary"
    @ARG_OPT String backup "--backup" fallback=primary
end
options = parse_cli(SourceOptions, ["--primary", "data.csv"];
    config=Dict("port" => 9000))
(options.port, options.primary, options.backup)
```

`fallback=primary` copies the available value of another declared argument when
the target is still `nothing`. It does not override an explicit value or a
non-`nothing` default. Keep fallback dependencies acyclic and type-compatible.
Dependencies resolve in topological order, not declaration order. Every fallback
finishes before any validator checks a final value; cycles fail during macro expansion.

## Field source precedence

For root and subcommand business arguments, the normal precedence is:

1. An option explicitly present in argv.
2. A matching configuration value.
3. The environment key explicitly declared through `env="..."`.
4. The declaration's default, or `nothing` for an omitted optional argument.
5. For an optional value still equal to `nothing`, its declared fallback.

`config` accepts string or symbol argument names, not flag spellings. If both a
dictionary and `config_file` are supplied, the TOML file overwrites matching
dictionary entries before option merging. The caller's dictionary is copied.

```julia
options = parse_cli(SourceOptions, ARGS;
    config=Dict("port" => 9000),
    config_file="settings.toml",
    env=ENV
)
```

`load_config_file` accepts TOML files. Sources are merged directly by field, not
translated into tokens. Scalar strings use the same type conversion as argv;
already typed values are retained or converted to the declared type. A multi-option
accepts a source vector or a single scalar. Counts must be nonnegative integers.
Every selected value still passes through the normal validators.

## Source boundaries

Subcommands use nested dictionaries/TOML tables keyed by the command name:

```toml
port = 9000
[inspect]
format = "json"
```

Here `port` is a root argument and `format` belongs to `inspect`. The same shape
can be supplied as `Dict("inspect" => Dict("format" => "json"))`. The legacy dotted
`"inspect.version"` override remains supported for version output only; other dotted
keys do not replace nested tables. Root and child share the explicitly supplied `env`
and `allow_empty_option_value` policy.

CLI positionals fill declared slots first. Configuration/environment values fill only
unoccupied slots, and a nonempty CLI rest positional replaces its whole source vector.
No delimiter is appended to the caller's argv. After a standalone `--`, all remaining
tokens are positional data. Attached values such as `--text=--help` or `--text=--`
remain literal option values and never become help requests or delimiters.

The `env` dictionary is authoritative: `env=Dict()` disables process-environment
fallback, while the default `env=ENV` reads the process environment. Malformed TOML
and filesystem errors may remain ordinary exceptions. An empty option string requires
`allow_empty_option_value=true`, including when supplied through a source.

Launcher-only Julia options have a separate source policy: explicit launch
values replace build-time defaults; otherwise Julia's own defaults/environment
apply. They are never read from the business config dictionary.

## Presence relations

Relations express combinations of supplied business options, not predicates on
their values:

| Macro | Rule |
|:--|:--|
| `@ARGREL_DEPENDS lhs rhs` | If `lhs` holds, `rhs` must hold |
| `@ARGREL_CONFLICTS lhs rhs` | Both expressions must not hold together |
| `@ARGREL_ATMOSTONE names...` | Zero or one member is supplied |
| `@ARGREL_ATLEASTONE names...` | One or more members are supplied |
| `@ARGREL_ONLYONE names...` | Exactly one member is supplied |
| `@ARGREL_ALLORNONE names...` | Either every member or no member is supplied |

```@example relations
using Oracli
@CMD_MAIN UploadOptions begin
    @ARG_FLAG upload "--upload"
    @ARG_FLAG force "--force"
    @ARG_FLAG dryrun "--dry-run"
    @ARGREL_DEPENDS upload any(force, dryrun) help="Upload requires force or dry-run"
    @ARGREL_ATMOSTONE force dryrun
end
parse_cli(UploadOptions, ["--upload", "--dry-run"]).dryrun
```

Use `all(...)`, `any(...)`, and `not(...)` to combine presence expressions where
accepted. These calls belong to the relation DSL, not to arbitrary Julia code.
Members refer to declared names, not `"--flag"` strings. Config/environment values
can count as supplied; presence is not exclusively a record of what a human typed.
Supplied scalar values count as present; flags count when true, counters when positive,
and multi-options when nonempty. Defaults and fallback values do not create presence.

Use `@ARG_TEST` for a rule such as a positive port number. Use a relation for a
rule such as mutually exclusive output formats. Julia launch declarations cannot
participate in either business mechanism.
