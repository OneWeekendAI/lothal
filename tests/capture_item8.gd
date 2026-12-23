extends SceneTree
## Dev tool, not a test: item 7e screen shots in the REAL window (never --headless).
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
	var cls: String = args[2] if args.size() > 2 else "five_inch"
	var wh := String(args[1]).split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(base.get_base_dir())
	PushCases.forget()
	var shell := DesignApp.new()
	root.add_child(shell)
	await _settle(4)
	shell._on_project_action("new")
	shell.class_picker.show_class(cls)
	shell.class_picker.choose()
	await _settle(40)
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "hardware")
	await _settle(30)
	var parts := _find_text(ds.part_sheet, "Each part and its mass")
	if parts != null:
		await _scroll_to(parts)
	root.get_texture().get_image().save_png(base + "_hardware_parts.png")
	var str_head := _find_text(ds.part_sheet, "Screw and standoff strength")
	if str_head != null:
		await _scroll_to(str_head)
	root.get_texture().get_image().save_png(base + "_hardware_checks.png")
	var fd: FastenersDetails = ds.part_sheet.tab("hardware").panels["fasteners"]
	for f in fd.shown_facts():
		print("FACT ", f["label"], " | ", f["value"], " | ", f["tag"])
	ds.part_sheet.show_tab("tests")
	await _settle(30)
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	for r in tab.rows:
		if str(r["id"]).begins_with("hw_"):
			print("ROW ", r["id"], " | ", r["result"], " | ", r.get("margin"), " | ", r["value"])
	var row := _find_text(tab, "Standoff buckling")
	if row != null:
		await _click(row)
		await _settle(10)
		await _scroll_to(row)
	root.get_texture().get_image().save_png(base + "_tests_rows.png")
	quit()
