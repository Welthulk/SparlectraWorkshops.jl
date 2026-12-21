# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023–2026 Udo Schmitz

# Date: 2026-06-10
# file: examples/powerflow/exp_powerflow_service.jl
# purpose: starts a local PowerFlow service run, looks up its serialized result by run ID, and lists its artifacts without an HTTP server

using Sparlectra
using SparlectraAdapters
include(joinpath(@__DIR__, "..", "others", "example_header.jl"))
require_sparlectra_app("examples/powerflow/exp_powerflow_service.jl")
using SparlectraApp

function main(;
  # the shipped 5-bus case (data/scf); examples never download a case
  # (another case works too: fetch one yourself, e.g. with
  # SparlectraAdapters.ensure_casefile("case14.m"), and use its path here)
  casefile::AbstractString = joinpath(pkgdir(Sparlectra), "data", "scf", "sp_case5.scf.json"),
  output_root::AbstractString = joinpath(@__DIR__, "..", "_out", "powerflow_service"),
)
  print_example_banner("examples/powerflow/exp_powerflow_service.jl", "starts a local PowerFlow service run, looks up its serialized result by run ID, and lists its artifacts without an HTTP server")
  request = Dict(
    "casefile" => casefile,
    "config_file" => Sparlectra.DEFAULT_SPARLECTRA_CONFIG_PATH,
    "output_root" => output_root,
    "config_overrides" => Dict(
      "power_flow.tol" => 1.0e-8,
      "power_flow.max_iter" => 80,
      "benchmark.enabled" => false,
    ),
  )

  result = start_powerflow_run(request)
  result["success"] || return result

  run_id = result["run_id"]

  # This can be called in a later Julia process to recover indexed runs.
  Base.invokelatest(refresh_powerflow_run_registry!, output_root)
  runs = list_powerflow_runs(output_root)
  stored_result = get_powerflow_result(run_id)
  artifacts = list_powerflow_artifacts(run_id)

  println("indexed runs: ", length(runs))
  println("run ID: ", run_id)
  println("stored status: ", stored_result["status"])
  for artifact in artifacts
    println(artifact["name"], " (", artifact["mime_type"], ")")
  end
  return result
end

run_example(main)
