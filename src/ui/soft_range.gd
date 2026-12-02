class_name SoftRange
extends RefCounted
## Limits policy: a number box never refuses a value for being large. The old cap becomes the box's "usual" top; past it the
## value is KEPT and the box turns amber with a tooltip saying so. Only a true impossibility (the box's min) still stops a value.

const AMBER := Color(1.0, 0.72, 0.25)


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
