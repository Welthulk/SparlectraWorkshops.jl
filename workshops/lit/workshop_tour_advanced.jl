# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_tour_advanced.jl                               #src
# purpose: Literate.jl source of the advanced workshop tour                   #src

# # The Sparlectra workshop tour, advanced
#
# The second half of the workshop, after the
# [basic tour](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour/).
# You should be able to build a net and read a power-flow result.
#
# **Expert**
#
# 1. Remote voltage control by a machine
# 2. A steerable HVDC link
# 3. State estimation
# 4. FACTS devices and their limits
# 5. N-1 contingency analysis
#
# **Beyond**
#
# 6. Parallel sweeps on Julia threads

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
using Sparlectra.Batch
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

## peek into the solved state (chapter 2 reads bus angles with it)
bus_va_deg(net, bus) = net.nodeVec[net.busDict[bus]]._va_deg

## the network builders of the chapters, defined here so that any chapter
## runs on its own after this cell:
##   build_ring7(name)          7-bus ring of the basic tour's Example 1.1
##                              (Examples 3.1 and 5.1)
##   build_rvc(qmin, qmax)      corridor with a remote-controlling machine
##                              (Examples 1.1, 1.2)
##   build_b2b(name)            two islands joined by an HVDC pair (Examples 2.1, 2.2)
##   build_b2b_source(name)     grid-forming converter as island C's reference
##                              (Examples 2.3, 2.4, 2.6)
##   build_b2b_droop(name)      grid-forming converter as a SOURCE with droop
##                              (Example 2.7)
##   build_meshed(name)         the two areas with an AC tie (Examples 2.8, 2.9)
##   build_sag_corridor(name)   weak corridor for shunt FACTS (Examples 4.1, 4.2, 4.4)
##   build_facts_loop(name)     two-corridor loop for series FACTS (Examples 4.3, 4.5)
##   build_facts_mesh(name)     meshed corridor for the full UPFC (Example 4.6)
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

function build_rvc(qmin_mvar::Float64, qmax_mvar::Float64)
  net = Net(name = "tour_rvc", baseMVA = 100.0)
  addBus!(net = net, busName = "Slack", vn_kV = 110.0)
  addBus!(net = net, busName = "GenBus", vn_kV = 110.0)
  addBus!(net = net, busName = "Load", vn_kV = 110.0)
  addProsumer!(net = net, busName = "Slack", type = "EXTERNALNETWORKINJECTION", vm_pu = 1.02, va_deg = 0.0, referencePri = "Slack")
  addProsumer!(net = net, busName = "GenBus", type = "SYNCHRONOUSMACHINE", p = 30.0, q = 0.0, qMin = qmin_mvar, qMax = qmax_mvar)
  addProsumer!(net = net, busName = "Load", type = "ENERGYCONSUMER", p = 70.0, q = 20.0)
  addPIModelACLine!(net = net, fromBus = "Slack", toBus = "GenBus", r_pu = 0.02, x_pu = 0.12, b_pu = 0.01, status = 1)
  addPIModelACLine!(net = net, fromBus = "GenBus", toBus = "Load", r_pu = 0.02, x_pu = 0.12, b_pu = 0.01, status = 1)
  return net
end


function build_b2b(name::String)
  net = Net(name = name, baseMVA = 100.0)
  for b in ("A1", "A2", "C1", "C2")
    addBus!(net = net, busName = b, vn_kV = 380.0)
  end
  addPIModelACLine!(net = net, fromBus = "A1", toBus = "A2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "C1", toBus = "C2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addProsumer!(net = net, busName = "A1", type = "EXTERNALNETWORKINJECTION", referencePri = "A1", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "C1", type = "EXTERNALNETWORKINJECTION", referencePri = "C1", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "A2", type = "ENERGYCONSUMER", p = 40.0, q = 10.0)
  addProsumer!(net = net, busName = "C2", type = "ENERGYCONSUMER", p = 50.0, q = 12.0)
  addProsumer!(net = net, busName = "A2", type = "GENERATOR", p = -80.0, q = 0.0)  ## converter, exports
  addProsumer!(net = net, busName = "C2", type = "GENERATOR", p = 76.0, q = 0.0)   ## converter, receives 80 - 4
  return net
end


function build_b2b_source(name::String; sending_mw::Float64 = 0.0)
  net = Net(name = name, baseMVA = 100.0)
  for b in ("A1", "A2", "C1", "C2")
    addBus!(net = net, busName = b, vn_kV = 380.0)
  end
  addPIModelACLine!(net = net, fromBus = "A1", toBus = "A2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "C2", toBus = "C1", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addProsumer!(net = net, busName = "A1", type = "EXTERNALNETWORKINJECTION", referencePri = "A1", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "A2", type = "ENERGYCONSUMER", p = 40.0, q = 10.0)
  ## island C: no classical slack. The receiving converter is the
  ## grid-forming source, holding 1.0 pu / 0 deg at its PCC bus C2.
  addProsumer!(net = net, busName = "C2", type = "EXTERNALNETWORKINJECTION", referencePri = "C2", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "C1", type = "ENERGYCONSUMER", p = 50.0, q = 12.0)
  ## sending-side converter; mirrored below once the island balance is known
  addProsumer!(net = net, busName = "A2", type = "GENERATOR", p = sending_mw, q = 0.0)
  return net
end


function build_b2b_droop(name::String; sending_mw::Float64 = 0.0, sk_mva::Float64 = 800.0)
  net = Net(name = name, baseMVA = 100.0)
  for b in ("A1", "A2", "C1", "C2")
    addBus!(net = net, busName = b, vn_kV = 380.0)
  end
  addPIModelACLine!(net = net, fromBus = "A1", toBus = "A2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "C2", toBus = "C1", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addProsumer!(net = net, busName = "A1", type = "EXTERNALNETWORKINJECTION", referencePri = "A1", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "A2", type = "ENERGYCONSUMER", p = 40.0, q = 10.0)
  addProsumer!(net = net, busName = "C1", type = "ENERGYCONSUMER", p = 50.0, q = 12.0)
  ## the grid-forming converter as a non-ideal source: reference voltage
  ## behind Z_Q, declared by its short-circuit power like a real feeder
  addExternalGrid!(net = net, busName = "C2", vm_pu = 1.0, sk_max_MVA = sk_mva, sk_min_MVA = sk_mva, rx_max = 0.1, internal_impedance = true)
  addProsumer!(net = net, busName = "A2", type = "GENERATOR", p = sending_mw, q = 0.0)
  return net
end


function build_meshed(name::String; c1_model::Symbol)
  net = Net(name = name, baseMVA = 100.0)
  for b in ("A1", "A2", "C1", "C2")
    addBus!(net = net, busName = b, vn_kV = 380.0)
  end
  addPIModelACLine!(net = net, fromBus = "A1", toBus = "A2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "C1", toBus = "C2", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "A1", toBus = "C1", r_pu = 0.02, x_pu = 0.16, b_pu = 0.0, status = 1)
  addProsumer!(net = net, busName = "A1", type = "EXTERNALNETWORKINJECTION", referencePri = "A1", vm_pu = 1.0, va_deg = 0.0)
  if c1_model === :reference
    ## scene 1: island C keeps its old reference although the tie closed
    addProsumer!(net = net, busName = "C1", type = "EXTERNALNETWORKINJECTION", referencePri = "C1", vm_pu = 1.0, va_deg = 0.0)
  else
    ## scenes 2+: demoted to a voltage-regulated generator (PV)
    addProsumer!(net = net, busName = "C1", type = "GENERATOR", p = 20.0, q = 0.0, vm_pu = 1.0, isRegulated = true)
  end
  addProsumer!(net = net, busName = "A2", type = "ENERGYCONSUMER", p = 40.0, q = 10.0)
  addProsumer!(net = net, busName = "C2", type = "ENERGYCONSUMER", p = 50.0, q = 12.0)
  addProsumer!(net = net, busName = "A2", type = "GENERATOR", p = -80.0, q = 0.0)  ## converter, exports
  addProsumer!(net = net, busName = "C2", type = "GENERATOR", p = 76.0, q = 0.0)   ## converter, receives
  return net
end


function build_sag_corridor(name::String; with_machine::Bool)
  cnet = Net(name = name, baseMVA = 100.0)
  for bus in ("Slack", "Mid", "Load")
    addBus!(net = cnet, busName = bus, vn_kV = 110.0)
  end
  addProsumer!(net = cnet, busName = "Slack", type = "EXTERNALNETWORKINJECTION", vm_pu = 1.0, va_deg = 0.0, referencePri = "Slack")
  addProsumer!(net = cnet, busName = "Load", type = "LOAD", p = 60.0, q = 25.0)
  with_machine && addProsumer!(net = cnet, busName = "Mid", type = "GENERATOR", p = 0.0, q = 0.0)
  addPIModelACLine!(net = cnet, fromBus = "Slack", toBus = "Mid", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = cnet, fromBus = "Mid", toBus = "Load", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  ok, msg = validate!(net = cnet)
  ok || error("corridor net invalid: $msg")
  return cnet
end


function build_facts_loop(name::String)
  lnet = Net(name = name, baseMVA = 100.0)
  for bus in ("A", "M1", "M2", "B")
    addBus!(net = lnet, busName = bus, vn_kV = 110.0)
  end
  addProsumer!(net = lnet, busName = "A", type = "EXTERNALNETWORKINJECTION", referencePri = "A", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = lnet, busName = "B", type = "ENERGYCONSUMER", p = 80.0, q = 20.0)
  addPIModelACLine!(net = lnet, fromBus = "A", toBus = "M1", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = lnet, fromBus = "M1", toBus = "B", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = lnet, fromBus = "A", toBus = "M2", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = lnet, fromBus = "M2", toBus = "B", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  ok, msg = validate!(net = lnet)
  ok || error("loop net invalid: $msg")
  return lnet
end


function build_facts_mesh(name::String)
  m = Net(name = name, baseMVA = 100.0)
  for b in ("S", "I", "J", "L")
    addBus!(net = m, busName = b, vn_kV = 110.0)
  end
  addProsumer!(net = m, busName = "S", type = "EXTERNALNETWORKINJECTION", referencePri = "S", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = m, busName = "I", type = "GENERATOR", p = 0.0, q = 0.0)   # shunt converter
  addProsumer!(net = m, busName = "L", type = "ENERGYCONSUMER", p = 90.0, q = 30.0)
  addPIModelACLine!(net = m, fromBus = "S", toBus = "I", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = m, fromBus = "I", toBus = "J", r_pu = 0.02, x_pu = 0.18, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = m, fromBus = "J", toBus = "L", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = m, fromBus = "S", toBus = "L", r_pu = 0.02, x_pu = 0.16, b_pu = 0.0, status = 1)
  ok, msg = validate!(net = m)
  ok || error("mesh net invalid: $msg")
  return m
end

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_tour_advanced.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_tour_advanced"))
warmup()

# ## Part I: Expert
#
# ## Chapter 1: remote voltage control by a machine
#
# A machine holds the voltage at another bus with its reactive power, like a
# CGMES `RegulatingControl` at a foreign terminal. An outer loop moves Q until
# the target is met or Q is at its limit. Details:
# [Remote Voltage Control](https://welthulk.github.io/Sparlectra.jl/remote_voltage_control/).
#
# **Example 1.1: a machine holding a remote bus.** The load of 70 MW and
# 20 MVAr pulls its bus down to 0.935 pu. With a Q range of ±50 MVAr the machine
# lifts it to 0.99 pu:
#
# ```text
#  (slack, 1.02 pu)
#    Slack -------- GenBus -------- Load
#              machine 30 MW,   70 MW / 20 MVAr,
#              Q range varied   target 0.99 pu
# ```

## uses: build_rvc (warm-up cell)
pf = PowerFlowConfig(max_iter = 30, tol = 1e-9)

net_rvc = build_rvc(-50.0, 50.0)
runpf!(net_rvc; config = pf, verbose = 0)
println("Bus Load, voltage Vm [pu], computed without control: ", round(get_bus_vm_pu(net_rvc, "Load"); digits = 4))

addMachineVoltageControl!(net_rvc; bus = "GenBus", target_bus = "Load", target_vm_pu = 0.99, deadband_vm_pu = 5e-4)
result = run_control!(net_rvc; controllers = collect_outer_controllers(net_rvc), pf_config = pf, control_config = ControlConfig(max_outer_iterations = 15), verbose = 0)
println("Bus Load, voltage Vm [pu], machine Q range +/-50 MVAr:")
println("  target of the machine control:    0.99")
println("  computed with control:            ", round(get_bus_vm_pu(net_rvc, "Load"); digits = 4))
println("control loop: status = ", result.status, ", outer iterations = ", result.outer_iterations, ", power-flow solves = ", result.powerflow_solves)
printMachineControllerSummary(stdout, net_rvc)
@assert abs(get_bus_vm_pu(net_rvc, "Load") - 0.99) < 1e-3                  #src

# **Example 1.2: the range is too small.** With ±2 MVAr the bus stays at
# 0.938 pu. The controller stops at its limit and reports `at_limit`.

## uses: build_rvc (warm-up cell); pf (Example 1.1)
@isdefined(pf) || error("Run Example 1.1 first: it sets up pf.")
net_rvc2 = build_rvc(-2.0, 2.0)
runpf!(net_rvc2; config = pf, verbose = 0)
addMachineVoltageControl!(net_rvc2; bus = "GenBus", target_bus = "Load", target_vm_pu = 0.99, deadband_vm_pu = 5e-4)
result2 = run_control!(net_rvc2; controllers = collect_outer_controllers(net_rvc2), pf_config = pf, control_config = ControlConfig(max_outer_iterations = 15), verbose = 0)
println("Bus Load, voltage Vm [pu], machine Q range +/-2 MVAr:")
println("  target of the machine control:    0.99")
println("  computed with control (at limit): ", round(get_bus_vm_pu(net_rvc2, "Load"); digits = 4))
printMachineControllerSummary(stdout, net_rvc2)
@assert get_bus_vm_pu(net_rvc2, "Load") < 0.95                             #src

# ## Chapter 2: a steerable HVDC link (back-to-back pairing)
#
# Two AC areas joined only by a pair of HVDC converters. The transfer is a
# setpoint and does not depend on an angle difference, so the areas stay two
# electrical islands.
#
# **Example 2.1: two fixed injections.** 80 MW transfer with 4 MW converter
# loss. Each island has its own reference (`A1` and `C1`), so the header shows
# `Slack: 2`:
#
# ```text
#      island A                          island C
#   A1 -------- A2  ===== DC link =====  C2 -------- C1
# (slack)    load 40 MW              load 50 MW    (slack)
#            + converter             + converter
#            (from side)             (to side)
# ```

## uses: build_b2b, solve! (warm-up cell)
net6 = build_b2b("tour_b2b")
## register the hand-built link so the result tables report it (importers
## and addHvdcPairControl! do this automatically)
addHvdcLink!(net6; from_bus = "A2", to_bus = "C2")
etime, ite = solve!(net6; islands_enabled = true)
println("two islands solved in ", ite, " NR iteration(s)")
printACPFlowResults(net6, etime, ite, 1e-8)

# **Example 2.2: pairing the converters.** `addHvdcPairControl!` ties the two
# injections together, $P_\text{to} = P_\text{transfer} - P_\text{loss}$. The
# transfer can then be changed, here to 120 MW:

## uses: net6 (Example 2.1)
@isdefined(net6) || error("Run Example 2.1 first: it sets up net6.")
addHvdcPairControl!(net6; from_bus = "A2", to_bus = "C2", p_transfer_mw = 120.0, loss_mw = 4.0, p_rating_mw = 150.0)
etime6 = @elapsed result6 = run_control!(net6; controllers = collect_outer_controllers(net6), pf_config = PowerFlowConfig(method = :rectangular, max_iter = 25, tol = 1e-8), control_config = ControlConfig(max_outer_iterations = 8, trace = false))
calcNetLosses!(net6)
printACPFlowResults(net6, etime6, result6.last_pf_iterations, 1e-8)

# The pair shows up in the `Control` section, in the `HVDC Link Flows` table and
# as the last row of the branch table, marked "HVDC, not a branch": no Y-bus
# element, no Q, and Pv is the converter loss. The line A1 -> A2 supplies about
# 41 MW more at A1. On C1 -> C2 the flow toward C1 grows from about 26 to
# 66 MW; the reference of island C takes it.
#
# There are still two islands, because the link passes no angle. Each island
# has its own reference at 0 degrees, and an angle of side A cannot be compared
# with one of side C:

## uses: bus_va_deg (warm-up cell); net6 (Example 2.1, Example 2.2)
@isdefined(net6) || error("Run Example 2.1, Example 2.2 first: they set up net6.")
println("Bus voltages after the paired control, computed (Va against the reference of the own island):")
println("  bus  role                          Vm [pu]   Va [deg]")
for (bus, role) in (("A1", "reference of island A"), ("A2", "converter, exports 120 MW"), ("C1", "reference of island C"), ("C2", "converter, receives 116 MW"))
  println("  ", rpad(bus, 4), " ", rpad(role, 28), lpad(round(get_bus_vm_pu(net6, bus); digits = 4), 8), lpad(round(bus_va_deg(net6, bus); digits = 3), 11))
end

# In island A the angle falls toward A2, in island C it rises toward C2. On
# import the same controller is attached with
# `matpower_dcline_mode = paired_control` (MATPOWER) or
# `hvdc_mode = paired_control` (CGMES). Theory:
# [HVDC Back-to-Back](https://welthulk.github.io/Sparlectra.jl/hvdc_back_to_back/).

# ### HVDC as the island's source (grid-forming)
#
# A converter can also be the reference of island C, like on an offshore
# platform. Then it holds voltage and angle at its bus and delivers what the
# island draws. A setpoint is not possible at the same time, so the setpoint
# mode of `addHvdcPairControl!` refuses a reference bus.
#
# In the bus table such a converter is a `SLACK` row with `B2B src` in the
# `Control` column; a steered converter has `B2B`. `SOURCE` stands for an
# external grid behind an impedance (Example 2.7).
#
# **Example 2.3: the grid-forming converter.** Island C has no source of its
# own, the reference sits at C2:
#
# ```text
#      island A                          island C
#   A1 -------- A2  ===== DC link =====  C2 -------- C1
# (slack)    load 40 MW            grid-forming    load 50 MW
#            + sending             converter
#            converter             (= island C reference)
# ```

## uses: build_b2b_source, bus_va_deg, solve! (warm-up cell)
net7 = build_b2b_source("tour_b2b_source")
solve!(net7; islands_enabled = true)
p_island_c = get_branch_p_from_to_mw(net7, "C2", "C1")
println("grid-forming converter at C2, active power delivered into island C [MW], computed: ", round(p_island_c; digits = 3), " (island C load + line loss)")
println("Island C bus voltages, computed:")
println("  bus  role                          Vm [pu]   Va [deg]")
for (bus, role) in (("C2", "converter, island reference"), ("C1", "load 50 MW"))
  println("  ", rpad(bus, 4), " ", rpad(role, 28), lpad(round(get_bus_vm_pu(net7, bus); digits = 4), 8), lpad(round(bus_va_deg(net7, bus); digits = 3), 11))
end

# The island takes its load plus the line loss, at 1.0 pu and 0 degrees at C2.
#
# **Example 2.4: mirroring the sending side.** The sending converter has to
# export that power plus the converter loss:

## uses: build_b2b_source, solve! (warm-up cell); p_island_c (Example 2.3)
@isdefined(p_island_c) || error("Run Example 2.3 first: it sets up p_island_c.")
net8 = build_b2b_source("tour_b2b_mirrored"; sending_mw = -(p_island_c + 4.0))
addHvdcLink!(net8; from_bus = "A2", to_bus = "C2")  ## Stage-0 record for the result tables
etime8, ite8 = solve!(net8; islands_enabled = true)
println("Sending side, active power [MW]:")
println("  export setpoint at A2 (island draw + 4 MW converter loss): ", round(p_island_c + 4.0; digits = 3))
println("  line A1 -> A2 at terminal A1, computed:                     ", round(get_branch_p_from_to_mw(net8, "A1", "A2"); digits = 3), " (40 MW local load + export + line loss)")
printACPFlowResults(net8, etime8, ite8, 1e-8)

# The `SLACK` rows are `A1` and `C2`. `Pg` at C2 is what the island draws, `C1`
# carries only load.
#
# The HVDC table shows 54 MW loss and 0 MW at C2: the plain link record does not
# know what the reference at C2 delivers. The real loss is 4 MW, Example 2.6
# shows it correctly.

# **Example 2.5: the pairing refusal.** The setpoint mode on the net of
# Example 2.4 is rejected:

## uses: net8 (Example 2.4)
@isdefined(net8) || error("Run Example 2.4 first: it sets up net8.")
try
  addHvdcPairControl!(net8; from_bus = "A2", to_bus = "C2", p_transfer_mw = 50.0)
catch err
  println(sprint(showerror, err))
end

# **Example 2.6: island_feed mode.** `mode = :island_feed` does the mirroring of
# Example 2.4 itself. There is no transfer setpoint:

## uses: build_b2b_source (warm-up cell)
net9 = build_b2b_source("tour_b2b_grid_forming")
addHvdcPairControl!(net9; from_bus = "A2", to_bus = "C2", mode = :island_feed, loss_mw = 4.0, p_rating_mw = 150.0)
etime9 = @elapsed result9 = run_control!(net9; controllers = collect_outer_controllers(net9), pf_config = PowerFlowConfig(method = :rectangular, max_iter = 25, tol = 1e-8), control_config = ControlConfig(max_outer_iterations = 8, trace = false))
calcNetLosses!(net9)
printACPFlowResults(net9, etime9, result9.last_pf_iterations, 1e-8)

# Compare with Example 2.2:
#
# - **Setpoint (Example 2.2):** references at `A1` and `C1`, both converters are
#   fixed injections (`-120 / +116 MW`). `Pg` at C1 is negative, because the
#   slack of island C takes the surplus.
# - **Grid-forming (this table):** references at `A1` and `C2`. `Pg` at C2 is
#   the draw of the island. The `Control` section says "mirrored from island
#   draw", the link table `mode = island_feed`.
#
# With `p_rating_mw = 40.0` the sending side stops at the rating with
# `at_limit = true` and `converged = false`. The island still balances in the
# model, so watch the flag.

# ### Variant: grid-forming with droop (SOURCE model)
#
# **Example 2.7: grid-forming with droop.** A real converter does not hold
# exactly 1.0 pu. As an external grid the reference voltage sits behind
# $Z_Q = U_n^2 / S_k''$ and the voltage at C2 drops with the load. The header
# now counts `Slack: 1 Source: 1`:

## uses: build_b2b_droop, solve! (warm-up cell); p_island_c (Example 2.3)
@isdefined(p_island_c) || error("Run Example 2.3 first: it sets up p_island_c.")
net10 = build_b2b_droop("tour_b2b_droop"; sending_mw = -(p_island_c + 4.0))
etime10, ite10 = solve!(net10; islands_enabled = true)
printACPFlowResults(net10, etime10, ite10, 1e-8)

# The `SOURCE` row is the hidden bus behind the impedance. `C2` is a plain PQ
# bus below 1.0 pu; a larger `sk_max_MVA` means less droop.

# ### Meshed operation: the two areas get an AC tie
#
# Close an AC branch between `A1` and `C1` and both areas are one synchronous
# island, with one angle reference.
#
# ```text
#      one synchronous island
#   A1 -------- A2  ===== DC link =====  C2 -------- C1
#   |                                                 |
#   +------------------- AC tie ---------------------+
# ```

# **Example 2.8: two references in one island.** Keep both and the solve stops
# with an error that names the buses. The solver does not pick one for you:

## uses: build_meshed, solve! (warm-up cell)
netm = build_meshed("tour_meshed_two_refs"; c1_model = :reference)
try
  solve!(netm; islands_enabled = true)
catch err
  println(sprint(showerror, err))
end

# **Example 2.9: the meshed pair.** With `C1` as a voltage-regulated generator
# the net solves:

## uses: build_meshed (warm-up cell)
netm2 = build_meshed("tour_meshed"; c1_model = :pv)
addHvdcPairControl!(netm2; from_bus = "A2", to_bus = "C2", p_transfer_mw = 120.0, loss_mw = 4.0, p_rating_mw = 150.0)
etimem = @elapsed resultm = run_control!(netm2; controllers = collect_outer_controllers(netm2), pf_config = PowerFlowConfig(method = :rectangular, max_iter = 25, tol = 1e-8), control_config = ControlConfig(max_outer_iterations = 8, trace = false))
calcNetLosses!(netm2)
printACPFlowResults(netm2, etimem, resultm.last_pf_iterations, 1e-8)

# One island, one `SLACK` row (`A1`), `C1` is PV. The link keeps its 120 MW and
# the tie `A1 -> C1` takes the rest. Change the setpoint and watch the tie:

## uses: netm2 (Example 2.9)
@isdefined(netm2) || error("Run Example 2.9 first: it sets up netm2.")
ctrlm = only(collect_outer_controllers(netm2))
for target in (120.0, 40.0)
  ctrlm.p_transfer_mw = target
  ctrlm.p_applied = false
  run_control!(netm2; controllers = collect_outer_controllers(netm2), pf_config = PowerFlowConfig(method = :rectangular, max_iter = 25, tol = 1e-8), control_config = ControlConfig(max_outer_iterations = 8, trace = false))
  calcNetLosses!(netm2)
  println("HVDC transfer setpoint ", lpad(target, 5), " MW: AC tie A1 -> C1, active power P at terminal A1 [MW], computed: ", round(get_branch_p_from_to_mw(netm2, "A1", "C1"); digits = 3))
end

# 80 MW less on the link are about 78 MW less on the tie, the difference is line
# loss. `mode = :island_feed` does not work here: with the tie closed the
# registration is rejected, and if the reference goes away later the controller
# reports `invalid_topology`.

# ## Chapter 3: state estimation
#
# **Example 3.1: WLS estimation on the ring.** Solve the 7-bus ring of the basic
# tour (Example 1.1 there), add noise to the result and estimate the state from
# it. More in the
# [state-estimation notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb).

## uses: build_ring7 (warm-up cell)
net_se = build_ring7("tour_se")
ite_pf, status_pf = runpf!(net_se, 40, 1e-10, 0)
status_pf == 0 || error("Power flow did not converge")
## keep the reference state: runse! with update_net = true overwrites the bus voltages
vm_true_se = [n._vm_pu for n in net_se.nodeVec]
va_true_se = [n._va_deg for n in net_se.nodeVec]

std = measurementStdDevs(vm = 1e-3, pinj = 1.0, qinj = 1.0, pflow = 0.7, qflow = 0.7)
setMeasurementsFromPF!(
  net_se;
  includeVm = true,
  includePinj = true,
  includeQinj = true,
  includePflow = true,
  includeQflow = true,
  noise = true,
  stddev = std,
  rng = MersenneTwister(42),
)

gobs = with_state_estimation_config(flatstart = true, jac_eps = 1e-6) do
  evaluate_global_observability(net_se)
end
println("observability: ", gobs.quality, " (", gobs.n_measurements, " measurements, ", gobs.n_states, " state variables)")

se = with_state_estimation_config(max_iter = 12, tol = 1e-6, flatstart = true, jac_eps = 1e-6, update_net = true) do
  runse!(net_se)
end
println("SE converged: ", se.converged, " in ", se.iterations, " iterations")
println("SE quality: J = ", round(se.objectiveJ; digits = 2), ", dof = ", se.dof, ", J within 3 sigma of dof: ", se.jWithin3Sigma)
println("Bus voltages: true = reference power flow, est = estimated by SE")
println("  bus   Vm true [pu]   Vm est [pu]   Va true [deg]   Va est [deg]")
for (name, idx) in sort(collect(net_se.busDict); by = last)
  v = se.voltages[idx]
  println("  ", rpad(name, 4), lpad(round(vm_true_se[idx]; digits = 4), 13), lpad(round(abs(v); digits = 4), 14), lpad(round(va_true_se[idx]; digits = 3), 16), lpad(round(rad2deg(angle(v)); digits = 3), 15))
end

# The estimate matches the reference within 1e-3 pu and a few 1e-2 degrees. $J$
# is near the degrees of freedom, as it should be.
#
# ## Chapter 4: FACTS devices and their limits
#
# In range every compensator holds its voltage target. At the limit they differ:
#
# - a machine keeps its constant range `[Qmin, Qmax]`,
# - a STATCOM is limited by its current, $Q = V \cdot S_{max}$,
# - an SVC is limited by its susceptance, $Q = V^2 \cdot B$.
#
# So at low voltage the SVC gives the least. **Example 4.1: three shunt devices
# at the same rating.** A weak corridor that sags to about 0.92 pu, each device
# with 10 MVAr at 1.0 pu:
#
# ```text
#  (slack, 1.0 pu)
#    Slack -------- Mid -------- Load
#              compensator    60 MW / 25 MVAr
#              under test
# ```

## uses: build_sag_corridor (warm-up cell)
facts_rating = 10.0

## classical machine: constant reactive box, the outer loop parks at_limit
box_net = build_sag_corridor("tour_facts_box"; with_machine = true)
addMachineVoltageControl!(box_net; bus = "Mid", target_bus = "Load", target_vm_pu = 1.0, qmin_mvar = -facts_rating, qmax_mvar = facts_rating)
run_control!(box_net)
box_ctrl = only([c for c in box_net.machineControls if c isa MachineVoltageControl])

## STATCOM: the SAME controller with a converter rating instead of the box;
## the bound Q_lim = V * S_max is refreshed from the solved terminal
## voltage every outer iteration, so the delivered Q tracks the sag
st_net = build_sag_corridor("tour_facts_statcom"; with_machine = true)
addMachineVoltageControl!(st_net; bus = "Mid", target_bus = "Load", target_vm_pu = 1.0, s_max_mva = facts_rating)
run_control!(st_net)
st_ctrl = only([c for c in st_net.machineControls if c isa MachineVoltageControl])
v_st = get_bus_vm_pu(st_net, "Mid")

## SVC: continuous susceptance; at the clamp the Y-bus stamp makes the
## delivered Q follow V^2 all by itself
svc_net = build_sag_corridor("tour_facts_svc"; with_machine = false)
addShuntVoltageControl!(svc_net; bus = "Mid", target_vm_pu = 1.0, bs_min_mvar = -facts_rating, bs_max_mvar = facts_rating)
run_control!(svc_net)
svc_ctrl = only([c for c in svc_net.machineControls if c isa ShuntVoltageControl])
v_svc = get_bus_vm_pu(svc_net, "Mid")

println("Compensator at Mid, all three at their capacitive limit, rating ", facts_rating, " MVAr at 1.0 pu, computed:")
println("  device        Q delivered [MVAr]   Vm Mid [pu]   share of rating [%]   limit law")
println("  machine box   ", lpad(round(box_ctrl.q_mvar; digits = 2), 18), lpad("-", 14), lpad(round(100 * box_ctrl.q_mvar / facts_rating; digits = 1), 22), "   constant Q")
println("  STATCOM       ", lpad(round(st_ctrl.q_mvar; digits = 2), 18), lpad(round(v_st; digits = 4), 14), lpad(round(100 * st_ctrl.q_mvar / facts_rating; digits = 1), 22), "   Q = V * S_max")
println("  SVC           ", lpad(round(v_svc^2 * svc_ctrl.bs_mvar; digits = 2), 18), lpad(round(v_svc; digits = 4), 14), lpad(round(100 * v_svc^2 * svc_ctrl.bs_mvar / facts_rating; digits = 1), 22), "   Q = V^2 * B")

# **Example 4.2: a switched bank vs a continuous SVC.** Most banks in real grids
# are switched in blocks (`step_mvar`). The controller moves in whole blocks
# toward the target and never past it. If no block helps any more, it stops
# with the status `parked`:

## uses: build_sag_corridor (warm-up cell)
## the same corridor and target once with a continuous SVC, once as a bank
cont_net = build_sag_corridor("tour_facts_cont"; with_machine = false)
addShuntVoltageControl!(cont_net; bus = "Mid", target_vm_pu = 0.95, bs_min_mvar = -40.0, bs_max_mvar = 40.0)
run_control!(cont_net)
cont_ctrl = only([c for c in cont_net.machineControls if c isa ShuntVoltageControl])
println("Shunt at Mid, target Vm 0.95 pu, computed:")
println("  device                          Bs [MVAr at 1 pu]   Vm Mid [pu]   status")
println("  continuous SVC                  ", lpad(round(cont_ctrl.bs_mvar; digits = 2), 17), lpad(round(get_bus_vm_pu(cont_net, "Mid"); digits = 4), 14), "   ", cont_ctrl.status)

msc_net = build_sag_corridor("tour_facts_msc"; with_machine = false)
addShuntVoltageControl!(msc_net; bus = "Mid", target_vm_pu = 0.95, bs_min_mvar = -40.0, bs_max_mvar = 40.0, step_mvar = 10.0)
msc_res = run_control!(msc_net)
msc_ctrl = only([c for c in msc_net.machineControls if c isa ShuntVoltageControl])
println("  MSC bank, block ", round(Int, msc_ctrl.bs_mvar / 10.0), " of 4 x 10    ", lpad(msc_ctrl.bs_mvar, 17), lpad(round(get_bus_vm_pu(msc_net, "Mid"); digits = 4), 14), "   ", msc_ctrl.status, " after ", msc_res.outer_iterations, " outer iterations")

# The SVC ends at about 24.7 MVAr. The bank could give 20 or 30 and stops at 20,
# the last block before 0.95 pu.

# On the series side a TCSC has a fixed reactance window. An SSSC injects a
# voltage, so its window $|x - x_{base}| \le V_{inj,max}/|I|$ shrinks with the
# current. **Example 4.3: TCSC vs SSSC on a two-corridor loop.** Both get the
# same target of 35 MW:
#
# ```text
#  (slack)
#    A ------ M1 ------ B     load 80 MW / 20 MVAr at B
#    |                  |
#    +------ M2 --------+     series device in the A-M2 leg
# ```

## uses: build_facts_loop (warm-up cell)
tcsc_net = build_facts_loop("tour_facts_tcsc")
tcsc_ctrl = addSeriesReactanceControl!(tcsc_net; fromBus = "A", toBus = "M2", p_target_mw = 35.0, x_min_pu = 0.02, x_max_pu = 0.30)
run_control!(tcsc_net)
println("Series device in A-M2, target P 35 MW, computed:")
println("  device                       P A->M2 [MW]   x set [pu]   converged   at_limit")
println("  TCSC, window 0.02..0.30 pu   ", lpad(round(tcsc_ctrl.achieved_p_mw; digits = 2), 12), lpad(round(tcsc_ctrl.x_pu; digits = 4), 13), lpad(tcsc_ctrl.converged, 12), lpad(tcsc_ctrl.at_limit, 11))

sssc_net = build_facts_loop("tour_facts_sssc")
sssc_ctrl = addSeriesReactanceControl!(sssc_net; fromBus = "A", toBus = "M2", p_target_mw = 35.0, v_inj_max_pu = 0.01)
run_control!(sssc_net)
println("  SSSC, V_inj,max 0.01 pu      ", lpad(round(sssc_ctrl.achieved_p_mw; digits = 2), 12), lpad(round(sssc_ctrl.x_pu; digits = 4), 13), lpad(sssc_ctrl.converged, 12), lpad(sssc_ctrl.at_limit, 11))
println("SSSC at this loading:")
println("  line reactance x_base [pu], model:        ", sssc_ctrl.x_base_pu)
println("  live window of x [pu], computed:          ", round(sssc_ctrl.x_min_pu; digits = 4), " .. ", round(sssc_ctrl.x_max_pu; digits = 4))
println("  injected series voltage [pu], computed:   ", round(abs(sssc_ctrl.x_pu - sssc_ctrl.x_base_pu) * sssc_ctrl.i_pu; digits = 4), " (limit 0.01)")

# The TCSC reaches 35 MW (x goes from 0.20 to about 0.07 pu). The SSSC stops at
# its voltage limit near 28.6 MW, its window is only $\pm 0.033$ pu here.
#
# **Example 4.4: in range, with the generic element view.** With a large rating
# the STATCOM behaves like the plain Q controller. `controllableElements` lists
# all registered devices with target, status and the range at the solved point
# (for the STATCOM $\pm V \cdot S_{max}$):

## uses: build_sag_corridor (warm-up cell)
ok_net = build_sag_corridor("tour_facts_inrange"; with_machine = true)
addMachineVoltageControl!(ok_net; bus = "Mid", target_bus = "Load", target_vm_pu = 0.95, s_max_mva = 200.0)
run_control!(ok_net)
for e in controllableElements(ok_net)
  println(e.device, " on ", e.element, ": actuator ", e.actuator, ", live range [", round(e.actuator_min; digits = 2), ", ", round(e.actuator_max; digits = 2), "] (+/- V * S_max at the solved point), status = ", e.status)
end
println("Bus Load, voltage Vm [pu]:")
println("  target of the STATCOM:            0.95 (deadband +/- 0.001, the default)")
println("  computed with control:            ", round(get_bus_vm_pu(ok_net, "Load"); digits = 4))

# **Example 4.5: a UPFC in one call.** A UPFC is an SSSC (line flow) and a
# STATCOM (bus voltage) on one DC link. In this simple model the series voltage
# is in quadrature with the current, so no active power crosses the DC link.
# The loop of Example 4.3 with the shunt converter at M2:

## uses: build_facts_loop (warm-up cell)
upfc_net = build_facts_loop("tour_facts_upfc")
addProsumer!(net = upfc_net, busName = "M2", type = "GENERATOR", p = 0.0, q = 0.0)
upfc = addUpfcControl!(upfc_net; fromBus = "A", toBus = "M2", shunt_bus = "M2", target_bus = "B", target_vm_pu = 0.99, p_target_mw = 35.0, v_inj_max_pu = 0.08, s_max_mva = 40.0)
run_control!(upfc_net)
println("UPFC ", upfc.name, ":")
println("  series side, line A->M2, active power P [MW]:   target 35.0, computed ", round(upfc.series.achieved_p_mw; digits = 2), ", converged = ", upfc.series.converged)
println("  shunt side, bus B, voltage Vm [pu]:             target 0.99, computed ", round(upfc.shunt.achieved_vm_pu; digits = 4), ", at_limit = ", upfc.shunt.at_limit)
println("  shunt converter at M2, Q delivered [MVAr]:      limit ", round(upfc.shunt.qmax_mvar; digits = 2), " (V * S_max, S_max 40 MVA), computed ", round(upfc.shunt.q_mvar; digits = 2))
for e in controllableElements(upfc_net)
  println("  row: ", e.device, " (", e.actuator, "), at_limit = ", e.at_limit)
end

# Two rows in the result, one per converter. The series side reaches 35 MW, the
# 40 MVA of the shunt side are not enough for 0.99 pu at bus B.
#
# **Example 4.6: the full UPFC.** Here the series voltage has any phase. Its
# part in phase with the current carries active power `P_se`, which the shunt
# converter takes from the network (`P_sh = -P_se`). That gives independent
# targets for P and Q on the line. The shunt has to be at the sending bus:
#
# ```text
#    S (slack) --- I ==[UPFC series]== J --- L (load)
#                  |                            S ------------- L
#            shunt converter at I               (parallel path)
# ```

## uses: build_facts_mesh (warm-up cell)
full_net = build_facts_mesh("tour_facts_upfc_full")
full = addUpfcControl!(full_net; model = :full, fromBus = "I", toBus = "J", shunt_bus = "I",
                       p_target_mw = 40.0, q_target_mvar = 10.0, q_shunt_mvar = 0.0,
                       v_inj_max_pu = 0.30, s_max_mva = 120.0,
                       deadband_p_mw = 1e-2, deadband_q_mvar = 1e-2, max_outer_iters = 80)
etime_full = @elapsed result_full = run_control!(full_net; control_config = ControlConfig(max_outer_iterations = 80))
u = full.upfc
println("FULL UPFC on line I->J:")
println("  line I->J, active power P [MW]:                 target 40.0, computed ", round(u.achieved_p_mw; digits = 2))
println("  line I->J, reactive power Q [MVAr]:             target 10.0, computed ", round(u.achieved_q_mvar; digits = 2))
println("  series voltage V_se, magnitude [pu]:            ", round(abs(u.v_se_pu); digits = 4), " (limit 0.30)")
println("  series voltage V_se, angle [deg]:               ", round(rad2deg(angle(u.v_se_pu)); digits = 1), " (network reference, slack S at 0)")
println("  series converter active power P_se [MW]:        ", round(u.p_se_mw; digits = 3), " (into the line)")
println("  DC link, P_se + P_sh [MW]:                      ", round(u.p_se_mw + u.p_sh_mw; digits = 4), " (residual ", round(u.dc_residual_mw; digits = 4), ")")

# The result tables have a "UPFC Control Summary" block:

## uses: etime_full, full_net, result_full (Example 4.6)
(@isdefined(etime_full) && @isdefined(full_net) && @isdefined(result_full)) || error("Run Example 4.6 first: it sets up etime_full, full_net, result_full.")
calcNetLosses!(full_net)
printACPFlowResults(full_net, etime_full, result_full.last_pf_iterations, 1e-8)

# With the series voltage forced to quadrature, `P_se` is zero as in
# Example 4.5:

## uses: build_facts_mesh (warm-up cell)
quad_net = build_facts_mesh("tour_facts_upfc_quad")
quad = addUpfcControl!(quad_net; model = :full, series_phase = :quadrature, fromBus = "I", toBus = "J",
                       shunt_bus = "I", p_target_mw = 40.0, q_target_mvar = 0.0, q_shunt_mvar = 0.0,
                       v_inj_max_pu = 0.30, s_max_mva = 120.0, deadband_p_mw = 1e-2, max_outer_iters = 80)
run_control!(quad_net; control_config = ControlConfig(max_outer_iterations = 80))
println("quadrature-forced UPFC, series converter active power P_se [MW], computed: ", round(quad.upfc.p_se_mw; digits = 4), " (zero: no phase-shifter DOF)")

# The line of the full model holds P and Q at once. The shunt side runs on a
# fixed Q setpoint, and the model converges for moderate flow targets. The
# [FACTS Devices](https://welthulk.github.io/Sparlectra.jl/facts/) page lists
# the limits of both models.
#
# In a configuration file the devices are entries under `control.controllers`
# (types `machine_voltage`, `series_reactance`, `upfc`), see
# [Control Framework](https://welthulk.github.io/Sparlectra.jl/control_framework/).
# There is a script, `examples/others/exp_facts_limit_modes.jl`, and a
# [TCSC notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_series_compensation.ipynb).
#
# ## Chapter 5: N-1 contingency analysis
#
# An N-1 batch takes out one branch after the other and solves again, starting
# from the solved base case. The base net is not changed. A case that fails is
# a row in the result, not an exception.
#
# **Example 5.1: an N-1 batch with a stranded spur.** The 7-bus ring of the basic
# tour (Example 1.1 there) plus a spur of two buses at B4:
#
# ```text
#  (7-bus ring) B4 ------ B8 ------ B9
#                        6 MW      4 MW
# ```
#
# Without the line B4-B8 the two buses have load but no generator. They go
# dead, and the rest is solved.

## uses: build_ring7 (warm-up cell)
net_n1 = build_ring7("tour_n1")
addBus!(net = net_n1, busName = "B8", vn_kV = 110.0)
addBus!(net = net_n1, busName = "B9", vn_kV = 110.0)
addPIModelACLine!(net = net_n1, fromBus = "B4", toBus = "B8", r_pu = 0.02, x_pu = 0.10, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net_n1, fromBus = "B8", toBus = "B9", r_pu = 0.02, x_pu = 0.10, b_pu = 0.0, status = 1)
addProsumer!(net = net_n1, busName = "B8", type = "LOAD", p = 6.0, q = 2.0)
addProsumer!(net = net_n1, busName = "B9", type = "LOAD", p = 4.0, q = 1.0)
ok_n1, msg_n1 = validate!(net = net_n1)
ok_n1 || error("N-1 net invalid: $msg_n1")

cases = generateN1Branches(net_n1)
println(length(cases), " single-branch outage cases")
results = runContingencies!(net_n1, cases; vm_min_pu = 0.95, vm_max_pu = 1.05)
printContingencyResults(results)

# Check in the table:
#
# - `B_ACL_110_4_8` converged, but its note reads
#   `islanded: buses B8, B9 cut off, 10.0 MW load disconnected`.
# - `V-viol` counts the buses outside the band. The outage of B1-B2 pulls the
#   ring down to 0.86 pu.
# - Few iterations per case because of the warm start.
#
# The rows are plain data. The worst three by voltage, and a CSV export:

## uses: results (Example 5.1)
@isdefined(results) || error("Run Example 5.1 first: it sets up results.")
ranked = sort([r for r in results if r.converged]; by = r -> r.min_vm_pu)
println("worst three outages, lowest bus voltage after the outage, computed (band 0.95..1.05 pu):")
println("  outage             Vmin [pu]   buses outside the band")
for r in ranked[1:3]
  println("  ", rpad(r.name, 16), lpad(round(r.min_vm_pu; digits = 4), 11), lpad(length(r.voltage_violations), 25))
end
csv_n1 = joinpath(mktempdir(), "n1_results.csv")
writeContingencyResultsCSV(csv_n1, results)
println("CSV export: ", csv_n1, ", file size ", filesize(csv_n1), " bytes")

# `rescue_ladder = [:warm, :flat]` gives a failed case one more try from a flat
# start. `generateN1Branches(net; include_transformers = false)` takes only
# lines. Parallel circuits are named `name#branchIdx`. See
# [N-1 Contingency Analysis](https://welthulk.github.io/Sparlectra.jl/contingency/).
#
# ## Part II: Beyond
#
# ## Chapter 6: using your cores
#
# Island solves, fault sweeps and N-1 batches run on Julia threads
# (`runtime.parallel.*`, on by default). The number of threads is fixed at
# start: `julia --threads=auto` takes all cores.

println("this session runs on ", Threads.nthreads(), " Julia thread(s)")

# **Example 6.1: a fault sweep, serial vs parallel.** Eight rings of 500 buses,
# a fault at every bus. Both runs must give the same numbers.
#
# ```text
#  (grid k)
#    Pk_B1 ---- Pk_B2 ---- ... ---- Pk_B500
#      |                               |
#      +-------------------------------+     k = 1..8 independent rings
# ```

net_par = Net(name = "tour_parallel", baseMVA = 100.0)
for k in 1:8
  bus = i -> "P$(k)_B$(i)"
  for i in 1:500
    addBus!(net = net_par, busName = bus(i), vn_kV = 110.0)
  end
  addExternalGrid!(net = net_par, busName = bus(1), vm_pu = 1.0, sk_max_MVA = 2000.0 + 100.0 * k, sk_min_MVA = 1500.0, rx_max = 0.1, internal_impedance = false)
  for i in 1:500
    addPIModelACLine!(net = net_par, fromBus = bus(i), toBus = bus(i == 500 ? 1 : i + 1), r_pu = 0.001, x_pu = 0.004, b_pu = 0.0, status = 1)
  end
end
validate!(net = net_par)

runShortCircuit!(net_par; case = :max, parallel_enabled = false)      ## warm both paths
runShortCircuit!(net_par; case = :max, parallel_min_work_items = 2)
t_ser = @elapsed sc_ser = runShortCircuit!(net_par; case = :max, parallel_enabled = false)
t_par = @elapsed sc_par = runShortCircuit!(net_par; case = :max, parallel_min_work_items = 2)
println("fault sweep over ", length(sc_ser.rows), " buses, wall time [ms]:")
println("  serial:                           ", round(t_ser * 1000; digits = 1))
println("  parallel:                         ", round(t_par * 1000; digits = 1))
println("  speed-up serial / parallel [-]:   ", round(t_ser / t_par; digits = 2))
println("result rows identical: ", isequal(sc_ser.rows, sc_par.rows))

# A notebook kernel has one thread unless `JULIA_NUM_THREADS` is set. Then both
# calls run the same serial code and the times differ only by noise. For a real
# comparison run `julia --threads=auto --project=.
# examples/run_parallel_suite.jl`: islands, this sweep with 8000 buses and the
# N-1 batch of case1354pegase.


# ## Where to go next
#
# - [Workshop tour, basic](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
# - [Slack types and short circuit](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb)
# - [Distributed slack](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_distributed_slack.ipynb)
# - [Transformer taps](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_transformers.ipynb)
# - [State estimation](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb)
# - [Feature Matrix](https://welthulk.github.io/Sparlectra.jl/feature_matrix/)
