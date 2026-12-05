extends SceneTree
## Dev tool, not a test: photographs the Arms tab for a six-arm tube class in a real window.
##   HOME=<scratch> godot --path . --script res://tests/capture_tube_arms_tab.gd -- <out_dir> [WxH]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shots"
	var wh := String(args[1] if args.size() > 1 else "900x700").split("x")
	DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := "user://tube_shots_arms_tab.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var ctx := OpCtx.for_file("", "user://tube_shots_arms", path, null, false)
	var made := Ops.run("create_class", ctx, {"name": "Tube Hex", "arm_count": 6, "base_class": "heavy_lift_x8",
		"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
		"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}, {"station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0}],
		"arm_hub": {"plates": {"count": 2, "radius_mm": 110.0, "thickness_mm": 4.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 6, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 50.0, "material_id": "carbon_3k_twill_0_90"}}})
	var catalog := PartsCatalog.load_with_custom(path)
	var frame := catalog.get_part(String(made["frame_id"]))
	var parts := DroneClass.parts_for(String(made["class_id"]))
	var build := Build.from_ids(catalog, String(made["frame_id"]), String(parts["motor"]), String(parts["propeller"]), String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var panel := ArmsDetails.new()
	panel.theme = LothalTheme.get_theme()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	panel.render(AirframeDocument.from_catalog_frame(frame))
	panel.render_tube(frame, build)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/arms_tab.png")
	print("saved ", out_dir, "/arms_tab.png")
	quit()
