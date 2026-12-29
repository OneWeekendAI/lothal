extends SceneTree
## Dev tool, not a test: item 7d screen shots in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_body_item7d.gd -- <png base> <WxH> <twist|map|3d|cat>
## twist: stock 5in, "Two arms hit first", the twist row (both bounds). map: its strength map. 3d: the real click on "Show on the 3D frame".
## cat: the first catalogue 5in frame (not the stock drawing) whose flat landing says "Touches first: not known".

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
	var mode: String = args[2]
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
	var stock := String(ds.session.selection.get("frame", ""))
	ds.open_part_sheet("frame", "arms")
	await _settle(20)
	var details: ArmsDetails = ds.part_sheet.tab("arms").panels["arms"]
	var view: PushCasesView = details.push_view()
	if mode == "cat":
		var found := ""
		for p in ds._catalog.list_category("frame"):
			var id := String(p.get("part_id", p.get("id", "")))
			if id == stock or not (id.contains("5in") or id.contains("f5") or id.contains("mk5")):
				continue
			ds.choose("frame", id)
			await _settle(20)
			ds.open_part_sheet("frame", "arms")
			await _settle(20)
			details = ds.part_sheet.tab("arms").panels["arms"]
			view = details.push_view()
			view.select_case(PushCases.LANDING)
			await _settle(10)
			if view.rendered_text().contains("Touches first: not known"):
				found = id
				break
		print("CAT frame ", found, " (stock ", stock, ")")
		await _scroll_to(view.picker)
		await _settle(10)
		root.get_texture().get_image().save_png(base + "_cat_touch.png")
		quit()
		return
	view.select_case(PushCases.TWO_ARM)
	await _settle(10)
	print("STOCK ", stock, " FIRST ", view.map_block.first_break().get("text", "none"))
	print("TWIST ", view._twist.text)
	print("BODY ", view.body_block.note_text() if view.body_block.has_method("note_text") else "")
	if mode == "twist":
		ds.open_part_sheet("frame", "tests")
		await _settle(30)
		var tab := ds.part_sheet.tab("tests") as FrameTestsTab
		var node: Control = tab.row_node("push_two_arm")
		print("TESTS push_two_arm node ", node != null)
		if node != null:
			tab.open_row("push_two_arm")
			await _settle(6)
			var sc := tab.get_node("Scroll") as ScrollContainer
			sc.scroll_vertical = int(node.get_global_rect().position.y - sc.get_global_rect().position.y + sc.scroll_vertical) - 6
			await _settle(10)
			var t := _find_text(node, "Twist tie")
			print("TIE ", t.text if t != null else "NOT IN ROW")
	elif mode == "map":
		await _scroll_to(view.map_block)
	await _settle(10)
	if mode == "3d":
		await _click(view.map_block.show3d_button)
		await _settle(40)
		print("3D on ", ds.strength_colours_on(), " why ", view.map_block._why3d.text if view.map_block._why3d.visible else "", " legend ", ds.strength_legend_text())
	root.get_texture().get_image().save_png(base + "_" + mode + ".png")
	quit()
