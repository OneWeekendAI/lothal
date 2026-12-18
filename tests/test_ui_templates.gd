class_name TestUiTemplates
extends RefCounted
## The UI templates (docs/lothal/ui-templates.md): the five-word tag vocabulary, the one "not sourced" look, footnote markers,
## the figure strip's empty states, the editable ledger row's read-only-until-override rule, and "tokens only" by text scan.

const DIR := "res://src/ui/templates/"
const THE_END := "the ui template checks ran to their last line"


static func _free_all(nodes: Array) -> void:
	for n in nodes:
		(n as Node).free()


static func run() -> Array:
	var out: Array = []

	# SourceTag: every old word lands in exactly the five; an unknown word is refused (not silently shown).
	var legacy_ok := true
	for k in SourceTag.LEGACY:
		legacy_ok = legacy_ok and SourceTag.normalize(k) in SourceTag.VOCAB
	out.append(TestResult.new("source tags: every legacy word maps into the five-word vocabulary", legacy_ok and SourceTag.VOCAB.size() == 5, ""))
	out.append(TestResult.new("source tags: a word outside the vocabulary normalises to nothing", SourceTag.normalize("sort of known") == "", ""))
	out.append(TestResult.new("source tags: catalog is sourced, guess is estimate, engineering-grade is derived",
		SourceTag.normalize("catalog") == "sourced" and SourceTag.normalize("guess") == "estimate" and SourceTag.normalize("engineering-grade") == "derived", ""))

	# FactTable: unknown is "—" plus the not-sourced tag, never a number; a caveat is a numbered footnote, not a cell.
	var book: Array = []
	var table := FactTable.new(book)
	table.add_fact("Cutting cost", "—")
	table.add_fact("Root fixity", "1.00", "", "assumption", "The root is treated as an ideal clamp.")
	table.add_fact("Inertia", "12696", "g*cm^2", "derived")
	var facts := table.facts()
	out.append(TestResult.new("fact table: a value of dash carries the not sourced tag and no unit",
		facts[0]["tag"] == "not sourced" and facts[0]["unit"] == "", str(facts[0])))
	out.append(TestResult.new("fact table: a caveat becomes footnote 1 in the shared book, not part of the value",
		book.size() == 1 and facts[1]["value"] == "1.00" and facts[1]["tag"] == "estimate"
		and FactTable.footnote_paragraphs(book)[0].begins_with("¹"), str(book)))
	out.append(TestResult.new("fact table: units use the one spelling (g·cm²)", facts[2]["unit"] == "g·cm²", str(facts[2])))
	table.add_fact("Same caveat again", "2", "", "estimate", "The root is treated as an ideal clamp.")
	out.append(TestResult.new("fact table: the same caveat reuses its footnote number", book.size() == 1, str(book)))
	_free_all([table])

	# FigureStrip: not-yet-measured and unknown never show a number.
	var strip := FigureStrip.new()
	strip.set_figures([
		{"label": "Peak", "value": "0", "unit": "rad/s^2", "pending": true},
		{"label": "Cost", "value": "0", "unknown": true},
		{"label": "Mode", "value": "747", "unit": "Hz", "tag": "derived"}])
	var cells := strip.cells()
	out.append(TestResult.new("figure strip: pending shows a dash and the throw-the-stick caption, never 0",
		cells[0]["value"] == "—" and cells[0]["caption"] == FigureStrip.PENDING_CAPTION and cells[0]["unit"] == "", str(cells[0])))
	out.append(TestResult.new("figure strip: unknown shows a dash and the not sourced tag", cells[1]["value"] == "—" and cells[1]["tag"] == "not sourced", str(cells[1])))
	out.append(TestResult.new("figure strip: a normal figure keeps value, unit and tag", cells[2]["value"] == "747" and cells[2]["unit"] == "Hz" and cells[2]["tag"] == "derived", str(cells[2])))
	_free_all([strip])

	# Notice: one verb, the chevron flips.
	var notice := Notice.new(Notice.Severity.WARNING, "Prop too close", "The prop tip is 2 mm from the arm.")
	var closed := notice.why_button.text
	notice.set_expanded(true)
	var opened := notice.why_button.text
	var body_shown := notice.get_node_or_null("WhyBody") != null and (notice.get_node("WhyBody") as Control).visible
	notice.set_expanded(false)
	out.append(TestResult.new("notice: Why with a flipping chevron, body shown only while open",
		closed == "Why ▸" and opened == "Why ▾" and body_shown and not (notice.get_node("WhyBody") as Control).visible and not notice.is_expanded(), "%s / %s" % [closed, opened]))
	var plain := Notice.new(Notice.Severity.INFO, "All good")
	out.append(TestResult.new("notice: no why text, no button", not plain.why_button.visible, ""))
	_free_all([notice, plain])

	# EditableFactRow: catalogue values are read-only until "Use my number"; unknown is a dash, never 0.0.
	var catalog_row := EditableFactRow.new("frame", "Frame", 120.0, "catalog")
	var unknown_row := EditableFactRow.new("hw_stack", "Stack screws", -1.0, "not sourced")
	var measured_row := EditableFactRow.new("pack", "Pack", 200.0, "measured")
	out.append(TestResult.new("editable row: a catalogue value is text with a Use my number action and no input",
		catalog_row.shown_value() == "120.0" and catalog_row.action.text == EditableFactRow.OVERRIDE_TEXT and catalog_row.spin == null
		and catalog_row.tag.word == "sourced", ""))
	out.append(TestResult.new("editable row: unknown mass shows a dash and Weigh it, never 0.0",
		unknown_row.shown_value() == "—" and unknown_row.action.text == EditableFactRow.WEIGH_TEXT and unknown_row.tag.word == "not sourced", unknown_row.shown_value()))
	out.append(TestResult.new("editable row: a measured row offers Reset", measured_row.reset_button.visible and measured_row.tag.word == "measured", ""))
	var got: Array = []
	catalog_row.committed.connect(func(id: String, v: float) -> void: got.append([id, v]))
	catalog_row.begin_edit()
	var had_spin := catalog_row.spin != null
	catalog_row.spin.set_value_no_signal(131.5)
	catalog_row.commit()
	out.append(TestResult.new("editable row: the input appears only after Use my number, and Set commits the value",
		had_spin and got == [["frame", 131.5]], str(got)))
	var readonly_row := EditableFactRow.new("adjustment_0", "tape", 3.5, "measured", "", true)
	readonly_row.begin_edit()
	out.append(TestResult.new("editable row: a read-only line (an adjustment) cannot be edited", readonly_row.spin == null and not readonly_row.action.visible, ""))
	_free_all([catalog_row, unknown_row, measured_row, readonly_row])

	# Tokens only: no colour literal and no numeric font size in any template, counted so a renamed file cannot pass.
	var read := 0
	var offenders: Array[String] = []
	var dir := DirAccess.open(DIR)
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var src := FileAccess.get_file_as_string(DIR + f)
		if src == "":
			continue
		read += 1
		for line in src.split("\n"):
			var code := line.split("#")[0]
			if code.contains("Color(") or code.contains("Color.") or _has_numeric_font_size(code):
				offenders.append("%s: %s" % [f, line.strip_edges()])
	out.append(TestResult.new("templates: %d files scanned, no colour literal or numeric font size" % read, read >= 10 and offenders.is_empty(), "\n".join(offenders)))

	out.append(TestResult.new(THE_END, true, ""))
	return out


static func _has_numeric_font_size(code: String) -> bool:
	var rx := RegEx.new()
	rx.compile("\"font_size\"\\s*,\\s*\\d")
	return rx.search(code) != null
