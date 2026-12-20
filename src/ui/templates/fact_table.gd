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
## A value longer than this takes the wide form; a table that expects a longer plain value (a range, "840.5 to 882") sets a
## wider value column and raises this to match, so its range rows line up with the rest.
var value_fits_chars := VALUE_FITS_CHARS
var _facts: Array = []
var _label_w := LABEL_W
var _value_w := VALUE_W
var _unit_w := UNIT_W
var _tag_w := TAG_W
## The unit cell of the row `add_fact` made last (null for a wide or absent row), so a live readout can rewrite it.
var last_unit_label: Label
## The inline note label of the row `add_fact` made last (null when it had none), so a live readout can drop "after a run".
var last_note_label: Label
## The one tag every row of this table wears, said once in a line above the rows (`set_group_tag`); "" when rows carry their own.
var group_tag := ""


func _init(p_notes: Array = [], p_label_w := LABEL_W, p_value_w := VALUE_W, p_unit_w := UNIT_W, p_tag_w := TAG_W) -> void:
	notes = p_notes
	_label_w = p_label_w
	_value_w = p_value_w
	_unit_w = p_unit_w
	_tag_w = p_tag_w
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_facts.clear()
	group_tag = ""


## When every row of a group has the same tag, say it once: a line "Every figure below is [tag]" at the top, and the rows that
## wear that tag draw none of their own (they still record it in `facts()`, so the text seam and the tests see every tag).
## Call on an empty table, before its first `add_fact`. A row with a different tag still draws its own.
func set_group_tag(tag: String) -> void:
	var word := SourceTag.normalize(tag)
	if word == "" or not _facts.is_empty():
		return
	group_tag = word
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	row.add_child(Tpl.text("Every figure below is", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
	row.add_child(SourceTag.new(word))
	add_child(row)


## Adds one fact. `tag` is any word SourceTag.normalize knows. Returns the value Label (a test and render seam).
## `inline_override` is a short word set beside the tag even when the row also carries a footnote (a figure measured on a
## different product wears "other product" beside its tag, and the footnote names the product).
## `arm` is the name of the arm the figure is about when the arms differ ("back left arm"): it stands on a line of its own under the
## figure, never in the unit cell, so a long name cannot push the tag out of its column.
func add_fact(label: String, value: String, unit := "", tag := "", note := "", wide := false, inline_override := "", arm := "") -> Label:
	if tag == SourceTag.ABSENT:
		return _add_absent(label, value, note)
	last_unit_label = null
	last_note_label = null
	# The one provenance lookup: a fact of the design, or a live reading, wears no tag on any page.
	var untagged := tag == SourceTag.UNTAGGED or SourceTag.field(label, tag) == SourceTag.UNTAGGED
	var shown_tag := SourceTag.normalize(tag) if tag != "" and not untagged else ""
	if value == "—" and shown_tag == "" and not untagged:
		shown_tag = SourceTag.NOT_SOURCED
	if untagged and value == "—" and note == "" and label.strip_edges().to_lower() in SourceTag.LIVE_READINGS:
		note = SourceTag.AFTER_A_RUN
	wide = (wide or value.length() > value_fits_chars) and value != "—"
	var drawn_tag := "" if shown_tag == group_tag and group_tag != "" else shown_tag
	var marker := ""
	var inline_note := ""
	if inline_override != "":
		inline_note = inline_override
	if note != "" and inline_override == "" and note.length() <= INLINE_NOTE_MAX:
		inline_note = note
	elif note != "":
		var at := notes.find(note)
		if at < 0:
			notes.append(note)
			at = notes.size() - 1
		marker = " " + Tpl.superscript(at + 1)
	var shown_unit := "" if value == "—" else Tpl.unit(unit)
	_facts.append({"label": label, "value": value, "unit": shown_unit, "tag": shown_tag, "note": note, "wide": wide,
		"inline": inline_note != "", "arm": arm})
	var label_text := label + marker
	var value_label := Tpl.text(value, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	if wide:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var name_label := Tpl.text(label_text)
		# Label then tag sit where a normal row's label and tag columns sit (three gaps in, as a normal row), so tags line up.
		name_label.custom_minimum_size = Vector2(_label_w + _value_w + _unit_w + 2 * LothalTheme.SPACE_2, 0)
		name_label.clip_text = true
		head.add_child(name_label)
		if drawn_tag != "":
			head.add_child(SourceTag.new(drawn_tag))
		if inline_note != "":
			head.add_child(Tpl.text(inline_note, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
		box.add_child(head)
		if shown_unit != "":
			value_label.text = "%s %s" % [value, shown_unit]
		value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value_label.custom_minimum_size = Vector2(_label_w + _value_w + _unit_w + _tag_w, 0)
		value_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(value_label)
		add_child(box)
		return value_label
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var name_cell := Tpl.text(label_text)
	name_cell.custom_minimum_size = Vector2(_label_w, 0)
	name_cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_cell)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(_value_w, 0)
	row.add_child(value_label)
	var unit_cell := Tpl.text(shown_unit)
	last_unit_label = unit_cell
	unit_cell.custom_minimum_size = Vector2(_unit_w, 0)
	row.add_child(unit_cell)
	var tag_cell := Control.new()
	tag_cell.custom_minimum_size = Vector2(_tag_w, 0)
	tag_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if drawn_tag != "":
		tag_cell = HBoxContainer.new()
		tag_cell.custom_minimum_size = Vector2(_tag_w, 0)
		tag_cell.add_child(SourceTag.new(drawn_tag))
	row.add_child(tag_cell)
	if inline_note != "":
		last_note_label = Tpl.text(inline_note, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
		row.add_child(last_note_label)
	if arm != "" and value != "—":
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 0)
		stack.add_child(row)
		var arm_line := Tpl.text(arm, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
		arm_line.custom_minimum_size = Vector2(_label_w + _value_w + _unit_w + _tag_w, 0)
		arm_line.clip_text = true
		arm_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stack.add_child(arm_line)
		add_child(stack)
		return value_label
	add_child(row)
	return value_label


## Changes the tag of the row whose value cell is `value_label` (a bench figure whose provenance is known only once the build
## is). "" or UNTAGGED clears it. A wide row keeps its tag in the head line, a plain row in the fourth cell.
func set_tag(value_label: Label, tag: String) -> void:
	var word := "" if tag == SourceTag.UNTAGGED else SourceTag.normalize(tag)
	var row := value_label.get_parent()
	var holder: Control = null
	if row is HBoxContainer and row.get_child_count() >= 4 and row.get_child(3) is Control:
		holder = row.get_child(3) as Control
	elif row is VBoxContainer and row.get_child_count() > 0:
		holder = row.get_child(0) as Control
	if holder == null:
		return
	for c in holder.get_children():
		if c is SourceTag:
			holder.remove_child(c)
			c.queue_free()
	if word != "":
		holder.add_child(SourceTag.new(word))
	var at := row.get_index()
	if at >= 0 and at < _facts.size():
		(_facts[at] as Dictionary)["tag"] = word


## A thing that is absent by choice, not unknown: no source dot, the wording ("not fitted", "not applicable") in faint text.
func _add_absent(label: String, wording: String, note: String) -> Label:
	_facts.append({"label": label, "value": wording, "unit": "", "tag": SourceTag.ABSENT, "note": note, "wide": false, "inline": false})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var name_cell := Tpl.text(label)
	name_cell.custom_minimum_size = Vector2(_label_w, 0)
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
