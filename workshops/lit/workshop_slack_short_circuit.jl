# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_slack_short_circuit.jl                         #src
# purpose: Literate.jl source of the slack-representations and short-circuit  #src
#          workshop notebook and its Documenter page. Deep dive on the       #src
#          tour's slack chapter; regenerate the committed outputs with        #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Slack types and short-circuit currents
#
# > **Level: Advanced**, goes with chapter 3 of the basic tour.
#
# One grid connection modeled in three ways, then its short-circuit currents by
# IEC 60909-0:
#
# 1. **Ideal slack**: the bus holds voltage and angle.
# 2. **Non-ideal source**: the reference voltage is behind the feeder impedance
#    $Z_Q = U_n^2 / S_k''$, so the voltage at the bus drops under load.
# 3. **Distributed slack**: the generators share the active imbalance by
#    participation factors. This is a steady-state rule, not a model of the
#    frequency control.
#
# Theory: [Slack Bus and External Grid Sources](https://welthulk.github.io/Sparlectra.jl/slack_vs_source/)
# and [Short-Circuit Compendium](https://welthulk.github.io/Sparlectra.jl/short_circuit/).
#
# ```text
#  (grid connection)
#    B1 ---- B2 ---- B3 ---- B4
#    |       |       |       |
#    B8 ---- B7 ---- B6 ---- B5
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

# ## Warm-up and shared helpers
#
# Run this cell first, then any scenario. `warmup()` compiles everything once and
# takes a while.

using Sparlectra
using Printf

## solve helper used by every scenario (25 iterations, tolerance 1e-8)
function solve!(net; kwargs...)
  etime = @elapsed begin
    ite, erg = runpf!(net, 25, 1e-8, 0; kwargs...)
  end
  erg == 0 || error("Power flow did not converge (status = $erg)")
  calcNetLosses!(net)
  return etime, ite
end

## the network builder of all scenarios, defined here so that any
## scenario runs on its own after this cell:
##   build_grid(mode)       8-bus ring with the grid connection at B1
##                          (Examples 1 to 4; :slack or :source)
function build_grid(mode::Symbol)
  net = Net(name = "workshop_eg8_$(mode)", baseMVA = 100.0)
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

  addExternalGrid!(
    net = net,
    busName = "B1",
    vm_pu = 1.02,
    sk_max_MVA = 2000.0,
    sk_min_MVA = 1500.0,
    rx_max = 0.1,
    internal_impedance = (mode === :source),
  )

  ok, msg = validate!(net = net)
  ok || error("Network validation failed: $msg")
  return net
end

## compile every path the scenarios use once; the warm-up code is in
## workshops/lit/warmup/workshop_slack_short_circuit.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_slack_short_circuit"))
warmup()

# ## The study network
#
# A 110 kV ring with two chords, generators at `B3` (60 MW) and `B6` (40 MW) and
# 160 MW of load. The missing 60 MW come from the grid connection at `B1`.
#
# `addExternalGrid!` adds the connection as slack or, with
# `internal_impedance = true`, as non-ideal source. It also stores the
# short-circuit power ($S_{k,\mathrm{max}}'' = 2000$ MVA,
# $S_{k,\mathrm{min}}'' = 1500$ MVA).

# ## Scenario 1: ideal slack
#
# **Example 1: the ideal slack.** `B1` holds 1.02 pu at 0° and takes whatever is
# missing.

## uses: build_grid, solve! (warm-up cell)
net_slack = build_grid(:slack)
etime, ite = solve!(net_slack)
printACPFlowResults(net_slack, etime, ite, 1e-8)

# The `SLACK` row imports the 60 MW plus the losses.

# ## Scenario 2: non-ideal external-grid source
#
# **Example 2: the non-ideal external-grid source.** The reference voltage moves
# to a hidden bus `B1__extgrid_int` behind the feeder impedance
# $z_{pu} = \mathrm{baseMVA} / S_k'' = 100/2000 = 0.05$ with $R/X = 0.1$.

## uses: build_grid, solve! (warm-up cell)
net_source = build_grid(:source)
etime, ite = solve!(net_source)
printACPFlowResults(net_source, etime, ite, 1e-8)

# `B1` (first row) is a `PQ` bus with about 1.009 pu and -1.6°. The setpoint of
# 1.02 pu is at the hidden bus in the last row, type `SOURCE`. The difference is
# the voltage drop of the import over the feeder impedance. A larger $S_k''$
# makes it smaller.

# ## Scenario 3: distributed slack
#
# **Example 3: the distributed slack.** The solver gets one more unknown,
# `lambda_P`, and each generator takes `alpha * lambda_P`. With `:pg_weighted` the
# weights follow the scheduled output: α = 0.6 for `B3` and 0.4 for `B6`. The
# reference bus keeps the angle and the reactive balance.

## uses: build_grid, solve! (warm-up cell)
net_dist = build_grid(:slack)
etime, ite = solve!(net_dist; distributed_slack_enabled = true, distributed_slack_p_mode = :pg_weighted)
printACPFlowResults(net_dist, etime, ite, 1e-8)

# See the columns **`dSl alpha`** and **`Pg eff MW`**: `B3` takes 0.6 of the
# 61.5 MW and goes from 60 to 96.9 MW, `B6` from 40 to 64.6 MW. `Pg` is still the
# schedule. `B1` imports no active power.
#
# ## The three scenarios side by side
#
# The losses differ because the flows differ. In Example 2 the feeder impedance
# has losses too. A negative Q loss means the line charging is larger than what
# the flows consume.

## uses: net_dist (Example 3); net_slack (Example 1); net_source (Example 2)
@isdefined(net_dist) || error("Run Example 3 first: it sets up net_dist.")
@isdefined(net_slack) || error("Run Example 1 first: it sets up net_slack.")
@isdefined(net_source) || error("Run Example 2 first: it sets up net_source.")
println("solved state per grid-connection model:")
println(rpad("  scenario", 22), lpad("Vm at B1 [pu]", 14), lpad("total P losses [MW]", 21), lpad("total Q losses [MVAr]", 23), "   balanced by")
for (label, net, by) in (
  ("ideal slack", net_slack, "slack bus B1"),
  ("non-ideal source", net_source, "hidden source bus"),
  ("distributed slack", net_dist, "B3 (α=0.6) + B6 (α=0.4)"),
)
  pl, ql = getTotalLosses(net = net)
  println(rpad("  " * label, 22), lpad(@sprintf("%.4f", get_bus_vm_pu(net, "B1")), 14), lpad(@sprintf("%.3f", pl), 21), lpad(@sprintf("%.3f", ql), 23), "   ", by)
end

# ## Short-circuit currents (IEC 60909-0)
#
# **Example 4: the IEC 60909-0 short-circuit sweep.** `runShortCircuit!` computes
# the initial current $I_k''$, the power $S_k''$ and the peak current $i_p$ for a
# fault at each bus. Only sources with short-circuit data count, here the feeder
# at `B1`. The two generators have none, so near them the real currents would be
# higher.

## uses: net_slack (Example 1)
@isdefined(net_slack) || error("Run Example 1 first: it sets up net_slack.")
sc_max = runShortCircuit!(net_slack; case = :max)
printShortCircuitResult(sc_max)

# The minimum case uses $S_{k,\mathrm{min}}'' = 1500$ MVA and the lower voltage
# factor $c_\mathrm{min}$:

## uses: net_slack (Example 1, Example 4)
@isdefined(net_slack) || error("Run Example 1, Example 4 first: they set up net_slack.")
sc_min = runShortCircuit!(net_slack; case = :min)
printShortCircuitResult(sc_min)

# At `B1` the short-circuit power is that of the feeder (2000 and 1500 MVA). It
# falls with the distance; `B4` has less than a third of the current of `B1`.
#
# ## Where to go next
#
# - [Workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
# - [Slack Bus and External Grid Sources](https://welthulk.github.io/Sparlectra.jl/slack_vs_source/)
# - [Distributed slack notebook](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_distributed_slack.ipynb):
#   all weight modes
# - [Short-Circuit Compendium](https://welthulk.github.io/Sparlectra.jl/short_circuit/)
# - `examples/powerflow/exp_external_grid_comparison.jl`: the comparison as a
#   script
