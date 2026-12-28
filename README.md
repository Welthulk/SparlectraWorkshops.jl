# SparlectraWorkshops.jl

The workshops and the example collection of
[Sparlectra.jl](https://github.com/Welthulk/Sparlectra.jl), the power flow,
state estimation and short circuit framework in Julia, as a package of their
own:

- `workshops/`: sixteen workshops as Literate.jl sources
  (`workshops/lit/`), the Jupyter notebooks generated from them
  (`workshops/notebooks/`) and their documentation pages
  (`workshops/pages/`).
- `examples/`: the example programs, grouped by topic (`powerflow/`,
  `state_estimation/`, `others/`, `cgmes/`), and the suite runners
  that run a whole group (`examples/run_*_suite.jl`).
- `tools/install_workshops.jl`: the workshop installer.
- `src/`: a small module that names where the material is (`examples_dir`,
  `workshops_dir`, `lit_dir`, `notebooks_dir`, `warmup_file`,
  `workshop_names`); the notebooks use it to find the warm-up file of their
  workshop.
- `test/`: the test suite, the workshops gate: every workshop runs top to
  bottom with its assertions, every notebook cell by cell, plus the
  installer and the suite runners.
- `docs/`: the overview pages of the workshops and the examples and the
  changelog, which the Sparlectra documentation takes in together with the
  workshop pages, and the generator of the notebooks.

Dependencies: Sparlectra and SparlectraAdapters (the import and export
formats). SparlectraApp is optional: five examples use it (see
[examples/README.md](examples/README.md)).

## The workshops

Sixteen workshops as Jupyter notebooks, from a first network to state
estimation, QSTS and APSLF. The Web UI installer of
[SparlectraApp.jl](https://github.com/Welthulk/SparlectraApp.jl) has a
workshop mode (`--workshops`): one command installs Julia (if missing),
Sparlectra, SparlectraWorkshops, IJulia and the notebooks into
`~/sparlectra-workshops` and starts Jupyter.

Linux/macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/Welthulk/SparlectraApp.jl/main/tools/install_webui.sh | sh -s -- --workshops
```

Windows (PowerShell):

```powershell
iwr -useb https://raw.githubusercontent.com/Welthulk/SparlectraApp.jl/main/tools/install_webui.bat -OutFile install_webui.bat; .\install_webui.bat --workshops
```

The workshop mode downloads and runs
[tools/install_workshops.jl](tools/install_workshops.jl) of this repository;
its options and the start from a checkout:
[Installing the workshops](#installing-the-workshops). Every workshop is also
a page of the [Sparlectra documentation](https://welthulk.github.io/Sparlectra.jl/workshops/).

| Workshop | Notebook | Page |
|---|---|---|
| **Tour, basic**: first network, model editing, Q-limits, slack types, OLTC and Q(U) control | [workshop_tour.ipynb](workshops/notebooks/workshop_tour.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour/) |
| **Tour, advanced**: remote voltage control, HVDC link, state estimation, FACTS incl. UPFC, N-1, threaded sweeps | [workshop_tour_advanced.ipynb](workshops/notebooks/workshop_tour_advanced.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour_advanced/) |
| **Transformer control**: parallel units, master/slave groups, CGMES RegulatingControl | [workshop_tour_control.ipynb](workshops/notebooks/workshop_tour_control.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour_control/) |
| **Foreign formats**: CGMES (anatomy of a delivery, bus-branch and node-breaker import, SV validation, export round trip), PowSyBl IIDM compared with OpenLoadFlow | [workshop_tour_cgmes.ipynb](workshops/notebooks/workshop_tour_cgmes.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_tour_cgmes/) |
| **Slack types and short circuit**: ideal, external grid, distributed slack, IEC 60909-0 currents | [workshop_slack_short_circuit.ipynb](workshops/notebooks/workshop_slack_short_circuit.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_slack_short_circuit/) |
| **Distributed slack**: participation weights, normalization, fallback | [workshop_distributed_slack.ipynb](workshops/notebooks/workshop_distributed_slack.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_distributed_slack/) |
| **Transformer taps**: OLTC, PST, X(α) characteristic, 3WT star equivalent | [workshop_transformers.ipynb](workshops/notebooks/workshop_transformers.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_transformers/) |
| **FACTS flow control**: TCSC to UPFC | [workshop_series_compensation.ipynb](workshops/notebooks/workshop_series_compensation.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_series_compensation/) |
| **Switching**: line ends, a busbar coupler, a part cut off, CGMES breakers, the network drawn with its switches | [workshop_switching.ipynb](workshops/notebooks/workshop_switching.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_switching/) |
| **Scenarios and N-1 screening** | [workshop_scenarios.ipynb](workshops/notebooks/workshop_scenarios.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_scenarios/) |
| **Remedial actions**: one action after an outage, a list over a whole N-1, how much load, generation shifted between two units, actions in the case file | [workshop_remedial_actions.ipynb](workshops/notebooks/workshop_remedial_actions.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_remedial_actions/) |
| **QSTS**: a day on sp_case14, snapshot run and sequential run with tap and bank controllers | [workshop_qsts.ipynb](workshops/notebooks/workshop_qsts.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_qsts/) |
| **State estimation**: measurement sets, observability, WLS, bad data | [workshop_state_estimation.ipynb](workshops/notebooks/workshop_state_estimation.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_state_estimation/) |
| **SE bad data and parameter estimation**: normalized residuals, sequential elimination, robust estimation, shunt estimation | [workshop_se_diagnostics.ipynb](workshops/notebooks/workshop_se_diagnostics.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_se_diagnostics/) |
| **SE taps, phasors and topology**: J and its degrees of freedom, tap estimation, PMU phasors, topology errors, islands | [workshop_se_taps.ipynb](workshops/notebooks/workshop_se_taps.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_se_taps/) |
| **APSLF**: analytic power-series solver on a Sparlectra model, convergence radius as a loadability margin, hybrid start | [workshop_apslf.ipynb](workshops/notebooks/workshop_apslf.ipynb) | [page](https://welthulk.github.io/Sparlectra.jl/generated/workshop_apslf/) |

## Licences

The whole repository (workshops, examples, sources, tests, tools and
documentation) is licensed under the GNU Affero General Public License v3.0
or later (AGPL-3.0-or-later), see [LICENSE](LICENSE). Every source file
carries the line `# SPDX-License-Identifier: AGPL-3.0-or-later`. Versions up
to 2.0.0 licensed everything outside `workshops/` under the Apache License
2.0.

## Installation

The package needs Julia 1.12 or newer.

```julia
using Pkg
Pkg.add("SparlectraWorkshops")
Pkg.add("SparlectraApp")   # optional: the five examples that use the application package
```

From a checkout, for development against a Sparlectra checkout (the
manifest is not tracked):

```sh
git clone https://github.com/Welthulk/SparlectraWorkshops.jl
cd SparlectraWorkshops.jl
SPARLECTRA_PATH=../Sparlectra julia tools/dev_env.jl
```

`tools/dev_env.jl` develops Sparlectra and SparlectraAdapters from
`SPARLECTRA_PATH` (default: the folder `Sparlectra` next to the checkout)
into the environment of the package. With a SparlectraApp checkout
(`SPARLECTRA_APP_PATH`, default: the folder `SparlectraApp.jl` next to the
checkout, else `app/` of the Sparlectra checkout) it also writes the
environment `app_env/` for the examples that use SparlectraApp. The header of
the script describes `--allow-version-mismatch` for a checkout before the
version bump.

## Running the examples

From the repository root:

```sh
julia --project=. examples/powerflow/matpower_import.jl
julia --project=. examples/run_powerflow_suite.jl
julia --project=. examples/run_state_estimation_suite.jl
julia --project=. examples/run_others_suite.jl
julia --project=. examples/run_short_circuit_suite.jl
```

The suite runners write a summary (CSV and Markdown) and one log per example
to `examples/_out/<suite>/`; `--help` and `--list` show their options.
Details and the examples that need SparlectraApp:
[examples/README.md](examples/README.md) and
[docs/src/examples_overview.md](docs/src/examples_overview.md).

## Installing the workshops

The notebooks run in Jupyter or VS Code, in a workshop folder that the
installer sets up: a Julia environment with Sparlectra, SparlectraAdapters,
SparlectraWorkshops, SparlectraDiagram (the drawing in the switching
workshop) and IJulia, a Jupyter kernel for it and copies of the
notebooks. The workshop mode of the Web UI installer (see above) runs it;
from a checkout it runs directly. It needs Julia 1.12 or newer and runs
without a project:

```sh
julia tools/install_workshops.jl
```

Options: `--dir <folder>` for another folder than `~/sparlectra-workshops`,
`--rev <branch>` or `--path <checkout>` for Sparlectra and SparlectraAdapters
from a branch or a local checkout, `--workshops-rev <branch>` or
`--workshops-path <checkout>` for SparlectraWorkshops, `--no-start` to set
up only. Without the options the registered releases are installed. Without
a Jupyter installation IJulia offers to install one. In VS Code, open the
folder and select the kernel "Sparlectra workshops (<folder> <hash>)": every
workshop folder gets its own kernel, and the installer prints its name.
Running the installer again updates the packages and the notebooks; a
notebook you changed is kept next to the new copy as
`<name>.ipynb.<date>-<time>.bak`.

How a workshop is edited and its notebook regenerated: [docs/src/workshops.md](docs/src/workshops.md).

## Tests

```sh
julia --project=. test/runtests.jl            # profile all, after tools/dev_env.jl
julia --project=. -e 'using Pkg; Pkg.test()'
```

Profiles: `workshops`, `install`, `all` (default).

## Documentation

The workshops and the examples are part of the Sparlectra documentation, with
every workshop as a page:
<https://welthulk.github.io/Sparlectra.jl/workshops/>. Its sources in this
repository are [docs/src/](docs/src/) and [workshops/pages/](workshops/pages/);
`docs/make.jl` of Sparlectra.jl builds them with a checkout of this
repository next to its own.

## Development and maintenance

Sparlectra is developed and maintained by Udo Schmitz. Every change is reviewed, tested and released by the maintainer, who understands the code and is responsible for it.

AI coding tools are used as an aid during development. Substantial parts of the code were written with their assistance. No change enters a release without human review.

## License

GNU Affero General Public License v3.0 or later, see [LICENSE](LICENSE).
Versions up to 2.0.0 licensed everything outside `workshops/` under the
Apache License 2.0. Other licence terms are available on request.
