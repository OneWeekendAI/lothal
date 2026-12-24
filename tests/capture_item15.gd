extends SceneTree
## Item 15 shots: the Weight saver block in the frame editor, on the stock 5" (one Fail row, its cut previewed) and on a generated quad
## at threshold 0.3 (Fail and Look rows). `godot --path . --script res://tests/capture_item15.gd -- <out_dir> <WxH>` (windowed; no export, no open-folder).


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
	var block := wb.weight_saver
	block.find_now()
	for i in 5:
		await process_frame
	if not block.shown.is_empty():
		block.set_preview(int(block.shown[0]["id"]))
	await _snap(out_dir + "/stock5_%s_preview.png" % tag)
	wb.weight_saver_scroll.scroll_vertical = int(block.rows[0]["card"].position.y + block._list.position.y - 8)
	await _snap(out_dir + "/stock5_%s_row.png" % tag, 5)
	print("[item15] stock rows %d preview %d status %s" % [block.rows.size(), wb.editor.preview_cuts.size(), block._status.text])
	# A generated quad at 0.3.
	PushCases.forget()
	var quad := FrameLayouts.build("quad_x", {})
	wb.reopen_from_design(quad, "")
	for i in 5:
		await process_frame
	block.set_threshold(0.3)
	block.find_now()
	for i in 5:
		await process_frame
	if block.shown.size() > 1:
		block.set_preview(int(block.shown[1]["id"]))
	await _snap(out_dir + "/quad_%s_top.png" % tag, 5)
	wb.weight_saver_scroll.scroll_vertical = int(block.rows[0]["card"].position.y + block._list.position.y - 8)
	await _snap(out_dir + "/quad_%s_list.png" % tag, 5)
	wb.weight_saver_scroll.scroll_vertical = int(block.rows[1]["card"].position.y + block._list.position.y - 8)
	await _snap(out_dir + "/quad_%s_look.png" % tag, 5)
	print("[item15] quad rows %d" % block.rows.size())
	quit()
