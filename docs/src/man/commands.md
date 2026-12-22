# Defining Commands

## 1. Describe the interface

Use `@CMD_MAIN Options begin ... end` at module scope. Inside the block, use DSL
macros rather than arbitrary assignments, loops, or imports. Define helper
functions and constants outside the block, then reference them in declarations.

`@CMD_USAGE`, `@CMD_DESC`, `@CMD_EPILOG`, and `@CMD_VERSION` accept string
literals. Metadata is optional; without explicit usage, help derives a usage
shape from the schema. `-h` and `--help` are built in. A declared version enables
`-V` and `--version`. `@CMD_AUTOHELP` controls empty invocation independently of
explicit help flags.

## 2. Add options

```@example command_options
using Oracli
@CMD_MAIN ServerOptions begin
    @ARG_REQ String host "--host" help="Bind address"
    @ARG_OPT Int port "-p" "--port" default=8080 help_name="PORT"
    @ARG_OPT String certificate "--certificate" help_name="FILE"
    @ARG_FLAG quiet "-q" "--quiet"
    @ARG_COUNT verbosity "-v" "--verbose"
    @ARG_MULTI String tag "--tag"
end
options = parse_cli(ServerOptions, ["--host", "localhost", "-vv", "--tag", "one", "--tag", "two"])
(options.host, options.port, options.certificate, options.verbosity, options.tag)
```

Required and optional single-value options reject repeated occurrences, including
repetitions using different aliases. Flags can repeat and remain `true`.
Counters count occurrences. Each occurrence of a multi option consumes one
value; omission produces an empty vector.

Flag spellings must be nonempty string literals with a leading dash. A short
flag has one character after `-`. Aliases cannot be reused within the same
command scope. `help` describes the argument; `help_name` changes its visible
name/metavariable without changing the Julia field name or conversion type.

## 3. Add positional arguments

```@example command_positionals
using Oracli
@CMD_MAIN FilesOptions begin
    @POS_REQ String input
    @POS_OPT String output default="result.txt"
    @POS_REST String extra
end
options = parse_cli(FilesOptions, ["input.txt", "output.txt", "a.txt", "b.txt"])
(options.input, options.output, options.extra)
```

Positionals are consumed in declaration order. Required positionals precede
optional ones. There can be only one rest positional and it must be last.
Use `@POS_REST` when extra positional input is meaningful application data;
`@ALLOW_EXTRA` relaxes rejection but does not create a field collecting extras.

## 4. Convert and validate

Business option values are converted to their declared types. `String` values
remain strings; numeric types use the parser's conversion helpers. Optional
defaults are converted as well. Do not assume arbitrary user-defined types work
without checking their parsing/conversion interface.

Use `vfun` and `vmsg` on supported business declarations, or separate
`@ARG_TEST` and `@ARG_STREAM` macros after declaring the argument. Separate
declarations make reusable validator composition easier to read. See
[Validation](validation.md).

## 5. Organize help and constraints

```julia
@ARG_GROUP "Connection" host port certificate
@ARG_GROUP "Output" quiet verbosity
@ARGREL_ATMOSTONE quiet verbosity
```

A group changes presentation, not parsing. Group members must be declared
business arguments; a member cannot belong to multiple groups. Presence
relations apply to option-style business arguments and are explained in
[Sources and Relations](sources.md).

## 6. Add a subcommand

```@example command_subcommands
using Oracli
@CMD_MAIN ToolOptions begin
    @ARG_FLAG verbose "-v" "--verbose"
    @CMD_SUB "inspect" "Inspect a file" begin
        @CMD_AUTOHELP
        @ARG_FLAG summary "--summary"
        @POS_REQ String input
    end
end
options = parse_cli(ToolOptions, ["--verbose", "inspect", "--summary", "data.csv"])
(options.verbose, options.subcommand, options.subcommand_args)
```

Each subcommand can define metadata, arguments, validation, groups, and relations.
Put root arguments before the subcommand for the clearest invocation contract.
`tool inspect --help` renders subcommand help without invoking the business
loader. Julia startup options are root declarations only and must be supplied
before the subcommand name when using a generated launcher.

## Token forms

Business parsing supports long equals forms (`--port=8080`), separate option
values, and short flag bundles. `--` marks the end of option interpretation;
use it for positional strings beginning with `-`. Negative numbers can be values
in numeric value contexts. Empty option values are rejected by default; opt in
with `parse_cli(...; allow_empty_option_value=true)` where supported.

The launcher's pre-Julia parser deliberately accepts a smaller grammar for
startup declarations: use `-j 4`, `--jobs 4`, or `--jobs=4`, not `-j4` or launch
options embedded in a short bundle. See [Building Launchers](launchers.md).
