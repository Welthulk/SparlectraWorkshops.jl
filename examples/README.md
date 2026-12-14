# Examples

The example programs of Sparlectra, licensed under the Apache License 2.0
(see `LICENSE` at the root of this repository). They run in the environment
of this package, from the repository root:

```bash
julia --project=. examples/powerflow/matpower_import.jl
```

## Local examples configuration

With `--project=.` the user configuration of the examples is
`config/configuration.yaml` in the repository root, the
`config/configuration.yaml` of the active project. Copy
`src/config/configuration.yaml.example` of Sparlectra there and adjust local
settings. The folder is ignored by Git. `SPARLECTRA_CONFIGURATION_YAML` names
another file for a single run.

## Running the example suites

The example programs are grouped into topic subfolders (`powerflow/`,
`state_estimation/`, `others/`, `cgmes/`, `dtf/`). The suite runners execute
a whole group of examples in fresh subprocesses and write a summary (CSV +
Markdown) plus per-example logs to `examples/_out/<suite>/`:

```bash
julia --project=. examples/run_powerflow_suite.jl
julia --project=. examples/run_state_estimation_suite.jl
julia --project=. examples/run_others_suite.jl
julia --project=. examples/run_short_circuit_suite.jl
```

Heavy or optional examples are skipped by default (`--include-heavy` /
`--include-optional` enables them); see `--help` and `--list` for all options.
DTF validation examples are covered by `examples/run_val_dtf_suite.jl`, the
CGMES examples by `examples/run_cgmes_suite.jl` and the parallel demos by
`examples/run_parallel_suite.jl`.

## Examples that need SparlectraApp

Five examples use SparlectraApp (service layer, Web UI, `run_sparlectra_api`):
`powerflow/exp_programmatic_api.jl`, `powerflow/exp_powerflow_service.jl`,
`powerflow/exp_current_iteration_start.jl`,
`powerflow/qlimit_large_case_mode_comparison.jl` and
`others/exp_diagnose_self_check.jl`. SparlectraApp is an optional dependency
of this package (a weak dependency), and Julia does not load a weak
dependency of the active project. Two ways to provide it:

- In a checkout, `julia tools/dev_env.jl` writes the environment `app_env/`
  with Sparlectra, SparlectraAdapters and SparlectraApp
  (`SPARLECTRA_APP_PATH` names the SparlectraApp checkout). Run such an
  example with `julia --project=app_env examples/<file>.jl`; the suite
  runners use `app_env/` for these examples by themselves.
- In any other environment, `using Pkg; Pkg.add("SparlectraApp")` and run the
  example there.

Without SparlectraApp the examples stop with a message that says this, and
the suite runners report them as `skipped_missing_dependency`.

## Standalone scripts

Two scripts under `examples/others/` are not part of a suite:
`apslf_vs_nr_timing.jl` (solve-time table, CSV and SVG of the APSLF solver
against the rectangular Newton solver on the shipped `sp_` cases and
synthetic tiled grids, written to `examples/_out/apslf_vs_nr_timing/`) and
`apslf_pv_diagnostic.jl` (four checks that name the layer on which an APSLF
solve of a network with PV buses fails on a given machine).
`examples/precompile_workshop_smoke.jl` runs the programmatic path of the
workshop notebooks once as a plain script.
