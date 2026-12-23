# OraCLI: AI Coding Reference

Julia >=1.11. `using OraCLI` imports the unified DSL, runtime, and validator API.
OracliRuntime is no longer separately published; migrate imports to OraCLI.
Parse into typed fields, not dictionaries. Keep expensive imports outside schemas.

## Minimal application

```julia
module MyTool
using OraCLI
@CMD_MAIN Options begin
    @CMD_USAGE "mytool [OPTIONS] INPUT"
    @CMD_DESC "Process a dataset."
    @CMD_VERSION "1.0.0"
    @CMD_AUTOHELP
    @ARG_OPT Int attempts "-n" "--attempts" default=3 help="Maximum attempts"
    @ARG_FLAG verbose "-v" "--verbose"
    @POS_REQ String input
    @ARG_TEST attempts vfun=V_num_positive()
end
handle(options) = println(options.input, ": ", options.attempts)
main(args) = run_app(handle, Options, args)
end
```

Script: `exit(MyTool.main(ARGS))`. Package: `src/MyTool.jl`, OraCLI dependency,
`main(args)` binding. Parse directly: `parse_cli(MyTool.Options, ["-n", "5", "data.csv"])`.

## Declarations

Only DSL macros inside `@CMD_MAIN Name begin ... end` / `@CMD_SUB` blocks.
Helpers/imports belong outside. Flags/help are string literals; names are identifiers.

| Syntax | Field/behavior |
|---|---|
| `@ARG_REQ Int port "-p" "--port"` | Required `Int` |
| `@ARG_OPT Int port "--port" default=8080` | `Union{Int,Nothing}`, value defaults to 8080 |
| `@ARG_OPT String config "--config"` | `Union{String,Nothing}` |
| `@ARG_FLAG verbose "-v"` | `Bool`, default false |
| `@ARG_COUNT verbosity "-v"` | `Int` occurrence count |
| `@ARG_MULTI String tag "--tag"` | `Vector{String}`, repeat flag/value pairs |
| `@POS_REQ String input` | Required positional |
| `@POS_OPT String output default="out.txt"` | Optional positional |
| `@POS_REST String files` | Remaining positionals, vector |
| `@ARG_GROUP "Inputs" input config` | Help-only business grouping |

- Common keywords: `help="..."`, `help_name="PATH"`. Optional business arguments:
  `env="KEY"`, `default=...`, `fallback=other_name` (used when still `nothing`).
- Unique aliases per scope. Single-value business options reject repetitions.
  Required positionals precede optional ones; one rest positional, last. `--` ends options.
- Metadata: `@CMD_USAGE`, `@CMD_DESC`, `@CMD_EPILOG`, `@CMD_VERSION` take a string.
  `-h`/`--help` is built in; `@CMD_AUTOHELP` adds empty-input help.
  `@ALLOW_EXTRA` relaxes rejection, not collects extras.
- No `@ARG_DEF`, `@POS_DEF`, `@app`, or `@cli` macros.

Subcommand inside root:
```julia
@CMD_SUB "inspect" "Inspect a file" begin
    @ARG_FLAG summary "--summary"
    @POS_REQ String path
end
```
Result: `options.subcommand == "inspect"`; fields in `options.subcommand_args::NamedTuple`.
Without a subcommand, both fields are `nothing`. Put root options before subcommands.

## Validation and sources

```julia
@ARG_TEST port vfun=V_num_range(1, 65535)
@ARG_TEST port vfun=(value -> value > 0) vmsg="Must be positive"
@ARG_STREAM files vfun=V_file_readable()
@ARGREL_DEPENDS upload any(force, dryrun)
@ARGREL_CONFLICTS json yaml
```

- TEST checks scalar values or streaming elements; STREAM requires a streaming field.
  Optional `nothing` values are skipped. All fallback chains resolve before validation.
- Compose validators: `V_AND`, `V_OR`, `V_NOT`. Custom:
  `ValidatorSpec("positive", "Must be positive", value -> value > 0)`.
  Invoke with `validator_fn(spec)(value)`, not `spec(value)`.
- Families: `V_num_*`, `V_any_*`, `V_str_*`, `V_path_*`, `V_file_*`, `V_dir_*`,
  `V_cmd_*`, `V_bioidx_*`. Look up exact signatures; do not invent constructors.
- Presence relations also include `@ARGREL_ATMOSTONE`, `@ARGREL_ATLEASTONE`,
  `@ARGREL_ONLYONE`, `@ARGREL_ALLORNONE names...`. Reference business option names;
  `all/any/not` are relation expressions, not value predicates.
- `parse_cli(T, args; config=Dict(...), config_file="settings.toml", env=ENV)`:
  fields resolve CLI > config > declared env > default > fallback; file overrides dictionary.
  Subcommands use nested config tables keyed by command name and share the explicit env.
  Empty `env` isolates process ENV. Positionals fill unoccupied slots; sources never
  become synthetic argv tokens. True flags/positive counts/nonempty supplied values
  count for relations; defaults and fallback do not. Fallback declaration order is irrelevant.

## Entry and help

- `parse_cli(T, args)` returns `T`; throws `ArgParseError` / `ArgHelpRequested`.
- `run_app(handler, T, args; loader=nothing)` returns 0 on success/help, 2 on input
  errors; unexpected exceptions propagate. Handler return values are ignored.
- Defer imports: `load_backend() = (@eval using MyBackend; nothing)`; pass as loader.
  Loader runs after successful parsing, followed by latest-world handler dispatch.
  Exact root help bypasses parsing, sources, validators, loader, and handler.
- `run_cli(() -> work())` supplies the same error/status boundary without a parser.
- `clidef(T)` is metadata; do not mutate it to alter generated parsing.
- `help = HelpTemplateOptions(style=HELP_COLORED, wrap_width=100)`;
  `render_help(clidef(T); template=build_help_template(help), context=stdout)` returns text.
  Dynamic automatic width uses output context; positive explicit width wins.
  Custom output: `run_app(...; io=destination)`; when nesting wrappers manually,
  pass both `run_cli(...; io=destination)` and `parse_cli(...; help_io=destination)`.

## Launchers and Julia threads

Root-only declarations (no business fields):
```julia
@ARG_JULIA OPT jobs "-j" "--jobs" julia_arg="--threads" default=4 help="Julia threads"
@ARG_JULIA FLAG clean "--clean" julia_arg="--startup-file=no" default=false
```

Activate the application project, import its package, then build:
```julia
generate_app(MyTool.Options; name="mytool", output="bin",
    launcher_language=:C, compiler="clang", static_help=true,
    help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=80))
```

- C mode compiles an executable. `compiler`: executable path or `Cmd`, e.g. `zig cc`.
  Default `:native`: Bash / Windows batch+PowerShell; omit compiler. Prefer C for exact Windows argv.
- Requires importable package with `main(args)` returning status or `nothing`.
  `app_module` defaults to the type's parent module; `Main` is invalid.
- `mytool -j 8 input` / `--jobs=8` sets Julia threads before startup. Last explicit
  value replaces default. No launch short bundles/attached values. `--`/subcommand
  stops launch scanning. Julia validates startup values. FLAG defaults: Bool/nothing.
- Launch declarations exclude validators, groups, relations, env/fallback, subcommands.
  Direct Julia parsing warns and ignores them; no thread changes after startup.
- Standalone `-h`/`--help` skips Julia startup for root or recognized subcommands (`cli sub -h`), including mixed arguments. Stop at `--`; skip declared option values. Clusters/attached values do not trigger help. Bare subcommands, version requests, help before a subcommand, and ambiguous root routing fall back to Julia. Empty root help requires auto-help.
  Width is fixed (default 80); redirection, nonempty `NO_COLOR`, `TERM=dumb` use plain
  assets; eligible terminals use styled assets. No dynamic reflow/multiple widths.
- `static_help=false` starts Julia for help. `startup_launcher=false` omits launcher.
  `force=true` allows replacement. Assets bind absolute Julia/project paths; not relocatable.
- `precompile="precompile.jl"` executes a trusted build workload; no sysimage or
  automatic persistence of arbitrary JIT compilation.
- `generate_static_help(T)` returns Julia source for a string constant;
  `run_app(...; static_help=STRING)` skips rendering, not Julia startup.

## Utilities and tests

`generate_completion(T; shell=:bash, prog="mytool")`: Bash/Zsh/Fish source.
`generate_default_config(T)`: TOML; `save_default_config("defaults.toml", T)`: write.
Pkg Apps may call `run_app` through ordinary `@main`, but do not translate OraCLI launch aliases.
Test typed fields, rejection, subcommands, help without backend load, and actual
launcher threads/argv/exit codes. Details: `docs/src/man/`, `docs/src/lib/public.md`.

## Implementation map and maintenance rules

- `src/Compiler`: DSL validation and hygienic generated field parsers. Use the
  argument-binding map and `gensym`; never emit user fields into fixed internal locals.
- `src/Runtime`: constant schema plans, one lexical scan, per-call state, entry wrappers.
  Preserve attached-value boundaries and never mutate the caller's argv.
- `src/Sources`: direct field resolution. Precedence is CLI > config > env > default
  > fallback. Do not convert config/env back into tokens in the generated parser.
- `src/Help`: rendering and immutable build assets; `src/Launchers`: build backends.
- `src/Validators`: descriptors, composition, and all built-in families.
- `src/Utils`: shared scalar/text helpers and completion. It is a separate directory,
  not a separately released package or public submodule.
- `clidef` methods are authoritative. `CliDef(T)` delegates to them. Do not restore
  generated registration into `CLIDEFREGISTRY`; precompiled applications must work
  after restarting Julia without replaying cross-module mutations.
- Keep `subcommand` and `subcommand_args` reserved for framework result fields.
- Follow `.JuliaFormatter.toml` / Julia BlueStyle. Public docstrings must document
  inputs, outputs, side effects, errors, and platform boundaries, not just a summary.

From the package root:

```sh
julia --project -e 'using Pkg; Pkg.test()'
julia --project=tools -e 'using Pkg; Pkg.instantiate()'
julia --project=tools tools/format.jl --check
julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
DOCS_FORMAT=html julia --project=docs docs/make.jl
```

See `examples/PrecompiledCLI` for application-owned workloads and `benchmark/run.jl`
for separate fresh-process and warmed-parser measurements. C/native launchers remain
supported; sysimage and trimming/AOT are optional external/future workflows, not
new `generate_app` keyword values. Add validator families using the checklist in
`docs/src/man/validators.md` and keep `docs/src/man/validator_catalogue.md` current.
