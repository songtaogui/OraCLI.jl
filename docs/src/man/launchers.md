# Building Launchers

## Why a startup launcher?

Some Julia settings must be supplied before Julia starts. A parser running
inside the application cannot retroactively change the process's startup thread
configuration. A generated launcher consumes explicitly declared launch options,
constructs Julia's argv, and then starts Julia with the remaining business argv.
It does not restart Julia after first parsing the command inside Julia.

For example, users can write `mytool --jobs 8 input.csv` without a mandatory
separator between Julia flags and application flags.

## Declare Julia options at the root

```julia
@CMD_MAIN ToolOptions begin
    @CMD_AUTOHELP
    @ARG_JULIA OPT jobs "-j" "--jobs" julia_arg="--threads" default=4 help="Julia compute threads"
    @ARG_JULIA FLAG clean "--clean" julia_arg="--startup-file=no" default=false help="Disable Julia startup files"
    @ARG_OPT String format "--format" default="csv"
    @POS_REQ String input
end
```

| Part | Meaning |
|:--|:--|
| `OPT` / `FLAG` | Consume one value / consume no value |
| `jobs` / `clean` | Metadata identifier; not a field in `ToolOptions` |
| `"-j"`, `"--jobs"` | User-facing aliases |
| `julia_arg="--threads"` | Actual argument placed before the Julia entry script |
| `default=4` | Build-time fallback value for an option |
| `default=false` | Do not inject this flag unless explicitly supplied |
| `help`, `help_name` | Help description and display name |

If `julia_arg` is omitted, the last alias is used as the target. Use an explicit
target when aliases do not match Julia's native spelling. For `OPT`, supply the
option name alone: the launcher passes its value as a separate argv element.
For a fixed-value switch, use `FLAG` and an entire single Julia token such as
`"--startup-file=no"`.

The metadata name keeps declarations readable but is unavailable to the business
handler. To inspect the actual thread count, use Julia's thread APIs rather than
expecting an `options.jobs` field.

When the generated parser is called inside an already running Julia process,
explicit launch aliases are consumed with a warning and ignored. They cannot
change that process's startup settings. Defaults are not applied in this path;
use the generated launcher to activate them.

## Defaults, overrides, and parsing scope

1. Repeated occurrences of one launch declaration use its last supplied value.
2. Any explicit occurrence replaces that declaration's default; the default is
   not also forwarded.
3. A non-`nothing` omitted-option default is captured when building assets.
4. Without an injected value, Julia applies its own option/environment defaults.

`FLAG` defaults must be `true`, `false`, or `nothing`. A `true` default always
injects the target flag; that declaration has no implicit disabling alias.
Use a value-taking option if users need to choose both affirmative and negative
values. If two separate declarations map to the same Julia target, both are
forwarded in declaration order; avoid such competing declarations.

Accepted forms are `-j 8`, `--jobs 8`, and `--jobs=8`. Missing values produce
status 2 before Julia starts. Short attached values and bundles containing launch
flags are not supported. Use separate root business option spellings when their
values could look like launch options; do not rely on bundled business options
to protect the following token from launcher scanning.

`--` stops launch scanning and is forwarded unchanged. A recognized subcommand
name also stops launch scanning; launch options belong before it. Values of
recognized separate business options are copied without being interpreted as
launch aliases. Unrecognized tokens are left for the business parser.

Launch declarations cannot be placed in subcommands or included in argument
groups, value validators, presence relations, environment sources, or fallback
dependencies. Julia validates the actual startup option names and values. Options
such as evaluation or version switches can intentionally change Julia's normal
entry behavior; the launcher does not promise to override their semantics.

## Build a native launcher

Activate the application project, import its package, and run:

```julia
using MyTool
generate_app(MyTool.ToolOptions;
    name="mytool",
    output="bin",
    startup_launcher=true,
    static_help=true,
    help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=80)
)
```

The default `app_module` is the command type's parent module. You can explicitly
pass an importable package module or its name, such as `app_module="MyTool"`.
The package must provide `main(args)`; see [Application Entry Points](entrypoints.md).

On Unix, the executable `bin/mytool` is a Bash script. On Windows,
`bin/mytool.bat` calls `bin/mytool.ps1` through Windows PowerShell without user
profiles. These scripts do not require Julia to render static help, although
the shell itself still has a startup cost.

The Windows `.bat` front end is subject to the invoking shell's quoting and
metacharacter rules. For arbitrary strings, empty tokens, embedded quotes, and
Unicode-heavy automation, prefer the compiled C executable. The PowerShell
helper preserves argv boundaries once PowerShell has received the tokens.

## Build a compiled C launcher

```julia
generate_app(MyTool.ToolOptions;
    name="mytool",
    launcher_language=:C,
    compiler="clang",
    help=HelpTemplateOptions(style=HELP_COLORED, wrap_width=100)
)
```

This writes C source **and compiles** `mytool` or `mytool.exe`. It is not a
source-only export. Compiler failure aborts generation instead of silently
leaving users to compile by hand.

`compiler` accepts:

- `nothing`: use the `CC` environment variable as an executable path, otherwise
  `cc` on Unix or `gcc` on Windows.
- A string executable name/path, including paths containing spaces.
- A Julia `Cmd` carrying the driver plus extra arguments, for example
  ``compiler=`zig cc` `` or ``compiler=`clang -g` ``.

Use `Cmd` for driver arguments; a string containing a whole shell command is not
split or evaluated. GCC/Clang-style drivers and `cl`/`clang-cl` conventions are
recognized. For MSVC, run from an environment with the compiler's headers and
libraries configured. The compiler must target the host platform; this API does
not provide cross-platform packaging. A compiler is not required at invocation.

On Unix, the launcher replaces itself with Julia. On Windows, it uses wide
command-line APIs, constructs quoted argv without shell evaluation, waits for
Julia, and returns its status. User launch values are never interpolated into
shell source or C source.

## Build options and generated files

| Keyword | Default | Contract |
|:--|:--|:--|
| `name` | `string(CommandType)` | Safe executable basename; set it explicitly for packages |
| `app_module` | Parent module | Importable application package |
| `output` | `"bin"` | Destination directory |
| `startup_launcher` | `true` | Emit a platform launcher |
| `static_help` | `true` | Emit prebuilt root and subcommand help assets |
| `help` | Fixed-width plain configuration | Shared static rendering configuration |
| `launcher_language` | `:native` | `:native` or `:C` |
| `compiler` | `nothing` | Compiler selector for C mode only |
| `julia` | Current Julia executable | Executable path captured in the launcher |
| `precompile` | `nothing` | Trusted workload script executed at build time |
| `force` | `false` | Allow replacement of matching generated paths |

All returned paths name generated files. Assets can include the entry script,
help text, styled help, a Julia help string, native helpers or C source/binary,
and a `.oracli.toml` manifest. Keep the assets together at their generated paths.
The launcher captures absolute project, executable, entry, and help paths; it
works from a different working directory but is not relocatable. Rebuild after
moving the installation or changing the Julia executable.

Existing output paths are checked before workloads and compilers run. Files are
staged before publication. `force=true` replaces matching files, but does not
delete unrelated or obsolete assets from earlier configurations. Compiler or
workload side effects outside the staging directory cannot be rolled back.

## Static help behavior

Standalone root `-h` or `--help` tokens also take the static shortcut when mixed
with other arguments, for example `cli --verbose -h` or `cli --jobs 10 --help`.
Scanning stops at `--` and skips separate values of declared options. Short
clusters (`-vh`) and attached values (`--title=-h`) do not trigger static help.
Each declared subcommand has its own prebuilt help page. For example,
`cli inspect --help`, `cli inspect --title plot -h`, and
`cli --jobs 10 inspect -h` display the `inspect` page without starting Julia.
The scanner skips root and subcommand option values, so a value named `plot`
does not switch the selected command. Julia launch options remain root-only
and must precede the subcommand; this feature does not change launch parsing.

Unknown or ambiguous tokens before a subcommand conservatively fall back to
Julia, as does help preceding the subcommand (`cli -h inspect`). Standalone
version requests also fall back, including combinations with help. Empty root
input takes the shortcut only with `@CMD_AUTOHELP`. Bare subcommands, even with
their own `@CMD_AUTOHELP`, still run Julia to preserve root validation order.
The launcher deliberately uses this limited scan rather than duplicating the
full Julia parser; requests outside this shortcut retain Julia-side behavior.

Subcommand text assets use declaration-order numeric names such as
`cli-help-sub-1.txt` and, when styled, `cli-help-sub-1-color.txt`. The displayed
usage path contains the executable and actual subcommand name. All pages use
the same configured template and fixed width. The Julia string asset still
defines only `ROOT_HELP`; subcommand launcher pages are text assets. Regenerate
the application after changing commands, help settings, or the Oracli version.

The width is fixed at build time; no launcher reflow or width variants exist.
Plain/styled assets share one template rendering. Redirected output and
`NO_COLOR` select plain help. See [Help, Templates, and Styling](help.md) for
custom templates, terminal detection, and deterministic width details.

With `static_help=false`, the launcher still handles Julia options but lets
Julia handle help. With `startup_launcher=false`, generated assets do not by
themselves create a pre-Julia argument interception path.

## Precompile workloads

### Build driver versus persistent package workload

The `precompile` keyword is a **build-time script hook**, not a cache format.
Use two separate files: a driver executed by `generate_app`, and representative
workloads included in your application package during package precompilation.
Oracli does not automatically include the driver in the CLI or embed compiled
Julia methods in the C executable.

A minimal driver, stored as `build/precompile.jl` in your application:

```julia
using Pkg
Pkg.instantiate()
Pkg.precompile(; strict=true)
```

Run generation with the application project active. Do not activate the script's
directory or call `generate_app` recursively from this driver. `Pkg.instantiate`
can install dependencies; omit it when the build environment is already prepared.
`strict=true` reports dependency precompilation failures instead of accepting a
partially prepared environment. This driver prepares package caches, but does
not by itself specify which business methods should be compiled.

For representative business-method coverage, add PrecompileTools as a dependency
of the package that owns the business implementation. Include a workload near
the end of that package's module, after the relevant methods are defined:

```julia
module MyBackend
using PrecompileTools: @setup_workload, @compile_workload

analyze(values::Vector{Float64}) = sum(abs2, values)

@setup_workload begin
    values = [1.0, 2.0, 3.0]
    @compile_workload begin
        analyze(values)
    end
end
end
```

Replace `analyze` with your actual business entry and cover the concrete argument
types your CLI uses. Keep inputs small and deterministic. Do not call `exit`,
read user `ARGS`, access private files, or perform network/service operations in
package workloads. If parsing itself needs coverage, put a workload for
`parse_cli(Options, representative_args)` in the package that defines the schema.
Do not put `@compile_workload` only in the external driver: it must participate
in package precompilation to persist the intended method coverage.

For simple, statically inferable paths, a package-level directive such as
`precompile(analyze, (Vector{Float64},))` is another option. Calling that directive
or merely executing `main(...)` in an ordinary build script is not equivalent
to recording persistent package precompile workloads.

Keep the backend separate from the lightweight schema package if help latency
matters. Its workload belongs in the backend package, not in the deferred loader;
the loader will later load the prepared backend cache as usual.

```julia
generate_app(MyTool.ToolOptions;
    name="mytool", launcher_language=:C, compiler="clang",
    precompile="precompile.jl"
)
```

The workload runs once using the selected Julia executable, the active project,
and `--startup-file=no`, before output publication. A nonzero workload exit aborts
the build. Only run trusted scripts: they have ordinary build-user permissions.

Use workloads to load dependencies and exercise package-supported precompilation
paths. Merely executing a function in a fresh Julia process does not persist all
ordinary JIT work. Persistent method coverage should be implemented in the
application/dependencies' precompile workloads or explicit package precompile
directives. This option does not build a sysimage and does not automatically
instrument or rewrite your package. Benchmark normal execution separately from
the static-help path.

### When does the CLI reuse the cache?

Julia, not the launcher, selects and validates package caches when the generated
entry imports your application and when its loader imports the backend. The
build driver and generated launcher use the same selected Julia executable and
project path. This encourages reuse, but is not an unconditional guarantee:

- Build and execution must have access to compatible package caches in their
  effective `DEPOT_PATH`. The launcher inherits the invoking environment; it
  does not pin `JULIA_DEPOT_PATH` or ship caches to another user or machine.
- Package sources, dependency versions, compile-time preferences, Julia version,
  and CPU/code-generation settings must remain compatible. Changes may rebuild
  caches or require additional compilation.
- Startup flags such as compiled-module/package-image controls or different
  optimization settings may disable or prevent reuse. Declared Julia launch
  options are not automatically applied to the build driver, which always runs
  with startup files disabled.
- Workloads cover method specializations, not every possible future input type.
  New types, runtime method definitions, and invalidations can still trigger JIT.

The strongest practical contract is: precompile the actual application/backend
packages with representative workloads in the intended deployment environment,
then measure a **fresh process** running a representative business command from
the generated launcher. Help timing alone proves nothing about backend caches,
because static help never starts Julia. Compare first and subsequent fresh
business invocations; do not use a second call in the same Julia session as the
only verification. See the Julia modules/package-images manuals and
[PrecompileTools documentation](https://julialang.github.io/PrecompileTools.jl/stable/)
for version-specific cache validity and workload behavior.

## Build progress

`generate_app` emits standard Julia `@info` messages for configuration checks,
entry generation, static rendering/assets, launcher generation, output staging,
optional workload execution, C compilation, publication, and successful completion.
Disabled optional steps produce no messages; failed steps do not emit a final
success message. These logs run at build time, not during CLI invocation.
Use Julia's logging configuration to capture or suppress them.
