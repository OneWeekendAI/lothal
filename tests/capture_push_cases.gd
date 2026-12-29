extends SceneTree
## Dev tool, not a test: photographs the Arms tab's "Push the arms" block in a real window.
##   HOME=<scratch> godot --path . --script res://tests/capture_push_cases.gd -- <out_dir> <five_inch|tiny_whoop|tube> <case id> [WxH]
## Two pictures: the top of the tab (every existing row in place) and the page scrolled to the push block.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://shots"
	var kind: String = args[1] if args.size() > 1 else "five_inch"
	var case_id: String = args[2] if args.size() > 2 else "full"
	var wh := String(args[3] if args.size() > 3 else "1280x800").split("x")
	DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	PushCases.forget()
	var catalog := PartsCatalog.load_default()
	var build: Build
	var frame: Dictionary
	if kind == "tube":
		var path := "user://push_shots_classes.json"
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		DroneClass.use_file(path)
		var ctx := OpCtx.for_file("", "user://push_shots", path, null, false)
		var made := Ops.run("create_class", ctx, {"name": "Tube X8", "arm_count": 4, "base_class": "heavy_lift_x8",
			"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
			"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}]})
		catalog = PartsCatalog.load_with_custom(path)
		frame = catalog.get_part(String(made["frame_id"]))
		var parts := DroneClass.parts_for(String(made["class_id"]))
		build = Build.from_ids(catalog, String(made["frame_id"]), String(parts["motor"]), String(parts["propeller"]), String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	else:
		build = DesignSession.default_for_class(kind).build(catalog)
		frame = build.frame
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var panel := ArmsDetails.new()
	panel.theme = LothalTheme.get_theme()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	panel.render(FittedFrame.arm_document(frame))
	panel.render_tube(frame, build)
	panel.push_view().select_case(case_id)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s_%s_top.png" % [out_dir, kind, case_id])
	var view := panel.push_view()
	var scroll: ScrollContainer = panel._scroll
	scroll.scroll_vertical = int(view.get_global_rect().position.y - scroll.get_global_rect().position.y + scroll.scroll_vertical) - 8
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s_%s_push.png" % [out_dir, kind, case_id])
	print("saved ", out_dir, " ", kind, " ", case_id)
	quit()
