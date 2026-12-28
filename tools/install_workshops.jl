# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: tools/install_workshops.jl
# purpose: the workshop installer: sets up a folder that is a Julia
#          environment with Sparlectra, SparlectraAdapters (the import and
#          export formats four workshops use), SparlectraWorkshops (the
#          notebooks and the warm-up files they include) and IJulia,
#          installs a Jupyter kernel for it, copies the workshop notebooks
#          of the installed SparlectraWorkshops into it and starts Jupyter.
#          Needs Julia 1.12 or newer and runs without a project (Pkg is a
#          standard library), so the steps are the same on every platform:
#            julia install_workshops.jl [--dir <folder>]
#                  [--rev <branch> | --path <checkout>]
#                  [--workshops-rev <branch> | --workshops-path <checkout>]
#                  [--no-start]

using Pkg, SHA, TOML, Dates

const REPO_URL = "https://github.com/Welthulk/Sparlectra.jl"
const WORKSHOPS_URL = "https://github.com/Welthulk/SparlectraWorkshops.jl"
# the format adapters, a package in a subdirectory of the Sparlectra repository
const ADAPTERS_SUBDIR = "lib/SparlectraAdapters"
const DIAGRAM_SUBDIR = "lib/SparlectraDiagram"
# the notebooks in the SparlectraWorkshops package
const NOTEBOOKS_SUBDIR = joinpath("workshops", "notebooks")
# what the installer last wrote into the folder (notebook name => SHA-256),
# so a rerun can tell a notebook the user changed from an old copy
const RECORD_FILE = ".sparlectra_workshops.toml"

const USAGE = """
usage: julia install_workshops.jl [options]
  --dir <folder>     workshop folder (default: ~/sparlectra-workshops)
  --rev <branch>     install Sparlectra and SparlectraAdapters from this
                     branch, tag or commit of
                     $(REPO_URL) instead of the registered release
  --url <git url>    repository for --rev (default: the one above)
  --path <checkout>  install Sparlectra and SparlectraAdapters from a local
                     checkout (Pkg.develop)
  --workshops-rev <branch>
                     install SparlectraWorkshops from this branch, tag or
                     commit of $(WORKSHOPS_URL)
                     instead of the registered release
  --workshops-url <git url>
                     repository for --workshops-rev (default: the one above)
  --workshops-path <checkout>
                     install SparlectraWorkshops from a local checkout
                     (Pkg.develop)
  --no-start         set up only, do not start Jupyter
"""

function parse_options(args::Vector{String})
  dir = joinpath(homedir(), "sparlectra-workshops")
  rev = nothing
  url = REPO_URL
  path = nothing
  workshops_rev = nothing
  workshops_url = WORKSHOPS_URL
  workshops_path = nothing
  start = true
  i = 1
  value(i) = i < length(args) ? args[i+1] : (print(USAGE); error("option $(args[i]) needs a value"))
  while i <= length(args)
    a = args[i]
    if a == "--dir"
      dir = value(i); i += 2
    elseif a == "--rev"
      rev = value(i); i += 2
    elseif a == "--url"
      url = value(i); i += 2
    elseif a == "--path"
      path = value(i); i += 2
    elseif a == "--workshops-rev"
      workshops_rev = value(i); i += 2
    elseif a == "--workshops-url"
      workshops_url = value(i); i += 2
    elseif a == "--workshops-path"
      workshops_path = value(i); i += 2
    elseif a == "--no-start"
      start = false; i += 1
    else
      print(USAGE)
      error("unknown option $(a)")
    end
  end
  rev !== nothing && path !== nothing && error("--rev and --path exclude each other")
  workshops_rev !== nothing && workshops_path !== nothing && error("--workshops-rev and --workshops-path exclude each other")
  full(p) = p === nothing ? nothing : abspath(expanduser(p))
  return (dir = abspath(expanduser(dir)), rev = rev, url = url, path = full(path),
          workshops_rev = workshops_rev, workshops_url = workshops_url, workshops_path = full(workshops_path), start = start)
end

# The notebooks are generated with the generic kernel name "julia". The copy
# names the kernel installed for this folder, so Jupyter and VS Code open it
# without asking. The kernelspec object is flat (no nested braces), which the
# pattern relies on.
function with_kernel(text::String, spec::String, display::String)
  kernel = "\"kernelspec\": {\"name\": \"$(spec)\", \"display_name\": \"$(display)\", \"language\": \"julia\"}"
  return replace(text, r"\"kernelspec\"\s*:\s*\{[^{}]*\}" => kernel)
end

# One kernel per workshop folder: the spec name carries the folder name and a
# short hash of its full path, so a second --dir gets its own kernel instead
# of redirecting the first folder's notebooks into the second environment.
function kernel_names(dir::String)
  h = bytes2hex(sha256(dir))[1:8]
  base = replace(lowercase(basename(dir)), r"[^a-z0-9._-]" => "-")
  isempty(base) && (base = "folder")
  return (spec = "sparlectra-$(base)-$(h)", display = "Sparlectra workshops ($(basename(dir)) $(h))")
end

# Sparlectra, SparlectraAdapters and SparlectraWorkshops are removed first
# when the folder already has them, so a second run takes the sources asked
# for now and, for the registered releases, the newest versions.
# Project.toml and Manifest.toml are saved before and put back when the
# removal or the new install fails, so a failed run leaves the folder as it
# was instead of without Sparlectra.
function install_sparlectra(o)
  saved = Dict{String,String}()
  for f in ("Project.toml", "Manifest.toml")
    p = joinpath(o.dir, f)
    isfile(p) && (saved[p] = read(p, String))
  end
  try
    for name in ("SparlectraDiagram", "SparlectraWorkshops", "SparlectraAdapters", "Sparlectra")
      haskey(Pkg.project().dependencies, name) && Pkg.rm(name)
    end
    # SparlectraAdapters lives in lib/SparlectraAdapters of the Sparlectra
    # repository; both come from one source and are added in one call, so
    # the resolver sees the Sparlectra the adapters need
    if o.path !== nothing
      println("Installing Sparlectra and SparlectraAdapters from ", o.path)
      Pkg.develop([PackageSpec(path = o.path), PackageSpec(path = joinpath(o.path, ADAPTERS_SUBDIR))])
    elseif o.rev !== nothing
      println("Installing Sparlectra and SparlectraAdapters from ", o.url, " at ", o.rev)
      Pkg.add([PackageSpec(url = o.url, rev = o.rev), PackageSpec(url = o.url, rev = o.rev, subdir = ADAPTERS_SUBDIR)])
    else
      println("Installing the registered Sparlectra and SparlectraAdapters releases")
      Pkg.add(["Sparlectra", "SparlectraAdapters"])
    end
    # the workshops second, against the Sparlectra installed above
    if o.workshops_path !== nothing
      println("Installing SparlectraWorkshops from ", o.workshops_path)
      Pkg.develop(PackageSpec(path = o.workshops_path))
    elseif o.workshops_rev !== nothing
      println("Installing SparlectraWorkshops from ", o.workshops_url, " at ", o.workshops_rev)
      Pkg.add(PackageSpec(url = o.workshops_url, rev = o.workshops_rev))
    else
      println("Installing the registered SparlectraWorkshops release")
      Pkg.add("SparlectraWorkshops")
    end
    # draws the network in the switching workshop; every notebook runs
    # without it
    if o.path !== nothing && isfile(joinpath(o.path, DIAGRAM_SUBDIR, "Project.toml"))
      Pkg.develop(PackageSpec(path = joinpath(o.path, DIAGRAM_SUBDIR)))
    elseif o.rev !== nothing
      Pkg.add(PackageSpec(url = o.url, rev = o.rev, subdir = DIAGRAM_SUBDIR))
    elseif o.path === nothing
      Pkg.add("SparlectraDiagram")
    end
  catch
    # not a handler: any failure (resolver, network, bad --rev) is rethrown
    # unchanged, only the environment files are restored first
    for (p, text) in saved
      write(p, text)
    end
    isempty(saved) || println("Install failed; the previous Project.toml and Manifest.toml are restored.")
    rethrow()
  end
  return nothing
end

# Copies the workshop notebooks `files` from `src` into `dir`, with the
# kernel of the folder. A notebook the user ran or edited is kept next to the
# new copy as <name>.ipynb.<date>-<time>.bak; a copy that is still what the
# installer wrote last time (RECORD_FILE) is replaced without a backup.
# Without a record (a folder set up by an older installer) every differing
# copy counts as changed. Returns the number of replaced notebooks and the
# names of the backups.
function copy_notebooks(src::String, dir::String, files::Vector{String}, spec::String, display::String; stamp::String = Dates.format(now(), "yyyymmdd-HHMMSS"))
  record_path = joinpath(dir, RECORD_FILE)
  record = isfile(record_path) ? TOML.parsefile(record_path) : Dict{String,Any}()
  written = Dict{String,Any}()
  backups = String[]
  updated = 0
  for f in files
    text = with_kernel(read(joinpath(src, f), String), spec, display)
    dst = joinpath(dir, f)
    if isfile(dst)
      old = read(dst, String)
      if old != text
        updated += 1
        if get(record, f, "") != bytes2hex(sha256(old))
          bak = string(dst, ".", stamp, ".bak")
          cp(dst, bak)
          push!(backups, basename(bak))
        end
      end
    end
    write(dst, text)
    written[f] = bytes2hex(sha256(text))
  end
  open(io -> TOML.print(io, written), record_path, "w")
  return (updated = updated, backups = backups)
end

function main(args::Vector{String})
  o = parse_options(args)
  mkpath(o.dir)
  println("Workshop folder: ", o.dir)
  Pkg.activate(o.dir)

  # Pkg refreshes a registry at most once a day by itself; without this an
  # update on the day of a release would keep the old version
  released = (o.path === nothing && o.rev === nothing) || (o.workshops_path === nothing && o.workshops_rev === nothing)
  released && Pkg.Registry.update()
  install_sparlectra(o)
  Pkg.add("IJulia")
  Pkg.precompile()

  # Jupyter kernel that runs in this folder's environment, whatever folder
  # a notebook is opened from. IJulia is loaded at run time, after the
  # activation above, so every access goes through invokelatest.
  ijulia(name) = Base.invokelatest(getfield, Base.require(Main, :IJulia), name)
  kn = kernel_names(o.dir)
  kdir = Base.invokelatest(ijulia(:installkernel), kn.display, "--project=$(o.dir)"; specname = kn.spec, displayname = kn.display)
  spec = basename(kdir)
  display = kn.display
  println("Jupyter kernel: \"", display, "\" (", spec, ")")

  # the notebooks of exactly the SparlectraWorkshops just installed
  ws = only(d for d in values(Pkg.dependencies()) if d.name == "SparlectraWorkshops")
  src = joinpath(ws.source, NOTEBOOKS_SUBDIR)
  files = sort(filter(f -> startswith(f, "workshop_") && endswith(f, ".ipynb"), readdir(src)))
  isempty(files) && error("no workshop notebooks in $(src)")
  c = copy_notebooks(src, o.dir, files, spec, display)
  println("SparlectraWorkshops ", ws.version, ": ", length(files), " notebooks in ", o.dir, " (", c.updated, " updated)")
  isempty(c.backups) || println("Notebooks you changed are kept as: ", join(c.backups, ", "))
  println()
  println("Open the notebooks:")
  println("  Jupyter:  cd \"", o.dir, "\" and run  julia --project=. -e \"using IJulia; notebook(dir = pwd())\"")
  println("  VS Code:  open the folder, open a notebook, select the kernel \"", display, "\"")
  if !o.start
    println("Jupyter is not started (--no-start).")
    return 0
  end
  # IJulia offers to install Jupyter (through Conda) when none is found
  println("Starting Jupyter (stop it with Ctrl+C)...")
  Base.invokelatest(ijulia(:notebook); dir = o.dir)
  return 0
end

if abspath(PROGRAM_FILE) == @__FILE__
  exit(Base.invokelatest(main, ARGS))
end
