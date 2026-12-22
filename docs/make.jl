using Documenter
using DocumenterVitepress
using Oracli

documentation_format = if get(ENV, "DOCS_FORMAT", "vitepress") == "html"
    Documenter.HTML(;
        prettyurls=false,
        edit_link="master",
        repolink="https://github.com/songtaogui/Oracli.jl",
    )
else
    DocumenterVitepress.MarkdownVitepress(;
        repo="github.com/songtaogui/Oracli.jl", devbranch="master", devurl="dev"
    )
end

makedocs(;
    root=@__DIR__,
    sitename="Oracli.jl",
    modules=[Oracli],
    build=get(ENV, "DOCS_BUILD_DIR", "build"),
    format=documentation_format,
    pages=[
        "Home" => "index.md",
        "Get Started" => "man/getstarted.md",
        "Cheat Sheet" => "man/cheatsheet.md",
        "Tutorial" => [
            "Motivation and Alternatives" => "man/motivation.md",
            "Design and Core Concepts" => "man/concepts.md",
            "Architecture and Migration" => "man/architecture.md",
            "Runtime Guide" => "man/runtime.md",
            "Defining Commands" => "man/commands.md",
            "Sources and Relations" => "man/sources.md",
            "Validation" => "man/validation.md",
            "Building Validators" => "man/validators.md",
            "Validator Catalogue" => "man/validator_catalogue.md",
            "Help, Templates, and Styling" => "man/help.md",
            "Application Entry Points" => "man/entrypoints.md",
            "Building Launchers" => "man/launchers.md",
            "Completion and Pkg Apps" => "man/integration.md",
            "Performance and Precompilation" => "man/performance.md",
        ],
        "API Reference" => [
            "Index" => "lib/public.md",
            "Command DSL" => "lib/dsl.md",
            "Runtime and Application Tools" => "lib/runtime.md",
            "Validators" => "lib/validators.md",
        ],
    ],
    checkdocs=:exports,
    remotes=nothing,
)

if get(ENV, "DOCS_DEPLOY", "false") == "true"
    DocumenterVitepress.deploydocs(;
        root=@__DIR__,
        repo="github.com/songtaogui/Oracli.jl",
        target=joinpath(@__DIR__, "build"),
        branch="gh-pages",
        devbranch="master",
        push_preview=false,
    )
end
