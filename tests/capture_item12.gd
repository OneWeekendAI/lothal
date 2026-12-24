extends SceneTree
## Dev tool, not a test: photographs the blocked spots on the 3D frame (item 12), before and after pressing the first (blocked) list entry.
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_item12.gd -- <out dir> [WxH]
## Needs a real window, never --headless.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var wh := String(args[1] if args.size() > 1 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	var res := ds.show_fit_spots()
	print("show ", res)
	for i in 60:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/a_markers.png")
	var panel := ds.fit_spots_panel()
	var first: Button = panel.entries[0]
	print("pressing ", first.text)
	# A synthetic click at the button's centre.
	var pos := first.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev, false)
		await process_frame
	for i in 90:
		await process_frame
	print("goal_target ", ds.rig.goal_target, " dist ", ds.rig.goal_distance)
	root.get_texture().get_image().save_png(out_dir + "/b_focused.png")
	quit()
