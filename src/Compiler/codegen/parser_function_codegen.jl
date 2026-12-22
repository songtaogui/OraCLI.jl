"""
    emit_parser_function(name, command::CompileCtx)

Emit a typed parser over a source-resolved `ParsedArguments` state. User field names
are retained only as NamedTuple keys; all user values live in generated private bindings.
Initialization precedes dependency-ordered fallback, validation, and presence relations.
No argv copies, token deletion, metadata reconstruction, or presence dictionaries are
needed in this generated function.
"""
function emit_parser_function(name::Symbol, command::CompileCtx)
    constructor_names = Symbol[field.args[1] for field in command.fields]
    result = Expr(
        :tuple,
        Expr(
            :parameters,
            (Expr(:kw, field, command.bindings[field]) for field in constructor_names)...,
        ),
    )
    checks = compile_relation_checks(command.relation_defs)
    return quote
        function $name(_state::$(_gr(:ParsedArguments)))
            $(command.option_parse_stmts...)
            $(command.positional_parse_stmts...)
            $(command.post_stmts...)
            $(checks...)
            return $result
        end
    end
end
