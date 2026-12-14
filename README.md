# SparlectraWorkshops.jl

The workshops and the example collection of
[Sparlectra.jl](https://github.com/Welthulk/Sparlectra.jl), the power flow,
state estimation and short circuit framework in Julia, as a package of their
own:

- `workshops/`: fourteen workshops as Literate.jl sources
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
- `docs/`: the documentation (overview pages of the workshops and the
  examples, the workshop pages), its build `docs/make.jl` and the generator
  of the notebooks.

> [!NOTE]
> SparlectraWorkshops 2.0.0 requires Sparlectra 2.0.0, which is in
> preparation. Until Sparlectra 2.0.0 and SparlectraAdapters 2.0.0 are
> registered, the workshops cannot be installed from the registry.

Dependencies: Sparlectra and SparlectraAdapters (the import and export
formats). SparlectraApp is optional: five examples use it (see
[examples/README.md](examples/README.md)).

## Licences

| Directory | Licence |
|---|---|
| `workshops/` (Literate sources, warm-up files, notebooks, generated pages) | GNU Affero General Public License v3.0 or later (AGPL-3.0-or-later), see [workshops/LICENSE](workshops/LICENSE) |
| everything else: `examples/`, `src/`, `test/`, `tools/`, `docs/` | Apache License 2.0, see [LICENSE](LICENSE) |

The workshop sources carry the line
`# SPDX-License-Identifier: AGPL-3.0-or-later`; the example programs and the
other source files carry the Apache License header.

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
SparlectraWorkshops and IJulia, a Jupyter kernel for it and copies of the
notebooks. It needs Julia 1.12 or newer and runs without a project:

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

The workshops and their notebooks: [docs/src/workshops.md](docs/src/workshops.md).

## Tests

```sh
julia --project=. test/runtests.jl            # profile all, after tools/dev_env.jl
julia --project=. -e 'using Pkg; Pkg.test()'
```

Profiles: `workshops`, `install`, `all` (default).

## Documentation

The documentation of this package, with every workshop as a page:
<https://welthulk.github.io/SparlectraWorkshops.jl/>. Its sources are
[docs/src/](docs/src/) and [workshops/pages/](workshops/pages/);
`julia docs/make.jl` builds it (the header of the script names the
environment variable for a Sparlectra checkout). The documentation of
Sparlectra, its adapters and its application:
<https://welthulk.github.io/Sparlectra.jl/>.

## Development and maintenance

Sparlectra is developed and maintained by Udo Schmitz. Every change is reviewed, tested and released by the maintainer, who understands the code and is responsible for it.

AI coding tools are used as an aid during development. Substantial parts of the code were written with their assistance. No change enters a release without human review.

## License

The workshops (`workshops/`) are licensed under the GNU Affero General Public
License v3.0 or later, see [workshops/LICENSE](workshops/LICENSE); everything
else under the Apache License 2.0, see [LICENSE](LICENSE).
