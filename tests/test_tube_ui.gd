class_name TestTubeUi
extends RefCounted
## Tube-arm T3, the class editor's tube fields: they call the same ops an agent does, so the file the form writes is the file
## create_class writes for the same numbers (parity), and an edited class loads its tube fields back (round trip).

const DIR := "user://test_tube_ui"
const UI_ID := "custom_ui_tube_hex"


static func _scratch(tag: String) -> String:
	var dir := ProjectSettings.globalize_path("%s/%s" % [DIR, tag])
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir + "/parts.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return path


static func run() -> Array:
	var r: Array = []
	var saved := DroneClass.custom_file()
	var ui_path := _scratch("ui")
	DroneClass.use_file(ui_path)
	var editor := ClassEditor.new(ui_path)
	editor.name_edit.text = "UI Tube Hex"
	editor.arms_spin.value = 6
	editor.arm_spin.value = 600.0
	editor.section_option.select(1)
	editor._sync_tube_enabled()
	editor.size_spin.value = 30.0
	editor.wall_spin.value = 1.5
	var material_id := String(editor.material_option.get_item_metadata(0))
	editor.root_joint_option.select(2)
	editor.root_joint_mass.value = 40.0
	editor.mid_station_spin.value = 300.0
	editor.mid_joint_option.select(3)
	editor.mid_joint_mass.value = 86.0
	editor.hub_mass_edit.text = "300"
	r.append(TestResult.new("tube ui: the form saves", editor.save(), editor.error_label.text))
	var ui_bytes := FileAccess.get_file_as_string(ui_path)
	# The same class, as an agent would ask for it.
	var mcp_path := _scratch("mcp")
	DroneClass.use_file(mcp_path)
	var made := Ops.run("create_class", OpCtx.for_file("", ProjectSettings.globalize_path(DIR), mcp_path, null, false), {
		"name": "UI Tube Hex", "arm_count": 6, "arm_mm": 600.0,
		"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": material_id},
		"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}, {"station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0}],
		"arm_hub": {"mass_g": 300.0}})
	r.append(TestResult.new("tube ui: the form writes the same file bytes as create_class with the same numbers",
		bool(made["ok"]) and FileAccess.get_file_as_string(mcp_path) == ui_bytes, "UI %d bytes vs MCP %d" % [ui_bytes.length(), FileAccess.get_file_as_string(mcp_path).length()]))
	# Reopen: a new editor loads the stored class and shows the same tube fields; saving again changes nothing.
	DroneClass.use_file(ui_path)
	var again := ClassEditor.new(ui_path)
	r.append(TestResult.new("tube ui: the class loads back", again.load_class(UI_ID), UI_ID))
	var a := again.tube_args()
	r.append(TestResult.new("tube ui: the loaded tube fields are the ones saved (section, material, both joints, hub mass)",
		String(a["arm_section"]["kind"]) == "round_tube" and float(a["arm_section"]["od_mm"]) == 30.0 and float(a["arm_section"]["wall_mm"]) == 1.5
		and String(a["arm_section"]["material_id"]) == material_id and (a["arm_joints"] as Array).size() == 2
		and String(a["arm_joints"][1]["kind"]) == "fold_hinge" and float(a["arm_joints"][1]["station_mm"]) == 300.0 and float(a["arm_hub"]["mass_g"]) == 300.0, str(a)))
	r.append(TestResult.new("tube ui: saving the loaded class again changes no byte", again.save() and FileAccess.get_file_as_string(ui_path) == ui_bytes, again.error_label.text))
	# A plate class: the tube fields send nothing, so the class has no arm model.
	var plain := ClassEditor.new(ui_path)
	plain.name_edit.text = "Plain Quad"
	r.append(TestResult.new("tube ui: a plate class sends no tube arguments", plain.tube_args().is_empty(), str(plain.tube_args())))
	for e in [editor, again, plain]:
		e.free()
	DroneClass.use_file(saved)
	return r
