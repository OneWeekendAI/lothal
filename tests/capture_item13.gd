extends SceneTree
## Dev tool, not a test: photographs the protection checklist (item 13) on the stock 5" at one window size: the ESC sheet's Harness tab with its
## button, the checklist docked beside the 3D layout with its rings, the antenna row focused, a lead row focused, and a ticked box.
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_item13.gd -- <out dir> [WxH]
## Needs a real window, never --headless. Synthetic clicks only; nothing is exported or opened.

func _click(logical: Vector2) -> void:
	var at: Vector2 = root.get_final_transform() * logical
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	root.push_input(mv, false)
	await process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(ev, false)
		await process_frame


func _snap(path: String, frames := 70) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var wh := String(args[1] if args.size() > 1 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	var tag := "%dx%d" % [size.x, size.y]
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
	ds.open_part_sheet("esc", "harness")
	await _snap(out_dir + "/five_inch_%s_1_harness_button.png" % tag, 120)
	var btn := ds.part_sheet.find_child("ShowProtection", true, false) as Button
	await _click(btn.get_global_rect().get_center())
	await _snap(out_dir + "/five_inch_%s_2_checklist_beside_layout.png" % tag)
	var panel := ds.protection_panel()
	for i in panel.checks.size():
		if str(panel.checks[i]["id"]) == "antenna_carbon":
			await _click(panel.check_buttons[i].get_global_rect().get_center())
	await _snap(out_dir + "/five_inch_%s_3_antenna_focused.png" % tag, 100)
	await _click(panel.check_buttons[0].get_global_rect().get_center())
	await _snap(out_dir + "/five_inch_%s_4_lead_focused.png" % tag, 100)
	for cb in panel.item_boxes:
		if str(cb.get_meta("item_id")) == "coating":
			(panel.find_child("Rows", true, false) as ScrollContainer).ensure_control_visible(cb)
			for k in 5:
				await process_frame
			await _click(cb.get_global_rect().get_center())
	await _snap(out_dir + "/five_inch_%s_5_ticked.png" % tag, 20)
	print("ticks: ", ds.session.protection_ticks(), " counts: ", panel.counts_label.text)
	quit()
