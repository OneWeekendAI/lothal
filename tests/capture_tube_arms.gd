extends SceneTree
## Dev tool, not a test: photographs the class editor with a six-arm tube class (round 30 x 1.5 mm, 600 mm, clamp + fold hinge) in a real window.
##   HOME=<scratch> godot --path . --script res://tests/capture_tube_arms.gd -- <out_dir> [WxH]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shots"
	var wh := String(args[1] if args.size() > 1 else "1280x720").split("x")
	DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := "user://tube_shots_parts.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var ctx := OpCtx.for_file("", "user://tube_shots", path, null, false)
	var made := Ops.run("create_class", ctx, {"name": "Tube Hex", "arm_count": 6, "base_class": "heavy_lift_x8",
		"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
		"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}, {"station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0}],
		"arm_hub": {"plates": {"count": 2, "radius_mm": 110.0, "thickness_mm": 4.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 6, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 50.0, "material_id": "carbon_3k_twill_0_90"}}})
	var editor := ClassEditor.new(path)
	root.add_child(editor)
	editor.load_class(String(made["class_id"]))
	for i in 90:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/tube_arms_editor.png")
	print("saved ", out_dir, "/tube_arms_editor.png")
	# The frame alone, close, no props over it: the tube arms, clamp sleeves, hinge pins and hub as drawn.
	editor.queue_free()
	var rec := CustomClasses.load_from(path).get_record(String(made["class_id"]))
	var frame := PartsCatalog.load_with_custom(path).get_part(String(rec["frame_id"]))
	var gen := FrameModel.new()
	gen.rebuild(frame, -1.0, ClassModel.geometry_of(frame), float(rec["arm_mm"]) / 1000.0)
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(gen)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.08, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.68)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-30.0), 0.0)
	stage.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 35.0
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.9, 1.3, 1.4), Vector3.ZERO)
	cam.current = true
	for i in 60:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/tube_arms_3d.png")
	print("saved ", out_dir, "/tube_arms_3d.png")
	quit()
