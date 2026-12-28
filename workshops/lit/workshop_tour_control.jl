# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_tour_control.jl                                #src
# purpose: Literate.jl source of the workshop tour part 3, control of parallel #src
#          transformers.                                                      #src

# # The Sparlectra workshop tour, part 3: coordinated control
#
# > **Level: Advanced and up.** You should know the
# > [basic tour](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour/), above all chapter 4 on tap control. The
# > [advanced tour](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour_advanced/)
# > helps but is not required.
#
# Two or three transformers in parallel between the same busbars have to be
# regulated together. This part shows what happens when they are not, and how the
# master/slave group does it.
#
# 1. The substation
# 2. Circulating current with different taps
# 3. Two independent controllers
# 4. The master/slave group
# 5. The data in CGMES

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
# Run this cell first, then any example. `warmup()` compiles everything once and
# takes a while.

using Sparlectra

## the helpers of the examples, defined here so that any example runs on
## its own after this cell:
##   build_substation(name)   the two-transformer substation (all examples)
##   solve!(net)              converged power flow or an error (Examples 1.1, 2.1)
##   trafo_ids                the branch ids of T1 and T2 (Examples 3.1, 4.1)
function build_substation(name::String)
  net = Net(name = name, baseMVA = 100.0)
  addBus!(net = net, busName = "HV", vn_kV = 110.0)
  addBus!(net = net, busName = "LV", vn_kV = 20.0)
  addBus!(net = net, busName = "Feeder", vn_kV = 20.0)
  addProsumer!(net = net, busName = "HV", type = "EXTERNALNETWORKINJECTION", vm_pu = 1.02, va_deg = 0.0, referencePri = "HV")
  addProsumer!(net = net, busName = "Feeder", type = "ENERGYCONSUMER", p = 40.0, q = 12.0)
  addPIModelTrafo!(net = net, fromBus = "HV", toBus = "LV", r_pu = 0.006, x_pu = 0.12, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  addPIModelTrafo!(net = net, fromBus = "HV", toBus = "LV", r_pu = 0.006, x_pu = 0.12, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "LV", toBus = "Feeder", r_pu = 0.01, x_pu = 0.05, b_pu = 0.0, status = 1)
  ## give both units their ratio-tap machinery
  for br in net.branchVec
    if br.ratio != 0.0
      br.has_ratio_tap = true
      br.tap_min = 0.9
      br.tap_max = 1.1
      br.tap_step = 0.0125
    end
  end
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end

solve!(net) = begin
  ite, erg = runpf!(net, 30, 1e-8, 0)
  erg == 0 || error("power flow did not converge (status $erg)")
  calcNetLosses!(net)
  ite
end

## the branch ids of T1 and T2, read from a substation built by the same
## builder (every copy gives the same ids)
trafo_ids = [string(br.branchIdx) for br in build_substation("ids").branchVec if br.ratio != 0.0]

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_tour_control.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_tour_control"))
warmup()

# ## The substation
#
# **Example 1.1: the substation.** Two identical 110/20 kV units feed one busbar
# with a load behind it. All later examples use fresh copies of this network.
#
# ```text
#            HV (110 kV, slack 1.02 pu)
#           /  \
#         T1    T2      two identical units, ratio taps 0.9..1.1,
#           \  /        step 0.0125
#            LV (20 kV busbar)
#            │
#          Feeder (40 MW / 12 MVAr)
# ```

## uses: build_substation, solve! (warm-up cell)
net0 = build_substation("substation")
solve!(net0)
t0 = [br for br in net0.branchVec if br.ratio != 0.0]
## the controllers of chapters 3 and 4 address T1 and T2 by the branch ids  #src
## the warm-up read from its own substation; the same builder gives the same ids  #src
@assert [string(br.branchIdx) for br in t0] == trafo_ids "trafo_ids of the warm-up do not match this substation"  #src
println("Aligned taps (both units at ratio 1.0), flow at the HV terminal, computed:")
println("  ", rpad("unit", 5), lpad("P [MW]", 8), lpad("Q [MVAr]", 11))
for (k, br) in enumerate(t0)
  println("  ", rpad("T$(k)", 5), lpad(round(br.fBranchFlow.pFlow; digits = 2), 8), lpad(round(br.fBranchFlow.qFlow; digits = 2), 11))
end

# Same units, same taps, so the load splits evenly.
#
# ## The circulating-current trap
#
# **Example 2.1: misaligned taps.** T1 goes four taps up, T2 four taps down. The
# busbar voltage hardly changes, but a reactive current flows around the loop
# HV-T1-LV-T2-HV and heats both transformers:

## uses: build_substation, solve! (warm-up cell); net0 (Example 1.1)
@isdefined(net0) || error("Run Example 1.1 first: it sets up net0.")
net1 = build_substation("misaligned")
t1 = [br for br in net1.branchVec if br.ratio != 0.0]
t1[1].tap_ratio = 1.05; t1[1].ratio = 1.05
t1[2].tap_ratio = 0.95; t1[2].ratio = 0.95
solve!(net1)
println("Misaligned taps, flow at the HV terminal, computed:")
println("  ", rpad("unit", 5), lpad("tap ratio [-]", 15), lpad("Q [MVAr]", 11))
for (k, br) in enumerate(t1)
  println("  ", rpad("T$(k)", 5), lpad(br.tap_ratio, 15), lpad(round(br.fBranchFlow.qFlow; digits = 2), 11))
end
println("LV busbar voltage Vm [pu], computed:")
println("  aligned taps (Example 1.1):   ", round(get_bus_vm_pu(net0, "LV"); digits = 4))
println("  misaligned taps:              ", round(get_bus_vm_pu(net1, "LV"); digits = 4))

# The load needs 12 MVAr. Tens of MVAr go through one unit and come back through
# the other. The busbar voltage does not show it, only the flows per unit do.
#
# ## Why two independent controllers make it worse
#
# **Example 3.1: two independent controllers.** Each controller measures the same
# voltage and moves its own tap. Nothing keeps the two taps together. Sparlectra
# warns when a second tap controller is added for the same bus:

## uses: build_substation, trafo_ids (warm-up cell)
net2 = build_substation("fighting")
addPowerTransformerControl!(net2; trafo = trafo_ids[1], mode = :voltage, target_bus = "Feeder", target_vm_pu = 1.0)
## the second registration triggers the warning naming the trap
addPowerTransformerControl!(net2; trafo = trafo_ids[2], mode = :voltage, target_bus = "Feeder", target_vm_pu = 1.0)

# The two may move in step by chance. With different starting taps or one unit at
# the end of its range they drift apart, and every step apart adds circulating
# current. It is only a warning because there are networks where this setup is
# right. For parallel units use the group.
#
# ## The master/slave group
#
# **Example 4.1: the master/slave group.** The master runs the voltage loop, and
# the followers copy each of its steps (in steps of their own `tap_step`, clamped
# to their range). A follower cannot have its own ratio controller and cannot be
# in two groups.
#
# Mind the deadband. Two units together move the voltage twice as far per step,
# so the deadband must cover at least half of that, or the loop does not settle:

## uses: build_substation, trafo_ids (warm-up cell)
net3 = build_substation("group")
addPowerTransformerControl!(net3; trafo = trafo_ids[1], followers = [trafo_ids[2]], mode = :voltage, target_bus = "Feeder", target_vm_pu = 1.03, deadband_vm_pu = 7e-3)
res = run_control!(net3)
b1 = Sparlectra.find_trafo_branch(net3, trafo_ids[1])
b2 = Sparlectra.find_trafo_branch(net3, trafo_ids[2])
calcNetLosses!(net3)
println("group control loop: status = ", res.status)
println("Feeder voltage Vm [pu]:")
println("  target of the master:            1.0300 (deadband +/- 0.007)")
println("  computed after control:          ", round(get_bus_vm_pu(net3, "Feeder"); digits = 4))
println("Tap ratio [-] after control:")
println("  T1 (master):                     ", round(b1.tap_ratio; digits = 4))
println("  T2 (follower):                   ", round(b2.tap_ratio; digits = 4))
println("Reactive power Q at the HV terminal [MVAr] after control, computed:")
println("  T1:                              ", round(b1.fBranchFlow.qFlow; digits = 2))
println("  T2:                              ", round(b2.fBranchFlow.qFlow; digits = 2))
for e in controllableElements(net3)
  println("element view: ", e.element, " -> ", e.quantity, " @ ", e.target, ", status = ", e.status)
end

# The taps are the same, the reactive power splits evenly and the voltage is
# inside the deadband. In a configuration file the group is one
# `power_transformer` entry with a `followers` list under `control.controllers`.
#
# ## Where the data comes from: CGMES RegulatingControl
#
# In CGMES a tap changer refers to a `RegulatingControl`
# (`TapChanger.TapChangerControl`) with the target (`mode`, `targetValue`,
# `targetDeadband`, the regulated `Terminal`). Several tap changers with the same
# object are a group. The standard has no master.
#
# With `importCGMES(...; tap_control = true)` the first enabled tap changer
# becomes the master and the others follow; the import messages say `follows the
# group of ...`. Tap changers with `controlEnabled = false` stay at their
# position.
#
# ## Where to go next
#
# - [Control Framework](https://welthulk.github.io/Sparlectra.jl/control_framework/)
# - [Transformer taps notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_transformers.ipynb)
# - [Workshop tour, advanced](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_advanced.ipynb)
# - [CGMES Import](https://welthulk.github.io/Sparlectra.jl/cgmes_import/)
