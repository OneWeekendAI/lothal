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
	parts["twist grey"] = _twist_grey()
	parts["slot and pocket kt"] = _slot_pocket_kt()
	parts["heights"] = _heights()
	parts["rings over"] = _rings_over()
	parts["in plane"] = _in_plane()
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
	# Mirrored spots with the same name, push and figure are ONE row saying "N alike"; the counts over the rows add up to every spot, and no
	# two rows read the same (the reviewer's duplicate "3.2 mm hole, plate 5 (top) ... 0.64 times" twice).
	var counted := 0
	var seen := {}
	var dup := false
	for r in spots:
		var m := RegEx.create_from_string(", (\\d+) alike \\(mirrored\\)$").search(str(r["title"]))
		counted += int(m.get_string(1)) if m != null else 1
		var k := str(r["title"]) + "|" + str(r["value"])
		dup = dup or seen.has(k)
		seen[k] = true
	out.append(TestResult.new("report: every weak spot of the 5in body plates is counted once, mirrored ones folded into one row each", counted == BodyPlates.features(doc).size() and spots.size() < counted and not dup, "%d rows, %d counted vs %d spots, dup %s" % [spots.size(), counted, BodyPlates.features(doc).size(), dup]))
	out.append(TestResult.new("report: a calculated spot under 1 times is Fail and says estimate", spots.all(func(x): return not bool(x["has_margin"]) or float(x["margin"]) >= 1.0 or (str(x["result"]) == FrameTestReport.FAIL and bool(x["estimate"]))), ""))
	# Item 7d G: no two weak-spot rows share a title; rows of one hole size on one plate carry where each is ("front left, at x, y mm"), and the
	# location named is that spot's own (its quadrant word from its drawn position).
	var titles := spots.map(func(r): return str(r["title"]))
	var unique := {}
	for t in titles:
		unique[t] = true
	var named_ok := true
	for r in spots:
		var sp_id := str(r["id"]).trim_prefix("body_spot_")
		var f: Array = BodyPlates.features(doc).filter(func(x): return str(x["id"]) == sp_id)
		if f.size() == 1 and str(r["title"]).contains(", at "):
			named_ok = named_ok and str(r["title"]).contains(FrameTestReport.spot_where(f[0]["at"]))
	var repeated := titles.filter(func(t): return str(t).begins_with("Weak spot: 3.2 mm hole, plate 5 (top)"))
	out.append(TestResult.new("report: weak-spot rows are named apart (plate + location): %d rows, %d titles; the 3.2 mm holes of the top plate carry where each is" % [titles.size(), unique.size()],
		unique.size() == titles.size() and named_ok and repeated.size() >= 2 and repeated.all(func(t): return str(t).contains(", at ")), str(titles)))
	# Item 7d review: the twist row states the tie force's cautious bound and the net shear beside it (the verdict is not changed).
	var tw_rows := rows.filter(func(r): return str(r["id"]) == "body_twist")
	out.append(TestResult.new("report: the twist row states the standoff force's cautious bound (roots held against warping; end shear plus change) and the net figure",
		tw_rows.size() == 1 and str(tw_rows[0]["why"]).contains("Cautious bound: both arm-root rows held fully against warping") and str(tw_rows[0]["why"]).contains("the net shear a half must pass"), str(tw_rows.map(func(r): return r["why"])).substr(0, 300)))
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
	out.append(TestResult.new("report: a sharp corner row is Look at this, never Pass (target 1)", sharp.size() == 1 and str(sharp[0]["title"]).ends_with(", 2 alike (mirrored)") and sharp.all(func(x): return str(x["result"]) == FrameTestReport.LOOK and not bool(x["has_margin"])), str(sharp.map(func(x): return x["result"]))))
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
# (v > 0): 19.97 N each. Standoff sway (user decision 2026-12-23: screwed through both plates, CLAMPED at both ends, M = F L / 2, decides;
# one end pinned, M = F L, is the labelled worst case "if a standoff end works loose", never deciding):
# Z = pi (5.5^4 - 3^4) / (32 x 5.5) = 14.888 mm^3; M = 19.97 x 28 / 2 = 279.6 N.mm; sigma = 18.78 MPa (worst case pinned: 559.2 N.mm, 37.56 MPa);
# against 6061's YIELD 276 MPa (data/materials.json, AZoM; not the tensile 310) gives 14.70 times (pinned 7.35). The screw: the M3 8.8 shear limit over 19.97 N.
# 20x the push (200 N at each end): clamped sway 375.6 MPa, 0.7349 times: the tie FAILS at 0.7349x. Capacity rule: max(min(tied S / 10.65, 0.7349),
# separate S / 450); with S = 600 the separate 1.333x is the larger, so the separate figure is the margin.
static func _tie() -> Array:
	var out: Array = []
	var sec := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var tie: Dictionary = sec["tie"]
	out.append(TestResult.new("tie: 39.94 N through 2 standoffs outboard, 19.97 N each", _near(float(tie["force_n"]), 39.941, 0.002) and int(tie["n"]) == 2 and _near(float(tie["each_n"]), 19.970, 0.002), str(tie)))
	out.append(TestResult.new("tie: standoff sway 18.78 MPa (both ends clamped, M = F L / 2, deciding), 14.70 times against the 276 MPa yield", _near(float(tie["post_mpa"]), 18.779, 0.003)
		and _near(float(tie["post_mpa_clamped"]), 18.779, 0.003) and _near(float(tie["post_times"]), 276.0 / 18.779, 0.003) and _near(float(tie["post_strength_mpa"]), 276.0, 1.0e-9)
		and str(tie["text"]).contains("both ends clamped, M = F L / 2") and str(tie["text"]).contains("276 MPa yield") and str(tie["text"]).contains("azom.com"), "%s %s %s" % [tie["post_mpa"], tie["post_times"], tie["text"]]))
	out.append(TestResult.new("tie: the worst case is on the row, labelled and not deciding: one end pinned, M = F L, 37.56 MPa, 7.35 times, 'if a standoff end works loose'",
		_near(float(tie["post_mpa_pinned"]), 37.558, 0.003) and _near(float(tie["post_times_pinned"]), 276.0 / 37.558, 0.003)
		and str(tie["text"]).contains("worst case if a standoff end works loose, one end pinned, M = F L: 38 MPa, 7.3 times over, not deciding"), "%s %s" % [tie.get("post_mpa_pinned"), tie["text"]]))
	var lim := float(JointStrength.shear_limit(3.0, JointStrength.DEFAULT_CLASS)["n"])
	out.append(TestResult.new("tie: screw shear is the M3 limit over 19.97 N", _near(float(tie["screw_times"]), lim / 19.970, 0.003), "%s vs %s" % [tie["screw_times"], lim / 19.970]))
	var s := _mats().strength_mpa(MAT)
	out.append(TestResult.new("tie: it holds, so the tied figure is the margin and the row says so", str(tie["state"]) == BodyPlates.TIE_HOLDS and str(sec["basis"]) == BodyPlates.TIED and _near(float(sec["times"]), s / 0.53254, 0.002) and str(tie["text"]).contains("tied figure is used"), "%s %s %s" % [tie["state"], sec["basis"], sec["times"]]))
	var big := BodyPlates.section(_tied_doc(POSTS), _mats(), [0, 1], _four(200.0), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	var bt: Dictionary = big["tie"]
	out.append(TestResult.new("tie: a push 20x larger fails the standoffs' clamped sway (375.6 MPa, 0.735 times; pinned worst case 0.367)", str(bt["state"]) == BodyPlates.TIE_FAILS and _near(float(bt["post_times"]), 276.0 / 375.58, 0.003)
		and _near(float(bt["post_times_pinned"]), 276.0 / 751.17, 0.003), "%s %s" % [bt["state"], bt["post_times"]]))
	out.append(TestResult.new("tie: a push 20x larger fails, so the separate figure is used (S / 450), the tied one kept beside it", str(big["basis"]) == BodyPlates.SEPARATE and _near(float(big["times"]), s / 450.0) and _near(float(big["tied_times"]), s / 10.6508, 0.002) and str(bt["text"]).contains("FAILS") and str(bt["text"]).contains(BodyPlates.CAPACITY_RULE), "%s %s %s" % [big["basis"], big["times"], big["tied_times"]]))
	# THE CAPACITY RULE, worked by hand (item 7e): a tie that gives way at k still carried the push up to k.
	var c1 := BodyPlates.capacity(2.6, 0.49, 0.12, false)
	var c2 := BodyPlates.capacity(2.6, 0.10, 0.12, false)
	var c3 := BodyPlates.capacity(0.30, 0.49, 0.12, false)
	var c4 := BodyPlates.capacity(2.6, 0.49, 0.12, true)
	out.append(TestResult.new("capacity rule: max(min(tied, tie), separate): (2.6, 0.49, 0.12) -> 0.49 tie-limited; (2.6, 0.10, 0.12) -> 0.12 separate; (0.30, 0.49, 0.12) -> 0.30; tie holds -> 2.6 tied",
		_near(float(c1["times"]), 0.49, 1.0e-12) and str(c1["basis"]) == BodyPlates.TIE_LIMITED and _near(float(c2["times"]), 0.12, 1.0e-12) and str(c2["basis"]) == BodyPlates.SEPARATE
		and _near(float(c3["times"]), 0.30, 1.0e-12) and str(c3["basis"]) == BodyPlates.TIE_LIMITED and _near(float(c4["times"]), 2.6, 1.0e-12) and str(c4["basis"]) == BodyPlates.TIED, "%s %s %s %s" % [c1, c2, c3, c4]))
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
	# Across it the slot's ROUND END (radius 2 mm, half its 4 mm width) is where the stress peaks: Inglis by tip radius, 1 + 2 sqrt(9 / 2) = 5.2426
	# (the ellipse of its extents, 1 + 2 x 9 / 2 = 10, has a 0.44 mm tip: b^2 / a, far sharper than the drawn end).
	out.append(TestResult.new("orientation: a fore-aft slot with the stress across it: Kt 5.243 (its 2 mm end radius)", _near(kl, 5.2426, 0.001), str(kl)))
	var sp := BodyPlates.spot_check(fore, _mats(), ff[0], _four())
	out.append(TestResult.new("orientation: a fore-aft slot's worst is the along cut at Kt 5.243 on 22.5 MPa gross", str(sp["dir"]) == "along" and _near(float(sp["kt"]), 5.2426, 0.001) and _near(float(sp["nominal_mpa"]), 22.5, 0.002), "%s %s %s" % [sp["dir"], sp["kt"], sp["nominal_mpa"]]))
	var side := _doc([FrameTools.slot_pocket(Vector2(-7, 20), Vector2(7, 20), 4.0)])
	var sf := BodyPlates.features(side)
	var sa := float(BodyPlates.spot_kt(side, sf[0], BodyPlates.ACROSS)["kt"]) if not sf.is_empty() else NAN
	var sp2 := BodyPlates.spot_check(side, _mats(), sf[0], _four()) if not sf.is_empty() else {"dir": ""}
	out.append(TestResult.new("orientation: the same slot side to side: Kt 5.243 for the across cut, which is now its worst", _near(sa, 5.2426, 0.001) and str(sp2["dir"]) == "across", "%s %s" % [sa, sp2["dir"]]))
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
	# User decision 2026-12-23: the standoffs clamped at both ends (M = F L / 2) against their 276 MPa yield. Item 7f, THE GOVERNING CUT (hand-worked):
	# Z = pi (5.196^4 - 3^4) / (32 x 5.196) = 12.243 mm^3, L = 21.5 mm. Across the middle 876 N crosses 4 standoffs, 219 N each:
	# 219 x 21.5 / 2 / 12.243 = 192.3 MPa, 1.435x. Across the front (and back) arm roots 627 N crosses only 2: 313.5 N each,
	# 313.5 x 21.5 / 2 / 12.243 = 275.3 MPa against 276, 1.0025x. The governing tie is that one: it holds, by 0.25 %, so the tied figure stands
	# on every cut and no body place goes first: the first break is the arm, 1.602x.
	var z_post := PI * (pow(5.196152, 4.0) - 81.0) / (32.0 * 5.196152)
	var gt := BodyPlates.governing_tie(res)
	var gtie: Dictionary = gt.get("tie", {})
	# 45 deg weave fix: the stock 5in arms are 45-deg, E 49 not 70 GPa, so k and every landing push fall x0.7: 313.54 x 0.7 = 219.48 N a post,
	# 275.3 x 0.7 = 192.71 MPa, 276 / 192.71 = 1.4322x (holds); the middle's 1.435 / 0.7 = 2.05x.
	out.append(TestResult.new("stock 5in landing: the governing standoff tie is across the arm roots, 2 x 219 N, 192.7 MPa against 276 = 1.4322x (holds), not the middle's 2.05x",
		str(gt.get("name", "")).contains("arm roots") and int(gtie.get("n", 0)) == 2 and _near(float(gtie.get("each_n", NAN)), 219.48, 0.001)
		and _near(float(gtie.get("post_mpa", NAN)), float(gtie.get("each_n", NAN)) * 21.5 * 0.5 / z_post, 1.0e-6) and absf(float(gtie.get("post_mpa", NAN)) - 192.71) < 0.05
		and absf(float(gt.get("times", NAN)) - 1.4322) < 0.0002 and str(gtie.get("state", "")) == BodyPlates.TIE_HOLDS, str(gt)))
	# 45 deg weave fix: the same tie at 1.4322x (above), so the text reads 1.4 times (two figures above 1).
	out.append(TestResult.new("stock 5in landing: the body text under this push names the governing tie (1.4 times, the arm roots), not the middle cut's 2.05",
		FrameTestReport.push_body_text(inp, land).contains("arm roots: it holds at 1.4 times"), FrameTestReport.push_body_text(inp, land)))
	# Item 8 fix: the standoff tie is ONE figure (BodyPlates.standoff_tie) and joins the first break: 1.0025x (hand-worked above) holds, but is
	# below the arm's 1.602x, so the weakest place is the standoffs' bending, not the arm and not the slot.
	# 45 deg weave fix: the arm now goes first. Its break load falls with the 45-deg limit, 212.5 N x 137.758 / 600 = 48.79 N, over the 0.7x push
	# 132.66 x 0.7 = 92.86 N: 0.5254x, below the tie's 1.4322x.
	out.append(TestResult.new("stock 5in landing: the arm (%.3fx, hand 0.5254x) is the weakest place, below the governing tie's 1.4322x, not the slot" % float(lr["times"]),
		str(fb.get("which", "")) == "arm" and absf(float(fb["times"]) - float(lr["times"])) < 1.0e-9
		and absf(float(lr["times"]) - 0.5254) < 0.001 and absf(float(gt.get("times", NAN)) - 1.4322) < 0.0002, "%s %s %s %s" % [fb.get("which"), fb.get("name"), fb.get("times"), fb.get("word")]))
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
	# 45 deg weave fix: the push falls x0.7 (E 49 / 70): M = 2 x 92.86 N x 77.8 mm = 14.45 N.m.
	out.append(TestResult.new("stock 5in landing: M = 2 x 92.86 N x 77.8 mm = 14.45 N.m", _near(float(mid["m_nm"]), 14.45, 0.005), str(mid["m_nm"])))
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


# ---------------------------------------------------------------------------------------------------------------------------------------
# Item 7c. TWIST IS GREY: plates tied by standoffs resist twist by bending in opposite directions, which is not modelled, so the separate-
# strip figure is only a lower limit and is never a pass, a Fail or the first break. Hand-worked on the stock 5in drawing (motor ends at
# (+-77.78, +-77.78) mm):
#   two arms hit first, the pushed (front-left) arm end F = 408.77 N; the cut along the left arm roots has that one end outboard, 77.78 mm
#     along the cut from its middle: T = 408.77 x 0.07778 = 31.79 N.m
#   one arm hits first, F = 579.55 N at one end; the middle cut takes half of the end's moment (the aircraft's own turning inertia takes the
#     other half): T = 0.5 x 579.55 x 0.07778 = 22.54 N.m
# PLANTED ERRORS 7c (each made by hand, the suite run, restored; see the commit message):
#   C1 twist decides the cut again                -> "twist grey: one arm ..."      C5 pocket a x 0.25         -> "pocket: Kt 8.445 ..."
#   C2 slot back to the ellipse 1 + 2 a / b       -> "slot: ... 5.243"              C6 generated heights read  -> "heights: catalogue ..."
#   C3 one-bound below 1 shown as a figure        -> "one bound: ..."               C7 body ring never over    -> "rings over: ..."
#   C4 mirrored weak-spot rows repeated           -> "report: every weak spot ..."  C8 contact model inverted  -> "push cases: landing ..."
# ---------------------------------------------------------------------------------------------------------------------------------------

static func _stock() -> Dictionary:
	PushCases.forget()
	var s := DesignSession.default_for_class("five_inch")
	var inp := FrameTestReport.inputs_of(s, PartsCatalog.load_default())
	var arms := FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"]))
	var ctx := PushCases.context_of_build(inp["build"])
	return {"s": s, "inp": inp, "doc": inp["shape_doc"], "arms": arms, "ctx": ctx}


static func _sec_named(res: Dictionary, prefix: String) -> Dictionary:
	for sec in res["sections"]:
		if str(sec["name"]).begins_with(prefix):
			return sec
	return {}


static func _twist_grey() -> Array:
	var out: Array = []
	var st := _stock()
	var mats: FrameMaterials = st["inp"]["materials"]
	var two := PushCases.evaluate(PushCases.TWO_ARM, st["ctx"], st["arms"], PushCases.remembered())
	var f2 := float(two["arms"][0]["force_n"])
	var r2 := BodyPlates.for_answer(st["doc"], mats, two)
	var left := _sec_named(r2, "Body along the left arm roots")
	# 45 deg weave fix: the softer 45-deg arms take less push, F = 342.4 N (was 408.77, r2 = 0.83764): T = 342.4 x 0.07778 = 26.63 N.m. Every
	# two-arm figure below is linear in F: forces and stresses x r2, times-over / r2.
	out.append(TestResult.new("tied twist: two arms, the left-root cut takes T = F x 77.78 mm = 26.63 N.m (F = %.1f N)" % f2, not left.is_empty()
		and _near(float(left["t_nm"]), f2 * 0.07778, 0.001) and absf(float(left["t_nm"]) - 26.63) < 0.05, str(left.get("t_nm"))))
	var tw2: Dictionary = left.get("twist", {})
	var td2: Dictionary = tw2.get("tied", {})
	# Hand-worked tied twist, two arms, left-root cut (beam along x, span L = 50 mm between the root rows at x = -25 and +25):
	#   torque at the rows -31.79 and +31.79 N.m (the front pair: the pitch inertia turns it through zero at the middle);
	#   plates: top 112 x 2 at z 22.5, bottom 112 x 2 at z -1, two arm roots (I_f 2499 mm^4 each) at z 2.5:
	#   z_s = (234,155 x 22.5 + 234,155 x -1 + 4,998 x 2.5) / 473,308 = 10.663 mm, d_top = 11.837 mm
	#   E Cw = 70e9 x (11.837^2 + 11.663^2) x 234,155 e-18 + arms = 4.5495 N.m^4; G J = 2.788 N.m^2 (G 3.654 GPa, NCAMP); lambda = 0.783 /m
	#   lambda L = 0.039: warping carries almost all of it, so at the root T_w = 31.79 N.m and the top plate's in-plane shear is
	#   V = T_w E d I_f / E Cw = 31.79 x 70e9 x 0.011837 x 2.3416e-7 / 4.5495 = 1355.8 N; tau_w = 1.5 V / (b t) = 1.5 x 1355.8 / 224 = 9.079 MPa:
	#   38.955 / 9.079 = 4.29x in shear. Item 7e: the standoffs at x = +-15.25 and +-16 stand INSIDE the span and count, 4 to a half: the plate's
	#   shear at the root plus its change to mid-span, 2712 N, 678 N each. Sway, both ends clamped (deciding, user decision 2026-12-23):
	#   678 x 21.5 / 2 / 12.243 = 595 MPa, 276 / 595 = 0.4636x against the 276 MPa yield (0.52x against the 310 tensile, the reviewer's);
	#   one end pinned (worst case, not deciding): 1191 MPa, 0.232x.
	#   Capacity: max(min(tied 4.29, tie 0.4636), separate) where the body plates' separate figure is 0.4675x: 0.4675x, separate. The arm roots held
	#   between the plates: separate 0.3245x, but the same rule on the root gives 0.4636x (item 7f): the arm's part, named as its own place.
	var top2 := {}
	for pp in td2.get("per_plate", []):
		if int(pp["plate"]) == 4:
			top2 = pp
	# 45 deg weave fix: torques +-26.63 N.m; E Cw is the plates' (unchanged); tau_w = 9.079 x 0.83764 = 7.605 MPa.
	out.append(TestResult.new("tied twist: two arms, left roots: span 50 mm, root torques -26.63 / +26.63 N.m, E Cw 4.5495, top plate warping shear 7.605 MPa (hand-worked)",
		bool(td2.get("ok", false)) and _near(float(td2["l_mm"]), 50.0, 0.001) and _near(float(td2["t0_nm"]), -26.63, 0.002) and _near(float(td2["t1_nm"]), 26.63, 0.002)
		and _near(float(td2["ecw"]), 4.5495, 0.002) and _near(float(top2.get("tau_w_mpa", NAN)), 7.605, 0.003), "%s %s" % [td2.get("ecw"), top2]))
	var tie2: Dictionary = tw2.get("tie", {})
	var h2: Array = tie2.get("halves", [])
	var h2ok := h2.size() == 2
	for h in h2:
		h2ok = h2ok and int(h["n"]) == 4 and _near(float(h["each_n"]), 567.9, 0.005) and float(h["gap_mm"]) > 5.0 and float(h["gap_mm"]) < 12.0 \
			and _near(float(h["post_mpa"]), 498.63, 0.002) and _near(float(h["post_times"]), 0.5535, 0.002) and _near(float(h["post_times_clamped"]) * 310.0 / 276.0, 0.6217, 0.01) \
			and _near(float(h["post_mpa_pinned"]), 997.29, 0.002) and _near(float(h["post_times_pinned"]), float(h["post_times"]) * 0.5, 1.0e-9)
	# 45 deg weave fix: 678 x 0.83764 = 567.9 N a post, 595.28 x r2 = 498.63 MPa, 0.4636 / r2 = 0.5535x; pinned 1190.6 x r2 = 997.3 MPa, 0.277x.
	out.append(TestResult.new("tied twist: two arms, left roots: the in-span standoffs count (4 a half, 568 N each); clamped (deciding) 499 MPa, 0.5535x against 276; pinned worst case 0.277x said, not deciding",
		h2ok and str(tie2.get("state", "")) == BodyPlates.TIE_FAILS and absf(float(tw2.get("tie_times", NAN)) - 0.5535) < 0.001
		and str(tie2.get("text", "")).contains("worst case if a standoff end works loose, one end pinned, M = F L: 997 MPa, 0.28 times, not deciding"), "%s | %s" % [h2, tie2.get("text")]))
	# 45 deg weave fix: tied 4.29 / r2 = 5.12, tie 0.5535, separate 0.4675 / r2 = 0.5581: max(min(5.12, 0.5535), 0.5581) = 0.5581x, separate.
	out.append(TestResult.new("tied twist: two arms, left roots: max(min(tied 5.12, tie 0.5535), separate 0.5581) = 0.5581x separate decides the Body row, at a body plate, and the rule is stated",
		str(tw2.get("basis", "")) == BodyPlates.SEPARATE and absf(float(tw2.get("times", NAN)) - 0.5581) < 0.001 and absf(float(tw2.get("tied_times", NAN)) - 5.12) < 0.01
		and str(left.get("decided_by", "")) == "twisting" and _near(float(left["times"]), float(tw2["times"]), 1.0e-9) and float(left["bend_times"]) > 4.0
		and not bool(st["doc"].plates[int(left["decided_plate"])].get("role", "") == AirframeDocument.ROLE_ARM) and str(tw2.get("text")).contains(BodyPlates.CAPACITY_RULE), str(tw2.get("text"))))
	var ar2: Dictionary = left.get("arm_root", {})
	# Item 7f, the tie rule on the root its own way (hand-worked): the root's separate twist is 0.3245x and its tied figure (arm_times) is above the tie's
	# 0.4636x, so below 0.4636x the tie holds, the section acts tied and the root is not a free strip: max(min(root tied, 0.4636), 0.3245) = 0.4636x.
	# It is the tie (or the root as the tie lets go) at about 0.46x, never 0.32x, whatever basis the body plates' own figure fell on (separate here).
	var root_sep := NAN
	for pr in left.get("plates", []):
		if bool(pr.get("arm", false)) and int(pr["plate"]) == int(ar2.get("plate", -2)):
			root_sep = float(pr["times_twist"])
	var root_tied := float(td2.get("arm_times", NAN))
	# 45 deg weave fix: root separate 0.3245 / r2 = 0.3874, tie 0.5535: max(min(220, 0.5535), 0.3874) = 0.5535x.
	out.append(TestResult.new("tied twist: two arms, left roots: the arm root reads max(min(its tied %.3f, tie 0.5535), its separate 0.3874) = 0.5535x (the tie rule on the root, item 7f), kept apart as its own place" % root_tied,
		not ar2.is_empty() and absf(root_sep - 0.3874) < 0.001 and root_tied > 0.5535 and absf(float(ar2["times"]) - 0.5535) < 0.001 and str(ar2["by"]) == "twisting"
		and _near(float(ar2["times"]), maxf(minf(root_tied, float(tw2["tie_times"])), root_sep), 1.0e-9) and str(ar2["name"]).begins_with("Arm root held between the body plates"), "%s sep %s tied %s" % [ar2, root_sep, root_tied]))
	# Item 7f: "never decides this Body row" is Tests-tab wording: said on the Body rows only, not in the text the Arms tab and the 3D panel show.
	var body_rows := FrameTestReport.collect(st["s"], PartsCatalog.load_default()).filter(func(r): return str(r["id"]) in ["body_bend", "body_twist"])
	out.append(TestResult.new("wording: the cut's own text (Arms tab, 3D panel) names the root without 'this Body row'; a Body row says it never decides that row",
		not str(left["fails_text"]).contains("Body row") and str(left["fails_text"]).contains("Arm root held between the body plates")
		and body_rows.any(func(r): return str(r.get("why", "")).contains(BodyPlates.ROOT_NOT_BODY_ROW)), str(left["fails_text"])))
	var one := PushCases.evaluate(PushCases.ONE_ARM, st["ctx"], st["arms"], PushCases.remembered())
	var f1 := float(one["arms"][0]["force_n"])
	var r1 := BodyPlates.for_answer(st["doc"], mats, one)
	var mid := _sec_named(r1, "Body across the middle")
	# 45 deg weave fix: F = 485.7 N (was 579.55, r1 = 0.83806): T = 0.5 x 485.7 x 0.07778 = 18.89 N.m; one-arm figures below x r1 or / r1.
	out.append(TestResult.new("tied twist: one arm, the middle cut takes T = 0.5 x F x 77.78 mm = 18.89 N.m (F = %.1f N)" % f1, not mid.is_empty()
		and _near(float(mid["t_nm"]), 0.5 * f1 * 0.07778, 0.001) and absf(float(mid["t_nm"]) - 18.89) < 0.05, str(mid.get("t_nm"))))
	var tw1: Dictionary = mid.get("twist", {})
	var tie1: Dictionary = tw1.get("tie", {})
	# One arm, middle cut across (beam along y, rows at y = -25 and +25): root torques -F x 77.78 = -45.08 and 0 (no end beyond the back row);
	# at the middle T = -22.54 N.m. The front half's standoffs (4: two at y = -15.25, two at y = -50, beyond the front roots) take the top plate's
	# in-plane shear at the root plus its change to mid-span: 2878 N, 719 N each. Each standoff swayed: M = 719 x 21.5 / 2 = 7,734 N.mm,
	# Z = pi (5.196^4 - 3^4) / (32 x 5.196) = 12.243 mm^3, sigma = 632 MPa (both ends clamped, deciding): 276 / 632 = 0.4369x against the yield
	# (0.49x against the 310 tensile, the reviewer's): the tie gives way there. Worst case, one end pinned (M = F L): 1263 MPa, 0.2184x, not deciding.
	# Capacity: max(min(tied 2.62, 0.4369), separate 0.1196) = 0.4369x, tied up to the tie's limit.
	var half0: Dictionary = (tie1.get("halves", [{}]) as Array)[0] if not (tie1.get("halves", []) as Array).is_empty() else {}
	var z_post := PI * (pow(5.196152, 4.0) - 81.0) / (32.0 * 5.196152)
	# 45 deg weave fix: 719.5 x 0.83806 = 603.0 N a post; 0.4369 / r1 = 0.5213x (x 310/276 = 0.5855); pinned 0.2184 / r1 = 0.2606x; separate 0.1196 / r1
	# = 0.1427; tied 2.62 / r1 = 3.13: max(min(3.13, 0.5213), 0.1427) = 0.5213x, tie-limited.
	out.append(TestResult.new("tied twist: one arm, middle: 603 N a standoff; clamped 529 MPa (deciding, 0.5213x against 276), pinned worst case 1059 MPa (0.261x): max(min(3.13, 0.5213), 0.14) = 0.5213x",
		_near(float(half0.get("each_n", NAN)), 603.0, 0.005) and _near(float(half0.get("post_mpa", NAN)), float(half0.get("each_n", NAN)) * 21.5 * 0.5 / z_post, 1.0e-6)
		and _near(float(half0.get("post_mpa_pinned", NAN)), float(half0.get("each_n", NAN)) * 21.5 / z_post, 1.0e-6) and _near(float(half0.get("post_times_clamped", NAN)) * 310.0 / 276.0, 0.5855, 0.01)
		and absf(float(half0.get("post_times_pinned", NAN)) - 0.2606) < 0.001
		and str(tie1.get("state", "")) == BodyPlates.TIE_FAILS and str(tw1.get("basis", "")) == BodyPlates.TIE_LIMITED and absf(float(tw1.get("times", NAN)) - 0.5213) < 0.001
		and absf(float(tw1.get("sep_times", NAN)) - 0.1427) < 0.001
		and absf(float(tw1.get("tied_times", NAN)) - 3.13) < 0.03 and str(mid.get("decided_by", "")) == "twisting", "%s | %s" % [half0, tw1.get("text")]))
	# First break: with clamped posts the one-arm body figures (front arm roots 0.4277x, tie-limited twist) sit above the arm's 0.367x, so the arm
	# goes first; on two arms the arm root held between the plates (0.3245x) still goes first.
	var fb := FirstBreak.for_answer(st["doc"], mats, JointStrength.with_motor(st["ctx"], st["inp"]["build"]), one)
	var arm_t := float(one["arms"][0]["result"]["times"])
	var fr1 := _sec_named(r1, "Body across the front arm roots")
	# 45 deg weave fix: the arm one-arm figure is 0.100x (handover: 77.911 / 0.05682 = 1371 MPa, 137.758 / 1371 = 0.1005); front roots 0.4277 / r1 = 0.5103x.
	out.append(TestResult.new("tied twist: one arm, the first break is the arm (%.3fx), below the body across the front arm roots (0.5103x, tied up to the clamped standoff tie)" % arm_t,
		str(fb.get("which", "")) == "arm" and absf(float(fb["times"]) - arm_t) < 1.0e-9 and absf(arm_t - 0.1005) < 0.002 and absf(float(fr1.get("times", NAN)) - 0.5103) < 0.001, "%s %s %s %s" % [fb.get("which"), fb.get("name"), fb.get("times"), fr1.get("times")]))
	var fb2 := FirstBreak.for_answer(st["doc"], mats, JointStrength.with_motor(st["ctx"], st["inp"]["build"]), two)
	var arm2_t := float(two["arms"][0]["result"]["times"])
	# Item 8 fix: the standoff tie joins the first break as ONE figure, the weakest post over every tie. On two arms that is the BENDING tie across
	# the front arm roots, 966.09 N a post: 966.09 x 21.5 / 2 / 12.243 = 848.3 MPa, 276 / 848.3 = 0.3254x, below the twist tie's 0.4636x
	# (678 N a post), the body's 0.4636x and the arm's 0.52x.
	# 45 deg weave fix: the arm two-arm figure is 0.520 x (137.758 / 600) / r2 = 0.1425x, now below the bending tie's 0.3254 / r2 = 0.3885x: the arm goes first.
	out.append(TestResult.new("tied twist: two arms, the first break is the arm at %.3fx (hand 0.1425x), below the standoffs' bending tie (0.3885x)" % arm2_t,
		str(fb2.get("which", "")) == "arm" and absf(float(fb2["times"]) - arm2_t) < 1.0e-9 and absf(arm2_t - 0.1425) < 0.002, "%s %s %s" % [fb2.get("which"), fb2.get("name"), fb2.get("times")]))
	# The Tests tab: the twist row is rated (Fail, 0.12x) and names both bounds; the bending row is bending's own figure.
	var rows := FrameTestReport.collect(st["s"], PartsCatalog.load_default())
	var tw_rows := rows.filter(func(r): return str(r["id"]) == "body_twist")
	var bend := rows.filter(func(r): return str(r["id"]) == "body_bend")
	# 45 deg weave fix: the one-arm figures / r1 = 0.83806: 0.4277 -> 0.51, tied 1.3 -> 1.6, separate 0.19 -> 0.22.
	out.append(TestResult.new("tied twist: the Tests tab has one 'Body twisting' row, Fail, 'One arm hits first: Body across the front arm roots: 0.51 times: the standoff tie gives way at 0.51 times; tied 1.6 times; separate 0.22 times. Rule: ...'",
		tw_rows.size() == 1 and str(tw_rows[0]["result"]) == FrameTestReport.FAIL and bool(tw_rows[0].get("has_margin", false))
		and str(tw_rows[0]["value"]) == "One arm hits first: Body across the front arm roots: 0.51 times: the standoff tie gives way at 0.51 times; tied 1.6 times; separate 0.22 times. Rule: " + BodyPlates.CAPACITY_RULE,
		str(tw_rows.map(func(r): return [r["result"], r["value"]]))))
	# Clamped posts: two arms, middle cut: the bending tie gives way at 2 x 0.4658 = 0.9316x, above the separate 0.780x, so max(min(24.6, 0.9316), 0.78)
	# = 0.9316x, tied up to the tie's limit.
	# 45 deg weave fix: two-arm push x r2, so the middle's bending tie is 0.9316 / r2 = 1.112x: it now HOLDS and the middle reads tied (24.6 / r2 = 29x).
	# The worst bend is then the front arm roots, whose bending tie fails (0.3885x): separate 4.7x, tied 34.7x. Pass.
	out.append(TestResult.new("tied twist: the 'Body bending' row is bending's own figure (two arms, front arm roots, separate 4.7x as the tie fails; not the twist's)", bend.size() == 1 and str(bend[0]["title"]) == "Body bending"
		and str(bend[0]["result"]) == FrameTestReport.PASS and absf(float(bend[0]["margin"]) - 4.7) < 0.05 and str(bend[0]["value"]).contains("front arm roots: 4.7 times over (plates separate"), str(bend.map(func(r): return [r["result"], r["value"]]))))
	# ONE BOUND: a two-plate stack whose tie is not calculated (no standoffs drawn) and whose separate figure is below 1 is grey, not a Fail.
	var big := {"known": true, "reason": "", "upper": false, "centre": Vector2.ZERO, "points": [{"at": Vector2(-60, -60), "f": 400.0}, {"at": Vector2(60, -60), "f": 400.0}, {"at": Vector2(-60, 60), "f": 400.0}, {"at": Vector2(60, 60), "f": 400.0}]}
	var ob := BodyPlates.section(_doc([], true), _mats(), [0, 1], big, Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("one bound: tie not calculated and separate below 1x: not calculated, the separate limit named (%s)" % ob["reason"], str(ob["state"]) == BodyPlates.NOT_CALCULATED
		and float(ob["sep_times"]) < 1.0 and str(ob["reason"]).begins_with("not calculated: only the separate-plates limit is known"), "%s %s" % [ob["state"], ob["sep_times"]]))
	var ob_ok := BodyPlates.section(_doc([], true), _mats(), [0, 1], _four(), Vector2.ZERO, BodyPlates.ACROSS, "mid")
	out.append(TestResult.new("one bound: the same stack with a small push passes on its lower bound (ok, above 1x)", str(ob_ok["state"]) == BodyPlates.OK and float(ob_ok["times"]) >= 1.0, "%s %s" % [ob_ok["state"], ob_ok["times"]]))
	return out


# THE SLOT AND POCKET Kt, from the drawing.
#   slot 4 x 18 mm on the stock 5in top plate, full throttle: its long axis lies across the stress, so its round end (radius 2 mm, half its width)
#     is where the stress peaks: Kt = 1 + 2 sqrt(9 / 2) = 5.2426 (Inglis by tip radius; https://en.wikipedia.org/wiki/Stress_concentration).
#     The margin is S / (Kt x sigma_nominal): 52.1x (the old ellipse Kt 10 gave 27.3x).
#   pocket: the catalogue 5in's strap pocket, 22 x 3.5 mm with corners of the cutting bit's radius (1/16 in / 2 = 0.79375 mm), read from the
#     drawn arcs: across its length Kt = 1 + 2 sqrt(11 / 0.79375) = 8.445; across its width 1 + 2 sqrt(1.75 / 0.79375) = 3.970.
static func _slot_pocket_kt() -> Array:
	var out: Array = []
	var st := _stock()
	var mats: FrameMaterials = st["inp"]["materials"]
	var full := BodyPlates.for_answer(st["doc"], mats, PushCases.evaluate(PushCases.FULL, st["ctx"], st["arms"], PushCases.remembered()))
	var slot := {}
	for sp in full["spots"]:
		if str(sp["name"]).begins_with("4 x 18 mm slot"):
			slot = sp
	var s600 := float(slot.get("strength_mpa", 0.0))
	var want := s600 / (5.2426 * float(slot.get("nominal_mpa", NAN)))
	# Battery item 2a (2026-12-30): the 5" reference 4S 1500 is 23.5 mOhm, not 15, so full-throttle torque is 0.0937 N.m, not 0.0993 (x 0.944); slot margin 52.1 -> 55.2x.
	out.append(TestResult.new("slot: the stock 5in's 4 x 18 slot at full throttle: Kt 5.243 by its 2 mm end radius, margin S / (5.243 x nominal) = %.1fx (about 55x, not 27x)" % want,
		not slot.is_empty() and _near(float(slot["kt"]), 5.2426, 0.001) and _near(float(slot["times"]), want, 0.001) and absf(float(slot["times"]) - 55.2) < 0.5 and str(slot["formula"]).contains("rho = 2 mm"),
		"%s %s %s" % [slot.get("kt"), slot.get("times"), slot.get("formula")]))
	var cat := AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame)
	var pocket := {}
	for f in BodyPlates.features(cat):
		if str(f["kind"]) == BodyPlates.KIND_POCKET and str(f["name"]).begins_with("22 x 3.5 mm"):
			pocket = f
	out.append(TestResult.new("pocket: the catalogue 5in's 22 x 3.5 mm strap pocket, its corner radius read from the drawn arcs (0.794 mm, the bit's radius)", not pocket.is_empty()
		and _near(float(pocket["radius_mm"]), 0.79375, 0.01), str(pocket.get("radius_mm"))))
	if not pocket.is_empty():
		var ka := float(BodyPlates.spot_kt(cat, pocket, BodyPlates.ACROSS)["kt"])
		var kl := float(BodyPlates.spot_kt(cat, pocket, BodyPlates.ALONG)["kt"])
		out.append(TestResult.new("pocket: Kt 8.445 across its 22 mm length and 3.970 across its 3.5 mm width (1 + 2 sqrt(a / 0.79375))",
			_near(maxf(ka, kl), 8.445, 0.003) and _near(minf(ka, kl), 3.970, 0.003), "%s %s" % [ka, kl]))
	return out


# ONE CONTACT MODEL AND ONE TIE CHECK for both documents, from the heights each has. The stock 5in's drawing has heights (bottom plate 2 mm
# below the arms: plate first). The catalogue generator's document has none of its own (bottom plate level with the arms by its layout, the
# standoff length scaled from the arm), so what touches first, and the tie, are NOT CALCULATED there; give it real heights and the same code
# decides plate-first on it too.
static func _heights() -> Array:
	var out: Array = []
	var st := _stock()
	var mats: FrameMaterials = st["inp"]["materials"]
	var b := DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default())
	var cat := AirframeDocument.from_catalog_frame(b.frame)
	out.append(TestResult.new("heights: the drawn stock 5in has its own heights, the catalogue document's are generated", not BodyPlates.heights_assumed(st["doc"]) and BodyPlates.heights_assumed(cat), ""))
	var cat_arms := PushCases.plate_arms(cat, mats)
	var land := PushCases.evaluate(PushCases.LANDING, st["ctx"], cat_arms, PushCases.remembered())
	var res := BodyPlates.for_answer(cat, mats, land)
	out.append(TestResult.new("heights: catalogue landing: the body is not calculated (what touches first is not known) and the push says so",
		not bool(res["known"]) and str(res["reason"]) == BodyPlates.HEIGHTS_ASSUMED and str(land["case"]["touch_text"]).begins_with("Touches first: not known"), "%s | %s" % [res["reason"], land["case"]["touch_text"]]))
	var full := BodyPlates.for_answer(cat, mats, PushCases.evaluate(PushCases.FULL, st["ctx"], cat_arms, PushCases.remembered()))
	var mid := _sec_named(full, "Body across the middle")
	out.append(TestResult.new("heights: catalogue full throttle: the standoff tie is not calculated, so the separate figure alone (a lower bound) is used",
		str(mid.get("tie", {}).get("state", "")) == BodyPlates.TIE_NOT_CALCULATED and bool(mid.get("one_bound", false)), str(mid.get("tie", {}).get("text", ""))))
	# The same document given real heights: bottom plate 2 mm under the arms, nothing generated. The one contact model now says plate first.
	var real := AirframeDocument.from_dictionary(cat.to_dictionary())
	for p in real.plates:
		p.erase(AirframeDocument.PLATE_Z_ASSUMED)
		if str(p["role"]) == AirframeDocument.ROLE_BOTTOM:
			p["z_mm"] = -AirframeDocument.plate_thickness_mm(p)
	var real_arms := PushCases.plate_arms(real, mats)
	var land2 := PushCases.evaluate(PushCases.LANDING, st["ctx"], real_arms, PushCases.remembered())
	var res2 := BodyPlates.for_answer(real, mats, land2)
	out.append(TestResult.new("heights: the catalogue document with drawn heights (bottom plate a plate's thickness below the arms) lands plate first, body calculated",
		str(land2["case"]["touch"]) == PushCases.TOUCH_PLATE and bool(res2["known"]) and str(res2["touch"]) == BodyPlates.TOUCH_PLATE and _near(float(land2["case"]["body_gap_mm"]), AirframeDocument.plate_thickness_mm(real.plates[BodyPlates.body_indices(real)[0]]), 1.0e-6),
		"%s %s %s" % [land2["case"].get("touch"), res2["known"], res2["reason"]]))
	return out


# THE PLATE COLOUR is "over" exactly when its figure is below 1: one arm on the stock 5in puts the top plate's 3.2 mm hole at about 0.9x
# (over), full throttle leaves every plate far above 1 (not over).
static func _rings_over() -> Array:
	var out: Array = []
	var st := _stock()
	var mats: FrameMaterials = st["inp"]["materials"]
	var one := BodyPlates.for_answer(st["doc"], mats, PushCases.evaluate(PushCases.ONE_ARM, st["ctx"], st["arms"], PushCases.remembered()))
	var full := BodyPlates.for_answer(st["doc"], mats, PushCases.evaluate(PushCases.FULL, st["ctx"], st["arms"], PushCases.remembered()))
	var over_one := 0
	var under_one := 0
	for k in one["plates"]:
		var e: Dictionary = one["plates"][k]
		if str(e["state"]) == BodyPlates.OK and float(e["times"]) < 1.0:
			under_one += 1
			over_one += 1 if BodyRings.is_over(e) else 0
	out.append(TestResult.new("rings over: one arm, every body plate under 1x is drawn over the limit (%d of %d)" % [over_one, under_one], under_one >= 1 and over_one == under_one, ""))
	out.append(TestResult.new("rings over: full throttle, no body plate is drawn over", (full["plates"] as Dictionary).values().all(func(e): return not BodyRings.is_over(e)), ""))
	var spot_over := (one["spots"] as Array).filter(func(sp): return str(sp["state"]) == BodyPlates.OK and float(sp["times"]) < 1.0)
	out.append(TestResult.new("rings over: one arm, every weak spot under 1x has an over ring", not spot_over.is_empty() and spot_over.all(func(sp): return BodyRings.spot_is_over(sp)), str(spot_over.size())))
	return out


# ---------------------------------------------------------------------------------------------------------------------------------------
# IN-PLANE CRASH LOADS (nose hit): the push acts in the plates' own plane. Stock 5in, f = (0, +291) N at each of the two front motor ends (582 N).
# Across-the-middle cut, hand-worked from the DRAWN strips (BodyPlates.strip_intervals, thickness t each), the cut line along x through the centre:
#   A = sum t w;  y_bar = sum t w y_m / A;  I = sum t (w^3 / 12 + w (y_m - y_bar)^2);  c = the farthest strip edge from y_bar
#   N = 582 N pressing (both pushes point at the cut from the front side);  M = sum (x_i - x_bar) f_y about the strip centroid, less half the whole
#   push's moment about the centre (the turning inertia, as `cut_moments`); sigma = N / A + |M| c / I; times = strength / sigma (the lower of the pulling
#   and the compression strength where sourced). The numbers are worked in the test from the drawing's strips and also pinned (see `want_*`).
#   Standoffs: all 582 N shared by the n drawn standoffs, each a post clamped both ends (M = F L / 2): each = 582 / n.
# MUTATIONS (planted, each must fail a named test): I1 drop the M term -> "sigma = N/A + M c/I"; I2 y not from the centroid -> same;
#   I3 standoff share x0.5 -> "standoff each = 582 / n".
static func _in_plane() -> Array:
	var out: Array = []
	var st := _stock()
	var mats: FrameMaterials = st["inp"]["materials"]
	var doc: AirframeDocument = st["doc"]
	var base := PushCases.evaluate(PushCases.HOVER, st["ctx"], st["arms"], PushCases.remembered())
	var tips: Array = []
	for row in base["arms"]:
		for t in row["arm"].get("tips", []):
			tips.append(t)
	var sum := Vector2.ZERO
	for t in tips:
		sum += t
	var centre: Vector2 = sum / float(tips.size())
	tips.sort_custom(func(a, b): return a.y < b.y)
	var front: Array = [tips[0], tips[1]]
	var f := 291.0
	var ans := base.duplicate(true)
	ans["case"] = {"known": true, "id": "crash_nose", "direction": PushCases.SIDE, "label": "nose crash",
		"inplane_points": [{"at": front[0], "f": Vector2(0, f)}, {"at": front[1], "f": Vector2(0, f)}]}
	var res := BodyPlates.for_answer(doc, mats, ans)
	var mid := _sec_named(res, "Body across the middle")
	out.append(TestResult.new("in plane: the nose crash is worked out (known, no longer 'not modelled')", bool(res["known"]) and not mid.is_empty() and str(mid["state"]) == BodyPlates.OK, str(res.get("reason", ""))))
	if mid.is_empty() or str(mid["state"]) != BodyPlates.OK:
		return out
	var hand := _hand_across(doc, centre, [[front[0], Vector2(0, f)], [front[1], Vector2(0, f)]])
	var a_mm2: float = hand["a"]
	var i_mm4: float = hand["i"]
	var c_mm: float = hand["c"]
	var n_n: float = absf(float(hand["n"]))
	var m_nmm: float = absf(float(hand["m"]))
	var sigma: float = hand["sigma"]
	var plate_i: int = int(mid["decided_plate"])
	var strength: float = float(BodyPlates._plate_entry(mid, plate_i)["strength_mpa"])
	var want_times := strength / sigma
	out.append(TestResult.new("in plane: the push is 582 N pressing across the cut", _near(absf(float(mid["n_n"])), 582.0, 1.0e-9) and float(mid["n_n"]) < 0.0, str(mid.get("n_n"))))
	out.append(TestResult.new("in plane: A, I, c are the drawn strips' (A %.3f mm2, I %.3f mm4, c %.3f mm)" % [a_mm2, i_mm4, c_mm],
		_near(float(mid["a_mm2"]), a_mm2, 1.0e-6) and _near(float(mid["i_mm4"]), i_mm4, 1.0e-6) and _near(float(mid["c_mm"]), c_mm, 1.0e-6), "%s %s %s" % [mid.get("a_mm2"), mid.get("i_mm4"), mid.get("c_mm")]))
	out.append(TestResult.new("in plane: sigma = N/A + M c/I = %.4f MPa (N/A %.4f, M %.2f N.mm)" % [sigma, n_n / a_mm2, m_nmm],
		_near(float(mid["sigma_inplane_mpa"]), sigma, 1.0e-6), "%s vs %s" % [mid.get("sigma_inplane_mpa"), sigma]))
	# ONE FRONT END HIT: 291 N at the left front end only; the push is off the middle, so M is real (the two-ends case above has M about 0 by symmetry).
	var one := ans.duplicate(true)
	one["case"]["inplane_points"] = [{"at": front[0], "f": Vector2(0, f)}]
	var m1 := _sec_named(BodyPlates.for_answer(doc, mats, one), "Body across the middle")
	var h1 := _hand_across(doc, centre, [[front[0], Vector2(0, f)]])
	out.append(TestResult.new("in plane: one front end, sigma = N/A + M c/I = %.4f MPa with M = %.1f N.mm (a real moment, not 0)" % [float(h1["sigma"]), absf(float(h1["m"]))],
		absf(float(h1["m"])) > 1000.0 and not m1.is_empty() and _near(float(m1["sigma_inplane_mpa"]), float(h1["sigma"]), 1.0e-6) and _near(float(m1["m_nm"]) * 1000.0, absf(float(h1["m"])), 1.0e-6)
		and float(h1["sigma"]) > absf(float(h1["n"])) / float(h1["a"]) * 1.01, "%s vs %s" % [m1.get("sigma_inplane_mpa"), h1]))
	out.append(TestResult.new("in plane: times = strength / sigma = %.4f" % want_times, _near(float(mid["times"]), want_times, 1.0e-6), "%s vs %s" % [mid["times"], want_times]))
	out.append(TestResult.new("in plane: tagged ESTIMATE and says 'in its own plane'", str(mid["tag"]) == SourceTag.ESTIMATE and str(mid["model_text"]).contains("in its own plane") and str(mid["model_text"]).contains("move together"), str(mid["tag"])))
	out.append(TestResult.new("in plane: the weakest place carries a figure", not BodyPlates.weakest(res).is_empty(), ""))
	# A pure side push without in-plane points stays grey.
	var grey := ans.duplicate(true)
	(grey["case"] as Dictionary).erase("inplane_points")
	var gl := BodyPlates.loads_of(grey)
	out.append(TestResult.new("in plane: a side push without inplane_points is still SIDE_NOT_MODELLED", not bool(gl["known"]) and str(gl["reason"]) == BodyPlates.SIDE_NOT_MODELLED, str(gl["reason"])))
	# Doubling f halves times.
	var dbl := ans.duplicate(true)
	dbl["case"]["inplane_points"] = [{"at": front[0], "f": Vector2(0, 2.0 * f)}, {"at": front[1], "f": Vector2(0, 2.0 * f)}]
	var mid2 := _sec_named(BodyPlates.for_answer(doc, mats, dbl), "Body across the middle")
	out.append(TestResult.new("in plane: doubling the push halves the times", not mid2.is_empty() and _near(float(mid2["times"]), float(mid["times"]) * 0.5, 1.0e-6), "%s vs %s" % [mid2.get("times"), mid["times"]]))
	# Standoffs.
	var n_posts := FrameHardware.standoffs(doc).size()
	var tie := BodyPlates.standoff_tie(res)
	out.append(TestResult.new("in plane: the standoff tie is worked out (%d standoffs)" % n_posts, n_posts > 0 and not tie.is_empty() and str(tie["tie"]["text"]).contains("UPPER BOUND"), str(tie)))
	if not tie.is_empty():
		out.append(TestResult.new("in plane: standoff each = 582 / n = %.3f N" % (582.0 / float(maxi(n_posts, 1))), _near(float(tie["each_n"]), 582.0 / float(n_posts), 1.0e-9) and (tie["posts"] as Array).size() == n_posts, str(tie.get("each_n"))))
	var hw := HardwareStrength.for_answer(doc, mats, ans, res)
	var bend := {}
	for chk in hw["checks"]:
		if str(chk["id"]) == HardwareStrength.ID_BEND:
			bend = chk
	out.append(TestResult.new("in plane: the Hardware standoff bending row is calculated, %.3f N each (= 582 / %d)" % [582.0 / float(maxi(n_posts, 1)), n_posts],
		not bend.is_empty() and str(bend.get("state", "")) != "not_calculated" and is_finite(float(bend.get("times", NAN))) and str(bend.get("source", bend.get("reason", ""))) != "" and str(bend.get("label", "")) != "", str(bend)))
	out.append_array(_in_plane_offset())
	return out


# A plate OFF the centre line (x from -10 to 30 mm, 80 mm deep in y, 2 mm thick), so the strip centroid is not the origin: one 291 N push (0, +291) at the
# front-left motor end (-60, -60), the aircraft centre at the origin, across cut y = 0 along x:
#   A = 2 x 40 = 80 mm2;  x_bar = 10;  I = t w^3 / 12 = 2 x 40^3 / 12 = 10,666.67 mm4;  c = 20 mm;  N = 291 N pressing
#   M about the strip centroid (10, 0) = (-60 - 10) x 291 = -20,370 N.mm; the whole push's moment about the centre = -60 x 291 = -17,460; half of it, -8,730, is
#   the turning inertia's, so M = -20,370 + 8,730 = -11,640 N.mm.  sigma = 291 / 80 + 11,640 x 20 / 10,666.67 = 3.6375 + 21.825 = 25.4625 MPa.
static func _in_plane_offset() -> Array:
	var out: Array = []
	var doc := _doc([], false, PackedVector2Array([Vector2(-10, -40), Vector2(30, -40), Vector2(30, 40), Vector2(-10, 40)]))
	var loads := {"known": true, "reason": "", "upper": false, "inplane": true, "centre": Vector2.ZERO,
		"points": [{"at": Vector2(-60, -60), "f": 291.0, "fv": Vector2(0, 291)}]}
	var sec := BodyPlates.section(doc, _mats(), BodyPlates.body_indices(doc), loads, Vector2.ZERO, BodyPlates.ACROSS, "x")
	out.append(TestResult.new("in plane, off-centre plate: A 80, I 10,666.67, c 20 (y from the area centroid, not the origin)", str(sec["state"]) == BodyPlates.OK and _near(float(sec["a_mm2"]), 80.0, 1.0e-9)
		and _near(float(sec["i_mm4"]), 10666.6667, 1.0e-7) and _near(float(sec["c_mm"]), 20.0, 1.0e-9), "%s %s %s" % [sec.get("a_mm2"), sec.get("i_mm4"), sec.get("c_mm")]))
	out.append(TestResult.new("in plane, off-centre plate: M = 11,640 N.mm, sigma = 291 / 80 + M c / I = 25.4625 MPa", _near(float(sec["m_nm"]) * 1000.0, 11640.0, 1.0e-9)
		and _near(float(sec["sigma_inplane_mpa"]), 25.4625, 1.0e-6), "%s %s" % [float(sec["m_nm"]) * 1000.0, sec.get("sigma_inplane_mpa")]))
	return out


## Hand-worked across-the-middle cut (line along x through `centre`) of in-plane pushes `pts` [[at, f Vector2]]: both sides tried, the worse kept. {a, i, c, n, m (N.mm), sigma}.
static func _hand_across(doc: AirframeDocument, centre: Vector2, pts: Array) -> Dictionary:
	var u := Vector2(1, 0)
	var a_mm2 := 0.0
	var sy := 0.0
	var strips: Array = []
	for idx in BodyPlates.body_indices(doc):
		var plate: Dictionary = doc.plates[int(idx)]
		var t := AirframeDocument.plate_thickness_mm(plate)
		for sg in BodyPlates.strip_intervals(plate, centre, u):
			var w: float = float(sg[1]) - float(sg[0])
			a_mm2 += t * w
			sy += t * w * 0.5 * (float(sg[0]) + float(sg[1]))
			strips.append([t, float(sg[0]), float(sg[1])])
	var ybar := sy / a_mm2
	var i_mm4 := 0.0
	var c_mm := 0.0
	for sp in strips:
		var w2: float = float(sp[2]) - float(sp[1])
		var ym: float = 0.5 * (float(sp[1]) + float(sp[2])) - ybar
		i_mm4 += float(sp[0]) * (w2 * w2 * w2 / 12.0 + w2 * ym * ym)
		c_mm = maxf(c_mm, maxf(absf(float(sp[1]) - ybar), absf(float(sp[2]) - ybar)))
	var xbar := centre.x + ybar
	var mg := 0.0
	for pt in pts:
		mg += (pt[0].x - centre.x) * pt[1].y - (pt[0].y - centre.y) * pt[1].x
	var best := {"sigma": -1.0}
	for side in [-1.0, 1.0]:
		var n_n := 0.0
		var m := -0.5 * mg
		for pt in pts:
			if (pt[0].y - centre.y) * side <= 0.0:
				continue
			n_n += pt[1].y * side
			m += (pt[0].x - xbar) * pt[1].y - (pt[0].y - centre.y) * pt[1].x
		var sg2 := absf(n_n) / a_mm2 + absf(m) * c_mm / i_mm4
		if sg2 > float(best["sigma"]):
			best = {"a": a_mm2, "i": i_mm4, "c": c_mm, "n": n_n, "m": m, "sigma": sg2}
	return best
