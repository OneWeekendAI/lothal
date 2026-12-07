extends SceneTree
## Dev tool, not a test: the ESC bench, thrust stand, configurator sheet and guard form on a class.
##   HOME=<scratch> godot --path . --script res://tests/capture_any_motor.gd -- <out_dir> <arms 6|8|class id>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	var id := String(args[1])
	if id.is_valid_int():
		id = String(Ops.run("create_class", OpCtx.for_file("", "user://any_shots", CustomParts.SAVE_PATH, null, false), {"name": "Shot X" + id,
			"arm_count": int(id), "arm_mm": 1100.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4", "motor_mount": "50x50", "mass_g": 5200.0}).get("class_id", ""))
	var session := DesignSession.default_for_class(id)
	var ds := DesignSpace.new(session, PartsCatalog.load_with_custom(CustomParts.SAVE_PATH))
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	ds.size = Vector2(1280, 800)
	root.add_child(ds)
	for i in 30:
		await process_frame
	for shot in [["esc", "bench"], ["motor", "bench"], ["flight_controller", "configsheet"]]:
		print(shot, ds.open_part_sheet(shot[0], shot[1]))
		for i in 20:
			await process_frame
		var tab: Control = ds.part_sheet.tab(shot[1]) if ds.part_sheet != null else null
		if tab is BenchTab and (tab as BenchTab).screen.has_method("start_sweep"):
			(tab as BenchTab).screen.call("start_sweep")
		for i in 240:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [args[0], args[1], shot[0], shot[1]])
		if ds.part_sheet != null:
			ds.part_sheet.close()
		await process_frame
	var form := CustomGuardDialog.new(ds.bench_build())
	ds.add_child(form)
	form.popup_centered()
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s_guard.png" % [args[0], args[1]])
	quit()
