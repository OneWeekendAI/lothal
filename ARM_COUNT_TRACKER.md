# Arm count tracker (branch arm-count, worktree .claude/worktrees/arm-count)
Spec: ~/Desktop/OneWeekendAI/landingpage/docs/lothal/arm-count-spec.md (APPROVED 2026-12-03). NEVER push. Any arm count accepted; problems are warnings, never blocks.
Baseline: main 2139892. Quad pin golden recorded in commit 0fb6520 (tests/fixtures/arm_count_quad_pin.json).
Run godot with the sandbox disabled. Rebuild dylib: `cd rust && cargo build --release && cp target/release/liblothal_core.dylib ../build/` then `godot --headless --path . --import`.

## Design decisions (fixed)
- MotorGeometry (RefCounted, src/sim/motor_geometry.gd): arrays `names`, `positions` (Vector3 at arm_m, body frame, y=0), `spins` (+1/-1), `levels` (0 = upper/lead), `arm_index`, `is_front`, `is_right`; `count`; effectiveness 3xN matrix; `mixer_gains()`.
- Quads (no arm_count): arms at 45/135/225/315 deg clockwise from nose, names M1..M4 in Betaflight order, bit-identical to today's constants.
- Other counts: clockwise from front-right, alternating spin (first = CW/+1... see MotorLayout), names M1..MN.
- SIM THRUSTERS = one per ARM POSITION (a coaxial pair stays ONE lumped thruster as today, so X8 stays bit-identical). Coax levels live in the geometry for mass, 3D and motor-out (losing one level of a pair removes half that position's thrust, column scaled by 0.5ish via per-level share). Mixer N = arm count.
- N==4 quad uses native FlightLaw.mix unchanged. N!=4 uses native FlightLaw.mix_n with a row-major 3xN gain matrix (pseudo-inverse of effectiveness, normalised per axis), same desaturation.
- Motor out: health mask removes a column, matrix re-inverted by FC (FC is told which motor failed). Build check warns "cannot hold" or "survives at X%" (level but not heading = survives + "yaw degraded" warning). Never blocks.
- 3D drawn from geometry; class GLB hidden and procedural frame drawn when GLB motor layout mismatches geometry.

## Checklist
- [x] Step 1: quad pin test + golden recorded and committed (0fb6520)
- [x] Step 1b: baseline = 16 failures, names in BASELINE_FAILS.txt (PASS 9369 FAIL 16, 9385 total, 2828 s)
- [x] A1 Rust: Powertrain N motors, FlightLaw.mix_n, vibration phases, dylib rebuilt, crosschecks OK
- [x] A2 GD core: MotorGeometry, MotorLayout builder, MotorMixer N, DroneCore, FC, RateMode, frame data arm_count/arm_angles_deg, Build resolves geometry; quad pin green
- [x] B migration of ~40 files off "M1".."M4" literals (iterate geometry.motors)
- [x] C 3D: sim_drone_model, airframe_model/frame_model procedural frame, GLB mismatch hide
- [x] D motor-out mask + re-solve, Build checks + warning text
- [x] T2 flat hex/octo hold test, T3 hex survives M1 out / quad tumbles, T4 warning text, mutation proofs for T1-T4 (evidence below)
- [ ] Full suite vs baseline names, commit, merge --no-ff into main (no push)

## Mutation evidence
Each run: `-- "only=<suite>" notail`; mutation reverted (cmp against a backup, git diff clean of it), suite re-run green.
- T1 `arm count pin`: MotorLayout.SPIN "M1" 1.0 -> -1.0. RED: every class's "quad pin: <class> mixer is bit-identical" and "... trace is bit-identical" (tiny_whoop, toothpick, sub250_35, cinewhoop_3, four_inch, five_inch, ...). Reverted -> ALL 80 PASSED.
- T1 `arm count pin`: swap M1/M2 in MotorMixer's native-path return. RED: same "mixer" and "trace" checks for every class. Reverted -> ALL 80 PASSED.
- T2 `arm count hold`: MotorMixer geometry branch emits 0 for motors 5.. (old four-column mixer). RED: "6 arms: hover 10 s is finite", "6 arms: hold 10 s, max tilt under 2 deg", "6 arms: ... altitude within 0.2 m", and the same three for 8 arms (6/7 failed; the quad check stays green). Reverted -> ALL 7 PASSED.
- T3 `arm count motor out`: MotorMixer ignores the failed mask (`mixer_gains([], ...)`). RED: "hex M1 out, FC told: stays under 5 deg" (9.0 deg), "hex M1 out, FC NOT told: tilts more than when told" (9.0 vs 9.0). Reverted -> ALL 5 PASSED. NOTE: a blind hex only reaches 9 deg (the rate loop absorbs most of it), not 45 deg as the spec guessed, and not under 15, so the survive bound is 5 deg here (told = 2.4 deg).
- T4 `arm count warnings`: ArmCountPlausibility.warnings_for returns [] at once. RED: "hex: every motor's warning is exactly the computed sentence", "loaded hex: M1 out says exactly 'cannot hold level flight'", "5 arms: odd-count warning, exact text", "arm_count 0: warning carries the reason, exact text". Reverted -> ALL 15 PASSED.

## D notes
- New `ArmCountPlausibility` (src/assembly/arm_count_plausibility.gd), registered at the end of Build.warnings(). Exact texts are constants: CANNOT_HOLD, SURVIVES ("survives at %d%% of hover thrust": X = max level thrust over weight, so it is >= 100), YAW_DEGRADED, GEOMETRY_PROBLEM, ODD_ARMS. Level check = LP over per-motor thrusts (solved by its dual, vertex enumeration), zero roll/pitch torque about the CoM, caps = reachable peak thrust / rotor equivalents; yaw = same with zero reaction torque. Coax lists "<name>" (upper out) and "<name> lower".
- A plain 4-motor quad gets NO motor-out lines (every line would say "cannot hold"); every other arrangement does. Ids added to WarningRows (ARMS row).
- FlightController.set_geometry now KEEPS the motor-out mask when the motor count is unchanged (main.gd rebuilds call it); main already carries prop_damage across rebuilds. DroneCore.fail_motor(i) = prop_damage 1.0.
- Tests: tests/test_arm_count_hold.gd (T2, also the fly() harness with a light altitude loop, because open-loop hover throttle drifts 1.6 m in 10 s even for the quad), test_arm_count_motor_out.gd (T3), test_arm_count_warnings.gd (T4).

## A2 notes
- New: `MotorGeometry` (src/sim/motor_geometry.gd): `quad(levels)`, `from_arms(n, angles_deg=[], motors_per_arm=1)` (n==4 with no angles = THE quad), `validate(arm_m)` -> ""/reason, `count`, `names`, `angles_deg`, `spins`, `is_front`, `is_right`, `levels_per_position`, `standard_quad`, `position_at(i, arm_m)`, `positions_at(arm_m)`, `index_of(name)`, `motor_total()`, `effectiveness()`, `mixer_gains(failed=[], spins_override)` (row-major 3xN, cached). Non-quad names M1..MN clockwise from the smallest angle, spin alternates from +1.
- `MotorLayout`: optional trailing `geometry` on spin_map, spin_array, motor_position, thrust_torque, torque_from_motor; `geometry_from_specs(specs, motors_per_arm)`, `geometry_for(g)`. `MotorMixer.mix(..., vbat_scale, geometry=null, failed=[])`; native `mix` for standard quad with nothing failed, else `mix_n`.
- Build: `build.geometry` (refreshed in _recompute), `geometry_problem` ("" ok; invalid arm data falls back to the quad so maths stays finite; D should surface the reason). Locals named `geometry` in build.gd were renamed `prop_geo` (shadow warnings are errors). Mass-part loops, centroid, hover trim, motor_count, thrust_rotor_equivalents, drag areas, _holds_collective use geometry. build_drone_core sets core.geometry and powertrain.set_motor_count.
- DroneCore: `geometry` property (setter resizes prop_damage/last_motor_cmds/_spins and sets powertrain motor count); step/contact points/H-force/flap use the count. The vibration push (`gyro.vibration.set_rpm`) is SKIPPED when N != 4: VibrationModel is still four-rotor (arrays, axes, yaw signs). Migrator/C: generalise it.
- FC: `FlightController.set_geometry(g)`, `set_motor_out(index_or_name)` (RateModeController `failed_motors`, `clear_motors_out()`); main.gd/flight_rig.gd do NOT yet call set_geometry (they build FlightController without it, so non-quad play needs `fc.set_geometry(build.geometry)` added at those two sites). turtle_mix and mix_range take optional geometry.
- Not done: coax per-level motor-out scaling; Build checks (D); half-span for non-quad uses max |z|.
- Probe: tools/arm_count_core_probe.gd (hex/octo 3 s hover: no NaN, tilt ~0.5 deg, drift ~-0.10 m with the quad tune).

## B notes
- Migrated to geometry: VibrationModel (`set_geometry`, `rotor_count()`, N rotors; `VibrationModel.new(arm, geometry=null)`, for_build passes build.geometry; DroneCore pushes rpm/damage for every N and re-sizes an existing model when `core.geometry` is set), main.gd + flight_rig.gd (`fc.set_geometry(build.geometry)`), frame_bench (mixer/torque/powertrain count), bench_stand (spin = geometry.spins[0]), motor_map_markers, config_diagram (`plan_corner(name, arrangement)`; non-quad on a circle with spokes), config_motors_panel (rows synced to geometry.names), config_figures.spin_check, config_plausibility (`diagonals_for(geometry)`: only the quad has the diagonal-pair rule, others check net spin only; section_rows shows the net row alone), mount_layout.reach_m(arm, geometry), assembly_tweaks, arm_guard (seat_position_m trailing geometry; part_masses), printed_parts quantity, propulsion_figures guard mass, rate_tune vibration probe, video_figures, Observables (`index_of(name, geometry)`, mean_rpm/rpm_spread use rpm.size()).
- NOT changed (quad-only by design): Rust `is_downstream` (even index = rear; hex/octo rear flags would need a geometry-derived mask passed from GD, not cheap), audio RotorSynth + FlightRecorder columns + BenchInstruments (fixed MOTOR_COUNT = 4: motors 5+ are silent / unrecorded), AirframeDocument presets (`_add_motors`/arms are four-motor), design_app `MOTOR_NAMES[0]` (always M1, fine).
- For C (3D): airframe_model/frame_model/sim_drone_model/propeller_mesh still key meshes by the quad names; use `build.geometry.names` / `position_at(i, arm)`; `ArmGuard.seat_position_m(name, arm, stator, len, geometry)` takes the geometry; `MotorMapMarkers` already draws per geometry; `ConfigDiagram.plan_corner` shows the plan layout idea.
- For D: `build.geometry_problem` is still not surfaced; `fc.set_geometry` clears failed_motors (main.gd calls it on every air-density rebuild too, which would drop a motor-out mask: guard it if the mask must survive); RotorSynth/Recorder note above.
- Probe: tools/arm_count_core_probe.gd now also checks the vibration model is sized to N and gives a finite non-zero shake (hex 0.0145, octo 0.0093 rad/s at hover; quad 0.0297).

## C notes
- New `ClassModelFit` (src/sim/class_model_fit.gd): `matches(glb_positions, geometry, tol_deg=6)` compares COUNT and azimuth (not radius); `glb_motor_positions(part_nodes)`. SimDroneModel skips the check for `standard_quad` (quads unchanged); otherwise on mismatch frees the GLB and draws `AirframeModel` (`model.uses_glb=false`, `model.fallback`), set_rates_rpm/set_all_rates_rpm/camera_eye delegate to it.
- AirframeModel: `geometry` (from build.geometry), `_names()`/`_hub()`, loops over geometry names, spin_map(config, geometry), coax lower motor+prop under each pad (`lower_propeller_meshes`, rate shared). FrameModel.rebuild/rebuild_document take trailing `(geometry, arm_m)`; non-quad geometry skips the plate document and draws the stand-in body (arms at geometry angles). ArmGuardMesh.arm_basis(name, geometry).
- Not done: matched non-standard 4-arm GLB still maps corners to M1..M4 by quad order; procedural path has no per-prop chip/damage discs (set_damage is a no-op there); coax GLB-vs-procedural for non-quad coax untested visually.
- Test: suite "arm count 3d" (16 checks). Screenshots /tmp/arm_hex.png, /tmp/arm_octo.png via tools/arm_count_capture.gd (looked at: 6 and 8 arms with props).
