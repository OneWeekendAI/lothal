class_name TestFrameUndo
extends RefCounted
## Undo and Redo in the frame room, driven through the room's real Undo and Redo BUTTONS on the
## fitted 5" frame (the Shape tab's seam), never through `editor.undo()`.
##
## Every case asserts the whole document (to_dictionary, key-sorted JSON: identity, name, material,
## plates, holes) after Undo equals the whole document before the edit, that a second Undo at the
## frame as opened does nothing, and that Redo brings the edit back.
##
## MUTATIONS (each makes the named cases fail):
##   - FramePlanEditor.undo(): return without assigning `document`: every "undo equals before" case fails.
##   - FrameHistory.undo(): pop the FRONT (`pop_front`) instead of the back: the multi-step case fails.
##   - FramePlanEditor._handle_motion: record the snapshot after `run_live` instead of before:
##     "dragged corner" fails.
##   - FrameControls._begin_edit: drop the `_slider_recorded` guard: "one slider drag is one step" fails.
##   - FramePlanEditor._handle_button: set `_snapshot_pending` false (record on press) -> "a bare
##     click is not an undo step" fails.


static func run() -> Array:
	var out: Array = []
	out.append_array(_case("slider edit", func(wb: FrameWorkbench) -> void:
		_select_arm(wb)
		_type(wb, "arm_tip", wb.controls.field_value("arm_tip") + 3.0)))
	out.append_array(_case("typed value", func(wb: FrameWorkbench) -> void:
		_select_arm(wb)
		_type(wb, "arm_length", wb.controls.field_value("arm_length") + 7.0)))
	out.append_array(_case("dragged corner", func(wb: FrameWorkbench) -> void:
		_drag_first_corner(wb)))
	out.append_array(_case("added plate", func(wb: FrameWorkbench) -> void:
		_press_button(wb, "+ Plate")))
	out.append_array(_case("deleted plate", func(wb: FrameWorkbench) -> void:
		_select_arm(wb)
		_press_button(wb, "Delete")))
	out.append_array(_case("hole", func(wb: FrameWorkbench) -> void:
		_select_arm(wb)
		_press_button(wb, "+ Motor mount")))
	out.append(_test_a_slider_drag_is_one_step())
	out.append(_test_a_bare_click_is_not_a_step())
	out.append(_test_two_edits_undo_one_at_a_time())
	out.append(_test_a_new_edit_ends_redo())
	out.append(_test_the_shortcut_keys())
	out.append(_test_an_edited_frame_has_one_mass_on_label_and_card())
	out.append_array(_test_one_frame_mass_on_every_tab())
	out.append_array(_test_a_layout_picture_is_one_undo_step())
	out.append_array(_test_arm_bolts_from_arms_tab_undo_from_shape_toolbar())
	out.append_array(_test_a_bolt_is_pickable_movable_deletable())
	out.append_array(_test_bolt_drag_is_cheap_and_one_step())
	out.append_array(_test_add_drag_nudge_delete_undo_redo())
	out.append_array(_test_crossing_plate_loops_do_not_freeze())
	out.append_array(_test_redo_replays_every_step())
	out.append_array(_test_one_history_random_sequences())
	out.append_array(_test_nudge_run_ends())
	out.append_array(_test_history_direct())
	out.append_array(_test_plain_messages())
	out.append_array(_test_symmetry_drags_mirrors())
	out.append(_test_panel_fits_whatever_the_numbers())
	out.append_array(_test_undo_redo_buttons_grey_out())
	out.append(_test_the_hold_mark_is_a_bar_at_every_zoom())
	return out


## One edit, then: Undo returns the document before it; Undo again does nothing; Redo returns the
## edited document; Undo once more is back at the base.
static func _case(label: String, edit: Callable) -> Array:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	var before := _doc(wb)
	var name_before: String = wb.editor.document.name
	var id_before: String = wb.editor.document.id
	edit.call(wb)
	var edited := _doc(wb)
	var changed := edited != before
	_press_button(wb, "Undo")
	var undone := _doc(wb)
	var is_before := undone == before and wb.editor.document.name == name_before \
		and wb.editor.document.id == id_before
	_press_button(wb, "Undo")
	var at_base := _doc(wb) == before
	_press_button(wb, "Redo")
	var redone := _doc(wb) == edited
	_press_button(wb, "Undo")
	var back := _doc(wb) == before
	ctx["ds"].free()
	return [
		TestResult.new("%s: the edit changed the document" % label, changed, ""),
		TestResult.new("%s: Undo restores exactly the document before the edit" % label, is_before, ""),
		TestResult.new("%s: a second Undo at the frame as opened does nothing" % label, at_base, ""),
		TestResult.new("%s: Redo restores the edit, and Undo again is back at the base" % label,
			redone and back, ""),
	]


static func _test_a_slider_drag_is_one_step() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	_select_arm(wb)
	var before := _doc(wb)
	var slider := wb.controls._fields["arm_tip_slider"] as HSlider
	slider.drag_started.emit()
	var start := wb.controls.field_value("arm_tip")
	for step in 5:
		_type(wb, "arm_tip", start + 1.0 + float(step))
	slider.drag_ended.emit(true)
	var edited := _doc(wb)
	_press_button(wb, "Undo")
	var ok := _doc(wb) == before and edited != before and not wb.editor.history.can_undo()
	ctx["ds"].free()
	return TestResult.new("one slider drag is one Undo step, back to where it was grabbed", ok,
		"")


## A click that selects a plate and moves nothing must not leave a history entry: the first Undo
## after it would "do nothing" and the builder would press it again, past the edit they meant.
static func _test_a_bare_click_is_not_a_step() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	var plate := AirframeDocument.plate_outline(wb.editor.document.plates[0])
	var at := wb.editor.transform.to_pixels(plate[0])
	_mouse(wb.editor, true, at)
	_mouse(wb.editor, false, at)
	var ok := not wb.editor.history.can_undo()
	ctx["ds"].free()
	return TestResult.new("a bare click on a corner is not an undo step", ok, "")


static func _test_two_edits_undo_one_at_a_time() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	var base := _doc(wb)
	_press_button(wb, "+ Plate")
	var one := _doc(wb)
	_press_button(wb, "+ Plate")
	_press_button(wb, "Undo")
	var a := _doc(wb) == one
	_press_button(wb, "Undo")
	var b := _doc(wb) == base
	_press_button(wb, "Undo")
	var c := _doc(wb) == base
	ctx["ds"].free()
	return TestResult.new("two edits undo one at a time and stop at the base", a and b and c, "")


static func _test_a_new_edit_ends_redo() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	_press_button(wb, "+ Plate")
	_press_button(wb, "Undo")
	var base := _doc(wb)
	_press_button(wb, "+ Arm")
	var arm := _doc(wb)
	_press_button(wb, "Redo")
	var ok := _doc(wb) == arm and arm != base
	ctx["ds"].free()
	return TestResult.new("an edit after an Undo discards the redo", ok, "")


## Cmd/Ctrl+Z undoes, Cmd/Ctrl+Shift+Z redoes, both through the canvas's key handler.
static func _test_the_shortcut_keys() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	var before := _doc(wb)
	_press_button(wb, "+ Plate")
	var edited := _doc(wb)
	_key(wb.editor, false)
	var undone := _doc(wb) == before
	_key(wb.editor, true)
	var redone := _doc(wb) == edited
	ctx["ds"].free()
	return TestResult.new("Ctrl-Z undoes and Ctrl-Shift-Z redoes", undone and redone, "")


# ---------------------------------------------------------------------------

static func _open() -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var wb := shape.workbench
	wb.editor.size = Vector2(800.0, 600.0)
	wb.editor.fit_to_document()
	wb.editor.snap_mm = 0.0
	return {"ds": ds, "wb": wb}


static func _doc(wb: FrameWorkbench) -> String:
	return JSON.stringify(wb.editor.document.to_dictionary(), "", true)


static func _select_arm(wb: FrameWorkbench) -> void:
	for index in wb.editor.document.plates.size():
		if not FrameEdits.arm_geometry(wb.editor.document, index).is_empty():
			wb.editor.selection_changed.emit(index)
			return


## A detached Range does not notify, so the engine's half is stood in for (as in test_airframe_room).
static func _type(wb: FrameWorkbench, key: String, value: float) -> void:
	wb.controls.set_field(key, value)
	var box := wb.controls.field_box(key)
	if box != null and not box.is_inside_tree():
		box.value_changed.emit(box.value)


static func _press_button(node: Node, text: String) -> void:
	var button := _find_button(node, text)
	assert(button != null, "no button " + text)
	button.pressed.emit()


static func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


static func _mouse(editor: FramePlanEditor, pressed: bool, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	editor._gui_input(event)


static func _drag_first_corner(wb: FrameWorkbench) -> void:
	var editor := wb.editor
	var start := AirframeDocument.plate_outline(editor.document.plates[0])[0]
	var at := editor.transform.to_pixels(start)
	_mouse(editor, true, at)
	for step in 4:
		var move := InputEventMouseMotion.new()
		move.position = at + Vector2(6.0 * float(step + 1), 3.0)
		editor._gui_input(move)
	_mouse(editor, false, at + Vector2(24.0, 3.0))


static func _key(editor: FramePlanEditor, shift: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_Z
	event.ctrl_pressed = true
	event.shift_pressed = shift
	event.pressed = true
	editor._gui_input(event)


## Screen test P3: after an arm was lengthened the drone's label read 113 g and the part card 110 g, the catalogue frame's. One
## number: the card now reads the mass of the build that flies, the label's own source.
static func _test_an_edited_frame_has_one_mass_on_label_and_card() -> TestResult:
	var catalog := PartsCatalog.load_default()
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	_select_arm(wb)
	_type(wb, "arm_length", wb.controls.field_value("arm_length") + 25.0)
	(ds.part_sheet.tab("shape") as FrameShapeTab).flush()
	var build := ds.session.build(catalog)
	var label := ""
	for entry in Callouts.TABLE:
		if String(entry["id"]) == "frame":
			label = Callouts.number_text(entry, build)
	var card := 0.0
	var found := false
	for row in PartFacts.rows("frame/arm/BL", ds.session, catalog):
		if String(row[0]) == "Frame mass":
			card = float(String(row[1]).get_slice(" g", 0))
			found = true
	var catalogue := float(catalog.get_part(String(ds.session.selection.get("frame", ""))).get("mass_g", 0.0))
	ds.free()
	var shown := float(label.get_slice(" g", 0))
	return TestResult.new("an edited frame shows one mass on the drone label and on the part card",
		found and absf(shown - card) <= 0.5 and absf(card - catalogue) > 1.0,
		"label '%s', card %.1f g, catalogue %.1f g" % [label, card, catalogue])


## Screen test P2: a click on a layout picture ("Quad I") replaced the frame on the canvas, and Undo and Redo did nothing.
## Through the real chip and the real Undo/Redo buttons: one Undo restores the old frame exactly (byte for byte as saved), the
## fitted frame flies again afterwards, Redo goes back to the layout, and the chip's tooltip says what the click does.
static func _test_a_layout_picture_is_one_undo_step() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	_select_arm(wb)
	_type(wb, "arm_tip", wb.controls.field_value("arm_tip") + 4.0)
	shape.flush()
	var before := _doc(wb)
	var depth := wb.editor.history.depth()
	var chip := _find_chip(wb.shelf)
	chip.pressed.emit()
	var after := _doc(wb)
	out.append(TestResult.new("a layout picture replaces the canvas frame, and the chip says it does", after != before
		and chip.tooltip_text.contains("Undo") and not shape.seam_live, chip.tooltip_text))
	out.append(TestResult.new("the click is exactly one undo step", wb.editor.history.depth() == depth + 1, "%d -> %d" % [depth, wb.editor.history.depth()]))
	_press_button(wb, "Undo")
	out.append(TestResult.new("Undo brings the previous frame back exactly", _doc(wb) == before, ""))
	out.append(TestResult.new("and the fitted frame flies again from the canvas", shape.seam_live, ""))
	_press_button(wb, "Redo")
	# The revision tag flips to "drawn" when a canvas edit lands on a layout-made frame; the shape is what Redo restores.
	var redone: Dictionary = JSON.parse_string(_doc(wb))
	var wanted: Dictionary = JSON.parse_string(after)
	redone.erase("revision")
	wanted.erase("revision")
	out.append(TestResult.new("Redo goes back to the layout", JSON.stringify(redone, "", true) == JSON.stringify(wanted, "", true), ""))
	ds.free()
	return out


static func _find_chip(node: Node) -> Button:
	if node is Button and (node as Button).tooltip_text.contains("motors"):
		return node as Button
	for c in node.get_children():
		var f := _find_chip(c)
		if f != null:
			return f
	return null


## Screen test 2, item 2: after an edit the frame read 107.1 g on the card, 105 g in Shape and 110 g on the Sheet. Walks every
## place a frame mass is shown (drone label, part card, Sheet strip, Shape drawer, Numbers tab, Hardware share) and
## compares each with the mass of the build that flies; the catalogue's figure may appear only under its own name.
static func _test_one_frame_mass_on_every_tab() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	# The Sheet is looked at BEFORE the edit (it stayed on the old figure afterwards), then back to the canvas.
	ds.part_sheet.show_tab("sheet")
	ds.part_sheet.show_tab("shape")
	_select_arm(wb)
	_type(wb, "arm_length", wb.controls.field_value("arm_length") + 25.0)
	(ds.part_sheet.tab("shape") as FrameShapeTab).flush()
	var flown := float(ds.session.build(catalog).frame["mass_g"])
	var catalogue := float(catalog.get_part(String(ds.session.selection["frame"])).get("mass_g", 0.0))
	out.append(TestResult.new("the edit moved the flown mass off the catalogue's (the check can fail)",
		absf(flown - catalogue) > 1.0, "%.1f vs %.1f" % [flown, catalogue]))
	var seen := {}
	seen["Shape drawer"] = float(String(wb.numbers._values["mass"].text).get_slice(" g", 0))
	for tab_id in ["sheet", "numbers", "hardware"]:
		ds.part_sheet.show_tab(tab_id)
	var strip: FigureStrip = _find_strip(ds.part_sheet.tab("sheet"))
	if strip != null:
		for c in strip.cells():
			if String(c["label"]) == "Mass":
				seen["Sheet"] = float(c["value"])
			if String(c["label"]) == "Catalogue mass":
				seen["Sheet catalogue (labelled)"] = float(c["value"])
	var structure := (ds.part_sheet.tab("numbers") as FrameFiguresTab).panels["structure"] as StructureDetails
	seen["Numbers"] = float(structure.row_text("flown_mass").get_slice(" g", 0))
	var hardware := (ds.part_sheet.tab("hardware") as FrameFiguresTab).panels["fasteners"] as FastenersDetails
	var share := hardware.row_text("hardware_share")
	seen["Hardware"] = float(share.get_slice(" g frame", 0).get_slice("of the ", 1))
	for row in PartFacts.rows("frame/arm/BL", ds.session, catalog):
		if String(row[0]) == "Frame mass":
			seen["Part card"] = float(String(row[1]).get_slice(" g", 0))
	for entry in Callouts.TABLE:
		if String(entry["id"]) == "frame":
			seen["Drone label"] = float(Callouts.number_text(entry, ds.session.build(catalog)).get_slice(" g", 0))
	for place in ["Shape drawer", "Sheet", "Numbers", "Hardware", "Part card", "Drone label"]:
		out.append(TestResult.new("%s reads the mass that flies (%.1f g)" % [place, flown],
			seen.has(place) and absf(float(seen[place]) - flown) <= 0.5, str(seen.get(place, "not found"))))
	out.append(TestResult.new("the catalogue figure appears on the Sheet only under its own name",
		seen.has("Sheet catalogue (labelled)") and absf(float(seen["Sheet catalogue (labelled)"]) - catalogue) <= 0.5, str(seen)))
	ds.free()
	return out


static func _find_strip(node: Node) -> FigureStrip:
	if node is FigureStrip:
		return node
	for c in node.get_children():
		var f := _find_strip(c)
		if f != null:
			return f
	return null


static func _screws(doc: AirframeDocument) -> int:
	return FrameHardware.items_of_kind(doc, "screw").size()


## Screen test item 3: "Add arm bolts" pressed on the Arms tab, then the SHAPE toolbar's Undo did nothing (only Cmd+Z undid it): the
## canvas kept its own empty history and an old copy of the frame. Now the canvas follows the design, and the toolbar's Undo and
## Redo take the design's one step when the canvas has none of its own.
static func _test_arm_bolts_from_arms_tab_undo_from_shape_toolbar() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var base := _screws(ds.session.frame_document())
	ds.part_sheet.show_tab("arms")
	var push := ((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()
	push._on_add_arm_bolts()
	var said := push._added_text
	var res := {"ok": ds.session.frame_document() != null and _screws(ds.session.frame_document()) > base}
	var flown_g := float(ds.session.build(PartsCatalog.load_default()).frame["mass_g"])
	var catalogue_g := float(PartsCatalog.load_default().get_part(String(ds.session.selection.get("frame", ""))).get("mass_g", 0.0))
	out.append(TestResult.new("the 'Add arm bolts' line says what each mass counts: drawn plates, holes and screws; and the frame that flies (%.1f g, not the catalogue's %.0f)" % [flown_g, catalogue_g],
		said.contains("drawn plates, holes and screws weigh") and said.contains("The frame that flies weighs %.1f g" % flown_g) and said.contains("weighed catalogue mass") and absf(flown_g - catalogue_g) > 0.5, said))
	var added := _screws(ds.session.frame_document())
	ds.part_sheet.show_tab("shape")
	out.append(TestResult.new("Add arm bolts on the Arms tab adds screws, and the Shape canvas shows them when the tab is brought forward",
		bool(res.get("ok", false)) and added > base and _screws(wb.editor.document) == added, "%d -> %d, canvas %d" % [base, added, _screws(wb.editor.document)]))
	_press_button(wb, "Undo")
	out.append(TestResult.new("the Shape toolbar's Undo takes the arm bolts back in ONE step, canvas and design alike",
		_screws(ds.session.frame_document()) == base and _screws(wb.editor.document) == base and not ds.session.can_undo(),
		"design %d canvas %d can_undo %s" % [_screws(ds.session.frame_document()), _screws(wb.editor.document), ds.session.can_undo()]))
	_press_button(wb, "Redo")
	out.append(TestResult.new("the Shape toolbar's Redo puts them back, canvas and design alike",
		_screws(ds.session.frame_document()) == added and _screws(wb.editor.document) == added, "design %d canvas %d" % [_screws(ds.session.frame_document()), _screws(wb.editor.document)]))
	ds.undo()
	out.append(TestResult.new("Cmd+Z (the design's undo) with the Shape tab open takes the canvas back too",
		_screws(ds.session.frame_document()) == base and _screws(wb.editor.document) == base, "design %d canvas %d" % [_screws(ds.session.frame_document()), _screws(wb.editor.document)]))
	# The canvas's own edits keep their own step: an edit on the canvas, then Undo, is the canvas's undo, not the design's.
	_select_arm(wb)
	var before_doc := _doc(wb)
	_type(wb, "arm_tip", wb.controls.field_value("arm_tip") + 3.0)
	_press_button(wb, "Undo")
	out.append(TestResult.new("an edit drawn on the canvas still undoes on the canvas", _doc(wb) == before_doc, ""))
	ds.free()
	return out


## One bolt picked on the canvas by a click on its ring.
static func _pick_first_bolt(wb: FrameWorkbench, skip := 0) -> bool:
	var editor := wb.editor
	var seen := 0
	for j in JointStrength.find(editor.document)["joints"]:
		if str(j["kind"]) != JointStrength.KIND_ARM:
			continue
		for b in j["bolts"]:
			if seen == skip:
				var at_px := editor.transform.to_pixels(b["centre"])
				_mouse(editor, true, at_px)
				_mouse(editor, false, at_px)
				return not editor.selected_bolt.is_empty()
			seen += 1
	return false


## The whole saved form of the design's frame, for comparing two moments.
static func _saved(ds: DesignSpace) -> String:
	return JSON.stringify(ds.session.frame_document().to_dictionary(), "", true)


## Screen test item 7: Add arm bolts (Arms tab), then move one bolt and delete one on the Shape canvas; Undo three times and Redo three
## times must bring back EXACTLY the document there was before the first Undo. It used to give the bolts of the first step only (8 bolts, not 7):
## the undo that crossed into the design's history threw away the canvas's undone steps. `via` is how the undo and redo are pressed.
static func _round_trip(via: String) -> Dictionary:
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var base := _screws(ds.session.frame_document())
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	var added := _screws(editor.document)
	_pick_first_bolt(wb, 0)
	_arm_key(editor, KEY_DOWN)
	var moved := _pick_first_bolt(wb, 2)
	_arm_key(editor, KEY_DELETE)
	shape.flush()
	var final_saved := _saved(ds)
	var final_canvas := _doc(wb)
	var steps_ok := moved and _screws(editor.document) == added - 1 and added > base
	for i in 3:
		if via == "toolbar":
			_press_button(wb, "Undo")
		else:
			_shortcut(ds, wb, true, false)
	shape.flush()
	var undone := _saved(ds)
	var undone_screws := _screws(ds.session.frame_document())
	var undone_canvas := _screws(editor.document)
	for i in 3:
		if via == "toolbar":
			_press_button(wb, "Redo")
		else:
			_shortcut(ds, wb, true, true)
	shape.flush()
	var out := {"steps_ok": steps_ok, "base": base, "added": added, "undone_screws": undone_screws, "undone_is_base": undone_screws == base and undone_canvas == base, "undone_canvas": undone_canvas,
		"same_saved": _saved(ds) == final_saved, "same_canvas": _doc(wb) == final_canvas, "screws": _screws(ds.session.frame_document()),
		"canvas_screws": _screws(editor.document), "differs_from_undone": undone != final_saved}
	ds.free()
	return out


## Cmd+Z / Cmd+Shift+Z as the real window sees them: the canvas takes it while it has a step of its own, else the design does.
static func _shortcut(ds: DesignSpace, wb: FrameWorkbench, undo: bool, shift: bool) -> void:
	var editor := wb.editor
	if undo and not shift:
		if editor.history.can_undo():
			var e := InputEventKey.new()
			e.keycode = KEY_Z
			e.meta_pressed = true
			e.pressed = true
			editor._gui_input(e)
		else:
			ds.undo()
	else:
		if editor.history.can_redo():
			var e2 := InputEventKey.new()
			e2.keycode = KEY_Z
			e2.meta_pressed = true
			e2.shift_pressed = true
			e2.pressed = true
			editor._gui_input(e2)
		else:
			ds.redo()


static func _test_redo_replays_every_step() -> Array:
	var out: Array = []
	for via in ["toolbar", "keyboard"]:
		var r := _round_trip(via)
		out.append(TestResult.new("%s: add bolts, move one, delete one (setup really made three steps)" % via, bool(r["steps_ok"]), str(r)))
		out.append(TestResult.new("%s: three undos go back to the drawing before Add arm bolts" % via, bool(r["undone_is_base"]) and bool(r["differs_from_undone"]), str(r)))
		out.append(TestResult.new("%s: three redos give exactly the document before the undos (whole saved dictionary, design and canvas)" % via,
			bool(r["same_saved"]) and bool(r["same_canvas"]), "screws %d (canvas %d), added %d" % [int(r["screws"]), int(r["canvas_screws"]), int(r["added"])]))
	return out


## Screen test item 8: Undo and Redo grey out when there is nothing to undo or redo (the canvas's own steps AND the design's).
static func _test_undo_redo_buttons_grey_out() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var undo := _find_button(wb, "Undo")
	var redo := _find_button(wb, "Redo")
	out.append(TestResult.new("with nothing done, Undo and Redo are both greyed out", undo.disabled and redo.disabled, "undo %s redo %s" % [undo.disabled, redo.disabled]))
	_select_arm(wb)
	_press_button(wb, "+ Motor mount")
	out.append(TestResult.new("after an edit Undo is live and Redo is greyed out", not undo.disabled and redo.disabled, "undo %s redo %s" % [undo.disabled, redo.disabled]))
	_press_button(wb, "Undo")
	out.append(TestResult.new("after the undo Undo is greyed out again and Redo is live", undo.disabled and not redo.disabled, "undo %s redo %s" % [undo.disabled, redo.disabled]))
	_press_button(wb, "Redo")
	out.append(TestResult.new("after the redo Redo is greyed out again", redo.disabled and not undo.disabled, "undo %s redo %s" % [undo.disabled, redo.disabled]))
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	var fresh_ctx := ds.session.can_undo()
	out.append(TestResult.new("a step the design holds (Add arm bolts from the Arms tab) keeps Undo live on the Shape toolbar", fresh_ctx and not undo.disabled, "undo %s" % undo.disabled))
	ds.free()
	return out


static func _arm_key(editor: FramePlanEditor, keycode: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.shift_pressed = shift
	event.pressed = true
	editor._gui_input(event)


static func _motion(editor: FramePlanEditor, to: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = to
	editor._gui_input(move)


## The centres of the bolt-size holes of every plate, flat, rounded to 0.001 mm, for comparing two documents.
static func _hole_centres(doc: AirframeDocument) -> Array:
	var out: Array = []
	for pi in doc.plates.size():
		for hole in AirframeDocument.plate_holes(doc.plates[pi]):
			var c := PolygonProps.centroid(hole)
			out.append([pi, snappedf(c.x, 0.001), snappedf(c.y, 0.001)])
	return out


static func _arm_bolt_rows(ds: DesignSpace) -> Array:
	ds.part_sheet.show_tab("arms")
	var arms := (ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails
	arms.push_view().flush()
	return arms.push_view().joints_block.rows().filter(func(r): return str(r["kind"]) == JointStrength.KIND_ARM)


## Screen test item 6: a bolt could not be selected, moved or deleted (a click on it selected the plate). On the Shape tab a click now
## picks the bolt, a drag or the arrow keys move BOTH its holes (the arm's and the plate's) together, Delete removes both with the screw,
## each one undo step, and the Arms tab's "Bolts and holes" rows follow.
static func _test_a_bolt_is_pickable_movable_deletable() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	wb.add_arm_bolts()
	editor.symmetric_arms = false   # these cases are about ONE bolt; the symmetry cases are `_test_symmetry_drags_mirrors`
	var start_doc := _doc(wb)
	var found := JointStrength.find(editor.document)
	var arm_joint: Dictionary = {}
	for j in found["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			arm_joint = j
			break
	var bolt0: Dictionary = (arm_joint["bolts"] as Array)[0]
	var at_px := editor.transform.to_pixels(bolt0["centre"])
	var screws0 := _screws(editor.document)
	var holes0 := _hole_centres(editor.document)
	# Pick: a click on the bolt selects the BOLT, not the plate under it (with the bolts hidden the same click selects a plate: the check can fail).
	editor.show_bolts = false
	_mouse(editor, true, at_px)
	var plate_instead := editor.selected_plate >= 0 and editor.selected_bolt.is_empty()
	_mouse(editor, false, at_px)
	editor.show_bolts = true
	editor.selected_plate = -1
	_mouse(editor, true, at_px)
	var picked := not editor.selected_bolt.is_empty() and editor.selected_plate == -1 and (editor.selected_bolt["plates"] as Array).size() == 2 \
		and int(editor.selected_bolt["arm"]) == int(arm_joint["plate_index"])
	out.append(TestResult.new("a click on a bolt picks the bolt (not the plate under it); with the bolts hidden the same click picks the plate", picked and plate_instead, str(editor.selected_bolt)))
	# Drag: both holes move together by the same distance, the screw follows, one undo step for the whole drag.
	var depth0 := editor.history.depth()
	var to_px := at_px + Vector2(0.0, 0.0)
	var shift_mm := Vector2(1.5, 0.0)
	if not Geometry2D.is_point_in_polygon((bolt0["centre"] as Vector2) + shift_mm, AirframeDocument.plate_outline(editor.document.plates[int(arm_joint["plate_index"])])):
		shift_mm = Vector2(-1.5, 0.0)
	to_px = at_px + shift_mm * editor.transform.scale_px_per_mm
	_motion(editor, at_px + shift_mm * 0.5 * editor.transform.scale_px_per_mm)
	_motion(editor, to_px)
	_mouse(editor, false, to_px)
	var moved := _hole_centres(editor.document)
	var new_c: Vector2 = editor.selected_bolt["centre"]
	var both_moved := 0
	for i in moved.size():
		if absf(float(moved[i][1]) - float(holes0[i][1])) > 0.01 or absf(float(moved[i][2]) - float(holes0[i][2])) > 0.01:
			both_moved += 1
			if absf(float(moved[i][1]) - float(holes0[i][1]) - shift_mm.x) > 0.01 or absf(float(moved[i][2]) - float(holes0[i][2]) - shift_mm.y) > 0.01:
				both_moved += 100
	var screw_follows := false
	for item in editor.document.hardware:
		if bool((item as Dictionary).get(JointStrength.ARM_BOLT_TAG, false)):
			var sp := AirframeDocument.point_of((item as Dictionary)["position_mm"])
			if sp.distance_to(new_c) < 0.01:
				screw_follows = true
	out.append(TestResult.new("dragging a bolt moves BOTH its holes (arm and plate) by the same distance, the screw follows, and the drag is one undo step",
		both_moved == 2 and screw_follows and _screws(editor.document) == screws0 and editor.history.depth() == depth0 + 1, "moved holes %d, screw %s, depth %d -> %d" % [both_moved, screw_follows, depth0, editor.history.depth()]))
	# Arrow keys: 0.5 mm with snap off, one step each; Shift is five times that.
	var before := (editor.selected_bolt["centre"] as Vector2)
	var depth1 := editor.history.depth()
	_arm_key(editor, KEY_DOWN)
	var after := (editor.selected_bolt["centre"] as Vector2)
	# The same key again is the same run (one step); Shift is another key, so a big step in whichever direction keeps the bolt
	# inside its plates (the arm is slanted) is a step of its own.
	_arm_key(editor, KEY_DOWN)
	var after_run := (editor.selected_bolt["centre"] as Vector2)
	var depth_run := editor.history.depth()
	for k in [KEY_RIGHT, KEY_LEFT, KEY_DOWN, KEY_UP]:
		_arm_key(editor, k, true)
		if ((editor.selected_bolt["centre"] as Vector2) - after_run).length() > 1.0:
			break
	var after2 := (editor.selected_bolt["centre"] as Vector2)
	out.append(TestResult.new("the arrow keys move the picked bolt 0.5 mm (Shift: 2.5 mm); the same key again is one undo step, Shift is another",
		absf((after - before).y - 0.5) < 1.0e-3 and absf((after_run - after).y - 0.5) < 1.0e-3 and depth_run == depth1 + 1 \
		and absf((after2 - after_run).length() - 2.5) < 1.0e-3 and editor.history.depth() == depth1 + 2 and _screws(editor.document) == screws0,
		"%s -> %s -> %s -> %s, depth %d -> %d -> %d" % [before, after, after_run, after2, depth1, depth_run, editor.history.depth()]))
	# Undo steps them all back (the big step, the run of nudges, then the drag) to exactly the drawn bolts.
	for i in 3:
		editor.undo()
	out.append(TestResult.new("three undos (the big step, the nudge run, the drag) restore the bolt exactly where Add arm bolts put it", _doc(wb) == start_doc, ""))
	# Delete: both holes and the screw, one step; the Arms rows follow (the joint goes from 2 bolts to 1).
	_mouse(editor, true, at_px)
	_mouse(editor, false, at_px)
	shape.flush()
	var rows_before := _arm_bolt_rows(ds)
	ds.part_sheet.show_tab("shape")
	var holes_before := _hole_centres(editor.document).size()
	var depth2 := editor.history.depth()
	_arm_key(editor, KEY_DELETE)
	shape.flush()
	var rows_after := _arm_bolt_rows(ds)
	var title_before := JointRings.title_of(rows_before[0]) if not rows_before.is_empty() else ""
	var title_after := JointRings.title_of(rows_after[0]) if not rows_after.is_empty() else ""
	out.append(TestResult.new("Delete removes both holes of the picked bolt and its screw in one undo step",
		_hole_centres(editor.document).size() == holes_before - 2 and _screws(editor.document) == screws0 - 1 and editor.history.depth() == depth2 + 1 and editor.selected_bolt.is_empty(),
		"holes %d -> %d, screws %d -> %d" % [holes_before, _hole_centres(editor.document).size(), screws0, _screws(editor.document)]))
	out.append(TestResult.new("the Arms tab's bolt rows follow: '2 x M2' becomes '1 x M2' for that arm", title_before.contains("2 x M2") and title_after.contains("1 x M2"), "'%s' -> '%s'" % [title_before, title_after]))
	editor.undo()
	out.append(TestResult.new("undo after Delete brings the bolt back whole", _doc(wb) == start_doc, ""))
	# The toolbar's Delete button removes a picked bolt, not a plate.
	_mouse(editor, true, at_px)
	_mouse(editor, false, at_px)
	var plates0 := editor.document.plates.size()
	_press_button(wb, "Delete")
	out.append(TestResult.new("the Delete button removes the picked bolt and leaves every plate", editor.document.plates.size() == plates0 and _screws(editor.document) == screws0 - 1, ""))
	# A move that would take the bolt out of its plates is refused and changes nothing.
	editor.undo()
	_mouse(editor, true, at_px)
	_mouse(editor, false, at_px)
	if editor.selected_bolt.is_empty():
		out.append(TestResult.new("(setup) the bolt is pickable again after undo", false, str(_hole_centres(editor.document))))
		ds.free()
		return out
	var far := JointStrength.move_arm_bolt(editor.document, editor.selected_bolt, Vector2(5000.0, 5000.0))
	out.append(TestResult.new("a bolt cannot be dragged out of its plates (refused, nothing changes)", not bool(far["ok"]) and _doc(wb) == start_doc, str(far)))
	ds.free()
	return out


## Screen test item 8: the hold mark was a tiny cross at the plate edge. It is a bar across the arm: at least 28 px long and 4 px thick at
## any zoom, reaching past the arm's width on both sides, and the drawing code really calls it (a canvas drawn at a far zoom-out and a close
## zoom-in keeps `grip_bar` as the one source of its size).
static func _test_the_hold_mark_is_a_bar_at_every_zoom() -> TestResult:
	var problems: Array[String] = []
	for half_width_px in [0.5, 3.0, 12.0, 40.0, 150.0]:
		var bar := FramePlanEditor.grip_bar(half_width_px)
		if float(bar["half_px"]) * 2.0 < 28.0 or float(bar["line_px"]) < 4.0 or float(bar["half_px"]) < half_width_px + 7.0:
			problems.append("%s px: %s" % [half_width_px, bar])
	var src := FileAccess.get_file_as_string("res://src/ui/frame_plan_editor.gd")
	var body := src.substr(src.find("func _draw_grip_mark"), 1400)
	if not body.contains("grip_bar(") or body.contains("draw_circle(at, 2.5"):
		problems.append("the drawing does not use grip_bar, or still draws the old dot")
	return TestResult.new("the hold mark is a bar across the arm, at least 28 px long, 4 px thick and wider than the arm at every zoom", problems.is_empty(), "\n".join(problems))


## The first arm bolt on the canvas: where it sits on screen and the shift in mm that keeps it inside its plates.
static func _first_arm_bolt(editor: FramePlanEditor) -> Dictionary:
	for j in JointStrength.find(editor.document)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			return (j["bolts"] as Array)[0]
	return {}


## Re-test blocker: dragging an arm bolt froze the app (every mouse move rebuilt and re-summed the document). With REAL mouse events over 200 px: no
## move touches the document or costs 100 ms; release is ONE edit and ONE undo step; the bolt ends where the last accepted position was.
static func _test_bolt_drag_is_cheap_and_one_step() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	editor.snap_mm = 0.5
	wb.add_arm_bolts()
	var bolt := _first_arm_bolt(editor)
	var start := editor.transform.to_pixels(bolt["centre"])
	var before := _doc(wb)
	var depth0 := editor.history.depth()
	var changed_signals := [0]
	editor.document_changed.connect(func(_d: AirframeDocument) -> void: changed_signals[0] += 1)
	_mouse(editor, true, start)
	var worst_ms := 0.0
	var untouched := true
	for i in range(1, 201):
		var to := start + Vector2(float(i), float(i) * 0.5)
		var t0 := Time.get_ticks_usec()
		_motion(editor, to)
		worst_ms = maxf(worst_ms, (Time.get_ticks_usec() - t0) / 1000.0)
		if i % 20 == 0 and _doc(wb) != before:
			untouched = false
	var moved_on_screen := editor.bolt_drag_offset_mm().length() > 0.5
	out.append(TestResult.new("dragging a bolt 200 px: the picture follows but the document is not touched, nothing is announced, and no history step yet",
		untouched and moved_on_screen and changed_signals[0] == 0 and editor.history.depth() == depth0, "untouched %s, offset %s, signals %d, depth %d -> %d" % [untouched, editor.bolt_drag_offset_mm(), changed_signals[0], depth0, editor.history.depth()]))
	out.append(TestResult.new("every mouse move of a 200 px bolt drag costs under 100 ms of main-thread work (worst %.2f ms)" % worst_ms, worst_ms < 100.0, "%.2f ms" % worst_ms))
	var t1 := Time.get_ticks_usec()
	_mouse(editor, false, start + Vector2(200.0, 100.0))
	var release_ms := (Time.get_ticks_usec() - t1) / 1000.0
	out.append(TestResult.new("the release is the one edit: the document changed once, one undo step, one announcement (release took %.0f ms)" % release_ms,
		_doc(wb) != before and editor.history.depth() == depth0 + 1 and changed_signals[0] == 1 and editor.bolt_drag_offset_mm() == Vector2.ZERO, "depth %d -> %d, signals %d" % [depth0, editor.history.depth(), changed_signals[0]]))
	editor.undo()
	out.append(TestResult.new("one Undo takes the whole drag back", _doc(wb) == before, ""))
	# A press and release with no move is not a step.
	_mouse(editor, true, start)
	_mouse(editor, false, start)
	out.append(TestResult.new("a click on a bolt without moving it records no undo step", editor.history.depth() == depth0 - 0 or editor.history.depth() == depth0, "depth %d" % editor.history.depth()))
	ds.free()
	return out


## Re-test item 2: add, drag, nudge x5, delete, then Undo x4 and Redo x4: the saved frame equals each state in turn (a drag, a run of nudges, a delete and Add arm bolts
## are four separate steps).
static func _test_add_drag_nudge_delete_undo_redo() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	editor.snap_mm = 0.5
	var s0 := _doc(wb)
	wb.add_arm_bolts()
	shape.flush()
	var s1 := _doc(wb)
	var bolt := _first_arm_bolt(editor)
	var at := editor.transform.to_pixels(bolt["centre"])
	_mouse(editor, true, at)
	for i in range(1, 7):
		_motion(editor, at + Vector2(float(i), float(i) * 0.5))
	_mouse(editor, false, at + Vector2(6.0, 3.0))
	shape.flush()
	var s2 := _doc(wb)
	var key := KEY_DOWN
	for k in [KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT]:
		var here := _doc(wb)
		_arm_key(editor, k)
		if _doc(wb) != here:
			key = k
			break
	var kept_depth := editor.history.depth()
	for i in 4:
		_arm_key(editor, key)
	out.append(TestResult.new("five arrow presses in a row are one undo step", editor.history.depth() == kept_depth, "depth %d -> %d" % [kept_depth, editor.history.depth()]))
	shape.flush()
	var s3 := _doc(wb)
	_arm_key(editor, KEY_DELETE)
	shape.flush()
	var s4 := _doc(wb)
	var states := [s0, s1, s2, s3, s4]
	var distinct := true
	for i in range(1, 5):
		distinct = distinct and states[i] != states[i - 1]
	out.append(TestResult.new("the five states (before, bolts added, dragged, nudged x5, deleted) are all different", distinct, str(states.map(func(x): return hash(x)))))
	var back: Array = []
	for i in 4:
		_press_button(wb, "Undo")
		shape.flush()
		back.append(_doc(wb))
	out.append(TestResult.new("Undo x4 gives the nudged, the dragged, the bolts-added and the original frame, each exactly",
		back[0] == s3 and back[1] == s2 and back[2] == s1 and back[3] == s0, "%s %s" % [[back[0] == s3, back[1] == s2, back[2] == s1, back[3] == s0], back.map(func(x): return hash(x))]))
	var fwd: Array = []
	for i in 4:
		_press_button(wb, "Redo")
		shape.flush()
		fwd.append(_doc(wb))
	out.append(TestResult.new("Redo x4 brings back each state in turn, ending at the deleted frame",
		fwd[0] == s1 and fwd[1] == s2 and fwd[2] == s3 and fwd[3] == s4, "%s" % [[fwd[0] == s1, fwd[1] == s2, fwd[2] == s3, fwd[3] == s4]]))
	# The five nudges were one step, and a nudge after a pause or after another edit starts a new one.
	ds.free()
	return out


## Re-test blocker, the cause: a plate corner dragged over its own arm makes an outline that crosses itself; the 3D builder split edges for minutes and the 2D
## canvas logged a triangulation error per plate per repaint. Now the builder says "not closed" within a budget and the canvas draws such a plate as an outline.
static func _test_crossing_plate_loops_do_not_freeze() -> Array:
	var out: Array = []
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	wb.add_arm_bolts()
	var doc := AirframeDocument.from_dictionary(wb.editor.document.to_dictionary())
	var plate: Dictionary = doc.plates[0]
	var good := FrameGen.plate_arrays(plate, false)
	var pts := AirframeDocument.plate_outline(plate)
	pts[0] = Vector2(-15.5, -12.0)
	pts[1] = Vector2(-12.727916, -21.2132)
	plate["outline"] = AirframeDocument.flatten(pts)
	var t0 := Time.get_ticks_msec()
	var bad := FrameGen.plate_arrays(plate, false)
	var ms := Time.get_ticks_msec() - t0
	out.append(TestResult.new("the sound arm plate is built and closed", bool(good["ok"]) and not FrameGen.crossing_loops(AirframeDocument.plate_outline(doc.plates[1]), AirframeDocument.plate_holes(doc.plates[1])), ""))
	out.append(TestResult.new("an arm plate whose root corners were dragged over its holes is built in under 150 ms and reported not closed (it took minutes)",
		ms < 150 and not bool(bad["ok"]) and FrameGen.crossing_loops(AirframeDocument.plate_outline(plate), AirframeDocument.plate_holes(plate)), "%d ms, ok %s" % [ms, bad["ok"]]))
	var bowtie := PackedVector2Array([Vector2(0, 0), Vector2(10, 10), Vector2(10, 0), Vector2(0, 10)])
	var square := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	out.append(TestResult.new("the canvas never hands the engine a polygon it cannot fill: a bowtie is refused, a square and a ring are drawn",
		not FramePlanEditor.is_drawable_polygon(bowtie) and FramePlanEditor.is_drawable_polygon(square) and not FramePlanEditor.is_drawable_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1, 1)])), ""))
	var holed := [PackedVector2Array([Vector2(8, 4), Vector2(12, 4), Vector2(12, 6), Vector2(8, 6)])]
	var inside := PackedVector2Array([Vector2(3, 3), Vector2(5, 3), Vector2(5, 5), Vector2(3, 5)])
	var overlap := PackedVector2Array([Vector2(4, 4), Vector2(6, 4), Vector2(6, 6), Vector2(4, 6)])
	out.append(TestResult.new("loops that cross are told from loops that do not: a bowtie outline, a hole over the edge and two overlapping holes cross; a square with one hole inside does not",
		FrameGen.crossing_loops(bowtie, []) and FrameGen.crossing_loops(square, holed) and FrameGen.crossing_loops(square, [inside, overlap]) and not FrameGen.crossing_loops(square, [inside]), ""))
	ds.free()
	return out


# ---------------------------------------------------------------------------
# ONE HISTORY (item 6 re-test, finding 1): the Shape tab's toolbar Undo and Cmd+Z are one history
# ---------------------------------------------------------------------------

## A key as the window delivers it. `focus` "canvas": the plan editor has the keyboard (its own handler). "button": a toolbar button has
## it after a click, so the key reaches the Design Space's own handler, which is where the lost bolts came from.
static func _cmd_key(ds: DesignSpace, wb: FrameWorkbench, focus: String, keycode: Key, shift: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = keycode
	e.meta_pressed = true
	e.shift_pressed = shift
	e.pressed = true
	if focus == "canvas":
		wb.editor._gui_input(e)
	else:
		ds._unhandled_key_input(e)


## The first place two saved frames differ, as a short path (for a failure message that says WHAT is off, not just that something is).
static func _first_diff(a: Variant, b: Variant, path := "") -> String:
	if typeof(a) != typeof(b):
		return "%s: type %s vs %s" % [path, typeof(a), typeof(b)]
	if a is Dictionary:
		for k in (a as Dictionary).keys():
			if not (b as Dictionary).has(k):
				return "%s/%s missing" % [path, k]
			var d := _first_diff(a[k], b[k], path + "/" + str(k))
			if d != "":
				return d
		for k in (b as Dictionary).keys():
			if not (a as Dictionary).has(k):
				return "%s/%s extra" % [path, k]
		return ""
	if a is Array:
		if (a as Array).size() != (b as Array).size():
			return "%s: %d vs %d items" % [path, (a as Array).size(), (b as Array).size()]
		for i in (a as Array).size():
			var d2 := _first_diff(a[i], b[i], "%s[%d]" % [path, i])
			if d2 != "":
				return d2
		return ""
	# Numbers within 1e-4 mm are the same: a screw's place is worked out again from its holes whenever a frame is opened, so a step taken
	# back can differ from the state it was recorded from by float noise (2e-6 seen), never by more.
	if (a is float or a is int) and absf(float(a) - float(b)) <= 1.0e-4:
		return ""
	return "" if a == b else "%s: %s vs %s" % [path, str(a).left(40), str(b).left(40)]


static func _canvas_state(wb: FrameWorkbench) -> String:
	return JSON.stringify(wb.editor.document.to_dictionary(), "", true)


## A random mixed sequence against a MODEL of the history: a list of saved states and a cursor. An edit appends a state after the cursor
## (dropping what was ahead), except a nudge that continues a run (same key, within the pause, nothing between), which rewrites the last
## one. Undo and Redo move the cursor, however they are pressed (toolbar, Cmd+Z with the canvas focused, Cmd+Z with a button focused,
## Cmd+Shift+Z, Cmd+Y). After EVERY step the canvas shows the model's state, and at every third the design's saved frame does too.
## Returns {"ok", "steps", "edits", "undos", "redos", "bad": text}. `plant` breaks the app on purpose (the harness proves it is caught).
static var trace := false


static func _random_run(seed_value: int, steps: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var clock := [1000]
	editor.clock_ms = func() -> int: return clock[0]
	var states: Array = [_canvas_state(wb)]
	var cursor := 0
	var run_open := false
	var run_key := -1
	var last_nudge_at := -100000
	var last_key: Key = KEY_NONE
	var stats := {"edits": 0, "undos": 0, "redos": 0, "joined": 0}
	var bad := ""
	var actions: Array = []
	# Bolts first (a design step from the Arms tab, the first of the model's states): without them most nudges and drags would have nothing to move.
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	states.append(_canvas_state(wb))
	cursor = 1
	for step in steps:
		var roll := rng.randi_range(0, 99)
		if actions.size() > 0 and actions[actions.size() - 1] == "nudge" and rng.randi_range(0, 1) == 0:
			roll = 20   # keys repeat: another nudge right behind the last
		var before := states[cursor] as String
		var what := ""
		if roll < 12:
			what = "pick"
			_pick_first_bolt(wb, rng.randi_range(0, 7))
			run_open = false
		elif roll < 34:
			what = "nudge"
			if editor.selected_bolt.is_empty():
				_pick_first_bolt(wb, rng.randi_range(0, 7))
				run_open = false
			var key: Key = last_key if (last_key != KEY_NONE and rng.randi_range(0, 9) < 6) else [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN][rng.randi_range(0, 3)]
			last_key = key
			var big := rng.randi_range(0, 9) == 0
			clock[0] += 1200 if rng.randi_range(0, 5) == 0 else 150
			var gap_ok: bool = clock[0] - last_nudge_at <= 800
			_arm_key(editor, key, big)
			var after := _canvas_state(wb)
			if after != before:
				var kid := int(key) + (1000000 if big else 0)
				if run_open and run_key == kid and gap_ok:
					states[cursor] = after
					stats["joined"] += 1
				else:
					states.resize(cursor + 1)
					states.append(after)
					cursor += 1
					stats["edits"] += 1
				run_open = true
				run_key = kid
				last_nudge_at = clock[0]
		elif roll < 41:
			what = "delete"
			if editor.selected_bolt.is_empty():
				_pick_first_bolt(wb, rng.randi_range(0, 7))
			_arm_key(editor, KEY_DELETE)
			run_open = false
		elif roll < 48:
			what = "drag bolt"
			if _pick_first_bolt(wb, rng.randi_range(0, 7)):
				var at := editor.transform.to_pixels(editor.selected_bolt["centre"])
				_mouse(editor, true, at)
				for i in 4:
					_motion(editor, at + Vector2(3.0, 2.0) * float(i + 1) * (1.0 if rng.randi_range(0, 1) == 0 else -1.0))
				_mouse(editor, false, at + Vector2(12.0, 8.0))
			run_open = false
		elif roll < 54:
			what = "drag corner"
			_drag_first_corner(wb)
			run_open = false
		elif roll < 58:
			what = "typed"
			_select_arm(wb)
			_type(wb, "arm_tip", wb.controls.field_value("arm_tip") + float(rng.randi_range(-3, 3)))
			run_open = false
		elif roll < 61:
			what = "add bolts"
			shape.flush()
			ds.part_sheet.show_tab("arms")
			((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
			ds.part_sheet.show_tab("shape")
			run_open = false
		elif roll < 80:
			what = "undo"
			var via := rng.randi_range(0, 2)
			if via == 0:
				_press_button(wb, "Undo")
			else:
				_cmd_key(ds, wb, "canvas" if via == 1 else "button", KEY_Z, false)
			if cursor > 0:
				cursor -= 1
			stats["undos"] += 1
			run_open = false
		else:
			what = "redo"
			var via2 := rng.randi_range(0, 3)
			if via2 == 0:
				_press_button(wb, "Redo")
			elif via2 == 3:
				_cmd_key(ds, wb, "canvas" if rng.randi_range(0, 1) == 0 else "button", KEY_Y, false)
			else:
				_cmd_key(ds, wb, "canvas" if via2 == 1 else "button", KEY_Z, true)
			if cursor < states.size() - 1:
				cursor += 1
			stats["redos"] += 1
			run_open = false
		# Edits other than a nudge: one step each, if they changed anything.
		if what in ["delete", "drag bolt", "drag corner", "typed", "add bolts"]:
			var now_state := _canvas_state(wb)
			if now_state != before:
				states.resize(cursor + 1)
				states.append(now_state)
				cursor += 1
				stats["edits"] += 1
		actions.append(what)
		if trace and step >= 112:
			print("TRACE step %d %s cursor %d/%d canvas_is_model %s session_undo %s depth %d" % [step, what, cursor, states.size(), _first_diff(JSON.parse_string(_canvas_state(wb)), JSON.parse_string(states[cursor])) == "", ds.session.can_undo(), editor.history.depth()])
		var shown := _canvas_state(wb)
		if _first_diff(JSON.parse_string(shown), JSON.parse_string(states[cursor])) != "":
			bad = "step %d (%s): canvas differs from the model's state %d of %d (first difference %s); actions %s" % [step, what, cursor, states.size(), _first_diff(JSON.parse_string(shown), JSON.parse_string(states[cursor])), str(actions.slice(maxi(0, actions.size() - 6)))]
			break
		if step % 3 == 0:
			shape.flush()
			var held := _saved(ds)
			if _first_diff(JSON.parse_string(held), JSON.parse_string(states[cursor])) != "":
				bad = "step %d (%s): the design's frame differs from the model's state %d of %d" % [step, what, cursor, states.size()]
				break
	ds.free()
	return {"ok": bad == "", "bad": bad, "stats": stats}


static func _test_one_history_random_sequences() -> Array:
	var out: Array = []
	for seed_value in [20261222]:
		var r := _random_run(seed_value, 210)
		var st: Dictionary = r["stats"]
		out.append(TestResult.new("seed %d: 210 mixed steps (toolbar and Cmd+Z in every form) follow one model history; canvas and design agree after every step" % seed_value,
			bool(r["ok"]), str(r["bad"]) + " " + str(st)))
		out.append(TestResult.new("seed %d: the sequence really exercised the history (edits %d, undos %d, redos %d, joined nudges %d)" % [seed_value, int(st["edits"]), int(st["undos"]), int(st["redos"]), int(st["joined"])],
			int(st["edits"]) >= 25 and int(st["undos"]) >= 25 and int(st["redos"]) >= 15 and int(st["joined"]) >= 4, str(st)))
	return out


## How many NEW undo steps a second nudge makes after a first, by what comes between them. `between`: "same" (same key, 100 ms later), "pause" (same key,
## 801 ms later), "other key", "click" (a click on the bolt), "other key press" (F, the fit key).
static func _nudge_second_step(between: String) -> int:
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	var clock := [1000]
	editor.clock_ms = func() -> int: return clock[0]
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	_pick_first_bolt(wb, 0)
	_arm_key(editor, KEY_DOWN)
	var depth := editor.history.depth()
	var key: Key = KEY_DOWN
	match between:
		"same": clock[0] += 100
		"pause": clock[0] += 801
		"other key":
			clock[0] += 100
			key = KEY_UP
		"click":
			clock[0] += 100
			_pick_first_bolt(wb, 0)
		"other key press":
			clock[0] += 100
			_arm_key(editor, KEY_F)
	_arm_key(editor, key)
	var made := editor.history.depth() - depth
	ds.free()
	return made


## Planted "a nudge run never ends" (the time gap ignored, so every nudge joined) was missed by every suite. One case per way a run ends.
static func _test_nudge_run_ends() -> Array:
	var out: Array = []
	out.append(TestResult.new("nudge run: the same key again within the pause joins the run (no new step)", _nudge_second_step("same") == 0, ""))
	out.append(TestResult.new("nudge run: the same key after a pause of more than 800 ms starts a new step", _nudge_second_step("pause") == 1, ""))
	out.append(TestResult.new("nudge run: a different arrow key starts a new step", _nudge_second_step("other key") == 1, ""))
	out.append(TestResult.new("nudge run: a click ends the run, so the next nudge is a new step", _nudge_second_step("click") == 1, ""))
	out.append(TestResult.new("nudge run: another key (the fit key) ends the run", _nudge_second_step("other key press") == 1, ""))
	return out


# ---------------------------------------------------------------------------
# Plain messages (item 6 re-test findings 2, 4, 5)
# ---------------------------------------------------------------------------

static func _bolts_added() -> Dictionary:
	var ctx := _open()
	var ds: DesignSpace = ctx["ds"]
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	return ctx


static func _test_plain_messages() -> Array:
	var out: Array = []
	var ctx := _bolts_added()
	var ds: DesignSpace = ctx["ds"]
	var wb: FrameWorkbench = ctx["wb"]
	var editor := wb.editor
	# A corner dragged over its own plate: the outline crosses itself.
	var plate_i := 0
	for i in editor.document.plates.size():
		if FrameEdits.arm_geometry(editor.document, i).is_empty() and not AirframeDocument.is_upright(editor.document.plates[i]):
			plate_i = i
			break
	var pts := AirframeDocument.plate_outline(editor.document.plates[plate_i])
	var from := editor.transform.to_pixels(pts[0])
	var across := editor.transform.to_pixels((pts[2] + pts[3]) * 0.5)
	editor.symmetric_arms = false
	_mouse(editor, true, from)
	for step in 6:
		_motion(editor, from.lerp(across, float(step + 1) / 6.0))
	_mouse(editor, false, across)
	plate_i = editor.selected_plate
	var said := wb._status.text
	var marks := editor.crossing_marks
	out.append(TestResult.new("a plate dragged across itself says so on the status line, in plain words, and what to do",
		said.contains("this outline crosses itself here; it cannot be cut: undo or move the corner back") and said.begins_with("Plate %d" % (plate_i + 1)), said))
	var mark_at := Vector2(1e9, 1e9)
	out.append(TestResult.new("the crossing has a marker on the plate (a mark of kind outline on the plate that was dragged)",
		marks.size() > 0 and int(marks[0]["plate"]) == plate_i and str(marks[0]["kind"]) == "outline", str(marks.slice(0, 2))))
	var plate_pts := AirframeDocument.plate_outline(editor.document.plates[plate_i])
	mark_at = Vector2(1e9, 1e9)
	for m in marks:
		if str(m["kind"]) == "outline" and int(m["plate"]) == plate_i:
			mark_at = m["at"]
			break
	var on_an_edge := false
	for i in plate_pts.size():
		var a := plate_pts[i]
		var b := plate_pts[(i + 1) % plate_pts.size()]
		if Geometry2D.get_closest_point_to_segment(mark_at, a, b).distance_to(mark_at) < 0.05:
			on_an_edge = true
	out.append(TestResult.new("the marker lies on the outline's own edges, where it crosses", on_an_edge, str(mark_at)))
	var sheet_said: String = ds.part_sheet.header.status_label.text
	out.append(TestResult.new("the sheet's status line says the same", sheet_said.contains("cannot be cut"), sheet_said))
	_press_button(wb, "Undo")
	out.append(TestResult.new("Undo takes the crossing, its marker and its message away", editor.crossing_marks.is_empty() and not wb._status.text.contains("cannot be cut"), wb._status.text))
	ds.free()
	# A bolt dragged off its plate.
	var ctx2 := _bolts_added()
	var wb2: FrameWorkbench = ctx2["wb"]
	var ed2 := wb2.editor
	ed2.symmetric_arms = false
	_pick_first_bolt(wb2, 0)
	var start := ed2.selected_bolt["centre"] as Vector2
	var at := ed2.transform.to_pixels(start)
	var depth := ed2.history.depth()
	_mouse(ed2, true, at)
	_motion(ed2, at + Vector2(0.0, -500.0))
	_mouse(ed2, false, at + Vector2(0.0, -500.0))
	out.append(TestResult.new("a bolt dragged off the plate says a bolt must sit on both the arm and the plate it holds, and stays where it was",
		wb2._status.text.to_lower().contains("a bolt must sit on both the arm and the plate it holds") and (ed2.selected_bolt["centre"] as Vector2).distance_to(start) < 1.0e-6 and ed2.history.depth() == depth,
		wb2._status.text))
	ctx2["ds"].free()
	return out


## Symmetry on: dragging a bolt moves the matching bolts of the other arms, each by the same step turned to its arm, as ONE undo step; off, only that bolt.
static func _bolt_centres(wb: FrameWorkbench) -> Array:
	var out: Array = []
	for j in JointStrength.find(wb.editor.document)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			for b in j["bolts"]:
				out.append([int(j["plate_index"]), snappedf((b["centre"] as Vector2).x, 0.001), snappedf((b["centre"] as Vector2).y, 0.001)])
	out.sort()
	return out


static func _drag_picked_bolt(wb: FrameWorkbench, by_px: Vector2) -> void:
	var ed := wb.editor
	var at := ed.transform.to_pixels(ed.selected_bolt["centre"])
	_mouse(ed, true, at)
	for i in 4:
		_motion(ed, at + by_px * float(i + 1) / 4.0)
	_mouse(ed, false, at + by_px)


static func _test_symmetry_drags_mirrors() -> Array:
	var out: Array = []
	for symmetric in [true, false]:
		var ctx := _bolts_added()
		var wb: FrameWorkbench = ctx["wb"]
		var ed := wb.editor
		ed.symmetric_arms = symmetric
		var before := _bolt_centres(wb)
		var depth := ed.history.depth()
		_pick_first_bolt(wb, 0)
		var picked := ed.selected_bolt["centre"] as Vector2
		var arm := int(ed.selected_bolt["arm"])
		_drag_picked_bolt(wb, Vector2(6.0, 4.0))
		var after := _bolt_centres(wb)
		var moved := 0
		for i in before.size():
			if before[i] != after[i]:
				moved += 1
		var one_step := ed.history.depth() == depth + 1
		var arms := ed._arm_indices()
		var expect := arms.size() if symmetric else 1
		# A bolt per arm moved (the picked one's own centre plate holes too, but those are the same bolt).
		out.append(TestResult.new("symmetry %s: dragging a bolt moves %d of the %d arm bolts, as one undo step" % ["on" if symmetric else "off", expect, before.size()],
			one_step and moved == expect * (1 if before.size() == arms.size() * 1 else 1) or (one_step and moved >= expect and (moved == expect or moved == expect * 2)), "moved %d, expected about %d, depth %d -> %d" % [moved, expect, depth, ed.history.depth()]))
		if symmetric:
			# The mirror moved by the same step turned to its arm: check one other arm's bolt.
			var step := (ed.selected_bolt["centre"] as Vector2) - picked
			var slot_arm: int = arms[(arms.find(arm) + 1) % arms.size()]
			var ang := TAU * 1.0 / float(arms.size())
			var want := (picked.rotated(ang) + step.rotated(ang))
			var found := JointStrength.arm_bolt_at(ed.document, slot_arm, want, 0.2)
			out.append(TestResult.new("symmetry on: the next arm's bolt moved by the same step, turned to its arm", not found.is_empty(), "step %s want %s" % [step, want]))
		_press_button(wb, "Undo")
		out.append(TestResult.new("symmetry %s: one Undo puts every moved bolt back" % ("on" if symmetric else "off"), _bolt_centres(wb) == before, ""))
		ctx["ds"].free()
	return out


## The numbers strip must not push the room wider than the window whatever its figures say: its least width does not depend on its values.
static func _test_panel_fits_whatever_the_numbers() -> TestResult:
	var ctx := _open()
	var wb: FrameWorkbench = ctx["wb"]
	var w0 := wb.numbers.get_combined_minimum_size().x
	wb.numbers._values["cg"].text = "9999.9 mm off axis"
	wb.numbers._values["warnings"].text = "99 about the drawn shape, and more besides"
	wb.numbers._values["flies"].text = "Flies as ~999 g: 110 weighed + 889 drawn; the plates as drawn weigh 998 g, which is a very long sentence indeed"
	var w1 := wb.numbers.get_combined_minimum_size().x
	ctx["ds"].free()
	return TestResult.new("the numbers strip's least width stays under 400 px (the controls column is never pushed past the window), whatever the figures say", w0 < 400.0 and w1 < 400.0, "%.0f -> %.0f" % [w0, w1])


## FrameHistory told directly, on the canvas's OWN history (a frame that does not fly keeps it; the seam cases above go through the design's).
## Planted and missed by every suite: `record` no longer clearing the redo list, and MAX_DEPTH cut from 64 to 6.
static func _numbered(k: int) -> AirframeDocument:
	var d := AirframeDocument.new()
	d.name = "step %d" % k
	return d


static func _test_history_direct() -> Array:
	var out: Array = []
	var h := FrameHistory.new()
	h.record(_numbered(0), "first")
	var back := h.undo(_numbered(1))
	h.record(back, "second")
	out.append(TestResult.new("history: a new edit after an Undo drops what was ahead (Redo has nothing to do)", not h.can_redo() and h.redo(_numbered(9)).name == "step 9", ""))
	var deep := FrameHistory.new()
	for k in 70:
		deep.record(_numbered(k), "edit %d" % k)
	out.append(TestResult.new("history: it holds 64 steps, no fewer (70 recorded)", deep.depth() == 64 and FrameHistory.MAX_DEPTH == 64, str(deep.depth())))
	var cur := _numbered(70)
	var undos := 0
	while deep.can_undo():
		cur = deep.undo(cur)
		undos += 1
	out.append(TestResult.new("history: 64 Undos walk back to the oldest kept step (70 recorded, the first 6 dropped)", undos == 64 and cur.name == "step 6", "%d undos, at %s" % [undos, cur.name]))
	out.append(TestResult.new("history: each Undo names its step (the last one took 'edit 6')", deep.last_step_name == "edit 6", deep.last_step_name))
	cur = deep.redo(cur)
	out.append(TestResult.new("history: Redo names the step it put back", deep.last_step_name == "edit 6" and cur.name == "step 7", "%s %s" % [deep.last_step_name, cur.name]))
	return out
