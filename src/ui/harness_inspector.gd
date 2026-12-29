class_name HarnessInspector
extends VBoxContainer
## What the selected segment is, and the two numbers a builder is allowed to change about it —
## plans/2026-09-10-power-room-design.md §2.1, slice PW5.
##
## **Gauge and length, and nothing else**, which is §2.1's sentence and not a scoping compromise: a
## segment is not a part you buy, it is two numbers and a position in the topology. A third control
## here would have to be a control over something the model does not carry per segment.
##
## ---------------------------------------------------------------------------
## THIS PANEL EDITS NOTHING
## ---------------------------------------------------------------------------
##
## Every control emits `value_edited` and stops. It does not touch the `Harness`, it does not
## recompute a mass, and it does not decide what its own fields should read next — the ROOM applies
## the edit and hands the panel back a state to render. That is the Build-free rule seen from the
## control side, and it is what makes the room's undo able to work at all: a panel that wrote
## straight through would have changed the document before the room could remember what it used
## to be.
##
## ONE SIGNAL CARRYING THE KEY, rather than `gauge_chosen` beside `length_chosen`. Two signals is
## two things the room has to remember to record history for, and W0.7's finding is that the term a
## caller can forget is the term a caller eventually forgets. There is one door; the key rides in it.
##
## ---------------------------------------------------------------------------
## THE DEFAULT IS SHOWN BESIDE WHAT WAS TYPED
## ---------------------------------------------------------------------------
##
## Design §0's whole relaxation is "a labelled default with an editable field beside it", and a
## field that has swallowed its default is not that — it is an invented spec wearing a builder's
## handwriting. So every row says what the parts imply underneath it, and says whether the value in
## the box is authored or derived. `Harness.defaults` is what answers that, for the reason its own
## header gives: a panel recomputing the default would be a second opinion about the aircraft.

## A control changed a value. `key` is one of `Harness`'s six; `value` is an int for a gauge and a
## float for a length. The room records, applies and repaints — see the header.
signal value_edited(key: String, value: Variant)

## A row's "Use default" was pressed. Separate from `value_edited` because clearing an override is
## not the same act as setting one: `Harness` stores absence, and an edit that wrote the default
## back as a number would freeze it at whatever the frame happened to be today.
signal default_restored(key: String)

## The "New ..." button of the capacitor, plug or strap block was pressed: the part category to enter
## (the Design Space opens its creator form). The inspector edits nothing itself.
signal new_part_requested(category: String)

## The width the wrapped prose is laid out to. `HarnessStub`'s constant and its reason: an
## autowrapping Label reports its whole unwrapped string as its minimum width, and the room's
## columns are fitted from minimums.
const WRAP_WIDTH := 300.0

## The room's own column width. Named here rather than in the room because it is this panel's
## minimum that decides it, and a number owned by the thing it measures cannot drift from it.
const COLUMN_WIDTH := 320.0

## Length in millimetres, bounded by what a harness can physically be. The ceiling is a cinelifter's
## arm plus routing and then some; it is a SANITY bound on a typed number, not a model, and it is
## generous on purpose — `Harness.set_value` deliberately stores unclamped, so anything this box
## refuses is a typo rather than a build.
const LENGTH_MIN_MM := 5.0
const LENGTH_MAX_MM := 600.0
const LENGTH_STEP_MM := 1.0

var _title: Label
var _subtitle: Label
var _gauge_row: HBoxContainer
var _gauge_picker: OptionButton
var _gauge_spin: SpinBox
var _gauge_note: Label
var _length_row: HBoxContainer
var _length_spin: SpinBox
var _length_note: Label
var _facts: Label
var _prompt: Label
var _cap_row: HBoxContainer
var _cap_picker: OptionButton
var _cap_note: Label
var _conn_row: HBoxContainer
var _conn_picker: OptionButton
var _conn_note: Label
## Typed capacitor (any uF, V and grams) and typed plug (any family, amps, mOhm and grams), set in place of a
## catalogue row. Applying emits value_edited(capacitor_custom / connector_custom, {...}); never refused.
var cap_typed_row: HBoxContainer
var cap_uf_box: SpinBox
var cap_v_box: SpinBox
var cap_g_box: SpinBox
var cap_apply: Button
var cap_new: Button
var conn_typed_row: HBoxContainer
var conn_family_edit: LineEdit
var conn_a_box: SpinBox
var conn_mohm_box: SpinBox
var conn_g_box: SpinBox
var conn_apply: Button
var conn_new: Button
## Part id behind each connector picker item, index for index ("" is None).
var _conn_ids: Array[String] = []
## Part id behind each picker item, index for index ("" is None).
var _cap_ids: Array[String] = []

## Which of `Harness`'s keys the two controls are currently pointed at, or "" while nothing
## editable is selected. Held so a signal handler knows what it is editing without the row having
## to carry a copy of the key in its own metadata.
var _awg_key := ""
var _length_key := ""
## `Harness.CAPACITOR` while the capacitor is selected, "" otherwise — the same job as the two above.
var _cap_key := ""
## `Harness.CONNECTOR` while the plug is selected, "" otherwise.
var _conn_key := ""


func _init() -> void:
	name = "Harness"
	custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", LothalTheme.SPACE_2)

	_title = Tpl.text("", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	add_child(_title)

	_subtitle = Label.new()
	DsUi.quiet(_subtitle)
	add_child(_subtitle)

	_prompt = Label.new()
	DsUi.quiet(_prompt, LothalTheme.FONT_SIZE_BODY)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.custom_minimum_size = Vector2(WRAP_WIDTH, 0)
	add_child(_prompt)

	_gauge_row = _build_gauge_row()
	add_child(_gauge_row)
	_gauge_note = _note()

	_length_row = _build_length_row()
	add_child(_length_row)
	_length_note = _note()

	_cap_row = _build_cap_row()
	add_child(_cap_row)
	_cap_note = _note()
	_build_cap_typed()

	_conn_row = _build_conn_row()
	add_child(_conn_row)
	_conn_note = _note()
	_build_conn_typed()

	_facts = Label.new()
	DsUi.quiet(_facts, LothalTheme.FONT_SIZE_BODY)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.custom_minimum_size = Vector2(WRAP_WIDTH, 0)
	add_child(_facts)

	show_nothing()


func _build_cap_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)

	var caption := Label.new()
	caption.text = "Part"
	caption.custom_minimum_size = Vector2(56, 0)
	row.add_child(caption)

	# A PICKER OVER THE CATALOG, "None" first. Item ids are indices into `_cap_ids`, because an
	# OptionButton item id is an int and a part id is a string.
	_cap_picker = OptionButton.new()
	_cap_picker.name = "CapacitorPicker"
	_cap_picker.custom_minimum_size = Vector2(150, 0)
	_cap_picker.item_selected.connect(_on_cap_selected)
	row.add_child(_cap_picker)

	row.add_child(_default_button(func() -> void: default_restored.emit(_cap_key)))
	return row


func _typed_box(box_name: String, minimum: float, usual_max: float, step: float, suffix: String, width := 84.0) -> SpinBox:
	var box := SpinBox.new()
	box.name = box_name
	box.min_value = minimum
	SoftRange.soften(box, usual_max)
	box.step = step
	box.suffix = suffix
	box.custom_minimum_size = Vector2(width, 0)
	return box


func _build_cap_typed() -> void:
	cap_typed_row = HBoxContainer.new()
	cap_typed_row.name = "TypedCapacitor"
	cap_typed_row.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	cap_uf_box = _typed_box("TypedUf", 0.0, 2200.0, 1.0, "uF")
	cap_v_box = _typed_box("TypedVolts", 0.0, 63.0, 0.5, "V", 76.0)
	cap_g_box = _typed_box("TypedGrams", 0.0, 50.0, 0.01, "g", 76.0)
	cap_apply = Button.new()
	cap_apply.name = "UseTypedCapacitor"
	cap_apply.text = "Use typed"
	cap_apply.tooltip_text = "Fit a capacitor with exactly these figures in place of a catalogue row. Any value is kept; a rating below the pack's full charge is warned about."
	cap_apply.pressed.connect(func() -> void:
		if _cap_key != "":
			value_edited.emit(Harness.CAPACITOR_CUSTOM, {"name": "Typed %.0f uF %.1f V" % [cap_uf_box.value, cap_v_box.value],
				"capacitance_uf": cap_uf_box.value, "voltage_v": cap_v_box.value, "mass_g": cap_g_box.value}))
	cap_new = Button.new()
	cap_new.name = "NewCapacitor"
	cap_new.text = "New part"
	cap_new.tooltip_text = "Enter a capacitor as a saved part (it joins the list above)."
	cap_new.pressed.connect(func() -> void: new_part_requested.emit("capacitor"))
	for c in [cap_uf_box, cap_v_box, cap_g_box, cap_apply, cap_new]:
		cap_typed_row.add_child(c)
	add_child(cap_typed_row)


func _build_conn_typed() -> void:
	conn_typed_row = HBoxContainer.new()
	conn_typed_row.name = "TypedConnector"
	conn_typed_row.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	conn_family_edit = LineEdit.new()
	conn_family_edit.name = "TypedFamily"
	conn_family_edit.placeholder_text = "family"
	conn_family_edit.custom_minimum_size = Vector2(64, 0)
	conn_a_box = _typed_box("TypedAmps", 0.0, 200.0, 1.0, "A", 76.0)
	conn_mohm_box = _typed_box("TypedMohm", 0.0, 5.0, 0.001, "mOhm", 76.0)
	conn_g_box = _typed_box("TypedGrams", 0.0, 60.0, 0.01, "g", 76.0)
	conn_apply = Button.new()
	conn_apply.name = "UseTypedConnector"
	conn_apply.text = "Use typed"
	conn_apply.tooltip_text = "Fit a plug with exactly these figures in place of a catalogue row. Any value is kept; a rating below the build's current is warned about."
	conn_apply.pressed.connect(func() -> void:
		if _conn_key != "":
			value_edited.emit(Harness.CONNECTOR_CUSTOM, {"name": "Typed %s %.0f A" % [conn_family_edit.text, conn_a_box.value],
				"family": conn_family_edit.text.strip_edges(), "continuous_a": conn_a_box.value,
				"contact_resistance_ohm": conn_mohm_box.value / 1000.0, "mass_g": conn_g_box.value}))
	conn_new = Button.new()
	conn_new.name = "NewConnector"
	conn_new.text = "New part"
	conn_new.tooltip_text = "Enter a plug as a saved part (it joins the list above)."
	conn_new.pressed.connect(func() -> void: new_part_requested.emit("connector"))
	for c in [conn_family_edit, conn_a_box, conn_mohm_box, conn_g_box, conn_apply, conn_new]:
		conn_typed_row.add_child(c)
	add_child(conn_typed_row)


func _build_conn_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)

	var caption := Label.new()
	caption.text = "Part"
	caption.custom_minimum_size = Vector2(56, 0)
	row.add_child(caption)

	_conn_picker = OptionButton.new()
	_conn_picker.name = "ConnectorPicker"
	_conn_picker.custom_minimum_size = Vector2(150, 0)
	_conn_picker.item_selected.connect(_on_conn_selected)
	row.add_child(_conn_picker)

	row.add_child(_default_button(func() -> void: default_restored.emit(_conn_key)))
	return row


func _build_gauge_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)

	var caption := Label.new()
	caption.text = "Gauge"
	caption.custom_minimum_size = Vector2(56, 0)
	row.add_child(caption)

	# A PICKER AND NOT A SPINBOX. The gauges are a table with holes in it — 12, 14, 16, 18, 20, 22,
	# 24, 26, 28 — and a spinbox stepping by one would offer 19 AWG, which `WireGauge` refuses to
	# invent a row for. A control that can express a value the model rejects is a control that
	# produces a hairline and a warning for a keystroke.
	_gauge_picker = OptionButton.new()
	_gauge_picker.custom_minimum_size = Vector2(96, 0)
	for awg in WireGauge.gauges():
		_gauge_picker.add_item("%d AWG" % int(awg), int(awg))
	_gauge_picker.item_selected.connect(_on_gauge_selected)
	row.add_child(_gauge_picker)
	# Any other gauge, typed: the picker lists the common ones, but WireGauge derives the figures for
	# any integer AWG (0 and below are the aught sizes), so a typed gauge is never refused.
	_gauge_spin = SpinBox.new()
	_gauge_spin.name = "AnyGauge"
	_gauge_spin.min_value = -3
	_gauge_spin.max_value = 28
	_gauge_spin.allow_greater = true
	_gauge_spin.allow_lesser = true
	_gauge_spin.step = 1
	_gauge_spin.custom_minimum_size = Vector2(88, 0)
	_gauge_spin.value_changed.connect(_on_gauge_typed)
	row.add_child(_gauge_spin)

	row.add_child(_default_button(func() -> void: default_restored.emit(_awg_key)))
	return row


func _build_length_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)

	var caption := Label.new()
	caption.text = "Length"
	caption.custom_minimum_size = Vector2(56, 0)
	row.add_child(caption)

	_length_spin = SpinBox.new()
	_length_spin.min_value = LENGTH_MIN_MM
	SoftRange.soften(_length_spin, LENGTH_MAX_MM, "This lead length")
	_length_spin.step = LENGTH_STEP_MM
	_length_spin.suffix = "mm"
	_length_spin.custom_minimum_size = Vector2(96, 0)
	_length_spin.value_changed.connect(_on_length_changed)
	row.add_child(_length_spin)

	row.add_child(_default_button(func() -> void: default_restored.emit(_length_key)))
	return row


func _default_button(action: Callable) -> Button:
	var button := Tpl.link_button("Reset")
	button.tooltip_text = ("Forget what was typed here and follow the parts again — the value "
		+ "under the box is what that would be.")
	button.pressed.connect(action)
	return button


func _note() -> Label:
	var label := Label.new()
	DsUi.quiet(label)
	add_child(label)
	return label


# ---------------------------------------------------------------------------
# Rendering — the room hands this panel a state, it never fetches one
# ---------------------------------------------------------------------------

## Nothing is selected. A prompt rather than a blank column: an empty inspector beside a drawing
## reads as a rendering fault, which is the shape `HarnessStub` was written to avoid one level up.
func show_nothing() -> void:
	_awg_key = ""
	_length_key = ""
	_cap_key = ""
	_cap_row.visible = false
	_cap_note.visible = false
	cap_typed_row.visible = false
	_conn_key = ""
	_conn_row.visible = false
	_conn_note.visible = false
	conn_typed_row.visible = false
	_title.text = "Wires"
	_subtitle.text = ""
	_prompt.text = ("Click a wire in the schematic to change its gauge or its length. Every "
		+ "segment is drawn at the gauge and the length this aircraft actually carries.")
	_prompt.visible = true
	_gauge_row.visible = false
	_gauge_note.visible = false
	_length_row.visible = false
	_length_note.visible = false
	_facts.text = ""


## The capacitor. A part, not a segment (§2.1) — so no gauge and no length, but it IS choosable: None,
## or any row of capacitors.json. The picker emits `value_edited(capacitor_id, part_id)`; None is the
## empty string, which `Harness` reads as "nothing fitted" (the same state the §3.4 rule warns about).
func show_capacitor(build: Build) -> void:
	_awg_key = ""
	_length_key = ""
	_conn_key = ""
	_conn_row.visible = false
	_conn_note.visible = false
	conn_typed_row.visible = false
	_cap_key = Harness.CAPACITOR
	var row := build.harness.capacitor_row(build)
	_title.text = "Capacitor"
	_subtitle.text = String(row.get("name", "none fitted"))
	_prompt.text = ("A capacitor is a part, not a segment: it has no gauge and no length. Pick one "
		+ "or none; it stands across the ESC's input pads where it is drawn. The warning list says "
		+ "when none is fitted on a pack that wants one, or when its voltage rating is below the "
		+ "pack's full charge.")
	_prompt.visible = true
	_gauge_row.visible = false
	_gauge_note.visible = false
	_length_row.visible = false
	_length_note.visible = false
	_cap_row.visible = true
	_cap_note.visible = true
	cap_typed_row.visible = true
	var cur_specs: Dictionary = row.get("specs", {})
	cap_uf_box.set_value_no_signal(float(cur_specs.get("capacitance_uf", 0.0)))
	cap_v_box.set_value_no_signal(float(cur_specs.get("voltage_v", 0.0)))
	cap_g_box.set_value_no_signal(float(row.get("mass_g", 0.0)))
	for b in [cap_uf_box, cap_v_box, cap_g_box]:
		SoftRange.refresh(b)

	_cap_picker.clear()
	_cap_ids.clear()
	_cap_picker.add_item("None")
	_cap_ids.append("")
	var fitted := String(build.harness.value(Harness.CAPACITOR, build))
	var selected := 0
	if build.catalog != null:
		for part in build.catalog.list_category("capacitor"):
			var id := String(part.get("part_id", ""))
			_cap_picker.add_item("%s  %.1f g" % [part.get("name", id), float(part.get("mass_g", 0.0))])
			_cap_ids.append(id)
			if id == fitted:
				selected = _cap_ids.size() - 1
	# `select` does not emit, so rendering a state is not an edit (see show_segment).
	_cap_picker.select(selected)
	var default_id := String(Harness.defaults(build)[Harness.CAPACITOR])
	var default_row: Dictionary = build.catalog.get_part(default_id) if build.catalog != null \
		and default_id != "" else {}
	_cap_note.text = _provenance(build.harness, Harness.CAPACITOR,
		String(default_row.get("name", "no capacitor")))

	var specs: Dictionary = row.get("specs", {})
	if row.is_empty():
		_facts.text = ""
		return
	_facts.text = ("%.0f uF, %.0f V, ESR %.0f mOhm, %.1f g, %.1f x %.1f mm can.\n"
		+ "ESR is shown and not modelled: Lothal computes no ripple current.\nSource: %s") % [
		float(specs.get("capacitance_uf", 0.0)), float(specs.get("voltage_v", 0.0)),
		float(specs.get("esr_ohm", 0.0)) * 1000.0, float(row.get("mass_g", 0.0)),
		float(specs.get("diameter_mm", 0.0)), float(specs.get("height_mm", 0.0)),
		PartFacts.shown_source(row)]


## The plug the pack connects through. A part, not a segment: no gauge, no length, but choosable --
## None, or any row of connectors.json. The picker emits `value_edited(connector_id, part_id)`; None is
## the empty string (no plug fitted: no plug mass, and the plug checks stay silent). The rating warning
## and the "does not mate" warning are the existing ones in HarnessChecks, read off whatever is chosen.
func show_connector(build: Build) -> void:
	_awg_key = ""
	_length_key = ""
	_cap_key = ""
	_cap_row.visible = false
	_cap_note.visible = false
	cap_typed_row.visible = false
	_conn_key = Harness.CONNECTOR
	var row := build.harness.connector_row(build)
	_title.text = "Connector"
	_subtitle.text = String(row.get("name", "none fitted"))
	_prompt.text = ("The plug between the pack and the aircraft. Pick one or none; it is weighed at the "
		+ "pack, and the warning list says when its continuous rating is below the current this build "
		+ "draws, or when it does not mate with the pack's own plug.")
	_prompt.visible = true
	_gauge_row.visible = false
	_gauge_note.visible = false
	_length_row.visible = false
	_length_note.visible = false
	_conn_row.visible = true
	_conn_note.visible = true
	conn_typed_row.visible = true
	var cs: Dictionary = row.get("specs", {})
	DsUi.set_line_text(conn_family_edit, String((row.get("catalog", {}) as Dictionary).get("family", HarnessChecks.pack_connector_family(build))))
	conn_a_box.set_value_no_signal(float(cs.get("continuous_a", 0.0)))
	conn_mohm_box.set_value_no_signal(float(cs.get("contact_resistance_ohm", 0.0)) * 1000.0)
	conn_g_box.set_value_no_signal(float(row.get("mass_g", 0.0)))
	for b in [conn_a_box, conn_mohm_box, conn_g_box]:
		SoftRange.refresh(b)

	_conn_picker.clear()
	_conn_ids.clear()
	_conn_picker.add_item("None")
	_conn_ids.append("")
	var fitted := String(build.harness.value(Harness.CONNECTOR, build))
	var selected := 0
	if build.catalog != null:
		for part in build.catalog.list_category("connector"):
			var id := String(part.get("part_id", ""))
			_conn_picker.add_item("%s  %.1f g  %.0f A" % [part.get("name", id),
				float(part.get("mass_g", 0.0)), float((part.get("specs", {}) as Dictionary).get("continuous_a", 0.0))])
			_conn_ids.append(id)
			if id == fitted:
				selected = _conn_ids.size() - 1
	_conn_picker.select(selected)
	var default_id := String(Harness.defaults(build)[Harness.CONNECTOR])
	var default_row: Dictionary = build.catalog.get_part(default_id) if build.catalog != null \
		and default_id != "" else {}
	_conn_note.text = _provenance(build.harness, Harness.CONNECTOR,
		String(default_row.get("name", "no plug")))

	if row.is_empty():
		_facts.text = ""
		return
	var specs: Dictionary = row.get("specs", {})
	var reading := HarnessChecks.draw(build)
	_facts.text = ("%.0f A continuous (burst %.0f A is shown, never used as a limit), pair %.1f g with "
		+ "half carried on the aircraft, contact %.2f mOhm (class-typical).\nThis build draws %.1f A "
		+ "sustained and peaks at %.0f A. Family %s; the pack terminates in %s.\nSource: %s") % [
		float(specs.get("continuous_a", 0.0)), float(specs.get("burst_a", 0.0)), float(row.get("mass_g", 0.0)),
		float(specs.get("contact_resistance_ohm", 0.0)) * 1000.0,
		float(reading["sustained_a"]), float(reading["peak_a"]),
		String((row.get("catalog", {}) as Dictionary).get("family", "")),
		HarnessChecks.pack_connector_family(build), PartFacts.shown_source(row)]


## A wire segment: what it is, what it carries, and the two boxes.
##
## `segment` is one entry of `HarnessChecks.segments` — the SAME list the ampacity check walks and
## the schematic draws. The panel does not look a segment up by id and it does not know how many
## there are; it renders the record it is handed, so a segment added to that list one day appears
## here with no edit to this file.
func show_segment(build: Build, segment: Dictionary) -> void:
	var id := String(segment["id"])
	_awg_key = Harness.MAIN_LEAD_AWG if id == "main_lead" else Harness.MOTOR_LEAD_AWG
	_length_key = Harness.MAIN_LEAD_LENGTH_MM if id == "main_lead" \
		else Harness.MOTOR_LEAD_LENGTH_MM

	_title.text = String(segment["label"])
	_subtitle.text = "%d conductors" % int(segment["conductors"])
	_prompt.visible = false
	_gauge_row.visible = true
	_gauge_note.visible = true
	_length_row.visible = true
	_length_note.visible = true
	_cap_key = ""
	_cap_row.visible = false
	_cap_note.visible = false
	cap_typed_row.visible = false
	_conn_key = ""
	_conn_row.visible = false
	_conn_note.visible = false
	conn_typed_row.visible = false

	var awg := int(segment["awg"])
	# `set_pressed_no_signal`'s reason, in the two shapes this panel has: rendering a state must not
	# look like a builder editing it. Without these the room would record an undo step and re-emit
	# `document_changed` every time it repainted, which is an infinite loop with a history in it.
	var index := _gauge_picker.get_item_index(awg)
	if index >= 0:
		_gauge_picker.select(index)
	else:
		_gauge_picker.select(-1)
	_gauge_spin.set_value_no_signal(awg)
	_length_spin.set_value_no_signal(float(segment["length_mm"]))

	var harness := build.harness
	var defaults := Harness.defaults(build)
	_gauge_note.text = _provenance(harness, _awg_key, "%d AWG" % int(defaults[_awg_key]))
	_length_note.text = _provenance(harness, _length_key,
		"%.0f mm" % float(defaults[_length_key]))

	# WHAT THE TWO NUMBERS BUY, in the units the warning list uses. Read off `WireGauge` — the same
	# table the ampacity check reads — rather than restated here, so a gauge that reads 16 A in the
	# list cannot read 15 A in this panel.
	var length_m := float(segment["length_mm"]) / 1000.0
	_facts.text = "Rated %.1f A. %.1f mOhm per conductor over %.0f mm, %.1f g of wire." % [
		WireGauge.ampacity_a(awg), WireGauge.resistance_ohm(awg, length_m) * 1000.0,
		float(segment["length_mm"]), int(segment["conductors"]) * WireGauge.mass_g(awg, length_m)]


## "yours, the parts say X" or "from the parts". The sentence design §0 asks every rough default to
## carry, and the reason `Harness.defaults` is public.
static func _provenance(harness: Harness, key: String, default_text: String) -> String:
	return "authored — the parts imply %s" % default_text if harness.has_override(key) \
		else "from the parts (%s)" % default_text


func _on_conn_selected(index: int) -> void:
	if _conn_key == "" or index < 0 or index >= _conn_ids.size():
		return
	value_edited.emit(_conn_key, _conn_ids[index])


func _on_cap_selected(index: int) -> void:
	if _cap_key == "" or index < 0 or index >= _cap_ids.size():
		return
	value_edited.emit(_cap_key, _cap_ids[index])


func _on_gauge_selected(index: int) -> void:
	if _awg_key == "":
		return
	value_edited.emit(_awg_key, _gauge_picker.get_item_id(index))


func _on_gauge_typed(value: float) -> void:
	if _awg_key == "":
		return
	value_edited.emit(_awg_key, int(value))


func _on_length_changed(value: float) -> void:
	if _length_key == "":
		return
	value_edited.emit(_length_key, value)
