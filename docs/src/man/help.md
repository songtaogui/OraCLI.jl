# Help, Templates, and Styling

## Configure standard help

`HelpTemplateOptions` is the high-level configuration object. Pass it to
`parse_cli`, `run_cli`, `run_app`, `generate_static_help`, or `generate_app` as
appropriate:

```julia
help = HelpTemplateOptions(
    style=HELP_COLORED,
    wrap_width=100,
    title_options="Command options:",
    show_status_labels=true
)
text = render_help(clidef(Options); template=build_help_template(help))
```

The object combines a style, a theme, a baseline `HelpFormatOptions`, and optional
field overrides. A non-`nothing` `template` is authoritative: it is returned
unchanged, and the other style/layout overrides do not modify its callbacks.

## Style and theme

`HELP_PLAIN` produces the standard uncolored layout. `HELP_COLORED` inserts ANSI
style sequences into the rendered string. `HelpTheme` supplies the sequences
for section titles, item names, labels, emphasis, and reset. A colored string
contains those sequences even when rendered into a buffer; dynamic rendering
does not automatically infer a color policy from `NO_COLOR`.

For dynamic help, the application chooses whether to pass a plain or colored
configuration. For generated launchers, output selection is automatic as
described below. These are distinct responsibilities.

Label styles are `HLS_HIDDEN`, `HLS_PLAIN`, `HLS_BOLD`, and `HLS_COLORED`.
`required_style`, `default_style`, `type_style`, and `count_style` independently
control their labels. Color availability still depends on the overall style.

## Layout controls

| Configuration | Purpose |
|:--|:--|
| `indent_item`, `indent_text`, `section_gap` | Indentation and separation |
| `item_column_width` and baseline min/max fields | Option/positional name columns |
| `item_desc_gap`, `subcommand_col_gap` in `HelpFormatOptions` | Space between columns |
| `title_usage`, `title_options`, `title_positionals`, `title_subcommands`, `title_constraints`, `title_version` | Standard section titles |
| `show_option_metavar`, `show_status_labels`, `show_constraints`, `show_relations` | Metadata visibility |
| `wrap_description`, `wrap_epilog`, `wrap_width` | Wrapping policy |
| `type_formatter`, `default_formatter` in `HelpFormatOptions` | Custom type/default text |

For baseline fields not exposed as direct overrides, construct a format first:

```julia
format = HelpFormatOptions(
    item_desc_gap=3,
    item_column_width_max=30,
    type_formatter=type -> string(type),
    default_formatter=value -> repr(value)
)
help = HelpTemplateOptions(format=format, wrap_width=96)
```

Julia launch options use a dedicated `Julia Launch Options:` section rather
than business argument groups. A target such as `--startup-file=no` is packaging
metadata, while the user-facing alias and supplied `help` describe the option.

## Dynamic width and IO contexts

A positive width is explicit and stable. A resolved width of `0` uses the
destination's display size, with 80 as fallback. `nothing` on a high-level
override means use the baseline format's value; it does not disable wrapping.

```julia
buffer = IOBuffer()
destination = IOContext(buffer, :displaysize => (24, 100))
text = render_help(clidef(Options); context=destination)
status = run_app(handler, Options, ["--help"]; io=destination)
```

Each section receives a context-aware capture buffer. `run_app` passes its help
destination through both the early-help and normal parsing paths. When you
compose `run_cli` and `parse_cli` manually, pass the same stream as `io` and
`help_io`; already rendered exception text is not reformatted by `run_cli`.

Width is a layout target, not a guarantee that every line fits. Long unbreakable
tokens, custom sections, and deliberately unwrapped content can exceed it.

## Full custom templates

```julia
empty_section = (io, def, path) -> nothing
template = ArgHelpTemplate(
    header=(io, def, path) -> println(io, isempty(path) ? def.cmd_name : path),
    section_usage=(io, def, path) -> println(io, "Usage: ", def.usage),
    section_version=empty_section,
    section_description=(io, def, path) -> println(io, def.description),
    section_positionals=empty_section,
    section_options=empty_section,
    section_subcommands=empty_section,
    section_epilog=empty_section
)
help = HelpTemplateOptions(template=template)
```

Provide all callbacks, even if some are no-ops. Use `displaysize(io)` for custom
width-sensitive layout; do not inspect an unrelated global stdout. The template
must implement any wrapping it needs. Keep template callbacks deterministic and
avoid embedding secrets from defaults into published assets.

## Static help assets

`generate_static_help(Options; help=help)` returns Julia source defining a string
constant. It freezes the configured layout and color sequences. Include that
source and pass its string to `run_app(...; static_help=ROOT_HELP)` if you want
to skip runtime rendering while still starting Julia.

`generate_app(...; static_help=true, help=help)` renders the root page and every
declared subcommand page at build time. Each page has a plain text asset and,
when styling is present, a styled text asset from the same rendering. The root
page also has a Julia string asset. `cli subcommand -h` selects that command's
page without starting Julia. ANSI CSI and OSC sequences are removed for the plain version. Custom
templates should restrict terminal controls to those supported escape forms.
This preserves the configured text and layout across asset types.

Static rendering uses an 80-column context when no positive width is specified.
It never probes the build terminal. An explicit width such as 100 takes
precedence. **Static help is not reflowed at invocation time**, and no multiple
width variants are generated.

The launcher chooses the styled asset only for an eligible terminal:

- Redirected stdout always uses plain text.
- A nonempty `NO_COLOR` disables styling; `TERM=dumb` also disables it.
- Bash checks whether stdout is a terminal.
- C checks stdout and, on Windows, enables virtual-terminal processing when
  supported, restoring the previous console mode afterward.
- The Windows native PowerShell helper uses a conservative terminal-environment
  check; select C for direct console capability detection.

Resize-aware help requires the dynamic path, for example
`generate_app(...; static_help=false)`. Regenerate static assets after changing
declarations, defaults, templates, themes, or the executable's displayed name.
