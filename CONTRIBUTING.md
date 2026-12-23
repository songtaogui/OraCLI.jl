# Contributing to OraCLI

Bug reports, documentation improvements, focused fixes, and new validators are
welcome. Discuss public API changes in an issue before implementing a large change.

## Development

Use Julia 1.11 or later. Clone this repository and run `Pkg.instantiate()` with
`--project=.`. There is no separate OracliRuntime installation requirement.
Follow Julia BlueStyle; run `tools/format.jl` using the `tools` project to format
changes. Validation commands and architecture boundaries are in AGENTS.md.

Include regression tests, retain detailed docstrings, and update the relevant
manual pages. New validators need catalogue entries and accepted/rejected/boundary
cases. Keep tests deterministic and avoid external services. Review changes before
submitting and explain compatibility implications and known limitations.

## AI assistance and attribution

ChatGPT and Codex assisted this project's development; see AI_USAGE.md. AI-assisted
contributions are welcome under the same correctness, review, and licensing
requirements as other contributions. Disclose the tools and their substantial role
in your pull request, along with tests actually run and the human review performed.
Do not claim AI output was independently verified when it was not.

By submitting a contribution, you agree to license your contribution under the
project's MIT license and confirm you have the right to contribute it. Preserve
required third-party attribution. Do not include secrets or confidential material.

## Releases

The maintainer updates Project.toml and ChangeLog.md, checks CI and documentation,
and registers versions with Julia's General registry when ready. TagBot reacts to
registration; it does not register packages or decide release versions itself.
Repository setup and release operations are documented in .github/RELEASING.md.
