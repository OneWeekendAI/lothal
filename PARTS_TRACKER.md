# Any-part tracker (branch any-part, worktree .claude/worktrees/parts). NEVER push.
Run godot with sandbox disabled; `godot --headless --path . --import` after any GLB change or new class_name. No `timeout` on this Mac. Never pkill broadly.
Baseline fails: .claude/worktrees/verify/BASELINE_FAILS.txt (16). Full suite: tools/run_tests_parallel.sh (~47 min); only run it at the end.

## Design (fixed)
- Slot key = category, or `category#N` (N>=2) for extra instances: selection["battery#2"]="battery_id". Primary slot keeps today's key, so every saved project/test/pin is unchanged.
- Remove = selection[cat] = "" (extras: key deleted). Required parts (motor, propeller, battery, esc, flight_controller) removable: Build STILL BUILDS (absent part = zero mass, no contribution) with a warning "no battery fitted: cannot fly" etc; never null, never crash; derived flight numbers 0 / can_hover false. Frame is NOT removable (the frame is the drone) - say so.
- Multi-instance: battery (parallel DEFAULT: capacity and mass sum, S same, resistance /N; series option via assembly/config key `pack_wiring`), plus every optional component (camera, vtx, antenna, receiver, gps, buzzer) mass + COM + inertia + power draw sum. Each extra instance gets its own seat offset (stacked/offset deterministic, labelled ESTIMATED).
- New optional categories for baked GLB parts: gear (landing gear), gimbal (cine camera + gimbal), pod (payload pod). Catalogue default parts carry mass_g 0 with `mass_note`: included in the frame's mass, not separately published (open). Custom parts add their typed mass. Never invent data: PUBLISHED / ESTIMATED / DERIVED / open.
- ONE edit module (`PartEdit`, src/assembly/part_edit.gd) does swap/add/remove on a DesignSession; UI and MCP both call it, so results are byte-identical.
- 3D: removed category => its GLB node is freed (no node); extra instance => duplicated node at its seat; procedural frame whenever geometry mismatches (arm-count rule).

## Checklist
- [x] 1 core: absent required parts + multi-instance in Project/Session/Build + PartEdit + warnings + core tests
- [ ] 2 GLB split (gear/gimbal/pod/ducts nodes -> categories) + 3D (SimDroneModel, DesignSpace) + shelf/UI add/remove
- [ ] 3 MCP swap_part/create_part/list_parts add+remove, parity test
- [ ] 4 tests: catalogue pin, 2nd battery, remove camera, remove battery, MCP parity, generated class x removable
- [ ] 5 mutation proofs (each reverted)
- [ ] 6 full suite vs baseline names; commit; merge --no-ff main; import on main
## Evidence / notes
- Steps 2,3 done (committed); step 4 tests exist (core/view/mcp suites, 16+ pass). Step 5 mutation proofs run & reverted: absent mass, can_hover guard, drawn-only default, extra instances draw, remove broken (crash). Step 6: full suite running.
- Open: primary battery removed while battery#2 remains => build counts primary absent only (flies false) though pack#2 flies the sim number can_hover true.
- Step 6: full suite 11662 pass, 16 fails == baseline by name.
