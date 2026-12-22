"""
    Base.eltype(::AbstractDomain)

Extend `eltype` for domains.
"""
Base.eltype(::D) where {T,D<:Union{DiscreteDomain{T},ContinuousDomain{T}}} = T


"""
    Base.convert(::Type{Union{Intervals, RangeDomain}}, d::Union{Intervals, RangeDomain})

Extends `Base.convert` for domains.
"""
function Base.convert(::Type{Intervals}, d::RangeDomain{T}) where {T<:Real}
    a, b = extrema(get_domain(d))
    return domain(Interval{T,Closed,Closed}(a, b))
end

function Base.convert(::Type{RangeDomain}, d::Intervals)
    isempty(d) && return domain(1:0)
    intervals = get_domain(d)
    length(intervals) == 1 && isbounded(only(intervals)) ||
        throw(ArgumentError("range conversion requires one bounded interval"))
    i = only(intervals)
    a, b = Int(first(i)), Int(last(i))
    lo = a in i ? a : a + 1
    hi = b in i ? b : b - 1
    return domain(lo:hi)
end

function Base.convert(::Type{RangeDomain}, d::SetDomain)
    return domain(collect(get_domain(d)))
end
