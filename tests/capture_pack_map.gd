extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the battery sheet's Cells and Battery map tabs on three drones, with equal cells and with
## one cell 10% short, and checks that no label sits outside the sheet sideways. Needs a window; set HOME to a scratch folder.
##   godot --path . --script res://tests/capture_pack_map.gd -- <out dir> WxH

var _out := ""
var _tag := ""


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(shot_name: String) -> void:
	await _wait(12)
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [_out, shot_name, _tag])


func _fit(what: String, window: Control) -> void:
	var box := window.get_global_rect()
	var bad := 0
	for l in window.find_children("*", "Label", true, false):
		var r := (l as Label).get_global_rect()
		if (l as Label).is_visible_in_tree() and (r.position.x < box.position.x - 0.5 or r.end.x > box.end.x + 0.5):
			bad += 1
			print("  outside: ", (l as Label).text.left(60), " ", r)
	print("FIT %s %s: %s, %d outside" % [what, "ok" if bad == 0 else "BAD", box, bad])


func _init() -> void:
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	_tag = args[1].get_slice("x", 0)
	CaptureScale.apply(root, Vector2i(int(args[1].get_slice("x", 0)), int(args[1].get_slice("x", 1))))
	DirAccess.make_dir_recursive_absolute(_out)
	var shell := DesignApp.new()
	root.add_child(shell)
	await _wait(4)
	for cls in ["five_inch", "mapper", "heavy_lift_x8"]:
		shell._on_project_action("new")
		shell.class_picker.show_class(cls)
		shell.class_picker.choose()
		await _wait(40)
		var ds: DesignSpace = shell.design_space
		for weak in [false, true]:
			if weak:
				var lay := PackCells.layout(ds.session.build(ds._catalog))
				ds.session.set_cell_entries(PackCells.with_entry({}, lay, 1, 0, "mah", float(lay["mah"]) * 0.9))
			for tab_id in ["cells", "map"]:
				var shot := "%s_%s_%s" % [tab_id, cls, "weak" if weak else "equal"]
				ds.open_part_sheet("battery", tab_id)
				await _shot(shot)
				_fit(shot, ds.part_sheet.body_scroll)
				ds.part_sheet.body_scroll.scroll_vertical = 100000
				await _shot(shot + "_end")
				ds.part_sheet.close()
				await _wait(6)
	quit()
