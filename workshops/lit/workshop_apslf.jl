# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_apslf.jl                                       #src
# purpose: Literate.jl source of the APSLF workshop notebook and its          #src
#          Documenter page: the analytic power-series solver used through     #src
#          Sparlectra's model and configuration, series order, the           #src
#          convergence radius as a loadability margin, Q-limits, the hybrid   #src
#          start. Regenerate the committed outputs with                       #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # APSLF in Sparlectra: series solver, convergence radius, hybrid start
#
# > **Level: Intermediate**, after the [basic tour](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour/). The theory and the raw solver have their own workshop in [AnalyticLoadFlow.jl](https://github.com/Welthulk/AnalyticLoadFlow.jl). Here the solver runs on a Sparlectra model.
#
# Newton-Raphson iterates from a start value. APSLF (analytic power-series load
# flow) needs none: it writes the bus voltages as a power series $V(s)$, gets the
# coefficients from a recursion on the admittance matrix and evaluates the series
# at $s = 1$ with Padé approximants.
#
# 1. Part 1 solves the same network with both solvers.
# 2. Part 2 uses the distance of the nearest Padé pole to $s = 1$ (`dmin`) as a
#    margin to the loadability limit.
# 3. Part 3 uses the series as start value for Newton.
#
# AnalyticLoadFlow.jl is installed with Sparlectra. `power_flow.solver = apslf`
# switches a run over to it.

#nb # ## Setup
#nb # This notebook runs in the workshop folder that the installer sets up
#nb # (Julia, Sparlectra, SparlectraAdapters, SparlectraWorkshops, IJulia and the
#nb # notebooks in one command, see the
#nb # [installation of the workshops](https://github.com/Welthulk/SparlectraWorkshops.jl#installing-the-workshops)).
#nb # This cell checks that Sparlectra and SparlectraWorkshops are installed and shows their versions.
#nb using Pkg
#nb Base.find_package("Sparlectra") === nothing && error("Sparlectra is not installed in this environment; run the workshop installer, see https://github.com/Welthulk/SparlectraWorkshops.jl#installing-the-workshops")
#nb Base.find_package("SparlectraWorkshops") === nothing && error("SparlectraWorkshops is not installed in this environment; run the workshop installer, see https://github.com/Welthulk/SparlectraWorkshops.jl#installing-the-workshops")
#nb Pkg.status(["Sparlectra", "SparlectraWorkshops"])

# ## Warm-up and shared helpers
#
# Run this cell first, then any part. `warmup()` compiles everything once and
# takes a while.

using Sparlectra
using SparlectraAdapters   # the MATPOWER, CGMES and PowSyBl formats (a package of its own since Sparlectra 2.0.0)
using Printf

## the helpers of the parts, defined here so that any part runs on its
## own after this cell:
##   build_ring7(name; lambda)   the 7-bus ring, loads scaled by lambda (all parts)
##   bus_vm, bus_va              bus voltage vectors of a solved net (Parts 1, 2)
##   scaled_ring7(lambda)        the ring with every load scaled (Parts 2, 3)
##   clamped(net)                machines at a Q-limit (Part 2)
##   quiet, cfg_nr, cfg_apslf    output and the two solver configurations (all parts)
function build_ring7(name::String; lambda::Float64=1.0)
    net = Net(name=name, baseMVA=100.0)
    addBus!(net=net, busName="B1", vn_kV=110.0, vm_pu=1.02, va_deg=0.0)
    for i in 2:7
        addBus!(net=net, busName="B$(i)", vn_kV=110.0, vm_pu=1.0, va_deg=0.0)
    end
    addPIModelACLine!(net=net, fromBus="B1", toBus="B2", r_pu=0.010, x_pu=0.080, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B2", toBus="B3", r_pu=0.011, x_pu=0.085, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B3", toBus="B4", r_pu=0.012, x_pu=0.090, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B4", toBus="B5", r_pu=0.010, x_pu=0.080, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B5", toBus="B6", r_pu=0.011, x_pu=0.085, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B6", toBus="B7", r_pu=0.012, x_pu=0.090, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B7", toBus="B1", r_pu=0.010, x_pu=0.080, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B2", toBus="B5", r_pu=0.009, x_pu=0.070, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B3", toBus="B6", r_pu=0.009, x_pu=0.070, b_pu=0.0, status=1)
    addProsumer!(net=net, busName="B1", type="EXTERNALNETWORKINJECTION", referencePri="B1", vm_pu=1.02, va_deg=0.0)
    addProsumer!(net=net, busName="B3", type="GENERATOR", p=60.0, q=10.0)
    addProsumer!(net=net, busName="B2", type="LOAD", p=lambda * 35.0, q=lambda * 10.0)
    addProsumer!(net=net, busName="B4", type="LOAD", p=lambda * 45.0, q=lambda * 15.0)
    addProsumer!(net=net, busName="B5", type="LOAD", p=lambda * 25.0, q=lambda * 8.0)
    addProsumer!(net=net, busName="B6", type="LOAD", p=lambda * 30.0, q=lambda * 10.0)
    addProsumer!(net=net, busName="B7", type="LOAD", p=lambda * 20.0, q=lambda * 6.0)
    ok, msg = validate!(net=net)
    ok || error("Network validation failed: $msg")
    return net
end

bus_vm(net) = [n._vm_pu for n in net.nodeVec]
bus_va(net) = [n._va_deg for n in net.nodeVec]

scaled_ring7(lambda::Float64) = build_ring7(@sprintf("ring7 λ=%.2f", lambda); lambda=lambda)

clamped(net) = sort!(collect(keys(net.qLimitEvents)))

## two configurations, identical except for the solver (Part 1 explains them)
quiet = OutputConfig(logfile_results=:off, console_summary=false, startup_latency_hint=false)
cfg_nr = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:rectangular, rescue=false), output=quiet)
cfg_apslf = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:apslf), output=quiet)

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_apslf.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_apslf"))
warmup()

# ## Part 1: the same network, two solvers
#
# The network is the 7-bus ring of the basic tour, without controllers.
# `cfg_nr` selects the rectangular Newton solver, `cfg_apslf` the series;
# everything else is the same, with a tolerance of 1e-8 pu for both.

## uses: build_ring7, cfg_apslf, cfg_nr (warm-up cell)
println("AnalyticLoadFlow package version (installed): ", pkgversion(Sparlectra.AnalyticLoadFlow))
@assert pkgversion(Sparlectra.AnalyticLoadFlow) >= v"0.11.0"                #src

res_nr = run_sparlectra(net=build_ring7("ring7 NR"), config=cfg_nr)
res_ap = run_sparlectra(net=build_ring7("ring7 APSLF"), config=cfg_apslf)
(res_nr.outcome, res_ap.outcome)

# Both report the same outcome. The voltages agree to solver tolerance:

## uses: bus_va, bus_vm (warm-up cell); res_ap, res_nr (Part 1: the same network, two solvers)
(@isdefined(res_ap) && @isdefined(res_nr)) || error("Run the section \"Part 1: the same network, two solvers\" first: it sets up res_ap, res_nr.")
max_dvm = maximum(abs.(bus_vm(res_nr.net) .- bus_vm(res_ap.net)))
max_dva = maximum(abs.(bus_va(res_nr.net) .- bus_va(res_ap.net)))
println("ring7, bus voltages of the NR solve against the APSLF solve, all 7 buses:")
@printf("  max |ΔVm|, voltage magnitude difference [pu]:  %.2e\n", max_dvm)
@printf("  max |ΔVa|, voltage angle difference [deg]:     %.2e\n", max_dva)
@assert max_dvm < 1e-6 && max_dva < 1e-4                                   #src

# `iterations` counts Newton steps for the rectangular solver. For APSLF it
# counts outer passes, one for a plain solve and more when a machine reaches a
# Q-limit. APSLF also reports the convergence radius:

## uses: res_ap, res_nr (Part 1: the same network, two solvers)
(@isdefined(res_ap) && @isdefined(res_nr)) || error("Run the section \"Part 1: the same network, two solvers\" first: it sets up res_ap, res_nr.")
apslf_status = Sparlectra.rectangular_pf_status(res_ap.net)
println("ring7, solver effort and result:")
@printf("  NR, Newton iterations:                         %d\n", res_nr.iterations)
@printf("  NR, max power mismatch after solve [pu]:       %.1e\n", res_nr.final_mismatch)
@printf("  APSLF, outer passes:                           %d\n", res_ap.iterations)
@printf("  APSLF, max power mismatch after solve [pu]:    %.1e\n", res_ap.final_mismatch)
@printf("  APSLF, Padé margin dmin [-] (nearest pole at bus %d): %.2f, level %s\n", apslf_status.apslf_convergence_bus, apslf_status.apslf_convergence_radius, apslf_status.apslf_convergence_level)

# A pole at $s = 1$ would mean that the series cannot represent the solution.
# The farther away, the better. The level (`GRN`/`YEL`/`RED`) is
# AnalyticLoadFlow's rating of that distance.
#
# ### The series order
#
# `power_flow.apslf.order` (default 24) is the number of series coefficients.
# With too few the Padé approximant has not settled, more than needed only costs
# time. Look at the mismatch:

## uses: build_ring7, quiet (warm-up cell)
order_table = Tuple{Int,Float64,Bool}[]
for order in (4, 6, 8, 12, 16, 24, 40)
    cfg = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:apslf, apslf=Sparlectra.ApslfConfig(order=order)), output=quiet)
    r = run_sparlectra(net=build_ring7("ring7 order $(order)"), config=cfg)
    push!(order_table, (order, r.final_mismatch, r.final_converged))
end
println("ring7, APSLF solve per series order:")
println("  order [coefficients]   max power mismatch after solve [pu]   converged")
for (order, mismatch, ok) in order_table
    @printf("  %3d                    %.3e                             %s\n", order, mismatch, ok)
end
@assert order_table[end][3]                                                 #src
@assert order_table[end][2] <= order_table[1][2]                            #src

# On this lightly loaded ring a low order is enough. Stressed networks need
# more.

# ## Part 2: the convergence radius as a loadability margin
#
# All loads of the ring are scaled by $\lambda$ until the network reaches its
# loadability limit, the nose of the PV curve. Newton only fails there. With
# APSLF the nearest pole moves towards $s = 1$ before that.

## uses: bus_vm, cfg_apslf, cfg_nr, scaled_ring7 (warm-up cell)
margin_table = NamedTuple[]
for lambda in (1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0)
    r_ap = run_sparlectra(net=scaled_ring7(lambda), config=cfg_apslf)
    r_nr = run_sparlectra(net=scaled_ring7(lambda), config=cfg_nr)
    st = Sparlectra.rectangular_pf_status(r_ap.net)
    vmin = r_ap.final_converged ? minimum(bus_vm(r_ap.net)) : NaN
    push!(margin_table, (lambda=lambda, dmin=st.apslf_convergence_radius, level=st.apslf_convergence_level, apslf=r_ap.final_converged, nr=r_nr.final_converged, vmin=vmin))
end
println("ring7 with every load scaled by λ; dmin and min Vm from the APSLF run:")
println("  λ [-]   Padé margin dmin [-]   level   APSLF converged   NR converged   lowest bus voltage Vm [pu]")
for row in margin_table
    vmin_text = isnan(row.vmin) ? "no solution" : @sprintf("%.3f", row.vmin)
    @printf("  %.1f     %7.3f                %-5s   %-5s             %-5s          %s\n", row.lambda, row.dmin, row.level, row.apslf, row.nr, vmin_text)
end
@assert margin_table[1].apslf && margin_table[1].nr                         #src
@assert margin_table[1].dmin > margin_table[5].dmin                         #src
@assert !margin_table[end].apslf                                            #src

# The lowest voltage falls and `dmin` shrinks. The level is `YEL` at
# $\lambda = 3.5$, where Newton still solves, and `RED` at $\lambda = 4.0$, where
# neither solver converges. The run log and the Web UI show the value as
# `APSLF radius`.
#
# At $\lambda = 3.5$ the default order does not reach the tolerance, 24
# coefficients are not enough so close to the pole. A run at `YEL` that does not
# converge needs a higher order first:

## uses: quiet, scaled_ring7 (warm-up cell); margin_table (Part 2: the convergence radius as a loadability margin)
@isdefined(margin_table) || error("Run the section \"Part 2: the convergence radius as a loadability margin\" first: it sets up margin_table.")
lambda_yel = margin_table[end-1].lambda
cfg_order40 = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:apslf, apslf=Sparlectra.ApslfConfig(order=40)), output=quiet)
r_yel = run_sparlectra(net=scaled_ring7(lambda_yel), config=cfg_order40)
st_yel = Sparlectra.rectangular_pf_status(r_yel.net)
@printf("ring7 at λ = %.1f, APSLF with order 40:\n", lambda_yel)
println("  outcome:                                   ", r_yel.outcome)
@printf("  max power mismatch after solve [pu]:       %.1e\n", r_yel.final_mismatch)
@printf("  Padé margin dmin [-] (nearest pole at bus %d): %.3f, level %s\n", st_yel.apslf_convergence_bus, st_yel.apslf_convergence_radius, st_yel.apslf_convergence_level)
@assert r_yel.final_converged                                               #src

# The radius costs about as much as the solve, one small eigenvalue problem per
# non-slack bus. `power_flow.apslf.convergence_radius: false` switches it off;
# the status line then only has the series radius R.
#
# `dmin` is a heuristic. Padé approximants can have spurious poles, so check an
# important value with a second order.

## uses: build_ring7, quiet (warm-up cell)
cfg_noradius = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:apslf, apslf=Sparlectra.ApslfConfig(convergence_radius=false)), output=quiet)
r_noradius = run_sparlectra(net=build_ring7("ring7 no radius"), config=cfg_noradius)
println("ring7, APSLF status line without radius evaluation: ", Sparlectra.rectangular_pf_status(r_noradius.net).apslf_convergence_line)
@assert !isfinite(Sparlectra.rectangular_pf_status(r_noradius.net).apslf_convergence_radius)   #src

# ### Reactive limits under APSLF
#
# A machine at its Q-limit becomes PQ. The rectangular solver does this in its
# active-set loop, APSLF in its outer passes. AnalyticLoadFlow compares the bus
# injection with the band, so Sparlectra passes it the generator band minus the
# reactive load of the bus. The limit check after the solve is the same for both
# solvers.
#
# `sp_case118` is a synthetic case with 118 buses, 186 branches and 54
# generators. Several machines are at a limit in the base case:

## uses: cfg_apslf, cfg_nr, clamped (warm-up cell)
case118 = pkgdir(SparlectraAdapters, "data", "mpower", "sp_case118.m")
r118_nr = run_sparlectra(casefile=basename(case118), path=dirname(case118), config=cfg_nr)
r118_ap = run_sparlectra(casefile=basename(case118), path=dirname(case118), config=cfg_apslf)
st118 = Sparlectra.rectangular_pf_status(r118_ap.net)
println("sp_case118, final state per solver              NR          APSLF")
@printf("  outcome                                       %-10s  %s\n", r118_nr.outcome, r118_ap.outcome)
@printf("  machines at a Q-limit (count)                 %-10d  %d\n", length(clamped(r118_nr.net)), length(clamped(r118_ap.net)))
@printf("  Newton iterations (NR), outer passes (APSLF)  %-10d  %d\n", r118_nr.iterations, r118_ap.iterations)
@printf("  limit status                                  %-10s  %s\n", r118_nr.limit_validation_status, r118_ap.limit_validation_status)
@printf("  Q-limit stability check                       %-10s  %s\n", r118_nr.diagnostics.qlimit_stability_status, r118_ap.diagnostics.qlimit_stability_status)
@printf("  APSLF, Padé margin dmin [-] (nearest pole at bus %d): %.2f, level %s\n", st118.apslf_convergence_bus, st118.apslf_convergence_radius, st118.apslf_convergence_level)
@assert r118_nr.final_converged && r118_ap.final_converged                  #src
@assert !isempty(clamped(r118_ap.net))                                      #src
@assert r118_ap.limit_validation_status === :ok                             #src

# Both runs have 10 machines at a limit and both checks are `ok`. The next cell
# compares the two sets and shows two machines where the bus load matters. Bus 4
# (band -15 .. 25 MVAr, load 23 MVAr) and bus 85 (band -10 .. 10 MVAr, load
# 11 MVAr) end at Qmax, while their bus injections of 2 and -1 MVAr are well
# inside the band.
#
# A case with many machines near their limits can have more than one valid
# solution. If two solvers disagree, look at the Q-limit block of the run log and
# at [Q-limit switching](https://welthulk.github.io/Sparlectra.jl/q_limit_switching_strategy/).

## uses: bus_vm, clamped (warm-up cell); r118_ap, r118_nr (Reactive limits under APSLF)
(@isdefined(r118_ap) && @isdefined(r118_nr)) || error("Run the section \"Reactive limits under APSLF\" first: it sets up r118_ap, r118_nr.")
common = intersect(clamped(r118_nr.net), clamped(r118_ap.net))
println("sp_case118, NR against APSLF:")
println("  machines at a Q-limit in both solutions (count):       ", length(common))
println("  machines at a Q-limit in only one solution (count):    ", length(symdiff(clamped(r118_nr.net), clamped(r118_ap.net))))
@printf("  max |ΔVm| over all 118 buses, voltage magnitude [pu]:  %.2e\n", maximum(abs.(bus_vm(r118_nr.net) .- bus_vm(r118_ap.net))))
for row in Sparlectra.qlimitStabilityReport(r118_ap.net)
    row.bus_name in ("4", "85") || continue
    qload = something(r118_ap.net.nodeVec[row.bus]._qƩLoad, 0.0)
    @printf("  bus %-2s APSLF: %s, machine Q %.1f MVAr (Qmax %.1f), bus Q load %.1f MVAr, bus injection %.1f MVAr\n", row.bus_name, row.end_type, row.q_MVar, row.qmax_MVar, qload, row.q_MVar - qload)
end
@assert isempty(symdiff(clamped(r118_nr.net), clamped(r118_ap.net)))       #src

# ## Part 3: the series as a start value for Newton
#
# With `power_flow.apslf_start.enabled` the rectangular solver does the solve and
# one APSLF run (`apslf_start.order`, default 40) provides the start value. On
# the stressed ring this saves Newton iterations:

## uses: cfg_nr, quiet, scaled_ring7 (warm-up cell)
lambda_hard = 3.5
cfg_hybrid = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:rectangular, apslf_start=Sparlectra.ApslfStartConfig(enabled=true)), output=quiet)
r_flat = run_sparlectra(net=scaled_ring7(lambda_hard), config=cfg_nr)
r_hyb = run_sparlectra(net=scaled_ring7(lambda_hard), config=cfg_hybrid)
@printf("ring7 at λ = %.1f, rectangular Newton solver:\n", lambda_hard)
println("  from flat start:   ", r_flat.outcome, ", Newton iterations: ", r_flat.iterations)
println("  from APSLF start:  ", r_hyb.outcome, ", Newton iterations: ", r_hyb.iterations)
@assert r_hyb.final_converged                                               #src
@assert r_hyb.iterations <= r_flat.iterations                               #src

# The rescue steps of a contingency batch use the same start
# (`contingency.rescue_ladder`), and the Web UI has it as "APSLF start".
#
# ### Networks with controllers: the series as the start value
#
# With `power_flow.solver = apslf` tap changers, Q(U) characteristics and remote
# voltage control stay inactive. The run solves the fixed setpoints and one
# warning says how many controllers were left out. To use the series with
# controllers, take the hybrid start. `sp_case14` has a tap controller:

## uses: quiet (warm-up cell)
case14 = joinpath(dirname(dirname(pathof(Sparlectra))), "data", "scf", "sp_case14.scf.json")
cfg_hybrid = SparlectraConfig(powerflow=PowerFlowConfig(tol=1e-8, solver=:rectangular, apslf_start=Sparlectra.ApslfStartConfig(enabled=true)), output=quiet)
r14 = run_sparlectra(net=importSCF(case14), config=cfg_hybrid)
cr14 = latest_control_result(r14.net)
println("sp_case14 with its tap controller, APSLF start for the rectangular solver:")
println("  outcome:                                   ", r14.outcome)
println("  outer control loop:                        ", cr14.status, ", passes: ", cr14.outer_iterations)
println("  Newton iterations, last pass / all passes: ", cr14.last_pf_iterations, " / ", cr14.total_pf_iterations)
@assert r14.final_converged                                                 #src
import Logging                                                              #src
apslf_log = IOBuffer()                                                      #src
r14_apslf = Logging.with_logger(Logging.SimpleLogger(apslf_log)) do         #src
    run_sparlectra(net=importSCF(case14), config=cfg_apslf)                 #src
end                                                                         #src
@assert occursin("runs without controllers", String(take!(apslf_log)))     #src
@assert r14_apslf.final_converged                                           #src

# ## Summary
#
# The same settings in a configuration file:
#
# ```yaml
# power_flow:
#   solver: apslf          # rectangular | apslf | dc
#   apslf:
#     order: 24
#     convergence_radius: true
#   apslf_start:
#     enabled: false       # true: series start for the rectangular solver
#     order: 40
# ```
#
# All keys are in [Power Flow Configuration](https://welthulk.github.io/Sparlectra.jl/powerflow_configuration/), the theory is in the
# [AnalyticLoadFlow.jl workshop](https://github.com/Welthulk/AnalyticLoadFlow.jl).
