"""
    load_config_file(path::AbstractString) -> Dict{String,Any}

Read a TOML configuration file and normalize its top-level keys to strings. Argument
names, not flag spellings, identify values; a subcommand uses a nested TOML table.
An unsupported extension raises `ArgParseError`. Filesystem and TOML syntax errors
propagate unchanged so callers can distinguish configuration failures from argv errors.
When both `config` and `config_file` are supplied to `parse_cli`, file entries overwrite
matching dictionary entries without mutating the caller's dictionary.
"""
function load_config_file(path::AbstractString)::Dict{String,Any}
    extension = lowercase(splitext(String(path))[2])
    extension == ".toml" || throw_arg_error(
        "Unsupported config file extension: $extension. Only .toml is supported"
    )
    return Dict{String,Any}(
        string(key) => value for (key, value) in pairs(TOML.parsefile(path))
    )
end

function get_cfg(config::AbstractDict, name::Symbol)
    haskey(config, string(name)) && return config[string(name)]
    haskey(config, name) && return config[name]
    return nothing
end

function _source_value(argument::ArgDef, config::AbstractDict, env::AbstractDict)
    value = get_cfg(config, argument.name)
    value === nothing || return value, :config
    if argument.env !== nothing && haskey(env, argument.env)
        return env[argument.env], :env
    end
    return nothing, :missing
end

function _resolve_source!(state, argument, value, origin, allow_empty_option_value)
    value === nothing && return nothing
    count = 1
    if argument.kind == AK_FLAG
        value = convert_argument(Bool, value, string(argument.name))
        count = Int(value)
    elseif argument.kind == AK_COUNT
        value = convert_argument(Int, value, string(argument.name))
        value >= 0 || throw_arg_error("Count $(argument.name) must be nonnegative")
        count = value
    elseif argument.kind in (AK_OPTION_MULTI, AK_POS_REST)
        value = value isa AbstractVector ? collect(value) : [value]
        count = length(value)
    end
    if argument.kind in (AK_OPTION, AK_OPTION_MULTI) && !allow_empty_option_value
        values = argument.kind == AK_OPTION_MULTI ? value : (value,)
        any(item -> item isa AbstractString && isempty(item), values) &&
            throw_arg_error(msg_option_disallow_empty_value(argument.flags[end]))
    end
    state.values[argument.name] = ResolvedValue(value, origin, count)
    return nothing
end

"""
    resolve_sources!(state, plan; env=ENV, config=Dict(), allow_empty_option_value=false)

Fill unsupplied fields using config, then the argument's declared environment key.
CLI positional values occupy fields in declaration order; source values fill only
unoccupied fields, and never shift already supplied positionals. A supplied rest
positional or multi-option replaces its entire source vector. Values are not re-tokenized:
strings containing `--`, `=`, or help flags remain data.

Presence relations retain the historical effective-presence policy: supplied scalar
values count as present, flags count when true, counts when positive, and vectors when
nonempty. Defaults and fallback are not supplied sources. The explicit `env` dictionary
is authoritative; this function never falls back to process `ENV` behind the caller's back.
"""
function resolve_sources!(
    state::ParsedArguments,
    plan::ArgumentPlan;
    env::AbstractDict=ENV,
    config::AbstractDict=Dict{String,Any}(),
    allow_empty_option_value::Bool=false,
)
    if !plan.definition.allow_extra && !isempty(state.extras)
        throw_arg_error(msg_unknown_or_unexpected_option(first(state.extras)))
    end
    position = 1
    for argument in plan.definition.args
        haskey(state.values, argument.name) && continue
        if argument.kind in (AK_POS_REQUIRED, AK_POS_OPTIONAL, AK_POS_REST) &&
            position <= length(state.positionals)
            if argument.kind == AK_POS_REST
                value = state.positionals[position:end]
                position = length(state.positionals) + 1
                count = length(value)
            else
                value = state.positionals[position]
                position += 1
                count = 1
            end
            state.values[argument.name] = ResolvedValue(value, :cli, count)
        else
            value, origin = _source_value(argument, config, env)
            _resolve_source!(state, argument, value, origin, allow_empty_option_value)
        end
    end
    if position <= length(state.positionals) && !plan.definition.allow_extra
        throw_arg_error(
            msg_unknown_or_unexpected_arguments(state.positionals[position:end])
        )
    end
    return state
end

"""
    merge_cli_sources(argv, argdefs; env=ENV, config=Dict()) -> Vector{String}

Compatibility adapter returning a canonical argv representation of resolved root values.
New parsers merge values directly through their compiled plan; they do not call this
adapter. Explicit CLI values override config and declared environment sources. Option
values are emitted in attached form to preserve dash-prefixed strings, and positionals
follow a single delimiter. Defaults and fallback are not evaluated here.

This helper is for a single command scope, not for routing a complete subcommand tree.
The returned vector is newly allocated and input collections are not modified.
"""
function merge_cli_sources(
    argv::Vector{String},
    argdefs::Vector{ArgDef};
    env::AbstractDict=ENV,
    config::AbstractDict=Dict{String,Any}(),
)::Vector{String}
    plan = CommandPlan(CliDef(; args=argdefs))
    state, _, _ = scan_command(plan, argv; allow_empty_option_value=true)
    resolve_sources!(state, plan.root; env, config, allow_empty_option_value=true)
    output = String[]
    positionals = String[]
    for argument in argdefs
        value = argument_value(state, argument.name)
        value === nothing && continue
        if argument.kind in (AK_POS_REQUIRED, AK_POS_OPTIONAL, AK_POS_REST)
            values = argument.kind == AK_POS_REST ? value : (value,)
            append!(positionals, string.(values))
        elseif argument.kind == AK_FLAG
            value && push!(output, argument.flags[end])
        elseif argument.kind == AK_COUNT
            append!(output, fill(argument.flags[end], value))
        else
            values = argument.kind == AK_OPTION_MULTI ? value : (value,)
            for item in values
                push!(output, argument.flags[end] * "=" * string(item))
            end
        end
    end
    state.version && push!(output, "--version")
    state.help && push!(output, "--help")
    if !isempty(positionals)
        push!(output, "--")
        append!(output, positionals)
    end
    return output
end
