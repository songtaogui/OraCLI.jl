"""
    ArgumentPlan(definition::CliDef)

Compile command metadata into an alias lookup and an ordered positional schema.
Plans are constructed once beside the generated command type, never from user input.
Treat the definition and its collections as read-only after constructing a plan.
"""
struct ArgumentPlan
    definition::CliDef
    aliases::Dict{String,ArgDef}
    positionals::Vector{ArgDef}
end

function ArgumentPlan(definition::CliDef)
    aliases = Dict{String,ArgDef}()
    positionals = ArgDef[]
    for argument in definition.args
        if argument.kind in (AK_POS_REQUIRED, AK_POS_OPTIONAL, AK_POS_REST)
            push!(positionals, argument)
        else
            for flag in argument.flags
                aliases[flag] = argument
            end
        end
    end
    return ArgumentPlan(definition, aliases, positionals)
end

"""An application parse plan with separately scoped root and subcommand schemas."""
struct CommandPlan
    root::ArgumentPlan
    children::Dict{String,ArgumentPlan}
end

function CommandPlan(definition::CliDef)
    children = Dict{String,ArgumentPlan}()
    for command in definition.subcommands
        child = CliDef(;
            cmd_name=command.name,
            usage=command.usage,
            description=command.description,
            epilog=command.epilog,
            version=command.version,
            args=command.args,
            allow_extra=command.allow_extra,
            auto_help=command.auto_help,
            relations=command.relations,
            arg_groups=command.arg_groups,
        )
        children[command.name] = ArgumentPlan(child)
    end
    return CommandPlan(ArgumentPlan(definition), children)
end

"""A supplied value, its origin (`:cli`, `:config`, or `:env`), and presence count."""
struct ResolvedValue
    value::Any
    origin::Symbol
    count::Int
end

"""Per-invocation values and lexical state; never shared between parser calls."""
Base.@kwdef mutable struct ParsedArguments
    values::Dict{Symbol,ResolvedValue} = Dict{Symbol,ResolvedValue}()
    positionals::Vector{String} = String[]
    extras::Vector{String} = String[]
    help::Bool = false
    version::Bool = false
    token_count::Int = 0
end

function argument_value(state::ParsedArguments, name::Symbol)
    resolved = get(state.values, name, nothing)
    return resolved === nothing ? nothing : resolved.value
end

function provided_count(state::ParsedArguments, name::Symbol)
    resolved = get(state.values, name, nothing)
    return resolved === nothing ? 0 : resolved.count
end

"""
    convert_argument(T, value, name)

Convert a supplied CLI/configuration/environment value with the same scalar conversion
rules. Strings use `parse_value`; already typed values are retained; other values use
`convert_default`. Missing values are handled by generated optional/default logic.
"""
function convert_argument(::Type{T}, value, name::String) where {T}
    value isa T && return value
    value isa AbstractString && return parse_value(T, String(value), name)
    return convert_default(T, value, name)
end

function _option_parts(token::String)
    parts = split(token, '='; limit=2)
    head = String(parts[1])
    attached = length(parts) == 2 ? String(parts[2]) : nothing
    if is_short_bundle_candidate(head)
        attached === nothing ||
            throw_arg_error(msg_ambiguous_short_bundle_with_equals(token))
        if tryparse(Float64, head[3:end]) !== nothing
            return [(head[1:2], head[3:end])]
        end
        return [(flag, nothing) for flag in split_multiflag(head)]
    end
    return [(head, attached)]
end

function _record_option!(state::ParsedArguments, argument::ArgDef, value)
    count = provided_count(state, argument.name) + 1
    if argument.kind == AK_OPTION
        count == 1 || throw_arg_error(
            msg_option_specified_multiple(argument.flags[end], string(argument.name))
        )
    elseif argument.kind == AK_OPTION_MULTI
        previous = argument_value(state, argument.name)
        values = previous === nothing ? String[] : previous
        push!(values, value)
        value = values
    elseif argument.kind == AK_COUNT
        value = count
    else
        value = true
    end
    state.values[argument.name] = ResolvedValue(value, :cli, count)
    return nothing
end

function _scan_option!(
    root::ArgumentPlan,
    active::ArgumentPlan,
    root_state::ParsedArguments,
    active_state::ParsedArguments,
    argv::Vector{String},
    index::Int,
    allow_empty_option_value::Bool,
)
    token = argv[index]
    parts = _option_parts(token)
    for (part_index, (flag, attached)) in enumerate(parts)
        if flag in ("-h", "--help", "-V", "--version")
            attached === nothing || throw_arg_error("Option $flag does not take a value")
            if flag in ("-h", "--help")
                (active_state.help = true)
            else
                (active_state.version = true)
            end
            continue
        end
        argument = get(root.aliases, flag, nothing)
        owner = root_state
        if argument === nothing
            argument = get(active.aliases, flag, nothing)
            owner = active_state
        end
        if argument === nothing
            push!(active_state.extras, flag)
            attached === nothing || push!(active_state.extras, attached)
            continue
        end
        owner.token_count += 1
        if argument.kind in (AK_OPTION, AK_OPTION_MULTI)
            part_index == length(parts) ||
                throw_arg_error(msg_bundle_option_requiring_value_must_be_last(token))
            if attached === nothing
                index += 1
                index <= length(argv) || throw_arg_error(msg_option_requires_value(flag))
                value = argv[index]
                validate_option_value_token!(flag, value, allow_empty_option_value)
            else
                value = attached
                !allow_empty_option_value &&
                    isempty(value) &&
                    throw_arg_error(msg_option_disallow_empty_value(flag))
            end
            _record_option!(owner, argument, value)
        else
            attached === nothing || throw_arg_error("Option $flag does not take a value")
            _record_option!(owner, argument, nothing)
        end
    end
    return index + 1
end

"""
    scan_command(plan, argv; allow_empty_option_value=false)

Read argv once without mutating it. An attached `--option=value` remains a bound value,
even when it contains help/version flags or `--`. Separate values beginning with `-`
must be negative numbers; use the attached form for other dash-prefixed values.
The first standalone `--` disables option and subcommand recognition for the remaining
tokens. Root options may also occur after a subcommand; subcommand values are consumed
before searching for another option. Return independent root/child states and the
selected subcommand name. Source merging and typed conversion happen later.
"""
function scan_command(
    plan::CommandPlan, argv::Vector{String}; allow_empty_option_value=false
)
    root_state = ParsedArguments()
    child_state = ParsedArguments()
    active = plan.root
    state = root_state
    selected = nothing
    passthrough = false
    can_select = true
    index = 1
    while index <= length(argv)
        token = argv[index]
        if passthrough
            push!(state.positionals, token)
            state.token_count += 1
        elseif token == "--"
            passthrough = true
            state.token_count += 1
        elseif looks_like_flag_token(token) && !looks_like_negative_number_token(token)
            index = _scan_option!(
                plan.root, active, root_state, state, argv, index, allow_empty_option_value
            )
            continue
        elseif selected === nothing &&
            can_select &&
            !root_state.help &&
            !root_state.version &&
            haskey(plan.children, token)
            selected = token
            active = plan.children[token]
            state = child_state
        else
            push!(state.positionals, token)
            state.token_count += 1
            can_select = false
        end
        index += 1
    end
    return root_state, child_state, selected
end

"""
    prepare_command(plan, argv; env=ENV, config=Dict(), allow_empty_option_value=false)

Scan an application invocation, resolve help/version before source conversion and
business validation, then merge sources independently for root and selected child.
Subcommand configuration is a nested dictionary under the subcommand name. The supplied
`env` is the only environment consulted. Defaults and fallback remain generated code.
"""
function prepare_command(
    plan::CommandPlan,
    argv::Vector{String};
    env::AbstractDict=ENV,
    config::AbstractDict=Dict{String,Any}(),
    allow_empty_option_value::Bool=false,
)
    root, child, selected = scan_command(plan, argv; allow_empty_option_value)
    active = selected === nothing ? plan.root : plan.children[selected]
    state = selected === nothing ? root : child
    definition = active.definition
    path = plan.root.definition.cmd_name
    selected === nothing || (path *= " " * selected)
    if state.version
        override =
            selected === nothing ? nothing : get(config, selected * ".version", nothing)
        throw(
            ArgHelpRequested(override === nothing ? definition.version : string(override))
        )
    end
    if state.help || (
        definition.auto_help &&
        state.token_count == 0 &&
        (selected !== nothing || isempty(argv))
    )
        throw(ArgHelpRequested(definition, path))
    end
    resolve_sources!(root, plan.root; env, config, allow_empty_option_value)
    if selected !== nothing
        child_config = get_cfg(config, Symbol(selected))
        child_config === nothing && (child_config = Dict{String,Any}())
        child_config isa AbstractDict ||
            throw_arg_error("Configuration for subcommand $selected must be a table")
        resolve_sources!(child, active; env, config=child_config, allow_empty_option_value)
    end
    return root, child, selected
end
