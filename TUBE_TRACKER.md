# Tube-arm tracker (spec: landingpage/docs/lothal/tube-arm-spec.md)

## T1 section, materials, inspector, migration
- [x] ArmSection model: plate/rect_tube/round_tube, segments uniform/stepped/tapered, derived A/I/mass, warnings (src/airframe/arm_section.gd, tests/test_arm_section.gd)
- [ ] Tube materials (sourced) + custom material + picker filter
- [ ] Inspector arm row (never "0 x 0.0"), provenance field, confidence
- [ ] Class/frame record carries arm_model; migration (mass_basis user->yours)
- [ ] Full suite green

## T2 joints, hub, bending, strength
- [ ] joints (root + mid; rigid/clamp/fold/custom; mass, compliance, rated moment)
- [ ] hub (plates + standoffs + clamp seats)
- [ ] bending: beam integral + sum compliance*(L-x)^2, Rayleigh with lumped masses; unknown compliance -> ROOT_FIXITY guess labelled CHARACTERISTIC
- [ ] strength M*c/I at root and joints; >400 mm tube gives resonance not implausible_arm

## T3 3D + MCP + UI parity
- [ ] 3D cylinder at true OD, sleeves, hub
- [ ] MCP set_arm_section / set_arm_joint / set_hub / get_arm_model; create/update_class accept; UI parity tests
