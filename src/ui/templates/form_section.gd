class_name FormSection
extends VBoxContainer
## T7 section: a SectionHeading, an optional lead, FormRows SPACE_3 apart, at most 560 px wide, and one primary action at
## the bottom right (secondary actions are ordinary bordered buttons, never borderless centred text).

var heading: SectionHeading
var rows: Array[FormRow] = []
var primary: Button
var _rows_box: VBoxContainer
var _action_row: HBoxContainer


func _init(title := "", lead := "", space_above := true, width: int = Tpl.TABLE_MAX_W) -> void:
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	heading = SectionHeading.new(title, lead, space_above)
	add_child(heading)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	_rows_box.custom_minimum_size = Vector2(width, 0)
	add_child(_rows_box)
	_action_row = HBoxContainer.new()
	_action_row.alignment = BoxContainer.ALIGNMENT_END
	_action_row.visible = false
	add_child(_action_row)


func add_row(row: FormRow) -> FormRow:
	rows.append(row)
	_rows_box.add_child(row)
	return row


## The one primary action, bottom right.
func set_primary(text: String) -> Button:
	if primary == null:
		primary = DsUi.button(text, false, true)
		_action_row.add_child(primary)
	primary.text = text
	_action_row.visible = true
	return primary
