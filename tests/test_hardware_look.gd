class_name TestHardwareLook
extends RefCounted
## HardwareLook on the reference 5": screws at the motor's mount pattern with the cited thread and length (only on a motor
## whose listing gives them), and the motor/main leads drawn with the harness count, length and sourced OD.
## Run alone: godot --headless --script res://tools/run_one_suite.gd -- TestHardwareLook

const XING := "motor_xing2_2207_1750kv"


static func _ok(title: String, passed: bool, detail: String = "") -> TestResult:
	return TestResult.new("hardware look: " + title, passed, detail)


static func _draw(motor_id: String) -> Array:
	var catalog := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	if motor_id != "":
		s.selection["motor"] = motor_id
	var b := s.build(catalog)
	var root := (load(DroneClass.model_path("five_inch")) as PackedScene).instantiate()
	var look := DroneLook.capture(root)
	return [b, look, HardwareLook.draw(look, b), root]


static func _of(made: Array, kind: String) -> Array:
	return made.filter(func(n): return String(n.get_meta("kind", "")) == kind)


static func run() -> Array:
	var out: Array = []
	var geo := HardwareLook.geometry()

	var r := _draw("")
	var b: Build = r[0]
	var made: Array = r[2]
	out.append(_ok("reference motor (no listing of its screws): no screws drawn", _of(made, "motor_screw").is_empty(), str(b.motor.get("name"))))
	var ml := _of(made, "motor_lead")
	out.append(_ok("motor leads: 3 conductors x 4 motors", ml.size() == Harness.MOTOR_LEAD_CONDUCTORS * b.motor_count(), str(ml.size())))
	var want_len := float(b.harness.value(Harness.MOTOR_LEAD_LENGTH_MM, b)) / 1000.0
	var od20 := float(geo["wire_od_mm"]["20"]["od_mm"]) / 1000.0
	var bad := ml.filter(func(n): return absf(float(n.get_meta("length_m")) - want_len) > 0.0005 or not is_equal_approx(float(n.get_meta("od_m")), od20))
	out.append(_ok("motor leads: harness length and the cited 20 AWG OD", int(b.harness.value(Harness.MOTOR_LEAD_AWG, b)) == 20 and bad.is_empty() and not ml.is_empty(),
		"want %.4f m; %s" % [want_len, str(ml.map(func(n): return n.get_meta("length_m")))]))
	var main := _of(made, "main_lead")
	var want_main := float(b.harness.value(Harness.MAIN_LEAD_LENGTH_MM, b)) / 1000.0
	out.append(_ok("main lead: 2 conductors at the harness length", main.size() == Harness.MAIN_LEAD_CONDUCTORS
		and main.all(func(n): return absf(float(n.get_meta("length_m")) - want_main) < 0.0005), str(main.map(func(n): return n.get_meta("length_m")))))
	(r[3] as Node).free()

	r = _draw(XING)
	b = r[0]
	made = r[2]
	var look: Dictionary = r[1]
	var screws := _of(made, "motor_screw")
	out.append(_ok("XING2 2207: 4 screws per motor, 16 in all", screws.size() == 16, str(screws.size())))
	var half := 0.008  # 16x16 mount pattern, from motors.json
	var placed := true
	var detail := ""
	for nm in ["motor_BL", "motor_BR", "motor_FL", "motor_FR"]:
		var mi := look["nodes"][nm] as MeshInstance3D
		var box := mi.transform * mi.mesh.get_aabb()
		var c := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		var mine := screws.filter(func(n): return String(n.get_meta("motor")) == nm)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var want := c + Vector3(sx * half, 0, sz * half)
				var hit := mine.filter(func(n): return _at(n, want))
				if hit.size() != 1:
					placed = false
					detail += "%s %s; " % [nm, str(want)]
	out.append(_ok("each screw sits under a hole of the 16x16 pattern at its motor's base", placed, detail))
	var t: Dictionary = geo["screw_threads"]["M3"]
	var sized := screws.all(func(n): return _sized(n, float(t["d_mm"]) / 1000.0))
	out.append(_ok("screws are M3 x 8 shanks (cited d), head unknown and not drawn", sized and not screws.is_empty()))
	(r[3] as Node).free()
	return out


static func _sized(n: MeshInstance3D, d: float) -> bool:
	var a: AABB = n.mesh.get_aabb()
	return is_equal_approx(float(n.get_meta("length_m")), 0.008) and absf(a.size.y - 0.008) < 1e-5 \
		and absf(maxf(a.size.x, a.size.z) - d) < 2e-4 and String(n.get_meta("head")) == "unknown"


static func _at(n: MeshInstance3D, want: Vector3) -> bool:
	var a: AABB = n.mesh.get_aabb()
	return Vector2(a.get_center().x - want.x, a.get_center().z - want.z).length() < 1e-4 and absf(a.end.y - want.y) < 1e-3
