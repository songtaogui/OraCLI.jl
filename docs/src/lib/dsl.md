# Command DSL Reference

```@autodocs
Modules = [Oracli]
Private = false
Order = [:macro]
```

## Legacy Compiler Diagnostics

These exported diagnostic helpers are retained for compatibility. Applications normally
use the declaration macros instead of calling compiler diagnostics directly.

```@autodocs
Modules = [Oracli]
Private = false
Order = [:function]
Pages = ["Compiler/errors.jl"]
```
