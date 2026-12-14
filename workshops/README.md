# Workshops

SPDX-License-Identifier: AGPL-3.0-or-later

Copyright 2023-2026 Udo Schmitz

The content of this directory (the Literate.jl sources in `lit/`, their
warm-up files in `lit/warmup/`, the notebooks in `notebooks/` and the pages
in `pages/` generated from the sources) is licensed under the GNU Affero
General Public License as published by the Free Software Foundation, either
version 3 of the License, or (at your option) any later version. The full
text is in [LICENSE](LICENSE). The rest of the repository is licensed under
the Apache License 2.0 (see the `LICENSE` file at its root).

- `lit/workshop_*.jl`: the sources, one per workshop. Edit these.
- `lit/warmup/workshop_*.jl`: the warm-up of each workshop, included by its
  second code cell through `SparlectraWorkshops.warmup_file`.
- `notebooks/workshop_*.ipynb`: the notebooks, generated, copied into a
  workshop folder by `tools/install_workshops.jl`.
- `pages/workshop_*.md`: the documentation pages, generated.

Regenerate the notebooks and the pages after editing a source:
`julia --project=docs docs/generate_notebooks.jl` from the repository root.
