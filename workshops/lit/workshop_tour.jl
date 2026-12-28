# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_tour.jl                                        #src
# purpose: Literate.jl source of the all-in-one workshop tour notebook and    #src
#          its Documenter page: one install, one warm-up, then compact        #src
#          chapters for power flow, slack types and short circuit, tap        #src
#          control, Q(U) control, remote voltage control, and state           #src
#          estimation. Regenerate the committed outputs with                  #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # The Sparlectra workshop tour
#
# The first half of the workshop with
# [Sparlectra.jl](https://github.com/Welthulk/Sparlectra.jl): from the first bus
# to tap control. The
# [advanced tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_advanced.ipynb)
# goes on from there.
#
# **Newcomer**
#
# 1. Your first network
#
# **Beginner**
#
# 2. Working with the model: switching, editing, Q-limits
#
# **Advanced**
#
# 3. Slack types and short-circuit currents
# 4. Transformer tap control (OLTC)
# 5. Voltage-dependent reactive power, Q(U)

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
# Run this cell first, then any chapter. `warmup()` compiles everything once and
# takes a while.

using Sparlectra
using SparlectraAdapters   # the MATPOWER, CGMES and PowSyBl formats (a package of its own since Sparlectra 2.0.0)
using Random

## solve helper used by all chapters (25 iterations, tolerance 1e-8)
function solve!(net; kwargs...)
  etime = @elapsed begin
    ite, erg = runpf!(net, 25, 1e-8, 0; kwargs...)
  end
  erg == 0 || error("Power flow did not converge (status = $erg)")
  calcNetLosses!(net)
  return etime, ite
end

## the network builders of the chapters, defined here so that any chapter
## runs on its own after this cell:
##   build_ring7(name)      7-bus ring (Examples 2.3, 2.4)
##   build_grid(mode)       8-bus grid with a grid connection (chapter 3)
##   build_oltc()           feeder behind a tap-changing transformer (chapter 4)
##   build_qu(p, q)         feeder with a Q(U) machine (chapter 5)
function build_ring7(name::String)
  net = Net(name = name, baseMVA = 100.0)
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
  return net
end


function build_grid(mode::Symbol)
  net = Net(name = "tour_eg8_$(mode)", baseMVA = 100.0)
  for b in ("B1", "B2", "B3", "B4", "B5", "B6", "B7", "B8")
    addBus!(net = net, busName = b, vn_kV = 110.0)
  end
  addPIModelACLine!(net = net, fromBus = "B1", toBus = "B2", r_pu = 0.010, x_pu = 0.060, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B2", toBus = "B3", r_pu = 0.015, x_pu = 0.080, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B3", toBus = "B4", r_pu = 0.020, x_pu = 0.090, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B4", toBus = "B5", r_pu = 0.012, x_pu = 0.070, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B5", toBus = "B6", r_pu = 0.015, x_pu = 0.075, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B6", toBus = "B7", r_pu = 0.018, x_pu = 0.085, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B7", toBus = "B8", r_pu = 0.010, x_pu = 0.055, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B8", toBus = "B1", r_pu = 0.011, x_pu = 0.065, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B2", toBus = "B7", r_pu = 0.020, x_pu = 0.100, b_pu = 0.02, status = 1)
  addPIModelACLine!(net = net, fromBus = "B3", toBus = "B6", r_pu = 0.022, x_pu = 0.110, b_pu = 0.02, status = 1)
  addProsumer!(net = net, busName = "B3", type = "GENERATOR", p = 60.0, vm_pu = 1.01, qMin = -60.0, qMax = 60.0)
  addProsumer!(net = net, busName = "B6", type = "GENERATOR", p = 40.0, vm_pu = 1.00, qMin = -40.0, qMax = 40.0)
  addProsumer!(net = net, busName = "B2", type = "ENERGYCONSUMER", p = 45.0, q = 12.0)
  addProsumer!(net = net, busName = "B4", type = "ENERGYCONSUMER", p = 50.0, q = 15.0)
  addProsumer!(net = net, busName = "B7", type = "ENERGYCONSUMER", p = 40.0, q = 10.0)
  addProsumer!(net = net, busName = "B8", type = "ENERGYCONSUMER", p = 25.0, q = 8.0)
  addExternalGrid!(net = net, busName = "B1", vm_pu = 1.02, sk_max_MVA = 2000.0, sk_min_MVA = 1500.0, rx_max = 0.1, internal_impedance = (mode === :source))
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end


function build_oltc()
  net = Net(name = "tour_oltc", baseMVA = 100.0)
  addBus!(net = net, busName = "Slack", vn_kV = 110.0)
  addBus!(net = net, busName = "MV", vn_kV = 110.0)
  addBus!(net = net, busName = "Load", vn_kV = 110.0)
  addProsumer!(net = net, busName = "Slack", type = "EXTERNALNETWORKINJECTION", referencePri = "Slack", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "Load", type = "ENERGYCONSUMER", p = 60.0, q = 20.0)
  addPIModelTrafo!(net = net, fromBus = "Slack", toBus = "MV", r_pu = 0.004, x_pu = 0.06, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "MV", toBus = "Load", r_pu = 0.02, x_pu = 0.10, b_pu = 0.01, status = 1)
  ## enable the ratio tap on the transformer branch and give it a name the
  ## controller can address
  t = getNetBranch(net = net, fromBus = "Slack", toBus = "MV")
  t.comp.cName = "T1"
  t.has_ratio_tap = true
  t.tap_min = 0.90
  t.tap_max = 1.10
  t.tap_step = 0.0125
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end


function build_qu(p_load::Float64, q_load::Float64)
  net = Net(name = "tour_qu", baseMVA = 100.0)
  addBus!(net = net, busName = "B1", vn_kV = 110.0)
  addBus!(net = net, busName = "B2", vn_kV = 110.0)
  addBus!(net = net, busName = "B3", vn_kV = 110.0)
  addProsumer!(net = net, busName = "B1", type = "EXTERNALNETWORKINJECTION", referencePri = "B1", vm_pu = 1.02, va_deg = 0.0)
  addPIModelACLine!(net = net, fromBus = "B1", toBus = "B2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "B2", toBus = "B3", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  qu = QUController(
    make_characteristic(
      [(104.5, 30.0), (107.0, 20.0), (110.0, 0.0), (112.0, -10.0), (115.5, -20.0)];
      voltage_unit = :kV,
      value_unit = :MVAr,
      vn_kV = 110.0,
      sbase_MVA = 100.0,
      interpolation = :polynomial,
    );
    qmin_MVAr = -50.0,
    qmax_MVAr = 50.0,
    sbase_MVA = 100.0,
  )
  addProsumer!(net = net, busName = "B2", type = "SYNCHRONOUSMACHINE", p = 10.0, q = 0.0, qu_controller = qu)
  addProsumer!(net = net, busName = "B3", type = "ENERGYCONSUMER", p = p_load, q = q_load)
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_tour.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_tour"))
warmup()

# ## Part I: Newcomer
#
# ## Chapter 1: your first network, built step by step
#
# **Example 1.1: a 7-bus ring.** Seven 110 kV buses in a ring with two
# cross-connections, the grid connection at `B1`:
#
# ```text
#  (slack)
#    B1 ---- B2 ---- B3 ---- B4
#    |         \    /         |
#    |          \  /          |
#    |           \/           |     diagonals: B2-B5 and B3-B6
#    |           /\           |
#    B7 ---- B6 ---- B5 ------+
# ```
#
# A model starts with a `Net`; `baseMVA` is the base power for per unit.
# `addBus!` adds a node with its nominal voltage `vn_kV` and the start voltage.
# The bus type (slack, PV, PQ) is not set here, it follows from the devices at
# the bus.

net1 = Net(name = "tour_first_pf", baseMVA = 100.0)
addBus!(net = net1, busName = "B1", vn_kV = 110.0, vm_pu = 1.02, va_deg = 0.0)
for i in 2:7
  addBus!(net = net1, busName = "B$(i)", vn_kV = 110.0, vm_pu = 1.0, va_deg = 0.0)
end

# `addPIModelACLine!` adds a line as a pi-equivalent in per unit, `b_pu` is the
# total charging:

## uses: net1 (Example 1.1)
@isdefined(net1) || error("Run Example 1.1 first: it sets up net1.")
addPIModelACLine!(net = net1, fromBus = "B1", toBus = "B2", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B2", toBus = "B3", r_pu = 0.011, x_pu = 0.085, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B3", toBus = "B4", r_pu = 0.012, x_pu = 0.090, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B4", toBus = "B5", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B5", toBus = "B6", r_pu = 0.011, x_pu = 0.085, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B6", toBus = "B7", r_pu = 0.012, x_pu = 0.090, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B7", toBus = "B1", r_pu = 0.010, x_pu = 0.080, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B2", toBus = "B5", r_pu = 0.009, x_pu = 0.070, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net1, fromBus = "B3", toBus = "B6", r_pu = 0.009, x_pu = 0.070, b_pu = 0.0, status = 1)

# Loads and generators are `addProsumer!` calls, `p` in MW, `q` in MVar. The
# injection at `B1` names its own bus as reference, which makes `B1` the slack:

## uses: net1 (Example 1.1)
@isdefined(net1) || error("Run Example 1.1 first: it sets up net1.")
addProsumer!(net = net1, busName = "B1", type = "EXTERNALNETWORKINJECTION", referencePri = "B1", vm_pu = 1.02, va_deg = 0.0)
addProsumer!(net = net1, busName = "B3", type = "GENERATOR", p = 60.0, q = 10.0)
addProsumer!(net = net1, busName = "B2", type = "LOAD", p = 35.0, q = 10.0)
addProsumer!(net = net1, busName = "B4", type = "LOAD", p = 45.0, q = 15.0)
addProsumer!(net = net1, busName = "B5", type = "LOAD", p = 25.0, q = 8.0)
addProsumer!(net = net1, busName = "B6", type = "LOAD", p = 30.0, q = 10.0)
addProsumer!(net = net1, busName = "B7", type = "LOAD", p = 20.0, q = 6.0)

# `validate!` checks the model before anything is calculated. `runpf!` is the
# Newton-Raphson solver (status `0` means converged), `calcNetLosses!` computes
# flows and losses, `printACPFlowResults` prints the tables:

## uses: solve! (warm-up cell); net1 (Example 1.1)
@isdefined(net1) || error("Run Example 1.1 first: it sets up net1.")
ok1, msg1 = validate!(net = net1)
ok1 || error("Network validation failed: $msg1")
etime, ite = solve!(net1)   ## solve! wraps exactly runpf! + calcNetLosses! (see warm-up)
printACPFlowResults(net1, etime, ite, 1e-8)

# The slack covers 155 MW of load minus 60 MW of generation plus the losses. All
# voltages are near 1.0 pu.
#
# To load a case from a file, use `ensure_casefile("case14.m")`, which downloads
# it if needed, and `run_sparlectra(casefile = "case14.m", path = ...)`; the net
# is in `result.net`.
#
# Later examples get this ring from the helper `build_ring7`.

# ## Part II: Beginner
#
# ## Chapter 2: working with the model
#
# ### How much can you trust these numbers?
#
# Each Newton iteration solves $J \, \Delta x = -F$. The condition number
# $\kappa(J)$ tells how much this solve amplifies small errors. The relative
# accuracy is about $\kappa \cdot 2 \cdot 10^{-16}$, so each power of ten costs
# one digit. `condestJacobian(net)` estimates $\kappa_1$ at the present state.
# **Example 2.1: the ring of Example 1.1.**

## uses: net1 (Example 1.1)
@isdefined(net1) || error("Run Example 1.1 first: it sets up net1.")
println("ring (Example 1.1), Jacobian condition number kappa_1 [-], estimated: ", round(condestJacobian(net1), sigdigits = 3))

# About 45, very good. Below $10^6$ is fine, $10^{10}$ is borderline, beyond
# $10^{14}$ the matrix is numerically singular.
#
# **Example 2.2: a line that gets weaker.** The line to `B3` gets a larger
# reactance in each round:
#
# ```text
#  (slack)
#    B1 -------- B2 - - - - B3     stub line B2-B3: x_pu grows
#              20 MW               from 0.08 to 8e10 per round
# ```

## uses: solve! (warm-up cell)
println("stub line B2-B3 per round: x set in the model, the rest computed")
println("  x B2-B3 [pu]   NR iterations   Vm B3 [pu]   kappa_1 [-] (estimated)")
for x_weak in (0.08, 800.0, 8.0e6, 8.0e10)
  net = Net(name = "tour_cond", baseMVA = 100.0)
  addBus!(net = net, busName = "B1", vn_kV = 110.0)
  addBus!(net = net, busName = "B2", vn_kV = 110.0)
  addBus!(net = net, busName = "B3", vn_kV = 110.0)
  addProsumer!(net = net, busName = "B1", type = "EXTERNALNETWORKINJECTION", referencePri = "B1", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "B2", type = "ENERGYCONSUMER", p = 20.0, q = 5.0)
  addPIModelACLine!(net = net, fromBus = "B1", toBus = "B2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "B2", toBus = "B3", r_pu = x_weak / 8, x_pu = x_weak, b_pu = 0.0, status = 1)
  _, ite_weak = solve!(net)
  vm3 = round(something(net.nodeVec[3]._vm_pu, NaN); digits = 4)
  println("  ", lpad(x_weak, 12), "   ", lpad(ite_weak, 13), "   ", lpad(vm3, 10), "   ", lpad(round(condestJacobian(net), sigdigits = 3), 11))
end

# Always 4 iterations and always 0.9938 pu at `B3`. Only the last column shows
# the problem: at $\kappa \approx 10^{12}$ only about 4 digits are good. The
# result log prints the estimate as `Jacobian cond.`.

# ### Editing, switching, exporting
#
# **Example 2.3: an edit round on the ring.** Change a line, add a load, switch
# off a line, remove another one, then validate and solve. The helpers keep the
# indices and injections consistent:

## uses: build_ring7, solve! (warm-up cell)
net_edit = build_ring7("tour_edit")
## stiffen the B1-B2 line (per-branch parameter update)
brVec = getNetBranchNumberVec(net = net_edit, fromBus = "B1", toBus = "B2")
updateBranchParameters!(net = net_edit, branchNr = brVec[1], branch = BranchModel(r_pu = 0.005, x_pu = 0.040, b_pu = 0.0, g_pu = 0.0, ratio = 0.0, angle = 0.0, sn_MVA = 100.0))
## add 5 MW / 1 MVAr of load at B4. Loads and generators are PROSUMER
## objects and the AC solver reads its injections from them, so growing a
## load means adding (or editing) a prosumer. The node-sum helpers
## (addBusLoadPower!) only feed the report layer, not the AC solve (#323).
addProsumer!(net = net_edit, busName = "B4", type = "LOAD", p = 5.0, q = 1.0)
## switch the B3-B6 cross-tie out of service (aggregate switch; a single
## terminal would be setBranchTerminalStatus!, see Example 2.6)
tie = getNetBranchNumberVec(net = net_edit, fromBus = "B3", toBus = "B6")
setNetBranchStatus!(net = net_edit, branchNr = tie[1], status = 0)
## remove the B2-B5 cross-tie outright, then re-validate and solve
removeACLine!(net = net_edit, fromBus = "B2", toBus = "B5")
markIsolatedBuses!(net = net_edit, log = false)
ok_e, msg_e = validate!(net = net_edit)
ok_e || error("edit round left the net invalid: $msg_e")
_, ite_e = solve!(net_edit)
println("edited ring: power flow converged in ", ite_e, " NR iterations")
println("  branches in the model: ", length(net_edit.branchVec), " (9 built, B2-B5 removed, B3-B6 kept but out of service)")
## the edited model exports as a MATPOWER case file
case_out = joinpath(mktempdir(), "tour_edit.m")
writeMatpowerCasefile(net_edit, case_out)
println("MATPOWER export: ", case_out, ", file size ", filesize(case_out), " bytes")

# Removing elements can leave isolated buses. `markIsolatedBuses!` marks them for
# the solver, `clearIsolatedBuses!` deletes the ones that can go. `removeBus!`
# only checks whether a bus can be removed.
#
# **Example 2.4: the node-level power trap.** `addBusLoadPower!` and
# `addBusGenPower!` only change sums in the report. The solver takes the
# injections from the prosumers, so this changes nothing:

## uses: solve! (warm-up cell); net_edit (Example 2.3)
@isdefined(net_edit) || error("Run Example 2.3 first: it sets up net_edit.")
vm_before = get_bus_vm_pu(net_edit, "B4")
addBusLoadPower!(net = net_edit, busName = "B4", p = 25.0, q = 5.0)  ## report layer only!
solve!(net_edit)
vm_node_helper = get_bus_vm_pu(net_edit, "B4")
addProsumer!(net = net_edit, busName = "B4", type = "LOAD", p = 25.0, q = 5.0)  ## THIS is a load
solve!(net_edit)
println("Bus B4, voltage Vm [pu], computed:")
println("  before the edit:                                 ", round(vm_before; digits = 4))
println("  after addBusLoadPower!(25 MW / 5 MVAr):          ", round(vm_node_helper; digits = 4), "   unchanged, report layer only")
println("  after addProsumer!(LOAD, 25 MW / 5 MVAr):        ", round(get_bus_vm_pu(net_edit, "B4"); digits = 4), "   sags, the solver saw the load")
# ### Reactive-power limits (PV to PQ switching)
#
# A machine holds its voltage only within `[qMin, qMax]`. At a limit the solver
# switches the bus from PV to PQ and logs it. **Example 2.5: a machine at its
# Q-limit.**
#
# ```text
#  (slack)
#    Q1 -------- Q2 -------- Q3
#           gen 20 MW      load 45 MW / 20 MVAr
#           1.05 pu, Q in
#           [-5, 5] MVAr
# ```

## uses: solve! (warm-up cell)
net_q = Net(name = "tour_qlimits", baseMVA = 100.0)
for b in ("Q1", "Q2", "Q3")
  addBus!(net = net_q, busName = b, vn_kV = 110.0)
end
addProsumer!(net = net_q, busName = "Q1", type = "EXTERNALNETWORKINJECTION", referencePri = "Q1", vm_pu = 1.0, va_deg = 0.0)
addProsumer!(net = net_q, busName = "Q2", type = "GENERATOR", p = 20.0, vm_pu = 1.05, qMin = -5.0, qMax = 5.0)
addProsumer!(net = net_q, busName = "Q3", type = "ENERGYCONSUMER", p = 45.0, q = 20.0)
addPIModelACLine!(net = net_q, fromBus = "Q1", toBus = "Q2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net_q, fromBus = "Q2", toBus = "Q3", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
validate!(net = net_q)
solve!(net_q)
println("Generator bus Q2, voltage Vm [pu]:")
println("  setpoint of the generator:            1.05")
println("  computed, Q held at qMax 5 MVAr:      ", round(get_bus_vm_pu(net_q, "Q2"); digits = 4))
printQLimitLog(net_q)
distributeBusResults!(net_q)

# 1.05 pu would need more than 5 MVar, so Q stays at `qMax` and the voltage drops
# below the setpoint. `distributeBusResults!` writes the bus results back to the
# prosumers; several machines at one bus share Q within their limits. More on the
# [Q-limit strategy page](https://welthulk.github.io/Sparlectra.jl/q_limit_switching_strategy/).
#
# ### Opening one end of a line
#
# A line open at one end carries no through flow but still draws its full
# charging `g + jb` from the closed end. The voltage at the open end rises
# (Ferranti effect); it is reported with the branch. **Example 2.6: closed, open
# at one end, fully disconnected.** The line to `C` keeps the net solvable in all
# three states:
#
# ```text
#          (slack)
#   C ------- A =============== B     A=B: one long 380-kV line, b_pu = 0.9;
#   50 MW           120 MW           the breaker at the B end opens
# ```

## uses: solve! (warm-up cell)
## Example 2.6, state 1 (closed): the long line feeds the 120-MW load
net_open = Net(name = "tour_open_end", baseMVA = 100.0)
for b in ("A", "B", "C")
  addBus!(net = net_open, busName = b, vn_kV = 380.0)
end
addProsumer!(net = net_open, busName = "A", type = "EXTERNALNETWORKINJECTION", referencePri = "A", vm_pu = 1.0, va_deg = 0.0)
addProsumer!(net = net_open, busName = "B", type = "ENERGYCONSUMER", p = 120.0, q = 30.0)
addProsumer!(net = net_open, busName = "C", type = "ENERGYCONSUMER", p = 50.0, q = 10.0)
addPIModelACLine!(net = net_open, fromBus = "A", toBus = "B", r_pu = 0.02, x_pu = 0.16, b_pu = 0.9, g_pu = 0.004, status = 1)
addPIModelACLine!(net = net_open, fromBus = "A", toBus = "C", r_pu = 0.01, x_pu = 0.08, b_pu = 0.02, status = 1)
validate!(net = net_open)
solve!(net_open)
println("State 1, line A=B closed, computed:")
println("  line A=B, active power P at terminal A [MW]:          ", round(get_branch_p_from_to_mw(net_open, "A", "B"); digits = 1))

## Example 2.6, state 2 (open@to): open the breaker at the B end and
## re-solve; the classical result tables below show the consequences
setBranchTerminalStatus!(net_open.branchVec[1]; to = false)
markIsolatedBuses!(net = net_open, log = false)
etime_open, ite_open = solve!(net_open)
br_open = net_open.branchVec[1]
q_slack_open = get_branch_q_from_to_mvar(net_open, "A", "B") + get_branch_q_from_to_mvar(net_open, "A", "C")
println("State 2, breaker at the B end open, computed:")
println("  line A=B, reactive power Q at terminal A [MVAr]:      ", round(br_open.fBranchFlow.qFlow; digits = 1), "   negative: the line charging feeds Q into A")
println("  line A=B, active power P at terminal A [MW]:          ", round(br_open.fBranchFlow.pFlow; digits = 3), "   ohmic loss of the charging current")
println("  slack A, reactive power supplied [MVAr]:              ", round(q_slack_open; digits = 1))
println("  line A=B, voltage Vm at the open end B [pu]:          ", round(br_open.open_end_vm_pu; digits = 4))
println("  bus A, voltage Vm [pu], slack setpoint:               ", round(get_bus_vm_pu(net_open, "A"); digits = 4))
println("  (Ferranti effect: the charging current flowing through the line reactance lifts the voltage toward the open end)")

## the classical result print of state 2: the branch row carries the
## open@to marker, the header counts one open terminal, and the isolated
## bus B shows the OPEN-END voltage in its V columns (the Ferranti value,
## flagged open-end in the Control column)
printACPFlowResults(net_open, etime_open, ite_open, 1e-8)

## Example 2.6, state 3 (fully disconnected): the WRONG model for an open
## breaker end; the pi stub vanishes from the Y-bus and with it the
## charging draw and the Ferranti information
setBranchTerminalStatus!(net_open.branchVec[1]; from = false)
markIsolatedBuses!(net = net_open, log = false)
solve!(net_open)
q_slack_off = get_branch_q_from_to_mvar(net_open, "A", "C")
println("State 3, line A=B fully disconnected, computed:")
println("  line A=B, voltage Vm at the open end B [pu]:          ", br_open.open_end_vm_pu === nothing ? "none (no branch result)" : "?")
println("  slack A, reactive power supplied [MVAr]:              ", round(q_slack_off; digits = 1))
println("  change of the slack Q, state 2 -> state 3 [MVAr]:     ", round(q_slack_off - q_slack_open; digits = 1), "   charging draw gone from the balance")

# In state 2 the branch row is marked `open@to`. Bus `B` shows 1.0775 pu with the
# flag `open-end`: that is a result of the branch, not a solved bus voltage.
# State 3 loses about 93 MVAr of charging and the overvoltage, so do not model an
# open end as a disconnected line. More on the branch-model page of the
# documentation and in `exp_open_terminal_line.jl`.

# ### Links: connections without impedance
#
# A link (`addLink!`) is a closed switch between two buses, like a busbar
# coupler. It has no impedance and is not in the Y-bus. The solver merges the
# linked buses into one, so they have the same voltage. The HVDC "Link" rows of
# the advanced tour are something else.
#
# The flow over a link comes from Kirchhoff's current law after the solve, with
# `calcLinkFlowsKCL!`. **Example 2.7: a ring of links.**
#
# ```text
#      S (slack)
#      |
#      |  real line (r = 0.01, x = 0.08)
#      |
#      R1
#     /  \            R1, R2, R3 joined by three closed links:
#    /    \           an impedance-less ring, electrically ONE node
#   R3 --- R2
# (20 MW) (30 MW)
# ```
#
# In such a ring the flow split is not unique, a circulating current changes no
# voltage. Sparlectra takes the minimum-norm solution, the one without
# circulation:

## uses: solve! (warm-up cell)
net_ring = Net(name = "tour_link_ring", baseMVA = 100.0)
addBus!(net = net_ring, busName = "S", vn_kV = 110.0)
for b in ("R1", "R2", "R3")
  addBus!(net = net_ring, busName = b, vn_kV = 110.0)
end
addProsumer!(net = net_ring, busName = "S", type = "EXTERNALNETWORKINJECTION", referencePri = "S", vm_pu = 1.0, va_deg = 0.0)
addProsumer!(net = net_ring, busName = "R2", type = "ENERGYCONSUMER", p = 30.0, q = 8.0)
addProsumer!(net = net_ring, busName = "R3", type = "ENERGYCONSUMER", p = 20.0, q = 5.0)
addPIModelACLine!(net = net_ring, fromBus = "S", toBus = "R1", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
addLink!(net = net_ring, fromBus = "R1", toBus = "R2", status = 1)
addLink!(net = net_ring, fromBus = "R2", toBus = "R3", status = 1)
addLink!(net = net_ring, fromBus = "R3", toBus = "R1", status = 1)
validate!(net = net_ring)
solve!(net_ring)
calcLinkFlowsKCL!(net_ring)

println("Ring buses, voltage Vm [pu], computed (one node): ", join(("$(b) $(round(get_bus_vm_pu(net_ring, b); digits = 5))" for b in ("R1", "R2", "R3")), ", "))
ring_bus_name = Dict(v => k for (k, v) in net_ring.busDict)   ## BusLink stores bus INDICES
println("Link active power P [MW], from KCL after the solve (minimum-norm split):")
println("  link        P [MW]")
for l in net_ring.linkVec
  println("  ", ring_bus_name[l.fromBus], " -> ", ring_bus_name[l.toBus], "  ", lpad(round(l.pFlow_MW; digits = 2), 8))
end

# 50 MW enter at `R1`. 26.67 MW go directly to `R2`, 23.33 MW to `R3`, and
# 3.33 MW from there to `R2`. A negative sign means the flow runs against the
# direction of the link. Do not link the slack bus; see the links page of the
# documentation.

# ## Part III: Advanced
#
# ## Chapter 3: slack types and short-circuit currents
#
# One grid connection modeled in three ways, then a fault sweep with its data.
# More in the
# [slack-types notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb).
#
# The network has generators at `B3` and `B6`, loads at `B2`, `B4`, `B7` and
# `B8`, and the grid connection at `B1`:
#
# ```text
#  (grid)                G
#    B1 ------ B2 ------ B3 ------ B4
#    |          |         |         |     ring of eight buses plus
#    |          |         |         |     the chords B2-B7 and B3-B6
#    B8 ------ B7 ------ B6 ------ B5
#                         G
# ```

# **Example 3.1: the ideal slack.** `B1` stays at exactly 1.02 pu / 0° and takes
# the whole imbalance.

## uses: build_grid, solve! (warm-up cell)
net_slack = build_grid(:slack)
etime, ite = solve!(net_slack)
printACPFlowResults(net_slack, etime, ite, 1e-8)

# **Example 3.2: the non-ideal source.** With `internal_impedance = true` the
# setpoint moves to a hidden bus behind the impedance (last row, `SOURCE`), and
# `B1` drops below 1.02 pu.

## uses: build_grid, solve! (warm-up cell)
net_source = build_grid(:source)
etime, ite = solve!(net_source)
printACPFlowResults(net_source, etime, ite, 1e-8)

# **Example 3.3: distributed slack.** The generators share the imbalance by
# their scheduled output (0.6/0.4). The slack keeps only the reactive part.

## uses: build_grid, solve! (warm-up cell)
net_dist = build_grid(:slack)
etime, ite = solve!(net_dist; distributed_slack_enabled = true, distributed_slack_p_mode = :pg_weighted)
printACPFlowResults(net_dist, etime, ite, 1e-8)

# The three side by side. A negative Q loss means the charging of the lines is
# larger than what the flows consume.

## uses: net_dist (Example 3.3); net_slack (Example 3.1); net_source (Example 3.2)
@isdefined(net_dist) || error("Run Example 3.3 first: it sets up net_dist.")
@isdefined(net_slack) || error("Run Example 3.1 first: it sets up net_slack.")
@isdefined(net_source) || error("Run Example 3.2 first: it sets up net_source.")
println("Bus B1 voltage and network losses per connection model, computed:")
println(rpad("model", 20), lpad("Vm B1 [pu]", 11), lpad("P loss [MW]", 13), lpad("Q loss [MVAr]", 15), "   balanced by")
for (label, net, by) in (
  ("ideal slack", net_slack, "slack bus B1"),
  ("non-ideal source", net_source, "hidden source bus"),
  ("distributed slack", net_dist, "B3 (α=0.6) + B6 (α=0.4)"),
)
  pl, ql = getTotalLosses(net = net)
  println(rpad(label, 20), lpad(string(round(get_bus_vm_pu(net, "B1"); digits = 4)), 11), lpad(string(round(pl; digits = 3)), 13), lpad(string(round(ql; digits = 3)), 15), "   ", by)
end

# **Example 3.4: the IEC 60909 fault sweep.** `runShortCircuit!` uses the data of
# `addExternalGrid!`. $I_k''$ is largest at the grid connection.

## uses: net_slack (Example 3.1)
@isdefined(net_slack) || error("Run Example 3.1 first: it sets up net_slack.")
printShortCircuitResult(runShortCircuit!(net_slack; case = :max))
printShortCircuitResult(runShortCircuit!(net_slack; case = :min))

# ## Chapter 4: transformer tap control (OLTC)
#
# **Example 4.1: an OLTC holding a remote bus.** An outer loop moves the tap in
# steps until the voltage at the load is inside the deadband. Details:
# [Control Framework](https://welthulk.github.io/Sparlectra.jl/control_framework/).
#
# ```text
#  (slack)
#    Slack ==T1== MV -------- Load       T1: ratio taps 0.9..1.1,
#                        60 MW / 20 MVAr     step 0.0125
# ```

## uses: build_oltc (warm-up cell)
net_oltc = build_oltc()
run_sparlectra(net = net_oltc)
println("Bus Load, voltage Vm [pu], computed without tap control: ", round(get_bus_vm_pu(net_oltc, "Load"); digits = 4))

# Attach the controller and run again; `run_sparlectra` runs the loop by itself:

## uses: net_oltc (Example 4.1)
@isdefined(net_oltc) || error("Run Example 4.1 first: it sets up net_oltc.")
addTapController!(
  net_oltc;
  trafo = "T1",
  mode = :voltage,
  target_bus = "Load",
  target_vm_pu = 1.0,
  control_ratio = true,
  control_phase = false,
  is_discrete = true,
  deadband_vm_pu = 5e-3,
)
run_sparlectra(net = net_oltc)
println("Bus Load, voltage Vm [pu]:")
println("  target of the tap controller:     1.0 (deadband +/- 0.005)")
println("  computed with tap control:        ", round(get_bus_vm_pu(net_oltc, "Load"); digits = 4))
printTapControllerSummary(stdout, net_oltc)

# The controller stops inside the deadband, not at exactly 1.0 pu.

# ## Chapter 5: voltage-dependent reactive power, Q(U)
#
# The machine at `B2` follows a Q(U) characteristic: it absorbs Q at high voltage
# and injects at low voltage. This is solved inside Newton-Raphson, without an
# outer loop. Details:
# [Voltage Dependent Control](https://welthulk.github.io/Sparlectra.jl/voltage_dependent_control/).
#
# ```text
#  (slack, 1.02 pu)
#    B1 -------- B2 -------- B3
#           Q(U) machine   load (light in Example 5.1,
#           10 MW          heavy in Example 5.2)
# ```

# **Example 5.1: light load.** `B2` is above 110 kV, the machine absorbs
# (negative Q).

## uses: build_qu, solve! (warm-up cell)
net_qu_light = build_qu(5.0, 1.0)
etime, ite = solve!(net_qu_light)
printACPFlowResults(net_qu_light, etime, ite, 1e-8)

# **Example 5.2: heavy load.** The voltage is below 110 kV, the machine injects
# (positive Q).

## uses: build_qu, solve! (warm-up cell)
net_qu_heavy = build_qu(80.0, 25.0)
etime, ite = solve!(net_qu_heavy)
printACPFlowResults(net_qu_heavy, etime, ite, 1e-8)

# Compare `Qg` at `B2` in the two tables.


# ## Where to go next
#
# - [Advanced tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_advanced.ipynb)
# - [Slack types and short circuit](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb)
# - [Distributed slack](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_distributed_slack.ipynb)
# - [Transformer taps](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_transformers.ipynb)
# - [TCSC flow steering](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_series_compensation.ipynb)
# - [State estimation](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb)
# - Documentation: [Solver Guide](https://welthulk.github.io/Sparlectra.jl/solver/),
#   [Slack and External Grid Sources](https://welthulk.github.io/Sparlectra.jl/slack_vs_source/),
#   [Feature Matrix](https://welthulk.github.io/Sparlectra.jl/feature_matrix/)
