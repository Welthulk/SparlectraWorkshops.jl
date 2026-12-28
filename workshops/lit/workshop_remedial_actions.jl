# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_remedial_actions.jl                            #src
# purpose: Literate.jl source of the remedial actions workshop notebook and   #src
#          its Documenter page: one action after one outage, a list of        #src
#          actions over a whole N-1, the trials behind the choice, redispatch #src
#          between two units, and the actions in the case file. Every printed #src
#          number sits next to an @assert, and the test suite RUNS this file. #src
#          Regenerate the committed outputs with                              #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Remedial actions: what to do after an outage
#
# > **Level: Intermediate**, after the scenarios workshop.
#
# An N-1 run says which outages hurt. The next question is what the control
# centre can do about them. Here you give Sparlectra a list of actions, it
# tries them and names the smallest one that helps.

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

# ## Warm-up and the study cases
#
# Run this cell first. `warmup()` compiles everything once and takes a while.
#
# The cases ship with Sparlectra: `sp_case5` with five buses, `sp_case60`, and
# `sp_case118` in section 6. Lines and transformers are found by name, loads
# and units by the name of their bus.

using Sparlectra
using Sparlectra.Batch
using Printf

function open_case(name)
  case = read_scf_json(joinpath(pkgdir(Sparlectra), "data", "scf", name * ".scf.json"))
  return (case = case, net = build_net(case), index = ScenarioIndex(case))
end
small = open_case("sp_case5")
large = open_case("sp_case60")

bus_name(c, node) = c.case.sparlectra.extra[string(node)]["name"]
load_at(c, bus) = only(l.id for l in c.case.data.sym_load if bus_name(c, l.node) == bus)
unit_at(c, bus) = only(g.id for g in c.case.data.sym_gen if bus_name(c, g.node) == bus)
outage_of(c, line) = Scenario(name = line, ops = [PatchOp(op = :status, target = :branch, id = component_id(c.index, line), value = 0.0)])
## the island messages of the solver would fill the page
try_actions(c, outages, actions) = redirect_stdout(() -> runRemedialActions(c.net, outages; index = c.index, actions = actions), devnull)

import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_remedial_actions"))
warmup()

# ## 1. One outage, one action
#
# In `sp_case5` two lines feed Lindhof, from Steinau and through Borntal. When
# Sandau_Borntal is out, everything comes over Steinau_Lindhof, which is rated
# at 30 MVA. Does it help to take off half the load at 20 kV?

## uses: load_at, outage_of, small, try_actions (warm-up cell)
half = RemedialAction("half the load at Lindhof_20", [PatchOp(op = :scale, target = :load, id = load_at(small, "Lindhof_20"), factor = 0.5)])
first_try = only(try_actions(small, ScenarioSet(scenarios = [outage_of(small, "Sandau_Borntal")]), [half]))
@printf("without action: %5.1f %%, overloaded: %s\n", first_try.outage.max_branch_loading_pct, join((o.name for o in first_try.outage.overloads), ", "))
@printf("with action:    %5.1f %%, %s\n", first_try.after.max_branch_loading_pct, first_try.status)
@assert round(first_try.outage.max_branch_loading_pct; digits = 1) == 122.3 #src
@assert round(first_try.after.max_branch_loading_pct; digits = 1) == 96.9   #src
@assert first_try.status === :remedied                                      #src

# An action is a name and a list of operations, the same ones a scenario has:
# switch, set or scale. Outage and action go into one power flow.

# ## 2. A list of actions for the whole N-1
#
# Now `sp_case60` with all 85 outages of lines, transformers and units, and four
# actions the control centre could have ready.

## uses: large, load_at, try_actions, unit_at (warm-up cell)
tap = component_id(large.index, "Waldhof_110_20")
actions = [
  RemedialAction("half the load at Ostdorf", [PatchOp(op = :scale, target = :load, id = load_at(large, "Ostdorf_110"), factor = 0.5)]),
  RemedialAction("Westtal to 60 MW", [PatchOp(op = :set, target = :generator, id = unit_at(large, "Westtal_110"), field = :p, value = 60.0)]),
  RemedialAction("Birkkamp and Westtal 1.04 pu", [PatchOp(op = :set, target = :generator, id = unit_at(large, bus), field = :vm_pu, value = 1.04) for bus in ("Birkkamp_110", "Westtal_110")]),
  RemedialAction("tap at Waldhof to +6", [PatchOp(op = :set, target = :transformer, id = tap, field = :tap_pos, value = 6.0)]),
]
results = try_actions(large, ScenarioSet(mode = :n1_all), actions)
printRemedialActions(results)
chosen = Dict(r.outage.name => r.action for r in results if r.status === :remedied)  #src
@assert length(results) == 85                                               #src
@assert count(r -> r.status !== :not_needed, results) == 4                  #src
@assert chosen == Dict("Ostdorf_Westtal" => "half the load at Ostdorf", "Westtal_Nordsee" => "tap at Waldhof to +6", "Nordsee_Waldhof" => "tap at Waldhof to +6")  #src

# 81 outages violate no limit. For two of the others moving the tap is enough,
# for Ostdorf_Westtal only less load brings the voltages back. The fourth is in
# section 4.

# ## 3. Why this one?
#
# An action helps when nothing is overloaded, every voltage is in the band and
# its switching cuts off no further load or unit. Among those the smallest wins:
# least load, then least change of generation, then fewest other operations. All
# trials of one outage:

## uses: results (2. A list of actions for the whole N-1)
@isdefined(results) || error("Run the section \"2. A list of actions for the whole N-1\" first: it sets up results.")
nordsee = only(r for r in results if r.outage.name == "Westtal_Nordsee")
printRemedialActions([nordsee]; trials = true)
@assert [t.action for t in nordsee.trials] == ["tap at Waldhof to +6", "Birkkamp and Westtal 1.04 pu", "Westtal to 60 MW", "half the load at Ostdorf"]  #src
@assert [t.admissible for t in nordsee.trials] == [true, true, false, true] #src

# Three of the four would do. The tap is one operation, the two voltage
# setpoints are two, and the load comes last. The order in your list only counts
# between actions of the same size.
#
# Nothing is optimised here. Sparlectra tries what is in the list, with the
# values you wrote down. Two measures together are one more entry with both
# operations.

# ## 4. When nothing helps
#
# The outage of the unit at Westtal (`Gen_110#4` in the table) has no solution,
# and no action of the list changes that. Two of them would use the unit that is out, so they are not
# tried:

## uses: results (2. A list of actions for the whole N-1)
@isdefined(results) || error("Run the section \"2. A list of actions for the whole N-1\" first: it sets up results.")
unit_out = only(r for r in results if !r.outage.converged)
for t in unit_out.trials
  println(rpad(t.action, 30), t.result === nothing ? "not tried, " * t.note : "converged: $(t.result.converged)")
end
@assert unit_out.status === :not_remedied && unit_out.action === nothing    #src
@assert count(t -> t.result === nothing, unit_out.trials) == 2              #src

# ## 5. How much is enough?
#
# After Ostdorf_Westtal half the load at Ostdorf was enough. Would less do? List
# the steps you would accept:

## uses: large, load_at, outage_of, try_actions (warm-up cell)
steps = [RemedialAction("Ostdorf at $(p) %", [PatchOp(op = :scale, target = :load, id = load_at(large, "Ostdorf_110"), factor = p / 100)]) for p in (90, 80, 70, 60, 50)]
amount = only(try_actions(large, ScenarioSet(scenarios = [outage_of(large, "Ostdorf_Westtal")]), steps))
printRemedialActions([amount]; trials = true)
@assert amount.action == "Ostdorf at 70 %"                                  #src
@assert round(amount.after.min_vm_pu; digits = 3) == 0.910                  #src
@assert length(amount.trials[2].result.voltage_violations) == 3             #src

# 7.5 MW less is enough. At 80 % three buses are still below 0.9 pu.

# ## 6. Shift generation
#
# In `sp_case118` the line between the buses 45 and 59 is overloaded when 70-45
# is out. Unit 80 goes down and unit 59 goes up by the same amount, so
# the slack has nothing to cover:

## uses: open_case, outage_of, try_actions, unit_at (warm-up cell)
mesh = open_case("sp_case118")
output(id) = only(g.p_specified for g in mesh.case.data.sym_gen if g.id == id) / 1e6
function shift(mw; from = "80", to = "59")
  down, up = unit_at(mesh, from), unit_at(mesh, to)
  return RemedialAction("$(mw) MW from $(from) to $(to)", [
    PatchOp(op = :set, target = :generator, id = down, field = :p, value = output(down) - mw),
    PatchOp(op = :set, target = :generator, id = up, field = :p, value = output(up) + mw),
  ])
end
redispatch = only(try_actions(mesh, ScenarioSet(scenarios = [outage_of(mesh, "B_ACL_138_70_45")]), shift.([10, 20, 30, 40])))
println("overloaded: ", only(redispatch.outage.overloads).name)
printRemedialActions([redispatch]; trials = true)
@assert only(redispatch.outage.overloads).name == "B_ACL_138_45_59"         #src
@assert redispatch.action == "20 MW from 80 to 59"                          #src
@assert round(redispatch.outage.max_branch_loading_pct; digits = 1) == 106.2  #src
@assert round(redispatch.after.max_branch_loading_pct; digits = 1) == 98.4  #src

# 20 MW are enough. The table says 40 MW, because both units change by 20.

# ## 7. Keep the actions in the case file
#
# The actions belong to the network, so they can stand in the scenarios block of
# the case file. The Web UI then tries them in every **Scenarios** run. To see
# it, choose `sp_case5.scf.json` there and press **Scenarios**: that case brings
# the action of section 1.

## uses: large, small (warm-up cell); actions, results (2. A list of actions for the whole N-1)
(@isdefined(actions) && @isdefined(results)) || error("Run the section \"2. A list of actions for the whole N-1\" first: it sets up actions, results.")
workdir = mktempdir()
large.case.sparlectra.scenarios = scenario_set_dict(ScenarioSet(mode = :n1_all, actions = actions))
file = joinpath(workdir, "sp_case60_actions.scf.json")
write_scf_json(large.case, file)
stored = scf_case_scenarios(read_scf_json(file))
println("sp_case5: ", only(scf_case_scenarios(small.case).actions).name)
println(stored.mode, " with ", length(stored.actions), " actions: ", join((a.name for a in stored.actions), ", "))
## format = "technical" fixes comma and decimal point; the default follows the regional settings
csv = writeRemedialActionsCSV(joinpath(workdir, "remedial_actions.csv"), results; format = "technical")
println(first(readlines(csv)))
@assert [a.name for a in stored.actions] == [a.name for a in actions]       #src
@assert stored.mode === :n1_all                                             #src
@assert only(scf_case_scenarios(small.case).actions).ops == half.ops        #src
@assert length(readlines(csv)) == 86                                        #src

# ## Exercises
#
# 1. Add an action that opens the coupler at Neubach (`Link_1` in the file,
#    target `:link`, op `:status`, value 0). Does it help anywhere?
# 2. Put the tap and half the load into one action. Is it chosen for
#    Ostdorf_Westtal?
# 3. Find a second pair of units in `sp_case118` that clears the overload with
#    20 MW: `shift(20; from = ..., to = ...)`.
#
# ## Where to go from here
#
# - [Remedial actions](https://welthulk.github.io/Sparlectra.jl/contingency/#contingency_remedial)
# - [Scenarios workshop](https://welthulk.github.io/Sparlectra.jl/generated/workshop_scenarios/)
