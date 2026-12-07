extends SceneTree
## Dev tool, not a test: the same build in the Design Space and in the sim, plus the sim's frame time.
##   HOME=<scratch> godot --path . --script res://tests/capture_sim_parts.gd -- <out_dir> <x6_tube|class id> <packs 1|2> <payload_g>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		printerr("usage: -- <out_dir> <x6_tube|class id> <packs> <payload_g>")
		quit(1)
		return
	var which := String(args[1])
	var out := "%s/%s" % [args[0], which]
	DisplayServer.window_set_size(Vector2i(1280, 800))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 800)
	var class_id := which
	if which == "x6_tube":
		var sec := {"kind": "round_tube", "od_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0, "material_id": "carbon_roll_wrapped_uni_tube"}
		class_id = String(Ops.run("create_class", OpCtx.for_file("", "user://label_shots", CustomParts.SAVE_PATH, null, false), {"name": "Heavy Lift X6",
			"arm_count": 6, "arm_mm": 800.0, "base_class": "heavy_lift_x4", "max_prop_inches": 30.0, "motor_mount": "50x50", "arm_section": sec,
			"arm_hub": {"plates": {"count": 2, "radius_mm": 200.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
				"standoffs": {"count": 12, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 100.0, "material_id": "carbon_3k_twill_0_90"}}}).get("class_id", "custom_heavy_lift_x6"))
	var shell := DesignApp.new()
	root.add_child(shell)
	await _wait(4)
	shell._on_project_action("new")
	shell.class_picker.show_class(class_id)
	shell.class_picker.choose()
	await _wait(60)
	var ds: DesignSpace = shell.design_space
	if int(args[2]) > 1:
		ds.add_part("battery", String(ds.session.selection["battery"]))
	if float(args[3]) > 0.0:
		ds.session.set_payload({"kind": "payload_custom", "mass_g": float(args[3])})
	await _wait(60)
	_save(out + "_workbench.png")
	ds.file_bar.fly_button.pressed.emit()
	await _wait(60)
	var t0 := Time.get_ticks_usec()
	await _wait(600)
	print("SIM_FRAME_MS %s %.3f" % [which, (Time.get_ticks_usec() - t0) / 600000.0])
	_save(out + "_sim.png")
	var main: Node = shell.find_child("SimDroneModel", true, false)
	if main != null:
		# A close look at the flown aircraft from the workbench's angle.
		var m := main as SimDroneModel
		var cam := Camera3D.new()
		root.add_child(cam)
		var r := 2.2 * m.com_m.length() + 0.25
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			r = maxf(r, (mi as MeshInstance3D).global_position.distance_to(m.global_position))
		for i in 4:
			cam.global_position = m.global_position + Vector3(0.75, 0.5, 1.0).normalized() * r * 2.4
			cam.look_at(m.global_position)
			cam.near = 0.01
			cam.current = true
			await process_frame
		_save(out + "_sim_close.png")
		# From the side and just below: the payload sits under the hub, out of sight from above.
		for i in 4:
			cam.global_position = m.global_position + Vector3(1.0, -0.12, 0.25).normalized() * r * 1.3
			cam.look_at(m.global_position)
			await process_frame
		_save(out + "_sim_low.png")
	quit()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _save(path: String) -> void:
	root.get_texture().get_image().save_png(path)
