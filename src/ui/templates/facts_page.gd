class_name FactsPage
extends VBoxContainer
## A page of read-only facts built from the templates: for each group a SectionHeading and a FactTable, then the footnotes in one
## DocSection. The caller gives the groups ({title, keys}) and a callable that returns one key's {label, value, unit, tag, note,
## tooltip}; nothing here knows what the facts are about.

var notes: Array = []
var _tables: Array = []
var _notes_box := VBoxContainer.new()


func _init() -> void:
	name = "FactsPage"
	add_child(_notes_box)


## Rebuilds every table. `groups` is [{title, keys}], `fact_for` maps a key to its fact dictionary. `wide_keys` are facts whose value is a sentence.
func show_facts(groups: Array, fact_for: Callable, wide_keys: Array = []) -> void:
	for c in get_children():
		if c != _notes_box:
			remove_child(c)
			c.queue_free()
	_tables.clear()
	notes.clear()
	var at := 0
	for g in groups:
		var heading := SectionHeading.new(str(g["title"]), "", at > 0)
		add_child(heading)
		move_child(heading, at)
		at += 1
		var table := FactTable.new(notes)
		add_child(table)
		move_child(table, at)
		at += 1
		_tables.append(table)
		for key in g["keys"]:
			var f: Dictionary = fact_for.call(key)
			var value_label := table.add_fact(str(f["label"]), str(f["value"]), str(f["unit"]), str(f["tag"]), str(f["note"]), key in wide_keys)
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


## Every fact shown, group by group, for tests: [{label, value, unit, tag, note, wide}].
func shown_facts() -> Array:
	var out: Array = []
	for t in _tables:
		out.append_array((t as FactTable).facts())
	return out
