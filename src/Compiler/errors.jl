"""Raise an `ArgumentError` with a stringified compiler/DSL diagnostic; never returns."""
@inline argerr(msg::AbstractString) = throw(ArgumentError(String(msg)))

"""Report that DSL context `ctx` requires the declaration component described by `what`."""
@inline function reqarg(ctx::AbstractString, what::AbstractString)
    argerr("$(ctx) expects $(what)")
end

"""Reject a malformed DSL component, including its `repr` and declaration context."""
@inline function badarg(ctx::AbstractString, what::AbstractString, got)
    argerr("$(ctx) invalid $(what): $(repr(got))")
end

"""Raise `ArgumentError` for a keyword repeated within one DSL declaration."""
@inline function dupkw(ctx::AbstractString, kw::Symbol)
    argerr("$(ctx) duplicate keyword: $(kw)")
end

"""Raise `ArgumentError` for a keyword not accepted by the named DSL context."""
@inline function unknownkw(ctx::AbstractString, kw::Symbol)
    argerr("$(ctx) unknown keyword: $(kw)")
end

"""Reject a duplicated declaration component with the supplied human-readable context."""
@inline function duplicate(ctx::AbstractString, what::AbstractString)
    argerr("$(ctx) duplicated $(what)")
end

"""Raise an explicitly labelled internal compiler error rather than silently emitting code."""
@inline function internalerr(msg::AbstractString)
    argerr("internal error: $(msg)")
end
