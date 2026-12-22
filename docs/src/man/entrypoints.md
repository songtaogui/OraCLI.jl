# Application Entry Points

## `parse_cli`: obtain a typed result

`parse_cli(Options, args)` converts tokens and returns `Options`. It does not
print, exit, or invoke application code. It resolves help formatting when a help
exception is raised. Calling the generated constructor directly is a lower-level
alternative, but application entry points should normally use `parse_cli` or
`run_app`.

## `run_cli`: adapt exceptions to process status

```julia
function main(args)
    return run_cli() do
        options = parse_cli(Options, args)
        perform_work(options)
    end
end
```

The wrapper prints requested help to `io` and input errors to `err_io`. It returns
0 on success or help, and 2 on `ArgParseError`. Unexpected exceptions are passed
to `on_error` and rethrown. The callback's return value is not the exit status;
successful completion returns 0. `debug=true` includes a parse-error backtrace.

When redirecting help to a custom stream, use the same destination in both calls:

```julia
status = run_cli(; io=destination) do
    options = parse_cli(Options, args; help_io=destination)
    perform_work(options)
end
```

## `run_app`: help before business loading

```julia
function load_backend()
    @eval using MyBackend
    return nothing
end

handle(options) = MyBackend.process(options)
main(args) = run_app(handle, Options, args; loader=load_backend)
```

Exact root `-h`, exact root `--help`, and empty input with root auto-help bypass
the parser, config loading, source merging, per-call defaults, validation,
loader, and handler. Other requests follow the normal parser path. Subcommand
help and version requests still avoid the business loader when parsing produces
a help response. Mixed arguments are not the same as an exact root preflight.

Once parsing succeeds, the loader runs and the handler is invoked through
`Base.invokelatest`. Without a loader, the handler is called directly. The loader
runs for each successful invocation of `run_app`; make it idempotent if your
entry point is called repeatedly in one process.

Moving an `import` into a loader is useful only if something else has not already
loaded that dependency. Avoid importing the backend at module top level, in
default expressions, or while constructing the callbacks.

## Optional prebuilt Julia strings

At build time:

```julia
write("root_help.jl", generate_static_help(Options; name=:ROOT_HELP))
```

In the application module:

```julia
include("root_help.jl")
main(args) = run_app(handle, Options, args;
    loader=load_backend, static_help=ROOT_HELP)
```

The string replaces rendering only for exact root preflight. Passing explicit
`help=HelpTemplateOptions(...)` to `run_app` takes precedence and selects dynamic
rendering. Neither the string nor `run_app` avoids Julia startup. To bypass Julia
entirely on root help, use the generated launcher with static help enabled.

## Package entry contract

An application package used by `generate_app` must expose a `main(args)` binding
in its module. It need not export the binding. Return an integer exit status or
`nothing` (treated as success). `run_app` already returns a suitable integer.

The generated Julia script imports that package and calls its entry point.
Definitions in an interactive `Main` session cannot be imported into a fresh
process, so `app_module=Main` is rejected at generation time. Put your command
in a package before building a launcher.
