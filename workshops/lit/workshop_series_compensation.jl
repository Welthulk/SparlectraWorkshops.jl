# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_series_compensation.jl                         #src
# purpose: Literate.jl source of the series-compensation (TCSC) workshop      #src
#          notebook and its Documenter page: why a series reactance steers    #src
#          flow, and how the SeriesReactanceControl outer-loop controller     #src
#          moves a loop-network flow split onto a branch target. Regenerate   #src
#          the committed outputs with                                         #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # FACTS flow control: from the TCSC to the UPFC
#
# > **Level: Expert**, goes with the FACTS chapter of the advanced tour.
#
# In a meshed network parallel paths share the flow by their reactances. A TCSC
# (thyristor controlled series capacitor) changes the reactance of one line and
# so the flow on it. Here the `SeriesReactanceControl` controller brings a line
# to a flow target in a small loop network. The second half does the same with a
# UPFC, which controls P and Q of a line at the same time.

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
using Printf

## the network builders of the examples, defined here so that any example
## runs on its own after this cell:
##   build_loop()        two parallel corridors A to B (Examples 1 to 4)
##   build_upfc_mesh()   small mesh with a parallel S->L path (Example 5)
function build_loop()
  net = Net(name = "tcsc_workshop", baseMVA = 100.0)
  for b in ("A", "M1", "M2", "B")
    addBus!(net = net, busName = b, vn_kV = 110.0)
  end
  addProsumer!(net = net, busName = "A", type = "EXTERNALNETWORKINJECTION", referencePri = "A", vm_pu = 1.0, va_deg = 0.0)
  addProsumer!(net = net, busName = "B", type = "ENERGYCONSUMER", p = 80.0, q = 20.0)
  addPIModelACLine!(net = net, fromBus = "A", toBus = "M1", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "M1", toBus = "B", r_pu = 0.01, x_pu = 0.10, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "A", toBus = "M2", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  addPIModelACLine!(net = net, fromBus = "M2", toBus = "B", r_pu = 0.02, x_pu = 0.20, b_pu = 0.0, status = 1)
  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end

function build_upfc_mesh()
  m = Net(name = "upfc_mesh", baseMVA = 100.0)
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
## workshops/lit/warmup/workshop_series_compensation.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_series_compensation"))
warmup()

# ## Why a series reactance steers flow
#
# The admittance matrix of a branch (see
# [Branch Model](https://welthulk.github.io/Sparlectra.jl/branchmodel/)):
#
# ```math
# Y_{br} = \begin{bmatrix}
#   \frac{1}{\tau^2}\left(y_{ser} + \frac{y_{shunt}}{2}\right) &
#   -y_{ser}\,\frac{1}{\tau e^{-j\phi}} \\
#   -y_{ser}\,\frac{1}{\tau e^{j\phi}} &
#   y_{ser} + \frac{y_{shunt}}{2}
# \end{bmatrix},
# \qquad y_{ser} = \frac{1}{R + jX},
# ```
#
# with $\tau = 1$ and $\phi = 0$ for lines. The TCSC only changes $X$. For a
# lossless line
#
# ```math
# P_{12} = \frac{V_1 V_2}{X}\,\sin(\delta_1 - \delta_2)
# ```
#
# so a smaller $X$ carries more power at the same angle.

# ## A loop network with two corridors
#
# **Example 1: the natural flow split.** 80 MW flow from `A` to `B` over two
# corridors. Corridor 2 has twice the reactance and carries one third.
#
# ```text
#          +---- M1 ----+      corridor 1: x = 0.10 per line
#          |            |
#    A ----+            +---- B (load 80 MW)
#  (slack) |            |
#          +---- M2 ----+      corridor 2: x = 0.20 per line (TCSC on A-M2 from Example 2)
# ```

## uses: build_loop (warm-up cell)
net = build_loop()
run_sparlectra(net = net)
println("natural split, active power flow at the sending end [MW]:")
@printf("  corridor 1, line A->M1:  %.2f\n", get_branch_p_from_to_mw(net, "A", "M1"))
@printf("  corridor 2, line A->M2:  %.2f\n", get_branch_p_from_to_mw(net, "A", "M2"))

# ## Attach the TCSC and steer the split
#
# **Example 2: a flow target.** `addSeriesReactanceControl!` puts the controller
# on the line `A` to `M2` with a target of 35 MW. After each solve the outer loop
# changes `x_pu` by a secant step until the flow is within the deadband (0.5 MW
# by default). The first step is a small probe, because the sign of $dP/dX$
# depends on the network.

## uses: net (Example 1)
@isdefined(net) || error("Run Example 1 first: it sets up net.")
ctrl = addSeriesReactanceControl!(net; fromBus = "A", toBus = "M2", p_target_mw = 35.0, x_min_pu = 0.02, x_max_pu = 0.30)
x_before = ctrl.x_pu
res = run_sparlectra(net = net)
println("line A->M2 with TCSC:")
@printf("  active power flow, target [MW]:      %.2f\n", ctrl.p_target_mw)
@printf("  active power flow, achieved [MW]:    %.2f\n", get_branch_p_from_to_mw(net, "A", "M2"))
@printf("  series reactance x, before [pu]:     %.4f\n", x_before)
@printf("  series reactance x, after [pu]:      %.4f\n", ctrl.x_pu)
println("  controller status:                   ", ctrl.status)

# All outer controllers report their actuator, range, quantity and target in the
# same form:

## uses: net (Example 1, Example 2)
@isdefined(net) || error("Run Example 1, Example 2 first: they set up net.")
cr = latest_control_result(net)
println("outer control loop: status ", cr.status, ", outer iterations: ", cr.outer_iterations, ", power-flow solves: ", cr.powerflow_solves)
for row in cr.controllers
  println("controller row ", row.controller_name, ":")
  @printf("  active power flow, target / achieved [MW]:  %.2f / %.2f\n", row.p_target_mw, row.achieved_p_mw)
  @printf("  series reactance x, final [pu]:             %.4f\n", row.x_pu)
end
for e in controllableElements(net)
  println("element ", e.element, ", ", e.device, ":")
  @printf("  actuator %s, range [pu]:             %.2f .. %.2f\n", e.actuator, e.actuator_min, e.actuator_max)
  @printf("  controlled quantity %s at %s, target [MW]: %.2f\n", e.quantity, e.target, e.target_value)
end

# In the result tables the line `A` to `M2` has `Ctrl = TCSC` with target and
# status. The new reactance is in the Series Reactance Control Summary.

## uses: net (Example 1, Example 2); res (Example 2)
@isdefined(net) || error("Run Example 1, Example 2 first: they set up net.")
@isdefined(res) || error("Run Example 2 first: it sets up res.")
calcNetLosses!(net)
printACPFlowResults(net, res.elapsed_s, res.iterations, 1e-8)

# ## A target out of reach
#
# **Example 3: 70 MW on the same line.** The reactance stops at the lower end of
# `[0.02, 0.30]` and the controller reports `at_limit`.
# The power flow itself is valid.

## uses: build_loop (warm-up cell)
net2 = build_loop()
ctrl2 = addSeriesReactanceControl!(net2; fromBus = "A", toBus = "M2", p_target_mw = 70.0, x_min_pu = 0.02, x_max_pu = 0.30)
res2 = run_sparlectra(net = net2)
println("line A->M2 with TCSC, target out of reach:")
@printf("  active power flow, target [MW]:      %.2f\n", ctrl2.p_target_mw)
@printf("  active power flow, achieved [MW]:    %.2f\n", get_branch_p_from_to_mw(net2, "A", "M2"))
@printf("  series reactance x, after [pu]:      %.4f (lower range end %.2f)\n", ctrl2.x_pu, ctrl2.x_min_pu)
println("  at_limit / converged:                ", ctrl2.at_limit, " / ", ctrl2.converged)

# In the tables the status of the line is `at_limit_not_converged`:

## uses: net2, res2 (Example 3)
(@isdefined(net2) && @isdefined(res2)) || error("Run Example 3 first: it sets up net2, res2.")
calcNetLosses!(net2)
printACPFlowResults(net2, res2.elapsed_s, res2.iterations, 1e-8)

# ## From series reactance to the UPFC
#
# The voltage of a TCSC is in quadrature with the line current, so it exchanges
# no active power. A UPFC (unified power flow controller) adds a shunt converter
# at one line end and couples both through a DC link. The series voltage can then
# have any phase, and the line can hold a P and a Q target at once.
#
# ```text
#    bus i (from)      series converter        bus j (to)
#      V_i o----+---[ + V_se - ]---[ line ]---o  V_j
#               |                                 controlled flow ->
#         [ shunt conv ]  P_sh = -P_se (DC balance) + Q_sh
#               |
#              === DC link ===   (couples the two converters)
# ```
#
# **Example 4: the quadrature model (SSSC + STATCOM).** With `P_se = 0` the UPFC
# is an SSSC on the branch plus a STATCOM at the bus. `addUpfcControl!` adds both
# as one device (`model = :quadrature`, the default). The network is the loop of
# Example 1 with a machine at `M2` for the shunt converter:

## uses: build_loop (warm-up cell)
netu = build_loop()
addProsumer!(net = netu, busName = "M2", type = "GENERATOR", p = 0.0, q = 0.0)
upfc = addUpfcControl!(netu; fromBus = "A", toBus = "M2", shunt_bus = "M2",
                       target_bus = "B", target_vm_pu = 0.99, p_target_mw = 35.0,
                       v_inj_max_pu = 0.08, s_max_mva = 40.0)
t_u = @elapsed (cr_u = run_control!(netu))
println("quadrature UPFC: two converter rows for one device:")
for row in controllableElements(netu)
  println("  ", row.device, ": actuator ", row.actuator, ", at_limit = ", row.at_limit)
end

# The tables show the two parts separately, the series side as TCSC/SSSC and the
# shunt side as machine (STATCOM):

## uses: cr_u, netu, t_u (Example 4)
(@isdefined(cr_u) && @isdefined(netu) && @isdefined(t_u)) || error("Run Example 4 first: it sets up cr_u, netu, t_u.")
calcNetLosses!(netu)
printACPFlowResults(netu, t_u, cr_u.last_pf_iterations, 1e-8)

# The series side reaches 35 MW within the deadband. The shunt side runs into its
# 40 MVA current limit and holds `B` at about 0.972 pu instead of 0.99 pu. This
# model controls one line quantity and the shunt voltage, not P and Q
# independently.
#
# **Example 5: the full model, independent P and Q.** With `model = :full` the
# series voltage can have any phase. The shunt must be at the sending bus, and
# the parallel path `S->L` gives the flow somewhere to go:
#
# ```text
#    S (slack) --- I ==[UPFC series]== J --- L (load)
#                  |                            S ------------- L
#            shunt converter at I               (parallel path)
# ```

## uses: build_upfc_mesh (warm-up cell)
netf = build_upfc_mesh()
full = addUpfcControl!(netf; model = :full, fromBus = "I", toBus = "J", shunt_bus = "I",
                       p_target_mw = 40.0, q_target_mvar = 10.0, q_shunt_mvar = 0.0,
                       v_inj_max_pu = 0.30, s_max_mva = 120.0,
                       deadband_p_mw = 1e-2, deadband_q_mvar = 1e-2, max_outer_iters = 80)
t_f = @elapsed (cr_f = run_control!(netf; control_config = ControlConfig(max_outer_iterations = 80)))
f = full.upfc
println("full UPFC on line I->J:")
@printf("  line active power P, target / achieved [MW]:      %.2f / %.2f\n", f.p_target_mw, f.achieved_p_mw)
@printf("  line reactive power Q, target / achieved [MVAr]:  %.2f / %.2f\n", f.q_target_mvar, f.achieved_q_mvar)
@printf("  series voltage |V_se|, final [pu]:                %.4f\n", abs(f.v_se_pu))
@printf("  series converter active power P_se, final [MW]:   %.3f\n", f.p_se_mw)
@printf("  DC-link residual |P_se + P_sh|, solved state [MW]: %.4f\n", f.dc_residual_mw)

# The UPFC Control Summary has the targets, the series voltage and the DC-link
# residual:

## uses: cr_f, netf, t_f (Example 5)
(@isdefined(cr_f) && @isdefined(netf) && @isdefined(t_f)) || error("Run Example 5 first: it sets up cr_f, netf, t_f.")
calcNetLosses!(netf)
printACPFlowResults(netf, t_f, cr_f.last_pf_iterations, 1e-8)

# With the phase forced to quadrature `P_se` goes to zero, as in Example 4:

## uses: build_upfc_mesh (warm-up cell)
netfq = build_upfc_mesh()
fq = addUpfcControl!(netfq; model = :full, series_phase = :quadrature, fromBus = "I", toBus = "J",
                     shunt_bus = "I", p_target_mw = 40.0, q_target_mvar = 0.0, q_shunt_mvar = 0.0,
                     v_inj_max_pu = 0.30, s_max_mva = 120.0, deadband_p_mw = 1e-2, max_outer_iters = 80)
run_control!(netfq; control_config = ControlConfig(max_outer_iterations = 80))
println("UPFC on line I->J, series phase forced to quadrature:")
println("  series converter active power P_se, final [MW]:   ", fq.upfc.p_se_mw)

# `P_se` is the active power over the DC link. It makes independent P and Q
# possible.
#
# Limits of the full model: the shunt has a fixed Q setpoint and does not control
# a voltage, and only feasible, moderate targets converge. The full list is on
# the FACTS page.
#
# ## Where to go next
#
# - [FACTS Devices](https://welthulk.github.io/Sparlectra.jl/facts/): all devices
#   and their limits
# - [Series Compensation (TCSC)](https://welthulk.github.io/Sparlectra.jl/series_compensation/):
#   theory and the resonance guard
# - [Control Framework](https://welthulk.github.io/Sparlectra.jl/control_framework/)
# - [Workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
