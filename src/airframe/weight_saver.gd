class_name WeightSaver
extends RefCounted
## The weight saver (frame work item 15), the back end: where a drawn frame carries little load, a cutout that may come out, what
## it saves and what it costs in strength. Nothing here writes to a frame unless `apply` is called; the screen calls it only on
## the user's "Apply". No UI here.
##
## ## How a region is found
##
## The strength map (`StrengthMap.profile`, the stresses `PushCases` computes) gives the stress at every measured place of every
## distinct plate arm. Over every push case, your own push included, the WORST utilisation of a place is its highest stress over the
## material's limit. A run of places all under `threshold` (a user setting; the default is the app's own choice, not a sourced
## figure) and not already cut is a candidate. Crash cases are not included (they would need a second load model here); the
## body plates are not mapped across their area (`BodyPlates` works them only at cuts and spots), so they are listed as not
## calculable, never as free material.
##
## ## The cutout and its rules
##
## A round-ended slot on the arm's own axis (grip to motor end), the same on every arm of the distinct arm. It must keep:
##   - a web of `FrameTools.MIN_WEB_MM` (an assumption, labelled there) to the outline and to every pocket or slot;
##   - the bolt edge rule (`HardwareMass.EDGE_DISTANCE_RATIO` x d, item 6) from the centre of every round hole to the cutout;
##   - out of the keep-out zones: the motor pattern (the hull of the motor's bore and screw holes), any stack mount pattern, any
##     battery strap slot, and every standoff hole (by the bolt rule);
##   - an end radius no smaller than the cutting bit's radius (`AirframeDocument.cutting_bit_mm`, the making rules).
## `rules` re-checks a finished cutout on the real polygons; a suggestion is offered only when every rule passes.
##
## ## What a suggestion costs, worked out again
##
## The cutout is applied to a copy of the frame, and every push case is evaluated again from the drawing (`PushCases.plate_arms`,
## `StrengthMap`, `FirstBreak.for_answer`: arms, joints, body plates and standoffs). Reported: the frame's worst margin and what
## breaks first, before and after; the cut arm's own worst margin before and after; the arm's first bending mode (`ArmBeam.
## resonance_hz`, item 10) before and after; Kt by the slot's drawn end radius (`BodyPlates.kt`, `KT_TEXT`, an upper estimate) and
## the margin at the slot itself divided by it. A suggestion whose cutout leaves the arm, or the frame where the cut made it worse,
## under 1x is a Fail and is listed, not hidden.

const DEFAULT_THRESHOLD := 0.3
const THRESHOLD_MIN := 0.05
const THRESHOLD_MAX := 0.9
const THRESHOLD_LABEL := "Low-load threshold (share of the material's limit, the app's choice, not sourced)"
const THRESHOLD_NOTE := "A place counts as carrying little load when its highest stress over every push case (your own push included, at the force you set on the Tests tab; crash cases are not) is under this share of its material's limit. 0.3 is the app's own starting point, not a published rule: change it."
## Shortest slot worth offering (between its end centres), mm. The app's choice.
const MIN_LENGTH_MM := 3.0
## Width steps tried when the exact rule check refuses a cutout, mm.
const WIDTH_STEP_MM := 0.5
const MAX_TRIES := 60
## Half-millimetre trims tried from each end when the exact check refuses the analytic piece.
const TRIM_STEPS := 16
## Where the slot may start: this far past the grip (the held part of the arm is not mapped by the strength map).
const GRIP_CLEAR_MM := 0.0

const PASS := "pass"
const LOOK := "look"
const FAIL := "fail"
const WORDS := {PASS: "Pass", LOOK: "Look at this", FAIL: "Fail"}

const GREY_BODY := "Body plates: not calculable here. Their stress is worked only at cuts and spots, not as a map across the plate, so a low-load region cannot be found."
const GREY_HELD := "The part of each arm held between the plates: not mapped by the strength map, so not offered."
const GREY_CRASH := "Crash cases: not included in the low-load search or the margins below (push cases only)."
const KT_TEXT := "Kt = 1 + 2 sqrt(a / rho), Inglis by the slot's drawn end radius: a = %.2f mm (half the width, across the bending stress), rho = %.2f mm. That is a round hole's 3. The slot lies along the stress, so the peak sits at its sides and the real factor is lower: an upper estimate, a pulling factor used for bending, and an isotropic factor on woven carbon."
const GREY_TUBE := "Tube arms: a pocket in a tube is not modelled."

## A test seam: names one deliberately wrong step (tests/test_weight_saver.gd). Always "" in the app.
static var plant := ""


static func clamp_threshold(v: Variant) -> float:
	var f := float(v) if (v is float or v is int) else DEFAULT_THRESHOLD
	if is_nan(f):
		return DEFAULT_THRESHOLD
	return clampf(f, THRESHOLD_MIN, THRESHOLD_MAX)


## Every push case (`variants`: your own push included, the side cases on every side), evaluated on `doc`: `{known, reason, cases: [{id, answer, map, fb}], arms, worst, which, text, case,
## arm_times: [per distinct arm], f1_hz: [per distinct arm], util: [per distinct arm: PackedFloat64Array over the profile's places]}`.
## `evaluate` is pure in its inputs (the drawing, the materials, the build's push context, the remembered push choices and the planted
## errors), and one search calls it once for the frame and once per costed cut, each a fraction of a second. Its answers are kept by
## those inputs, so pressing Find again on an unchanged design, or re-costing a cut already costed, reads the figures already worked
## instead of working every push case again. Any edit changes the drawing and so the key; nothing stale can be read back.
const _MEMO_MAX := 64
static var _memo := {}


static func forget() -> void:
	_memo.clear()


static func _memo_key(doc: AirframeDocument, mats: FrameMaterials, ctx: Dictionary, build: Build) -> String:
	var parts := [JSON.stringify(doc.to_dictionary()), var_to_str(mats.by_id).hash(), var_to_str(ctx), var_to_str(JointStrength.with_motor(ctx, build)),
		var_to_str(PushCases.remembered()), plant, ArmBeam.plant]
	return var_to_str(parts).sha256_text()


static func evaluate(doc: AirframeDocument, mats: FrameMaterials, build: Build) -> Dictionary:
	if doc == null or build == null or mats == null:
		return _evaluate(doc, mats, build)
	var ctx := PushCases.context_of_build(build)
	var key := _memo_key(doc, mats, ctx, build)
	if _memo.has(key):
		return _memo[key]
	var out := _evaluate(doc, mats, build)
	if _memo.size() >= _MEMO_MAX:
		_memo.clear()
	_memo[key] = out
	return out


static func _evaluate(doc: AirframeDocument, mats: FrameMaterials, build: Build) -> Dictionary:
	var out := {"known": false, "reason": "", "cases": [], "arms": [], "worst": INF, "which": "", "text": "", "case": "", "arm_times": [], "f1_hz": [], "util": [], "s_mm": [], "cut": []}
	if doc == null or build == null:
		out["reason"] = "not computed: needs a drawn frame and a complete build (its weight and thrust)"
		return out
	var ctx := PushCases.context_of_build(build)
	if not bool(ctx.get("known", false)):
		out["reason"] = "not computed: needs a complete build (motors, props, battery)"
		return out
	var arms := PushCases.plate_arms(doc, mats)
	if arms.is_empty():
		out["reason"] = "not computed: this frame has no plate arm"
		return out
	out["arms"] = arms
	var jctx := JointStrength.with_motor(ctx, build)
	var state := PushCases.remembered()
	for ai in arms.size():
		(out["arm_times"] as Array).append(INF)
		(out["f1_hz"] as Array).append((arms[ai]["beam"] as ArmBeam).resonance_hz())
		(out["util"] as Array).append(PackedFloat64Array())
		(out["s_mm"] as Array).append(PackedFloat64Array())
		(out["cut"] as Array).append([])
	for v in variants(state):
		var id := str(v["id"])
		var ans := PushCases.evaluate(id, ctx, arms, v["inputs"])
		var map := StrengthMap.of_answer(ans)
		var fb := FirstBreak.for_answer(doc, mats, jctx, ans)
		(out["cases"] as Array).append({"id": id, "side": str(v["side"]), "answer": ans, "map": map, "fb": fb})
		if not fb.is_empty() and float(fb["times"]) < float(out["worst"]):
			out["worst"] = float(fb["times"])
			out["which"] = str(fb["which"])
			out["text"] = str(fb["text"])
			out["case"] = str(id)
		if not bool(map.get("known", false)):
			continue
		for ai in (map["arms"] as Array).size():
			# One arm hits first: every distinct arm is worked with its own impact (PushCases gives each its own force); the map
			# names only the weakest as "pushed", but after a partial cut that is often a different arm, and a real hit lands on
			# any arm. So every arm here is the one that is hit, in turn (the planted error keeps the map's single arm).
			if (map["unpushed"] as Array).has(ai):
				continue
			if plant == "pushed_arm_only" and int(map["pushed_arm"]) >= 0 and ai != int(map["pushed_arm"]):
				continue
			var prof: Dictionary = map["arms"][ai]["profile"]
			# A case that splits the arms (one side, two arms) lists sub-models; each shares its distinct arm's beam.
			var g := _group_of(arms, map["arms"][ai]["arm"])
			if not bool(prof["known"]) or g < 0:
				continue
			var own := float(map["arms"][ai].get("times", NAN))
			var tmin := own if not is_nan(own) else INF
			for t in prof["times"]:
				tmin = minf(tmin, float(t))
			out["arm_times"][g] = minf(float(out["arm_times"][g]), tmin)
			if not bool(prof["strength_known"]):
				continue
			var u: PackedFloat64Array = out["util"][g]
			var st: PackedFloat64Array = prof["stress_mpa"]
			if u.size() != st.size():
				u = PackedFloat64Array()
				u.resize(st.size())
				u.fill(0.0)
				out["s_mm"][g] = (prof["s_mm"] as PackedFloat64Array).duplicate()
				out["cut"][g] = (prof["cut"] as Array).duplicate()
			# The map's own limit for this arm's direction on the sheet (45 deg to the weave reads the 45-degree record).
			var lim := float(prof["strength_mpa"])
			if plant == "old_figure" and (map["arms"][ai]["arm"] as Dictionary).has("beam"):
				var b0: ArmBeam = map["arms"][ai]["arm"]["beam"]
				lim = b0.materials.strength_mpa(b0.material_id)
			for i in st.size():
				u[i] = maxf(u[i], st[i] / lim)
			out["util"][g] = u
	out["known"] = not (out["cases"] as Array).is_empty()
	return out


## Every case the search reads, with the inputs it is read at: `[{id, side, inputs}]`. Your own push is included, at the force you set
## on the Tests tab. The cases that push one side or a pair of arms (one-sided thrust, two arms hit first) are read on EVERY side, not
## only the side you chose, so whichever arm a cut weakens is still the one hit in one of them. Crash cases are not included.
static func variants(state: Dictionary) -> Array:
	var out: Array = []
	for id in PushCases.IDS:
		if plant == "own_left_out" and id == PushCases.OWN:
			continue
		var key := "pair_side" if id == PushCases.TWO_ARM else ("one_side" if id == PushCases.ONE_SIDED else "")
		if key == "" or plant == "chosen_side_only":
			out.append({"id": str(id), "side": "", "inputs": state})
			continue
		for side in PushCases.SIDES:
			var inp := state.duplicate()
			inp[key] = side
			out.append({"id": str(id), "side": str(side), "inputs": inp})
	return out


## The holes of a plate as keep-out objects: `[{index, name, kind: "round"|"web"|"motor"|"stack"|"strap", points, centre, d_mm,
## clear_mm}]`. A round hole that is not a pocket keeps the bolt edge rule from its centre; any other cut keeps the web.
static func keep_outs(plate: Dictionary) -> Array:
	var out: Array = []
	var holes := AirframeDocument.plate_holes(plate)
	var names := FrameTools.hole_names(plate)
	var slots := {}
	for hi in holes.size():
		if bool(StrapSlots.measure(holes[hi])["is_slot"]) and not FrameTools.is_pocket(plate, hi):
			slots[hi] = true
	var motor := PackedVector2Array()
	var stack := PackedVector2Array()
	for hi in holes.size():
		var pts: PackedVector2Array = holes[hi]
		var nm := str(names[hi])
		var c := FrameTools.centre_of(pts)
		var d := FrameTools._diameter(pts)
		var is_round := _is_round(pts) and not FrameTools.is_webbed(plate, hi)
		var kind := "round" if is_round else "web"
		if slots.has(hi):
			kind = "strap"
		if nm.begins_with("motor_"):
			motor.append_array(pts)
		if nm.contains("stack"):
			stack.append_array(pts)
		var clear := HardwareMass.EDGE_DISTANCE_RATIO * d if kind == "round" else FrameTools.MIN_WEB_MM
		if plant == "no_bolt_rule" and kind == "round":
			clear = FrameTools.MIN_WEB_MM
		out.append({"index": hi, "name": nm, "kind": kind, "points": pts, "centre": c, "d_mm": d, "clear_mm": clear})
	if motor.size() >= 3 and plant != "no_motor_keepout":
		out.append({"index": -1, "name": "the motor pattern", "kind": "motor", "points": Geometry2D.convex_hull(motor), "centre": Vector2.ZERO, "d_mm": 0.0, "clear_mm": FrameTools.MIN_WEB_MM})
	if stack.size() >= 3:
		out.append({"index": -1, "name": "the stack mount", "kind": "stack", "points": Geometry2D.convex_hull(stack), "centre": Vector2.ZERO, "d_mm": 0.0, "clear_mm": FrameTools.MIN_WEB_MM})
	return out


static func _group_of(arms: Array, model: Dictionary) -> int:
	for g in arms.size():
		if arms[g]["beam"] == model.get("beam", null):
			return g
	return -1


static func _is_round(pts: PackedVector2Array) -> bool:
	if pts.size() < 8:
		return false
	var c := FrameTools.centre_of(pts)
	var lo := INF
	var hi := 0.0
	for p in pts:
		lo = minf(lo, p.distance_to(c))
		hi = maxf(hi, p.distance_to(c))
	return hi > 0.0 and (hi - lo) / hi < 0.05


## Every rule a cutout `cut` on plate `plate_index` must keep: `[{rule, name, ok, value_mm, need_mm}]`. Never writes.
## `end_radius_mm` is the slot's end radius (the smallest corner radius of the cutout).
static func rules(doc: AirframeDocument, plate_index: int, cut: PackedVector2Array, end_radius_mm: float) -> Array:
	var out: Array = []
	var plate: Dictionary = doc.plates[plate_index]
	var outline := AirframeDocument.plate_outline(plate)
	var closed := true
	for p in cut:
		closed = closed and Geometry2D.is_point_in_polygon(p, outline)
	out.append({"rule": "closed", "name": "inside the plate", "ok": closed, "value_mm": NAN, "need_mm": NAN})
	var web := FrameTools._polygon_gap(cut, outline) if closed else 0.0
	var web_need := 0.0 if plant == "no_web_rule" else FrameTools.MIN_WEB_MM
	out.append({"rule": "web", "name": "web to the plate's edge", "ok": web >= web_need - 1.0e-6, "value_mm": web, "need_mm": FrameTools.MIN_WEB_MM})
	for k in keep_outs(plate):
		var pts: PackedVector2Array = k["points"]
		var crosses := not Geometry2D.intersect_polygons(PlateLayers.ccw(cut), PlateLayers.ccw(pts)).is_empty()
		var value := 0.0
		var rule := "web"
		if str(k["kind"]) == "round":
			rule = "edge"
			value = 0.0 if Geometry2D.is_point_in_polygon(k["centre"], cut) else PolygonProps.distance_to_boundary(cut, k["centre"])
		elif not crosses:
			value = FrameTools._polygon_gap(cut, pts)
		if str(k["kind"]) in ["motor", "stack", "strap"]:
			rule = "keep_out"
		var need := float(k["clear_mm"])
		var label := str(k["name"]) if str(k["name"]) != "" else "a hole"
		if str(k["kind"]) == "round":
			label = "%s (%.1f mm hole, %.1fx d from its centre)" % [label.replace("_", " "), float(k["d_mm"]), HardwareMass.EDGE_DISTANCE_RATIO]
		out.append({"rule": rule, "name": label, "ok": not crosses and value >= need - 1.0e-6, "value_mm": value, "need_mm": need})
	var bit_r := float(doc.cutting_bit_mm) * 0.5
	out.append({"rule": "corner", "name": "corner radius vs the cutting bit", "ok": end_radius_mm >= bit_r - 1.0e-9, "value_mm": end_radius_mm, "need_mm": bit_r})
	var v := FrameTools.pocket_verdict(doc, plate_index, cut) if plant != "no_web_rule" else FrameTools.ok()
	out.append({"rule": "pocket", "name": "a closed pocket the editor accepts", "ok": bool(v["ok"]), "value_mm": NAN, "need_mm": NAN, "why": str(v["reason"])})
	return out


static func rules_ok(list: Array) -> bool:
	for r in list:
		if not bool(r["ok"]):
			return false
	return true


## The slot on one arm plate: from `s0` to `s1` mm from the grip along the plate's own grip-to-motor axis, `width_mm` across.
static func slot_on(doc: AirframeDocument, plate_index: int, s0: float, s1: float, width_mm: float) -> PackedVector2Array:
	var hold := ArmClamp.hold(doc, doc.plates[plate_index])
	var g: Vector2 = hold["clamp"]
	var u: Vector2 = ((hold["tip"] as Vector2) - g).normalized()
	return FrameTools.slot_pocket(g + u * s0, g + u * s1, width_mm)


## The interval of end-centre positions [lo, hi] on the axis that the round keep-outs leave for a slot of half-width r, inside
## the run [a, b]: the largest free piece. Analytic (a point's distance to a segment), then checked exactly by `rules`.
static func _free_piece(doc: AirframeDocument, plate_index: int, a: float, b: float, r: float) -> Vector2:
	var hold := ArmClamp.hold(doc, doc.plates[plate_index])
	var g: Vector2 = hold["clamp"]
	var u: Vector2 = ((hold["tip"] as Vector2) - g).normalized()
	var n := Vector2(-u.y, u.x)
	var blocked: Array = []
	for k in keep_outs(doc.plates[plate_index]):
		var pts: PackedVector2Array = k["points"]
		var reach := r + float(k["clear_mm"])
		var lo := INF
		var hi := -INF
		var near := false
		for p in pts:
			# A round hole counts from its centre (the bolt rule); any other cut from each point of its outline (the web).
			var rel: Vector2 = (k["centre"] as Vector2) - g if str(k["kind"]) == "round" else p - g
			var s := rel.dot(u)
			var e := absf(rel.dot(n))
			if e < reach:
				var dd := sqrt(reach * reach - e * e)
				lo = minf(lo, s - dd)
				hi = maxf(hi, s + dd)
				near = true
			if str(k["kind"]) == "round":
				break
		if near:
			blocked.append(Vector2(lo, hi))
	blocked.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var best := Vector2(1.0, 0.0)
	var start := a
	for iv in blocked:
		if iv.y <= start:
			continue
		if iv.x > start and minf(iv.x, b) - start > best.y - best.x:
			best = Vector2(start, minf(iv.x, b))
		start = maxf(start, iv.y)
		if start >= b:
			break
	if b - start > best.y - best.x:
		best = Vector2(start, b)
	return best


## The suggestions for `doc`: `{known, reason, threshold, before, suggestions, grey}`. Each suggestion: `{id, arm, arm_index, plates,
## cuts, s0, s1, width_mm, length_mm, end_radius_mm, area_mm2, count, grams, density, density_source, thickness_mm, util_before,
## frame_before, frame_after, first_before, first_after, which_after, arm_before, arm_after, kt, arm_after_kt, f1_before, f1_after,
## rules, verdict}`. `target` is the user's own margin target (the Tests tab's), which decides Look against Pass.
static func suggest(doc: AirframeDocument, mats: FrameMaterials, build: Build, threshold: float = DEFAULT_THRESHOLD, target: float = FrameTestReport.DEFAULT_TARGET) -> Dictionary:
	threshold = clamp_threshold(threshold)
	var out := {"known": false, "reason": "", "threshold": threshold, "target": target, "before": {}, "suggestions": [], "grey": [GREY_HELD, GREY_BODY, GREY_CRASH], "no_room": [], "why_none": ""}
	var before := evaluate(doc, mats, build)
	out["before"] = before
	if not bool(before["known"]):
		out["reason"] = str(before["reason"])
		return out
	out["known"] = true
	var arms: Array = before["arms"]
	var any_run := false
	for ai in arms.size():
		var arm: Dictionary = arms[ai]
		if str(arm.get("kind", "")) != "plate":
			(out["grey"] as Array).append(GREY_TUBE)
			continue
		var u: PackedFloat64Array = before["util"][ai]
		var s: PackedFloat64Array = before["s_mm"][ai]
		var cut: Array = before["cut"][ai]
		if u.is_empty():
			(out["grey"] as Array).append("%s: no strength figure for its material, so its load share cannot be said." % str(arm["name"]).capitalize())
			continue
		var p0 := int(arm["plates"][0])
		var plate: Dictionary = doc.plates[p0]
		var t_mm := AirframeDocument.plate_thickness_mm(plate)
		# Runs of uncut places all under the threshold.
		var runs: Array = []
		var i := 0
		while i < u.size():
			var lim := threshold * (2.0 if plant == "threshold_doubled" else 1.0)
			if u[i] < lim and not bool(cut[i]) and s[i] >= GRIP_CLEAR_MM:
				var j := i
				while j + 1 < u.size() and u[j + 1] < lim and not bool(cut[j + 1]):
					j += 1
				runs.append(Vector2i(i, j))
				i = j + 1
			else:
				i += 1
		for run in runs:
			if s[run.y] - s[run.x] >= MIN_LENGTH_MM:
				any_run = true
			var a := s[run.x]
			var b := s[run.y]
			# The narrowest width the profile measured along the run (the arm as drawn, nothing cut there).
			var gross_min := _run_widths(before, ai, run)
			var w := gross_min - 2.0 * FrameTools.MIN_WEB_MM 
			# Every width from the widest the webs allow down to the cutting bit; the largest slot that keeps every rule is offered.
			var found := {}
			var blocked: Array = []   # the keep-outs that refused a slot on this run (names), for "no room: blocked by ..."
			var best_area := 0.0
			for _try in MAX_TRIES:
				if w < float(doc.cutting_bit_mm):
					break
				var r := w * 0.5
				var piece := _free_piece(doc, p0, a + r, b - r, r)
				var area := (piece.y - piece.x) * w + PI * r * r
				# The analytic piece counts a cut's outline by its points; the exact check may still refuse it near a long edge
				# (the motor pattern's hull), so the slot is shortened from either end, half a millimetre at a time, until it passes.
				var trim := 0
				while piece.y - piece.x >= MIN_LENGTH_MM and area > best_area and trim < 2 * TRIM_STEPS:
					var c := slot_on(doc, p0, piece.x, piece.y, w)
					var rl := rules(doc, p0, c, r)
					if rules_ok(rl) or plant == "skip_rules":
						found = {"s0": piece.x, "s1": piece.y, "w": w, "rules": rl}
						best_area = area
						break
					for x in rl:
						if not bool(x["ok"]) and str(x["rule"]) == "keep_out" and not blocked.has(str(x["name"])):
							blocked.append(str(x["name"]))
					if trim < TRIM_STEPS:
						piece.y -= WIDTH_STEP_MM
					else:
						piece = Vector2(piece.x + WIDTH_STEP_MM, piece.y + WIDTH_STEP_MM * float(TRIM_STEPS)) if trim == TRIM_STEPS else Vector2(piece.x + WIDTH_STEP_MM, piece.y)
					area = (piece.y - piece.x) * w + PI * r * r
					trim += 1
				w -= WIDTH_STEP_MM
			if found.is_empty():
				var said := "%s: no room: blocked by %s" % [str(arm["name"]).capitalize(), ", ".join(PackedStringArray(blocked))]
				if not blocked.is_empty() and plant != "no_room_hidden" and not (out["no_room"] as Array).has(said):
					(out["no_room"] as Array).append(said)
				continue
			(out["suggestions"] as Array).append(_costed(doc, mats, build, before, ai, found, t_mm, target, u, s))
	# Nothing offered and no run long enough for a slot anywhere: the physics, not a fault (item 22: a 45-deg arm on the 0/90 sheet
	# is rated at its 45-deg strength, so a stock 5" arm works above the threshold almost everywhere). Said, so the panel can say why.
	if (out["suggestions"] as Array).is_empty() and not any_run and plant != "why_none_hidden":
		out["why_none"] = why_none_text(threshold)
	var n := 1
	for sg in out["suggestions"]:
		sg["id"] = n
		n += 1
	return out


## Why nothing is offered when no place is lightly loaded: the share in whole percent.
static func why_none_text(threshold: float) -> String:
	return "no material below %d %% of its limit in every push" % roundi(threshold * 100.0)


## The narrowest width the strength map measured across a run of places, mm.
static func _run_widths(before: Dictionary, ai: int, run: Vector2i) -> float:
	var arm: Dictionary = before["arms"][ai]
	var beam: ArmBeam = arm["beam"]
	var s: PackedFloat64Array = before["s_mm"][ai]
	var lo := INF
	for k in range(run.x, run.y + 1):
		lo = minf(lo, beam.width_at(s[k] * 0.001) * 1000.0)
	return lo


static func _costed(doc: AirframeDocument, mats: FrameMaterials, build: Build, before: Dictionary, ai: int, found: Dictionary, t_mm: float, target: float,
		u: PackedFloat64Array, s: PackedFloat64Array) -> Dictionary:
	var arm: Dictionary = before["arms"][ai]
	var beam: ArmBeam = arm["beam"]
	var s0 := float(found["s0"])
	var s1 := float(found["s1"])
	var w := float(found["w"])
	var cuts: Array = []
	var area := 0.0
	for pi in arm["plates"]:
		var c := slot_on(doc, int(pi), s0, s1, w)
		cuts.append(c)
		area = absf(PolygonProps.area(c))
	var count := (arm["plates"] as Array).size()
	var rho := mats.density(beam.material_id)
	var grams := area * t_mm * 1.0e-9 * rho * 1000.0 * float(count)
	if plant == "grams_one_arm":
		grams /= float(count)
	var ub := 0.0
	for k in s.size():
		if s[k] >= s0 - w * 0.5 and s[k] <= s1 + w * 0.5:
			ub = maxf(ub, u[k])
	var sg := {"arm": str(arm["name"]), "arm_index": ai, "plates": (arm["plates"] as Array).duplicate(), "cuts": cuts, "s0": s0, "s1": s1,
		"width_mm": w, "length_mm": s1 - s0 + w, "end_radius_mm": w * 0.5, "area_mm2": area, "count": count, "grams": grams, "density": rho,
		"density_source": str(mats.get_material(beam.material_id).get("source", "")), "thickness_mm": t_mm, "util_before": ub, "rules": found["rules"]}
	var copy := AirframeDocument.from_dictionary(doc.to_dictionary())
	apply(copy, sg)
	var after := evaluate(copy, mats, build) if plant != "no_recompute" else before
	sg["frame_before"] = float(before["worst"])
	sg["frame_after"] = float(after["worst"])
	sg["first_before"] = str(before["text"])
	sg["first_after"] = str(after["text"])
	sg["which_after"] = str(after["which"])
	sg["case_after"] = str(after["case"])
	# The cut arm after the cut: the distinct arm that holds the same plate (cutting can regroup the arms).
	var ga := -1
	for g in (after["arms"] as Array).size():
		if (after["arms"][g]["plates"] as Array).has(int(arm["plates"][0])):
			ga = g
	sg["arm_index_after"] = ga
	sg["arm_before"] = float(before["arm_times"][ai])
	sg["arm_after"] = float(after["arm_times"][ga]) if ga >= 0 else NAN
	sg["f1_before"] = float(before["f1_hz"][ai])
	sg["f1_after"] = float(after["f1_hz"][ga]) if ga >= 0 else NAN
	# Kt by the slot's real drawn end radius (the form item 7 uses for a slot across the stress): Inglis' tip-radius form 1 + 2 sqrt(a / rho), a = w/2 the
	# half-width across the bending stress, rho = w/2 the end radius, so 3.0, the round hole's. The slot lies along the stress,
	# which lowers the real factor (the peak is at the slot's sides), so 3.0 is an upper estimate; the ellipse of the slot's
	# extents (1 + 2 a / b) would give less but is not a bound for a straight-sided slot.
	var r_end := w * 0.5
	var kt := BodyPlates.kt(w * 0.5, r_end) if plant != "kt_ellipse" else BodyPlates.kt_ellipse(w * 0.5, (s1 - s0 + w) * 0.5)
	sg["kt"] = kt
	sg["kt_text"] = KT_TEXT % [w * 0.5, r_end]
	# The margin AT the slot (not the arm's worst, which is at the grip): the slot's own places after the cut, divided by Kt.
	var slot_times := INF
	if ga >= 0:
		var ua: PackedFloat64Array = after["util"][ga]
		var sa: PackedFloat64Array = after["s_mm"][ga]
		for k in mini(ua.size(), sa.size()):
			if sa[k] >= s0 - r_end and sa[k] <= s1 + r_end and ua[k] > 0.0:
				slot_times = minf(slot_times, 1.0 / ua[k])
	sg["slot_after"] = slot_times if slot_times < INF else NAN
	sg["arm_after_kt"] = float(sg["slot_after"]) / kt if kt > 0.0 else NAN
	sg["verdict"] = verdict(sg, target)
	sg["verdict_why"] = verdict_why(sg, target)
	return sg


## The verdict's reason in one line, shown in the row beside the verdict (never only in a footnote). It names the figure that
## decided the verdict (`worst_by`): the frame's worst margin after the cut, the cut arm's, or the slot's own margin over its Kt.
static func verdict_why(sg: Dictionary, target: float) -> String:
	if plant == "why_hidden":
		return ""
	var ab := float(sg.get("arm_before", NAN))
	var aa := float(sg["arm_after"])
	var fb := float(sg["frame_before"])
	var by := str(sg.get("worst_by", "arm"))
	var m := PushCases.times_number(float(sg.get("worst_after", aa)))
	match str(sg["verdict"]):
		FAIL:
			if is_nan(aa):
				return "the cut arm could not be worked out again"
			if by == "slot":
				return "the slot itself, at its Kt of %.2f, holds only %sx" % [float(sg.get("kt", NAN)), m]
			if by == "frame" and fb < 1.0:
				return "frame already under 1x before this cut: %s" % str(sg.get("first_before", ""))
			if by == "frame":
				return "this cut takes the frame under 1x: %s" % str(sg.get("first_after", ""))
			if ab < 1.0:
				return "this arm already under 1x before this cut (%sx)" % PushCases.times_number(ab)
			return "this cut takes the arm under 1x"
		LOOK:
			if float(sg.get("worst_after", aa)) < target:
				var what := {"frame": "the frame", "arm": "the arm", "slot": "the slot (at its Kt)"}
				return "%s ends at %sx, under your target margin of %sx" % [what.get(by, "the arm"), m, PushCases.times_number(target)]
			return "this cut lowers the frame's worst margin"
	return "the frame, the arm and the slot (at its Kt) all keep your target margin of %sx, and the frame does not get weaker" % PushCases.times_number(target)


## The figure a suggestion is judged by: the worst of the frame's worst margin after the cut (every push case, your own included,
## the hit on the cut arm among them), the cut arm's worst margin after, and the slot's own margin over its Kt. `[value, by]`.
static func worst_after(sg: Dictionary) -> Array:
	var cands := [["arm", float(sg["arm_after"])]]
	if plant != "verdict_no_frame":
		cands.append(["frame", float(sg["frame_after"])])
	if plant != "verdict_no_kt":
		cands.append(["slot", float(sg.get("arm_after_kt", NAN))])
	var best := [INF, "arm"]
	for c in cands:
		var v := float(c[1])
		if is_nan(v):
			continue
		if v < float(best[0]):
			best = [v, str(c[0])]
	return best


## Fail when the worst figure (`worst_after`) is under 1x or the cut arm cannot be worked out; Look when it is under the Tests
## tab's target or the cut lowered the frame's worst margin; else Pass.
static func verdict(sg: Dictionary, target: float) -> String:
	var arm_after := float(sg["arm_after"])
	var fb := float(sg["frame_before"])
	var fa := float(sg["frame_after"])
	var worse := fa < fb * (1.0 - 1.0e-9)
	var w := worst_after(sg)
	sg["worst_after"] = float(w[0])
	sg["worst_by"] = str(w[1])
	if plant == "fail_hidden":
		return PASS
	if is_nan(arm_after) or float(w[0]) < 1.0:
		return FAIL
	if float(w[0]) < target or worse:
		return LOOK
	return PASS


## Re-judges every suggestion of a `suggest` result against a new target (nothing is worked out again: the margins do not depend
## on it). The Tests tab's target can change after a search.
static func rejudge(result: Dictionary, target: float) -> void:
	result["target"] = target
	for sg in result.get("suggestions", []):
		sg["verdict"] = verdict(sg, target)
		sg["verdict_why"] = verdict_why(sg, target)


## Writes the suggestion's cutout onto every arm plate it names, as normal pockets (`FrameTools.pocket`, the editor's own pocket
## path, so each can be edited or filled back in). True when every one went in; on any refusal the document is left as it was.
static func apply(doc: AirframeDocument, sg: Dictionary) -> bool:
	var snapshot := doc.to_dictionary()
	var plates: Array = sg["plates"]
	for k in plates.size():
		var res := FrameTools.pocket(doc, int(plates[k]), sg["cuts"][k])
		if not bool(res["ok"]):
			var back := AirframeDocument.from_dictionary(snapshot)
			doc.plates = back.plates
			return false
		if plant == "apply_one_arm":
			break
	return true
