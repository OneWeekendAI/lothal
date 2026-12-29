class_name MaterialCard
extends VBoxContainer
## The material card on a frame's Sheet tab: every strength a source was found for, with its value, unit, tag and where it came
## from, per weave direction where the source gave one, and "not sourced" for every property nothing was found for. A property
## with no record is a dash and the words "not sourced": never zero, never the pull strength standing in for it.
## Built only from templates (FactTable, DocSection, SourceTag); the table's rows carry no ids, only words.

const DIRECTION_WORDS := {"any": "", "0/90": " (along the weave)", "45": " (across the weave, 45°)", "not stated": " (fibre direction not stated)",
	"along fibres": " (along the fibres)", "across fibres": " (across the fibres)",
	"X-Y": " (printed flat, along the layers)", "Z": " (across the layers)"}
const UNIT_WORDS := {"degC": "°C"}
const TIER_WORDS := {"published": "Measured on this product.", "handbook": "A published value for this class of material, not this product."}
## The value column of a card table is wider than a page table's, so a printed range ("840.5 to 882") sits in the value column
## like every other value instead of taking a left-aligned line of its own.
const VALUE_W := 124
const VALUE_FITS := 15
const DIRECTION_HEADS := {"any": "Any direction", "0/90": "Along the weave (0/90)", "45": "Across the weave (45°)", "not stated": "Fibre direction not stated by the source",
	"along fibres": "Along the fibres", "across fibres": "Across the fibres",
	"X-Y": "Along the layers (X-Y, bars printed flat)", "Z": "Across the layers (Z, bars printed upright)"}
## The four things a builder asks of a material, one row each in every direction: bending, squashing, twisting (in-plane shear) and a bolt hole.
const MAIN_PROPERTIES := ["bending_strength", "compression_strength", "shear_strength", "bearing_strength_offset"]
const HEAT_PROPERTIES := ["glass_transition_c", "hdt_1p8_c", "hdt_0p45_c", "vicat_c"]
const NO_PAGE := "No source page recorded for this figure."

var material_id := ""
## The first section's table and notes (a plate frame has one section; a tube-arm frame has two, `tables` holds both).
var table: FactTable
var tables: Array = []
var notes: Array = []


## `frame` (optional) is the frame's catalogue record. It decides what the card is a card OF: a moulded frame gets the material its
## record names and no strength figures it has no record for; a tube-arm frame gets the arm tube and the plate, each under its own
## heading; any other frame gets the plate material named by `p_material_id`.
func _init(p_material_id: String = "", materials: FrameMaterials = null, frame: Dictionary = {}) -> void:
	name = "MaterialCard"
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	material_id = p_material_id
	if materials == null:
		materials = AirframePanel.materials()
	var record_words := str((frame.get("catalog", {}) as Dictionary).get("material", ""))
	if not frame.is_empty() and is_moulded(frame):
		_build_unsourced(record_words)
		return
	var tube_id := _tube_id(frame, materials)
	if tube_id != "":
		_build(materials, tube_id, "Arm tube")
		_build(materials, _plate_id(frame, p_material_id), "Plates")
		return
	var extra := ""
	if record_words.to_lower().contains("nylon") and not materials.get_material(p_material_id).get("name", "").to_lower().contains("nylon"):
		extra = "The frame record also names nylon (\"%s\"); this card covers the carbon part only, and the nylon part is not sourced." % record_words
	_build(materials, p_material_id, "", extra)


## A one-piece moulded frame: its record names the material in words and carries no strength for it.
static func is_moulded(frame: Dictionary) -> bool:
	var words := str((frame.get("catalog", {}) as Dictionary).get("material", "")).to_lower()
	return str((frame.get("specs", {}) as Dictionary).get("construction", "")) == "moulded" or words.begins_with("injection-moulded")


## What the file does say about an unpaged figure: the source text it was typed from, so the card is plain about it being a
## recollection of a datasheet range and not a figure anyone can open.
## The section sign of the file's maintenance notes (char 167), spelled as a code so the on-screen text scan does not read it as shown text.
const SECTION_SIGN := "\u00a7"


static func _unpaged_words(m: Dictionary) -> String:
	# Only the sentences that name the source: the file's own maintenance notes (the ones that cite its design document) stay out of the card.
	var keep: Array[String] = []
	for sentence in str(m.get("source", "")).split(". "):
		if not sentence.contains(SECTION_SIGN) and not sentence.contains("airframe.md"):
			keep.append(sentence.strip_edges())
	var src := ". ".join(keep).strip_edges()
	if src == "":
		return "No source is named for it either."
	return "The record only says: \"%s\" That text is not a page that can be opened." % src


static func _tube_id(frame: Dictionary, materials: FrameMaterials) -> String:
	var model = frame.get("arm_model", {})
	if not (model is Dictionary):
		return ""
	var id := str((model as Dictionary).get("material_id", ""))
	if id != "" and str((materials.get_material(id).get("catalog", {}) as Dictionary).get("form", "")) == "tube":
		return id
	return ""


static func _plate_id(frame: Dictionary, fallback: String) -> String:
	var hub = (frame.get("arm_model", {}) as Dictionary).get("hub", {})
	if hub is Dictionary and (hub as Dictionary).get("plates") is Dictionary:
		var id := str(((hub as Dictionary)["plates"] as Dictionary).get("material_id", ""))
		if id != "":
			return id
	return fallback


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


func _new_table(sec_notes: Array) -> FactTable:
	var t := FactTable.new(sec_notes, FactTable.LABEL_W, VALUE_W)
	t.value_fits_chars = VALUE_FITS
	t.name = "MaterialTable"
	return t


func _build_unsourced(record_words: String) -> void:
	var words := record_words.strip_edges()
	add_child(SectionHeading.new(words.substr(0, 1).to_upper() + words.substr(1) if words != "" else "Material", "", false))
	table = _new_table(notes)
	tables.append(table)
	add_child(table)
	table.add_fact("Material strengths", "—", "", SourceTag.NOT_SOURCED)
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	doc.name = "MaterialNotes"
	doc.add_paragraph("Material not sourced. This frame's record says only \"%s\" and gives no strength figures for it. The nylon figures on file were measured on laser-sintered printed parts, a different process, so none are shown for this frame." % words,
		LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	add_child(doc)


func _build(materials: FrameMaterials, id: String, role: String, extra_note := "") -> void:
	var m := materials.get_material(id)
	if m.is_empty():
		var none := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
		none.add_paragraph("This frame's material is not in the material table, so there is no card to show.")
		add_child(none)
		return
	var name_text := str(m.get("name", ""))
	var heading := ("%s: %s" % [role, name_text]) if role != "" else name_text
	add_child(SectionHeading.new(heading, "", table != null))
	var sec_notes: Array = []
	var t := _new_table(sec_notes)
	if table == null:
		table = t
		notes = sec_notes
	tables.append(t)
	add_child(t)
	var urls: Array = []
	var sources: Array = []
	var specs: Dictionary = m.get("specs", {})
	var pull_from_record := false
	var own_url := str(m.get("source_url", ""))
	var has_page := own_url.begins_with("https://")
	if has_page:
		# The page is named in words (a long file-name URL would read as an internal id); the figure's tag is the tube row's own tier.
		sources.append(Tpl.user_text(str(m.get("source", ""))))
	if specs.has("strength_mpa"):
		var pull_note := "The one figure the arm maths uses today. It is a pulling figure, and is not used as a stand-in for any other figure below."
		var pull_tag := SourceTag.truth(str((m.get("catalog", {}) as Dictionary).get("strength_tier", "estimate")), {})
		if not has_page:
			# An old figure with no page recorded is an estimate, whatever its tier word says, and the card says why.
			pull_tag = SourceTag.ESTIMATE
			pull_note = NO_PAGE + " " + _unpaged_words(m) + " " + pull_note
		t.add_fact("Pulling strength", "%d" % int(specs["strength_mpa"]), "MPa", pull_tag, pull_note)
	elif not _records_for(m, "tensile_strength", "any").is_empty():
		# No single figure for the arm maths, but a datasheet prints tensile stress at break: the row shows it, with its own source.
		var pull_rec := materials.strength(id, "tensile_strength", "any")
		var pull_recs: Array = pull_rec["records"]
		var pull_shown := t.add_fact("Pulling strength", value_text(pull_rec), str(UNIT_WORDS.get(str(pull_rec["unit"]), str(pull_rec["unit"]))),
			_tag_of(pull_recs), Tpl.user_text(_footnote(pull_rec)), false, OTHER_PRODUCT if _other(pull_recs) else "")
		_hover(pull_shown, pull_recs)
		_collect_sources(pull_recs, urls, sources)
		pull_from_record = true
	else:
		t.add_fact("Pulling strength", "—", "", SourceTag.NOT_SOURCED)
	if specs.has("youngs_modulus_45_gpa"):
		t.add_fact("Stiffness across the weave (45°)", "%d" % int(specs["youngs_modulus_45_gpa"]), "GPa", SourceTag.ESTIMATE,
			(NO_PAGE + " ") + "A ranking figure, not a measurement.")
	var any_bearing := false
	var groups := directions_for(materials, id)
	for d in groups:
		var dir := str(d)
		t.add_child(_group_heading(str(DIRECTION_HEADS.get(dir, dir))))
		for p in FrameMaterials.STRENGTH_PROPERTIES:
			var prop := str(p["property"])
			if prop in HEAT_PROPERTIES:
				continue
			var recs_here := _records_for(m, prop, dir)
			if pull_from_record and prop == "tensile_strength" and dir == "any":
				continue
			if not (prop in MAIN_PROPERTIES) and not (prop == "interlaminar_shear_strength" and id.begins_with("carbon")) and recs_here.is_empty():
				continue
			if prop in FrameMaterials.BEARING_PROPERTIES:
				if prop == "bearing_strength_ultimate" and recs_here.is_empty() and _records_for(m, "bearing_strength_offset", dir).is_empty() == false:
					continue
				any_bearing = _add_bearing(t, materials, id, p, urls, sources, dir) or any_bearing
				continue
			if recs_here.is_empty():
				_add_not_sourced(t, materials, id, str(p["label"]), prop, dir)
				continue
			var rec := materials.strength(id, prop, dir)
			var recs: Array = rec["records"]
			var unit := str(rec["unit"])
			var shown := t.add_fact(str(p["label"]) + str(DIRECTION_WORDS.get(dir, "")), value_text(rec), str(UNIT_WORDS.get(unit, unit)),
				_tag_of(recs), Tpl.user_text(_footnote(rec)), false, OTHER_PRODUCT if _other(recs) else "")
			_hover(shown, recs)
			_collect_sources(recs, urls, sources)
	if _has_heat_rows(id):
		t.add_child(_group_heading("Heat limits"))
		for p in FrameMaterials.STRENGTH_PROPERTIES:
			var prop := str(p["property"])
			if not (prop in HEAT_PROPERTIES):
				continue
			if prop != "glass_transition_c" and id.begins_with("carbon"):
				continue
			var label := ("Glass transition of the resin" if id.begins_with("carbon") else str(p["label"]))
			var recs_h := _records_for(m, prop, "any")
			if recs_h.is_empty():
				_add_not_sourced(t, materials, id, label, prop, "any")
				continue
			var rec_h := materials.strength(id, prop, "any")
			var hr: Array = rec_h["records"]
			var shown_h := t.add_fact(label, value_text(rec_h), "°C", _tag_of(hr), Tpl.user_text(_footnote(rec_h)), false, OTHER_PRODUCT if _other(hr) else "")
			_hover(shown_h, hr)
			_collect_sources(hr, urls, sources)
	t.add_fact("Layers splitting", "not predicted", "", SourceTag.ABSENT)
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	doc.name = "MaterialNotes"
	for line in FactTable.footnote_paragraphs(sec_notes):
		doc.add_paragraph(line, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	if any_bearing:
		doc.add_paragraph("Bolt-hole bearing depends on how far the hole is from the plate edge (e/D) and how wide the plate is (w/D). Every tested condition is listed; a joint reads the nearest lower one, and nothing is guessed for a joint below them all.",
			LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	if str((m.get("catalog", {}) as Dictionary).get("form", "")) == "reference":
		doc.add_paragraph("This is aerospace prepreg, a different material from the carbon sheet in a drone frame. It is here only for what it measured.")
	if extra_note != "":
		doc.add_paragraph(extra_note, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	for s in sources:
		doc.add_paragraph(str(s), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	doc.add_sources(urls)
	add_child(doc)


## The direction groups a material's rows fall in: along and across the weave for a woven sheet, along and across the fibres for a carbon tube,
## one "any direction" group otherwise, then any other direction a record carries (a source that did not say how its coupons were cut).
static func directions_for(materials: FrameMaterials, id: String) -> Array:
	var m := materials.get_material(id)
	var out: Array = []
	if (m.get("specs", {}) as Dictionary).has("youngs_modulus_45_gpa"):
		out = ["0/90", "45"]
	elif materials.process(id) == FrameMaterials.PROCESS_PRINTED and materials.directions_of(id, "tensile_strength").has("X-Y"):
		out = ["X-Y", "Z"]
	elif id.begins_with("carbon") and str((m.get("catalog", {}) as Dictionary).get("form", "")) == "tube":
		out = ["along fibres", "across fibres"]
	else:
		out = ["any"]
	for rec in m.get("strengths", []):
		var d := str((rec as Dictionary).get("direction", "any"))
		if not out.has(d) and not (str(rec["property"]) in HEAT_PROPERTIES):
			out.append(d)
	return out


static func _records_for(m: Dictionary, prop: String, dir: String) -> Array:
	var out: Array = []
	for rec in m.get("strengths", []):
		if str(rec.get("property", "")) == prop and str(rec.get("direction", "any")) == dir:
			out.append(rec)
	return out


## Heat limits are for plastics (and the resin of a carbon part); a metal gets no row.
static func _has_heat_rows(id: String) -> bool:
	if id.begins_with("aluminium") or id.begins_with("steel") or id.begins_with("titanium"):
		return false
	return true


static func _group_heading(text: String) -> Label:
	var l := Tpl.text(text, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	l.name = "GroupHeading"
	return l


## The source on hover: every record's product, standard and page, read without leaving the card.
static func _hover(shown: Label, recs: Array) -> void:
	var lines: Array[String] = []
	for r in recs:
		var one: Dictionary = r
		lines.append("%s (%s). %s" % [str(one["product"]), str(one["standard"]), str(one["source_url"])])
	shown.tooltip_text = "\n".join(lines)
	shown.mouse_filter = Control.MOUSE_FILTER_PASS


func _add_not_sourced(t: FactTable, materials: FrameMaterials, id: String, label: String, prop: String, dir: String) -> void:
	var searched := materials.not_sourced_note(id, prop, dir)
	var shown := t.add_fact(label + str(DIRECTION_WORDS.get(dir, "")), "—", "", SourceTag.NOT_SOURCED, Tpl.user_text(searched) if searched != "" else "")
	if searched != "":
		shown.tooltip_text = searched
		shown.mouse_filter = Control.MOUSE_FILTER_PASS


## A figure is "sourced" only where every record for it was measured on this very product. A published value for a similar
## product is an estimate, said in words beside the tag, with the product named in the footnote.
static func _other(recs: Array) -> bool:
	for r in recs:
		if str((r as Dictionary)["tier"]) != "published":
			return true
	return false


static func _tag_of(recs: Array) -> String:
	return SourceTag.ESTIMATE if _other(recs) else SourceTag.SOURCED


static func _collect_sources(recs: Array, urls: Array, sources: Array) -> void:
	for r in recs:
		if not urls.has(str((r as Dictionary)["source_url"])):
			urls.append(str((r as Dictionary)["source_url"]))
			sources.append(Tpl.user_text(str((r as Dictionary)["source"])))


## One row per tested condition, each saying the e/D and w/D it was tested at. Returns whether any row was added.
func _add_bearing(t: FactTable, materials: FrameMaterials, id: String, p: Dictionary, urls: Array, sources: Array, dir := "any") -> bool:
	var prop := str(p["property"])
	var all: Array = []
	for r in materials.bearing(id, prop == "bearing_strength_ultimate")["records"]:
		if str((r as Dictionary).get("direction", "any")) == dir:
			all.append(r)
	if all.is_empty():
		_add_not_sourced(t, materials, id, str(p["label"]), prop, dir)
		return false
	for r in all:
		var one: Dictionary = r
		var label := "%s, %s" % [str(p["label"]), condition_words(one)]
		var unit := str(one["unit"])
		var single := {"records": [one], "value": one["value"], "value_high": one["value"]}
		t.add_fact(label, value_text(single), str(UNIT_WORDS.get(unit, unit)), _tag_of([one]), Tpl.user_text(_footnote(single)),
			false, OTHER_PRODUCT if _other([one]) else "")
		_collect_sources([one], urls, sources)
	return true


## "e/D 1.5, w/D 6" (and the record's own variant words), the condition a bearing figure was tested at.
static func condition_words(rec: Dictionary) -> String:
	var parts: Array[String] = []
	if rec.has("w_over_d"):
		parts.append("w/D %s" % _num(float(rec["w_over_d"])))
	parts.append("e/D %s" % _num(float(rec["e_over_d"])))
	var out := ", ".join(parts)
	if str(rec.get("variant", "")) != "":
		out += " (%s)" % str(rec["variant"])
	return out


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
