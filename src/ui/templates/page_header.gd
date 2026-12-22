class_name PageHeader
extends HBoxContainer
## T1: the top of a part sheet or room. Back button, one TITLE, an optional tab strip, and a right-aligned one-line status.
## One title per page: panels beneath use SectionHeading, never this.

signal back_pressed

var back_button: Button
var title_label: Label
var status_label: Label
var _status_dot: Label


func _init(p_title: String = "", with_back := true, tabs: Control = null) -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_4)
	back_button = DsUi.button("‹  Back")
	back_button.visible = with_back
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	add_child(back_button)
	title_label = Tpl.text(p_title, LothalTheme.FONT_SIZE_TITLE, LothalTheme.TEXT_MAIN)
	add_child(title_label)
	if tabs != null:
		add_child(tabs)
	_status_dot = Tpl.text("●", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_status_dot.visible = false
	add_child(_status_dot)
	status_label = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	# Takes the rest of the bar, right-aligned; a long status WRAPS onto more lines inside that room (it used to be cut with "...", which hid the
	# sentence that says what does not fly), so it never pushes the tabs and never loses words.
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.x = 200.0
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(status_label)


## The status, wrapped to the room it has. `tag_word` (a SourceTag word) adds the coloured dot, else none.
func set_status(text: String, tag_word := "") -> void:
	status_label.text = text.replace("\n", " ")
	var w := SourceTag.normalize(tag_word)
	_status_dot.visible = w != ""
	if w != "":
		_status_dot.add_theme_color_override("font_color", SourceTag.ink(w))
