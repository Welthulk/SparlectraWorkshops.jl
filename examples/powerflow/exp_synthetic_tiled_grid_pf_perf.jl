#!/usr/bin/env julia
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023–2026 Udo Schmitz

# Date: 2026-05-18
# file: examples/powerflow/exp_synthetic_tiled_grid_pf_perf.jl
# purpose: runs a synthetic tiled-grid power-flow performance benchmark via run_synthetic_tiled_grid_pf_perf

using Sparlectra

include(joinpath(@__DIR__, "..", "others", "example_header.jl"))

function main(args = ARGS)
  print_example_banner("examples/powerflow/exp_synthetic_tiled_grid_pf_perf.jl", "runs a synthetic tiled-grid power-flow performance benchmark via run_synthetic_tiled_grid_pf_perf")
  config_file = Sparlectra.configuration_path_from_inputs(
    env_var = "SPARLECTRA_CONFIGURATION_YAML",
    fallback_paths = [something(Sparlectra.user_config_path(), "")],
  )
  return Sparlectra.run_synthetic_tiled_grid_pf_perf(; config_file = config_file, args = collect(String, args))
end

run_example(main, ARGS)

