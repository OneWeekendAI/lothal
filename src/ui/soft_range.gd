class_name SoftRange
extends RefCounted
## Limits policy: a number box never refuses a value for being large. The old cap becomes the box's "usual" top; past it the
## value is KEPT and the box turns amber with a tooltip saying so. Only a true impossibility (the box's min) still stops a value.

const AMBER := Color(1.0, 0.72, 0.25)
## The finest a typed number is held to; far below anything a person types.
const TYPED_STEP := 0.000001


## Opens a SpinBox upward (allow_greater) and arms the amber "outside the usual range" cue past `usual_max`.
static func soften(box: SpinBox, usual_max: float, what := "") -> SpinBox:
	box.max_value = usual_max
	box.allow_greater = true
	box.set_meta("usual_max", usual_max)
	box.set_meta("usual_what", what)
	box.value_changed.connect(func(_v: float) -> void: refresh(box))
	box.changed.connect(func() -> void: refresh(box))
	refresh(box)
	return box


## A box that keeps the exact number it is given or typed: it resolves to TYPED_STEP and only the arrows move by `arrow`.
## A box stepped at `arrow` showed 112.5 A as 113 and snapped a typed 3.75 to 4. Read it through `typed()`.
static func keep_typed(box: SpinBox, arrow: float) -> SpinBox:
	box.step = TYPED_STEP
	box.custom_arrow_step = arrow
	var edit := box.get_line_edit()
	# Focus leaving the box keeps what was typed.
	edit.focus_exited.connect(box.apply)
	# The box writes "1500.0"; the ".0" is taken off each time it does.
	box.value_changed.connect(func(_v: float) -> void: tidy(box))
	edit.editing_toggled.connect(func(_on: bool) -> void: tidy(box))
	# Deferred: a text set while the field is being drawn is stored but not drawn again.
	edit.draw.connect(func() -> void:
		if not edit.is_editing():
			tidy.call_deferred(box))
	return box


## Sets the box from code, showing only the digits the value needs.
static func show_value(box: SpinBox, value: float) -> void:
	box.set_value_no_signal(value)
	var text := String.num(box.value, 6).trim_suffix(".0")
	box.get_line_edit().text = text if box.suffix == "" else "%s %s" % [text, box.suffix]


## Takes the ".0" off a whole number the box has just written.
static func tidy(box: SpinBox) -> void:
	var edit := box.get_line_edit()
	var parts := edit.text.split(" ", true, 1)
	if parts[0].ends_with(".0"):
		parts[0] = parts[0].trim_suffix(".0")
		edit.text = " ".join(parts)


## A value without the box's float noise (70.6 can come back as 70.60000000000001).
static func typed(value: float) -> float:
	return String.num(value, 6).to_float()


static func is_unusual(box: SpinBox) -> bool:
	return box.has_meta("usual_max") and box.value > float(box.get_meta("usual_max"))


## Re-evaluates the cue (also called after a value is set from code, where value_changed may not fire).
static func refresh(box: SpinBox) -> void:
	var edit := box.get_line_edit()
	if is_unusual(box):
		edit.add_theme_color_override("font_color", AMBER)
		box.tooltip_text = "%s is past the usual range (up to %s). Kept as typed; check it is what you mean." % [
			str(box.get_meta("usual_what")) if str(box.get_meta("usual_what")) != "" else "This value",
			String.num(float(box.get_meta("usual_max")))]
	else:
		edit.remove_theme_color_override("font_color")


## The warning text for a value past its usual range, or "" (for callers that list warnings in a label).
static func note(box: SpinBox) -> String:
	refresh(box)
	return box.tooltip_text if is_unusual(box) else ""
