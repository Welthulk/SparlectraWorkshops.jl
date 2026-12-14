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

# file: examples/precompile_workshop_smoke.jl
# purpose: the programmatic path of the workshop notebooks as a standalone
#          script for the REPL or the shell: build a network in code, run
#          run_sparlectra with the rectangular and the APSLF solver and with
#          the APSLF start before Newton, and query the solver status.
#          ApslfConfig, ApslfStartConfig and rectangular_pf_status are not
#          exported, hence the qualified names.
#
# Run: julia --project=. examples/precompile_workshop_smoke.jl
# The @time lines show the compilation of the first call against the
# compiled second call (the path the precompile workload of Sparlectra covers).

using Sparlectra

function build_ring3()
    net = Net(name="precompile_ring3", baseMVA=100.0)
    addBus!(net=net, busName="B1", vn_kV=110.0, vm_pu=1.02, va_deg=0.0)
    addBus!(net=net, busName="B2", vn_kV=110.0, vm_pu=1.0, va_deg=0.0)
    addBus!(net=net, busName="B3", vn_kV=110.0, vm_pu=1.0, va_deg=0.0)
    addPIModelACLine!(net=net, fromBus="B1", toBus="B2", r_pu=0.010, x_pu=0.080, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B2", toBus="B3", r_pu=0.011, x_pu=0.085, b_pu=0.0, status=1)
    addPIModelACLine!(net=net, fromBus="B3", toBus="B1", r_pu=0.012, x_pu=0.090, b_pu=0.0, status=1)
    addProsumer!(net=net, busName="B1", type="EXTERNALNETWORKINJECTION", referencePri="B1", vm_pu=1.02, va_deg=0.0)
    addProsumer!(net=net, busName="B2", type="GENERATOR", p=20.0, q=5.0)
    addProsumer!(net=net, busName="B3", type="LOAD", p=30.0, q=10.0)
    ok, msg = validate!(net=net)
    ok || error("Network validation failed: $msg")
    return net
end

quiet = OutputConfig(logfile_results=:off, console_summary=false, startup_latency_hint=false)
cfg_nr = SparlectraConfig(powerflow=PowerFlowConfig(solver=:rectangular, rescue=false), output=quiet)
cfg_ap = SparlectraConfig(powerflow=PowerFlowConfig(solver=:apslf, apslf=Sparlectra.ApslfConfig(order=12)), output=quiet)
cfg_hyb = SparlectraConfig(powerflow=PowerFlowConfig(solver=:rectangular, apslf_start=Sparlectra.ApslfStartConfig(enabled=true, order=12)), output=quiet)

println("first call (includes compilation):")
@time r_nr = run_sparlectra(net=build_ring3(), config=cfg_nr)
@time r_ap = run_sparlectra(net=build_ring3(), config=cfg_ap)
@time r_hyb = run_sparlectra(net=build_ring3(), config=cfg_hyb)

println("second call (compiled):")
@time run_sparlectra(net=build_ring3(), config=cfg_nr)
@time run_sparlectra(net=build_ring3(), config=cfg_ap)
@time run_sparlectra(net=build_ring3(), config=cfg_hyb)

st_nr = Sparlectra.rectangular_pf_status(r_nr.net)
st_ap = Sparlectra.rectangular_pf_status(r_ap.net)
println("NR    : ", r_nr.outcome, ", ", r_nr.iterations, " iterations, mismatch ", r_nr.final_mismatch)
println("APSLF : ", r_ap.outcome, ", ", r_ap.iterations, " pass(es),   mismatch ", r_ap.final_mismatch)
println("APSLF : ", st_ap.apslf_convergence_line)
println("hybrid: ", r_hyb.outcome, ", ", r_hyb.iterations, " Newton iterations")
println("Vm    : ", [n._vm_pu for n in r_ap.net.nodeVec])