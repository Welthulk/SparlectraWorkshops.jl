# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_scenarios.jl                                   #src
# purpose: Literate.jl source of the scenarios workshop notebook and its      #src
#          Documenter page: outages as data in a Sparlectra Case Format       #src
#          file (route A) and through the API (route B, the example           #src
#          examples/others/exp_contingency_events.jl): N-1, a double circuit  #src
#          by hand and generated, correlated events from the scenarios block  #src
#          and from the configuration, busbar sections and stations, name     #src
#          groups, two generators in one event, N-2 pairs, and reading the    #src
#          results. Every printed number sits next to an @assert, and the     #src
#          test suite RUNS this file, so the notebook cannot drift silently.  #src
#          Regenerate the committed outputs with                              #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Scenarios and correlated events: outages as data
#
# > **Level: Advanced**, after the N-1 chapter of the tour.
#
# Real faults often take more than one element: both circuits on the same towers,
# all lines at a busbar, a whole station. Such events can be written into the
# scenarios block of a Sparlectra Case Format (SCF) file or built with the API.
# Both give the same rows as an N-1 run.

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
# Run this cell first, then any chapter. `warmup()` compiles everything once and
# takes a while.
#
# `sp_case14` is a meshed 110 kV network with one double circuit. `sp_case60` is a
# 220/110 kV network with a double ring, a station with two coupled busbar
# sections and a line pair with the same name on both legs.

using Sparlectra
using Sparlectra.Batch

## the two study cases, each as file path, typed case, network, id index
## and the display names of the file
data = joinpath(dirname(dirname(pathof(Sparlectra))), "data", "scf")
function study(name)
    path = joinpath(data, name * ".scf.json")
    case = read_scf_json(path)
    net = build_net(case)
    return (path=path, case=case, net=net, index=ScenarioIndex(case), names=contingency_names(net, case))
end
c14 = study("sp_case14")
c60 = study("sp_case60")
println("sp_case14: ", length(c14.net.nodeVec), " buses, ", length(c14.net.branchVec), " branches; sp_case60: ", length(c60.net.nodeVec), " buses, ", length(c60.net.branchVec), " branches, ", length(c60.net.linkVec), " coupler")
@assert length(c14.net.branchVec) == 17                                     #src
@assert length(c60.net.branchVec) == 74                                     #src
@assert length(c60.net.linkVec) == 1                                        #src

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_scenarios.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_scenarios"))
warmup()

# ## 1. The N-1 baseline
#
# One case per branch in service. With `names` the rows have the line names of
# the file.

## uses: c14 (warm-up cell)
n1 = runContingencies!(c14.net, generateN1Branches(c14.net; names=c14.names); names=c14.names)
println("N-1 on sp_case14: ", length(n1), " branch outages, ", count(r -> r.converged, n1), " converged, ", count(r -> r.error !== nothing && occursin("island", r.error), n1), " cut a bus off")
@assert length(n1) == 17                                                    #src
@assert count(r -> r.converged, n1) == 17                                   #src
@assert all(r -> r.kind === :branch && length(r.elements) == 1, n1)         #src

# ## 2. The double circuit: by hand and generated
#
# The two lines between Ostheim and Neuwiese are on the same towers. First as a
# scenario with two status operations on the ids of the file, then with
# `generateDoubleCircuits`. The values are the same.

## uses: c14 (warm-up cell)
ids = sort([id for (id, nm) in c14.index.name_by_id if startswith(nm, "Ostheim_Neuwiese_")])
by_hand = Scenario(name="both Ostheim-Neuwiese lines", ops=[PatchOp(op=:status, target=:branch, id=id, value=0.0) for id in ids])
r_hand = only(runScenarios!(c14.net, [by_hand]; index=c14.index))
dc = only(generateDoubleCircuits(c14.net; names=c14.names))
r_gen = only(runContingencies!(c14.net, [dc]; names=c14.names))
println("sp_case14, both lines out, power flow result:")
println("  case                          kind            lowest bus Vm [pu]   highest branch loading [%]")
for r in (r_hand, r_gen)
    println("  ", rpad(r.name, 30), rpad(String(r.kind), 16), lpad(round(r.min_vm_pu; digits=4), 18), lpad(round(r.max_branch_loading_pct; digits=1), 29))
end
@assert ids == [26, 27]                                                     #src
@assert r_hand.kind === :explicit && r_gen.kind === :double_circuit         #src
@assert r_hand.elements == r_gen.elements == ["Ostheim_Neuwiese_1", "Ostheim_Neuwiese_2"]  #src
@assert r_hand.min_vm_pu == r_gen.min_vm_pu && r_hand.max_branch_loading_pct == r_gen.max_branch_loading_pct  #src

# ## 3. Generated events from the file and from the configuration
#
# The key `events` in the scenarios block names classes of events instead of
# listing them. We write it into a copy of the file, read it back and run it. In
# a plain N-1 run `contingency.events.enabled` does the same; the other
# `contingency.events.*` keys select the classes.

## uses: c14 (warm-up cell); by_hand (2. The double circuit: by hand and generated)
@isdefined(by_hand) || error("Run the section \"2. The double circuit: by hand and generated\" first: it sets up by_hand.")
workdir = mktempdir()
copy14 = joinpath(workdir, "sp_case14.scf.json")
set = ScenarioSet(scenarios=[by_hand], events=[:double_circuits, :busbars])
c14.case.sparlectra.scenarios = scenario_set_dict(set)
write_scf_json(c14.case, copy14)
back = scf_case_scenarios(read_scf_json(copy14))
from_file = runScenarios!(c14.net, back; index=c14.index)
kinds = Dict(k => count(r -> r.kind === k, from_file) for k in unique(r.kind for r in from_file))
println("scenarios block read back from the file: ", length(from_file), " cases (", join(["$(k) $(n)" for (k, n) in sort(collect(kinds))], ", "), ")")
cfg = ContingencyEventsConfig(enabled=true, double_circuits=true, busbars=true)
from_cfg = generateCorrelatedEvents(c14.net; names=c14.names, double_circuits=cfg.double_circuits, busbars=cfg.busbars, max_members=cfg.max_members)
println("events generated from the configuration (double circuits, busbars): ", length(from_cfg))
@assert back.events == [:double_circuits, :busbars]                         #src
@assert kinds[:explicit] == 1 && kinds[:double_circuit] == 1 && kinds[:busbar] == 12  #src
@assert length(from_cfg) == 13                                              #src

# The event `BB Ostheim_110` cuts off the slack bus. The engine then makes
# another generator the slack and says so in the `auto_slack:` line above
# (`Gen_110` at `Dallwitz_110`).
#
# In the Web UI the button **Scenarios** runs this block. The
# `contingency.events.*` switches are in the N-1 box of the Settings page.

# ## 4. Neubach: the coupler, one section, the whole station
#
# Three kinds of events at one station. Opening the coupler splits it into two
# buses. A fault on one section opens its lines and the coupler. A station fault
# opens all lines at both sections. Loads and units stay in the model; what is
# cut off is in `shed_load_mw` and in the note in `error`.

## uses: c60 (warm-up cell)
neubach = vcat(generateLinkOutages(c60.net; names=c60.names),
    [c for c in generateBusbarEvents(c60.net; names=c60.names) if startswith(c.name, "BB Neubach_110")],
    [c for c in generateSubstationEvents(c60.net; names=c60.names) if c.name == "SUB Neubach_110"])
for r in runContingencies!(c60.net, neubach; names=c60.names)
    println(rpad(r.name, 20), rpad(String(r.kind), 12), "out: ", join(r.elements, ", "), "; shed load ", r.shed_load_mw, " MW; ", something(r.error, "nothing cut off"))
end
@assert [c.kind for c in neubach] == [:link, :busbar, :busbar, :substation] #src
@assert "Link_1" in neubach[2].elements && "Link_1" in neubach[3].elements  #src
@assert !("Link_1" in neubach[4].elements)                                  #src

# ## 5. A name group across two sections
#
# The two legs of `Neubach_Waldsee` start at different sections, so
# `generateDoubleCircuits` does not find them. `generateNameGroups` does, by the
# name. Legs with the same name get `#<index>` in the output.

## uses: c60 (warm-up cell)
ng = only(c for c in generateNameGroups(c60.net; names=c60.names) if c.name == "NG Neubach_Waldsee")
println(ng.name, ": ", join(ng.elements, ", "))
@assert length(ng.elements) == 2 && all(e -> startswith(e, "Neubach_Waldsee#"), ng.elements)  #src
@assert !any(c -> Set(c.elements) == Set(ng.elements), generateDoubleCircuits(c60.net; names=c60.names))  #src

# ## 6. Two generators in one event
#
# The order of the operations does not matter:

## uses: c60 (warm-up cell)
gens = sort([id for (id, k) in c60.index.kind_by_id if k === :generator]; by=id -> c60.index.internal_by_id[id])
unit(id) = PatchOp(op=:status, target=:generator, id=id, value=0.0)
ab, ba = runScenarios!(c60.net, [Scenario(name="a then b", ops=[unit(gens[1]), unit(gens[2])]), Scenario(name="b then a", ops=[unit(gens[2]), unit(gens[1])])]; index=c60.index)
println("sp_case60, units gens[1] and gens[2] out, lowest bus Vm [pu] (power flow result):")
println("  order a then b:   ", round(ab.min_vm_pu; digits=4))
println("  order b then a:   ", round(ba.min_vm_pu; digits=4))
@assert ab.min_vm_pu == ba.min_vm_pu && ab.max_branch_loading_pct == ba.max_branch_loading_pct  #src

# `gens[1]` is `Gen_220` at `Ostfeld_220`, `gens[2]` is `Gen_110` at
# `Birkkamp_110`. The slack, the external grid at `Altau_220`, stays in service
# and covers the lost power in both scenarios.

# ## 7. N-2 pairs
#
# `generateBranchPairs` lists every pair of closed branches, 2701 on sp_case60. A
# pair is harmful when it fails, cuts a bus off, overloads a branch or leaves the
# voltage band. Most harmful pairs contain a harmful single outage. We look for
# the others.

## uses: c60 (warm-up cell)
harmful(r) = !r.converged || (r.error !== nothing && occursin("island", r.error)) || !isempty(r.overloads) || !isempty(r.voltage_violations)
singles = generateN1Branches(c60.net; names=c60.names)
## the island reports of 2701 solves would fill the page; the runs are quiet
single_results = redirect_stdout(() -> runContingencies!(c60.net, singles; names=c60.names), devnull)
single_harm = Dict(only(c.elements) => harmful(r) for (c, r) in zip(singles, single_results))
pairs = generateBranchPairs(c60.net; names=c60.names)
pair_results = redirect_stdout(() -> runContingencies!(c60.net, pairs; names=c60.names), devnull)
emergent = [p for (p, r) in zip(pairs, pair_results) if harmful(r) && !any(e -> single_harm[e], p.elements)]
circuits = Set(Set(c.elements) for c in generateDoubleCircuits(c60.net; names=c60.names))
println("N-2 on sp_case60, number of branch pairs:")
for (label, n) in (("all pairs", length(pairs)), ("harmful", count(harmful, pair_results)),
    ("harmful although both singles are harmless", length(emergent)),
    ("of these, double circuits ($(length(circuits)) in the case)", count(p -> Set(p.elements) in circuits, emergent)))
    println("  ", rpad(label * ":", 46), lpad(n, 5))
end
@assert length(pairs) == 2701                                               #src
## 0.50.0: harmful old 1106, new 1115; emergent old 124, new 133; demo case rebuilt, transformer magnetizing from nameplate since 0.32.1 #src
@assert count(harmful, pair_results) == 1115                                #src
@assert length(emergent) == 133                                             #src
@assert count(p -> Set(p.elements) in circuits, emergent) == 0              #src

# None of the six double circuits is among them, the other half of the ring takes
# the flow. The 133 are mostly voltage cases: each line alone lowers the same
# buses a little, both together bring them below 0.9 pu. A known critical pair
# can be passed on its own as a `ContingencyCase` of kind `:pair`.

# ## 8. Reading the results
#
# Each row has a `kind` and the `elements` that were out. The report counts the
# cases per kind, the CSV has both columns after the name, the elements joined by
# `|`.

## uses: c60 (warm-up cell); neubach (4. Neubach: the coupler, one section, the whole station); workdir (3. Generated events from the file and from the configuration)
@isdefined(neubach) || error("Run the section \"4. Neubach: the coupler, one section, the whole station\" first: it sets up neubach.")
@isdefined(workdir) || error("Run the section \"3. Generated events from the file and from the configuration\" first: it sets up workdir.")
report = buildContingencyReport(redirect_stdout(() -> runContingencies!(c60.net, vcat(generateN1Branches(c60.net; names=c60.names), neubach); names=c60.names), devnull))
println("sp_case60 report, cases by kind: ", join(["$(k) $(n)" for (k, n) in report.n_by_kind], ", "))
## format="technical" fixes comma and decimal point; the default follows the regional settings
csv = writeContingencyResultsCSV(joinpath(workdir, "events.csv"), redirect_stdout(() -> runContingencies!(c60.net, neubach; names=c60.names), devnull); format="technical")
println(first(readlines(csv)))
@assert report.n_by_kind == [:branch => 74, :link => 1, :busbar => 2, :substation => 1]  #src
@assert startswith(first(readlines(csv)), "name,kind,elements,")            #src

# The Web UI shows the same columns, with the overloaded branches below each row.

# ## 9. SCF only
#
# Scenarios only exist in the Sparlectra Case Format. A MATPOWER, CGMES or
# PowSyBl case runs a plain N-1, and a conversion to one of these formats loses
# the scenarios block.
#
# ## Where to go from here
#
# - [N-1 Contingency Analysis](https://welthulk.github.io/Sparlectra.jl/contingency/)
# - [Sparlectra Case Format](https://welthulk.github.io/Sparlectra.jl/scf/): the
#   scenarios block
# - `examples/others/exp_contingency_events.jl`: the same steps as a script
