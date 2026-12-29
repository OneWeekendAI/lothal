extends SceneTree
## Dev tool, not a test: item 9 crash screen shots in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_body_item7e.gd -- <png base> <WxH>
## Stock 5in: "One arm hits first" on the Arms tab (headline) and its row on the Tests tab; then the Tests tab's "Body twisting" row and the
## two-arm push row.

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


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var base: String = args[0]
	var size := Vector2i(1400, 1000)
	DisplayServer.window_set_size(size)
	root.size = size
	PushCases.forget()
	var shell := DesignApp.new()
	root.add_child(shell)
	await _settle(4)
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	await _settle(40)
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "arms")
	await _settle(30)
	var arms := ds.part_sheet.tab("arms")
	var cv: CrashView = null
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			cv = (arms.panels[k] as ArmsDetails).crash_view()
	cv.select_crash(CrashCases.NOSE)
	cv.set_speed(5.0)
	await _settle(10)
	await _scroll_to(cv.picker)
	cv.picker.show_popup()
	await _settle(8)
	root.get_texture().get_image().save_png(base + "/crash_picker.png")
	cv.picker.get_popup().hide()
	await _settle(6)
	await _scroll_to(cv.picker)
	root.get_texture().get_image().save_png(base + "/nose_5ms.png")
	cv.set_speed(10.0)
	await _settle(10)
	await _scroll_to(cv.picker)
	root.get_texture().get_image().save_png(base + "/nose_10ms.png")
	var rh := _find_text(cv, "What to replace")
	if rh != null:
		await _scroll_to(rh)
	root.get_texture().get_image().save_png(base + "/replace_list.png")
	print("SPEED ", cv.answer()["case"]["speed_ms"])
	quit()
