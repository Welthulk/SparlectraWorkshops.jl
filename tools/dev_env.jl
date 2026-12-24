# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: tools/dev_env.jl
# purpose: development environment of this checkout. Develops Sparlectra and
#          SparlectraAdapters from a Sparlectra checkout into the manifest of
#          this package (Manifest.toml, ignored by Git), so the examples and
#          the tests run against that checkout:
#            julia tools/dev_env.jl [--allow-version-mismatch]
#            julia --project=. test/runtests.jl
#          SPARLECTRA_PATH names the Sparlectra checkout (default: the
#          folder Sparlectra next to this checkout). SparlectraApp is no
#          dependency of this package; a few examples use its service API,
#          so the script puts it into a second environment, app_env/
#          (ignored), with
#          Sparlectra, SparlectraAdapters and SparlectraApp from the same
#          checkouts. The examples that need SparlectraApp run there
#          (`julia --project=app_env examples/...`), and the suite runners
#          use it for them. SPARLECTRA_APP_PATH names the SparlectraApp
#          checkout (default: the folder SparlectraApp.jl next to this
#          checkout); without
#          one, app_env/ is not written.
#          --allow-version-mismatch: a checkout whose package versions are
#          outside the [compat] entries of Project.toml (for example a branch
#          before the version bump) is refused by Pkg. With this option the
#          script resolves in a temporary copy of Project.toml without those
#          compat entries and copies the manifest back; Project.toml stays
#          unchanged. Pkg.test and Pkg.instantiate resolve again and refuse
#          such a manifest, `julia --project=. test/runtests.jl` runs on it.
#          --target <folder>: writes a separate environment into that folder
#          instead and leaves this checkout untouched: the dependencies of
#          this package and its test dependencies as direct dependencies,
#          SparlectraWorkshops itself from this checkout, Sparlectra and
#          SparlectraAdapters from SPARLECTRA_PATH and SparlectraApp from
#          SPARLECTRA_APP_PATH (required in this mode), all four as
#          [sources] by path. The workshops gate of Sparlectra
#          (sh tools/run_gates.sh workshops) builds such an environment in a
#          temporary folder and runs test/runtests.jl of this checkout in it:
#            julia tools/dev_env.jl --target <folder>
#            julia --project=<folder> test/runtests.jl

using Pkg
using TOML

const ROOT = normpath(joinpath(@__DIR__, ".."))
const APP_ENV = joinpath(ROOT, "app_env")
const DEV_NAMES = ("Sparlectra", "SparlectraAdapters", "SparlectraApp")
# SparlectraApp is not in Project.toml; its UUID for the example environments
const APP_UUID = "2e39659a-4f4c-4326-b34e-e3df865cea74"

function checkout(var::String, defaults::Vector{String})::Union{Nothing,String}
  given = strip(get(ENV, var, ""))
  if !isempty(given)
    isfile(joinpath(given, "Project.toml")) || error("$(var)=$(given) is not a package checkout (no Project.toml)")
    return abspath(expanduser(given))
  end
  for d in defaults
    isfile(joinpath(d, "Project.toml")) && return abspath(d)
  end
  return nothing
end

# Develops `specs` into the environment `env`. With `relax`, the compat
# entries of the developed packages are dropped in a temporary copy of the
# project, which is resolved instead; its manifest is copied back.
function develop_into(env::String, specs::Vector{PackageSpec}, names::Vector{String}; relax::Bool)
  if !relax
    Pkg.activate(env)
    try
      Pkg.develop(specs)
    catch err
      # the expected failure: a checkout version outside [compat]
      err isa Pkg.Resolve.ResolverError || rethrow()
      println(stderr, "\nPkg refused the checkout versions: ", sprint(showerror, err))
      println(stderr, "A checkout before the version bump needs --allow-version-mismatch (see the header of this file).")
      exit(1)
    end
    return nothing
  end
  tmp = mktempdir()
  project = TOML.parsefile(joinpath(env, "Project.toml"))
  compat = get(project, "compat", Dict{String,Any}())
  for n in names
    delete!(compat, n)
  end
  open(io -> TOML.print(io, project), joinpath(tmp, "Project.toml"), "w")
  isdir(joinpath(env, "src")) && cp(joinpath(env, "src"), joinpath(tmp, "src"))
  Pkg.activate(tmp)
  Pkg.develop(specs)
  cp(joinpath(tmp, "Manifest.toml"), joinpath(env, "Manifest.toml"); force = true)
  Pkg.activate(env)
  println("Manifest of ", env, " written without the compat entries of ", join(names, ", "), " (--allow-version-mismatch)")
  return nothing
end

# --target: a separate environment in `target` with every dependency of this
# package (and Test) as a direct dependency, so a test file loads any of
# them as with --project=<this checkout>, and the four packages by path
function write_target_env(target::String, sp::String, adapters::String, app::String)
  root = TOML.parsefile(joinpath(ROOT, "Project.toml"))
  deps = Dict{String,Any}(root["deps"])
  merge!(deps, root["extras"])
  deps["SparlectraApp"] = APP_UUID
  deps["SparlectraWorkshops"] = root["uuid"]
  sources = Dict{String,Any}(
    "SparlectraWorkshops" => Dict("path" => ROOT),
    "Sparlectra" => Dict("path" => sp),
    "SparlectraAdapters" => Dict("path" => adapters),
    "SparlectraApp" => Dict("path" => app),
  )
  # SparlectraBatch and SparlectraDiagram, when SparlectraApp depends on them
  # (since 2.0.1), come from lib/ of the same Sparlectra checkout
  app_deps = TOML.parsefile(joinpath(app, "Project.toml"))["deps"]
  for name in ("SparlectraBatch", "SparlectraDiagram")
    haskey(app_deps, name) || continue
    path = joinpath(sp, "lib", name)
    isfile(joinpath(path, "Project.toml")) || error("SparlectraApp depends on $(name), the checkout $(sp) has no lib/$(name)")
    deps[name] = app_deps[name]
    sources[name] = Dict("path" => path)
  end
  mkpath(target)
  rm(joinpath(target, "Manifest.toml"); force = true)
  open(joinpath(target, "Project.toml"), "w") do io
    TOML.print(io, Dict{String,Any}("deps" => deps, "sources" => sources); sorted = true)
  end
  Pkg.activate(target) do
    Pkg.resolve()
    Pkg.instantiate()
  end
  println("dev_env: environment ", target, " with SparlectraWorkshops from ", ROOT, ", Sparlectra from ", sp, " and SparlectraApp from ", app)
  return 0
end

function main(args::Vector{String})
  relax = "--allow-version-mismatch" in args
  target = nothing
  unknown = String[]
  i = 1
  while i <= length(args)
    if args[i] == "--target"
      i < length(args) || error("--target needs a folder")
      target = abspath(args[i+1])
      i += 2
    else
      args[i] == "--allow-version-mismatch" || push!(unknown, args[i])
      i += 1
    end
  end
  isempty(unknown) || error("unknown argument(s): $(join(unknown, " ")); usage: julia tools/dev_env.jl [--allow-version-mismatch] [--target <folder>]")

  parent = dirname(rstrip(ROOT, '/'))
  sp = checkout("SPARLECTRA_PATH", [joinpath(parent, "Sparlectra")])
  sp === nothing && error("no Sparlectra checkout: set SPARLECTRA_PATH or put one into $(joinpath(parent, "Sparlectra"))")
  adapters = joinpath(sp, "lib", "SparlectraAdapters")
  isfile(joinpath(adapters, "Project.toml")) || error("$(sp) has no lib/SparlectraAdapters")
  if target !== nothing
    app = checkout("SPARLECTRA_APP_PATH", [joinpath(parent, "SparlectraApp.jl")])
    app === nothing && error("--target needs a SparlectraApp checkout: set SPARLECTRA_APP_PATH or put one into $(joinpath(parent, "SparlectraApp.jl"))")
    return write_target_env(target, sp, adapters, app)
  end
  println("Sparlectra and SparlectraAdapters from ", sp)
  develop_into(ROOT, [PackageSpec(path = sp), PackageSpec(path = adapters)], ["Sparlectra", "SparlectraAdapters"]; relax = relax)
  Pkg.precompile()

  app = checkout("SPARLECTRA_APP_PATH", [joinpath(parent, "SparlectraApp.jl")])
  if app === nothing
    println("No SparlectraApp checkout (SPARLECTRA_APP_PATH): app_env/ is not written; the examples that need SparlectraApp are skipped by the suite runners.")
    return 0
  end
  println("SparlectraApp from ", app, " into ", APP_ENV)
  mkpath(APP_ENV)
  # the environment of the examples that need SparlectraApp: the three
  # packages, with the compat entries this package has for them
  root = TOML.parsefile(joinpath(ROOT, "Project.toml"))
  uuids = merge(root["deps"], Dict("SparlectraApp" => APP_UUID))
  env_project = Dict{String,Any}(
    "deps" => Dict(n => uuids[n] for n in DEV_NAMES),
    "compat" => Dict(n => root["compat"][n] for n in DEV_NAMES if haskey(root["compat"], n)),
  )
  open(io -> TOML.print(io, env_project), joinpath(APP_ENV, "Project.toml"), "w")
  develop_into(APP_ENV, [PackageSpec(path = sp), PackageSpec(path = adapters), PackageSpec(path = app)], collect(DEV_NAMES); relax = relax)
  Pkg.precompile()
  println("Done: julia --project=. test/runtests.jl runs the tests; julia --project=app_env examples/<file>.jl runs an example that needs SparlectraApp.")
  return 0
end

exit(Base.invokelatest(main, ARGS))
