class_name TestCrashCases
extends RefCounted
## Crashes (frame work item 9): one test per case, against figures worked by hand from the model's formula, on the stock 5in (the shipped
## drawing, FittedFrame.arm_document). Each check was shown to fail with a planted error (see the commit message).
##
## The hand numbers for the stock 5in (the stiffnesses are the arm's own, read once, and the formula is written out here, not called):
##   m = 0.50748 kg (the build), k_s = 912 201 N/m (sideways tip stiffness), k_a = 75 717 752 N/m (E t / integral(ds / b)), every arm at 45 deg.
##   Nose hit at 5 m/s: the two front prop discs reach 67.3 mm ahead of the body and touch first.
##     k45 = 1 / (cos^2 45 / k_a + sin^2 45 / k_s) = 1 / (0.5 / 75 717 752 + 0.5 / 912 201) = 1 802 683 N/m
##     K = 2 k45 = 3 605 366 N/m;  F = v sqrt(K m) = 5 x sqrt(3 605 366 x 0.50748) = 6763.2 N in all
##     each front arm 3381.6 N along the hit: bending part x sin 45 = 2391.2 N, along the arm x cos 45 = 2391.2 N
##   Side hit (moving right) at 5 m/s: the two right prop discs touch first (116.3 mm ahead of the body); by symmetry the same 6763.2 N, 2391.2 N an arm.
##   Doubling the speed doubles every horizontal force exactly (no gravity work); a landing follows F = m g + sqrt((m g)^2 + k m v^2).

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
			_plate_first_no_decel(), _cage(), _body_first(), _never_clamped(), _prop_hit_hand(), _first_agrees_landing(), _spring_30()]:
		out.append(t)
	return out


static func _nose_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var model: Dictionary = f["arms"][0]
	var ks := float(model["k_side"])
	var ka := CrashCases.axial_stiffness(model)
	var k45 := 1.0 / (0.5 / ka + 0.5 / ks)
	var total := 5.0 * sqrt(2.0 * k45 * m)
	var bend := total / 2.0 * sqrt(0.5)
	var ans := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var rec: Dictionary = ans["case"]
	var ok := _close(float(rec["total_n"]), total) and _close(total, 6763.24, 1.0e-4) and _close(_pushed_force(ans), bend) and _close(bend, 2391.17, 1.0e-4) \
		and _close(float((rec["axial"] as Array).max()), bend, 1.0e-6) and _pushed_names(ans).contains("front") and not _pushed_names(ans).contains("back") \
		and str(rec["touch"]) == CrashCases.TOUCH_ARMS and str(rec["touch_text"]).contains("prop discs, 2 of them")
	return _r("nose hit, 5in, 5 m/s: 6763.2 N in all through the two front arms, 2391.2 N bending each (hand: v sqrt(2 k45 m))", ok,
		"%s %s %s %s" % [rec.get("total_n"), _pushed_force(ans), _pushed_names(ans), rec.get("touch_text")])


static func _side_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var model: Dictionary = f["arms"][0]
	var k45 := 1.0 / (0.5 / CrashCases.axial_stiffness(model) + 0.5 / float(model["k_side"]))
	var total := 5.0 * sqrt(2.0 * k45 * m)
	var ans := CrashCases.evaluate(CrashCases.SIDE_HIT, f["ctx"], f["arms"], f["doc"], 5.0)
	var rec: Dictionary = ans["case"]
	var names := _pushed_names(ans)
	var ok := _close(float(rec["total_n"]), total, 1.0e-6) and _close(total, 6763.24, 1.0e-4) and _close(_pushed_force(ans), total / 2.0 * sqrt(0.5), 1.0e-6) \
		and names == "front right and back right arms" and str(rec["touch_text"]).contains("116.3 mm ahead")
	return _r("side hit, 5in, 5 m/s: the two right arms touch first (116.3 mm ahead of the body), 6763.2 N in all, 2391.2 N bending each", ok,
		"%s %s %s" % [rec.get("total_n"), names, rec.get("touch_text")])


static func _doubling_horizontal() -> TestResult:
	var f := _five()
	var ok := true
	var detail := ""
	for id in CrashCases.HORIZONTAL:
		var a5 := CrashCases.evaluate(id, f["ctx"], f["arms"], f["doc"], 5.0)
		var a10 := CrashCases.evaluate(id, f["ctx"], f["arms"], f["doc"], 10.0)
		var r := _pushed_force(a10) / _pushed_force(a5)
		ok = ok and _close(r, 2.0, 1.0e-9) and _close(float(a10["case"]["total_n"]), 2.0 * float(a5["case"]["total_n"]), 1.0e-9)
		detail += "%s %.12f; " % [id, r]
	return _r("doubling the speed doubles every horizontal hit's force exactly (nose, side, prop)", ok, detail)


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
	var f := _five()
	var rep := CrashReport.of(f["doc"], f["mats"], f["ctx"], CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0))
	var first: Dictionary = rep["rows"][0]
	var rp: Array = rep["replace"]
	var ok := str(first["verdict"]) == CrashReport.FAIL and float(first["times"]) < 1.0 and rp.size() == 1 and str(rp[0]["part"]) == "arm plate" and int(rp[0]["count"]) == 2 \
		and is_finite(float(rp[0]["spares_mass_g"])) and str(rp[0]["spares_tag"]) == SourceTag.DERIVED
	var pass_row := {}
	for r in rep["rows"]:
		if str(r["state"]) == "ok" and float(r["times"]) >= 1.0:
			pass_row = r
	ok = ok and not pass_row.is_empty() and str(pass_row["verdict"]) == CrashReport.PASS
	return _r("nose hit, 5in, 5 m/s: below 1x is a Fail; replace 2 arm plates, spare mass derived", ok, "%s %s" % [first, rp])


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
	return _r("a camera cage's screws: camera mass x deceleration over its %d screws, against the M2 shear limit" % holes, holes > 0 and not cage.is_empty() and str(cage["state"]) == "ok" \
		and _close(float(cage["times"]), hand, 1.0e-9), "%s vs %s" % [cage, hand])


static func _body_first() -> TestResult:
	# A body plate grown three times its size reaches past the prop discs: it touches first; each arm end then bends its own arm, min(v sqrt(k m_tip), k g).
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
	var hand := minf(2.0 * sqrt(k45 * float(f["ctx"]["tip_mass_kg"])), k45 * gap) * sqrt(0.5)
	var ok := str(rec["touch"]) == CrashCases.TOUCH_BODY and gap > 0.0 and _close(_pushed_force(ans), hand, 1.0e-6) and is_nan(float(rec["slowing_mps2"]))
	return _r("a body plate ahead of the props touches first: each arm end bends its arm, min(v sqrt(k m_tip), k g) x sin 45", ok, "%s vs %s, %s" % [_pushed_force(ans), hand, rec.get("touch_text")])


static func _never_clamped() -> TestResult:
	var f := _five()
	var a5 := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 5.0)
	var big := CrashCases.evaluate(CrashCases.NOSE, f["ctx"], f["arms"], f["doc"], 150.0)
	var warned := false
	for w in big["case"]["warnings"]:
		warned = warned or str(w).contains("outside the box")
	return _r("a speed past the box (150 m/s) is worked out as given, with a warning, never clamped", warned and _close(_pushed_force(big), 30.0 * _pushed_force(a5), 1.0e-9))


static func _prop_hit_hand() -> TestResult:
	var f := _five()
	var m := float(f["ctx"]["mass_kg"])
	var ks := float((f["arms"][0] as Dictionary)["k_side"])
	var ans := CrashCases.evaluate(CrashCases.PROP_HIT, f["ctx"], f["arms"], f["doc"], 5.0)
	return _r("prop or arm-end hit, 5in, 5 m/s: v sqrt(k_s m) = %.1f N on the one arm" % (5.0 * sqrt(ks * m)), _close(_pushed_force(ans), 5.0 * sqrt(ks * m), 1.0e-12) and _close(5.0 * sqrt(ks * m), 3401.93, 1.0e-4))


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
