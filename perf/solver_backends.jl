using ConstraintDomains
using JuMP
using PerfChecker
import CBLS
import HiGHS
import LocalSearchSolvers as LS
import MathOptInterface as MOI
using Random: seed!
using Statistics: median

if Base.find_package("GHOST") !== nothing
    import GHOST
end

function build_inputs(n, implementation)
    domains = AbstractDomain[domain(isodd(i) ? (1:3) : (2:4)) for i = 1:n]
    prepared = implementation === :prepared ? prepare_domains(Int, domains) : domains
    return (; domains, prepared)
end

function make_jump_solver(backend, domains, threads)
    model = if backend === :cbls
        direct_model(CBLS.Optimizer())
    elseif backend === :ghost
        Model(GHOST.Optimizer)
    else
        Model(HiGHS.Optimizer)
    end
    set_silent(model)
    set_time_limit_sec(model, 15.0)
    set_attribute(model, MOI.NumberOfThreads(), threads)
    x = if backend === :cbls
        set_attribute(model, "use_progress_meter", false)
        @variable(
            model,
            cb[i in eachindex(domains)],
            set = CBLS.DiscreteSet(collect(get_domain(domains[i])))
        )
    else
        @variable(
            model,
            mip[i in eachindex(domains)],
            Int,
            lower_bound = first(get_domain(domains[i])),
            upper_bound = last(get_domain(domains[i]))
        )
    end
    @constraint(model, [i in 1:2:length(x)], x[i] + x[i+1] == 5)
    return model, x
end

function native_solver(domains, threads; worker = nothing)
    model = LS.model()
    for domain in domains
        LS.variable!(model, domain)
    end
    for i = 1:2:length(domains)
        LS.constraint!(model, (pair; X = nothing) -> abs(pair[1] + pair[2] - 5), [i, i + 1])
    end
    options = if worker === nothing
        LS.Options(
            time_limit = (false, 15.0),
            process_threads_map = Dict(1 => threads),
            print_level = :silent,
            log_mode = :silent,
            log_to_file = false,
            use_progress_meter = false,
        )
    else
        LS.objective!(model, sum)
        LS.Options(
            dynamic = false,
            iteration = (true, 64),
            time_limit = (false, 60.0),
            process_threads_map = Dict(1 => threads, worker => 1),
            print_level = :silent,
            log_mode = :silent,
            log_to_file = false,
            use_progress_meter = false,
        )
    end
    return LS.solver(model; options)
end

function native_distributed_case(worker)
    return (
        prepare = () -> begin
            seed!(41)
            inputs = build_inputs(24, :prepared)
            (; inputs, solver = native_solver(inputs.domains, 1; worker))
        end,
        operation = state -> begin
            LS.solve!(state.solver)
            LS.has_solution(state.solver) || error("no distributed solution")
            values = collect(LS.best_values(state.solver))
            remote = state.solver.remote_results[worker]
            (;
                values,
                accepted = accepts_assignment(state.inputs.prepared, values),
                remote_iterations = remote.iterations,
            )
        end,
        verify = (state, result) ->
            result.remote_iterations >= 64 && valid_solution(state.inputs, result),
    )
end

function solve_native(domains, threads)
    solver = native_solver(domains, threads)
    LS.solve!(solver)
    LS.has_solution(solver) || error("no native solution: $(LS.status(solver))")
    return collect(LS.best_values(solver))
end

function native_step_case(threads; retain_feasible_incumbent = false)
    return (
        prepare = () -> begin
            seed!(41)
            inputs = build_inputs(24, :prepared)
            solver = native_solver(inputs.domains, threads)
            LS._init!(solver)
            if retain_feasible_incumbent
                assignment = copy(LS.get_values(solver))
                for i = 1:2:length(inputs.domains)
                    assignment[i] = 2
                    assignment[i+1] = 3
                end
                incumbent = LS.Configuration(true, 0.0, assignment)
                LS._consider_configuration!(solver, incumbent; take_ownership = true)
            end
            (; solver, inputs)
        end,
        operation = state -> LS._step!(state.solver),
        verify = (state, solved) -> begin
            assignment = LS.get_values(state.solver)
            values = [assignment[i] for i = 1:length(state.inputs.domains)]
            accepts_assignment(state.inputs.prepared, values) || return false
            violation =
                sum(abs(values[i] + values[i+1] - 5) for i = 1:2:length(values))
            incumbent_valid = if retain_feasible_incumbent
                LS.has_solution(state.solver) || return false
                incumbent = LS.best_values(state.solver)
                all(i -> incumbent[i] == (isodd(i) ? 2 : 3), eachindex(values))
            else
                true
            end
            return incumbent_valid &&
                   violation == sum(LS._cons_costs(state.solver)) &&
                   (!solved || iszero(violation))
        end,
    )
end

function native_pool_admission_case(threads, evicted_values)
    configuration(score, values) =
        LS.Configuration(true, score, LS.Dictionary(eachindex(values), values))
    return (
        prepare = () -> begin
            options = LS.Options(
                solutions = 3,
                process_threads_map = Dict(1 => threads),
                print_level = :silent,
                log_mode = :silent,
                log_to_file = false,
                use_progress_meter = false,
            )
            solver = LS.solver(LS.model(); options)
            for incumbent in (
                configuration(1.0, [0, 0]),
                configuration(2.0, [0, 1]),
                configuration(3.0, fill(2, evicted_values)),
            )
                LS._consider_configuration!(solver, incumbent) ||
                    error("pool fixture admission failed")
            end
            (;
                solver,
                previous = LS._pool_snapshot(solver),
                candidate = configuration(2.0, [1, 0]),
            )
        end,
        operation = state -> LS._consider_configuration!(state.solver, state.candidate),
        verify = (state, admitted) -> begin
            admitted || return false
            previous = state.previous.configurations
            current = LS._pool_snapshot(state.solver).configurations
            return LS.get_value.(previous) == [1, 2, 3] &&
                   collect(LS.get_values(previous[1])) == [0, 0] &&
                   collect(LS.get_values(previous[2])) == [0, 1] &&
                   length(LS.get_values(previous[3])) == evicted_values &&
                   all(==(2), LS.get_values(previous[3])) &&
                   LS.get_value.(current) == [1, 2, 2] &&
                   [collect(LS.get_values(c)) for c in current] == [[0, 0], [1, 0], [0, 1]] &&
                   LS.get_values(current[1]) !== LS.get_values(previous[1]) &&
                   LS.get_values(current[2]) !== LS.get_values(state.candidate) &&
                   LS.get_values(current[3]) !== LS.get_values(previous[2])
        end,
    )
end

function solve_cbls_moi(domains, threads)
    model = CBLS.Optimizer()
    MOI.set(model, MOI.Silent(), true)
    MOI.set(model, MOI.TimeLimitSec(), 15.0)
    MOI.set(model, MOI.NumberOfThreads(), threads)
    MOI.set(model, MOI.RawOptimizerAttribute("use_progress_meter"), false)
    x = map(domains) do domain
        variable, _ = MOI.add_constrained_variable(
            model,
            CBLS.DiscreteSet(collect(get_domain(domain))),
        )
        variable
    end
    for i = 1:2:length(x)
        terms = [MOI.ScalarAffineTerm(1.0, x[i]), MOI.ScalarAffineTerm(1.0, x[i+1])]
        MOI.add_constraint(model, MOI.ScalarAffineFunction(terms, 0.0), MOI.EqualTo(5.0))
    end
    MOI.optimize!(model)
    MOI.get(model, MOI.ResultCount()) > 0 ||
        error("no MOI solution: $(MOI.get(model, MOI.TerminationStatus()))")
    return MOI.get(model, MOI.VariablePrimal(), x)
end

function solve_and_check(state, backend, threads)
    values = if backend in (:cbls, :highs, :ghost)
        model, x = make_jump_solver(backend, state.domains, threads)
        optimize!(model)
        has_values(model) || error("no solution: $(termination_status(model))")
        value.(x)
    elseif backend === :cbls_moi
        solve_cbls_moi(state.domains, threads)
    elseif backend === :lss_native
        solve_native(state.domains, threads)
    else
        throw(ArgumentError("unknown solver backend: $backend"))
    end
    all(isinteger, values) || error("solver returned nonintegral values")
    integral = round.(Int, values)
    return (; values = integral, accepted = check_domains(state.prepared, integral))
end

check_domains(domains::AbstractVector, values) =
    length(domains) == length(values) &&
    all(i -> values[i] in domains[i], eachindex(values))
check_domains(domains::PreparedDomains, values) = accepts_assignment(domains, values)

function valid_solution(state, result)
    values = result.values
    return result.accepted &&
           length(values) == length(state.domains) &&
           all(
               i -> isodd(i) ? 1 <= values[i] <= 3 : 2 <= values[i] <= 4,
               eachindex(values),
           ) &&
           all(i -> values[i] + values[i+1] == 5, 1:2:length(values))
end

function main(args)
    length(args) == 3 || throw(
        ArgumentError(
            "usage: solver_backends.jl lss_pool_admission|lss_step|lss_native|cbls_moi|cbls|highs|ghost threads samples",
        ),
    )
    backend, threads, samples = Symbol(args[1]), parse(Int, args[2]), parse(Int, args[3])
    backend in
    (:lss_pool_admission, :lss_step, :lss_native, :cbls_moi, :cbls, :highs, :ghost) ||
        throw(ArgumentError("unknown backend: $backend"))
    backend === :ghost &&
        !isdefined(@__MODULE__, :GHOST) &&
        throw(ArgumentError("the GHOST benchmark requires GHOST in the environment"))
    threads > 0 && samples > 0 ||
        throw(ArgumentError("thread and sample counts must be positive"))

    if backend === :lss_pool_admission
        limits = "One admission into a full capacity-three pool, with setup and snapshot verification excluded. Compare the same cases across LocalSearchSolvers revisions."
        source_files = (@__FILE__, joinpath(pkgdir(LS), "src", "pool.jl"))
        for evicted_values in (2, 20_000)
            case = native_pool_admission_case(threads, evicted_values)
            id = "$backend/$threads/$evicted_values"
            qualification = Dict(
                "backend" => string(backend),
                "threads_requested" => threads,
                "julia_threads" => Threads.nthreads(),
                "capacity" => 3,
                "evicted_values" => evicted_values,
            )
            for collector in (:benchmark, :chairmark, :profile_alloc)
                bundle = only(
                    run_scenario(
                        case;
                        id,
                        collectors = (collector,),
                        exclusive_profiles = true,
                        samples,
                        qualification,
                        source_files,
                        qualification_limits = limits,
                    ),
                )
                bundle_passed(bundle) ||
                    error("PerfChecker failed for $id: $(bundle.diagnostics)")
                print_measurements(id, collector, bundle)
            end
        end
        return nothing
    end

    qualification = Dict(
        "backend" => string(backend),
        "threads_requested" => threads,
        "julia_threads" => Threads.nthreads(),
        "variables" => 24,
    )
    implementations =
        backend === :lss_step ? (:admission, :retained_incumbent) : (:reference, :prepared)
    for implementation in implementations
        case =
            backend === :lss_step ?
            native_step_case(
                threads;
                retain_feasible_incumbent = implementation === :retained_incumbent,
            ) :
            (
                prepare = () -> begin
                    seed!(41)
                    build_inputs(24, implementation)
                end,
                operation = state -> solve_and_check(state, backend, threads),
                verify = valid_solution,
            )
        id = "$backend/$threads"
        limits =
            backend === :lss_step ?
            "One native search step after initialization. The oracle recomputes constraint violations outside measurement." :
            "Model build, solve and result validation. Julia allocation counters exclude native solver memory."
        for collector in (:benchmark, :chairmark, :profile, :profile_alloc)
            # Sub-millisecond operations need more repetitions for CPU sampling.
            repetitions = collector === :profile ? max(128, samples) : samples
            bundle = only(
                run_scenario(
                    case;
                    id,
                    implementation = string(implementation),
                    collectors = (collector,),
                    exclusive_profiles = true,
                    samples = repetitions,
                    qualification,
                    source_files = (
                        @__FILE__,
                        joinpath(pkgdir(ConstraintDomains), "src", "prepared.jl"),
                    ),
                    qualification_limits = limits,
                ),
            )
            bundle_passed(bundle) ||
                error("PerfChecker failed for $id $implementation: $(bundle.diagnostics)")
            print_measurements("$id $implementation", collector, bundle)
        end
    end
end

function print_measurements(label, collector, bundle)
    measurements = [
        (
            metric,
            median(row["value"] for row in bundle.observations if row["metric"] == metric),
        ) for metric in sort!(unique(row["metric"] for row in bundle.observations))
    ]
    if collector === :profile
        captured = bundle.manifest["scenario_evidence"]["profile_samples"]
        push!(measurements, ("cpu.profile.samples", captured))
    end
    println(label, " ", collector, " ", measurements)
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(ARGS)
end
