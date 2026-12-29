# Changelog

## Version 2.4.0 - 2026-12-29

### Changed

- The APSLF workshop sets the tolerance of its power flows itself, so its
  numbers do not depend on the default of Sparlectra.
- Needs Sparlectra 2.4 and SparlectraAdapters 2.4.

## Version 2.3.0 - 2026-12-28

### Added

- Workshop on remedial actions after an outage.
- The Web UI of SparlectraApp sets the workshops up and opens them in Jupyter
  (page **Workshops**).

### Changed

- The N-2 chapter of the scenarios workshop has the numbers of `sp_case60`
  with its new line.
- The examples follow the new names of the shipped IIDM networks and read the
  Zeng case from the test data of Sparlectra.
- Needs Sparlectra 2.3 and SparlectraAdapters 2.3.

### Fixed

- The chapter lists of the two tours ran together in Jupyter.
- An update of the workshop folder on the day of a release kept the old version.
- The tests run with Julia 1.14 and later.

## Version 2.2.0 - 2026-12-28

### Changed

- The workshop texts are about half as long.
- An outage that cuts off a part with load only counts as solved; texts and
  checks of the N-1 examples follow Sparlectra 2.2.
- Needs Sparlectra 2.2 and SparlectraAdapters 2.2.

### Fixed

- Loads in the advanced and the control tour and in five control examples had
  the wrong sign and fed in.

## Version 2.1.0 - 2026-12-24

### Added

- A workshop on switching: it opens line ends, couplers and breakers in code
  and draws the network with its switches in the notebook.

### Changed

- The example `cgmes_retained_switches.jl` also opens the breaker through
  the configuration key `cgmes_import.switch_positions`.
- Needs Sparlectra 2.1 and SparlectraAdapters 2.1.

## Version 2.0.1 - 2026-12-21

### Changed

- The whole repository is licensed under AGPL-3.0-or-later, including the
  example programs; LICENSE and the SPDX headers of all files are updated.
- The workshop pages are part of the documentation of Sparlectra
  (<https://welthulk.github.io/Sparlectra.jl/workshops/>); the documentation
  of this package (`docs/make.jl`) is removed. The links between the
  workshops point to the pages there.

## Version 2.0.0 - 2026-12-21

First release of SparlectraWorkshops, with the version of the Sparlectra
release it belongs to.

### Added

- The workshops of Sparlectra as a package of their own: fourteen Literate
  sources with their warm-up files, the notebooks and the documentation
  pages generated from them (AGPL-3.0-or-later).
- The example programs of Sparlectra and their suite runners (Apache 2.0).
- The workshop installer `tools/install_workshops.jl`, which now installs
  SparlectraWorkshops next to Sparlectra and SparlectraAdapters and takes the
  notebooks from it (`--workshops-rev`, `--workshops-path`).
- The module `SparlectraWorkshops` with the paths of the material
  (`warmup_file` finds the warm-up file of a workshop).
- The documentation of the package, with every workshop as a page
  (`docs/make.jl`, <https://welthulk.github.io/SparlectraWorkshops.jl/>);
  the documentation of Sparlectra links to it.
- `tools/dev_env.jl` for a development environment against a Sparlectra
  checkout, with the environment `app_env/` for the examples that need the
  optional SparlectraApp.

### Changed

- The examples run in the environment of the package (`--project=.`) instead
  of `examples/Project.toml`; the five examples that use SparlectraApp check
  for it and say how to add it.
- The test suite of the examples and the workshops (formerly
  `examples/test/runtests.jl` of Sparlectra) is the test suite of the package.
