# Validation

Oracli exposes a reusable validation library independently of the command
DSL. Its central type is **`ValidatorSpec`**, not a type named `Validation`.
The same validator can be used by an Oracli declaration or by ordinary Julia
code through `validator_fn`.

## Attach a validator

```@example validation
using Oracli
@CMD_MAIN ValidationOptions begin
    @ARG_OPT Int port "--port" default=8080
    @ARG_MULTI String tag "--tag"
    @ARG_TEST port vfun=V_num_range(1, 65535)
    @ARG_STREAM tag vfun=V_str_nonempty()
end
parse_cli(ValidationOptions, ["--port", "9000", "--tag", "release"]).port
```

`@ARG_TEST` checks scalar arguments and skips `nothing`; for `@ARG_MULTI` and
`@POS_REST` declarations it checks each element. `@ARG_STREAM` explicitly requests
element-wise validation and accepts only streaming declarations. Neither macro is
an aggregate-vector predicate. Perform aggregate business checks explicitly after parsing.
All fallback dependencies resolve before validators run, including inline validators.
A failure becomes an argument error before the handler or deferred business loader runs.

Both accept `vfun=...` and an optional `vmsg="..."`. Predicate and message metadata
must use these keyword forms; unsupported positional forms are rejected during expansion.
An explicit message takes priority over a validator's built-in message; a
fallback error is used when no useful message is supplied.

## `ValidatorSpec` and normalization

A validator stores `name::String`, `msg::String`, and a predicate `fn`. The
predicate should return `Bool`: `true` means acceptance, `false` means rejection.

```@example validation
bounded = V_num_range(1, 10)
(validator_name(bounded), validator_message(bounded), validator_fn(bounded)(5))
```

`validator` normalizes these inputs:

| Input | Interpretation |
|:--|:--|
| A `ValidatorSpec` | Returned unchanged |
| A function | Wrapped with an inferred name and no explicit message |
| `"message" => predicate` | Wrapped with a user-facing message |
| `"name" => ("message" => predicate)` | Wrapped with both name and message |

Use `validator_fn(spec)(value)` when testing directly. Do not assume a descriptor
itself is a callable function. `validator_resolve_message` is available to tools
that need the same explicit-message/built-in/fallback selection behavior.

## Logical composition

```@example validation
acceptable = V_AND(V_num_finite(), V_num_positive(), V_num_max(100))
alternative = V_OR(V_any_equal("auto"), V_str_prefix("preset-"))
excluded = V_NOT(V_any_oneof(["debug", "unsafe"]))
(validator_fn(acceptable)(12), validator_fn(alternative)("auto"), validator_fn(excluded)("release"))
```

`V_AND` stops at the first failing child; `V_OR` stops at the first successful
child; `V_NOT` negates one child. Inputs are normalized with `validator`, so
descriptors and plain functions can be mixed. Composite messages include child
messages. An empty `V_AND()` succeeds and an empty `V_OR()` fails.

## Built-in families

| Family | Representative constructors | Use |
|:--|:--|:--|
| Numeric bounds | `V_num_min`, `V_num_max`, `V_num_range`, `V_num_gt`, `V_num_le` | Range and threshold checks |
| Numeric properties | `V_num_positive`, `V_num_nonzero`, `V_num_finite`, `V_num_notnan`, `V_num_integer`, `V_num_percentage` | Sign, representation, and special values |
| Membership/equality | `V_any_oneof`, `V_any_in`, `V_any_notin`, `V_any_equal`, `V_any_notequal` | Enumerated choices |
| Strings | `V_str_nonempty`, `V_str_len_range`, `V_str_prefix`, `V_str_suffix`, `V_str_regex`, `V_str_nowhitespace` | Text structure and length |
| Structured text | `V_str_url`, `V_str_email`, `V_str_uuid` | String-shape checks, not network verification |
| Paths | `V_path_exists`, `V_path_isfile`, `V_path_isdir`, `V_path_absolute`, `V_path_within`, `V_path_nosymlink` | Filesystem and path constraints |
| Files | `V_file_readable`, `V_file_creatable`, `V_file_output_safe`, `V_file_nonempty`, `V_file_size_between` | Input/output suitability |
| Directories | `V_dir_readable`, `V_dir_writable`, `V_dir_creatable`, `V_dir_contains`, `V_dir_empty` | Directory requirements |
| Commands | `V_cmd_inpath`, `V_cmd_executable`, `V_cmd_version_ge` and related comparisons | External tool availability/version |
| Index files | `V_file_has_index`, `V_file_has_any_index`, `V_file_has_all_indexes`, `V_file_has_index_groups` | Companion-file checks |
| Domain-specific indexes | `V_bioidx_fa`, `V_bioidx_xam`, `V_bioidx_blastdb`, `V_bioidx_bwa` and other `V_bioidx_*` helpers | Recognized index layouts |

The [API Index](../lib/public.md) lists the complete exported catalogue and each
constructor's arguments. Similar names do not imply identical signatures.
For example, `V_num_range(lo, hi; closed=true)` controls inclusive bounds;
filesystem and command constructors have their own policies and keywords.

## Write a custom validator

```@example validation
function multiple_of(divisor)
    divisor > 0 || throw(ArgumentError("divisor must be positive"))
    return ValidatorSpec(
        "multiple_of",
        "Value must be a multiple of $(divisor)",
        value -> value % divisor == 0
    )
end
validator_fn(multiple_of(4))(12)
```

Then attach `vfun=multiple_of(4)` to an integer argument. Validate the validator's
own configuration at construction time; return `false` for rejected user input.
Do not hide programming bugs behind a blanket `try/catch`. Keep expensive imports
out of schema construction and use checks that match the parsed field type.

## Cost and filesystem considerations

Numeric and simple string predicates are usually the cheapest checks. Directory
scans, file reads, command version probes, and index discovery perform external
work. Exact root help bypasses their execution, but normal parsing does not.
Compose checks in an order that rejects cheap failures first.

Filesystem validators describe a point-in-time observation, not a security
guarantee or a reservation of a path. Always handle errors when opening files or
starting commands in business code, even after validation succeeds. A name
accepted on one platform may require an executable path on another.
