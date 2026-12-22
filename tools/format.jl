using JuliaFormatter: format

"""Format maintained Julia sources with BlueStyle, or fail without writing for `--check`."""
function main(args=ARGS)
    root = dirname(@__DIR__)
    check_only = "--check" in args
    paths = [
        joinpath(root, name) for name in ("src", "test", "examples", "benchmark", "tools")
    ]
    push!(paths, joinpath(root, "docs", "make.jl"))
    formatted = true
    for path in paths
        formatted &= format(path; overwrite=!check_only)
    end
    if check_only && !formatted
        error(
            "Julia sources differ from BlueStyle; run julia --project=tools tools/format.jl"
        )
    end
    return nothing
end

main()
