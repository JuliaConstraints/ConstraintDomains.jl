# Memory and concurrency

## Lifetime of the sample

The layout is an immutable Julia object. Its internal sample vector and the
slots of a vector layout are mutable. The sample vector starts empty and grows
on the first automatic draw. Membership checks and draws into a caller-owned
destination leave that internal vector alone.

```@example storage
using ConstraintDomains, Random

layout = prepare_domains(Int, [domain(1:1), domain(2:2)])
rng = Xoshiro(10)
borrowed = sample_domains!(rng, layout)
snapshot = copy(borrowed)
replace_domain!(layout, 1, domain(3:3))
current = sample_domains!(rng, layout)
@assert current === borrowed
@assert borrowed == [3, 2] && snapshot == [1, 2]
(snapshot, current)
```

Treat the borrowed vector as temporary. Do not resize it. For mutable decision
values, `copy` only copies the outer vector. Use independent copies of the
elements if you intend to change their contents.

Repeated draws reuse the same storage. Actual allocation costs depend on
the decision type, domain sampler, RNG and destination. For example, arithmetic
on arbitrary-precision integers can allocate even when the sample vector is
already large enough.

## Provide storage

Any writable `AbstractVector{T}` supporting scalar assignment can serve as
a destination if it has exactly one entry per slot and the prepared element
type. Use a view to write into a larger array. Keep it disjoint from the
domain contents.

```@example storage
storage = fill(-1, 4)
destination = view(storage, 2:3)
@assert sample_domains!(rng, destination, layout) === destination
@assert storage == [-1, 3, 2, -1]
storage
```

A length mismatch raises `DimensionMismatch`. If a domain sampler throws
during a draw, discard the partially written assignment.

## Concurrent draws

Only one task may use the automatic sample of a layout at a time, including
the period when it reads that sample. Give each task a separate layout or
share a read-only layout with a private RNG and destination per task.
Stop all readers before replacing slots or mutating the underlying domains.

```@example parallel
using ConstraintDomains, Random

layout = prepare_domains(Int, (domain(1:5), domain(8:16)))
tasks = map(1:4) do seed
    Threads.@spawn begin
        rng = Xoshiro(seed)
        destination = Vector{Int}(undef, length(layout))
        sample_domains!(rng, destination, layout)
    end
end
results = fetch.(tasks)
@assert all(row -> accepts_assignment(layout, row), results)
@assert all(results[i] !== results[j] for i in 1:4 for j in 1:(i-1))
results
```

## Comparing layouts

Equality and hashing ignore the sample buffer. Two layouts with the same
concrete type and identical tuple of domain objects can compare equal and
still own separate sample vectors. Two separately prepared vectors of
replaceable slots are distinct keys even when they start with the same
contents. Test layout equality with `==`; use `===` on returned vectors
only when actual buffer identity matters.
