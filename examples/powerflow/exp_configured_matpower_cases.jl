#!/usr/bin/env julia
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023–2026 Udo Schmitz

# Date: 2026-05-30
# file: examples/powerflow/exp_configured_matpower_cases.jl
# purpose: runs ordered runtime.cases entries sequentially through run_sparlectra_cases and prints each case's outcome

using Sparlectra
using SparlectraAdapters

include(joinpath(@__DIR__, "..", "others", "example_header.jl"))

function main(args = ARGS)
  print_example_banner("examples/powerflow/exp_configured_matpower_cases.jl", "runs ordered matpower_import.cases entries sequentially through run_sparlectra_cases and prints each case's outcome")
  config_file = Sparlectra.configuration_path_from_inputs(
    env_var = "SPARLECTRA_CONFIGURATION_YAML",
    fallback_paths = [something(Sparlectra.user_config_path(), ""), Sparlectra.DEFAULT_SPARLECTRA_CONFIG_PATH],
  )
  cfg = Sparlectra.load_sparlectra_config(config_file)
  results = SparlectraAdapters.run_sparlectra_cases(config = cfg)
  for result in results
    println(result.net.name, ": ", result.outcome)
  end
  return results
end

run_example(main, ARGS)

