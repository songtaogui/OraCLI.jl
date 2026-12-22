module PrecompileProbe

using Oracli

@CMD_MAIN Options begin
    @ARG_OPT String first "--first" fallback = second
    @ARG_OPT String second "--second" default = "final"
    @CMD_SUB "child" begin
        @ARG_OPT String text "--text"
    end
end

end
