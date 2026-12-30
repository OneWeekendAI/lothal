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
		["battery_4s_3000_liion", "Resistance, whole pack (DC)", "150", "mΩ", "derived"],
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
	for pair in [["custom cell", BatteryCard.for_cell(custom)], ["designed pack", BatteryCard.for_pack(pack)],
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
