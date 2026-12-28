# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_se_taps.jl                                     #src
# purpose: Literate.jl source of the third state-estimation workshop and its  #src
#          Documenter page: what J means next to its degrees of freedom, tap  #src
#          estimation (ratio, phase, both on one transformer, and the case    #src
#          identifiable), current measurements, PMU phasors, the topology     #src
#          advisory, island-wise estimation, and J versus J_active.           #src
#          Regenerate the committed outputs with                              #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Taps, phasors and topology
#
# > **Level: Expert**, third part of the state-estimation series after the
# > [basics notebook](https://welthulk.github.io/Sparlectra.jl/generated/workshop_state_estimation/)
# > and [bad data and parameter estimation](https://welthulk.github.io/Sparlectra.jl/generated/workshop_se_diagnostics/).
#
# Here the network model itself is wrong: a tap at another step, a breaker with
# an old status. This also ends in a large $J$, but needs a different fix than a
# bad measurement. The table at the end lists what to do.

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
# Run this cell and the next one first, then any example. `build_net` builds the
# network, `truth_measurements` solves it and returns noisy measurements.
# `warmup()` compiles everything once and takes a while.

using Sparlectra
using Random
using Printf

## the helpers of the notebook, defined here so that any example runs on
## its own after this cell:
##   build_net(; ratio_step, phase_step)     the study network (every example)
##   truth_measurements(; ratio_step, ...)   solved truth plus noisy measurements
##                                           (study network, Examples 3 to 5, 7, 8)
function build_net(; ratio_step = 0.0, phase_step = 0.0)
  net = Net(name = "workshop_se_taps", baseMVA = 100.0)
  for (b, vn) in (("H1", 110.0), ("H2", 110.0), ("L1", 20.0), ("L2", 20.0), ("L3", 20.0))
    addBus!(net = net, busName = b, vn_kV = vn)
  end
  addProsumer!(net = net, busName = "H1", type = "EXTERNALNETWORKINJECTION", referencePri = "H1", vm_pu = 1.02, va_deg = 0.0)
  addProsumer!(net = net, busName = "L1", type = "ENERGYCONSUMER", p = 25.0, q = 8.0)
  addProsumer!(net = net, busName = "L2", type = "ENERGYCONSUMER", p = 15.0, q = 5.0)
  addProsumer!(net = net, busName = "L3", type = "ENERGYCONSUMER", p = 8.0, q = 3.0)
  addPIModelACLine!(net = net, fromBus = "H1", toBus = "H2", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "L1", toBus = "L2", r_pu = 0.020, x_pu = 0.100, b_pu = 0.0, status = 1)
  addPIModelTrafo!(net = net, fromBus = "H1", toBus = "L1", r_pu = 0.002, x_pu = 0.060, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  addPIModelTrafo!(net = net, fromBus = "H2", toBus = "L2", r_pu = 0.002, x_pu = 0.060, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  addPIModelTrafo!(net = net, fromBus = "L2", toBus = "L3", r_pu = 0.004, x_pu = 0.070, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  ## T1 (branch 3) carries BOTH changers; `*_current_step` is where they stand
  applyTapNameplate!(
    net.branchVec[3];
    tap_step = 0.00625, tap_min_step = -16.0, tap_max_step = 16.0, tap_current_step = ratio_step,
    phase_step_deg = 1.25, phase_min_step = -20.0, phase_max_step = 20.0, phase_current_step = phase_step,
  )
  ## T3 (branch 5): the radial transformer, at neutral unless stated otherwise
  applyTapNameplate!(net.branchVec[5]; tap_step = 0.0125, tap_min_step = -8.0, tap_max_step = 8.0)
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end


function truth_measurements(; ratio_step = 0.0, phase_step = 0.0, seed = 7, kwargs...)
  truth = build_net(; ratio_step = ratio_step, phase_step = phase_step)
  _, status = runpf!(truth, 40, 1e-10, 0)
  status == 0 || error("truth power flow did not converge")
  calcNetLosses!(truth)
  std = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
  meas = generateMeasurementsFromPF(
    truth;
    includeVm = true, includePinj = true, includeQinj = true, includePflow = true, includeQflow = true,
    noise = true, stddev = std, rng = MersenneTwister(seed), kwargs...,
  )
  return truth, meas
end

## compile every path the examples use once; the warm-up code is in
## workshops/lit/warmup/workshop_se_taps.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_se_taps"))
warmup()

# ## The study network
#
# A 20 kV bus bar fed from 110 kV over two paths that form a loop. A tap can
# only be estimated inside a loop or with a voltage measurement behind it.
#
# ```text
#   H1 ============== H2         110 kV (coupler line)
#    |                 |
#   T1 (OLTC + PST)   T2 (fixed)
#    |                 |
#   L1 ------------- L2 --- T3 --- L3    20 kV
#                             (radial, unmeasured behind)
# ```
#
# * **T1** has a ratio tap (0.625 % per step, ±16) and a phase tap (1.25° per
#   step, ±20). Each gets its own state, the step.
# * **T2** has no tap and closes the loop.
# * **T3** feeds a radial station.
#
# `applyTapNameplate!` sets step size, range and present position; the importers
# use it too. The measurements come from a solved power flow with seeded noise.
# `ratio_step` and `phase_step` set the taps of the true network.

## uses: truth_measurements (warm-up cell)
truth, full_set = truth_measurements(seed = 3)
vm_true = [getNodeVm(n) for n in truth.nodeVec]
println("study network: ", length(truth.nodeVec), " buses, ", length(truth.branchVec), " branches, ", length(full_set), " measurements")

# ## A number that proves nothing: J at zero degrees of freedom
#
# **Example 1.** Five buses have $2n-1 = 9$ states. With exactly nine
# measurements the estimator can match all of them and no residual is left. The
# values are wrong on purpose: every voltage 0.004 pu too high, every injection
# 0.9 MW off.

## uses: build_net (warm-up cell); truth (The study network)
@isdefined(truth) || error("Run the section \"The study network\" first: it sets up truth.")
names = ["H1", "H2", "L1", "L2", "L3"]
minimal = Measurement[]
for (i, b) in enumerate(names)
  addVmMeasurement!(minimal; net = truth, busName = b, value = getNodeVm(truth.nodeVec[i]) + 0.004, sigma = 1e-3)
end
for (i, b) in enumerate(names)
  i == 1 && continue                          ## the slack injection is free
  load_p = truth.nodeVec[i]._pƩLoad === nothing ? 0.0 : truth.nodeVec[i]._pƩLoad
  addPinjMeasurement!(minimal; net = truth, busName = b, value = -load_p + 0.9, sigma = 1.0)
end

res_min = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(build_net(), minimal)
end
@printf("exactly determined set: %d measurements, %d states\n", length(minimal), 2 * length(truth.nodeVec) - 1)
@printf("SE quality: J = %.6f, dof = %d\n", res_min.objectiveJ, res_min.dof)

# So $J = 0$ with wrong input. $J$ measures how much the measurements contradict
# each other, and at `dof = 0` they cannot. Add the reactive injections:

## uses: build_net (warm-up cell); minimal, names (Example 1); truth (The study network, Example 1)
(@isdefined(minimal) && @isdefined(names)) || error("Run Example 1 first: it sets up minimal, names.")
@isdefined(truth) || error("Run the section \"The study network\", Example 1 first: they set up truth.")
redundant = deepcopy(minimal)
for (i, b) in enumerate(names)
  i == 1 && continue
  load_q = truth.nodeVec[i]._qƩLoad === nothing ? 0.0 : truth.nodeVec[i]._qƩLoad
  addQinjMeasurement!(redundant; net = truth, busName = b, value = -load_q + 0.7, sigma = 1.0)
end
res_red = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(build_net(), redundant)
end
@printf("redundant set (%d Qinj rows added): %d measurements, %d states\n",
        length(redundant) - length(minimal), length(redundant), 2 * length(truth.nodeVec) - 1)
@printf("SE quality: J = %.3f, dof = %d, J/dof = %.3f\n", res_red.objectiveJ, res_red.dof, res_red.objectiveJ / res_red.dof)

# Now $J$ says something about the data. The rule $J/\mathrm{dof} \approx 1$
# needs redundancy.

# ## What each measurement buys
#
# **Example 2.** Start with all voltages and active injections (ten rows, one
# degree of freedom) and add one row at a time. The last column is the largest
# voltage error against the truth.

## uses: build_net (warm-up cell); full_set, vm_true (The study network)
(@isdefined(full_set) && @isdefined(vm_true)) || error("Run the section \"The study network\" first: it sets up full_set, vm_true.")
core = filter(m -> startswith(m.id, "Vm_") || startswith(m.id, "Pinj_"), deepcopy(full_set))
extra = filter(m -> !(startswith(m.id, "Vm_") || startswith(m.id, "Pinj_")), deepcopy(full_set))
growing = deepcopy(core)
println("SE quality and largest voltage error against the truth, one row added per line (m = measurements):")
println(rpad("row added", 20), "   m  dof        J   J/dof   max |V_est - V_true| [pu]")
for step in 0:6
  step > 0 && push!(growing, extra[step])
  net = build_net()
  res = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
    runse!(net, deepcopy(growing))
  end
  err = maximum(abs.([getNodeVm(n) for n in net.nodeVec] .- vm_true))
  @printf("%-20s  %2d  %3d  %7.3f  %6.3f   %.2e\n",
          step == 0 ? "(core: Vm, Pinj)" : extra[step].id, length(growing), res.dof, res.objectiveJ,
          res.dof > 0 ? res.objectiveJ / res.dof : NaN, err)
end

# The error drops by an order of magnitude with the third reactive injection.
# More rows after that improve the statistics only. `J/dof` jumps around while
# `dof` is small; that is why the band test uses the chi-square distribution.

# ## Example 3: the on-load tap changer
#
# In the true network the ratio tap of T1 is four steps up, the model has it at
# neutral. First without releasing the tap:

## uses: build_net, truth_measurements (warm-up cell)
truth_oltc, meas_oltc = truth_measurements(ratio_step = 4.0)
res_blind = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(build_net(), deepcopy(meas_oltc))
end
@printf("T1 ratio tap not released: model at step %+d, truth at step %+d\n", 0, 4)
@printf("SE quality: J = %.1f, dof = %d, J inside its 3-sigma band: %s\n",
        res_blind.objectiveJ, res_blind.dof, res_blind.jWithin3Sigma)

# Here $J$ is about fifty times larger than with the released tap below. The
# residuals are large everywhere and removing measurements does not help,
# because the data is fine and the model is wrong.
#
# `setTapEstimation!` makes the tap position a state, counted in steps from
# neutral. `tapEstimates` has one row per released tap changer:

## uses: build_net (warm-up cell); meas_oltc (Example 3)
@isdefined(meas_oltc) || error("Run Example 3 first: it sets up meas_oltc.")
model_oltc = build_net()
release = setTapEstimation!(model_oltc; trafo = 3, mode = :ratio)
t1_ratio_before = model_oltc.branchVec[3].tap_ratio
res_oltc = with_state_estimation_config(max_iter = 40, tol = 1e-6, update_taps = false) do
  runse!(model_oltc, deepcopy(meas_oltc))
end
est = only(res_oltc.tapEstimates)                 ## one row per released changer
## the model keeps its step unless update_taps writes the fixed one back
step_after = model_oltc.branchVec[3].tap_ratio == t1_ratio_before ? est.step_model : est.step_fixed
println("T1 ratio tap, position [steps, 0 = neutral]:")
@printf("  true value (used to generate measurements):  %+7.0f\n", 4.0)
@printf("  model before estimation:                     %+7.0f\n", est.step_model)
@printf("  estimated by SE (continuous):                %+7.3f   sigma_s = %.3f steps\n", est.s_est, est.sigma_s)
@printf("  fixed to the nearest step:                   %+7.0f   %.2f sigma_s from the estimate, out of range: %s\n",
        est.step_fixed, est.round_distance_sigma, est.out_of_range)
@printf("  model after run (update_taps = false):       %+7.0f   %s\n",
        step_after, step_after == est.step_model ? "unchanged" : "written back")
@printf("SE quality: J = %.2f, dof = %d\n", res_oltc.objectiveJ, res_oltc.dof)

# The estimate is 4.03 steps and gets fixed to +4, since a tap changer has no
# position in between. `sigma_s` is the standard deviation in steps,
# `round_distance_sigma` the distance to the fixed step in units of it (0.31
# here). Well below 1 fits; with a `sigma_s` of half a step or more the data
# cannot tell 4 from 5. The info line of `runse!` shows how much $J$ rises by
# the fixing, next to the 95 % quantile of $\chi^2(k)$ for $k$ fixed steps.
#
# The model stays at step 0, `update_taps = true` would write the step back.
#
# `state_estimation.tap_estimation.enabled` switches tap estimation as a whole.
# Off, a released tap keeps its step and the row says
# `status = not_estimated`, `reason = disabled`. The other keys are in
# [State Estimation](https://welthulk.github.io/Sparlectra.jl/state_estimation/).

## uses: meas_oltc, model_oltc (Example 3)
(@isdefined(meas_oltc) && @isdefined(model_oltc)) || error("Run Example 3 first: it sets up meas_oltc, model_oltc.")
res_off = with_state_estimation_config(max_iter = 40, tol = 1e-6, tap_estimation = TapEstimationConfig(enabled = false)) do
  runse!(model_oltc, deepcopy(meas_oltc))
end
est_off = only(res_off.tapEstimates)
@printf("tap estimation switched off, T1 ratio tap at its model step %+.0f: status %s, reason %s\n",
        est_off.step_model, est_off.status, est_off.reason)
@printf("SE quality: J = %.1f, dof = %d\n", res_off.objectiveJ, res_off.dof)

# ## Example 4: the phase shifter
#
# Same transformer, now the phase tap: three steps in the true network, neutral
# in the model. Mode `:pst` releases it. It is given in degrees per step, so the
# row says `linear`. A changer with an additional voltage per step also has a
# direction alpha. That is never estimated; `alpha_deg` of `setTapEstimation!`
# only checks it.

## uses: build_net, truth_measurements (warm-up cell)
truth_pst, meas_pst = truth_measurements(phase_step = 3.0, seed = 11)
model_pst = build_net()
setTapEstimation!(model_pst; trafo = 3, mode = :pst)
res_pst = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_pst, deepcopy(meas_pst))
end
est_pst = only(res_pst.tapEstimates)
@printf("T1 phase tap (%s), position [steps, 0 = neutral]:\n", est_pst.kind)
@printf("  true value (used to generate measurements):  %+7.0f\n", 3.0)
@printf("  model before estimation:                     %+7.0f\n", est_pst.step_model)
@printf("  estimated by SE (continuous):                %+7.3f\n", est_pst.s_est)
@printf("  fixed to the nearest step:                   %+7.0f\n", est_pst.step_fixed)
@printf("SE quality: J = %.2f, dof = %d\n", res_pst.objectiveJ, res_pst.dof)

# ## Example 5: both changers at once
#
# Mode `:both` releases both taps with one state each. In the true network the
# ratio tap is two steps down and the phase tap two steps up:

## uses: build_net, truth_measurements (warm-up cell)
truth_both, meas_both = truth_measurements(ratio_step = -2.0, phase_step = 2.0, seed = 13)
model_both = build_net()
setTapEstimation!(model_both; trafo = 3, mode = :both)
res_both = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_both, deepcopy(meas_both))
end
est_ratio = only(filter(r -> r.role === :ratio, res_both.tapEstimates))
est_phase = only(filter(r -> r.role === :phase, res_both.tapEstimates))
println("T1 changer positions [steps, 0 = neutral]:")
println("  changer   true   model before   estimated by SE   fixed to")
for (row, truth_step) in ((est_ratio, -2.0), (est_phase, 2.0))
  @printf("  %-7s  %+5.0f  %+13.0f  %+16.3f  %+9.0f\n", row.role, truth_step, row.step_model, row.s_est, row.step_fixed)
end
@printf("SE quality: J = %.2f, dof = %d\n", res_both.objectiveJ, res_both.dof)

# Both come back within 0.1 steps. The ratio tap moves the voltage across the
# transformer, the phase tap the active flow in the loop, so they can be told
# apart.

# ## Example 6: the tap that cannot be estimated
#
# T3 is radial, its tap only changes the voltage behind it. Without a voltage
# measurement there, tap and voltage are one unknown. The true T3 is three steps
# up and the measurement at L3 is removed:

## uses: build_net (warm-up cell)
truth_bridge = build_net()
applyTapNameplate!(truth_bridge.branchVec[5]; tap_step = 0.0125, tap_min_step = -8.0, tap_max_step = 8.0, tap_current_step = 3.0)
runpf!(truth_bridge, 40, 1e-10, 0)
calcNetLosses!(truth_bridge)
std_bridge = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
meas_bridge = generateMeasurementsFromPF(
  truth_bridge;
  includeVm = true, includePinj = true, includeQinj = true, includePflow = true, includeQflow = true,
  noise = true, stddev = std_bridge, rng = MersenneTwister(5),
)
filter!(m -> m.id != "Vm_bus_5", meas_bridge)   ## L3 is bus 5: no voltage behind T3

model_bridge = build_net()
setTapEstimation!(model_bridge; trafo = 5, mode = :ratio)
res_bridge = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_bridge, meas_bridge)
end
est_bridge = only(res_bridge.tapEstimates)
println("T3 ratio tap (radial, no voltage measurement at L3), position [steps, 0 = neutral]:")
@printf("  true value (used to generate measurements):  %+7.0f\n", 3.0)
@printf("  model before estimation:                     %+7.0f\n", est_bridge.step_model)
@printf("  SE result:                                   %+7.0f   status %s, reason %s\n",
        est_bridge.step_fixed, est_bridge.status, est_bridge.reason)
@printf("SE quality: J = %.2f, dof = %d\n", res_bridge.objectiveJ, res_bridge.dof)
println("notice: ", est_bridge.notice)

# The estimator does not find the 3. It keeps the declared step and says so:
# status `not_estimated`, reason `radial_no_voltage_pin`. $J$ stays fine,
# because nothing in the data contradicts the model.
#
# So check the status before you trust a tap that comes back at its old
# position.

# ## Example 7: what current magnitudes can and cannot do
#
# Current magnitudes are common in older telemetry. They have no direction and
# linearize badly near zero, so Sparlectra treats them as extra rows and leaves
# them out of the observability check. First, added to a complete set:

## uses: build_net, truth_measurements (warm-up cell); full_set (The study network)
@isdefined(full_set) || error("Run the section \"The study network\" first: it sets up full_set.")
_, with_currents = truth_measurements(seed = 3, includeImag = true)
net_plain = build_net(); res_plain = with_state_estimation_config(() -> runse!(net_plain, deepcopy(full_set)); max_iter = 40, tol = 1e-6)
net_curr = build_net(); res_curr = with_state_estimation_config(() -> runse!(net_curr, deepcopy(with_currents)); max_iter = 40, tol = 1e-6)
dvm = maximum(abs.([getNodeVm(n) for n in net_plain.nodeVec] .- [getNodeVm(n) for n in net_curr.nodeVec]))
println("complete set, without and with current magnitudes:")
println("  set                measurements   J/dof")
@printf("  without currents   %12d   %5.3f\n", length(full_set), res_plain.objectiveJ / res_plain.dof)
@printf("  with currents      %12d   %5.3f\n", length(with_currents), res_curr.objectiveJ / res_curr.dof)
@printf("largest change of the estimated |V| between the two runs: %.1e pu\n", dvm)

# Ten more rows, and the state hardly moves. Now without P and Q on the 20 kV
# tie; the second set has the currents of all five branches:

## uses: build_net (warm-up cell); full_set, vm_true (The study network); with_currents (Example 7)
(@isdefined(full_set) && @isdefined(vm_true)) || error("Run the section \"The study network\" first: it sets up full_set, vm_true.")
@isdefined(with_currents) || error("Run Example 7 first: it sets up with_currents.")
sparse_set = filter(m -> !occursin("branch_2", m.id), deepcopy(full_set))
net_sparse = build_net(); append!(net_sparse.measurements, deepcopy(sparse_set))
obs_sparse = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net_sparse)
end
res_sparse = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(net_sparse)
end
err_sparse = maximum(abs.([getNodeVm(n) for n in net_sparse.nodeVec] .- vm_true))

sparse_curr = filter(m -> !occursin("branch_2", m.id) || startswith(m.id, "Imag"), deepcopy(with_currents))
net_sc = build_net(); append!(net_sc.measurements, deepcopy(sparse_curr))
obs_sc = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net_sc)
end
res_sc = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(net_sc)
end
err_sc = maximum(abs.([getNodeVm(n) for n in net_sc.nodeVec] .- vm_true))

println("no P/Q flow rows on the 20 kV tie L1-L2:")
println("  set                    measurements   observability   dof   max |V_est - V_true| [pu]")
@printf("  without currents       %12d   %-13s   %3d   %.2e\n", length(sparse_set), obs_sparse.quality, res_sparse.dof, err_sparse)
@printf("  with all currents      %12d   %-13s   %3d   %.2e\n", length(sparse_curr), obs_sc.quality, res_sc.dof, err_sc)

# The observability is the same in both, but the currents nearly halve the
# error. They improve an estimate, they cannot carry one.
#
# With `addCurrentPhasorMeasurement!` a PMU adds the angle of the current, and
# with it the direction.

# ## Example 8: PMU phasors and the reference offset
#
# A PMU measures angles against its own time base. The difference to the slack
# is one offset for all PMU angles. With `pmu_ref_offset: auto` (the default) it
# becomes a state as soon as voltage angles are present. Here the angles at H2
# and L1 are shifted by 4 degrees:

## uses: build_net, truth_measurements (warm-up cell)
_, pmu_set = truth_measurements(
  seed = 21, includeVa = true, vaBusIdxs = [2, 3], vaRefOffsetDeg = 4.0,
)
res_pmu = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(build_net(), pmu_set)
end
println("reference offset of the PMU angles at H2 and L1 [deg]:")
@printf("  true value (added to the PMU angles):  %+7.3f\n", 4.0)
@printf("  estimated by SE:                       %+7.3f\n", res_pmu.vaRefOffsetDeg === nothing ? NaN : res_pmu.vaRefOffsetDeg)
@printf("SE quality: J = %.2f, dof = %d (%d measurements)\n", res_pmu.objectiveJ, res_pmu.dof, length(pmu_set))

# The offset is found and the state is not affected. It costs one degree of
# freedom.

# ## Example 9: when the model, not the data, is wrong
#
# A breaker is open in the field but closed in the model. The four flow
# measurements of the tie read about zero. The model has its own power flow,
# solved with the wrong topology.

## uses: build_net (warm-up cell)
truth_topo = build_net()
for br in (truth_topo.branchVec[2],)                 ## the 20 kV tie is really open
  br.status = 0
  br.from_status = 0
  br.to_status = 0
end
runpf!(truth_topo, 40, 1e-10, 0)
calcNetLosses!(truth_topo)
std_topo = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
meas_topo = generateMeasurementsFromPF(
  truth_topo;
  includeVm = true, includePinj = true, includeQinj = true, includePflow = true, includeQflow = true,
  noise = true, stddev = std_topo, rng = MersenneTwister(31),
)
model_topo = build_net()                             ## the model still has it closed
for (dir, val) in ((:from, 0.05), (:to, -0.04))
  addPflowMeasurement!(meas_topo; net = model_topo, fromBus = "L1", toBus = "L2", value = val, sigma = 0.7, direction = dir)
  addQflowMeasurement!(meas_topo; net = model_topo, fromBus = "L1", toBus = "L2", value = val / 3, sigma = 0.7, direction = dir)
end

## the model's own power flow: it gives the pre-check the flow the model
## expects on the tie (a flat start expects none and gives no verdict)
runpf!(model_topo, 40, 1e-10, 0)
pre = validate_topology(model_topo, meas_topo)
for f in pre.findings
  println("pre-check: ", f.kind, " at ", f.location, " (", f.severity, "): ", f.evidence)
end
res_topo = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_topo, meas_topo)
end
@printf("tie closed in the model (wrong):   SE quality J = %.1f, dof = %d, J inside its 3-sigma band: %s\n",
        res_topo.objectiveJ, res_topo.dof, res_topo.jWithin3Sigma)

model_fixed = build_net()
for br in (model_fixed.branchVec[2],)
  br.status = 0
  br.from_status = 0
  br.to_status = 0
end
res_fixed = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_fixed, deepcopy(meas_topo))
end
@printf("tie open in the model (corrected): SE quality J = %.1f, dof = %d, J inside its 3-sigma band: %s\n",
        res_fixed.objectiveJ, res_fixed.dof, res_fixed.jWithin3Sigma)

# The pre-check names the tie before the estimation: the model expects about
# 5.7 MW, all four rows read near zero. `runse!` repeats this as a warning.
# Without a power flow in the model (flat start) the check has nothing to
# compare.
#
# Sparlectra reports and does not switch anything. A topology error looks like
# bad data, and an elimination would remove four good measurements without
# fixing the cause.

# ## Example 10: island-wise estimation
#
# With coupler and tie open there are two networks. Each is estimated with its
# own rows and its own angle reference.

## uses: build_net (warm-up cell)
iso = build_net()
addProsumer!(net = iso, busName = "H2", type = "EXTERNALNETWORKINJECTION", referencePri = "H2", vm_pu = 1.015, va_deg = 0.0)
for b in (1, 2)                                      ## coupler and tie open
  iso.branchVec[b].status = 0
  iso.branchVec[b].from_status = 0
  iso.branchVec[b].to_status = 0
end
validate!(net = iso)
runpf!(iso, 40, 1e-10, 0; islands_enabled = true)
calcNetLosses!(iso)
std_iso = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
meas_iso = generateMeasurementsFromPF(
  iso;
  includeVm = true, includePinj = true, includeQinj = true, includePflow = true, includeQflow = true,
  noise = true, stddev = std_iso, rng = MersenneTwister(41),
)

model_iso = build_net()
addProsumer!(net = model_iso, busName = "H2", type = "EXTERNALNETWORKINJECTION", referencePri = "H2", vm_pu = 1.015, va_deg = 0.0)
for b in (1, 2)
  model_iso.branchVec[b].status = 0
  model_iso.branchVec[b].from_status = 0
  model_iso.branchVec[b].to_status = 0
end
validate!(net = model_iso)
res_iso = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(model_iso, meas_iso)
end
println("SE quality per AC island:")
println("  island  buses  converged        J  dof  J band")
for isl in res_iso.islands
  @printf("  %6d  %5d  %-9s  %7.3f  %3d  %s\n", isl.island, isl.n_bus, isl.converged, isl.objectiveJ, isl.dof, isl.band_reason)
end
@printf("  %6s  %5d  %-9s  %7.3f  %3d\n", "total", sum(isl.n_bus for isl in res_iso.islands), "", res_iso.objectiveJ, res_iso.dof)

# The totals are sums over the islands. Look at the single rows: a badly
# measured island can hide in the total.

# ## Example 11: J and J_active
#
# One flow measurement is off by 25 MW.

## uses: build_net (warm-up cell); full_set (The study network)
@isdefined(full_set) || error("Run the section \"The study network\" first: it sets up full_set.")
bad_set = deepcopy(full_set)
k = findfirst(m -> m.id == "Pflow_branch_1_from", bad_set)
bad_set[k] = Measurement(
  typ = bad_set[k].typ, value = bad_set[k].value + 25.0, sigma = bad_set[k].sigma,
  branchIdx = bad_set[k].branchIdx, direction = bad_set[k].direction, id = bad_set[k].id,
)
res_bad = with_state_estimation_config(max_iter = 40, tol = 1e-6) do
  runse!(build_net(), deepcopy(bad_set))
end
@printf("plain WLS, P flow H1-H2 at H1 off by %+.0f MW: SE quality J = %.1f, dof = %d, J inside its 3-sigma band: %s\n",
        bad_set[k].value - full_set[k].value, res_bad.objectiveJ, res_bad.dof, res_bad.jWithin3Sigma)

# In replacement mode the row stays in the set but gets a large sigma during the
# solve. The statistics keep the original sigma:

## uses: build_net (warm-up cell); bad_set (Example 11)
@isdefined(bad_set) || error("Run Example 11 first: it sets up bad_set.")
res_repl = with_state_estimation_config(robust_mode = :replacement, k_suppress = 4.0, suppression_sigma = 2000.0) do
  runse!(build_net(), deepcopy(bad_set))
end
act = res_repl.activeObjective
println("replacement mode:")
@printf("  J over all rows, original sigma:            %8.2f, dof = %d\n", res_repl.objectiveJ, res_repl.dof)
@printf("  J_active over the rows the solve trusted:   %8.2f, dof = %d\n", act.j, act.dof)
@printf("  rows suppressed:                            %5d\n", act.suppressed)

# The pre-check also warns of a KCL violation at H1, because the wrong flow does
# not fit the injections. From outside a gross error and a wrong breaker status
# look alike.
#
# The three `down-weighting` lines are the rounds of the replacement mode. Each
# round picks the rows at or above `k_suppress` again: six, three, then one.
#
# The full $J$ still shows the broken transducer. $J_\mathrm{active}$ shows how well the
# state fits the rows that were used. Look at both.

# ## J is too large. What now?
#
# | Symptom | Likely cause | What to do |
# |---|---|---|
# | A few rows with large normalized residuals, the rest clean | **Measurement error** | Find and remove them, see the [diagnostics chapter](https://welthulk.github.io/Sparlectra.jl/generated/workshop_se_diagnostics/) |
# | Large residuals in a whole area, removing rows does not help | **Model error**: a tap or a shunt | Release it (`setTapEstimation!`, `setShuntEstimation!`) and see whether $J$ drops |
# | Flow near zero on an element that is in service in the model, or flow on an open one | **Topology error** | Read `validate_topology` and correct the status |
# | $J$ is small or zero and everything looks perfect | **Too few measurements** | Check `dof` and whether a released tap was estimated at all |
#
# Check in this order: topology, model parameters, single measurements.

# ## Where to go next
#
# - [State-Estimation Configuration](https://welthulk.github.io/Sparlectra.jl/state_estimation_configuration/):
#   all keys with their defaults.
# - [State Estimation](https://welthulk.github.io/Sparlectra.jl/state_estimation/):
#   measurement types and the CSV format.
# - [Diagnostics notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_se_diagnostics.ipynb):
#   bad data, robust estimation, shunts.
# - [Basics notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb):
#   from the network to the first estimate.
