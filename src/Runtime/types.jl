"""
    ArgHelpTemplate(; header, section_usage, section_version, section_description,
                    section_positionals, section_options, section_subcommands, section_epilog)

Section-based help renderer. Each callback writes to `(io, def, path)` and may
inspect the IO display context. Supply a no-op callback for an omitted section.
Use [`build_help_template`](@ref) for the standard configurable implementation.
"""
Base.@kwdef struct ArgHelpTemplate{H,U,V,D,P,O,S,E}
    header::H
    section_usage::U
    section_version::V
    section_description::D
    section_positionals::P
    section_options::O
    section_subcommands::S
    section_epilog::E
end

"""Business argument category: flag, count, option, multi-option, or required/optional/rest positional."""
@enum ArgKind begin
    AK_FLAG
    AK_COUNT
    AK_OPTION
    AK_OPTION_MULTI
    AK_POS_REQUIRED
    AK_POS_OPTIONAL
    AK_POS_REST
end

"""Abstract syntax tree for business-argument presence relations."""
abstract type RelationExpr end

"""Presence expression requiring every named member. Construct with `members::Vector{Symbol}`."""
Base.@kwdef struct RelAll <: RelationExpr
    members::Vector{Symbol} = Symbol[]
end

"""Presence expression requiring at least one named member."""
Base.@kwdef struct RelAny <: RelationExpr
    members::Vector{Symbol} = Symbol[]
end

"""Negation of the presence expression stored in `inner`."""
Base.@kwdef struct RelNot <: RelationExpr
    inner::RelationExpr
end

"""Return unique argument names referenced by a presence expression."""
function relation_expr_members(expr::RelationExpr)::Vector{Symbol}
    out = Symbol[]
    function walk(x::RelationExpr)
        if x isa RelAll
            append!(out, x.members)
        elseif x isa RelAny
            append!(out, x.members)
        elseif x isa RelNot
            walk(x.inner)
        end
    end
    walk(expr)
    return unique(out)
end

"""Format a presence expression using `all`, `any`, and `not` notation."""
function relation_expr_string(expr::RelationExpr)::String
    if expr isa RelAll
        return "all(" * join(string.(expr.members), ", ") * ")"
    elseif expr isa RelAny
        return "any(" * join(string.(expr.members), ", ") * ")"
    elseif expr isa RelNot
        return "not(" * relation_expr_string(expr.inner) * ")"
    else
        return "<?>"
    end
end

"""
    ArgDef(; kind, name, T, flags=String[], default=nothing, help="",
           help_name="", required=false, env=nothing, fallback=nothing)

Business argument metadata used by help, source merging, and completion. `T` is
the value type; `flags` contains CLI aliases. This describes an argument but
does not generate a parser by itself.
"""
Base.@kwdef struct ArgDef
    kind::ArgKind
    name::Symbol
    T::Any
    flags::Vector{String} = String[]
    default::Any = nothing
    help::String = ""
    help_name::String = ""
    required::Bool = false
    env::Union{Nothing,String} = nothing
    fallback::Union{Nothing,Symbol} = nothing
end

"""
    JuliaLaunchOption(; name, mode, flags=String[], julia_arg, default=nothing,
                      has_default=false, help="", help_name="")

Root launcher metadata. `mode` is `:OPT` or `:FLAG`; `julia_arg` is one Julia
startup option token. Defaults are captured when generating assets. This option
is consumed by the launcher, not stored in the business result.
"""
Base.@kwdef struct JuliaLaunchOption
    name::Symbol
    mode::Symbol
    flags::Vector{String} = String[]
    julia_arg::String
    default::Any = nothing
    has_default::Bool = false
    help::String = ""
    help_name::String = ""
end

"""Presence-relation metadata: a `kind`, optional `lhs`/`rhs` expressions, named `members`, and `help`."""
Base.@kwdef struct ArgRelationDef
    kind::Symbol
    lhs::Union{Nothing,RelationExpr} = nothing
    rhs::Union{Nothing,RelationExpr} = nothing
    members::Vector{Symbol} = Symbol[]
    help::String = ""
end

"""A help-only business argument group with a `title` and named `members`."""
Base.@kwdef struct ArgGroupDef
    title::String
    members::Vector{Symbol} = Symbol[]
end

"""Subcommand metadata including name, description, arguments, relations, groups, and scope switches."""
Base.@kwdef struct SubcommandDef
    name::String
    description::String = ""
    usage::String = ""
    epilog::String = ""
    version::String = ""
    body::Union{Nothing,Expr} = nothing
    args::Vector{ArgDef} = ArgDef[]
    allow_extra::Bool = false
    auto_help::Bool = false
    relations::Vector{ArgRelationDef} = ArgRelationDef[]
    arg_groups::Vector{ArgGroupDef} = ArgGroupDef[]
end

"""
    CliDef(; cmd_name="", usage="", description="", epilog="", version="",
           args=ArgDef[], subcommands=SubcommandDef[], allow_extra=false,
           auto_help=false, relations=ArgRelationDef[], arg_groups=ArgGroupDef[],
           julia_args=JuliaLaunchOption[])
    CliDef(CommandType)
    CliDef(command)

Command interface metadata shared by help, completion, configuration templates,
and launchers. Type/instance overloads retrieve a registered definition through
[`clidef`](@ref). Treat registered metadata as read-only: changing it does not
regenerate a parser.
"""
Base.@kwdef struct CliDef
    cmd_name::String = ""
    usage::String = ""
    description::String = ""
    epilog::String = ""
    version::String = ""
    args::Vector{ArgDef} = ArgDef[]
    subcommands::Vector{SubcommandDef} = SubcommandDef[]
    allow_extra::Bool = false
    auto_help::Bool = false
    relations::Vector{ArgRelationDef} = ArgRelationDef[]
    arg_groups::Vector{ArgGroupDef} = ArgGroupDef[]
    julia_args::Vector{JuliaLaunchOption} = JuliaLaunchOption[]
end

"""
    CLIDEFREGISTRY

Legacy fallback mapping manually registered concrete types to metadata. Generated
commands instead define a specialized `clidef` method backed by constant metadata;
they never rely on cross-module registry mutation during package precompilation.
Prefer `clidef(T)` or `CliDef(T)` for lookup. New integrations should define a method
rather than mutate this compatibility registry.
"""
const CLIDEFREGISTRY = IdDict{DataType,CliDef}()

"""
    clidef(CommandType)
    clidef(command)

Return a command's [`CliDef`](@ref). OraCLI-generated types supply a specialized
method; the fallback registry lookup raises `ArgumentError` if no definition exists.
"""
function clidef(::Type{T}) where {T}
    get(CLIDEFREGISTRY, T, nothing) === nothing &&
        throw(ArgumentError("no CliDef registered for type $(T)"))
    return CLIDEFREGISTRY[T]
end

function clidef(x)
    return clidef(typeof(x))
end

function CliDef(::Type{T}) where {T}
    return clidef(T)
end

function CliDef(x)
    return CliDef(typeof(x))
end
