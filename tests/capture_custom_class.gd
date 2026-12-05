extends SceneTree
## Dev tool, not a test: photographs the custom class screens in a real window (the dummy driver has no framebuffer).
##   HOME=<scratch> godot --path . --script res://tests/capture_custom_class.gd -- <out_dir> [WxH]
## Writes picker_hex.png, picker_coax.png, editor_new.png, editor_hex.png, editor_uneven.png, editor_octo.png.
## Run with HOME pointed at a scratch directory: it saves custom classes into user://.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shots"
	if args.size() > 1:
		var wh := args[1].split("x")
		DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
		root.size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := "user://shots_parts.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var ctx := OpCtx.for_file("", "user://shots", path, null, false)
	var hex := Ops.run("create_class", ctx, {"name": "Hex 5 inch", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 5.1, "use": "Redundant freestyle"})
	var coax := Ops.run("create_class", ctx, {"name": "Coax X4", "arm_count": 4, "coaxial": true, "arm_mm": 300.0, "max_prop_inches": 10.0, "mass_g": 640.0})
	Ops.run("create_class", ctx, {"name": "Uneven 5", "arm_count": 5, "arm_angles_deg": [0, 70, 150, 210, 300], "arm_mm": 130.0, "max_prop_inches": 4.0})
	var picker := ClassPicker.new()
	root.add_child(picker)
	for i in 6:
		await process_frame
	picker.show_class(String(hex["class_id"]))
	await _shot(out_dir + "/picker_hex.png", 40)
	picker.show_class(String(coax["class_id"]))
	await _shot(out_dir + "/picker_coax.png", 40)
	picker.show_class("five_inch")
	await _shot(out_dir + "/picker_builtin.png", 20)
	var ed := picker.open_editor("")
	await _shot(out_dir + "/editor_new.png", 40)
	ed.name_edit.text = "Octo 6 inch"
	ed.arms_spin.value = 8
	ed.prop_spin.value = 6.0
	await _shot(out_dir + "/editor_octo.png", 40)
	picker.close_editor()
	picker.open_editor(String(hex["class_id"]))
	await _shot(out_dir + "/editor_hex.png", 40)
	picker.close_editor()
	var e3 := picker.open_editor("custom_uneven_5")
	await _shot(out_dir + "/editor_uneven.png", 40)
	e3.coaxial_check.button_pressed = true
	await _shot(out_dir + "/editor_uneven_coax.png", 40)
	quit()


func _shot(file: String, settle: int) -> void:
	for i in settle:
		await process_frame
	root.get_texture().get_image().save_png(file)
	print("saved ", file)
