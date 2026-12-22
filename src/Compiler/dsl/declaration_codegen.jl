"""Return the fallback error message used when a validator has no explicit message."""
function validator_default_message(style::Symbol)
    return if style in (:multi, :pos_rest)
        "Streaming validation failed"
    else
        "Argument test failed"
    end
end

"""
    bind_argument_refs(expression, bindings)

Resolve DSL argument references to private generated locals. Quoted values and keyword
names remain literal; lambda-bound identifiers are consistently renamed with their uses.
Every argument has a private binding, so even names such as `_state`, `argv`, or `get`
cannot capture parser implementation variables or functions.
"""
function bind_argument_refs(expression, bindings)
    expression isa Symbol && return get(bindings, expression, expression)
    expression isa Expr || return expression
    expression.head == :quote && return expression
    if expression.head == :kw
        return Expr(
            :kw, expression.args[1], bind_argument_refs(expression.args[2], bindings)
        )
    elseif expression.head == :parameters
        arguments = map(expression.args) do argument
            if argument isa Symbol && haskey(bindings, argument)
                return Expr(:kw, argument, bindings[argument])
            end
            return bind_argument_refs(argument, bindings)
        end
        return Expr(:parameters, arguments...)
    elseif expression.head == :tuple
        arguments = map(expression.args) do argument
            if argument isa Expr && argument.head == :(=)
                return Expr(
                    :(=), argument.args[1], bind_argument_refs(argument.args[2], bindings)
                )
            end
            return bind_argument_refs(argument, bindings)
        end
        return Expr(:tuple, arguments...)
    end
    return Expr(
        expression.head, (bind_argument_refs(item, bindings) for item in expression.args)...
    )
end

"""
    emit_scalar_validator_stmt(name, predicate, message, default_message;
                               skip_nothing=false, value_name=name)

Emit validation of a final scalar value after all fallback dependencies have resolved.
Normalize validator descriptors once per check, preserve explicit message precedence,
and include the public argument name and rejected value in `ArgParseError` diagnostics.
"""
function emit_scalar_validator_stmt(
    name::Symbol,
    predicate,
    message::String,
    default_message::String;
    skip_nothing::Bool=false,
    value_name::Symbol=name,
)
    descriptor, check, resolved_message = gensym.((:validator, :predicate, :message))
    message_expr = isempty(message) ? nothing : message
    condition = if skip_nothing
        :($value_name !== nothing && !$check($value_name))
    else
        :(!$check($value_name))
    end
    return quote
        local $descriptor = $(_gr(:validator))($predicate)
        local $check = $(_gr(:validator_fn))($descriptor)
        local $resolved_message = $(_gr(:validator_resolve_message))(
            $descriptor, $message_expr, $default_message
        )
        if $condition
            $(_gr(:throw_arg_error))(
                "Invalid arg: " *
                $(string(name)) *
                " => " *
                $resolved_message *
                "\n (validator=" *
                $(_gr(:validator_name))($descriptor) *
                ", value=" *
                repr($value_name) *
                ")",
            )
        end
    end
end

"""
    emit_stream_validator_stmt(name, predicate, message, default_message; value_name=name)

Emit per-element validation of a final vector value. Resolve one descriptor for the
whole vector and report every failing value together, preserving the descriptor's name
and the explicit-message-over-descriptor-message precedence used by scalar checks.
"""
function emit_stream_validator_stmt(
    name::Symbol,
    predicate,
    message::String,
    default_message::String;
    value_name::Symbol=name,
)
    descriptor, check, failures, item = gensym.((:validator, :predicate, :failures, :item))
    message_expr = isempty(message) ? nothing : message
    return quote
        local $descriptor = $(_gr(:validator))($predicate)
        local $check = $(_gr(:validator_fn))($descriptor)
        local $failures = String[]
        for $item in $value_name
            $check($item) || push!($failures, repr($item))
        end
        if !isempty($failures)
            $(_gr(:throw_arg_error))(
                "Invalid arg: " *
                $(string(name)) *
                " => " *
                $(_gr(:validator_resolve_message))(
                    $descriptor, $message_expr, $default_message
                ) *
                "\n (validator=" *
                $(_gr(:validator_name))($descriptor) *
                ", failed_values=[" *
                join($failures, ", ") *
                "])",
            )
        end
    end
end

"""Parse one declaration macro node into normalized declaration metadata."""
function parse_decl_pipeline!(ctx::CompileCtx, spec::ArgDeclSpec, node::Expr)
    idx = 3

    T = nothing
    if spec.has_type
        idx > length(node.args) &&
            throw(ArgumentError("$(spec.macro_name) expects a type parameter"))
        T = node.args[idx]
        idx += 1
    end

    idx > length(node.args) &&
        throw(ArgumentError("$(spec.macro_name) expects an argument name"))
    nm, rest = extract_name_and_rest(node, idx, spec.macro_name, "argument name")

    nm in ctx.declared_names && throw(ArgumentError("duplicate argument name: $(nm)"))
    nm in (:subcommand, :subcommand_args) && argerr("reserved result field name: $nm")

    meta = extract_decl_meta!(
        rest;
        allow_help_name=true,
        allow_env=spec.allow_env,
        allow_default=spec.allow_default,
        allow_fallback=spec.allow_fallback,
        macro_name=spec.macro_name,
    )

    flags = String[]
    if spec.require_flags
        flags = extract_flags!(meta.remain, spec.macro_name)
        isempty(flags) &&
            throw(ArgumentError("$(spec.macro_name) requires at least one flag"))
        register_flags!(ctx, flags, nm, spec.macro_name)
    else
        isempty(meta.remain) || throw(
            ArgumentError(
                "$(spec.macro_name) supports only keyword metadata: " *
                "help=\"...\", help_name=\"...\"" *
                "$(spec.allow_env ? ", env=\"...\"" : "")" *
                "$(spec.allow_default ? ", default=..." : "")" *
                "$(spec.allow_fallback ? ", fallback=other_arg" : "")" *
                ", vfun=..., vmsg=\"...\"",
            ),
        )
    end

    push!(ctx.declared_names, nm)
    ctx.name_kind[nm] = spec.kind

    return (
        nm=nm,
        T=T,
        flags=flags,
        help=meta.help,
        help_name=meta.help_name,
        env=meta.env,
        has_default=meta.has_default,
        default=meta.default,
        fallback=meta.fallback,
        vfun=meta.vfun,
        vmsg=meta.vmsg,
        style=spec.style,
        kind=spec.kind,
    )
end

"""
    emit_decl_codegen!(context, declaration)

Compile one normalized declaration into typed field initialization and read-only metadata.
Raw values have already been scanned and source-resolved by the runtime. Defaults are
lazy per-invocation expressions; fallback assignments are stored separately for dependency
ordering; validators run only after every final field value has been determined.
"""
function emit_decl_codegen!(context::CompileCtx, declaration)
    name = declaration.nm
    value_name = context.bindings[name]
    raw = gensym(:raw)
    kind = declaration.kind
    value_type = declaration.T
    optional = declaration.style in (:opt_optional, :pos_optional)
    vector = kind in (AK_OPTION_MULTI, AK_POS_REST)
    positional = kind in (AK_POS_REQUIRED, AK_POS_OPTIONAL, AK_POS_REST)
    if positional
        context.seen_pos_rest && argerr("@POS_REST must be the last positional declaration")
        kind == AK_POS_REST && (context.seen_pos_rest = true)
    end
    field_type = if kind == AK_FLAG
        :Bool
    elseif kind == AK_COUNT
        :Int
    elseif vector
        :(Vector{$value_type})
    elseif optional
        :(Union{$value_type,Nothing})
    else
        value_type
    end
    push!(context.fields, :($name::$field_type))
    missing = if kind == AK_FLAG
        false
    elseif kind == AK_COUNT
        0
    elseif vector
        :($value_type[])
    elseif optional
        if declaration.has_default
            :($(_gr(:convert_default))(
                $value_type,
                $(bind_argument_refs(declaration.default, context.bindings)),
                $(string(name)),
            ))
        else
            nothing
        end
    elseif positional
        :($(_gr(:throw_arg_error))($(_gr(:msg_missing_required_positional))($(string(name)))))
    else
        :($(_gr(:throw_arg_error))(
            $(_gr(:msg_missing_required_option))($(declaration.flags[end]))
        ))
    end
    converted = if vector
        item = gensym(:item)
        :([
            $(_gr(:convert_argument))($value_type, $item, $(string(name))) for $item in $raw
        ])
    else
        scalar_type = if kind == AK_FLAG
            :Bool
        elseif kind == AK_COUNT
            :Int
        else
            value_type
        end
        :($(_gr(:convert_argument))($scalar_type, $raw, $(string(name))))
    end
    statements = positional ? context.positional_parse_stmts : context.option_parse_stmts
    push!(
        statements,
        quote
            local $raw = $(_gr(:argument_value))(_state, $(QuoteNode(name)))
            local $value_name::$field_type = $raw === nothing ? $missing : $converted
        end,
    )
    if declaration.fallback !== nothing
        target = get(context.bindings, declaration.fallback, gensym(:unknown_fallback))
        context.fallback_map[name] = declaration.fallback
        context.fallback_stmts[name] = quote
            if $value_name === nothing && $target !== nothing
                $value_name = $(_gr(:convert_default))($value_type, $target, $(string(name)))
            end
        end
    end
    metadata_type = if kind == AK_FLAG
        :Bool
    elseif kind == AK_COUNT
        :Int
    else
        value_type
    end
    push!(
        context.argdefs_expr,
        :($(_gr(:ArgDef))(
            kind=$(QuoteNode(kind)),
            name=$(QuoteNode(name)),
            T=$metadata_type,
            flags=$(declaration.flags),
            default=$(declaration.has_default ? declaration.default : nothing),
            help=$(declaration.help),
            help_name=$(declaration.help_name),
            required=$(declaration.style in (:opt_required, :pos_required)),
            env=$(declaration.env),
            fallback=$(QuoteNode(declaration.fallback)),
        )),
    )
    if declaration.vfun !== nothing
        predicate = bind_argument_refs(declaration.vfun, context.bindings)
        message = validator_default_message(declaration.style)
        statement = if vector
            emit_stream_validator_stmt(name, predicate, declaration.vmsg, message; value_name)
        else
            emit_scalar_validator_stmt(
                name,
                predicate,
                declaration.vmsg,
                message;
                skip_nothing=optional,
                value_name,
            )
        end
        push!(context.post_stmts, statement)
    end
    return nothing
end
