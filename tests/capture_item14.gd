extends SceneTree
## Item 14 shots: the Arms editor's "Air around the frame" block under the arm widths, on the stock 5"
## as the five_inch class opens it (top of the block, then scrolled to its notes). `godot --path . --script res://tests/capture_item14.gd -- <out_dir> <WxH>` (windowed; no export, no open-folder).


func _snap(path: String, frames := 70) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(path)


func _settle(controls: FrameControls) -> void:
	await create_timer(FrameControls.AIR_SETTLE_S + 0.3).timeout
	for i in 10:
		await process_frame
	controls.ensure_control_visible(controls._fields["air_block"].get_child(0))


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
	ds.open_part_sheet("frame", "sheet")
	for i in 10:
		await process_frame
	ds.part_sheet.show_tab("shape")
	for i in 10:
		await process_frame
	var wb: FrameWorkbench = (ds.part_sheet.tab("shape") as FrameShapeTab).workbench
	# The stock 5" as the class opens it: no template, no typed widths, and no manual refresh (the block must fill on open).
	await _settle(wb.controls)
	var rep: Dictionary = wb.controls.air_report
	print("[air] flown %s km/h, cost %s min" % [rep.get("flown"), rep.get("cost_min")])
	await _snap(out_dir + "/stock5_%s_air_top.png" % tag)
	wb.controls.ensure_control_visible(wb.controls._fields["air_notes"])
	await _snap(out_dir + "/stock5_%s_air_rows.png" % tag)
	quit()
