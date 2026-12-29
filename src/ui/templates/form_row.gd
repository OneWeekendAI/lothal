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
var yours_label: Label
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
	# A long label wraps inside its width instead of widening the row past its column.
	label_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(label_label)
	input = p_input
	if input != null:
		line.add_child(input)
	tag = SourceTag.new(SourceTag.ESTIMATE)
	tag.visible = false
	line.add_child(tag)
	yours_label = Tpl.text("yours", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	yours_label.visible = false
	line.add_child(yours_label)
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
	# The help line takes whatever the row's column offers, so it is not wrapped at a few words in a wide column.
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.visible = text != ""
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", _label_w + LothalTheme.SPACE_3)
	margin.add_child(l)
	add_child(margin)
	return l


## `still_default` shows the estimate tag, but only when `default_is_estimate`: a setting at its default is not an estimate
## unless the default stands for an estimated real-world value (stack standoffs, camera uptilt). `changed` shows "yours" and Reset.
func set_state(still_default: bool, changed: bool, default_is_estimate := true) -> void:
	var untagged := SourceTag.field(label_label.text, SourceTag.ESTIMATE) == SourceTag.UNTAGGED
	tag.visible = still_default and not changed and default_is_estimate and not untagged
	yours_label.visible = changed
	reset_button.visible = changed


func set_validation(text: String) -> void:
	validation_label.text = "▲ " + text if text != "" else ""
	validation_label.visible = text != ""
