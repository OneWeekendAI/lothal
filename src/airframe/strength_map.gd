class_name StrengthMap
extends RefCounted
## The strength map (frame work item 4), the back end: how hard each place along each arm works under the chosen push. No UI here.
##
## It adds NO physics. The stress at every place is the one `PushCases` already computes: `PushCases.plate_profile` for a plate arm and
## `TubeBeam.stress_pa_at` for a tube arm, from the same beam, sections and moments (the motor's torque and the sideways cases
## included). The highest value of a profile is therefore the push case's "highest stress", and its place the case's "where": not
## two sums that agree, one sum read twice. The tests hold that for every case.
##
## ## What is and is not covered
##
## The beam covers the free length of an arm, from the grip to the motor end. The held part of the arm, the centre plates, the corners,
## the bolt holes as bolt holes, the standoffs and a tube joint with no rated moment are not covered: they are "not checked yet" and
## are never given a value that could read as safe (items 6 to 8 of the frame series will fill them in). `unchecked` says so.
##
## ## The weak points
##
## `weak_points` lists the few worst places of one arm: the highest stress, the grip, the narrowest part, the ends of slots and
## holes, each with its distance from the grip, the width of material left there, the stress and how many times over it holds.
## Neighbours closer than `MERGE_FRACTION` of the free length are one place, kept at their highest stress.
##
## ## The two scales
##
## `COMPARE_PLACES` is each place's stress over the highest in this frame, so the pattern shows however gentle the push (at full
## throttle an arm uses about 4% of its limit); `COMPARE_LIMIT` is the stress over the material's limit, 0 to 1, and over 1 means it
## breaks. A material with no strength figure has no limit scale: `limit_available` is false and the places scale is used.

const COMPARE_PLACES := "places"
const COMPARE_LIMIT := "limit"

## Places closer than this fraction of the free length count as one.
const MERGE_FRACTION := 0.08
## Most places listed for one arm (two when a frame has more than two distinct arms, so the list stays short).
const MAX_PLACES := 3
## Samples along a tube arm between its rows (a tube's stress is measured at the root and joints; the map also looks between).
const TUBE_SAMPLES := 32
## Most places listed over all the distinct arms of a frame.
const MAX_TOTAL := 8

const KIND_GRIP := "the grip"
const KIND_CUT := "a slot or hole"
const KIND_NARROW := "the narrowest part"
const KIND_ALONG := "along the arm"

const NOT_CHECKED := ["the part of the arm held in the centre plate", "the centre plates and corners", "the bolt holes as such", "the standoffs"]


## The stress profile of one distinct arm under `force_n` pushing `direction` (and the motor's constant moment when sideways):
## `{known, reason, kind, s_mm, stress_mpa, width_mm, gross_mm, cut, times, strength_mpa, strength_known, peak_mpa, peak_index,
## peak_mm, free_mm, rows_peak_mpa, beyond_rows, unchecked_joints_mm}`. The arrays have one entry per place; `s_mm` runs from the
## grip.  `width_mm` is the material left across the arm (the tube's depth for a tube); `gross_mm` what it would be with nothing cut.
## `from_tip_mm` is how far in from the motor end the push stands (0 = at the motor end): the stress is the one `PushCases.apply` reads, and
## nothing beyond the push point is stressed at all.
static func profile(arm: Dictionary, force_n: float, direction: String, side_moment_nm: float = 0.0, from_tip_mm: float = 0.0) -> Dictionary:
	var out := {"known": false, "reason": "", "kind": str(arm.get("kind", "")), "s_mm": PackedFloat64Array(),
		"stress_mpa": PackedFloat64Array(), "width_mm": PackedFloat64Array(), "gross_mm": PackedFloat64Array(), "cut": [],
		"times": PackedFloat64Array(), "strength_mpa": 0.0, "strength_known": false, "peak_mpa": 0.0, "peak_index": -1,
		"peak_mm": 0.0, "free_mm": 0.0, "rows_peak_mpa": 0.0, "beyond_rows": false, "unchecked_joints_mm": []}
	var kind := str(arm.get("kind", ""))
	if kind == "":
		out["reason"] = "not computed: this frame has no arm beam to map (a one-piece moulded frame has no arm of its own)"
		return out
	var side := direction == PushCases.SIDE
	var extra := absf(side_moment_nm) if side else 0.0
	var free_mm := PushCases._free_length_mm(arm)
	var d := clampf(from_tip_mm, 0.0, free_mm)
	var f := force_n
	if d > 0.0 and d >= free_mm - 1.0e-9:
		# A push at the grip bends no part of the free arm (the same rule as `PushCases.apply`).
		f = 0.0
		d = 0.0
		extra = 0.0
	if kind == "plate":
		return _plate_profile(arm, out, f, side, extra, d)
	return _tube_profile(arm, out, f, side, extra, d)


static func _plate_profile(arm: Dictionary, out: Dictionary, force_n: float, side: bool, extra: float, from_tip_mm: float = 0.0) -> Dictionary:
	var beam: ArmBeam = arm["beam"]
	var prof := PushCases.plate_profile(arm, force_n, side, extra, from_tip_mm * 0.001)
	var peak := int(prof["peak"])
	if peak < 0:
		out["reason"] = "not computed: no section of this arm could be measured"
		return out
	# The limit for the arm's direction on the sheet: 45 deg to a 0/90 weave reads the 45-degree record, never the 0/90 one.
	var answer := beam.strength_answer()
	var strength_pa := float(answer["mpa"]) * 1.0e6
	out["strength_tier"] = str(answer["tier"])
	out["strength_reason"] = str(answer["reason"])
	out["weave_direction"] = str(answer["direction"])
	var s_mm := PackedFloat64Array()
	var stress := PackedFloat64Array()
	var width := PackedFloat64Array()
	var gross := PackedFloat64Array()
	var times := PackedFloat64Array()
	var cut: Array = []
	for i in beam.profile_s_m.size():
		if not bool(prof["checked"][i]):
			continue
		var sigma: float = prof["stress_pa"][i]
		s_mm.append(beam.profile_s_m[i] * 1000.0)
		stress.append(sigma * 1.0e-6)
		width.append(beam.profile_b_m[i] * 1000.0)
		var g: float = beam.profile_gross_b_m[i] if i < beam.profile_gross_b_m.size() else beam.profile_b_m[i]
		gross.append(g * 1000.0)
		cut.append(g - beam.profile_b_m[i] > 1.0e-9)
		times.append(_times_over(strength_pa, sigma))
	out["known"] = true
	out["s_mm"] = s_mm
	out["stress_mpa"] = stress
	out["width_mm"] = width
	out["gross_mm"] = gross
	out["cut"] = cut
	out["times"] = times
	out["strength_mpa"] = strength_pa * 1.0e-6
	out["strength_known"] = strength_pa > 0.0
	out["free_mm"] = beam.length_m * 1000.0
	out["rows_peak_mpa"] = float(stress[peak]) if peak < stress.size() else 0.0
	return _finish(out, peak)


static func _tube_profile(arm: Dictionary, out: Dictionary, force_n: float, side: bool, extra: float, from_tip_mm: float = 0.0) -> Dictionary:
	var model: Dictionary = arm["side_model"] if side else arm["model"]
	var mats: FrameMaterials = arm["materials"]
	# A push `from_tip_mm` in from the motor end bends only the arm up to it: the beam is cut there, and the places past it carry nothing.
	var cut_at_mm := ArmSection.length_mm(model) - from_tip_mm
	var loaded: Dictionary = model if from_tip_mm <= 0.0 else PushCases._truncated(model, cut_at_mm)
	var rows := TubeBeam.strength(loaded, mats, force_n, extra)
	if rows.is_empty():
		out["reason"] = "not computed: this tube arm could not be measured"
		return out
	var mat := ArmSection.resolve_material(model, mats)
	var strength_pa := float(mat["strength_mpa"]) * 1.0e6
	var length_mm := ArmSection.length_mm(model)
	# Where to look: the rows the push case reads (root and joints), the start and just past the end of every segment (a step in the
	# section can be the worst place with no joint there), and an even spread between.
	var at: Array = []
	var rows_mm: Array = []
	for r in rows:
		rows_mm.append(float(r["station_mm"]))
		at.append(float(r["station_mm"]))
	var start := 0.0
	for seg in ArmSection.segments_of(model):
		start += float((seg as Dictionary).get("length_mm", 0.0))
		if start < length_mm - 1.0e-6:
			at.append(start)
			at.append(start + 0.001)
	for i in TUBE_SAMPLES:
		at.append(length_mm * float(i) / float(TUBE_SAMPLES))
	at.sort()
	var places: Array = []
	for v in at:
		if float(v) < length_mm - 1.0e-6 and (places.is_empty() or float(v) - float(places[places.size() - 1]) > 1.0e-9):
			places.append(float(v))
	var s_mm := PackedFloat64Array()
	var stress := PackedFloat64Array()
	var width := PackedFloat64Array()
	var times := PackedFloat64Array()
	var cut: Array = []
	var rows_peak := 0.0
	for r in rows:
		rows_peak = maxf(rows_peak, float(r["stress_mpa"]))
	for x_mm in places:
		var sigma := TubeBeam.stress_pa_at(loaded, float(x_mm) * 1.0e-3, force_n, extra) if (from_tip_mm <= 0.0 or float(x_mm) < cut_at_mm) else 0.0
		s_mm.append(float(x_mm))
		stress.append(sigma * 1.0e-6)
		var sec := ArmSection.section_at(model, float(x_mm) * 1.0e-3)
		width.append(maxf(float(sec.get("od_mm", sec.get("width_mm", 0.0))), 0.0))
		times.append(_times_over(strength_pa, sigma))
		cut.append(false)
	out["known"] = true
	out["s_mm"] = s_mm
	out["stress_mpa"] = stress
	out["width_mm"] = width
	out["gross_mm"] = width.duplicate()
	out["cut"] = cut
	out["times"] = times
	out["strength_mpa"] = strength_pa * 1.0e-6
	out["strength_known"] = strength_pa > 0.0
	out["free_mm"] = length_mm
	out["rows_peak_mpa"] = rows_peak
	out["unchecked_joints_mm"] = unchecked_stations(arm)
	var peak := 0
	for i in stress.size():
		if stress[i] > stress[peak]:
			peak = i
	out = _finish(out, peak)
	out["beyond_rows"] = float(out["peak_mpa"]) > rows_peak * (1.0 + 1.0e-9) + 1.0e-12
	return out


## Where along a tube arm (mm from its root) a joint with no rated moment stands: the places the map does not colour.
static func unchecked_stations(arm: Dictionary) -> Array:
	var out: Array = []
	if str(arm.get("kind", "")) != "tube":
		return out
	var model: Dictionary = arm["model"]
	for r in TubeBeam.strength(model, arm["materials"], 1.0, 0.0):
		if str(r["rated"]) != "checked" and not _joint_of(model, r).is_empty():
			out.append(float(r["station_mm"]))
	return out


static func _joint_of(model: Dictionary, row: Dictionary) -> Dictionary:
	var at := float(row["station_mm"])
	if at <= 0.0:
		return ArmJoint.root_of(model)
	for j in ArmJoint.joints_of(model):
		if absf(float((j as Dictionary)["station_mm"]) - at) < 1.0e-9:
			return j
	return {}


static func _times_over(strength_pa: float, sigma_pa: float) -> float:
	if strength_pa <= 0.0:
		return 0.0
	return INF if sigma_pa <= 0.0 else strength_pa / sigma_pa


static func _finish(out: Dictionary, peak: int) -> Dictionary:
	out["peak_index"] = peak
	out["peak_mpa"] = float((out["stress_mpa"] as PackedFloat64Array)[peak])
	out["peak_mm"] = float((out["s_mm"] as PackedFloat64Array)[peak])
	return out


## The few worst places of one arm's profile, highest stress first: `[{index, kind, s_mm, width_mm, gross_mm, stress_mpa, times}]`.
## The first is always the profile's peak. `limit` is how many to keep.
static func weak_points(prof: Dictionary, limit: int = MAX_PLACES) -> Array:
	if not bool(prof.get("known", false)):
		return []
	var stress: PackedFloat64Array = prof["stress_mpa"]
	var width: PackedFloat64Array = prof["width_mm"]
	var cut: Array = prof["cut"]
	var n := stress.size()
	var narrow := 0
	var widest := 0.0
	for i in n:
		widest = maxf(widest, width[i])
		if width[i] < width[narrow]:
			narrow = i
	var narrow_counts := n > 1 and width[narrow] < widest * (1.0 - 1.0e-6)
	var wanted := {int(prof["peak_index"]): true, 0: true}
	if narrow_counts:
		wanted[narrow] = true
	for i in n:
		var left := stress[i - 1] if i > 0 else -INF
		var right := stress[i + 1] if i < n - 1 else -INF
		if stress[i] > left and stress[i] >= right:
			wanted[i] = true
		if bool(cut[i]) and (i == 0 or not bool(cut[i - 1]) or i == n - 1 or not bool(cut[i + 1])):
			wanted[i] = true
	var order: Array = wanted.keys()
	order.sort_custom(func(a: int, b: int) -> bool:
		if absf(stress[a] - stress[b]) > 1.0e-12 * maxf(stress[a], stress[b]):
			return stress[a] > stress[b]
		return a < b)
	# The peak leads, whatever the sort did with a tie.
	order.erase(int(prof["peak_index"]))
	order.push_front(int(prof["peak_index"]))
	var merge_mm := MERGE_FRACTION * float(prof["free_mm"])
	var kept: Array = []
	for i in order:
		var near := false
		for k in kept:
			near = near or absf(float((prof["s_mm"] as PackedFloat64Array)[i]) - float((prof["s_mm"] as PackedFloat64Array)[k])) < merge_mm
		if near:
			continue
		kept.append(i)
		if kept.size() >= limit:
			break
	var out: Array = []
	for i in kept:
		var kind := KIND_ALONG
		if bool(cut[i]):
			kind = KIND_CUT
		elif i == 0:
			kind = KIND_GRIP
		elif narrow_counts and i == narrow:
			kind = KIND_NARROW
		out.append({"index": i, "kind": kind, "s_mm": (prof["s_mm"] as PackedFloat64Array)[i], "width_mm": width[i],
			"gross_mm": (prof["gross_mm"] as PackedFloat64Array)[i], "stress_mpa": stress[i], "times": (prof["times"] as PackedFloat64Array)[i]})
	return out


## The map for a whole answer of `PushCases.evaluate`: `{known, reason, arms, points, frame_peak_mpa, limit_available, worst_arm,
## unchecked}`. `arms` has one `{arm, profile}` per distinct arm, in the answer's order. `points` is every listed place of every arm,
## numbered from 1 by how few times over it holds (so 1 is the place that breaks first; with no strength figure, by stress):
## `{n, arm, index, kind, s_mm, width_mm, stress_mpa, times, share_peak, share_limit}`.
static func of_answer(answer: Dictionary) -> Dictionary:
	var out := {"known": false, "reason": "", "arms": [], "points": [], "frame_peak_mpa": 0.0, "limit_available": false,
		"worst_arm": -1, "unchecked": NOT_CHECKED.duplicate(), "upper_limit": false, "pushed_arm": -1,
		"unpushed": [], "from_tip_mm": 0.0, "show_push": false}
	var rec: Dictionary = answer["case"]
	if not bool(rec.get("known", false)):
		out["reason"] = str(rec.get("reason", "not computed"))
		return out
	out["upper_limit"] = bool(rec.get("upper_limit", false))
	out["from_tip_mm"] = float(rec.get("from_tip_mm", 0.0))
	out["show_push"] = str(rec.get("id", "")) == PushCases.OWN
	var rows: Array = answer["arms"]
	# A case that pushes only some arms (one side at full throttle, two arms landing) marks the models that carry no push.
	for ri in rows.size():
		if not bool(rows[ri].get("pushed", true)):
			(out["unpushed"] as Array).append(ri)
	var peak := 0.0
	var limit_all := true
	var first_reason := ""
	for row in rows:
		var prof := profile(row["arm"], float(row["force_n"]), str(rec["direction"]), float(rec.get("side_moment_nm", 0.0)), float(rec.get("from_tip_mm", 0.0)))
		# The arm's own verdict (PushCases: the worse of bending and twisting), kept beside the bending profile so FirstBreak reads one figure.
		var rres: Dictionary = row.get("result", {})
		(out["arms"] as Array).append({"arm": row["arm"], "profile": prof, "times": float(rres.get("times", NAN)), "decided_by": str(rres.get("decided_by", "bending"))})
		if bool(prof["known"]):
			peak = maxf(peak, float(prof["peak_mpa"]))
			limit_all = limit_all and bool(prof["strength_known"])
		elif first_reason == "":
			first_reason = str(prof["reason"])
	var any_known := false
	for a in out["arms"]:
		any_known = any_known or bool(a["profile"]["known"])
	if not any_known:
		out["reason"] = first_reason if first_reason != "" else "not computed"
		return out
	out["known"] = true
	out["frame_peak_mpa"] = peak
	out["limit_available"] = limit_all
	# One arm hits first: only that arm is pushed (the worst of the distinct ones); the others are "not pushed" and list no place.
	if str(rec.get("id", "")) == PushCases.ONE_ARM:
		out["pushed_arm"] = maxi(int(answer.get("worst", 0)), 0)
	var per_arm := MAX_PLACES if rows.size() <= 2 else 2
	var points: Array = []
	for ai in out["arms"].size():
		var prof: Dictionary = out["arms"][ai]["profile"]
		if (int(out["pushed_arm"]) >= 0 and ai != int(out["pushed_arm"])) or (out["unpushed"] as Array).has(ai):
			continue
		for p in weak_points(prof, per_arm):
			p["arm"] = ai
			p["share_peak"] = float(p["stress_mpa"]) / peak if peak > 0.0 else 0.0
			p["share_limit"] = float(p["stress_mpa"]) / float(prof["strength_mpa"]) if float(prof["strength_mpa"]) > 0.0 else NAN
			points.append(p)
	var key := "share_limit" if limit_all else "stress_mpa"
	points.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a[key]) != float(b[key]):
			return float(a[key]) > float(b[key])
		return int(a["arm"]) < int(b["arm"]) or (int(a["arm"]) == int(b["arm"]) and int(a["index"]) < int(b["index"])))
	if points.size() > MAX_TOTAL:
		points.resize(MAX_TOTAL)
	for i in points.size():
		points[i]["n"] = i + 1
	out["points"] = points
	out["worst_arm"] = int(points[0]["arm"]) if not points.is_empty() else -1
	return out


## The value of place `i` of a profile on the chosen scale: 0 to 1 on "places" (1 is this frame's highest stress), stress over the limit
## on "limit" (over 1 means it breaks). NAN when the scale cannot say (no strength figure).
static func value_at(prof: Dictionary, i: int, scale: String, frame_peak_mpa: float) -> float:
	var sigma: float = (prof["stress_mpa"] as PackedFloat64Array)[i]
	if scale == COMPARE_LIMIT:
		var lim := float(prof["strength_mpa"])
		return sigma / lim if lim > 0.0 else NAN
	return sigma / frame_peak_mpa if frame_peak_mpa > 0.0 else 0.0
