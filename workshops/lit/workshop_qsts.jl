# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_qsts.jl                                        #src
# purpose: Literate.jl source of the QSTS workshop notebook and its           #src
#          Documenter page: the shipped example series sp_case14_day         #src
#          (96 steps of 15 minutes) in mode A (snapshots) and mode B         #src
#          (sequential with the tap and bank controllers of                  #src
#          sp_case14_day.control.yaml), the switch qsts.mode, the accessors  #src
#          qstsValues, qstsSwitching and qstsMetrics, one chart, and what    #src
#          differs between the modes. Every printed number sits next to an   #src
#          @assert, and the test suite RUNS this file, so the notebook       #src
#          cannot drift silently. Regenerate the committed outputs with      #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # QSTS: a day on sp_case14 in two modes
#
# > **Level: Advanced**, after the OLTC chapter of the basic tour.
#
# A quasi-static time series (QSTS) solves one power flow per step. Mode A
# (`snapshots`) solves every step on its own. Mode B (`sequential`) solves them in
# order and keeps the tap and bank positions from step to step. Here the same day
# on `sp_case14` runs in both modes.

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

# ## Warm-up and the example series
#
# Run this cell first, then any chapter. `warmup()` compiles everything once and
# takes a while.
#
# The series has 96 steps of 15 minutes. Each step is a list of changes to the
# base case: the eight loads follow a daily shape, the two machines other than
# the reference follow the load. From 14:00 to 15:45 the line
# `Ostheim_Neuwiese_1` (id 26) is out. Taps and shunt are not in the series.

using Sparlectra
using Sparlectra.Batch
using Printf

## the shipped series and the controller file next to it
data = joinpath(dirname(dirname(pathof(Sparlectra))), "data", "qsts")
series = read_scf_series(joinpath(data, "sp_case14_day.qsts.zip"))
control_file = joinpath(data, "sp_case14_day.control.yaml")
println("series ", series.name, ": ", length(series.steps), " steps of ", Int(series.step_minutes), " min (", series.steps[1].label, " to ", series.steps[end].label, "), ", sum(length, series.ops), " patch operations")
outage = only(filter(op -> op.op === :status, series.ops[57]))
println("step 57 (", series.steps[57].label, "), status operation: ", outage.target, " ", outage.id, " status set to ", outage.value, " (0 = out of service)")
@assert length(series.steps) == 96 && series.step_minutes == 15.0           #src
@assert sum(length, series.ops) == 968                                      #src
@assert [k for k in eachindex(series.ops) if any(op -> op.op === :status, series.ops[k])] == collect(57:64)  #src

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_qsts.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_qsts"))
warmup()

# ## 1. The switch `qsts.mode`
#
# The default is `off`, and `runQsts` refuses to run. The other values are
# `snapshots` (mode A) and `sequential` (mode B).

## uses: series (warm-up cell)
println("default qsts.mode: ", SparlectraConfig().qsts.mode)
refusal = try
    runQsts(series; config = SparlectraConfig())
    "ran"
catch err
    err isa ArgumentError || rethrow()
    sprint(showerror, err)
end
println(refusal)
@assert SparlectraConfig().qsts.mode === :off                               #src
@assert occursin("qsts.mode is off", refusal)                               #src

# ## 2. Mode A: every step on its own
#
# Every step starts from the base solution on a fresh copy of the network, so the
# steps can run in parallel. No controller runs unless
# `qsts.snapshot_controls = true`.
#
# `qstsValues(result, element_id, quantity)` returns one quantity over all steps,
# `NaN` where there is none. The ids are those of the case file: bus 8 is
# `Moorau_20`, bus 14 `Wehrden_20`, branch 26 the line that is out in the
# afternoon. An empty id selects a quantity of the step.

## uses: series (warm-up cell)
config_a = SparlectraConfig(Dict{String,Any}("qsts" => Dict{String,Any}("mode" => "snapshots")))
plain = redirect_stdout(() -> runQsts(series; config = config_a), devnull)
labels = [s.label for s in plain.steps]
vm_moorau = qstsValues(plain, "8", "vm_pu")
vm_wehrden = qstsValues(plain, "14", "vm_pu")
line_out = findall(isnan, qstsValues(plain, "26", "p_from_mw"))
println("mode A: ", count(s -> s.status === :solved, plain.steps), " of ", length(plain.steps), " steps solved, controller status ", join(unique(s.control_status for s in plain.steps), ", "))
println("branch 26 Ostheim_Neuwiese_1, P at the from side: no value from ", labels[first(line_out)], " to ", labels[last(line_out)], " (out of service)")
println("bus voltage Vm [pu] over the day, mode A without controllers (power flow result):")
println("  bus                 lowest   highest   steps below 0.99 pu")
for (name, vm) in (("Moorau_20 (bus 8)", vm_moorau), ("Wehrden_20 (bus 14)", vm_wehrden))
    @printf("  %-19s %6.4f   %6.4f    %2d\n", name, minimum(vm), maximum(vm), count(<(0.99), vm))
end
println("  Moorau_20 below 0.99 pu from ", labels[findfirst(<(0.99), vm_moorau)], " to ", labels[findlast(<(0.99), vm_moorau)])
@assert all(s -> s.status === :solved && s.control_status === :none, plain.steps)  #src
@assert line_out == collect(57:64)                                          #src
@assert findall(<(0.99), vm_moorau) == collect(73:83)                       #src
@assert count(<(0.99), vm_wehrden) == 67 && maximum(vm_wehrden) < 1.0       #src

# Without control `Moorau_20` is below 0.99 pu in the evening (18:00 to 20:30),
# and `Wehrden_20` is below 1.0 pu all day.

# ## 3. Mode B: the day in order with controllers
#
# The controllers are in `sp_case14_day.control.yaml`:
#
# - `30#OLTC`, the tap of `Moorau_110_20`: 1.0 pu at `Moorau_20`, deadband
#   0.01 pu, `tap_min: 1.0`.
# - `31#OLTC`, the tap of `Wehrden_110_20`: 1.0 pu at `Wehrden_20`.
# - `8#MSC`, the shunt at `Moorau_20` as a bank of 2.5 MVAr blocks: 1.01 pu,
#   deadband 0.02 pu, `priority: 1`, so it acts after the Moorau tap.
#
# `position` is the tap step (0 at ratio 1.0) or the number of blocks.

## uses: control_file, series (warm-up cell)
config_b = load_sparlectra_config(control_file; reload = true, overrides = Dict("qsts" => Dict("mode" => "sequential")))
day = redirect_stdout(() -> runQsts(series; config = config_b), devnull)
println("mode B: ", count(s -> s.status === :solved, day.steps), " of ", length(day.steps), " steps solved")
println("controller position, mode B (OLTC: tap step, 0 at ratio 1.0; MSC: blocks in service):")
println("  controller  name               at 00:00   changed to")
for (id, name) in zip(day.elements.controller_ids, day.elements.controller_names)
    position = qstsValues(day, id, "position")
    changes = [k for k in 2:length(position) if position[k] != position[k - 1]]
    println("  ", rpad(id, 12), rpad(name, 19), lpad(Int(position[1]), 8), "   ", join([string(Int(position[k]), " at ", day.steps[k].label) for k in changes], ", "))
end
@assert day.mode === :sequential && all(s -> s.status === :solved, day.steps)  #src
@assert day.elements.controller_ids == ["30#OLTC", "31#OLTC", "8#MSC"]      #src
@assert qstsValues(day, "30#OLTC", "position") == vcat(fill(0.0, 3), fill(1.0, 23), fill(0.0, 62), fill(1.0, 8))  #src
@assert qstsValues(day, "31#OLTC", "position") == vcat(fill(0.0, 25), fill(-1.0, 7), fill(-2.0, 64))  #src
@assert qstsValues(day, "8#MSC", "bs_mvar") == vcat(fill(0.0, 72), fill(2.5, 24))  #src

# The Moorau tap goes up at 00:45, back to its limit 1.0 at 06:30 and up again at
# 22:00. The Wehrden tap goes two steps down in the morning and stays there. At
# 18:00 the Moorau tap is at its limit and the voltage falls below 0.99 pu, so
# the bank switches in one block. It stays in, because the voltage then stays
# inside the band of the bank.
#
# `qstsSwitching` lists every change with old and new position. `qstsMetrics`
# counts them, finds hunting (up, down, up within `qsts.hunting_window` steps)
# and sums the loss energy.

## uses: day (3. Mode B: the day in order with controllers)
@isdefined(day) || error("Run the section \"3. Mode B: the day in order with controllers\" first: it sets up day.")
sw = qstsSwitching(day)
println("switching list, mode B:")
println("  time   controller  position old -> new   trigger")
for i in eachindex(sw.step)
    println("  ", rpad(day.steps[sw.step[i]].label, 7), rpad(sw.element_id[i], 12), lpad(sw.old[i], 12), " -> ", rpad(sw.new[i], 6), sw.trigger[i])
end
metrics = qstsMetrics(day)
metric(id, name) = metrics.value[only(i for i in eachindex(metrics.metric) if metrics.element_id[i] == id && metrics.metric[i] == name)]
println("metrics, mode B:")
println("  switching operations, all controllers:     ", Int(metric("", "switch_count_total")))
println("  hunting patterns, all controllers:         ", Int(metric("", "n_hunting_total")))
@printf("  loss energy of the day [MWh]:              %.2f\n", metric("", "loss_energy_mwh"))
println("  30#OLTC Moorau, steps at the tap limit:    ", Int(metric("30#OLTC", "steps_at_limit")), " of ", length(day.steps))
@assert sw.step == [4, 26, 27, 33, 73, 89] && all(==("control"), sw.trigger)  #src
@assert metric("", "switch_count_total") == 6 && metric("", "n_hunting_total") == 0  #src
@assert metric("", "loss_energy_mwh") ≈ sum(qstsValues(day, "", "total_p_loss_mw")) / 4  #src
@assert round(metric("", "loss_energy_mwh"); digits = 2) == 21.91           #src
@assert metric("30#OLTC", "steps_at_limit") == 65                           #src

# Six moves in 96 steps, no hunting.

# ## 4. One chart
#
# `qstsChart` draws one quantity as SVG, the band dashed. Here `Wehrden_20` with
# the deadband of its tap controller. The field `svg` has the text for a file.

## uses: day (3. Mode B: the day in order with controllers)
@isdefined(day) || error("Run the section \"3. Mode B: the day in order with controllers\" first: it sets up day.")
chart = qstsChart(day, "14", "vm_pu"; band = (0.99, 1.01))
println("Wehrden_20 (bus 14), Vm [pu], mode B (power flow result):")
@printf("  lowest of the day:                 %.4f\n", minimum(chart.values))
@printf("  highest of the day:                %.4f\n", maximum(chart.values))
@printf("  band of 31#OLTC (dashed):          %.2f to %.2f\n", chart.band...)
@assert count(!isnan, chart.values) == 96 && chart.band == (0.99, 1.01)     #src
@assert all(v -> 0.99 <= v <= 1.01, chart.values)                           #src
chart

# In mode A the same bus was below 0.99 pu in 67 steps. Here it stays inside the
# band.

# ## 5. What differs between the modes
#
# With `qsts.snapshot_controls = true` mode A runs the controllers too, but every
# step starts again from the taps and the bank of the case file.

## uses: control_file, series (warm-up cell); day (3. Mode B: the day in order with controllers)
@isdefined(day) || error("Run the section \"3. Mode B: the day in order with controllers\" first: it sets up day.")
config_ac = load_sparlectra_config(control_file; reload = true, overrides = Dict("qsts" => Dict("mode" => "snapshots", "snapshot_controls" => true)))
each = redirect_stdout(() -> runQsts(series; config = config_ac), devnull)
step_changes(v) = count(k -> v[k] != v[k - 1], 2:length(v))
println("step 1 (", day.steps[1].label, "), all bus values equal in mode A and mode B: ", isequal(each.bus_values[:, :, 1], day.bus_values[:, :, 1]))
println("                                                 mode A    mode B")
println("tap ratio changes between consecutive steps:")
for (id, name) in (("30", "Moorau_110_20 (30)"), ("31", "Wehrden_110_20 (31)"))
    @printf("  %-45s %6d    %6d\n", name, step_changes(qstsValues(each, id, "tap_ratio")), step_changes(qstsValues(day, id, "tap_ratio")))
end
k = 22
println(day.steps[k].label, ", power flow result:")
@printf("  %-45s %6.4f    %6.4f\n", "tap ratio Moorau_110_20 (30) [pu]", qstsValues(each, "30", "tap_ratio")[k], qstsValues(day, "30", "tap_ratio")[k])
@printf("  %-45s %6.4f    %6.4f\n", "Vm Moorau_20 (bus 8) [pu]", qstsValues(each, "8", "vm_pu")[k], qstsValues(day, "8", "vm_pu")[k])
k = 84
println(day.steps[k].label, ", power flow result:")
@printf("  %-45s %6.4f    %6.4f\n", "Vm Moorau_20 (bus 8) [pu]", qstsValues(each, "8", "vm_pu")[k], qstsValues(day, "8", "vm_pu")[k])
@printf("  %-45s %6s    %6.1f\n", "bank 8#MSC in service [MVAr]", "n/a", qstsValues(day, "8#MSC", "bs_mvar")[k])
println("whole day:")
@printf("  %-45s %6d    %6d\n", "Newton iterations, sum over 96 steps", sum(s.iterations for s in each.steps), sum(s.iterations for s in day.steps))
@printf("  %-45s %6d    %6d\n", "switching rows", length(each.switching), length(day.switching))
@printf("  %-45s %6d    %6d\n", "metric rows", length(each.metrics), length(day.metrics))
@assert isequal(each.bus_values[:, :, 1], day.bus_values[:, :, 1]) && isequal(each.branch_values[:, :, 1], day.branch_values[:, :, 1])  #src
@assert step_changes(qstsValues(each, "30", "tap_ratio")) == 2 && step_changes(qstsValues(day, "30", "tap_ratio")) == 3  #src
@assert step_changes(qstsValues(each, "31", "tap_ratio")) == 10 && step_changes(qstsValues(day, "31", "tap_ratio")) == 2  #src
@assert (qstsValues(each, "30", "tap_ratio")[22], qstsValues(day, "30", "tap_ratio")[22]) == (1.0, 1.0125)  #src
@assert all(v -> 0.99 <= v <= 1.01, (qstsValues(each, "8", "vm_pu")[22], qstsValues(day, "8", "vm_pu")[22]))  #src
@assert 0.99 <= qstsValues(each, "8", "vm_pu")[84] < 1.0 && qstsValues(day, "8", "vm_pu")[84] > 1.0  #src
@assert sum(s.iterations for s in each.steps) > 2 * sum(s.iterations for s in day.steps)  #src
@assert isempty(each.switching) && isempty(each.metrics)                    #src

# Step 1 is the same, both start from the base solution. After that:
#
# - At 05:15 the Moorau tap is at 1.0 in mode A and at 1.0125 in mode B. Both
#   are inside the deadband, so neither moves.
# - The Wehrden tap changes ten times in mode A and twice in mode B. Mode A
#   searches the position from the case file in every step.
# - At 20:45 the bank is off in mode A, 0.991 pu is inside its band. In mode B
#   the block is still in from 18:00. Mode A reports no controller values (n/a).
# - Mode A needs more than twice the Newton iterations.
#
# | | Mode A, `snapshots` | Mode B, `sequential` |
# |---|---|---|
# | steps | independent, parallel | in order; several series in parallel |
# | controllers | off, or each step from the base case (`qsts.snapshot_controls`) | the `control` section, taps and banks carried |
# | start of a step | base solution | the step before |
# | results | values per step | values, switching list, metrics |
# | use | the set points of the source system per step | controller behaviour over a day |

# ## 6. The result files
#
# `writeQstsResults` writes the values, the steps, the elements and a manifest.
# Mode B adds the switching list and the metrics.

## uses: day (3. Mode B: the day in order with controllers); plain (2. Mode A: every step on its own)
@isdefined(day) || error("Run the section \"3. Mode B: the day in order with controllers\" first: it sets up day.")
@isdefined(plain) || error("Run the section \"2. Mode A: every step on its own\" first: it sets up plain.")
## format="technical" fixes comma and decimal point; the default follows the regional settings
files_a = writeQstsResults(mktempdir(), plain; format = "technical")
files_b = writeQstsResults(mktempdir(), day; format = "technical")
println("mode A: ", join(basename.(files_a), ", "))
println("mode B: ", join(basename.(files_b), ", "))
@assert basename.(files_a) == ["qsts_values.csv", "qsts_steps.csv", "qsts_elements.csv", "qsts_manifest.json"]  #src
@assert setdiff(basename.(files_b), basename.(files_a)) == ["qsts_switching.csv", "qsts_metrics.csv"]  #src

# ## Where to go from here
#
# - [QSTS: Snapshot Series](https://welthulk.github.io/Sparlectra.jl/qsts/):
#   series format, result quantities, configuration keys.
# - `examples/others/exp_scf_series.jl` runs the same day as a script.
# - The button **QSTS** in the Web UI runs a series file and draws the charts.
