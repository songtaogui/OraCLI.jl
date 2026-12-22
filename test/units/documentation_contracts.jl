@testset "validator catalogue covers exported constructors" begin
    root = dirname(dirname(@__DIR__))
    catalogue = read(joinpath(root, "docs", "src", "man", "validator_catalogue.md"), String)
    constructors = filter(name -> startswith(string(name), "V_"), names(Oracli))
    @test !isempty(constructors)
    for constructor in constructors
        @test occursin(string(constructor) * "(", catalogue)
    end
end
