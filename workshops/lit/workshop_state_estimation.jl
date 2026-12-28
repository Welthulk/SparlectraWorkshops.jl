# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_state_estimation.jl                            #src
# purpose: Literate.jl source of the state-estimation workshop notebook and   #src
#          its Documenter page. Deep dive on the tour's estimation chapter;   #src
#          regenerate                                                          #src
#          the committed outputs with                                         #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # State estimation from noisy measurements
#
# > **Level: Advanced to Expert**, builds on the advanced tour.
#
# State estimation fits the bus voltages to redundant, noisy measurements
# (voltages, injections, flows) by weighted least squares (WLS). Each measurement
# counts with the inverse of its variance.
#
# Here the measurements come from a solved power flow plus noise, so every
# estimate can be checked against the known state. The network is a ring of
# seven buses with the grid connection at B1 and the cross-ties B2-B5 and
# B3-B6:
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
# Every printed number sits next to an @assert (the scenarios-workshop     #src
# pattern): the notebook cannot drift silently.        #src
# Run this cell first. The chapters build on each other. `warmup()` compiles
# everything once and takes a while.

using Sparlectra
using Random
using LinearAlgebra
using Printf

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_state_estimation.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_state_estimation"))
warmup()

# ## Build the study network
#
# **Example 1.** Seven 110 kV buses, slack at `B1`, a generator at `B3`,
# loads at the other buses. The sections up to the estimated state all belong
# to this example.

net = Net(name = "workshop_se_7bus", baseMVA = 100.0)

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

# ## Solve the reference power flow
#
# This is the true state. The measurements are taken from it; the estimator
# does not see it.

## uses: net (Example 1)
@isdefined(net) || error("Run Example 1 first: it sets up net.")
ite_pf, status_pf = runpf!(net, 40, 1e-10, 0)
status_pf == 0 || error("Power flow did not converge")
println("reference power flow (true state): ", ite_pf, " iterations")
@assert ite_pf == 5                                                         #src
## the true state, kept for the comparison with the estimate below
vm_true = [net.nodeVec[i]._vm_pu for i in eachindex(net.nodeVec)]
va_true = [net.nodeVec[i]._va_deg for i in eachindex(net.nodeVec)]

# ## Derive a noisy measurement set
#
# `measurementStdDevs` sets one standard deviation per kind (pu for voltages,
# MW/MVar for powers). `setMeasurementsFromPF!` reads the solved state and adds
# Gaussian noise of that size.

## uses: net (Example 1, Solve the reference power flow)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\" first: they set up net.")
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
println("measurement set from the true state: ", length(net.measurements), " rows, seeded noise")
@assert length(net.measurements) == 57                                      #src

# ## Check observability
#
# WLS minimizes the weighted squared residuals of the $m$ measurements $z_i$
# with the models $h_i(x)$ and the accuracies $\sigma_i$:
#
# $$J(x) = \sum_{i=1}^{m} \frac{(z_i - h_i(x))^2}{\sigma_i^2}$$
#
# Each Newton step solves
#
# $$G\,\Delta x = H^{\top} W r, \qquad G = H^{\top} W H, \qquad W = \mathrm{diag}(1/\sigma_i^2)$$
#
# with the measurement Jacobian $H$. This has a solution only when
# $\mathrm{rank}(H) = n$, and that is what observable means. The states are one
# magnitude per bus and one angle per bus except the slack, here
# $n = 2\,n_{bus} - 1 = 13$.

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\" first: they set up net.")
gobs = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("global observability of the set: quality = ", gobs.quality)
@assert gobs.quality == :good                                               #src
println("  measurement rows m = ", gobs.n_measurements, ", state variables n = ", gobs.n_states)
@assert gobs.n_measurements == 57 && gobs.n_states == 13                    #src

# ## Run the estimator
#
# `runse!` starts flat. With `state_estimation.update_net = true` it writes the
# estimated voltages into the network. The settings come from the active
# configuration; `with_state_estimation_config` changes them for one run.

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\" first: they set up net.")
se = with_state_estimation_config(max_iter = 12, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = true) do
  runse!(net)
end

println("SE converged: ", se.converged, " in ", se.iterations, " iterations")
@assert se.converged && se.iterations == 3                                  #src
@printf("objective J of the estimate [-]: %.2f\n", se.objectiveJ)
@assert 30 < se.objectiveJ < 70                                             #src

# ## Inspect the estimated state
#
# `SEResult.voltages` holds the estimated voltage per bus. Magnitudes should
# match the reference within 1e-3 pu, angles within 0.02°. The slack `B1` keeps
# 0°, its magnitude is estimated like the others.
#
# Look at $J/\mathrm{dof}$ first, with $\mathrm{dof} = m - n$. For Gaussian
# noise $J$ is about chi-square distributed with mean `dof`, so the ratio is
# near 1. Far above: bad data or a wrong model. Far below: the sigmas are too
# pessimistic.

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator); se (Run the estimator); va_true, vm_true (Solve the reference power flow)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\" first: they set up net.")
@isdefined(se) || error("Run the section \"Run the estimator\" first: it sets up se.")
(@isdefined(va_true) && @isdefined(vm_true)) || error("Run the section \"Solve the reference power flow\" first: it sets up va_true, vm_true.")
@printf("J/dof of the estimate [-]:       %.3f   (healthy noise: approximately 1)\n", se.objectiveJ / se.dof)
@assert 0.5 < se.objectiveJ / se.dof < 2.0                                  #src

println("dof = m - n (redundant rows):    ", se.dof)
@assert se.dof == 44                                                        #src
println("J within 3σ band:                ", se.jWithin3Sigma)
@assert se.jWithin3Sigma === true                                           #src
println()
println("Bus voltages, true (reference power flow) and estimated:")
println("  bus   Vm true [pu]   Vm est [pu]   Va true [deg]   Va est [deg]")
for (name, idx) in sort(collect(net.busDict); by = last)
  v = se.voltages[idx]
  @printf("  %-4s %12.4f %13.4f %15.3f %14.3f\n", name, vm_true[idx], abs(v), va_true[idx], rad2deg(angle(v)))
  @assert 0.9 < abs(v) < 1.1 && abs(rad2deg(angle(v))) < 10                 #src
end

# ## Building measurement sets manually
#
# **Example 2.** Real measurements arrive one by one. The `add*Measurement!`
# helpers take bus and branch names. This set is far too small:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\" first: they set up net.")
empty!(net.measurements)

addVmMeasurement!(net; busName = "B1", value = 1.02, sigma = 0.002)
addPinjMeasurement!(net; busName = "B2", value = -35.0, sigma = 1.0)
addQinjMeasurement!(net; busName = "B2", value = -10.0, sigma = 1.0)
addPflowMeasurement!(net; fromBus = "B1", toBus = "B2", value = 22.0, sigma = 0.8, direction = :from)
addQflowMeasurement!(net; branchNr = 1, value = 7.0, sigma = 0.8, direction = :to)

obs = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("sparse manual set: quality = ", obs.quality)
@assert obs.quality == :not_observable                                      #src
println("  measurement rows m = ", obs.n_measurements, ", state variables n = ", obs.n_states)
@assert obs.n_measurements == 5 && obs.n_states == 13                       #src

# Five measurements for 13 states: not observable.
#
# ## Observability on paper: three small matrices
#
# **Example 3 (`H_B`).** Three measurements, three states, the identity.
# Observable, but every row is critical: lose one and a state is gone.

H_B = [
  1.0 0.0 0.0
  0.0 1.0 0.0
  0.0 0.0 1.0
]
obs_B = evaluate_observability_matrix(H_B)
println("H_B: numerically observable = ", obs_B.numerical_observable, ", dof = m - n = ", obs_B.dof)
@assert obs_B.numerical_observable === true && obs_B.dof == 0               #src
println("  critical rows of H_B: ", obs_B.numerical_critical_measurement_indices)
@assert obs_B.numerical_critical_measurement_indices == [1, 2, 3]           #src

# **Example 4 (`H_A`).** Two extra rows, both about states 1 and 2. dof is 2,
# but row 3 stays critical, because only it sees state 3. Redundancy counts per
# state.

H_A = [
  1.0 0.0 0.0
  0.0 1.0 0.0
  0.0 0.0 1.0
  1.0 1.0 0.0
  1.0 1.0 0.0
]
obs_A = evaluate_observability_matrix(H_A)
println("H_A: numerically observable = ", obs_A.numerical_observable, ", dof = m - n = ", obs_A.dof)
@assert obs_A.numerical_observable === true && obs_A.dof == 2               #src
println("  critical rows of H_A: ", obs_A.numerical_critical_measurement_indices)
@assert obs_A.numerical_critical_measurement_indices == [3]                 #src
for i in axes(H_A, 1)
  println("  row ", i, " of H_A: numerical check ", numerical_row_redundant(H_A, i) ? "redundant" : "CRITICAL", ", structural check ", structural_row_redundant(H_A, i) ? "redundant" : "CRITICAL")
  @assert numerical_row_redundant(H_A, i) == (i != 3)                       #src
end

# **Example 5 (`H_E`).** A 4-bus chain, one row per measurement. A flow sees the
# difference of two states (+1 and -1), an injection in this simplified form
# one state (+1):
#
# ```text
#   row 1: flow 1-2    row 2: flow 2-3    row 3: flow 3-4
#   row 4: injection at 2                 row 5: flow 1-3
# ```
#
# In a real AC Jacobian an injection row also touches all neighbors, and the
# entries are sensitivities, not ones.

H_E = [
  1.0 -1.0 0.0 0.0
  0.0 1.0 -1.0 0.0
  0.0 0.0 1.0 -1.0
  0.0 1.0 0.0 0.0
  1.0 0.0 -1.0 0.0
]
obs_E = evaluate_observability_matrix(H_E)
println("H_E: numerically observable = ", obs_E.numerical_observable, ", dof = m - n = ", obs_E.dof)
@assert obs_E.numerical_observable === true && obs_E.dof == 1               #src
println("  critical rows of H_E: ", obs_E.numerical_critical_measurement_indices)
@assert obs_E.numerical_critical_measurement_indices == [3, 4]              #src

# Row 3 is critical, it is the only path to bus 4. Row 4 is critical too, it is
# the only absolute level. Rows 1, 2 and 5 form a triangle and back each other
# up. More of this in
# `examples/state_estimation/h_matrix_observability_demo.jl`.
#
# ## Observability deep dive: where measurements must sit (advanced)
#
# Global observability asks whether the set fixes the complete state, local
# observability whether it fixes some chosen states, for example those of one
# bus. Global means full column rank of $H$. If the rank is missing, the null
# space tells which states are not fixed:
#
# $$H \nu = 0,\ \nu \neq 0 \quad\Longrightarrow\quad \text{state } i \text{ is unobservable when } \nu_i \neq 0$$
#
# Sparlectra lists these states as `unobservable_state_columns`. The observable
# islands of Example 13 are a separate analysis.
#
# **Example 6: the local check can mislead.** Take a single flow measurement
# between buses 1 and 2:
#
# $$H = \begin{pmatrix} 1 & -1 \end{pmatrix}$$
#
# The submatrix for state 1 is $(1)$, full rank, so the local check says
# observable. But only $x_1 - x_2$ is fixed, the null space is $\nu = (1, 1)$:

H_flow = [1.0 -1.0]
loc = evaluate_local_observability_matrix(H_flow, [1])
println("local submatrix test on state 1: observable = ", loc.numerical_observable, "  (misleading)")
@assert loc.numerical_observable === true                                   #src
println("null-space vector of H (normalized, states 1 and 2): ", vec(round.(nullspace(H_flow); digits = 4)))
let ns = vec(nullspace(H_flow))
  @assert length(ns) == 2 && isapprox(abs(ns[1]), abs(ns[2]); atol = 1e-9)  #src
end
glob_flow = evaluate_observability_matrix(H_flow)
println("global check, unobservable state columns: ", glob_flow.unobservable_state_columns, "  (the rigorous answer)")
@assert glob_flow.unobservable_state_columns == [1, 2]                      #src

# Use the local check to find candidates and confirm them with the global one.
#
# In the study network columns 1 to 6 of $H$ are the angles of B2 to B7,
# columns 7 to 13 the magnitudes of B1 to B7. The global check looks at the
# sparsity pattern (`structural_matching`, one row per state) and at the
# numerical rank. `quality` is `:good` with redundancy and no critical row,
# `:critical` when one lost measurement would break it, otherwise
# `:not_observable`.
#
# ### A minimal placement, built by hand
#
# **Example 7.** A P/Q flow pair on every branch of a spanning tree plus one
# voltage magnitude. The flows fix the angles and magnitudes relative to each
# other, the voltage fixes the level, the slack the angle. That is exactly as
# many rows as states:
#
# $$m = 2\,(n_{bus} - 1) + 1 = 2\,n_{bus} - 1 = n$$

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2 first: they set up net.")
empty!(net.measurements)
## re-solve the reference so the branch flows are available as true values
ite_ref, status_ref = runpf!(net, 40, 1e-10, 0)
status_ref == 0 || error("reference power flow did not converge")
calcNetLosses!(net)

tree = [("B1", "B2"), ("B2", "B3"), ("B3", "B4"), ("B4", "B5"), ("B5", "B6"), ("B6", "B7")]
for (f, t) in tree
  addPflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_p_from_to_mw(net, f, t), sigma = 0.8, direction = :from)
  addQflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_q_from_to_mvar(net, f, t), sigma = 0.8, direction = :from)
end
addVmMeasurement!(net; busName = "B1", value = net.nodeVec[net.busDict["B1"]]._vm_pu, sigma = 0.002)

# The placement in the diagram:
#
# ```text
#     [x]B1 ──o── B2 ──o── B3
#       /          │        │ ╲
#     B7           │        │  o
#      │           │        │   ╲
#      o           └─ B5 ───┼─── B4
#      │              o     │
#      └─── B6 ───────┴─────┘
#             (chords B2─B5, B3─B6 and ring closure B7─B1: UNMEASURED)
#
#     x  voltage meter        o  P/Q flow pair on the branch
# ```

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7 first: they set up net.")
gmin = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("minimal tree set: quality = ", gmin.quality, " (measurement rows m = ", gmin.n_measurements, ", state variables n = ", gmin.n_states, ")")
@assert gmin.quality == :critical && gmin.n_measurements == 13 && gmin.n_states == 13  #src
println("  structurally observable: ", gmin.structural_observable, ", numerically observable: ", gmin.numerical_observable, " (numerical rank of H = ", gmin.numerical_rank, ")")
@assert gmin.structural_observable && gmin.numerical_observable && gmin.numerical_rank == 13  #src
println("  redundancy dof = m - n = ", gmin.dof, ", critical measurement rows: ", length(gmin.numerical_critical_measurement_indices), " of ", gmin.n_measurements)
@assert gmin.dof == 0 && length(gmin.numerical_critical_measurement_indices) == 13  #src

# Observable, but every row is critical. For the residuals this means:
#
# $$\mathrm{dof} = m - n, \qquad S = I - H\,G^{-1} H^{\top} W, \qquad \text{measurement } i \text{ critical} \iff S_{ii} = 0$$
#
# The residual of a critical measurement is always zero, so a gross error in it
# stays invisible. Bad-data detection needs redundancy. `dof` is the plain
# count $m - n$; for an unobservable set it can be negative.
#
# `measurement_jacobian` returns $H$ with described rows and named columns:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7 first: they set up net.")
mj = measurement_jacobian(net)
println("measurement Jacobian H: ", size(mj.H, 1), " measurement rows x ", size(mj.H, 2), " state columns; first columns: ", join(mj.cols[1:4], ", "), ", ...")
@assert size(mj.H) == (13, 13)                                              #src
r1 = mj.rows[1]
println("row 1 of H: ", r1.type, " at ", r1.location, " touches ", count(j -> abs(mj.H[1, j]) > 1e-9, eachindex(mj.cols)), " states (nonzero entries)")
@assert count(j -> abs(mj.H[1, j]) > 1e-9, eachindex(mj.cols)) == 3         #src
# ### Breaking a corner, and finding it with the local check
#
# **Example 8.** Drop the B6-B7 flow pair and B7 has no meter left. Its states
# are column 6 (angle) and column 13 (magnitude).

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7); tree (Example 7)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7 first: they set up net.")
@isdefined(tree) || error("Run Example 7 first: it sets up tree.")
empty!(net.measurements)
for (f, t) in tree[1:5]   ## tree WITHOUT B6-B7
  addPflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_p_from_to_mw(net, f, t), sigma = 0.8, direction = :from)
  addQflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_q_from_to_mvar(net, f, t), sigma = 0.8, direction = :from)
end
addVmMeasurement!(net; busName = "B1", value = net.nodeVec[net.busDict["B1"]]._vm_pu, sigma = 0.002)

gbroken = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("without the B6-B7 flow pair: quality = ", gbroken.quality, " (numerical rank of H = ", gbroken.numerical_rank, " of n = ", gbroken.n_states, " states)")
@assert gbroken.quality == :not_observable && gbroken.numerical_rank == 11 && gbroken.n_states == 13  #src
## the rigorous per-state answer, straight from the null space: exactly
## B7's states are dark (angle column 6, magnitude column 13)
println("dark states (unobservable_state_columns): ", gbroken.unobservable_state_columns)
@assert gbroken.unobservable_state_columns == [6, 13]                       #src

## local check on B2 (angle col 1, magnitude col 8): still fully covered
lb2 = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_local_observability(net, [1, 8])
end
println("local B2: numerically observable = ", lb2.numerical_observable)
@assert lb2.numerical_observable === true                                   #src
## local check on B7 (angle col 6, magnitude col 13): NO measurement even
## touches these states anymore, which the check reports as an error;
## this is the EASY case for the local test, the hard case (touched but
## still dark) is the Example 6 counterexample, which only the global
## null-space answer catches
try
  with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
    evaluate_local_observability(net, [6, 13])
  end
catch err
  println("local B7: ", sprint(showerror, err))
  @assert occursin("no active measurement", sprint(showerror, err))         #src
end

# ### Repairing with an injection
#
# **Example 9.** The meter does not have to be on the branch. An injection at
# B7 is the sum over its branches, so its row touches B7, B6 and B1. P and Q
# at B7 bring the rank back to 13:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8 first: they set up net.")
## B7 carries exactly its 20 MW / 6 MVAr load, so the true net injection
## is -20 MW / -6 MVAr (consumption counts negative)
addPinjMeasurement!(net; busName = "B7", value = -20.0, sigma = 1.0)
addQinjMeasurement!(net; busName = "B7", value = -6.0, sigma = 1.0)
grepaired = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("with P/Q injection at B7: quality = ", grepaired.quality, " (numerical rank of H = ", grepaired.numerical_rank, " of n = ", grepaired.n_states, " states)")
@assert grepaired.quality == :critical && grepaired.numerical_rank == 13    #src

# ### Passive buses: zero-injection pseudo-measurements
#
# A bus without load and generation has $P = 0,\ Q = 0$. That is a measurement
# for free. `addZeroInjectionMeasurements!` adds it with a very small sigma;
# `state_estimation.zero_injection = constraint` makes it a hard constraint
# instead. A tiny sigma means a huge weight, which hurts the conditioning of
# $G$: $\sigma = 10^{-6}$ against $\sigma = 1$ is a factor of $10^{12}$.
#
# **Example 10.** We drop the load at B7 in a copy, leave B7 without a meter as
# in Example 8 and add the zero-injection rows:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9); tree (Example 7)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9 first: they set up net.")
@isdefined(tree) || error("Run Example 7 first: it sets up tree.")
net_p = deepcopy(net)
removeProsumer!(net = net_p, busName = "B7", type = "LOAD")
empty!(net_p.measurements)
_, erg_p = runpf!(net_p, 40, 1e-10, 0)
erg_p == 0 || error("passive-bus reference power flow did not converge")
calcNetLosses!(net_p)
for (f, t) in tree[1:5]   ## broken tree again: B7 unmetered
  addPflowMeasurement!(net_p; fromBus = f, toBus = t, value = get_branch_p_from_to_mw(net_p, f, t), sigma = 0.8, direction = :from)
  addQflowMeasurement!(net_p; fromBus = f, toBus = t, value = get_branch_q_from_to_mvar(net_p, f, t), sigma = 0.8, direction = :from)
end
addVmMeasurement!(net_p; busName = "B1", value = net_p.nodeVec[net_p.busDict["B1"]]._vm_pu, sigma = 0.002)

g_no_zib = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net_p)
end
println("without ZIB rows: quality = ", g_no_zib.quality, ", dof = m - n = ", g_no_zib.dof, ", unobservable state columns = ", g_no_zib.unobservable_state_columns)
@assert g_no_zib.quality == :not_observable && g_no_zib.dof == -2 && g_no_zib.unobservable_state_columns == [6, 13]  #src

added = addZeroInjectionMeasurements!(net_p; sigma = 1e-6)   ## auto-detects the passive B7
println("zero-injection rows added at the passive bus: ", length(added))
@assert length(added) == 2                                                  #src
g_zib = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net_p)
end
println("with ZIB rows:    quality = ", g_zib.quality, ", dof = m - n = ", g_zib.dof)
@assert g_zib.quality == :critical && g_zib.dof == 0                        #src

# Observable again without a meter. dof goes from -2 to 0.
#
# **Example 11.** The same set with a hard and a soft sigma:

## uses: net_p (Example 10)
@isdefined(net_p) || error("Run Example 10 first: it sets up net_p.")
for zib_sigma in (1e-6, 1e-2)
  netv = deepcopy(net_p)
  empty!(netv.measurements)
  for m in net_p.measurements
    m.id !== nothing && startswith(something(m.id, ""), "ZI") && continue
    push!(netv.measurements, m)
  end
  addZeroInjectionMeasurements!(netv; sigma = zib_sigma)
  sev = with_state_estimation_config(max_iter = 15, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = false) do
    runse!(netv)
  end
  vm_b7 = abs(sev.voltages[netv.busDict["B7"]])
  println("ZIB rows with sigma = ", zib_sigma, " MW / MVar:")
  println("  converged:                                            ", sev.converged)
  @printf("  objective J of the estimate [-]:                      %.1e\n", sev.objectiveJ)
  @printf("  Vm at B7, estimated [pu]:                             %.5f\n", vm_b7)
  @printf("  weight ratio ZIB row / flow row (sigma 0.8 MW) [-]:   %.1e\n", (0.8 / zib_sigma)^2)
  @assert sev.converged && sev.objectiveJ < 1e-8 && isapprox(vm_b7, 1.00672; atol = 1e-3)  #src
end

# Both give the same state, since the synthetic data is clean. The weight ratio
# goes from about 6.4e3 to 6.4e11 and costs digits in the factorization. With
# noisy data a sigma that is too soft lets the passive bus drift.
#
# ### PMU phasors and the reference-angle offset
#
# **Example 12.** A PMU measures magnitude and absolute angle;
# `addPmuPhasorMeasurement!` adds both, the angle in degrees. The PMU time base
# rarely matches the slack angle, so all PMU angles share an unknown offset.
# With `state_estimation.pmu_ref_offset = auto` (the default) it is an extra
# state, and `n_states` goes from 13 to 14. Two PMUs with a shift of 2 degrees,
# added to the set of Example 9:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9 first: they set up net.")
pmu_shift_deg = 2.0
for bus in ("B4", "B6")
  idx = net.busDict[bus]
  addPmuPhasorMeasurement!(net; busName = bus, vm_pu = net.nodeVec[idx]._vm_pu, va_deg = net.nodeVec[idx]._va_deg + pmu_shift_deg, sigmaVm = 0.002, sigmaVa = 0.02)
end
gpmu = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net)
end
println("with 2 PMUs: quality = ", gpmu.quality, " (measurement rows m = ", gpmu.n_measurements, ", state variables n = ", gpmu.n_states, ", offset state included)")
@assert gpmu.quality == :critical && gpmu.n_measurements == 17 && gpmu.n_states == 14  #src

se_pmu = with_state_estimation_config(max_iter = 15, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = false) do
  runse!(net)
end
println("SE converged: ", se_pmu.converged)
println("PMU reference-angle offset [deg]:")
@printf("  true (time-base shift put on the PMU angles):   %.3f\n", pmu_shift_deg)
@printf("  estimated by SE:                                %.3f\n", se_pmu.vaRefOffsetDeg)
@assert se_pmu.converged && isapprox(se_pmu.vaRefOffsetDeg, pmu_shift_deg; atol = 0.05)  #src

# The shift comes out as the offset and the bus angles stay on the slack
# reference. With `pmu_ref_offset = off` the PMU angles would work against the
# flows and raise $J$. See
# [State Estimation](https://welthulk.github.io/Sparlectra.jl/state_estimation/).
#
# ## When the set is not observable: islands, closing, placement
#
# Examples 13 to 16 start from the broken set of Example 8.
#
# **Example 13: observable islands.** A network island is a separate part of the
# network. An observable island is a group of buses inside it whose states are
# fixed once one of them is the reference. The label "k.j" is observable island
# j of network island k. The analysis uses the decoupled linear models: P rows
# and PMU angles for the angles, Q rows and Vm for the magnitudes.

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12); tree (Example 7)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12 first: they set up net.")
@isdefined(tree) || error("Run Example 7 first: it sets up tree.")
empty!(net.measurements)
for (f, t) in tree[1:5]   ## the broken tree of Example 8
  addPflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_p_from_to_mw(net, f, t), sigma = 0.8, direction = :from)
  addQflowMeasurement!(net; fromBus = f, toBus = t, value = get_branch_q_from_to_mvar(net, f, t), sigma = 0.8, direction = :from)
end
addVmMeasurement!(net; busName = "B1", value = net.nodeVec[net.busDict["B1"]]._vm_pu, sigma = 0.002)
meas8 = Measurement[deepcopy(m) for m in net.measurements]   ## kept for the placement in Example 16
isl = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  identify_observable_islands(net)
end
print_observable_islands(isl)
@assert length(isl.island_buses[1]) == 6 && isl.passes == 1 && isl.region_buses == isl.dark_magnitude_buses == [net.busDict["B7"]]  #src
println("observable islands: ", isl.n_islands, " (", join(isl.island_labels, ", "), "), B7 alone: ", isl.island_buses[2] == [net.busDict["B7"]])
@assert isl.n_islands == 2 && isl.island_labels == ["1.1", "1.2"] && isl.island_buses[2] == [net.busDict["B7"]]  #src
println("rank deficit: ", isl.rank_deficit, " (angles ", isl.angle_rank_deficit, ", magnitudes ", isl.magnitude_rank_deficit, ")")
@assert (isl.rank_deficit, isl.angle_rank_deficit, isl.magnitude_rank_deficit) == (2, 1, 1)  #src
println("unobservable branches: ", join(isl.unobservable_branch_names, ", "))
@assert isl.unobservable_branch_names == ["B6 - B7", "B7 - B1"]             #src
## the chords carry no meter, yet their flows follow from the angles of
## island 1.1
metered = Set(m.branchIdx for m in net.measurements if m.branchIdx !== nothing)
unmetered = [k for k in eachindex(net.branchVec) if !(k in metered)]
observable_unmetered = [k for k in unmetered if !(k in isl.unobservable_branches)]
println("unmeasured, but observable: ", join(["B$(net.branchVec[k].fromBus) - B$(net.branchVec[k].toBus)" for k in observable_unmetered], ", "))
@assert [(net.branchVec[k].fromBus, net.branchVec[k].toBus) for k in observable_unmetered] == [(2, 5), (3, 6)]  #src

# B7 is an island of its own, so B6-B7 and B7-B1 are unobservable. The chords
# B2-B5 and B3-B6 have no meter either, but both ends are in island 1.1 and
# their flows follow. The deficit counts missing equations (2, angle and
# magnitude of B7), the island count counts parts.
#
# **Example 14: one estimate per island.** With
# `state_estimation.observability.on_unobservable = observable_islands` every
# observable island is estimated alone. One without the slack gets its own
# reference and relative angles. A bus without a known magnitude is left out,
# so B7 first gets a Vm meter:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12, Example 13); va_true, vm_true (Solve the reference power flow)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12, Example 13 first: they set up net.")
(@isdefined(va_true) && @isdefined(vm_true)) || error("Run the section \"Solve the reference power flow\" first: it sets up va_true, vm_true.")
addVmMeasurement!(net; busName = "B7", value = net.nodeVec[net.busDict["B7"]]._vm_pu, sigma = 0.002)
net_i = deepcopy(net)
se_i = with_state_estimation_config(max_iter = 15, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = true, observability = Sparlectra.ObservabilityConfig(on_unobservable = :observable_islands)) do
  runse!(net_i)
end
print_observable_islands(se_i)
@assert se_i.converged && length(se_i.islands) == 2 && all(r -> r.objectiveJ < 1e-12 && r.dof == 0, se_i.islands)  #src
oi = se_i.observableIslands
dvm = maximum(abs(abs(se_i.voltages[b]) - vm_true[b]) for b in 1:6)
dva = maximum(abs(rad2deg(angle(se_i.voltages[b])) - va_true[b]) for b in 1:6)
@printf("B1 to B6 against the truth: max |dVm| %.1e pu, max |dVa| %.1e deg\n", dvm, dva)
@assert dvm < 1e-6 && dva < 1e-6                                            #src
b7 = net.busDict["B7"]
println("B7: island ", oi.label_of_bus[b7], ", relative angle: ", oi.relative_angle[b7])
@assert oi.label_of_bus[b7] == "1.2" && oi.relative_angle[b7] && !any(oi.relative_angle[1:6])  #src
p67 = get_branch_p_from_to_mw(net_i, "B6", "B7")
p71 = get_branch_p_from_to_mw(net_i, "B7", "B1")
println("flows on the unobservable branches B6-B7 and B7-B1 [MW]: ", p67, ", ", p71)
@assert isnan(p67) && isnan(p71)                                            #src

# Island 1.1 matches the reference. For B7 only the magnitude means something.
# The flows between the islands are NaN, not zero, because nothing measures
# them.
#
# **Example 15: closing with scheduled values.** `on_unobservable = scheduled`
# fills the gap in this order: zero injections at passive buses, scheduled P and
# Q, then U from the stored state, a set point, the median of the level or the
# nominal voltage. The sigma is 30 % of the value (`restore_sigma_rel`), at
# least that of a meter. A value is taken only if it lowers the deficit. The
# rows are marked `origin = :pseudo_restore` and are never removed as bad data:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14); va_true (Solve the reference power flow)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14 first: they set up net.")
@isdefined(va_true) || error("Run the section \"Solve the reference power flow\" first: it sets up va_true.")
schedule_run(n) = with_state_estimation_config(max_iter = 15, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = true, observability = Sparlectra.ObservabilityConfig(on_unobservable = :scheduled)) do
  runse!(n)
end
net_s = deepcopy(net)
se_s = schedule_run(net_s)
for r in se_s.restoredRows
  @printf("restored row: %s at %s, value %.1f MW, sigma %.1f MW, source %s\n", r.quantity, r.bus_name, r.value, r.sigma, r.source)
end
@assert length(se_s.restoredRows) == 1                                      #src
rrow = only(se_s.restoredRows)
@assert rrow.bus_name == "B6" && rrow.quantity === :P && rrow.value == -30.0 && rrow.sigma == 9.0  #src
println("estimated as one island: ", se_s.observableIslands === nothing, ", converged: ", se_s.converged)
@assert se_s.observableIslands === nothing && se_s.converged                #src
dva_s = maximum(abs(rad2deg(angle(se_s.voltages[b])) - va_true[b]) for b in eachindex(va_true))
@printf("all buses against the truth: max |dVa| %.1e deg\n", dva_s)
@assert dva_s < 1e-6                                                        #src

# This row alone decides the flow into B7, so it is critical. Shift the schedule
# of the load at that bus by 10 MW and estimate again:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14); net_s, rrow, schedule_run (Example 15)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14 first: they set up net.")
(@isdefined(net_s) && @isdefined(rrow) && @isdefined(schedule_run)) || error("Run Example 15 first: it sets up net_s, rrow, schedule_run.")
net_w = deepcopy(net)
load = only(ps for ps in net_w.prosumpsVec if getPosumerBusIndex(ps) == rrow.bus)
updatePQ!(load, load.pVal + 10.0, nothing)
se_w = schedule_run(net_w)
@printf("replacement value at %s: %.1f MW (schedule shifted by 10 MW)\n", rrow.bus_name, only(se_w.restoredRows).value)
@assert only(se_w.restoredRows).value == -40.0                              #src
dp = get_branch_p_from_to_mw(net_w, "B6", "B7") - get_branch_p_from_to_mw(net_s, "B6", "B7")
@printf("estimated flow B6-B7 moves by %.2f MW\n", dp)
@assert isapprox(dp, -10.0; atol = 0.1)                                     #src

# One angle was missing, so one value was enough: P at B6, the first bus whose
# injection sees the cut flow. The 10 MW error goes fully into the flow B6-B7
# and no residual shows it. The Web UI marks such a run yellow.
#
# **Example 16: suggesting meter places.** `suggest_measurement_placement` adds
# one meter per step until the set is observable. The kinds are `injection` (P,
# Q or U at a bus), `flow` (P and Q at a branch end) and `pmu` (an angle). For
# `injection` and `pmu` the number of steps is the minimum, for `flow` the
# choice is greedy and can take more. Back to the set of Example 8:

## uses: meas8 (Example 13); net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14)
@isdefined(meas8) || error("Run Example 13 first: it sets up meas8.")
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14 first: they set up net.")
plc = Dict{Symbol,Any}()
for kind in (:injection, :flow, :pmu)
  plc[kind] = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
    suggest_measurement_placement(net, meas8; kind = kind)
  end
  r = plc[kind]
  println(kind, ": ", length(r.steps), " step(s), observable: ", r.reached, " (stop: ", r.stop_reason, ")")
  for s in r.steps
    println("  step ", s.step, ": ", s.quantity, " at ", s.location, ", deficit angles ", s.angle_rank_deficit_before, " -> ", s.angle_rank_deficit_after, ", magnitudes ", s.magnitude_rank_deficit_before, " -> ", s.magnitude_rank_deficit_after)
  end
end
steps_of(kind) = [(s.quantity, s.location, s.angle_rank_deficit_after, s.magnitude_rank_deficit_after) for s in plc[kind].steps]
@assert plc[:injection].reached && steps_of(:injection) == [(:P, "B1", 0, 1), (:Q, "B1", 0, 0)]  #src
@assert plc[:flow].reached && steps_of(:flow) == [(:PQ, "B6 - B7 (from end)", 0, 0)]  #src
@assert !plc[:pmu].reached && plc[:pmu].stop_reason === :no_candidate && steps_of(:pmu) == [(:Va, "B1", 1, 1), (:Va, "B7", 0, 1)]  #src
@assert all(s.angle_rank_deficit_before == 1 && s.magnitude_rank_deficit_before == 1 for s in plc[:pmu].steps)  #src
@assert (plc[:injection].steps[2].angle_rank_deficit_before, plc[:injection].steps[2].magnitude_rank_deficit_before) == (0, 1)  #src
## the suggestion of the first kind built in: rows at the suggested places
## (placeholder values, enough for the observability check)
g16 = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net, vcat(meas8, plc[:injection].rows))
end
println("Example 8 set with the injection suggestion: quality = ", g16.quality, ", rank deficit ", g16.rank_deficit)
@assert g16.quality != :not_observable && g16.rank_deficit == 0             #src

# Two injections, or one flow pair on B6-B7. The PMUs need two steps for one
# angle, because the first one also adds the offset of Example 12. The
# magnitude of B7 stays open: a PMU counts as an angle only here.
# `examples/state_estimation/state_estimation_observable_islands.jl` does the
# same on sp_case118 and sp_case1354.
#
# ## Several areas, one estimate
#
# **Example 17: multi-area estimation.** With several operators each area can
# estimate with its own rows. A bus row belongs to the area of its bus, a flow
# row to the area of its measured end. A coordinator joins the areas at the
# border buses, the ends of the tie branches, pass by pass.
# `runse_multi_area!` also runs the integrated estimate for comparison. Area 1
# is B1, B2 and B7, area 2 is B3 to B6:

## uses: net (Example 1, Solve the reference power flow, Derive a noisy measurement set, Run the estimator, Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14)
@isdefined(net) || error("Run Example 1, the section \"Solve the reference power flow\", the section \"Derive a noisy measurement set\", the section \"Run the estimator\", Example 2, Example 7, Example 8, Example 9, Example 12, Example 13, Example 14 first: they set up net.")
net17 = deepcopy(net)
runpf!(net17, 40, 1e-10, 0)
meas17 = generateMeasurementsFromPF(net17; noise = true, rng = MersenneTwister(17))
part17 = area_partition(net17; areas = Dict("B1" => 1, "B2" => 1, "B7" => 1, "B3" => 2, "B4" => 2, "B5" => 2, "B6" => 2))
println("tie branches: ", join(["$(getCompName(net17.nodeVec[net17.branchVec[k].fromBus].comp)) - $(getCompName(net17.nodeVec[net17.branchVec[k].toBus].comp))" for k in part17.tie_branches], ", "))
r17 = runse_multi_area!(net17, meas17; partition = part17)
@printf("converged %s after %d passes, J = %.3f, dof = %d\n", r17.converged, r17.passes, r17.objectiveJ, r17.dof)
@printf("largest difference to the integrated estimate: %.1e pu, %.1e deg\n", r17.comparison.max_dvm_pu, r17.comparison.max_dva_deg)
@assert r17.converged && length(part17.tie_branches) == 3                  #src
@assert r17.comparison.max_dvm_pu < 1e-5 && r17.comparison.max_dva_deg < 1e-3  #src

# Three lines cross the cut (B2-B3, B6-B7, B2-B5). The result equals the
# integrated estimate within the solver tolerance.
# `runse_multi_area_diagnostics` does the same with bad data.
#
# **Example 17, step by step on a shipped case.** `sp_case10_areas` has ten
# buses in three areas. Area 1 holds the slack, area 2 two busbar sections on a
# closed coupler, area 3 a transformer whose tap ratio is estimated. In the case
# file the tap is at step 0, the measurements were taken at step +2.
#
# Step 1: case, measurements and areas.

case17 = joinpath(pkgdir(Sparlectra), "data", "scf", "sp_case10_areas.scf.json")
table17 = joinpath(pkgdir(Sparlectra), "data", "scf", "sp_case10_areas.measurements.csv")
net10 = importSCF(case17)
readMeasurementTable!(net10; file = table17)
meas10 = Measurement[m for m in net10.measurements]
part10 = area_partition(net10)
busname(n, b) = getCompName(n.nodeVec[b].comp)
for a in part10.areas
  own = [busname(net10, b) for b in eachindex(net10.nodeVec) if part10.area_of_bus[b] == a]
  border = [busname(net10, b) for b in part10.border_buses if part10.area_of_bus[b] == a]
  println("area ", a, ": ", join(own, ", "), "; border buses ", join(border, ", "))
end
println("tie lines: ", join([getCompName(net10.branchVec[k].comp) for k in part10.tie_branches], ", "))
trafo10 = only(k for (k, br) in enumerate(net10.branchVec) if getCompName(br.comp) == "Oberried_110_20")
println("Oberried_110_20 released as ", net10.branchVec[trafo10].tap_est_mode, ", ", length(meas10), " measurement rows")
@assert part10.areas == [1, 2, 3] && length(part10.tie_branches) == 3  #src
@assert net10.branchVec[trafo10].tap_est_mode === :ratio              #src

# Every area has two border buses. `Marbach_110b` is inside area 2 although the
# coupler joins it to a border bus; a coupled group is never cut.
#
# Step 2: the reference, `runse!` on all rows.

## uses: meas10, net10 (Example 17)
(@isdefined(meas10) && @isdefined(net10)) || error("Run Example 17 first: it sets up meas10, net10.")
ri10 = runse!(deepcopy(net10), meas10)
tap(rows) = only(t for t in rows if t.name == "Oberried_110_20")
@printf("runse!: converged %s, J = %.3f, dof = %d, changer estimate %.2f, fixed at step %.0f\n", ri10.converged, ri10.objectiveJ, ri10.dof, tap(ri10.tapEstimates).s_est, tap(ri10.tapEstimates).step_fixed)
@assert ri10.converged && tap(ri10.tapEstimates).step_fixed == 2  #src

# Step 3: the multi-area estimate.

## uses: meas10, net10, tap (Example 17)
(@isdefined(meas10) && @isdefined(net10) && @isdefined(tap)) || error("Run Example 17 first: it sets up meas10, net10, tap.")
r10 = runse_multi_area!(deepcopy(net10), meas10)
for (k, d) in enumerate(r10.border_change)
  @printf("pass %d: largest border change %.1e\n", k, d)
end
for a in r10.areas
  @printf("area %d: %d own rows, J %.2f\n", a.area, a.rows, a.j)
end
@printf("converged %s after %d passes, J = %.3f, dof = %d, changer fixed at step %.0f\n", r10.converged, r10.passes, r10.objectiveJ, r10.dof, tap(r10.tapEstimates).step_fixed)
@assert r10.converged && tap(r10.tapEstimates).step_fixed == 2  #src

# In each pass the areas estimate their interior with the border buses held and
# return the reduced gain matrix and gradient of the border. The coordinator
# adds them up and takes one Gauss-Newton step on the six border buses. The tap
# is continuous at first. Once the border is quiet, area 3 rounds it to step +2,
# which is the jump in the list.
#
# Step 4: the comparison with `runse!`.

## uses: part10, r10, ri10 (Example 17)
(@isdefined(part10) && @isdefined(r10) && @isdefined(ri10)) || error("Run Example 17 first: it sets up part10, r10, ri10.")
cmp10 = r10.comparison
for row in cmp10.rows
  row.bus in part10.border_buses || continue
  @printf("%-14s %s  multi-area %10.6f  runse! %10.6f  difference %.1e\n", row.name, row.quantity, row.multi_area, row.integrated, row.difference)
end
@printf("largest difference: %.1e pu, %.1e deg; J difference %.1e\n", cmp10.max_dvm_pu, cmp10.max_dva_deg, r10.objectiveJ - ri10.objectiveJ)
println("tap release as in runse!: ", cmp10.tap_release_differences == 0)
@assert cmp10.max_dvm_pu < 1e-6 && cmp10.max_dva_deg < 1e-4                  #src
@assert isapprox(r10.objectiveJ, ri10.objectiveJ; rtol = 1e-6) && r10.dof == ri10.dof  #src

# Both agree up to the solver tolerance.
#
# ## Where to go next
#
# - [Bad data and parameter estimation](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_se_diagnostics.ipynb)
# - [`state_estimation_observable_islands.jl`](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/examples/state_estimation/state_estimation_observable_islands.jl)
# - [`state_estimation_multi_area.jl`](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/examples/state_estimation/state_estimation_multi_area.jl)
# - [Workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
# - [Slack types and short-circuit currents](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb)
# - [State Estimation](https://welthulk.github.io/Sparlectra.jl/state_estimation/) and
#   [its configuration keys](https://welthulk.github.io/Sparlectra.jl/state_estimation_configuration/)
