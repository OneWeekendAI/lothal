# Custom class tracker (branch custom-class, worktree .claude/worktrees/custom-class)
Spec: CUSTOM_CLASS_SPEC.md. NEVER push. Suite: tools/run_tests_parallel.sh (read PASS n FAIL m). Do not commit tools/suite_timings.tsv.
- [x] S1 core: CustomClasses, DroneClass custom support, ops (create/update/duplicate/delete/list), class_missing warning
- [x] (a) frame_regenerate_layout op + scanner pattern + planted-bypass check
- [x] S2 tests ops (UI==MCP, reopen, hover, motor-out, delete)
- [x] S3 editor + preview + picker UI
- [x] S4 UI tests (picker, overlap 1280x720) + screenshots
- [x] (b) weight ring kg
- [ ] full suite 0 failures, merge

## Mutation evidence (each reverted with git checkout; suite re-run green)
- UI==MCP: editor args() sends coaxial false -> RED "Test Coax: the editor and the MCP write identical files".
- reopen by value: frame_record drops arm_angles_deg -> RED "Test Uneven: reopened it is the layout that was typed".
- picker: DroneClass.all()/ids() leave out customs -> RED 7 (ids, size row, arrow step, choose, Edit/Delete visible, list_classes).
- hover / motor-out: frame_record never writes arm_count -> RED (6/5/8 motors, hex+tri motor-out line counts); MotorMixer zeros motors 5+ -> RED (hex NaN, octo tilt 180).
- delete: ClassPlausibility disabled -> RED "says exactly class missing"; delete_class also removes the frame -> RED (trash, builds).
- overlap 1280x720 (and 1280x750, 1440x720): row moved up -> RED Custom class/Edit; preview moved onto form -> RED; form separation 30 -> RED last field below info strip.
- weight ring: format_readout without kg -> RED "X8 written in kg" and "fits inside the ring" (54 px of 52 in the app font; the fallback font hid it at 50 px).
- defaults follow prop: fill removed -> RED.
- (a) sliders call FrameLayouts.apply_layout directly -> RED coverage; BANNED pattern removed -> RED planted-bypass check.
## Notes
- Script.reload() exists: a static func named reload() on a class_name script RESETS its static vars (cost an hour). DroneClass uses refresh_custom().
- headless root.size is clamped to 64x64: overlap tests lay out in a SubViewport of the design size (1280x720, 1280x750, 1440x720).
- A SpinBox outside the tree emits no value_changed: tests call _fill_from_prop() directly; the in-tree path has its own test.
- "mcp reads: run_sim MCP == SimRun" fails alone on main too (8 vs 20.0): run it with the full suite.

## Design-Space fix (branch custom-class-fix, 2026-12-05)
Root causes: (1) the app's Lab rails were built at start-up, so a class/frame made later (or by the MCP server in the shared store) was not on them; Choose then synced the rail's old 5" frame into the project (frame_5in_freestyle on a 30" build: 13.2 kg, 4 motors, "Props too big 5.1" max", "Motor mount 16x16"). (2) The Design Space drew the base class GLB (four arms) for a custom class. (3) Prop clearance read a typed figure only, and prop_overlap assumed a square's diagonal.
Fixes: DesignApp re-reads the store into the Lab before fitting a project (and DroneClass re-reads classes when the file changes); a part the catalog lacks is KEPT in the project and said (missing_notice), never swapped; ClassModel draws the class's arms/motors/props from MotorGeometry in the Design Space (centre plate, stack, pack, gear, payload stay GLB parts); FrameClearance derives the prop limit from neighbour spacing 2 r sin(dtheta/2) for frames that draw their own layout. Suite "custom class design" (tests/test_custom_class_design.gd), screenshots in shots/ (tests/capture_custom_class_design.gd).
Mutations (each RED, then reverted): ClassModel.wanted false -> 21 red (3D); FrameClearance returns declared -> "7 in prop IS warned" red; DesignApp._refresh_lab_catalog_for off -> "rails now offer the class's frame" + "rail shows the class's frame" red; _sync_project ignores kept -> "a later sync does not overwrite it" red; DroneClass no live re-read -> "class written elsewhere is seen" red.
