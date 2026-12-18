class_name SectionHeading
extends VBoxContainer
## T2: the only heading inside a page. Sentence case, SUBTITLE, TEXT_MAIN, SPACE_6 above (not for the first one on a
## page), SPACE_2 below, no rule; an optional one-line lead in BODY TEXT_MUTED.

var title_label: Label
var lead_label: Label


func _init(p_text: String = "", p_lead: String = "", space_above := true) -> void:
	add_theme_constant_override("separation", 0)
	if space_above:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_6)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(gap)
	title_label = Tpl.text(p_text, LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	add_child(title_label)
	lead_label = Tpl.text(p_lead, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	lead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lead_label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W if p_lead != "" else 0, 0)
	lead_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lead_label.visible = p_lead != ""
	add_child(lead_label)
	var below := Control.new()
	below.custom_minimum_size = Vector2(0, LothalTheme.SPACE_2)
	below.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(below)
