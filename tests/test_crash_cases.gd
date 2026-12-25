class_name TestCrashCases
extends RefCounted
## Crashes (frame work item 9): one test per case, against figures worked by hand from the model's formula, on the stock 5in (the shipped
## drawing, FittedFrame.arm_document). Each check was shown to fail with a planted error (see the commit message).
##
## The hand numbers for the stock 5in (the stiffnesses are the arm's own, read once, and the formula is written out here, not called):
##   m = 0.50748 kg (the build), k_s = 912 201 N/m (sideways tip stiffness), k_a = 75 717 752 N/m (E t / integral(ds / b)), every arm at 45 deg.
##   THE CRUSH DISTANCE (default, derived): d = 0.410 kg x (3.5 m/s)^2 / 230.4 N = 21.799 mm (DJI Avata, arXiv 2602.05922 Tables I and II).
##   Nose hit at 5 m/s: the two front prop discs reach 67.3 mm ahead of the body and touch first.
##     DECIDED: F = m v^2 / d = 0.50748 x 25 / 0.021799 = 582.0 N in all; the two front arms alike, 291.0 N each along the hit:
##     bending part x sin 45 = 205.8 N, along the arm x cos 45 = 205.8 N.
##     UPPER BOUND (caps the push; 6763 N is above 582 N, so not applied here): k45 = 1 / (0.5 / k_a + 0.5 / k_s) = 1 802 683 N/m, K = 2 k45, v sqrt(K m) = 6763.2 N.
##   Side hit (moving right) at 5 m/s: the two right prop discs touch first (116.3 mm ahead of the body); the same 582.0 N, 205.8 N an arm.
##   THE CAP (item 9c): F = min(m v^2 / d, v sqrt(K m)). Stock X8: m = 28.53949 kg, tube k_s = 46 902.76 N/m, no along-tube stiffness
##     (taken rigid that way), so at 45 deg k45 = k_s / sin^2 45 = 2 k_s; nose: two front arms touch, K = 4 k_s = 187 611.0 N/m.
##     5 m/s: m v^2 / d = 28.53949 x 25 / 0.021799 = 32 730.2 N; v sqrt(K m) = 5 x sqrt(187 611.0 x 28.53949) = 11 569.7 N: CAPPED, 11 569.7 N,
##       4 090.5 N bending each front arm (11 569.7 / 2 x sin 45).
##     20 m/s: m v^2 / d = 523 683 N; v sqrt(K m) = 46 278.8 N: CAPPED, 46 278.8 N.
##     Stock 5in at 5 m/s: 582.0 N < 6763.2 N: not capped.
##   Doubling the speed QUADRUPLES every horizontal force exactly (F = m v^2 / d); a landing follows F = m g + sqrt((m g)^2 + k m v^2).

const G := 9.80665


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("crash cases: " + name, ok, detail)


static func _close(a: float, b: float, rel: float = 1.0e-6) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b)) + 1.0e-12


static var _fx := {}


## The stock 5in: build, drawing, context, arm models (built once).
static func _five() -> Dictionary:
	if _fx.is_empty():
		var b := DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default())
		var mats := FrameMaterials.load_default()
		var doc := FittedFrame.arm_document(b.frame)
		_fx = {"build": b, "mats": mats, "doc": doc, "ctx": CrashCases.context(b), "arms": PushCases.plate_arms(doc, mats)}
	return _fx


static func _pushed_force(answer: Dictionary) -> float:
	for row in answer["arms"]:
		if bool(row.get("pushed", true)) and float(row["force_n"]) > 0.0:
			return float(row["force_n"])
	return 0.0


static func _pushed_names(answer: Dictionary) -> String:
	for row in answer["arms"]:
		if bool(row.get("pushed", true)) and float(row["force_n"]) > 0.0:
			return CrashReport.arms_label(row["arm"])
	return ""


static func run() -> Array:
	var out: Array = []
	for t in [_nose_hand(), _side_hand(), _doubling_horizontal(), _doubling_landing(), _landing_is_arms_tab(), _no_stiffness_grey(),
			_into_the_hit_grey(), _fail_and_replace(), _order(), _load_path(), _arm_agrees(), _motor_screws_full_push(), _strap_grey(),
			_plate_first_no_decel(), _cage(), _body_first(), _body_first_capped(), _never_clamped(), _prop_hit_hand(), _first_agrees_landing(), _spring_30(),
			_upper_bound_not_deciding(), _crush_default_derived(), _crush_user(), _crush_past_bound_caps(), _x8_capped(5.0, 11569.705), _x8_capped(20.0, 46278.820), _five_not_capped(), _nose_order_20(), _tie_replace(), _x8_replace(), _tube_mass_tag_weakest()]:
		out.append(t)
	return out


static func _nose_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var d_m := 0.410 * 3.5 * 3.5 / 230.4
	var total := m * 25.0 / d_m
	var bend := total / 2.0 * sqrt(0.5)
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var rec: Dictionary = ans["case"]
	var ok := _close(float(rec["total_n"]), total) and _close(total, 582.00, 1.0e-4) and _close(_pushed_force(ans), bend) and _close(bend, 205.767, 1.0e-4) \
		and _close(float((rec["axial"] as Array).max()), bend, 1.0e-6) and _pushed_names(ans).contains("front") and not _pushed_names(ans).contains("back") \
		and str(rec["touch"]) == CrashCases.TOUCH_ARMS and str(rec["touch_text"]).contains("prop discs, 2 of them") and _close(float(rec["crush_mm"]), 21.799045, 1.0e-6) \
		and _close(float(rec["slowing_mps2"]), 25.0 / d_m, 1.0e-9)
	return _r("nose hit, 5in, 5 m/s, default crush 21.8 mm: 582.0 N in all through the two front arms, 205.8 N bending each (hand: m v^2 / d)", ok,
		"%s %s %s %s" % [rec.get("total_n"), _pushed_force(ans), _pushed_names(ans), rec.get("touch_text")])


## The rigid-contact figure is still worked out and shown, as the upper bound, and decides nothing: every arm row reads the decided force.
static func _upper_bound_not_deciding() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var model: Dictionary = f["arms"][0]
	var k45 := 1.0 / (0.5 / CrashCases.axial_stiffness(model) + 0.5 / float(model["k_side"]))
	var upper := 5.0 * sqrt(2.0 * k45 * m)
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var rec: Dictionary = ans["case"]
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var arm_force := NAN
	for r in rep["rows"]:
		if str(r["id"]).begins_with("arm:"):
			arm_force = float(r["force_n"])
	var labelled := false
	for i in rec["inputs"]:
		labelled = labelled or (str(i["label"]).contains(CrashCases.UPPER_LABEL) and str(i["source"]).contains("can never pass it") and _close(float(i["value"]), upper, 1.0e-6))
	var ok := _close(float(rec["upper_bound_n"]), upper, 1.0e-6) and _close(upper, 5658.53, 1.0e-4) and labelled and _close(arm_force, float(rec["total_n"]) / 2.0 * sqrt(0.5), 1.0e-6)
	return _r("nose hit, 5 m/s: the rigid-contact 5658.5 N (item 22: 6763.2 x sqrt(49/70), the 45-deg arm stiffness) is kept as the labelled upper bound ('if nothing gives but the arm'), above the 582 N push so not applied", ok,
		"%s %s %s" % [rec.get("upper_bound_n"), arm_force, rec.get("total_n")])


## The default crush distance is the Avata measurement turned round: put the Avata itself through F = m v^2 / d and its 230.4 N comes back.
static func _crush_default_derived() -> TestResult:
	var d := CrashCases.default_crush_mm()
	var back := CrashCases.crush_force(0.410, 3.5, d)
	var note := CrashCases.CRUSH_NOTE
	var ok := _close(d, 21.799045, 1.0e-6) and _close(back, 230.4, 1.0e-12) and note.contains("derived from a ducted DJI Avata, not a bare carbon frame") \
		and note.contains("2602.05922") and CrashCases.CRUSH_SOURCE == "https://arxiv.org/html/2602.05922v1"
	return _r("the default crush 21.8 mm = 0.410 kg x 3.5^2 / 230.4 N, and labelled as derived from a ducted DJI Avata", ok, "%s %s" % [d, back])


## The user's crush distance decides: half the crush, twice the push; 0 or less is not calculated, never clamped to something.
static func _crush_user() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var a10 := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0, "front", 10.0)
	var a5 := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0, "front", 5.0)
	var a0 := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0, "front", 0.0)
	var p0 := CrashCases.evaluate(CrashCases.PROP_HIT, f["ctx"], f["arms"], f["doc"], 5.0, "front", -3.0)
	var yours := false
	for i in a10["case"]["inputs"]:
		yours = yours or (str(i["label"]) == "Crush distance" and str(i["source"]) == "your input" and float(i["value"]) == 10.0)
	var ok := _close(float(a10["case"]["total_n"]), m * 25.0 / 0.010, 1.0e-9) and _close(float(a5["case"]["total_n"]), 2.0 * float(a10["case"]["total_n"]), 1.0e-9) \
		and yours and not bool(a0["case"]["known"]) and str(a0["case"]["reason"]) == CrashCases.NO_CRUSH and str(p0["case"]["reason"]) == CrashCases.NO_CRUSH
	return _r("a crush the user sets decides (10 mm: %.1f N; 5 mm twice that); 0 mm or less is not calculated" % (m * 25.0 / 0.010), ok,
		"%s %s %s" % [a10["case"]["total_n"], a5["case"]["total_n"], a0["case"]["reason"]])


## A crush shorter than the arm's own bend: the push is capped at the rigid bound (the arm alone stops it within d); the user's d is kept.
static func _crush_past_bound_caps() -> TestResult:
	var f := _five()
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0, "front", 0.5)
	var rec: Dictionary = ans["case"]
	var said := false
	for w in rec["warnings"]:
		said = said or str(w).contains(CrashCases.CAPPED)
	var ok := said and bool(rec["capped"]) and _close(float(rec["total_n"]), 5658.53, 1.0e-4) and _close(float(rec["uncapped_n"]), float(f["ctx"]["mass_kg"]) * 25.0 / 0.0005, 1.0e-9) \
		and float(rec["crush_mm"]) == 0.5 and CrashView.force_text(rec).contains(CrashCases.CAPPED)
	var quiet: Dictionary = CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)["case"]
	for w in quiet["warnings"]:
		ok = ok and not str(w).contains(CrashCases.CAPPED)
	return _r("a 0.5 mm crush: m v^2 / d would be 25374 N, capped at the 5659 N bound (item 22: 45-deg stiffness) and said; the 0.5 mm is kept as entered", ok and not bool(quiet["capped"]), str(rec["warnings"]))


static func _x8() -> Dictionary:
	var b := DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var mats := FrameMaterials.load_default()
	var doc := FittedFrame.arm_document(b.frame)
	var count := MotorLayout.geometry_from_specs(b.frame.get("specs", {})).count
	return {"doc": doc, "ctx": CrashCases.context(b), "arms": PushCases.tube_arm(b.frame, mats, VibrationModel.tube_tip_mass_kg(b), count)}


## The X8 nose hit on the default d: m v^2 / d passes the rigid bound, so the bound decides (hand figures in the header).
static func _x8_capped(v: float, hand: float) -> TestResult:
	var x := _x8()
	var m := float(x["ctx"]["mass_kg"])
	var k_s := float((x["arms"][0] as Dictionary)["k_side"])
	var bound := v * sqrt(4.0 * k_s * m)
	var unc := m * v * v / (0.410 * 3.5 * 3.5 / 230.4)
	var ans := CrashCases.evaluate(CrashCases.NOSE, x["ctx"], x["arms"], x["doc"], v)
	var rec: Dictionary = ans["case"]
	var ok := _close(m, 28.5394870, 1.0e-6) and _close(k_s, 46902.760, 1.0e-6) and _close(bound, hand, 1.0e-6) and _close(float(rec["total_n"]), bound, 1.0e-6) \
		and _close(float(rec["uncapped_n"]), unc, 1.0e-9) and bool(rec["capped"]) and float(rec["total_n"]) <= float(rec["upper_bound_n"]) * (1.0 + 1.0e-12) \
		and _close(_pushed_force(ans), bound / 2.0 * sqrt(0.5), 1.0e-6) and CrashView.force_text(rec).contains("capped: the arm alone stops it within d")
	return _r("X8 nose hit at %s m/s, default d: m v^2 / d = %.0f N capped to the arm's bound %.1f N, row says 'capped'" % [str(v), unc, hand], ok,
		"%s %s %s %s" % [rec.get("total_n"), rec.get("uncapped_n"), rec.get("upper_bound_n"), CrashView.force_text(rec)])


## The stock 5in at 5 m/s: 582.0 N, below its bound, uncapped, for the nose and the prop hit.
static func _five_not_capped() -> TestResult:
	var f := _five()
	var nose: Dictionary = CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)["case"]
	var prop: Dictionary = CrashCases.evaluate(CrashCases.PROP_HIT, f["ctx"], f["arms"], f["doc"], 5.0)["case"]
	var ok := _close(float(nose["total_n"]), 582.00, 1.0e-4) and not bool(nose["capped"]) and _close(float(prop["total_n"]), 582.00, 1.0e-4) and not bool(prop["capped"]) \
		and not CrashView.force_text(nose).contains(CrashCases.CAPPED)
	return _r("5in at 5 m/s: 582.0 N, under the 6763 N (nose) and 3402 N (prop) bounds, not capped", ok, "%s %s" % [nose["total_n"], prop["total_n"]])


static func _side_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var total := m * 25.0 / (0.410 * 3.5 * 3.5 / 230.4)
	var ans := CrashCases.evaluate(CrashCases.SIDE_HIT, f["ctx"], f["arms"], f["doc"], 5.0)
	var rec: Dictionary = ans["case"]
	var names := _pushed_names(ans)
	var ok := _close(float(rec["total_n"]), total, 1.0e-6) and _close(total, 582.00, 1.0e-4) and _close(_pushed_force(ans), total / 2.0 * sqrt(0.5), 1.0e-6) \
		and names == "front right and back right arms" and str(rec["touch_text"]).contains("116.3 mm ahead")
	return _r("side hit, 5in, 5 m/s: the two right arms touch first (116.3 mm ahead of the body), 582.0 N in all, 205.8 N bending each", ok,
		"%s %s %s" % [rec.get("total_n"), names, rec.get("touch_text")])


static func _doubling_horizontal() -> TestResult:
	var f := _five()
	var ok := true
	var detail := ""
	for id in CrashCases.HORIZONTAL:
		var a5 := CrashCases.evaluate(id, f["ctx"], f["arms"], f["doc"], 5.0)
		var a10 := CrashCases.evaluate(id, f["ctx"], f["arms"], f["doc"], 10.0)
		var r := _pushed_force(a10) / _pushed_force(a5)
		ok = ok and _close(r, 4.0, 1.0e-9) and _close(float(a10["case"]["total_n"]), 4.0 * float(a5["case"]["total_n"]), 1.0e-9) \
			and _close(float(a10["case"]["upper_bound_n"]), 2.0 * float(a5["case"]["upper_bound_n"]), 1.0e-9)
		detail += "%s %.12f; " % [id, r]
	return _r("doubling the speed QUADRUPLES every horizontal hit's force (m v^2 / d; nose, side, prop); the rigid bound only doubles", ok, detail)


static func _doubling_landing() -> TestResult:
	# One arm lands first on the catalogue document (generated heights: the arm tip is what lands), F = m g + sqrt((m g)^2 + k m v^2).
	var f := _five()
	var doc := AirframeDocument.from_catalog_frame((f["build"] as Build).frame)
	var arms := PushCases.plate_arms(doc, f["mats"])
	var m := float(f["ctx"]["mass_kg"])
	var k := float(arms[0]["k_up"])
	var hand := func(v: float) -> float: return m * G + sqrt(pow(m * G, 2.0) + k * m * v * v)
	var f5 := _pushed_force(CrashCases.evaluate(PushCases.ONE_ARM, f["ctx"], arms, doc, 5.0))
	var f10 := _pushed_force(CrashCases.evaluate(PushCases.ONE_ARM, f["ctx"], arms, doc, 10.0))
	var ok := _close(f5, hand.call(5.0), 1.0e-9) and _close(f10, hand.call(10.0), 1.0e-9) and f10 / f5 < 2.0 and f10 / f5 > 1.9
	return _r("a landing at double the speed follows m g + sqrt((m g)^2 + k m v^2): %.1f N at 5 m/s, %.1f N at 10 m/s (not quite twice)" % [f5, f10], ok, "%s %s" % [f5, f10])


static func _landing_is_arms_tab() -> TestResult:
	var f := _five()
	var doc := AirframeDocument.from_catalog_frame((f["build"] as Build).frame)
	var arms := PushCases.plate_arms(doc, f["mats"])
	var ok := true
	for v in [3.0, 7.0]:
		var inputs := PushCases.default_inputs()
		inputs["drop_cm"] = v * v / (2.0 * G) * 100.0
		var tab := PushCases.evaluate(PushCases.LANDING, f["ctx"], arms, inputs)
		var crash := CrashCases.evaluate(PushCases.LANDING, f["ctx"], arms, doc, v)
		ok = ok and _close(_pushed_force(tab), _pushed_force(crash), 1.0e-12) and _close(CrashCases.drop_cm_of(v), v * v / (2.0 * G) * 100.0, 1.0e-12)
	return _r("a flat landing at v is the Arms tab's flat landing from h = v^2 / 2g", ok)


static func _no_stiffness_grey() -> TestResult:
	var f := _five()
	var soft: Dictionary = (f["arms"][0] as Dictionary).duplicate()
	soft["k_side"] = 0.0
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], [soft], f["doc"], 5.0)
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var rec: Dictionary = ans["case"]
	var ok := not bool(rec["known"]) and str(rec["reason"]) == CrashCases.NO_STIFFNESS and (rep["rows"] as Array).is_empty() and (rep["replace"] as Array).is_empty() \
		and float(CrashCases.spring_along(0.0, 1.0e6, Vector2(0.7071, -0.7071), Vector2(0, -1))["k"]) == 0.0
	return _r("an arm with no stiffness gives no force: 'not calculated', no row, nothing to replace", ok, str(rec["reason"]))


static func _into_the_hit_grey() -> TestResult:
	# An arm pointing straight into the hit with no along-arm stiffness has no spring along d: 0, never a rigid infinite push.
	var k0 := float(CrashCases.spring_along(1.0e6, 0.0, Vector2(0, -1), Vector2(0, -1))["k"])
	var k45 := float(CrashCases.spring_along(1.0e6, 0.0, Vector2(0.70710678, -0.70710678), Vector2(0, -1))["k"])
	return _r("an arm pointing into the hit with no along-arm stiffness is not calculated (k 0); at 45 deg it is k_s / sin^2", k0 == 0.0 and _close(k45, 2.0e6, 1.0e-6), "%s %s" % [k0, k45])


static func _fail_and_replace() -> TestResult:
	# At 5 m/s with the default crush nothing breaks (the front arms, at the slot 4 mm beyond the grip, are 1.142 times over, as pinned in tests/test_care.gd case 3); at 20 m/s (16 x the push, 9312 N) the front arms do.
	var f := _five()
	var rep5 := CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0))
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 20.0))
	var first: Dictionary = rep["rows"][0]
	var rp: Array = rep["replace"]
	var ok := str(rep5["rows"][0]["verdict"]) == CrashReport.PASS and (rep5["replace"] as Array).is_empty() \
		and str(first["verdict"]) == CrashReport.FAIL and float(first["times"]) < 1.0 and rp.size() == 1 and str(rp[0]["part"]) == "arm plate" and int(rp[0]["count"]) == 2 \
		and is_finite(float(rp[0]["spares_mass_g"])) and str(rp[0]["spares_tag"]) == SourceTag.DERIVED
	var pass_row := {}
	for r in rep["rows"]:
		if str(r["state"]) == "ok" and float(r["times"]) >= 1.0:
			pass_row = r
	ok = ok and not pass_row.is_empty() and str(pass_row["verdict"]) == CrashReport.PASS
	return _r("nose hit, 5in: 5 m/s breaks nothing (first %s x); 20 m/s is a Fail below 1x, replace 2 arm plates, spare mass derived" % PushCases.times_number(float(rep5["rows"][0]["times"])), ok,
		"%s %s %s" % [rep5["rows"][0], first, rp])


## The order parts fail in on the 5in nose hit, before (rigid contact) and after (crush): the same parts in the same order, since every
## load scales with the one push; only the push and so the figures changed. At 20 m/s: arm compression with bending first, then bending.
static func _nose_order_20() -> TestResult:
	var f := _five()
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 20.0))
	var rows: Array = rep["rows"]
	# 45 deg weave fix: the arm's bending is rated at the 45-deg 137.758 MPa (maker gives no weave, worse direction), so bending (0.071x) now goes
	# before compression with bending (0.27x, its compression figure has no 45-deg record and is unchanged); only the first row is the break.
	var ok := rows.size() > 3 and str(rows[0]["id"]).begins_with("arm:") and str(rows[1]["id"]).begins_with("comp:") and bool(rows[0]["breaks"]) and not bool(rows[1]["breaks"])
	return _r("nose hit, 5in, 20 m/s: bending breaks first, then compression with bending; the rest after", ok, "%s %s / %s %s" % [rows[0]["id"], rows[0]["times"], rows[1]["id"], rows[1]["times"]])


## PLANTED-ERROR GUARD for the replace list: two DIFFERENT parts tied for first both appear; two checks on the same part are one line.
static func _tie_replace() -> TestResult:
	var arm := CrashReport._row("arm:0", "front arms", "arm", 2, 0.5, SourceTag.DERIVED, "")
	arm["replace_name"] = "arm plate"
	var comp := CrashReport._row("comp:0", "front arms, along their length", "arm", 2, 0.5005, SourceTag.ESTIMATE, "")
	comp["replace_name"] = "arm plate"
	var screws := CrashReport._row("joint:m0", "front left motor screws", "joint", 1, 0.501, SourceTag.ESTIMATE, "")
	screws["replace_name"] = "4 x M3 screws"
	screws["replace_count"] = 4
	var far := CrashReport._row("body:x", "body across", "body", 1, 3.0, SourceTag.DERIVED, "")
	var out := {"rows": CrashReport.rank([far, screws, comp, arm])}
	CrashReport._after(out)
	var names: Array = []
	for rp in out["replace"]:
		names.append("%s x%d" % [rp["part"], rp["count"]])
	return _r("a tie for first between two different parts lists both to replace; one part met twice is one line", names == ["arm plate x2", "4 x M3 screws x4"], str(names))


## X8 (tube arms): the replace list names the tube arm and its mass from the tube's own section and density, never an 'arm plate'.
static func _x8_replace() -> TestResult:
	var b := DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var mats := FrameMaterials.load_default()
	var doc := FittedFrame.arm_document(b.frame)
	var count := MotorLayout.geometry_from_specs(b.frame.get("specs", {})).count
	var arms := PushCases.tube_arm(b.frame, mats, VibrationModel.tube_tip_mass_kg(b), count)
	var ctx := CrashCases.context(b)
	var fig := FittedFrame.tube_arm_figures(b.frame)
	var rep := CrashReport.of(doc, mats, ctx, CrashCases.evaluate(CrashCases.NOSE, ctx, arms, doc, 20.0))
	var rp: Array = rep["replace"]
	var ok := not arms.is_empty() and not fig.is_empty() and not rp.is_empty()
	for e in rp:
		ok = ok and not str(e["part"]).contains("plate")
	var tube := {}
	for e in rp:
		if str(e["part"]).begins_with("tube arm"):
			tube = e
	ok = ok and not tube.is_empty() and _close(float(tube["spares_mass_g"]), float(fig["each_g"]), 1.0e-12) and str(tube["spares_tag"]) == SourceTag.ESTIMATE and str(fig["mass_tag"]) == SourceTag.ESTIMATE \
		and float(tube["spares_mass_g"]) < 300.0 and str(tube["what"]).contains("fold hinge")
	return _r("X8 nose hit at 20 m/s: replace the tube arm, %s g each from its section (not an 868 g 'arm plate'); its hinge named" % str(roundi(float(fig.get("each_g", 0.0)))), ok, str(rp))


## The tube's mass is tagged the weakest of its inputs (item 9c): assumed sizes make it an estimate; a published material on sizes the
## builder typed is derived; an unknown material tier is not sourced. Never stronger than derived.
static func _tube_mass_tag_weakest() -> TestResult:
	var est := FittedFrame.tube_mass_tag({"tier": "estimated"}, {"provenance": "published"})
	var yours := FittedFrame.tube_mass_tag({"tier": "yours"}, {"provenance": "published"})
	var unknown := FittedFrame.tube_mass_tag({"tier": "yours"}, {"provenance": "unknown"})
	var meas := FittedFrame.tube_mass_tag({"tier": "measured"}, {"provenance": "measured"})
	var b := DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var x8 := FittedFrame.tube_arm_figures(b.frame)
	var ok := est == SourceTag.ESTIMATE and yours == SourceTag.DERIVED and unknown == SourceTag.NOT_SOURCED and meas == SourceTag.DERIVED \
		and ArmSection.owner_tier(b.frame["arm_model"]) == "estimated" and str(x8.get("mass_tag", "")) == SourceTag.ESTIMATE
	return _r("a tube's mass takes the weakest tag of its inputs: the X8's assumed 30 x 1.5 tube makes it an estimate, not derived", ok,
		"%s %s %s %s %s" % [est, yours, unknown, meas, x8.get("mass_tag")])


static func _order() -> TestResult:
	var f := _five()
	var rows: Array = CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(PushCases.TWO_ARM, f["ctx"], f["arms"], f["doc"], 5.0))["rows"]
	var ok := rows.size() > 3
	var phase := 0
	var last := -INF
	for r in rows:
		var p := {"ok": 0, "not_calculated": 1, "not_applicable": 2}[str(r["state"])] as int
		ok = ok and p >= phase
		phase = p
		if p == 0:
			ok = ok and float(r["times"]) >= last
			last = float(r["times"])
	return _r("the failure order is lowest figure first, then grey rows, then rows that do not apply", ok)


static func _load_path() -> TestResult:
	var f := _five()
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(PushCases.TWO_ARM, f["ctx"], f["arms"], f["doc"], 5.0))
	var rows: Array = rep["rows"]
	var t0 := float(rows[0]["times"])
	var ok := t0 < 1.0 and str(rep["after_text"]).contains("path through it ends")
	var breaking := 0
	for r in rows:
		if str(r["state"]) != "ok":
			continue
		ok = ok and _close(float(r["after_times"]), float(r["times"]) / t0, 1.0e-12) and float(r["after_times"]) >= 1.0 - 1.0e-12
		ok = ok and bool(r["breaks"]) == (float(r["times"]) <= t0 * 1.005)
		breaking += 1 if bool(r["breaks"]) else 0
	ok = ok and breaking == (rep["first"] as Array).size() and breaking >= 1
	return _r("after the first break every part is at its own figure over the first's, and only the first (and its ties) break", ok, "%s first %d" % [t0, breaking])


static func _arm_agrees() -> TestResult:
	# The crash's arm row is PushCases.apply's figure for that force, the one the Arms tab gives for the same push.
	var f := _five()
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 3.0)
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var arm_row := {}
	for r in rep["rows"]:
		if str(r["id"]).begins_with("arm:"):
			arm_row = r
	var direct := PushCases.apply(f["arms"][0], _pushed_force(ans), PushCases.SIDE)
	return _r("the crash's arm figure is PushCases.apply's for the same sideways force", not arm_row.is_empty() and _close(float(arm_row["times"]), float(direct["times"]), 1.0e-12),
		"%s vs %s" % [arm_row.get("times"), direct["times"]])


static func _motor_screws_full_push() -> TestResult:
	var f := _five()
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var joints := JointStrength.for_case(f["doc"], f["mats"], JointStrength.find(f["doc"]), ans, f["ctx"])
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var ok := false
	for j in joints:
		if str(j["kind"]) == JointStrength.KIND_MOTOR and str(j["state"]) == "ok" and is_finite(float(j["times"])):
			for r in rep["rows"]:
				if str(r["id"]) == "joint:%s" % str(j["joint"]):
					ok = _close(float(r["times"]), float(j["times"]) * sqrt(0.5), 1.0e-6)
	return _r("nose hit: the motor screws are read at the whole push through the motor (the Joints figure x sin 45)", ok)


static func _strap_grey() -> TestResult:
	var f := _five()
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var strap := {}
	for r in rep["rows"]:
		if str(r["id"]) == "strap":
			strap = r
	var a := float(ans["case"]["total_n"]) / float(f["ctx"]["mass_kg"])
	var ok := not strap.is_empty() and str(strap["verdict"]) == CrashReport.GREY and is_nan(float(strap["times"])) \
		and _close(float(strap["force_n"]), float(f["ctx"]["battery_mass_kg"]) * a, 1.0e-9) and str(strap["note"]).contains("no battery strap strength")
	return _r("the battery strap is grey (no strength in data) with its push, pack mass x F / m, shown", ok, str(strap))


static func _plate_first_no_decel() -> TestResult:
	var f := _five()
	var ans := CrashCases.evaluate(PushCases.LANDING, f["ctx"], f["arms"], f["doc"], 5.0)
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var strap := {}
	for r in rep["rows"]:
		if str(r["id"]) == "strap":
			strap = r
	return _r("a flat landing with the bottom plate first gives no body deceleration: strap grey, 'not known'", is_nan(float(ans["case"]["slowing_mps2"])) \
		and str(strap.get("note", "")) == CrashReport.NO_DECEL, str(strap))


static func _cage() -> TestResult:
	var f := _five()
	var doc := FittedFrame.arm_document((f["build"] as Build).frame)
	FrameEdits.add_camera_cage(doc, 19.0)
	var holes := 0
	for p in doc.plates:
		if AirframeDocument.is_upright(p):
			holes += AirframeDocument.plate_holes(p).size()
	var ans := CrashCases.evaluate(CrashCases.SIDE_HIT, f["ctx"], f["arms"], doc, 5.0)
	var rep := CrashReport.of(doc, f["mats"], f["ctx"], ans)
	var cage := {}
	for r in rep["rows"]:
		if str(r["id"]) == "cage":
			cage = r
	var lim := float(JointStrength.shear_limit(2.0, JointStrength.DEFAULT_CLASS)["n"])
	var a := float(ans["case"]["total_n"]) / float(f["ctx"]["mass_kg"])
	var hand := lim / (float(f["ctx"]["camera_mass_kg"]) * a / float(holes))
	var stock := {}
	for r in CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(CrashCases.SIDE_HIT, f["ctx"], f["arms"], f["doc"], 5.0))["rows"]:
		if str(r["id"]) == "cage":
			stock = r
	return _r("a camera cage drawn on the 5in: camera mass x deceleration (v^2 / d) over its %d screws, against the M2 shear limit; the stock 5in has none, and says so" % holes,
		holes > 0 and not cage.is_empty() and str(cage["state"]) == "ok" and _close(float(cage["times"]), hand, 1.0e-9) and _close(a, 25.0 / (0.410 * 3.5 * 3.5 / 230.4), 1.0e-9)
		and str(stock.get("state", "")) == "not_applicable" and str(stock.get("note", "")).contains("no camera cage on this frame"), "%s vs %s; %s" % [cage, hand, stock])


static func _body_first() -> TestResult:
	# A body plate grown three times its size reaches past the prop discs: it touches first and stops the body over the crush, m v^2 / d;
	# each arm end is slowed with it through its arm, min(m_tip v^2 / d, k g) x sin 45 (bound: min(v sqrt(k m_tip), k g)).
	var f := _five()
	var doc := FittedFrame.arm_document((f["build"] as Build).frame)
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP:
			var pts := AirframeDocument.plate_outline(p)
			var flat := PackedFloat64Array()
			for q in pts:
				flat.append(q.x * 3.0)
				flat.append(q.y * 3.0)
			p["outline"] = flat
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], doc, 2.0)
	var rec: Dictionary = ans["case"]
	var model: Dictionary = f["arms"][0]
	var k45 := 1.0 / (0.5 / CrashCases.axial_stiffness(model) + 0.5 / float(model["k_side"]))
	var gap := (float(rec["body_reach_mm"]) - float(rec["arm_reach_mm"])) * 1.0e-3
	var d_m := 0.410 * 3.5 * 3.5 / 230.4
	var m_tip := float(f["ctx"]["tip_mass_kg"])
	var hand := minf(m_tip * 4.0 / d_m, k45 * gap) * sqrt(0.5)
	var m := float(f["ctx"]["mass_kg"])
	var ok := str(rec["touch"]) == CrashCases.TOUCH_BODY and gap > 0.0 and _close(_pushed_force(ans), hand, 1.0e-6) and _close(float(rec["slowing_mps2"]), 4.0 / d_m, 1.0e-9) \
		and _close(float(rec["total_n"]), m * 4.0 / d_m, 1.0e-9) and float(rec["upper_bound_n"]) >= minf(2.0 * sqrt(k45 * m_tip), k45 * gap) * (1.0 - 1.0e-6)
	return _r("a body plate ahead of the props touches first: the body stops over the crush, each arm end bends its arm, min(m_tip v^2 / d, k g) x sin 45", ok, "%s vs %s, %s" % [_pushed_force(ans), hand, rec.get("touch_text")])


## A capped body-first hit says the uncapped figure, m_tip v^2 / d, never "would be more N" (retest 2 of item 9c).
static func _body_first_capped() -> TestResult:
	var f := _five()
	var doc := FittedFrame.arm_document((f["build"] as Build).frame)
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP:
			var flat := PackedFloat64Array()
			for q in AirframeDocument.plate_outline(p):
				flat.append(q.x * 3.0)
				flat.append(q.y * 3.0)
			p["outline"] = flat
	var crush := 0.05
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], doc, 5.0, "front", crush)
	var rec: Dictionary = ans["case"]
	var unc := float(f["ctx"]["tip_mass_kg"]) * 25.0 / (crush * 1.0e-3)
	var note := ""
	for w in rec["warnings"]:
		if str(w).contains("would be"):
			note = str(w)
	var ok := str(rec["touch"]) == CrashCases.TOUCH_BODY and bool(rec["capped"]) and not note.contains("would be more") \
		and note.contains("would be %s N" % str(roundi(unc))) and note.contains("(%s N)" % str(roundi(float(rec["upper_bound_n"]))))
	return _r("a capped body-first hit: the note gives m_tip v^2 / d (%d N), the bound, and the push at an arm end" % roundi(unc), ok, "%s capped=%s: %s" % [rec.get("touch"), rec.get("capped"), note])


static func _never_clamped() -> TestResult:
	var f := _five()
	var a5 := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var big := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 150.0)
	var warned := false
	for w in big["case"]["warnings"]:
		warned = warned or str(w).contains("outside the box")
	# 150 m/s passes the arm's bound, so the push is capped there (item 9c): m v^2 / d is still worked out at the speed given (900 x), and the
	# cap, v sqrt(K m), is 30 x the 5 m/s bound: the speed itself is never clamped.
	return _r("a speed past the box (150 m/s) is worked out as given (m v^2 / d 900 x the 5 m/s figure, capped at 30 x its bound), with a warning, never clamped",
		warned and _close(float(big["case"]["uncapped_n"]), 900.0 * float(a5["case"]["total_n"]), 1.0e-9) and bool(big["case"]["capped"])
		and _close(float(big["case"]["total_n"]), 30.0 * float(a5["case"]["upper_bound_n"]), 1.0e-9) and float(big["case"]["speed_ms"]) == 150.0)


static func _prop_hit_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var ks := float((f["arms"][0] as Dictionary)["k_side"])
	var d_m := 0.410 * 3.5 * 3.5 / 230.4
	var ans := CrashCases.evaluate(CrashCases.PROP_HIT, f["ctx"], f["arms"], f["doc"], 5.0)
	return _r("prop or arm-end hit, 5in, 5 m/s: m v^2 / d = %.1f N on the one arm (bound v sqrt(k_s m) = %.1f N)" % [m * 25.0 / d_m, 5.0 * sqrt(ks * m)],
		_close(_pushed_force(ans), m * 25.0 / d_m, 1.0e-12) and _close(float(ans["case"]["upper_bound_n"]), 5.0 * sqrt(ks * m), 1.0e-12) and _close(5.0 * sqrt(ks * m), 2846.3, 1.0e-4))
		# 45 deg weave fix: k_s is the arm's 45-deg stiffness now (E 49 not 70 GPa, maker gives no weave), so the bound is 3401.93 x sqrt(0.7) = 2846.3 N.


static func _first_agrees_landing() -> TestResult:
	# The crash's first row on a flat landing at 3 m/s is the Tests tab's weakest place for the same drop (FirstBreak.for_answer).
	var f := _five()
	var ans := CrashCases.evaluate(PushCases.LANDING, f["ctx"], f["arms"], f["doc"], 3.0)
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], ans)
	var fb := FirstBreak.for_answer(f["doc"], f["mats"], f["ctx"], ans)
	return _r("a landing's first row is the same part and figure FirstBreak gives the other tabs", _close(float(rep["rows"][0]["times"]), float(fb["times"]), 1.0e-9),
		"%s vs %s (%s)" % [rep["rows"][0]["times"], fb.get("times"), fb.get("name")])


static func _spring_30() -> TestResult:
	# An arm 30 deg off the hit (cos 30 = 0.8660, sin 30 = 0.5), k_s = 1e6, k_a = 4e7: k = 1 / (0.75 / 4e7 + 0.25 / 1e6) = 3 720 930 N/m.
	var axis := Vector2(sin(deg_to_rad(30.0)), -cos(deg_to_rad(30.0)))
	var k := float(CrashCases.spring_along(1.0e6, 4.0e7, axis, Vector2(0, -1))["k"])
	return _r("an arm 30 deg off the hit is a spring of 1 / (cos^2 / k_a + sin^2 / k_s) = 3 720 930 N/m along it", _close(k, 3720930.23, 1.0e-6), str(k))
