extends SceneTree
## Dev tool, not a test: photographs the Fit-and-space screen (item 12b) at one window size: the frame sheet's Fit tab, the panel docked beside the 3D frame
## with its rings, the 5-inch focus, the X8 focus, and the sheet again after a click on the panel's Back.
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_item12.gd -- <out dir> [WxH]
## Needs a real window, never --headless. Synthetic clicks only; nothing is exported or opened.

func _click(logical: Vector2) -> void:
	var at: Vector2 = root.get_final_transform() * logical   # the window scales its canvas below some sizes
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	root.push_input(mv, false)
	await process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(ev, false)
		await process_frame


func _snap(path: String, frames := 70) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var wh := String(args[1] if args.size() > 1 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	var tag := "%dx%d" % [size.x, size.y]
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	for cls in ["five_inch", "heavy_lift_x8"]:
		shell._on_project_action("new")
		shell.class_picker.show_class(cls)
		shell.class_picker.choose()
		for i in 40:
			await process_frame
		var ds: DesignSpace = shell.design_space
		ds.open_part_sheet("frame", "fit")
		await _snap(out_dir + "/%s_%s_1_fit_sheet.png" % [cls, tag], 120)
		var btn: Button = ds.part_sheet.tab("fit").spots_button
		await _click(btn.get_global_rect().get_center())
		await _snap(out_dir + "/%s_%s_2_panel_beside_frame.png" % [cls, tag])
		var panel := ds.fit_spots_panel()
		var pick: int = panel.entries.size() - 1
		await _click(panel.entries[pick].get_global_rect().get_center())
		await _snap(out_dir + "/%s_%s_3_focus_last_entry.png" % [cls, tag], 100)
		await _click(panel.back_button.get_global_rect().get_center())
		await _snap(out_dir + "/%s_%s_4_after_back.png" % [cls, tag], 30)
		print(cls, " ", tag, " panel after back: ", ds.fit_spots_panel(), " sheet: ", ds.part_sheet)
		if ds.part_sheet != null:
			ds.part_sheet.close()
		for i in 5:
			await process_frame
	quit()
