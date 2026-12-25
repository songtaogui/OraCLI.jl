@testset "validator composition truth tables and short circuiting" begin
    positive = ValidatorSpec("positive", "must be positive", value -> value > 0)
    even = ValidatorSpec("even", "must be even", iseven)
    conjunction = V_AND(positive, even)
    disjunction = V_OR(positive, even)
    negation = V_NOT(positive)
    for value in (-2, -1, 0, 1, 2)
        @test validator_fn(conjunction)(value) == (value > 0 && iseven(value))
        @test validator_fn(disjunction)(value) == (value > 0 || iseven(value))
        @test validator_fn(negation)(value) == !(value > 0)
    end
    @test validator_name(conjunction) == "positive && even"
    @test validator_name(disjunction) == "positive || even"
    @test validator_name(negation) == "!(positive)"
    @test validator_message(conjunction) ==
        "Should satisfy all of:\n- must be positive\n- must be even"
    @test validator_message(disjunction) ==
        "Should satisfy at least one of:\n- must be positive\n- must be even"
    @test validator_message(negation) == "Should not satisfy:\n- must be positive"
    for (constructor, result, name) in ((V_AND, true, "V_AND"), (V_OR, false, "V_OR"))
        empty = constructor()
        @test validator_fn(empty)(nothing) == result
        @test validator_name(empty) == name
        @test validator_message(empty) == ""
    end
    calls = Int[]
    first_false = value -> (push!(calls, 1); false)
    second_true = value -> (push!(calls, 2); true)
    @test !validator_fn(V_AND(first_false, second_true))(0)
    @test calls == [1]
    empty!(calls)
    @test validator_fn(V_OR(second_true, first_false))(0)
    @test calls == [2]
    blank = ValidatorSpec(" ", " ", _ -> false)
    @test validator_name(V_NOT(blank)) == "V_NOT"
    @test validator_message(V_NOT(blank)) == ""
    @test validator_fn(V_NOT(blank))(nothing)
    @test validator(positive) === positive
    @test validator_fn(validator("message" => iseven))(2)
    named = validator("named" => ("description" => iseven))
    @test validator_name(named) == "named"
    @test validator_message(named) == "description"
    @test validator_fn(named)(2)
    @test OraCLI.validator_resolve_message(positive, "override", "fallback") == "override"
    @test OraCLI.validator_resolve_message(positive, "", "fallback") == "must be positive"
    @test OraCLI.validator_resolve_message(validator(iseven), nothing, "fallback") ==
        "fallback"
    @test OraCLI._validator_msg_bullet(ValidatorSpec("named", "", iseven)) == "- named"
    @test OraCLI.validator_name(nothing) == "Lambda validator"
    for constructor in (V_any_oneof, V_any_in)
        @test validator_fn(constructor(1, 2, 3))(2)
        @test !validator_fn(constructor(1, 2, 3))(4)
    end
    @test validator_fn(V_any_notin(1, 2, 3))(4)
    @test !validator_fn(V_any_notin(1, 2, 3))(2)
end
