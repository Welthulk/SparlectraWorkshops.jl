# Workshops

Sixteen workshops, each a Literate.jl source in `workshops/lit/` with a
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

The Web UI of SparlectraApp does the same on its **Workshops** page and opens
the notebooks in Jupyter.

The first cell of each notebook checks that Sparlectra and
SparlectraWorkshops are installed. The second cell, the warm-up, defines what
the chapters share and includes the warm-up file of the workshop
(`SparlectraWorkshops.warmup_file`), which compiles every path the chapters
use once.

## The notebooks

| Notebook | Page | Content |
|---|---|---|
| [workshop_tour.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour.ipynb) | [page](generated/workshop_tour.md) | **Tour, basic**: first network, model editing, Q-limits, slack types, OLTC and Q(U) control |
| [workshop_tour_advanced.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_advanced.ipynb) | [page](generated/workshop_tour_advanced.md) | **Tour, advanced**: remote voltage control, HVDC link, state estimation, FACTS incl. UPFC, N-1, threaded sweeps |
| [workshop_tour_control.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_control.ipynb) | [page](generated/workshop_tour_control.md) | **Transformer control**: parallel units, master/slave groups, CGMES RegulatingControl |
| [workshop_tour_cgmes.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_tour_cgmes.ipynb) | [page](generated/workshop_tour_cgmes.md) | **Foreign formats**: CGMES (anatomy of a delivery, bus-branch and node-breaker import, SV validation, export round trip), PowSyBl IIDM compared with OpenLoadFlow |
| [workshop_slack_short_circuit.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_slack_short_circuit.ipynb) | [page](generated/workshop_slack_short_circuit.md) | **Slack types and short circuit**: ideal, external grid, distributed slack, IEC 60909-0 currents |
| [workshop_distributed_slack.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_distributed_slack.ipynb) | [page](generated/workshop_distributed_slack.md) | **Distributed slack**: participation weights, normalization, fallback |
| [workshop_transformers.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_transformers.ipynb) | [page](generated/workshop_transformers.md) | **Transformer taps**: OLTC, PST, X(α) characteristic, 3WT star equivalent |
| [workshop_series_compensation.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_series_compensation.ipynb) | [page](generated/workshop_series_compensation.md) | **FACTS flow control**: TCSC to UPFC |
| [workshop_switching.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_switching.ipynb) | [page](generated/workshop_switching.md) | **Switching**: line ends, a busbar coupler, a part cut off, CGMES breakers, the network drawn with its switches |
| [workshop_scenarios.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_scenarios.ipynb) | [page](generated/workshop_scenarios.md) | **Scenarios and N-1 screening** |
| [workshop_remedial_actions.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_remedial_actions.ipynb) | [page](generated/workshop_remedial_actions.md) | **Remedial actions**: one action after an outage, a list over a whole N-1, how much load, generation shifted between two units, actions in the case file |
| [workshop_qsts.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_qsts.ipynb) | [page](generated/workshop_qsts.md) | **QSTS**: a day on sp_case14, snapshot run and sequential run with tap and bank controllers |
| [workshop_state_estimation.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_state_estimation.ipynb) | [page](generated/workshop_state_estimation.md) | **State estimation**: measurement sets, observability, WLS, bad data |
| [workshop_se_diagnostics.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_se_diagnostics.ipynb) | [page](generated/workshop_se_diagnostics.md) | **SE bad data and parameter estimation**: normalized residuals, sequential elimination, robust estimation, shunt estimation |
| [workshop_se_taps.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_se_taps.ipynb) | [page](generated/workshop_se_taps.md) | **SE taps, phasors and topology**: J and its degrees of freedom, tap estimation, PMU phasors, topology errors, islands |
| [workshop_apslf.ipynb](https://github.com/Welthulk/SparlectraWorkshops.jl/blob/main/workshops/notebooks/workshop_apslf.ipynb) | [page](generated/workshop_apslf.md) | **APSLF**: analytic power-series solver on a Sparlectra model, convergence radius as a loadability margin, hybrid start |

## Editing a workshop

Do not edit the `.ipynb` files or the pages directly: they are generated.
Edit the Literate.jl source in `workshops/lit/` and regenerate both with

```sh
julia --project=docs docs/generate_notebooks.jl
```

The pages, this overview, the examples overview and the changelog are part
of the Sparlectra documentation: `docs/make.jl` of Sparlectra.jl takes them
from a checkout of SparlectraWorkshops.jl next to its own
(`SPARLECTRA_WORKSHOPS_PATH` names another one), and the workshop pages run
their code during that build.

`tools/workshop_uses_comments.jl` keeps the `## uses:` line and the guard of
every code cell that takes a name from another cell; the test suite checks
that the lines are current, runs every workshop top to bottom with its
assertions and every notebook cell by cell.
