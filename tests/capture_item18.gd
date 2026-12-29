extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Item 18 shots: the frame sheet's Build tab ("Build guide") on the stock 5": the top of the guide, the motor step (grey torque),
## the build checks, and the guide after the standoffs step is ticked with a synthetic toggle.
## `godot --path . --script res://tests/capture_item18.gd -- <out_dir> <WxH> [class id]` (windowed). With a class id other than
## five_inch (e.g. heavy_lift_x8) it also ticks step 5 and saves build_refusal_<WxH>.png scrolled to the first red torque refusal. Nothing is exported or opened; the tick is
## made on the class's starting session (no project written).


func _snap(path: String, frames := 40) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var wh := String(args[1] if args.size() > 1 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	var cls: String = args[2] if args.size() > 2 else "five_inch"
	var tag := "%dx%d" % [size.x, size.y]
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ds := DesignSpace.new(DesignSession.default_for_class(cls), PartsCatalog.load_default())
	ds.pack_charge_path = out_dir + "/.capture_charge.json"
	ds.size = Vector2(size)
	root.add_child(ds)
	for i in 10:
		await process_frame
	ds.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ds.size = root.get_visible_rect().size
	ds.open_part_sheet("frame", "sheet")
	ds.part_sheet.show_tab("build")
	var tab := ds.part_sheet._built.get("build") as FrameBuildTab
	await _snap(out_dir + "/build_top_%s.png" % tag)
	var scroll := tab.get_node("Scroll") as ScrollContainer
	var mot := tab.step_box.get_node("Step_motors") as Control
	scroll.scroll_vertical = int(mot.position.y)
	await _snap(out_dir + "/build_motors_%s.png" % tag)
	scroll.scroll_vertical = 100000
	await _snap(out_dir + "/build_checks_%s.png" % tag)
	(tab.step_box.get_node("Step_standoffs/Tick") as CheckBox).button_pressed = true
	tab = ds.part_sheet._built.get("build") as FrameBuildTab
	scroll = tab.get_node("Scroll") as ScrollContainer
	scroll.scroll_vertical = 0
	await _snap(out_dir + "/build_ticked_%s.png" % tag)
	if cls != "five_inch":
		var five := tab.step_box.get_child(4) as Control
		(five.get_node("Tick") as CheckBox).button_pressed = true
		tab = ds.part_sheet._built.get("build") as FrameBuildTab
		scroll = tab.get_node("Scroll") as ScrollContainer
		await _snap(out_dir + "/.settle.png", 10)
		var warn := tab.step_box.find_child("TorqueUnsafe", true, false) as Control
		if warn != null:
			scroll.scroll_vertical = int(warn.global_position.y - scroll.get_child(0).global_position.y) - 200
			print("[build] refusal: ", (warn as Notice).summary, " | row ", (warn.get_parent() as Control).size.x, " text ", (warn as Notice).summary_label.size.x)
		await _snap(out_dir + "/build_refusal_%s.png" % tag)
		DirAccess.remove_absolute(out_dir + "/.settle.png")
	print("[build] %s ticks %s" % [tab.summary.text, str(ds.session.frame_document().build_ticks) if ds.session.frame_document() != null else "(no frame drawing)"])
	ds.free()
	DirAccess.remove_absolute(out_dir + "/.capture_charge.json")
	quit()
