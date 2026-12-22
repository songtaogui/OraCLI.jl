"""
    build_subcommand_bundle(commands, root_type, root_fields)

Compile each subcommand into its own typed NamedTuple parser and metadata definition.
Runtime scanning and source resolution are shared with the root, including empty-value
policy and the explicitly supplied environment. Generated dispatch performs one function
call after selecting the command; help and version are resolved before either parser runs.
"""
function build_subcommand_bundle(
    commands::Vector{NormalizedSubCmd}, root_type, root_fields::Vector{Symbol}
)
    definitions = Expr[]
    parsers = Expr[]
    branches = Expr[]
    for command in commands
        compiled = compile_cmd_block(command.block)
        isempty(compiled.julia_args) ||
            argerr("@ARG_JULIA is only supported at the root command")
        parser_name = gensym(:parse_subcommand)
        push!(parsers, emit_parser_function(parser_name, compiled))
        root_values = [:(getfield(_main_obj, $(QuoteNode(name)))) for name in root_fields]
        push!(branches, quote
            if _sub == $(command.name)
                local _payload = $parser_name(_child_state)
                return $root_type($(root_values...), _sub, _payload)
            end
        end)
        push!(
            definitions,
            build_subcommand_def_expr(
                command.name,
                command.description,
                command.usage,
                command.epilog,
                command.version,
                compiled.argdefs_expr,
                command.allow_extra,
                command.auto_help,
                compiled.relation_defs,
                compiled.arg_group_defs,
            ),
        )
    end
    return (; definitions, parsers, branches)
end
