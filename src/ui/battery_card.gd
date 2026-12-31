class_name BatteryCard
extends VBoxContainer
## The battery card: every figure of a cell or a pack with its unit, tag and source or reason, and the rating check as one
## plain line. Built from templates, like MaterialCard. It only DISPLAYS: the figures and tags come from the record, the
## check from PackRatingCheck. A cell or pack the builder typed has no source and says "your own figure". A pack built in the
## pack designer is different: the app worked its figures out from the chosen cell, so those rows name that cell.

const OWN := "your own figure"
## Said of a custom cell saved before starting values were marked: the file cannot tell what was typed.
const UNSOURCED := "saved without a source"
const VALUE_W := 96
## Said of a resistance read at 1 kHz: it misses the slower parts of the drop.
const AC_NOTE := "Its resistance is a 1 kHz AC reading, so the real drop is probably larger."
## [key, label, unit, factor from the stored figure to the shown unit], in the order shown.
const CELL_FIGURES := [
	["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0],
	["max_cont_a", "Steady current", "A", 1.0], ["max_burst_a", "Burst current", "A", 1.0],
	["r_mohm", "Resistance", "mΩ", 1.0], ["mass_g", "Mass", "g", 1.0], ["diameter_mm", "Diameter", "mm", 1.0],
	["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0], ["thickness_mm", "Thickness", "mm", 1.0],
	["full_v", "Full voltage", "V", 1.0], ["empty_v", "Empty voltage", "V", 1.0],
	["limit_c", "Temperature limit", "°C", 1.0], ["cold_capacity_pct", "Capacity at 0 °C", "%", 1.0],
]
const PACK_FIGURES := [
	["cells", "Cells in series", "", 1.0], ["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0],
	["c_rating", "Current rating", "C", 1.0], ["internal_r_ohm", "Resistance, whole pack", "mΩ", 1000.0],
	["mass_g", "Mass", "g", 1.0], ["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0],
	["height_mm", "Height", "mm", 1.0],
]
const NO_SOURCE := "No source is recorded for this figure."
## Said on every resistance that does not give its measuring method.
const KIND_UNKNOWN := "Whether this is AC or DC is not stated."
## The words for each entry a figure's "cautions" list may hold.
const CAUTIONS := {
	"worn_cells": "The tester calls the measured cells worn, so a new pack likely reads lower.",
	"not_precise": "The reviewer calls these readings not precise.",
	"temp_cut": "Needs an 80 °C temperature cut-off.",
}
## The cell figure each worked-out pack figure comes from. Mass and size also rest on the app's wrap and packing guesses.
const FROM_CELL := {"mah": "mah", "nominal_v": "nominal_v", "c_rating": "max_cont_a", "internal_r_ohm": "r_mohm"}

var table: FactTable
var notes: Array = []
var check_label: Label
var rating_strip: FigureStrip
var own := false
## One row per document: its address, the date it was opened, "Open page" and "Copy link".
var link_rows: Array[Control] = []
## How an address is opened and copied. Tests replace both, so no browser is ever started by one.
static var opener := func(url: String) -> void: OS.shell_open(url)
static var copier := func(url: String) -> void: DisplayServer.clipboard_set(url)


static func for_cell(record: Dictionary) -> BatteryCard:
	var card := BatteryCard.new()
	card._build(record, true)
	return card


static func for_pack(record: Dictionary, titled := true, temp_c := PackCold.REFERENCE_C) -> BatteryCard:
	var card := BatteryCard.new()
	card._build(record, false, titled, temp_c)
	return card


## The tag the card puts on a pack's mass, for every other place that names it: the same rule, no card built.
## UNTAGGED means the builder typed it.
static func mass_tag(record: Dictionary) -> String:
	if is_designed(record):
		return PackDesign.worked_out_tag(design_cell(record), "mass_g")
	if is_own(record, false):
		return SourceTag.UNTAGGED
	var p: Variant = (record.get("provenance", {}) as Dictionary).get("mass_g", {})
	return shown_tag(p if p is Dictionary else {}, float(record.get("mass_g", 0.0)))


## True for a pack the pack designer built from cells (not one that is only typed figures).
static func is_designed(record: Dictionary) -> bool:
	var design: Variant = record.get("design")
	return design is Dictionary and not bool((design as Dictionary).get("legacy", false))


## The cell a designed pack was built from: the builder's own, kept in the record, or a library cell by id.
static func design_cell(record: Dictionary) -> Dictionary:
	var design: Dictionary = record.get("design", {})
	if design.get("custom_cell") is Dictionary:
		return design["custom_cell"]
	return CellLibrary.load_default().get_cell(String(design.get("cell_id", "")))


## True for a cell the builder typed, or a pack the builder made or designed.
static func is_own(record: Dictionary, is_cell: bool) -> bool:
	if is_cell:
		return String(record.get("basis", "")) == "custom"
	return PartsCatalog.is_custom(String(record.get("part_id", ""))) or record.has("design")


func _build(record: Dictionary, is_cell: bool, titled := true, temp_c := PackCold.REFERENCE_C) -> void:
	name = "BatteryCard"
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	own = is_own(record, is_cell)
	var title := String(record.get("name", "")).replace(" (class)", "")
	if titled:
		add_child(SectionHeading.new(title if title != "" else ("Cell" if is_cell else "Battery"), "", false))
	var holds := PackCanHold.cell(record, temp_c) if is_cell else PackCanHold.pack(record, temp_c)
	rating_strip = FigureStrip.new(true)
	rating_strip.name = "RatingStrip"
	rating_strip.set_figures(rating_figures(holds, record, is_cell))
	add_child(rating_strip)
	check_label = Tpl.text(can_hold_line(holds, is_cell),
		LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	check_label.name = "RatingCheck"
	check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check_label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	check_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(check_label)
	if temp_c != PackCold.REFERENCE_C:
		var at := Tpl.text("Can hold and this line are worked at %.0f °C, the drone's temperature." % temp_c,
			LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		at.name = "TempNote"
		at.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		at.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
		at.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(at)
	if PackSag.reading_of(record, is_cell) == "AC":
		var read := Tpl.text(AC_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		read.name = "AcNote"
		read.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		read.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
		read.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(read)
	var designed := not is_cell and is_designed(record)
	var cell := design_cell(record) if designed else {}
	var cell_name := String(cell.get("name", "")).replace(" (class)", "")
	if own:
		var words := "%s made by you, so there is no source." % ("A cell" if is_cell else "A pack")
		if is_cell and PackDesign.saved_without_source(record):
			words = "A custom cell saved without a source. Which figures you typed is not known."
		if designed and String(cell.get("basis", "")) == "custom":
			words = "A pack you designed from your own cell. The app worked its figures out from that cell."
		elif designed:
			words = "A pack you designed. The app worked its figures out from the cell; only the cell count is yours."
		elif is_cell and not (record.get("start", {}) as Dictionary).is_empty():
			words += " Figures you have not changed are starting values."
		var said := Tpl.text(words,
			LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
		said.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		said.name = "OwnNote"
		add_child(said)
	table = FactTable.new(notes, FactTable.LABEL_W, VALUE_W)
	table.name = "CardTable"
	add_child(table)
	var figures: Dictionary = BatteryProvenance.cell_figures(record) if is_cell else BatteryProvenance.pack_figures(record)
	var provenance: Dictionary = record.get("provenance", {})
	var shown: Array = (CELL_FIGURES if is_cell else PACK_FIGURES).filter(func(r: Array) -> bool: return figures.has(r[0]))
	var by_document := _document_notes(shown, figures, provenance)
	var documents: Array = []
	for row in shown:
		var key := String(row[0])
		var stored := float(figures[key])
		var value := exact(stored) if is_cell else number(stored * float(row[3]))
		var label := String(row[1])
		if designed and key != "cells":
			var from := "your cell" if String(cell.get("basis", "")) == "custom" else "the chosen cell"
			var why_from := "Worked out by the app from %s, %s." % [from, cell_name if cell_name != "" else "which is not named"]
			var tag_from := PackDesign.worked_out_tag(cell, key)
			if FROM_CELL.has(key):
				var more: Array = []
				var inputs: Array = PackDesign.INPUTS[key]
				if PackDesign.saved_without_source(cell):
					more.append("Your cell was saved without a source.")
				for i in inputs.size():
					var was_start := CellLibrary.start_of(cell, inputs[i])
					var theirs: Dictionary = was_start if not was_start.is_empty() else (cell.get("provenance", {}) as Dictionary).get(inputs[i], {})
					if not was_start.is_empty():
						more.append("That figure is a starting value you have not changed." if i == 0
							else "Its capacity is a starting value you have not changed.")
					more.append_array(caution_words(theirs))
					if key == "internal_r_ohm":
						label += kind_suffix(theirs)
						if kind_suffix(theirs) == "":
							more.append(KIND_UNKNOWN)
				why_from = " ".join(PackedStringArray([why_from] + more))
			table.add_fact(label, value, String(row[2]), tag_from, why_from)
			continue
		var start := CellLibrary.start_of(record, key) if is_cell and own else {}
		if not start.is_empty():
			if key == "r_mohm":
				label += kind_suffix(start)
			table.add_fact(label, value, String(row[2]), SourceTag.ESTIMATE, start_words(start, key))
			continue
		if own:
			table.add_fact(label, value, String(row[2]), SourceTag.UNTAGGED, "", false,
				UNSOURCED if is_cell and PackDesign.saved_without_source(record) else OWN)
			continue
		var p: Dictionary = provenance.get(key, {}) if provenance.get(key) is Dictionary else {}
		var tag := shown_tag(p, stored)
		var why := NO_SOURCE
		var url := ""
		if tag != SourceTag.NOT_SOURCED:
			why = String(by_document.get(_document(p), ""))
			url = String(p.get("url", ""))
		if key == "r_mohm" or key == "internal_r_ohm":
			if tag != SourceTag.NOT_SOURCED:
				label += kind_suffix(p)
		table.add_fact(label, value, String(row[2]), tag, plain(why))
		if url.begins_with("https://") and not documents.any(func(d: Array) -> bool: return d[0] == url):
			documents.append([url, String(p.get("opened", "")), notes.find(plain(why)) + 1])
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	doc.name = "CardNotes"
	for line in FactTable.footnote_paragraphs(notes):
		doc.add_paragraph(line, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	add_child(doc)
	for d in documents:
		var link := _link_row(d[0], d[1], d[2])
		add_child(link)
		link_rows.append(link)


## The note on a custom cell's figure that nobody changed.
static func start_words(start: Dictionary, key: String) -> String:
	var from := String(start.get("from", ""))
	var words: Array = ["The app's starting value. You have not changed it." if from == ""
		else "Starting value, copied from %s. You have not changed it." % from]
	if String(start.get("tag", "")) == SourceTag.ESTIMATE:
		words.append("It is an estimate there too.")
	words.append_array(caution_words(start))
	if key == "r_mohm" and kind_suffix(start) == "":
		words.append(KIND_UNKNOWN)
	return " ".join(PackedStringArray(words))


static func caution_words(p: Dictionary) -> Array:
	return (p.get("cautions", []) as Array).map(func(c: String) -> String: return CAUTIONS[c])


## " (AC)" or " (DC)" as the record says; nothing when the method is not known (the note says so instead).
static func kind_suffix(p: Dictionary) -> String:
	var kind := String(p.get("kind", ""))
	return " (%s)" % kind if kind in ["AC", "DC"] else ""


## Figures that share a page (or, with none, the same words) share one note.
static func _document(p: Dictionary) -> String:
	var url := String(p.get("url", ""))
	return url if url != "" else String(p.get("reason", p.get("source", "")))


## One note per document: what the document is, then what is particular to each of its figures.
static func _document_notes(shown: Array, figures: Dictionary, provenance: Dictionary) -> Dictionary:
	var heads := {}
	var extras := {}
	for row in shown:
		var key := String(row[0])
		var p: Dictionary = provenance.get(key, {}) if provenance.get(key) is Dictionary else {}
		if shown_tag(p, float(figures[key])) == SourceTag.NOT_SOURCED:
			continue
		var at := _document(p)
		var sentences: Array = [String(p.get("note", p.get("reason", ""))).strip_edges()] + caution_words(p)
		if (key == "r_mohm" or key == "internal_r_ohm") and kind_suffix(p) == "":
			sentences.append(KIND_UNKNOWN)
		var said := " ".join(PackedStringArray(sentences.filter(func(s: String) -> bool: return s != "")))
		if not heads.has(at):
			heads[at] = String(p.get("source", "")).strip_edges()
			extras[at] = {}
		elif String(heads[at]) == "":
			heads[at] = String(p.get("source", "")).strip_edges()
		if said != "":
			if not (extras[at] as Dictionary).has(said):
				extras[at][said] = []
			extras[at][said].append(String(row[1]))
	var out := {}
	for at in heads:
		var parts: Array = []
		if String(heads[at]) != "":
			parts.append(String(heads[at]))
		var each: Dictionary = extras[at]
		for said in each:
			# A sentence that covers the whole note needs no figure names in front of it.
			if parts.is_empty() and each.size() == 1:
				parts.append(said)
			else:
				parts.append("%s: %s" % [", ".join(PackedStringArray(each[said])), said])
		out[at] = " ".join(PackedStringArray(parts))
	return out


func _link_row(url: String, opened: String, note_number: int) -> Control:
	var row := VBoxContainer.new()
	row.name = "SourceLink%d" % note_number
	row.add_theme_constant_override("separation", 0)
	var address := Label.new()
	address.text = "%s %s" % [Tpl.superscript(note_number), url]
	address.tooltip_text = url
	address.mouse_filter = Control.MOUSE_FILTER_PASS
	address.clip_text = true
	address.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	address.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	address.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	address.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	address.add_theme_color_override("font_color", LothalTheme.TEXT_FAINT)
	row.add_child(address)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	var open_button := Tpl.link_button("Open page")
	open_button.name = "OpenPage"
	open_button.pressed.connect(func() -> void: opener.call(url))
	actions.add_child(open_button)
	var copy_button := Tpl.link_button("Copy link")
	copy_button.name = "CopyLink"
	copy_button.pressed.connect(func() -> void:
		copier.call(url)
		copy_button.text = "Copied")
	actions.add_child(copy_button)
	var date := Tpl.text("opened %s" % opened, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	date.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(date)
	row.add_child(actions)
	return row


## The record's tag, or "not sourced" when there is none, when it no longer matches the figure, or when a "sourced" figure
## names no page.
static func shown_tag(p: Dictionary, figure: float) -> String:
	var tag := String(p.get("tag", ""))
	if not (tag in SourceTag.VOCAB) or not p.has("value") or absf(float(p["value"]) - figure) > 1e-9:
		return SourceTag.NOT_SOURCED
	if tag == SourceTag.SOURCED or tag == SourceTag.MEASURED:
		if not String(p.get("url", "")).begins_with("https://") or String(p.get("source", "")).strip_edges() == "":
			return SourceTag.NOT_SOURCED
	elif String(p.get("reason", p.get("source", ""))).strip_edges() == "":
		return SourceTag.NOT_SOURCED
	return tag


## The record's words as a person reads them.
static func plain(text: String) -> String:
	return Tpl.user_text(text).replace("mOhm", "mΩ")


static func number(v: float) -> String:
	var s := "%.2f" % v
	while s.ends_with("0"):
		s = s.left(-1)
	return s.trim_suffix(".")


## A cell's own figure, never rounded: what was typed is what shows.
static func exact(v: float) -> String:
	var s := String.num(v, 6)
	if s.contains("."):
		while s.ends_with("0"):
			s = s.left(-1)
	return s.trim_suffix(".")


static func duration(s: float) -> String:
	return "%.0f\u00a0s" % s if s < 120.0 else "%.0f\u00a0min" % (s / 60.0)


## "Printed rating" beside "Can hold", each in amps and C with its tag (PackCanHold's own result).
static func rating_figures(holds: Dictionary, record: Dictionary, is_cell: bool) -> Array:
	var key := "max_cont_a" if is_cell else "c_rating"
	var stored := float((record.get("specs", {}) as Dictionary).get(key, 0.0))
	var tag := ""
	if (record.get("specs", {}) as Dictionary).has("pack_instances"):
		tag = SourceTag.DERIVED   # the app's own sum over the packs fitted
	elif is_designed(record):
		tag = PackDesign.worked_out_tag(design_cell(record), key)
	elif not is_own(record, is_cell):
		var p: Variant = (record.get("provenance", {}) as Dictionary).get(key, {})
		tag = shown_tag(p if p is Dictionary else {}, stored)
	elif is_cell and not CellLibrary.start_of(record, key).is_empty():
		tag = SourceTag.ESTIMATE   # a starting value nobody changed, as its row says
	if not holds["ok"]:
		return [{"label": "Printed rating", "value": "—", "unit": "", "tag": ""},
			{"label": "Can hold", "value": "not calculated", "unit": "", "tag": ""}]
	return [_rating_figure("Printed rating", float(holds["printed_a"]), float(holds["printed_c"]), tag),
		_can_hold_figure(holds)]


## One figure, or a range where nothing limits the pack at the resistance used but something does at the top of its range: a
## single large figure there would read as firmer than it is.
static func _can_hold_figure(holds: Dictionary) -> Dictionary:
	var out := _rating_figure("Can hold", float(holds["steady_a"]), float(holds["steady_c"]), String(holds["tag"]))
	var high := PackCanHold.low_end(holds)
	if not high.is_empty():
		var low := _rating_figure("", float(high["steady_a"]), float(high["steady_c"]), "")
		out["value"] = "%s to %s" % [PowerFigures.amps_text(float(high["steady_a"])), out["value"]]
		out["unit"] = "A, %s to %s" % [String(low["unit"]).trim_prefix("A, ").trim_suffix(" C"), String(out["unit"]).trim_prefix("A, ")]
	return out


static func _rating_figure(label: String, amps: float, c: float, tag: String) -> Dictionary:
	return {"label": label, "value": number(snappedf(amps, 0.1)), "unit": "A, %s C" % number(snappedf(c, 0.1)), "tag": tag}


## The card's one sentence. Heat is PackRatingCheck's line; where a cell's low voltage is the tighter limit and the printed
## rating is over it, the sentence says that instead.
const STILL_AIR := "Estimate: still air, no prop wind counted."


static func can_hold_line(holds: Dictionary, is_cell: bool) -> String:
	var rating: Dictionary = holds["rating"]
	if not holds["ok"]:
		if String(rating.get("verdict", "")) == PackRatingCheck.NOT_CALCULATED:
			return check_line(rating, is_cell)
		return "What it can hold is not calculated: no usable %s." % ", ".join(PackedStringArray(holds["missing"]))
	if String(holds["limited_by"]) == PackCanHold.VOLTAGE and float(holds["printed_a"]) > float(holds["steady_a"]) + 1e-9:
		return "At its printed %s A %s falls under %.1f V before %.0f%% of the %s is used. %s" % [
			number(snappedf(float(holds["printed_a"]), 0.1)), "this cell" if is_cell else "a cell in this pack",
			float(holds["inputs"]["floor_v"]), Build.USABLE_CAPACITY_FRACTION * 100.0, "charge" if is_cell else "pack", STILL_AIR]
	var high := PackCanHold.low_end(holds)
	if not high.is_empty():
		return "At its printed %s A this %s is empty (%s) before it reaches %.0f °C at %s. %s %s" % [
			number(snappedf(float(holds["printed_a"]), 0.1)), "cell" if is_cell else "pack",
			duration(float(rating["time_to_empty_s"])), float(rating["limit_c"]), PackCanHold.ohm_words(holds),
			PackCanHold.may_words(high), STILL_AIR]
	return check_line(rating, is_cell)


## The one line, from PackRatingCheck's own result.
static func check_line(result: Dictionary, is_cell: bool) -> String:
	var what := "cell" if is_cell else "pack"
	if String(result.get("verdict", "")) == PackRatingCheck.NOT_CALCULATED:
		return "Heat at full current not calculated: %s." % String(result.get("reason", ""))
	var start := "At its printed %s A this %s" % [number(snappedf(float(result["current_a"]), 0.1)), what]
	var empty := duration(float(result["time_to_empty_s"]))
	if String(result["verdict"]) == PackRatingCheck.DOES_NOT_AGREE:
		return "%s reaches %.0f °C in about %s, before it is empty (%s). %s" % [
			start, float(result["limit_c"]), duration(float(result["time_to_limit_s"])), empty, STILL_AIR]
	return "%s is empty (%s) before it reaches %.0f °C. Heat is not the limit. %s" % [
		start, empty, float(result["limit_c"]), STILL_AIR]
