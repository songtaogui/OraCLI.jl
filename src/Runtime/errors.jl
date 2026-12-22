"""Input conversion, validation, or syntax failure, carrying a `message::String`. Execution wrappers return status 2."""
struct ArgParseError <: Exception
    message::String
end

"""
    ArgHelpRequested(def::CliDef, path="")
    ArgHelpRequested(message::String)

Help/version control-flow exception. `def` and `path` describe unresolved help;
nonempty `message` contains already rendered text. Execution wrappers print it
and return status 0 without invoking business code.
"""
struct ArgHelpRequested <: Exception
    def::CliDef
    path::String
    message::String
end

ArgHelpRequested(def::CliDef, path::String="") = ArgHelpRequested(def, path, "")
ArgHelpRequested(message::String) = ArgHelpRequested(CliDef(), "", message)

Base.showerror(io::IO, e::ArgParseError) = print(io, "Argument parsing error: ", e.message)
function Base.showerror(io::IO, e::ArgHelpRequested)
    if !isempty(e.message)
        print(io, e.message)
    elseif !isempty(e.path) ||
        !isempty(e.def.cmd_name) ||
        !isempty(e.def.args) ||
        !isempty(e.def.subcommands)
        print(io, render_help(e.def; path=e.path, context=io))
    end
end
