class_name TestBodyPlates
extends RefCounted
## Frame work item 7: body plates (BodyPlates). One test per case, each against a number worked out by hand in the comment above it.
## MUTATIONS (planted by hand, each must fail a named test; see the commit message for the run):
##   M1 sigma with c = t instead of t/2                     -> "bending: 45.0 MPa"
##   M2 the two plates tied into one beam (I x2 -> I x4)    -> "two plates bending separately: 22.5 MPa each" (now sigma_sep_mpa)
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
	parts["bounds"] = _bounds()
	parts["tie"] = _tie()
	parts["arm strips"] = _arm_strips()
	parts["orientation"] = _orientation()
	parts["touch"] = _touch()
	parts["off centre"] = _off_centre()
	parts["stock landing"] = _stock_landing()
	parts["rows name the push"] = _rows_name_push()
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
	var ok := (two["plates"] as Array).size() == 2 and (two["plates"] as Array).all(func(p): return _near(float(p["sigma_sep_mpa"]), 22.5))
	out.append(TestResult.new("two plates bending separately: 22.5 MPa each", ok, str(two["plates"].map(func(p): return p["sigma_mpa"]))))
	return out


# Twisting: only the front-left motor end pushed (10 N at (-60, -60)). At the middle cut along u:
#   the side with the end: M = 10 x 0.060 = 0.6 N.m bending, T = 10 x 0.060 = 0.6 N.m twisting (60 mm along the cut from its middle),
#   less half the whole push's moment (the aircraft's turning inertia, item 7b): M = T = 0.6 - 0.3 = 0.3 N.m
#   Roark solid rectangle 40 x 2 mm, half sides a = 0.020, b = 0.001, b/a = 0.05:
#   tau = 3 T / (8 a b^2) x [1 + 0.6095 (0.05) + 0.8865 (0.05)^2 - 1.8023 (0.05)^3 + 0.9100 (0.05)^4]
#       = 0.9 / 1.6e-7 x 1.032472 = 5.625 MPa x 1.032472 = 5.808 MPa
# Two equal plates share T by their torsion constants, half each: 0.15 N.m, 2.904 MPa.
static func _twist() -> Array:
	var out: Array = []
	var one := {"known": true, "reason": "", "upper": false, "centre": Vector2.ZERO, "points": [{"at": Vector2(-60, -60), "f": 10.0}]}
	var sec := BodyPlates.section(_doc(), _mats(), [0], one, Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var pr: Dictionary = sec["plates"][0]
	out.append(TestResult.new("twist: T = 0.3 N.m and M = 0.3 N.m at the middle cut (0.6 less half the push's own 0.6)", _near(float(sec["t_nm"]), 0.3) and _near(float(sec["m_nm"]), 0.3), "%s %s" % [sec["t_nm"], sec["m_nm"]]))
	out.append(TestResult.new("twist: 5.808 MPa in a 40 x 2 mm plate (Roark series)", _near(float(pr["tau_mpa"]), 5.8077, 0.0005), str(pr["tau_mpa"])))
	var two := BodyPlates.section(_doc([], true), _mats(), [0, 1], one, Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("twist shared by two plates: 2.904 MPa each", (two["plates"] as Array).all(func(p): return _near(float(p["tau_mpa"]), 2.9038, 0.001)), str(two["plates"].map(func(p): return p["tau_mpa"]))))
	# A balanced push twists nothing: the four motor ends cancel along the cut.
	var bal := BodyPlates.section(_doc(), _mats(), [0], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("twist: four equal pushes give no twisting at the middle", absf(float(bal["t_nm"])) < 1.0e-9, str(bal["t_nm"])))
	return out


# A 3.2 mm round hole at (0, 20). Inglis: a = rho = 1.6 mm, Kt = 1 + 2 sqrt(1) = 3.
#   Kt is referred to the GROSS section (the hole left in: Wikipedia, Stress concentration, "nominal stress ... of the gross cross-section").
#   Cut across through it (v = 20): the centre is on the front side, so only the back two motor ends count, 40 mm away:
#     M = 2 x 10 x 0.040 = 0.8 N.m; gross width 40 mm; I = 0.040 x 8e-9 / 12 = 2.6667e-11; sigma = 0.8 x 0.001 / I = 30.0 MPa
#     (on the NET width, 36.8 mm, it would read 32.61 MPa: the double count the reviewer found)
#   Cut along through it (u = 0): through the centre, the worse side, two ends 60 mm away: M = 1.2 N.m; gross 80 mm; sigma = 22.5 MPa
#   Worse: across, 30.0 MPa; peak 3 x 30.0 = 90.0 MPa; margin S / 90.0.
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
	out.append(TestResult.new("hole: the cut through it takes the far side only, on the GROSS section: 30.0 MPa nominal, across (net would be 32.61)", _near(float(sp["nominal_mpa"]), 30.0, 0.002) and str(sp["dir"]) == "across", "%s %s" % [sp["nominal_mpa"], sp["dir"]]))
	out.append(TestResult.new("hole: the row states the gross convention", str(sp["convention"]) == BodyPlates.GROSS_TEXT, str(sp["convention"])))
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("hole: margin S / 90.0 MPa, state ok, an estimate", str(sp["state"]) == BodyPlates.OK and _near(float(sp["times"]), s / 90.0, 0.003) and str(sp["tag"]) == SourceTag.ESTIMATE, "%s vs %s" % [sp["times"], s / 90.0]))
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


# ---------------------------------------------------------------------------------------------------------------------------------------
# Item 7b: both bending bounds, the standoff tie, arm strips in I, Kt by the slot's direction, what touches first in a flat landing.
# PLANTED ERRORS (each made by hand, the suite run, the error restored; see the commit message):
#   B1 slot Kt orientation swapped (a and b exchanged)            -> "orientation: a fore-aft slot ..." (the reviewer's missed Q1)
#   B2 held arm strips left out of the section                     -> "arm strips: ... 15.0 MPa" (the reviewer's missed Q3)
#   B3 Kt on the net section (the hole not left in)                -> "hole: ... GROSS section: 30.0 MPa"
#   B4 tie check without the standoff sway                         -> "tie: a push 20x larger fails the standoffs' sway"
#   B5 tied figure used even when the tie fails                    -> "tie: a push 20x larger fails ... separate used"
#   B6 standoffs counted on both sides of a cut                    -> "tie: an off-centre cut with no standoff outboard"
#   B7 body-first landing not capped at k x gap                    -> "touch: bottom plate 2 mm low ... 132.66 N"
#   B8 touch decision inverted                                     -> "touch: arms below the body ... arm tips"
#   B9 tied neutral axis at the plates' plain middle               -> "stock 5in landing: tied ..."
#   B10 the Tests row's figure without the push's name             -> "rows name the push: body row"
# ---------------------------------------------------------------------------------------------------------------------------------------

const POST_D := 5.5
const POST_BORE := 3.0


## The two-plate doc (bottom z 0..2, top z 30..32) with round aluminium standoffs 28 mm long between them, each with an M3 screw, at `at`.
static func _tied_doc(at: Array) -> AirframeDocument:
	var doc := _doc([], true)
	for p in at:
		var v: Vector2 = p
		doc.hardware.append({"kind": "standoff_round", "material_id": "aluminium_6061", "outer_d_mm": POST_D, "bore_d_mm": POST_BORE, "length_mm": 28.0,
			"position_mm": [v.x, v.y], "z_mm": 16.0})
		doc.hardware.append({"kind": "screw", "material_id": "steel_fastener", "thread_d_mm": 3.0, "shank_len_mm": 8.0, "head_d_mm": 5.5, "head_h_mm": 1.8,
			"position_mm": [v.x, v.y], "z_mm": 32.0})
	return doc


const POSTS := [Vector2(-10, -20), Vector2(10, -20), Vector2(-10, 20), Vector2(10, 20)]


# Both bounds, the middle cut of two 40 x 2 mm plates whose mid-planes are 30 mm apart (z 1 and 31), M = 1.2 N.m:
#   separate: I = 2 x 40 x 8 / 12 = 53.33 mm^4, sigma = 1200 x 1 / 53.33 = 22.5 MPa each
#   tied:     z_bar = 16; I = 2 x (26.667 + 80 x 15^2) = 36,053.3 mm^4; c = 15 + 1 = 16; sigma = 1200 x 16 / 36,053.3 = 0.5325 MPa
static func _bounds() -> Array:
	var out: Array = []
	var sec := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var ps: Array = sec["plates"]
	out.append(TestResult.new("bounds: plates separate, 22.5 MPa each", ps.size() == 2 and ps.all(func(p): return _near(float(p["sigma_sep_mpa"]), 22.5)), str(ps.map(func(p): return p["sigma_sep_mpa"]))))
	out.append(TestResult.new("bounds: plates tied by standoffs, 0.5325 MPa each (z_bar 16, I 36,053 mm^4)", ps.size() == 2 and ps.all(func(p): return _near(float(p["sigma_tied_mpa"]), 0.53254, 0.002)), str(ps.map(func(p): return p["sigma_tied_mpa"]))))
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("bounds: both margins kept on the section (tied S/0.5325, separate S/22.5)", _near(float(sec["tied_times"]), s / 0.53254, 0.002) and _near(float(sec["sep_times"]), s / 22.5), "%s %s" % [sec["tied_times"], sec["sep_times"]]))
	var none := BodyPlates.section(_doc([], true), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("bounds: no standoffs drawn: tie not calculated, the separate figure is the margin", str(none["tie"]["state"]) == BodyPlates.TIE_NOT_CALCULATED and str(none["basis"]) == BodyPlates.SEPARATE and _near(float(none["times"]), s / 22.5), "%s %s %s" % [none["tie"]["state"], none["basis"], none["times"]]))
	return out


# The tie, same cut. The top plate carries F = M Q_top / I = 1200 x (80 x 15) / 36,053.3 = 39.94 N, across the 2 standoffs on the side worked
# (v > 0): 19.97 N each. Standoff sway: Z = pi (5.5^4 - 3^4) / (32 x 5.5) = 14.888 mm^3; M = 19.97 x 28 / 2 = 279.6 N.mm; sigma = 18.78 MPa;
# 6061's 310 MPa gives 16.5 times. The screw: the M3 8.8 shear limit (JointStrength) over 19.97 N.
# 20x the push (200 N at each end): sway 375.6 MPa, 0.825 times: the tie FAILS, so the separate 450 MPa (S / 450) is the margin.
static func _tie() -> Array:
	var out: Array = []
	var sec := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var tie: Dictionary = sec["tie"]
	out.append(TestResult.new("tie: 39.94 N through 2 standoffs outboard, 19.97 N each", _near(float(tie["force_n"]), 39.941, 0.002) and int(tie["n"]) == 2 and _near(float(tie["each_n"]), 19.970, 0.002), str(tie)))
	out.append(TestResult.new("tie: standoff sway 18.78 MPa, 16.5 times against 310 MPa", _near(float(tie["post_mpa"]), 18.779, 0.003) and _near(float(tie["post_times"]), 310.0 / 18.779, 0.003), "%s %s" % [tie["post_mpa"], tie["post_times"]]))
	var lim := float(JointStrength.shear_limit(3.0, JointStrength.DEFAULT_CLASS)["n"])
	out.append(TestResult.new("tie: screw shear is the M3 limit over 19.97 N", _near(float(tie["screw_times"]), lim / 19.970, 0.003), "%s vs %s" % [tie["screw_times"], lim / 19.970]))
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("tie: it holds, so the tied figure is the margin and the row says so", str(tie["state"]) == BodyPlates.TIE_HOLDS and str(sec["basis"]) == BodyPlates.TIED and _near(float(sec["times"]), s / 0.53254, 0.002) and str(tie["text"]).contains("tied figure is used"), "%s %s %s" % [tie["state"], sec["basis"], sec["times"]]))
	var big := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(200.0), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var bt: Dictionary = big["tie"]
	out.append(TestResult.new("tie: a push 20x larger fails the standoffs' sway (375.6 MPa, 0.825 times)", str(bt["state"]) == BodyPlates.TIE_FAILS and _near(float(bt["post_times"]), 310.0 / 375.58, 0.003), "%s %s" % [bt["state"], bt["post_times"]]))
	out.append(TestResult.new("tie: a push 20x larger fails, so the separate figure is used (S / 450), the tied one kept beside it", str(big["basis"]) == BodyPlates.SEPARATE and _near(float(big["times"]), s / 450.0) and _near(float(big["tied_times"]), s / 10.6508, 0.002) and str(bt["text"]).contains("FAILS"), "%s %s %s" % [big["basis"], big["times"], big["tied_times"]]))
	# Off-centre cut at v = 30: the side worked is v > 30 (away from the centre); the standoffs stand at v = +-20, all inboard.
	var off := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(), Vector2(0, 30), BodyPlates.ACROSS, "off")
	out.append(TestResult.new("tie: an off-centre cut with no standoff outboard is not tied (none), separate used", str(off["tie"]["state"]) == BodyPlates.TIE_NONE and str(off["basis"]) == BodyPlates.SEPARATE, "%s %s" % [off["tie"]["state"], off["basis"]]))
	return out


# Arm strips: a 10 mm wide, 4 mm thick arm plate (z 2..6) crosses the middle cut over the 40 x 2 mm bottom plate (z 0..2). M = 1.2 N.m.
#   separate: I = 40 x 8 / 12 + 10 x 64 / 12 = 26.667 + 53.333 = 80 mm^4; bottom sigma = 1200 x 1 / 80 = 15.0 MPa (without the arm: 45.0)
#   tied:     z_bar = (80 x 1 + 40 x 4) / 120 = 2; I = 80 + 80 x 1 + 40 x 4 = 320 mm^4; bottom c = 2: 7.5 MPa
static func _arm_strips() -> Array:
	var out: Array = []
	var doc := _doc()
	doc.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(-5, -50), Vector2(5, -50), Vector2(5, 50), Vector2(-5, 50)]), [], 4.0, 2.0, AirframeDocument.ROLE_ARM))
	var sec := BodyPlates.section(doc, _mats(), [0], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid", BodyPlates.arm_indices(doc))
	var bottom: Dictionary = {}
	for p in sec["plates"]:
		if int(p["plate"]) == 0:
			bottom = p
	out.append(TestResult.new("arm strips: a held arm crossing the cut counts in I: the bottom plate sees 15.0 MPa separate (45.0 without it)", _near(float(bottom.get("sigma_sep_mpa", 0.0)), 15.0), str(bottom.get("sigma_sep_mpa"))))
	out.append(TestResult.new("arm strips: tied with the arm, 7.5 MPa (z_bar 2 mm, I 320 mm^4)", _near(float(bottom.get("sigma_tied_mpa", 0.0)), 7.5), str(bottom.get("sigma_tied_mpa"))))
	return out


# Kt by the slot's drawn direction (Inglis, Kt = 1 + 2 a / b, a the half-extent ACROSS the stress). A 4 x 18 mm slot drawn fore-aft (along v):
#   cut across (a line along u, the stress along v, along the slot): a = 2, b = 9: Kt = 1 + 4/9 = 1.444
#   cut along  (a line along v, the stress along u, across the slot): a = 9, b = 2: Kt = 1 + 18/2 = 10.0
# The same slot drawn side to side swaps them. Under _four the along cut (M 1.2 N.m on 80 mm gross: 22.5 MPa, x 10 = 225) beats the across
# cut (M 0.8 N.m on 40 mm gross: 30.0 MPa, x 1.444 = 43.3), so the fore-aft slot's worst is "along" at Kt 10; side to side it is "across".
static func _orientation() -> Array:
	var out: Array = []
	var fore := _doc([FrameTools.slot_pocket(Vector2(0, 13), Vector2(0, 27), 4.0)])
	var ff := BodyPlates.features(fore)
	out.append(TestResult.new("orientation: the 4 x 18 slot is read as a slot", ff.size() == 1 and str(ff[0]["kind"]) == BodyPlates.KIND_SLOT, str(ff)))
	if ff.is_empty():
		return out
	var ka := float(BodyPlates.spot_kt(fore, ff[0], BodyPlates.ACROSS)["kt"])
	var kl := float(BodyPlates.spot_kt(fore, ff[0], BodyPlates.ALONG)["kt"])
	out.append(TestResult.new("orientation: a fore-aft slot with the stress along it: Kt 1.444", _near(ka, 1.4444, 0.002), str(ka)))
	out.append(TestResult.new("orientation: a fore-aft slot with the stress across it: Kt 10.0", _near(kl, 10.0, 0.002), str(kl)))
	var sp := BodyPlates.spot_check(fore, _mats(), ff[0], _four())
	out.append(TestResult.new("orientation: a fore-aft slot's worst is the along cut at Kt 10 on 22.5 MPa gross", str(sp["dir"]) == "along" and _near(float(sp["kt"]), 10.0, 0.002) and _near(float(sp["nominal_mpa"]), 22.5, 0.002), "%s %s %s" % [sp["dir"], sp["kt"], sp["nominal_mpa"]]))
	var side := _doc([FrameTools.slot_pocket(Vector2(-7, 20), Vector2(7, 20), 4.0)])
	var sf := BodyPlates.features(side)
	var sa := float(BodyPlates.spot_kt(side, sf[0], BodyPlates.ACROSS)["kt"]) if not sf.is_empty() else NAN
	var sp2 := BodyPlates.spot_check(side, _mats(), sf[0], _four()) if not sf.is_empty() else {"dir": ""}
	out.append(TestResult.new("orientation: the same slot side to side: Kt 10 for the across cut, which is now its worst", _near(sa, 10.0, 0.002) and str(sp2["dir"]) == "across", "%s %s" % [sa, sp2["dir"]]))
	return out


# ONE CONTACT MODEL (item 7b, part 1). What touches first is decided ONCE, by PushCases.flat_landing from the drawn heights the arm models
# carry (`body_gap_mm`, BodyPlates.landing_gap_mm), and every load of the push reads it: the arm rows, the joints, the motor screws and the body.
# Stated assumption: rigid plates and ground; the bottom plate stops the body where it touches; each arm end (motor and prop, 36.5 g) keeps
# falling and bends its arm as its own mass on its own spring until the arm has bent through the gap, when its end is on the ground too.
#   m g = 0.0365 x 9.80665 = 0.35794 N; free F = m g + sqrt((m g)^2 + 2 k m g h) = 0.35794 + sqrt(0.12812 + 2 x 66,332 x 0.35794 x 0.5) = 154.45 N
#   cap k x gap = 66,332 x 0.002 = 132.66 N, the smaller: each arm end 132.66 N, pushing DOWN on the arm (the body holds the root).
#   With a 4 mm gap the cap is 265.3 N, so 154.45 N. Arms below the body (no gap): the old arms-first share, total / 4 with
#   total = m g + sqrt((m g)^2 + 2 (4k) m g h), m = 0.5 kg: 4.90333 + sqrt(24.0426 + 2 x 265,328 x 4.90333 x 0.5) = 1145.68 N, 286.42 N each.
#   The motor screws: the body has stopped, so each motor is slowed by its own arm's push, 132.66 / 0.0365 = 3634.6 m/s^2 (the old
#   whole-aircraft figure, 4 x 132.66 / 0.5 = 1061.3 m/s^2, would understate it 3.4x).
static func _arm_model(gap: float) -> Dictionary:
	return {"name": "a", "count": 4, "kind": "plate", "k_up": 66332.0, "tips": [Vector2(60, 60), Vector2(-60, 60), Vector2(60, -60), Vector2(-60, -60)], "body_gap_mm": gap}


static func _ctx_tip(tip_kg: float) -> Dictionary:
	var c := PushCases.context_of(0.5, 4, 40.0)
	c["tip_mass_kg"] = tip_kg
	return c


## The answer `PushCases.evaluate` would build from a case record, without an arm beam (these models are stiffness and tips only).
static func _answer_of(rec: Dictionary, models: Array) -> Dictionary:
	var rows: Array = []
	for i in models.size():
		rows.append({"arm": models[i], "force_n": float(rec["forces"][i]) if bool(rec["known"]) else 0.0, "pushed": true})
	return {"case": rec, "arms": rows, "worst": -1}


static func _touch() -> Array:
	var out: Array = []
	var r2 := PushCases.flat_landing(_ctx_tip(0.0365), [_arm_model(2.0)], 50.0)
	var f2 := float(r2["forces"][0]) if not (r2["forces"] as Array).is_empty() else 0.0
	out.append(TestResult.new("touch: bottom plate 2 mm low touches first; the CASE gives each arm end min(154.45, k x gap) = 132.66 N, pushing down", str(r2.get("touch", "")) == PushCases.TOUCH_PLATE and _near(f2, 132.664, 0.001) and str(r2["direction"]) == PushCases.DOWN and str(r2["touch_text"]).begins_with("Touches first: bottom plate"), "%s %s %s" % [r2.get("touch"), f2, r2["direction"]]))
	var r4 := PushCases.flat_landing(_ctx_tip(0.0365), [_arm_model(4.0)], 50.0)
	out.append(TestResult.new("touch: a 4 mm gap does not cap it: 154.45 N", _near(float(r4["forces"][0]), 154.447, 0.001), str(r4["forces"])))
	var r0 := PushCases.flat_landing(_ctx_tip(0.0365), [_arm_model(0.0)], 50.0)
	out.append(TestResult.new("touch: no gap: the arm tips touch first, 286.42 N each (total 1145.68 N over four), pushing up", str(r0.get("touch", "")) == PushCases.TOUCH_TIPS and _near(float(r0["forces"][0]), 286.42, 0.001) and str(r0["direction"]) == PushCases.UP, "%s %s" % [r0.get("touch"), r0["forces"]]))
	var rn := PushCases.flat_landing(_ctx_tip(0.0), [_arm_model(2.0)], 50.0)
	out.append(TestResult.new("touch: body first with no tip mass known: the push itself is not computed, and says why", not bool(rn["known"]) and str(rn["reason"]).contains("bottom plate touches first"), str(rn["reason"])))
	# Every reader takes the same force: the arm row, the body's motor-end points, and the motor screws' slowing.
	var ans := _answer_of(r2, [_arm_model(2.0)])
	var doc := _touch_doc(-2.0, 0.0)
	var loads := BodyPlates.landing_contact(doc, ans, BodyPlates.loads_of(ans))
	var body_f := float(loads["points"][0]["f"]) if not (loads["points"] as Array).is_empty() else 0.0
	out.append(TestResult.new("one model: the arm row and the body's motor end carry the same 132.66 N (body sees it downward)", _near(float(ans["arms"][0]["force_n"]), 132.664, 0.001) and _near(body_f, -132.664, 0.001) and bool(loads["known"]), "%s %s" % [ans["arms"][0]["force_n"], body_f]))
	var mctx := _ctx_tip(0.0365)
	mctx["motor_prop_mass_kg"] = 0.0365
	mctx["motor_mount"] = JointStrength.MOUNT_UNDER
	out.append(TestResult.new("one model: an under-slung motor's screws carry 0.0365 x 3634.6 = 132.66 N (its own arm's push), not 0.0365 x 1061.3", _near(JointStrength.motor_inertia_tension_n(mctx, ans), 132.664, 0.001), str(JointStrength.motor_inertia_tension_n(mctx, ans))))
	# The body refuses a push worked out on other heights (the arms got the arms-first 286 N while this drawing lands on the plate).
	var tips_first := _answer_of(r0, [_arm_model(0.0)])
	var bad := BodyPlates.landing_contact(doc, tips_first, BodyPlates.loads_of(tips_first))
	out.append(TestResult.new("one model: a push worked out arms-first on a plate-first drawing is not calculated by the body, and says why", not bool(bad["known"]) and str(bad["reason"]).contains("this drawing's heights"), str(bad["reason"])))
	out.append(TestResult.new("one model: the drawing's gap is read from the heights: plate at -2, arm at 0 -> 2 mm; arm lower -> 0", _near(BodyPlates.landing_gap_mm(doc), 2.0) and BodyPlates.landing_gap_mm(_touch_doc(0.0, -3.0)) == 0.0, "%s" % BodyPlates.landing_gap_mm(doc)))
	return out


static func _touch_doc(body_z: float, arm_z: float) -> AirframeDocument:
	var doc := AirframeDocument.new()
	doc.material_id = MAT
	doc.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(-20, -40), Vector2(20, -40), Vector2(20, 40), Vector2(-20, 40)]), [], 2.0, body_z, AirframeDocument.ROLE_BOTTOM))
	doc.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(-5, -5), Vector2(65, 55), Vector2(55, 65), Vector2(-5, 5)]), [], 4.0, arm_z, AirframeDocument.ROLE_ARM))
	return doc


# OFF-CENTRE PUSHES (part 2). One arm hits: the case gives every arm model the hitting arm's force, but the body takes it at ONE motor end.
# A rigid aircraft hit off its centre also turns; d'Alembert puts -dm (a + alpha x r) on every bit of mass, and about a cut through the
# centre each mirror-symmetric half carries alpha I / 2: half the whole push's moment. 100 N up at (60, 60) on the 40 x 80 x 2 plate:
#   across cut (the line y = 0): front side 100 x 0.060 = 6.0 N.m, whole push 6.0 N.m, so M = 6.0 - 3.0 = 3.0 N.m; the back side
#   0 - 3.0, the same 3.0 N.m: the two sides agree, as equilibrium needs (with the old centre reaction they gave 6.0 and 0).
#   twist on the same cut: 100 x 0.060 (along the line from the middle) - half of 6.0 = 3.0 N.m.
#   Four arms alike (the flat landing): the whole push's moment is 0 and nothing changes: 10 N x 4 gives 1.2 N.m, as in "bending".
static func _off_centre() -> Array:
	var out: Array = []
	var one := {"known": true, "reason": "", "upper": false, "centre": Vector2.ZERO, "points": [{"at": Vector2(60, 60), "f": 100.0}]}
	var mo := BodyPlates.cut_moments(one, Vector2.ZERO, BodyPlates.ACROSS)
	out.append(TestResult.new("off centre: one end 100 N at (60, 60): the middle cut takes M = 6.0 - 6.0 / 2 = 3.0 N.m, twist 3.0 N.m", _near(float(mo["m_nm"]), 3.0) and _near(float(mo["t_nm"]), 3.0), "%s %s" % [mo["m_nm"], mo["t_nm"]]))
	var four := BodyPlates.cut_moments(_four(), Vector2.ZERO, BodyPlates.ACROSS)
	out.append(TestResult.new("off centre: four ends alike are unchanged: 1.2 N.m, no twist", _near(float(four["m_nm"]), 1.2) and _near(float(four["t_nm"]), 0.0), "%s %s" % [four["m_nm"], four["t_nm"]]))
	var root := BodyPlates.cut_moments(one, Vector2(0, 20), BodyPlates.ACROSS)
	out.append(TestResult.new("off centre: a cut off the centre (y = 20) keeps the outboard side alone: 100 x 0.040 = 4.0 N.m", _near(float(root["m_nm"]), 4.0), str(root["m_nm"])))
	# One arm: the body sees one motor end, not four.
	var ctx := _ctx_tip(0.0365)
	var ans := _answer_of(PushCases.one_arm_first(ctx, [_arm_model(2.0)], 50.0), [_arm_model(2.0)])
	var res := BodyPlates.for_answer(_doc([], true), _mats(), ans)
	var f := float(ans["arms"][0]["force_n"])
	var mid := {}
	for sec in res["sections"]:
		if str(sec["name"]).begins_with("Body across the middle"):
			mid = sec
	# One end of four at (+-60, +-60) with force f: M at the middle cut = f x 0.060 / 2.
	out.append(TestResult.new("one arm: the body takes the hit at ONE motor end: middle M = f x 0.060 / 2 (four ends would give 2 x f x 0.060)", not mid.is_empty() and _near(float(mid["m_nm"]), f * 0.030, 0.001) and res.has("hit_at"), "%s vs %s" % [mid.get("m_nm"), f * 0.030]))
	out.append(TestResult.new("one arm: the row says what fails and at what load", not mid.is_empty() and str(mid.get("fails_text", "")).contains(" decides: ") and str(mid.get("fails_text", "")).contains("MPa"), str(mid.get("fails_text", ""))))
	return out


# The stock 5in, flat landing (the reviewer's case). Top plate 32 mm of material at the middle cut, z 21.5..23.5 (mid 22.5); bottom 30 mm, z -2..0
# (mid -1); both 2 mm. The bottom plate is 2 mm below the arms, so it touches first and each arm end pushes k x 2 mm (k about 66,332 N/m: 132.7 N),
# M = 2 x 132.7 N x 77.8 mm = 20.64 N.m.
#   separate: I = (32 + 30) x 8 / 12 = 41.333 mm^4; sigma = M x 1 / 41.333               (499 MPa)
#   tied:     z_bar = (64 x 22.5 + 60 x -1) / 124 = 11.129; I = 41.333 + 64 x 11.371^2 + 60 x 12.129^2 = 17,143.3 mm^4;
#             top c = 11.371 + 1 = 12.371: sigma = M x 12.371 / 17,143.3                (14.9 MPa)
static func _stock_landing() -> Array:
	var out: Array = []
	PushCases.forget()
	var s := DesignSession.default_for_class("five_inch")
	var inp := FrameTestReport.inputs_of(s, PartsCatalog.load_default())
	var doc: AirframeDocument = inp["shape_doc"]
	var arms := FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"]))
	var res := BodyPlates.for_answer(doc, inp["materials"], PushCases.evaluate(PushCases.LANDING, PushCases.context_of_build(inp["build"]), arms, PushCases.remembered()))
	out.append(TestResult.new("stock 5in landing: touches first: bottom plate", str(res["touch"]) == BodyPlates.TOUCH_PLATE, str(res["touch_text"])))
	# The arm rows of the same push take the same 132.7 N, and the arm's breaking load is the arm's own (the same as under hovering): the
	# arm landing figure moves from 0.74 (289 N at the tip) to break load / 132.7, about 1.6.
	var ctx := PushCases.context_of_build(inp["build"])
	var land := PushCases.evaluate(PushCases.LANDING, ctx, arms, PushCases.remembered())
	var hov := PushCases.evaluate(PushCases.HOVER, ctx, arms, PushCases.remembered())
	var k := float(arms[0]["k_up"])
	var fl := float(land["arms"][0]["force_n"])
	var lr: Dictionary = land["arms"][0]["result"]
	var hr: Dictionary = hov["arms"][0]["result"]
	out.append(TestResult.new("stock 5in landing: the arm row's push is k x 2 mm (%.1f N), not the arms-first 289 N" % (k * 0.002), _near(fl, k * 0.002, 0.0001) and fl < 200.0, "%s vs %s" % [fl, k * 0.002]))
	out.append(TestResult.new("stock 5in landing: the arm's breaking load is unchanged (landing times x push = hovering times x push)", _near(float(lr["times"]) * fl, float(hr["times"]) * float(hov["arms"][0]["force_n"]), 0.001), "%s vs %s" % [float(lr["times"]) * fl, float(hr["times"]) * float(hov["arms"][0]["force_n"])]))
	var fb := FirstBreak.for_answer(doc, inp["materials"], JointStrength.with_motor(ctx, inp["build"]), land)
	out.append(TestResult.new("stock 5in landing: first break is the arm, holding (above 1), below the body's weakest place", str(fb.get("which", "")) == "arm" and float(fb["times"]) > 1.0 and float(fb["times"]) < float(fb["body_times"]), "%s %s %s" % [fb.get("which"), fb.get("times"), fb.get("body_times")]))
	var mid: Dictionary = {}
	for sec in res["sections"]:
		if str(sec["name"]).begins_with("Body across the middle"):
			mid = sec
	if mid.is_empty():
		out.append(TestResult.new("stock 5in landing: a middle cut", false, ""))
		return out
	var m := float(mid["m_nm"]) * 1000.0
	var top: Dictionary = {}
	for p in mid["plates"]:
		if AirframeDocument.plate_z_mm(doc.plates[int(p["plate"])]) > 10.0:
			top = p
	out.append(TestResult.new("stock 5in landing: M = 2 x 132.7 N x 77.8 mm = 20.64 N.m", _near(float(mid["m_nm"]), 20.64, 0.005), str(mid["m_nm"])))
	out.append(TestResult.new("stock 5in landing: separate M / 41.333 (about 499 MPa)", _near(float(top.get("sigma_sep_mpa", 0.0)), m / 41.3333, 0.002), "%s vs %s" % [top.get("sigma_sep_mpa"), m / 41.3333]))
	out.append(TestResult.new("stock 5in landing: tied M x 12.371 / 17,143.3 (about 14.9 MPa)", _near(float(top.get("sigma_tied_mpa", 0.0)), m * 12.371 / 17143.3, 0.002), "%s vs %s" % [top.get("sigma_tied_mpa"), m * 12.371 / 17143.3]))
	out.append(TestResult.new("stock 5in landing: the tie is checked and named, and the margin used matches its basis", str(mid["tie"]["state"]) in [BodyPlates.TIE_HOLDS, BodyPlates.TIE_FAILS]
		and float(mid["times"]) == float(mid["tied_times"] if str(mid["basis"]) == BodyPlates.TIED else mid["sep_times"]) and (str(mid["basis"]) == BodyPlates.TIED) == (str(mid["tie"]["state"]) == BodyPlates.TIE_HOLDS), "%s %s" % [mid["basis"], mid["tie"]["text"]]))
	return out


# Every body figure on the Tests tab names the push behind it, and the body row shows both bounds.
static func _rows_name_push() -> Array:
	var out: Array = []
	PushCases.forget()
	var rows := FrameTestReport.collect(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var labels: Array = PushCases.LABELS.values()
	var starts := func(v: String) -> bool: return labels.any(func(l): return v.begins_with(str(l) + ":"))
	var body: Array = rows.filter(func(r): return str(r["id"]) == "body_bend")
	var bv := str(body[0]["value"]) if not body.is_empty() else ""
	out.append(TestResult.new("rows name the push: body row starts with the push and shows both bounds", starts.call(bv) and bv.contains("plates tied") and bv.contains("plates separate"), bv))
	var spots: Array = rows.filter(func(r): return str(r["id"]).begins_with("body_spot_") and bool(r.get("has_margin", false)))
	out.append(TestResult.new("rows name the push: every calculated weak-spot row starts with its push and says gross", not spots.is_empty() and spots.all(func(r): return starts.call(str(r["value"])) and str(r["value"]).contains("gross")), str(spots.map(func(r): return r["value"]).slice(0, 2))))
	return out
