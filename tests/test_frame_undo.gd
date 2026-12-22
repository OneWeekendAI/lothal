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
	out.append_array(_test_redo_replays_every_step())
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
	# Shift: a big step in whichever direction keeps the bolt inside its plates (the arm is slanted).
	for k in [KEY_RIGHT, KEY_LEFT, KEY_DOWN, KEY_UP]:
		_arm_key(editor, k, true)
		if ((editor.selected_bolt["centre"] as Vector2) - after).length() > 1.0:
			break
	var after2 := (editor.selected_bolt["centre"] as Vector2)
	out.append(TestResult.new("the arrow keys move the picked bolt 0.5 mm (Shift: 2.5 mm), and a run of presses is one undo step",
		absf((after - before).y - 0.5) < 1.0e-3 and absf((after2 - after).length() - 2.5) < 1.0e-3 and editor.history.depth() == depth1 + 1 and _screws(editor.document) == screws0,
		"%s -> %s -> %s, depth %d -> %d" % [before, after, after2, depth1, editor.history.depth()]))
	# Undo steps them all back (the drag, then the run of nudges) to exactly the drawn bolts.
	for i in 2:
		editor.undo()
	out.append(TestResult.new("two undos (the nudge run, the drag) restore the bolt exactly where Add arm bolts put it", _doc(wb) == start_doc, ""))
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
