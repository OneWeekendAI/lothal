class_name ItemPageView
extends VBoxContainer
## The head of an item's page in the Lab dock (lab dock design §2, §3): the page's two summary
## numbers, then ONLY the warnings its row owns — each a short line with a "Why?" that reveals the
## long text — then the page's body (a drawing) filling what is left.
##
## Built for the Airframe pages and meant for every section's: it draws a row from
## `SectionRows.rows` (`row.warnings`, most severe first) and a pair from
## `SectionRows.page_numbers`, and decides nothing itself. No paragraph is on screen until a
## "Why?" is pressed.

const WHY_WIDTH := 420.0

var body: Control

var _numbers: HBoxContainer
var _warnings: VBoxContainer
var _clear: Label
## One entry per shown warning: `{short: Label, button: Button, long: Label}`.
var _entries: Array = []


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	_numbers = HBoxContainer.new()
	_numbers.name = "Numbers"
	_numbers.add_theme_constant_override("separation", LothalTheme.SPACE_4 * 2)
	add_child(_numbers)

	_warnings = VBoxContainer.new()
	_warnings.name = "Warnings"
	_warnings.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_warnings)

	_clear = Label.new()
	_clear.text = "Nothing to fix"
	_clear.add_theme_color_override("font_color", LothalTheme.SUCCESS)
	_warnings.add_child(_clear)


## Puts `control` under the head, taking the rest of the height.
func set_body(control: Control) -> void:
	if body != null and body.get_parent() == self:
		remove_child(body)
	body = control
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(control)


## Shows or hides the head (numbers and warnings), leaving the body — for a room whose body is
## also its own screen outside the dock (the Field room's site view).
func set_head_visible(on: bool) -> void:
	_head_on = on
	_numbers.visible = on and _numbers.get_child_count() > 0
	_warnings.visible = on


var _head_on := true


## `row` from SectionRows.rows; `numbers` as SectionRows.page_numbers returns them.
func show_item(row: Dictionary, numbers: Array) -> void:
	for child in _numbers.get_children():
		_numbers.remove_child(child)
		child.queue_free()
	for pair in numbers:
		_numbers.add_child(_number_tile(str(pair[0]), str(pair[1])))
	_numbers.visible = _head_on and not numbers.is_empty()

	for entry in _entries:
		(entry["box"] as Control).queue_free()
		_warnings.remove_child(entry["box"])
	_entries.clear()
	for w in merged(row.get("warnings", [])):
		_add_warning(w as BuildWarning)
	_clear.visible = _entries.is_empty()


## The list with the "motor out: cannot hold" lines folded into ONE that names the motors: a standard quad says it of
## each of its four, and four identical rows with four identical "Why?" buttons say nothing the first does not. The
## model still emits one per motor (the pin and the arm-count checks read them); only the page folds them.
static func merged(warnings: Array) -> Array:
	var out: Array = []
	var names: Array[String] = []
	var first: BuildWarning = null
	var at := -1
	for w in warnings:
		var entry := w as BuildWarning
		if entry != null and entry.id == &"motor_out_cannot_hold":
			names.append(str(entry.values.get("name", "?")))
			if first == null:
				first = entry
				at = out.size()
				out.append(entry)
		else:
			out.append(w)
	if names.size() > 1:
		var joined := ", ".join(names.slice(0, names.size() - 1)) + " or " + names[names.size() - 1]
		var one := BuildWarning.new(first.severity, first.id,
			"With any one motor out (%s), the aircraft cannot hold level flight." % joined, first.values)
		one.short = "any one motor out (%s): cannot hold" % ", ".join(names)
		out[at] = one
	return out


func _number_tile(caption_text: String, value_text: String) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	var caption := Label.new()
	caption.name = "Caption"
	caption.text = caption_text
	caption.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	caption.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	column.add_child(caption)
	var value := Tpl.text(value_text, LothalTheme.FONT_SIZE_HERO, LothalTheme.TEXT_MAIN)
	value.name = "Value"
	column.add_child(value)
	return column


func _add_warning(w: BuildWarning) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	box.add_child(line)

	# T6: a severity mark (the only coloured thing), a one-line summary in main ink, a "Why ▸" text button that flips to "Why ▾".
	var sev := Notice.Severity.INFO
	if w.severity == BuildWarning.Severity.IMPOSSIBLE:
		sev = Notice.Severity.DANGER
	elif w.severity == BuildWarning.Severity.LIMITING:
		sev = Notice.Severity.WARNING
	var mark := Tpl.text(Notice.MARKS[sev], LothalTheme.FONT_SIZE_SMALL, Notice.mark_ink(sev))
	line.add_child(mark)
	var short := Tpl.text(w.short, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	line.add_child(short)

	var button := Tpl.link_button("Why ▸")
	button.toggle_mode = true
	line.add_child(button)

	var long := Tpl.text(w.long(), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	long.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	long.custom_minimum_size = Vector2(minf(WHY_WIDTH, Tpl.TEXT_MAX_W), 0)
	long.visible = false
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", LothalTheme.SPACE_4)
	indent.add_child(long)
	box.add_child(indent)

	var index := _entries.size()
	button.toggled.connect(func(_on: bool) -> void: toggle_why(index))
	_warnings.add_child(box)
	_entries.append({"box": box, "short": short, "button": button, "long": long})


# ---------------------------------------------------------------------------
# Reads, for tests and captures
# ---------------------------------------------------------------------------

func number_text(index: int) -> String:
	if index >= _numbers.get_child_count():
		return ""
	var tile := _numbers.get_child(index)
	return "%s %s" % [(tile.get_node("Caption") as Label).text, (tile.get_node("Value") as Label).text]


func warning_count() -> int:
	return _entries.size()


func short_text(index: int) -> String:
	return (_entries[index]["short"] as Label).text if index < _entries.size() else ""


func why_text(index: int) -> String:
	return (_entries[index]["long"] as Label).text if index < _entries.size() else ""


func why_visible(index: int) -> bool:
	return index < _entries.size() and (_entries[index]["long"] as Label).visible


## Shows or hides one warning's long text — what its "Why?" does.
func toggle_why(index: int) -> void:
	if index >= _entries.size():
		return
	var long := _entries[index]["long"] as Label
	long.visible = not long.visible
	var button := _entries[index]["button"] as Button
	button.set_pressed_no_signal(long.visible)
	button.text = "Why ▾" if long.visible else "Why ▸"


func clear_text() -> String:
	return _clear.text if _clear.visible else ""
