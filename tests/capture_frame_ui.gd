extends SceneTree
## Dev tool, not a test: photographs LIVE Design Space screens through the production path (real DesignApp,
## New drone, choose a class), one PNG per screen into a directory, and prints the numbers each shows.
##
##   HOME=/tmp/scratch godot --script res://tests/capture_frame_ui.gd -- <out dir> [class id] [WxH]
##
## Needs a real window (never --headless).

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp/frame_ui"
	var class_id: String = args[1] if args.size() > 1 else "five_inch"
	var size := Vector2i(1600, 900)
	if args.size() > 2 and args[2] != "":
		var p := args[2].split("x")
		size = Vector2i(int(p[0]), int(p[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(dir)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(class_id)
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	# 1. goals: pick two goals through the sheet's own chips, then open the identity sheet
	ds.toggle_goal("light", true)
	ds.toggle_goal("freestyle", true)
	for i in 6:
		await process_frame
	ds.toggle_identity()
	await _shot(dir + "/1_goals.png")
	if ds.identity_sheet.visible:
		ds.identity_sheet.hide()
	# 2. arms tab
	ds.open_part_sheet("frame", "arms")
	await _shot(dir + "/2_arms.png")
	var arms := ds.part_sheet.tab("arms")
	if arms != null:
		for k in arms.panels:
			if arms.panels[k].has_method("rendered_text"):
				print(arms.panels[k].rendered_text())
	ds.part_sheet.close()
	for i in 4:
		await process_frame
	# 3. warnings: the Arms row's page (ItemPageView over SectionRows, the Lab/Field dock's own pair) for THIS design's build.
	# The Design Space draws no pin for a characteristic warning, so the page view is the only surface that lists them.
	var b := ds.session.build(ds._catalog)
	var rows := SectionRows.rows(SectionRows.section_of(&"arms"), b, b.warnings(), {"frame_document": ds.session.frame_document()})
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.08)
	bg.size = Vector2(size)
	layer.add_child(bg)
	var page := ItemPageView.new()
	page.position = Vector2(40, 30)
	page.size = Vector2(size.x - 80, 600)
	layer.add_child(page)
	page.set_head_visible(true)
	for r in rows:
		if r["id"] == &"arms":
			page.show_item(r, SectionRows.page_numbers(&"arms", b, {"frame_document": ds.session.frame_document()}))
	await _shot(dir + "/3_warnings.png")
	layer.queue_free()
	# 4. the shape tab (frame strip: cutting cost, mass)
	ds.open_part_sheet("frame", "shape")
	await _shot(dir + "/4_making.png")
	ds.part_sheet.close()
	# 5. mass sheet: the ESC sheet's Harness tab
	ds.open_part_sheet("esc", "harness")
	await _shot(dir + "/5_mass_sheet.png")
	var sheet := ds.part_sheet.tab("harness").find_children("*", "ScrollContainer", true, false)
	for sc in sheet:
		if (sc as Control).get_parent() is WeighSheetPanel:
			(sc as ScrollContainer).scroll_vertical = 100000
	await _shot(dir + "/5b_mass_sheet_end.png")
	ds.part_sheet.close()
	quit()
