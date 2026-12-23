# Motivation and Alternatives

## Why a typed command schema?

A command-line program has two distinct workloads. It must explain and validate
its interface, and it must perform its actual computation. The former should
not require loading a plotting stack, a database driver, or an analysis backend.
OraCLI lets you express the interface as metadata and generated parsing code,
then enter the application through a small help-aware wrapper.

Typed fields make the boundary explicit. If parsing succeeds, application code
receives an `Int` for an integer option rather than a string it must parse again.
Validation and relations run before the business handler. The same schema feeds
help, configuration templates, completion, and launch argument generation.

## Choosing an approach

The following comparison concerns interface design, not measured speed rankings.
Startup performance depends on your Julia version, dependency graph, workload,
and packaging. Benchmark your real application before making latency claims.

| Approach | When to consider it | OraCLI's emphasis |
|:--|:--|:--|
| Handwritten `ARGS` handling | Tiny, stable interfaces | Avoid duplicating conversion, help, and error handling as interfaces grow |
| ArgParse.jl | A settings/table-driven parsing interface | Macro declarations generate a concrete result type |
| ArgMacros.jl | A macro-oriented command-line interface | Extends the typed-declaration idea with schema metadata, subcommands, templates, and packaging helpers |
| Comonicon.jl | A function-oriented command interface | Explicit argument declarations and separately controlled application loading |
| Julia Pkg Apps | Installation and entry-point management | An independent parsing layer, plus optional self-generated launchers |

Consult the projects' own documentation for their complete capabilities:
[ArgParse.jl](https://carlobaldassi.github.io/ArgParse.jl/stable/),
[ArgMacros.jl](https://github.com/zachmatson/ArgMacros.jl),
[Comonicon.jl](https://comonicon.org/), and
[Pkg Apps](https://pkgdocs.julialang.org/dev/apps/).

## Performance principles

1. Define the command in a lightweight module.
2. Keep expensive operations out of defaults and help formatters.
3. Use `run_app` so exact root help is handled before parsing and loading.
4. Put business imports in a deferred loader.
5. Generate static root help when avoiding Julia startup is important.
6. Choose a compiled C launcher if the native shell's own startup cost matters.

Static help removes Julia from that particular path. It does not make package
imports, validation, or computation free. A launcher also cannot increase thread
counts inside an already running Julia process; it arranges Julia's arguments
before creating that process.

## Explicit tradeoffs

OraCLI intentionally treats Julia launch options separately from business fields.
It does not duplicate Julia's catalogue of valid startup values. It does reject
missing option values and unsupported declaration shapes, because those are
required to preserve argument boundaries. Static help freezes formatting at
build time, while dynamic help can use the destination terminal width.
