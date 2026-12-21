# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023–2026 Udo Schmitz

# Date: 2026-05-18
# file: examples/powerflow/example_voltage_dependent_control_rectangular.jl
# purpose: runs the voltage-dependent control (Q(U)/P(U)) demo via run_voltage_dependent_control_demo, optionally plotting the control curve

using Sparlectra

include(joinpath(@__DIR__, "..", "others", "example_header.jl"))

function main(args = ARGS)
  print_example_banner("examples/powerflow/example_voltage_dependent_control_rectangular.jl", "runs the voltage-dependent control (Q(U)/P(U)) demo via run_voltage_dependent_control_demo, optionally plotting the control curve")
  config_file = Sparlectra.configuration_path_from_inputs(
    env_var = "SPARLECTRA_CONFIGURATION_YAML",
    fallback_paths = [something(Sparlectra.user_config_path(), "")],
  )
  plot_curve = any(==("--plot"), args) ? true : (any(==("--no-plot"), args) ? false : nothing)
  return Sparlectra.run_voltage_dependent_control_demo(; config_file = config_file, plot_curve = plot_curve)
end

run_example(main, ARGS)

