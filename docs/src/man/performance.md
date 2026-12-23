# Performance and Precompilation

## Measure different costs separately

An invocation may pay for process startup, package loading, first-use compilation,
parsing, help rendering, validators, and business execution. A fast warmed parser
does not imply a fast fresh process. Static C/Bash help skips Julia entirely and must
not be compared to a warmed in-process parse as though they measured the same work.

The parser now scans argv using a cached plan, merges sources by field, and avoids
repeated token deletion. This improves scaling without trying to eliminate every
allocation at the expense of maintainability. Subcommand payloads remain NamedTuples
stored behind the existing result interface; a business function barrier can specialize
on the payload without changing every command's public type.

## A runnable application workload

`examples/PrecompiledCLI` is an importable package with a concrete schema and
PrecompileTools workloads for successful parsing, help, and errors. From the OraCLI root:

```sh
julia --project=examples/PrecompiledCLI -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate(); Pkg.precompile()'
julia --startup-file=no --project=examples/PrecompiledCLI -e 'using PrecompiledCLI; exit(PrecompiledCLI.main(ARGS))' -- --count 2
```

Put representative workloads inside the package owning the schema and business methods.
Keep them deterministic and free of user-file writes, network calls, and external command
execution. The example intentionally has a side-effect-free handler. Include your actual
subcommands, value types, output destinations, and deferred backend entry points as needed.
The example is a starting point, not a guarantee that all application specializations
are cached. If validators perform I/O, use controlled temporary fixtures or narrower
workloads instead of touching live resources during package precompilation.

`generate_app(...; precompile="build/precompile.jl")` executes a trusted build script.
It does not automatically persist arbitrary compilation performed by that script. A
driver can call `Pkg.precompile(; strict=true)` to trigger the application's workloads.
See [Building Launchers](launchers.md) for cache invalidation and deployment details.

## Diagnostic benchmarks

```sh
julia --project=benchmark -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
julia --startup-file=no --project=benchmark benchmark/run.jl
```

The script reports warmed parsing time/allocations, alternating-counter scaling, fresh
Julia startup, and fresh package import. Measure application `main` in additional fresh
processes before and after precompilation; record Julia version, platform, output
redirection, startup flags, depot, and cache state. Use repeated samples and avoid
publishing machine-specific numbers as package guarantees.

## Deployment choices

- Ordinary Julia plus package workloads keeps installation simple and the full dynamic
  language available, but retains Julia startup and loading costs.
- A custom PackageCompiler sysimage can reduce loading/compilation at the cost of a
  version-pinned deployment artifact. A PackageCompiler app additionally bundles runtime
  dependencies. These are optional external workflows, not built-in `generate_app` backends.
- Existing C/native launchers remain the supported path for very cheap static help and
  for translating Julia startup aliases before runtime initialization.
- Trimming/AOT of a small Julia-written launcher is a possible future experiment, not
  a supported feature in this release. Dynamic loading, latest-world invocation, arbitrary
  callbacks, and filesystem validators require explicit compatibility testing.

Do not replace the C/native launcher solely to claim a pure-Julia implementation. Keep
backend choice independent of the public schema and runtime parsing contracts.
