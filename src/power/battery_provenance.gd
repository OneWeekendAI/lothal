class_name BatteryProvenance
extends RefCounted
## Checks the per-figure `provenance` block of a cell or pack record: every numeric figure is tagged, says where it came
## from or why it is what it is, and still equals the figure the physics reads. A sourced figure also carries `quote`, what the page prints (one number
## with its unit), and a worked-out figure carries `calc`, the arithmetic behind it (K in it is
## LipoResistance.R_AH_MOHM); both must still give the figure, so a
## figure and its provenance value edited together are still caught. `research` is for maintainers and no screen shows it.
## Returns problems as strings.

## Per-cell resistance times capacity, mOhm x Ah. A typo net for units (ohm read as mOhm is 1000x out), not a claim.
const R_AH_MIN := 2.0
const R_AH_MAX := 200.0
## An estimate may be rounded from its arithmetic (35 mOhm for 35.3); a sourced or derived figure may not.
const ROUNDING := 0.015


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
		var wrong := _basis_problem(k, tag, p, float(figures[k]))
		if wrong != "":
			out.append("%s %s" % [at, wrong])
		if p.has("url") and String(p.get("opened", "")).length() != 10:
			out.append("%s has a url with no date opened" % at)
	for k in provenance:
		if not figures.has(k):
			out.append("%s.%s has provenance for no figure" % [id, k])
	return out


## What the figure rests on must still give the figure: the printed quote, or the arithmetic.
static func _basis_problem(key: String, tag: String, p: Dictionary, figure: float) -> String:
	if p.has("calc"):
		var e := Expression.new()
		if e.parse(String(p["calc"]), PackedStringArray(["K"])) != OK:
			return "has arithmetic that cannot be read"
		var got: Variant = e.execute([LipoResistance.R_AH_MOHM])
		var allowed := ROUNDING if tag == SourceTag.ESTIMATE else 1e-6
		if e.has_execute_failed() or absf(float(got) - figure) > absf(figure) * allowed:
			return "is %s but its arithmetic %s gives %s" % [figure, p["calc"], got]
		return ""
	if tag == SourceTag.SOURCED or tag == SourceTag.MEASURED:
		var printed := quoted_figure(key, String(p.get("quote", "")))
		if is_nan(printed) or absf(printed - figure) > 1e-9:
			return "is %s but the page is quoted as '%s'" % [figure, p.get("quote", "")]
	elif tag == SourceTag.DERIVED and key != "cells":
		return "is derived with no arithmetic"
	return ""


## The one number of a quote, in the unit the field is stored in; NAN when the quote does not hold exactly one.
static func quoted_figure(key: String, quote: String) -> float:
	var finder := RegEx.new()
	finder.compile("\\d+(?:\\.\\d+)?")
	var found := finder.search_all(quote)
	if found.size() != 1:
		return NAN
	var v := float(found[0].get_string())
	if key == "mah" and quote.contains("Ah") and not quote.contains("mAh"):
		v *= 1000.0
	if key == "internal_r_ohm" and quote.contains("mOhm"):
		v /= 1000.0
	return v


## `r_ohm_per_cell` in ohms; `mah` of one series group.
static func resistance_problem(id: String, r_ohm_per_cell: float, mah: float) -> String:
	var product := r_ohm_per_cell * 1000.0 * mah / 1000.0
	if product >= R_AH_MIN and product <= R_AH_MAX:
		return ""
	return "%s: %.4f mOhm per cell at %.0f mAh is outside any lithium cell (unit slip?)" % [id, r_ohm_per_cell * 1000.0, mah]
