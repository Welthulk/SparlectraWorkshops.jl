# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: workshops/lit/warmup/workshop_remedial_actions.jl
# purpose: compile warm-up of the remedial actions workshop
#          (workshops/lit/workshop_remedial_actions.jl): runs the paths the
#          chapters use once. Included by the first code cell of the notebook
#          after it has set up the study cases. Not part of the library.

"""
    warmup()

Run the paths of the remedial actions workshop once (one outage with one
action, table and CSV) and print how long it took. The output of the paths is
discarded.
"""
function warmup()
  println("warm-up: compiles the paths of this workshop once; how long it takes depends on the machine")
  t = @elapsed begin
    outage = outage_of(small, "Sandau_Borntal")
    action = RemedialAction("warm-up", [PatchOp(op = :scale, target = :load, id = load_at(small, "Lindhof_20"), factor = 0.5)])
    results = try_actions(small, ScenarioSet(scenarios = [outage]), [action])
    printRemedialActions(devnull, results; trials = true)
    mktempdir(dir -> writeRemedialActionsCSV(joinpath(dir, "warmup.csv"), results))
  end
  println("warm-up: ", round(t; digits = 2), " s; everything warm")
  return nothing
end
