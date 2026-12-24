# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023-2026 Udo Schmitz

# file: workshops/lit/warmup/workshop_switching.jl
# purpose: compile warm-up of the switching workshop
#          (workshops/lit/workshop_switching.jl): runs the paths the chapters
#          use once. Included by the first code cell of the notebook after it
#          has set up the study case. Not part of the library.

"""
    warmup()

Run the paths of the switching workshop once (read and build a case file
with a switch position, solve it, import a CGMES delivery) and print how
long it took. The output of the paths is discarded.
"""
function warmup()
  println("warm-up: compiles the paths of this workshop once; how long it takes depends on the machine")
  t = @elapsed begin
    solved(case, "26.to=open")
    dir = joinpath(pkgdir(SparlectraAdapters), "data", "cgmes_demo", "sp_case14")
    redirect_stdout(() -> importCGMES(path = dir, name = "warmup"), devnull)
  end
  println("warm-up: ", round(t; digits = 2), " s; everything warm")
  return nothing
end
