# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: workshops/lit/warmup/workshop_tour_control.jl
# purpose: compile warm-up of the parallel-transformer control workshop
#          (workshops/lit/workshop_tour_control.jl): runs every path the
#          examples use once on throwaway substations, so the examples do
#          not stall on first-call compilation. Included by the first code
#          cell of the notebook, which defines the helpers used here
#          (build_substation, solve!, trafo_ids). Not part of the library.

"""
    warmup()

Run every compile-heavy path of the parallel-transformer control workshop
once and print how long the first power flow and the tap-group control
loop took. The output of the paths is discarded.
"""
function warmup()
  println("warm-up: compiles the paths of this workshop once; how long it takes depends on the machine")
  wnet = build_substation("warmup")
  t_pf = @elapsed solve!(wnet)
  t_ctrl = @elapsed redirect_stdout(devnull) do
    wg = build_substation("warmup_group")
    addPowerTransformerControl!(wg; trafo = trafo_ids[1], followers = [trafo_ids[2]], mode = :voltage, target_bus = "Feeder", target_vm_pu = 1.03, deadband_vm_pu = 5e-3)
    wres = run_control!(wg)
    println(wres.status, get_bus_vm_pu(wg, "Feeder"), Sparlectra.find_trafo_branch(wg, trafo_ids[1]).tap_ratio)
    calcNetLosses!(wg)
    for e in controllableElements(wg)
      println(e.element, e.quantity, e.target, e.status)
    end
    wi = build_substation("warmup_single")
    addPowerTransformerControl!(wi; trafo = trafo_ids[1], mode = :voltage, target_bus = "Feeder", target_vm_pu = 1.0)
  end
  println("warm-up wall time [s], first calls include compilation:")
  println("  power flow:                ", round(t_pf; digits = 2))
  println("  tap-group control loop:    ", round(t_ctrl; digits = 2))
  return nothing
end
