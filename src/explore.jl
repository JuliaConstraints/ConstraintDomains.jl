mutable struct ExploreSettings
    complete_search_limit::Int
    max_samplings::Int
    search::Symbol
    solutions_limit::Int
end

"""
    ExploreSettings(
        domains;
        complete_search_limit = 10^6,
        max_samplings = sum(domain_size, domains),
        search = :flexible,
        solutions_limit = floor(Int, sqrt(max_samplings)),
    )

Create settings for the exploration of a search space composed by a collection of domains.

# Arguments

  - `domains`: A collection of domains representing the search space.
  - `complete_search_limit`: Maximum size of the search space for complete search.
  - `max_samplings`: Maximum number of samples to take during partial search.
  - `search`: Search strategy (`:flexible`, `:complete`, or `:partial`).
  - `solutions_limit`: Maximum number of solutions to store.

# Returns

An `ExploreSettings` object.

# Example

```julia
domains = [domain([1, 2, 3]), domain([4, 5, 6])]
settings = ExploreSettings(domains; search = :complete)
```
"""
function ExploreSettings(
    domains;
    complete_search_limit = 10^6,
    max_samplings = sum(domain_size, domains; init = 0),
    search = :flexible,
    solutions_limit = floor(Int, sqrt(max_samplings)),
)
    return ExploreSettings(complete_search_limit, max_samplings, search, solutions_limit)
end

"""
Storage contract for exploration results. Concrete states provide `best`,
`solutions` and `non_solutions` collections consumed by an `Explorer`.
"""
abstract type AbstractExplorerState end

"""
    CompleteExplorerState{N,T}()

Initialize empty ordered result vectors for exhaustive enumeration of length-`N`
configurations with element type `T`. Configurations are stored as tuples; `best`
is a vector. The state wrapper is immutable, while its collections are mutable.
"""
struct CompleteExplorerState{N,T} <: AbstractExplorerState
    best::Vector{T}
    solutions::Vector{NTuple{N,T}}
    non_solutions::Vector{NTuple{N,T}}

    CompleteExplorerState{N,T}() where {N,T} =
        new{N,T}(Vector{T}(), Vector{NTuple{N,T}}(), Vector{NTuple{N,T}}())
end

"""
    explorer_state(domains, Val(:complete))
    explorer_state(domains, Val(:partial))

Create empty result storage for the selected search mode. The element type is
the union of all domain element types. Complete storage also fixes the number of
positions in its tuple type; partial storage deduplicates vector configurations.
"""
function explorer_state(domains, ::Val{:complete})
    return CompleteExplorerState{length(domains),Union{map(eltype, domains)...}}()
end

"""
    PartialExplorerState{T}()

Initialize empty sets of feasible and infeasible vector configurations and an
empty best vector. Sets deduplicate equal samples; they do not preserve discovery
order. The state wrapper is immutable, while its collections are mutable.
"""
struct PartialExplorerState{T} <: AbstractExplorerState
    best::Vector{T}
    solutions::Set{Vector{T}}
    non_solutions::Set{Vector{T}}

    PartialExplorerState{T}() where {T} =
        new{T}(Vector{T}(), Set{Vector{T}}(), Set{Vector{T}}())
end
function explorer_state(domains, ::Val{:partial})
    return PartialExplorerState{Union{map(eltype, domains)...}}()
end

mutable struct Explorer{
    F1<:Function,
    D<:AbstractDomain,
    F2<:Union{Function,Nothing},
    S<:AbstractExplorerState,
}
    concepts::Dict{Int,Tuple{F1,Vector{Int}}}
    domains::Dict{Int,D}
    objective::F2
    settings::ExploreSettings
    state::S

    function Explorer(concepts, domains, objective, settings, state)
        F1 = isempty(concepts) ? Function : typeof(concepts).parameters[2].parameters[1]
        D = isempty(domains) ? AbstractDomain : typeof(domains).parameters[2]
        F2 = typeof(objective)
        S = typeof(state)
        return new{F1,D,F2,S}(concepts, domains, objective, settings, state)
    end
end

"""
Explorer(concepts, domains, objective = nothing; settings = ExploreSettings(domains))

Create an Explorer object for searching a constraint satisfaction problem space.

# Arguments

  - `concepts`: A collection of tuples, each containing a concept function and its associated variable indices.
  - `domains`: A collection of domains representing the search space.
  - `objective`: An optional objective function for optimization problems.
  - `settings`: An `ExploreSettings` object to configure the exploration process.

# Returns

An `Explorer` object ready for exploration.

# Example

```julia
domains = [domain([1, 2, 3]), domain([4, 5, 6])]
concepts = [(sum, [1, 2])]
objective = x -> x[1] + x[2]
explorer = Explorer(concepts, domains, objective)
```
"""
function Explorer(
    concepts,
    domains,
    objective = nothing;
    settings = ExploreSettings(domains),
)
    if settings.search == :flexible
        settings.search =
            settings.max_samplings < settings.complete_search_limit ? :complete : :partial
    end
    state = explorer_state(domains, Val(settings.search))
    d_c = Dict(enumerate(concepts))
    d_d = Dict(enumerate(domains))
    return Explorer(d_c, d_d, objective, settings, state)
end

function Explorer()
    concepts = Vector{Tuple{Function,Vector{Int}}}()
    domains = Vector{AbstractDomain}()
    objective = nothing
    settings = ExploreSettings(domains)
    return Explorer(concepts, domains, objective; settings)
end

"""
    push!(explorer::Explorer, concept::Tuple{Function,Vector{Int}})

Add a new concept to the `Explorer` object.

# Arguments

  - `explorer`: The `Explorer` object to modify.
  - `concept`: A tuple containing a concept function and its associated variable indices.

# Returns

The key (index) of the newly added concept.

# Example

```julia
explorer = Explorer()
key = push!(explorer, (sum, [1, 2]))
```
"""
function Base.push!(explorer::Explorer, concept::Tuple{Function,Vector{Int}})
    max_key = maximum(keys(explorer.concepts); init = 0)
    explorer.concepts[max_key+1] = concept
    return max_key + 1
end

"""
    delete_concept!(explorer::Explorer, key::Int)

Remove a concept from the `Explorer` object by its key.

# Arguments

  - `explorer`: The `Explorer` object to modify.
  - `key`: The key (index) of the concept to remove.

# Returns

Nothing. The `Explorer` object is modified in-place.

# Example

```julia
explorer = Explorer([(sum, [1, 2])], [domain([1, 2, 3])])
delete_concept!(explorer, 1)
```
"""
function delete_concept!(explorer::Explorer, key::Int)
    delete!(explorer.concepts, key)
    return nothing
end

"""
    push!(explorer::Explorer, domain::AbstractDomain)

Add a new domain to the `Explorer` object.

# Arguments

  - `explorer`: The `Explorer` object to modify.
  - `domain`: An `AbstractDomain` object to add to the search space.

# Returns

The key (index) of the newly added domain.

# Example

```julia
explorer = Explorer()
key = push!(explorer, domain([1, 2, 3]))
```
"""
function Base.push!(explorer::Explorer, domain::AbstractDomain)
    max_key = maximum(keys(explorer.domains); init = 0)
    explorer.domains[max_key+1] = domain
    return max_key + 1
end

"""
    delete_domain!(explorer::Explorer, key::Int)

Remove a domain from the `Explorer` object by its key.

# Arguments

  - `explorer`: The `Explorer` object to modify.
  - `key`: The key (index) of the domain to remove.

# Returns

Nothing. The `Explorer` object is modified in-place.

# Example

```julia
explorer = Explorer([], [domain([1, 2, 3])])
delete_domain!(explorer, 1)
```
"""
function delete_domain!(explorer::Explorer, key::Int)
    delete!(explorer.domains, key)
    return nothing
end

"""
    set!(explorer::Explorer, objective::Function)

Set the objective function for the `Explorer` object.

# Arguments

  - `explorer`: The `Explorer` object to modify.
  - `objective`: A function to use as the objective for optimization.

# Returns

Nothing. The `Explorer` object is modified in-place.

# Example

```julia
explorer = Explorer()
set!(explorer, x -> sum(x))
```
"""
set!(explorer::Explorer, objective::Function) = explorer.objective = objective

_stored_configuration(::AbstractExplorerState, c) = c
_stored_configuration(::CompleteExplorerState, c) = Tuple(c)
_stored_configuration(::PartialExplorerState, c::Tuple) = collect(c)

"""
    update_exploration!(explorer, predicate, configuration, search=explorer.settings.search)

Evaluate `predicate(configuration)` and record the configuration in the feasible
or infeasible collection. Complete search has no storage limit; other modes use
`solutions_limit` separately for each collection. Stored vectors are not copied.
Return `nothing`. With an objective, recording a feasible configuration also
updates the contents of `state.best` in place with a minimizing configuration.
"""
function update_exploration!(explorer::Explorer, f, c, search = explorer.settings.search)
    solutions = explorer.state.solutions
    non_sltns = explorer.state.non_solutions
    obj = explorer.objective
    sl = search == :complete ? Inf : explorer.settings.solutions_limit

    if f(c)
        if length(solutions) < sl
            candidate = _stored_configuration(explorer.state, c)
            first_result = isempty(solutions)
            push!(solutions, candidate)
            if obj !== nothing
                best = explorer.state.best
                if first_result ||
                   isless(obj(candidate), obj(_stored_configuration(explorer.state, best)))
                    resize!(best, length(candidate))
                    copyto!(best, candidate)
                end
            end
        end
    else
        if length(non_sltns) < sl
            push!(non_sltns, _stored_configuration(explorer.state, c))
        end
    end
    return nothing
end

# Dictionary iteration order does not correspond to variable position.
_ordered_domains(e::Explorer) = [e.domains[k] for k in sort!(collect(keys(e.domains)))]

function _satisfies(e::Explorer, x)
    for (f, vars) in values(e.concepts)
        f(isempty(vars) ? x : map(i -> x[i], vars)) || return false
    end
    return true
end

"""
    _explore!(args...)

Internals of the `explore!` function. Behavior is automatically adjusted on the kind of exploration: `:flexible`, `:complete`, `:partial`.
"""
function _explore!(explorer::Explorer, f, ::Val{:partial};)
    sl = explorer.settings.solutions_limit
    ms = explorer.settings.max_samplings

    solutions = explorer.state.solutions
    non_sltns = explorer.state.non_solutions
    domains = _ordered_domains(explorer)

    for _ = 1:ms
        length(solutions) ≥ sl && length(non_sltns) ≥ sl && break
        config = map(rand, domains)
        update_exploration!(explorer, f, config)
    end
    return nothing
end

function _explore!(explorer::Explorer, f, ::Val{:complete})
    if isempty(explorer.domains)
        update_exploration!(explorer, f, (), :complete)
        return nothing
    end
    C = Base.Iterators.product(Iterators.map(get_domain, _ordered_domains(explorer))...)
    foreach(c -> update_exploration!(explorer, f, c, :complete), C)
    return nothing
end

"""
    explore!(explorer::Explorer)

Perform exploration on the search space defined by the `Explorer` object.

This function explores the search space according to the settings specified in the `Explorer` object.
It updates the `Explorer`'s state with found solutions and non-solutions.

# Arguments

  - `explorer`: An `Explorer` object containing the problem definition and exploration settings.

# Returns

Nothing. The `Explorer`'s state is updated in-place.

# Example

```julia
explorer = Explorer(concepts, domains)
explore!(explorer)
println(\"Solutions found: \", length(explorer.state.solutions))
```
"""
function explore!(explorer::Explorer)
    return _explore!(explorer, x -> _satisfies(explorer, x), Val(explorer.settings.search))
end

"""
    explore(domains, concept; settings = ExploreSettings(domains), parameters...)

Explore a search space defined by domains and a concept.

# Arguments

  - `domains`: A collection of domains representing the search space.
  - `concept`: The concept function defining the constraint.
  - `settings`: An `ExploreSettings` object to configure the exploration process.
  - `parameters`: Additional parameters to pass to the concept function.

# Returns

A tuple containing two sets: (solutions, non_solutions).

# Example

```julia
domains = [domain([1, 2, 3]), domain([4, 5, 6])]
solutions, non_solutions = explore(domains, allunique)
```
"""
function explore(domains, concept; settings = ExploreSettings(domains), parameters...)
    f = x -> concept(x; parameters...)
    explorer = Explorer([(f, Vector{Int}())], domains; settings)
    explore!(explorer)
    return explorer.state.solutions, explorer.state.non_solutions
end

"""
    _check!(explorer, configurations)

Classify supplied configurations against every registered concept, selecting
each concept's variable indices or the whole configuration when its index list
is empty. Record results through `update_exploration!` using complete-search
storage semantics. Return `nothing`; predicate errors propagate.
"""
function _check!(explorer, configurations)
    g = x -> _satisfies(explorer, x)
    foreach(c -> update_exploration!(explorer, g, c, :complete), configurations)
    return nothing
end

## SECTION - Test Items
@testitem "Exploration" tags = [:exploration] begin
    domains = [domain([1, 2, 3, 4]) for i = 1:4]
    X, X̅ = explore(domains, allunique)
    @test length(X) == factorial(4)
    @test length(X̅) == 4^4 - factorial(4)

    explorer = ConstraintDomains.Explorer([(allunique, 1:4)], domains)
end

@testitem "Complete exploration has one configuration with no variables" tags =
    [:exploration] begin
    domains = AbstractDomain[]
    settings = ExploreSettings(domains; search = :complete)
    accepted, rejected = explore(domains, isempty; settings)
    @test only(accepted) === ()
    @test isempty(rejected)

    accepted, rejected = explore(domains, !isempty; settings)
    @test isempty(accepted)
    @test only(rejected) === ()
end

@testitem "Exploration order, checks and objectives" tags = [:exploration] begin
    domains = [domain([i]) for i = 1:12]
    for mode in (:complete, :partial)
        settings =
            ConstraintDomains.ExploreSettings(domains; search = mode, max_samplings = 4)
        e = ConstraintDomains.Explorer(
            [(x -> x == [12, 1], [12, 1])],
            domains,
            sum;
            settings,
        )
        best = e.state.best
        explore!(e)
        @test only(e.state.solutions) == (mode == :complete ? Tuple(1:12) : collect(1:12))
        @test isempty(e.state.non_solutions)
        @test best === e.state.best
        @test best == collect(1:12)
    end

    ds = [domain(1:3), domain(1:3)]
    for mode in (:complete, :partial)
        settings = ConstraintDomains.ExploreSettings(ds; search = mode)
        e = ConstraintDomains.Explorer([(allunique, Int[])], ds, sum; settings)
        ConstraintDomains._check!(e, ((3, 2), [2, 1], (1, 1), [2, 2]))
        @test Set(Tuple.(collect(e.state.solutions))) == Set([(3, 2), (2, 1)])
        @test Set(Tuple.(collect(e.state.non_solutions))) == Set([(1, 1), (2, 2)])
        @test e.state.best == [2, 1]
    end
end

@testitem "Objective comparisons grow linearly" tags = [:exploration] begin
    calls = Ref(0)
    cost(x) = (calls[] += 1; -only(x))
    e = ConstraintDomains.Explorer(Tuple{Function,Vector{Int}}[], [domain(1:100)], cost)
    explore!(e)
    @test length(e.state.solutions) == 100
    @test e.state.best == [100]
    @test calls[] <= 2 * 100
end
