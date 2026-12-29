class_name BodyBlock
extends VBoxContainer
## "Round sharp corners" (frame work item 7), on the Arms tab right under the strength map: the body plates' sharp inside corners have no bounded stress
## concentration, so the map ringed them and no margin can be given. This block rounds them, on the plate chosen (an "All body plates" choice and each body plate
## by its name), to `BodyPlates.rounding_radius_mm` (the cutter's radius), and says that radius and where it comes from. It does nothing by itself: the owner
## (`round_requested`) draws the change as ONE undo step on a copy of the drawing.
##
## The button is disabled, with the reason beside it, when there is no body plate, nothing is sharp, or the drawing cannot be edited here.

## "Round sharp corners" pressed: the body plate indices to round (every body plate when empty).
signal round_requested(plates: Array)
signal changed

const STEP_NAME := "Round sharp corners"
const NO_BODY := "There is no body plate drawn, so there is nothing to round."
const NOTHING_SHARP := "No sharp inside corner on the body plates: nothing to round."
const NOT_EDITABLE := "This drawing cannot be edited here (swap the frame back to the design's own to round its corners)."

var picker: OptionButton
var round_button: Button
var _lead: Label
var _note: Label
## What the last press did (item 7f): its own line, never replaced by the button's disabled reason.
var _result_label: Label
var _result := ""
## The drawing `_result` was said for (a hash of its plates); RESULT_PENDING until the next `set_data` hands it over.
var _result_sig := 0
const RESULT_PENDING := -1
var _plates: Array = []   ## the body plate index behind each picker item after "All body plates"
var _sharp: Array = []    ## the sharp-corner count of each of those, same order
var _radius_text := ""


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_lead = _wrapped(LothalTheme.TEXT_MUTED)
	add_child(_lead)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(row)
	picker = OptionButton.new()
	picker.focus_mode = Control.FOCUS_ALL
	picker.item_selected.connect(func(_i: int) -> void: _refresh_button())
	row.add_child(picker)
	round_button = Button.new()
	round_button.text = "Round sharp corners"
	round_button.focus_mode = Control.FOCUS_ALL
	round_button.pressed.connect(_on_pressed)
	row.add_child(round_button)
	_note = _wrapped(LothalTheme.TEXT_MUTED)
	add_child(_note)
	_result_label = _wrapped(LothalTheme.TEXT_MUTED)
	add_child(_result_label)


static func _wrapped(ink: Color) -> Label:
	var l := Tpl.text("", LothalTheme.FONT_SIZE_BODY, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


## Reads the drawing: which body plates there are and how many sharp inside corners each has. `can_edit` is whether the owner can draw the change.
func set_data(document: AirframeDocument, can_edit: bool) -> void:
	var keep := selected_plate()
	_plates = []
	_sharp = []
	picker.clear()
	picker.add_item("All body plates")
	if document != null:
		for idx in BodyPlates.body_indices(document):
			var n := BodyPlates.sharp_corners(document, int(idx)).size()
			_plates.append(int(idx))
			_sharp.append(n)
			picker.add_item("%s: %s" % [ReadyToCut.plate_label(document, int(idx)), ("%d sharp" % n) if n > 0 else "none sharp"])
	var at := 0
	if keep >= 0 and _plates.has(keep):
		at = _plates.find(keep) + 1
	picker.select(at)
	_radius_text = BodyPlates.rounding_radius_text(document) if document != null else ""
	_radius_mm = BodyPlates.rounding_radius_mm(document) if document != null else NAN
	_lead.text = "Rounds every sharp inside corner of the chosen body plate to %s." % _radius_text if _radius_text != "" else ""
	round_button.tooltip_text = "Rounds each sharp inside corner to a radius of %s. One undo step; nothing changes until you press it." % _radius_text if _radius_text != "" else ""
	_can_edit = can_edit
	visible = document != null and not _plates.is_empty()
	# Item 7d H: what the last press did holds only for the drawing it was done on. The first drawing after a press is that drawing; any other (an Undo,
	# a Redo, the next edit) clears it, so "Rounded 1 sharp corner" never stays up beside a corner that is sharp again.
	var sig := hash(document.plates) if document != null else 0
	if _result != "":
		if _result_sig == RESULT_PENDING:
			_result_sig = sig
		elif _result_sig != sig:
			_result = ""
	_refresh_button()


var _can_edit := false
var _radius_mm := NAN


## The words for a successful press: "Rounded 1 sharp corner to 0.79 mm." (the radius the drawing's bit gives).
func rounded_words(n: int) -> String:
	return "Rounded %d sharp corner%s to %s mm." % [n, "" if n == 1 else "s", "%.2f" % _radius_mm if is_finite(_radius_mm) else "?"]


## The body plate chosen, or -1 for "All body plates".
func selected_plate() -> int:
	var i := picker.selected - 1
	return int(_plates[i]) if i >= 0 and i < _plates.size() else -1


## Sharp inside corners on what is chosen.
func sharp_count() -> int:
	var sel := picker.selected - 1
	var n := 0
	for i in _plates.size():
		if sel < 0 or sel == i:
			n += int(_sharp[i])
	return n


## Why the button is off ("" when it is on).
func disabled_reason() -> String:
	if _plates.is_empty():
		return NO_BODY
	if sharp_count() == 0:
		return NOTHING_SHARP
	if not _can_edit:
		return NOT_EDITABLE
	return ""


func _refresh_button() -> void:
	var why := disabled_reason()
	round_button.disabled = why != ""
	_note.text = why
	_note.visible = why != ""
	_result_label.text = _result
	_result_label.visible = _result != ""
	changed.emit()


## What the last press did, shown under the button until the next change of what is chosen.
func set_result(text: String) -> void:
	_result = text
	_result_sig = RESULT_PENDING
	_refresh_button()


func note_text() -> String:
	return _note.text


## What the last press did ("" when nothing is said), shown on its own line.
func result_text() -> String:
	return _result_label.text if _result_label.visible else ""


func _on_pressed() -> void:
	if round_button.disabled:
		return
	var sel := selected_plate()
	round_requested.emit([] if sel < 0 else [sel])


## The one way "Round sharp corners" changes a design: on a COPY of its drawing, adopted as ONE undo step named "Round sharp corners". `{ok, rounded, reason}`; a
## refusal changes nothing.
static func round_on(session: DesignSession, plates: Array) -> Dictionary:
	if not session.frame_editable():
		return {"ok": false, "rounded": 0, "reason": NOT_EDITABLE}
	var copy := AirframeDocument.from_dictionary(session.frame_document().to_dictionary())
	var n := BodyPlates.round_sharp_corners(copy, plates)
	if n == 0:
		return {"ok": false, "rounded": 0, "reason": "No sharp inside corner could be rounded (a slot's end or an edge too short for the radius stays as it is, and stays flagged)."}
	JointStrength.sync_arm_bolt_screws(copy)
	if not Ops.run("adopt_frame_document", OpCtx.for_session(session), {"frame": copy.to_dictionary(), "push_undo": true, "step": STEP_NAME})["ok"]:
		return {"ok": false, "rounded": 0, "reason": NOT_EDITABLE}
	return {"ok": true, "rounded": n, "reason": ""}
