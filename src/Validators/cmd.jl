"""
    V_cmd_inpath()

Return a ValidatorSpec that checks whether command name can be found in `PATH`.
"""
function V_cmd_inpath()
    return ValidatorSpec(
        "V_cmd_inpath",
        "Command must be available in PATH",
        x -> Sys.which(String(x)) !== nothing,
    )
end

"""
    V_cmd_executable()

Return a ValidatorSpec that checks whether command name resolves to an executable file.
"""
function V_cmd_executable()
    return ValidatorSpec(
        "V_cmd_executable",
        "Command must resolve to an executable in PATH",
        x -> begin
            p = Sys.which(String(x))
            p !== nothing && isfile(p) && isexecutable(p)
        end,
    )
end

function _cmd_parse_version(s::AbstractString)
    t = strip(s)
    try
        return VersionNumber(t)
    catch
        m = match(r"(\d+(?:\.\d+){0,3})", t)
        m === nothing && return nothing
        try
            return VersionNumber(m.captures[1])
        catch
            return nothing
        end
    end
end

function _cmd_extract_version_text(out::AbstractString, vreg::Regex)
    m = match(vreg, out)
    m === nothing && return nothing
    if !isempty(m.captures)
        for c in m.captures
            c === nothing || return c
        end
    end
    return m.match
end

function _cmd_get_version(
    cmdname::AbstractString;
    vcmd::AbstractString="--version",
    vreg::Regex=r"(\d+(?:\.\d+){0,3})",
)
    cpath = Sys.which(cmdname)
    cpath === nothing && return nothing
    args = isempty(strip(vcmd)) ? String[] : split(vcmd)
    full = `$(cpath) $(args...)`
    out = try
        read(full, String)
    catch
        try
            read(pipeline(full; stderr=IOBuffer()), String)
        catch
            return nothing
        end
    end
    vtxt = _cmd_extract_version_text(out, vreg)
    vtxt === nothing && return nothing
    return _cmd_parse_version(vtxt)
end

function _cmd_version_cmp(
    op::Function, v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    want = try
        VersionNumber(string(v))
    catch
        return ValidatorSpec(
            "V_cmd_version_cmp", "Target command version is invalid", _ -> false
        )
    end

    opname = if op === (>=)
        ">="
    elseif op === (<=)
        "<="
    elseif op === (==)
        "=="
    elseif op === (>)
        ">"
    elseif op === (<)
        "<"
    else
        "comparison"
    end

    vname = if op === (>=)
        "V_cmd_version_ge"
    elseif op === (<=)
        "V_cmd_version_le"
    elseif op === (==)
        "V_cmd_version_eq"
    elseif op === (>)
        "V_cmd_version_gt"
    elseif op === (<)
        "V_cmd_version_lt"
    else
        "V_cmd_version_cmp"
    end

    msg = "Command version must be $opname " * string(want)
    return ValidatorSpec(
        vname, msg, x -> begin
            got = _cmd_get_version(String(x); vcmd=vcmd, vreg=vreg)
            got === nothing && return false
            op(got, want)
        end
    )
end

"""
    V_cmd_version_ge(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")

Return a ValidatorSpec that checks command version `>= v`.
"""
function V_cmd_version_ge(
    v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    return _cmd_version_cmp(>=, v; vcmd=vcmd, vreg=vreg)
end

"""
    V_cmd_version_le(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")

Return a ValidatorSpec that checks command version `<= v`.
"""
function V_cmd_version_le(
    v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    return _cmd_version_cmp(<=, v; vcmd=vcmd, vreg=vreg)
end

"""
    V_cmd_version_eq(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")

Return a ValidatorSpec that checks command version `== v`.
"""
function V_cmd_version_eq(
    v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    return _cmd_version_cmp(==, v; vcmd=vcmd, vreg=vreg)
end

"""
    V_cmd_version_gt(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")

Return a ValidatorSpec that checks command version `> v`.
"""
function V_cmd_version_gt(
    v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    return _cmd_version_cmp(>, v; vcmd=vcmd, vreg=vreg)
end

"""
    V_cmd_version_lt(v; vcmd="--version", vreg=r"(\\d+(?:\\.\\d+){0,3})")

Return a ValidatorSpec that checks command version `< v`.
"""
function V_cmd_version_lt(
    v; vcmd::AbstractString="--version", vreg::Regex=r"(\d+(?:\.\d+){0,3})"
)
    return _cmd_version_cmp(<, v; vcmd=vcmd, vreg=vreg)
end
