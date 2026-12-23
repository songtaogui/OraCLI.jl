# Architecture and Migration

## One package, seven source layers

OraCLI owns the complete implementation. These are source directories within the
`OraCLI` module, not seven independently versioned packages or public submodules:

```text
src/
├── OraCLI.jl
├── Compiler/
├── Runtime/
├── Help/
├── Sources/
├── Validators/
├── Launchers/
└── Utils/
```

| Layer | Responsibility | Maintenance boundary |
|:--|:--|:--|
| Compiler | DSL syntax, semantic checks, hygienic code generation | No invocation-time filesystem work |
| Runtime | Metadata, parse plans, lexical scanning, application execution | No DSL AST manipulation |
| Help | Layout, templates, themes, static help rendering | Returns text; callers select destinations |
| Sources | TOML loading and field-level source precedence | Does not re-tokenize source values |
| Validators | Descriptors, composition, reusable predicate families | Independent of CLI macro expansion |
| Launchers | C/Bash/PowerShell generation and build orchestration | Build-time tooling, not the business parser |
| Utils | Shared scalar parsing, help text helpers, completion | Small reusable helpers, not a second runtime |

`OraCLI.jl` defines exports and explicit include order. Public names remain at the
package root. Internal files may be reorganized without changing the public API.

## Parsing pipeline

1. Macro expansion validates declarations, reserves result fields, creates private
   argument bindings, rejects fallback cycles, and orders fallback dependencies.
2. The application defines constant `CliDef` and `CommandPlan` bindings. The plan
   stores alias lookups and separately scoped root/subcommand schemas.
3. Each invocation scans argv without mutation. Bound values, delimiter state,
   subcommand scope, and supplied-value provenance remain distinguishable.
4. Root and child sources merge by field, using the explicit environment dictionary.
5. Generated functions perform typed conversion and lazy default evaluation, then
   ordered fallback, value validation, and effective-presence relation checks.
6. The application wrapper invokes business code only after successful parsing.

The mutable `ParsedArguments` state belongs to one invocation. Metadata is shared and
must be treated as read-only. Public metadata may contain mutable collections for
compatibility, but mutating them after schema definition is unsupported.

The legacy tokenizer and `pop_*` helpers are retained for compatibility and focused
tests; generated parsers no longer depend on repeated array deletion. `merge_cli_sources`
also remains as a canonical-argv adapter, not the internal source-resolution mechanism.

## Moving from two packages

- New applications depend on `OraCLI` only. Remove direct OracliRuntime dependencies
  and replace `using OracliRuntime` with `using OraCLI`.
- Existing `using Oracli` code must switch to `using OraCLI` after the package
  rename; the package UUID is unchanged. The former OracliRuntime repository is
  no longer published; migrate dependencies and imports to OraCLI.
- Runtime implementation paths and private OracliRuntime helpers are not compatibility
  APIs. Update internal tests/tools to inspect OraCLI instead.
- `clidef(T)`, `CliDef(T)`, and `CliDef(instance)` share the method-based lookup and
  work after an application package is precompiled and loaded in a new process.
- Generated types no longer populate `CLIDEFREGISTRY`. It remains a legacy fallback
  for explicitly registered types; do not enumerate it to discover all commands.

### Intentional semantic corrections

`env=Dict()` now truly isolates the process environment. Source positionals fill
unoccupied slots instead of appending extra arguments. Source values and attached
option values cannot turn into control tokens. Subcommands share empty-value policy
and accept nested configuration tables. Fallback chains no longer depend on declaration
order. `V_path_nottraversal()` checks original path components before normalization.
Applications relying on the old accidental behavior should update their tests.

## Contributor workflow

Use Julia BlueStyle and the repository's `.JuliaFormatter.toml` (92-column target).
Keep public docstrings explicit about arguments, precedence, return values, errors,
side effects, and platform limitations. Adding a validator also requires an entry in
the catalogue and focused tests; adding syntax requires compile-error and runtime tests.

Run `julia --project -e 'using Pkg; Pkg.test()'` from the package root. Tests include
an independent application package that is precompiled and reloaded in a fresh process.
Build the manual using the instructions in `docs/README.md`. Do not introduce a second
runtime package dependency or change application startup settings during business parsing.
