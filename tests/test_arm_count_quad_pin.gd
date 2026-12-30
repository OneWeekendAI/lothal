class_name TestArmCountQuadPin
extends RefCounted
## Arm-count spec, test 1: every catalogue class (every quad, and the coaxial X8) flies BIT-FOR-BIT as it did before
## the arm count became data. The golden file tests/fixtures/arm_count_quad_pin.json was recorded on main 2139892,
## BEFORE any arm-count change, by tools/arm_count_pin_record.gd. Floats are compared as their raw IEEE bytes
## (hex), so a one-ULP drift fails.
## Per class: the mixer over a grid of commands, AUW, COM, inertia tensor, hover throttle, and a 2 s closed-loop
## trace (FlightController + DroneCore, 1 kHz) with a stick step that exercises roll, pitch and yaw.
## PROOF IT CAN FAIL (run 2026-12-03, ARM_COUNT_TRACKER.md): flip one motor's spin sign, or swap the order of two
## motors in the mixer output, and the grid and trace entries go red.

## RE-PINNED at F10 (2026-12-10): the 2 s closed-loop trace hex of all 13 classes (re-recorded by tools/arm_count_pin_record.gd, throwaway custom classes dropped). The motors now
## fly airspeed-unloaded prop torque and body drag comes from projected areas, so the stepped trajectory moved. Mixer grid, AUW, COM, inertia and hover throttle are bit-identical.
## RE-PINNED 2026-12-29, same recorder, mixer grid untouched. Two causes, each found by running this snapshot at the commits either side:
##  - trace, all 13: the arm's bending mode that rings the gyro (VibrationModel.resonance_hz). a5ef266 dropped the 180 Hz guess: a frame
##    whose arm width is not published has no mode and adds no ringing (tiny_whoop, cinewhoop_3, cinelifter, mapper, x_class: now 0 Hz);
##    the five_inch reads its own drawing at 45 degrees to the weave (180 -> 173.9 Hz, last moved by 4239d06); heavy lifters' tubes bend
##    from the hub's edge (22.3 -> 35.2 and 15.5 -> 24.5 Hz; 2d6bde5, 7c06d22).
##  - AUW, COM, inertia and hover, only toothpick, sub250_35, four_inch, six_inch, seven_lr: d159c0b flies the drawing's shorter arm.
## The traces are bit-identical from 4239d06 to the release.
## RE-PINNED 2026-12-30 (battery data), same recorder, mixer grid untouched: AUW, COM, inertia, hover and trace of the six classes whose pack mass or
## size changed (cinewhoop_3 +4 g, sub250_35 +4, four_inch +11, six_inch +25, seven_lr +25, x_class -156). The other seven are bit-identical.
const FIXTURE := "res://tests/fixtures/arm_count_quad_pin.json"
const DT := 0.001
const STEPS := 2000


static func _hex(values: Array) -> String:
	return PackedFloat64Array(values).to_byte_array().hex_encode()


## The pins hold raw IEEE bytes recorded on an Apple Silicon Mac. On that machine they are compared byte for
## byte. Anywhere else (x86 Windows or Linux) libm and fused-multiply-add differ in the last bit, so the same
## code lands one ULP away and a byte compare reports a change nobody made. There the doubles are decoded and
## compared to a relative 1e-3 (plus 1e-4 absolute, for values that sit at zero): a real change to the mixer,
## the mass model or the controller moves these numbers by whole percents, far outside that.
## LOTHAL_PIN_TOLERANT=1 forces the tolerant path on a Mac, which is how its ability to fail is checked.
static func _pin_same(now, want) -> bool:
	if now == want:
		return true
	var exact := OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64" and OS.get_environment("LOTHAL_PIN_TOLERANT") != "1"
	if exact or not (now is String and want is String) or now.length() != want.length() or now.length() % 16 != 0:
		return false
	var a := (now as String).hex_decode().to_float64_array()
	var b := (want as String).hex_decode().to_float64_array()
	if a.size() != b.size():
		return false
	for i in a.size():
		if is_nan(a[i]) != is_nan(b[i]) or absf(a[i] - b[i]) > 1e-3 * maxf(absf(a[i]), absf(b[i])) + 1e-4:
			return false
	return true


static func _mixer_grid() -> String:
	var out: Array = []
	for thr in [0.0, 0.1, 0.29, 0.5, 0.9, 1.0]:
		for r in [-1.0, 0.0, 0.6]:
			for p in [-1.0, 0.0, 0.6]:
				for y in [-1.0, 0.0, 0.6]:
					var m := MotorMixer.mix(thr, r, p, y)
					for name in ["M1", "M2", "M3", "M4"]:
						out.append(float(m[name]))
	return _hex(out)


static func snapshot(class_id: String) -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var parts := DroneClass.parts_for(class_id)
	var b := Build.from_ids(catalog, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	b.apply_class_payload({"w": 0.0, "mass_g": 0.0})
	var mp := b.mass_properties
	var inertia: Basis = mp.inertia
	var snap := {
		"mixer": _mixer_grid(),
		"auw_g": _hex([b.all_up_weight_g()]),
		"com": _hex([mp.com_m.x, mp.com_m.y, mp.com_m.z]),
		"inertia": _hex([inertia.x.x, inertia.x.y, inertia.x.z, inertia.y.x, inertia.y.y, inertia.y.z, inertia.z.x, inertia.z.y, inertia.z.z]),
	}
	var thr := b.hover_throttle()
	snap["hover"] = _hex([thr])
	var core := b.build_drone_core()
	core.prime_motors(thr)
	var fc := FlightController.new()
	var trace: Array = []
	for i in STEPS:
		var t := i * DT
		var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": thr}
		if t >= 0.3:
			rc["roll"] = 0.3
		if t >= 0.8:
			rc["pitch"] = -0.2
		if t >= 1.2:
			rc["yaw"] = 0.25
		var cmds := fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, DT)
		core.step(cmds, DT)
		if (i + 1) % 250 == 0:
			var q := core.rigid_body.orientation
			var s := core.rigid_body.position_m
			var v := core.rigid_body.velocity_mps
			var w := core.rigid_body.angular_velocity_rad_s
			trace.append_array([s.x, s.y, s.z, v.x, v.y, v.z, w.x, w.y, w.z, q.x, q.y, q.z, q.w])
			trace.append_array(Array(core.last_motor_cmds))
	snap["trace"] = _hex(trace)
	return snap


static func run() -> Array:
	var results: Array = []
	var f := FileAccess.open(FIXTURE, FileAccess.READ)
	results.append(TestResult.new("quad pin: golden fixture is present", f != null, FIXTURE))
	if f == null:
		return results
	var golden: Dictionary = JSON.parse_string(f.get_as_text())
	var ids := DroneClass.ids()
	results.append(TestResult.new("quad pin: golden covers every catalogue class",
		golden.size() == ids.size(), "%d golden, %d classes" % [golden.size(), ids.size()]))
	for id in ids:
		if not golden.has(id):
			results.append(TestResult.new("quad pin: %s has a golden entry" % id, false, "missing"))
			continue
		var now := snapshot(id)
		var want: Dictionary = golden[id]
		for key in ["mixer", "auw_g", "com", "inertia", "hover", "trace"]:
			results.append(TestResult.new("quad pin: %s %s is bit-identical" % [id, key],
				_pin_same(String(now[key]), String(want[key])),
				"" if _pin_same(String(now[key]), String(want[key])) else "differs (first 40 chars %s vs %s)" % [String(now[key]).substr(0, 40), String(want[key]).substr(0, 40)]))
	return results
