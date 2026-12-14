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

# file: test/test_workshop_installer.jl
# purpose: the workshop installer (tools/install_workshops.jl) without network
#          and Jupyter: kernel per folder, backups, restore on a failed
#          install. Cut from the install tests of Sparlectra; it moved with
#          the installer into this package.

using Sparlectra
using SparlectraWorkshops
using Test

function run_workshop_installer_tests()
    @testset "workshop installer: kernel per folder, backups, restore on a failed install" begin (function ()
        # tools/install_workshops.jl, the parts without network and Jupyter.
        # (1) Two folders get two kernels, the same folder the same one.
        # (2) A notebook the installer wrote and nobody touched is replaced
        # without a backup when the release brings a new one; a notebook the
        # user changed is kept with a date stamp, and a second backup does
        # not overwrite the first. (3) A failed install of Sparlectra puts
        # Project.toml and Manifest.toml back (child process, offline, on a
        # stand-in checkout): before, Pkg.rm ran first and a failed add left
        # the folder without Sparlectra.
        script = joinpath(SparlectraWorkshops.ROOT, "tools", "install_workshops.jl")
        ws = Module(:WorkshopInstaller)
        Base.include(ws, script)
        call(name, args...; kw...) = Base.invokelatest(Base.invokelatest(getfield, ws, name), args...; kw...)
        mktempdir() do tmp
            k1 = call(:kernel_names, joinpath(tmp, "sparlectra-workshops"))
            k2 = call(:kernel_names, joinpath(tmp, "other", "sparlectra-workshops"))
            @test k1.spec != k2.spec && k1 == call(:kernel_names, joinpath(tmp, "sparlectra-workshops"))
            @test occursin(r"^sparlectra-sparlectra-workshops-[0-9a-f]{8}$", k1.spec)
            @test occursin(r"^Sparlectra workshops \(sparlectra-workshops [0-9a-f]{8}\)$", k1.display)
            src = mkpath(joinpath(tmp, "src"))
            dst = mkpath(joinpath(tmp, "dst"))
            nb(v) = "{\"metadata\": {\"kernelspec\": {\"name\": \"julia\"}}, \"v\": $(v)}"
            files = ["workshop_a.ipynb", "workshop_b.ipynb"]
            foreach(f -> write(joinpath(src, f), nb(1)), files)
            c1 = call(:copy_notebooks, src, dst, files, k1.spec, k1.display; stamp = "s1")
            @test (c1.updated, c1.backups) == (0, String[])
            @test occursin(k1.spec, read(joinpath(dst, "workshop_a.ipynb"), String))
            # a new release; the user ran notebook b
            foreach(f -> write(joinpath(src, f), nb(2)), files)
            write(joinpath(dst, "workshop_b.ipynb"), "ran")
            c2 = call(:copy_notebooks, src, dst, files, k1.spec, k1.display; stamp = "s2")
            @test (c2.updated, c2.backups) == (2, ["workshop_b.ipynb.s2.bak"])
            @test read(joinpath(dst, "workshop_b.ipynb.s2.bak"), String) == "ran"
            # the same release again: nothing changes, nothing is backed up
            c3 = call(:copy_notebooks, src, dst, files, k1.spec, k1.display; stamp = "s3")
            @test (c3.updated, c3.backups) == (0, String[])
            write(joinpath(dst, "workshop_b.ipynb"), "ran again")
            c4 = call(:copy_notebooks, src, dst, files, k1.spec, k1.display; stamp = "s4")
            @test c4.backups == ["workshop_b.ipynb.s4.bak"] && read(joinpath(dst, "workshop_b.ipynb.s2.bak"), String) == "ran"

            fake = joinpath(tmp, "fake")
            mkpath(joinpath(fake, "src"))
            write(joinpath(fake, "src", "Sparlectra.jl"), "module Sparlectra end\n")
            write(joinpath(fake, "Project.toml"), "name = \"Sparlectra\"\nuuid = \"31ce9bba-fd9d-44a1-b005-f5f509afda38\"\nversion = \"0.1.0\"\n")
            envdir = mkpath(joinpath(tmp, "ws"))
            child = """
                using Pkg
                sandbox = Module()
                Base.include(sandbox, $(repr(script)))
                Pkg.activate($(repr(envdir)); io = devnull)
                Pkg.develop(path = $(repr(fake)); io = devnull)
                before = read.(joinpath.($(repr(envdir)), ["Project.toml", "Manifest.toml"]), String)
                o = (dir = $(repr(envdir)), path = $(repr(joinpath(tmp, "missing"))), rev = nothing, url = "", workshops_path = nothing, workshops_rev = nothing, workshops_url = "")
                failed = try
                    redirect_stdout(devnull) do
                        Base.invokelatest(sandbox.install_sparlectra, o)
                    end
                    false
                catch err
                    # the expected failure: Pkg refuses the missing checkout
                    err isa Pkg.Types.PkgError || rethrow()
                    true
                end
                after = read.(joinpath.($(repr(envdir)), ["Project.toml", "Manifest.toml"]), String)
                println("failed=", failed, " restored=", before == after, " has=", occursin("Sparlectra", after[1]))
                """
            env = copy(ENV)
            env["JULIA_PKG_OFFLINE"] = "true"
            env["JULIA_PKG_PRECOMPILE_AUTO"] = "0"
            env["JULIA_LOAD_PATH"] = "@:@stdlib"
            io = IOBuffer()
            exe = joinpath(Sys.BINDIR, Base.julia_exename())
            ok = success(pipeline(Cmd(`$(exe) --startup-file=no -e $(child)`; env = env, dir = tmp); stdout = io, stderr = io))
            text = String(take!(io))
            ok || println("      workshop installer child failed:\n", text)
            @test ok && occursin("failed=true restored=true has=true", text)
        end
    end)() end
    end
