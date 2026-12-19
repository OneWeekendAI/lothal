class_name MaterialCard
extends VBoxContainer
## The material card on a frame's Sheet tab: every strength a source was found for, with its value, unit, tag and where it came
## from, per weave direction where the source gave one, and "not sourced" for every property nothing was found for. A property
## with no record is a dash and the words "not sourced": never zero, never the pull strength standing in for it.
## Built only from templates (FactTable, DocSection, SourceTag); the table's rows carry no ids, only words.

const DIRECTION_WORDS := {"any": "", "0/90": " (along the weave)", "45": " (across the weave, 45°)"}
const UNIT_WORDS := {"degC": "°C"}
const TIER_WORDS := {"published": "Measured on this product.", "handbook": "A published value for this class of material, not this product."}

var material_id := ""
var table: FactTable
var notes: Array = []


func _init(p_material_id: String = "", materials: FrameMaterials = null) -> void:
	name = "MaterialCard"
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	material_id = p_material_id
	if materials == null:
		materials = AirframePanel.materials()
	_build(materials)


## What a figure from a different product wears beside its tag; the footnote names the product.
const OTHER_PRODUCT := "other product"


## The footnote of one row: for one record, its tier words, conditions and standard; for several, each product with its own
## value, and the sentence that the app reads the lowest.
static func _footnote(rec: Dictionary) -> String:
	var recs: Array = rec["records"]
	if recs.size() == 1:
		var r: Dictionary = recs[0]
		var words: String = str(TIER_WORDS[str(r["tier"])])
		if str(r["tier"]) != "published":
			words = "Measured on a different product, not this one: %s." % str(r["product"])
		return ("%s %s Standard: %s. %s" % [words, str(r["conditions"]), str(r["standard"]), str(r.get("note", ""))]).strip_edges()
	var lines: Array[String] = ["%d different products give %s; the app uses the lowest, %s." % [recs.size(), value_text(rec), _num(float(rec["value"]))]]
	for r in recs:
		var one: Dictionary = r
		lines.append("%s: %s %s, %s. %s" % [str(one["product"]), value_text(one), str(UNIT_WORDS.get(str(one["unit"]), str(one["unit"]))), str(one["standard"]), str(one["conditions"])])
	return " ".join(lines)


## "848 to 1080" for a printed range, "66" for a single value.
static func value_text(rec: Dictionary) -> String:
	var lo := float(rec["value"])
	var hi := float(rec.get("value_high", lo))
	if is_nan(lo):
		return "—"
	if hi != lo:
		return "%s to %s" % [_num(lo), _num(hi)]
	return _num(lo)


static func _num(v: float) -> String:
	return "%d" % int(round(v)) if absf(v - round(v)) < 0.05 else "%.1f" % v


func _build(materials: FrameMaterials) -> void:
	var m := materials.get_material(material_id)
	if m.is_empty():
		var none := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
		none.add_paragraph("This frame's material is not in the material table, so there is no card to show.")
		add_child(none)
		return
	add_child(SectionHeading.new(str(m.get("name", "")), "", false))
	table = FactTable.new(notes)
	table.name = "MaterialTable"
	add_child(table)
	var urls: Array = []
	var sources: Array = []
	var specs: Dictionary = m.get("specs", {})
	if specs.has("strength_mpa"):
		var pull_tag := SourceTag.truth(str((m.get("catalog", {}) as Dictionary).get("strength_tier", "estimate")), {})
		table.add_fact("Pulling strength", "%d" % int(specs["strength_mpa"]), "MPa", pull_tag,
			"The one figure the arm maths uses today. It is a pulling figure, and is not used as a stand-in for any row below.")
	else:
		table.add_fact("Pulling strength", "—", "", SourceTag.NOT_SOURCED)
	if specs.has("youngs_modulus_45_gpa"):
		table.add_fact("Stiffness across the weave (45°)", "%d" % int(specs["youngs_modulus_45_gpa"]), "GPa", SourceTag.ESTIMATE,
			"A ranking figure, not a measurement.")
		table.add_fact("Pulling strength across the weave (45°)", "—", "", SourceTag.NOT_SOURCED)
	for p in FrameMaterials.STRENGTH_PROPERTIES:
		var prop := str(p["property"])
		var dirs := materials.directions_of(material_id, prop)
		if dirs.is_empty():
			table.add_fact(str(p["label"]), "—", "", SourceTag.NOT_SOURCED)
			continue
		for d in dirs:
			var rec := materials.strength(material_id, prop, str(d))
			var recs: Array = rec["records"]
			# A figure is "sourced" only where every record for it was measured on this very product. A published value for a
			# similar product is an estimate, said in words beside the tag, with the product named in the footnote.
			var other := false
			for r in recs:
				if str((r as Dictionary)["tier"]) != "published":
					other = true
			var unit := str(rec["unit"])
			table.add_fact(str(p["label"]) + str(DIRECTION_WORDS.get(str(d), "")), value_text(rec), str(UNIT_WORDS.get(unit, unit)),
				SourceTag.ESTIMATE if other else SourceTag.SOURCED, Tpl.user_text(_footnote(rec)), false, OTHER_PRODUCT if other else "")
			for r in recs:
				if not urls.has(str((r as Dictionary)["source_url"])):
					urls.append(str((r as Dictionary)["source_url"]))
					sources.append(Tpl.user_text(str((r as Dictionary)["source"])))
	table.add_fact("Layers splitting", "not predicted", "", SourceTag.ABSENT)
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	doc.name = "MaterialNotes"
	for line in FactTable.footnote_paragraphs(notes):
		doc.add_paragraph(line, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	if str((m.get("catalog", {}) as Dictionary).get("form", "")) == "reference":
		doc.add_paragraph("This is aerospace prepreg, a different material from the carbon sheet in a drone frame. It is here only for what it measured.")
	for s in sources:
		doc.add_paragraph(str(s), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	doc.add_sources(urls)
	add_child(doc)


## Every label and value the card shows, joined, for tests.
func shown_text() -> String:
	var out: Array[String] = []
	_collect(self, out)
	return "\n".join(out)


func _collect(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_collect(c, out)
