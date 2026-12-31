extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the battery card, Power and Under load tabs and
## the temperature control, on three drones at 25 and 0 C, through the production path and checks
## that no label sits outside its window sideways. Needs a real window; run with HOME set to a scratch folder.
##   godot --path . --script res://tests/capture_pack_temp.gd -- <out dir> WxH

var _out := ""
var _tag := ""


func _shot(shot_name: String) -> void:
	for i in 20:
		await process_frame
	var path := "%s/%s_%s.png" % [_out, shot_name, _tag]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _fit(what: String, window: Control) -> void:
	var box := window.get_global_rect()
	var bad := 0
	for l in window.find_children("*", "Label", true, false):
		var r := (l as Label).get_global_rect()
		if (l as Label).is_visible_in_tree() and (r.position.x < box.position.x - 0.5 or r.end.x > box.end.x + 0.5):
			bad += 1
			print("  outside: ", (l as Label).text.left(60), " ", r)
	var screen := root.get_visible_rect()
	print("FIT %s %s: %s in %s, %d outside" % [what, "ok" if bad == 0 and screen.encloses(box) else "BAD", box, screen.size, bad])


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
	for id in ["five_inch", "mapper", "heavy_lift_x8"]:
		shell._on_project_action("new")
		shell.class_picker.show_class(id)
		shell.class_picker.choose()
		for i in 40:
			await process_frame
		var ds: DesignSpace = shell.design_space
		# A new drone asks for its goals over the sheet: skipped.
		for b in shell.find_children("*", "Button", true, false):
			if (b as Button).text == "Skip" and (b as Button).is_visible_in_tree():
				(b as Button).pressed.emit()
		for i in 6:
			await process_frame
		for temp in [25.0, 0.0]:
			ds.session.set_pack_temp_c(temp)
			var tail := "%s_%.0fC" % [id, temp]
			for tab_id in ["sheet", "power", "load"]:
				ds.open_part_sheet("battery", tab_id)
				for i in 8:
					await process_frame
				var scroll := ds.part_sheet.body_scroll
				scroll.scroll_vertical = 0
				await _shot("%s_%s" % [tab_id, tail])
				if tab_id == "sheet":
					(ds.part_sheet.find_child("BatteryCardLink", true, false) as Button).pressed.emit()
					await _shot("card_%s" % tail)
					_fit("card " + tail, ds.part_sheet.find_child("BatteryWindow", true, false) as Control)
				else:
					_fit("%s %s" % [tab_id, tail], scroll)
					scroll.scroll_vertical = 100000
					await _shot("%s_%s_end" % [tab_id, tail])
				ds.part_sheet.close()
				for i in 6:
					await process_frame
	quit()
