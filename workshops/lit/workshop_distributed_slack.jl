# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_distributed_slack.jl                           #src
# purpose: Literate.jl source of the distributed-slack workshop notebook and  #src
#          its Documenter page: why a single slack bus is a modeling          #src
#          artifact, how the participation weights (p_mode) are determined,   #src
#          how they are normalized, and what happens when no valid            #src
#          participant exists. Regenerate the committed outputs with          #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Distributed slack: who covers the imbalance?
#
# > **Level: Advanced**, after the slack chapters of the basic tour.
#
# A classical power flow gives the whole active imbalance and the losses to one
# reference bus. With a distributed slack several generators share it:
# $\Delta P_i = \alpha_i \, \lambda$ with $\sum_i \alpha_i = 1$, where the
# imbalance $\lambda$ is an extra state of the solver. This is a steady-state
# rule, not a model of the control.
#
# The weights $\alpha_i$ can come from different data. This notebook runs the same
# case with each of them.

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
#
# The case is a MATPOWER file with 70 MW of load and 50 MW of scheduled
# generation. The 21st generator column is the participation factor APF, 0.75 for
# G2 and 0.25 for G3. The schedule is 30:20, so the modes give different shares.

using Sparlectra
using SparlectraAdapters   # the MATPOWER, CGMES and PowSyBl formats (a package of its own since Sparlectra 2.0.0)
using Printf

function write_demo_case(dir)
  path = joinpath(dir, "case4_distributed_slack.m")
  write(path, """
  function mpc = case4_distributed_slack
  mpc.version = '2';
  mpc.baseMVA = 100;
  mpc.bus = [
  1 3 0 0 0 0 1 1.00 0 110 1 1.1 0.9;
  2 2 0 0 0 0 1 1.01 0 110 1 1.1 0.9;
  3 2 0 0 0 0 1 1.00 0 110 1 1.1 0.9;
  4 1 70 20 0 0 1 1.00 0 110 1 1.1 0.9;
  ];
  mpc.gen = [
  1 0 0 300 -300 1.00 100 1 250 -250 0 0 0 0 0 0 0 0 0 0 0;
  2 30 0 50 -50 1.01 100 1 100 0 0 0 0 0 0 0 0 0 0 0 0.75;
  3 20 0 50 -50 1.00 100 1 100 0 0 0 0 0 0 0 0 0 0 0 0.25;
  ];
  mpc.branch = [
  1 2 0.01 0.08 0.02 0 0 0 0 0 1 -360 360;
  2 3 0.02 0.10 0.02 0 0 0 0 0 1 -360 360;
  3 4 0.01 0.06 0.02 0 0 0 0 0 1 -360 360;
  1 4 0.03 0.12 0.02 0 0 0 0 0 1 -360 360;
  ];
  """)
  return path
end
case_path = write_demo_case(mktempdir())

## the helpers of the chapters, defined here so that any chapter runs on
## its own after this cell:
##   write_demo_case(dir)         writes the study case (case_path below)
##   load_case()                  fresh import of the study case (every example)
##   print_beyond_schedule(net)   extra active power per bus (every example)
##   print_participation(net)     participation table (Examples 2 to 5)

## fresh import for every run (each run mutates the net in place)
load_case() = createNetFromMatPowerFile(filename = case_path)

## the interesting quantity per run: which bus delivers how much active
## power BEYOND its schedule (uses two solver internals, fine for a demo)
function print_beyond_schedule(net)
  Y = Sparlectra.createYBUS(net = net, sparse = true, printYBUS = false)
  V = [n._vm_pu * cis(deg2rad(n._va_deg)) for n in net.nodeVec]
  extra = (real.(Sparlectra.calc_injections(Y, V)) .- real.(Sparlectra.buildComplexSVec(net))) .* net.baseMVA
  println("  active power delivered beyond schedule, solved state [MW]:")
  for (i, n) in enumerate(net.nodeVec)
    abs(extra[i]) < 0.005 && continue
    @printf("    B%s: %+.2f\n", Sparlectra.getCompName(n.comp), extra[i])
  end
end

## participation table from the solver status (bus, alpha, delta P)
function print_participation(net)
  st = Sparlectra.rectangular_pf_status(net)
  @printf("  imbalance lambda, solved [MW]: %.2f (mode %s, %d participant bus(es))\n", st.distributed_slack_lambda_p_mw, st.distributed_slack_mode, st.distributed_slack_participants)
  println("    bus   weight alpha [-]   share alpha * lambda [MW]   Pg scheduled [MW]")
  for row in st.distributed_slack_participation
    @printf("    B%-3s  %5.3f              %6.2f                      %5.1f\n", row.bus, row.alpha, row.dp_mw, row.pg_mw)
  end
end

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_distributed_slack.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_distributed_slack"))
warmup()

# ## The study case
#
# ```text
#   G1 (slack)              G2 (PV, Pg 30 MW, APF 0.75)
#    |                       |
#    B1 ------- line ------- B2
#    |                       |
#   line                    line
#    |                       |
#    B4 ------- line ------- B3
#    |                       |
#  load 70 MW               G3 (PV, Pg 20 MW, APF 0.25)
# ```
#
# The missing 20 MW plus the losses are the imbalance $\lambda$.
#
# ## Chapter 1: the classical single slack
#
# **Example 1: the classical single slack.** The PV buses deliver their schedule,
# the slack everything else.

## uses: load_case, print_beyond_schedule (warm-up cell)
net = load_case()
runpf!(net, 30, 1e-8, 0)
println("classical single slack:")
print_beyond_schedule(net)

# G1 delivers 20 MW plus the losses. In a large network that can be hundreds of
# MW at one bus, and the flows around it are wrong.
#
# ## Chapter 2: pg_weighted, share by schedule (the default)
#
# **Example 2: share by schedule.** `:pg_weighted` takes the scheduled Pg of the
# generators at REF and PV buses, here 30 and 20, so $\alpha = 0.6 / 0.4$.

## uses: load_case, print_beyond_schedule, print_participation (warm-up cell)
net = load_case()
runpf!(net, 30, 1e-8, 0; distributed_slack_enabled = true, distributed_slack_p_mode = :pg_weighted)
println("pg_weighted, raw weights = scheduled Pg of B2 : B3 = 30 : 20 MW:")
print_participation(net)
print_beyond_schedule(net)

# ## Chapter 3: imported, share by declared participation factors
#
# **Example 3: share by declared participation factors.** MATPOWER has them in
# the column `APF`, CGMES in `normalPF`. Both are imported into
# `ProSumer.participationFactor`, and `:imported` uses them. The shares are 0.75
# and 0.25:

## uses: load_case, print_beyond_schedule, print_participation (warm-up cell)
net = load_case()
runpf!(net, 30, 1e-8, 0; distributed_slack_enabled = true, distributed_slack_p_mode = :imported)
println("imported, raw weights = MATPOWER APF of B2 : B3 = 0.75 : 0.25:")
print_participation(net)
print_beyond_schedule(net)

# ## Chapter 4: headroom_weighted, share by free capacity
#
# **Example 4: share by free capacity.** `:headroom_weighted` uses
# `max(maxP - Pg, 0)`, here 250 : 70 : 80. The slack generator takes part too. In
# Examples 2 and 3 it was dropped, because its Pg is 0 and it has no APF. G3 now
# takes more than G2, since it has more reserve. `:pmax_weighted` shares by
# installed size.

## uses: load_case, print_beyond_schedule, print_participation (warm-up cell)
net = load_case()
runpf!(net, 30, 1e-8, 0; distributed_slack_enabled = true, distributed_slack_p_mode = :headroom_weighted)
println("headroom_weighted, raw weights = maxP - Pg of B1 : B2 : B3 = 250 : 70 : 80 MW:")
print_participation(net)
print_beyond_schedule(net)

# ## Chapter 5: explicit, you decide
#
# **Example 5: explicit weights.** `:explicit` takes a table with bus names or
# indices (`power_flow.distributed_slack.weights` or the keyword below). The
# weights need not sum to one. Here bus 2 gets everything:

## uses: load_case, print_beyond_schedule, print_participation (warm-up cell)
net = load_case()
runpf!(net, 30, 1e-8, 0; distributed_slack_enabled = true, distributed_slack_p_mode = :explicit, distributed_slack_weights = Dict("2" => 1.0))
println("explicit, weight 1.0 on B2, none elsewhere:")
print_participation(net)
print_beyond_schedule(net)

# ## The rules behind the weights, in one place
#
# For each synchronous island:
#
# - Only generators at REF or PV buses take part. Fixed PQ injections (HVDC
#   stand-ins, boundary equivalents) do not.
# - A generator with a missing, zero, negative, NaN or Inf weight is dropped. The
#   result counts the dropped ones.
# - With `distributed_slack_respect_p_limits = true` (default) a generator
#   outside its P limits gives a warning and is counted
#   (`distributed_slack_p_limit_violations`). It is not clamped and nothing is
#   redistributed, so check the limits in the results.
#
# ## No valid participant
#
# **Example 6: no valid participant.** `:imported` on a case without APF drops
# every generator. By default (`distributed_slack_fallback = :error`) that is an
# error. With `:ref_only` the solver warns and uses the single slack:

## uses: load_case, print_beyond_schedule (warm-up cell)
no_apf = load_case()
for ps in no_apf.prosumpsVec        ## strip the imported factors
  ps.participationFactor = nothing
end
runpf!(no_apf, 30, 1e-8, 0; distributed_slack_enabled = true, distributed_slack_p_mode = :imported, distributed_slack_fallback = :ref_only)
println("fallback ref_only: solved classically, the slack absorbs everything again")
print_beyond_schedule(no_apf)

# The error message names the island, the mode and the number of dropped
# generators.
#
# In a configuration file the settings are under `power_flow.distributed_slack.*`
# (`enabled`, `p_mode`, `fallback`, `weights`, `respect_p_limits`). Distributed
# slack and the non-ideal external-grid source cannot be used together.
#
# ## Where to go next
#
# - [Slack types and short circuit](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb)
# - [Solver documentation](https://welthulk.github.io/Sparlectra.jl/solver/)
# - [Workshop tour](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
