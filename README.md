# ConstraintDomains

[![JuliaConstraints](https://img.shields.io/badge/site-Julia_Constraints-blue.svg?logo=data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAAEpElEQVRYhcWWXWxUVRSF1z53pk7pFClQhJLSgQGjUUGYWgOkpS2hTcWfWBFNNEZDsAX0QV8EHuikPhihKJlgMaM1Gh6MtVZf+ZFOAgRsq1Ki0URaywwibaWUwkz/7j3LhxaDTWemt1rdyX25Z521vuxzs88F/ueSqW70vOuZJSPygCihNvQPna919v03APUwvJ3etyl8FUDK2NthgQTac9p3YjMsO3aG3XxvnvdNCt8Yt9cAsGbW9VnSd6yvyY6frQ54/B6XSlM9ANxxJDd1VGd2+jsHJ+up7AA4XA5vgnAAcDvcjiV2PG0BaKWHk2momFQzZYCOWEc7gN8SSC6197d3TBsA/NAOc54fACdYpXNkgR9+6OkDAGVhuP65zK6qHuew1wIwAmDEObzUyuyu6smKfPo8QFsfti2A4u2RZwGmzIwVlGZd+rDH3VWe4e4qz8i69EFParSgFGDKqGaaAEi9U4kELEoVRPaer6mJnq+piUJkr6JUKZEAqXdOGwAoJqmDhHj6ze6Dt173m90HCfGQDIJi2rGc1HkVvvirCyl4Rgz1FhX33DFoNB6py+69XVO6JTJ7yIVysXQ1td6FYXwW+nhx0oE0qQ5IqgoqQ6oBpMPJhvHhAHCkLrsXTrMBgnRRUi2pKjgZ76QA67eF8wGsFi1lIAfNIRW3a+aQEpCDilIGYPXY3n8GoKF3G8A+baACwOFTh3KuxdOOrR3WBioMYJ+G3p3M35FMACLFEtSAco0uvSKp3MVqGVJtFvRLIFqS6eN2wO+nKn4lUiaQLFLtJ611oQOLk/50hA4s7iOtdaSxHwpZxdsiZX4/4+bEPc+i7eFqkFsAZJgWvSeDnt+Thd9e+S93LnAY6BBRvQTqmmoX7ZlINyFZQUVkGcitClYZRa4aDiPNTjgAGA4jjaL+EJplILcWVESWJQUgIG3Ll6cZytoFIEBRJUKeCdVmX7ALEKrNviDkGYoqARAwlLWr/ukf3Rx3VwgAnMvLu9uyrHcArAPgjjnTB85mbnAcXbC513IaD594b8lFuwAAULyjI0eZ6ps1sdjs5bFB00WmArhJQQhQrz/2xcpfpNXnWyTAtwDmjje44Zx5vPBs04aphN+q+k3fHZ+huX6CpR7TsnzS6vMdEqAynkHz3PUvfL5kx+hIFbmu52WfCPnFLKq8uFYEWQBA4nLT+zmnC/10qO5IMcg7AaDkRjT1/tjAJwn4ah0AEk6rq675QZBfUjAISD6uhM8VVoavQLiJwNFRMJQUVoYb1JXwfIo8CPCkEK7rSj2ZsD2CfAcAZyKNQQta2CxQMRCrRLhUgDkUMUGeHutMsQLvI5ghkCghZ7XoGQpICECNFKWAtoSQ2qqDGF4IVgFsdNIsHXCpjaAOgFwx+ujAgEttdNIsJdgIwSqI4YXGR4kbgDZpyc3NU+SpOJ34vj89Pa8oFLJ1x9+qpsImR3T2zFYAE43wEQ21Vj3U2toM8ikAf5t0AhwTrR+dajgAFIWKTMuUR0B8PW7pshDljzeubPlrKLT6fE4h79VK3UWRn/NaWiJTDZ6ovnqiOdup5B5Tqa6Fc/hTbjB35N/0n3L9CX2f79jwHLzSAAAAAElFTkSuQmCC)](https://JuliaConstraints.github.io/dev/)
[![ConstraintDomains](https://img.shields.io/badge/docs-ConstraintDomains.jl-blue.svg?logo=data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAABmJLR0QA/wD/AP+gvaeTAAAEpElEQVRYhcWWXWxUVRSF1z53pk7pFClQhJLSgQGjUUGYWgOkpS2hTcWfWBFNNEZDsAX0QV8EHuikPhihKJlgMaM1Gh6MtVZf+ZFOAgRsq1Ki0URaywwibaWUwkz/7j3LhxaDTWemt1rdyX25Z521vuxzs88F/ueSqW70vOuZJSPygCihNvQPna919v03APUwvJ3etyl8FUDK2NthgQTac9p3YjMsO3aG3XxvnvdNCt8Yt9cAsGbW9VnSd6yvyY6frQ54/B6XSlM9ANxxJDd1VGd2+jsHJ+up7AA4XA5vgnAAcDvcjiV2PG0BaKWHk2momFQzZYCOWEc7gN8SSC6197d3TBsA/NAOc54fACdYpXNkgR9+6OkDAGVhuP65zK6qHuew1wIwAmDEObzUyuyu6smKfPo8QFsfti2A4u2RZwGmzIwVlGZd+rDH3VWe4e4qz8i69EFParSgFGDKqGaaAEi9U4kELEoVRPaer6mJnq+piUJkr6JUKZEAqXdOGwAoJqmDhHj6ze6Dt173m90HCfGQDIJi2rGc1HkVvvirCyl4Rgz1FhX33DFoNB6py+69XVO6JTJ7yIVysXQ1td6FYXwW+nhx0oE0qQ5IqgoqQ6oBpMPJhvHhAHCkLrsXTrMBgnRRUi2pKjgZ76QA67eF8wGsFi1lIAfNIRW3a+aQEpCDilIGYPXY3n8GoKF3G8A+baACwOFTh3KuxdOOrR3WBioMYJ+G3p3M35FMACLFEtSAco0uvSKp3MVqGVJtFvRLIFqS6eN2wO+nKn4lUiaQLFLtJ611oQOLk/50hA4s7iOtdaSxHwpZxdsiZX4/4+bEPc+i7eFqkFsAZJgWvSeDnt+Thd9e+S93LnAY6BBRvQTqmmoX7ZlINyFZQUVkGcitClYZRa4aDiPNTjgAGA4jjaL+EJplILcWVESWJQUgIG3Ll6cZytoFIEBRJUKeCdVmX7ALEKrNviDkGYoqARAwlLWr/ukf3Rx3VwgAnMvLu9uyrHcArAPgjjnTB85mbnAcXbC513IaD594b8lFuwAAULyjI0eZ6ps1sdjs5bFB00WmArhJQQhQrz/2xcpfpNXnWyTAtwDmjje44Zx5vPBs04aphN+q+k3fHZ+huX6CpR7TsnzS6vMdEqAynkHz3PUvfL5kx+hIFbmu52WfCPnFLKq8uFYEWQBA4nLT+zmnC/10qO5IMcg7AaDkRjT1/tjAJwn4ah0AEk6rq675QZBfUjAISD6uhM8VVoavQLiJwNFRMJQUVoYb1JXwfIo8CPCkEK7rSj2ZsD2CfAcAZyKNQQta2CxQMRCrRLhUgDkUMUGeHutMsQLvI5ghkCghZ7XoGQpICECNFKWAtoSQ2qqDGF4IVgFsdNIsHXCpjaAOgFwx+ujAgEttdNIsJdgIwSqI4YXGR4kbgDZpyc3NU+SpOJ34vj89Pa8oFLJ1x9+qpsImR3T2zFYAE43wEQ21Vj3U2toM8ikAf5t0AhwTrR+dajgAFIWKTMuUR0B8PW7pshDljzeubPlrKLT6fE4h79VK3UWRn/NaWiJTDZ6ovnqiOdup5B5Tqa6Fc/hTbjB35N/0n3L9CX2f79jwHLzSAAAAAElFTkSuQmCC)](https://juliaconstraints.github.io/dev/constraints/constraint_commons)
[![Build Status](https://github.com/JuliaConstraints/ConstraintDomains.jl/workflows/CI/badge.svg)](https://github.com/JuliaConstraints/ConstraintDomains.jl/actions)
[![Coverage](https://codecov.io/gh/JuliaConstraints/ConstraintDomains.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/JuliaConstraints/ConstraintDomains.jl)
<!-- [![Code Style: Blue](https://img.shields.io/badge/code%20style-blue-4495d1.svg)](https://github.com/invenia/BlueStyle)
[![ColPrac: Contributor's Guide on Collaborative Practices for Community Packages](https://img.shields.io/badge/ColPrac-Contributor's%20Guide-blueviolet)](https://github.com/SciML/ColPrac)
[![PkgEval](https://JuliaCI.github.io/NanosoldierReports/pkgeval_badges/C/ConstraintDomains.svg)](https://JuliaCI.github.io/NanosoldierReports/pkgeval_badges/report.html) -->

**ConstraintDomains.jl** stands as a critical package within the **Julia Constraints** ecosystem, focusing on the definition and manipulation of variable domains that underpin the search spaces of constraint programming problems. This package provides the infrastructure necessary for specifying both discrete and continuous domains, thereby enabling a broad range of constraint programming applications.

## Prepared domain layouts

Choose the decision-value type. The layout holds an initially empty vector. The first automatic draw sizes it for the domains.

```julia
using ConstraintDomains, Random

fixed = prepare_domains(BigInt, (domain(big(1):big(10)), domain(BigInt[2, 4])))
rng = Xoshiro(42)
values = sample_domains!(rng, fixed)
@assert accepts_assignment(fixed, values)

dynamic = prepare_domains(BigInt, AbstractDomain[domain(BigInt[1, 3])])
replace_domain!(dynamic, 1, domain(BigInt[5, 7]))
@assert accepts_assignment(dynamic, BigInt[5])
```

The next automatic draw overwrites the borrowed vector. Do not resize it. Use `copy(values)` to retain a
snapshot or `sample_domains!(rng, destination, fixed)` to choose your own storage.

Tuple layouts retain the concrete type at each position. Vector layouts admit
the representations seen at preparation and allow slot replacement. Prepare a
new layout when the number of domains or an admitted representation changes.
The API preserves the selected value type and borrows the domain storage.
Give each worker its own RNG and explicit destination or independent layout, and update a domain only
when workers that read it have stopped. Interval sampling supports finite
machine integer, `BigInt` and floating-point intervals. It excludes open
endpoints and uses exact integer counts for integer sampling.

## Interval domains

`domain(interval)` and `domain(intervals)` use the same `Intervals.jl`
values as earlier versions. Ordinary intervals need no PatternFolds import.
Loading PatternFolds adds `domain(fold)`, which snapshots a folded interval
pattern without advancing the caller's cursor.

`merge_domains` normalizes an interval union. `intersect_domains` retains
the open or closed ends of the intersection. Interval membership and set
operations also support exact rational endpoints and unbounded sides.
Sampling requires bounded components with a representable sample.
`convert(RangeDomain, d)` accepts one bounded interval with integral ends
and respects open endpoints. Use interval domains to keep disconnected parts.

The [PerfChecker workload](perf/domain_workspaces.jl) compares the existing
allocating sampling with the prepared API in serial, threaded and
multiprocess modes. Run it in an environment with this checkout and
PerfChecker, for example
`julia --threads=4 --project=perf perf/domain_workspaces.jl threads 4 12`.
Run reference and candidate measurements on the same host.

The [solver workload](perf/solver_backends.jl) compares ordinary and
prepared domain checks on the same pairwise sums. Its separate
benchmark project loads JuMP, MathOptInterface, CBLS, LocalSearchSolvers,
HiGHS and the performance collectors. From the package root, run

```sh
julia --project=perf/solvers -e 'using Pkg; Pkg.instantiate()'
julia --project=perf/solvers --threads=1 perf/solver_backends.jl cbls 1 12
```

Use `highs`, `cbls_moi` or `lss_native` in place of `cbls` to change the
solver or interface. The package and its sampling benchmarks work
independently of these backends.

## Issues and Contributions

We encourage opening issues and discussing contributions to this package on the [Julia Constraints](https://github.com/JuliaConstraints/JuliaConstraints.github.io) website repository.
