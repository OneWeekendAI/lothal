extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the frame Sheet tab with the material card open, through the production path.
##   HOME=/tmp/scratch XDG_DATA_HOME=/tmp/scratch godot --path . --script res://tests/capture_material_card.gd -- <out dir> [WxH] [frame part id] [resize: WxH,WxH,...]
## With a resize list the card stays open and the window is resized through each size in turn, a shot at each.
## Needs a real window (never --headless).

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp/material_card"
	var size := Vector2i(1600, 900)
	if args.size() > 1 and args[1] != "":
		var p := args[1].split("x")
		size = Vector2i(int(p[0]), int(p[1]))
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(dir)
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
	var frame_id: String = args[2] if args.size() > 2 else ""
	if frame_id != "":
		ds.choose("frame", frame_id)
		for i in 20:
			await process_frame
	ds.open_part_sheet("frame", "sheet")
	await _shot("%s/sheet_closed_%dx%d.png" % [dir, size.x, size.y])
	var link := ds.part_sheet.find_child("MaterialCardLink", true, false) as Button
	if link != null:
		link.pressed.emit()
	await _shot("%s/card_open_%dx%d.png" % [dir, size.x, size.y])
	var scroll := root.find_children("MaterialWindow", "ScrollContainer", true, false)
	for sc in scroll:
		(sc as ScrollContainer).scroll_vertical = 100000
	await _shot("%s/card_end_%dx%d.png" % [dir, size.x, size.y])
	if args.size() > 3 and args[3] != "":
		for one in args[3].split(","):
			var q := one.split("x")
			var to := Vector2i(int(q[0]), int(q[1]))
			DisplayServer.window_set_size(to)
			root.size = to
			for i in 8:
				await process_frame
			for sc in root.find_children("MaterialWindow", "ScrollContainer", true, false):
				(sc as ScrollContainer).scroll_vertical = 0
			await _shot("%s/resized_%dx%d.png" % [dir, to.x, to.y])
			for sc in root.find_children("MaterialWindow", "ScrollContainer", true, false):
				(sc as ScrollContainer).scroll_vertical = 100000
			await _shot("%s/resized_end_%dx%d.png" % [dir, to.x, to.y])
	quit()
