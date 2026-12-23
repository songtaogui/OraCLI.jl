# Completion and Pkg Apps

## Shell completion

```julia
write("mytool.bash", generate_completion(ToolOptions; shell=:bash, prog="mytool"))
write("_mytool", generate_completion(ToolOptions; shell=:zsh, prog="mytool"))
write("mytool.fish", generate_completion(ToolOptions; shell=:fish, prog="mytool"))
```

The generator gathers root/business flags, declared Julia launch aliases,
subcommand flags, and subcommand names. It also includes standard help/version
spellings. These are name-completion snippets, not context-sensitive value
validators: they do not inspect filesystem values, enforce relations, or compute
valid values for arbitrary Julia types.

Source the Bash snippet after loading your shell's `bash-completion` support;
the generated function uses `_init_completion`. Install Zsh and Fish snippets in
the appropriate completion search directories for those shells. Generate using
the actual installed executable name, not the Julia type name. Keep `prog` a
simple shell-safe command name when embedding snippets into shell startup files.

## Configuration templates

```julia
text = generate_default_config(ToolOptions)
save_default_config("mytool.toml", ToolOptions)
```

Templates describe business argument defaults and placeholder values. Review
them before using them as operational configuration: a required input may have
an empty placeholder, and not every displayed value is valid for every workflow.
`save_default_config` refuses to overwrite an existing file unless `force=true`.
Julia launch defaults are packaging metadata, not business TOML entries.
See [Sources and Relations](sources.md) for supported merge behavior.

## Use OraCLI with Julia Pkg Apps

OraCLI parsing does not depend on an app installer. An application managed by
Pkg Apps can call the same `run_app` entry point; it does not need to call
`generate_app` or generate another launcher.

For a Julia version supporting the relevant app interface, an entry module can
use this pattern:

```julia
module MyPkgApp
using OraCLI

@CMD_MAIN Options begin
    @CMD_AUTOHELP
    @ARG_FLAG verbose "--verbose"
end

handle(options) = println(options.verbose)
function (@main)(args)
    return run_app(handle, Options, args)
end
end
```

Declare the app entry in the application's `Project.toml` according to the
[Pkg Apps manual](https://pkgdocs.julialang.org/dev/apps/), for example an
`[apps.mytool]` entry for a package entry module. Installation, Julia-option
separation, and the wrapper's invocation grammar belong to Pkg, not OraCLI.
Pkg's app interface is experimental; consult the documentation matching your
Julia/Pkg version before publishing an app.

`@ARG_JULIA` alias handling belongs to **OraCLI-generated launchers**. A Pkg Apps
wrapper does not read OraCLI's schema and cannot automatically translate
`--jobs` into `--threads`. Use the Pkg wrapper's own Julia argument mechanism
when choosing that distribution method. Likewise, putting a static string in
`run_app` skips rendering but does not bypass the Pkg wrapper's Julia startup.

## Choosing one installation path

Use Pkg Apps when its package/app lifecycle is the desired user experience. Use
`generate_app` when you want an explicitly controlled local launcher, custom
Julia argument aliases, and static root help outside Julia. Avoid overwriting
Pkg-managed wrappers with OraCLI-generated files: they have different ownership
and update mechanisms.
