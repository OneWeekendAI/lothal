class_name EditableFactRow
extends VBoxContainer
## T8: a FactTable row the user may override (the mass sheet). Label | value as TEXT | Unit | SourceTag | one action link.
## Catalogue and derived values are READ-ONLY until the user chooses "Use my number", which opens an inline SpinBox with a
## Set button; `committed(id, value)` fires on Set. After an edit the tag is `measured` and the link is "Reset". A
## `not sourced` row shows "—" and a "Weigh it" link, never 0.0. `cancelled` and `reset(id)` mirror it.

signal committed(id: String, value: float)
signal reset(id: String)

const OVERRIDE_TEXT := "Use my number"
const WEIGH_TEXT := "Weigh it"

var id := ""
var value_label: Label
var tag: SourceTag
var action: Button
var reset_button: Button
var spin: SpinBox
var set_button: Button
var editing := false
var _value_text := "—"
var _readonly := false
var _tag_word := SourceTag.NOT_SOURCED
var _grams := -1.0
var _row: HBoxContainer


## `grams` < 0 or `tag_word` "not sourced" means unknown. `readonly` rows (adjustments) have no action.
func _init(p_id: String, label: String, grams: float, tag_word: String, basis := "", readonly := false) -> void:
	id = p_id
	_readonly = readonly
	_tag_word = SourceTag.normalize(tag_word)
	if _tag_word == "":
		_tag_word = SourceTag.ESTIMATE
	_grams = grams
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_row)
	var name_cell := Tpl.text(label)
	name_cell.custom_minimum_size = Vector2(FactTable.LABEL_W, 0)
	name_cell.tooltip_text = Tpl.user_text(basis)
	name_cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row.add_child(name_cell)
	var unknown := _tag_word == SourceTag.NOT_SOURCED or grams < 0.0
	_value_text = "—" if unknown else ("%.1f" % grams)
	value_label = Tpl.text(_value_text, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(FactTable.VALUE_W, 0)
	_row.add_child(value_label)
	var unit_cell := Tpl.text("" if unknown else "g")
	unit_cell.custom_minimum_size = Vector2(FactTable.UNIT_W, 0)
	_row.add_child(unit_cell)
	var tag_cell := HBoxContainer.new()
	tag_cell.custom_minimum_size = Vector2(FactTable.TAG_W, 0)
	tag = SourceTag.new(SourceTag.NOT_SOURCED if unknown else _tag_word)
	tag.tooltip_text = Tpl.user_text(basis)
	tag_cell.add_child(tag)
	_row.add_child(tag_cell)
	action = Tpl.link_button("")
	action.visible = not readonly
	var is_measured := _tag_word == SourceTag.MEASURED
	action.text = WEIGH_TEXT if unknown else ("Change" if is_measured else OVERRIDE_TEXT)
	action.pressed.connect(begin_edit)
	_row.add_child(action)
	reset_button = Tpl.link_button("Reset")
	reset_button.visible = is_measured and not readonly
	reset_button.pressed.connect(func() -> void: reset.emit(id))
	_row.add_child(reset_button)


## The value as shown: "—" when unknown, never "0.0".
func shown_value() -> String:
	return value_label.text


func begin_edit() -> void:
	if _readonly or editing:
		return
	editing = true
	spin = SpinBox.new()
	spin.min_value = 0.0
	spin.max_value = 100000.0
	spin.allow_greater = true
	spin.step = 0.01
	spin.suffix = "g"
	spin.set_value_no_signal(maxf(_grams, 0.0))
	set_button = DsUi.button("Set", false, true)
	set_button.pressed.connect(commit)
	var edit_row := HBoxContainer.new()
	edit_row.name = "EditRow"
	edit_row.alignment = BoxContainer.ALIGNMENT_END
	edit_row.add_child(spin)
	edit_row.add_child(set_button)
	var cancel := Tpl.link_button("Cancel")
	cancel.pressed.connect(cancel_edit)
	edit_row.add_child(cancel)
	add_child(edit_row)
	action.visible = false


func commit() -> void:
	if not editing:
		return
	committed.emit(id, spin.value)


func cancel_edit() -> void:
	if not editing:
		return
	editing = false
	var edit_row := get_node_or_null("EditRow")
	if edit_row != null:
		remove_child(edit_row)
		edit_row.queue_free()
	action.visible = not _readonly
