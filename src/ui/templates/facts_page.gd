class_name FactsPage
extends VBoxContainer
## A page of read-only facts built from the templates: for each group a SectionHeading and a FactTable, then the footnotes in one
## DocSection. The caller gives the groups ({title, keys}) and a callable that returns one key's {label, value, unit, tag, note,
## tooltip}; nothing here knows what the facts are about.

var notes: Array = []
var _tables: Array = []
var _notes_box := VBoxContainer.new()
## Groups whose every row is absent by choice, shown as one line each ("Battery pad: not fitted"), for tests.
var collapsed_lines: Array[String] = []


## `notes_host` is where the Notes DocSection goes: another container (the right column of a two-column page), or this page's own end.
func _init(notes_host: Container = null) -> void:
	name = "FactsPage"
	if notes_host != null:
		notes_host.add_child(_notes_box)
	else:
		add_child(_notes_box)


## Rebuilds every table. `groups` is [{title, keys}], `fact_for` maps a key to its fact dictionary. `wide_keys` are facts whose value is a sentence.
func show_facts(groups: Array, fact_for: Callable, wide_keys: Array = []) -> void:
	for c in get_children():
		if c != _notes_box:
			remove_child(c)
			c.queue_free()
	_tables.clear()
	notes.clear()
	collapsed_lines.clear()
	var at := 0
	for g in groups:
		var facts: Array = []
		for key in g["keys"]:
			facts.append(fact_for.call(key))
		if _all_absent(facts):
			# One line, not a table of dashes: nothing here is unknown, it is not there.
			var line := str(g["title"]) + ": " + str(facts[0]["value"])
			var hint := str(facts[0].get("note", ""))
			collapsed_lines.append(line)
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 0)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_6 if at > 0 else 0)
			box.add_child(gap)
			var text := Tpl.text(line, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
			box.add_child(text)
			if hint != "":
				var h := Tpl.text(hint, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
				h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				h.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
				box.add_child(h)
			add_child(box)
			move_child(box, at)
			at += 1
			continue
		var heading := SectionHeading.new(str(g["title"]), "", at > 0)
		add_child(heading)
		move_child(heading, at)
		at += 1
		var table := FactTable.new(notes)
		add_child(table)
		move_child(table, at)
		at += 1
		_tables.append(table)
		for i in g["keys"].size():
			var key = g["keys"][i]
			var f: Dictionary = facts[i]
			var value_label := table.add_fact(str(f["label"]), str(f["value"]), str(f["unit"]), str(f["tag"]), str(f["note"]), key in wide_keys)
			# A row whose value carries a verdict colour (item 8: the Hardware tab's checks, pass / look / fail / grey).
			if f.has("colour"):
				value_label.add_theme_color_override("font_color", f["colour"])
			if str(f.get("tooltip", "")) != "":
				value_label.tooltip_text = str(f["tooltip"])
				value_label.mouse_filter = Control.MOUSE_FILTER_STOP
	for c in _notes_box.get_children():
		_notes_box.remove_child(c)
		c.queue_free()
	if not notes.is_empty():
		var doc := DocSection.new("Notes")
		for line in FactTable.footnote_paragraphs(notes):
			doc.add_paragraph(line)
		_notes_box.add_child(doc)


static func _all_absent(facts: Array) -> bool:
	for f in facts:
		if str(f["tag"]) != SourceTag.ABSENT:
			return false
	return not facts.is_empty()


## Every fact shown, group by group, for tests: [{label, value, unit, tag, note, wide}].
func shown_facts() -> Array:
	var out: Array = []
	for t in _tables:
		out.append_array((t as FactTable).facts())
	return out
