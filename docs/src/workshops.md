# Workshops

Fourteen workshops, each a Literate.jl source in `workshops/lit/` with a
warm-up file in `workshops/lit/warmup/`, from which the notebooks in
`workshops/notebooks/` and the pages in `workshops/pages/` are generated. The
workshops are licensed under the GNU Affero General Public License v3.0 or
later (see `workshops/LICENSE`).

## Setting up a workshop folder

The notebooks run in Jupyter or VS Code, in a folder that the workshop
installer sets up: a Julia environment with Sparlectra, SparlectraAdapters,
SparlectraWorkshops and IJulia, a Jupyter kernel for it and copies of the
notebooks. It needs Julia 1.12 or newer:

```sh
julia tools/install_workshops.jl [--dir <folder>] [--no-start]
```

`--rev <branch>` or `--path <checkout>` take Sparlectra and
SparlectraAdapters from a branch or a local checkout,
`--workshops-rev <branch>` or `--workshops-path <checkout>` take
SparlectraWorkshops from a branch or a local checkout; without them the
registered releases are installed. Every workshop folder gets its own
kernel, "Sparlectra workshops (<folder> <hash>)". Running the installer
again updates the packages and the notebooks; a notebook you changed is kept
next to the new copy as `<name>.ipynb.<date>-<time>.bak`.

The first cell of each notebook checks that Sparlectra and
SparlectraWorkshops are installed. The second cell, the warm-up, defines what
the chapters share and includes the warm-up file of the workshop
(`SparlectraWorkshops.warmup_file`), which compiles every path the chapters
use once.

## The notebooks

| Notebook | Page | Content |
|---|---|---|
| [workshop_tour.ipynb](../../workshops/notebooks/workshop_tour.ipynb) | [page](../../workshops/pages/workshop_tour.md) | **Tour, basic**: first network, model editing, Q-limits, slack types, OLTC and Q(U) control |
| [workshop_tour_advanced.ipynb](../../workshops/notebooks/workshop_tour_advanced.ipynb) | [page](../../workshops/pages/workshop_tour_advanced.md) | **Tour, advanced**: remote voltage control, HVDC link, state estimation, FACTS incl. UPFC, N-1, threaded sweeps |
| [workshop_tour_control.ipynb](../../workshops/notebooks/workshop_tour_control.ipynb) | [page](../../workshops/pages/workshop_tour_control.md) | **Transformer control**: parallel units, master/slave groups, CGMES RegulatingControl |
| [workshop_tour_cgmes.ipynb](../../workshops/notebooks/workshop_tour_cgmes.ipynb) | [page](../../workshops/pages/workshop_tour_cgmes.md) | **Foreign formats**: CGMES (anatomy of a delivery, bus-branch and node-breaker import, SV validation, export round trip), PowSyBl IIDM compared with OpenLoadFlow, a DTF deck with its outage records |
| [workshop_slack_short_circuit.ipynb](../../workshops/notebooks/workshop_slack_short_circuit.ipynb) | [page](../../workshops/pages/workshop_slack_short_circuit.md) | **Slack types and short circuit**: ideal, external grid, distributed slack, IEC 60909-0 currents |
| [workshop_distributed_slack.ipynb](../../workshops/notebooks/workshop_distributed_slack.ipynb) | [page](../../workshops/pages/workshop_distributed_slack.md) | **Distributed slack**: participation weights, normalization, fallback |
| [workshop_transformers.ipynb](../../workshops/notebooks/workshop_transformers.ipynb) | [page](../../workshops/pages/workshop_transformers.md) | **Transformer taps**: OLTC, PST, X(α) characteristic, 3WT star equivalent |
| [workshop_series_compensation.ipynb](../../workshops/notebooks/workshop_series_compensation.ipynb) | [page](../../workshops/pages/workshop_series_compensation.md) | **FACTS flow control**: TCSC to UPFC |
| [workshop_scenarios.ipynb](../../workshops/notebooks/workshop_scenarios.ipynb) | [page](../../workshops/pages/workshop_scenarios.md) | **Scenarios and N-1 screening** |
| [workshop_qsts.ipynb](../../workshops/notebooks/workshop_qsts.ipynb) | [page](../../workshops/pages/workshop_qsts.md) | **QSTS**: a day on sp_case14, snapshot run and sequential run with tap and bank controllers |
| [workshop_state_estimation.ipynb](../../workshops/notebooks/workshop_state_estimation.ipynb) | [page](../../workshops/pages/workshop_state_estimation.md) | **State estimation**: measurement sets, observability, WLS, bad data |
| [workshop_se_diagnostics.ipynb](../../workshops/notebooks/workshop_se_diagnostics.ipynb) | [page](../../workshops/pages/workshop_se_diagnostics.md) | **SE bad data and parameter estimation**: normalized residuals, sequential elimination, robust estimation, shunt estimation |
| [workshop_se_taps.ipynb](../../workshops/notebooks/workshop_se_taps.ipynb) | [page](../../workshops/pages/workshop_se_taps.md) | **SE taps, phasors and topology**: J and its degrees of freedom, tap estimation, PMU phasors, topology errors, islands |
| [workshop_apslf.ipynb](../../workshops/notebooks/workshop_apslf.ipynb) | [page](../../workshops/pages/workshop_apslf.md) | **APSLF**: analytic power-series solver on a Sparlectra model, convergence radius as a loadability margin, hybrid start |

## Editing a workshop

Do not edit the `.ipynb` files or the pages directly: they are generated.
Edit the Literate.jl source in `workshops/lit/` and regenerate both with

```sh
julia --project=docs docs/generate_notebooks.jl
```

`tools/workshop_uses_comments.jl` keeps the `## uses:` line and the guard of
every code cell that takes a name from another cell; the test suite checks
that the lines are current, runs every workshop top to bottom with its
assertions and every notebook cell by cell.
