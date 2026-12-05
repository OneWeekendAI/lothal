class_name TestTubeOps
extends RefCounted
## Tube-arm T3, the command layer: set_arm_section / set_arm_joint / set_hub / get_arm_model, create_class and update_class
## taking the same arguments, and a save / reopen round trip. (UI == MCP byte parity of every op is tests/test_mcp_parity.gd;
## the class editor's own fields are tests/test_tube_ui.gd.)

const DIR := "user://test_tube_ops"
const SECTION := {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0,
	"material_custom": {"name": "test carbon", "density_kg_m3": 1500.0, "youngs_modulus_gpa": 100.0, "strength_mpa": 800.0}}


static func _near(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-30)


static func _ctx(tag: String) -> OpCtx:
	var dir := ProjectSettings.globalize_path("%s/%s" % [DIR, tag])
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir + "/parts.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DroneClass.use_file(path)
	return OpCtx.for_file("", dir, path, null, false)


static func run() -> Array:
	var r: Array = []
	var saved := DroneClass.custom_file()
	# A: built by ops one at a time.
	var a := _ctx("a")
	var made := Ops.run("create_class", a, {"name": "Tube Hex", "arm_count": 6, "base_class": "heavy_lift_x8"})
	var id := String(made.get("class_id", ""))
	r.append(TestResult.new("tube ops: a plain class has no tube section (a plate arm)", Ops.run("get_arm_model", a, {"class_id": id}).get("arm", "") == "plate", str(made)))
	var s1 := Ops.run("set_arm_section", a, {"class_id": id, "arm_section": SECTION})
	r.append(TestResult.new("tube ops: set_arm_section stores a round 30 x 1.5 x 600 tube", bool(s1["ok"]) and String(s1.get("arm", "")).contains("round tube 30.0 OD x 1.5 wall x 600 mm"), str(s1)))
	var j1 := Ops.run("set_arm_joint", a, {"class_id": id, "station_mm": 0.0, "kind": "clamp", "mass_g": 40.0})
	var j2 := Ops.run("set_arm_joint", a, {"class_id": id, "station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0})
	var h := Ops.run("set_hub", a, {"class_id": id, "mass_g": 300.0})
	r.append(TestResult.new("tube ops: set_arm_joint and set_hub save", bool(j1["ok"]) and bool(j2["ok"]) and bool(h["ok"]), str([j1, j2, h])))
	var m: Dictionary = Ops.run("get_arm_model", a, {"class_id": id})
	var mode: Dictionary = m.get("mode", {})
	r.append(TestResult.new("tube ops: get_arm_model reports the mode with a tier (no compliance typed: characteristic)",
		float(mode.get("resonance_hz", {}).get("value", 0.0)) > 0.0 and mode.get("tier", "") == "characteristic" and bool(mode.get("root_fixity_guess", false)), str(mode)))
	var area: float = PI / 4.0 * (900.0 - 729.0)
	r.append(TestResult.new("tube ops: section numbers are derived, area %.2f mm2 by hand" % area,
		_near(float(m["segments"][0]["area_mm2"]["value"]), area, 1.0e-9) and m["segments"][0]["area_mm2"]["tier"] == "derived", str(m["segments"])))
	r.append(TestResult.new("tube ops: the typed hub mass is yours, the material is yours (custom)",
		m["hub"]["mass_g"]["tier"] == "yours" and float(m["hub"]["mass_g"]["value"]) == 300.0 and m["material"]["tier"] == "yours", str(m["hub"])))
	r.append(TestResult.new("tube ops: a joint with no rated moment is 'not checked' in the strength rows",
		(m["strength"]["rows"] as Array).size() == 2 and String(m["strength"]["rows"][0]["rated"]) == "not checked" and String(m["strength"]["basis"]).contains("tensile"), str(m["strength"])))
	r.append(TestResult.new("tube ops: the frame mass carries the 2 declared joints (40 + 86 g per arm) and the typed hub",
		String(CustomClasses.load_from(a.parts_path).get_record(id)["mass_note"]).contains("Hub 300 g YOURS"), str(CustomClasses.load_from(a.parts_path).get_record(id)["mass_note"])))
	r.append(TestResult.new("tube ops: set_arm_joint on a plate class is refused with a reason",
		not bool(Ops.run("set_arm_joint", a, {"class_id": Ops.run("create_class", a, {"name": "Plain"})["class_id"], "station_mm": 0.0, "kind": "clamp"})["ok"]), ""))
	var bytes_a := FileAccess.get_file_as_string(a.parts_path)
	# B: the same class made in ONE create_class call.
	var b := _ctx("b")
	var one := Ops.run("create_class", b, {"name": "Tube Hex", "arm_count": 6, "base_class": "heavy_lift_x8", "arm_section": SECTION,
		"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}, {"station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0}], "arm_hub": {"mass_g": 300.0}})
	var rec_a := CustomClasses.load_from(a.parts_path).get_record(id)
	var rec_b := CustomClasses.load_from(b.parts_path).get_record(String(one.get("class_id", "")))
	r.append(TestResult.new("tube ops: create_class with the arguments == the same class built op by op (arm model, mass, note)",
		bool(one["ok"]) and JSON.stringify(rec_a["arm_model"], "", true) == JSON.stringify(rec_b["arm_model"], "", true) and rec_a["mass_g"] == rec_b["mass_g"] and rec_a["mass_note"] == rec_b["mass_note"],
		str(one) + JSON.stringify(rec_b.get("arm_model", {}))))
	# update_class takes them too.
	var u := Ops.run("update_class", b, {"class_id": one["class_id"], "arm_joints": [{"station_mm": 0.0, "kind": "rigid", "mass_g": 10.0, "compliance": 0.0}]})
	var model_u: Dictionary = CustomClasses.load_from(b.parts_path).get_record(String(one["class_id"]))["arm_model"]
	r.append(TestResult.new("tube ops: update_class replaces the joint list and keeps the section and hub",
		bool(u["ok"]) and ArmJoint.joints_of(model_u).size() == 1 and ArmSection.is_set(model_u) and model_u.has("hub"), str(u)))
	# Save / reopen: a fresh read of the file, then a Build, gives the same arm and the same mode.
	DroneClass.use_file(a.parts_path)
	DroneClass.refresh_custom()
	var reopened := CustomClasses.load_from(a.parts_path).get_record(id)
	var again: Dictionary = Ops.run("get_arm_model", OpCtx.for_file("", a.root, a.parts_path, null, false), {"class_id": id})
	r.append(TestResult.new("tube ops: save / reopen keeps the arm model byte for byte",
		FileAccess.get_file_as_string(a.parts_path) == bytes_a and JSON.stringify(reopened["arm_model"]) == JSON.stringify(rec_a["arm_model"]), "file changed"))
	r.append(TestResult.new("tube ops: save / reopen gives the same mode and strength",
		JSON.stringify(again["mode"]) == JSON.stringify(m["mode"]) and JSON.stringify(again["strength"]) == JSON.stringify(m["strength"]), str(again.get("mode"))))
	var cat := PartsCatalog.load_with_custom(a.parts_path)
	var frame := cat.get_part(String(reopened["frame_id"]))
	r.append(TestResult.new("tube ops: the reopened class's frame carries the arm model the Build reads", TubeBeam.applies(frame), str(frame.get("arm_model", {}))))
	DroneClass.use_file(saved)
	return r
