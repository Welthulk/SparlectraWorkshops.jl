# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: examples/cgmes/cgmes_retained_switches.jl
# purpose: keeps the breakers of the shipped SmallGrid as bus links, opens
#          one with setSwitchStatus! and solves the power flow before and
#          after (online switching without a new import), then sets the same
#          breaker open through cgmes_import.switch_positions.

using Sparlectra
using SparlectraAdapters

include(joinpath(@__DIR__, "..", "others", "example_header.jl"))

function main()
  print_example_banner("examples/cgmes/cgmes_retained_switches.jl", "keeps the breakers of SmallGrid as links and switches one of them")
  fx = joinpath(pkgdir(SparlectraAdapters), "test", "fixtures", "cgmes_smallgrid")
  files = sort!(filter(f -> endswith(f, ".zip"), readdir(fx; join = true)))
  store = SparlectraAdapters.CGMESImporter.loadCGMES(files)
  breakers = [b.mrid for b in SparlectraAdapters.CGMESImporter.objectsOf(store, :Breaker)]
  # a delivery with an operation profile would use retain_reported_switches = true
  res = importCGMES(path = store, retain_switches = breakers)
  net = res.net
  println("buses ", length(net.nodeVec), ", retained switches ", length(listSwitches(net)))
  _, erg = runpf!(net)
  println("power flow closed: ", erg == 0 ? "converged" : "failed")
  sw = first(s for s in listSwitches(net) if s.name == "BREAKER1")
  changed = setSwitchStatus!(net, sw.mrid; open = true)
  println("BREAKER1 opened: changed ", changed, ", switch changes ", net.switch_changes)
  _, erg = runpf!(net)
  println("power flow with BREAKER1 open: ", erg == 0 ? "converged" : "failed")
  # the same position from the configuration: only the listed switch is
  # kept as a link, set as given (the Web UI line diagram writes this key)
  raw = load_yaml_dict(Sparlectra.DEFAULT_SPARLECTRA_CONFIG_PATH)
  raw["cgmes_import"]["switch_positions"] = ["$(sw.mrid)=open"]
  res = importCGMES(SparlectraConfig(raw); path = files, name = "smallgrid")
  println("from the configuration: ", listSwitches(res.net))
  _, erg = runpf!(res.net)
  println("power flow with BREAKER1 open from the configuration: ", erg == 0 ? "converged" : "failed")
  return net
end

Base.invokelatest(main)
