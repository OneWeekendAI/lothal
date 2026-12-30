extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the battery card and the battery sheet's Power tab through the production path and checks
## that no label sits outside its window sideways. Needs a real window; run with HOME set to a scratch folder.
##   godot --path . --script res://tests/capture_pack_power.gd -- <out dir> WxH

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
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	for i in 30:
		await process_frame
	var ds: DesignSpace = shell.design_space

	ds.open_part_sheet("battery", "sheet")
	for i in 6:
		await process_frame
	(ds.part_sheet.find_child("BatteryCardLink", true, false) as Button).pressed.emit()
	await _shot("card_4s1500")
	_fit("card", ds.part_sheet.find_child("BatteryWindow", true, false) as Control)
	ds.part_sheet.close()
	for i in 6:
		await process_frame
	for row in [["five_inch", "battery_4s_1500"], ["mapper", "mapper_battery_4s_10000_liion"]]:
		if row[0] != "five_inch":
			shell._on_project_action("new")
			shell.class_picker.show_class(row[0])
			shell.class_picker.choose()
			for i in 40:
				await process_frame
			ds = shell.design_space
		ds.open_part_sheet("battery", "power")
		await _shot("power_%s" % row[0])
		var scroll := ds.part_sheet.body_scroll
		_fit("power %s" % row[0], scroll)
		scroll.scroll_vertical = 100000
		await _shot("power_%s_end" % row[0])
		ds.part_sheet.close()
		for i in 6:
			await process_frame
	quit()
