# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright 2023–2026 Udo Schmitz

# file: examples/others/exp_cgmes_import_analysis.jl
# purpose: analyzeCGMES on a deliberately incomplete delivery — the report
#          names the missing declared dependency (the boundary-set case)
#          instead of a bare unresolved-reference count.

using Sparlectra
using SparlectraAdapters

include(joinpath(@__DIR__, "..", "others", "example_header.jl"))

# A minimal EQ file whose header declares a prerequisite model that is not
# part of the input — exactly how a real delivery references its boundary set.
const _ANALYSIS_DEMO_EQ = """<?xml version="1.0" encoding="UTF-8"?>
<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns:cim="http://iec.ch/TC57/2013/CIM-schema-cim16#" xmlns:md="http://iec.ch/TC57/61970-552/ModelDescription/1#">
<md:FullModel rdf:about="urn:uuid:demo-eq-model">
<md:Model.profile>http://entsoe.eu/CIM/EquipmentCore/3/1</md:Model.profile>
<md:Model.DependentOn rdf:resource="urn:uuid:demo-boundary-model"/>
</md:FullModel>
<cim:ACLineSegment rdf:ID="_demo_line">
<cim:IdentifiedObject.name>DemoLine</cim:IdentifiedObject.name>
<cim:ConductingEquipment.BaseVoltage rdf:resource="#_bv_in_missing_boundary"/>
</cim:ACLineSegment>
</rdf:RDF>
"""

"""
    main()

Write the incomplete delivery to a temp folder and run `analyzeCGMES` on it.
The printed report lists the supplied models, calls out the missing
`md:Model.DependentOn` prerequisite by id, aggregates the unresolved
references, and closes with a plain-language verdict. The same report is
printed automatically when `importCGMES` aborts on such a delivery.
"""
function main()
  print_example_banner("examples/others/exp_cgmes_import_analysis.jl", "analyzeCGMES: name the missing boundary dependency of an incomplete CGMES delivery")
  dir = mktempdir()
  write(joinpath(dir, "demo_EQ.xml"), _ANALYSIS_DEMO_EQ)
  report = SparlectraAdapters.CGMESImporter.analyzeCGMES(path = dir)
  return (missing_named = occursin("demo-boundary-model", report), has_verdict = occursin("Verdict:", report))
end

result = run_example(main)
println()
println("missing dependency named: ", result.missing_named, ", verdict present: ", result.has_verdict)
