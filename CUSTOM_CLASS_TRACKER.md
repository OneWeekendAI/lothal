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
