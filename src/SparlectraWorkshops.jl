# Copyright 2023-2026 Udo Schmitz
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# file: src/SparlectraWorkshops.jl
# purpose: the package of the Sparlectra workshops and examples. The material
#          itself is files: the example programs under examples/ and the
#          workshops under workshops/ (Literate sources, their warm-up files
#          and the notebooks generated from them). The module only names
#          where these files are, so a notebook finds the warm-up file of its
#          workshop and the test suite and the tools find the material of
#          the installed package, wherever Pkg put it.
module SparlectraWorkshops

export examples_dir, workshops_dir, lit_dir, notebooks_dir, warmup_file, workshop_names

# the root of this package (the folder with Project.toml)
const ROOT = normpath(joinpath(@__DIR__, ".."))

"""
    examples_dir() -> String

The folder of the example programs and their suite runners
(`examples/run_*_suite.jl`).
"""
examples_dir() = joinpath(ROOT, "examples")

"""
    workshops_dir() -> String

The folder of the workshops (AGPL-3.0-or-later): `lit/` with the Literate
sources, `notebooks/` with the notebooks generated from them and `pages/`
with the generated documentation pages.
"""
workshops_dir() = joinpath(ROOT, "workshops")

"""
    lit_dir() -> String

The Literate sources of the workshops (`workshop_*.jl`); the warm-up files
are in its subfolder `warmup/`.
"""
lit_dir() = joinpath(workshops_dir(), "lit")

"""
    notebooks_dir() -> String

The workshop notebooks (`workshop_*.ipynb`) that the workshop installer
copies into a workshop folder.
"""
notebooks_dir() = joinpath(workshops_dir(), "notebooks")

"""
    warmup_file(name) -> String

The warm-up file of the workshop `name` (for example `"workshop_tour"`):
the code that compiles every path of the workshop once. The first code cell
of each workshop includes it. Throws an `ArgumentError` for a name without a
warm-up file.
"""
function warmup_file(name::AbstractString)::String
  path = joinpath(lit_dir(), "warmup", string(name, ".jl"))
  isfile(path) || throw(ArgumentError("no warm-up file for workshop \"$(name)\" in $(dirname(path)); known: $(join(workshop_names(), ", "))"))
  return path
end

"""
    workshop_names() -> Vector{String}

The names of the workshops, sorted: the Literate sources
`workshop_*.jl` without the extension.
"""
workshop_names() = sort!([splitext(f)[1] for f in readdir(lit_dir()) if startswith(f, "workshop_") && endswith(f, ".jl")])

end # module
