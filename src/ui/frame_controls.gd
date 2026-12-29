class_name FrameControls
extends ScrollContainer
## The Airframe room's right-hand column: every dimension of the open frame, as a slider you can
## drag and a box you can type in.
##
## ## Why this replaced a readout
##
## The column used to be four tabs of NUMBERS ABOUT the frame — mass, inertia, stiffness, warnings.
## They are the right thing to show somebody evaluating a frame and the wrong thing to hand
## somebody designing one, because none of them can be changed. A builder who wanted a 137 mm arm
## had exactly one route to it: zoom in, grab a corner, drag it against a 0.5 mm grid, and check
## the result on a readout that was three clicks away. The mouse is how you FIND a shape; it is a
## terrible way to commit to one.
##
## So this column is the frame's parameters, and the readouts moved into the drawer under the
## canvas where they belong — visible, one glance away, and not occupying the space where the
## controls have to be. Nothing was deleted; the two swapped places, because only one of them is
## something you do.
##
## ## Context-sensitive, and never showing a control that acts on nothing
##
## What is on screen follows the selection: nothing selected shows the whole-frame controls, an
## arm shows its angle and taper, a plate shows its stock and height, a motor shows its spin and
## tilt. A slider that acts on nothing is worse than an absent one — it invites a drag that changes
## something the builder cannot see, or nothing at all, and both teach them not to trust the panel.
##
## ## Every control emits ONE edit, and the edit is `FrameEdits`'
##
## Nothing here computes geometry. A slider reads a number out of the document and writes a number
## back through a pure, tested function, which is the same split the canvas keeps: the risky half
## is the arithmetic, and the arithmetic lives where it can be proved headless. What is left here is
## which box holds which number.

## Emitted after any control changes the document. The workbench listens, repaints and pushes it
## onward, so a slider drag repaints the canvas, the 3D view and the numbers drawer with no control
## here knowing that any of them exist.
signal document_changed(document: AirframeDocument)
## Emitted BEFORE a change, so the workbench can snapshot for undo. Its own signal rather than the
## panel reaching into the history: a drag is one undo step, and only the thing that owns the
## history can know whether a `value_changed` is the start of a gesture or the middle of one.
signal edit_began

## True between a slider's grab and release. A drag fires `value_changed` for every step; without
## this each step recorded its own history entry and one Undo moved the number by a single step.
var _slider_dragging := false
var _slider_recorded := false


## Announces an edit is about to happen, once per slider drag and once per anything else.
func _begin_edit() -> void:
	if _slider_dragging:
		if _slider_recorded:
			return
		_slider_recorded = true
	edit_began.emit()

## Fixed rather than sized to the content: this column is a control surface and its boxes must not
## move sideways as the numbers in them get longer. 300 px fits a label, a slider and a four-digit
## field with a unit.
const COLUMN_WIDTH := 340.0

const SECTION_GAP := 10
## The label column of a FormRow in this narrow column.
const FORM_LABEL_W := 72

var document: AirframeDocument
## Which plate is selected, or −1. Motors are selected separately because a motor is not a plate —
## see `selected_motor`.
var selected_plate := -1
var selected_motor := -1

var materials := FrameMaterials.load_default()

var _content: VBoxContainer
## The live controls, by key, so a repopulate can write values in without rebuilding the column on
## every mouse motion of a drag. Rebuilding would destroy the very slider under the cursor.
var _fields: Dictionary = {}
var _sections: Dictionary = {}
## Guards the write-back while values are being pushed IN. Setting a SpinBox's value fires the same
## signal a builder's typing does; without this, opening a frame would look like eleven edits.
var _syncing := false
## The exact number each box was last given, by the document or by the builder. A SpinBox snaps to
## `min + k * step`, so reading a stored 5.0 back out of a box with min 0.1 and step 0.5 gave 5.1:
## every layout edit silently thickened the stock. The model reads these, never the snapped box.
var _exact: Dictionary = {}
## The finest resolution a typed value is held to (mm, or the row's own unit).
const TYPED_STEP_MM := 0.01
## Planted error for the typed-value test: "snap_typed" puts the box back on the row's arrow step.
static var plant := ""
## The aircraft the air block costs the drawing on (a fresh Build per call; the workbench hands its `build_source` in).
var air_build_source := Callable()
## How long the canvas's open nudge run stays open, ms (FramePlanEditor.nudge_run_left_ms). The air block waits it out: its recompute
## stalls the app long enough that the next tap of the run lands past the pause and becomes an undo step of its own.
var air_hold_ms := Callable()
## The last FrameAir report shown in the air block ({} before the first).
var air_report: Dictionary = {}
var air_goal_strip: GoalStrip
var _air_key := 0
## A test seam: names one deliberately wrong air-block step (tests/test_frame_air_ui.gd). Always "" in the app.
static var air_plant := ""
var _air_timer: Timer
const AIR_LABEL_W := 118
const AIR_VALUE_W := 84
const AIR_UNIT_W := 36
const AIR_TAG_W := 64
const AIR_NOTES_W := 300.0
const AIR_SETTLE_S := 0.4


func _init() -> void:
	custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", SECTION_GAP)
	add_child(_content)
	_build()


# ---------------------------------------------------------------------------
# Building the column, once
# ---------------------------------------------------------------------------

func _build() -> void:
	_build_frame_section()
	_build_layout_section()
	_build_arm_section()
	_build_drawn_air_slot()
	_build_plate_section()
	_build_motor_section()


## The whole frame: what it is called and what it is cut from. Both change every mass on screen —
## the material by density, the name by nothing at all, and the name is here because a frame you
## are going to export needs to be called something before the file lands in a folder.
func _build_frame_section() -> void:
	# T7: a FormSection of FormRows (label left, one control), under a T2 heading.
	var form := FormSection.new("Frame", "", false, int(COLUMN_WIDTH) - 8)
	_sections["frame"] = form
	_content.add_child(form)

	var name_field := LineEdit.new()
	name_field.placeholder_text = "Frame name"
	name_field.text_changed.connect(func(text: String) -> void:
		if _syncing or document == null:
			return
		document.name = text
		document_changed.emit(document))
	_fields["name"] = name_field
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_row(FormRow.new("Name", name_field, "", FORM_LABEL_W))

	var stock := OptionButton.new()
	for id in materials.frame_stock_ids():
		stock.add_item(str(materials.get_material(id).get("name", id)))
		stock.set_item_metadata(stock.item_count - 1, id)
	stock.item_selected.connect(func(index: int) -> void:
		if _syncing or document == null:
			return
		_begin_edit()
		document.material_id = str(stock.get_item_metadata(index))
		document_changed.emit(document))
	_fields["material"] = stock
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_row(FormRow.new("Material", stock, "", FORM_LABEL_W))


## The layout controls: the parameters `FrameLayouts` generated the frame from, still live.
##
## SHOWN ONLY FOR A GENERATED FRAME, and that is not a limitation — it is the honest scope of the
## control. "Arm length" is a meaningful number for four identical arms radiating from an origin,
## and it is meaningless for a frame somebody has drawn a swept deadcat front end onto: there is no
## single length to set, and a slider that regenerated the arms would silently throw the drawing
## away. So the moment a vertex is dragged, the document stops being generated (the workbench
## clears the tag) and this section is replaced by a button that regenerates deliberately.
func _build_layout_section() -> void:
	var box := _section("layout", "Layout")

	var template := OptionButton.new()
	for id in FrameLayouts.ids():
		template.add_item(str(FrameLayouts.template(id).get("name", id)))
		template.set_item_metadata(template.item_count - 1, id)
	template.item_selected.connect(func(index: int) -> void:
		if _syncing:
			return
		_regenerate(str(template.get_item_metadata(index))))
	_fields["template"] = template
	box.add_child(_labelled("Type", template))

	for spec in [
		{"key": "arm_length_mm", "label": "Arm length", "min": 5.0, "max": 400.0, "step": 1.0},
		{"key": "arm_root_width_mm", "label": "Arm width, root", "min": 1.0, "max": 60.0,
			"step": 0.5},
		{"key": "arm_tip_width_mm", "label": "Arm width, tip", "min": 1.0, "max": 60.0,
			"step": 0.5},
		{"key": "arm_thickness_mm", "label": "Arm stock", "min": 0.1, "max": 12.0, "step": 0.1},
		{"key": "plate_thickness_mm", "label": "Plate stock", "min": 0.1, "max": 8.0,
			"step": 0.1},
		{"key": "plate_side_mm", "label": "Centre plate", "min": 5.0, "max": 200.0,
			"step": 1.0},
		{"key": "standoff_len_mm", "label": "Stack height", "min": 1.0, "max": 80.0,
			"step": 1.0},
		{"key": "standoff_od_mm", "label": "Standoff OD", "min": 3.5, "max": 16.0,
			"step": 0.5},
		{"key": "motor_pitch_mm", "label": "Motor pattern", "min": 1.0, "max": 30.0,
			"step": 0.5},
		{"key": "stack_pitch_mm", "label": "Stack pattern", "min": 1.0, "max": 45.0,
			"step": 0.5},
	]:
		var key := str(spec["key"])
		box.add_child(_slider_row(key, str(spec["label"]), float(spec["min"]),
			float(spec["max"]), float(spec["step"]), func(_number: float) -> void:
				_regenerate(FrameLayouts.layout_id_of(document))))
		if key == "arm_tip_width_mm":
			# Why a narrow tip makes no difference: shown, never clamped (the typed number is kept).
			var tip_note := Label.new()
			DsUi.quiet(tip_note)
			tip_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tip_note.visible = false
			_fields["tip_note"] = tip_note
			box.add_child(tip_note)
			# Generated frames: the air block sits under the arm widths it answers. `_place_air_block` moves it.
			var slot := VBoxContainer.new()
			_fields["air_slot_layout"] = slot
			slot.add_child(_build_air_block())
			box.add_child(slot)

	var alternate := Button.new()
	alternate.text = "Alternate motor directions"
	alternate.pressed.connect(func() -> void:
		if document == null:
			return
		_begin_edit()
		OpsFrame.run_live("frame_alternate_spins", document)
		document_changed.emit(document))
	box.add_child(alternate)

	var balance := Label.new()
	DsUi.quiet(balance)
	balance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fields["balance"] = balance
	box.add_child(balance)


## Item 14, "Air around the frame", under the arm widths: what the drawn shape costs in the air (FrameAir). Built once; filled by
## `refresh_air_now`, which `refresh` schedules (the report flies three throwaway Builds, about a second and a half).
func _build_air_block() -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	block.add_child(Tpl.text("Air around the frame", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	# Item 16: the top-speed and flight-time goals, filled by the sheet the room sits in.
	air_goal_strip = GoalStrip.new("air")
	block.add_child(air_goal_strip)
	var table := FactTable.new([], AIR_LABEL_W, AIR_VALUE_W, AIR_UNIT_W, AIR_TAG_W)
	_fields["air_table"] = table
	block.add_child(table)
	var notes := Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.custom_minimum_size = Vector2(AIR_NOTES_W, 0)
	_fields["air_notes"] = notes
	block.add_child(notes)
	_fields["air_block"] = block
	_air_timer = Timer.new()
	_air_timer.one_shot = true
	_air_timer.wait_time = AIR_SETTLE_S
	_air_timer.timeout.connect(_on_air_timer)
	# Opening the tab: `refresh` ran before the block was in the tree (`_queue_air` skipped it), so fill on entry.
	_air_timer.ready.connect(func() -> void:
		if air_plant != "empty_on_open":
			_queue_air())
	block.add_child(_air_timer)
	return block


## The air block's figures, as `FrameAir.report_of` gives them, for this drawing and `air_build_source`'s aircraft.
## Recomputed only when the drawing or the aircraft changed (the last report is kept in `air_report`).
func refresh_air_now() -> void:
	var table := _fields.get("air_table") as FactTable
	if table == null or document == null:
		return
	var b: Build = air_build_source.call() if air_build_source.is_valid() else null
	var key := hash([var_to_str(document.plates), var_to_str(document.motors), b.fingerprint() if b != null else ""])
	if (key == _air_key or air_plant == "stale_on_width") and not air_report.is_empty():
		return
	_air_key = key
	air_report = FrameAir.report_of(document, air_build_source) if b != null else {"ok": false, "reason": "no aircraft"}
	_fill_air(table, air_report)
	if air_goal_strip != null:
		air_goal_strip.set_air(air_report)


func _fill_air(table: FactTable, rep: Dictionary) -> void:
	table.clear()
	table.notes = []
	var notes := _fields["air_notes"] as Label
	var grey := PackedStringArray()
	var drag: Dictionary = rep.get("drag", {})
	var block: Dictionary = rep.get("blockage", {})
	if not drag.is_empty() and rep.has("cda_lean_low_m2"):
		table.add_fact("Drag area at top speed", _span(float(rep["cda_lean_low_m2"]) * 1e4, float(rep["cda_lean_high_m2"]) * 1e4, 1), "cm²",
			_air_tag(drag), "Cd·A of the drawn silhouettes at the top-speed lean of %.0f°, flat-plate Cd: %s; %s" % [rad_to_deg(float(rep["lean_rad"])), str(drag.get("source", "")), str(drag.get("limit", ""))])
	if str(block.get("tag", "")) == FrameAir.TAG_GREY or block.is_empty():
		table.add_fact("Thrust lost over the arms", "not calculable", "", SourceTag.ABSENT, str(block.get("reason", rep.get("reason", ""))))
		grey.append("Thrust lost: %s." % str(block.get("reason", rep.get("reason", ""))))
	else:
		var pct := 1.0 if air_plant == "loss_as_fraction" else 100.0
		var pushers := (block.get("per_motor", []) as Array).filter(func(m: Dictionary) -> bool: return not bool(m.get("charged", true))).size()
		table.add_fact("Thrust lost over the arms", _span(float(block["loss"]) * pct, float(block.get("loss_high", block["loss"])) * pct, 1), "%", _air_tag(block),
			"%.1f%% of the prop discs is over the frame (mean over the motors%s), x 0.8 (one-point fit) to 1.04 (two-point fit); %s; %s" % [float(block["fraction"]) * 100.0,
				"; %d pusher rotors below the arm not charged" % pushers if pushers > 0 else "", str(block.get("source", "")), str(block.get("limit", ""))])
	if bool(rep.get("ok", false)):
		var fl: Dictionary = rep["flown"]
		var ck: Vector2 = rep["cost_zero_kmh" if air_plant == "rows_from_zero_ref" else "cost_kmh"]
		var cm: Vector2 = rep["cost_zero_min" if air_plant == "rows_from_zero_ref" else "cost_min"]
		var vs := "against the drag the sim flies (%.1f km/h, %.2f min). %s" % [float(fl["top_kmh"]), float(fl["flight_min"]), str(rep.get("condition", ""))]
		var ctag := SourceTag.ESTIMATE if _air_tag(drag) == SourceTag.ESTIMATE or _air_tag(block) == SourceTag.ESTIMATE else SourceTag.DERIVED
		# A cost is what the drawn frame LOSES against the flown one, so it prints positive when the drawing is slower. A negative end
		# is a gain: the drawing has less drag than the sim's calibrated body, and the row says so.
		var cost_sign := -1.0 if air_plant == "cost_sign_flipped" else 1.0
		if minf(ck.x, ck.y) < 0.0 or minf(cm.x, cm.y) < 0.0:
			vs = GAIN_NOTE + " " + vs
		table.add_fact("Top speed cost", _span(cost_sign * ck.x, cost_sign * ck.y, 1), "km/h", ctag, vs)
		table.add_fact("Flight time cost", _span(cost_sign * cm.x, cost_sign * cm.y, 2), "min", ctag, vs)
		var zero := "against a frame with no drag and no blockage (%.1f km/h, %.2f min): no such frame exists; for comparison only" % [float(rep["ref"]["top_kmh"]), float(rep["ref"]["flight_min"])]
		table.add_fact("vs. no frame drag", "%s km/h, %s min" % [_span(float(rep["cost_zero_kmh"].x), float(rep["cost_zero_kmh"].y), 1), _span(float(rep["cost_zero_min"].x), float(rep["cost_zero_min"].y), 2)], "", SourceTag.DERIVED, zero)
	else:
		table.add_fact("Cost in speed and time", "not calculable", "", SourceTag.ABSENT, str(rep.get("reason", "")))
		grey.append("Cost: %s." % str(rep.get("reason", "")))
	for g in ([] if air_plant == "grey_dropped" else drag.get("grey", [])):
		var n := str(g["name"])
		table.add_fact("Drag of the %s" % n, "not calculable", "", SourceTag.ABSENT, str(g["reason"]))
		grey.append("%s: %s." % [n.substr(0, 1).to_upper() + n.substr(1), str(g["reason"])])
	var lines := PackedStringArray()
	for i in table.notes.size():
		lines.append("%s %s" % [Tpl.superscript(i + 1), str(table.notes[i])])
	if not grey.is_empty():
		lines.append("Not calculable, so not in the figures: " + " ".join(grey))
	if bool(rep.get("ok", false)):
		lines.append(str(rep.get("flown_note", "")))
	notes.text = "\n".join(lines)


## A backend part's tag on screen: its inputs are applied outside their tested range, so estimate; otherwise derived.
static func _air_tag(part: Dictionary) -> String:
	return SourceTag.ESTIMATE if str(part.get("tag", "")) == FrameAir.TAG_ESTIMATE else SourceTag.DERIVED


func _on_air_timer() -> void:
	var left := int(air_hold_ms.call()) if air_hold_ms.is_valid() and air_plant != "air_ignores_nudge_run" else 0
	if left > 0 and _air_timer.is_inside_tree():
		_air_timer.start(left / 1000.0)
		return
	_air_timer.wait_time = AIR_SETTLE_S
	refresh_air_now()


## The air block recomputes once the drawing settles: not mid-drag, and not on every keystroke.
func _queue_air() -> void:
	if _air_timer == null or not _air_timer.is_inside_tree():
		return
	if _slider_dragging:
		return
	_air_timer.start(AIR_SETTLE_S)


const GAIN_NOTE := "A negative figure is a gain: the drawn frame has less drag than the calibrated body the sim flies, which covers the whole aircraft."


static func _span(a: float, b: float, places: int) -> String:
	var fmt := "%." + str(places) + "f"
	var x := fmt % a
	var y := fmt % b
	return x if x == y else "%s to %s" % [x, y]


## One arm's own geometry, for the arm that is selected. These act on THAT arm and nothing else,
## which is what makes a deadcat possible: sweep the two front arms forward and leave the rear pair
## where they are.
func _build_arm_section() -> void:
	var box := _section("arm", "Selected arm")
	for spec in [
		{"key": "arm_angle", "label": "Angle", "min": -180.0, "max": 360.0, "step": 0.5},
		{"key": "arm_length", "label": "Length, root point to motor", "min": 1.0, "max": 500.0, "step": 0.5},
		{"key": "arm_root", "label": "Width at root point", "min": 0.5, "max": 80.0, "step": 0.5},
		{"key": "arm_tip", "label": "Width at motor end", "min": 0.5, "max": 80.0, "step": 0.5},
	]:
		box.add_child(_slider_row(str(spec["key"]), str(spec["label"]), float(spec["min"]),
			float(spec["max"]), float(spec["step"]), func(_number: float) -> void: _apply_arm(),
			"°" if str(spec["key"]) == "arm_angle" else "mm"))
	# What the three fields above are measured from, and how it relates to the figures the Arms tab quotes.
	var note := Label.new()
	DsUi.quiet(note)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fields["arm_note"] = note
	box.add_child(note)


## Drawn frames (the stock 5" is one) have no Layout section; their arm widths are edited per arm in "Selected arm", just
## above. The air block goes here for them, always shown, so the drawing's air cost does not wait on a selection.
func _build_drawn_air_slot() -> void:
	var slot := VBoxContainer.new()
	_sections["air"] = slot
	_fields["air_slot_drawn"] = slot
	_content.add_child(slot)


func _place_air_block(generated: bool) -> void:
	if air_plant == "air_only_in_layout":
		generated = true
	var block := _fields["air_block"] as Control
	var want := _fields["air_slot_layout" if generated else "air_slot_drawn"] as Control
	(_fields["air_slot_drawn"] as Control).visible = not generated
	if block.get_parent() != want:
		block.get_parent().remove_child(block)
		want.add_child(block)


## A plate's own properties: what it is for, how thick it is, how high it sits and how big it is.
##
## `z` is the one that turns a top view into an assembly — it is what stacks a top plate above a
## bottom one — and it is unreachable with a mouse in a plan view by definition, which is the
## clearest case in the room for a number rather than a drag.
func _build_plate_section() -> void:
	var box := _section("plate", "Selected plate")

	var role := OptionButton.new()
	for entry in [AirframeDocument.ROLE_BOTTOM, AirframeDocument.ROLE_TOP,
			AirframeDocument.ROLE_ARM, AirframeDocument.ROLE_SIDE, AirframeDocument.ROLE_MID]:
		role.add_item(entry)
	role.item_selected.connect(func(index: int) -> void:
		if _syncing or selected_plate < 0:
			return
		_begin_edit()
		OpsFrame.run_live("frame_set_plate_role", document, {"plate": selected_plate, "role": role.get_item_text(index)})
		document_changed.emit(document))
	_fields["role"] = role
	box.add_child(_labelled("Role", role))

	box.add_child(_slider_row("thickness", "Stock", 0.5, 12.0, 0.1,
		func(value: float) -> void:
			if selected_plate < 0:
				return
			_begin_edit()
			OpsFrame.run_live("frame_set_plate_stock", document, {"plate": selected_plate, "thickness_mm": value})
			document_changed.emit(document)))

	box.add_child(_slider_row("z", "Height", -60.0, 120.0, 0.5,
		func(value: float) -> void:
			if selected_plate < 0:
				return
			_begin_edit()
			OpsFrame.run_live("frame_set_plate_height", document, {"plate": selected_plate, "z_mm": value})
			document_changed.emit(document)))

	# Scale and rotate are RELATIVE, so they read 100% and 0° whatever the plate is: they are
	# gestures with a number attached rather than a property of the plate. A "current scale" would
	# be a lie the moment somebody dragged a corner.
	box.add_child(_slider_row("scale", "Resize", 25.0, 400.0, 1.0,
		func(value: float) -> void:
			if selected_plate < 0:
				return
			_begin_edit()
			OpsFrame.run_live("frame_scale_plate", document, {"plate": selected_plate, "factor": value / 100.0})
			_set_value("scale", 100.0)
			document_changed.emit(document), "%"))

	box.add_child(_slider_row("rotate", "Rotate", -180.0, 180.0, 1.0,
		func(value: float) -> void:
			if selected_plate < 0:
				return
			_begin_edit()
			OpsFrame.run_live("frame_rotate_plate", document, {"plate": selected_plate, "degrees": value})
			_set_value("rotate", 0.0)
			document_changed.emit(document), "°"))


func _build_motor_section() -> void:
	var box := _section("motor", "Selected motor")

	var spin := CheckButton.new()
	spin.text = "Clockwise"
	spin.toggled.connect(func(on: bool) -> void:
		if _syncing or selected_motor < 0:
			return
		_begin_edit()
		OpsFrame.run_live("frame_set_motor_spin", document, {"motor": selected_motor, "clockwise": on})
		document_changed.emit(document))
	_fields["spin"] = spin
	box.add_child(spin)

	box.add_child(_slider_row("tilt", "Tilt", -45.0, 45.0, 0.5,
		func(value: float) -> void:
			if selected_motor < 0:
				return
			_begin_edit()
			OpsFrame.run_live("frame_set_motor_tilt", document, {"motor": selected_motor, "tilt_deg": value})
			document_changed.emit(document), "°"))


# ---------------------------------------------------------------------------
# Showing the open frame
# ---------------------------------------------------------------------------

## Points the column at a document and a selection, and writes every value into its control.
func show_document(
	p_document: AirframeDocument, plate_index: int = -1, motor_index: int = -1
) -> void:
	document = p_document
	selected_plate = plate_index
	selected_motor = motor_index
	refresh()


func refresh() -> void:
	if document == null:
		return
	_syncing = true

	# Written only when it differs: assigning `text` puts the caret back at the start, so every keystroke's own refresh sent the
	# next letter to the front and "abc" came out "cba".
	var name_edit := _fields["name"] as LineEdit
	var shown := RowFacts.display_name(document.name)
	DsUi.set_line_text(name_edit, shown)
	var stock := _fields["material"] as OptionButton
	for index in stock.item_count:
		if str(stock.get_item_metadata(index)) == document.material_id:
			stock.select(index)

	var layout_id := FrameLayouts.layout_id_of(document)
	_sections["layout"].visible = not layout_id.is_empty()
	_place_air_block(not layout_id.is_empty())
	if not layout_id.is_empty():
		var template := _fields["template"] as OptionButton
		for index in template.item_count:
			if str(template.get_item_metadata(index)) == layout_id:
				template.select(index)
		# MEASURED OFF THE DOCUMENT, never read back out of these same boxes. Filling the controls
		# from `_layout_params()` — which reads the controls — would make `refresh` a no-op that
		# preserved whatever the panel last showed, so opening a 200 mm hexacopter would present the
		# previous frame's 110 mm arms and the first slider touch would rebuild it at that size.
		var p := FrameLayouts.params_of(document)
		for key in p:
			if _fields.has(key) and (p[key] is float or p[key] is int):
				_set_value(key, float(p[key]))
		var pad := FrameLayouts.pad_width_mm(p)
		var tip_note := _fields["tip_note"] as Label
		tip_note.visible = float(p["arm_tip_width_mm"]) < pad
		tip_note.text = ("The motor pad is %.1f mm across (the motor's bolt pattern plus an edge margin), so the arm is that wide at the motor. A tip narrower than the pad changes nothing; your %s mm is kept." %
			[pad, String.num(float(p["arm_tip_width_mm"]), 2)])
		var balance := FrameEdits.spin_balance(document)
		(_fields["balance"] as Label).text = ("Motors balanced — the layout can hold heading."
			if absf(balance) < 0.001
			else "Motor directions are unbalanced by %+.0f — it will drift in yaw." % balance)

	var arm := FrameEdits.arm_geometry(document, selected_plate)
	_sections["arm"].visible = not arm.is_empty()
	if not arm.is_empty():
		_set_value("arm_angle", float(arm["angle_deg"]))
		_set_value("arm_length", float(arm["length_mm"]))
		_set_value("arm_root", float(arm["root_width_mm"]))
		_set_value("arm_tip", float(arm["tip_width_mm"]))
		(_fields["arm_note"] as Label).text = _arm_note(selected_plate)

	var has_plate := selected_plate >= 0 and selected_plate < document.plates.size()
	_sections["plate"].visible = has_plate
	if has_plate:
		var plate: Dictionary = document.plates[selected_plate]
		var role := _fields["role"] as OptionButton
		for index in role.item_count:
			if role.get_item_text(index) == str(plate.get("role", "")):
				role.select(index)
		_set_value("thickness", AirframeDocument.plate_thickness_mm(plate))
		_set_value("z", AirframeDocument.plate_z_mm(plate))
		_set_value("scale", 100.0)
		_set_value("rotate", 0.0)

	var has_motor := selected_motor >= 0 and selected_motor < document.motors.size()
	_sections["motor"].visible = has_motor
	if has_motor:
		var motor: Dictionary = document.motors[selected_motor]
		(_fields["spin"] as CheckButton).button_pressed = float(motor.get("spin", 1.0)) > 0.0
		_set_value("tilt", float(motor.get("tilt_deg", 0.0)))

	_syncing = false
	_queue_air()


# ---------------------------------------------------------------------------
# Applying
# ---------------------------------------------------------------------------

## Rebuilds the frame from the layout controls. One function for all ten of them, because they are
## ten parameters of one generator and changing any of them means the same thing.
func _regenerate(layout_id: String) -> void:
	if _syncing or document == null or layout_id.is_empty():
		return
	_begin_edit()
	var entry := FrameLayouts.template(layout_id)
	if entry.is_empty():
		return
	OpsFrame.run_live("frame_regenerate_layout", document, {"layout": layout_id, "params": _layout_params()})
	selected_plate = -1
	selected_motor = -1
	refresh()
	document_changed.emit(document)


## The sentence under the arm fields: they are measured along the arm's own centreline from its root point (under the centre plate),
## and the Arms tab's centre-to-motor and free lengths are the other two lengths of the same arm.
func _arm_note(plate_index: int) -> String:
	var plate: Dictionary = document.plates[plate_index]
	var hold := ArmClamp.hold(document, plate)
	var tip := AirframeDocument.point_of(plate.get("tip_point", [0.0, 0.0]))
	var text := "Measured from the arm's own root point, which is under the centre plate. Centre to motor: %.0f mm." % tip.length()
	if bool(hold["ok"]):
		text += " Free to bend: %.0f mm." % float(hold["free_mm"])
	return text


## The four arm fields, applied together. Together because they describe one quadrilateral: setting
## the length and then the taper as two edits would put an intermediate shape in the undo stack
## that the builder never asked for.
func _apply_arm() -> void:
	if _syncing or selected_plate < 0:
		return
	_begin_edit()
	OpsFrame.run_live("frame_set_arm_geometry", document, {"plate": selected_plate,
		"angle_deg": _value("arm_angle"), "length_mm": _value("arm_length"), "root_mm": _value("arm_root"), "tip_mm": _value("arm_tip")})
	document_changed.emit(document)


## The generator parameters as they now stand on screen, filled in from `FrameLayouts.DEFAULTS`
## wherever the panel has no control.
func _layout_params() -> Dictionary:
	var out: Dictionary = FrameLayouts.params()
	for key in out:
		if _fields.has(key) and out[key] is float:
			out[key] = _value(key)
	out["material_id"] = document.material_id if document != null else out["material_id"]
	return out


## Drives one control the way a builder typing into it does, firing the edit behind it.
##
## Public because it is the only honest way to test the column: the alternative is to call
## `FrameEdits` directly, which proves the arithmetic works and says nothing at all about whether
## the slider labelled "Arm length" is connected to it. The capture tooling drives the room through
## this too, for the same reason.
func set_field(key: String, value: float) -> void:
	if _fields.has(key) and _fields[key] is SpinBox:
		(_fields[key] as SpinBox).value = value


func field_value(key: String) -> float:
	return _value(key)


## The box behind a key, for a caller that needs the control itself rather than its number.
func field_box(key: String) -> SpinBox:
	return _fields.get(key) as SpinBox if _fields.has(key) else null


## Whether a section is on screen — which, for the layout section, is the whole statement about
## what kind of frame is open.
func section_visible(key: String) -> bool:
	return _sections.has(key) and (_sections[key] as Control).visible


# ---------------------------------------------------------------------------
# Widgets
# ---------------------------------------------------------------------------

## A titled group. Its own container so a whole section can be hidden in one line when it has
## nothing to act on.
func _section(key: String, title: String) -> VBoxContainer:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 4)
	panel.add_child(SectionHeading.new(title, "", false))
	_sections[key] = panel
	_content.add_child(panel)
	return panel


## A slider and a number box over the same value.
##
## BOTH, and this is the whole argument of the panel. A slider is how you find out what 130 mm looks
## like without knowing you wanted 130; a box is how you get exactly 137.5 when you do. Wired to
## each other rather than to two copies of the value, so they cannot disagree — the box is
## authoritative and the slider writes through it, which also means the box's step and range are the
## only ones that exist.
func _slider_row(
	key: String,
	label_text: String,
	minimum: float,
	maximum: float,
	step: float,
	on_change: Callable,
	suffix: String = "mm"
) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)

	var header := HBoxContainer.new()
	var caption := Label.new()
	caption.text = label_text
	DsUi.quiet(caption)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(caption)

	var box := SpinBox.new()
	box.min_value = minimum
	SoftRange.soften(box, maximum)
	# A typed number is kept exactly: the box resolves to 0.01 (TYPED_STEP_MM), the arrows still move by the row's step.
	# A box stepped at `step` rounded a typed 5.03 to 5.0 and a 7.3 tip to 7.5 (lothal-shots item15-retest3).
	box.step = TYPED_STEP_MM if plant != "snap_typed" else step
	box.custom_arrow_step = step
	# Focus leaving the box keeps what was typed: Godot 4.7's SpinBox put the old number back when a click went elsewhere.
	box.get_line_edit().focus_exited.connect(box.apply)
	box.suffix = suffix
	box.custom_minimum_size = Vector2(104, 0)
	box.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	header.add_child(box)
	row.add_child(header)

	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.allow_greater = true
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DsUi.style_slider(slider)
	row.add_child(slider)

	# One value, two views: the slider writes into the box and the box drives the change. A slider
	# that emitted its own edit would double every drag — and the two would round differently.
	slider.drag_started.connect(func() -> void:
		_slider_dragging = true
		_slider_recorded = false)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		_slider_dragging = false
		_queue_air())
	slider.value_changed.connect(func(value: float) -> void:
		if _syncing:
			return
		box.value = value)
	box.value_changed.connect(func(value: float) -> void:
		# The box's `min + k * step` leaves float noise (0.37 comes back 0.3699999999999974): the decimal it shows is the value.
		if box.step == TYPED_STEP_MM:
			value = String.num(value, 2).to_float()
		slider.set_value_no_signal(value)
		if _syncing:
			return
		_exact[key] = value
		on_change.call(value))

	_fields[key] = box
	_fields["%s_slider" % key] = slider
	return row


static func _labelled(text: String, control: Control) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	var caption := Label.new()
	caption.text = text
	DsUi.quiet(caption)
	row.add_child(caption)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _value(key: String) -> float:
	if not _fields.has(key) or not _fields[key] is SpinBox:
		return 0.0
	if _exact.has(key):
		return float(_exact[key])
	return float((_fields[key] as SpinBox).value)


## Writes a value in without firing an edit. Both halves, because the slider is set with
## `set_value_no_signal` and would otherwise keep whatever it last showed.
func _set_value(key: String, value: float) -> void:
	if not _fields.has(key) or not _fields[key] is SpinBox:
		return
	var was := _syncing
	_syncing = true
	(_fields[key] as SpinBox).value = value
	_exact[key] = value
	if _fields.has("%s_slider" % key):
		(_fields["%s_slider" % key] as HSlider).set_value_no_signal(
			(_fields[key] as SpinBox).value)
	_syncing = was
