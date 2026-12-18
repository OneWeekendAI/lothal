class_name DocSection
extends VBoxContainer
## T5: anything explanatory, such as sources, method and caveats. An optional SectionHeading, then paragraphs at BODY, muted,
## line spacing about 1.45, about 70 characters wide, left aligned, SPACE_3 apart. Sources collapse to a short list, one per
## line, faint. Emphasis is a bold word, never CAPS, and prose is never WARNING coloured (that is a Notice's job).
## Collapsed form: when it has more than three paragraphs and `set_collapsible` is on, it shows the first sentence and "More ▸".

var width := Tpl.TEXT_MAX_W
var paragraphs: Array[Label] = []
var _collapsible := false
var _expanded := false
var _summary: Label
var _more: Button
var _body: VBoxContainer
## How many of `paragraphs` are the Sources list: it never counts toward "more than three paragraphs", or one paragraph of prose
## and two links would hide behind a "More" for nothing.
var _sources := 0


func _init(heading := "", lead := "", p_width: int = Tpl.TEXT_MAX_W, space_above := true) -> void:
	width = p_width
	add_theme_constant_override("separation", 0)
	if heading != "":
		add_child(SectionHeading.new(heading, lead, space_above))
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(_body)


func add_paragraph(text: String, ink: Color = LothalTheme.TEXT_MUTED, font_px: int = LothalTheme.FONT_SIZE_BODY) -> Label:
	var l := Tpl.text(text, font_px, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# About 1.45 line height: the face already sets 1.2, so the extra is a quarter of the size.
	l.add_theme_constant_override("line_spacing", int(round(float(font_px) * 0.25)))
	_body.add_child(l)
	paragraphs.append(l)
	_refresh()
	return l


## Sources, one per line and faint. URLs are shown here and nowhere in the paragraphs.
func add_sources(items: Array) -> void:
	if items.is_empty():
		return
	_sources += items.size() + 1
	add_paragraph("Sources", LothalTheme.TEXT_MUTED)
	for s in items:
		add_paragraph(str(s), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)


func set_collapsible(on: bool) -> void:
	_collapsible = on
	_refresh()


func is_collapsed() -> bool:
	return _collapsible and not _expanded and paragraphs.size() - _sources > 3


func _refresh() -> void:
	var collapsed := is_collapsed()
	for i in paragraphs.size():
		paragraphs[i].visible = not collapsed
	if collapsed and _summary == null:
		var first := paragraphs[0].text
		var dot := first.find(". ")
		_summary = Tpl.text(first if dot < 0 else first.substr(0, dot + 1))
		_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_summary.custom_minimum_size = Vector2(width, 0)
		_summary.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_body.add_child(_summary)
		_body.move_child(_summary, 0)
		_more = Tpl.link_button("More ▸")
		_more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_more.pressed.connect(func() -> void:
			_expanded = true
			_refresh())
		_body.add_child(_more)
	if _summary != null:
		_summary.visible = collapsed
		_more.visible = collapsed
