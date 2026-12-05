extends SceneTree
## Dev tool, not a test: photographs the user's custom heavy-lift hex in the Design Space, in a real window.
##   HOME=<scratch with the user's custom_parts.json and builds/ copy> godot --path . --script res://tests/capture_custom_class_design.gd -- <out_dir> <project path> <class id> [WxH]
## Writes opened.png (the project as saved), chosen.png (the class chosen on it), chosen_top.png (from above).

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var path: String = args[1]
	var class_id: String = args[2]
	if args.size() > 3:
		var p := args[3].split("x")
		DisplayServer.window_set_size(Vector2i(int(p[0]), int(p[1])))
		root.size = Vector2i(int(p[0]), int(p[1]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell.open_project(path)
	shell.show_design_space()
	await _shot(out_dir + "/opened.png", 80)
	print("opened frame ", shell.container.project.parts.get("frame"))
	shell.choose_class(class_id)
	await _shot(out_dir + "/chosen.png", 100)
	print("chosen frame ", shell.container.project.parts.get("frame"), " drawn ", shell.design_space.class_drawn)
	var ds: DesignSpace = shell.design_space
	ds.rig.pitch = 1.2
	await _shot(out_dir + "/chosen_top.png", 40)
	quit()


func _shot(file: String, settle: int) -> void:
	for i in settle:
		await process_frame
	root.get_texture().get_image().save_png(file)
	print("saved ", file)
