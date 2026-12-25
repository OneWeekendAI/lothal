extends SceneTree
## Item 17 shots: the frame sheet's Cut tab ("Ready to cut") on the stock 5", with DragonPlate (first) and then Rapid Protos picked,
## and scrolled down to the finishing notes and the export buttons.
## `godot --path . --script res://tests/capture_item17.gd -- <out_dir> <WxH>` (windowed). The export buttons are NEVER pressed and
## nothing opens a folder; the cutter is picked with a synthetic item_selected on the class's starting session (no project written).


func _snap(path: String, frames := 40) -> void:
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
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	ds.pack_charge_path = out_dir + "/.capture_charge.json"
	ds.size = Vector2(size)
	root.add_child(ds)
	for i in 10:
		await process_frame
	ds.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ds.size = root.get_visible_rect().size
	ds.open_part_sheet("frame", "sheet")
	ds.part_sheet.show_tab("cut")
	var tab := ds.part_sheet._built.get("cut") as FrameCutTab
	await _snap(out_dir + "/cut_dragonplate_%s.png" % tag)
	print("[cut] arrow %.2f deg, rows %d, summary %s" % [tab.preview.arrow_angle_deg(), tab.rule_box.get_child_count(), tab.summary.text])
	for i in tab.picker.item_count:
		if str(tab.picker.get_item_metadata(i)) == "rapid_protos":
			tab.picker.select(i)
			tab.picker.item_selected.emit(i)
	await _snap(out_dir + "/cut_rapid_protos_%s.png" % tag)
	for i in tab.picker.item_count:
		if str(tab.picker.get_item_metadata(i)) == "sendcutsend":
			tab.picker.select(i)
			tab.picker.item_selected.emit(i)
	await _snap(out_dir + "/cut_sendcutsend_%s.png" % tag)
	print("[cut] sendcutsend: %s" % tab.summary.text)
	var scroll := tab.get_node("Scroll") as ScrollContainer
	scroll.scroll_vertical = 100000
	await _snap(out_dir + "/cut_finishing_%s.png" % tag)
	print("[cut] saved supplier %s" % ds.session.frame_document().cut_supplier_id)
	ds.free()
	DirAccess.remove_absolute(out_dir + "/.capture_charge.json")
	quit()
