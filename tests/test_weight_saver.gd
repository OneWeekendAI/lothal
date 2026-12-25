class_name TestWeightSaver
extends RefCounted
## Frame work item 15, the back end (WeightSaver). Hand-worked on the stock 5": one suggestion, its area from the slot's own
## formula, its grams from area x thickness x the sourced density x four arms, and its margins from an independent recompute
## (the pockets cut with FrameTools.pocket, every push case through FirstBreak.for_answer here, not WeightSaver.evaluate).
## Every suggestion is re-checked against the rules by hand-written checks; apply-then-undo through FrameHistory restores the
## frame exactly; a cut that drops an arm under 1x is a Fail and is listed. Each planted error (WeightSaver.plant) must break at
## least one case, and the number of cases run is asserted.

const CASES := 29
const PLANTS := ["why_none_hidden", "own_left_out", "why_hidden", "kt_ellipse", "pushed_arm_only", "chosen_side_only", "no_bolt_rule", "no_motor_keepout", "no_web_rule", "threshold_doubled", "skip_rules", "grams_one_arm", "no_recompute", "fail_hidden", "apply_one_arm", "verdict_no_frame", "verdict_no_kt", "no_room_hidden"]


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
	return {"stock": s.frame_document(), "quad": FrameLayouts.build("quad_x", {}), "q8": FrameLayouts.build("quad_x", {"arm_root_width_mm": 8.0, "arm_tip_width_mm": 8.0}),
		"plus": FrameLayouts.build("quad_plus", {}), "p8": FrameLayouts.build("quad_plus", {"arm_root_width_mm": 8.0, "arm_tip_width_mm": 8.0}), "build": s.build(cat), "mats": ArmStrength.shared_materials()}


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _json(doc: AirframeDocument) -> String:
	return JSON.stringify(doc.to_dictionary())


## Every push case at its inputs, the side cases (one-sided thrust, two arms hit first) on all four sides, worked here and not by WeightSaver.
static func _answers_by_hand(doc: AirframeDocument, mats: FrameMaterials, build: Build) -> Array:
	var ctx := PushCases.context_of_build(build)
	var arms := PushCases.plate_arms(doc, mats)
	var out: Array = []
	for id in PushCases.IDS:
		for side in ["left", "right", "front", "back"]:
			var inp := PushCases.remembered()
			inp["pair_side"] = side
			inp["one_side"] = side
			out.append(PushCases.evaluate(str(id), ctx, arms, inp))
			if id != PushCases.TWO_ARM and id != PushCases.ONE_SIDED:
				break
	return out


## The frame's worst margin over every push but your own, worked here and not by WeightSaver.
static func _worst_by_hand(doc: AirframeDocument, mats: FrameMaterials, build: Build) -> float:
	var jctx := JointStrength.with_motor(PushCases.context_of_build(build), build)
	var worst := INF
	for ans in _answers_by_hand(doc, mats, build):
		var fb := FirstBreak.for_answer(doc, mats, jctx, ans)
		if not fb.is_empty():
			worst = minf(worst, float(fb["times"]))
	return worst


## The worst margin of the arm that holds plate `plate_index`, over every case in which that arm itself is pushed: each arm in
## turn is the one that hits (PushCases works every arm with its own impact force), read from the case rows, not from the map.
static func _arm_worst_by_hand(doc: AirframeDocument, mats: FrameMaterials, build: Build, plate_index: int) -> float:
	var worst := INF
	for ans in _answers_by_hand(doc, mats, build):
		for row in ans["arms"]:
			var res: Dictionary = row["result"]
			if ((row["arm"] as Dictionary).get("plates", []) as Array).has(plate_index) and bool(row["pushed"]) and bool(res.get("known", false)) and bool(res.get("strength_known", false)):
				worst = minf(worst, float(res["times"]))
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
	# 45 deg weave fix: the stock 5" (no suggestion, check 1) and the quad X (arms at 45 deg to the weave, slivers only) no longer
	# carry the slot checks below; the Quad I (quad_plus) lays its arms along the 0/90 weave (weave_off_deg 0), rated against 600 MPa,
	# so its slots still exist and the same rules are proved on it.
	var plus: AirframeDocument = fx["plus"]
	var plus_before := _json(plus)
	var rp := WeightSaver.suggest(plus, mats, build, 0.3)
	var rp6 := WeightSaver.suggest(plus, mats, build, 0.6)
	# 1. stock 5": no suggestion, and the reason is said. 45 deg weave fix: the stock arms lie at 45 deg to the 0/90 weave, so each
	# place is rated against 137.758 MPa (2 x 9.99 ksi, NCAMP p35), not 600; the uncut arm then works above 0.3 of that from the
	# grip out to s = 66 mm (2.3x at 24.6 mm, 0.31 at 65.3 mm), and the only places under 0.3 (66.1 mm, 69.3-70.1 mm) are shorter
	# than the 3 mm slot minimum. Physics, not a broken input: the panel says why.
	out.append(_r("stock 5\" at the default 0.3: no suggestion, and why_none says 'no material below 30 % of its limit in every push'",
		ss.is_empty() and str(rs.get("why_none", "")) == "no material below 30 % of its limit in every push", "%d %s" % [ss.size(), rs.get("why_none", "")]))
	# 1b. a frame where suggestions still appear: the quad X at 0.3 has runs under the threshold, so why_none stays empty.
	out.append(_r("quad X at the default 0.3: at least one suggestion, and no why_none", not (rq["suggestions"] as Array).is_empty() and str(rq.get("why_none", "x")) == "",
		"%d '%s'" % [(rq["suggestions"] as Array).size(), rq.get("why_none", "")]))
	var sg: Dictionary = (rp["suggestions"] as Array)[0] if (rp["suggestions"] as Array).size() >= 1 else {}
	var w := float(sg.get("width_mm", 0.0))
	var l := float(sg.get("s1", 0.0)) - float(sg.get("s0", 0.0))
	var r := w * 0.5
	# 2. area, by the slot's formula: w x (distance between end centres) + pi r^2 (tessellated, within 0.5%)
	var hand_area := w * l + PI * r * r
	# 45 deg weave fix: moved to the Quad I front slot (the stock 5" offers none).
	out.append(_r("Quad I front: area = w x L + pi r^2 = 20.27 x 3.0 + pi 10.14^2 = 383.6 mm2, within 0.5%", not sg.is_empty() and absf(float(sg["area_mm2"]) - hand_area) <= 0.005 * hand_area and absf(hand_area - 383.6) < 0.6,
		"%.2f vs %.2f" % [float(sg.get("area_mm2", 0.0)), hand_area]))
	# 3. grams = area x 5 mm x 1525 kg/m3 (materials.json, carbon 3K twill) x the arms cut (45 deg weave fix: the Quad I front slot,
	# two arms, front and back, mirrored)
	var hand_g := float(sg.get("area_mm2", 0.0)) * 5.0 * 1.0e-9 * 1525.0 * 1000.0 * 2.0
	out.append(_r("Quad I front: grams = area x 5 mm x 1525 kg/m3 x 2 arms = 382.8 mm2 -> 5.84 g", not sg.is_empty() and int(sg["count"]) == 2 and absf(float(sg["grams"]) - hand_g) < 1.0e-9 and absf(hand_g - 5.84) < 0.02 and float(sg["density"]) == 1525.0,
		"%.4f vs %.4f" % [float(sg.get("grams", 0.0)), hand_g]))
	# 4. margins after: an independent recompute (FrameTools.pocket on every plate, FirstBreak over every case, here)
	var copy := AirframeDocument.from_dictionary(plus.to_dictionary())
	for k in (sg.get("plates", []) as Array).size():
		FrameTools.pocket(copy, int(sg["plates"][k]), sg["cuts"][k])
	var hand_after := _worst_by_hand(copy, mats, build)
	var hand_before := _worst_by_hand(plus, mats, build)
	# 45 deg weave fix: moved to the Quad I front slot; its standoffs bend first at 0.561x before the cut.
	out.append(_r("Quad I front: frame worst before 0.561x (standoff bending) and after = an independent recompute with the cut",
		not sg.is_empty() and absf(float(sg["frame_before"]) - hand_before) < 1.0e-9 and absf(float(sg["frame_after"]) - hand_after) < 1.0e-9 and absf(hand_before - 0.5611) < 1.0e-3
			and str(sg["first_after"]).contains("standoffs"), "%.4f->%.4f vs %.4f->%.4f" % [float(sg.get("frame_before", 0.0)), float(sg.get("frame_after", 0.0)), hand_before, hand_after]))
	# 5. arm already under 1x: the suggestion is a Fail and is listed
	# 45 deg weave fix: moved to the Quad I front slot (arms along the weave): 0.911x before, 0.938x after (lighter tip).
	out.append(_r("Quad I front: the arm holds 0.911x before and 0.938x after (one arm hits first): verdict Fail, listed", not sg.is_empty() and str(sg["verdict"]) == WeightSaver.FAIL
		and absf(float(sg["arm_before"]) - 0.9106) < 1.0e-3 and absf(float(sg["arm_after"]) - 0.9377) < 1.0e-3, "%s %.4f->%.4f" % [sg.get("verdict"), float(sg.get("arm_before", 0.0)), float(sg.get("arm_after", 0.0))]))
	# 6. a cut that drops a passing arm under 1x is a Fail (the rule itself; no stock arm passes the one-arm hit before a cut), and
	# on the quad X at 0.6 the 20.7 mm slot takes the arm from 0.905x to 0.59x and is listed as Fail
	var vf := WeightSaver.verdict({"arm_after": 0.74, "frame_before": 0.3, "frame_after": 0.3}, 1.5)
	var drop := (rp6["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return float(x["arm_after"]) < float(x["arm_before"]) - 0.1)
	# 45 deg weave fix: the quad X arms now sit at 45 deg (slivers only); on the Quad I at 0.6 the 45.8 mm slots (front pair, right,
	# left) take the arm 0.911x -> 0.608x.
	out.append(_r("a passing arm cut under 1x is a Fail; Quad I at 0.6: the 45.8 mm slots take the arm 0.911x -> 0.608x, listed as Fail", vf == WeightSaver.FAIL and drop.size() == 3
		and drop.all(func(x: Dictionary) -> bool: return str(x["verdict"]) == WeightSaver.FAIL and absf(float(x["arm_before"]) - 0.9106) < 1.0e-3 and absf(float(x["arm_after"]) - 0.608) < 2.0e-3),
		"%s %s" % [vf, str(drop.map(func(x: Dictionary) -> String: return "%s %.3f->%.3f" % [x["verdict"], x["arm_before"], x["arm_after"]]))]))
	# 6b. a cut on SOME arms: the cut arm is still the one hit. Quad X back-left by hand: the one-arm hit on back-left itself gives
	# 0.905x at the grip before; the 12.9 mm slot at s = 62.7-65.7 mm lies where that arm works under 0.3, so after the cut its
	# worst is still the grip, 0.911x (lighter tip), never the 1.296x read when the hit moved to the uncut front-right arm.
	# 45 deg weave fix: moved to the Quad I right arm (cut alone, count 1): 0.9105x before, 0.9376x after, the arm itself hit.
	var bl := (rp["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return str(x["arm"]) == "right")
	var bl_hand := INF
	var bl_before := INF
	if bl.size() == 1:
		var qc := AirframeDocument.from_dictionary(plus.to_dictionary())
		WeightSaver.apply(qc, bl[0])
		bl_hand = _arm_worst_by_hand(qc, mats, build, int(bl[0]["plates"][0]))
		bl_before = _arm_worst_by_hand(plus, mats, build, int(bl[0]["plates"][0]))
	out.append(_r("Quad I right slot: arm 0.911x -> 0.938x = the worst with that arm itself hit, by hand, still Fail", bl.size() == 1
		and absf(float(bl[0]["arm_before"]) - bl_before) < 1.0e-9 and absf(float(bl[0]["arm_after"]) - bl_hand) < 1.0e-9 and absf(bl_hand - 0.9376) < 2.0e-3
		and absf(bl_before - 0.9105) < 1.0e-3 and str(bl[0]["verdict"]) == WeightSaver.FAIL,
		"%s vs hand %.4f->%.4f" % [str(bl.map(func(x: Dictionary) -> String: return "%.4f->%.4f %s" % [x["arm_before"], x["arm_after"], x["verdict"]])), bl_before, bl_hand]))
	# 6b'. 45 deg weave fix: the quad X keeps one sliver at 0.3 (front right, 6.0 mm); its arm figure must be the worst with THAT arm
	# itself hit, by hand. Hand: the old 0.905x along the weave x (137.758 / 600) / sqrt(70 / 49) (the one-arm impact force falls
	# with sqrt k, E45 49 vs 70 GPa) = 0.905 x 0.2296 / 1.195 = 0.248x, not the 0.352x read off the map's single pushed arm.
	var fr := (rq["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return str(x["arm"]) == "front right")
	var fr_hand := INF
	if fr.size() == 1:
		fr_hand = _arm_worst_by_hand(quad, mats, build, int(fr[0]["plates"][0]))
	out.append(_r("quad X front-right sliver: arm 0.248x before = the worst with that arm itself hit, by hand (not 0.352x)", fr.size() == 1
		and absf(float(fr[0]["arm_before"]) - fr_hand) < 1.0e-9 and absf(fr_hand - 0.2481) < 1.0e-3,
		"%s vs hand %.4f" % [str(fr.map(func(x: Dictionary) -> String: return "%.4f->%.4f" % [x["arm_before"], x["arm_after"]])), fr_hand]))
	# 6c. stock 5" with a 3 mm hole drilled at s = 57 mm on plate 0: the slot goes on the other three arms; by hand the cut arms
	# still take the one-arm hit at the grip, 0.367x -> 0.368x, Fail (not 0.52x or 1.6x Look).
	# 45 deg weave fix: moved to the Quad I; a 3 mm hole at s = 67 mm on plate 0 (inside its slot) leaves the slot on the arms not on plate 0.
	var holed := AirframeDocument.from_dictionary(plus.to_dictionary())
	var hold0 := ArmClamp.hold(holed, holed.plates[0])
	var gp: Vector2 = hold0["clamp"]
	FrameTools.drill(holed, 0, gp + ((hold0["tip"] as Vector2) - gp).normalized() * 67.0, 3.0)
	var hsg: Array = (WeightSaver.suggest(holed, mats, build)["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return not (x["plates"] as Array).has(0) and float(x["length_mm"]) > 10.0)
	var h_hand := INF
	if hsg.size() >= 1:
		var hc := AirframeDocument.from_dictionary(holed.to_dictionary())
		WeightSaver.apply(hc, hsg[0])
		h_hand = _arm_worst_by_hand(hc, mats, build, int(hsg[0]["plates"][0]))
	out.append(_r("Quad I with a hole on plate 0: the slot elsewhere three one-arm slots (the front pair split), the first 0.9105x -> 0.9376x = the hand worst with a cut arm hit, Fail", hsg.size() == 3 and hsg.all(func(x: Dictionary) -> bool: return int(x["count"]) == 1)
		and absf(float(hsg[0]["arm_after"]) - h_hand) < 1.0e-9 and absf(h_hand - 0.9376) < 1.0e-3 and str(hsg[0]["verdict"]) == WeightSaver.FAIL,
		"%s hand %.4f" % [str(hsg.map(func(x: Dictionary) -> String: return "x%d %.4f->%.4f %s" % [x["count"], x["arm_before"], x["arm_after"], x["verdict"]])), h_hand]))
	# 7. no suggestion breaks a rule (every plate, every suggestion, stock and quad at two thresholds)
	var bad: Array = []
	var n_checked := 0
	for fset in [[plus, rp], [plus, rp6], [quad, rq], [quad, rq6]]:
		for x in fset[1]["suggestions"]:
			for k in (x["plates"] as Array).size():
				n_checked += 1
				var why := _breaks(fset[0], int(x["plates"][k]), x["cuts"][k], float(x["end_radius_mm"]))
				if why != "":
					bad.append(why)
	out.append(_r("no suggestion breaks a rule (web, 1.5 d bolt edge, motor keep-out, bit radius, closed pocket) on any plate", bad.is_empty() and n_checked >= 12, "%d checked, %s" % [n_checked, str(bad.slice(0, 3))]))
	# 8. every suggested slot sits where every push leaves the material under the threshold
	var over: Array = []
	for fset in [[rs, 0.3], [rp, 0.3], [rp6, 0.6], [rq, 0.3], [rq6, 0.6]]:
		for x in fset[0]["suggestions"]:
			if float(x["util_before"]) >= float(fset[1]):
				over.append(float(x["util_before"]))
	out.append(_r("every slot lies where the worst push works the material under the threshold", over.is_empty(), str(over)))
	# 9. suggesting writes nothing
	out.append(_r("finding suggestions leaves the frame exactly as it was", _json(stock) == stock_before and _json(plus) == plus_before))
	# 10. apply, then undo through the editor's history: exactly the frame before; apply adds four normal pockets
	var live := AirframeDocument.from_dictionary(plus.to_dictionary())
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
	# 45 deg weave fix: on the Quad I front slot (two arms), not the stock 5" (four).
	out.append(_r("apply adds one normal pocket per arm (fillable), and undo restores the frame exactly", applied and holes_post - holes_pre == 2 and named == 2 and undone != null and _json(undone) == pre,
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
	# 45 deg weave fix: on the Quad I front slot's own plate (the stock 5" offers no slot to move).
	var c13 := PackedVector2Array()
	var pl13 := int(sg["plates"][0]) if not sg.is_empty() else 0
	if not sg.is_empty():
		var h13 := ArmClamp.hold(plus, plus.plates[pl13])
		var u13: Vector2 = ((h13["tip"] as Vector2) - (h13["clamp"] as Vector2)).normalized()
		var n := Vector2(-u13.y, u13.x)
		var base: PackedVector2Array = sg["cuts"][0]
		var gap := FrameTools._polygon_gap(base, AirframeDocument.plate_outline(plus.plates[pl13]))
		for p in base:
			c13.append(p + n * (gap - 1.0))
	var f13 := _failed(plus, pl13, c13, r)
	out.append(_r("rules: the same slot with 1 mm of web to the edge is refused by the web rule", f13.has("web"), str(f13)))
	# 14. corner: a 1.0 mm wide slot (0.5 mm ends) under the 1/16\" bit's 0.79 mm radius
	var cen := (hold["clamp"] as Vector2) + u * 56.0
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
	# 17. the cases read: your own push included at your inputs, and the two side cases on every side (so a cut arm is still hit)
	var st := PushCases.remembered()
	var vs := WeightSaver.variants(st)
	var own: Array = vs.filter(func(v: Dictionary) -> bool: return str(v["id"]) == PushCases.OWN)
	var pairs: Array = vs.filter(func(v: Dictionary) -> bool: return str(v["id"]) == PushCases.TWO_ARM).map(func(v: Dictionary) -> String: return str(v["inputs"]["pair_side"]))
	var ones: Array = vs.filter(func(v: Dictionary) -> bool: return str(v["id"]) == PushCases.ONE_SIDED).map(func(v: Dictionary) -> String: return str(v["inputs"]["one_side"]))
	pairs.sort()
	ones.sort()
	out.append(_r("cases read: your own push at your inputs, two arms hit first and one-sided thrust on all four sides, crash cases not", own.size() == 1
		and float(own[0]["inputs"]["own_n"]) == float(st["own_n"]) and pairs == ["back", "front", "left", "right"] and ones == pairs
		and vs.size() == PushCases.IDS.size() + 6 and WeightSaver.THRESHOLD_NOTE.contains("your own push included"), "own %d, pairs %s, ones %s, %d" % [own.size(), pairs, ones, vs.size()]))
	# 18. the verdict's reason is in the row's data, worded: the stock 5" frame is already under 1x before the cut
	# 45 deg weave fix: moved to the Quad I tip slot on the left arm (5.6 mm, worst by the frame's 0.561x; the stock 5" offers none).
	var fw: Array = (rp["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return str(x["worst_by"]) == "frame")
	var sf: Dictionary = fw[0] if fw.size() == 1 else {}
	out.append(_r("Quad I left tip slot: the Fail says why in one line: \"frame already under 1x before this cut: <first break>\"", not sf.is_empty()
		and str(sf.get("verdict_why", "")) == "frame already under 1x before this cut: %s" % str(sf["first_before"]) and str(sf["first_before"]) != "", "%d %s" % [fw.size(), str(sf.get("verdict_why", ""))]))
	# 19. Kt by the slot's real end radius: a = w/2 across the stress, rho = w/2 drawn, 1 + 2 sqrt(4.48 / 4.48) = 3.00, and the
	# figure divided by it is the margin AT the slot (its own places after the cut), not the arm's worst at the grip
	var ok19 := (not sg.is_empty() and absf(float(sg["kt"]) - (1.0 + 2.0 * sqrt((w * 0.5) / float(sg["end_radius_mm"])))) < 1.0e-9 and absf(float(sg["kt"]) - 3.0) < 1.0e-9
		and str(sg["kt_text"]).contains("rho = %.2f mm" % float(sg["end_radius_mm"])) and str(sg["kt_text"]).contains("drawn end radius")
		and float(sg["slot_after"]) > float(sg["arm_after"]) and absf(float(sg["arm_after_kt"]) - float(sg["slot_after"]) / 3.0) < 1.0e-9)
	# 45 deg weave fix: on the Quad I front slot.
	out.append(_r("Quad I front: Kt = 1 + 2 sqrt(a / rho) by the drawn end radius = 3.00 (said so), and the Kt margin is the slot's own", ok19,
		"kt %.3f slot %.3f arm %.3f kt-margin %.3f" % [float(sg.get("kt", 0.0)), float(sg.get("slot_after", 0.0)), float(sg.get("arm_after", 0.0)), float(sg.get("arm_after_kt", 0.0))]))
	# 20. the user's target decides Look against Pass: carried through, and the same arm margin is Pass at 1.5x but Look at 2.0x
	var rt := WeightSaver.suggest(stock, mats, build, 0.3, 2.0)
	# (item 15c: the frame and the slot over its Kt are judged too, so both sit above 1.6x here and the arm decides)
	var one := {"arm_after": 1.6, "frame_before": 1.8, "frame_after": 1.8, "arm_after_kt": 1.7}
	out.append(_r("the target margin is the caller's: carried into the answer; arm 1.6x is Pass at a 1.5x target and Look at 2.0x", float(rt["target"]) == 2.0
		and WeightSaver.verdict(one, 1.5) == WeightSaver.PASS and WeightSaver.verdict(one, 2.0) == WeightSaver.LOOK, str(rt["target"])))
	# 21. item 15c, the quad X with 8 mm arms (root and tip, the generator's own parameters, as the controls set them), on the stock
	# 5" build, hand-worked. The largest slot (20.5 mm long, 17.1 mm wide at the arm's root fillet, 4.38 g over two plates): the
	# frame's worst margin after it is an independent recompute (FirstBreak over every case, here) of 0.245x (standoff bending);
	# Kt = 1 + 2 sqrt(a / rho), a = rho = w/2, = 3.00, so the slot holds slot_after / 3 = 1.806 / 3 = 0.602x; the arm 0.732x. The
	# verdict is the worst of the three, 0.245x by the frame: Fail at a 1.0x target (before 15c only "did the cut make the frame
	# worse" was asked of the frame, and the slot's own Kt figure was never judged).
	# 45 deg weave fix: the quad X arms now lie at 45 deg (8 mm quad X offers only 0.24 g slivers); moved to the Quad I with 8 mm
	# arms, along the weave. Its 23.3 mm front slot (two arms, 5.76 g): frame after 0.6375x (standoff bending, recomputed here),
	# arm 0.704x, slot 1.412 / Kt 3.00 = 0.471x: the slot's own Kt figure is the worst, so it decides the Fail (before 15c it was
	# never judged).
	var q8: AirframeDocument = fx["p8"]
	var r8 := WeightSaver.suggest(q8, mats, build, 0.3, 1.0)
	var big8: Array = (r8["suggestions"] as Array).filter(func(x: Dictionary) -> bool: return float(x["grams"]) > 4.0)
	var ok21 := big8.size() >= 1
	var got21 := "none over 4 g: %s" % str((r8["suggestions"] as Array).map(func(x: Dictionary) -> String: return "%s %.1f mm %.2f g fr %.3f arm %.3f kt %.3f %s" % [x["arm"], x["length_mm"], x["grams"], x["frame_after"], x["arm_after"], x["arm_after_kt"], x["verdict"]]))
	if ok21:
		var g8: Dictionary = big8[0]
		var c8 := AirframeDocument.from_dictionary(q8.to_dictionary())
		for k in (g8["plates"] as Array).size():
			FrameTools.pocket(c8, int(g8["plates"][k]), g8["cuts"][k])
		var f_hand := _worst_by_hand(c8, mats, build)
		var a_hand := _arm_worst_by_hand(c8, mats, build, int(g8["plates"][0]))
		var kt_hand := 1.0 + 2.0 * sqrt((float(g8["width_mm"]) * 0.5) / (float(g8["width_mm"]) * 0.5))
		var s_hand := float(g8["slot_after"]) / kt_hand
		var w_hand := minf(f_hand, minf(a_hand, s_hand))
		ok21 = (absf(float(g8["frame_after"]) - f_hand) < 1.0e-9 and absf(f_hand - 0.6375) < 2.0e-3 and absf(s_hand - 0.4706) < 2.0e-3 and absf(kt_hand - 3.0) < 1.0e-9
			and absf(a_hand - 0.7042) < 2.0e-3 and absf(float(g8["worst_after"]) - w_hand) < 1.0e-9 and str(g8["worst_by"]) == "slot" and str(g8["verdict"]) == WeightSaver.FAIL
			and absf(float(g8["length_mm"]) - 23.3) < 0.1 and absf(float(g8["grams"]) - 5.76) < 0.01 and absf(float(g8["arm_after_kt"]) - s_hand) < 1.0e-9 and str(g8["verdict_why"]).contains("Kt"))
		got21 = "%.1f mm %.2f g: frame %.4f (hand %.4f) arm %.4f (hand %.4f) slot/Kt %.4f (hand %.4f) -> %s by %s, '%s'" % [float(g8["length_mm"]), float(g8["grams"]),
			float(g8["frame_after"]), f_hand, float(g8["arm_after"]), a_hand, float(g8["arm_after_kt"]), s_hand, g8["verdict"], g8.get("worst_by"), g8["verdict_why"]]
	out.append(_r("Quad I, 8 mm arms, target 1.0x: the 23.3 mm slot is a Fail by its own slot/Kt 0.471x (hand), frame 0.638x (hand), arm 0.704x", ok21, got21))
	# 22. the slot's own Kt margin decides when it is the worst: arm and frame fine, slot/Kt 0.97x is a Fail; 1.4x is Look at 1.5x
	var sk := {"arm_after": 1.9, "frame_before": 2.5, "frame_after": 2.5, "arm_after_kt": 0.97, "kt": 3.0}
	var sk2 := {"arm_after": 1.9, "frame_before": 2.5, "frame_after": 2.5, "arm_after_kt": 1.4, "kt": 3.0}
	var v22 := WeightSaver.verdict(sk, 1.5)
	var v22b := WeightSaver.verdict(sk2, 1.5)
	sk["verdict"] = v22
	out.append(_r("the slot's own margin over Kt is judged: 0.97x is a Fail, 1.4x is Look at a 1.5x target (arm 1.9x, frame 2.5x)", v22 == WeightSaver.FAIL and v22b == WeightSaver.LOOK
		and str(sk["worst_by"]) == "slot" and WeightSaver.verdict_why(sk, 1.5).contains("Kt"), "%s %s '%s'" % [v22, v22b, WeightSaver.verdict_why(sk, 1.5)]))
	# 23. the frame's worst margin decides when it is the worst, even when the cut did not lower it: frame 0.8x both sides is a Fail,
	# frame 1.2x both sides is Look at a 1.5x target and Pass at 1.0x
	var fk := {"arm_after": 1.9, "frame_before": 0.8, "frame_after": 0.8, "arm_after_kt": 1.9, "kt": 3.0, "first_before": "x", "first_after": "x"}
	var fk2 := {"arm_after": 1.9, "frame_before": 1.2, "frame_after": 1.2, "arm_after_kt": 1.9, "kt": 3.0}
	out.append(_r("the frame's worst margin is judged even when the cut does not lower it: 0.8x Fail; 1.2x Look at 1.5x, Pass at 1.0x",
		WeightSaver.verdict(fk, 1.5) == WeightSaver.FAIL and WeightSaver.verdict(fk2, 1.5) == WeightSaver.LOOK and WeightSaver.verdict(fk2, 1.0) == WeightSaver.PASS,
		"%s %s %s" % [WeightSaver.verdict(fk, 1.5), WeightSaver.verdict(fk2, 1.5), WeightSaver.verdict(fk2, 1.0)]))
	# 24. keep-outs that block every slot are named: the quad X at 0.3 with a stack keep-out laid across each suggested slot (three
	# 0.6 mm holes named stack_*, off the slot's sides so their own bolt rule does not shorten it) leaves no suggestion on those arms, and says why
	# 45 deg weave fix: on the Quad I (the quad X keeps only a 2.9 mm sliver now).
	var ko := AirframeDocument.from_dictionary(plus.to_dictionary())
	for x in rp["suggestions"]:
		for k in (x["plates"] as Array).size():
			_add_stack_across(ko, int(x["plates"][k]), x["cuts"][k], float(x["width_mm"]))
	var rko := WeightSaver.suggest(ko, mats, build, 0.3)
	var nr: Array = rko["no_room"]
	var arms_cut := {}
	for x in rp["suggestions"]:
		arms_cut[str(x["arm"])] = true
	out.append(_r("keep-outs blocking every slot are named: \"no room: blocked by the stack mount\" for each arm, no suggestion left",
		(rko["suggestions"] as Array).is_empty() and nr.size() == arms_cut.size() and nr.size() >= 1 and nr.all(func(t: String) -> bool: return t.contains("no room: blocked by the stack mount")),
		"%d suggestions, %s" % [(rko["suggestions"] as Array).size(), str(nr)]))
	# 25. a new target re-judges a finished search without searching again (the margins do not depend on it)
	var rj := WeightSaver.suggest(q8, mats, build, 0.3, 1.0)
	var before_v: Array = (rj["suggestions"] as Array).map(func(x: Dictionary) -> String: return str(x["verdict"]))
	var fake := {"target": 1.0, "suggestions": [fk2.duplicate()]}
	WeightSaver.rejudge(fake, 1.0)
	var at1 := str(fake["suggestions"][0]["verdict"])
	WeightSaver.rejudge(fake, 1.5)
	out.append(_r("rejudge: frame 1.2x is Pass at 1.0x and Look after the target moves to 1.5x; the 8 mm quad has a Fail row",
		at1 == WeightSaver.PASS and str(fake["suggestions"][0]["verdict"]) == WeightSaver.LOOK and float(fake["target"]) == 1.5 and before_v.has(WeightSaver.FAIL),
		"%s -> %s; q8 %s" % [at1, fake["suggestions"][0]["verdict"], before_v]))
	return out


## Three 0.6 mm holes named stack_* around a slot `cut` of width `w` on `plate_index`: two beyond one side at its ends, one beyond the other
## side at its middle, so their hull (the stack keep-out) lies across the slot while each hole is 1.5 d + clear of the slot's edge.
static func _add_stack_across(doc: AirframeDocument, plate_index: int, cut: PackedVector2Array, w: float) -> void:
	var c := FrameTools.centre_of(cut)
	var far := c
	for p in cut:
		if p.distance_to(c) > far.distance_to(c):
			far = p
	var u := (far - c).normalized()
	var n := Vector2(-u.y, u.x)
	var half := far.distance_to(c)
	var off := w * 0.5 + 1.2
	var plate: Dictionary = doc.plates[plate_index]
	var holes: Array = plate.get("holes", [])
	var names := FrameTools.hole_names(plate)
	var k := 0
	for at in [c + u * half * 0.8 + n * off, c - u * half * 0.8 + n * off, c - n * off]:
		var pts := PackedVector2Array()
		for i in 16:
			pts.append(at + Vector2.from_angle(TAU * i / 16.0) * 0.3)
		holes.append(AirframeDocument.flatten(PlateLayers.cw(pts)))
		names.append("stack_ko_%d" % k)
		k += 1
	plate["holes"] = holes
	plate[FrameTools.NAMES_KEY] = names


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
