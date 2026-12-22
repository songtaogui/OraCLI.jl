# Building the manual

The unified manual lives in `src/`. It includes the DSL, runtime, validator authoring
and catalogue, launchers, and migration guidance. Documentation dependencies are not
required to use Oracli itself.

From the Oracli repository root:

```sh
julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
julia --project=docs docs/make.jl
```

`make.jl` supplies the navigation tree to Documenter and DocumenterVitepress. The default
Vitepress build requires Node.js/npm and the frontend dependencies in `package.json`.
For a self-contained HTML build that executes documentation examples and checks exported
API coverage without requiring the frontend toolchain:

```sh
DOCS_FORMAT=html julia --project=docs docs/make.jl
```

In PowerShell, set `$env:DOCS_FORMAT = "html"` before the Julia command. All `@example`
blocks and documentation references are checked in either format. Local builds do not
deploy; `DOCS_DEPLOY=true` is opt-in for an authenticated Vitepress CI job.

On Windows, DocumenterVitepress prepares the Markdown site but delegates the frontend
build to the caller. In `docs/`, run `npm run docs:build` after `make.jl`; use
`npm run docs:preview` to inspect the generated site. No OracliRuntime checkout is needed.
