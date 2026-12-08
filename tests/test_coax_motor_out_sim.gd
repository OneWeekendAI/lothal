class_name TestCoaxMotorOutSim
extends RefCounted
## The Sim scene itself: the drawer's motor-out choice on the flown X8. Red without Main.set_motor_out.


static func run(tree: SceneTree) -> Array:
	return [await _pick_level(tree), await _hud_throttle(tree), await _all_running(tree), await _respawn(tree), await _weather(tree)]


static func _boot(tree: SceneTree) -> Node:
	var sim: Node = await TestGroundContact._boot(tree, "heavy_lift_x8")
	sim._reset_to(Vector3(0.0, 50.0, 0.0), Vector3.FORWARD)
	sim.rc.throttle = sim._hover_throttle
	if sim.has_method("set_motor_out"):
		sim.toggle_conditions_panel()
		sim.flight_paused = false
		sim.conditions_panel.motor_out_chosen.emit("M1 lower")
	_fly(sim, 1.0)
	return sim


static func _fly(sim: Node, seconds: float) -> void:
	for i in int(seconds * 500.0):
		sim.core.step(sim.fc.update(sim.core.accel.reading_mps2, sim.core.gyro.rate_rad_s, sim.rc, 0.002, sim.core.vbat), 0.002)
	sim.airframe.set_rates_rpm(sim.core.observables.rpm)
	sim.airframe.set_damage(sim.core.prop_damage)
	sim.hud.render(sim.core, sim.build, sim.course, sim.lap_timer, sim.fc.is_rate_mode())


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new("coax motor out, in the Sim: " + name, ok, detail)


static func _pick_level(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree)
	var o: Observables = sim.core.observables
	var rates: Dictionary = sim.airframe.get("_lower_rate") if sim.airframe.get("_lower_rate") != null else {}
	var r := _t("M1 lower stops, on the aircraft and in the drawing", o.rpm.size() == 8 and o.rpm[4] < 1.0 and o.rpm[0] > 500.0
		and absf(float(rates.get("M1", 99.0))) < 1.0 and absf(float(rates.get("M2", 0.0))) > 50.0
		and absf(sim.airframe._rate_rad_s["M1"]) > 50.0, "%s %s" % [o.rpm, rates])
	sim.free()
	return r


## The HUD's throttle is what the seven live motors are commanded, not dragged down by the dead one.
static func _hud_throttle(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree)
	_fly(sim, 3.0)
	var cmds: PackedFloat64Array = sim.core.last_motor_cmds
	var total := 0.0
	for c in cmds:
		total += c
	var want := total / 7.0 * 100.0
	var got: float = sim.hud._throttle_bar.value
	var r := _t("the HUD throttle is the live motors'", cmds.size() == 8 and absf(got - want) < 1.0, "%.2f vs %.2f, label %s" % [got, want, sim.hud._throttle_label.text])
	sim.free()
	return r


static func _all_running(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree)
	var was: int = sim.core.geometry.count
	if sim.has_method("set_motor_out"):
		sim.set_motor_out("")
	_fly(sim, 0.5)
	var r := _t("all running brings it back", was == 8 and sim.core.geometry.count == 4 and sim.fc.rate_loop.failed_motors.is_empty()
		and sim.core.observables.rpm.size() == 4, str(was))
	sim.free()
	return r


static func _respawn(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree)
	var was: int = sim.core.geometry.count
	sim._reset_to(Vector3(0.0, 50.0, 0.0), Vector3.FORWARD)
	_fly(sim, 0.5)
	var r := _t("a respawn is a sound aircraft", was == 8 and sim.core.geometry.count == 4 and sim.fc.rate_loop.geometry.count == 4
		and sim.core.rigid_body.velocity_mps.length() < 1.0, str(was))
	sim.free()
	return r


## New weather in flight rebuilds the core: the rotor stays out.
static func _weather(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree)
	var dir := "user://test_coax_motor_out_sim"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	sim.conditions_path = dir + "/conditions.json"
	sim.sites_path = dir + "/sites.json"
	var old: DroneCore = sim.core
	sim.apply_conditions_edit({"wind_speed_mps": 0.0, "wind_from_deg": 0.0, "gustiness_mps": 0.0, "temperature_c": 25.0,
		"elevation_m": 0.0, "humidity_pct": 0.0, "dir_sigma_deg": 0.0, "speed_sigma_frac": 0.0})
	_fly(sim, 0.5)
	var o: Observables = sim.core.observables
	var up: Vector3 = sim.core.rigid_body.orientation * Vector3.UP
	var r := _t("new weather keeps the rotor out", sim.core != old and o.rpm.size() == 8 and o.rpm[4] < 1.0 and up.y > 0.9, "%s rebuilt %s up %.2f" % [o.rpm, sim.core != old, up.y])
	sim.free()
	return r
