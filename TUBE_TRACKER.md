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
- [x] joints: ArmJoint (root + mid; rigid/clamp/fold_hinge/custom; mass_g, compliance, rated_moment_nm); joint mass in frame mass (replaces JOINT_G) and weighed at its station in Build.mass_parts
  - Only sourced joint mass: FlyingTech 25 mm fold hinge 86 g (re-opened). HobbyKing 7.8 g clamp returned 403 -> left open; RCDrone not tied to OD.
- [x] hub: ArmHub derived mass (plates + standoffs + clamp seats); typed mass = "yours"; missing parts named
- [x] bending: TubeBeam beam integral + sum c(L-x)^2, Rayleigh with mid-joint lumped masses, unknown compliance -> 0.85 guess, CHARACTERISTIC; weakest-tier output; feeds VibrationModel/frame_resonance/hover_on_resonance; no implausible_arm over 400 mm for tube arms
- [x] strength: TubeBeam.strength rows (M c/I, safety factor + tier, rated moment or "not checked")
  - NOT done: strength is an API only, no build warning/pin yet; no UI/MCP (T3); tensile strength stands in for flexural
- [x] Full suite: PASS 12908 FAIL 0, 8 status files; test_tube_beam mutants M1-M7 each fail it

## T3 3D + MCP + UI parity
- [x] strength -> build warnings: tube_arm_strength (note, always; safety factor + tier per station, joints "not checked" without a rated moment, labelled tensile-based) and tube_arm_overstress (LIMITING under a factor of 1, with a pin on the arm; never blocks). Load = one arm's share of peak thrust. tests/test_tube_strength.gd
- [x] ops: set_arm_section / set_arm_joint / set_hub / get_arm_model (src/command/ops_frame.gd, class_id based), create_class/update_class take arm_section, arm_joints, arm_hub; one door = src/lab/arm_model_args.gd. Parity (tests/test_mcp_parity.gd, per-op) + tests/test_tube_ops.gd (op-by-op == one create_class, save/reopen)
- [x] 3D (src/lab/frame_model.gd): cylinder at OD/2, rect box, one piece per segment, clamp sleeve, hinge sleeve + pin, hub plates (cylinders) + standoffs; picks frame/arm/Mn, frame/joint/Mn/root|mid|mid2, frame/hub (standoffs). tests/test_tube_3d.gd
- [x] inspector (PartFacts.tube_rows): joint, hub, mode, strength rows with tier; typed hub mass reads "yours". tests/test_tube_facts.gd
- [x] class_editor tube column (section, size, wall, material, root joint, one mid joint, hub mass) via the same ops; UI file bytes == create_class bytes. tests/test_tube_ui.gd
- [ ] NOT done: ArmsDetails (Arms tab) rows for the tube model (the tab reads a plate AirframeDocument, not a class's arm_model); class editor has no custom-material, multi-segment or hub-geometry fields (MCP only); hub plates keep the frame/plate/top|bottom addresses (warning pins anchor there), only the standoffs are frame/hub
- [x] Full suite (tools/run_tests_parallel.sh): PASS 12964 FAIL 0, 8 status files all 0. e2e (node mcp/lothal-mcp.mjs, 6-arm round 30x1.5x600 + clamp/fold hinge): mode 21.7 Hz characteristic, root safety factor 20.6 (published, tensile-based). Screenshot: tests/capture_tube_arms.gd

## T3b final UI gaps
- [x] Arms tab tube block (ArmsDetails.render_tube, PartFacts.tube_panel_rows): section, segments, joints, hub, 1st mode + tier, strength safety factor or "not checked" + tier, "not computed" without a build; never a zero. tests/test_tube_arms_tab.gd (failed before the fix)
- [x] class editor second tube column: custom material (labelled yours), uniform/stepped/tapered segments (+ "as stored" for >2), hub plates/standoffs geometry; same ops, byte parity vs create_class + round trip. tests/test_tube_ui_full.gd
- [x] hub plates + standoffs = frame/hub for tube frames (ClassModel.pick_names); WarningPins.resolve_anchor sends plate anchors to frame/hub (pins silently vanished without it). tests/test_tube_hub_pins.gd
- [x] Full suite: PASS 12995 FAIL 0, 8 status files all 0. Screenshot: tests/capture_tube_arms_tab.gd
- OPEN: the Arms tab footer warnings still come from the generated plate document (e.g. "breaks under a lower tip force than ...", a plate ranking) and are not tube-aware; hub address means a plate-edit selection (frame/plate/*) does not exist on tube frames
