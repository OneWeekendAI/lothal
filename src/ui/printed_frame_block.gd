class_name PrintedFrameBlock
extends VBoxContainer
## Frame item 19, the screen half: ONE block every frame tab shows when the frame is printed, moulded or of an unknown material.
## It says the process in a line, the notes (the moulded weld-line caveat, the on-edge note), and every figure that is NOT
## calculated for such a frame as a grey row with its reason, all read from `PrintedFrame.of`. On the strength tab it also holds
## the controls: each plate's print orientation (flat / on edge / upright) and the frame's infill, saved on the frame's drawing.
## A carbon (cut) frame shows nothing: the block is hidden and has no rows.

const NOT_CALCULATED := "not calculated"
const ORIENT_LABEL := ArmBeam.ORIENT_LABEL

## Mutation hook for the UI checks: "" in the app.
static var plant := ""

var ds: DesignSpace
var with_controls := false
## Which tab hosts this block (set by the tab; only the UI checks read it).
var tab_id := ""
var info: Dictionary = {}
var table: FactTable
var orientation_pickers: Array = []
## Item 19d: one Label per arm, "<arm>: <direction to the layers>", and one note Label per plate saying what touches the bed.
var arm_direction_rows: Array = []
var orientation_notes: Array = []
var infill_spin: SpinBox
var _notes_box: VBoxContainer
var _controls_box: VBoxContainer
var _table_box: VBoxContainer
var _heading: SectionHeading
var _shown_texts: Array[String] = []


func _init(p_ds: DesignSpace = null, p_with_controls := false) -> void:
	ds = p_ds
	with_controls = p_with_controls
	name = "PrintedFrameBlock"
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading = SectionHeading.new("What is not calculated", "", false)
	add_child(_heading)
	_notes_box = VBoxContainer.new()
	_notes_box.name = "Notes"
	_notes_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_notes_box)
	_controls_box = VBoxContainer.new()
	_controls_box.name = "Controls"
	_controls_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_controls_box)
	_table_box = VBoxContainer.new()
	_table_box.name = "NotCalculated"
	add_child(_table_box)
	visible = false


## The drawing a tab reads: the design's own, else the fitted catalogue frame's.
static func doc_of(p_ds: DesignSpace) -> AirframeDocument:
	var d: AirframeDocument = p_ds.session.frame_document()
	if d != null:
		return d
	return FrameTestReport.inputs_of(p_ds.session, p_ds._catalog).get("shape_doc")


## True when this block has something to say for `doc`: its process is not cut.
static func applies(doc: AirframeDocument, mats: FrameMaterials) -> bool:
	return doc != null and mats != null and mats.process(doc.material_id) != FrameMaterials.PROCESS_CUT


func render(doc: AirframeDocument, mats: FrameMaterials = null) -> void:
	if mats == null:
		mats = AirframePanel.materials()
	_shown_texts = []
	for box in [_notes_box, _controls_box, _table_box]:
		for c in (box as Node).get_children():
			(box as Node).remove_child(c)
			c.queue_free()
	orientation_pickers = []
	arm_direction_rows = []
	orientation_notes = []
	infill_spin = null
	info = {}
	if not applies(doc, mats):
		visible = false
		return
	info = PrintedFrame.of(doc, mats)
	visible = true
	var proc := str(info["process"])
	var head: String = {FrameMaterials.PROCESS_PRINTED: "Printed frame", FrameMaterials.PROCESS_MOULDED: "Moulded frame"}.get(proc, "Material not recognised")
	var line := "%s, %s." % [head, str(info["material_name"])]
	_say(_notes_box, line, LothalTheme.TEXT_MAIN)
	for n in info["notes"]:
		_say(_notes_box, str(n), LothalTheme.TEXT_MUTED)
	if with_controls and proc == FrameMaterials.PROCESS_PRINTED:
		_build_controls(doc, info)
	var items: Array = (info["not_calculated"] as Array).duplicate()
	if tab_id == "build":
		# The Build tab: what the guide covers in a line, and what it does not as grey rows beside the strength greys.
		if plant != "build_covers_missing":
			_say(_notes_box, PrintedFrame.build_covers(proc), LothalTheme.TEXT_MUTED)
		var extra: Array = PrintedFrame.build_not_covered(proc)
		if plant == "build_grey_missing" and not extra.is_empty():
			extra.remove_at(0)
		items.append_array(extra)
	table = FactTable.new()
	_table_box.add_child(table)
	var first := true
	for item in items:
		if plant == "grey_missing" and tab_id == "vibration" and first:
			first = false
			continue
		first = false
		var figure := str(item["figure"])
		table.add_fact(figure, NOT_CALCULATED, "", SourceTag.ABSENT, str(item["reason"]))
		_shown_texts.append(figure + " " + NOT_CALCULATED)
		var why := _say(table, str(item["reason"]), LothalTheme.TEXT_FAINT)
		why.name = "Reason"


func _say(into: Node, text: String, ink: Color) -> Label:
	var l := Tpl.text(text, LothalTheme.FONT_SIZE_SMALL, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 80, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	into.add_child(l)
	_shown_texts.append(text)
	return l


func _build_controls(doc: AirframeDocument, data: Dictionary) -> void:
	_controls_box.add_child(Tpl.text("How each plate lies on the print bed", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	flow.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	_controls_box.add_child(flow)
	for o in data["orientations"]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", LothalTheme.SPACE_1)
		cell.add_child(Tpl.text(str(o["name"]), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN))
		var pick := OptionButton.new()
		pick.name = "Orientation_%d" % int(o["plate_index"])
		for i in ArmBeam.ORIENTATIONS.size():
			pick.add_item(str(ORIENT_LABEL[ArmBeam.ORIENTATIONS[i]]) if plant != "labels_old" else str(ArmBeam.ORIENTATIONS[i]).capitalize())
			pick.set_item_metadata(i, ArmBeam.ORIENTATIONS[i])
		pick.select(maxi(ArmBeam.ORIENTATIONS.find(str(o["orientation"])), 0))
		var idx := int(o["plate_index"])
		pick.item_selected.connect(func(i: int) -> void: set_orientation(idx, str(pick.get_item_metadata(i))))
		pick.tooltip_text = ArmBeam.orient_note(str(o["orientation"]))
		orientation_pickers.append(pick)
		cell.add_child(pick)
		flow.add_child(cell)
	for o in data["orientations"]:
		var key := str(o["orientation"])
		if ArmBeam.ORIENT_NOTE.has(key) and plant != "orient_note_missing":
			var n := _say(_controls_box, "%s: %s" % [str(o["name"]), ArmBeam.orient_note(key)], LothalTheme.TEXT_MUTED)
			n.name = "OrientationNote_%d" % int(o["plate_index"])
			orientation_notes.append(n)
	# Item 19d: which way each arm runs to the layers, one row per arm, so the edge on the bed is never a guess.
	var rows: Array = PrintedFrame.arm_directions(doc, AirframePanel.materials())
	if not rows.is_empty():
		_controls_box.add_child(Tpl.text("Each arm's bending stress to the layers", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
		for r in rows:
			if plant == "arm_row_missing" and r == rows[0]:
				continue
			var grey := str(r["direction"]) == ArmBeam.DIR_LAYER_ANGLE
			var l := _say(_controls_box, "%s (%d deg): %s" % [str(r["name"]), roundi(float(r["angle_deg"])), str(r["words"])],
				LothalTheme.TEXT_FAINT if grey else LothalTheme.TEXT_MAIN)
			l.name = "ArmDirection"
			arm_direction_rows.append(l)
	infill_spin = SpinBox.new()
	infill_spin.name = "Infill"
	infill_spin.min_value = 5.0
	infill_spin.max_value = 100.0
	infill_spin.step = 5.0
	infill_spin.suffix = "%"
	infill_spin.set_value_no_signal(doc.print_infill_pct)
	infill_spin.value_changed.connect(func(v: float) -> void: set_infill(v))
	_controls_box.add_child(FormRow.new("Infill", infill_spin, ""))


## Saves one plate's print orientation on the frame's drawing (one undo step). False when the frame is not the design's own drawing.
func set_orientation(plate_index: int, orientation: String) -> bool:
	if ds == null or not (orientation in ArmBeam.ORIENTATIONS):
		return false
	var d: AirframeDocument = ds.session.frame_document()
	if d == null or not ds.session.frame_editable() or plate_index < 0 or plate_index >= d.plates.size():
		return false
	var dict: Dictionary = d.to_dictionary()
	if plant != "orientation_not_saved":
		(dict["plates"][plate_index] as Dictionary)["print_orientation"] = orientation
	return Ops.run("adopt_frame_document", OpCtx.for_session(ds.session, ds._catalog), {"frame": dict, "push_undo": true, "step": "print orientation"})["ok"]


## Saves the frame's infill (one undo step).
func set_infill(pct: float) -> bool:
	if ds == null:
		return false
	var d: AirframeDocument = ds.session.frame_document()
	if d == null or not ds.session.frame_editable():
		return false
	var dict: Dictionary = d.to_dictionary()
	dict["print_infill_pct"] = clampf(pct, 5.0, 100.0)
	return Ops.run("adopt_frame_document", OpCtx.for_session(ds.session, ds._catalog), {"frame": dict, "push_undo": true, "step": "print infill"})["ok"]


## Every line the block shows, for the tests.
func shown_texts() -> Array[String]:
	return _shown_texts


func rendered_text() -> String:
	return "\n".join(_shown_texts)
