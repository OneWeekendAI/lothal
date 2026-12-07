extends SceneTree
## Dev tool, not a test: the Design Space over a Heavy Lift X6 class, one motor seen from a low side angle (does it float?).
##   HOME=<scratch> godot --path . --script res://tests/capture_arm_seat.gd -- <out_dir> <plate|round|rect> [tag]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := String(args[1])
	var out := "%s/%s%s" % [args[0], kind, ("_" + args[2]) if args.size() > 2 else ""]
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	var a := {"name": "Heavy Lift X6 " + kind, "arm_count": 6, "arm_mm": 800.0, "base_class": "heavy_lift_x4", "max_prop_inches": 30.0, "motor_mount": "50x50"}
	if kind != "plate":
		a["arm_section"] = {"kind": "round_tube", "od_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0} if kind == "round" \
			else {"kind": "rect_tube", "width_mm": 30.0, "height_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0}
		a["arm_section"]["material_id"] = "carbon_roll_wrapped_uni_tube"
		a["arm_joints"] = [{"station_mm": 0.0, "kind": "fold_hinge", "mass_g": 120.0}]
		a["arm_hub"] = {"plates": {"count": 2, "radius_mm": 200.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 12, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 100.0, "material_id": "carbon_3k_twill_0_90"}}
	var made := Ops.run("create_class", OpCtx.for_file("", "user://seat_shots", CustomParts.SAVE_PATH, null, false), a)
	print(made)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(String(made["class_id"]))
	shell.class_picker.choose()
	for i in 30:
		await process_frame
	var ds: DesignSpace = shell.design_space
	ds.toggle_labels()
	ds.rig.goal_pitch = deg_to_rad(4.0)
	for i in 60:
		await process_frame
	root.get_texture().get_image().save_png(out + "_whole.png")
	for entry in ds.mesh_boxes():
		if String(entry["name"]) == "motor_M1":
			ds.rig.frame((entry["box"] as AABB).grow(0.06))
	ds.rig.goal_pitch = deg_to_rad(4.0)
	for i in 60:
		await process_frame
	root.get_texture().get_image().save_png(out + "_motor.png")
	quit()
