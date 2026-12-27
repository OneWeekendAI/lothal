extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: item 9 crash screen shots in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_item9b.gd -- <png dir>
## Stock 5in nose hit at 5 m/s: the crush field, the deciding push and its upper bound, the rows; then a typed crush; 20 m/s with and without a typed 8.5 mm crush; then the X8 replace list.
## Synthetic input only; never exports, opens a folder or reveals a file.

func _settle(n := 12) -> void:
	for i in n:
		await process_frame


func _click(node: Control) -> void:
	var p: Vector2 = node.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e)
		await _settle(2)


## Scrolls the nearest ScrollContainer above `node` so the node's top sits near the window's top.
func _scroll_to(node: Control) -> void:
	var n: Node = node.get_parent()
	while n != null and not (n is ScrollContainer):
		n = n.get_parent()
	if n == null:
		return
	var sc := n as ScrollContainer
	sc.scroll_vertical += int(node.get_global_rect().position.y - sc.get_global_rect().position.y - 8.0)
	await _settle(6)


func _find_text(node: Node, part: String) -> Control:
	if (node is Label or node is RichTextLabel) and String(node.text).contains(part) and (node as Control).is_visible_in_tree():
		return node
	for c in node.get_children():
		var f := _find_text(c, part)
		if f != null:
			return f
	return null


func _crash_view(shell: DesignApp, cls: String) -> CrashView:
	shell._on_project_action("new")
	shell.class_picker.show_class(cls)
	shell.class_picker.choose()
	await _settle(40)
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "arms")
	await _settle(30)
	var arms := ds.part_sheet.tab("arms")
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			return (arms.panels[k] as ArmsDetails).crash_view()
	return null


func _shot(path: String) -> void:
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var base: String = args[0]
	var size := Vector2i(1280, 800)
	CaptureScale.apply(root, size)
	PushCases.forget()
	var shell := DesignApp.new()
	root.add_child(shell)
	await _settle(4)
	var cv: CrashView = await _crash_view(shell, "five_inch")
	cv.select_crash(CrashCases.NOSE)
	cv.set_speed(5.0)
	await _settle(10)
	await _scroll_to(cv.picker)
	_shot(base + "/nose5_fields.png")
	var push := _find_text(cv, "Push: ")
	if push != null:
		await _scroll_to(push)
	_shot(base + "/nose5_force_rows.png")
	print("NOSE5 ", cv.answer()["case"]["total_n"], " UPPER ", cv.answer()["case"]["upper_bound_n"], " FIRST ", cv.report()["rows"][0]["part"], " ", cv.report()["rows"][0]["times"])
	cv.crush_box.value_changed.emit(5.0)
	await _settle(10)
	await _scroll_to(cv.picker)
	_shot(base + "/nose5_crush5mm.png")
	cv.reset_crush()
	cv.set_speed(20.0)
	await _settle(10)
	var rh := _find_text(cv, "What to replace")
	if rh != null:
		await _scroll_to(rh)
	_shot(base + "/nose20_replace.png")
	cv.crush_box.value_changed.emit(8.5)
	await _settle(10)
	rh = _find_text(cv, "What to replace")
	if rh != null:
		await _scroll_to(rh)
	_shot(base + "/nose20_d85_replace.png")
	print("NOSE20 d8.5 ", cv.report()["replace"])
	cv.reset_crush()
	PushCases.forget()
	cv = await _crash_view(shell, "heavy_lift_x8")
	cv.select_crash(CrashCases.NOSE)
	cv.set_speed(20.0)
	await _settle(10)
	rh = _find_text(cv, "What to replace")
	if rh != null:
		await _scroll_to(rh)
	_shot(base + "/x8_replace.png")
	print("X8 ", cv.report()["replace"])
	quit()
