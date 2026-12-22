function default_value_for_arg(a::ArgDef)
    if a.default !== nothing
        return a.default
    end
    if a.kind == AK_FLAG
        return false
    elseif a.kind == AK_COUNT
        return 0
    elseif a.kind == AK_OPTION_MULTI || a.kind == AK_POS_REST
        return Any[]
    else
        return ""
    end
end

"""
    generate_default_config(def::CliDef)
    generate_default_config(CommandType)

Return a TOML template containing business defaults and placeholders. Review
required-value placeholders before use. Launch options are not config entries.
"""
function generate_default_config(def::CliDef)::String
    d = Dict{String,Any}()

    for a in def.args
        d[string(a.name)] = default_value_for_arg(a)
    end

    for s in def.subcommands
        for a in s.args
            d["$(s.name).$(a.name)"] = default_value_for_arg(a)
        end
        if !isempty(s.version)
            d["$(s.name).version"] = s.version
        end
    end

    if !isempty(def.version)
        d["version"] = def.version
    end

    io = IOBuffer()
    TOML.print(io, d)
    return String(take!(io))
end

function generate_default_config(::Type{T}) where {T}
    return generate_default_config(CliDef(T))
end

"""
    save_default_config(path, definition_or_type; force=false)

Write a TOML default template and return its path. Refuse to overwrite an
existing file unless `force=true`.
"""
function save_default_config(path::AbstractString, def::CliDef; force::Bool=false)
    if isfile(path) && !force
        throw_arg_error("Config file already exists: $(path). Use force=true to overwrite.")
    end
    open(path, "w") do io
        return print(io, generate_default_config(def))
    end
    return path
end

function save_default_config(path::AbstractString, ::Type{T}; force::Bool=false) where {T}
    return save_default_config(path, CliDef(T); force=force)
end
