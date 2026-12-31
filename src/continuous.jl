"""
    ContinuousDomain{T <: Real} <: AbstractDomain
An abstract supertype for all continuous domains.
"""
abstract type ContinuousDomain{T<:Real} <: AbstractDomain end

"""
    Intervals{T <: Real} <: ContinuousDomain{T}
A domain backed by a vector of `Intervals.jl` interval values.
"""
struct Intervals{T<:Real,I<:Interval{T}} <: ContinuousDomain{T}
    domain::Vector{I}
end

"""
    domain(interval::Interval)
    domain(intervals::Vector{<:Interval})
Construct a domain of continuous interval(s).
"""
function domain(intervals::Vector{Interval{T,L,R}}) where {T<:Real,L,R}
    return Intervals(map(i -> Interval(i), intervals))
end
domain(interval::Interval) = domain([interval])
domain(intervals::Vector{I}) where {I<:Interval} = Intervals(intervals)

"""
    Base.length(itv::Intervals)
Return the sum of the length of each interval in `itv`.
"""
Base.length(itv::Intervals) = sum(span, get_domain(itv); init = 0)
function Base.length(itv::Intervals{T}) where {T<:Integer}
    bounds = get_domain(itv)
    all(isbounded, bounds) ||
        throw(DomainError(itv, "unbounded interval domain has no finite span"))
    W = interval_count_type(T)
    return sum(interval -> W(last(interval)) - W(first(interval)), bounds; init = zero(W))
end
function Base.length(itv::Intervals{Rational{T}}) where {T<:Integer}
    bounds = get_domain(itv)
    all(isbounded, bounds) ||
        throw(DomainError(itv, "unbounded interval domain has no finite span"))
    span = sum(_rational_interval_span, bounds; init = big(0) // 1)
    return something(_bounded_rational(T, span), span)
end
Base.isempty(itv::Intervals) = all(isempty, get_domain(itv))

"""
    Base.rand(itv::Intervals)
    Base.rand(itv::Intervals, i)
Return a random value from `itv`, specifically from the `i`th interval if `i` is specified.
"""
Base.rand(itv::Intervals) = rand(default_rng(), itv)
Base.rand(itv::Intervals, i::Int) = rand(default_rng(), itv, i)
Base.rand(::AbstractRNG, ::Intervals) = throw(
    ArgumentError(
        "interval sampling requires integer, floating-point, or rational endpoints",
    ),
)

function _finite_rational_bounds(interval::Interval{R}) where {R<:Rational}
    lo, hi = first(interval), last(interval)
    (lo === nothing || hi === nothing) &&
        throw(ArgumentError("sampling requires finite interval bounds"))
    lower, upper = lo::Rational, hi::Rational
    isfinite(lower) && isfinite(upper) ||
        throw(ArgumentError("sampling requires finite interval bounds"))
    return lower, upper
end

function _rational_interval_span(interval::Interval{<:Rational})
    lo, hi = _finite_rational_bounds(interval)
    return Rational{BigInt}(hi) - Rational{BigInt}(lo)
end

# Draw an interior point of a finite rational grid. A uniform distribution
# over all rational points does not exist.
_rational_sample_fraction(rng) = (big(rand(rng, UInt64)) + 1) // (big(2)^64 + 1)

function Base.rand(rng::AbstractRNG, domain::Intervals{Rational{BigInt}}, index::Int)
    interval = get_domain(domain)[index]
    width = _rational_interval_span(interval)
    isempty(interval) && throw(ArgumentError("sampling requires a nonempty interval"))
    lo = first(interval)::Rational{BigInt}
    return iszero(width) ? lo : lo + _rational_sample_fraction(rng) * width
end

function Base.rand(rng::AbstractRNG, domain::Intervals{Rational{BigInt}})
    intervals = get_domain(domain)
    weight = sum(_rational_interval_span, intervals; init = big(0) // 1)
    if iszero(weight)
        points = [
            first(interval)::Rational{BigInt} for
            interval in intervals if !isempty(interval)
        ]
        isempty(points) &&
            throw(ArgumentError("sampling requires a nonempty interval domain"))
        return rand(rng, points)
    end
    target = _rational_sample_fraction(rng) * weight
    for interval in intervals
        width = _rational_interval_span(interval)
        if target <= width && width > 0
            # A cumulative-grid point may hit an internal interval boundary.
            # Map that single case to an interior point of this component.
            offset = target == width ? width / 2 : target
            return (first(interval)::Rational{BigInt}) + offset
        end
        target -= width
    end
    throw(ArgumentError("the interval domain changed during sampling"))
end

# Continued-fraction descent gives the first Stern–Brocot fraction in the
# open interval. On a positive interval its numerator and denominator are
# minimal, so failure to represent it rules out every interior candidate.
function _simplest_positive_rational(lo, hi)
    integer = floor(BigInt, lo) + 1
    integer < hi && return integer // 1
    base = integer - 1
    lower = inv(hi - base)
    inner =
        lo == base ? (floor(BigInt, lower) + 1) // 1 :
        _simplest_positive_rational(lower, inv(lo - base))
    return base + inv(inner)
end

function _simplest_rational(lo, hi)
    lo < 0 < hi && return big(0) // 1
    hi <= 0 && return -_simplest_positive_rational(-hi, -lo)
    return _simplest_positive_rational(lo, hi)
end

function _bounded_rational(::Type{T}, value) where {T<:Integer}
    typemin(T) <= numerator(value) <= typemax(T) && denominator(value) <= typemax(T) ||
        return nothing
    return Rational{T}(value)
end
_bounded_rational(::Type{BigInt}, value) = Rational{BigInt}(value)

function _rational_interval_has_value(interval::Interval{Rational{T}}) where {T<:Integer}
    lo, hi = _finite_rational_bounds(interval)
    isempty(interval) && return false
    lo in interval && return true
    hi in interval && return true
    return _bounded_rational(
        T,
        _simplest_rational(Rational{BigInt}(lo), Rational{BigInt}(hi)),
    ) !== nothing
end

function _sample_machine_rational(
    rng,
    interval::Interval{Rational{T}},
    width,
) where {T<:Integer}
    isempty(interval) && return nothing
    lo, hi = _finite_rational_bounds(interval)
    iszero(width) && return lo
    a, b = Rational{BigInt}(lo), Rational{BigInt}(hi)
    candidate = _bounded_rational(T, _simplest_rational(a, b))
    if candidate !== nothing
        pivot = a + _rational_sample_fraction(rng) * width
        left, right = rand(rng, Bool) ? (a, pivot) : (pivot, b)
        local_candidate = _bounded_rational(T, _simplest_rational(left, right))
        return something(local_candidate, candidate)
    end
    if lo in interval
        return hi in interval && rand(rng, Bool) ? hi : lo
    end
    return hi in interval ? hi : nothing
end

function Base.rand(
    rng::AbstractRNG,
    domain::Intervals{Rational{T}},
    index::Int,
) where {T<:Integer}
    interval = get_domain(domain)[index]
    draw = _sample_machine_rational(rng, interval, _rational_interval_span(interval))
    draw === nothing &&
        throw(ArgumentError("the interval contains no representable rational"))
    return draw
end

function Base.rand(rng::AbstractRNG, domain::Intervals{Rational{T}}) where {T<:Integer}
    draws = Tuple{Rational{T},Rational{BigInt}}[]
    weight = big(0) // 1
    for interval in get_domain(domain)
        width = _rational_interval_span(interval)
        candidate = _sample_machine_rational(rng, interval, width)
        candidate === nothing && continue
        push!(draws, (candidate, width))
        weight += width
    end
    isempty(draws) && throw(ArgumentError("the domain contains no representable rational"))
    iszero(weight) && return first(rand(rng, draws))
    target = _rational_sample_fraction(rng) * weight
    # The draws are a snapshot, and the target is strictly below their
    # exact total width. If no earlier component wins, the last one must.
    for (candidate, width) in Iterators.take(draws, length(draws) - 1)
        target <= width && return candidate
        target -= width
    end
    return first(last(draws))
end

function _sampling_bounds(interval::Interval{T}) where {T<:AbstractFloat}
    isbounded(interval) || throw(ArgumentError("sampling requires finite interval bounds"))
    a, b = first(interval)::T, last(interval)::T
    isfinite(a) && isfinite(b) ||
        throw(ArgumentError("sampling requires finite interval bounds"))
    lo = a in interval ? a : nextfloat(_sampling_endpoint(a))
    hi = b in interval ? b : prevfloat(_sampling_endpoint(b))
    return lo, hi
end

_sampling_endpoint(x) = x
_sampling_endpoint(x::BigFloat) =
    precision(x) == precision(BigFloat) ? x : BigFloat(x; precision = precision(BigFloat))

function _sampling_precision(interval::Interval{BigFloat})
    isbounded(interval) || throw(ArgumentError("sampling requires finite interval bounds"))
    lower, upper = first(interval)::BigFloat, last(interval)::BigFloat
    return max(precision(lower), precision(upper))
end

Base.rand(rng::AbstractRNG, itv::Intervals{T}, i::Int) where {T<:AbstractFloat} =
    _sample_interval(rng, get_domain(itv)[i])

function Base.rand(rng::AbstractRNG, itv::Intervals{BigFloat}, i::Int)
    interval = get_domain(itv)[i]
    return setprecision(
        BigFloat,
        max(precision(BigFloat), _sampling_precision(interval)),
    ) do
        _sample_interval(rng, interval)
    end
end

function _sample_interval(rng, interval::Interval{T}) where {T<:AbstractFloat}
    lo, hi = _sampling_bounds(interval)
    lo <= hi && isfinite(hi - lo) ||
        throw(ArgumentError("sampling requires a nonempty interval with finite span"))
    return lo == hi ? lo : min(hi, lo + rand(rng, T) * (hi - lo))
end

function integer_bounds(interval::Interval{T}) where {T<:Integer}
    isbounded(interval) || throw(ArgumentError("sampling requires finite interval bounds"))
    isempty(interval) && return nothing
    a, b = first(interval)::T, last(interval)::T
    lo = a in interval ? a : convert(T, a + one(T))
    hi = b in interval ? b : convert(T, b - one(T))
    return lo <= hi ? (lo, hi) : nothing
end

function Base.rand(rng::AbstractRNG, itv::Intervals{T}, i::Int) where {T<:Integer}
    bounds = integer_bounds(get_domain(itv)[i])
    bounds === nothing &&
        throw(ArgumentError("sampling requires a nonempty integer interval"))
    return rand(rng, first(bounds):last(bounds))
end

interval_count_type(::Type{T}) where {T<:Integer} = promote_type(widen(Int), widen(T))
interval_count_type(::Type{Bool}) = widen(Int)

"""Sample an integer interval domain by exact component cardinalities."""
function Base.rand(rng::AbstractRNG, itv::Intervals{T}) where {T<:Integer}
    W = interval_count_type(T)
    count = zero(W)
    for interval in get_domain(itv)
        bounds = integer_bounds(interval)
        bounds === nothing && continue
        lo, hi = bounds
        count += W(hi) - W(lo) + one(W)
    end
    count > 0 || throw(ArgumentError("sampling requires a nonempty integer domain"))
    offset = rand(rng, zero(W):(count-one(W)))
    for interval in get_domain(itv)
        bounds = integer_bounds(interval)
        bounds === nothing && continue
        lo, hi = bounds
        width = W(hi) - W(lo) + one(W)
        offset < width && return T(W(lo) + offset)
        offset -= width
    end
    throw(ArgumentError("the interval domain changed during sampling"))
end

"""
    rand(rng, domain::Intervals{T}) where {T<:AbstractFloat}

Sample from finite intervals with the supplied RNG. BigFloat arithmetic uses
at least the precision of the supplied bounds and the current task. Open
endpoints are excluded. If only singleton intervals remain, sample one of
them uniformly.
"""
Base.rand(rng::AbstractRNG, domain::Intervals{T}) where {T<:AbstractFloat} =
    _sample_interval_union(rng, domain)

function Base.rand(rng::AbstractRNG, domain::Intervals{BigFloat})
    bits = maximum(_sampling_precision, get_domain(domain); init = precision(BigFloat))
    return setprecision(BigFloat, bits) do
        _sample_interval_union(rng, domain)
    end
end

function _sample_interval_union(rng, domain::Intervals{T}) where {T<:AbstractFloat}
    weight = zero(T)
    points = 0
    for interval in get_domain(domain)
        lo, hi = _sampling_bounds(interval)
        lo <= hi || continue
        weight += hi - lo
        points += 1
    end
    points > 0 && isfinite(weight) ||
        throw(ArgumentError("sampling requires a nonempty domain with finite total span"))
    if iszero(weight)
        index = rand(rng, 1:points)
        for interval in get_domain(domain)
            lo, hi = _sampling_bounds(interval)
            lo <= hi || continue
            index -= 1
            index == 0 && return lo
        end
    else
        target = rand(rng, T) * weight
        last_upper = zero(T)
        for interval in get_domain(domain)
            lo, hi = _sampling_bounds(interval)
            lo < hi || continue
            width = hi - lo
            target < width && return min(hi, lo + target)
            target -= width
            last_upper = hi
        end
        return last_upper
    end
    throw(ArgumentError("the interval domain changed during sampling"))
end

"""
    Base.in(x, itv::Intervals)
Return `true` if `x ∈ I` for any 'I ∈ itv`, false otherwise. `x ∈ I` is equivalent to
- `a < x < b` if `I = (a, b)`
- `a < x ≤ b` if `I = (a, b]`
- `a ≤ x < b` if `I = [a, b)`
- `a ≤ x ≤ b` if `I = [a, b]`
"""
Base.in(x, itv::Intervals) = any(i -> x ∈ i, get_domain(itv))

"""
    domain_size(itv::Intervals)
Return the difference between the highest and lowest values in `itv`.
"""
function domain_size(itv::Intervals{T}) where {T<:Real}
    bounds = get_domain(itv)
    isempty(bounds) && return zero(T)
    all(isbounded, bounds) ||
        throw(DomainError(itv, "unbounded interval domain has no finite hull span"))
    largest, smallest = maximum(last, bounds), minimum(first, bounds)
    return interval_hull_span(largest, smallest)
end

interval_hull_span(largest, smallest) = largest - smallest
interval_hull_span(largest::T, smallest::T) where {T<:Integer} =
    interval_count_type(T)(largest) - interval_count_type(T)(smallest)
function interval_hull_span(largest::Rational{T}, smallest::Rational{T}) where {T<:Integer}
    span = Rational{BigInt}(largest) - Rational{BigInt}(smallest)
    return something(_bounded_rational(T, span), span)
end

"""Return a normalized union of same-type interval domains."""
function merge_domains(d1::Intervals{T}, d2::Intervals{T}) where {T<:Real}
    intervals = Interval{T}[get_domain(d1); get_domain(d2)]
    return domain(convert(Vector{Interval{T}}, union(IntervalSet(intervals))))
end

"""
    intersect_domains(d₁, d₂)

Compute the intersections of two domains.
"""
function intersect_domains(i₁::I1, i₂::I2) where {I1<:Interval,I2<:Interval}
    intersection = intersect(i₁, i₂)
    return isempty(intersection) ? domain() : intersection
end

"""
    intersect_domains!(is, i, new_itvls)

Compute the intersections of a domain with an interval and store the results in `new_itvls`.

## Arguments
- `is::IS`: a collection of intervals.
- `i::I`: an interval.
- `new_itvls::Vector{I}`: a vector to store the results.
"""
function intersect_domains!(is::IS, i::I, new_itvls) where {IS<:Intervals,I<:Interval}
    for interval in get_domain(is)
        intersection = intersect_domains(interval, i)
        !isempty(intersection) && push!(new_itvls, intersection)
    end
end

function intersect_domains(d₁::Intervals{T}, d₂::Intervals{T}) where {T<:Real}
    new_itvls = Vector{Interval{T}}()
    for i in get_domain(d₂)
        intersect_domains!(d₁, i, new_itvls)
    end
    return Intervals(new_itvls)
end

function Base.string(d::Intervals)
    isempty(d.domain) && return "[]"
    return replace("[$(prod(i -> "$(string(i)[2:end-1]),", d.domain)[1:end-1])]", " " => "")
end

@testitem "ContinuousDomain" tags = [:domains, :continuous] default_imports = false begin
    using ConstraintDomains, Intervals, Test
    using Random: Xoshiro
    # import Base:size

    d1 = domain(1.0 .. 3.15)
    d2 = domain(Interval{Open,Open}(-42.42, 5.0))

    domains = [d1, d2]

    for d in domains
        for x in [1, 2.3, π]
            @test x ∈ d
        end
        for x in [5.1, π^π, Inf]
            @test x ∉ d
        end
        @test rand(d) ∈ d
        @test rand(d, 1) ∈ d
        @test domain_size(d) > 0.0
    end

    for T in (Float32, Float64, BigFloat)
        open_domain = domain(Interval{Open,Open}(T(1), T(5)))
        point_domain = domain(Interval{Closed,Closed}(T(2), T(2)))
        prepared = prepare_domains(T, (open_domain, point_domain))
        values = Vector{T}(undef, 2)
        @test sample_domains!(Xoshiro(23), values, prepared) === values
        @test all(value -> value isa T, values)
        @test accepts_assignment(prepared, values)
        @test values[2] == T(2)
        @test rand(Xoshiro(23), open_domain) == values[1]
    end
end

@testitem "BigFloat interval sampling retains bound precision" tags =
    [:domains, :continuous] default_imports = false begin
    using ConstraintDomains, Intervals, Test
    using Random: Xoshiro

    left = BigFloat(1; precision = 256)
    narrow, second = setprecision(BigFloat, 512) do
        step = BigFloat(2)^(-400)
        return (
            Interval{Open,Open}(left, left + step),
            Interval{Open,Open}(left + 2step, left + 4step),
        )
    end
    narrow_domain = domain(narrow)
    union_domain = domain([narrow, second])
    expected = setprecision(BigFloat, 512) do
        rng = Xoshiro(29)
        [rand(rng, narrow_domain, 1), rand(rng, union_domain), rand(rng, narrow_domain)]
    end
    setprecision(BigFloat, 128) do
        rng = Xoshiro(29)
        actual =
            [rand(rng, narrow_domain, 1), rand(rng, union_domain), rand(rng, narrow_domain)]
        @test actual == expected
        @test all(x -> precision(x) == 512, actual)
        @test first(actual) in narrow && last(actual) in narrow
        @test actual[2] in union_domain
        @test precision(BigFloat) == 128
        for domains in
            ((union_domain, narrow_domain), AbstractDomain[union_domain, narrow_domain])
            rng = Xoshiro(29)
            rand(rng, narrow_domain, 1)
            prepared = prepare_domains(BigFloat, domains)
            values = Vector{BigFloat}(undef, 2)
            @test sample_domains!(rng, values, prepared) === values
            @test values == expected[2:3]
            @test accepts_assignment(prepared, values)
        end
    end
end

@testitem "Exact continuous operations with ordinary Intervals.jl values" tags =
    [:domains, :continuous] default_imports = false begin
    using ConstraintDomains, Intervals, Test
    using Random: Xoshiro

    left = domain(Interval{Closed,Open}(1, 3))
    right = domain(Interval{Open,Closed}(2, 5))
    intersection = intersect_domains(left, right)
    @test !(2 ∈ intersection) && !(3 ∈ intersection)
    @test 2.5 ∈ intersection
    @test get_domain(intersection) == [Interval{Open,Open}(2, 3)]
    @test isempty(intersect_domains(left, domain(3 .. 5)))
    @test get_domain(merge_domains(left, right)) == [1 .. 5]
    separated = merge_domains(left, domain(Interval{Open,Closed}(3, 5)))
    @test !(3 ∈ separated)
    @test_throws ArgumentError convert(RangeDomain, separated)
    @test collect(get_domain(convert(RangeDomain, left))) == [1, 2]
    open_point = domain(Interval{Open,Open}(0, 0))
    @test isempty(get_domain(convert(RangeDomain, open_point)))

    @test rand(Xoshiro(41), domain(Interval{Open,Open}(1, 3))) === 2
    @test_throws ArgumentError rand(Xoshiro(41), intersection)
    @test rand(Xoshiro(41), domain(3 .. 3), 1) === 3
    @test !isempty(domain(3 .. 3))
    @test isempty(domain(Interval{Open,Closed}(3, 3)))
    large = big(2)^100
    exact = domain(Interval{Open,Open}(large, large + 2))
    @test rand(Xoshiro(41), exact) == large + 1
    full = domain(typemin(Int) .. typemax(Int))
    @test rand(Xoshiro(41), full) isa Int
    @test domain_size(full) == big(typemax(Int)) - big(typemin(Int))
    @test length(full) == domain_size(full)
    repeated = domain(fill(typemin(Int8) .. typemax(Int8), 130))
    @test rand(Xoshiro(41), repeated) isa Int8
    @test length(repeated) == 130 * 255

    exact_left = domain(Interval{Open,Closed}(1 // 3, 3 // 4))
    exact_right = domain(Interval{Closed,Open}(1 // 2, 2 // 3))
    @test only(get_domain(intersect_domains(exact_left, exact_right))) ==
          Interval{Closed,Open}(1 // 2, 2 // 3)
    @test rand(Xoshiro(41), exact_left) in exact_left
    unbounded = domain(Interval{Int,Unbounded,Closed}(nothing, 5))
    @test -100 in unbounded && !(6 in unbounded)
    @test get_domain(intersect_domains(unbounded, domain(2 .. 7))) == [2 .. 5]
    @test_throws ArgumentError rand(Xoshiro(41), unbounded)
    empty = domain(Interval{Open,Open}(1.0, nextfloat(1.0)))
    @test_throws ArgumentError rand(Xoshiro(41), empty)
end

@testitem "Machine rational sampling preserves representability" begin
    using Intervals
    using Random: Xoshiro

    narrow = Interval{Open,Open}(Int8(1) // Int8(127), Int8(1) // Int8(126))
    @test_throws ArgumentError rand(Xoshiro(11), domain(narrow))
    @test_throws ArgumentError rand(Xoshiro(11), domain(narrow), 1)
    closed = Interval{Closed,Open}(first(narrow), last(narrow))
    @test rand(Xoshiro(11), domain(closed), 1) === first(narrow)
    negative = Interval{Open,Open}(Int8(-2) // Int8(3), Int8(-1) // Int8(3))
    positive = Interval{Open,Open}(Int8(1) // Int8(3), Int8(2) // Int8(3))
    combined = domain([narrow, negative, positive])
    rng = Xoshiro(91)
    draws = [rand(rng, combined) for _ = 1:32]
    for x in draws
        @test x isa Rational{Int8} && (x in negative || x in positive)
    end
    @test any(in(negative), draws)
    @test any(in(positive), draws)
    singleton =
        domain(Interval{Closed,Closed}(Int8(-128) // Int8(1), Int8(-128) // Int8(1)))
    @test rand(Xoshiro(11), singleton) === first(only(get_domain(singleton)))
    wide = domain(Interval(Int8(-127) // Int8(1), Int8(127) // Int8(1)))
    @test length(wide) == domain_size(wide) == 254
    @test length(wide) isa Rational{BigInt}
    @test length(combined) > 2 // 3
    @test domain_size(combined) == 4 // 3
    @test length(domain(positive)) === Int8(1) // Int8(3)
end

@testitem "Sampling notices a domain emptied between the two passes" begin
    using Intervals
    using Random: AbstractRNG

    # Clear the backing vector at the draw, after counting but before selection.
    struct ClearingRNG{D} <: AbstractRNG
        domain::D
    end
    function Base.rand(rng::ClearingRNG, indices::UnitRange{T}) where {T<:Integer}
        empty!(get_domain(rng.domain))
        return first(indices)
    end
    function Base.rand(rng::ClearingRNG, ::Type{UInt64})
        empty!(get_domain(rng.domain))
        return zero(UInt64)
    end

    for interval in (
        Interval{Closed,Closed}(1, 3),
        Interval{Closed,Closed}(2.0, 2.0),
        Interval{Closed,Closed}(big(1) // 1, big(2) // 1),
    )
        d = domain(interval)
        @test_throws ArgumentError rand(ClearingRNG(d), d)
        @test isempty(d)
    end
end

@testitem "Sampling skips zero-width components when a positive span exists" begin
    using Intervals
    using Random: Xoshiro

    point = Interval{Closed,Closed}(big(0) // 1, big(0) // 1)
    span = Interval{Open,Open}(big(2) // 1, big(3) // 1)
    mixed = domain(Interval{Rational{BigInt}}[point, span])
    @test rand(Xoshiro(3), mixed) in span

    points = domain([Interval{Closed,Closed}(x, x) for x in (1.0, 3.0)])
    rng = Xoshiro(5)
    @test Set(rand(rng, points) for _ = 1:64) == Set((1.0, 3.0))

    # A draw just below one can round to the upper bound of a subnormal span.
    tiny = Interval{Closed,Closed}(0.0, nextfloat(0.0))
    rng = Xoshiro(9)
    @test Set(rand(rng, domain(tiny)) for _ = 1:64) == Set((0.0, nextfloat(0.0)))
end

@testitem "Rational BigInt interval sampling stays exact" begin
    using Intervals
    using Random: Xoshiro

    lo = big(2)^80 // 3
    hi = lo + 1 // big(2)^200
    narrow = Interval{Open,Open}(lo, hi)
    singleton = Interval{Closed,Closed}(lo, lo)
    empty_interval = Interval{Open,Open}(lo, lo)
    bounded = domain(narrow)
    @test rand(Xoshiro(91), bounded, 1) == rand(Xoshiro(91), bounded, 1)
    rng = Xoshiro(15)
    for _ = 1:32
        sampled = rand(rng, bounded)
        @test sampled isa Rational{BigInt} && lo < sampled < hi
    end
    mixed = domain(Interval{Rational{BigInt}}[narrow, singleton])
    @test rand(Xoshiro(11), mixed) in narrow
    @test rand(Xoshiro(11), mixed, 2) == lo
    @test rand(Xoshiro(11), domain(singleton)) == lo
    @test_throws ArgumentError rand(Xoshiro(11), domain(empty_interval))
    @test_throws ArgumentError rand(Xoshiro(11), domain(empty_interval), 1)
    unbounded = domain(Interval{Rational{BigInt},Unbounded,Closed}(nothing, hi))
    @test_throws ArgumentError rand(Xoshiro(11), unbounded)
end
