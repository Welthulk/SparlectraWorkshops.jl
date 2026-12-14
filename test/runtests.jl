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

# file: test/runtests.jl
# purpose: test suite of SparlectraWorkshops, the workshops gate: the
#          Literate workshops and their notebooks, the DTF validation
#          examples, the workshop installer and the example suite runners,
#          one group per test file. Profiles: workshops (the workshops
#          alone), dtf (the DTF validation examples), install (installer and
#          suite runners), all (default, every group). Runs with Pkg.test or,
#          after tools/dev_env.jl, with
#          julia --project=. test/runtests.jl [profile]
using Sparlectra
using SparlectraAdapters
using SparlectraWorkshops
using Test
using Logging
using Printf

ENV["LC_ALL"] = "C.UTF-8"
# Default Web UI state (runs, operation log) of anything an example starts
# goes to a temporary folder, never into the state folder of the user
const EXAMPLES_TEST_STATE_ROOT = mktempdir()
ENV["XDG_STATE_HOME"] = EXAMPLES_TEST_STATE_ROOT
ENV["LOCALAPPDATA"] = EXAMPLES_TEST_STATE_ROOT

# Warnings the packages raise on purpose while an example runs are not part
# of the report (same filter as the other suites); SPARLECTRA_TEST_SHOW_WARNINGS=1
# shows them. Errors and anything logged outside the packages still reach stderr.
struct QuietPackageWarnings <: Logging.AbstractLogger
  inner::Logging.AbstractLogger
end
_logged_from_package(m) = m isa Module && string(Base.moduleroot(m)) in ("Sparlectra", "SparlectraAdapters", "SparlectraApp")
Logging.min_enabled_level(l::QuietPackageWarnings) = Logging.min_enabled_level(l.inner)
Logging.catch_exceptions(l::QuietPackageWarnings) = Logging.catch_exceptions(l.inner)
function Logging.shouldlog(l::QuietPackageWarnings, level, _module, group, id)
  level == Logging.Warn && _logged_from_package(_module) && return false
  return Logging.shouldlog(l.inner, level, _module, group, id)
end
Logging.handle_message(l::QuietPackageWarnings, args...; kwargs...) = Logging.handle_message(l.inner, args...; kwargs...)
const SHOW_PACKAGE_WARNINGS = get(ENV, "SPARLECTRA_TEST_SHOW_WARNINGS", "0") == "1"
global_logger(SHOW_PACKAGE_WARNINGS ? ConsoleLogger(stderr, Logging.Warn) : QuietPackageWarnings(ConsoleLogger(stderr, Logging.Warn)))

# the group report (run_profile_group, quiet output, skipped lines), taken over
# from the test runner of Sparlectra
include(joinpath(@__DIR__, "test_runner_helpers.jl"))

struct TestGroup
  name::String
  files::Vector{String}
  runners::Vector{Symbol}
end

const TEST_GROUPS = TestGroup[
  TestGroup("workshops", ["test_workshops.jl"], [:run_workshop_tests]),
  TestGroup("dtf_examples", ["test_dtf_for002_validation_example.jl", "test_dtf_for002_outage_validation_example.jl"], [:run_dtf_for002_validation_example_tests, :run_dtf_for002_outage_validation_example_tests]),
  TestGroup("legacy_dtf_matpower_export_validation_example", ["test_legacy_dtf_matpower_export_validation_example.jl"], [:run_legacy_dtf_matpower_export_validation_example_tests]),
  TestGroup("workshop_installer", ["test_workshop_installer.jl"], [:run_workshop_installer_tests]),
  TestGroup("example_infra", ["test_example_suites.jl"], [:run_example_suite_infra_tests]),
]

const TEST_PROFILES = Dict{Symbol,Vector{String}}(
  :workshops => ["workshops"],
  :dtf => ["dtf_examples", "legacy_dtf_matpower_export_validation_example"],
  :install => ["workshop_installer", "example_infra"],
  :all => String[g.name for g in TEST_GROUPS],
)

function main()
  profile = Symbol(isempty(ARGS) ? get(ENV, "SPARLECTRA_TEST_PROFILE", "all") : ARGS[1])
  haskey(TEST_PROFILES, profile) || error("unknown profile $(profile); allowed: " * join(string.(sort(collect(keys(TEST_PROFILES)))), ", "))
  groups = [g for name in TEST_PROFILES[profile] for g in TEST_GROUPS if g.name == name]
  done = Set{String}()
  for g in groups, f in g.files
    f in done && continue
    include(f)
    push!(done, f)
  end
  @testset "SparlectraWorkshops $(profile) profile" begin
    for (i, g) in enumerate(groups)
      run_profile_group(i, length(groups), g.name, () -> foreach(r -> Base.invokelatest(Base.invokelatest(getfield, @__MODULE__, r)), g.runners))
    end
  end
end

Base.invokelatest(main)
