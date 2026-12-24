class_name TestWeightSaver
extends RefCounted
## Frame work item 15, the back end (WeightSaver). Hand-worked on the stock 5": one suggestion, its area from the slot's own
## formula, its grams from area x thickness x the sourced density x four arms, and its margins from an independent recompute
## (the pockets cut with FrameTools.pocket, every push case through FirstBreak.for_answer here, not WeightSaver.evaluate).
## Every suggestion is re-checked against the rules by hand-written checks; apply-then-undo through FrameHistory restores the
## frame exactly; a cut that drops an arm under 1x is a Fail and is listed. Each planted error (WeightSaver.plant) must break at
## least one case, and the number of cases run is asserted.

const CASES := 16
const PLANTS := ["no_bolt_rule", "no_motor_keepout", "no_web_rule", "threshold_doubled", "skip_rules", "grams_one_arm", "no_recompute", "fail_hidden", "apply_one_arm"]


static func run() -> Array:
	var out: Array = []
	var fx := _fixtures()
	WeightSaver.plant = ""
	var clean := _cases(fx)
	out.append_array(clean)
	out.append({"label": "the suite ran all %d cases" % CASES, "ok": clean.size() == CASES, "got": str(clean.size())})
	for p in PLANTS:
		WeightSaver.plant = p
		var res := _cases(fx)
		var broken := res.filter(func(r: Dictionary) -> bool: return not bool(r["ok"]))
		out.append({"label": "planted error '%s' is caught (all cases ran)" % p, "ok": not broken.is_empty() and res.size() == CASES,
			"got": "%d of %d cases fail: %s" % [broken.size(), res.size(), str(broken.map(func(r: Dictionary) -> String: return str(r["label"]).left(40)).slice(0, 2))]})
	WeightSaver.plant = ""
	var results: Array = []
	for c in out:
		results.append(TestResult.new("weight saver: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	return results


static func _fixtures() -> Dictionary:
	PushCases.forget()
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	return {"stock": s.frame_document(), "quad": FrameLayouts.build("quad_x", {}), "build": s.build(cat), "mats": ArmStrength.shared_materials()}


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _json(doc: AirframeDocument) -> String:
	return JSON.stringify(doc.to_dictionary())


## The frame's worst margin over every push but your own, worked here and not by WeightSaver.
static func _worst_by_hand(doc: AirframeDocument, mats: FrameMaterials, build: Build) -> float:
	var ctx := PushCases.context_of_build(build)
	var arms := PushCases.plate_arms(doc, mats)
	var worst := INF
	for id in PushCases.IDS:
		if id == PushCases.OWN:
			continue
		var fb := FirstBreak.for_answer(doc, mats, JointStrength.with_motor(ctx, build), PushCases.evaluate(str(id), ctx, arms, PushCases.remembered()))
		if not fb.is_empty():
			worst = minf(worst, float(fb["times"]))
	return worst


## The rules, checked by hand on the real polygons: web to the outline and to every non-round cut, 1.5 d from each round hole's
## centre, clear of the motor pattern's hull, end radius at least the bit's, a pocket the editor accepts.
static func _breaks(doc: AirframeDocument, plate_index: int, cut: PackedVector2Array, r: float) -> String:
	var plate: Dictionary = doc.plates[plate_index]
	var outline := AirframeDocument.plate_outline(plate)
	if FrameTools._polygon_gap(cut, outline) < FrameTools.MIN_WEB_MM - 1.0e-6:
		return "web to edge"
	var motor := PackedVector2Array()
	var names := FrameTools.hole_names(plate)
	var holes := AirframeDocument.plate_holes(plate)
	for i in holes.size():
		var h: PackedVector2Array = holes[i]
		if str(names[i]).begins_with("motor_"):
			motor.append_array(h)
		var c := FrameTools.centre_of(h)
		var d := FrameTools._diameter(h)
		var round_hole := not FrameTools.is_webbed(plate, i) and WeightSaver._is_round(h)
		if round_hole and (Geometry2D.is_point_in_polygon(c, cut) or PolygonProps.distance_to_boundary(cut, c) < 1.5 * d - 1.0e-6):
			return "bolt edge rule at %s" % names[i]
		if not round_hole and FrameTools._polygon_gap(cut, h) < FrameTools.MIN_WEB_MM - 1.0e-6:
			return "web to %s" % names[i]
	if motor.size() >= 3:
		var hull := Geometry2D.convex_hull(motor)
		if not Geometry2D.intersect_polygons(PlateLayers.ccw(cut), PlateLayers.ccw(hull)).is_empty() or FrameTools._polygon_gap(cut, hull) < FrameTools.MIN_WEB_MM - 1.0e-6:
			return "motor keep-out"
	if r < doc.cutting_bit_mm * 0.5 - 1.0e-9:
		return "corner radius"
	if not bool(FrameTools.pocket_verdict(doc, plate_index, cut)["ok"]):
		return "pocket refused"
	return ""


static func _cases(fx: Dictionary) -> Array:
	var out: Array = []
	var stock: AirframeDocument = fx["stock"]
	var quad: AirframeDocument = fx["quad"]
	var build: Build = fx["build"]
	var mats: FrameMaterials = fx["mats"]
	var stock_before := _json(stock)
	var rs := WeightSaver.suggest(stock, mats, build)
	var rq := WeightSaver.suggest(quad, mats, build, 0.3)
	var rq6 := WeightSaver.suggest(quad, mats, build, 0.6)
	var ss: Array = rs["suggestions"]
	# 1. stock 5": one suggestion
	out.append(_r("stock 5\" at the default 0.3: exactly one suggestion, a slot on all four arms", ss.size() == 1 and (ss[0]["plates"] as Array).size() == 4 if ss.size() == 1 else false, ss.size()))
	var sg: Dictionary = ss[0] if ss.size() >= 1 else {}
	var w := float(sg.get("width_mm", 0.0))
	var l := float(sg.get("s1", 0.0)) - float(sg.get("s0", 0.0))
	var r := w * 0.5
	# 2. area, by the slot's formula: w x (distance between end centres) + pi r^2 (tessellated, within 0.5%)
	var hand_area := w * l + PI * r * r
	out.append(_r("stock 5\": area = w x L + pi r^2 = 8.97 x 4.4 + pi 4.49^2 = 102.7 mm2, within 0.5%", not sg.is_empty() and absf(float(sg["area_mm2"]) - hand_area) <= 0.005 * hand_area and absf(hand_area - 102.7) < 0.6,
		"%.2f vs %.2f" % [float(sg.get("area_mm2", 0.0)), hand_area]))
	# 3. grams = area x 5 mm x 1525 kg/m3 (materials.json, carbon 3K twill) x 4 arms
	var hand_g := float(sg.get("area_mm2", 0.0)) * 5.0 * 1.0e-9 * 1525.0 * 1000.0 * 4.0
	out.append(_r("stock 5\": grams = 102.4 mm2 x 5 mm x 1525 kg/m3 x 4 arms = 3.12 g", not sg.is_empty() and absf(float(sg["grams"]) - hand_g) < 1.0e-9 and absf(hand_g - 3.12) < 0.02 and float(sg["density"]) == 1525.0,
		"%.4f vs %.4f" % [float(sg.get("grams", 0.0)), hand_g]))
	# 4. margins after: an independent recompute (FrameTools.pocket on every plate, FirstBreak over every case, here)
	var copy := AirframeDocument.from_dictionary(stock.to_dictionary())
	for k in (sg.get("plates", []) as Array).size():
		FrameTools.pocket(copy, int(sg["plates"][k]), sg["cuts"][k])
	var hand_after := _worst_by_hand(copy, mats, build)
	var hand_before := _worst_by_hand(stock, mats, build)
	out.append(_r("stock 5\": frame worst before 0.325x (standoffs, two arms landing) and after = an independent recompute with the cut",
		not sg.is_empty() and absf(float(sg["frame_before"]) - hand_before) < 1.0e-9 and absf(float(sg["frame_after"]) - hand_after) < 1.0e-9 and absf(hand_before - 0.3254) < 1.0e-3
			and str(sg["first_after"]).contains("standoffs"), "%.4f->%.4f vs %.4f->%.4f" % [float(sg.get("frame_before", 0.0)), float(sg.get("frame_after", 0.0)), hand_before, hand_after]))
	# 5. arm already under 1x: the suggestion is a Fail and is listed
	out.append(_r("stock 5\": the arm holds 0.367x before and 0.368x after (one arm hits first): verdict Fail, listed", not sg.is_empty() and str(sg["verdict"]) == WeightSaver.FAIL
		and absf(float(sg["arm_before"]) - 0.3667) < 1.0e-3 and absf(float(sg["arm_after"]) - 0.3676) < 1.0e-3, "%s %.4f->%.4f" % [sg.get("verdict"), float(sg.get("arm_before", 0.0)), float(sg.get("arm_after", 0.0))]))
	# 6. a cut that drops a passing arm under 1x is a Fail and is listed (generated quad X)
	var drop := (rq["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return float(x["arm_before"]) >= 1.0 and float(x["arm_after"]) < 1.0)
	out.append(_r("generated quad X at 0.3: the 22 mm slot takes the arm from 1.28x to 0.74x and is listed as Fail", drop.size() == 1 and str(drop[0]["verdict"]) == WeightSaver.FAIL
		and absf(float(drop[0]["arm_before"]) - 1.2825) < 1.0e-3 and absf(float(drop[0]["arm_after"]) - 0.740) < 2.0e-3, str(drop.map(func(x: Dictionary) -> String: return "%s %.3f->%.3f" % [x["verdict"], x["arm_before"], x["arm_after"]]))))
	# 7. no suggestion breaks a rule (every plate, every suggestion, stock and quad at two thresholds)
	var bad: Array = []
	var n_checked := 0
	for fset in [[stock, rs], [quad, rq], [quad, rq6]]:
		for x in fset[1]["suggestions"]:
			for k in (x["plates"] as Array).size():
				n_checked += 1
				var why := _breaks(fset[0], int(x["plates"][k]), x["cuts"][k], float(x["end_radius_mm"]))
				if why != "":
					bad.append(why)
	out.append(_r("no suggestion breaks a rule (web, 1.5 d bolt edge, motor keep-out, bit radius, closed pocket) on any plate", bad.is_empty() and n_checked >= 12, "%d checked, %s" % [n_checked, str(bad.slice(0, 3))]))
	# 8. every suggested slot sits where every push leaves the material under the threshold
	var over: Array = []
	for fset in [[rs, 0.3], [rq, 0.3], [rq6, 0.6]]:
		for x in fset[0]["suggestions"]:
			if float(x["util_before"]) >= float(fset[1]):
				over.append(float(x["util_before"]))
	out.append(_r("every slot lies where the worst push works the material under the threshold", over.is_empty(), str(over)))
	# 9. suggesting writes nothing
	out.append(_r("finding suggestions leaves the frame exactly as it was", _json(stock) == stock_before))
	# 10. apply, then undo through the editor's history: exactly the frame before; apply adds four normal pockets
	var live := AirframeDocument.from_dictionary(stock.to_dictionary())
	var hist := FrameHistory.new()
	var pre := _json(live)
	var holes_pre := 0
	for p in live.plates:
		holes_pre += (p.get("holes", []) as Array).size()
	hist.record(live, "add a weight-saver cutout")
	var applied := WeightSaver.apply(live, sg) if not sg.is_empty() else false
	var holes_post := 0
	var named := 0
	for p in live.plates:
		holes_post += (p.get("holes", []) as Array).size()
	for k in (sg.get("plates", []) as Array).size():
		var pl: Dictionary = live.plates[int(sg["plates"][k])]
		var last := (pl["holes"] as Array).size() - 1
		if FrameTools.is_pocket(pl, last) and bool(FrameTools.fill_verdict(live, int(sg["plates"][k]), last)["ok"]):
			named += 1
	var undone := hist.undo(live)
	out.append(_r("apply adds one normal pocket per arm (fillable), and undo restores the frame exactly", applied and holes_post - holes_pre == 4 and named == 4 and undone != null and _json(undone) == pre,
		"applied %s, +%d holes, %d pockets, undo equal %s" % [applied, holes_post - holes_pre, named, undone != null and _json(undone) == pre]))
	# 11-14. each rule refuses its own breach (and nothing else) on the stock front-left arm
	var fl := 0
	var plate: Dictionary = stock.plates[fl]
	var nm := FrameTools.hole_names(plate)
	var hs := AirframeDocument.plate_holes(plate)
	var bolts: Array = []
	var bore := Vector2.ZERO
	for i in hs.size():
		if str(nm[i]).begins_with("motor_bolt"):
			bolts.append(FrameTools.centre_of(hs[i]))
		elif str(nm[i]).begins_with("motor_bore"):
			bore = FrameTools.centre_of(hs[i])
	var hold := ArmClamp.hold(stock, plate)
	var u: Vector2 = ((hold["tip"] as Vector2) - (hold["clamp"] as Vector2)).normalized()
	# 11. bolt rule: a 1.6 mm round cut 4.0 mm from a motor bolt's centre (2.4 mm web from its edge: the web rule passes, 1.5 d = 4.8 does not)
	var b0: Vector2 = bolts[0] if not bolts.is_empty() else Vector2.ZERO
	var away := (b0 - bore).normalized().rotated(PI * 0.5)
	var c11 := FrameTools.slot_pocket(b0 + away * 4.0, b0 + away * 4.0 + away * 0.01, 1.6)
	out.append(_r("rules: a cut 4.0 mm from an M3 hole's centre breaks the 1.5 d edge rule (4.8 mm), not the web", _failed(stock, fl, c11, 0.8).has("edge") and not _failed(stock, fl, c11, 0.8).has("web"), str(_failed(stock, fl, c11, 0.8))))
	# 12. motor keep-out: a small cut between two neighbouring motor bolts, clear of each by the bolt rule and of the bore by the web
	# On the stock motor (M3 on 16 mm, 9 mm bore) no such point exists: the per-hole rules already close the pattern. So the
	# fixture shrinks the motor screw holes to 1 mm (rule 1.5 mm) on a copy, which opens room inside the pattern for the keep-out alone.
	var small := AirframeDocument.from_dictionary(stock.to_dictionary())
	var sp: Dictionary = small.plates[fl]
	var sh: Array = sp["holes"]
	for i in sh.size():
		if str(nm[i]).begins_with("motor_bolt"):
			var pts := AirframeDocument.points_of(sh[i])
			var cc := FrameTools.centre_of(pts)
			for k in pts.size():
				pts[k] = cc + (pts[k] - cc) / 3.2
			sh[i] = AirframeDocument.flatten(pts)
	var mid := _inside_pattern(sp, 0.8)
	var c12 := FrameTools.slot_pocket(mid, mid + u * 0.01, 1.6)
	out.append(_r("rules: a cut inside the motor pattern (1 mm screw holes), clear of every hole by its own rule, breaks only the motor keep-out", _failed(small, fl, c12, 0.8) == ["keep_out"], str(_failed(small, fl, c12, 0.8))))
	# 13. web: the stock suggestion moved sideways until 1 mm of web is left to the outline
	var c13 := PackedVector2Array()
	if not sg.is_empty():
		var n := Vector2(-u.y, u.x)
		var base: PackedVector2Array = sg["cuts"][0]
		var gap := FrameTools._polygon_gap(base, AirframeDocument.plate_outline(plate))
		for p in base:
			c13.append(p + n * (gap - 1.0))
	var f13 := _failed(stock, fl, c13, r)
	out.append(_r("rules: the same slot with 1 mm of web to the edge is refused by the web rule", f13.has("web"), str(f13)))
	# 14. corner: a 1.0 mm wide slot (0.5 mm ends) under the 1/16\" bit's 0.79 mm radius
	var cen := (hold["clamp"] as Vector2) + u * (float(sg.get("s0", 55.0)) + 1.0)
	var c14 := FrameTools.slot_pocket(cen, cen + u * 2.0, 1.0)
	out.append(_r("rules: a slot with 0.5 mm ends is refused by the cutting bit's 0.79 mm radius", _failed(stock, fl, c14, 0.5) == ["corner"], str(_failed(stock, fl, c14, 0.5))))
	# 15. the threshold is the user's: clamped, NAN gives the default, and a stricter one finds nothing on the stock 5"
	var strict := WeightSaver.suggest(stock, mats, build, 0.05)
	out.append(_r("threshold: clamped to 0.05..0.9, NAN means the default 0.3, and 0.05 finds nothing on the stock 5\"",
		WeightSaver.clamp_threshold(5.0) == 0.9 and WeightSaver.clamp_threshold(-1.0) == 0.05 and WeightSaver.clamp_threshold(NAN) == WeightSaver.DEFAULT_THRESHOLD
			and (strict["suggestions"] as Array).is_empty() and bool(strict["known"]), str((strict["suggestions"] as Array).size())))
	# 16. what cannot be calculated is said: body plates, the held part, crash cases
	var grey: Array = rs["grey"]
	out.append(_r("grey list names the body plates, the held part of the arms and the crash cases", grey.has(WeightSaver.GREY_BODY) and grey.has(WeightSaver.GREY_HELD) and grey.has(WeightSaver.GREY_CRASH), str(grey.size())))
	return out


static func _failed(doc: AirframeDocument, plate_index: int, cut: PackedVector2Array, r: float) -> Array:
	var names: Array = []
	if cut.is_empty():
		return ["no cut"]
	for x in WeightSaver.rules(doc, plate_index, cut, r):
		if not bool(x["ok"]) and str(x["rule"]) != "pocket" and not names.has(str(x["rule"])):
			names.append(str(x["rule"]))
	return names


## A point inside the motor pattern's hull where a cut of radius `r` keeps every hole's own rule (1.5 d from a round hole's centre,
## the web from any other cut and from the outline): found on a 0.25 mm grid by distances alone, then judged by `rules`.
static func _inside_pattern(plate: Dictionary, r: float) -> Vector2:
	var names := FrameTools.hole_names(plate)
	var holes := AirframeDocument.plate_holes(plate)
	var motor := PackedVector2Array()
	for i in holes.size():
		if str(names[i]).begins_with("motor_"):
			motor.append_array(holes[i])
	if motor.size() < 3:
		return Vector2.ZERO
	var hull := Geometry2D.convex_hull(motor)
	var box := Rect2(hull[0], Vector2.ZERO)
	for p in hull:
		box = box.expand(p)
	var outline := AirframeDocument.plate_outline(plate)
	var y := box.position.y
	while y <= box.end.y:
		var x := box.position.x
		while x <= box.end.x:
			var p := Vector2(x, y)
			var fine := Geometry2D.is_point_in_polygon(p, hull) and PolygonProps.distance_to_boundary(outline, p) >= FrameTools.MIN_WEB_MM + r + 0.1
			for i in holes.size():
				if not fine:
					break
				var h: PackedVector2Array = holes[i]
				var round_hole := not FrameTools.is_webbed(plate, i) and WeightSaver._is_round(h)
				if round_hole:
					fine = p.distance_to(FrameTools.centre_of(h)) >= 1.5 * FrameTools._diameter(h) + r + 0.1
				else:
					fine = not Geometry2D.is_point_in_polygon(p, h) and PolygonProps.distance_to_boundary(h, p) >= FrameTools.MIN_WEB_MM + r + 0.1
			if fine and PolygonProps.distance_to_boundary(hull, p) >= r + 0.1:
				return p
			x += 0.25
		y += 0.25
	return Vector2.ZERO
