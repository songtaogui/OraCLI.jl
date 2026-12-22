"""
    build_main_parser_expr(struct_name, metadata, command::CompileCtx, subcommands)

Build the public command type, a constant metadata binding, a constant parse plan,
private typed field parsers, and the argv constructor. The generated `clidef` method
is the authoritative metadata lookup and survives application-package precompilation;
no mutation of a registry in another module is required.

The constructor owns source-file loading and launch-option filtering. The runtime plan
owns lexical scanning, command routing, help/version, and field-level source precedence.
The generated parsers own typed defaults, ordered fallback, and user validation code.
"""
function build_main_parser_expr(struct_name, metadata, command::CompileCtx, subcommands)
    parser_name = gensym(:parse_main)
    definition_name = gensym(:definition)
    plan_name = gensym(:plan)
    launch_options = [
        :($(_gr(:JuliaLaunchOption))(
            $(QuoteNode(argument.name)),
            $(QuoteNode(argument.mode)),
            $(argument.flags),
            $(QuoteNode(argument.julia_arg)),
            $(argument.default),
            $(argument.has_default),
            $(QuoteNode(argument.help)),
            $(QuoteNode(argument.help_name)),
        )) for argument in command.julia_args
    ]
    definition = build_clidef_expr(
        QuoteNode(string(struct_name)),
        metadata.usage,
        metadata.desc,
        metadata.epilog,
        metadata.version,
        :($(_gr(:ArgDef))[$(command.argdefs_expr...)]),
        :($(_gr(:SubcommandDef))[$(subcommands.definitions...)]),
        metadata.allow_extra,
        metadata.auto_help,
        command.relation_defs,
        command.arg_group_defs,
        :($(_gr(:JuliaLaunchOption))[$(launch_options...)]),
    )
    parser = emit_parser_function(parser_name, command)
    ctor_args = Symbol[field.args[1] for field in command.fields]
    root_values = [:(getfield(_main_obj, $(QuoteNode(name)))) for name in ctor_args]
    return esc(
        quote
            struct $struct_name
                $(command.fields...)
                subcommand::Union{Nothing,String}
                subcommand_args::Union{Nothing,NamedTuple}
            end

            global const $definition_name = $definition
            global const $plan_name = $(_gr(:CommandPlan))($definition_name)
            $(_gr(:_root_auto_help))(::Type{$struct_name}) = $(metadata.auto_help)
            $(_gr(:clidef))(::Type{$struct_name}) = $definition_name

            $parser
            $(subcommands.parsers...)

            function $struct_name(
                argv::Vector{String}=ARGS;
                allow_empty_option_value::Bool=false,
                env::AbstractDict=ENV,
                config::AbstractDict=Dict{String,Any}(),
                config_file::Union{Nothing,String}=nothing,
            )
                if $(_gr(:_root_help_requested))($struct_name, argv)
                    throw(
                        $(_gr(:ArgHelpRequested))($definition_name, $(string(struct_name)))
                    )
                end
                local _cfg = Dict{String,Any}(
                    string(key) => value for (key, value) in pairs(config)
                )
                if config_file !== nothing
                    merge!(_cfg, $(_gr(:load_config_file))(config_file))
                end
                local _argv = $(
                    if isempty(command.julia_args)
                        :argv
                    else
                        :($(_gr(:_ignore_launch_options))(argv, $definition_name))
                    end
                )
                local _root_state, _child_state, _sub = $(_gr(:prepare_command))(
                    $plan_name, _argv; env, config=_cfg, allow_empty_option_value
                )
                local _main_obj = $parser_name(_root_state)
                $(subcommands.branches...)
                return $struct_name($(root_values...), nothing, nothing)
            end
        end,
    )
end
