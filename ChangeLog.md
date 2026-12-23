# Unreleased

- Rename the package and module from `Oracli` to `OraCLI` for registration.
  Update imports to `using OraCLI`; the package UUID remains unchanged.
- Generated launcher manifests now use the `.OraCLI.toml` suffix instead of
  `.oracli.toml`.

## 1.0.0 — unified package and parser hardening

- Merge the implementation into OraCLI with Compiler, Runtime, Help, Sources,
  Validators, Launchers, and a separate Utils source directory.
- Publish only OraCLI; migrate former OracliRuntime consumers to `using OraCLI`.
  Remove OracliRuntime, Reexport, and unused MacroTools dependencies from OraCLI.
- Cache parse plans, scan argv without repeated deletion, and merge sources by field.
- Preserve attached option-value boundaries and standalone delimiter semantics.
- Isolate explicit environments; support nested subcommand configuration tables and
  consistently propagate the empty-option-value policy.
- Generate private argument bindings, order fallback dependencies, and validate only
  after all fallback values have resolved.
- Unify CliDef/clidef lookup across application-package precompilation and restarts.
- Check original path components in V_path_nottraversal before normalization.
- Consolidate runtime/validator documentation, add migration and architecture guides,
  a complete validator catalogue, a precompiled application example, and benchmarks.
- Add boundary and cross-process regression tests, BlueStyle tooling, and CI coverage.
- Compile Windows launchers with relative staging paths for Unicode directories;
  use platform-specific pseudo-terminal commands in launcher integration tests.
- Test canonical paths and permission wrappers against their documented contracts
  across platforms; document advisory permission-query limitations on Windows.
- Preserve empty argument arrays under macOS Bash 3.2 with `set -u`, including
  bare application invocation and explicit empty-string argument forwarding.

## Earlier development

- Add launcher-only `@ARG_JULIA` declarations and `generate_app` packaging support.
- Handle exact root help and eligible empty auto-help before configuration, per-call metadata, and validation.
- Resolve help templates only when rendering a request.
- Add `run_app` with a post-parse loader and latest-world business dispatch.
- Add optional `generate_static_help` source generation for Julia string constants.
- Compile C launchers during generation with configurable compiler commands and robust argv forwarding.
- Preserve terminal display contexts during dynamic help rendering and freeze static widths deterministically.
- Generate consistent plain/styled static help assets with terminal-aware color selection.
- Run optional trusted precompile workloads during app generation and stage build outputs.
- Add executable launcher regression tests for native/C paths, Julia threads, color selection, and exit codes.
- Publish an English user manual and API index using Documenter and DocumenterVitepress.

# V0.2.2
- support `\n` and `"""..."""` in `help=` kwarg of macros, and `@CMD_DESC, @CMD_EPILOG, @CMD_USAGE`.
- auto generate `-h, --help` and `-V, --version` if available.
- auto adjust `wrap_width` based on terminal width if `wrap_with=0 or nothing`
- Redesign Validators, now add many usefull validators and docstring.

# V0.2.3
- OracliRuntime: add additional path/file/dir validators and tests.

# V0.3.0
- Add `ValidatorSpec` struct, for better validator msg.
- `V_*` built-in validators now return ValidatorSpec.
- `V_AND, V_OR, V_NOT` support both fn and ValidatorSpec.
- `vfun=` now can accept 3 ways:
    1. ValidatorSpec;
    2. function (will turn into ValidatorSpec with empty vmsg);
    3. Pair(msg, fn): `"msg" => fn`;
- `vmsg=` will overwrite built-in msgs.

# V0.3.1
- add `name` attribute for ValidatorSpec
- update name of built-in validators
- update `V_AND, V_OR, V_NOT` to support name construction

# V0.4.1

## 1. Re-design the arg relationship marcos:

Rename and expand:

- `@ARG_REQUIRES` -> `@ARGREL_DEPENDS`
- `@ARG_CONFLICTS` -> `@ARGREL_CONFLICTS`
- `@GROUP_EXCL` -> `@ARGREL_ATMOSTONE`
- `@GROUP_INCL` -> `@ARGREL_ATLEASTONE`
- add new marcos: `@ARGREL_ONLYONE` and `@ARGREL_ALLORNONE`

Add `help=""` kwargs to control msg.

## 2. `@CMD_AUTOHELP`

add `@CMD_AUTOHELP` for `@CMD_MAIN` and `@CMD_SUB` to turn on auto help msg if no args were provided.

# V1.0.0

## 1. rename all inner-functions

No longer use `_` as the prefix of inner functions.

## 2. Rename module: OraCLI.jl
