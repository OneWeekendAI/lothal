extends SceneTree
## Dev tool, not a test: item 10 screen shots of the Vibration tab in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_vibration_item10.gd -- <png> <WxH> <class id>


func _settle(n := 12) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var png: String = args[0]
	var wh := String(args[1]).split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(png.get_base_dir())
	var shell := DesignApp.new()
	root.add_child(shell)
	await _settle(4)
	shell._on_project_action("new")
	shell.class_picker.show_class(String(args[2]))
	shell.class_picker.choose()
	await _settle(40)
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "vibration")
	await _settle(20)
	var tab := ds.part_sheet.tab("vibration") as FrameVibrationTab
	print("SHOT ", args[2], " computes ", tab.computes, " chart ", tab.chart.size, " ", tab.shown_texts())
	root.get_texture().get_image().save_png(png)
	print("SAVED ", png)
	quit()
