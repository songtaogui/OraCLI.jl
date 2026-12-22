"""
    run_app(handler, CommandType, args=ARGS; loader=nothing, static_help=nothing,
            help=nothing, io=stdout, err_io=stderr, debug=false,
            on_error=e -> nothing, kwargs...) -> Int

Run an application with root help preflight and optional deferred business loading.
Exact `-h`, exact `--help`, and empty input with root auto-help enabled bypass the
parser, configuration sources, validators, loader, and handler. Other input uses
the ordinary parser; subcommand help and version requests also skip the loader.
An inference barrier separates ordinary parsing/business work from this entry.

After parsing succeeds, call `loader()` if supplied, then invoke `handler(options)`
through `Base.invokelatest` so newly loaded methods and bindings are visible.
Without a loader, call the handler directly. The loader runs once per successful
parse, not once per process; make it idempotent if the entry is called repeatedly.
Keep imports in the loader, not at module top level or when constructing callbacks.

`static_help` is an optional prebuilt root help string. It is used only by the
exact root preflight and only when `help === nothing`. Explicit help options always
select dynamic rendering. Mixed flags, version requests, and subcommand help use
the existing dynamic behavior. Remaining keywords are forwarded to `parse_cli`.

Like `run_cli`, return 0 on success/help and 2 on `ArgParseError`, and call
`on_error` before rethrowing unexpected errors. Handler return values are ignored.
This function does not call `exit`, install packages, or avoid Julia startup.
"""
function run_app(
    handler::Function,
    ::Type{T},
    args::Vector{String}=ARGS;
    loader::Union{Nothing,Function}=nothing,
    static_help::Union{Nothing,String}=nothing,
    help::Union{Nothing,HelpTemplateOptions}=nothing,
    io::IO=stdout,
    err_io::IO=stderr,
    debug::Bool=false,
    on_error::Function=e -> nothing,
    kwargs...,
)::Int where {T}
    _check_cli_type(T)
    resolved_help = help === nothing ? HelpTemplateOptions() : help
    if _root_help_requested(T, args)
        return run_cli(; io, err_io, debug, on_error, help=resolved_help) do
            text = if static_help !== nothing && help === nothing
                static_help
            else
                def = clidef(T)
                render_help(
                    def;
                    template=build_help_template(resolved_help),
                    path=def.cmd_name,
                    context=io,
                )
            end
            return _print_help(io, text)
        end
    end
    return Base.inferencebarrier(_execute_app)(
        handler, T, args, loader, resolved_help, io, err_io, debug, on_error; kwargs...
    )
end

Base.@noinline function _execute_app(
    handler::Function,
    ::Type{T},
    args::Vector{String},
    loader,
    help::HelpTemplateOptions,
    io::IO,
    err_io::IO,
    debug::Bool,
    on_error::Function;
    kwargs...,
)::Int where {T}
    return run_cli(; io, err_io, debug, on_error, help) do
        options = parse_cli(T, args; help, help_io=io, kwargs...)
        if loader === nothing
            handler(options)
        else
            loader()
            Base.invokelatest(handler, options)
        end
    end
end
