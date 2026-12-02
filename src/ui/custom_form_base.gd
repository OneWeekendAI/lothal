class_name CustomFormBase
extends AcceptDialog
## The shared body of the four batch-5 creators (capacitor, mount, strap, connector): a two-column form, a
## problems label, and the save path every Design Space form shares (confirmed -> submit -> re-show on a
## refusal). A subclass adds its rows in `_init` through `_row` / `_number` and implements `_make_record`
## (build the catalogue-shaped record from the boxes) and `_store` (the CustomParts document to add to).
## Typed boxes are SoftRange'd: past the old/usual figure they turn amber with a note, they never clamp.

signal part_saved(part_id: String)

## Where the document is read and written; the Design Space points it at its own parts file.
var path: String = CustomParts.SAVE_PATH
var name_edit := LineEdit.new()
var source_edit := LineEdit.new()
var problems_label := Label.new()
var _grid := GridContainer.new()
var _last_problems: Array[String] = []


func _init(form_title: String, save_text: String) -> void:
	title = form_title
	ok_button_text = save_text
	confirmed.connect(_on_confirmed)
	var root := VBoxContainer.new()
	add_child(root)
	_grid.columns = 2
	root.add_child(_grid)
	name_edit.name = "Name"
	_row("Name", name_edit)
	source_edit.name = "Source"
	source_edit.placeholder_text = "where these numbers came from"
	source_edit.text = "typed by me"
	_row("Source", source_edit)
	problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems_label.custom_minimum_size = Vector2(420, 0)
	DsUi.warn(problems_label)
	problems_label.add_theme_color_override("font_color", LothalTheme.WARNING)
	problems_label.visible = false
	root.add_child(problems_label)


func _row(label_text: String, editor: Control) -> void:
	var label := Label.new()
	label.text = label_text
	_grid.add_child(label)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(editor)


## A typed number box: `minimum` is the least meaningful value, `usual_max` the top of the usual span
## (past it: amber, never clamped). Named so a test can type into it.
func _number(box_name: String, label_text: String, minimum: float, usual_max: float, step: float,
		value: float, tip: String) -> SpinBox:
	var box := SpinBox.new()
	box.name = box_name
	box.min_value = minimum
	SoftRange.soften(box, usual_max)
	box.step = step
	box.value = value
	box.tooltip_text = tip
	box.custom_minimum_size = Vector2(140, 0)
	_row(label_text, box)
	return box


func _make_record() -> Dictionary:
	return {}


func _store() -> CustomParts:
	return null


func problems() -> Array[String]:
	return _last_problems


## Builds the record and asks the store to accept it; returns the refusals (empty means saved).
func submit() -> Array[String]:
	var document := _store()
	var record := _make_record()
	_last_problems = document.add(record)
	if not _last_problems.is_empty():
		problems_label.text = "\n".join(_last_problems)
		problems_label.visible = true
		return _last_problems
	problems_label.visible = false
	document.save(path)
	part_saved.emit(str(record["part_id"]))
	hide()
	return _last_problems


func _on_confirmed() -> void:
	if not submit().is_empty():
		show()
