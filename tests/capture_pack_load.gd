extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the battery sheet's Under load tab, top to bottom, through the production path, plus a
## typed case. Needs a real window; run with HOME set to a scratch folder.
##   godot --path . --script res://tests/capture_pack_load.gd -- <out dir> WxH

var _out := ""
var _tag := ""


func _shot(shot_name: String) -> void:
	for i in 20:
		await process_frame
	var path := "%s/%s_%s.png" % [_out, shot_name, _tag]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _init() -> void:
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var p := args[1].split("x")
	_tag = args[1]
	CaptureScale.apply(root, Vector2i(int(p[0]), int(p[1])))
	DirAccess.make_dir_recursive_absolute(_out)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	for id in ["five_inch", "mapper", "tiny_whoop", "heavy_lift_x8"]:
		shell._on_project_action("new")
		shell.class_picker.show_class(id)
		shell.class_picker.choose()
		for i in 40:
			await process_frame
		var ds: DesignSpace = shell.design_space
		ds.open_part_sheet("battery", "load")
		for i in 10:
			await process_frame
		var scroll := ds.part_sheet.body_scroll
		var page := int(scroll.size.y) - 30
		var n := 0
		while true:
			scroll.scroll_vertical = n * page
			await _shot("%s_%d" % [id, n])
			if n * page + int(scroll.size.y) >= int(scroll.get_child(0).size.y):
				break
			n += 1
		if id == "five_inch":
			var block := ds.part_sheet.tab("load").find_child("CaseBlock", true, false)
			(block.find_child("Amps", true, false) as LineEdit).text = "60"
			(block.find_child("Seconds", true, false) as LineEdit).text = "45"
			(block.find_child("WorkOut", true, false) as Button).pressed.emit()
			for i in 6:
				await process_frame
			scroll.scroll_vertical = 100000
			await _shot("%s_typed" % id)
		if id == "mapper":
			for button in ds.part_sheet.tab("load").find_child("Basis", true, false).find_children("*", "Button", true, false):
				(button as Button).pressed.emit()
			for i in 6:
				await process_frame
			scroll.scroll_vertical = 100000
			await _shot("%s_all" % id)
		ds.part_sheet.close()
		for i in 6:
			await process_frame
	quit()
