class_name BatteryProvenance
extends RefCounted
## Checks the per-figure `provenance` block of a cell or pack record: every numeric figure is tagged, says where it came
## from or why it is what it is, and still equals the figure the physics reads. Returns problems as strings.

## Per-cell resistance times capacity, mOhm x Ah. A typo net for units (ohm read as mOhm is 1000x out), not a claim.
const R_AH_MIN := 2.0
const R_AH_MAX := 200.0


static func cell_figures(record: Dictionary) -> Dictionary:
	return (record.get("specs", {}) as Dictionary).duplicate()


static func pack_figures(record: Dictionary) -> Dictionary:
	var out := {"mass_g": record.get("mass_g", 0.0)}
	var s: Dictionary = record.get("specs", {})
	for k in s:
		if typeof(s[k]) in [TYPE_FLOAT, TYPE_INT]:
			out[k] = s[k]
	return out


static func problems(id: String, figures: Dictionary, provenance: Dictionary) -> Array:
	var out: Array = []
	for k in figures:
		var at := "%s.%s" % [id, k]
		if not provenance.get(k) is Dictionary:
			out.append("%s has no provenance" % at)
			continue
		var p: Dictionary = provenance[k]
		var tag := String(p.get("tag", ""))
		if not (tag in SourceTag.VOCAB):
			out.append("%s has no tag from the vocabulary" % at)
		if not p.has("value") or absf(float(p["value"]) - float(figures[k])) > 1e-9:
			out.append("%s: provenance value does not match the figure %s" % [at, figures[k]])
		if tag == SourceTag.SOURCED or tag == SourceTag.MEASURED:
			if not String(p.get("url", "")).begins_with("https://"):
				out.append("%s is %s with no url" % [at, tag])
			if String(p.get("source", "")).strip_edges() == "":
				out.append("%s is %s with no source" % [at, tag])
		elif String(p.get("reason", "")).strip_edges() == "":
			out.append("%s has no reason" % at)
		if p.has("url") and String(p.get("opened", "")).length() != 10:
			out.append("%s has a url with no date opened" % at)
	for k in provenance:
		if not figures.has(k):
			out.append("%s.%s has provenance for no figure" % [id, k])
	return out


## `r_ohm_per_cell` in ohms; `mah` of one series group.
static func resistance_problem(id: String, r_ohm_per_cell: float, mah: float) -> String:
	var product := r_ohm_per_cell * 1000.0 * mah / 1000.0
	if product >= R_AH_MIN and product <= R_AH_MAX:
		return ""
	return "%s: %.4f mOhm per cell at %.0f mAh is outside any lithium cell (unit slip?)" % [id, r_ohm_per_cell * 1000.0, mah]
