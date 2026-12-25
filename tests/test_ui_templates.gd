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
	out.append_array(_links_and_banner())

	# DocSection.add_prose: a long text is its first three sentences, the rest behind Show all / Show less; Sources stay up.
	var prose := DocSection.new("Where")
	prose.add_prose("One is here. Two is here. Three is here. Four is hidden. Five is hidden. A 6.0 kg mass stays in one piece.", 3)
	prose.add_sources(["example.com/spec"])
	var toggle := prose.find_children("*", "Button", true, false)[0] as Button
	var closed_ok := not prose.prose_open() and toggle.text == "Show all" and prose.paragraphs[0].text.ends_with("Three is here.") \
		and not prose.paragraphs[0].text.contains("Four") and prose.paragraphs[1].visible and prose.paragraphs[1].text == "Sources"
	toggle.pressed.emit()
	var open_ok := prose.prose_open() and toggle.text == "Show less"
	toggle.pressed.emit()
	out.append(TestResult.new("doc section prose: three sentences, Show all opens the rest, Show less closes it, Sources always visible",
		closed_ok and open_ok and not prose.prose_open() and toggle.text == "Show all", "closed %s open %s" % [closed_ok, open_ok]))
	var short := DocSection.new("Where")
	short.add_prose("Only one. And two.", 3)
	out.append(TestResult.new("doc section prose: a short text has no Show all button", short.find_children("*", "Button", true, false).is_empty(), ""))
	prose.free()
	short.free()

	# SourceTag: every old word lands in exactly the five; an unknown word is refused (not silently shown).
	var legacy_ok := true
	for k in SourceTag.LEGACY:
		legacy_ok = legacy_ok and SourceTag.normalize(k) in SourceTag.VOCAB
	out.append(TestResult.new("source tags: every legacy word maps into the five-word vocabulary", legacy_ok and SourceTag.VOCAB.size() == 5, ""))
	out.append(TestResult.new("source tags: a word outside the vocabulary normalises to nothing", SourceTag.normalize("sort of known") == "", ""))
	out.append(TestResult.new("source tags: catalog is sourced, guess is estimate, engineering-grade is derived",
		SourceTag.normalize("catalog") == "sourced" and SourceTag.normalize("guess") == "estimate" and SourceTag.normalize("engineering-grade") == "derived", ""))

	# Tag truth: a tag reflects the value's real provenance, never its category (SourceTag.truth).
	var parts := PartsCatalog.load_default()
	var strap: Dictionary = parts.get_part("strap_20x250_kevlar")
	var listed: Dictionary = parts.get_part("motor_xing2_2207_1750kv")
	out.append(TestResult.new("tag truth: a class-typical strap whose mass is ROUGH is an estimate, not sourced",
		not strap.is_empty() and SourceTag.truth("sourced", strap) == "estimate", str(strap.get("source", ""))))
	out.append(TestResult.new("tag truth: a part whose record carries a datasheet URL stays sourced",
		not listed.is_empty() and SourceTag.truth("sourced", listed) == "sourced", str(listed.get("source", ""))))
	out.append(TestResult.new("tag truth: a sourced word with no source text at all is an estimate",
		SourceTag.truth("catalog", {"mass_g": 3.0}) == "estimate", ""))
	out.append(TestResult.new("tag truth: breaking load (characteristic carbon strength) is an estimate, not derived",
		SourceTag.truth("characteristic") == "estimate" and SourceTag.truth("engineering-grade") == "derived", ""))
	out.append(TestResult.new("tag truth: a derived value takes the weakest tag of its inputs",
		SourceTag.truth("derived", {}, ["sourced", "estimate"]) == "estimate"
		and SourceTag.truth("derived", {}, ["sourced", "measured"]) == "derived"
		and SourceTag.truth("derived", {}, ["not sourced"]) == "not sourced", ""))
	var ref_build := DesignSession.default_for_class("five_inch").build(parts)
	var ref_tags := {}
	for l in WeighSheet.lines(ref_build):
		ref_tags[str(l["id"])] = SourceTag.normalize(str(l["source"]))
	out.append(TestResult.new("tag truth: the reference build's mass sheet tags straps and representative parts estimate",
		ref_tags.get("straps") == "estimate" and ref_tags.get("frame") == "estimate" and ref_tags.get("hw_motor_screws") == "not sourced"
		and ref_tags.get("sundries") == "estimate", str(ref_tags)))

	# FactTable: a value too long for the value column takes the two-line form, so its tag stays in the tag column.
	var long_table := FactTable.new()
	long_table.add_fact("Cut from", "Carbon plate, 3K twill 0/90", "", "estimate")
	long_table.add_fact("Arm", "110", "mm", "derived")
	var long_facts := long_table.facts()
	out.append(TestResult.new("fact table: a long value is wide (its own line), a short one is a normal row",
		long_facts[0]["wide"] and not long_facts[1]["wide"], str(long_facts)))
	out.append(TestResult.new("arms page: two columns from 1140 logical px, one below",
		ArmsDetails.two_columns_for(1140.0) and ArmsDetails.two_columns_for(1500.0) and not ArmsDetails.two_columns_for(1139.0), ""))
	_free_all([long_table])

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

	# FactTable: when every row of a group wears one tag, say it once above the rows; a row with another tag still draws its own.
	var grouped := FactTable.new()
	grouped.set_group_tag("estimate")
	grouped.add_fact("A", "1", "N", "estimate")
	grouped.add_fact("B", "2", "N", "estimate")
	grouped.add_fact("C", "3", "N", "derived")
	var chips := 0
	for c in grouped.find_children("*", "HBoxContainer", true, false):
		for g in c.get_children():
			chips += 1 if g is SourceTag else 0
	out.append(TestResult.new("fact table: a group tag is drawn once, rows with it draw none, a different row keeps its own, and every tag is still recorded",
		chips == 2 and grouped.facts()[0]["tag"] == "estimate" and grouped.facts()[1]["tag"] == "estimate" and grouped.facts()[2]["tag"] == "derived", str(chips)))
	_free_all([grouped])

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

	# Absent by choice is not "not sourced": its own neutral state, no source dot, and a block of it collapses to one line.
	var absent_split := RowFacts.split("— not fitted (tick Fitted on the Printed battery pad)")
	var unknown_split := RowFacts.split("—")
	out.append(TestResult.new("absent: a row that says it is not fitted is the neutral state, a bare dash stays not sourced",
		absent_split["tag"] == SourceTag.ABSENT and absent_split["value"] == "not fitted" and unknown_split["tag"] == SourceTag.NOT_SOURCED,
		"%s / %s" % [absent_split, unknown_split]))
	var absent_table := FactTable.new()
	absent_table.add_fact("Battery pad", "not fitted", "", SourceTag.ABSENT)
	absent_table.add_fact("Roll : pitch", "0.72 : 1", "", SourceTag.DERIVED, "Even.")
	absent_table.add_fact("Stack", "1.5 mm", "", SourceTag.DERIVED, "A longer caveat that is a whole sentence of its own.")
	var shown := absent_table.facts()
	out.append(TestResult.new("absent: no tag on the absent row; a short note is inline, a long one is a footnote",
		shown[0]["tag"] == SourceTag.ABSENT and bool(shown[1]["inline"]) and not bool(shown[2]["inline"]) and absent_table.notes.size() == 1,
		str(shown)))
	var page := FactsPage.new()
	page.show_facts([{"title": "Battery pad", "keys": ["a", "b"]}, {"title": "Strap", "keys": ["c"]}], func(k: String) -> Dictionary:
		if k == "c":
			return {"label": "Strap", "value": "20", "unit": "mm", "tag": "estimate", "note": "", "tooltip": ""}
		return {"label": k, "value": "not fitted", "unit": "", "tag": SourceTag.ABSENT, "note": "", "tooltip": ""})
	out.append(TestResult.new("absent: a block of all-absent rows is one line, not a table of dashes",
		page.collapsed_lines == ["Battery pad: not fitted"] and page.shown_facts().size() == 1, str(page.collapsed_lines)))
	_free_all([absent_table, page])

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

	# The display filter: nothing a person reads on the frame and harness pages is a field name, a file or a schema reference.
	out.append(TestResult.new("display filter: a schema reference, a field name and a file-scoped phrase are reworded; a clean sentence is untouched",
		Tpl.user_text("This is the default (see _schema).") == "This is the default."
		and Tpl.user_text("arm_width_mm is the one width figure").begins_with("Arm width is")
		and not Tpl.user_text("for any frame surveyed for this file, including the three named products below").contains("file")
		and Tpl.user_text("Plate gap 24.0 mm.") == "Plate gap 24.0 mm."
		and Tpl.leaks_internals("see _schema") and Tpl.leaks_internals("build_drone.py") and Tpl.leaks_internals("res://x")
		and not Tpl.leaks_internals("Arm 5.0 mm thick, 1.7×d."), ""))
	out.append(TestResult.new("harness status line: no warnings / 1 warning / n warnings, never 'thing(s)'",
		PowerWorkbench.status_text(25.5, 0) == "Harness 25.5 g — no warnings on the current path"
		and PowerWorkbench.status_text(25.5, 1) == "Harness 25.5 g — 1 warning on the current path"
		and PowerWorkbench.status_text(25.5, 3).ends_with("3 warnings on the current path"), ""))
	var page_ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), parts)
	var pages := [["frame", "sheet"], ["frame", "numbers"], ["frame", "arms"], ["frame", "hardware"], ["frame", "layout"],
		["frame", "fit"], ["frame", "print"], ["frame", "rules"], ["esc", "harness"]]
	var pages_read := 0
	var leaks: Array[String] = []
	for pg in pages:
		var tab := PartSheetTabs.build(String(pg[0]), String(pg[1]), page_ds, null)
		if tab == null:
			leaks.append("%s/%s did not build" % pg)
			continue
		var texts := _rendered_texts(tab)
		if texts.size() < 5:
			leaks.append("%s/%s rendered only %d strings" % [pg[0], pg[1], texts.size()])
			continue
		pages_read += 1
		for t in texts:
			if String(pg[1]) == "print" and (t.contains("(guess") or t.contains("(published)")):
				leaks.append("print: source word left in prose: " + t.substr(0, 80))
			if Tpl.leaks_internals(t):
				leaks.append("%s/%s: %s" % [pg[0], pg[1], t.substr(0, 60) + " ... " + t.substr(maxi(0, t.length() - 160))])
		tab.free()
	out.append(TestResult.new("no internal identifier, file name or res:// path in the rendered text of %d frame and harness pages" % pages_read,
		pages_read == pages.size() and leaks.is_empty(), "\n".join(leaks)))
	# Two columns from 1140 px on Print (parts side by side), Fit (a live view of the pack on the frame) and Sheet (facts | sources).
	var print_tab := PartSheetTabs.build("frame", "print", page_ds, null) as PrintTab
	print_tab.panel.apply_width(1140.0)
	var wide_cols := print_tab.panel.part_columns()
	print_tab.panel.apply_width(1139.0)
	out.append(TestResult.new("print page: two columns of printed parts from 1140 px, one below",
		wide_cols == 2 and print_tab.panel.part_columns() == 1 and print_tab.panel.rows().size() >= 2, "%d / %d" % [wide_cols, print_tab.panel.part_columns()]))
	print_tab.free()
	var fit_tab := PartSheetTabs.build("frame", "fit", page_ds, null) as FitTab
	var fit_view := fit_tab.find_child("FitView", true, false)
	var live_views := fit_tab.find_children("*", "PackView", true, false)
	out.append(TestResult.new("fit page: a live view of the pack on the frame sits beside the form (hidden until the page is wide)",
		fit_view != null and live_views.size() == 1 and not fit_tab.view_shown(), "%s / %d" % [fit_view, live_views.size()]))
	fit_tab.free()
	var sheet_tab := PartSheetTabs.build("frame", "sheet", page_ds, null)
	out.append(TestResult.new("sheet page: facts and sources are two blocks of one flow, so they sit side by side when the page is wide",
		sheet_tab is HFlowContainer and sheet_tab.find_child("FactsLeft", true, false) != null and sheet_tab.find_child("FactsRight", true, false) != null, ""))
	sheet_tab.free()
	page_ds.free()

	out.append_array(_names_of_tabs_and_rooms())
	out.append(TestResult.new(THE_END, true, ""))
	return out


static func _has_numeric_font_size(code: String) -> bool:
	var rx := RegEx.new()
	rx.compile("\"font_size\"\\s*,\\s*\\d")
	return rx.search(code) != null


## Every string a person can read under `node`: labels, buttons, tooltips and picker items.
static func _rendered_texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is CanvasItem and not (node as CanvasItem).visible:
		return found   # what is hidden is not read
	if node is Label and (node as Label).text != "":
		found.append((node as Label).text)
	if node is Button and (node as Button).text != "":
		found.append((node as Button).text)
	if node is OptionButton:
		for i in (node as OptionButton).item_count:
			found.append((node as OptionButton).get_item_text(i))
	if node is Control and (node as Control).tooltip_text != "":
		found.append((node as Control).tooltip_text)
	for c in node.get_children():
		found.append_array(_rendered_texts(c))
	return found


## A person is only ever told to go to a tab or room that exists. The Part sheets' tabs, the prop designer's tabs and the Field
## room are the real ones; "Motors tab" is Betaflight Configurator's, and only when the sentence says so. The scan reads every
## string literal under src/ (a comment may name an old room freely) and counts the files it read.
static func _names_of_tabs_and_rooms() -> Array:
	var out: Array = []
	var tabs := {}
	for cat in PartSheetTabs.TABS:
		for t in PartSheetTabs.TABS[cat]:
			tabs[String(t["label"])] = true
	for label in PropDesigner.TAB_LABELS:
		tabs[String(label)] = true
	var rooms := {"Field": true}
	var rx := RegEx.new()
	rx.compile("\\b(?:[Tt]he |[Oo]n |[Ii]n |[Oo]pen )?((?:[A-Z][A-Za-z]+)(?: it)?) (tab|room)\\b")
	var lit := RegEx.new()
	lit.compile("\"(?:[^\"\\\\]|\\\\.)*\"")
	var wrong: Array[String] = []
	var files := _gd_files("res://src")
	var read := 0
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		if text == "":
			continue
		read += 1
		var n := 0
		for line in text.split("\n"):
			n += 1
			if line.strip_edges().begins_with("#"):
				continue
			for m in lit.search_all(line):
				var s := m.get_string()
				for h in rx.search_all(s):
					var name := h.get_string(1)
					var kind := h.get_string(2)
					var ok := tabs.has(name) if kind == "tab" else rooms.has(name)
					if name == "Motors" and s.contains("Configurator"):
						ok = true
					if name == "One":  # "One room's figures": the agent API's own word for a reader, not a screen
						ok = true
					if not ok:
						wrong.append("%s:%d: \"%s %s\"" % [path.trim_prefix("res://"), n, name, kind])
	out.append(TestResult.new("no string under src/ sends a person to a tab or room that does not exist (%d files read)" % read,
		wrong.is_empty() and read == files.size() and read > 200, "\n".join(wrong.slice(0, 30))))
	return out


static func _gd_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		found.append_array(_gd_files(dir_path + "/" + sub))
	for f in dir.get_files():
		if f.ends_with(".gd"):
			found.append(dir_path + "/" + f)
	return found


## Screen test (item 10): a link in a sentence is shown and copied exactly as stored; the rest of the sentence is still made readable.
## Screen test (item 11): a long status in a sheet's header wraps instead of being cut with "...".
static func _links_and_banner() -> Array:
	var out: Array = []
	var url := "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf"
	var shown := Tpl.user_text("Strength from %s (see arm_width_mm) and the in_plane_shear value." % url)
	out.append(TestResult.new("a link keeps its underscores exactly as stored", shown.contains(url), shown))
	out.append(TestResult.new("the words around the link are still made readable (no snake_case left outside it)", shown.contains("in plane shear") and not shown.contains("in_plane_shear"), shown))
	var two := Tpl.user_text("A http://a.example/x_y_z and B https://b.example/p_q?r=1_2.")
	out.append(TestResult.new("two links in one sentence both stay exact", two.contains("http://a.example/x_y_z") and two.contains("https://b.example/p_q?r=1_2"), two))
	out.append(TestResult.new("a bare link is untouched", Tpl.user_text(url) == url, ""))
	var header := PageHeader.new("5\" Freestyle", true)
	header.set_status("Your edits fly, except one thing. The sim flies four motors and this drawing has eight, so the extra four are drawn but do not fly.")
	out.append(TestResult.new("a long header status wraps (never ends in an ellipsis) and keeps all its words",
		header.status_label.autowrap_mode != TextServer.AUTOWRAP_OFF and header.status_label.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS and header.status_label.text.ends_with("do not fly."),
		str(header.status_label.autowrap_mode)))
	header.free()
	return out
