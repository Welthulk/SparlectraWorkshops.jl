# Copyright 2023–2026 Udo Schmitz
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

# file: test/test_runner_helpers.jl
# purpose: the group report of the test runner, taken over from the test
#          runner of Sparlectra: verbosity from ARGS/ENV, quiet_test_output,
#          which captures a test group's output, shows its SKIPPED and RAN
#          lines and replays a bounded excerpt and the failure blocks on
#          failure, and run_profile_group, the result line of one group
function sparlectra_test_verbose(args = ARGS, env = ENV)::Bool
  any(arg -> strip(String(arg)) == "--verbose", args) && return true
  return lowercase(strip(get(env, "SPARLECTRA_TEST_VERBOSE", ""))) in ("1", "true", "yes", "on")
end

const QUIET_TEST_OUTPUT_MAX_BYTES = 64 * 1024
const QUIET_TEST_OUTPUT_MAX_LINES = 200

function _bounded_test_output_excerpt(path::AbstractString; max_bytes::Int = QUIET_TEST_OUTPUT_MAX_BYTES, max_lines::Int = QUIET_TEST_OUTPUT_MAX_LINES)
  isfile(path) || return ""
  total_bytes = filesize(path)
  # read(io, String) has no maxbytes keyword; the bounded byte read plus
  # String keeps the excerpt cap without crashing the failure path (this
  # helper only runs when a group already failed, which is exactly when
  # its own error must not eat the real one)
  text = open(path, "r") do io
    String(read(io, min(Int(total_bytes), max_bytes)))
  end
  lines = split(text, '\n'; keepempty = true)
  omitted_lines = max(length(lines) - max_lines, 0)
  if length(lines) > max_lines
    keep_head = max_lines ÷ 2
    keep_tail = max_lines - keep_head
    lines = vcat(lines[1:keep_head], ["... $(omitted_lines) captured lines omitted ..."], lines[end - keep_tail + 1:end])
  end
  omitted_bytes = max(total_bytes - sizeof(text), 0)
  omitted_bytes > 0 && push!(lines, "... $(omitted_bytes) captured bytes omitted ...")
  return join(lines, '\n')
end

# Surface @test failures from a captured group IMMEDIATELY (third instance
# of the swallowed-information class, after the SKIPPED lines and the
# stage-2 incident): a plain @test failure throws nothing until the outer
# suite aggregates, so the capture would hide the details until the end
# and force a verbose rerun. This scans the capture for failure headers
# and replays each block (header plus following lines up to a blank line
# or the cap) to `err_io` right under the group's result line.
const QUIET_TEST_FAILURE_MAX_BLOCKS = 10
const QUIET_TEST_FAILURE_BLOCK_LINES = 25

function _surface_test_failures(path::AbstractString, err_io::IO; max_blocks::Int = QUIET_TEST_FAILURE_MAX_BLOCKS, block_lines::Int = QUIET_TEST_FAILURE_BLOCK_LINES)
  isfile(path) || return 0
  blocks = 0
  open(path, "r") do io
    remaining = 0
    for line in eachline(io)
      if occursin("Test Failed at", line) || occursin("Error During Test at", line)
        blocks += 1
        if blocks > max_blocks
          println(err_io, "        ... more failure blocks omitted (cap $(max_blocks)); full detail in the suite summary or a --verbose rerun ...")
          break
        end
        blocks == 1 && println(err_io, "      captured test failures (surfaced immediately):")
        remaining = block_lines
      end
      if remaining > 0
        println(err_io, "        ", line)
        remaining -= 1
        isempty(strip(line)) && (remaining = 0)
      end
    end
  end
  return blocks
end

function quiet_test_output(f::Function; verbose::Bool = sparlectra_test_verbose(), group::AbstractString = "test group", skipped_out::Union{Nothing,Vector{String}} = nothing)
  verbose && return Base.invokelatest(f)
  path = tempname()
  result = nothing
  failed = false
  try
    open(path, "w+") do io
      result = redirect_stdio(stdout = io) do
        Base.invokelatest(f)
      end
    end
    # surface availability-gated SKIPPED report lines: the capture would
    # otherwise swallow exactly the "silent skip" the testing conventions
    # forbid (a gated testset states SKIPPED, but nobody saw it here), and
    # the RAN line of a gated testset, so a run says that the check ran
    skipped_out === nothing || open(path, "r") do io
      for line in eachline(io)
        (occursin("SKIPPED", line) || occursin(r"\bRAN\b", line)) && push!(skipped_out, String(strip(line)))
      end
    end
    # surface @test failures NOW instead of at the suite's end (they throw
    # nothing here, so the catch path below never sees them)
    _surface_test_failures(path, stderr)
  catch err
    if err isa InterruptException
      println(stderr, "Interrupted while running ", group, "; captured output excerpt follows.")
      excerpt = _bounded_test_output_excerpt(path)
      !isempty(excerpt) && print(excerpt)
      rethrow()
    end
    failed = true
    excerpt = _bounded_test_output_excerpt(path)
    !isempty(excerpt) && print(excerpt)
    rethrow()
  finally
    ispath(path) && rm(path; force = true)
  end
  failed && print(_bounded_test_output_excerpt(path))
  return result
end

# Failed and errored @tests recorded so far in the enclosing testset, its
# finished child testsets included (the counts the test summary prints).
# Outside any testset the fallback testset counts nothing, but there a
# failing @test throws and the group line says FAIL through the catch.
function _testset_nonpass_counts()
  tc = Test.get_test_counts(Test.get_testset())
  return (tc.fails + tc.cumulative_fails, tc.errors + tc.cumulative_errors)
end

function run_profile_group(i::Int, total::Int, name::AbstractString, runner::Function)
  print("[", i, "/", total, "] ", name, " ... ")
  skipped = String[]
  # a failing @test inside the group throws nothing, its result goes to the
  # enclosing testset; the counts before and after the group give the
  # group's own failures and errors (without them the line said PASS)
  fails0, errors0 = _testset_nonpass_counts()
  timed = try
    @timed quiet_test_output(runner; group = name, skipped_out = skipped)
  catch err
    err isa InterruptException && (println("INTERRUPTED"); rethrow())
    println("FAIL")
    rethrow()
  end
  fails1, errors1 = _testset_nonpass_counts()
  fails, errors = fails1 - fails0, errors1 - errors0
  verdict = fails + errors == 0 ? "PASS" : "FAIL ($(fails) failed, $(errors) errored)"
  # compile_time and recompile_time come from @timed since Julia 1.11 and are
  # the whole point of this line: without them a slow group is indistinguishable
  # from a group that merely compiled a lot, and the two need opposite remedies.
  @printf("%s %.3f s (%.3f s compile, %.3f s recompile), %.1f MiB allocated, %.3f s GC\n",
          verdict, timed.time, timed.compile_time, timed.recompile_time, timed.bytes / 1024.0^2, timed.gctime)
  for line in skipped
    println("        ", line)
  end
  get(ENV, "SPARLECTRA_TEST_GC_BETWEEN_GROUPS", "0") in ("1", "true", "yes", "on") && GC.gc()
  return timed.value
end
