class_name FactTable
extends VBoxContainer
## T4: every read-only label / value list. Four columns, fixed widths so values and units align down the page:
## Label (BODY muted, left) | Value (BODY main, right) | Unit (BODY muted, left) | SourceTag. About 560 px wide, rows SPACE_2 apart.
##
## A caveat longer than a few words is not a cell: pass it as `note` and the row gets a footnote marker (a superscript number
## after the label) while the sentence goes into the shared `notes` book, which the caller prints in a DocSection under the table
## (`footnote_paragraphs`). A fact whose value is a sentence (`wide`) takes a left-aligned line of its own, never a right-aligned
## cell. A value of "—" is the not-sourced state and gets that tag automatically.

const LABEL_W := 236
const VALUE_W := 96
const UNIT_W := 52
const TAG_W := 96
## A value longer than this does not fit the fixed value column, so the fact takes the wide (two-line) form instead of pushing
## its tag out of the tag column.
const VALUE_FITS_CHARS := 11
## A note this short is not a footnote: it is set inline after the row's tag ("Even.", "2 CW, 2 CCW.").
const INLINE_NOTE_MAX := 16

## The footnote book, shared by every table on a page so the numbers run on. Plain strings, de-duplicated.
var notes: Array
var _facts: Array = []


func _init(p_notes: Array = []) -> void:
	notes = p_notes
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_facts.clear()


## Adds one fact. `tag` is any word SourceTag.normalize knows. Returns the value Label (a test and render seam).
func add_fact(label: String, value: String, unit := "", tag := "", note := "", wide := false) -> Label:
	if tag == SourceTag.ABSENT:
		return _add_absent(label, value, note)
	var shown_tag := SourceTag.normalize(tag) if tag != "" else ""
	if value == "—" and shown_tag == "":
		shown_tag = SourceTag.NOT_SOURCED
	wide = (wide or value.length() > VALUE_FITS_CHARS) and value != "—"
	var marker := ""
	var inline_note := ""
	if note != "" and note.length() <= INLINE_NOTE_MAX:
		inline_note = note
	elif note != "":
		var at := notes.find(note)
		if at < 0:
			notes.append(note)
			at = notes.size() - 1
		marker = " " + Tpl.superscript(at + 1)
	var shown_unit := "" if value == "—" else Tpl.unit(unit)
	_facts.append({"label": label, "value": value, "unit": shown_unit, "tag": shown_tag, "note": note, "wide": wide,
		"inline": inline_note != ""})
	var label_text := label + marker
	var value_label := Tpl.text(value, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	if wide:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var name_label := Tpl.text(label_text)
		# Label then tag sit where a normal row's label and tag columns sit (three gaps in, as a normal row), so tags line up.
		name_label.custom_minimum_size = Vector2(LABEL_W + VALUE_W + UNIT_W + 2 * LothalTheme.SPACE_2, 0)
		name_label.clip_text = true
		head.add_child(name_label)
		if shown_tag != "":
			head.add_child(SourceTag.new(shown_tag))
		if inline_note != "":
			head.add_child(Tpl.text(inline_note, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
		box.add_child(head)
		if shown_unit != "":
			value_label.text = "%s %s" % [value, shown_unit]
		value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value_label.custom_minimum_size = Vector2(LABEL_W + VALUE_W + UNIT_W + TAG_W, 0)
		value_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(value_label)
		add_child(box)
		return value_label
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var name_cell := Tpl.text(label_text)
	name_cell.custom_minimum_size = Vector2(LABEL_W, 0)
	name_cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_cell)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(VALUE_W, 0)
	row.add_child(value_label)
	var unit_cell := Tpl.text(shown_unit)
	unit_cell.custom_minimum_size = Vector2(UNIT_W, 0)
	row.add_child(unit_cell)
	var tag_cell := Control.new()
	tag_cell.custom_minimum_size = Vector2(TAG_W, 0)
	tag_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if shown_tag != "":
		tag_cell = HBoxContainer.new()
		tag_cell.custom_minimum_size = Vector2(TAG_W, 0)
		tag_cell.add_child(SourceTag.new(shown_tag))
	row.add_child(tag_cell)
	if inline_note != "":
		row.add_child(Tpl.text(inline_note, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
	add_child(row)
	return value_label


## A thing that is absent by choice, not unknown: no source dot, the wording ("not fitted", "not applicable") in faint text.
func _add_absent(label: String, wording: String, note: String) -> Label:
	_facts.append({"label": label, "value": wording, "unit": "", "tag": SourceTag.ABSENT, "note": note, "wide": false, "inline": false})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var name_cell := Tpl.text(label)
	name_cell.custom_minimum_size = Vector2(LABEL_W, 0)
	name_cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_cell)
	var word := Tpl.text(wording, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_FAINT)
	row.add_child(word)
	add_child(row)
	return word


## The facts as added (label, value, unit, tag, note, wide), for tests and the rendered_text seam.
func facts() -> Array:
	return _facts.duplicate()


## "1 sentence" lines for the DocSection under the table, numbered to match the markers.
static func footnote_paragraphs(book: Array) -> Array[String]:
	var out: Array[String] = []
	for i in book.size():
		out.append("%s %s" % [Tpl.superscript(i + 1), str(book[i])])
	return out
