# SPDX-License-Identifier: AGPL-3.0-or-later                                  #src
# Copyright 2023-2026 Udo Schmitz                                             #src
#                                                                             #src
# file: workshops/lit/workshop_tour_cgmes.jl                                  #src
# purpose: Literate.jl source of the foreign-formats tour (CGMES and PowSyBl  #src
#          IIDM). Uses the ENTSO-E conformity sets, downloaded on demand, and #src
#          a shipped IIDM file.                                               #src

# # The Sparlectra workshop tour: foreign formats
#
# > **Level: Expert.** You should be able to import and solve networks (basic tour). You do not need to know the formats.
#
# This tour reads networks from two formats of other tools:
#
# - **CGMES** (Common Grid Model Exchange Standard), used by the European TSOs.
#   A delivery is a set of RDF/XML files, one per profile. Chapters 1 to 5 use
#   the ENTSO-E conformity test sets (about 22 MB, downloaded once).
# - **PowSyBl IIDM** (`.xiidm`), the XML network model of the LF Energy grid
#   framework. Chapter 6 reads one file.
#
# 1. CGMES: what is in a delivery
# 2. CGMES: when an import fails, the analysis report
# 3. CGMES: bus-branch import, solve, comparison with the shipped state
# 4. CGMES: node-breaker, with and without a TP profile
# 5. CGMES: export and re-import
# 6. PowSyBl IIDM: the same network, compared with OpenLoadFlow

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

# ## Warm-up and the test data
#
# Run this cell first, then any chapter. It downloads the ENTSO-E package once
# into a local cache; the IIDM file ships with SparlectraAdapters. `warmup()`
# compiles everything once and takes a while.

using Sparlectra
using SparlectraAdapters   # the MATPOWER, CGMES and PowSyBl formats (a package of its own since Sparlectra 2.0.0)

root = SparlectraAdapters.CGMESImporter.ensureCGMESTestConfigurations()
println("conformity sets under: ", root)

## the two study deliveries of this tour
microgrid_be = joinpath(root, "MicroGrid", "BaseCase_BC", "CGMES_v2.4.15_MicroGridTestConfiguration_BC_BE_v2")
microgrid_bd = joinpath(root, "MicroGrid", "BaseCase_BC", "CGMES_v2.4.15_MicroGridTestConfiguration_BD_v2")
minigrid_nb = joinpath(root, "MiniGrid", "NodeBreaker", "CGMES_v2.4.15_MiniGridTestConfiguration_BaseCase_Complete_v3")
minigrid_bd = joinpath(root, "MiniGrid", "NodeBreaker", "CGMES_v2.4.15_MiniGridTestConfiguration_Boundary_v3")

## the shipped file of chapter 6
powsybl_dir = joinpath(pkgdir(SparlectraAdapters), "data", "powsybl")
## the solution OpenLoadFlow computed for that file, kept with the tests
powsybl_reference = joinpath(pkgdir(SparlectraAdapters), "test", "fixtures", "powsybl", "micro_grid_be.powsybl", "reference_buses.csv")
println("PowSyBl file: ", joinpath(powsybl_dir, "sp_micro_grid_be.xiidm"))

## compile every path the chapters use once; the warm-up code is in
## workshops/lit/warmup/workshop_tour_cgmes.jl of SparlectraWorkshops
import SparlectraWorkshops
include(SparlectraWorkshops.warmup_file("workshop_tour_cgmes"))
warmup()

# ## Chapter 1: anatomy of a delivery
#
# **Example 1.1: what is in the box.** MicroGrid BE is the Belgian half of a
# two-country model:
#
# ```text
#     NL area (boundary) ~~~~ X-nodes ~~~~ BE area (this delivery)
#                                           380 kV ring: 2 substations
#                                           220/110 kV under 2 transformers
#                                           gens, loads, shunt, PST
# ```
#
# A delivery is a folder or ZIP with these profiles:
#
# - **EQ**: the equipment and its parameters.
# - **SSH**: the operating point, setpoints and switch states.
# - **TP**: the buses of the sender (`TopologicalNode`) and which terminal is on
#   which.
# - **SV**: the solved state of the sender. For comparison, not an input.
# - **Boundary set** (EQ_BD/TP_BD): the X-nodes between the areas, shipped
#   separately.
#
# `summarizeCGMES` reads a delivery without importing it:

## uses: microgrid_bd, microgrid_be (warm-up cell)
s = summarizeCGMES(path = [microgrid_be, microgrid_bd])
print(s)

# You get the files with their profiles, the CGMES version, the number of objects
# per class and the unresolved references. Here there are none, because the
# boundary set is included.
#
# ## Chapter 2: when an import cannot work
#
# **Example 2.1: the missing boundary set.** Without the boundary set the import
# aborts. `analyzeCGMES` says what is missing:

## uses: microgrid_be (warm-up cell)
## analyzeCGMES prints the report itself and returns it as a String
a_report = analyzeCGMES(path = microgrid_be)

# The report lists the models, their dependencies (`md:Model.DependentOn`), which
# of them are missing, and the unresolved references. The boundary set is named
# by its model ID, so you know which file to ask for. When an import in the Web
# UI aborts, the same report is in `cgmes_import_report.md`.
#
# ## Chapter 3: bus-branch import, solve, validate
#
# **Example 3.1: the working import.** With the boundary set the network of
# Example 1.1 becomes an ordinary `Net`:

## uses: microgrid_bd, microgrid_be (warm-up cell)
res = importCGMES(path = [microgrid_be, microgrid_bd], name = "microgrid_be")
net = res.net
println("imported: ", length(net.nodeVec), " buses, ", length(net.branchVec), " branches, ", length(net.prosumpsVec), " injections")
etime = @elapsed ((ite, erg) = runpf!(net, 30, 1e-8, 0; islands_enabled = true))
println("solved: status ", erg, " (0 = converged) in ", ite, " NR iterations")

# The result tables as in the basic tour:

## uses: etime, ite, net (Example 3.1)
(@isdefined(etime) && @isdefined(ite) && @isdefined(net)) || error("Run Example 3.1 first: it sets up etime, ite, net.")
calcNetLosses!(net)
printACPFlowResults(net, etime, ite, 1e-8)

# `compareWithSV` compares the solved voltages with the state the sender shipped:

## uses: res (Example 3.1)
@isdefined(res) || error("Run Example 3.1 first: it sets up res.")
cmp = compareWithSV(res)
println("Re-solved state against the shipped SV, ", cmp.n, " buses:")
println("  largest voltage magnitude difference |dVm| [pu]:   ", round(cmp.max_dvm; sigdigits = 3))
println("  largest voltage angle difference |dVa| [deg]:      ", round(cmp.max_dva; sigdigits = 3))

# The difference is below 1e-4 pu and about 1e-3 deg, which is solver tolerance
# and rounding in the SV file. If it is large, the table per bus in the
# comparison shows where.
#
# ## Chapter 4: node-breaker, with and without TP
#
# **Example 4.1: node-breaker with the shipped TP.** Node-breaker deliveries have
# every busbar, breaker and disconnector. The buses follow from the closed
# switches:
#
# ```text
#    busbar A ═══╤═══════╤═══   every ─[/]─ is a breaker or
#               [/]     [/]     disconnector with its own
#    busbar B ═══╧══╤════╧═══   SSH switch state; equipment
#                  [/]          connects through bays, not
#                 line          directly to a busbar
# ```
#
# With a TP profile the importer takes the buses of the sender:

## uses: minigrid_bd, minigrid_nb (warm-up cell)
res_tp = importCGMES(path = [minigrid_nb, minigrid_bd], name = "minigrid_nb")
println("with TP: ", length(res_tp.net.nodeVec), " buses, ", length(res_tp.net.branchVec), " branches")

# **Example 4.2: node-breaker WITHOUT a TP profile.** Exports from an EMS often
# have only EQ and SSH. Sparlectra then builds the buses itself. SSH `open` wins
# over EQ `normalOpen`, out of service counts as open, and retained switches stay
# bus couplers. To simulate this, the TP and SV files of Example 4.1 are left
# out:

## uses: minigrid_bd, minigrid_nb (warm-up cell); res_tp (Example 4.1)
@isdefined(res_tp) || error("Run Example 4.1 first: it sets up res_tp.")
files_no_tp = [f for f in readdir(minigrid_nb; join = true) if endswith(f, ".xml") && !occursin("_TP", basename(f)) && !occursin("_SV", basename(f))]
res_notp = importCGMES(path = vcat(files_no_tp, minigrid_bd), name = "minigrid_nb_no_tp")
println("without TP: ", length(res_notp.net.nodeVec), " buses, ", length(res_notp.net.branchVec), " branches")
for m in res_notp.messages
  occursin("topology processor", m) && println("  ", m)
end

## the twins must describe the same network: solve both and compare
net_a = res_notp.net
net_b = res_tp.net
net_a.flatstart = true
net_b.flatstart = true
_, ea = runpf!(net_a, 40, 1e-8, 0; islands_enabled = true)
_, eb = runpf!(net_b, 40, 1e-8, 0; islands_enabled = true)
va = sort([n._vm_pu for n in net_a.nodeVec])
vb = sort([n._vm_pu for n in net_b.nodeVec])
println("both solve: status ", ea, " without TP, ", eb, " with TP (0 = converged)")
println("largest |Vm| difference between the twins, buses sorted by Vm [pu]: ", maximum(abs.(va .- vb)))

# The buses are the same as in the TP profile, except for the names (they come
# from the busbars), and the voltages agree to numerical precision. The topology
# processor only runs without a usable TP and says so in the import messages.
#
# One limit: some deliveries put terminals of one connectivity node on different
# topological nodes (FullGrid does this at a load). That cannot be derived from
# the switches, so the injections there end up one bus apart.
#
# ## Chapter 5: the export round trip
#
# **Example 5.1: write it back out.** The network of Example 3.1 is written as
# CGMES 2.4.15 (EQ, TP, SSH, SV) and read again. The mRIDs of the import are
# kept.

## uses: net (Example 3.1)
@isdefined(net) || error("Run Example 3.1 first: it sets up net.")
outdir = mktempdir()
files = writeCGMESFiles(net; path = outdir)
println(length(files), " profile files written")
res2 = importCGMES(path = outdir, name = "roundtrip")
ite2, erg2 = runpf!(res2.net, 30, 1e-8, 0; islands_enabled = true)
vm1 = sort([n._vm_pu for n in net.nodeVec])
vm2 = sort([n._vm_pu for n in res2.net.nodeVec])
println("re-import solves: status ", erg2, " (0 = converged)")
println("largest |Vm| difference re-import against the original, buses sorted by Vm [pu]: ", round(maximum(abs.(vm1 .- vm2)); sigdigits = 3))

# The SV file of the export has the present solved state, not the one of the
# original delivery. More in
# [CGMES Export](https://welthulk.github.io/Sparlectra.jl/cgmes_export/).
#
# ## Chapter 6: PowSyBl IIDM, the same network compared with OpenLoadFlow
#
# **What IIDM is.** One XML document with substations and voltage levels. A level
# has either named buses (bus-breaker) or numbered nodes joined by switches
# (node-breaker). Tap changers, limits, HVDC links and dangling lines are stored
# with the elements. The reader is written in Julia, so you need no Python and no
# conversion.
#
# **Example 6.1: an IIDM file.** The MicroGrid BE as pypowsybl wrote it. The
# OpenLoadFlow solution for it is in `reference_buses.csv` of the test suite.

## uses: powsybl_dir (warm-up cell)
using DelimitedFiles
tables = SparlectraAdapters.read_iidm_tables(joinpath(powsybl_dir, "sp_micro_grid_be.xiidm"))
println("IIDM ", tables.manifest["iidm_version"], ": ", length(tables.buses.id), " buses, ", length(tables.two_windings_transformers.id), " two-winding and ", length(tables.three_windings_transformers.id), " three-winding transformer(s), ", length(tables.dangling_lines.id), " dangling lines")

# One of the two generators regulates a remote bus. `remote_regulation = :remote`
# attaches it as a machine control. The report lists what was built, the slack
# and all notices:

## uses: tables (Example 6.1)
@isdefined(tables) || error("Run Example 6.1 first: it sets up tables.")
pnet, preport = build_net_from_powsybl(tables, PowsyblAdapterOptions(remote_regulation = :remote))
println(format_powsybl_report(preport))

# The notice about the bus state: the file was solved at other tap positions
# (`solvedTapPosition`) than the ones it carries. Its state does not fit, so the
# import starts flat.
#
# **Example 6.2: the comparison.** OpenLoadFlow solves every synchronous
# component, shares the active mismatch in proportion to `max_p` and switches
# reactive limits without hysteresis. With the same settings here:

## uses: powsybl_reference (warm-up cell); pnet (Example 6.1)
@isdefined(pnet) || error("Run Example 6.1 first: it sets up pnet.")
olf_like = SparlectraConfig(
  powerflow = PowerFlowConfig(max_iter = 60, tol = 1e-9, islands_enabled = true, qlimits = Sparlectra.QLimitConfig(hysteresis_pu = 1e-6), distributed_slack = Sparlectra.DistributedSlackConfig(enabled = true, p_mode = :imported)),
  output = OutputConfig(logfile_results = :off, startup_latency_hint = false),
  control = ControlConfig(),
)
pres = run_sparlectra(net = pnet, config = olf_like)
@assert pres.numerical_converged                                            #src
ref, hdr = readdlm(powsybl_reference, ',', String; quotes = true, header = true)
cols = Dict(Symbol(strip(h)) => k for (k, h) in enumerate(vec(hdr)))
worst = 0.0
for i in axes(ref, 1)
  bus = String(ref[i, cols[:bus_breaker_id]])
  haskey(pnet.busDict, bus) || continue
  dv = abs(pnet.nodeVec[pnet.busDict[bus]]._vm_pu - parse(Float64, ref[i, cols[:v_pu]]))
  global worst = max(worst, dv)
end
println("largest bus voltage difference |dV| against OpenLoadFlow over ", size(ref, 1), " buses [pu]: ", round(worst; sigdigits = 3))
@assert worst < 1e-5                                                        #src

# The difference is a few 1e-9 pu. More, also on the different conventions, in
# [PowSyBl Import](https://welthulk.github.io/Sparlectra.jl/powsybl_import/).
#
# ## Where to go next
#
# - [PowSyBl Import](https://welthulk.github.io/Sparlectra.jl/powsybl_import/)
# - [CGMES Import](https://welthulk.github.io/Sparlectra.jl/cgmes_import/):
#   mapping, configuration keys, topology processor
# - [CGMES Export](https://welthulk.github.io/Sparlectra.jl/cgmes_export/)
# - [Workshop tour, basic](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb)
#   and [advanced](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_advanced.ipynb)
# - [Feature Matrix](https://welthulk.github.io/Sparlectra.jl/feature_matrix/)
