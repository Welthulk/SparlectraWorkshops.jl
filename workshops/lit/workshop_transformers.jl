# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_transformers.jl                                #src
# purpose: Literate.jl source of the transformer-taps workshop notebook and   #src
#          its Documenter page: ratio taps (OLTC) vs phase taps (PST /        #src
#          Schraegregler), the tap-changer device math                        #src
#          (calcRatioTapCorrection, calcPhaseTapAngleRatio), the             #src
#          phase-tap outer control loop, and the 3WT star equivalent with a   #src
#          tap on one leg. Consolidates exp_3wt_phase_taps.jl and             #src
#          exp_pst_reactance_coupling.jl into one notebook. Regenerate the    #src
#          committed outputs with                                             #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Transformer taps: moving voltage, moving power
#
# > **Level: Advanced**, goes with chapter 4 of the basic tour.
#
# A transformer has two adjustable values, the ratio $\tau$ and the phase shift
# $\varphi$. The ratio tap (OLTC) changes the voltage, the phase tap (PST, in
# German Schrägregler) the active power. The notebook shows both, then a
# controller for the phase tap and a three-winding transformer with a tap on one
# leg.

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
using Printf

## solve helper: converged power flow or an error
function solve!(net)
  ite, erg = runpf!(net, 50, 1e-9, 0)
  erg == 0 || error("Power flow did not converge (status = $erg)")
  calcNetLosses!(net)
  return ite
end

bus_vm(net, bus) = round(get_bus_vm_pu(net, bus); digits = 4)

## the network builders of the chapters, defined here so that any chapter
## runs on its own after this cell:
##   feeder(ratio)             380/110 kV feeder behind an OLTC (Example 1)
##   pst_loop(ratio, shift)    PST in parallel with a line (Example 2)
##   build_3wt(; oltc_step)    3WT star equivalent, tap on the HV leg (Example 4)
function feeder(ratio)
  net = Net(name = "oltc_feeder", baseMVA = 100.0)
  addBus!(net = net, busName = "S", vn_kV = 380.0)
  addBus!(net = net, busName = "A", vn_kV = 380.0)
  addBus!(net = net, busName = "B", vn_kV = 110.0)
  addProsumer!(net = net, busName = "S", type = "EXTERNALNETWORKINJECTION", referencePri = "S", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "B", type = "ENERGYCONSUMER", p = 60.0, q = 20.0)
  addPIModelACLine!(net = net, fromBus = "S", toBus = "A", r_pu = 0.01, x_pu = 0.06, b_pu = 0.0, status = 1)
  addPIModelTrafo!(net = net, fromBus = "A", toBus = "B", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, ratio = ratio, shift_deg = 0.0, status = 1)
  validate!(net = net)
  solve!(net)
  return net
end

function pst_loop(ratio, shift_deg)
  net = Net(name = "pst_loop", baseMVA = 100.0)
  for b in ("S", "M", "L")
    addBus!(net = net, busName = b, vn_kV = 110.0)
  end
  addProsumer!(net = net, busName = "S", type = "EXTERNALNETWORKINJECTION", referencePri = "S", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "L", type = "ENERGYCONSUMER", p = 70.0, q = 20.0)
  addPIModelTrafo!(net = net, fromBus = "S", toBus = "M", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, ratio = ratio, shift_deg = shift_deg, status = 1)
  addPIModelACLine!(net = net, fromBus = "S", toBus = "M", r_pu = 0.03, x_pu = 0.20, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "M", toBus = "L", r_pu = 0.02, x_pu = 0.12, b_pu = 0.0, status = 1)
  validate!(net = net)
  solve!(net)
  return net
end

function build_3wt(; oltc_step::Int)
  net = Net(name = "3wt_demo", baseMVA = 1000.0)
  addBus!(net = net, busName = "B1", vn_kV = 380.0)
  addBus!(net = net, busName = "B2", vn_kV = 380.0)
  addBus!(net = net, busName = "B3", vn_kV = 110.0)
  addBus!(net = net, busName = "B4", vn_kV = 20.0)
  addBus!(net = net, busName = "B5", vn_kV = 110.0)
  addProsumer!(net = net, busName = "B1", type = "EXTERNALNETWORKINJECTION", vm_pu = 1.0, va_deg = 0.0, referencePri = "B1")
  addPIModelACLine!(net = net, fromBus = "B1", toBus = "B2", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  ## the star equivalent by hand: AUX bus plus three 2WT legs; the OLTC
  ## ratio (device formula) is applied to the HV leg only
  taps = PowerTransformerTaps(Vn_kV = 380.0, step = oltc_step, lowStep = -9, highStep = 9, neutralStep = 0, voltageIncrement_kV = 3.8)
  addBus!(net = net, busName = "AUX", vn_kV = 380.0, isAux = true)
  add2WTPIModelTrafo!(net = net, fromBus = "AUX", toBus = "B2", side = 1, r = 0.20, x = 4.00, b = 0.0, status = 1, ratedU = 380.0, ratedS = 1000.0, ratio = calcRatioTapCorrection(taps), shift_deg = 0.0)
  add2WTPIModelTrafo!(net = net, fromBus = "AUX", toBus = "B3", side = 1, r = 0.30, x = 6.00, b = 0.0, status = 1, ratedU = 380.0, ratedS = 500.0, ratio = 1.0, shift_deg = 0.0)
  add2WTPIModelTrafo!(net = net, fromBus = "AUX", toBus = "B4", side = 1, r = 0.40, x = 10.00, b = 0.0, status = 1, ratedU = 380.0, ratedS = 200.0, ratio = 1.0, shift_deg = 0.0)
  addPIModelACLine!(net = net, fromBus = "B3", toBus = "B5", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  addProsumer!(net = net, busName = "B5", type = "ENERGYCONSUMER", p = 80.0, q = 30.0)
  addShunt!(net = net, busName = "B4", pShunt = 0.0, qShunt = 5.0)
  validate!(net = net)
  solve!(net)
  return net
end

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_transformers.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_transformers"))
warmup()

# ## Two taps, two jobs
#
# The admittance matrix of a transformer (see
# [Branch Model](https://welthulk.github.io/Sparlectra.jl/branchmodel/)):
#
# ```math
# Y_{br} = \begin{bmatrix}
#   \frac{1}{\tau^2}\left(y_{ser} + \frac{y_{shunt}}{2}\right) &
#   -y_{ser}\,\frac{1}{\tau e^{-j\varphi}} \\
#   -y_{ser}\,\frac{1}{\tau e^{j\varphi}} &
#   y_{ser} + \frac{y_{shunt}}{2}
# \end{bmatrix}
# ```
#
# The ratio $\tau$ scales the voltage. $\varphi$ shifts the angle, and
# $P \sim \sin(\delta_1 - \delta_2)$. `calcRatioTapCorrection` and
# `calcPhaseTapAngleRatio` compute both values from the tap position.
#
# ## Chapter 1: the ratio tap (OLTC) moves voltage
#
# **Example 1: the ratio tap moves voltage.** A 380/110 kV transformer feeds
# 60 MW. The OLTC has positions -9 to +9 with 3.8 kV each, 1 percent of 380 kV.
#
# ```text
#   S (slack, 380 kV) --- line --- A ==OLTC== B (110 kV, load 60 MW)
# ```

## uses: bus_vm, feeder (warm-up cell)
println("OLTC A-B: ratio tau from the device formula, voltage at load bus B from the power flow")
println("  tap step   tau [pu]   Vm(B) [pu]")
for step in (-5, 0, 5)
  taps = PowerTransformerTaps(Vn_kV = 380.0, step = step, lowStep = -9, highStep = 9, neutralStep = 0, voltageIncrement_kV = 3.8)
  tau = calcRatioTapCorrection(taps)
  net = feeder(tau)
  @printf("  %8d   %8.4f   %10.4f\n", step, tau, bus_vm(net, "B"))
end

# Five steps change tau by 5 percent and the load voltage by about the same in
# the other direction. A controller that does this for a voltage target is in
# chapter 4 of the
# [workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb).
#
# ## Chapter 2: the phase tap (PST) moves power
#
# **Example 2: the phase tap moves power.** A PST in parallel with a line:
#
# ```text
#        +=== PST (tau, phi) ===+
#   S ---|                      |--- M --- line --- L (load 70 MW)
#        +------- line ---------+
# ```
#
# An asymmetrical PST adds its voltage at a winding angle, here 60 degrees, so
# each step changes the angle and slightly the ratio.

## uses: pst_loop (warm-up cell)
pst = step -> PhaseTapChangerModel(kind = :asymmetrical, step = step, lowStep = -8, highStep = 8, neutralStep = 0, voltage_step_increment = 0.0125, winding_connection_angle_deg = 60.0)
println("PST S-M: phi and tau from the device formula, active power S->M from the power flow (load at L: 70 MW)")
println("  tap step   phi [deg]   tau [pu]   P PST [MW]   P line [MW]")
for step in (-6, 0, 6)
  tap = calcPhaseTapAngleRatio(pst(step))
  net = pst_loop(tap.effective_ratio, tap.effective_shift_deg)
  ## branch 2 is the line S-M in parallel to the PST (branch 1)
  @printf("  %8d   %9.2f   %8.4f   %10.1f   %11.1f\n", step, tap.effective_shift_deg + 0.0, tap.effective_ratio, get_branch_p_from_to_mw(net, "S", "M"), net.branchVec[2].fBranchFlow.pFlow)
end

# At neutral the transformer carries more, it has the lower reactance. Six steps
# move about 25 MW from one path to the other, the sum stays 70 MW plus losses.
# At step 6 the PST carries more than the load and the line carries a few MW back
# from M to S (negative P).
#
# With `:symmetrical` tau stays at 1.0. A quadrature booster is `:asymmetrical`
# with 90 degrees; its ratio drops slightly below 1.0 away from neutral.
#
# ## Chapter 3: the PST under control
#
# **Example 3: a power target.** The network of Example 2 with 1.02 pu at the
# source. `addPowerTransformerControl!` with `control_phase = true` moves the tap
# until the active power is at the target. The reactance of a real PST changes
# with the angle. With `x_min` and `x_max` in the `PhaseTapChangerModel` the
# branch gets the new reactance $X(\alpha)$ at every step:

net = Net(name = "pst_ctrl", baseMVA = 100.0)
for b in ("S", "M", "L")
  addBus!(net = net, busName = b, vn_kV = 110.0)
end
addProsumer!(net = net, busName = "S", type = "EXTERNALNETWORKINJECTION", referencePri = "S", vm_pu = 1.02, va_deg = 0.0)
addProsumer!(net = net, busName = "L", type = "ENERGYCONSUMER", p = 70.0, q = 20.0)
addPIModelTrafo!(net = net, fromBus = "S", toBus = "M", r_pu = 0.01, x_pu = 0.08, b_pu = 0.0, ratio = 1.0, shift_deg = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "S", toBus = "M", r_pu = 0.03, x_pu = 0.20, b_pu = 0.0, status = 1)
addPIModelACLine!(net = net, fromBus = "M", toBus = "L", r_pu = 0.02, x_pu = 0.12, b_pu = 0.01, status = 1)
tbr = getNetBranch(net = net, fromBus = "S", toBus = "M")
tbr.has_phase_tap = true
tbr.phase_min_deg = -10.0
tbr.phase_max_deg = 10.0
tbr.phase_step_deg = 0.5
## the device characteristic: X grows from x_min at neutral to x_max at
## the range end
net.trafos[1].side1.phase_taps = Sparlectra.PhaseTapChangerModel(kind = :symmetrical, step = 0, lowStep = -10, highStep = 10, neutralStep = 0, voltage_step_increment = 0.01, x_min = 0.08, x_max = 0.16)

run_sparlectra(net = net)
p0 = get_branch_p_from_to_mw(net, "S", "M")
addPowerTransformerControl!(net; trafo = string(tbr.branchIdx), mode = :branch_active_power, target_branch = ("S", "M"), p_target_mw = p0 - 8.0, control_ratio = false, control_phase = true, deadband_p_mw = 4.0)
run_sparlectra(net = net)
println("PST S-M, active power S->M [MW]:")
@printf("  before control (neutral):        %6.1f\n", p0)
@printf("  target of the controller:        %6.1f   (deadband +-4.0)\n", p0 - 8.0)
@printf("  after control (power flow):      %6.1f\n", get_branch_p_from_to_mw(net, "S", "M"))
println("PST S-M, settled tap:")
@printf("  phase shift phi [deg]:           %6.1f\n", tbr.phase_shift_deg)
@printf("  series reactance x [pu]:         %6.4f   (from X(alpha); import value 0.08)\n", tbr.x_pu)

# The reactance ends above 0.08 pu because the tap left neutral. Without the
# model the controller would work with the wrong, fixed reactance.
# `exp_pst_reactance_coupling.jl` in the repository compares both.
#
# ## Chapter 4: the three-winding transformer
#
# **Example 4: the three-winding transformer.** A 3WT is solved as a star: an
# auxiliary bus and three two-winding legs. A tap changer sits on one winding, so
# it goes to one leg.
#
# ```text
#   B1 (slack) ---- B2 (380 kV, HV) ==leg 1==+
#                                            |
#   B5 (load) ----- B3 (110 kV, MV) ==leg 2==+ AUX (star point)
#                                            |
#                   B4 ( 20 kV, LV) ==leg 3==+
#
#   ----  AC line    ==leg==  2WT leg of the star equivalent
#   B5 carries the 80 MW load, B4 a 5 MVAr shunt
# ```

## uses: build_3wt, bus_vm (warm-up cell)
println("3WT, OLTC on the HV leg, voltage Vm [pu] from the power flow:")
println("  tap step   B3 (110 kV)   B4 (20 kV)")
for step in (0, 5)
  net3wt = build_3wt(oltc_step = step)
  @printf("  %8d   %11.4f   %10.4f\n", step, bus_vm(net3wt, "B3"), bus_vm(net3wt, "B4"))
end

# The tap is on the HV leg, so both outputs change by about 5 percent for five
# steps. A tap on the MV leg would only move B3. A positive step raises the
# voltage here, unlike in Example 1: the leg runs from AUX to B2, so the ratio is
# on the side of the star point.
#
# The network builder does not yet use the tap objects of `create3WTWindings!`,
# so the ratio is computed and set on the leg by hand. `exp_3wt_phase_taps.jl` in
# the repository also has the phase taps on a 3WT.
#
# ## Where to go next
#
# - [Control Framework](https://welthulk.github.io/Sparlectra.jl/control_framework/)
# - [Branch Model](https://welthulk.github.io/Sparlectra.jl/branchmodel/)
# - [Workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb),
#   chapter 4
