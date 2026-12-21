using ConstraintDomains
using Distributed
using PerfChecker
using Random: Xoshiro
using Statistics: median

function domain_inputs(::Type{T}, layout) where {T}
    domains = ntuple(
        i -> isodd(i) ? domain(T[1, 3, 7]) : arbitrary_domain(T[2, 4, 8]),
        layout === :fixed ? 8 : 64,
    )
    return layout === :fixed ? domains : AbstractDomain[domains...]
end

function domain_state(::Type{T}, layout, seed, implementation) where {T}
    domains = domain_inputs(T, layout)
    prepared = implementation === :prepared ? prepare_domains(T, domains) : domains
    return (; prepared, values = Vector{T}(undef, length(domains)), rng = Xoshiro(seed))
end

reference_samples(rng, domains::Tuple) = collect(map(domain -> rand(rng, domain), domains))
reference_samples(rng, domains::AbstractVector) = rand(rng, domains)

function run_samples!(state, ::Val{:reference}, repetitions)
    values = state.values
    for _ = 1:repetitions
        values = reference_samples(state.rng, state.prepared)
    end
    return values
end

function run_samples!(state, ::Val{:prepared}, repetitions)
    for _ = 1:repetitions
        sample_domains!(state.rng, state.values, state.prepared)
    end
    return state.values
end

function run_worker(T, layout, seed, implementation, repetitions)
    state = domain_state(T, layout, seed, implementation)
    return run_samples!(state, Val(implementation), repetitions)
end

function scenario(T, layout, mode, active_workers, implementation)
    count = length(active_workers)
    repetitions = 256 ÷ count
    # The same per-lane seeds and number of draws are used in both measured paths.
    expected = [run_worker(T, layout, seed, :reference, repetitions) for seed = 1:count]
    execution = Val(implementation)
    prepare = () -> [domain_state(T, layout, seed, implementation) for seed = 1:count]
    operation = if mode === :processes
        _ -> begin
            pending = [
                remotecall(
                    run_worker,
                    worker,
                    T,
                    layout,
                    seed,
                    implementation,
                    repetitions,
                ) for (seed, worker) in enumerate(active_workers)
            ]
            fetch.(pending)
        end
    elseif mode === :threads
        states ->
            fetch.([
                Threads.@spawn(run_samples!(state, execution, repetitions)) for
                state in states
            ])
    else
        states -> [run_samples!(only(states), execution, repetitions)]
    end
    return (; prepare, operation, verify = (_, result) -> result == expected)
end

function main(args)
    length(args) in (2, 3) || throw(
        ArgumentError(
            "usage: domain_workspaces.jl serial|threads|processes lanes [samples]",
        ),
    )
    mode, count = Symbol(args[1]), parse(Int, args[2])
    samples = length(args) == 3 ? parse(Int, args[3]) : 10
    mode in (:serial, :threads, :processes) || throw(ArgumentError("invalid mode"))
    count in (1, 2, 4, 8) || throw(ArgumentError("expected 1, 2, 4 or 8 lanes"))
    mode === :serial && count != 1 && throw(ArgumentError("serial mode has one lane"))
    mode === :threads &&
        count > Threads.nthreads() &&
        throw(ArgumentError("start Julia with at least as many threads as lanes"))

    pids = Int[]
    try
        if mode === :processes
            flags = `--startup-file=no --threads=1,0 --project=$(dirname(Base.active_project()))`
            append!(pids, addprocs(count; exeflags = flags))
            for pid in pids
                remotecall_wait(Base.include, pid, Main, @__FILE__)
            end
        end
        active_workers = mode === :processes ? pids : (1:count)
        for T in (Int, Float64, BigInt, BigFloat),
            layout in (:fixed, :dynamic),
            implementation in (:reference, :prepared)

            profile = mode === :serial && isbitstype(T)
            collectors =
                profile ? (:benchmark, :chairmark, :profile_alloc) :
                (:benchmark, :chairmark)
            id = join((T, layout, mode, count), '/')
            case = scenario(T, layout, mode, active_workers, implementation)
            for bundle in run_scenario(
                case;
                id,
                implementation = string(implementation),
                collectors,
                samples,
                exclusive_profiles = profile,
                source_files = (
                    @__FILE__,
                    joinpath(pkgdir(ConstraintDomains), "src", "prepared.jl"),
                ),
                qualification_limits = mode === :processes ?
                                       "Includes worker preparation, IPC and synchronization; allocations are coordinator-only." :
                                       "Includes Julia lane scheduling in threaded mode; preparation is outside measurement.",
            )
                bundle_passed(bundle) || error(
                    "PerfChecker failed for $id $implementation: $(bundle.diagnostics)",
                )
                metrics = sort!(
                    unique(
                        row["metric"] for row in bundle.observations if
                        haskey(row, "metric") && get(row, "value", nothing) isa Real
                    ),
                )
                println(
                    id,
                    " ",
                    implementation,
                    " ",
                    first(bundle.measurement_definitions)["context"]["collector"],
                    " ",
                    [
                        (
                            metric,
                            median(
                                row["value"] for row in bundle.observations if
                                row["metric"] == metric && row["value"] isa Real
                            ),
                        ) for metric in metrics
                    ],
                )
            end
        end
    finally
        isempty(pids) || rmprocs(pids)
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(ARGS)
end
