extends SceneTree
## Dev tool, not a test: item 11 screen shots of the soft mounts in the Vibration tab, in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_mounts_item11.gd -- <png prefix> <WxH> <class id> <fc mount id> <camera mount id>
## Writes <prefix>_picker.png (the FC list open) and <prefix>_after.png (scrolled to the mounts, both chosen).


func _settle(n := 12) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0]
	var wh := String(args[1]).split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(prefix.get_base_dir())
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
	var panel := tab.mounts
	panel.choose(MountIsolation.PLACE_FC, String(args[3]))
	panel.choose(MountIsolation.PLACE_CAMERA, String(args[4]))
	await _settle(10)
	var scroll := tab.get_node("Scroll") as ScrollContainer
	scroll.ensure_control_visible(panel.get_node("Row_fc"))
	await _settle(10)
	scroll.scroll_vertical = int(panel.position.y)
	await _settle(10)
	# The picker: open the FC list as a click would (a synthetic press on the OptionButton).
	var ob := panel.pickers[MountIsolation.PLACE_FC] as OptionButton
	var at := ob.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
		await _settle(2)
	await _settle(10)
	print("POPUP visible ", ob.get_popup().visible)
	root.get_texture().get_image().save_png(prefix + "_picker.png")
	print("SAVED ", prefix + "_picker.png")
	ob.get_popup().hide()
	await _settle(10)
	root.get_texture().get_image().save_png(prefix + "_after.png")
	print("SAVED ", prefix + "_after.png")
	scroll.ensure_control_visible(panel.boxes[MountIsolation.PLACE_CAMERA])
	await _settle(10)
	print("SCROLL ", scroll.scroll_vertical, " max ", scroll.get_v_scroll_bar().max_value)
	root.get_texture().get_image().save_png(prefix + "_after2.png")
	print("SHOT texts ", panel.shown_texts().slice(0, 12))
	quit()
