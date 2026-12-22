# ConstraintDomains.jl

A domain describes the values a decision variable may take. A layout puts
several domains in the same order as the entries of an assignment. Use
ConstraintDomains to draw assignments or check their membership before
evaluating constraints between variables.

Install the package in your active Julia project with `import Pkg; Pkg.add("ConstraintDomains")`.
The two-argument sampling examples require a checkout with automatic sample
reuse. To run them from that checkout, use `import Pkg; Pkg.develop(path=".")`
from the package root in an environment that can resolve its dependencies.

## Draw an assignment

A delivery takes place on a weekday and starts at one of three hours.
Use a range for consecutive days and an ordered collection for the hours.

```@example deliveries
using ConstraintDomains, Random

schedule = prepare_domains(Int, (domain(1:5), arbitrary_domain([8, 12, 16])))
rng = Xoshiro(42)
delivery = sample_domains!(rng, schedule)
@assert accepts_assignment(schedule, delivery)
@assert accepts_assignment(schedule, [3, 12])
@assert !accepts_assignment(schedule, [6, 12])
@assert !accepts_assignment(schedule, [3, 11])
delivery
```

The check tests each position independently. A rule such as “no Friday
afternoon deliveries” needs a separate constraint.

## Draw repeatedly

Consume each assignment before the next draw. Each call writes into the same
vector. Count morning deliveries without keeping the individual assignments.

```@example deliveries
mornings = count(1:100) do _
    sample_domains!(rng, schedule)[2] == 8
end
@assert 0 <= mornings <= 100
mornings
```

See [Changing domains](layouts.md) for mutable slots and [Memory and
concurrency](memory.md) for keeping results or sampling in parallel.
