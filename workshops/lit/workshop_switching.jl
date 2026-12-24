# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_switching.jl                                   #src
# purpose: Literate.jl source of the switching workshop notebook and its      #src
#          Documenter page: the switches of a Sparlectra Case Format file,    #src
#          a line end opened from the configuration and in the model, a       #src
#          busbar coupler, a part of the network cut off, the breakers of a   #src
#          CGMES delivery, every line opened once, and the drawing with its   #src
#          switches. Every printed number sits next to an @assert, and the    #src
#          test suite RUNS this file.                                         #src
#          Regenerate the committed outputs with                              #src
#          `julia --project=docs docs/generate_notebooks.jl`.                 #src

# # Switching: open and close lines, couplers and breakers
#
# > **Level: Intermediate**, builds on the basic tour.
#
# A switching action changes the topology of a network: a line end opens, a
# busbar coupler closes, a breaker trips. This workshop does it in code, on
# case files and on a CGMES delivery, and reads what it does to flows and
# voltages. The last section draws the network with its switches; nothing
# before it needs a drawing.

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

# ## Warm-up and the study case
#
# Julia compiles each function on first use. This cell loads the packages
# and sets up what the chapters share, so any chapter can run on its own
# after it. Its last line, `warmup()`, runs the paths of the chapters once.
#
# The study case is the shipped `sp_case14`, a 110 kV ring with a double
# circuit between Ostheim and Neuwiese and two 20 kV networks below it. The
# function `solved` builds the network with a list of switch positions and
# runs the power flow.

using Sparlectra
using Sparlectra.Batch: ScenarioIndex
using SparlectraAdapters
using Printf

data = joinpath(pkgdir(Sparlectra), "data", "scf")
case = read_scf_json(joinpath(data, "sp_case14.scf.json"))
## the default configuration with the switch positions in one section
function settings(section, positions...)
  overrides = Dict(section => Dict("switch_positions" => collect(String, positions)))
  return load_sparlectra_config(Sparlectra.DEFAULT_SPARLECTRA_CONFIG_PATH; reload = true, overrides = overrides)
end
## the power flow without its printed report
solve!(net; config = settings("model")) = redirect_stdout(() -> run_sparlectra(net = net, config = config), devnull)
function solved(case, positions...)
  config = settings("model", positions...)
  net = build_net(case; config = config)
  return net, solve!(net; config = config)
end
branch(net, name) = only(b for b in net.branchVec if b.comp.cName == name)
bus(net, name) = only(n for n in net.nodeVec if n.comp.cName == name)

import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_switching"))
warmup()

# ## 1. The switches of a case file
#
# A Sparlectra Case Format file has no separate breaker objects. Each line
# and transformer carries a status at both ends (`from_status` and
# `to_status`), and each end is a switch. A bus link is a coupler with one
# position. A switch is named by the id in the file: `26.from` and `26.to`
# are the two ends of the branch with the id 26.

## uses: case (warm-up cell)
names = ScenarioIndex(case).name_by_id
println("id   branch                 from  to")
for row in vcat(case.data.line, case.data.generic_branch)
  @printf("%-4d %-22s %-5s %s\n", row.id, names[row.id], row.from_status == 1 ? "on" : "off", row.to_status == 1 ? "on" : "off")
end
@assert names[26] == "Ostheim_Neuwiese_1"                                   #src
@assert length(case.data.line) + length(case.data.generic_branch) == 17     #src

# ## 2. Open one end of a line
#
# `model.switch_positions` in the configuration sets switches for a run; the
# file stays as it is. We open the Neuwiese end of the first circuit
# between Ostheim and Neuwiese.

## uses: branch, case, solved (warm-up cell)
base = first(solved(case))
opened, result = solved(case, "26.to=open")
println("run: ", result.outcome)
println("P at Ostheim [MW]        all closed   26.to open")
for name in ("Ostheim_Neuwiese_1", "Ostheim_Neuwiese_2", "Blanksee_Ostheim")
  @printf("  %-22s %9.3f %12.3f\n", name, branch(base, name).fBranchFlow.pFlow, branch(opened, name).fBranchFlow.pFlow)
end
@printf("losses [MW]              %9.3f %12.3f\n", base.totalLosses[end][1], opened.totalLosses[end][1])
@assert result.outcome == :converged                                        #src
@assert round(branch(base, "Ostheim_Neuwiese_2").fBranchFlow.pFlow; digits = 3) == 4.365  #src
@assert abs(branch(opened, "Ostheim_Neuwiese_1").fBranchFlow.pFlow) < 1e-6  #src
@assert round(branch(opened, "Ostheim_Neuwiese_2").fBranchFlow.pFlow; digits = 3) == 7.749  #src
@assert opened.totalLosses[end][1] > base.totalLosses[end][1]               #src

# The open circuit carries nothing. The second circuit takes over most of
# its power, but not all: a part moves to the other way around the ring.
# The losses rise.
#
# The first circuit is still under voltage from Ostheim. The lines of this
# case have no charging, so the open end draws no current; with a cable it
# would draw its charging power. `exp_open_terminal_line.jl` in the examples
# shows that. With `"26.from=open"` as well, the line is dead.

# ## 3. Switch in the model
#
# The same action without the configuration: a branch of the network has the
# fields `from_status` and `to_status`. Set one and solve again. This is the
# way for a program that switches many times and reads the case once.

## uses: branch, case, solve! (warm-up cell); opened (2. Open one end of a line)
@isdefined(opened) || error("Run the section \"2. Open one end of a line\" first: it sets up opened.")
net = build_net(case)
line = branch(net, "Ostheim_Neuwiese_1")
line.to_status = 0
solve!(net)
difference = maximum(abs(a._vm_pu - b._vm_pu) for (a, b) in zip(net.nodeVec, opened.nodeVec))
@printf("largest voltage difference to section 2: %.1e pu\n", difference)
@assert difference < 1e-10                                                  #src

# Closed again, the network is back where it was, within the tolerance of the
# power flow: the second solve starts from the state of the first.

## uses: solve! (warm-up cell); base (2. Open one end of a line); line, net (3. Switch in the model)
@isdefined(base) || error("Run the section \"2. Open one end of a line\" first: it sets up base.")
(@isdefined(line) && @isdefined(net)) || error("Run the section \"3. Switch in the model\" first: it sets up line, net.")
line.to_status = 1
solve!(net)
difference = maximum(abs(a._vm_pu - b._vm_pu) for (a, b) in zip(net.nodeVec, base.nodeVec))
@printf("largest voltage difference to the closed network: %.1e pu\n", difference)
@assert difference < 1e-5                                                   #src

# ## 4. A busbar coupler
#
# `sp_case60` has a station of two busbar sections joined by a coupler, a
# bus link. `setNetLinkStatus!` operates it. Closed, both sections are one
# point of the network; open, each keeps its own voltage.

## uses: data, solve! (warm-up cell)
net60 = build_net(read_scf_json(joinpath(data, "sp_case60.scf.json")))
coupler = only(net60.linkVec)
sections = (net60.nodeVec[coupler.fromBus], net60.nodeVec[coupler.toBus])
function section_voltages(status)
  setNetLinkStatus!(net = net60, linkNr = 1, status = status)
  solve!(net60)
  return [s._vm_pu for s in sections]
end
closed_pu = section_voltages(1)
open_pu = section_voltages(0)
for (k, s) in enumerate(sections)
  @printf("%-22s closed %.4f pu, open %.4f pu\n", s.comp.cName, closed_pu[k], open_pu[k])
end
@assert closed_pu[1] == closed_pu[2]                                        #src
@assert abs(open_pu[1] - open_pu[2]) > 1e-6                                 #src

# ## 5. A part of the network cut off
#
# Moorau supplies Hassel, Kleinau and Torfloh over a single 20 kV line.
# Without it these buses are an island with loads and no generating unit,
# and such an island has no solution. Sparlectra says so instead of
# returning numbers:

## uses: case, solved (warm-up cell)
message = try
  solved(case, "22.from=open")
  "solved"
catch err
  err isa ErrorException || rethrow()
  err.msg
end
println(message)
@assert occursin("without any generating unit", message)                    #src

# ## 6. The breakers of a CGMES delivery
#
# A CGMES delivery names its switches by mRID. The import merges the two
# sides of a closed breaker; a breaker listed in
# `cgmes_import.switch_positions` stays in the network as a link in the
# given position. The shipped delivery of `sp_case14` has a breaker at each
# line end.

## uses: settings, solve! (warm-up cell)
delivery = joinpath(pkgdir(SparlectraAdapters), "data", "cgmes_demo", "sp_case14")
store = SparlectraAdapters.CGMESImporter.loadCGMES(delivery)
breakers = Dict(b.attrs[:name] => b.mrid for b in SparlectraAdapters.CGMESImporter.objectsOf(store, :Breaker))
mrid = breakers["CB_Ostheim_Neuwiese_1_2"]
println(length(breakers), " breakers; CB_Ostheim_Neuwiese_1_2 has the mRID ", mrid)
function imported(positions...)
  config = settings("cgmes_import", positions...)
  return redirect_stdout(() -> importCGMES(config; path = delivery, name = "sp_case14").net, devnull)
end
from_cgmes = imported("$(mrid)=open")
solve!(from_cgmes)
println(only(listSwitches(from_cgmes)))
@assert length(breakers) == 30                                              #src
@assert only(listSwitches(from_cgmes)).open                                 #src

# The breaker opens the same line end as in section 2. A breaker kept as a
# link can be operated again without a new import, by its mRID:

## uses: solve! (warm-up cell); from_cgmes, mrid (6. The breakers of a CGMES delivery)
(@isdefined(from_cgmes) && @isdefined(mrid)) || error("Run the section \"6. The breakers of a CGMES delivery\" first: it sets up from_cgmes, mrid.")
changed = setSwitchStatus!(from_cgmes, mrid; open = false)
solve!(from_cgmes)
println("closed again: ", changed, ", position now ", only(listSwitches(from_cgmes)).open ? "open" : "closed")
@assert changed && !only(listSwitches(from_cgmes)).open                     #src

# ## 7. Every line opened once
#
# With a function that takes a switch position, a study is a loop: open each
# branch in turn and note the lowest voltage. For the outage study with
# limits, ranking and reports there is the N-1 engine
# ([Scenarios workshop](workshop_scenarios.md)); this is the plain version.

## uses: case, solved (warm-up cell); names (1. The switches of a case file)
@isdefined(names) || error("Run the section \"1. The switches of a case file\" first: it sets up names.")
rows = NamedTuple[]
for row in vcat(case.data.line, case.data.generic_branch)
  try
    net_k = first(solved(case, "$(row.id).from=open"))
    supplied = filter(n -> getNodeType(n) != Sparlectra.Isolated, net_k.nodeVec)
    lost = [n.comp.cName for n in net_k.nodeVec if getNodeType(n) == Sparlectra.Isolated]
    push!(rows, (name = names[row.id], lowest = minimum(n._vm_pu for n in supplied), note = isempty(lost) ? "" : "without supply: " * join(lost, ", ")))
  catch err
    ## several buses without generating unit are cut off (section 5)
    err isa ErrorException || rethrow()
    push!(rows, (name = names[row.id], lowest = 0.0, note = "no solution, a part without supply"))
  end
end
println("opened                 lowest voltage [pu]")
for r in sort(rows; by = r -> r.lowest)
  println(rpad(r.name, 22), " ", r.lowest == 0.0 ? "      " : @sprintf("%.4f", r.lowest), "  ", r.note)
end
@assert length(rows) == 17                                                  #src
@assert sort([r.name for r in rows if r.lowest == 0.0]) == ["Hassel_Kleinau", "Moorau_110_20", "Moorau_Hassel"]  #src
@assert only(r.note for r in rows if r.name == "Kleinau_Torfloh") == "without supply: Torfloh_20"  #src

# A single bus cut off does not stop the run: it is marked as isolated and
# left out, here Torfloh and Wehrden. Without their load the lowest
# voltage of the rest rises, which is why the table names them.

# ## 8. The network with its switches, drawn
#
# The case file carries a single-line diagram. `layout_with_branch_switches`
# adds a switch at each branch end, filled when closed and hollow when open,
# and SparlectraDiagram draws it. Without that package the cell says so and
# draws nothing.

## uses: case, solved (warm-up cell)
## a drawing that a notebook and the documentation show as a picture
struct Drawing
  svg::String
end
Base.show(io::IO, ::MIME"image/svg+xml", d::Drawing) = print(io, d.svg)

drawing = if Base.find_package("SparlectraDiagram") === nothing
  println("SparlectraDiagram is not installed; run the workshop installer again, it adds the package.")
else
  @eval using SparlectraDiagram
  shown = first(solved(case, "26.to=open"))
  shown.layout = layout_with_branch_switches(shown)
  @assert count(i -> i.kind === :switch && i.open === true, only(shown.layout.diagrams).items) == 1  #src
  Drawing(Base.invokelatest(layout_renderer(), shown; diagram = 1, width = 1000))
end
drawing

# In the Web UI the same diagram is live: switches are set by click, and
# Recompute calculates all changes together.

# ## Exercises
#
# 1. Open both circuits between Ostheim and Neuwiese. Which line carries
#    the power now, and what happens to the voltage at Neuwiese?
# 2. Open a line from section 7 and then a second one. Is there a pair
#    that cuts off a part no single line does?
# 3. Keep two breakers of the CGMES delivery and operate them in turn with
#    `setSwitchStatus!`.
