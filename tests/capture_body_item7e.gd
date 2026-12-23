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
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	await _settle(40)
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "arms")
	await _settle(20)
	var details: ArmsDetails = ds.part_sheet.tab("arms").panels["arms"]
	var view: PushCasesView = details.push_view()
	view.select_case(PushCases.ONE_ARM)
	await _settle(14)
	await _scroll_to(view.picker)
	await _settle(10)
	print("ARMS ", view.rendered_text().substr(0, 300))
	root.get_texture().get_image().save_png(base + "_onearm_arms.png")
	ds.part_sheet.show_tab("tests")
	await _settle(30)
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	for r in tab.rows:
		if str(r["id"]) in ["push_one_arm", "push_two_arm", "body_twist", "body_bend"]:
			print("ROW ", r["id"], " | ", r["result"], " | ", r.get("margin"), " | ", r["value"], " | ", r.get("limit", ""))
	var one := _find_text(tab, "One arm hits first")
	if one != null:
		await _scroll_to(one)
	root.get_texture().get_image().save_png(base + "_onearm_tests.png")
	var tw := _find_text(tab, "Body twisting")
	if tw != null:
		await _click(tw)
		await _settle(10)
		await _scroll_to(tw)
	root.get_texture().get_image().save_png(base + "_twist_row.png")
	var two := _find_text(tab, "Two arms hit first")
	if two != null:
		await _scroll_to(two)
	root.get_texture().get_image().save_png(base + "_twoarm_row.png")
	quit()
