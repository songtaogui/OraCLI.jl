function build_cmd_main_expr(struct_name, block)
    if !(block isa Expr && block.head == :block)
        argerr("@CMD_MAIN expects a `begin ... end` block as second argument")
    end

    if !(struct_name isa Symbol)
        argerr(
            "@CMD_MAIN first argument must be a plain type name Symbol (e.g. MyType), dotted names are not supported",
        )
    end

    nonmacro = nonmacro_nodes(block)
    if !isempty(nonmacro)
        argerr(
            "Only DSL macros are allowed inside @CMD_MAIN block; found non-macro statement(s)",
        )
    end

    main_meta = parse_cmd_meta_block(
        block; initial_desc="", desc_predeclared=false, dup_ctx="@CMD_MAIN", expect_ctx=""
    )

    main_nodes = Expr[]
    normalized_sub_nodes = NormalizedSubCmd[]

    for node in main_meta.other_nodes
        m = getmacroname(node)

        if m == SYM_SUB
            sub_name, sub_desc, sub_block = parse_sub_signature(node)

            nonmacro_sub = nonmacro_nodes(sub_block)
            if !isempty(nonmacro_sub)
                argerr(
                    "Only DSL macros are allowed inside @CMD_SUB block; found non-macro statement(s)",
                )
            end

            sub_meta = parse_cmd_meta_block(
                sub_block;
                initial_desc=sub_desc,
                desc_predeclared=!isempty(sub_desc),
                dup_ctx="@CMD_SUB \"$(sub_name)\"",
                expect_ctx="@CMD_SUB \"$(sub_name)\"",
            )

            if any(s.name == sub_name for s in normalized_sub_nodes)
                argerr("duplicate subcommand name: $(sub_name)")
            end

            push!(
                normalized_sub_nodes,
                NormalizedSubCmd(;
                    name=sub_name,
                    description=sub_meta.desc,
                    usage=sub_meta.usage,
                    epilog=sub_meta.epilog,
                    version=sub_meta.version,
                    block=Expr(:block, sub_meta.other_nodes...),
                    allow_extra=sub_meta.allow_extra,
                    auto_help=sub_meta.auto_help,
                ),
            )
        else
            push!(main_nodes, node)
        end
    end

    main_block = Expr(:block, main_nodes...)
    command = compile_cmd_block(main_block)
    constructor_names = Symbol[field.args[1] for field in command.fields]
    subcommands = build_subcommand_bundle(
        normalized_sub_nodes, struct_name, constructor_names
    )
    return build_main_parser_expr(struct_name, main_meta, command, subcommands)
end
