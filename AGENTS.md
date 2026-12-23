# Instructions for AI-assisted contributions

These instructions apply throughout this repository. See CONTRIBUTING.md for the
human contribution process and AI_USAGE.md for the project's AI-use disclosure.
AI_GUIDE.md describes the CLI DSL; it is not a replacement for these instructions.

## Architecture and compatibility

- OraCLI is one package. Do not reintroduce an OracliRuntime dependency.
- Keep Compiler, Runtime, Help, Sources, Validators, Launchers, and Utils separate.
- Preserve public APIs and document intentional semantic changes in ChangeLog.md.
- Keep invocation state local; treat command metadata and parse plans as read-only.
- Preserve macro hygiene, argument boundaries, source precedence, and lazy defaults.

## Changes and documentation

- Follow Julia BlueStyle and .JuliaFormatter.toml; avoid unrelated rewrites.
- Preserve detailed docstrings and document arguments, returns, errors, side effects,
  and platform constraints when changing public behavior.
- Update the manual and validator catalogue when extending the public API.
- Add focused regression tests for fixes. Use temporary files and controlled processes.
- Do not add machine-specific path headers, credentials, generated manifests, or logs.
- Never invent test results, performance measurements, references, or authorship.
- Do not commit, tag, push, or publish unless the maintainer explicitly requests it.

## Validation

Run from the repository root:

```sh
julia --project -e 'using Pkg; Pkg.test(; coverage=true)'
julia --project=tools -e 'using Pkg; Pkg.instantiate()'
julia --project=tools tools/format.jl --check
julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
DOCS_FORMAT=html julia --project=docs docs/make.jl
```

Report exactly which checks ran, which failed, and any unverified platforms.
Disclose substantial AI assistance in the pull request; human maintainers remain
responsible for review, correctness, licensing, and release decisions.
