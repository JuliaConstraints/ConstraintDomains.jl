@testset "Aqua.jl" begin
    Aqua.test_all(
        ConstraintDomains;
        ambiguities = (broken = false,),
        piracies = (broken = false,),
    )

    @testset "Ambiguities: ConstraintDomains" begin
        # Aqua.test_ambiguities(ConstraintDomains;)
    end

    @testset "Piracies: ConstraintDomains" begin
        Aqua.test_piracies(ConstraintDomains;)
    end

end
