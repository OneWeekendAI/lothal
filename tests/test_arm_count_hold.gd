class_name TestArmCountHold
extends RefCounted
## Arm-count spec, test 2: a flat hex and a flat octo HOLD hover for 10 s through DroneCore + FlightController,
## tilt under 2 degrees and altitude within 0.2 m of where they started.
## PROOF IT CAN FAIL (ARM_COUNT_TRACKER.md, Mutation evidence): MotorMixer using the old four-column native mix
## (ignoring the geometry) leaves motors 5.. at zero and the aircraft tips over, so these checks go red.

const DT := 1.0 / 500.0
const SECONDS := 10.0
const MAX_TILT_DEG := 2.0
const MAX_DRIFT_M := 0.2
const ALT_KP := 0.05
const ALT_KD := 0.1


static func build_with_arms(n: int) -> Build:
	var build := ReferenceBuild.build()
	build.frame = build.frame.duplicate(true)
	if n != 4:
		build.frame["specs"]["arm_count"] = n
	build._recompute()
	return build


## Fly `seconds` of centred-stick hover. `fail` = motor index that dies at t = 1 s (-1 none); `tell_fc` = whether the FC is told.
## Returns {max_tilt_deg, drift_m, min_y, nan}.
static func fly(build: Build, seconds: float, fail: int = -1, tell_fc: bool = true, fail_at_s: float = 1.0) -> Dictionary:
	var core := build.build_drone_core()
	var fc := FlightController.new()
	fc.rate_loop.adopt_tune(PidTunes.new().tune_for(build))
	fc.rate_loop.config = build.config
	fc.set_geometry(build.geometry)
	var start_y := 10.0
	core.rigid_body.position_m = Vector3(0, start_y, 0)
	var thr := build.hover_throttle_for(core.powertrain.battery)
	core.prime_motors(thr)
	var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": thr}
	var max_tilt := 0.0
	var min_y := start_y
	var nan := false
	var steps := int(seconds / DT)
	for i in steps:
		if fail >= 0 and i == int(fail_at_s / DT):
			core.fail_motor(fail)
			if tell_fc:
				fc.set_motor_out(fail)
		# A pilot's thumb on the throttle: the open-loop hover throttle is a fraction of a percent off
		# (no attitude or arm count can fix that), so a light altitude loop keeps the 0.2 m claim about the mixer.
		rc["throttle"] = clampf(thr + ALT_KP * (start_y - core.rigid_body.position_m.y) - ALT_KD * core.rigid_body.velocity_mps.y, 0.0, 1.0)
		var cmds := fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, DT, core.vbat)
		core.step(cmds, DT)
		var up := core.rigid_body.orientation * Vector3.UP
		max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
		min_y = minf(min_y, core.rigid_body.position_m.y)
		if not core.rigid_body.position_m.is_finite() or not is_finite(up.y):
			nan = true
			break
	return {"max_tilt_deg": max_tilt, "drift_m": core.rigid_body.position_m.y - start_y, "min_y": min_y - start_y, "nan": nan}


static func run() -> Array:
	var results: Array = []
	for n in [6, 8]:
		var r := fly(build_with_arms(n), SECONDS)
		var detail := "tilt %.3f deg, drift %.3f m" % [r["max_tilt_deg"], r["drift_m"]]
		results.append(TestResult.new("%d arms: hover 10 s is finite" % n, not r["nan"], detail))
		results.append(TestResult.new("%d arms: hold 10 s, max tilt under %.0f deg" % [n, MAX_TILT_DEG],
			not r["nan"] and r["max_tilt_deg"] < MAX_TILT_DEG, detail))
		results.append(TestResult.new("%d arms: hold 10 s, altitude within %.1f m of start" % [n, MAX_DRIFT_M],
			not r["nan"] and absf(r["drift_m"]) < MAX_DRIFT_M and absf(r["min_y"]) < MAX_DRIFT_M, detail))
	# The accepting counterpart on the same harness: the plain quad also holds, so a harness that
	# cannot hold anything would not make the hex/octo checks above look red for the wrong reason.
	var q := fly(build_with_arms(4), SECONDS)
	results.append(TestResult.new("quad on the same harness: hold 10 s too", q["max_tilt_deg"] < MAX_TILT_DEG
		and absf(q["drift_m"]) < MAX_DRIFT_M, "tilt %.3f drift %.3f" % [q["max_tilt_deg"], q["drift_m"]]))
	return results
