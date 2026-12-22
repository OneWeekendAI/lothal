class_name TestBodyPlates
extends RefCounted
## Frame work item 7: body plates (BodyPlates). One test per case, each against a number worked out by hand in the comment above it.
## MUTATIONS (planted by hand, each must fail a named test; see the commit message for the run):
##   M1 sigma with c = t instead of t/2                     -> "bending: 45.0 MPa"
##   M2 the two plates tied into one beam (I x2 -> I x4)    -> "two plates bending separately: 22.5 MPa each"
##   M3 twist torque not shared (each plate takes all of T) -> "twist shared by two plates"
##   M4 Kt = 1 + 2 a/rho (no square root)                   -> "corner Kt" (a hole still gives 3, so the hole test cannot see it)
##   M5 a sharp corner given rho = 0.001 mm (finite Kt)      -> "a sharp corner is flagged, never a margin"
##   M6 an off-centre cut sums BOTH sides                    -> "hole: the cut through it takes the far side only"
##   M7 holes not taken out of the strips                    -> "hole: net width"
##   M8 a tie goes to the body in FirstBreak                 -> "first break: a tie goes to the arm"
##   M9 a sharp row in the report reads Pass                 -> "report: a sharp corner row is Look at this"
##   M10 rounding ignores the radius it is given             -> "rounding: a larger radius gives a larger margin"
##   M11 a sideways push worked out as up/down               -> "a sideways push is not modelled"


static func _mats() -> FrameMaterials:
	return ArmStrength.shared_materials()


static func _near(a: float, b: float, rel := 0.001) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-9)


const MAT := "carbon_3k_twill_0_90"


## A bottom plate 40 mm wide (u -20..20) and 80 mm long (v -40..40), 2 mm thick, with `holes`; a top plate the same when `two`.
static func _doc(holes: Array = [], two := false, outline: PackedVector2Array = PackedVector2Array()) -> AirframeDocument:
	var doc := AirframeDocument.new()
	doc.material_id = MAT
	var o := outline if not outline.is_empty() else PackedVector2Array([Vector2(-20, -40), Vector2(20, -40), Vector2(20, 40), Vector2(-20, 40)])
	doc.plates.append(AirframeDocument.make_plate(o, holes, 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))
	if two:
		doc.plates.append(AirframeDocument.make_plate(o, holes, 2.0, 30.0, AirframeDocument.ROLE_TOP))
	return doc


## 10 N up at each of four motor ends at (+-60, +-60) mm; the centre at the origin.
static func _four(f := 10.0) -> Dictionary:
	return {"known": true, "reason": "", "upper": false, "centre": Vector2.ZERO,
		"points": [{"at": Vector2(-60, -60), "f": f}, {"at": Vector2(60, -60), "f": f}, {"at": Vector2(-60, 60), "f": f}, {"at": Vector2(60, 60), "f": f}]}


static func run() -> Array:
	var parts := {}
	parts["bending"] = _bending()
	parts["twist"] = _twist()
	parts["hole"] = _hole()
	parts["corner"] = _corner()
	parts["rounding"] = _rounding()
	parts["loads"] = _loads()
	parts["first"] = _first_break()
	parts["report"] = _report()
	var out: Array = []
	for k in parts:
		out.append(TestResult.new("section '%s' ran and returned tests" % k, not (parts[k] as Array).is_empty(), str(k)))
		out.append_array(parts[k])
	return out


# Bending, the middle cut across the body (the line v = 0, along u). The front two motor ends are 60 mm from it:
#   M = 10 x 0.060 + 10 x 0.060 = 1.2 N.m
#   I = w t^3 / 12 = 0.040 x 0.002^3 / 12 = 2.6667e-11 m^4,  c = t / 2 = 0.001 m
#   sigma = M c / I = 1.2 x 0.001 / 2.6667e-11 = 45.0 MPa;  margin = S / 45.0 with S the plate's pulling strength.
static func _bending() -> Array:
	var out: Array = []
	var doc := _doc()
	var sec := BodyPlates.section(doc, _mats(), [0], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var pr: Dictionary = sec["plates"][0] if not (sec["plates"] as Array).is_empty() else {}
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("bending: M at the middle cut is 1.2 N.m", _near(float(sec["m_nm"]), 1.2), str(sec["m_nm"])))
	out.append(TestResult.new("bending: 45.0 MPa in a 40 x 2 mm plate (M c / I, c = t/2)", _near(float(pr.get("sigma_mpa", 0.0)), 45.0), str(pr.get("sigma_mpa"))))
	out.append(TestResult.new("bending: margin is the pulling strength over 45.0 MPa, state ok", str(sec["state"]) == BodyPlates.OK and _near(float(sec["times"]), s / 45.0), "%s vs %s" % [sec["times"], s / 45.0]))
	# Top and bottom alike, each bending about its own middle: I doubles, so each sees 22.5 MPa (tied by the standoffs into one beam it would be far lower).
	var two := BodyPlates.section(_doc([], true), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var ok := (two["plates"] as Array).size() == 2 and (two["plates"] as Array).all(func(p): return _near(float(p["sigma_mpa"]), 22.5))
	out.append(TestResult.new("two plates bending separately: 22.5 MPa each", ok, str(two["plates"].map(func(p): return p["sigma_mpa"]))))
	return out


# Twisting: only the front-left motor end pushed (10 N at (-60, -60)). At the middle cut along u:
#   M = 10 x 0.060 = 0.6 N.m bending, T = 10 x 0.060 = 0.6 N.m twisting (60 mm along the cut from its middle)
#   Roark solid rectangle 40 x 2 mm, half sides a = 0.020, b = 0.001, b/a = 0.05:
#   tau = 3 T / (8 a b^2) x [1 + 0.6095 (0.05) + 0.8865 (0.05)^2 - 1.8023 (0.05)^3 + 0.9100 (0.05)^4]
#       = 1.8 / 1.6e-7 x 1.032472 = 11.25 MPa x 1.032472 = 11.615 MPa
# Two equal plates share T by their torsion constants, half each: 0.3 N.m, 5.808 MPa.
static func _twist() -> Array:
	var out: Array = []
	var one := {"known": true, "reason": "", "upper": false, "centre": Vector2.ZERO, "points": [{"at": Vector2(-60, -60), "f": 10.0}]}
	var sec := BodyPlates.section(_doc(), _mats(), [0], one, Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var pr: Dictionary = sec["plates"][0]
	out.append(TestResult.new("twist: T = 0.6 N.m and M = 0.6 N.m at the middle cut", _near(float(sec["t_nm"]), 0.6) and _near(float(sec["m_nm"]), 0.6), "%s %s" % [sec["t_nm"], sec["m_nm"]]))
	out.append(TestResult.new("twist: 11.615 MPa in a 40 x 2 mm plate (Roark series)", _near(float(pr["tau_mpa"]), 11.615, 0.0005), str(pr["tau_mpa"])))
	var two := BodyPlates.section(_doc([], true), _mats(), [0, 1], one, Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("twist shared by two plates: 5.808 MPa each", (two["plates"] as Array).all(func(p): return _near(float(p["tau_mpa"]), 5.8077, 0.001)), str(two["plates"].map(func(p): return p["tau_mpa"]))))
	# A balanced push twists nothing: the four motor ends cancel along the cut.
	var bal := BodyPlates.section(_doc(), _mats(), [0], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("twist: four equal pushes give no twisting at the middle", absf(float(bal["t_nm"])) < 1.0e-9, str(bal["t_nm"])))
	return out


# A 3.2 mm round hole at (0, 20). Inglis: a = rho = 1.6 mm, Kt = 1 + 2 sqrt(1) = 3.
#   Cut across through it (v = 20): the centre is on the front side, so only the back two motor ends count, 40 mm away:
#     M = 2 x 10 x 0.040 = 0.8 N.m; net width 40 - 3.2 = 36.8 mm; I = 0.0368 x 8e-9 / 12 = 2.4533e-11; sigma = 0.8 x 0.001 / I = 32.61 MPa
#   Cut along through it (u = 0): through the centre, the worse side, two ends 60 mm away: M = 1.2 N.m; net 80 - 3.2 = 76.8 mm; sigma = 23.44 MPa
#   Worse: across, 32.61 MPa; peak 3 x 32.61 = 97.83 MPa; margin S / 97.83.
static func _hole() -> Array:
	var out: Array = []
	var hole := PolygonProps.tessellate_circle(Vector2(0, 20), 1.6, PolygonProps.DEFAULT_CHORD_TOLERANCE_MM, true)
	var doc := _doc([hole])
	var feats := BodyPlates.features(doc)
	out.append(TestResult.new("hole: found as one round hole, rho 1.6 mm", feats.size() == 1 and str(feats[0]["kind"]) == BodyPlates.KIND_HOLE and _near(float(feats[0]["radius_mm"]), 1.6, 0.01), str(feats)))
	if feats.is_empty():
		return out
	var w := BodyPlates.strips(doc.plates[0], Vector2(0, 20), BodyPlates.ACROSS)
	var net := 0.0
	for x in w:
		net += x
	out.append(TestResult.new("hole: net width 36.8 mm across it (outline minus the hole)", _near(net, 36.8, 0.003), str(net)))
	var sp := BodyPlates.spot_check(doc, _mats(), feats[0], _four())
	out.append(TestResult.new("hole: Kt 3 (Inglis, a = rho)", _near(float(sp["kt"]), 3.0, 0.01), str(sp["kt"])))
	out.append(TestResult.new("hole: the cut through it takes the far side only: 32.61 MPa nominal, across", _near(float(sp["nominal_mpa"]), 32.61, 0.004) and str(sp["dir"]) == "across", "%s %s" % [sp["nominal_mpa"], sp["dir"]]))
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("hole: margin S / 97.83 MPa, state ok, an estimate", str(sp["state"]) == BodyPlates.OK and _near(float(sp["times"]), s / 97.83, 0.01) and str(sp["tag"]) == SourceTag.ESTIMATE, "%s vs %s" % [sp["times"], s / 97.83]))
	return out


## The plate with a notch cut into its right edge: 8 mm deep, 6 mm high (v -3..3), its two inside corners sharp.
static func _notched() -> PackedVector2Array:
	return PackedVector2Array([Vector2(-20, -40), Vector2(20, -40), Vector2(20, -3), Vector2(12, -3), Vector2(12, 3), Vector2(20, 3), Vector2(20, 40), Vector2(-20, 40)])


# Corner: the notch's inside corners. Sharp (rho 0): flagged, no margin. Rounded to rho = 1 mm, the notch is still a = 8 mm deep
# (the corner point to the outline's convex hull, the edge u = 20), less the fillet's own set-back:
#   Kt = 1 + 2 sqrt(a / rho); for a = 8, rho = 1: 1 + 2 sqrt(8) = 6.657 (kt() checked directly, then against the spot's own a and rho).
static func _corner() -> Array:
	var out: Array = []
	out.append(TestResult.new("corner Kt: a = 8, rho = 1 gives 1 + 2 sqrt(8) = 6.657", _near(BodyPlates.kt(8.0, 1.0), 6.6569, 0.0005), str(BodyPlates.kt(8.0, 1.0))))
	var doc := _doc([], false, _notched())
	var feats := BodyPlates.features(doc)
	var corners := feats.filter(func(f): return str(f["kind"]) == BodyPlates.KIND_CORNER)
	out.append(TestResult.new("corner: the notch has two sharp inside corners, 8 mm deep", corners.size() == 2 and corners.all(func(f): return bool(f["sharp"]) and _near(float(f["depth_mm"]), 8.0)), str(corners)))
	for f in corners:
		var sp := BodyPlates.spot_check(doc, _mats(), f, _four())
		out.append(TestResult.new("a sharp corner is flagged, never a margin (%s)" % str(f["id"]), str(sp["state"]) == BodyPlates.FLAGGED and is_nan(float(sp["times"])) and str(sp["reason"]) == BodyPlates.SHARP and is_inf(float(sp["kt"])), "%s %s %s" % [sp["state"], sp["times"], sp["kt"]]))
	# Even with no push at all, a sharp corner stays flagged: it is never "no load, holds".
	var none := BodyPlates.spot_check(doc, _mats(), corners[0] if not corners.is_empty() else {}, {"known": false, "reason": "x"}) if not corners.is_empty() else {"state": ""}
	out.append(TestResult.new("a sharp corner is flagged even when no push is worked out", str(none["state"]) == BodyPlates.FLAGGED, str(none["state"])))
	var res := BodyPlates.for_answer(doc, _mats(), {})
	out.append(TestResult.new("no push: the plate is not calculated (grey) and carries the flag", str(res["plates"][0]["state"]) == BodyPlates.NOT_CALCULATED and bool(res["plates"][0].get("flagged", false)), str(res["plates"])))
	# Rounded to 1 mm: the corner reads rho 1 and its Kt is 1 + 2 sqrt(a / 1) with its own a.
	BodyPlates.round_sharp_corners(doc, [], 1.0)
	var after := BodyPlates.features(doc).filter(func(f): return str(f["kind"]) == BodyPlates.KIND_CORNER)
	var good := not after.is_empty()
	var detail := ""
	for f in after:
		var sp2 := BodyPlates.spot_check(doc, _mats(), f, _four())
		good = good and _near(float(f["radius_mm"]), 1.0, 0.01) and _near(float(sp2["kt"]), 1.0 + 2.0 * sqrt(float(f["depth_mm"]) / float(f["radius_mm"])), 0.0005) and float(f["depth_mm"]) > 7.0 and float(f["depth_mm"]) < 8.0
		detail += "%s rho %s depth %s kt %s; " % [f["id"], f["radius_mm"], f["depth_mm"], sp2["kt"]]
	out.append(TestResult.new("corner Kt after rounding to 1 mm: 1 + 2 sqrt(a / 1), a just under 8 mm", good, detail))
	# A rectangular pocket with square corners is a pocket, and flagged.
	var pocket := PackedVector2Array([Vector2(-5, -10), Vector2(-5, 10), Vector2(5, 10), Vector2(5, -10)])
	var pf := BodyPlates.features(_doc([pocket]))
	out.append(TestResult.new("a square-cornered pocket is a pocket and flagged sharp", pf.size() == 1 and str(pf[0]["kind"]) == BodyPlates.KIND_POCKET and bool(pf[0]["sharp"]), str(pf)))
	return out


# Rounding: one call rounds both notch corners; the margin moves the right way (flagged -> a figure; a larger radius -> a larger margin).
static func _rounding() -> Array:
	var out: Array = []
	var doc := _doc([], false, _notched())
	out.append(TestResult.new("rounding: two sharp corners to round", BodyPlates.sharp_corners(doc, 0).size() == 2, str(BodyPlates.sharp_corners(doc, 0))))
	var n := BodyPlates.round_sharp_corners(doc, [0], 1.0)
	out.append(TestResult.new("rounding: one call rounds both, none left sharp", n == 2 and BodyPlates.sharp_corners(doc, 0).is_empty(), str(n)))
	var t1 := _corner_times(doc)
	var doc2 := _doc([], false, _notched())
	BodyPlates.round_sharp_corners(doc2, [0], 2.0)
	var t2 := _corner_times(doc2)
	out.append(TestResult.new("rounding: a larger radius gives a larger margin (2 mm over 1 mm)", t1 > 0.0 and is_finite(t1) and t2 > t1, "%s -> %s" % [t1, t2]))
	var doc3 := _doc([], false, _notched())
	BodyPlates.round_sharp_corners(doc3)
	out.append(TestResult.new("rounding: the default radius is the drawing's cutting bit radius (1/16 inch / 2 = 0.79375 mm)",
		BodyPlates.features(doc3).filter(func(f): return str(f["kind"]) == BodyPlates.KIND_CORNER).all(func(f): return _near(float(f["radius_mm"]), 0.79375, 0.01))
		and BodyPlates.rounding_radius_text(doc3).contains("typical shop value"), BodyPlates.rounding_radius_text(doc3)))
	return out


static func _corner_times(doc: AirframeDocument) -> float:
	var worst := INF
	for f in BodyPlates.features(doc):
		if str(f["kind"]) == BodyPlates.KIND_CORNER:
			var sp := BodyPlates.spot_check(doc, _mats(), f, _four())
			worst = minf(worst, float(sp["times"]) if str(sp["state"]) == BodyPlates.OK else -1.0)
	return worst


static func _loads() -> Array:
	var out: Array = []
	var arm := {"tips": [Vector2(60, 60), Vector2(-60, 60)], "kind": "plate"}
	var side := {"case": {"known": true, "direction": PushCases.SIDE}, "arms": [{"arm": arm, "force_n": 5.0, "pushed": true}]}
	out.append(TestResult.new("a sideways push is not modelled (said, no figure)", not bool(BodyPlates.loads_of(side)["known"]) and str(BodyPlates.loads_of(side)["reason"]) == BodyPlates.SIDE_NOT_MODELLED, str(BodyPlates.loads_of(side))))
	var up := {"case": {"known": true, "direction": PushCases.UP}, "arms": [{"arm": arm, "force_n": 5.0, "pushed": true}]}
	var l := BodyPlates.loads_of(up)
	out.append(TestResult.new("an up push: one force per motor end, centre their mean", bool(l["known"]) and (l["points"] as Array).size() == 2 and (l["centre"] as Vector2).is_equal_approx(Vector2(0, 60)), str(l)))
	return out


static func _first_break() -> Array:
	var out: Array = []
	var body := {"sections": [], "spots": [{"state": BodyPlates.OK, "times": 2.0, "name": "a spot", "at": Vector2(1, 2), "plate": 0, "id": "p0_h0"}], "upper": false}
	var weaker := FirstBreak.compute({}, [], func(_i): return true, [], body)
	out.append(TestResult.new("first break: a body spot alone is first, which = body", str(weaker.get("which", "")) == FirstBreak.BODY and _near(float(weaker["times"]), 2.0), str(weaker)))
	var joint := [{"state": "ok", "times": 2.0, "position_mm": Vector2.ZERO, "case": PushCases.FULL, "worst": {"label": "Crushing", "tag": "derived"}, "joint": "j", "arm_name": "a", "kind": "arm", "bolts": 1}]
	var tie := FirstBreak.compute({}, [], func(_i): return true, joint, body)
	out.append(TestResult.new("first break: a tie goes to the arm (or the joint), not the body", str(tie.get("which", "")) == FirstBreak.JOINT, str(tie.get("which"))))
	body["spots"][0]["times"] = 1.5
	var below := FirstBreak.compute({}, [], func(_i): return true, joint, body)
	out.append(TestResult.new("first break: a strictly weaker body spot beats the joint", str(below.get("which", "")) == FirstBreak.BODY, str(below.get("which"))))
	return out


static func _report() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	var rows := FrameTestReport.collect(s, cat)
	var ids := rows.map(func(r): return str(r["id"]))
	out.append(TestResult.new("report: the not-predicted body rows are gone, a real body row is there", not ids.has("np_body_bend") and not ids.has("np_plate_cracks") and ids.has("body_bend"), str(ids.filter(func(i): return str(i).begins_with("body")))))
	var spots := rows.filter(func(r): return str(r["id"]).begins_with("body_spot_"))
	var doc: AirframeDocument = FrameTestReport.inputs_of(s, cat)["shape_doc"]
	out.append(TestResult.new("report: one row per weak spot of the 5in body plates", spots.size() == BodyPlates.features(doc).size() and spots.size() > 0, "%d vs %d" % [spots.size(), BodyPlates.features(doc).size()]))
	out.append(TestResult.new("report: a calculated spot under 1 times is Fail and says estimate", spots.all(func(x): return not bool(x["has_margin"]) or float(x["margin"]) >= 1.0 or (str(x["result"]) == FrameTestReport.FAIL and bool(x["estimate"]))), ""))
	# A drawn sharp corner: the 5in's bottom plate gets a notch. Its rows say Look at this, never Pass, at any target.
	var cdoc := AirframeDocument.from_dictionary(s.frame_document().to_dictionary())
	var bottom := -1
	for i in cdoc.plates.size():
		if str(cdoc.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
			bottom = i
	var o := AirframeDocument.plate_outline(cdoc.plates[bottom])
	var box := Rect2(o[0], Vector2.ZERO)
	for q in o:
		box = box.expand(q)
	var rx := box.end.x
	var notched := PackedVector2Array([box.position, Vector2(rx, box.position.y), Vector2(rx, -3), Vector2(rx - 6, -3), Vector2(rx - 6, 3), Vector2(rx, 3), box.end, Vector2(box.position.x, box.end.y)])
	cdoc.plates[bottom]["outline"] = AirframeDocument.flatten(notched)
	out.append(TestResult.new("report: the notched 5in is taken by the session", s.adopt_frame_document(cdoc.to_dictionary(), true, "notch"), ""))
	var rows2 := FrameTestReport.rerate(FrameTestReport.collect(s, cat), 1.0)
	var sharp := rows2.filter(func(x): return str(x["value"]) == BodyPlates.SHARP)
	out.append(TestResult.new("report: a sharp corner row is Look at this, never Pass (target 1)", sharp.size() == 2 and sharp.all(func(x): return str(x["result"]) == FrameTestReport.LOOK and not bool(x["has_margin"])), str(sharp.map(func(x): return x["result"]))))
	return out
