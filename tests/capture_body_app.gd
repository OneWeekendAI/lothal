extends SceneTree
## Dev tool, not a test: photographs the body plates (frame work item 7) in the REAL app window. Needs a real window, never --headless.
##   HOME=<scratch> godot --path . --script res://tests/capture_body_app.gd -- <png base> [WxH]
## Shots: <base>_map.png (stock 5in, body plates coloured), <base>_ring.png (a weak spot's ring and name, cropped from the window), <base>_notch_before.png and
## <base>_notch_after.png (a square notch on the bottom plate, then the real "Round sharp corners" button), <base>_tests.png (the Tests tab's flat-landing row, opened).

func _settle(n := 12) -> void:
	for i in n:
		await process_frame


## A crop of the real window around a canvas point (plan mm), enlarged `zoom` times, saved to `path`.
func _crop(canvas: StrengthMapCanvas, mm: Vector2, half: Vector2i, zoom: int, path: String) -> void:
	var img := root.get_texture().get_image()
	var at: Vector2 = root.get_final_transform() * (canvas.get_global_transform_with_canvas() * canvas.to_px(mm))
	var crop := Rect2i(Vector2i(at) - half, half * 2).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var c := img.get_region(crop)
	c.resize(c.get_width() * zoom, c.get_height() * zoom, Image.INTERPOLATE_NEAREST)
	c.save_png(path)
	print("CROP ", path.get_file(), " at ", at, " img ", img.get_size(), " final ", root.get_final_transform(), " rect ", canvas.get_global_rect(), " size ", canvas.size)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var base: String = args[0]
	var wh := String(args[1] if args.size() > 1 else "1600x1000").split("x")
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
	view.select_case(PushCases.FULL)
	await _settle(10)
	var canvas: StrengthMapCanvas = view.map_block.canvas
	var body := view.map_block.body()
	print("PLATES ", body.get("plates", {}))
	print("FIRST ", view.map_block.first_break().get("text", "none"))
	details.scroll_to_control(view.map_block)
	await _settle(10)
	root.get_texture().get_image().save_png(base + "_map.png")
	# A weak spot's ring and name, cropped from the real window around the slot's ring.
	var fb := view.map_block.first_break()
	await _settle(6)
	if str(fb.get("which", "")) == FirstBreak.BODY:
		_crop(canvas, fb["at"] + Vector2(-8, 0), Vector2i(330, 110), 2, base + "_ring.png")
	# A square notch cut into the bottom plate's right edge, taken through the real session edit path.
	var cdoc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
	var bottom := -1
	for i in cdoc.plates.size():
		if str(cdoc.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
			bottom = i
	var o := AirframeDocument.plate_outline(cdoc.plates[bottom])
	var box := Rect2(o[0], Vector2.ZERO)
	for q in o:
		box = box.expand(q)
	var rx := box.end.x
	cdoc.plates[bottom]["outline"] = AirframeDocument.flatten(PackedVector2Array([box.position, Vector2(rx, box.position.y), Vector2(rx, -6), Vector2(rx - 12, -6), Vector2(rx - 12, 6), Vector2(rx, 6), box.end, Vector2(box.position.x, box.end.y)]))
	print("NOTCH adopt ", ds.session.adopt_frame_document(cdoc.to_dictionary(), true, "notch"))
	await _settle(30)
	details = ds.part_sheet.tab("arms").panels["arms"]
	view = details.push_view()
	canvas = view.map_block.canvas
	print("BEFORE sharp ", view.body_block.sharp_count(), " button disabled ", view.body_block.round_button.disabled, " first ", view.map_block.first_break().get("text", ""))
	details.scroll_to_control(view.map_block)
	await _settle(10)
	root.get_texture().get_image().save_png(base + "_notch_before.png")
	_crop(canvas, Vector2(rx - 6, 0), Vector2i(150, 70), 3, base + "_notch_before_zoom.png")
	var depth := ds.session._undo.size()
	# A real left click needs the button on screen: scroll it into view first.
	details.scroll_to_control(view.body_block.round_button)
	await _settle(10)
	print("BUTTON rect ", view.body_block.round_button.get_global_rect(), " visible ", view.body_block.round_button.is_visible_in_tree())
	await TestBodyLive.click(self, view.body_block.round_button)
	await _settle(30)
	print("AFTER undo steps +", ds.session._undo.size() - depth, " sharp ", view.body_block.sharp_count(), " note ", view.body_block.note_text())
	details.scroll_to_control(view.map_block)
	await _settle(10)
	root.get_texture().get_image().save_png(base + "_notch_after.png")
	_crop(canvas, Vector2(rx - 6, 0), Vector2i(150, 70), 3, base + "_notch_after_zoom.png")
	ds.open_part_sheet("frame", "tests")
	await _settle(30)
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	# The flat-landing row (the arm and the body under the same push: what touches first, both bounds).
	var node: Control = tab.row_node("push_landing")
	print("TESTS push_landing node ", node != null)
	if node != null:
		tab.open_row("push_landing")
		await _settle(6)
		var sc := tab.get_node("Scroll") as ScrollContainer
		sc.scroll_vertical = int(node.get_global_rect().position.y - sc.get_global_rect().position.y + sc.scroll_vertical) - 6
		await _settle(10)
	root.get_texture().get_image().save_png(base + "_tests.png")
	quit()
