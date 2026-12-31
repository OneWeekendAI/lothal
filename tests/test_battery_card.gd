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


static func run(tree: SceneTree) -> Array:
	await tree.process_frame  # the root is in the tree from here, for the width check
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var lib := CellLibrary.load_default()
	out.append_array(_every_line(catalog, lib))
	out.append_array(_screens(catalog, lib))
	out.append_array(_places(lib))
	out.append_array(_plug_ratings(lib))
	out.append_array(_warnings_everywhere(lib))
	out.append_array(_second_pack_on_the_weigh_sheet(lib))
	out.append_array(_fits_the_screen(tree, catalog, lib))
	out.append_array(_links(catalog, lib))
	out.append_array(_missing_and_long(catalog))
	out.append_array(_check(catalog, lib))
	out.append_array(_doors(catalog, lib))
	out.append_array(_cautions(catalog, lib))
	out.append_array(_caution_rules(catalog, lib))
	out.append_array(_starting_values(catalog, lib))
	out.append_array(_method_stated(catalog, lib))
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


static func _check(catalog: PartsCatalog, _lib: CellLibrary) -> Array:
	var out: Array = []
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
	"Temperature limit": ["limit_c", "°C", 1.0], "Capacity at 0 °C": ["cold_capacity_pct", "%", 1.0],
}


static func _row_key(label: String) -> Array:
	return ROWS.get(label.trim_suffix(" (AC)").trim_suffix(" (DC)"), [])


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
			# The cell's own caution and method go with the figure worked out from it.
			var more := ""
			if w[0] != "" and f["label"] == "Current rating":
				more = " Needs an 80 °C temperature cut-off."
			if w[0] == "" and String(f["label"]).begins_with("Resistance"):
				more = " Whether this is AC or DC is not stated."
			if f["note"] != "Worked out by the app from %s, %s.%s" % [w[2], w[1], more]:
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


## What must carry a caution is read from the maintainers' research.
static func _caution_rules(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var missing: Array = []
	var records := _records(catalog, lib)
	# Pages whose readings are called not precise: every resistance citing one carries the same caution.
	var doubted := {}
	for pair in records:
		for p in (pair[0]["provenance"] as Dictionary).values():
			if "not_precise" in p.get("cautions", []) and String(p.get("url", "")) != "":
				doubted[p["url"]] = true
	var amps_cut := RegEx.create_from_string("([0-9.]+) ?A (?:continuous |burst )?(?:\\(|with (?:the |an |a )?)80 C")
	for pair in records:
		var rec: Dictionary = pair[0]
		var record_cut: Array = []
		for m in amps_cut.search_all(String(rec.get("research", ""))):
			record_cut.append(m.get_string(1).to_float())
		for key in rec["provenance"]:
			var p: Dictionary = rec["provenance"][key]
			var research := String(p.get("research", ""))
			var want: Array = []
			if RegEx.create_from_string("\\bworn\\b").search(research) != null:
				want.append("worn_cells")
			if research.contains("not precise") or (key in ["r_mohm", "internal_r_ohm"] and doubted.has(p.get("url", ""))):
				want.append("not_precise")
			if key in ["max_cont_a", "max_burst_a", "c_rating"] and (float(p["value"]) in record_cut
					or (RegEx.create_from_string("temp(erature)? cut").search(research) != null and not research.contains("without"))):
				want.append("temp_cut")
			# The class cells quote a review's readings of the Acehe packs, which are doubted.
			if pair[1] and key == "r_mohm" and research.contains("Acehe"):
				want.append("not_precise")
			var have: Array = p.get("cautions", [])
			for c in want:
				if not c in have:
					missing.append("%s.%s lacks %s" % [pair[2], key, c])
			for c in have:
				if not c in want:
					missing.append("%s.%s is marked %s with nothing in the research for it" % [pair[2], key, c])
	return [_t("the cautions marked on figures are the ones the research calls for", missing.is_empty(), str(missing.slice(0, 5)))]


## A custom cell made by the designer's own button: what nobody typed is never "your own figure", and never becomes
## "derived" in a pack.
static func _starting_values(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	for source in ["cell_molicel_p45b", "cell_lipo_1300"]:
		var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		d.set_cell(source)
		d.set_cell("custom_cell")
		var from := String(lib.get_cell(source)["name"]).replace(" (class)", "")
		var card := BatteryCard.for_cell(d.design.cell)
		var bad: Array = []
		for f in card.table.facts():
			var key: String = _row_key(String(f["label"]))[0]
			var note := String(f["note"])
			var copied: bool = lib.get_cell(source)["specs"].has(key) and is_equal_approx(
				float(lib.get_cell(source)["specs"][key]), float(d.design.cell["specs"][key]))
			if f["tag"] != SourceTag.ESTIMATE or note.contains(BatteryCard.OWN) \
					or not (note.contains("copied from %s" % from) if copied else note.begins_with("The app's starting value")):
				bad.append("%s: '%s' %s" % [key, f["tag"], note])
		if _text(card).contains(BatteryCard.OWN):
			bad.append("says your own figure with nothing typed")
		out.append(_t("custom cell from %s: no untouched figure is called your own" % from, bad.is_empty(), str(bad.slice(0, 4))))
		card.free()

		var pack := BatteryCard.for_pack(d.design.to_record())
		bad = []
		for f in pack.table.facts():
			if f["label"] != "Cells in series" and f["tag"] != SourceTag.ESTIMATE:
				bad.append("%s is %s" % [f["label"], f["tag"]])
		var said := _text(pack)
		if said.contains("only the cell count is yours") or not said.contains("your own cell"):
			bad.append("the pack's note is wrong")
		out.append(_t("a pack of untouched %s figures derives nothing" % from,
			bad.is_empty() and d.design.derive()["resistance_estimated"], str(bad.slice(0, 4))))
		pack.free()

		d.set_custom_field("r_mohm", 9.0)
		d.set_custom_field("mah", 3333.0)
		d.set_chemistry_filter("LiFePO4")
		var after := BatteryCard.for_cell(d.design.cell)
		var typed := _fact(after, "Resistance")
		var mine := _fact(after, "Capacity")
		out.append(_t("typed figures of a custom cell from %s are your own, also after a chemistry change" % from,
			typed.get("tag") == "" and mine.get("tag") == "" and _text(after).count(BatteryCard.OWN) == 2
			and _fact(after, "Mass").get("tag") == SourceTag.ESTIMATE, "%s %s %d" % [typed, mine, _text(after).count(BatteryCard.OWN)]))
		after.free()
		var mixed := BatteryCard.for_pack(d.design.to_record())
		out.append(_t("a pack's figures from typed ones are derived, from untouched ones estimates (%s)" % from,
			_fact(mixed, "Capacity").get("tag") == SourceTag.DERIVED and _fact(mixed, "Nominal voltage").get("tag") == SourceTag.ESTIMATE,
			"%s %s" % [_fact(mixed, "Capacity"), _fact(mixed, "Nominal voltage")]))
		mixed.free()
		d.free()
	return out


## Every resistance the app has from a record says AC or DC, or that it is not stated.
static func _method_stated(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var cards: Array = []
	for pair in _records(catalog, lib):
		cards.append([pair[2], _card(pair)])
	for cell in lib.cells():
		var d := PackDesign.default_design(lib)
		d.cell = cell
		cards.append(["pack of %s" % cell["cell_id"], BatteryCard.for_pack(d.to_record())])
	for pair in cards:
		for f in pair[1].table.facts():
			var label := String(f["label"])
			if label.begins_with("Resistance") and not (label.ends_with("(AC)") or label.ends_with("(DC)")) \
					and not String(f["note"]).contains("AC or DC is not stated"):
				bad.append("%s: %s" % [pair[0], f["note"]])
		pair[1].free()
	return [_t("every resistance says AC, DC or not stated", bad.is_empty(), str(bad.slice(0, 4)))]


## The times in the plain line are the rating check's own, converted here and not by the card.
static func _line_times(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var minutes := 0
	var time := RegEx.create_from_string("([0-9]+)\u00a0(s|min)\\b")
	for pair in _records(catalog, lib):
		var result := PackRatingCheck.cell(pair[0]) if pair[1] else PackRatingCheck.pack(pair[0])
		if result["verdict"] == PackRatingCheck.NOT_CALCULATED:
			continue
		var card := _card(pair)
		var order := ["time_to_limit_s", "time_to_empty_s"] if result["verdict"] == PackRatingCheck.DOES_NOT_AGREE \
			else ["time_to_empty_s"]
		var shown := time.search_all(card.check_label.text)
		if shown.size() != order.size():
			bad.append("%s: %s" % [pair[2], card.check_label.text])
		else:
			for i in order.size():
				var unit := 60.0 if shown[i].get_string(2) == "min" else 1.0
				minutes += 1 if unit > 1.0 else 0
				if absf(shown[i].get_string(1).to_float() * unit - float(result[order[i]])) > unit / 2.0 + 0.001:
					bad.append("%s shows %s for %.1f s" % [pair[2], shown[i].get_string(), float(result[order[i]])])
		card.free()
	return [_t("the plain line shows the check's own times", bad.is_empty() and minutes > 0, "%d in minutes %s" % [minutes, bad.slice(0, 4)])]


# ---------------------------------------------------------------------------
# Every visible line, against what the data says it must be. Nothing below calls the card's own text functions.
# ---------------------------------------------------------------------------

## [record key, row label, unit, stored-to-shown factor], in screen order. Typed here on purpose.
const WANT_CELL := [
	["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0], ["max_cont_a", "Steady current", "A", 1.0],
	["max_burst_a", "Burst current", "A", 1.0], ["r_mohm", "Resistance", "mΩ", 1.0], ["mass_g", "Mass", "g", 1.0],
	["diameter_mm", "Diameter", "mm", 1.0], ["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0],
	["thickness_mm", "Thickness", "mm", 1.0], ["full_v", "Full voltage", "V", 1.0], ["empty_v", "Empty voltage", "V", 1.0],
	["limit_c", "Temperature limit", "°C", 1.0], ["cold_capacity_pct", "Capacity at 0 °C", "%", 1.0],
]
const WANT_PACK := [
	["cells", "Cells in series", "", 1.0], ["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0],
	["c_rating", "Current rating", "C", 1.0], ["internal_r_ohm", "Resistance, whole pack", "mΩ", 1000.0],
	["mass_g", "Mass", "g", 1.0], ["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0], ["height_mm", "Height", "mm", 1.0],
]
const WANT_CAUTION := {
	"worn_cells": "The tester calls the measured cells worn, so a new pack likely reads lower.",
	"not_precise": "The reviewer calls these readings not precise.",
	"temp_cut": "Needs an 80 °C temperature cut-off.",
}
const WANT_UNKNOWN := "Whether this is AC or DC is not stated."
## Pack figure -> the cell figures it is worked out from.
const WANT_FROM := {"mah": ["mah"], "nominal_v": ["nominal_v"], "c_rating": ["max_cont_a", "mah"], "internal_r_ohm": ["r_mohm"]}
const HOT_C := {"LiPo": 60.0, "LiPo HV": 60.0, "Li-ion": 60.0, "LiFePO4": 55.0}


## Every visible line of text under `n`, in screen order.
static func visible_lines(n: Node, out: Array = []) -> Array:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return out
	var text := ""
	if n is Label:
		text = (n as Label).text
	elif n is Button:
		text = (n as Button).text
	if text != "":
		out.append(text)
	for c in n.get_children():
		visible_lines(c, out)
	return out


static func _num(v: float, places: int) -> String:
	var s := String.num(v, places)
	if s.contains("."):
		while s.ends_with("0"):
			s = s.left(-1)
	return s.trim_suffix(".")


static func _said(p: Dictionary) -> Array:
	return (p.get("cautions", []) as Array).map(func(c: String) -> String: return String(WANT_CAUTION.get(c, "?" + c)))


static func _ac_dc(p: Dictionary) -> String:
	return " (%s)" % p["kind"] if String(p.get("kind", "")) in ["AC", "DC"] else ""


static func _time(s: float) -> String:
	return "%.0f\u00a0s" % s if s < 120.0 else "%.0f\u00a0min" % (s / 60.0)


static func _want_check(rec: Dictionary, is_cell: bool) -> String:
	return TestPackCanHold._sentence(rec, is_cell)


## One table row: {key, label, value, unit, tag ("" for none), note, own (the words beside an untagged figure)}.
static func _want_rows(rec: Dictionary, is_cell: bool) -> Array:
	var figures: Dictionary = rec["specs"].duplicate()
	if not is_cell:
		figures["mass_g"] = rec["mass_g"]
	var out: Array = []
	for w in (WANT_CELL if is_cell else WANT_PACK):
		if figures.has(w[0]) and typeof(figures[w[0]]) != TYPE_STRING and not String(w[0]).ends_with("_cell_v"):
			out.append({"key": w[0], "name": w[1], "label": w[1], "value": _num(float(figures[w[0]]) * float(w[3]), 6 if is_cell else 2),
				"unit": w[2], "tag": "", "note": "", "own": ""})
	return out


## A record with its own sources (a library cell or a shelf pack): one note per page.
static func _sourced_rows(rec: Dictionary, is_cell: bool) -> Array:
	var rows := _want_rows(rec, is_cell)
	var heads := {}
	var said := {}
	for row in rows:
		var p: Dictionary = rec["provenance"][row["key"]]
		var at: String = p.get("url", p.get("reason", p.get("source", "")))
		row["at"] = at
		row["tag"] = p["tag"]
		var sentences: Array = [String(p.get("note", p.get("reason", ""))).strip_edges()] + _said(p)
		if row["key"] in ["r_mohm", "internal_r_ohm"]:
			row["label"] = row["name"] + _ac_dc(p)
			if _ac_dc(p) == "":
				sentences.append(WANT_UNKNOWN)
		var text := " ".join(PackedStringArray(sentences.filter(func(x: String) -> bool: return x != "")))
		if not said.has(at):
			said[at] = {}
			heads[at] = ""
		if heads[at] == "":
			heads[at] = String(p.get("source", "")).strip_edges()
		if text != "":
			if not said[at].has(text):
				said[at][text] = []
			said[at][text].append(row["name"])
	for row in rows:
		var each: Dictionary = said[row["at"]]
		var parts: Array = [] if heads[row["at"]] == "" else [heads[row["at"]]]
		for text in each:
			parts.append(text if parts.is_empty() and each.size() == 1 else "%s: %s" % [", ".join(PackedStringArray(each[text])), text])
		row["note"] = Tpl.user_text(" ".join(PackedStringArray(parts))).replace("mOhm", "mΩ")
	return rows


## A custom cell: a figure in `typed` is the person's; any other was copied from `source`.
static func _custom_rows(rec: Dictionary, source: Dictionary, typed: Array) -> Array:
	var rows := _want_rows(rec, true)
	for row in rows:
		var p: Dictionary = (source.get("provenance", {}) as Dictionary).get(row["key"], {})
		if row["key"] in typed:
			row["own"] = "your own figure"
			continue
		row["tag"] = "estimate"
		var words: Array = ["Starting value, copied from %s. You have not changed it." % String(source["name"]).replace(" (class)", "")]
		if p.get("tag") == "estimate":
			words.append("It is an estimate there too.")
		words.append_array(_said(p))
		if row["key"] == "r_mohm":
			row["label"] = row["name"] + _ac_dc(p)
			if _ac_dc(p) == "":
				words.append(WANT_UNKNOWN)
		row["note"] = " ".join(PackedStringArray(words))
	return rows


## A pack built from `cell`; `typed` are the custom cell's own figures, `unsourced` one saved with no marks.
static func _designed_rows(rec: Dictionary, cell: Dictionary, source: Dictionary, typed: Array, unsourced := false) -> Array:
	var rows := _want_rows(rec, false)
	var custom: bool = cell.get("basis") == "custom"
	for row in rows:
		if row["key"] == "cells":
			row["own"] = "your own figure"
			continue
		var words: Array = ["Worked out by the app from %s, %s." % ["your cell" if custom else "the chosen cell",
			String(cell["name"]).replace(" (class)", "")]]
		var guess := not WANT_FROM.has(row["key"])
		var inputs: Array = WANT_FROM.get(row["key"], [])
		if unsourced and not inputs.is_empty():
			words.append("Your cell was saved without a source.")
			guess = true
		for i in inputs.size():
			var p: Dictionary = (source.get("provenance", {}) as Dictionary).get(inputs[i], {})
			var untouched: bool = custom and not unsourced and not inputs[i] in typed
			# A typed figure carries nothing over from the cell it was copied from.
			if custom and not untouched:
				p = {}
			if untouched:
				words.append("That figure is a starting value you have not changed." if i == 0
					else "Its capacity is a starting value you have not changed.")
			guess = guess or untouched or p.get("tag") == "estimate"
			words.append_array(_said(p))
			if row["key"] == "internal_r_ohm":
				row["label"] = row["name"] + _ac_dc(p)
				if _ac_dc(p) == "":
					words.append(WANT_UNKNOWN)
		row["tag"] = "estimate" if guess else "derived"
		row["note"] = " ".join(PackedStringArray(words))
	return rows


## The whole card as lines.
## A cell (or a pack designed from one) whose resistance, as it stands, was read at 1 kHz.
static func _want_1khz(rec: Dictionary, is_cell: bool) -> bool:
	if not is_cell:
		if not rec.has("design") or bool(rec["design"].get("legacy", false)):
			return false
		var own: Variant = rec["design"].get("custom_cell")
		return _want_1khz(own if own is Dictionary else CellLibrary.load_default().get_cell(String(rec["design"].get("cell_id", ""))), true)
	for from in [rec.get("start", {}).get("r_mohm", {}), rec.get("provenance", {}).get("r_mohm", {})]:
		if from is Dictionary and is_equal_approx(float(from.get("value", -1.0)), float(rec["specs"].get("r_mohm", 0.0))):
			return String(from.get("kind", "")) == "AC"
	return false


static func _want_card(rec: Dictionary, is_cell: bool, rows: Array, own_note: String) -> Array:
	var out: Array = [String(rec["name"]).replace(" (class)", "")]
	out.append_array(_want_strip(rec, is_cell, rows))
	out.append(_want_check(rec, is_cell))
	if _want_1khz(rec, is_cell):
		out.append("Its resistance is a 1 kHz AC reading, so the real drop is probably larger.")
	if own_note != "":
		out.append(own_note)
	var notes: Array = []
	var links: Array = []
	for row in rows:
		var marker := ""
		if row["note"] != "":
			if not row["note"] in notes:
				notes.append(row["note"])
			var n := notes.find(row["note"]) + 1
			marker = " " + Tpl.superscript(n)
			var p: Dictionary = (rec.get("provenance", {}) as Dictionary).get(row["key"], {})
			if row.has("at") and p.has("url") and not links.any(func(l: Array) -> bool: return l[0] == p["url"]):
				links.append([p["url"], p["opened"], n])
		var dot := "●" if row["tag"] != "" else ""
		for piece in [row["label"] + marker, row["value"], row["unit"], dot, row["tag"], row["own"]]:
			if piece != "":
				out.append(piece)
	for i in notes.size():
		out.append("%s %s" % [Tpl.superscript(i + 1), notes[i]])
	for l in links:
		out.append_array(["%s %s" % [Tpl.superscript(l[2]), l[0]], "Open page", "Copy link", "opened %s" % l[1]])
	return out


## The cell's own sheet's limit: a cell's, or a designed pack's cell's; 0 for the chemistry's.
static func _limit(rec: Dictionary, s: Dictionary) -> float:
	if not s.has("limit_c") and BatteryCard.is_designed(rec):
		return float(BatteryCard.design_cell(rec).get("specs", {}).get("limit_c", 0.0))
	return float(s.get("limit_c", 0.0))


## "Printed rating" beside "Can hold": the printed figure wears its row's tag; what it can hold is this suite's own sum.
static func _want_strip(rec: Dictionary, is_cell: bool, rows: Array) -> Array:
	var s: Dictionary = rec["specs"]
	var mah := float(s["mah"])
	var amps := float(s["max_cont_a"]) if is_cell else mah / 1000.0 * float(s["c_rating"])
	var o := TestPackCanHold._own(float(s["r_mohm"]) / 1000.0 if is_cell else float(s["internal_r_ohm"]), mah, amps,
		float(s["mass_g"]) if is_cell else float(rec["mass_g"]), 1 if is_cell else int(s["cells"]), float(s["nominal_v"]),
		String(rec["chemistry"]) if is_cell else String(s["chemistry"]), TestPackCanHold._own_area(s), _limit(rec, s),
		0.63 if is_cell else TestPackCanHold._own_share(rec))
	var tag := ""
	for row in rows:
		if row["key"] == ("max_cont_a" if is_cell else "c_rating"):
			tag = row["tag"]
	var out: Array = []
	for word in TestPackCanHold._strip_words(o, tag, TestPackCanHold._own_top(rec, is_cell) if rec.has("provenance") else {}):
		if word == "estimate" or word == tag:
			if word != "":
				out.append("●")
		if word != "":
			out.append(word)
	return out


static func _diff(got: Array, want: Array) -> String:
	for i in maxi(got.size(), want.size()):
		var g := String(got[i]) if i < got.size() else "(nothing)"
		var w := String(want[i]) if i < want.size() else "(nothing)"
		if g != w:
			return "line %d shows '%s', the data says '%s'" % [i, g, w]
	return ""


## [name, record, is_cell, lines the data calls for]
static func _line_table(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var table: Array = []
	for c in lib.cells():
		table.append([c["cell_id"], c, true, _want_card(c, true, _sourced_rows(c, true), "")])
	for p in catalog.list_category("battery"):
		if not PartsCatalog.is_custom(String(p["part_id"])):
			table.append([p["part_id"], p, false, _want_card(p, false, _sourced_rows(p, false), "")])

	var typed_pack: Dictionary = catalog.get_part("battery_4s_1300").duplicate(true)
	typed_pack.erase("provenance")
	typed_pack["part_id"] = PartsCatalog.CUSTOM_PREFIX + "typed"
	var typed_rows := _want_rows(typed_pack, false)
	for row in typed_rows:
		row["own"] = "your own figure"
		if row["key"] == "internal_r_ohm":
			row["note"] = ""
	table.append(["a typed pack", typed_pack, false, _want_card(typed_pack, false, typed_rows, "A pack made by you, so there is no source.")])

	# The designer's own button, then one figure typed: 100 A steady on the LiPo 1500, resistance on the P45B.
	for spec in [["cell_lipo_1500", "max_cont_a", 100.0], ["cell_molicel_p45b", "r_mohm", 9.0]]:
		var source := lib.get_cell(spec[0])
		var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		d.set_cell(spec[0])
		d.set_cell("custom_cell")
		d.set_custom_field(spec[1], spec[2])
		var cell: Dictionary = d.design.cell.duplicate(true)
		table.append(["custom cell from %s" % spec[0], cell, true, _want_card(cell, true, _custom_rows(cell, source, [spec[1]]),
			"A cell made by you, so there is no source. Figures you have not changed are starting values.")])
		var pack := d.design.to_record()
		table.append(["pack of the custom %s" % spec[0], pack, false, _want_card(pack, false,
			_designed_rows(pack, cell, source, [spec[1]]),
			"A pack you designed from your own cell. The app worked its figures out from that cell.")])
		# The same cell as it was saved before starting values were marked.
		var old: Dictionary = cell.duplicate(true)
		old.erase("start")
		var old_rows := _want_rows(old, true)
		for row in old_rows:
			row["own"] = "saved without a source"
		table.append(["old custom %s" % spec[0], old, true, _want_card(old, true, old_rows,
			"A custom cell saved without a source. Which figures you typed is not known.")])
		d.design.cell = old
		var old_pack := d.design.to_record()
		table.append(["pack of the old custom %s" % spec[0], old_pack, false, _want_card(old_pack, false,
			_designed_rows(old_pack, old, source, [], true),
			"A pack you designed from your own cell. The app worked its figures out from that cell.")])
		d.free()

		var design := PackDesign.default_design(lib)
		design.name = "Built by me"
		design.cell = source
		var library_pack := design.to_record()
		table.append(["pack of %s" % spec[0], library_pack, false, _want_card(library_pack, false,
			_designed_rows(library_pack, source, source, []),
			"A pack you designed. The app worked its figures out from the cell; only the cell count is yours.")])

	# Every cell, straight from the designer's button: the card it must show is written from the library cell alone, so a
	# form, size or starting value the button changes is a wrong line.
	for source in lib.cells():
		var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		d.set_cell(String(source["cell_id"]))
		d.set_cell("custom_cell")
		var want: Dictionary = {"name": "Custom cell", "chemistry": source["chemistry"], "form": source["form"],
			"specs": source["specs"].duplicate(), "basis": "custom"}
		# A sheet's temperature limit and cold capacity are not copied into a cell of your own.
		want["specs"].erase("limit_c")
		want["specs"].erase("cold_capacity_pct")
		# How the source's resistance was read travels with the starting value.
		var read: Dictionary = source.get("provenance", {}).get("r_mohm", {})
		want["start"] = {"r_mohm": {"value": want["specs"]["r_mohm"], "kind": read.get("kind", "")}}
		table.append(["untouched custom from %s" % source["cell_id"], d.design.cell.duplicate(true), true,
			_want_card(want, true, _custom_rows(want, source, []),
				"A cell made by you, so there is no source. Figures you have not changed are starting values.")])
		d.free()
	return table


## Custom-cell box name -> the figure it holds.
const WANT_BOXES := {"CustomMah": "mah", "CustomContA": "max_cont_a", "CustomBurstA": "max_burst_a", "CustomRmohm": "r_mohm",
	"CustomMass": "mass_g", "CustomLength": "length_mm", "CustomWidth": "width_mm", "CustomThickness": "thickness_mm",
	"CustomDiameter": "diameter_mm", "Customnominal_v": "nominal_v", "Customfull_v": "full_v", "Customempty_v": "empty_v"}
## chemistry -> [full, empty] volts per cell, shown where a cell types none.
const WANT_VOLTS := {"LiPo": [4.2, 3.0], "LiPo HV": [4.35, 3.0], "Li-ion": [4.2, 2.5], "LiFePO4": [3.65, 2.5]}
## Typed into a box -> [above zero is needed, or zero is fine too]: 0.75 and 0.25 must be kept, less than possible refused.
const TYPED := [0.75, 0.25, 0.0, -1.0]


## The designer's screen (boxes, header, sheet, refused input), the shelf sheet's confidence line and the class wording.
static func _screens(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	var bad: Array = []
	var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
	for source in lib.cells():
		var id := String(source["cell_id"])
		d.set_cell(id)
		d.set_cell("custom_cell")
		var want := {}
		for box_name in WANT_BOXES:
			var key: String = WANT_BOXES[box_name]
			var volts: Array = WANT_VOLTS[source["chemistry"]]
			var v: Variant = source["specs"].get(key, volts[0] if key == "full_v" else (volts[1] if key == "empty_v" else null))
			if v != null:
				var unit: String = {"mah": "mAh", "cont_a": "A", "burst_a": "A", "mohm": "mΩ"}.get(key.trim_prefix("max_").trim_prefix("r_"),
					"V" if key.ends_with("_v") else ("A" if key.ends_with("_a") else ("g" if key == "mass_g" else "mm")))
				want[box_name] = "%s %s" % [_num(float(v), 6), unit]
		var got := {}
		for box in d.custom_box.find_children("Custom*", "SpinBox", true, false):
			got[String(box.name)] = (box as SpinBox).get_line_edit().text
		if got != want:
			bad.append("%s boxes %s, want %s" % [id, got, want])
		var head := (d.find_child("FiguresHeader", true, false) as Label).text
		if head != "Pack figures   ·   from your own cell":
			bad.append("%s header: %s" % [id, head])
		var sheet := PackSheet.to_text(d.design)
		if not sheet.contains("Figures are from your own cell, not measured.") or sheet.contains("ideal") or sheet.contains("datasheet figures"):
			bad.append("%s sheet: %s" % [id, sheet.left(120)])
		if String(d.design.to_record()["source"]) != "pack designer: Custom cell, figures from your own cell":
			bad.append("%s record source: %s" % [id, d.design.to_record()["source"]])
		# A chemistry change keeps the form and sizes too.
		d.set_chemistry_filter("Li-ion" if source["chemistry"] != "Li-ion" else "LiPo")
		for key in ["diameter_mm", "length_mm", "width_mm", "thickness_mm"]:
			if d.design.cell["specs"].get(key) != source["specs"].get(key) or d.design.cell["form"] != source["form"]:
				bad.append("%s after a chemistry change: %s %s" % [id, d.design.cell["form"], d.design.cell["specs"]])
				break
		d.set_chemistry_filter("")
	out.append(_t("a custom cell from each of %d cells shows its own boxes, header and sheet" % lib.cells().size(),
		bad.is_empty() and lib.cells().size() == 14, "%d wrong: %s" % [bad.size(), bad.slice(0, 3)]))

	# Refused input: [box, what the model holds, zero is possible].
	bad = []
	d.set_cell("cell_lipo_1500")
	d.set_cell("custom_cell")
	d.set_wiring(PackDesign.CUSTOM_PLUG, 14, 100.0)
	d.set_custom_plug(60.0, 0.5, 4.0)
	var boxes: Array = []
	for box_name in WANT_BOXES:
		var key: String = WANT_BOXES[box_name]
		if d.custom_box.find_child(box_name, true, false) != null:
			boxes.append([box_name, func() -> float: return float(d.design.cell["specs"].get(key, WANT_VOLTS["LiPo"][0 if key == "full_v" else 1])), false])
	boxes.append_array([
		["LeadLength", func() -> float: return d.design.lead_length_mm, true],
		["PlugAmps", func() -> float: return d.design.custom_connector["continuous_a"], false],
		["PlugMohm", func() -> float: return d.design.custom_connector["contact_resistance_ohm"] * 1000.0, true],
		["PlugMass", func() -> float: return d.design.custom_connector["mass_g"], true],
		["DischargeAmps", func() -> float: return d.discharge_amps, false],
		["ChargeC", func() -> float: return d.charge_c, false],
		["SeriesInput", func() -> float: return float(d.design.series), false],
		["ParallelInput", func() -> float: return float(d.design.parallel), false]])
	for w in boxes:
		for typed in TYPED:
			if String(w[0]).ends_with("Input") and typed > 0.0:
				continue
			var box := d.find_child(w[0], true, false) as SpinBox
			var before: float = w[1].call()
			box.get_line_edit().text = str(typed)
			box.apply()
			box.value_changed.emit(box.value)
			var after: float = w[1].call()
			var said := ""
			# The counts say it in the layout's own note, right under them; every other box under its own row.
			for l in d.find_children("LayoutNote" if String(w[0]).ends_with("Input") else "InputNote", "Label", true, false):
				said += (l as Label).text
			if typed > 0.0 or (typed == 0.0 and w[2]):
				if absf(after - typed) > 1e-9 or said != "":
					bad.append("%s typed %s kept %s '%s'" % [w[0], typed, after, said])
			elif after != before or absf(box.value - before) > 1e-9 or not (said.contains("unchanged") or said.contains("at least 1")):
				bad.append("%s typed %s: now %s, box %s, said '%s'" % [w[0], typed, after, box.value, said])
	out.append(_t("a small typed figure is kept and an impossible one is refused where it can be seen",
		bad.is_empty() and boxes.size() >= 19, "%d boxes %s" % [boxes.size(), bad.slice(0, 4)]))
	d.free()

	# The confidence line of each shelf pack, from the tags in its data (the cell count aside).
	bad = []
	var session := DesignSession.default_for_class("five_inch")
	var packs := 0
	for p in catalog.list_category("battery"):
		if PartsCatalog.is_custom(String(p["part_id"])):
			continue
		packs += 1
		var tags: Array = []
		for key in p["provenance"]:
			if key != "cells":
				tags.append(p["provenance"][key]["tag"])
		var want := "typical (not one product)"
		if tags.has("sourced"):
			want = "published, with some estimates" if tags.has("estimate") else "published"
		session.selection["battery"] = p["part_id"]
		var lines: Array = PartFacts.rows("part/battery", session, catalog).filter(func(r: Array) -> bool: return r[0] == "Confidence")
		if lines != [["Confidence", want]]:
			bad.append("%s: %s, want %s" % [p["part_id"], lines, want])
	out.append(_t("each shelf pack's confidence line agrees with its card", bad.is_empty() and packs == 22, "%d %s" % [packs, bad.slice(0, 4)]))

	bad = []
	# [build grams, class band, wording]
	for w in [[1116.0, "3–6 kg", "lighter than the class"], [3000.0, "3–6 kg", "within the class weight"],
			[6000.0, "3–6 kg", "within the class weight"], [6400.0, "3–6 kg", "heavier than the class"],
			[30.0, "20–50 g", "within the class weight"], [60.0, "20–50 g", "heavier than the class"],
			[200.0, "≤ 249 g", "within the class weight"], [300.0, "≤ 249 g", "heavier than the class"],
			[900.0, "1.0–1.8 kg", "lighter than the class"]]:
		if ClassPicker.against_class(w[0], w[1]) != w[2]:
			bad.append("%s against %s: %s" % [w[0], w[1], ClassPicker.against_class(w[0], w[1])])
	out.append(_t("a stand-in is called lighter or heavier by its weight and the band", bad.is_empty(), str(bad)))
	return out


## Every place outside the battery card that shows a battery figure or a claim about its source, listed from the code:
##   pack designer  header, the six figure rows and their tag column, the layout summary, the bench line
##   build sheet    (PackSheet) the basis lines, cells to buy, busbar note, expected voltage/capacity/mass/size/current/R
##   part sheet     the Mass tag        short facts panel  Confidence        3D view  the pack's print and its callout
## One row per pack; which figures are guesses is read from the data's own tags, and every string is built here.
static func _cases(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var cases: Array = []
	var keys := {"nominal": ["nominal_v"], "mah": ["mah"], "cont": ["c_rating", "mah"], "r": ["internal_r_ohm"],
		"mass": ["mass_g"], "size": ["length_mm", "width_mm", "height_mm"]}
	for p in catalog.list_category("battery"):
		var guess := {}
		var tags: Array = []
		for k in p["provenance"]:
			if k != "cells":
				tags.append(p["provenance"][k]["tag"])
		for k in keys:
			guess[k] = keys[k].any(func(n: String) -> bool: return p["provenance"].get(n, {}).get("tag") == "estimate")
		var conf := "typical (not one product)"
		if tags.has("sourced"):
			conf = "published, with some estimates" if tags.has("estimate") else "published"
		cases.append({"id": String(p["part_id"]), "kind": "shelf", "guess": guess, "conf": conf,
			"mass_tag": String(p["provenance"]["mass_g"]["tag"])})
	for c in lib.cells():
		for typed in [-1, 0, 1]:  # the library cell, a custom copy left alone, a custom copy with every figure typed
			var guess := {"size": true, "mass": true}
			for k in [["nominal", "nominal_v", ""], ["mah", "mah", ""], ["cont", "max_cont_a", ""], ["burst", "max_burst_a", "burst_basis"], ["r", "r_mohm", "r_basis"]]:
				guess[k[0]] = c.get("provenance", {}).get(k[1], {}).get("tag") == "estimate" or c.get(k[2], "") == "estimate"
				if typed >= 0:
					guess[k[0]] = typed == 0  # every starting value left alone is a guess; a typed one is the person's
			var all_guessed: bool = guess["nominal"] and guess["mah"] and guess["cont"] and guess["r"]
			cases.append({"id": String(c["cell_id"]), "kind": "designed", "typed": typed, "guess": guess,
				"conf": "estimated" if all_guessed else "worked out, with some estimates", "mass_tag": "estimate"})
	return cases


static func _m(guess: Dictionary, keys: Array) -> String:
	return " (est.)" if keys.any(func(k: String) -> bool: return bool(guess.get(k, false))) else ""


static func _places(lib: CellLibrary) -> Array:
	var catalog := PartsCatalog.load_default()
	var cases := _cases(catalog, lib)
	var bad := {"header": [], "rows": [], "summary": [], "bench": [], "sheet": [], "part sheet": [], "facts": [], "3D": [], "weigh sheet": []}
	var store := DesignedPacks.load_from("user://test_battery_card_places.json")
	var d := PackDesigner.new(catalog, lib, store, PackCharge.new(), null)
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var drawn := String(ds.session.selection.get("battery", ""))
	var n := 0
	for c in cases:
		n += 1
		var g: Dictionary = c["guess"]
		var shelf: bool = c["kind"] == "shelf"
		var name := "%s/%s/%s" % [c["id"], c["kind"], c.get("typed", "")]
		var id: String = c["id"]
		if shelf:
			d.open_pack(id)
		else:
			d.open_new()
			d.set_cell(c["id"])
			if c["typed"] >= 0:
				d.set_cell("custom_cell")
			if c["typed"] == 1:
				for field in d.design.cell["specs"].keys():
					d.set_custom_field(field, float(d.design.cell["specs"][field]))
			d.design.name = "Case %d" % n
			var made := d.design.to_record()
			id = String(made["part_id"])
			catalog.by_category["battery"].append(made)
			catalog.by_id[id] = made
		var f: Dictionary = d.figures()
		var rec: Dictionary = catalog.get_part(id)
		var dims: Vector3 = f["dims_mm"]
		var basis := ""
		if not shelf:
			basis = "from your own cell" if c["typed"] >= 0 else ("typical" if lib.get_cell(c["id"]).get("basis") == "class-typical" else "ideal / datasheet")

		var head := "Pack figures   ·   %s" % ("as listed on the shelf" if shelf else basis)
		if d.figures_header.text != head:
			bad["header"].append("%s: %s" % [name, d.figures_header.text])

		var want := {
			"voltage": "%.1f V   (%.1f – %.1f)%s" % [f["nominal_v"], f["empty_v"], f["full_v"], _m(g, ["nominal"])],
			"capacity": "%.0f mAh%s   ·   %.1f Wh%s" % [f["mah"], _m(g, ["mah"]), f["wh"], _m(g, ["nominal", "mah"])],
			"mass_g": "%.0f g" % f["mass_g"],
			"mass_g_tag": "estimate" if g["mass"] else "",
			"size": "%.0f × %.0f × %.0f mm" % [dims.x, dims.y, dims.z],
			"size_tag": "estimate" if g["size"] else "",
			"current": "%.0f A steady%s   ·   %.0f A burst%s" % [f["cont_a"], _m(g, ["cont"]), f["burst_a"], _m(g, ["cont" if shelf else "burst"])],
			"resistance": "%.0f mΩ%s" % [f["internal_r_ohm"] * 1000.0, _m(g, ["r"])]}
		for key in want:
			var got: String = (d._figure_values[key] as Label).text
			if got != want[key]:
				bad["rows"].append("%s %s: %s, want %s" % [name, key, got, want[key]])

		var summary := "%.1f V%s   ·   %.0f mAh%s" % [f["nominal_v"], _m(g, ["nominal"]), f["mah"], _m(g, ["mah"])]
		if not d.summary_label.text.ends_with(summary):
			bad["summary"].append("%s: %s" % [name, d.summary_label.text])

		var run_mark := _m(g, ["nominal", "mah", "r"])
		if d.result_label.text.ends_with(" (est.)") != (run_mark != ""):
			bad["bench"].append("%s: %s" % [name, d.result_label.text])
		d.set_tab("recharge")
		d.run_recharge()
		d.run_discharge_test()
		d.set_tab("recharge")
		if d.result_label.text.contains(" at ") and d.result_label.text.ends_with(" (est.)") != (_m(g, ["mah", "r"]) != ""):
			bad["bench"].append("%s recharge: %s" % [name, d.result_label.text])
		d.set_tab("discharge")

		var sheet := PackSheet.to_text(d.design)
		var lines: Array = [
			" mAh%s each)" % _m(g, ["mah"]),
			"  Voltage: %.1f V nominal%s, " % [f["nominal_v"], _m(g, ["nominal"])],
			"  Capacity: %.0f mAh%s, %.1f Wh%s\n" % [f["mah"], _m(g, ["mah"]), f["wh"], _m(g, ["nominal", "mah"])],
			"  Mass: about %.0f g%s\n" % [f["mass_g"], _m(g, ["mass"]) if shelf else " (the wrap and solder allowance is an estimate)"],
			"  Size: %.0f x %.0f x %.0f mm%s\n" % [dims.x, dims.y, dims.z, " (an estimate)" if g["size"] else ""],
			"  Current: %.0f A steady%s, %.0f A burst%s\n" % [f["cont_a"], _m(g, ["cont"]), f["burst_a"], _m(g, ["cont" if shelf else "burst"])],
			"  Internal resistance: %.0f mOhm%s\n" % [f["internal_r_ohm"] * 1000.0, _m(g, ["r"])]]
		if not shelf:
			lines.append("Figures are %s, not measured." % basis)
			lines.append("EXPECTED FIGURES (%s)" % basis)
		if sheet.contains("nickel strip"):
			lines.append("for the pack's %.0f A steady current%s," % [f["cont_a"], _m(g, ["cont"])])
		for line in lines:
			if not sheet.contains(line):
				bad["sheet"].append("%s lacks '%s'" % [name, String(line).strip_edges()])

		# The drone's own screens, with this pack swapped on.
		ds.set_part("battery", id)
		ds.select("part/battery")
		var said: Array = Array(ds.inspector_lines()).filter(func(l: String) -> bool: return l.begins_with("Confidence: "))
		if said != ["Confidence: %s" % c["conf"]]:
			bad["facts"].append("%s: %s, want %s" % [name, said, c["conf"]])
		ds.open_part_sheet("battery", "sheet")
		var table := ds.part_sheet.find_child("SheetMassTable", true, false) as FactTable
		var tag := String(table.facts()[0]["tag"]) if table != null else "(none)"
		if tag != c["mass_tag"]:
			bad["part sheet"].append("%s: mass tagged %s, want %s" % [name, tag, c["mass_tag"]])
		ds.part_sheet.closed.emit()
		var weighed: Array = WeighSheet.model_lines(ds.session.build(catalog)).filter(
			func(l: Dictionary) -> bool: return l["id"] == "pack")
		var want_source: String = "catalog" if c["mass_tag"] == "sourced" else ("derived" if c["mass_tag"] == "derived" else "estimate")
		if weighed.size() != 1 or weighed[0]["source"] != want_source \
				or String(weighed[0]["basis"]).begins_with("published") != (want_source == "catalog"):
			bad["weigh sheet"].append("%s: %s, want %s" % [name, weighed, want_source])
		var s: Dictionary = rec["specs"]
		var printed := "%dS %d MAH %dC" % [int(s["cells"]), int(s["mah"]), int(s["c_rating"])]
		var pin: Dictionary = ds._callout_numbers.get("battery", {})
		if (id != drawn and ds.pack_label_text() != printed) or pin.get("confidence") != c["conf"]:
			bad["3D"].append("%s: '%s' %s, want '%s' %s" % [name, ds.pack_label_text(), pin.get("confidence"), printed, c["conf"]])

	# A pack typed by hand in the older form: nothing on it is called an estimate or a shelf listing.
	var file := FileAccess.open("user://test_battery_card_typed.json", FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(TestDesignedPacks.FIXTURE))
	file.close()
	var old := DesignedPacks.load_from("user://test_battery_card_typed.json")
	var t := PackDesigner.new(catalog, lib, old, PackCharge.new(), null)
	for record in old.records():
		t.open_pack(record["part_id"])
		if t.figures_header.text != "Pack figures   ·   legacy (typed figures)":
			bad["header"].append("typed: " + t.figures_header.text)
		for key in t._figure_values:
			if (t._figure_values[key] as Label).text.contains("est"):
				bad["rows"].append("typed %s: %s" % [key, (t._figure_values[key] as Label).text])
		if PackSheet.to_text(t.design).contains("(est.)"):
			bad["sheet"].append("typed sheet marks a figure")
	t.free()
	d.free()
	ds.free()
	var out: Array = []
	for place in bad:
		out.append(_t("%s: %d packs show their figures and source as the data says" % [place, cases.size()],
			bad[place].is_empty() and cases.size() == 64, "%d wrong: %s" % [bad[place].size(), bad[place].slice(0, 5)]))
	return out


## A custom plug: rating not set (only its mass or resistance typed), below, equal to and above the current.
static func _plug_ratings(lib: CellLibrary) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var unset := "The custom plug's current rating is not set, so it cannot be checked. Type it in Plug rating."
	for w in [["PlugMass", 3.75, unset], ["PlugMohm", 0.6, unset], ["PlugAmps", 39.0, "The Custom connector is rated 39 A continuous and carries 40 A. Use a larger connector."],
			["PlugAmps", 40.0, ""], ["PlugAmps", 41.0, ""]]:
		var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		d.open_new()
		d.set_discharge_mode("constant", 40.0)
		var box := d.find_child(w[0], true, false) as SpinBox
		box.get_line_edit().text = str(w[1])
		box.apply()
		box.value_changed.emit(box.value)
		var said: Array = d.warnings().filter(func(s: String) -> bool: return s.contains("connector") or s.contains("plug"))
		out.append(_t("a plug with %s %s at 40 A says what it can" % [w[0], w[1]],
			said == ([w[2]] if w[2] != "" else []) and (w[0] == "PlugAmps" or d.design.custom_connector["continuous_a"] == 0.0), str(said)))
		d.free()
	# The same with a drone loaded, on a steady load and on the motor load.
	var drone := DesignSession.default_for_class("five_inch").build(catalog)
	for w in [["PlugMass", 3.75], ["PlugMohm", 0.6]]:
		for mode in ["constant", "this_drone"]:
			var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), drone)
			d.open_new()
			d.set_discharge_mode(mode, 40.0)
			var box := d.find_child(w[0], true, false) as SpinBox
			box.get_line_edit().text = str(w[1])
			box.apply()
			box.value_changed.emit(box.value)
			out.append(_t("with a drone, %s load: a plug with only %s typed says its rating is not set" % [mode, w[0]],
				d.warnings().count(unset) == 1 and d.warning_label.text.count(unset) == 1, str(d.warnings())))
			d.free()
	out.append_array(_plug_on_drone(catalog, lib))
	return out


## The drone's own wiring warnings, with a designed pack fitted: an unrated custom plug is said once.
static func _plug_on_drone(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	var said := "The custom plug's current rating is not set, so it cannot be checked. Type it in the pack designer."
	for amps in [0.0, 5.0, 500.0]:
		var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		d.open_new()
		d.design.connector_family = PackDesign.CUSTOM_PLUG
		d.design.custom_connector = {"family": PackDesign.CUSTOM_PLUG, "continuous_a": amps, "burst_a": amps,
			"contact_resistance_ohm": 0.0006, "mass_g": 4.0}
		d.design.name = "Unrated %d" % int(amps)
		var made := d.design.to_record()
		catalog.by_category["battery"].append(made)
		catalog.by_id[made["part_id"]] = made
		var session := DesignSession.default_for_class("five_inch")
		session.selection["battery"] = made["part_id"]
		var warnings := session.build(catalog).warnings()
		var unrated := warnings.filter(func(w: BuildWarning) -> bool: return w.id == &"connector_unrated")
		var over := warnings.filter(func(w: BuildWarning) -> bool: return w.id == &"connector_rating")
		out.append(_t("on the drone, a custom plug rated %.0f A: unrated said %s, overload said %s" % [amps,
				"once" if amps == 0.0 else "never", "once" if amps == 5.0 else "never"],
			unrated.map(func(w: BuildWarning) -> String: return w.message) == ([said] if amps == 0.0 else [])
				and over.size() == (1 if amps == 5.0 else 0), str(unrated.map(func(w: BuildWarning) -> String: return w.message))))
		d.free()
	return out


## What each wiring or battery warning's short places say: [the lab row's third line begins, the drone pin's tag begins].
## Written out here, apart from the two tables that hold them, so neither can drift from the check that raised it.
const SAID_SHORT := {
	&"connector_unrated": ["plug rating not set", "Plug not rated"],
	&"connector_rating": ["plug ", "Plug overloaded"],
	&"connector_mismatch": ["", "Plug does not mate"],
	&"pack_cells_mismatch": ["packs differ in cell count", "Packs differ"],
	&"pack_sag": ["sag cuts max thrust", "Sags"],
	&"harness_ampacity": ["", "Wire overloaded"],
}


## A designed 4S pack whose own plug is rated `amps`, put on the shelf of `catalog`; its id.
static func _plugged_pack(catalog: PartsCatalog, lib: CellLibrary, amps: float) -> String:
	var d := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
	d.open_new()
	d.design.connector_family = PackDesign.CUSTOM_PLUG
	d.design.custom_connector = {"family": PackDesign.CUSTOM_PLUG, "continuous_a": amps, "burst_a": amps,
		"contact_resistance_ohm": 0.0006, "mass_g": 4.0}
	d.design.name = "Plugged %d" % int(amps)
	var made := d.design.to_record()
	d.free()
	catalog.by_category["battery"].append(made)
	catalog.by_id[made["part_id"]] = made
	return String(made["part_id"])


## Every place that shows a wiring or battery warning shows what the check that raised it said, with one pack and with two.
static func _warnings_everywhere(lib: CellLibrary) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var unrated := _plugged_pack(catalog, lib, 0.0)
	var small := _plugged_pack(catalog, lib, 5.0)
	# [case, class, selection changes, wiring-panel changes, the warning it must raise]
	var cases := [
		["unrated plug on the pack", "five_inch", {"battery": unrated}, {}, &"connector_unrated"],
		["unrated plug typed in the wiring panel", "five_inch", {}, {Harness.CONNECTOR_CUSTOM: {"name": "Typed XT60 0 A",
			"family": "XT60", "continuous_a": 0.0, "burst_a": 0.0, "contact_resistance_ohm": 0.0006, "mass_g": 4.0}}, &"connector_unrated"],
		["overloaded plug on the pack", "five_inch", {"battery": small}, {}, &"connector_rating"],
		["a second pack of another cell count", "five_inch", {"battery#2": "battery_2s_450"}, {}, &"pack_cells_mismatch"],
		["a sagging pack", "cinewhoop_3", {}, {}, &"pack_sag"],
		["a thin wire", "cinelifter", {}, {}, &"harness_ampacity"],
	]
	for case in cases:
		for second in [false, true]:
			var session := DesignSession.default_for_class(case[1])
			for slot in case[2]:
				session.selection[slot] = case[2][slot]
			session.harness_overrides = (case[3] as Dictionary).duplicate(true)
			if second:
				if session.selection.has("battery#2"):
					continue
				session.selection["battery#2"] = session.selection["battery"]
			var b := session.build(catalog)
			var all := b.warnings()
			var raised := all.filter(func(w: BuildWarning) -> bool: return w.id == case[4])
			var bad: Array = []
			# A second pack can lift a sag or a thin-wire warning's cause; only the plug and cell-count ones must still be there.
			if raised.is_empty() and not (second and case[4] in [&"pack_sag", &"harness_ampacity"]):
				bad.append("%s was not raised" % case[4])
			var panel := HarnessChecks.warnings_for(b)
			var pins := WarningPins.of_build(b)
			var page: Array = []
			for section in ["Power"]:
				page.append_array(SectionRows.rows(section, b, all))
			for w: BuildWarning in all:
				if not SAID_SHORT.has(w.id):
					continue
				var said: Array = SAID_SHORT[w.id]
				if not w.short.begins_with(said[0]):
					bad.append("%s row says '%s'" % [w.id, w.short])
				if not pins.any(func(p: Dictionary) -> bool: return p["warning"] == w.id and String(p["tag"]).begins_with(said[1]) and p["long"] == w.message):
					bad.append("%s pin says %s" % [w.id, pins.filter(func(p: Dictionary) -> bool: return p["warning"] == w.id).map(func(p: Dictionary) -> String: return p["tag"])])
				if not page.any(func(r: Dictionary) -> bool: return (r["why"] as Array).has(w.message)):
					bad.append("%s is not on the Power page" % w.id)
				if String(w.id).begins_with("connector_") or w.id == &"harness_ampacity":
					if not panel.any(func(h: BuildWarning) -> bool: return h.id == w.id and h.message == w.message):
						bad.append("%s differs in the wiring panel" % w.id)
			for h: BuildWarning in panel:
				if not all.any(func(w: BuildWarning) -> bool: return w.id == h.id and w.message == h.message):
					bad.append("the wiring panel's %s is not on the drone" % h.id)
			out.append(_t("%s, %s: every place says what the check said" % [case[0], "two packs" if second or case[2].has("battery#2") else "one pack"],
				bad.is_empty(), str(bad)))
	return out


## A pack's mass is sourced the same on the weigh sheet whether it is the first pack or the second.
static func _second_pack_on_the_weigh_sheet(lib: CellLibrary) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for id in ["battery_4s_1500", "battery_4s_1300", _plugged_pack(catalog, lib, 60.0)]:
		var first := DesignSession.default_for_class("five_inch")
		first.selection["battery"] = id
		var second := DesignSession.default_for_class("five_inch")
		second.selection["battery#2"] = id
		var a: Array = WeighSheet.model_lines(first.build(catalog)).filter(func(l: Dictionary) -> bool: return l["id"] == "pack")
		var b: Array = WeighSheet.model_lines(second.build(catalog)).filter(func(l: Dictionary) -> bool: return l["id"] == "pack_2")
		var ok: bool = a.size() == 1 and b.size() == 1 and b[0]["source"] == a[0]["source"] and b[0]["basis"] == "second/extra pack: " + String(a[0]["basis"])
		# Shelf packs here are estimates, so "published" would be a false source.
		ok = ok and (id != "battery_4s_1500" or (b.size() == 1 and b[0]["source"] == "estimate"))
		out.append(_t("weigh sheet: %s as a second pack keeps its own source" % id, ok,
			"%s / %s" % [str(a.map(func(l): return [l["source"], l["basis"]])), str(b.map(func(l): return [l["source"], l["basis"]]))]))
	return out


## The designer's window must fit the narrowest screen, or it runs off centre.
static func _fits_the_screen(tree: SceneTree, catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	# In the tree: a control outside it counts none of its children as shown, so it would always fit.
	for layout in [[4, 1], [14, 10]]:
		var wide := PackDesigner.new(catalog, lib, DesignedPacks.new(), PackCharge.new(), null)
		tree.root.add_child(wide)
		wide.open_new()
		wide.set_series(layout[0])
		wide.set_parallel(layout[1])
		var need := wide.window.get_combined_minimum_size().x
		out.append(_t("the pack designer, %dS%dP, fits a 1024 wide screen with its margins" % layout,
			need > 700.0 and need <= 1024.0 - 2 * DesignerShell.MARGIN_X, "%.0f" % need))
		wide.free()
	return out


static func _every_line(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var bad: Array = []
	var table := _line_table(catalog, lib)
	for row in table:
		var card := BatteryCard.for_cell(row[1]) if row[2] else BatteryCard.for_pack(row[1])
		var got := visible_lines(card)
		var wrong := _diff(got, row[3])
		if wrong != "":
			bad.append("%s: %s" % [row[0], wrong])
		for line in got:
			if not String(line).contains("http") and Tpl.leaks_internals(line):
				bad.append("%s leaks: %s" % [row[0], String(line).left(80)])
		card.free()
	return [_t("every visible line of %d battery cards is what its data says" % table.size(),
		bad.is_empty() and table.size() >= 47, "%d wrong: %s" % [bad.size(), bad.slice(0, 4)])]
