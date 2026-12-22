# Building Validators

## Describe a predicate

`ValidatorSpec` stores a name, a message, and a predicate. Use it directly
without importing Oracli's macros:

```@example validators
using Oracli
positive_limit = V_AND(V_num_positive(), V_num_max(100))
(validator_fn(positive_limit)(12), validator_message(positive_limit))
```

Predicates return `true` for accepted input and `false` otherwise. The descriptor
is not itself a function; invoke `validator_fn(spec)(value)`. Access metadata with
`validator_name` and `validator_message`.

## Normalize and compose

`validator` accepts an existing descriptor, a function, a `message => function`
pair, or a `name => (message => function)` pair. `V_AND` and `V_OR` normalize
children and short-circuit in order; `V_NOT` negates one child. An empty AND is
true and an empty OR is false. Combined messages include child descriptions.

```@example validators
custom = validator("even" => ("Value must be even" => iseven))
combined = V_AND(V_num_positive(), custom)
validator_fn(combined)(8)
```

## Built-in catalogue

| Prefix | Purpose |
|:--|:--|
| `V_num_*` | Numeric bounds, comparisons, sign, finite/integer properties |
| `V_any_*` | Membership, exclusion, equality |
| `V_str_*` | Length, prefixes, regexes, character properties, structured strings |
| `V_path_*` | Existence, type, absolute/relative paths, traversal and containment |
| `V_file_*` | Readability, output suitability, size, lines, timestamps, index files |
| `V_dir_*` | Accessibility, creation, contents, emptiness |
| `V_cmd_*` | Command lookup, executability, version comparisons |
| `V_bioidx_*` | Companion index layouts for common data/tool formats |

Consult the [API Index](../lib/public.md) for each constructor's exact signature.
String-shape validation does not verify remote resources. File and command
checks may perform I/O or spawn a process; they are not interchangeable with
cheap numeric predicates. Filesystem checks do not eliminate races between
validation and the actual business operation.

## Define reusable validators

```@example validators
function prefix_validator(prefix)
    return ValidatorSpec("prefix", "Value must begin with $(repr(prefix))",
        value -> startswith(value, prefix))
end
validator_fn(prefix_validator("sample-"))("sample-12")
```

Keep validator configuration errors separate from invalid user values. Prefer
pure predicates where practical and let unexpected implementation errors remain
exceptions. Compose cheap rejection checks before expensive ones.

In an Oracli command, attach a descriptor with `@ARG_TEST name vfun=spec` for a
whole value or `@ARG_STREAM name vfun=spec` for vector elements. An explicit
`vmsg` overrides the descriptor message. Value checks skip `nothing` and run
before business loading; they do not apply to `@ARG_JULIA` declarations.

## A configurable validator with an explicit contract

```@example validators
function bounded_length(minimum::Integer, maximum::Integer)
    0 <= minimum <= maximum || throw(ArgumentError("expected 0 <= minimum <= maximum"))
    return ValidatorSpec(
        "bounded_length",
        "Length must be between $minimum and $maximum characters",
        value -> minimum <= length(value) <= maximum,
    )
end

check = bounded_length(2, 5)
@assert validator_fn(check)("αβ")
@assert !validator_fn(check)("x")
validator_message(check)
```

The constructor rejects an invalid validator configuration; its predicate returns
`false` for a validly typed candidate that fails the rule. This example counts Julia
characters, not bytes or terminal display columns. Document that distinction for
string validators. If a predicate accepts multiple types, state them explicitly;
do not turn unexpected programming errors into silent validation failures.

The type parameter `ValidatorSpec{F}` preserves the predicate's concrete type, so a
closure or callable object can be stored without an abstract `Function` field. The
convenience `validator` overload for bare predicates accepts functions; wrap other
callable objects explicitly with `ValidatorSpec`.

## Errors, messages, and execution order

- The schema converts CLI/source values before invoking predicates. A numeric
  validator therefore receives the declared numeric type, not an argv string.
- All fallback chains finish before inline or post-declaration checks execute.
- Optional `nothing` values skip scalar checks; empty streams have no elements to reject.
- An explicit DSL `vmsg` takes precedence over the descriptor message, followed by the
  framework fallback message. Error diagnostics retain the public argument name,
  validator name, and rejected values even though generated locals have private names.
- `V_AND` and `V_OR` short-circuit left to right. Put cheap shape/existence checks
  before expensive file scanning or command invocation.
- A predicate exception propagates as an implementation/runtime error, rather than
  being reported as a simple rejected value. Validation is not a sandbox.

## Adding or extending a built-in family

1. Place the implementation in the relevant `src/Validators/<family>.jl` file. Add a
   new file and explicit include only when a genuinely new family warrants it.
2. Use a descriptive `V_<family>_<rule>` constructor returning `ValidatorSpec`.
   Preserve existing constructor names and keyword behavior when extending a family.
3. Write a docstring with signatures, accepted input types, inclusive/exclusive
   boundaries, default keywords, invalid-configuration policy, return semantics,
   filesystem/process effects, and platform limitations. Do not shorten an existing
   contract merely to match another function's formatting.
4. Export the constructor in `src/Oracli.jl`, update the [Validator Catalogue](validator_catalogue.md),
   and add focused tests beside the existing `test/units/arg_validator_*` files.
5. Cover accepted/rejected inputs, boundary values, composition, message precedence,
   and CLI integration. Filesystem tests should use temporary directories; command
   tests should use controlled executables and avoid external services.
6. Run the full suite, the documentation examples/API coverage check, and the BlueStyle
   formatter. For I/O-heavy additions, also assess first-use latency and avoid adding
   uncontrolled work to application precompile workloads.

There is no implicit plugin registry: a downstream application can define and compose
its own descriptors without modifying Oracli. Keep domain-specific additions optional
at the application level unless their contracts are sufficiently general for this library.
