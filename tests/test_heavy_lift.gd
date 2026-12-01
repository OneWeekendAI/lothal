class_name TestHeavyLift
extends RefCounted
## The Heavy Lift X8 class (src/design/drone_class.gd, research: landingpage/docs/lothal/heavy-lift-research.md):
## its seed resolves, Build weighs and drives ALL EIGHT motors, and the aircraft hovers on them at the research's
## figures within the reasons tools/heavy_lift_check.gd prints.
##
## Mutations that make each check fail: motors_per_arm erased (a quad on the same parts: the "eight motors" check, the
## rotor-equivalents check and the "hover needs all eight" comparison fail); the class payload dropped (AUW window);
## the GLB swapped for the cinelifter's (motor-count-by-model passes but the prop-clearance check fails).

const ID := "heavy_lift_x8"
const CATEGORIES := ["frame", "motor", "propeller", "battery", "esc", "flight_controller", "gps", "receiver"]


static func _seed_build(catalog: PartsCatalog, payload_g: float) -> Build:
	var parts := DroneClass.parts_for(ID)
	var b := Build.from_ids(catalog, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	b.apply_class_payload({"w": 0.0, "mass_g": payload_g})
	return b


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var parts := DroneClass.parts_for(ID)
	var bad := ""
	for c in CATEGORIES:
		if String(parts.get(c, "")) == "" or catalog.get_part(String(parts[c])).is_empty():
			bad += c + " "
	out.append(TestResult.new("heavy lift: the class is available and every seed part resolves in the catalog",
		DroneClass.is_available(ID) and DroneClass.ids().has(ID) and bad == "", "unresolved: " + bad))
	out.append(TestResult.new("heavy lift: drawn last in size order, at 1200 mm",
		DroneClass.ids().back() == ID and float(DroneClass.by_id(ID)["wheelbase_mm"]) == 1200.0, str(DroneClass.ids())))
	var p := DroneClass.payload_for(ID)
	out.append(TestResult.new("heavy lift: the class payload is 10 kg tagged estimated", p["mass_g"] == 10000.0 and p["tag"] == "estimated", str(p)))

	var b := _seed_build(catalog, float(p["mass_g"]))
	out.append(TestResult.new("heavy lift: the build is a coaxial X8 of eight motors and 7.0 rotor-equivalents",
		b.motors_per_arm() == 2 and b.motor_count() == 8 and is_equal_approx(b.thrust_rotor_equivalents(), 7.0),
		"mpa %d count %d eq %s" % [b.motors_per_arm(), b.motor_count(), str(b.thrust_rotor_equivalents())]))
	out.append(TestResult.new("heavy lift: the frame's arms make a 1200 mm wheelbase",
		is_equal_approx(2.0 * b.arm_m, 1.2), "%.3f m" % (2.0 * b.arm_m)))
	var kg := b.all_up_weight_g() / 1000.0
	out.append(TestResult.new("heavy lift: seed AUW with the 10 kg payload is 33-42 kg (research 40 kg incl. 1.6 kg of avionics the parts do not weigh)",
		kg > 33.0 and kg < 42.0, "%.1f kg" % kg))
	var light := _seed_build(catalog, 0.0).all_up_weight_g() / 1000.0
	out.append(TestResult.new("heavy lift: with no payload the same build weighs 23-32 kg (research 30 kg case)", light > 23.0 and light < 32.0, "%.1f kg" % light))

	# Hovers on all eight motors.
	var thr := b.hover_throttle()
	out.append(TestResult.new("heavy lift: hovers on all eight motors, between 40 and 75 percent throttle with margin to climb",
		b.can_hover() and thr > 0.40 and thr < 0.75 and b.reachable_thrust_to_weight() > 1.5,
		"can_hover %s thr %.1f%% air T:W %.2f" % [str(b.can_hover()), thr * 100.0, b.reachable_thrust_to_weight()]))
	var amps := b.hover_current_a(thr)
	var usable_ah := float(b.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0
	var minutes := usable_ah / amps * 60.0
	out.append(TestResult.new("heavy lift: hover time at 80 percent depth is 8-16 min at the 40 kg point (research 13 min, 11-15 min bounds; with the per-motor Io of 1.44 A the model sits about 10 percent under the research bounds, see tests/test_heavy_audit.gd)",
		minutes > 8.0 and minutes < 16.0, "%.1f min at %.0f A" % [minutes, amps]))
	var light_b := _seed_build(catalog, 0.0)
	var light_min := usable_ah / light_b.hover_current_a(light_b.hover_throttle()) * 60.0
	out.append(TestResult.new("heavy lift: hover time at the light point is 14-26 min (research 22 min) and longer than the loaded one",
		light_min > 14.0 and light_min < 26.0 and light_min > minutes, "%.1f min" % light_min))

	# The check that can fail: the same parts on a quad frame need far more throttle (or cannot hover).
	var quad := _seed_build(catalog, float(p["mass_g"]))
	quad.frame = quad.frame.duplicate(true)
	(quad.frame["specs"] as Dictionary).erase("motors_per_arm")
	quad._recompute()
	var quad_ok := quad.can_hover()
	var quad_thr := quad.hover_throttle() if quad_ok else 1.0
	out.append(TestResult.new("heavy lift: hover needs all eight (the same parts as a quad hover far higher or not at all)",
		quad.motor_count() == 4 and quad_thr > thr + 0.10, "quad %s thr %.1f%% vs %.1f%%" % [str(quad_ok), quad_thr * 100.0, thr * 100.0]))

	# Flown hands-off from a 5 degree tilt on the class's own derived tune: no divergence, and it comes back toward level.
	# OPEN: the derived tune is slow and under-damped on this class (motor tau 71 ms against the reference 26 ms; roll step
	# overshoot ~34 percent, settling ~0.5 s), so only stability is asserted, not the catalog-tuning bands.
	var core := b.build_drone_core()
	core.rigid_body.orientation = Quaternion(Vector3(0, 0, 1), deg_to_rad(5.0))
	core.prime_motors(thr)
	var fc := FlightController.new()
	fc.rate_loop.adopt_tune(PidTunes.new().tune_for(b))
	var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": thr}
	var max_w := 0.0
	var finite := true
	for _i in 8000:
		core.step(fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, 0.001), 0.001)
		max_w = maxf(max_w, core.rigid_body.angular_velocity_rad_s.length())
		if not is_finite(core.rigid_body.orientation.length()):
			finite = false
			break
	var eul := core.rigid_body.orientation.get_euler(EULER_ORDER_YXZ)
	var tilt := rad_to_deg(maxf(absf(eul.x), absf(eul.z)))
	out.append(TestResult.new("heavy lift: 8 s hands-off from a 5 degree tilt stays bounded and comes back toward level",
		finite and max_w < 2.0 and tilt < 3.5, "tilt %.2f deg, max |w| %.2f rad/s" % [tilt, max_w]))

	# The model: its own motors, and props that clear each other.
	var scene := load("res://assets/models/classes/%s.glb" % ID) as PackedScene
	var motors := 0
	var span := 0.0
	if scene != null:
		var root := scene.instantiate() as Node3D
		var re := RegEx.create_from_string("^motor_(FL|FR|BL|BR)(_lo)?$")
		for child in root.find_children("motor_*", "", true, false):
			if re.search(String(child.name)) != null:
				motors += 1
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			if String(inst.name).begins_with("pick_") or inst.mesh == null:
				continue
			var box := inst.mesh.get_aabb()
			lo = lo.min(inst.transform * box.position)
			hi = hi.max(inst.transform * box.end)
		span = maxf(hi.x - lo.x, hi.z - lo.z)
		root.free()
	out.append(TestResult.new("heavy lift: the model is its own GLB with eight motors", scene != null and motors == 8, "%d motors" % motors))
	# Adjacent motor centres are wheelbase / sqrt(2) apart; a 30 inch prop must fit inside that.
	var prop_m := float(b.propeller["specs"]["diameter_inches"]) * 0.0254
	var gap := 1.2 / sqrt(2.0) - prop_m
	out.append(TestResult.new("heavy lift: neighbouring 30 inch props clear each other by at least 50 mm and the model spans over 1.5 m with them",
		gap > 0.05 and span > 1.5, "gap %.0f mm span %.2f m" % [gap * 1000.0, span]))
	return out
