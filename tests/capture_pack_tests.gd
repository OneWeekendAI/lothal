extends SceneTree
## Dev tool, not a test: photographs the battery (or frame) Tests tab in the real window.
##   godot --path . --script res://tests/capture_pack_tests.gd -- <png> <class> <WxH> [temp C] [battery|frame]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var wh := String(args[2]).split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(String(args[0]).get_base_dir())
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(String(args[1]))
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	if args.size() > 3:
		ds.session.set_pack_temp_c(float(args[3]))
	var t0 := Time.get_ticks_usec()
	ds.open_part_sheet(args[4] if args.size() > 4 else "battery", "tests")
	var shown_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var tab: Control = ds.part_sheet.tab("tests")
	if tab is PackTestsTab:
		while tab.working:
			await process_frame
		print("open_ms=", shown_ms, " filled_ms=", tab.last_ms, " ", tab.summary_label.text)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(args[0])
	var sc := ds.part_sheet.body_scroll
	if tab is FrameTestsTab:
		sc = tab.get_node("Scroll")
	sc.scroll_vertical = 520
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(String(args[0]).replace(".png", "_b.png"))
	quit()
