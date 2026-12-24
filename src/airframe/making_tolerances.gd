class_name MakingTolerances
extends RefCounted
## FRAME-100 D3: what tolerance a made part carries, from `data/tolerances.json`, and nothing else.
##
## PRINTED parts. The one sourced figure is a print service's quoted dimensional accuracy for prototyping FDM: +/-0.5 % of the
## dimension with a floor of +/-0.5 mm (Protolabs, https://www.protolabs.com/services/3d-printing/fused-deposition-modeling/, read
## 2026-12-18; repeated by https://www.hubs.com/3d-printing/fdm/). For a hole of nominal diameter D the band is
## max(0.5 % D, 0.5 mm) either way. To be sure a bought peg (taken as exact) goes in, the hole must be drawn so its smallest possible size
## still clears it, so the DIAMETRAL clearance needed is that band. The app's own per-drone fit clearance (`PrintSettings.clearance_mm`)
## is a slack on EVERY SIDE, so it gives 2 x clearance across. They are compared, and a shortfall is said as a note: this is a SERVICE
## figure, a tuned desktop printer can be better, and the app holds no nozzle or printer model, so nothing is clamped or changed.
## Vertical holes printing undersized is qualitative in the second source, with no number, and is only quoted as that.
##
## CNC CARBON. Cut width (kerf) and hole tolerance are NOT SOURCED: no supplier specification could be read (see the data file's
## `tried`). `cnc_kerf_mm` and `cnc_hole_tolerance_mm` return NAN, and every text says "not sourced" rather than a number.

const PATH := "res://data/tolerances.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_cache = parsed if parsed is Dictionary else {}
	return _cache


## +/- band on a printed dimension, mm; NAN when the table has no figure.
static func print_band_mm(nominal_mm: float) -> float:
	var row: Dictionary = data().get("print_fdm_service", {})
	if not row.has("accuracy_percent") or not row.has("accuracy_floor_mm"):
		return NAN
	return maxf(float(row["accuracy_percent"]) / 100.0 * absf(nominal_mm), float(row["accuracy_floor_mm"]))


## `{band_mm, needed_diametral_mm, have_diametral_mm, covered, text}` for a printed hole of `hole_mm` and the drone's `printing` block.
static func print_hole(hole_mm: float, printing: Dictionary) -> Dictionary:
	var band := print_band_mm(hole_mm)
	var have := 2.0 * PrintSettings.clearance_mm(printing)
	var out := {"band_mm": band, "needed_diametral_mm": band, "have_diametral_mm": have, "covered": true, "text": ""}
	if is_nan(band):
		out["text"] = "printed hole tolerance: not sourced"
		return out
	out["covered"] = have >= band
	out["text"] = "printed hole: +/-%.2f mm (print-service figure); your clearance gives %.2f mm across%s" % [
		band, have, "" if bool(out["covered"]) else ", less than that - a tuned printer may do better, so print one and check"]
	return out


static func cnc_kerf_mm() -> float:
	var v: Variant = (data().get("cnc_carbon", {}) as Dictionary).get("kerf_mm", null)
	return float(v) if v is float or v is int else NAN


static func cnc_hole_tolerance_mm() -> float:
	var v: Variant = (data().get("cnc_carbon", {}) as Dictionary).get("hole_tolerance_mm", null)
	return float(v) if v is float or v is int else NAN


## Text for the cut sheet: a CNC statement that is a number only when a source gave one. With a document whose cutter is chosen
## (`AirframeDocument.cut_supplier_id`, frame item 17), the figures are that supplier's (`CutSuppliers`, each read on its page);
## without one, the generic `cnc_carbon` entry, which has none.
static func cnc_text(document: AirframeDocument = null) -> String:
	var kerf := cnc_kerf_mm()
	var tol := cnc_hole_tolerance_mm()
	if document != null and not document.cut_supplier_id.is_empty() and not CutSuppliers.supplier(document.cut_supplier_id).is_empty():
		var sid := document.cut_supplier_id
		kerf = CutSuppliers.figure_mm(document, sid, "kerf_mm")
		tol = CutSuppliers.figure_mm(document, sid, "hole_tolerance_mm")
		return "%s CNC cut width: %s; hole tolerance: %s" % [str(CutSuppliers.supplier(sid)["name"]),
			"not published" if is_nan(kerf) else "%.3f mm" % kerf, "not published" if is_nan(tol) else "+/-%.2f mm" % tol]
	return "CNC cut width: %s; hole tolerance: %s" % [
		"not sourced" if is_nan(kerf) else "%.2f mm" % kerf, "not sourced" if is_nan(tol) else "+/-%.2f mm" % tol]


## Nominal diameters (mm) of the motor holes (arm plates) and stack holes (centre plates) as drawn, from each hole's own extent.
## `{motor: [d...], stack: [d...]}`, rounded to 0.1 mm and de-duplicated.
static func drawn_hole_diameters(document: AirframeDocument) -> Dictionary:
	var out := {"motor": [], "stack": []}
	if document == null:
		return out
	for plate in document.plates:
		var kind := "motor" if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM else "stack"
		for hole in AirframeDocument.plate_holes(plate):
			var box := Rect2(hole[0], Vector2.ZERO)
			for p in hole:
				box = box.expand(p)
			var d := snappedf(maxf(box.size.x, box.size.y), 0.1)
			if d > 0.0 and not (out[kind] as Array).has(d):
				(out[kind] as Array).append(d)
	for kind in out:
		(out[kind] as Array).sort()
	return out


## What a drawn hole of this diameter is for, in words, from its size and the kind of plate (arm = motor holes,
## else stack). Sizes only: a hole's purpose is not stored in the drawing, so an unrecognised size is "hole".
static func hole_role(d_mm: float, _kind: String) -> String:
	if absf(d_mm - 3.2) < 0.15:
		return "M3 clearance"
	if absf(d_mm - 2.2) < 0.15:
		return "M2 clearance"
	if d_mm < 3.0:
		return "small hole"
	# No purpose is guessed from size (a 9 mm hole is not known to be a shaft relief): plain words only.
	# M3/M2 above are ISO 273 fine-series clearance diameters, a standard, not a guess.
	if d_mm <= 12.0:
		return "hole"
	return "cut-out"


## Holes grouped by size, each with how many one plate carries (the most on any plate of that kind, so four motors
## do not read as sixteen). `{motor: [{d, count, role}], stack: [...]}`, smallest first.
static func drawn_hole_groups(document: AirframeDocument) -> Dictionary:
	var out := {"motor": [], "stack": []}
	if document == null:
		return out
	var best := {"motor": {}, "stack": {}}
	for plate in document.plates:
		var kind := "motor" if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM else "stack"
		var here := {}
		for hole in AirframeDocument.plate_holes(plate):
			var box := Rect2(hole[0], Vector2.ZERO)
			for p in hole:
				box = box.expand(p)
			var d := snappedf(maxf(box.size.x, box.size.y), 0.1)
			if d > 0.0:
				here[d] = int(here.get(d, 0)) + 1
		for d in here:
			best[kind][d] = maxi(int(best[kind].get(d, 0)), int(here[d]))
	for kind in out:
		var sizes: Array = (best[kind] as Dictionary).keys()
		sizes.sort()
		for d in sizes:
			(out[kind] as Array).append({"d": float(d), "count": int(best[kind][d]), "role": hole_role(float(d), kind)})
	return out


## The lines the cut sheet carries about tolerance: one per kind of hole, then the printed-part line. Empty with no document.
static func sheet_lines(document: AirframeDocument, printing: Dictionary = {}) -> PackedStringArray:
	var lines := PackedStringArray()
	if document == null:
		return lines
	var holes := drawn_hole_diameters(document)
	var groups := drawn_hole_groups(document)
	for kind in ["motor", "stack"]:
		if (groups[kind] as Array).is_empty():
			continue
		var sizes: PackedStringArray = []
		for g in groups[kind]:
			# Diameter, what it is for, and how many on one plate: "M3 clearance 3.2 mm x4". All are diameters.
			sizes.append("%s %.1f mm x%d" % [g["role"], float(g["d"]), int(g["count"])])
		lines.append("%s holes (diameters, per plate): %s. %s." % [kind.capitalize(), ", ".join(sizes), cnc_text(document)])
	if not document.cut_supplier_id.is_empty():
		var rows := CutSuppliers.checks(document, document.cut_supplier_id)
		for r in rows:
			if str(r["state"]) == CutSuppliers.FAIL:
				lines.append("Breaks a %s rule: %s." % [str(CutSuppliers.supplier(document.cut_supplier_id).get("name", "")), str(r["text"]).trim_suffix(".")])
	lines.append("If printed instead of cut: %s." % print_hole(float((holes["motor"] + holes["stack"]).max()) if not (holes["motor"] + holes["stack"]).is_empty() else 3.0, printing)["text"])
	return lines
