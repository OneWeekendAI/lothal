class_name BatteryCard
extends VBoxContainer
## The battery card: every figure of a cell or a pack with its unit, tag and source or reason, and the rating check as one
## plain line. Built from templates, like MaterialCard. It only DISPLAYS: the figures and tags come from the record, the
## check from PackRatingCheck. A cell or pack the builder made has no source and says "your own figure".

const OWN := "your own figure"
const VALUE_W := 96
## [key, label, unit, factor from the stored figure to the shown unit], in the order shown.
const CELL_FIGURES := [
	["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0],
	["max_cont_a", "Steady current", "A", 1.0], ["max_burst_a", "Burst current", "A", 1.0],
	["r_mohm", "Resistance", "mΩ", 1.0], ["mass_g", "Mass", "g", 1.0], ["diameter_mm", "Diameter", "mm", 1.0],
	["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0], ["thickness_mm", "Thickness", "mm", 1.0],
	["full_v", "Full voltage", "V", 1.0], ["empty_v", "Empty voltage", "V", 1.0],
]
const PACK_FIGURES := [
	["cells", "Cells in series", "", 1.0], ["mah", "Capacity", "mAh", 1.0], ["nominal_v", "Nominal voltage", "V", 1.0],
	["c_rating", "Current rating", "C", 1.0], ["internal_r_ohm", "Resistance, whole pack", "mΩ", 1000.0],
	["mass_g", "Mass", "g", 1.0], ["length_mm", "Length", "mm", 1.0], ["width_mm", "Width", "mm", 1.0],
	["height_mm", "Height", "mm", 1.0],
]
const NO_SOURCE := "No source is recorded for this figure."

var table: FactTable
var notes: Array = []
var check_label: Label
var own := false


static func for_cell(record: Dictionary) -> BatteryCard:
	var card := BatteryCard.new()
	card._build(record, true)
	return card


static func for_pack(record: Dictionary, titled := true) -> BatteryCard:
	var card := BatteryCard.new()
	card._build(record, false, titled)
	return card


## True for a cell the builder typed, or a pack the builder made or designed.
static func is_own(record: Dictionary, is_cell: bool) -> bool:
	if is_cell:
		return String(record.get("basis", "")) == "custom"
	return PartsCatalog.is_custom(String(record.get("part_id", ""))) or record.has("design")


func _build(record: Dictionary, is_cell: bool, titled := true) -> void:
	name = "BatteryCard"
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	own = is_own(record, is_cell)
	var title := String(record.get("name", "")).replace(" (class)", "")
	if titled:
		add_child(SectionHeading.new(title if title != "" else ("Cell" if is_cell else "Battery"), "", false))
	check_label = Tpl.text(check_line(PackRatingCheck.cell(record) if is_cell else PackRatingCheck.pack(record), is_cell),
		LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	check_label.name = "RatingCheck"
	check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check_label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	check_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(check_label)
	if own:
		var said := Tpl.text("%s made by you, so there is no source." % ("A cell" if is_cell else "A pack"),
			LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		said.name = "OwnNote"
		add_child(said)
	table = FactTable.new(notes, FactTable.LABEL_W, VALUE_W)
	table.name = "CardTable"
	add_child(table)
	var figures: Dictionary = BatteryProvenance.cell_figures(record) if is_cell else BatteryProvenance.pack_figures(record)
	var provenance: Dictionary = record.get("provenance", {})
	var links: Array = []
	for row in (CELL_FIGURES if is_cell else PACK_FIGURES):
		var key := String(row[0])
		if not figures.has(key):
			continue
		var stored := float(figures[key])
		var value := number(stored * float(row[3]))
		var label := String(row[1])
		if own:
			table.add_fact(label, value, String(row[2]), SourceTag.UNTAGGED, "", false, OWN)
			continue
		var p: Dictionary = provenance.get(key, {}) if provenance.get(key) is Dictionary else {}
		var tag := shown_tag(p, stored)
		var why := String(p.get("source", p.get("reason", ""))).strip_edges()
		if tag == SourceTag.NOT_SOURCED:
			why = NO_SOURCE
		if key == "r_mohm" or key == "internal_r_ohm":
			var kind := resistance_kind(why, is_cell)
			if kind != "":
				label += " (%s)" % kind
		table.add_fact(label, value, String(row[2]), tag, plain(why))
		var url := String(p.get("url", ""))
		if tag != SourceTag.NOT_SOURCED and url.begins_with("https://"):
			var line := "%s  (opened %s)" % [url, String(p.get("opened", ""))]
			if not links.has(line):
				links.append(line)
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	doc.name = "CardNotes"
	for line in FactTable.footnote_paragraphs(notes):
		doc.add_paragraph(line, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	doc.add_sources(links)
	add_child(doc)


## The record's tag, or "not sourced" when there is none, when it no longer matches the figure, or when a "sourced" figure
## names no page.
static func shown_tag(p: Dictionary, figure: float) -> String:
	var tag := String(p.get("tag", ""))
	if not (tag in SourceTag.VOCAB) or not p.has("value") or absf(float(p["value"]) - figure) > 1e-9:
		return SourceTag.NOT_SOURCED
	if tag == SourceTag.SOURCED or tag == SourceTag.MEASURED:
		if not String(p.get("url", "")).begins_with("https://") or String(p.get("source", "")).strip_edges() == "":
			return SourceTag.NOT_SOURCED
	elif String(p.get("source", p.get("reason", ""))).strip_edges() == "":
		return SourceTag.NOT_SOURCED
	return tag


## "AC", "DC" or "" when the text about this figure does not settle it. A pack's text often quotes some other cell's AC or
## DC figure, so only the two forms that describe the pack's own figure count there.
static func resistance_kind(text: String, is_cell: bool) -> String:
	if text.begins_with("DC, not AC") or text.contains("class-typical DC figure"):
		return "DC"
	if not is_cell or text.contains("AC or DC"):
		return ""
	var ac := RegEx.new()
	ac.compile("\\bAC\\b")
	return "AC" if ac.search(text) != null else ""


## The record's words as a person reads them.
static func plain(text: String) -> String:
	return Tpl.user_text(text).replace("mOhm", "mΩ")


static func number(v: float) -> String:
	var s := "%.2f" % v
	while s.ends_with("0"):
		s = s.left(-1)
	return s.trim_suffix(".")


static func duration(s: float) -> String:
	return "%.0f\u00a0s" % s if s < 120.0 else "%.0f\u00a0min" % (s / 60.0)


## The one line, from PackRatingCheck's own result.
static func check_line(result: Dictionary, is_cell: bool) -> String:
	var what := "cell" if is_cell else "pack"
	if String(result.get("verdict", "")) == PackRatingCheck.NOT_CALCULATED:
		return "Heat at full current not calculated: %s." % String(result.get("reason", ""))
	var start := "At its printed %s A this %s" % [number(snappedf(float(result["current_a"]), 0.1)), what]
	var hot := float(result["time_to_limit_s"])
	var empty := float(result["time_to_empty_s"])
	if String(result["verdict"]) == PackRatingCheck.DOES_NOT_AGREE:
		return "%s would reach %.0f °C in about %s, before it is empty (%s). Estimate, no cooling." % [
			start, float(result["limit_c"]), duration(hot), duration(empty)]
	return "%s would be empty (%s) before it reached %.0f °C (about %s). Estimate, no cooling." % [
		start, duration(empty), float(result["limit_c"]), duration(hot)]
