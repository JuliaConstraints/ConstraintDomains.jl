import PatternFolds
import Intervals: Interval, Closed, Open
import Random: Xoshiro

@testset "Folded patterns materialize into the core domain without changing the cursor" begin
    interval = Interval{Closed,Open}(1.0, 2.0)
    fold = PatternFolds.IntervalsFold(interval, 3.0, 3)
    PatternFolds.get_fold!(fold, 2)
    before = (fold.current, fold.pattern)
    result = domain(fold)
    @test (fold.current, fold.pattern) == before
    @test get_domain(result) == [
        Interval{Closed,Open}(1.0, 2.0),
        Interval{Closed,Open}(4.0, 5.0),
        Interval{Closed,Open}(7.0, 8.0),
    ]
    @test rand(Xoshiro(42), result) ∈ result
    @test !(5.0 ∈ result)

    wide, expected = setprecision(BigFloat, 256) do
        lo = big(1.0)
        hi = lo + BigFloat(2)^(-200)
        fold = PatternFolds.IntervalsFold(Interval{Open,Closed}(lo, hi), big(2.0), 2)
        fold, [Interval{Open,Closed}(lo, hi), Interval{Open,Closed}(lo + 2, hi + 2)]
    end
    exact_domain = setprecision(BigFloat, 64) do
        domain(wide)
    end
    @test get_domain(exact_domain) == expected
    @test rand(Xoshiro(42), exact_domain) in exact_domain
end
