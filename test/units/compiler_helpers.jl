@testset "compiler AST normalization" begin
    macro_name = Symbol("@ARG_OPT")
    for node in (
        macro_name,
        QuoteNode(macro_name),
        Expr(:., :OraCLI, QuoteNode(macro_name)),
        Expr(:quote, macro_name),
    )
        @test OraCLI.extract_macro_symbol(node) == macro_name
    end
    for node in (1, QuoteNode(1), Expr(:.), Expr(:quote, :a, :b))
        @test OraCLI.extract_macro_symbol(node) === nothing
    end
    call = Expr(:macrocall, macro_name, LineNumberNode(1), :Int, :jobs, "--jobs")
    info = OraCLI.macrocall_info(call)
    @test info.name == macro_name
    @test info.args == Any[:Int, :jobs, "--jobs"]
    @test info.node === call
    @test OraCLI.macrocall_info(Expr(:call, :f)) === nothing
    @test OraCLI.getmacroname(Expr(:macrocall)) === nothing
    @test isempty(OraCLI.macrocall_user_args(Expr(:macrocall, macro_name)))
    @test isempty(OraCLI.macrocall_user_args(Expr(:call, :f)))
    block = Expr(:block, LineNumberNode(1), nothing, Expr(:block, call, 42))
    @test collect(OraCLI.getmacrocalls(block)) == [call]
    @test OraCLI.nonmacro_nodes(block) == Any[42]
    @test OraCLI.collect_macrocall_infos(block) == [info]
    @test OraCLI.string_literal_value(QuoteNode("help")) == "help"
    @test OraCLI.string_literal_value(:help) === nothing
    @test OraCLI.kw_pair(Expr(:parameters, :ignored, Expr(:kw, :help, "text"))) ==
        (:help, "text")
    @test OraCLI.kw_pair(Expr(:parameters, :ignored)) === nothing
    @test OraCLI.kw_key_symbol(QuoteNode(:help)) == :help
    @test OraCLI.kw_key_symbol(1) === nothing
    arguments = Any[
        :Int, Expr(:kw, :help, "Description"), :jobs, Expr(:(=), :help_name, "N")
    ]
    @test OraCLI.extract_help_meta!(arguments) == ("Description", "N")
    @test arguments == Any[:Int, :jobs]
    @test OraCLI.extract_help_meta!(Any[]) == ("", "")
    for (arguments, message) in (
        (Any[Expr(:kw, 1, "value")], "invalid keyword name"),
        (Any[Expr(:kw, :help, 1)], "help keyword accepts only a string literal"),
        (Any[Expr(:kw, :help_name, 1)], "help_name keyword accepts only a string literal"),
        (Any[Expr(:kw, :help_name, "two\nlines")], "help_name must be single-line text"),
        (Any[Expr(:kw, :help, "a"), Expr(:kw, :help, "b")], "duplicate help keyword"),
        (
            Any[Expr(:kw, :help_name, "a"), Expr(:kw, :help_name, "b")],
            "duplicate help_name keyword",
        ),
        (Any[Expr(:kw, :other, "a")], "unknown keyword other"),
    )
        failure = try
            OraCLI.extract_help_meta!(arguments; macro_name="@ARG_OPT")
        catch exception
            exception
        end
        @test failure isa ArgumentError
        @test startswith(failure.msg, "@ARG_OPT: ")
        @test occursin(message, failure.msg)
    end
    @test_throws ArgumentError OraCLI.extract_help_meta!(
        Any[Expr(:kw, :help_name, "N")]; allow_help_name=false
    )
end

@testset "compiler diagnostic messages" begin
    for (operation, message) in (
        (() -> OraCLI.reqarg("@ARG_OPT", "a type"), "@ARG_OPT expects a type"),
        (() -> OraCLI.badarg("@ARG_OPT", "flag", 42), "@ARG_OPT invalid flag: 42"),
        (() -> OraCLI.dupkw("@ARG_OPT", :help), "@ARG_OPT duplicate keyword: help"),
        (() -> OraCLI.unknownkw("@ARG_OPT", :other), "@ARG_OPT unknown keyword: other"),
        (() -> OraCLI.duplicate("@CMD_MAIN", "name"), "@CMD_MAIN duplicated name"),
        (() -> OraCLI.internalerr("missing binding"), "internal error: missing binding"),
    )
        failure = try
            operation()
        catch exception
            exception
        end
        @test failure isa ArgumentError
        @test failure.msg == message
    end
end
