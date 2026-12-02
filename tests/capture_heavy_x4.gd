extends SceneTree
## Dev tool: photographs the Design view over a new Heavy Lift X4 project.
##   godot --script res://tests/capture_heavy_x4.gd -- <out.png> [WxH]   (needs a real window; scratch HOME)
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "user://heavy_x4.png"
	if args.size() > 1 and args[1] != "":
		var p := args[1].split("x")
		DisplayServer.window_set_size(Vector2i(int(p[0]), int(p[1])))
		root.size = Vector2i(int(p[0]), int(p[1]))
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("heavy_lift_x4")
	shell.class_picker.choose()
	for i in 90:
		await process_frame
	root.get_texture().get_image().save_png(out_path)
	print("saved %s" % ProjectSettings.globalize_path(out_path))
	quit()
