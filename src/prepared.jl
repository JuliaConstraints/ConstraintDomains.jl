"""
    PreparedDomains{T}

A domain layout prepared for a concrete decision-value type `T`. A tuple of
domains has a fixed layout. A vector has replaceable slots whose admitted
representations are fixed at preparation. Domain values are borrowed, so the
caller must prevent concurrent mutation while an operation reads them.
"""
struct PreparedDomains{T,D}
    domains::D
    sample::Vector{T}
end

PreparedDomains{T,D}(domains) where {T,D} = PreparedDomains{T,D}(domains, T[])

Base.eltype(::PreparedDomains{T}) where {T} = T
Base.length(prepared::PreparedDomains) = length(prepared.domains)

function _check_domain_value_type(::Type{T}, domain::AbstractDomain) where {T}
    eltype(domain) === T ||
        throw(ArgumentError("expected a domain of $T, got $(eltype(domain))"))
    return domain
end

"""
    prepare_domains(T, domains)

Select the decision-value type `T` without converting domain contents.
Pass a tuple for a fixed layout or a vector for a layout with replaceable slots.
A vector admits the domain representations present at preparation. Prepare a
new layout when introducing a representation or changing the number of slots.
"""
function prepare_domains(::Type{T}, domains::Tuple) where {T}
    isconcretetype(T) || throw(ArgumentError("the decision-value type must be concrete"))
    checked = map(domain -> _check_domain_value_type(T, domain), domains)
    return PreparedDomains{T,typeof(checked)}(checked)
end

function prepare_domains(::Type{T}, domains::AbstractVector{<:AbstractDomain}) where {T}
    isconcretetype(T) || throw(ArgumentError("the decision-value type must be concrete"))
    foreach(domain -> _check_domain_value_type(T, domain), domains)
    domain_type = Union{unique(typeof(domain) for domain in domains)...}
    slots = Vector{domain_type}(domains)
    return PreparedDomains{T,typeof(slots)}(slots)
end

"""
    replace_domain!(prepared, index, domain)

Replace a vector-backed slot with a domain of the prepared value type and an
admitted representation. The previous domain is retained if validation fails.
"""
function replace_domain!(
    prepared::PreparedDomains{T,Vector{D}},
    index::Int,
    domain::AbstractDomain,
) where {T,D}
    _check_domain_value_type(T, domain)
    domain isa D || throw(ArgumentError("new domain representation requires preparation"))
    prepared.domains[index] = domain
    return prepared
end

"""
    accepts_assignment(prepared, values)

Check positional membership for a vector of the prepared decision-value type.
An assignment of a different length is invalid.
"""
function accepts_assignment(
    prepared::PreparedDomains{T},
    values::AbstractVector{T},
) where {T}
    length(values) == length(prepared) || return false
    return _accepts_assignment(prepared.domains, values, firstindex(values))
end

@inline _accepts_assignment(::Tuple{}, values, index) = true
@inline function _accepts_assignment(domains::Tuple, values, index)
    values[index] in first(domains) || return false
    return _accepts_assignment(Base.tail(domains), values, index + 1)
end

function _accepts_assignment(domains::Vector, values, index)
    for domain in domains
        values[index] in domain || return false
        index += 1
    end
    return true
end

"""
    sample_domains!(rng, prepared)
    sample_domains!(rng, values, prepared)

Draw one value per domain. By default the returned vector belongs to the layout
and grows on the first automatic draw. Later automatic draws overwrite it.
Do not resize this vector or share it across tasks. Use `copy` to retain a snapshot, or supply
a separate destination and RNG per task for concurrent draws from an unchanged
layout. A caller-owned destination must have the prepared
decision-value type. Domains must support sampling with an explicit RNG.
"""
@inline function sample_domains!(rng::AbstractRNG, prepared::PreparedDomains{T}) where {T}
    values = prepared.sample
    length(values) == length(prepared) || resize!(values, length(prepared))
    return sample_domains!(rng, values, prepared)
end

function sample_domains!(
    rng::AbstractRNG,
    values::AbstractVector{T},
    prepared::PreparedDomains{T},
) where {T}
    length(values) == length(prepared) ||
        throw(DimensionMismatch("one destination slot is required per domain"))
    _sample_domains!(rng, values, prepared.domains, firstindex(values))
    return values
end

@inline _sample_domains!(rng, values::AbstractVector, ::Tuple{}, index) = nothing
@inline function _sample_domains!(
    rng,
    values::AbstractVector{T},
    domains::Tuple,
    index,
) where {T}
    values[index] = rand(rng, first(domains))::T
    return _sample_domains!(rng, values, Base.tail(domains), index + 1)
end

function _sample_domains!(rng, values::AbstractVector{T}, domains::Vector, index) where {T}
    for domain in domains
        values[index] = rand(rng, domain)::T
        index += 1
    end
    return nothing
end

@testitem "Prepared domain layouts and caller-owned samples" begin
    using Random: Xoshiro

    for T in (Int, BigInt, Float32, Float64, BigFloat, Rational{Int})
        first_domain = domain(T[1, 3])
        second_domain = arbitrary_domain(T[2, 4])
        fixed = prepare_domains(T, (first_domain, second_domain))
        dynamic = prepare_domains(T, AbstractDomain[first_domain, second_domain])
        values = Vector{T}(undef, 2)
        @test sample_domains!(Xoshiro(17), values, fixed) === values
        expected = copy(values)
        @test sample_domains!(Xoshiro(17), values, dynamic) == expected
        @test accepts_assignment(fixed, values)
        @test accepts_assignment(dynamic, values)
        @test !accepts_assignment(dynamic, T[1, 1])
        @test !accepts_assignment(dynamic, T[1])
        @test_throws DimensionMismatch sample_domains!(Xoshiro(17), T[], dynamic)
        replace_domain!(dynamic, 1, domain(T[5]))
        @test sample_domains!(Xoshiro(17), values, dynamic)[1] == T(5)
        @test !accepts_assignment(fixed, values)
        @test_throws ArgumentError replace_domain!(dynamic, 1, domain([:unsupported]))
        @test accepts_assignment(dynamic, values)
    end
    @test_throws ArgumentError prepare_domains(Real, (domain(1:2),))
    @test_throws ArgumentError prepare_domains(BigInt, (domain(1:2),))
    ranged = prepare_domains(Int, [domain(1:2)])
    @test_throws ArgumentError replace_domain!(ranged, 1, domain([1]))
    @test accepts_assignment(ranged, [2])

    large = (big(1) << 100) + 1
    original = prepare_domains(BigInt, [domain([large])])
    slot = Vector{BigInt}(undef, 1)
    @test only(sample_domains!(Xoshiro(17), slot, original)) == large
    @test !accepts_assignment(original, [large - 1])
    replace_domain!(original, 1, domain([large - 1]))
    @test !accepts_assignment(original, slot)
    @test accepts_assignment(original, [large - 1])
    resized = prepare_domains(BigInt, (domain([large]), domain([large + 1])))
    @test accepts_assignment(resized, [large, large + 1])
end

@testitem "Prepared rational interval unions preserve gaps and open bounds" begin
    using Intervals
    using Random: Xoshiro

    lo = big(2)^80 // 3
    hi = lo + 1 // big(2)^200
    point = hi + 1
    interval = Interval{Open,Open}(lo, hi)
    singleton = Interval{Closed,Closed}(point, point)
    union_domain = domain(Interval{Rational{BigInt}}[interval, singleton])
    fixed = prepare_domains(Rational{BigInt}, (union_domain,))
    dynamic = prepare_domains(Rational{BigInt}, [union_domain])
    values = Vector{Rational{BigInt}}(undef, 1)
    @test sample_domains!(Xoshiro(42), values, fixed) === values
    @test lo < only(values) < hi
    @test accepts_assignment(dynamic, values)
    @test accepts_assignment(dynamic, [point])
    @test !accepts_assignment(fixed, [lo]) && !accepts_assignment(fixed, [hi])
    @test !accepts_assignment(dynamic, [(hi + point) / 2])
    replacement = domain(Interval{Rational{BigInt}}[singleton])
    replace_domain!(dynamic, 1, replacement)
    @test !accepts_assignment(dynamic, values) && accepts_assignment(fixed, values)
    @test only(sample_domains!(Xoshiro(42), values, dynamic)) == point
end

@testitem "Reusable samples and independent destinations" begin
    using Random: Xoshiro
    a = prepare_domains(Int, [domain(1:1), domain(2:2)])
    b = prepare_domains(Int, [domain(1:1), domain(2:2)])
    rng = Xoshiro(42)
    @test !ismutabletype(typeof(a))
    @test isempty(a.sample)
    @test sample_domains!(rng, zeros(Int, 2), a) == [1, 2]
    @test isempty(a.sample)
    values = sample_domains!(rng, a)
    snapshot = copy(values)
    @test values !== sample_domains!(rng, b)
    replace_domain!(a, 1, domain(3:3))
    @test sample_domains!(rng, a) === values
    @test values == [3, 2]
    @test snapshot == [1, 2]
    fill!(values, -1)
    replace_domain!(a, 1, domain(1:1))
    @test sample_domains!(rng, a) === values
    @test values == snapshot
    @test_throws ArgumentError replace_domain!(a, 1, domain([:invalid]))
    @test sample_domains!(rng, a) == snapshot
    dest = view(zeros(Int, 4), 2:3)
    @test sample_domains!(rng, dest, b) === dest
    @test dest == snapshot
    @test isempty(sample_domains!(rng, prepare_domains(Int, ())))
    @test sample_domains!(rng, prepare_domains(Int, (domain(7:7),))) == [7]
    alloc(rng, prepared) = @allocated sample_domains!(rng, prepared)
    alloc(rng, a)
    @test alloc(rng, a) == 0
end

# Preserve the identity of the original layout, independently of borrowed
# samples. Distinct vectors of replaceable slots must remain distinct keys.
Base.:(==)(a::P, b::P) where {P<:PreparedDomains} = a.domains === b.domains
Base.hash(p::PreparedDomains, h::UInt) = hash(objectid(p.domains), hash(typeof(p), h))

@testitem "Layout identity, sampling and independent destinations" begin
    using Random: Xoshiro
    domains = (domain(1:10), domain(10:20))
    a, b = prepare_domains(Int, domains), prepare_domains(Int, domains)
    lookup = Dict(a => 1)
    @test a == b && isequal(a, b)
    @test a.sample !== b.sample
    values = sample_domains!(Xoshiro(1), a)
    snapshot = copy(values)
    sample_domains!(Xoshiro(2), b)
    @test lookup[b] == 1
    @test values == snapshot

    tasks = map(1:8) do seed
        Threads.@spawn begin
            rng = Xoshiro(seed)
            destination = zeros(Int, 2)
            for _ = 1:32
                sample_domains!(rng, destination, a)
            end
            destination
        end
    end
    @test all(v -> accepts_assignment(a, v), fetch.(tasks))
    @test values == snapshot

    dynamic = prepare_domains(Int, collect(domains))
    other = prepare_domains(Int, collect(domains))
    @test dynamic != other
    keys = Dict(dynamic => 2)
    replace_domain!(dynamic, 1, domain(20:30))
    @test keys[dynamic] == 2
end
