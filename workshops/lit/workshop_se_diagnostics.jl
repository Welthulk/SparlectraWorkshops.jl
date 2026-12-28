# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_se_diagnostics.jl                              #src
# purpose: Literate.jl source of the SE diagnostics workshop notebook and its #src
#          Documenter page: bad-data localization, sequential elimination,    #src
#          robust estimation, current measurements, shunt estimation.         #src
#          Regenerate the committed outputs with                              #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Bad data and parameter estimation
#
# > **Level: Expert**, after the [state-estimation basics notebook](https://welthulk.github.io/Sparlectra.jl/generated/workshop_state_estimation/). You should know $J$, `dof` and observability.
#
# With healthy data $J/\mathrm{dof}$ is about 1. Real telemetry has gross
# errors: a stuck transducer, a wrong sign, a wrong CT ratio. This notebook
# detects them, finds the bad measurement and removes it or gives it less weight.
# The last example estimates the susceptance of a shunt reactor.
#
# The network is the 7-bus ring of the basics notebook:
#
# ```text
#  (slack)
#    B1 ---- B2 ---- B3 ---- B4
#    |         \    /         |
#    |          \  /          |
#    |           \/           |
#    |           /\           |
#    B7 ---- B6 ---- B5 ------+
# ```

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

# ## Warm-up
#
# Run this cell and the next one first, then any chapter. `warmup()` compiles
# everything once and takes a while.

using Sparlectra
using Random
using Printf

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_se_diagnostics.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_se_diagnostics"))
warmup()

# ## The study network and a healthy measurement set
#
# The solved power flow is the true state. The measurements are taken from it
# with seeded Gaussian noise of the declared standard deviations.

net = Net(name = "workshop_se_diag_7bus", baseMVA = 100.0)

addBus!(net = net, busName = "B1", vn_kV = 110.0, vm_pu = 1.02, va_deg = 0.0)
for i in 2:7
  addBus!(net = net, busName = "B$(i)", vn_kV = 110.0, vm_pu = 1.0, va_deg = 0.0)
end

addPIModelACLine!(net = net, fromBus = "B1", toBus = "B2", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B2", toBus = "B3", r_pu = 0.011, x_pu = 0.085, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B3", toBus = "B4", r_pu = 0.012, x_pu = 0.090, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B4", toBus = "B5", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B5", toBus = "B6", r_pu = 0.011, x_pu = 0.085, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B6", toBus = "B7", r_pu = 0.012, x_pu = 0.090, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B7", toBus = "B1", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B2", toBus = "B5", r_pu = 0.009, x_pu = 0.070, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "B3", toBus = "B6", r_pu = 0.009, x_pu = 0.070, b_pu = 0.0, status = 1)

addProsumer!(net = net, busName = "B1", type = "EXTERNALNETWORKINJECTION", referencePri = "B1", vm_pu = 1.02, va_deg = 0.0)
addProsumer!(net = net, busName = "B3", type = "GENERATOR", p = 60.0, q = 10.0)
addProsumer!(net = net, busName = "B2", type = "LOAD", p = 35.0, q = 10.0)
addProsumer!(net = net, busName = "B4", type = "LOAD", p = 45.0, q = 15.0)
addProsumer!(net = net, busName = "B5", type = "LOAD", p = 25.0, q = 8.0)
addProsumer!(net = net, busName = "B6", type = "LOAD", p = 30.0, q = 10.0)
addProsumer!(net = net, busName = "B7", type = "LOAD", p = 20.0, q = 6.0)

ok, msg = validate!(net = net)
ok || error("Network validation failed: $msg")

ite_pf, status_pf = runpf!(net, 40, 1e-10, 0)
status_pf == 0 || error("Power flow did not converge")
calcNetLosses!(net)   ## populates the branch flows Example 5 reads

## the truth, kept for later comparisons (the estimator never sees it)
vm_true = [net.nodeVec[i]._vm_pu for i in eachindex(net.nodeVec)]

std = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
setMeasurementsFromPF!(
  net;
  includeVm = true,
  includePinj = true,
  includeQinj = true,
  includePflow = true,
  includeQflow = true,
  noise = true,
  stddev = std,
  rng = MersenneTwister(42),
)
println("reference power flow (true state):  ", ite_pf, " iterations")
println("measurement set from the true state: ", length(net.measurements), " rows, seeded noise")

# ## Detection: the band test on a healthy set
#
# **Example 1: what healthy looks like.** `validate_measurements` runs the
# estimator and returns a report. $J(\hat{x})$ is approximately chi-square
# distributed with $\nu = \mathrm{dof}$. That distribution is skewed for small
# $\nu$, so Sparlectra uses the Wilson-Hilferty transformation, which is close
# to normal:
#
# ```math
# z_{WH} = \frac{(J/\nu)^{1/3} - \left(1 - \frac{2}{9\nu}\right)}{\sqrt{\frac{2}{9\nu}}}
# ```
#
# The reason `:high` means bad data or a wrong model. `:low` means the residuals
# are smaller than the sigmas suggest. `small_redundancy` marks results with
# $\nu < 30$.

## uses: net (The study network and a healthy measurement set)
@isdefined(net) || error("Run the section \"The study network and a healthy measurement set\" first: it sets up net.")
rep = validate_measurements(net)
println("Healthy set, band test of the estimate:")
println("  estimator converged:                   ", rep.converged)
println("  global consistency:                    ", rep.global_consistency)
@printf("  objective J [-]:                       %.2f\n", rep.objective.value)
@printf("  degrees of freedom dof [-]:            %d\n", rep.objective.dof)
@printf("  J/dof [-] (healthy: near 1):           %.3f\n", rep.objective.value / rep.objective.dof)
@printf("  z_wh [-] (in band: |z_wh| <= 3):       %.3f   reason = %s\n", rep.objective.z_wh, rep.objective.reason)
println("  suspicious measurements (|r_N| >= 3):  ", length(rep.suspicious_measurements))

# The ratio $J/\mathrm{dof}$ is near 1, $|z_{WH}| \le 3$ and no row is suspicious.
#
# `omega_path` says how the residual covariance was computed. Above
# `state_estimation.takahashi_min_states` states (default 200) the diagnostics
# use a sparse Takahashi inverse, which is cheaper and gives the same numbers.

## uses: rep (Example 1)
@isdefined(rep) || error("Run Example 1 first: it sets up rep.")
println("omega_path: ", rep.omega_path)

# ## Localization: normalized residuals and w_ii
#
# **Example 2: one gross error.** One active-power flow gets +25 MW, about 36
# times its sigma of 0.7 MW. The raw residuals do not show which row is wrong,
# because the fit spreads the error over the neighbors. The **normalized
# residual** divides by the scatter expected at that row:
#
# ```math
# r_i^N = \frac{r_i}{\sqrt{\Omega_{ii}}}, \qquad \Omega = \mathrm{diag}(W)^{-1} - H G^{-1} H^{\top}
# ```
#
# The row with the largest $|r^N|$ is the first suspect.
#
# The value $w_{ii} = \Omega_{ii} \, w_i \in [0, 1]$ says how much of an error in row $i$
# shows up in its own residual. At 0 the row is critical and its residual shows
# nothing. Only rows with $w_{ii} > 0.3$ count as localizable; below that a large
# $r^N$ may come from another row.

## uses: net (The study network and a healthy measurement set)
@isdefined(net) || error("Run the section \"The study network and a healthy measurement set\" first: it sets up net.")
bad_idx = findfirst(m -> m.typ == Sparlectra.PflowMeas, net.measurements)
m0 = net.measurements[bad_idx]
net.measurements[bad_idx] = Measurement(typ = m0.typ, value = m0.value + 25.0, sigma = m0.sigma, busIdx = m0.busIdx, branchIdx = m0.branchIdx, direction = m0.direction, id = m0.id, linkIdx = m0.linkIdx)
println("Measurement ", m0.id, " (line B1-B2 at B1), active power flow P [MW]:")
@printf("  measured, healthy (with noise):   %6.2f\n", m0.value)
@printf("  measured after corruption:        %6.2f   (+25 MW)\n", m0.value + 25.0)
@printf("  declared sigma:                   %6.2f\n", m0.sigma)

rep_bad = validate_measurements(net)
println()
println("Band test of the estimate with the corrupted row:")
@printf("  J/dof [-]:                        %6.1f\n", rep_bad.objective.value / rep_bad.objective.dof)
@printf("  z_wh [-]:                         %6.1f   reason = %s\n", rep_bad.objective.z_wh, rep_bad.objective.reason)
@printf("  suspicious rows (|r_N| >= 3):     %6d\n", length(rep_bad.suspicious_measurements))
top = rep_bad.largest_normalized_residual
println("  prime suspect (largest |r_N|):    ", top.id)
println("Ranking, top 5 (localizable if w_ii > 0.3):")
println("  measurement             |r_N| [-]   w_ii [-]   localizable")
for row in rep_bad.measurement_ranking[1:5]
  @printf("  %-22s %9.1f %10.2f   %s\n", row.id, row.abs_normalized_residual, row.wii, row.localizable)
end

# The test reports `:high` and the wrong row is at the top. Several healthy rows
# are above the threshold too, because the wrong row pulls the state. So remove
# one row at a time.
#
# ## Treatment 1: sequential elimination
#
# **Example 3: remove, re-run, repeat.** `runse_diagnostics` removes the worst
# localizable row and estimates again, until the band test passes, no
# localizable suspect is left or `max_eliminations` is reached. Zero-injection
# pseudo-measurements and derived shunt rows are never removed.

## uses: net (The study network and a healthy measurement set)
@isdefined(net) || error("Run the section \"The study network and a healthy measurement set\" first: it sets up net.")
diag = with_state_estimation_config(max_eliminations = 3) do
  runse_diagnostics(net)
end
println("Sequential elimination (max_eliminations = 3): ", length(diag.eliminations), " row(s) removed, stop reason = ", diag.stop_reason)
println("  step   removed measurement      |r_N| before removal [-]")
for e in diag.eliminations
  @printf("  %4d   %-22s %8.1f\n", e.elimination, e.id, abs(e.normalized_residual_before))
end
fin = diag.final_diagnostics
println("Band test of the estimate after elimination:")
@printf("  J/dof [-]:                        %6.3f\n", fin.objective.value / fin.objective.dof)
@printf("  z_wh [-]:                         %6.3f   reason = %s\n", fin.objective.z_wh, fin.objective.reason)
@printf("  suspicious rows (|r_N| >= 3):     %6d\n", length(fin.suspicious_measurements))

# One row was removed, the right one, and the band test passes. The other
# suspects of Example 2 are fine again.
#
# ## Treatment 2: robust estimation (ride through it)
#
# **Example 4: keep the row with less weight.** An online estimator has to give a
# good state even while the error is present. With `robust = true` the solve
# weight of each row follows from its residual $t = |r_i| / \sigma_i$ in every
# iteration:
#
# * for $t \le 3$: unchanged,
# * for $3 < t \le 6$: sigma widened to $\sigma (2t/3 - 1)$,
# * for $t > 6$: sigma set to $|r_i|/3$, the row has almost no influence.
#
# Both $J$ and the normalized residuals keep the original sigmas.
# `SEResult.robustRows` lists the rows that were changed.

## uses: bad_idx, m0 (Example 2); net, vm_true (The study network and a healthy measurement set)
(@isdefined(bad_idx) && @isdefined(m0)) || error("Run Example 2 first: it sets up bad_idx, m0.")
(@isdefined(net) && @isdefined(vm_true)) || error("Run the section \"The study network and a healthy measurement set\" first: it sets up net, vm_true.")
meas_bad = Measurement[m for m in net.measurements]   ## still contains the +25 MW error
## the same set with the healthy row restored, as the reference level
meas_ok = copy(meas_bad)
meas_ok[bad_idx] = m0

res_ok = with_state_estimation_config(max_iter = 20, tol = 1e-6, update_net = false) do
  runse!(net, meas_ok)
end
res_plain = with_state_estimation_config(max_iter = 20, tol = 1e-6, update_net = false) do
  runse!(net, meas_bad)
end
res_robust = with_state_estimation_config(max_iter = 20, tol = 1e-6, update_net = false, robust = true) do
  runse!(net, meas_bad)
end

err_ok = maximum(abs.(abs.(res_ok.voltages) .- vm_true))
err_plain = maximum(abs.(abs.(res_plain.voltages) .- vm_true))
err_robust = maximum(abs.(abs.(res_robust.voltages) .- vm_true))
println("Largest voltage magnitude error over B1..B7, max |Vm_est - Vm_true| [pu]:")
@printf("  plain WLS, healthy set (reference):         %.5f\n", err_ok)
@printf("  plain WLS, corrupted row at full weight:    %.5f\n", err_plain)
@printf("  robust WLS, corrupted row down-weighted:    %.5f\n", err_robust)
println("Robust rows (left stage 0), t = |r| / sigma:")
println("  measurement             stage   t [-]   sigma factor [-]")
for rw in res_robust.robustRows
  @printf("  %-22s %5d %7.1f %12.1f\n", rw.id, rw.stage, rw.t, rw.sigma_factor)
end

# Both runs on the corrupted set start with the warning `kcl_violation at bus
# B1`: the P balance there misses by 27 MW, 19 sigma. `B1` is fully measured, so
# the pre-check sees the error on the raw values. Examples 2 and 3 do not show
# the warning because the diagnostics skip the pre-check.
#
# The bad row is in stage 2. The voltage error of the robust run is 0.00074 pu,
# as good as with the healthy set (0.00076 pu); plain WLS has 0.00113 pu. Use
# robust estimation to keep running and elimination to find the broken channel.
#
# ## Current-magnitude measurements
#
# **Example 5: currents as extra rows.** Many bays measure only the current. A
# current magnitude (`ImagMeas`, in ampere) adds redundancy, with some limits:
#
# * It has no direction and its derivative blows up near zero. The rows enter
#   from `state_estimation.imag_activation_iteration` on (default 2), and rows
#   below three times their sigma stay out.
# * It does not count for observability. The system must be observable without
#   it.

## uses: net (The study network and a healthy measurement set, Example 4)
@isdefined(net) || error("Run the section \"The study network and a healthy measurement set\", Example 4 first: they set up net.")
p12 = get_branch_p_from_to_mw(net, "B1", "B2")
q12 = get_branch_q_from_to_mvar(net, "B1", "B2")
vm1 = net.nodeVec[net.busDict["B1"]]._vm_pu
i12_A = 1000.0 * sqrt(p12^2 + q12^2) / (sqrt(3.0) * 110.0 * vm1)
addImagMeasurement!(net; fromBus = "B1", toBus = "B2", direction = :from, value = i12_A, sigma = 5.0)
println("Line B1-B2 at B1, current magnitude |I| [A]:")
@printf("  true (from the power flow), added as ImagMeas:  %.1f   sigma 5.0\n", i12_A)

gobs = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
rep_i = validate_measurements(net)
println("Measurement rows used, of ", length(net.measurements), " active:")
println("  observability check (ImagMeas excluded):  ", gobs.n_measurements)
println("  diagnostics report (ImagMeas included):   ", length(rep_i.measurement_ranking), ", dof = ", rep_i.objective.dof)

# The observability check counts one row less than the diagnostics: the current.
# With current rows the residual statistics depend on the operating point.
#
# ## Parameter estimation: a shunt reactor's susceptance
#
# **Example 6: when the model is wrong.** Three buses, a 30 MVar reactor at `S3`.
# `qShunt` is the reactive power in MVar at 1 pu voltage, $B > 0$ is a capacitor,
# $B < 0$ a reactor. So the reactor is `qShunt = -30`, $B = -0.30$ pu on 100 MVA.
# The model has it 20 percent too large, $B = -0.36$ pu.
#
# All measurements are right, but every run misfits around `S3` and an
# elimination would remove good rows. `setShuntEstimation!` makes $B$ a state and
# the reactive power of the bay (`ShuntQMeas`) provides the information.
# `state_estimation.update_shunts` (default `true`) writes the estimate into the
# model. Run 1 has it off, run 2 on.

net_sh = Net(name = "workshop_se_shunt", baseMVA = 100.0)
addBus!(net = net_sh, busName = "S1", vn_kV = 110.0, vm_pu = 1.02, va_deg = 0.0)
addBus!(net = net_sh, busName = "S2", vn_kV = 110.0)
addBus!(net = net_sh, busName = "S3", vn_kV = 110.0)
addPIModelACLine!(net = net_sh, fromBus = "S1", toBus = "S2", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net_sh, fromBus = "S2", toBus = "S3", r_pu = 0.011, x_pu = 0.085, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net_sh, fromBus = "S1", toBus = "S3", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addProsumer!(net = net_sh, busName = "S1", type = "EXTERNALNETWORKINJECTION", referencePri = "S1", vm_pu = 1.02, va_deg = 0.0)
addProsumer!(net = net_sh, busName = "S2", type = "ENERGYCONSUMER", p = 35.0, q = 12.0)
addProsumer!(net = net_sh, busName = "S3", type = "ENERGYCONSUMER", p = 28.0, q = 9.0)
addShunt!(net = net_sh, busName = "S3", pShunt = 0.0, qShunt = -30.0)   ## the reactor (B < 0), TRUE value
ok_sh, msg_sh = validate!(net = net_sh)
ok_sh || error("shunt demo net invalid: $msg_sh")
runpf!(net_sh, 40, 1e-10, 0)

## measurements derived from the TRUE state, including the bay Q measurement
std_sh = measurementStdDevs(vm = 1e-3, pinj = 0.1, qinj = 0.1, pflow = 0.1, qflow = 0.1, shuntq = 0.1)
meas_sh = generateMeasurementsFromPF(net_sh; includeShuntQ = true, noise = false, stddev = std_sh)

## now falsify the MODEL: factor 1.2 on the susceptance, then release it
sh = net_sh.shuntVec[1]
b_true = imag(sh.y_pu_shunt)
sh.y_pu_shunt = complex(real(sh.y_pu_shunt), 1.2 * b_true)
b_model_before = imag(sh.y_pu_shunt)
setShuntEstimation!(net_sh; busName = "S3")

## run 1: estimate only, no write-back
res_sh = with_state_estimation_config(max_iter = 30, tol = 1e-6, update_net = false, update_shunts = false) do
  runse!(net_sh, meas_sh)
end
row = only(res_sh.shuntEstimates)
b_after_run1 = imag(sh.y_pu_shunt)
## run 2: the same estimation with write-back (the default)
with_state_estimation_config(max_iter = 30, tol = 1e-6, update_net = false, update_shunts = true) do
  runse!(net_sh, meas_sh)
end
b_after_run2 = imag(sh.y_pu_shunt)

println("Shunt at S3 (reactor), susceptance B [pu]:")
@printf("  true value (used to generate measurements):    %.2f\n", b_true)
@printf("  model before estimation (falsified):           %.2f\n", b_model_before)
@printf("  estimated by SE:                               %.2f\n", row.B_est)
@printf("  model after run 1 (update_shunts = false):     %.2f   %s\n", b_after_run1, b_after_run1 == b_model_before ? "unchanged" : "changed")
@printf("  model after run 2 (update_shunts = true):      %.2f   %s\n", b_after_run2, isapprox(b_after_run2, row.B_est; atol = 1e-4) ? "written back" : "not written back")
@printf("SE quality: J = %.1e, dof = %d\n", res_sh.objectiveJ, res_sh.dof)

# Both runs warn `kcl_violation at bus S3`: the Q balance misses by 5.9 MVar, 34
# sigma. That is the model error of 0.06 pu on 100 MVA times $V^2$. Run 1 leaves
# the wrong value in the model, so run 2 warns again.
#
# The estimate is -0.30 pu, the true value. $J$ is practically zero because the
# measurements have no noise.
#
# Without a Q measurement in the bay, `deriveShuntPseudoMeasurements!` can derive
# one from the bay current and a local voltage measurement. A released shunt
# without any information is not estimated; its row says `frozen = true`.
#
# ## Where to go next
#
# - [State Estimation](https://welthulk.github.io/Sparlectra.jl/state_estimation/):
#   measurement tables, the page in the Web UI, power flow and N-1 from an
#   estimate (`runpf_from_se!`).
# - [State Estimation Extensions](https://welthulk.github.io/Sparlectra.jl/state_estimation_extensions/):
#   busbar couplers and FACTS devices.
# - [State-Estimation Configuration](https://welthulk.github.io/Sparlectra.jl/state_estimation_configuration/):
#   all keys.
# - [Basics notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb).
