# Changing domains

A tuple fixes the domain at each position. A vector gives you replaceable
slots. Both use a concrete decision type, such as `Int`. The layout checks
that each domain already has that element type.

## Change a range without rebuilding the layout

```@example slots
using ConstraintDomains, Random

slots = prepare_domains(Int, [domain(1:5), domain(8:16)])
rng = Xoshiro(12)
before = copy(sample_domains!(rng, slots))
replace_domain!(slots, 2, domain(17:20))
after = sample_domains!(rng, slots)
@assert !accepts_assignment(slots, before)
@assert accepts_assignment(slots, after)
(before, after)
```

The new range changes the next draw. Replacing a slot does not retroactively
update the preceding sample. A replacement must match one of the concrete
domain representations present at preparation. Failed validation leaves
the previous slot intact.

## Mix representations

Prepare a vector with both a range and an ordered collection if either may
appear later. Prepare a new layout when changing the number of variables or
introducing a new representation.

```@example slots
mixed = prepare_domains(Int, AbstractDomain[domain(1:5), arbitrary_domain([8, 16])])
replace_domain!(mixed, 1, arbitrary_domain([1, 3, 5]))
@assert accepts_assignment(mixed, [3, 16])
@assert !accepts_assignment(mixed, [2, 16])
sample_domains!(rng, mixed)
```

A layout borrows the underlying domain data. Finish all reads before changing
that data. Empty domains have no value to sample. An empty layout, in
contrast, admits the empty assignment.
