class_name TestBatteryCard
extends RefCounted
## The battery card: tags, units, sources, the user's own cells and packs, and the one-line rating check. Expected values
## are typed here from the data, not read back through the card's own tables.


static func _t(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _fact(card: BatteryCard, label_start: String) -> Dictionary:
	for f in card.table.facts():
		if String(f["label"]).begins_with(label_start):
			return f
	return {}


static func _text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += (n as Label).text + "\n"
	for c in n.get_children():
		out += _text(c)
	return out


static func _pack(catalog: PartsCatalog, id: String) -> Dictionary:
	return catalog.get_part(id)


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var lib := CellLibrary.load_default()
	out.append_array(_tags(catalog, lib))
	out.append_array(_values(catalog, lib))
	out.append_array(_own(catalog, lib))
	out.append_array(_missing_and_long(catalog))
	out.append_array(_check(catalog, lib))
	out.append_array(_doors(catalog, lib))
	out.append_array(_every_row(catalog, lib))
	out.append_array(_kind_from_data(catalog, lib))
	out.append_array(_cautions(catalog, lib))
	out.append_array(_note_numbers(catalog, lib))
	out.append_array(_designed(lib))
	return out


## Every figure of every record wears the record's own tag, has a row, and no text leaks an internal name.
static func _tags(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var records: Array = []
	for c in lib.cells():
		records.append([c, true])
	for p in catalog.list_category("battery"):
		if not PartsCatalog.is_custom(String(p.get("part_id", ""))):
			records.append([p, false])
	for pair in records:
		var rec: Dictionary = pair[0]
		var card := BatteryCard.for_cell(rec) if pair[1] else BatteryCard.for_pack(rec)
		var figures: Dictionary = BatteryProvenance.cell_figures(rec) if pair[1] else BatteryProvenance.pack_figures(rec)
		var id := String(rec.get("cell_id", rec.get("part_id", "")))
		var facts: Array = card.table.facts()
		if facts.size() != figures.size():
			bad.append("%s: %d rows for %d figures" % [id, facts.size(), figures.size()])
		var rows: Array = BatteryCard.CELL_FIGURES if pair[1] else BatteryCard.PACK_FIGURES
		var at := 0
		for row in rows:
			if not figures.has(row[0]):
				continue
			var want := String((rec["provenance"][row[0]] as Dictionary)["tag"])
			if String(facts[at]["tag"]) != want:
				bad.append("%s.%s shows %s, record says %s" % [id, row[0], facts[at]["tag"], want])
			if String(facts[at]["note"]) == "" or String(facts[at]["note"]) == BatteryCard.NO_SOURCE:
				bad.append("%s.%s has no source or reason" % [id, row[0]])
			at += 1
		for line in _text(card).split("\n"):
			if not line.begins_with("http") and Tpl.leaks_internals(line):
				bad.append("%s leaks: %s" % [id, line.left(80)])
		card.free()
	return [_t("every figure of %d cells and packs wears its record's tag and source" % records.size(),
		bad.is_empty() and records.size() >= 36, str(bad.slice(0, 5)))]


static func _values(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	var want := [
		["cell_molicel_p45b", "Resistance (AC)", "7", "mΩ", "estimate"],
		["cell_molicel_p42a", "Resistance (AC)", "10", "mΩ", "sourced"],
		["cell_molicel_p42a", "Capacity", "4200", "mAh", "sourced"],
		["cell_lipo_1300", "Resistance (DC)", "2.75", "mΩ", "estimate"],
		["battery_4s_1300", "Resistance, whole pack", "22.3", "mΩ", "sourced"],
		["battery_4s_1300", "Mass", "166", "g", "sourced"],
		["battery_4s_1300", "Nominal voltage", "14.8", "V", "derived"],
		["battery_4s_3000_liion", "Resistance, whole pack (DC)", "150", "mΩ", "estimate"],
		["battery_4s_650", "Resistance, whole pack (DC)", "18", "mΩ", "estimate"],
		["battery_6s_4000_liion", "Resistance, whole pack", "200", "mΩ", "estimate"],
	]
	for w in want:
		var id := String(w[0])
		var card := BatteryCard.for_cell(lib.get_cell(id)) if id.begins_with("cell_") else BatteryCard.for_pack(_pack(catalog, id))
		var f := _fact(card, String(w[1]))
		out.append(_t("%s: %s %s %s, %s" % [id, w[1], w[2], w[3], w[4]],
			f.get("label") == w[1] and f.get("value") == w[2] and f.get("unit") == w[3] and f.get("tag") == w[4], str(f.get("label")) + " " + str(f.get("value")) + " " + str(f.get("unit")) + " " + str(f.get("tag"))))
		card.free()
	out.append_array(_links(catalog, lib))
	return out


## One note per document, and every document can be opened or copied, with the date it was opened. No browser starts.
static func _links(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var opened: Array = []
	var copied: Array = []
	var was_open: Callable = BatteryCard.opener
	var was_copy: Callable = BatteryCard.copier
	BatteryCard.opener = func(url: String) -> void: opened.append(url)
	BatteryCard.copier = func(url: String) -> void: copied.append(url)
	var page := "https://oscarliang.com/acehe-formula-4s-95c-lipo-batteries/"
	var card := BatteryCard.for_pack(_pack(catalog, "battery_4s_1300"))
	var out: Array = []
	var row: Control = card.link_rows[0] if card.link_rows.size() == 1 else null
	if row != null:
		(row.find_child("OpenPage", true, false) as Button).pressed.emit()
		(row.find_child("CopyLink", true, false) as Button).pressed.emit()
	out.append(_t("the source page opens and copies, and shows the date it was opened",
		row != null and opened == [page] and copied == [page] and _text(row).contains("opened 2026-12-30"), str(card.link_rows.size())))
	card.free()
	var bad: Array = []
	var records: Array = lib.cells() + catalog.list_category("battery")
	for rec in records:
		if PartsCatalog.is_custom(String(rec.get("part_id", ""))):
			continue
		var c := BatteryCard.for_cell(rec) if rec.has("cell_id") else BatteryCard.for_pack(rec)
		var urls := {}
		for k in rec["provenance"]:
			if String(rec["provenance"][k].get("url", "")) != "":
				urls[rec["provenance"][k]["url"]] = true
		var id := String(rec.get("cell_id", rec.get("part_id")))
		if c.link_rows.size() != urls.size():
			bad.append("%s: %d links for %d pages" % [id, c.link_rows.size(), urls.size()])
		for u in urls:
			var head := String(rec["provenance"].values().filter(func(p: Dictionary) -> bool: return p.get("url", "") == u)[0]["source"])
			if c.notes.filter(func(n: String) -> bool: return n.begins_with(BatteryCard.plain(head))).size() != 1:
				bad.append("%s: %s has not exactly one note" % [id, u])
		var words := _text(c) + String(rec.get("source", ""))
		for work in ["reference build", "re-base", "not adopted", "(429)", "HTTP 4", "earlier cited", "refused", "maintainer"]:
			if words.containsn(work):
				bad.append("%s says '%s'" % [id, work])
		c.free()
	out.append(_t("one note and one link per document, and no work notes on screen", bad.is_empty(), str(bad.slice(0, 6))))
	BatteryCard.opener = was_open
	BatteryCard.copier = was_copy
	var labels: Array = []
	for w in [["battery_2s_300", "published"], ["battery_3s_650", "published"], ["battery_4s_650", "published"],
			["battery_6s_1100", "published"], ["battery_6s_1300", "published"], ["battery_4s_1500", "typical (not one product)"],
			["battery_1s_300", "typical (not one product)"]]:
		if PartFacts.part_confidence(_pack(catalog, w[0])) != w[1]:
			labels.append(w[0])
	out.append(_t("a named product is not labelled typical", labels.is_empty(), str(labels)))
	var split := PartSheetTabs.split_links("A pack (https://example.com/p, opened 2026-12-30). Resistance is an estimate.")
	out.append(_t("a link in brackets leaves no broken bracket", split["text"] == "A pack. Resistance is an estimate."
		and split["links"] == ["https://example.com/p"], str(split)))
	return out


static func _own(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	var custom := CellLibrary.custom_cell("Mine", "LiPo", 1500, 50, 100, 5, 30, Vector3(60, 28, 7), "pouch")
	var designed := PackDesign.default_design(lib)
	designed.name = "Built by me"
	var pack := designed.to_record()
	var typed := _pack(catalog, "battery_4s_1300").duplicate(true)
	typed.erase("provenance")
	typed["part_id"] = PartsCatalog.CUSTOM_PREFIX + "typed"
	pack["design"]["legacy"] = true
	for pair in [["custom cell", BatteryCard.for_cell(custom)], ["typed-figures designer pack", BatteryCard.for_pack(pack)],
			["typed pack", BatteryCard.for_pack(typed)]]:
		var card: BatteryCard = pair[1]
		var facts: Array = card.table.facts()
		var all_own := not facts.is_empty()
		for f in facts:
			if f["tag"] != "" or String(f["value"]) == "—":
				all_own = false
		var text := _text(card)
		out.append(_t("%s says your own figure on every row, with values" % pair[0],
			all_own and text.count(BatteryCard.OWN) == facts.size() and not text.contains(BatteryCard.NO_SOURCE),
			"%d rows, %d said" % [facts.size(), text.count(BatteryCard.OWN)]))
		card.free()
	return out


static func _missing_and_long(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var rec := _pack(catalog, "battery_4s_1300").duplicate(true)
	(rec["provenance"] as Dictionary).erase("mah")
	(rec["provenance"]["mass_g"] as Dictionary).erase("url")
	(rec["provenance"]["c_rating"] as Dictionary)["value"] = 45.0
	var long := "A very long source sentence that goes on and on without stopping. ".repeat(12)
	(rec["provenance"]["length_mm"] as Dictionary)["note"] = long
	var card := BatteryCard.for_pack(rec)
	for w in [["Capacity", "a figure with no source record"], ["Mass", "a sourced figure with no page"],
			["Current rating", "a figure its source record no longer matches"]]:
		var f := _fact(card, w[0])
		out.append(_t("%s is not sourced" % w[1], f.get("tag") == SourceTag.NOT_SOURCED and f.get("note") == BatteryCard.NO_SOURCE and f.get("value") != "—", str(f)))
	out.append(_t("a long source is kept whole and wraps",
		_text(card).contains(long.strip_edges()) and card.get_combined_minimum_size().x <= 600.0,
		"width %.0f" % card.get_combined_minimum_size().x))
	card.free()
	return out


static func _check(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	# 4S 1300 by hand: 123.5 A, 0.166 kg x 900 x 35 K / (123.5^2 x 0.0223) = 15.4 s; empty in 1300 x 3.6 / 123.5 = 37.9 s.
	var card := BatteryCard.for_pack(_pack(catalog, "battery_4s_1300"))
	out.append(_t("the check line for the 4S 1300 carries the function's figures",
		card.check_label.text.replace("\u00a0", " ") == "At its rated 123.5 A this pack would reach 60 °C in about 15 s, before it is empty (38 s). Estimate, no cooling.",
		card.check_label.text))
	card.free()
	var bad: Array = []
	for p in catalog.list_category("battery"):
		var r := PackRatingCheck.pack(p)
		var one := BatteryCard.for_pack(p)
		var line := one.check_label.text
		if r["verdict"] == PackRatingCheck.NOT_CALCULATED:
			if not line.contains(String(r["reason"])):
				bad.append(p["part_id"])
		elif not (line.contains("rated %s A" % BatteryCard.number(snappedf(r["current_a"], 0.1)))
				and line.contains(BatteryCard.duration(r["time_to_limit_s"])) and line.contains(BatteryCard.duration(r["time_to_empty_s"]))
				and line.contains("before it is empty") == (r["verdict"] == PackRatingCheck.DOES_NOT_AGREE)):
			bad.append(p["part_id"])
		one.free()
	out.append(_t("every shelf pack's line matches its own check", bad.is_empty(), str(bad)))
	var cell := lib.get_cell("cell_samsung_50s")
	var c := BatteryCard.for_cell(cell)
	var cr := PackRatingCheck.cell(cell)
	out.append(_t("a cell's line says cell and carries the cell's figures",
		c.check_label.text.begins_with("At its rated 20 A this cell") and c.check_label.text.contains(BatteryCard.duration(cr["time_to_empty_s"])),
		c.check_label.text))
	c.free()
	var blank := _pack(catalog, "battery_4s_1300").duplicate(true)
	(blank["specs"] as Dictionary)["internal_r_ohm"] = 0.0
	var b := BatteryCard.for_pack(blank)
	out.append(_t("a check that cannot be worked out says why",
		b.check_label.text == "Heat at full current not calculated: no usable resistance.", b.check_label.text))
	b.free()
	return out


static func _doors(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("battery", "sheet")
	var link := ds.part_sheet.find_child("BatteryCardLink", true, false) as Button
	if link != null:
		link.pressed.emit()
	var card := ds.part_sheet.find_child("BatteryCard", true, false) as BatteryCard
	out.append(_t("the battery sheet opens the fitted pack's card",
		card != null and not card.table.facts().is_empty() and card.table.facts().size() == BatteryProvenance.pack_figures(catalog.get_part(ds.selected_battery())).size(), ""))
	var right := ds.part_sheet.find_child("FactsRightScroll", true, false) as Control
	var hidden := right != null and not right.visible
	var mass := ds.part_sheet.find_child("SheetMassTable", true, false) as Control
	var mass_hidden := mass != null and not mass.visible
	link.pressed.emit()
	out.append(_t("the sources column makes way for the card and comes back", hidden and right.visible, ""))
	out.append(_t("mass is shown once: the sheet's row leaves while the card is open", mass_hidden and mass.visible, ""))
	ds.free()

	var d := PackDesigner.new(catalog, lib, DesignedPacks.load_from("user://test_battery_card_parts.json"),
		PackCharge.load_from("user://test_battery_card_charge.json"), null)
	d.open_new()
	d.set_cell("cell_molicel_p45b")
	d.card_button.pressed.emit()
	var shown := d.card_panel.find_child("BatteryCard", true, false) as BatteryCard
	out.append(_t("the pack designer opens the chosen cell's card",
		d.card_panel.visible and shown != null and _text(shown).contains("P45B") and _fact(shown, "Resistance").get("value") == "7", ""))
	d.set_cell("cell_samsung_50s")
	shown = d.card_panel.find_child("BatteryCard", true, false) as BatteryCard
	out.append(_t("the open card follows the chosen cell", shown != null and _text(shown).contains("50S"), ""))
	d.set_cell("cell_molicel_p45b")
	out.append(_t("an estimated resistance shows (est.) in the designer", (d._figure_values["resistance"] as Label).text.contains("(est.)"),
		(d._figure_values["resistance"] as Label).text))
	d.set_cell("cell_samsung_50s")
	out.append(_t("a sourced resistance shows no (est.)", not (d._figure_values["resistance"] as Label).text.contains("(est.)"),
		(d._figure_values["resistance"] as Label).text))
	d.card_button.pressed.emit()
	out.append(_t("the card closes again", not d.card_panel.visible, ""))
	d.open_pack("battery_4s_1300")
	d.card_button.pressed.emit()
	shown = d.card_panel.find_child("BatteryCard", true, false) as BatteryCard
	out.append(_t("a shelf pack open in the designer shows the pack's own card",
		shown != null and _fact(shown, "Resistance").get("value") == "22.3", ""))
	d.free()
	return out


## Every record on the shelf and in the cell library, with its card: [record, is_cell, id].
static func _records(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	for c in lib.cells():
		out.append([c, true, String(c["cell_id"])])
	for p in catalog.list_category("battery"):
		if not PartsCatalog.is_custom(String(p.get("part_id", ""))):
			out.append([p, false, String(p["part_id"])])
	return out


static func _card(pair: Array) -> BatteryCard:
	return BatteryCard.for_cell(pair[0]) if pair[1] else BatteryCard.for_pack(pair[0])


## Typed here on purpose: row label -> [record key, unit, stored-to-shown factor].
const ROWS := {
	"Cells in series": ["cells", "", 1.0], "Capacity": ["mah", "mAh", 1.0], "Nominal voltage": ["nominal_v", "V", 1.0],
	"Current rating": ["c_rating", "C", 1.0], "Resistance, whole pack": ["internal_r_ohm", "mΩ", 1000.0],
	"Steady current": ["max_cont_a", "A", 1.0], "Burst current": ["max_burst_a", "A", 1.0], "Resistance": ["r_mohm", "mΩ", 1.0],
	"Mass": ["mass_g", "g", 1.0], "Diameter": ["diameter_mm", "mm", 1.0], "Length": ["length_mm", "mm", 1.0],
	"Width": ["width_mm", "mm", 1.0], "Height": ["height_mm", "mm", 1.0], "Thickness": ["thickness_mm", "mm", 1.0],
	"Full voltage": ["full_v", "V", 1.0], "Empty voltage": ["empty_v", "V", 1.0],
}


static func _row_key(label: String) -> Array:
	return ROWS.get(label.trim_suffix(" (AC)").trim_suffix(" (DC)"), [])


static func _every_row(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var rows := 0
	for pair in _records(catalog, lib):
		var card := _card(pair)
		var figures: Dictionary = BatteryProvenance.cell_figures(pair[0]) if pair[1] else BatteryProvenance.pack_figures(pair[0])
		var seen := {}
		for f in card.table.facts():
			rows += 1
			var w := _row_key(String(f["label"]))
			if w.is_empty() or not figures.has(w[0]):
				bad.append("%s: unknown row %s" % [pair[2], f["label"]])
				continue
			seen[w[0]] = true
			if f["unit"] != w[1] or absf(String(f["value"]).to_float() - float(figures[w[0]]) * float(w[2])) > 0.0051:
				bad.append("%s %s shows %s %s for %s" % [pair[2], f["label"], f["value"], f["unit"], figures[w[0]]])
		if seen.size() != figures.size():
			bad.append("%s: %d fields shown of %d" % [pair[2], seen.size(), figures.size()])
		card.free()
	return [_t("every row shows its own field's value and unit", bad.is_empty() and rows > 250, "%d rows %s" % [rows, bad.slice(0, 5)])]


## The AC or DC on screen is the record's: flip it and the screen flips, take the method away and no word is claimed.
static func _kind_from_data(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	for pair in _records(catalog, lib):
		var key := "r_mohm" if pair[1] else "internal_r_ohm"
		var name_of := "Resistance" if pair[1] else "Resistance, whole pack"
		for kind in ["AC", "DC", "unknown", ""]:
			var rec: Dictionary = (pair[0] as Dictionary).duplicate(true)
			rec["provenance"][key]["kind"] = kind
			var card := _card([rec, pair[1], pair[2]])
			var f := _fact(card, name_of)
			var want: String = name_of + (" (%s)" % kind if kind in ["AC", "DC"] else "")
			if f.get("label") != want:
				bad.append("%s '%s' labels it %s" % [pair[2], kind, f.get("label")])
			if (kind == "unknown") != String(f.get("note", "")).contains("does not say whether this is AC or DC"):
				bad.append("%s '%s': the unknown-method sentence is wrong" % [pair[2], kind])
			card.free()
	var shipped := BatteryCard.for_pack(catalog.get_part("battery_4s_1300"))
	var said := String(_fact(shipped, "Resistance").get("note", ""))
	shipped.free()
	return [_t("the AC or DC word comes from the record", bad.is_empty(), str(bad.slice(0, 5))),
		_t("4S 1300 says the review does not state AC or DC", said.contains("does not say whether this is AC or DC"), said)]


## [a caution as the maintainers' research words it, the word the card must carry on that figure's note]
const CAUTIONS := [
	["not precise", "not precise"], ["\\bworn\\b", "worn"], ["\\(AC or DC\\) not stated", "AC or DC"],
	["maximum discharge current", "maximum"], ["unverified guess", "guess"], ["with (the )?80 C", "80 °C"],
	["\\(a limit, not a typical|mOhm \\(max\\)", "ceiling"], ["likely high", "high"],
]


static func _cautions(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var hits := {}
	for pair in _records(catalog, lib):
		var card := _card(pair)
		for f in card.table.facts():
			var w := _row_key(String(f["label"]))
			if w.is_empty():
				continue
			var research := String(pair[0]["provenance"][w[0]].get("research", ""))
			for c in CAUTIONS:
				if RegEx.create_from_string(c[0]).search(research) == null:
					continue
				# A temperature cut belongs to the current or C figure that needs it, not to every mention of one.
				if c[1] == "80 °C" and not w[0] in ["max_cont_a", "max_burst_a", "c_rating"]:
					continue
				hits[c[1]] = true
				if not String(f["note"]).containsn(c[1]):
					bad.append("%s %s: the record warns '%s', the card does not" % [pair[2], w[0], c[1]])
				# The part sheet prints the pack's own source line, so a doubt about its resistance is said there too.
				if not pair[1] and c[1] in ["not precise", "worn"] and not String(pair[0]["source"]).containsn(c[1]):
					bad.append("%s: the source line leaves out '%s'" % [pair[2], c[1]])
		card.free()
	return [_t("a caution in the record always reaches the screen", bad.is_empty() and hits.size() == CAUTIONS.size(),
		"%s %s" % [hits.keys(), bad.slice(0, 5)])]


## Each link wears the number of the note that is about its own document, and each row's marker leads to it.
static func _note_numbers(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var links := 0
	for pair in _records(catalog, lib):
		var card := _card(pair)
		var text := _text(card)
		var number_of := {}
		for row in card.link_rows:
			links += 1
			var address := row.get_child(0) as Label
			var url := address.tooltip_text
			var n := 0
			for i in card.notes.size():
				if address.text == "%s %s" % [Tpl.superscript(i + 1), url]:
					n = i + 1
			if n == 0:
				bad.append("%s: %s has no note number" % [pair[2], url])
				continue
			number_of[url] = n
			var heads: Array = pair[0]["provenance"].values().filter(func(p: Dictionary) -> bool:
				return p.get("url", "") == url and String(p.get("source", "")) != "")
			if not heads.any(func(p: Dictionary) -> bool: return String(card.notes[n - 1]).begins_with(BatteryCard.plain(p["source"]))):
				bad.append("%s: note %d is not about %s" % [pair[2], n, url])
			if not text.contains("%s %s" % [Tpl.superscript(n), card.notes[n - 1]]):
				bad.append("%s: note %d is not printed under its number" % [pair[2], n])
		for f in card.table.facts():
			var w := _row_key(String(f["label"]))
			if w.is_empty():
				continue
			var url := String(pair[0]["provenance"][w[0]].get("url", ""))
			var at := card.notes.find(f["note"]) + 1
			if url != "" and number_of.get(url, 0) != at:
				bad.append("%s %s: marker %d, its page's link says %s" % [pair[2], w[0], at, number_of.get(url)])
			if at > 0 and not text.contains("%s %s\n" % [f["label"], Tpl.superscript(at)]):
				bad.append("%s %s: the row does not wear marker %d" % [pair[2], w[0], at])
		card.free()
	return [_t("each note number leads to its own document's link", bad.is_empty() and links > 25, "%d links %s" % [links, bad.slice(0, 5)])]


## A pack built from cells: only the cell count is the builder's; the rest names the cell it was worked out from.
static func _designed(lib: CellLibrary) -> Array:
	var out: Array = []
	for w in [["cell_molicel_p45b", "Molicel INR-21700-P45B", "the chosen cell"], ["", "Mine", "your cell"]]:
		var design := PackDesign.default_design(lib)
		design.name = "Built by me"
		design.cell = lib.get_cell(w[0]) if w[0] != "" else CellLibrary.custom_cell("Mine", "LiPo", 1500, 50, 100, 5, 30, Vector3(60, 28, 7), "pouch")
		var card := BatteryCard.for_pack(design.to_record())
		var bad: Array = []
		var tags := {}
		for f in card.table.facts():
			if f["label"] == "Cells in series":
				if f["tag"] != "" or f["note"] != "":
					bad.append("cells: %s %s" % [f["tag"], f["note"]])
				continue
			tags[_row_key(String(f["label"]))[0]] = f["tag"]
			if f["note"] != "Worked out by the app from %s, %s." % [w[2], w[1]]:
				bad.append("%s: %s" % [f["label"], f["note"]])
		var text := _text(card)
		if text.count(BatteryCard.OWN) != 1:
			bad.append("%d rows say your own figure" % text.count(BatteryCard.OWN))
		# The P45B's resistance is a guess and its capacity is printed; mass and size rest on the app's own allowances.
		var resistance := "estimate" if w[0] != "" else "derived"
		if tags.get("internal_r_ohm") != resistance or tags.get("mah") != "derived" or tags.get("mass_g") != "estimate" or tags.get("length_mm") != "estimate":
			bad.append(str(tags))
		out.append(_t("a pack designed from %s says what the app worked out" % w[1], bad.is_empty() and tags.size() == 8, str(bad.slice(0, 4))))
		card.free()
	return out
