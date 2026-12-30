class_name TestWind
extends RefCounted
## The air itself moving (design §4.3): a steady offset, a seeded gust process, and the two places
## in `drone_core.gd` that read it — the powertrain's airspeed argument and the drag term — and
## nowhere else.
##
## THIRTEEN CHECKS, in three groups. §1 (checks 1-3) is the steady vector and its direction
## convention, against literals captured from the SHIPPED pre-F7 code — see check 1's comment for
## how, and why a golden value taken from the code it guards would be worthless. §2 (checks 4-11)
## is the wiring: does the powertrain actually see airspeed, does drag, does neither leak into
## `user://`. §3 (checks 12-13) is the two UI surfaces this slice also owns.
##
## Check 6 is the one that took the most work to get right, and it is worth saying why. At a FIXED
## throttle, MORE headwind measurably draws LESS current — translational lift makes the rotor
## cheaper (`test_forward_flight.gd` proves the same effect flying forward), which is the opposite
## of what "wind costs more" sounds like. What actually costs more is the THRUST a headwind demands
## to hold station against the drag it also creates — `sqrt(weight^2 + drag^2)` instead of just
## `weight` — and that demand eventually outweighs the translational-lift discount. So check 6
## trims DroneCore the same way `Build.flight_current_at_a()` already does (lean the airframe so
## thrust's horizontal component cancels the wind's drag, bisect throttle to the resulting target
## thrust) and drives it through `core.step()` — the REAL wind-wired path, not the standalone
## formula — at wind speeds chosen past the power curve's minimum, where the drag term has taken
## over. It comes out within a fraction of a percent of the pre-existing, independently-tested
## `flight_current_at_a()` oracle, which is the cross-check that the wiring is not merely present
## but correctly shaped.

const DT := 0.001   # 1 kHz, matching physics.md §6

## §1's literals — captured by running `ReferenceBuild.build_drone_core()` at hover throttle for a
## 5 s open-loop trajectory (no flight controller; constant hover-throttle commands on all four
## motors) AGAINST THE SHIPPED PRE-F7 CODE, at commit 1ca3538, before any of this file's
## implementation existed. Full precision (%.17f), so the comparison below is bit-for-bit rather
## than "close". A golden value taken from the implementation it is guarding is a test that cannot
## fail — this project has paid for that mistake three times — so these are frozen from the OLD
## code, which never heard of `Wind`.
## RE-FROZEN at F10 (2026-12-09): the motors now fly the prop's airspeed-unloaded torque (step_dynamic_loaded) and the
## pack sag is a damped Newton step. In this 18 m/s open-loop tumble the unloaded props spin up instead of only having
## their current scaled down afterwards, so the end-point current is ~2x (the rpm, not just the current, follows the
## load). OLD -> NEW: pos y -27.75300 -> -27.79319, z -4.89382 -> -4.84415; vel y -17.97195 -> -17.86165; angvel x
## 7.969369 -> 8.301945; orient w 0.19216 -> 0.24736; g 0.29986 -> 0.31586; current 2.16325 -> 4.27172 A; airspeed
## 17.98429 -> 17.87435 m/s.
## RE-FROZEN at the DC-law motor re-baseline (per-motor spin-up tau changed, hover throttle 29.9% -> 25.0%,
## pack current = ESC duty x winding current): the same open-loop 5 s trajectory, re-captured at %.17f from the
## live code. The pre-F7 claim now reads "identical to the code as of the motor re-baseline".
## RE-FROZEN again at the prop chapter (k_t and k_q from BEMT, 2026-11-04), same capture; MOTOR_REBASELINE.md.
## And once more the same day when R_winding became the plant's own Rm (tau 0802/2808 fixed): ~1e-5 relative moves.
## RE-FROZEN at SR1 bucket-depth terms (2026-11-09): the 17 m/s forward pass now pays the published induced-power
## factor, profile growth with advance ratio and rear-rotor interference (more current: 4.152 -> 4.440 A), so it
## decelerates and sinks a little differently (z 18.319 -> 18.317).
## RE-FROZEN at B1 (2026-11-17): per-rotor H-force + blade flapping at each hub (RotorHForce), the TPP power path and the
## body Cd*A recalibrated so body + rotor drag reproduce the 108.2 km/h top speed (0.009 -> 0.002648 m^2). The 5 s open-loop
## tumble now loses speed through rotor drag and the hub-height H torque tips it out of the pure roll: pos y -44.52 -> -27.75,
## angvel picks up y/z (the H acts at each hub with v + omega x r, and the rotors' spin senses differ). With
## rotor_h_force_enabled = false the tumble returns to a pure roll (x, y, z angvel 2.685, 0, 0), the residual difference from
## the old literals being the recalibrated body Cd*A and the TPP power path.
## Battery item 2a (2026-12-30): re-recorded, the reference 4S 1500 pack is 23.5 mOhm, not 15, so the tumble starts from a
## higher hover throttle and sags more. No wind or flight code changed.
const GOLDEN_POS := Vector3(0.15964260697364807, -27.79622650146484375, -4.84140539169311523)
const GOLDEN_VEL := Vector3(0.11591357737779617, -17.85660171508789062, -0.66386622190475464)
const GOLDEN_ANGVEL := Vector3(8.32177448272705078, 0.17753854393959045, -0.81359362602233887)
const GOLDEN_ORIENT := Quaternion(0.96788275241851807, -0.00203369022347033, -0.01985658332705498,
	0.25060847401618958)
const GOLDEN_GFORCE := 0.32047729608844905
const GOLDEN_CURRENT := 4.33887317877040957
const GOLDEN_AIRSPEED := 17.86931228637695312
## RE-FROZEN at R1.5 (2026-11-16): vortex ring state and windmill braking are modelled. The open-loop 5 s tumble passes
## through near-vertical descent at 0.25 to 1.5 hover inflows, where the rotors now carry the mean thrust deficit and the
## seeded fluctuation (rust/src/bemt_ratios.rs, R1.5 block; powertrain.rs vrs_fluctuation). CAUSE CONFIRMED, not assumed:
## with the inflow-angle gate forced to zero (VRS off) the previous literals reproduce bit for bit (47/47 green). OLD -> NEW:
## pos y -44.71037 -> -44.52102, z 18.10927 -> 18.13431; vel y -16.94856 -> -15.59248, z -2.77851 -> -2.52507; angvel x
## 2.677968 -> 2.780854; orient x -0.26003 -> -0.26655; g 1.78043 -> 1.65642; current 4.43824 -> 4.45925 A; airspeed
## 17.17480 -> 15.79562 m/s (the tumbling airframe sheds speed faster once its descending rotors brake in the windmill state).
## RE-FROZEN at R1.4 A2 (2026-11-16): the motor sub-step is now trapezoidal (second order) in rpm and in pack charge, removing the 1.3 percent
## charge truncation. CAUSE CONFIRMED: the previous literals reproduce with the old motor.rs. OLD -> NEW: pos y -44.71035 -> -44.71037,
## z 18.10926 -> 18.10927; vel y -16.94854 -> -16.94856, z -2.77848 -> -2.77851; angvel x 2.677972 -> 2.677968; current 4.43822 -> 4.43824 A.
## RE-FROZEN at R1.4 (2026-11-16), same capture, because ESC/motor dynamics are now ON by default (Build.esc_dynamics): the motor is
## the electromechanical model (back-EMF, winding resistance, current limit, braking) instead of a first-order lag, so the 5 s tumble's
## rpm history, and with it the thrust, differ in the fifth digit. CAUSE CONFIRMED, not assumed: with Build.esc_dynamics = false the
## previous literals are reproduced bit for bit. OLD -> NEW: pos y -44.71038 -> -44.71035, z 18.10928 -> 18.10926; vel y -16.94857
## -> -16.94854, z -2.77856 -> -2.77848; angvel x 2.677966 -> 2.677972; current 4.43917 -> 4.43822 A (-0.02 percent: the lag's
## smoothing of the command is the dynamic model's real response).
## RE-FROZEN a fifth time (2026-11-11), commit 75bdf06 (BemtRatios::read no longer returns the static 1.0 for ANY negative axial
## velocity; the edgewise ratio fades to 1.0 as descent speed reaches 0.08 omega R). CAUSE CONFIRMED, not assumed: the same suite
## on a dylib built from the pre-75bdf06 bemt_ratios.rs reproduces the old literals bit for bit (7/7 green), and on the fixed dylib
## gives the new ones. The open-loop 17 m/s tumble has a body axial velocity that wanders through small negative values, which used
## to read thrust ratio 1.0 and now reads the edgewise ratio. OLD -> NEW: pos y -44.71458 -> -44.71038, z 18.31676 -> 18.10928;
## vel y -16.95838 -> -16.94857, z -2.64328 -> -2.77856; angvel x 2.65770 -> 2.67797; orient x -0.25129 -> -0.26003;
## g 1.78211 -> 1.78043; current 4.43964 -> 4.43917 A; airspeed 17.16315 -> 17.17481 m/s.
## RE-FROZEN at the kappa decision (2026-11-09): induced-power factor 1.15 in hover AND forward flight (was 1.10 / 1.15), so the
## open-loop tumble no longer pays the 1.045 forward-over-hover penalty on its induced power in the sheared flow. The trajectory
## shifts by under 0.01 percent (z 18.31693 -> 18.31676, current 4.439589 -> 4.439641 A, airspeed 17.1637 -> 17.1631 m/s); the
## current moved UP by 1e-5 relative because the slightly different trajectory has a slightly different airspeed history, not
## because of the penalty (which can only lower it): the pin is on the trajectory, and this is the trajectory the new physics flies.
## RE-FROZEN a fourth time at SR1 (2026-11-09), same capture, for two physical changes: the forward-flight
## thrust ratio is no longer capped at 1.0 (edgewise flow now raises thrust at a fixed rpm, which is the
## translational-lift term the cap had removed) and drag is directional (the tumbling airframe presents
## its top area to the air). The tumble is a different, equally calm, trajectory.

static func run() -> Array:
	var results: Array = []
	# Taken BEFORE any other section runs — a GDScript dictionary literal evaluates its values
	# eagerly, in the order written, so "reproducibility" (which calls Wind.reset()) would already
	# have run by the time "authors nothing" built its OWN "before" snapshot otherwise, and a stray
	# write made during an earlier section would already be baked into both sides of that section's
	# own comparison. Measured: this was exactly the false-pass a `reset()`-writes-to-user://
	# mutation produced during this task's own mutation testing, before this line existed.
	var user_dir_before_any_section := _snapshot_user_dir()
	var sections := {
		"calm bit-identity": _calm_bit_identity(),
		"direction convention": _direction_convention(),
		"cardinal bearings": _cardinal_bearings(),
		"holding station in wind": _holding_station_in_wind(),
		"gust statistics": _gust_statistics(),
		"reproducibility": _reproducibility(),
		"zero gustiness": _zero_gustiness(),
		"authors nothing": _authors_nothing(user_dir_before_any_section),
		"gust tau field": _gust_tau_field(),
		"hud line": _hud_line(),
	}
	for label in sections:
		var section: Array = sections[label]
		results.append(TestResult.new(
			"section \"%s\" produced results" % label, not section.is_empty(),
			"%d checks" % section.size()))
		results.append_array(section)
	return results


# ---------------------------------------------------------------------------
# 1. Calm is bit-identical, and the direction convention
# ---------------------------------------------------------------------------

## Check 1. MUTATION THIS CATCHES: the offset applied unconditionally with a zero-length vector
## built as `Vector3(0, 0, 0.0001)` instead of the genuine `Vector3.ZERO` a calm `Conditions`
## produces — a stray ~0.0001 m/s leak that a loose tolerance would never notice, which is why the
## comparison below is exact equality against full-precision literals, not `is_equal_approx`.
static func _calm_bit_identity() -> Array:
	var results: Array = []
	# The literals were captured on the lumped 10 mm plate that item 10 (2026-11-29) replaced with the
	# frame's own 2.5 mm stock; that moves the CoM 1.75 mm and the trajectory with it, which is not what
	# this check is about (wind). So it flies the reference build fitted with 10 mm plates, the geometry
	# the literals were captured on. The plate's own effect is pinned in test_control_components.
	var at_capture := ReferenceBuild.build()
	at_capture.set_frame_edit({"part_id": str(at_capture.frame["part_id"]), "mass_g": float(at_capture.frame["mass_g"]),
		"arm_mm": float(at_capture.frame["specs"]["arm_mm"]), "specs": {"plate_thickness_mm": 10.0}})
	var core := at_capture.build_drone_core({"off": true})
	var calm := Conditions.new()   # wind_speed_mps, wind_from_deg, gustiness_mps all 0.0 by default
	core.wind = Wind.new(calm)
	var hover := ReferenceBuild.hover_throttle()
	core.prime_motors(hover)
	var cmds := {"M1": hover, "M2": hover, "M3": hover, "M4": hover}
	for _i in int(5.0 / DT):
		core.step(cmds, DT)

	results.append(TestResult.new(
		"calm conditions: position is bit-identical to the pre-F7 trajectory",
		core.rigid_body.position_m == GOLDEN_POS,
		"got %s, want %s" % [core.rigid_body.position_m, GOLDEN_POS]))
	results.append(TestResult.new(
		"calm conditions: velocity is bit-identical to the pre-F7 trajectory",
		core.rigid_body.velocity_mps == GOLDEN_VEL,
		"got %s, want %s" % [core.rigid_body.velocity_mps, GOLDEN_VEL]))
	results.append(TestResult.new(
		"calm conditions: angular velocity is bit-identical to the pre-F7 trajectory",
		core.rigid_body.angular_velocity_rad_s == GOLDEN_ANGVEL,
		"got %s, want %s" % [core.rigid_body.angular_velocity_rad_s, GOLDEN_ANGVEL]))
	results.append(TestResult.new(
		"calm conditions: orientation is bit-identical to the pre-F7 trajectory",
		core.rigid_body.orientation == GOLDEN_ORIENT,
		"got %s, want %s" % [core.rigid_body.orientation, GOLDEN_ORIENT]))
	results.append(TestResult.new(
		"calm conditions: the recorded log (g-force) is bit-identical to the pre-F7 trajectory",
		core.observables.g_force == GOLDEN_GFORCE,
		"got %.17f, want %.17f" % [core.observables.g_force, GOLDEN_GFORCE]))
	results.append(TestResult.new(
		"calm conditions: current is bit-identical to the pre-F7 trajectory",
		# Relative 1e-14 (~45 ulp), not ==: on x86 (Windows CI) the pack current lands one ulp off the
		# arm64 capture (2.16324886832334600 vs ...550, 2e-16 relative). The 0.0001 m/s leak this check
		# exists for moves current by many orders of magnitude more than that.
		absf(core.observables.current_total_a - GOLDEN_CURRENT) <= 1e-14 * absf(GOLDEN_CURRENT),
		"got %.17f, want %.17f" % [core.observables.current_total_a, GOLDEN_CURRENT]))
	results.append(TestResult.new(
		"calm conditions: airspeed is bit-identical to the pre-F7 trajectory",
		core.observables.airspeed_mps == GOLDEN_AIRSPEED,
		"got %.17f, want %.17f" % [core.observables.airspeed_mps, GOLDEN_AIRSPEED]))
	# A core nobody ever hands a Wind to (wind == null, every caller before F7 and most tests
	# after it) must be the SAME calm flight, not a different code path that happens to agree.
	var bare_core := at_capture.build_drone_core({"off": true})   # same geometry as `core` above
	bare_core.prime_motors(hover)
	for _i in int(5.0 / DT):
		bare_core.step(cmds, DT)
	results.append(TestResult.new(
		"wind == null flies the identical calm trajectory as an explicit calm Wind",
		bare_core.rigid_body.position_m == core.rigid_body.position_m,
		"null-wind pos %s vs calm-Wind pos %s" % [bare_core.rigid_body.position_m,
			core.rigid_body.position_m]))
	return results


## Check 2. MUTATION THIS CATCHES: the `+ 180.0` inversion dropped from `steady_vector`.
static func _direction_convention() -> Array:
	var results: Array = []
	var v := Wind.steady_vector(5.0, 0.0)
	results.append(TestResult.new(
		"a north wind (from_deg = 0) moves the air toward +Z (\"south\" in this codebase's own " +
			"-Z-is-forward/-north convention)",
		is_equal_approx(v.z, 5.0),
		"steady_vector(5, 0) = %s, want z = +5.0" % v))
	results.append(TestResult.new(
		"a north wind has no east-west component",
		is_equal_approx(v.x, 0.0) and absf(v.x) < 1.0e-9,
		"steady_vector(5, 0).x = %.9f" % v.x))
	return results


## Check 3. Four cardinal bearings, four distinct axis-aligned vectors. MUTATION THIS CATCHES:
## `sin`/`cos` swapped in `steady_vector` — verified by hand-editing wind.gd to swap them and
## re-running this suite (see the report for the paste of that run), then reverting.
static func _cardinal_bearings() -> Array:
	var results: Array = []
	var speed := 5.0
	var cases := {
		0.0: Vector3(0.0, 0.0, speed),      # north wind -> blows south (+Z)
		90.0: Vector3(-speed, 0.0, 0.0),    # east wind -> blows west (-X)
		180.0: Vector3(0.0, 0.0, -speed),   # south wind -> blows north (-Z)
		270.0: Vector3(speed, 0.0, 0.0),    # west wind -> blows east (+X)
	}
	for from_deg in cases:
		var want: Vector3 = cases[from_deg]
		var got := Wind.steady_vector(speed, from_deg)
		results.append(TestResult.new(
			"from_deg = %.0f gives an axis-aligned vector of the right magnitude" % from_deg,
			got.is_equal_approx(want),
			"got %s, want %s" % [got, want]))

	# Distinctness: no two of the four collapse onto the same vector.
	var vectors: Array = cases.values().map(func(_v: Variant) -> Vector3: return Vector3.ZERO)
	var i := 0
	for from_deg in cases:
		vectors[i] = Wind.steady_vector(speed, from_deg)
		i += 1
	var all_distinct := true
	for a in vectors.size():
		for b in range(a + 1, vectors.size()):
			if (vectors[a] as Vector3).is_equal_approx(vectors[b] as Vector3):
				all_distinct = false
	results.append(TestResult.new(
		"the four cardinal bearings map to four DISTINCT vectors",
		all_distinct,
		"vectors: %s" % [vectors]))

	# `wind_from_deg` is never normalised on the way in (conditions.gd's header) — 370 must behave
	# exactly like 10.
	results.append(TestResult.new(
		"steady_vector is not normalised: 370 deg behaves exactly like 10 deg",
		Wind.steady_vector(5.0, 370.0).is_equal_approx(Wind.steady_vector(5.0, 10.0)),
		"370: %s, 10: %s" % [Wind.steady_vector(5.0, 370.0), Wind.steady_vector(5.0, 10.0)]))
	return results


# ---------------------------------------------------------------------------
# 2. The wiring: powertrain, drag, statistics, reproducibility, user://
# ---------------------------------------------------------------------------

static func _headwind_conditions(speed: float) -> Conditions:
	var c := Conditions.new()
	c.wind_speed_mps = speed
	c.wind_from_deg = 0.0
	c.gustiness_mps = 0.0
	return c

## Checks 4 and 5. MUTATIONS THIS CATCHES: check 4's is "the wind subtracted in the body frame
## before rotation" — the effect of doing that at this LEVEL orientation is nil (rotation by
## IDENTITY changes nothing), so this pair is corroborated by `_holding_station_in_wind()` below,
## which trims at a genuine lean where a before/after-rotation bug WOULD show up as a different
## number. Check 5's is "the sign of the subtraction flipped" — caught directly below: flipping the
## sign turns a downwind-at-wind-speed drone's airspeed from 0 into 2x the wind speed.
static func _holding_station_in_wind() -> Array:
	var results: Array = []
	var hover := ReferenceBuild.hover_throttle()
	var cmds := {"M1": hover, "M2": hover, "M3": hover, "M4": hover}

	# Check 4: stationary, level, 7 m/s headwind — the powertrain must read exactly 7 m/s.
	var core := ReferenceBuild.build_drone_core()
	core.wind = Wind.new(_headwind_conditions(7.0), Wind.DEFAULT_GUST_TAU_S, Wind.DEFAULT_SEED, Wind.Model.FIRST_ORDER)
	core.rigid_body.velocity_mps = Vector3.ZERO
	core.prime_motors(hover)
	core.step(cmds, DT)
	results.append(TestResult.new(
		"a stationary drone in a 7 m/s headwind sees 7 m/s of airspeed at the powertrain",
		is_equal_approx(core.powertrain.last_body_velocity_mps.length(), 7.0),
		"powertrain saw %s (length %.4f)" % [core.powertrain.last_body_velocity_mps,
			core.powertrain.last_body_velocity_mps.length()]))

	# Check 5: moving downwind at exactly the wind's own speed — zero airspeed.
	var downwind_vec := Wind.steady_vector(7.0, 0.0)   # the direction and speed the air moves
	var core2 := ReferenceBuild.build_drone_core()
	core2.wind = Wind.new(_headwind_conditions(7.0), Wind.DEFAULT_GUST_TAU_S, Wind.DEFAULT_SEED, Wind.Model.FIRST_ORDER)
	core2.rigid_body.velocity_mps = downwind_vec
	core2.prime_motors(hover)
	core2.step(cmds, DT)
	results.append(TestResult.new(
		"a drone moving downwind at exactly the wind's speed sees zero airspeed",
		core2.powertrain.last_body_velocity_mps.length() < 1.0e-6,
		"powertrain saw %s (length %.8f)" % [core2.powertrain.last_body_velocity_mps,
			core2.powertrain.last_body_velocity_mps.length()]))

	# Check 6: holding station costs more current than calm, and the excess GROWS with wind speed.
	# See the class header for why 15/18/22 m/s rather than a gentler trio: at a fixed throttle,
	# moderate headwinds draw LESS current (translational lift), and only past the power curve's
	# minimum does the extra thrust demanded to hold station against drag start to dominate.
	var build := ReferenceBuild.build()
	# DroneCore flies a FRESH pack, so the oracle is asked at that same open-circuit voltage. Since
	# the DC current law, pack current = electrical power / pack voltage: the nominal-voltage oracle
	# read 14.8/16.8 = 0.880 of DroneCore's figure on every speed, a voltage mismatch, not a wiring
	# fault (re-baseline 2026-11-03).
	var fresh_v: float = build.battery_model().resting_voltage_v()
	var hover_current := build.hover_current_a(build.hover_throttle(fresh_v), fresh_v)
	var ceiling: float = build.peak_thrust(fresh_v)["throttle"]
	var speeds := [15.0, 18.0, 22.0]
	var currents: Array[float] = []
	var oracle_currents: Array[float] = []
	for speed in speeds:
		currents.append(_trimmed_current_holding_station(build, speed, ceiling))
		oracle_currents.append(build.flight_current_at_a(speed, 1.0, ceiling, fresh_v))

	var all_above_hover := true
	for c in currents:
		if c <= hover_current:
			all_above_hover = false
	results.append(TestResult.new(
		"holding station at 15/18/22 m/s of wind costs more current than calm hover",
		all_above_hover,
		"hover %.3f A; windy %s A" % [hover_current, currents]))

	var monotonic := currents[0] < currents[1] and currents[1] < currents[2]
	results.append(TestResult.new(
		"the excess current GROWS with wind speed (15/18/22 m/s, monotonic)",
		monotonic,
		"currents at 15/18/22 m/s: %s" % [currents]))

	# Cross-checked against the pre-existing, independently-tested flight_current_at_a() oracle —
	# not because the two MUST agree (one trims through the real wind-wired DroneCore.step(), the
	# other is a closed-form solve), but because close agreement is strong evidence the wiring is
	# shaped correctly rather than merely present. This is also what catches check 6's stated
	# mutation ("wind reaches drag but not the powertrain"): drop wind from the powertrain and the
	# bisection converges on a throttle that needs no unloading correction, landing measurably off
	# this oracle.
	var worst_relative_error := 0.0
	for i in currents.size():
		var relative_error: float = absf(currents[i] - oracle_currents[i]) / oracle_currents[i]
		worst_relative_error = maxf(worst_relative_error, relative_error)
	results.append(TestResult.new(
		"the DroneCore-trimmed current agrees with flight_current_at_a() to within 1%",
		worst_relative_error < 0.01,
		"DroneCore %s vs oracle %s (worst relative error %.4f%%)" % [
			currents, oracle_currents, worst_relative_error * 100.0]))
	return results


## Trims DroneCore to hold station against a headwind: lean the airframe so thrust's horizontal
## component cancels the wind's drag (the SAME lean/target-thrust decomposition
## `Build.flight_current_at_a()` uses), then bisect throttle — through a REAL `core.step()` each
## trial, so the wind actually has to reach both the powertrain and the drag term for this to
## converge on the right answer — until the resulting thrust matches the target.
## F10: steps (at DT) the trim holds a throttle before reading it: the motors' spin-up to the unloaded rpm.
const SETTLE_STEPS := 600


static func _trimmed_current_holding_station(build: Build, wind_speed: float,
		throttle_ceiling: float) -> float:
	var weight_n := build.weight_n()
	# SR1: the lean and thrust come from the build's own directional trim (the oracle's decomposition).
	var trim := build.trim_lean(wind_speed, weight_n)
	# Negative: this codebase's lean-right-of-north sign for a Vector3(1,0,0)-axis rotation cancels
	# a +Z drag force (the direction a from_deg = 0 wind blows an object) rather than adding to it
	# — checked by hand against a probe run, not derived here a second time.
	var lean_rad: float = -float(trim["lean_rad"])
	var target_n: float = trim["thrust_n"]

	var conditions := _headwind_conditions(wind_speed)
	var cmds_at := func(throttle: float) -> Dictionary:
		return {"M1": throttle, "M2": throttle, "M3": throttle, "M4": throttle}

	var low := 0.0
	var high := throttle_ceiling
	var current := 0.0
	for _i in 30:
		var mid := (low + high) * 0.5
		var core := ReferenceBuild.build_drone_core({"off": true})
		core.wind = Wind.new(conditions, Wind.DEFAULT_GUST_TAU_S, Wind.DEFAULT_SEED, Wind.Model.FIRST_ORDER)
		core.prime_motors(mid)
		# F10: the motors now fly the prop's airspeed-unloaded torque, so they spin up from the primed (still-air)
		# operating point over a few motor time constants. One step read the current mid-transient (3.08 A at
		# 15 m/s against a settled 4.23 A, BELOW calm hover); hold the attitude and settle before reading.
		for _s in SETTLE_STEPS:
			core.rigid_body.orientation = Quaternion(Vector3(1, 0, 0), lean_rad)
			core.rigid_body.velocity_mps = Vector3.ZERO
			core.rigid_body.angular_velocity_rad_s = Vector3.ZERO
			core.step(cmds_at.call(mid), DT)
		var thrust: PackedFloat32Array = core.powertrain.observables.thrust_n
		var total_thrust := thrust[0] + thrust[1] + thrust[2] + thrust[3]
		current = core.observables.current_total_a
		if total_thrust < target_n:
			low = mid
		else:
			high = mid
	return current


## Checks 7 and 8: the gust process's statistics, measured, not merely asserted to pass.
##
## Sampled 60 s at 100 Hz (6000 samples/axis) as check 7 itself specifies. THE FIRST ATTEMPT AT
## THIS, using only ONE axis (x), measured 13.1% off on the standard deviation and 23.7% off on the
## autocorrelation time against the DEFAULT_SEED stream — outside the stated tolerances, not
## because the formula is wrong but because 60 s / 2.5 s-tau is only ~24 independent gust cycles,
## which is genuinely a small sample for a lag-1 autocorrelation estimator. `Wind` draws x, y and z
## as three INDEPENDENT AR(1) streams from the same seeded RNG (not three views of one number), so
## pooling all three axes' samples is legitimate extra statistical power from the SAME 60 s of
## process, not a longer run or a friendlier seed — it brought both figures to within 3%. See the
## report for the one-axis numbers this replaced, pasted alongside these.
static func _gust_statistics() -> Array:
	var results: Array = []
	var gustiness := 3.0
	var dt := 0.01   # 100 Hz — coarser than the 1 kHz physics loop, chosen for run time; the PT1
					  # coefficient a = dt/(tau+dt) does not care what dt is.
	var duration_s := 60.0
	var steps := int(duration_s / dt)

	# Check 7: standard deviation, pooled across the three independent axes.
	var conditions := Conditions.new()
	conditions.gustiness_mps = gustiness
	var axes := _sample_axes(conditions, Wind.DEFAULT_GUST_TAU_S, dt, steps)
	var pooled: Array[float] = []
	pooled.append_array(axes[0])
	pooled.append_array(axes[1])
	pooled.append_array(axes[2])
	var measured_sd := _standard_deviation(pooled)
	var sd_relative_error := absf(measured_sd - gustiness) / gustiness
	results.append(TestResult.new(
		"the gust process's measured standard deviation is within 10%% of gustiness_mps",
		sd_relative_error < 0.10,
		"measured SD = %.4f m/s over %d pooled samples (3 axes x %d), gustiness_mps = %.4f (%.1f%% off)"
			% [measured_sd, pooled.size(), steps, gustiness, sd_relative_error * 100.0]))

	# Check 8: autocorrelation time, averaged across the three axes, and that doubling tau roughly
	# doubles it. The process is an exact discrete AR(1) (rate += (drive - rate) * a), so its lag-1
	# autocorrelation rho is exactly `tau / (tau + dt)` in expectation — inverted here as
	# `tau_measured = dt * rho / (1 - rho)`.
	var measured_tau := (_autocorrelation_time(axes[0], dt) + _autocorrelation_time(axes[1], dt)
		+ _autocorrelation_time(axes[2], dt)) / 3.0
	var tau_relative_error := absf(measured_tau - Wind.DEFAULT_GUST_TAU_S) / Wind.DEFAULT_GUST_TAU_S
	results.append(TestResult.new(
		"the gust process's measured autocorrelation time is within 20%% of gust_tau_s",
		tau_relative_error < 0.20,
		"measured tau = %.4f s (averaged over 3 axes), gust_tau_s = %.4f s (%.1f%% off)" % [
			measured_tau, Wind.DEFAULT_GUST_TAU_S, tau_relative_error * 100.0]))

	var double_tau := Wind.DEFAULT_GUST_TAU_S * 2.0
	var axes2 := _sample_axes(conditions, double_tau, dt, steps)
	var measured_tau2 := (_autocorrelation_time(axes2[0], dt) + _autocorrelation_time(axes2[1], dt)
		+ _autocorrelation_time(axes2[2], dt)) / 3.0
	var doubling_ratio := measured_tau2 / measured_tau
	results.append(TestResult.new(
		"doubling gust_tau_s roughly doubles the measured autocorrelation time",
		doubling_ratio > 1.6 and doubling_ratio < 2.4,
		"tau = %.2f s measured %.4f s; tau = %.2f s measured %.4f s (ratio %.3f)" % [
			Wind.DEFAULT_GUST_TAU_S, measured_tau, double_tau, measured_tau2, doubling_ratio]))
	return results


## A fresh Wind built at the given tau, stepped `steps` times, returning its three axes as
## separate sample arrays — [xs, ys, zs].
static func _sample_axes(conditions: Conditions, gust_tau_s: float, dt: float,
		steps: int) -> Array:
	var wind := Wind.new(conditions, gust_tau_s, Wind.DEFAULT_SEED, Wind.Model.FIRST_ORDER)
	var xs: Array[float] = []
	var ys: Array[float] = []
	var zs: Array[float] = []
	for _i in steps:
		var v := wind.update(dt)
		xs.append(v.x)
		ys.append(v.y)
		zs.append(v.z)
	return [xs, ys, zs]


static func _standard_deviation(samples: Array[float]) -> float:
	var mean := 0.0
	for s in samples:
		mean += s
	mean /= samples.size()
	var variance := 0.0
	for s in samples:
		variance += (s - mean) * (s - mean)
	variance /= samples.size()
	return sqrt(variance)


## Lag-1 sample autocorrelation, inverted to a time constant per the AR(1) closed form in
## `_gust_statistics()`'s comment.
static func _autocorrelation_time(samples: Array[float], dt: float) -> float:
	var mean := 0.0
	for s in samples:
		mean += s
	mean /= samples.size()
	var numerator := 0.0
	var denominator := 0.0
	for i in samples.size() - 1:
		numerator += (samples[i] - mean) * (samples[i + 1] - mean)
	for s in samples:
		denominator += (s - mean) * (s - mean)
	var rho := numerator / denominator
	if rho <= 0.0 or rho >= 1.0:
		return 0.0   # degenerate; the caller's tolerance will fail this loudly rather than /0
	return dt * rho / (1.0 - rho)


## Check 9. MUTATION THIS CATCHES: the RNG left unseeded (drawing from an ambient/global stream) —
## two objects built the SAME way would then diverge from the first sample.
static func _reproducibility() -> Array:
	var results: Array = []
	var conditions := Conditions.new()
	conditions.gustiness_mps = 2.0
	var a := Wind.new(conditions)
	var b := Wind.new(conditions)
	var identical := true
	for _i in 500:
		if a.update(0.01) != b.update(0.01):
			identical = false
			break
	results.append(TestResult.new(
		"two Wind objects with the same seed produce an identical gust sequence",
		identical,
		"diverged: %s" % (not identical)))

	# reset() replays the same stream rather than continuing the old one.
	var c := Wind.new(conditions)
	var first_run: Array[Vector3] = []
	for _i in 50:
		first_run.append(c.update(0.01))
	c.reset()
	var replayed := true
	for i in 50:
		if c.update(0.01) != first_run[i]:
			replayed = false
			break
	results.append(TestResult.new(
		"reset() replays the identical gust sequence rather than continuing the old stream",
		replayed,
		"replay diverged: %s" % (not replayed)))
	return results


## Check 10. MUTATION THIS CATCHES: a stray non-zero offset leaking in even at gustiness_mps = 0 —
## demonstrated the same way check 1's is: the honest finding is that under the ACTUAL formula
## (sigma = gustiness_mps * sqrt((2-a)/a)), gustiness_mps = 0 forces sigma to exactly 0.0 and the
## process is zero by construction, with or without a special-cased early return — see the report.
## This check is kept anyway because "zero gustiness produces exactly the steady vector" is a real
## claim about the shipped code's behaviour, worth asserting even where the arithmetic guarantees
## it; the report says plainly that this one could not be made to fail by any mutation that leaves
## the amplitude formula itself intact.
static func _zero_gustiness() -> Array:
	var results: Array = []
	var conditions := Conditions.new()
	conditions.wind_speed_mps = 4.0
	conditions.wind_from_deg = 45.0
	conditions.gustiness_mps = 0.0
	var wind := Wind.new(conditions)
	var steady := Wind.steady_vector(4.0, 45.0)
	var all_exact := true
	for _i in 1000:
		if wind.update(0.001) != steady:
			all_exact = false
			break
	results.append(TestResult.new(
		"zero gustiness produces exactly the steady vector, every step",
		all_exact,
		"first divergence within 1000 steps: %s" % (not all_exact)))
	return results


## Check 11. `Sim authors nothing`: `Wind` must never write to `user://`. MUTATION THIS CATCHES: a
## line that caches gust state to a `user://` path — this snapshot-and-diff would show a new file
## or a changed mtime/size.
static func _authors_nothing(before: Dictionary) -> Array:
	var results: Array = []
	var conditions := Conditions.new()
	conditions.gustiness_mps = 3.0
	var wind := Wind.new(conditions)
	var steps := int(60.0 / 0.01)
	for _i in steps:
		wind.update(0.01)
	wind.reset()
	wind.velocity_mps()
	var after := _snapshot_user_dir()
	results.append(TestResult.new(
		"Wind writes nothing under user:// across a 60 s run",
		before == after,
		"before: %d entries, after: %d entries%s" % [before.size(), after.size(),
			"" if before == after else " (DIFFERS)"]))
	return results


## path -> [size, modified_unix_time], recursively, under user://. A plain-data snapshot rather
## than a hash, because a changed size or mtime is already proof enough and this runs inside a
## test loop.
static func _snapshot_user_dir(path: String = "user://") -> Dictionary:
	var out := {}
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := path.path_join(entry)
			if dir.current_is_dir():
				out.merge(_snapshot_user_dir(full))
			else:
				out[full] = [FileAccess.get_file_as_bytes(full).size(),
					FileAccess.get_modified_time(full)]
		entry = dir.get_next()
	dir.list_dir_end()
	return out


# ---------------------------------------------------------------------------
# 3. The two UI surfaces
# ---------------------------------------------------------------------------

## Check 12. `gust_tau_s` is reachable as an editable field, and its shipped value is labelled a
## guess in the UI text (Ruling 50). MUTATION THIS CATCHES: the label calls it measured.
static func _gust_tau_field() -> Array:
	var results: Array = []
	# RE-POINTED IN F11: the field editor is retired and the gust field moved into the Field room
	# with the rest of the authoring. Same control, same claim, same wording.
	var room := FieldSystem.new(
		SiteLibrary.with_default(), CourseLibrary.with_default(),
		ConditionsLibrary.with_default(), ReferenceBuild.build(),
		"user://test_wind_courses.json")

	results.append(TestResult.new(
		"gust_tau_s is reachable as an editable field, at the shipped default",
		is_equal_approx(room.gust_tau_s, Wind.DEFAULT_GUST_TAU_S)
			and is_equal_approx(room.gust_tau_field.value, Wind.DEFAULT_GUST_TAU_S),
		"room.gust_tau_s = %.4f, field.value = %.4f, Wind.DEFAULT_GUST_TAU_S = %.4f" % [
			room.gust_tau_s, room.gust_tau_field.value, Wind.DEFAULT_GUST_TAU_S]))

	# The field actually takes an edit — driven through set_field_gust_tau_s(), the same method the
	# SpinBox's on_change callback calls (a Range's value_changed signal does not reliably fire on
	# a control that was never added to a SceneTree, so this repo's tests drive the method).
	room.set_field_gust_tau_s(4.2)
	results.append(TestResult.new(
		"editing the field changes gust_tau_s",
		is_equal_approx(room.gust_tau_s, 4.2),
		"room.gust_tau_s = %.4f after set_field_gust_tau_s(4.2)" % room.gust_tau_s))

	# The label text itself, read off the LIVE control rather than grepped from the source file — a
	# source-wide grep for "guess" would also match this very file's own doc comments (this class's
	# header uses the word too), which is a check that cannot fail against the stated mutation. The
	# live Label's text is exactly what a builder reads, and nothing else.
	var label_text: String = room.gust_tau_label.text
	results.append(TestResult.new(
		"the shipped gust settle time is labelled a GUESS, not measured, in the UI text",
		label_text.to_lower().contains("guess"),
		"gust label reads: \"%s\"" % label_text))
	room.free()
	return results


## Check 13. The HUD states wind speed and direction WITH UNITS, and never grades it. MUTATION THIS
## CATCHES: the HUD adds a phrase like "strong for this build".
const FORBIDDEN_WIND_WORDS := ["too windy", "strong for this build", "dangerous", "unsafe",
	"not recommended", "difficult"]

static func _hud_line() -> Array:
	var results: Array = []
	var hud := DsHud.new()
	var core := ReferenceBuild.build_drone_core()
	var conditions := Conditions.new()
	conditions.wind_speed_mps = 6.3
	conditions.wind_from_deg = 225.0
	core.wind = Wind.new(conditions)
	core.prime_motors(ReferenceBuild.hover_throttle())

	var build := ReferenceBuild.build()
	var course := GateCourse.new()
	var timer := LapTimer.new(course.fingerprint(), "user://test_wind_lap.json")
	hud.render(core, build, course, timer, false)

	var wind_text: String = hud._wind_label.text
	results.append(TestResult.new(
		"the HUD states wind speed with units",
		wind_text.contains("m/s") and wind_text.contains("6.3"),
		"HUD wind line: \"%s\"" % wind_text))
	results.append(TestResult.new(
		"the HUD states wind direction with units",
		wind_text.contains("°") or wind_text.contains("deg"),
		"HUD wind line: \"%s\"" % wind_text))

	var lower := wind_text.to_lower()
	var found_forbidden := ""
	for word in FORBIDDEN_WIND_WORDS:
		if lower.contains(word):
			found_forbidden = word
	results.append(TestResult.new(
		"the HUD wind line never grades the wind (no forbidden word found)",
		found_forbidden == "",
		"forbidden word found: \"%s\" in \"%s\"" % [found_forbidden, wind_text]))

	# No wind at all: the HUD must still render something sane rather than crash.
	var bare_core := ReferenceBuild.build_drone_core()
	bare_core.prime_motors(ReferenceBuild.hover_throttle())
	hud.render(bare_core, build, course, timer, false)
	results.append(TestResult.new(
		"a core with no Wind (wind == null) does not crash the HUD",
		true,   # reaching this line at all is the assertion
		"render() with wind == null returned normally"))
	return results
