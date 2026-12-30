extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the battery card in both places it opens, through the production path, and checks that
## no text of the card sits outside its window. Needs a real window (never --headless); run with HOME set to a scratch folder.
##   godot --path . --script res://tests/capture_battery_card.gd -- <out dir> [WxH]

var _out := ""
var _tag := ""


func _shot(shot_name: String) -> void:
	for i in 14:
		await process_frame
	var path := "%s/%s_%s.png" % [_out, shot_name, _tag]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


## Every label of the card must sit inside its scroll window sideways, and the window inside the screen.
func _fit(what: String, window: Control) -> void:
	var box := window.get_global_rect()
	var bad := 0
	for l in window.find_children("*", "Label", true, false):
		var r := (l as Label).get_global_rect()
		if (l as Label).is_visible_in_tree() and (r.position.x < box.position.x - 0.5 or r.end.x > box.end.x + 0.5):
			bad += 1
			print("  outside: ", (l as Label).text.left(60), " ", r)
	var screen := root.get_visible_rect()
	print("FIT %s %s: window %s in %s, %d labels outside" % [what, "ok" if bad == 0 and screen.encloses(box) else "BAD", box, screen.size, bad])


func _init() -> void:
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var p := (args[1] if args.size() > 1 else "1280x720").split("x")
	_tag = "%sx%s" % [p[0], p[1]]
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
	await _shot("sheet_closed")
	(ds.part_sheet.find_child("BatteryCardLink", true, false) as Button).pressed.emit()
	await _shot("sheet_card")
	var window := ds.part_sheet.find_child("BatteryWindow", true, false) as ScrollContainer
	_fit("sheet", window)
	window.scroll_vertical = 100000
	await _shot("sheet_card_end")
	ds.part_sheet.close()
	for i in 6:
		await process_frame

	# A pack that is a named product.
	ds.session.selection["battery"] = "battery_4s_1300"
	ds.open_part_sheet("battery", "sheet")
	await _shot("named_closed")
	(ds.part_sheet.find_child("BatteryCardLink", true, false) as Button).pressed.emit()
	await _shot("named_card")
	var named := ds.part_sheet.find_child("BatteryWindow", true, false) as ScrollContainer
	_fit("named", named)
	named.scroll_vertical = 100000
	await _shot("named_card_end")
	ds.part_sheet.close()
	for i in 6:
		await process_frame

	ds.open_pack_designer()
	for i in 200:
		await process_frame
	var d: PackDesigner = ds.pack_designer
	d.set_cell("cell_molicel_p45b")
	for i in 220:
		await process_frame
	await _shot("designer_closed")
	d.card_button.pressed.emit()
	await _shot("designer_card")
	var scroll := d.card_panel.find_child("CardScroll", true, false) as ScrollContainer
	_fit("designer", scroll)
	scroll.scroll_vertical = 100000
	await _shot("designer_card_end")
	d.card_button.pressed.emit()
	d.set_cell("custom_cell")
	d.card_button.pressed.emit()
	await _shot("designer_card_own")
	quit()
