class_name GoalsForm
extends Control
## Frame work item 16, the short goals form: what the frame is for and the builder's own targets (`FrameGoals`). Shown once when a new
## drone starts (skippable) and from the frame sheet's header ("Goals") at any time after.
##
## Every box starts EMPTY unless a target is already set: the app proposes no number. An empty box is no target. A box that is not a
## number above zero is not stored and says so under it (a warning: Save still saves the rest, nothing is blocked or clamped).

signal saved(record: Dictionary)
signal skipped

var section: FormSection
var purpose_picker: OptionButton
## FrameGoals key -> LineEdit.
var inputs := {}
var rows := {}
var skip_button: Button
var _panel: PanelContainer


func _init(given: Dictionary = {}) -> void:
	name = "GoalsForm"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", DsUi.panel_style())
	centre.add_child(_panel)
	section = FormSection.new("Frame goals", "Your own targets. Leave a box empty for no target: the app sets none for you. Change them later from Goals on the frame sheet.", false)
	_panel.add_child(section)
	purpose_picker = OptionButton.new()
	purpose_picker.name = "Purpose"
	purpose_picker.add_item("Not set")
	for id in FrameGoals.PURPOSES:
		purpose_picker.add_item(FrameGoals.purpose_label(id))
	var clean := FrameGoals.normalise(given)
	purpose_picker.select(FrameGoals.PURPOSES.find(str(clean.get("purpose", ""))) + 1)
	section.add_row(FormRow.new("What it is for", purpose_picker))
	var helps := {
		FrameGoals.AUW: "All-up mass: compared with the Mass readout.",
		FrameGoals.PAYLOAD: "What it must carry: compared with the payload fitted.",
		FrameGoals.TOP_SPEED: "Compared with the Top speed readout.",
		FrameGoals.FLIGHT: "Compared with the Flight readout.",
		FrameGoals.CRASH: "Every crash on the Crash block is worked out at this speed.",
	}
	for k in FrameGoals.KEYS:
		var edit := LineEdit.new()
		edit.name = "Goal_" + k
		edit.custom_minimum_size = Vector2(90, 0)
		edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		edit.placeholder_text = "none"
		edit.text = _text(clean.get(k, NAN))
		var unit := Tpl.text(str(FrameGoals.FIELDS[k]["unit"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		box.add_child(edit)
		box.add_child(unit)
		var row := FormRow.new(str(FrameGoals.FIELDS[k]["label"]), box, str(helps[k]))
		section.add_row(row)
		inputs[k] = edit
		rows[k] = row
		edit.text_changed.connect(func(_t: String) -> void: _check(k))
	skip_button = DsUi.button("Skip")
	skip_button.name = "Skip"
	skip_button.pressed.connect(skip)
	section._action_row.add_child(skip_button)
	section.set_primary("Save goals").pressed.connect(save)


static func _text(v: Variant) -> String:
	if not (v is float or v is int) or is_nan(float(v)):
		return ""
	return str(snappedf(float(v), 0.01)).trim_suffix(".0")


## The value typed in `k`'s box: NAN when empty, INF when it is not a number above zero.
func value_of(k: String) -> float:
	var t := (inputs[k] as LineEdit).text.strip_edges()
	if t == "":
		return NAN
	if not t.is_valid_float() or not is_finite(t.to_float()) or t.to_float() <= 0.0:
		return INF
	return t.to_float()


func _check(k: String) -> void:
	(rows[k] as FormRow).set_validation("Not a number above zero: this goal is left unset." if value_of(k) == INF else "")


## The record the boxes hold now (bad boxes left out).
func current_record() -> Dictionary:
	var out := {}
	if purpose_picker.selected > 0:
		out["purpose"] = FrameGoals.PURPOSES[purpose_picker.selected - 1]
	for k in FrameGoals.KEYS:
		var v := value_of(k)
		if not is_nan(v) and v != INF:
			out[k] = v
	return FrameGoals.normalise(out)


## Sets a box from code (tests and the capture script): `text` as typed.
func type_in(k: String, text: String) -> void:
	(inputs[k] as LineEdit).text = text
	_check(k)


func save() -> void:
	for k in FrameGoals.KEYS:
		_check(k)
		if GoalStrip.plant == "bad_box_blocks" and value_of(k) == INF:
			return
	saved.emit(current_record())


func skip() -> void:
	skipped.emit()
