extends SceneTree
## Item 16 shots: the goals form a new drone opens with, then the frame sheet's goal strip on the Sheet, Tests and Bench tabs, on the
## stock 5" with mass 500 g, payload 100 g, top speed 150 km/h, flight 5 min and a 1 m/s crash set.
## `godot --path . --script res://tests/capture_item16.gd -- <out_dir> <WxH>` (windowed; no export, no open-folder). No project is
## written: the Design Space is built on the class's starting session and the form is opened the way a new drone's start opens it
## (`DesignSpace.open_goals_form`; the New -> class path itself is checked by the "frame goals ui" suite).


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
	ds.pack_charge_path = out_dir + "/.capture_charge.json"   # never the builder's own pack state
	ds.size = Vector2(size)
	root.add_child(ds)
	for i in 10:
		await process_frame
	print("[goals] ds %s, visible %s" % [ds.size, root.get_visible_rect().size])
	ds.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ds.size = root.get_visible_rect().size
	for i in 4:
		await process_frame
	ds.open_goals_form()
	var form := ds.goals_form
	print("[goals] start form up: %s" % [form != null])
	await _snap(out_dir + "/start_form_%s.png" % tag)
	if form != null:
		form.type_in(FrameGoals.AUW, "500")
		form.type_in(FrameGoals.PAYLOAD, "100")
		form.type_in(FrameGoals.TOP_SPEED, "150")
		form.type_in(FrameGoals.FLIGHT, "5")
		form.type_in(FrameGoals.CRASH, "1")
		form.purpose_picker.select(FrameGoals.PURPOSES.find("freestyle") + 1)
		await _snap(out_dir + "/start_form_filled_%s.png" % tag)
		form.save()
	print("[goals] saved %s" % [ds.session.frame_targets()])
	ds.open_part_sheet("frame", "sheet")
	await _snap(out_dir + "/strip_sheet_%s.png" % tag)
	for t in ["tests", "bench", "vibration"]:
		ds.part_sheet.show_tab(t)
		await _snap(out_dir + "/strip_%s_%s.png" % [t, tag])
		print("[goals] %s: %s" % [t, ds.part_sheet.goal_strip.shown().map(func(e: Dictionary) -> String: return str(e["text"]))])
	ds.part_sheet.open_goals()
	await _snap(out_dir + "/edit_form_%s.png" % tag)
	ds.free()
	DirAccess.remove_absolute(out_dir + "/.capture_charge.json")
	quit()
