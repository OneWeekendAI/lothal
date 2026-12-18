class_name FormRow
extends VBoxContainer
## T7 row: Label (BODY main, 160 px) | one input with its unit suffix inside | SourceTag (`estimate` while still the default)
## and a "Reset" link once changed | help line (SMALL muted) | validation line (WARNING, with a triangle). One control per value:
## never a slider and a -/+ field together, "(as built)" never in the label, no floating "Default" word.

signal reset_pressed

const LABEL_W := 160

var label_label: Label
var input: Control
var tag: SourceTag
var reset_button: Button
var help_label: Label
var validation_label: Label
var _label_w := LABEL_W


func _init(p_label := "", p_input: Control = null, help := "", label_w := LABEL_W) -> void:
	_label_w = label_w
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(line)
	label_label = Tpl.text(p_label, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	label_label.custom_minimum_size = Vector2(_label_w, 0)
	line.add_child(label_label)
	input = p_input
	if input != null:
		line.add_child(input)
	tag = SourceTag.new(SourceTag.ESTIMATE)
	tag.visible = false
	line.add_child(tag)
	reset_button = Tpl.link_button("Reset")
	reset_button.visible = false
	reset_button.pressed.connect(func() -> void: reset_pressed.emit())
	line.add_child(reset_button)
	help_label = _sub(help, LothalTheme.TEXT_MUTED)
	validation_label = _sub("", LothalTheme.WARNING)


func _sub(text: String, ink: Color) -> Label:
	var l := Tpl.text(text, LothalTheme.FONT_SIZE_SMALL, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - _label_w, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.visible = text != ""
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", _label_w + LothalTheme.SPACE_3)
	margin.add_child(l)
	add_child(margin)
	return l


## `still_default` shows the estimate tag; `changed` shows Reset. A row is one or the other.
func set_state(still_default: bool, changed: bool) -> void:
	tag.visible = still_default and not changed
	reset_button.visible = changed


func set_validation(text: String) -> void:
	validation_label.text = "▲ " + text if text != "" else ""
	validation_label.visible = text != ""
