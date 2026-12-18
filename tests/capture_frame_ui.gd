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
	# 2. arms tab: the top, then scrolled to the end so every row and the footer line are seen
	ds.open_part_sheet("frame", "arms")
	await _shot(dir + "/2_arms.png")
	var arms := ds.part_sheet.tab("arms")
	if arms != null:
		for k in arms.panels:
			if arms.panels[k].has_method("rendered_text"):
				print(arms.panels[k].rendered_text())
			var sc: ScrollContainer = arms.panels[k]._scroll
			sc.scroll_vertical = 100000
	await _shot(dir + "/2b_arms_end.png")
	ds.part_sheet.close()
	for i in 4:
		await process_frame
	# 3. warnings: the Arms row's page (ItemPageView over SectionRows, the Lab/Field dock's own pair) for THIS design's build.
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
	# 4. the shape tab, then its Details drawer open on the Making tab (tolerances)
	ds.open_part_sheet("frame", "shape")
	await _shot(dir + "/4_shape.png")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var drawer := shape.workbench.numbers
	drawer._toggle.button_pressed = true
	for i in 4:
		await process_frame
	drawer._tabs.current_tab = drawer._tabs.get_tab_idx_from_control(drawer.making)
	await _shot(dir + "/4_making.png")
	print("MAKING: ", drawer.making_lines())
	print("SHAPE: drawn=", FittedFrame.drawn(shape.workbench.editor.document), " flown arm_mm=", b.arm_m * 1000.0, " doc name=", shape.workbench.editor.document.name)
	ds.part_sheet.close()
	# 5. harness room whole, then the Mass sheet beneath it
	ds.open_part_sheet("esc", "harness")
	await _shot(dir + "/5_harness.png")
	var hs := ds.part_sheet.tab("harness").get_node("HarnessScroll") as ScrollContainer
	var sheet_top := (ds.part_sheet.tab("harness").find_child("WeighSheetPanel", true, false) as Control).position.y
	hs.scroll_vertical = int(sheet_top * 1.25) - 560
	await _shot(dir + "/5a_room_end_sheet_start.png")
	hs.scroll_vertical = 100000
	await _shot(dir + "/5b_mass_sheet.png")
	ds.part_sheet.close()
	# 6. the motor's bench (thrust in newtons) and its sheet
	ds.open_part_sheet("motor", "bench")
	for i in 20:
		await process_frame
	var bench = ds.part_sheet.tab("bench").screen
	bench._slider.value = 0.8
	for i in 150:
		await process_frame
	await _shot(dir + "/6_motor_bench_thrust_N.png")
	ds.part_sheet.close()
	# 7. the Motors row's page: thrust curve against throttle, axis in newtons
	var layer2 := CanvasLayer.new()
	layer2.layer = 100
	root.add_child(layer2)
	var bg2 := ColorRect.new()
	bg2.color = Color(0.07, 0.07, 0.08)
	bg2.size = Vector2(size)
	layer2.add_child(bg2)
	var page2 := ItemPageView.new()
	page2.position = Vector2(40, 30)
	page2.size = Vector2(size.x - 80, 800)
	layer2.add_child(page2)
	page2.set_head_visible(true)
	var b2 := ds.session.build(ds._catalog)
	for r in SectionRows.rows(SectionRows.section_of(&"motors"), b2, b2.warnings(), {"frame_document": ds.session.frame_document()}):
		if r["id"] == &"motors":
			page2.show_item(r, SectionRows.page_numbers(&"motors", b2, {"frame_document": ds.session.frame_document()}))
	await _shot(dir + "/7_motors_page.png")
	layer2.queue_free()
	quit()
