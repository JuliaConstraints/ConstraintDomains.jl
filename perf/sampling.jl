module DomainSamplingCases

using ConstraintDomains
using Random: Xoshiro

construct(ctx) = prepare_domains(Int, ctx.domains)

# Every invocation gets a fresh layout. Compare against construct to isolate
# the first draw, including the cost of reserving its sample vector.
first_draw(ctx) = sample_domains!(ctx.rng, construct(ctx))
automatic(ctx) = sample_domains!(ctx.rng, ctx.layout)
external(ctx) = sample_domains!(ctx.rng, ctx.destination, ctx.layout)

function make_case(params)
    n = Int(params["size"])
    operation = getproperty(@__MODULE__, Symbol(params["operation"]))
    function prepare()
        domains = [domain(i:(i+n)) for i = 1:n]
        layout = prepare_domains(Int, domains)
        destination = Vector{Int}(undef, n)
        rng = Xoshiro(42)
        borrowed = operation === automatic ? sample_domains!(Xoshiro(1), layout) : nothing
        return (; domains, layout, destination, rng, borrowed)
    end
    function verify(ctx, result)
        if operation === construct
            return result.domains !== ctx.domains &&
                   result.domains == ctx.domains &&
                   isempty(result.sample)
        end
        length(result) == n && all(i -> i <= result[i] <= i + n, 1:n) || return false
        if operation === automatic
            return result === ctx.borrowed
        end
        isempty(ctx.layout.sample) || return false
        return operation === external ? result === ctx.destination :
               result !== ctx.destination
    end
    return (; prepare, operation, verify)
end

end
