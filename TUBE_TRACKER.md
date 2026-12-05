# Tube-arm tracker (spec: landingpage/docs/lothal/tube-arm-spec.md)

## T1 section, materials, inspector, migration
- [x] ArmSection model: plate/rect_tube/round_tube, segments uniform/stepped/tapered, derived A/I/mass, warnings (src/airframe/arm_section.gd, tests/test_arm_section.gd)
- [x] Tube materials (4 sourced rows: ACP roll-wrapped, TAP pultruded, 6061-T6, 7075-T6) + custom material + plate picker filter
  - OPEN (unconfirmed, left out): Easy Composites roll-wrapped (page 404), Exel Ultralite glass (PDF 404), Rock West 45200 (no strength), DragonPlate (density only), Goodwinds (rod), Avient glass (profiles not tubes); no flexural data for any tube
- [x] Inspector arm row (never "0 x 0.0"), provenance field, confidence (PartFacts.arm_rows / frame_provenance / part_confidence)
- [x] Class/frame record carries arm_model (CustomClasses.spec_from arg arm_section); mass_basis user->yours read-migrated (basis_of); legacy frames infer provenance
  - NOT done (T3): UI form + MCP args for arm_section; class_editor UI
- [x] Full suite green: PASS 12887 FAIL 0 (8 status files all 0)

## T2 joints, hub, bending, strength
- [ ] joints (root + mid; rigid/clamp/fold/custom; mass, compliance, rated moment)
- [ ] hub (plates + standoffs + clamp seats)
- [ ] bending: beam integral + sum compliance*(L-x)^2, Rayleigh with lumped masses; unknown compliance -> ROOT_FIXITY guess labelled CHARACTERISTIC
- [ ] strength M*c/I at root and joints; >400 mm tube gives resonance not implausible_arm

## T3 3D + MCP + UI parity
- [ ] 3D cylinder at true OD, sleeves, hub
- [ ] MCP set_arm_section / set_arm_joint / set_hub / get_arm_model; create/update_class accept; UI parity tests
