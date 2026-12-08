class_name SimRun
extends RefCounted
## A headless sim flight: the free-flight scene's physics and its gate / lap scoring, with no window and no keyboard.
## Deterministic (the seed drives the wind and the gyro; no wall clock is read) and bounded (MAX_SECONDS of sim time).
##
## It builds the SAME things the scene builds: `Build.build_drone_core(FREE_FLIGHT_PHYSICS)`, the real FlightController
## tuned as the scene tunes it, the course's terrain / obstacles / gate rings behind one CollisionWorld, and
## `LapTimer.score` for the gates and the lap clock (the scene's own `_score_gates` calls the same function). What it
## returns is what the HUD and the lap table show: gates taken, each lap's time, the best, whether it crashed.
##
## Three pilots:
##   "hover"      centred sticks and a light altitude loop (the run_check hover sim's pilot).
##   "script"     `script` = [{t, roll, pitch, yaw, throttle}], each entry held from its `t` until the next; throttle
##                missing = the hover throttle. Sticks are -1..1, throttle 0..1, as the keyboard / gamepad send them.
##   "autopilot"  NavPilot flies the course's gates in order, a track per gate (the SR4 navigation core).
## A crash (core.crashed) ends the run: the scene would respawn, a headless result reports it.

const FREE_FLIGHT_PHYSICS := {"ground_effect": true, "rear_thrust_loss": true}
const MAX_SECONDS := 60.0
const DT := 1.0 / 500.0
const SAMPLE_EVERY := 50
const PILOTS := ["hover", "script", "autopilot"]
const AUTOPILOT_SPEED_MPS := 6.0
const BEYOND_GATE_M := 2.5
const APPROACH_M := 9.0


## `params`: seconds, seed, pilot, script, speed_mps, motor_out (MotorOut.choices), motor_out_at_s. `world`: {course: GateCourse, site: Site, conditions: Conditions}
## (course / site may be null: flat ground, no gates). -> the result, or {"error"}.
static func run(build: Build, params: Dictionary, world: Dictionary) -> Dictionary:
	var pilot := String(params.get("pilot", "autopilot" if world.get("course") != null and (world["course"] as GateCourse).gate_count() > 0 else "hover"))
	if not PILOTS.has(pilot):
		return {"error": "pilot must be one of %s" % str(PILOTS)}
	var motor_out := String(params.get("motor_out", ""))
	if motor_out != "" and MotorOut.parse(build.geometry, motor_out).is_empty():
		return {"error": "motor_out must be one of: %s" % ", ".join(PackedStringArray(MotorOut.choices(build.geometry)))}
	var seconds := clampf(float(params.get("seconds", 10.0)), 0.1, MAX_SECONDS)
	var seed_value := int(params.get("seed", 1))
	var course: GateCourse = world.get("course")
	var site: Site = world.get("site")
	var conditions: Conditions = world.get("conditions") if world.get("conditions") != null else Conditions.new()
	if course == null:
		course = GateCourse.new([])
	course.reset()
	var terrain: Terrain = site.terrain if site != null else null
	var obstacles: Array[Obstacle] = site.obstacles if site != null else []

	if not build.absent.is_empty():
		return {"error": "this design cannot fly: %s" % "; ".join(PackedStringArray(build.cannot_fly_reasons()))}
	var rig := FlightRig.new(build, conditions, seed_value, Vector3.ZERO, DT, FREE_FLIGHT_PHYSICS)
	var core := rig.core
	if site != null:
		rig.wind.set_obstacles(obstacles)
	core.collision_world = CollisionWorld.new(terrain, obstacles, course.gates)
	var ground := terrain.height_at(0.0, 0.0) if terrain != null else 0.0
	var start := course.start_position(terrain) if course.gate_count() > 0 else Vector3(0.0, ground, 0.0)
	core.ground_y_m = terrain.height_at(start.x, start.z) if terrain != null else 0.0
	var hover_y := start.y + (2.0 if pilot != "autopilot" else 0.0)
	core.rigid_body.position_m = Vector3(start.x, hover_y, start.z)
	var thr := build.hover_throttle_for(core.powertrain.battery)
	core.prime_motors(thr)

	var timer := LapTimer.new(course.fingerprint(), "", false)
	var script: Array = params.get("script", []) if pilot == "script" else []
	var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": thr}
	var gates_passed := 0
	var laps: Array = []
	var crashed := false
	var crash_s := -1.0
	var max_speed := 0.0
	var distance := 0.0
	var samples: Array = []
	var ticks := int(round(seconds / DT))
	var tick := 0
	var autopilot_leg := -1
	var out_tick := maxi(int(round(float(params.get("motor_out_at_s", 1.0)) / DT)), 0)
	var out := {}
	var out_from := Vector3.ZERO
	var out_heading := 0.0
	while tick < ticks:
		if motor_out != "" and out.is_empty() and tick >= out_tick:
			MotorOut.apply(core, rig.fc, build.geometry, motor_out)
			out_from = core.rigid_body.position_m
			out_heading = heading_deg(core)
			out = {"motor": motor_out, "at_s": tick * DT, "max_tilt_deg": 0.0, "height_lost_m": 0.0, "heading_change_deg": 0.0}
		var previous := core.rigid_body.position_m
		if pilot == "autopilot" and course.gate_count() > 0:
			if autopilot_leg != course.next_gate_index or rig.nav.arrived():   # a missed gate re-aims along the approach line again
				autopilot_leg = course.next_gate_index
				_aim(rig, course, float(params.get("speed_mps", AUTOPILOT_SPEED_MPS)))
			rig.step()
		else:
			_stick(rc, script, tick * DT, thr, pilot, core, hover_y)
			var cmds := rig.fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, DT, core.vbat)
			core.step(cmds, DT)
			rig.time_s += DT
		tick += 1
		var here := core.rigid_body.position_m
		distance += here.distance_to(previous)
		if not out.is_empty():
			var up := core.rigid_body.orientation * Vector3.UP
			out["max_tilt_deg"] = maxf(out["max_tilt_deg"], rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
			out["height_lost_m"] = maxf(out["height_lost_m"], out_from.y - here.y)
			var turned := wrapf(heading_deg(core) - out_heading, -180.0, 180.0)
			out["heading_change_deg"] = maxf(out["heading_change_deg"], absf(turned))
		max_speed = maxf(max_speed, core.rigid_body.velocity_mps.length())
		var scored := timer.score(course, DT, previous, here)
		if bool(scored["passed"]):
			gates_passed += 1
			if bool(scored["completed_lap"]):
				laps.append({"lap": laps.size() + 1, "time_s": timer.last_lap_s, "text": LapTimer.format(timer.last_lap_s),
					"new_best": float(scored["previous_best_s"]) <= 0.0 or timer.last_lap_s < float(scored["previous_best_s"])})
		if tick % SAMPLE_EVERY == 0:
			samples.append({"t": snappedf(tick * DT, 0.001), "x": here.x, "y": here.y, "z": here.z, "speed_mps": core.rigid_body.velocity_mps.length()})
		if core.crashed or not here.is_finite():
			crashed = true
			crash_s = tick * DT
			break
	var end := core.rigid_body.position_m
	var result := {"pilot": pilot, "seed": seed_value, "seconds_requested": seconds, "seconds_flown": tick * DT, "ticks": tick,
		"ended": "crashed" if crashed else "time", "crashed": crashed, "crash_s": crash_s,
		"gates": course.gate_count(), "gates_passed": gates_passed, "next_gate": course.next_gate_index,
		"laps": laps, "laps_completed": laps.size(), "best_lap_s": timer.best_lap_s, "best_lap_text": LapTimer.format(timer.best_lap_s),
		"last_lap_s": timer.last_lap_s, "last_lap_text": LapTimer.format(timer.last_lap_s),
		"distance_m": distance, "max_speed_mps": max_speed, "final_position": end, "final_vbat": core.vbat.filtered_v,
		"wind_speed_mps": conditions.wind_speed_mps, "temperature_c": conditions.temperature_c, "track": samples}
	if not out.is_empty():
		var obs := core.observables
		var motors: Array = []
		for i in core.geometry.count:
			motors.append({"motor": core.geometry.names[i], "running": not core.stopped.has(i), "thrust_n": obs.thrust_n[i],
				"rpm": obs.rpm[i], "current_a": obs.current_a[i]})
		out["motors"] = motors
		out["estimate"] = "Coaxial interference is an estimate: a lower rotor gives %d%% of a clean rotor's thrust while its upper turns." % int(Build.COAXIAL_LOWER_ROTOR_THRUST * 100.0) if core.split_arms > 0 else ""
		result["motor_out"] = out
	return result


## Nose direction about the vertical, degrees clockwise from -Z.
static func heading_deg(core: DroneCore) -> float:
	var nose := core.rigid_body.orientation * Vector3.FORWARD
	return rad_to_deg(atan2(nose.x, -nose.z))


## Hover pilot, or the script's stick row at time `t`.
static func _stick(rc: Dictionary, script: Array, t: float, thr: float, pilot: String, core: DroneCore, hover_y: float) -> void:
	rc["roll"] = 0.0
	rc["pitch"] = 0.0
	rc["yaw"] = 0.0
	rc["throttle"] = clampf(thr + 0.05 * (hover_y - core.rigid_body.position_m.y) - 0.1 * core.rigid_body.velocity_mps.y, 0.0, 1.0)
	if pilot != "script":
		return
	var row: Dictionary = {}
	for entry in script:
		if entry is Dictionary and float((entry as Dictionary).get("t", 0.0)) <= t:
			row = entry
	if row.is_empty():
		rc["throttle"] = thr
		return
	for axis in ["roll", "pitch", "yaw"]:
		rc[axis] = clampf(float(row.get(axis, 0.0)), -1.0, 1.0)
	rc["throttle"] = clampf(float(row.get("throttle", thr)), 0.0, 1.0)


## Point the navigation core at the next gate: a track along the line through the ring (its approach side to just past it), so
## the cross-track loop lines the aircraft up on the ring rather than cutting the corner.
static func _aim(rig: FlightRig, course: GateCourse, speed: float) -> void:
	var gate := course.next_gate()
	var at: Vector3 = gate["position"]
	var normal: Vector3 = gate["normal"]
	var from := at - normal * APPROACH_M
	var target := at + normal * BEYOND_GATE_M
	rig.nav.set_track(Vector2(from.x, from.z), Vector2(target.x, target.z), speed, speed)
	rig.nav.set_altitude_msl(at.y)
	rig.nav.set_heading_mode(NavPilot.HeadingMode.COURSE)
