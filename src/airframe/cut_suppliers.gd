class_name CutSuppliers
extends RefCounted
## Frame item 17: who cuts the plate, what their published rules are, and where this frame breaks one.
##
## Every number comes from `data/cut_suppliers.json`, which holds only figures read on a supplier's page on a stated date, or
## figures DERIVED from one in a stated way (a routed slot is as wide as its bit; a round bit leaves its own radius in an inside
## corner). A rule with no figure is a GREY row with the page's reason, never a pass. No price is estimated: a row says
## "quote from supplier" unless a page publishes a price.
##
## The checks reuse the cutter geometry the frame already has (`ReadyToCut`: inside corners and gaps against a bit), run with the
## SUPPLIER's bit rather than the one set on the frame, plus two hole rules: a hole smaller than the bit cannot be routed (it is a
## drilling job), and a screw clearance hole must still clear its screw at the hole's worst published size.
##
## Weave (sourced: Oscar Liang, data file `weave`): a 0/90 carbon plate is stronger cut along its weave and weaker at 45 degrees to
## it. The cut sheet keeps every part at its drawn rotation (FrameExport._placed_plates), so the sheet's weave is the plan's x axis,
## and an arm's angle to the weave is its root-to-tip direction folded into 0..45 degrees.

const PATH := "res://data/cut_suppliers.json"

const PASS := "pass"
const FAIL := "fail"
const GREY := "grey"

## An arm this many degrees or more off the nearest weave axis is "at 45 degrees to the weave": past half way to 45, it is nearer the
## weak direction than the strong one. The fold is exact; this split is the plain halfway point, not a sourced figure.
const WEAVE_WARN_DEG := 22.5

## The nominal screw a clearance hole is for (ISO 273 fine-series clearance: M3 3.2 mm, M2 2.2 mm, as MakingTolerances.hole_role).
const SCREW_FOR_CLEARANCE := {"M3 clearance": 3.0, "M2 clearance": 2.0}

## Test hook: a named way of being wrong, so the suite can prove each check catches it. "" in the app.
static var plant := ""

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_cache = parsed if parsed is Dictionary else {}
	return _cache


static func ids() -> Array:
	var out: Array = []
	for s in data().get("suppliers", []):
		out.append(str(s["id"]))
	return out


static func supplier(id: String) -> Dictionary:
	for s in data().get("suppliers", []):
		if str(s["id"]) == id:
			return s
	return {}


## A supplier figure in mm, or NAN when the page gives none. "document" means the frame's own cutting bit (your own machine).
static func figure_mm(document: AirframeDocument, id: String, key: String) -> float:
	var v: Variant = supplier(id).get(key, null)
	if v is String and str(v) == "document":
		var bit := ReadyToCut.bit_diameter_mm(document)
		return bit * 0.5 if key == "min_inside_radius_mm" else bit
	if v is float or v is int:
		return float(v)
	return NAN


static func _why(id: String, key: String) -> String:
	var s := supplier(id)
	var base := key.trim_suffix("_mm")
	return str(s.get(base + "_reason", s.get(base + "_derived", "not published")))


static func _url(id: String, key: String) -> String:
	var s := supplier(id)
	var base := key.trim_suffix("_mm")
	return str(s.get(base + "_url", s.get("bit_url", s.get("price_url", ""))))


static func _row(id: String, title: String, state: String, value: String, limit: String, text: String, url: String, tag: String) -> Dictionary:
	return {"id": id, "title": title, "state": state, "value": value, "limit": limit, "text": text, "url": url, "tag": tag}


## The per-supplier rule rows for `document`: `[{id, title, state (pass|fail|grey), value, limit, text, url, tag, ...}]`.
## Rows, in order: cut width, inside corners, gaps, holes the bit can route, screw clearance at tolerance, minimum web, price.
static func checks(document: AirframeDocument, id: String) -> Array:
	var out: Array = []
	var s := supplier(id)
	if document == null or s.is_empty():
		return out
	var read_on := str(s.get("read_on", ""))
	var bit := figure_mm(document, id, "bit_mm")
	var derived_tag := "derived" if str(s.get("bit_mm", "")) != "document" else "your setting"

	# 1. Cut width.
	var kerf := figure_mm(document, id, "kerf_mm")
	if is_nan(kerf):
		out.append(_row("kerf", "Cut width", GREY, "not published", "", _why(id, "kerf_mm"), _url(id, "kerf_mm"), "not sourced"))
	else:
		out.append(_row("kerf", "Cut width", PASS, "%.3f mm" % kerf, "", "Derived: %s. The shop's toolpath runs %.2f mm outside the part line; draw the part at its finished size." % [
			_why(id, "kerf_mm"), kerf * 0.5], _url(id, "bit_mm"), derived_tag))

	# 2 + 3. Inside corners and gaps, by the frame's own cutter geometry with this supplier's bit.
	if is_nan(bit):
		out.append(_row("corners", "Inside corners the bit can follow", GREY, "", "", _why(id, "min_inside_radius_mm"), "", "not sourced"))
		out.append(_row("gaps", "Gaps the bit fits", GREY, "", "", _why(id, "bit_mm"), "", "not sourced"))
	else:
		var probe := AirframeDocument.new()
		probe.plates = document.plates
		probe.cutting_bit_mm = bit if plant != "corners_use_frame_bit" else ReadyToCut.bit_diameter_mm(document)
		var tight := 0
		var tight_plates := 0
		var gap_min := INF
		for w in ReadyToCut.warnings(probe):
			if w.id == ReadyToCut.TIGHT_CORNER:
				tight += (w.values["corners"] as Array).size()
				tight_plates += 1
			elif w.id == ReadyToCut.NARROW_GAP:
				gap_min = minf(gap_min, float(w.values["width_mm"]))
		var r := bit * 0.5
		out.append(_row("corners", "Inside corners the bit can follow", FAIL if tight > 0 else PASS,
			"%d tighter" % tight if tight > 0 else "none tighter", "R %.3f mm" % r,
			("%d inside corner%s on %d plate%s are tighter than the %.2f mm bit's radius; the cut part keeps a %.2f mm fillet there." % [tight, "" if tight == 1 else "s",
				tight_plates, "" if tight_plates == 1 else "s", bit, r]) if tight > 0 else "Every inside corner is at least the bit's radius.",
			_url(id, "bit_mm"), derived_tag))
		out[-1]["count"] = tight
		out.append(_row("gaps", "Gaps the bit fits", FAIL if is_finite(gap_min) else PASS,
			"%.2f mm" % gap_min if is_finite(gap_min) else "none narrower", "%.3f mm" % bit,
			"A gap %.2f mm wide is narrower than the %.2f mm bit, which cannot cut it." % [gap_min, bit] if is_finite(gap_min) else "No gap is narrower than the bit.",
			_url(id, "bit_mm"), derived_tag))

	# 4. Holes the bit can route: a hole smaller than the bit is a drilling job.
	var min_hole := figure_mm(document, id, "min_routed_hole_mm")
	var holes := hole_list(document)
	if is_nan(min_hole):
		out.append(_row("routed_holes", "Holes the bit can route", GREY, "", "", _why(id, "min_routed_hole_mm"), "", "not sourced"))
	else:
		var small := 0
		var sizes := {}
		for h in holes:
			var d := float(h["d"])
			var limit := min_hole if plant != "hole_limit_radius" else min_hole * 0.5
			if d < limit - 1.0e-6:
				small += 1
				sizes[snappedf(d, 0.1)] = true
		var size_list := PackedStringArray()
		for d in sizes.keys():
			size_list.append("%.1f" % float(d))
		out.append(_row("routed_holes", "Holes the bit can route", FAIL if small > 0 else PASS,
			"%d smaller" % small if small > 0 else "all routable", "%.3f mm" % min_hole,
			("%d hole%s (%s mm) are smaller than the %.2f mm bit: they cannot be routed and must be drilled. Say so on the order." % [small,
				"" if small == 1 else "s", ", ".join(size_list), min_hole]) if small > 0 else "Every hole is at least the bit's diameter.",
			_url(id, "bit_mm"), derived_tag))
		out[-1]["count"] = small

	# 5. Screw clearance at the published hole tolerance: the smallest the hole can come out must still clear its screw.
	var tol := figure_mm(document, id, "hole_tolerance_mm")
	if is_nan(tol):
		out.append(_row("clearance", "Screw holes clear at the hole tolerance", GREY, "", "", _why(id, "hole_tolerance_mm"), "", "not sourced"))
	else:
		var worst := INF
		var worst_d := 0.0
		var tight_n := 0
		var checked := 0
		for h in holes:
			var role := MakingTolerances.hole_role(float(h["d"]), "")
			if not SCREW_FOR_CLEARANCE.has(role):
				continue
			checked += 1
			var smallest := float(h["d"]) - (tol if plant != "tolerance_added" else -tol)
			var slack := smallest - float(SCREW_FOR_CLEARANCE[role])
			if slack < worst:
				worst = slack
				worst_d = float(h["d"])
			if slack < 0.0:
				tight_n += 1
		if checked == 0:
			out.append(_row("clearance", "Screw holes clear at the hole tolerance", GREY, "", "+/-%.2f mm" % tol, "No M2 or M3 clearance hole is drawn.", _url(id, "hole_tolerance_mm"), "read"))
		else:
			out.append(_row("clearance", "Screw holes clear at the hole tolerance", FAIL if tight_n > 0 else PASS,
				"%.2f mm spare" % worst, "+/-%.2f mm" % tol,
				"%s. A %.1f mm hole can come out %.2f mm, %s its screw by %.2f mm." % [str(s.get("hole_tolerance_text", "")), worst_d, worst_d - tol,
					"still clearing" if worst >= 0.0 else "too small for", absf(worst)],
				_url(id, "hole_tolerance_mm"), "read"))
			out[-1]["spare_mm"] = worst

	# 6. Minimum web: no supplier page read publishes one.
	var web := figure_mm(document, id, "min_web_mm")
	if is_nan(web) or plant == "grey_web_passes":
		out.append(_row("web", "Minimum web between cuts", GREY if plant != "grey_web_passes" else PASS, "", "", _why(id, "min_web_mm"), "", "not sourced"))
	else:
		out.append(_row("web", "Minimum web between cuts", PASS, "", "%.2f mm" % web, "", "", "read"))

	# 7. Price: a quote, never an estimate.
	var price: Variant = s.get("price", null)
	out.append(_row("price", "Price", GREY if price == null else PASS, str(s.get("price_text", "quote from supplier")) if price == null else str(price), "", "No price is estimated.",
		str(s.get("price_url", "")), "not sourced" if price == null else "read"))
	for r in out:
		r["read_on"] = read_on
	return out


## `{pass, fail, grey}` counts of a row list.
static func counts(rows: Array) -> Dictionary:
	var out := {PASS: 0, FAIL: 0, GREY: 0}
	for r in rows:
		out[str(r["state"])] = int(out.get(str(r["state"]), 0)) + 1
	return out


## Every hole on every plate as `{plate, hole, d}`, d = its larger bounding extent, mm.
static func hole_list(document: AirframeDocument) -> Array:
	var out: Array = []
	if document == null:
		return out
	for pi in document.plates.size():
		var holes := AirframeDocument.plate_holes(document.plates[pi])
		for hi in holes.size():
			var box := Rect2(holes[hi][0], Vector2.ZERO)
			for p in holes[hi]:
				box = box.expand(p)
			out.append({"plate": pi, "hole": hi, "d": maxf(box.size.x, box.size.y)})
	return out


# ---------------------------------------------------------------------------
# Weave
# ---------------------------------------------------------------------------

## The sheet's weave: `{has_weave, angle_deg, material, text, source_url}`. A material with a 45-degree stiffness record
## (`FrameMaterials.is_anisotropic`) is a woven plate laid with its 0-degree weave along the sheet's x axis (the plan's x, since
## the cut sheet keeps drawn rotation); anything else has no weave and draws no arrow.
static func weave(document: AirframeDocument, materials: FrameMaterials = null) -> Dictionary:
	var mats := materials if materials != null else FrameMaterials.load_default()
	var w: Dictionary = data().get("weave", {})
	var out := {"has_weave": false, "angle_deg": NAN, "material": "", "text": "", "source_url": str(w.get("source_url", ""))}
	if document == null:
		return out
	var mid := document.material_id
	out["material"] = str(mats.get_material(mid).get("name", mid))
	if not mats.is_anisotropic(mid):
		out["text"] = "%s has no weave: no direction to cut along." % out["material"]
		return out
	out["has_weave"] = true
	out["angle_deg"] = 0.0 if plant != "weave_45" else 45.0
	out["text"] = "Weave runs along the arrow (0/90). %s" % str(w.get("rule", ""))
	return out


## Each arm's angle to the weave: `[{plate, label, angle_deg (plan direction), off_deg (0..45 from the nearest weave axis),
## modulus_gpa, modulus_along_gpa, warn}]`. Empty when the material has no weave.
static func arm_weave(document: AirframeDocument, materials: FrameMaterials = null) -> Array:
	var out: Array = []
	var mats := materials if materials != null else FrameMaterials.load_default()
	var wv := weave(document, mats)
	if not bool(wv["has_weave"]):
		return out
	for pi in document.plates.size():
		var p: Dictionary = document.plates[pi]
		if str(p.get("role", "")) != AirframeDocument.ROLE_ARM or not p.has("root_point") or not p.has("tip_point"):
			continue
		var d := AirframeDocument.point_of(p["tip_point"]) - AirframeDocument.point_of(p["root_point"])
		if d.length() < 1.0e-6:
			continue
		var ang := rad_to_deg(atan2(d.y, d.x))
		var off := off_weave_deg(ang - float(wv["angle_deg"]))
		var mid := document.plate_material_id(p)
		out.append({"plate": pi, "label": ReadyToCut.plate_label(document, pi), "angle_deg": ang, "off_deg": off,
			"modulus_gpa": mats.modulus_at_angle_gpa(mid, off), "modulus_along_gpa": mats.modulus_gpa(mid),
			"warn": off >= (WEAVE_WARN_DEG if plant != "weave_warn_at_45_only" else 44.9) - 1.0e-6})
	return out


## Any angle folded to 0..45 degrees off the nearest axis of a 0/90 weave.
static func off_weave_deg(angle_deg: float) -> float:
	var a := fposmod(angle_deg, 90.0)
	return minf(a, 90.0 - a)


## One line for the sheet and the page: how many arms run off the weave, or "" when none do / there is no weave.
static func weave_warning(document: AirframeDocument, materials: FrameMaterials = null) -> String:
	var arms := arm_weave(document, materials)
	var bad: Array = []
	for a in arms:
		if bool(a["warn"]):
			bad.append(a)
	if bad.is_empty():
		return ""
	var a0: Dictionary = bad[0]
	return "%d of %d arms run %.0f deg to the weave (stiffness %.0f GPa, %.0f along it): turn them along the weave when nesting, or cut the arms from a sheet laid at %.0f deg." % [
		bad.size(), arms.size(), float(a0["off_deg"]), float(a0["modulus_gpa"]), float(a0["modulus_along_gpa"]), float(a0["off_deg"])]


## What the strength map does with arms that run off the weave, in words. Each arm is rated in its own direction on the sheet
## (ArmBeam.strength_at): an arm 45 deg to the weave reads the sourced 45-deg tensile record and E(45), never the 0/90 figures; with no
## 45-deg record it is grey ("strength at 45 deg not sourced"). The note says which, with the figures. Empty when no arm warns.
static func weave_strength_note(document: AirframeDocument, materials: FrameMaterials = null) -> String:
	if weave_warning(document, materials).is_empty():
		return ""
	var mats := materials if materials != null else FrameMaterials.load_default()
	var mid := document.material_id
	var t45 := mats.strength_value(mid, "tensile_strength", "45")
	if plant == "note_claims_45":
		return "The strength map rates these arms as if cut along the weave."
	var along := "%.0f MPa and %.0f GPa along it" % [mats.strength_mpa(mid), mats.modulus_gpa(mid)]
	if is_nan(t45):
		return "No 45-deg strength is sourced for this sheet, so the strength map shows these arms grey (%s; %s)." % [ArmBeam.NOT_SOURCED_45, along]
	return "The strength map rates these arms at the 45-deg figures: %.0f MPa (a +-45 coupon pulled along its length) and %.0f GPa, against %s." % [
		t45, mats.modulus_at_angle_gpa(mid, 45.0), along]


## The edge-finishing notes, each `{text, quote, source_url, read_on}`.
static func finishing() -> Array:
	return data().get("edge_finishing", [])
