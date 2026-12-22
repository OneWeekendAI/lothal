extends SceneTree
## Dev tool, not a test: item 7b screen shots in the REAL window (never --headless).
##   HOME=<scratch> godot --path . --script res://tests/capture_body_item7b.gd -- <png base> <WxH> <map|round>
## map: the Arms tab's strength map under a flat landing, <base>_map.png.  round: a notched frame, then the real click on "Round sharp corners": <base>_before.png, <base>_after.png.

func _settle(n := 12) -> void:
	for i in n:
		await process_frame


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
	if mode == "round":
		var cdoc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
		for i in BodyPlates.body_indices(cdoc):
			var o := AirframeDocument.plate_outline(cdoc.plates[int(i)])
			var box := Rect2(o[0], Vector2.ZERO)
			for q in o:
				box = box.expand(q)
			var rx := box.end.x
			cdoc.plates[int(i)]["outline"] = AirframeDocument.flatten(PackedVector2Array([box.position, Vector2(rx, box.position.y), Vector2(rx, -6), Vector2(rx - 12, -6), Vector2(rx - 12, 6), Vector2(rx, 6), box.end, Vector2(box.position.x, box.end.y)]))
		ds.session.adopt_frame_document(cdoc.to_dictionary(), true, "notch")
		await _settle(30)
	ds.open_part_sheet("frame", "arms")
	await _settle(20)
	var details: ArmsDetails = ds.part_sheet.tab("arms").panels["arms"]
	var view: PushCasesView = details.push_view()
	view.select_case(PushCases.LANDING if mode == "map" else PushCases.FULL)
	await _settle(10)
	print("FIRST ", view.map_block.first_break().get("text", "none"), " canvas ", view.map_block.canvas.size)
	if mode == "map":
		details.scroll_to_control(view.map_block)
		await _settle(10)
		root.get_texture().get_image().save_png(base + "_map.png")
	else:
		details.scroll_to_control(view.body_block)
		await _settle(10)
		root.get_texture().get_image().save_png(base + "_before.png")
		var p: Vector2 = view.body_block.round_button.get_global_rect().get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = p
			e.global_position = p
			e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			root.push_input(e)
			await _settle(2)
		await _settle(30)
		print("AFTER steps ", ds.session._undo.size(), " sharp ", view.body_block.sharp_count(), " note ", view.body_block.note_text())
		details.scroll_to_control(view.body_block)
		await _settle(10)
		root.get_texture().get_image().save_png(base + "_after.png")
	quit()
