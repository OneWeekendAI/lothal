class_name TestTubeUiFull
extends RefCounted
## Tube-arm T3b, the class editor's remaining tube fields: a custom material (labelled "yours"), stepped or tapered segments and
## hub geometry. The form calls the same ops as MCP, so each form is byte-for-byte the file create_class writes for the same numbers.

const DIR := "user://test_tube_ui_full"
const CUSTOM := {"name": "yours", "density_kg_m3": 1500.0, "youngs_modulus_gpa": 100.0, "strength_mpa": 800.0}


static func _scratch(tag: String) -> String:
	var dir := ProjectSettings.globalize_path("%s/%s" % [DIR, tag])
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir + "/parts.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return path


static func _mcp(tag: String, args: Dictionary) -> String:
	var path := _scratch(tag)
	DroneClass.use_file(path)
	var made := Ops.run("create_class", OpCtx.for_file("", ProjectSettings.globalize_path(DIR), path, null, false), args)
	return FileAccess.get_file_as_string(path) if bool(made["ok"]) else "ERR " + str(made)


static func _form(tag: String, setup: Callable) -> Array:
	var path := _scratch(tag)
	DroneClass.use_file(path)
	var e := ClassEditor.new(path)
	e.name_edit.text = "Full Tube"
	e.arms_spin.value = 4
	e.arm_spin.value = 600.0
	e.section_option.select(1)
	e._sync_tube_enabled()
	e.size_spin.value = 30.0
	e.wall_spin.value = 1.5
	setup.call(e)
	var ok := e.save()
	var bytes := FileAccess.get_file_as_string(path) if ok else "SAVE FAILED " + e.error_label.text
	return [e, bytes]


static func run() -> Array:
	var r: Array = []
	var saved := DroneClass.custom_file()
	var base := {"name": "Full Tube", "arm_count": 4, "arm_mm": 600.0}
	var round30 := {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5}
	var round24 := {"kind": "round_tube", "od_mm": 24.0, "wall_mm": 1.2}

	# 1. Custom material.
	var f1 := _form("cm", func(e: ClassEditor) -> void:
		e.use_custom_material(1500.0, 100.0, 800.0))
	var a1 := base.duplicate()
	a1["arm_section"] = {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_custom": CUSTOM.duplicate()}
	a1["arm_joints"] = []
	r.append(TestResult.new("tube ui full: a custom material writes the bytes create_class writes", f1[1] == _mcp("cm_mcp", a1), String(f1[1]).substr(0, 200)))
	var m1: Dictionary = (f1[0] as ClassEditor).tube_args()["arm_section"].get("material_custom", {})
	r.append(TestResult.new("tube ui full: the custom material is labelled yours and carries density, modulus and strength",
		String(m1.get("name", "")) == "yours" and float(m1.get("density_kg_m3", 0.0)) == 1500.0 and float(m1.get("youngs_modulus_gpa", 0.0)) == 100.0 and float(m1.get("strength_mpa", 0.0)) == 800.0
		and (f1[0] as ClassEditor).material_label_text().contains("yours"), str(m1)))

	# 2. Stepped segments.
	var f2 := _form("step", func(e: ClassEditor) -> void:
		e.segments_option.select(1)
		e._sync_tube_enabled()
		e.step_at_spin.value = 300.0
		e.tip_size_spin.value = 24.0
		e.tip_wall_spin.value = 1.2)
	var a2 := base.duplicate()
	var mat_id := String((f2[0] as ClassEditor).tube_args()["arm_section"].get("material_id", ""))
	a2["arm_section"] = {"segments": [{"length_mm": 300.0, "section": round30}, {"length_mm": 300.0, "section": round24}], "material_id": mat_id}
	a2["arm_joints"] = []
	r.append(TestResult.new("tube ui full: stepped segments write the bytes create_class writes", f2[1] == _mcp("step_mcp", a2), String(f2[1]).substr(0, 200)))

	# 3. Tapered segment.
	var f3 := _form("taper", func(e: ClassEditor) -> void:
		e.segments_option.select(2)
		e._sync_tube_enabled()
		e.tip_size_spin.value = 24.0
		e.tip_wall_spin.value = 1.2)
	var a3 := base.duplicate()
	a3["arm_section"] = {"segments": [{"length_mm": 600.0, "section": round30, "section_end": round24}], "material_id": mat_id}
	a3["arm_joints"] = []
	r.append(TestResult.new("tube ui full: a tapered arm writes the bytes create_class writes", f3[1] == _mcp("taper_mcp", a3), String(f3[1]).substr(0, 200)))

	# 4. Hub geometry.
	var f4 := _form("hub", func(e: ClassEditor) -> void:
		e.plates_count_spin.value = 2
		e.plates_radius_spin.value = 110.0
		e.plates_thickness_spin.value = 4.0
		e.standoffs_count_spin.value = 6
		e.standoffs_od_spin.value = 12.0
		e.standoffs_length_spin.value = 50.0)
	var hub_mat := String((f4[0] as ClassEditor).tube_args()["arm_hub"]["plates"]["material_id"])
	var a4 := base.duplicate()
	a4["arm_section"] = {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": mat_id}
	a4["arm_joints"] = []
	a4["arm_hub"] = {"plates": {"count": 2, "radius_mm": 110.0, "thickness_mm": 4.0, "material_id": hub_mat},
		"standoffs": {"count": 6, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 50.0, "material_id": hub_mat}}
	r.append(TestResult.new("tube ui full: hub geometry writes the bytes create_class writes", f4[1] == _mcp("hub_mcp", a4), String(f4[1]).substr(0, 200)))

	r.append(TestResult.new("tube ui full: the written files really hold the custom material, two segments, a taper and the hub (not two error strings)",
		String(f1[1]).contains("\"yours\"") and String(f2[1]).contains("1.2") and String(f2[1]).count("length_mm") >= 2 and String(f3[1]).contains("section_end")
		and String(f4[1]).contains("standoffs") and String(f4[1]).contains("plates"), ""))
	# 5. Round trip: reopening each class shows the same fields and saving again changes no byte.
	for pair in [["cm", f1], ["step", f2], ["taper", f3], ["hub", f4]]:
		var path := _scratch_path(String(pair[0]))
		DroneClass.use_file(path)
		var again := ClassEditor.new(path)
		var loaded := again.load_class("custom_full_tube")
		var same := loaded and again.tube_args() == (pair[1][0] as ClassEditor).tube_args() and again.save() and FileAccess.get_file_as_string(path) == String(pair[1][1])
		r.append(TestResult.new("tube ui full: %s reopens with the same fields and re-saves unchanged" % pair[0], same, again.error_label.text))
		again.free()
	for pair in [f1, f2, f3, f4]:
		(pair[0] as ClassEditor).free()
	DroneClass.use_file(saved)
	return r


static func _scratch_path(tag: String) -> String:
	return ProjectSettings.globalize_path("%s/%s" % [DIR, tag]) + "/parts.json"
