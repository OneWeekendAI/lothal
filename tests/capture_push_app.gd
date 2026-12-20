extends SceneTree
## Dev tool, not a test: photographs the Arms tab's "Push the arms" block in the REAL app window (header, tabs, the lot).
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_push_app.gd -- <png> <five_inch|tiny_whoop|tube|weak> <case id> [WxH] [scroll]
## `scroll` scrolls the page after the first look: a number is pixels from the top (saved as <png>_end.png), anything else the end. Needs a real window, never --headless.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var kind: String = args[1] if args.size() > 1 else "five_inch"
	var case_id: String = args[2] if args.size() > 2 else "full"
	var wh := String(args[3] if args.size() > 3 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	PushCases.forget()
	var class_id := kind
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch" if kind in ["tube", "weak"] else class_id)
	shell.class_picker.choose()
	if kind == "tube":
		for i in 20:
			await process_frame
	if kind == "tube":
		var path := DroneClass.custom_file()
		var ctx := OpCtx.for_file("", "user://push_app", path, null, false)
		var made := Ops.run("create_class", ctx, {"name": "Tube X8", "arm_count": 8, "base_class": "heavy_lift_x8",
			"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
			"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}]})
		class_id = String(made["class_id"])
		DroneClass.refresh_custom()
		print("choose_class ", shell.choose_class(class_id))
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "arms")
	for i in 20:
		await process_frame
	var arms := ds.part_sheet.tab("arms")
	var scale_mode: String = args[5] if args.size() > 5 else ""
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			if kind == "weak":
				# One weakened arm: the third arm of the drawing is cut to 40% of its width and pinched in the middle of its free length.
				var panel: ArmsDetails = arms.panels[k]
				var doc: AirframeDocument = panel._document
				var plate: Dictionary = doc.plates[2]
				var out_pts := AirframeDocument.points_of(plate["outline"])
				var tip := AirframeDocument.point_of(plate["tip_point"])
				var dir := tip.normalized()
				var across := Vector2(-dir.y, dir.x)
				var squeezed := PackedVector2Array()
				for p in out_pts:
					var along := p.dot(dir)
					var pinch := 0.25 if absf(along - 70.0) < 12.0 else 0.5
					squeezed.append(dir * along + across * p.dot(across) * pinch)
				plate["outline"] = AirframeDocument.flatten(squeezed)
				plate["holes"] = []
				panel.render(doc)
			var view: PushCasesView = (arms.panels[k] as ArmsDetails).push_view()
			view.select_case(case_id)
			if scale_mode != "":
				view.map_block.set_scale_mode(scale_mode)
			print("column=", (arms.panels[k] as ArmsDetails).push_column(), " two=", (arms.panels[k] as ArmsDetails).is_two_column())
			# LOTHAL_CAP="key=value,..." sets inputs (own_from_tip_mm, one_side, pair_side, drop_cm ...), then "show3d=1" paints the 3D frame,
			# "ft=1" prints the frame time (ms) before and after, "after=1" leaves the tab and takes the 3D view again as <png>_after.png.
			var extra := {}
			for kv in OS.get_environment("LOTHAL_CAP").split(",", false):
				var parts := kv.split("=")
				extra[parts[0]] = parts[1]
			for key in extra:
				if key in ["show3d", "ft", "after"]:
					continue
				view.set_input(key, float(extra[key]) if String(extra[key]).is_valid_float() else extra[key])
			if extra.has("ft"):
				for i in 30:
					await process_frame
				var t0 := Time.get_ticks_usec()
				for i in 120:
					await process_frame
				print("frame ms before: ", float(Time.get_ticks_usec() - t0) / 120.0 / 1000.0)
			if extra.has("show3d"):
				view.map_block.show3d_button.button_pressed = true
				print("3d why: ", view.map_block.why_3d(), " on=", ds.strength_colours_on())
				if extra.has("ft"):
					for i in 30:
						await process_frame
					var t1 := Time.get_ticks_usec()
					for i in 120:
						await process_frame
					print("frame ms after: ", float(Time.get_ticks_usec() - t1) / 120.0 / 1000.0)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	if OS.get_environment("LOTHAL_CAP").contains("after=1"):
		ds.close_part_sheet()
		for i in 20:
			await process_frame
		print("after leaving: on=", ds.strength_colours_on())
		root.get_texture().get_image().save_png(out.get_basename() + "_after.png")
	if args.size() > 4:
		for k in arms.panels:
			(arms.panels[k]._scroll as ScrollContainer).scroll_vertical = int(args[4]) if String(args[4]).is_valid_int() else 100000
		for i in 10:
			await process_frame
		root.get_texture().get_image().save_png(out.get_basename() + "_end.png")
	quit()
