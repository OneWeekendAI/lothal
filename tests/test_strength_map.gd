class_name TestStrengthMap
extends RefCounted
## The strength map (frame work item 4): the stress at every place along each arm under the chosen push, the weak points, and the
## view that draws them.
##
## Every number is worked by hand from the formulas below and written out here, not read back from the code under test. One test per
## case: a loop over cases makes one result per case, so the failure count means something.
##
## The hand arm is the push-case suite's: 12 x 3 mm carbon plate (3k twill 0/90, 600 MPa), 100 mm free length, stations every 25 mm.
##   up:       sigma(s) = 6 F (L - s) / (b(s) t^2)
##   sideways: sigma(s) = (F (L - s) + M0) (b/2) / (t b^3 / 12)
## and a round tube: sigma(x) = F (L - x) (D/2) / (pi/64 (D^4 - d^4)).
##
## "Planted" checks: each takes a deliberately wrong map or number and asserts that the SAME check the real map passed now fails.

const L := 0.1
const B := 0.012
const T := 0.003
const S := 600.0e6
const T3K := "carbon_3k_twill_0_90"
const STATIONS := [0.0, 0.025, 0.05, 0.075, 0.1]


static func _close(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b)) + 1.0e-300


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("strength map: " + name, ok, detail)


## A plate arm model from widths at the five stations; `net` are the widths with the cuts taken out (gross are `widths`).
static func arm_of(net: Array, gross: Array = []) -> Dictionary:
	var beam := ArmBeam.make(L, PackedFloat64Array(STATIONS), PackedFloat64Array(net), T, T3K, FrameMaterials.load_default())
	beam.profile_gross_b_m = PackedFloat64Array(gross if not gross.is_empty() else net)
	var inertia := PackedFloat64Array()
	var far := PackedFloat64Array()
	for b_m in net:
		inertia.append(T * float(b_m) * float(b_m) * float(b_m) / 12.0)
		far.append(float(b_m) / 2.0)
	var side := {"i_m4": inertia, "c_m": far}
	return {"name": "hand arm", "count": 4, "kind": "plate", "beam": beam, "side": side, "plates": [], "k_up": beam.k_tip_n_per_m(),
		"k_side": PushCases._side_stiffness(beam, side), "weakest": true}


static func _hand_up(f: float, s: float, b: float) -> float:
	return 6.0 * f * (L - s) / (b * T * T) * 1.0e-6


static func _hand_side(f: float, m0: float, s: float, b: float) -> float:
	return (f * (L - s) + m0) * (b / 2.0) / (T * b * b * b / 12.0) * 1.0e-6


static func _tube_i(od: float, wall: float) -> float:
	var d := od - 2.0 * wall
	return PI / 64.0 * (pow(od, 4.0) - pow(d, 4.0)) * 1.0e-12


static func _tube_arm(segments: Array, material_strength: float = 800.0) -> Dictionary:
	var m := {"segments": segments, "material_id": ""}
	m["material_custom"] = ArmSection.custom_material("test tube", 1500.0, 100.0, material_strength)
	var arms := PushCases.tube_arm({"arm_model": m}, FrameMaterials.load_default(), 0.0, 4)
	return arms[0] if not arms.is_empty() else {}


static func _answer(id: String, arms: Array, ctx: Dictionary, inputs: Dictionary = {}) -> Dictionary:
	var state := PushCases.default_inputs()
	for k in inputs:
		state[k] = inputs[k]
	return PushCases.evaluate(id, ctx, arms, state)


# ---- the checks the real map passes and the planted ones must fail -----------------------------------------------------------

## True when every arm's highest stress and place are the push case's own.
static func peak_matches_case(answer: Dictionary, map: Dictionary) -> bool:
	if not bool(map.get("known", false)):
		return false
	for i in answer["arms"].size():
		var res: Dictionary = answer["arms"][i]["result"]
		var prof: Dictionary = map["arms"][i]["profile"]
		if not bool(res.get("known", false)):
			continue
		if not _close(float(prof["peak_mpa"]), float(res["stress_mpa"]), 1.0e-12):
			return false
		if absf(float(prof["peak_mm"]) - float(res["where_mm"])) > 1.0e-9:
			return false
	return true


## True when the list holds no two places closer than the merge distance, the highest stress leads, and it is in falling order.
static func list_is_sound(prof: Dictionary, pts: Array) -> bool:
	if pts.is_empty() or int(pts[0]["index"]) != int(prof["peak_index"]):
		return false
	for i in pts.size():
		if i > 0 and float(pts[i]["stress_mpa"]) > float(pts[i - 1]["stress_mpa"]) + 1.0e-12:
			return false
		for j in range(i + 1, pts.size()):
			if absf(float(pts[i]["s_mm"]) - float(pts[j]["s_mm"])) < StrengthMap.MERGE_FRACTION * float(prof["free_mm"]) - 1.0e-9:
				return false
	return true


## True when every slice lies inside the free length: no colour on the held part, the centre plates or beyond the motor end.
static func slices_inside_free(shapes: Dictionary, free_of: Callable) -> bool:
	for sl in shapes["slices"]:
		var inst: Dictionary = shapes["insts"][int(sl["inst"])]
		var free: float = free_of.call(int(inst["arm"]))
		for p in sl["poly"]:
			var along := ((p as Vector2) - (inst["origin"] as Vector2)).dot(inst["dir"])
			if along < -1.0e-3 or along > free + StrengthMapShapes.OVERLAP_MM + 1.0e-3:
				return false
	return true


static func run() -> Array:
	var sections := {}
	sections["hand arm"] = _hand_arm()
	sections["tube arm"] = _tube()
	sections["cuts"] = _cuts()
	sections["peak equals the push case"] = _peaks()
	sections["weak points"] = _weak()
	sections["not checked"] = _unchecked()
	sections["no map"] = _none()
	sections["planted: back end"] = _planted()
	sections["item 22 weave 45"] = preload("res://tests/test_weave_45.gd").run()
	sections["8e two standoff checks"] = _named_standoff_checks()
	var more := TestStrengthMapView.sections()
	for k in more:
		sections[k] = more[k]
	var drawn := TestStrengthMapDraw.sections()
	for k in drawn:
		sections[k] = drawn[k]
	var out: Array = []
	for name in sections:
		var list: Array = sections[name]
		if list.is_empty():
			out.append(_r("section '%s' produced results" % name, false, "empty: it aborted"))
		out.append_array(list)
	return out


static func _hand_arm() -> Array:
	var out: Array = []
	var uniform := arm_of([B, B, B, B, B])
	var up := StrengthMap.profile(uniform, 10.0, PushCases.UP)
	out.append(_r("hand arm: the map has one place per station along the free length, the motor end left out (4 of 5)", int(up["s_mm"].size()) == 4 and _close(float(up["free_mm"]), 100.0), str(up["s_mm"])))
	for i in 4:
		var s: float = STATIONS[i]
		out.append(_r("uniform arm up, %.0f mm: 6 F (L - s) / (b t^2) = %.3f MPa" % [s * 1000.0, _hand_up(10.0, s, B)], _close(float(up["stress_mpa"][i]), _hand_up(10.0, s, B), 1.0e-9), str(up["stress_mpa"][i])))
	var side := StrengthMap.profile(uniform, 10.0, PushCases.SIDE, 0.05)
	for i in 4:
		var s: float = STATIONS[i]
		out.append(_r("uniform arm sideways with the motor's 0.05 N.m, %.0f mm: (F (L - s) + M0) c / I = %.3f MPa" % [s * 1000.0, _hand_side(10.0, 0.05, s, B)], _close(float(side["stress_mpa"][i]), _hand_side(10.0, 0.05, s, B), 1.0e-9), str(side["stress_mpa"][i])))
	out.append(_r("uniform arm: the highest is at the grip and equals 6 x 10 x 0.1 / (0.012 x 0.003^2) = 55.556 MPa", int(up["peak_index"]) == 0 and _close(float(up["peak_mpa"]), 55.5556, 1.0e-5), str(up["peak_mpa"])))
	var taper := arm_of([0.012, 0.0105, 0.009, 0.0075, 0.006])
	var tp := StrengthMap.profile(taper, 10.0, PushCases.UP)
	var widths := [0.012, 0.0105, 0.009, 0.0075]
	for i in 4:
		var s: float = STATIONS[i]
		out.append(_r("tapered arm up, %.0f mm (b = %.1f mm): %.3f MPa" % [s * 1000.0, float(widths[i]) * 1000.0, _hand_up(10.0, s, widths[i])], _close(float(tp["stress_mpa"][i]), _hand_up(10.0, s, widths[i]), 1.0e-9), str(tp["stress_mpa"][i])))
	out.append(_r("tapered arm: the width left at each place is the arm's width there (12, 10.5, 9, 7.5 mm)", _close(float(tp["width_mm"][3]), 7.5, 1.0e-9) and _close(float(tp["width_mm"][0]), 12.0, 1.0e-9), str(tp["width_mm"])))
	out.append(_r("tapered arm: times over at the grip is 600 / 55.556 = 10.8", _close(float(tp["times"][0]), 600.0 / _hand_up(10.0, 0.0, 0.012), 1.0e-9) and _close(float(tp["strength_mpa"]), 600.0, 1.0e-9), str(tp["times"][0])))
	return out


static func _tube() -> Array:
	var out: Array = []
	var arm := _tube_arm([ArmSection.segment(300.0, ArmSection.round_section(30.0, 1.5))])
	var prof := StrengthMap.profile(arm, 20.0, PushCases.UP)
	var i_t := _tube_i(30.0, 1.5)
	var ok := not (prof["s_mm"] as PackedFloat64Array).is_empty()
	for k in (prof["s_mm"] as PackedFloat64Array).size():
		var x := float(prof["s_mm"][k]) * 1.0e-3
		var want := 20.0 * (0.3 - x) * 0.015 / i_t * 1.0e-6
		out.append(_r("uniform tube, %.1f mm from the root: F (L - x) c / I = %.3f MPa" % [float(prof["s_mm"][k]), want], _close(float(prof["stress_mpa"][k]), want, 1.0e-9), str(prof["stress_mpa"][k])))
	out.append(_r("uniform tube: the highest is at the root, 20 x 0.3 x 0.015 / I = %.2f MPa, and the rows the case reads are no lower" % (20.0 * 0.3 * 0.015 / i_t * 1.0e-6),
		ok and int(prof["peak_index"]) == 0 and _close(float(prof["peak_mpa"]), 20.0 * 0.3 * 0.015 / i_t * 1.0e-6, 1.0e-9) and not bool(prof["beyond_rows"]), str(prof["peak_mpa"])))
	# A step to a thinner tube with no joint there: the case reads only root and joints and misses it; the map looks and says so.
	var step := _tube_arm([ArmSection.segment(150.0, ArmSection.round_section(30.0, 1.5)), ArmSection.segment(150.0, ArmSection.round_section(20.0, 1.5))])
	var sp := StrengthMap.profile(step, 20.0, PushCases.UP)
	var after := 20.0 * 0.15 * 0.010 / _tube_i(20.0, 1.5) * 1.0e-6
	out.append(_r("stepped tube: just past the step to the thinner tube the stress is F x 0.15 x 0.010 / I2 = %.2f MPa, above the root's" % after,
		_close(float(sp["peak_mpa"]), after, 1.0e-4) and absf(float(sp["peak_mm"]) - 150.0) < 0.01 and bool(sp["beyond_rows"]), "%s at %s" % [sp["peak_mpa"], sp["peak_mm"]]))
	var side := StrengthMap.profile(arm, 20.0, PushCases.SIDE, 0.1)
	out.append(_r("uniform tube sideways with a 0.1 N.m motor torque: (F L + M0) c / I at the root", _close(float(side["peak_mpa"]), (20.0 * 0.3 + 0.1) * 0.015 / i_t * 1.0e-6, 1.0e-9), str(side["peak_mpa"])))
	var joint := _tube_arm([ArmSection.segment(300.0, ArmSection.round_section(30.0, 1.5))])
	joint["model"]["joints"] = [ArmJoint.make(0.0, "clamp", 10.0), ArmJoint.make(150.0, "hinge", 10.0)]
	var jp := StrengthMap.profile(joint, 20.0, PushCases.UP)
	out.append(_r("tube joints with no rated moment are listed as not checked (root and the hinge at 150 mm)", (jp["unchecked_joints_mm"] as Array).size() == 2 and _close(float(jp["unchecked_joints_mm"][1]), 150.0), str(jp["unchecked_joints_mm"])))
	return out


static func _cuts() -> Array:
	var out: Array = []
	var gross := [B, B, B, B, B]
	var slotted := arm_of([B, B, 0.005, B, B], gross)
	var p := StrengthMap.profile(slotted, 10.0, PushCases.UP)
	var at_cut := _hand_up(10.0, 0.05, 0.005)
	out.append(_r("a slot narrowing the 12 mm arm to 5 mm at 50 mm moves the highest stress there: 6 x 10 x 0.05 / (0.005 x 0.003^2) = %.2f MPa, above the grip's 55.56" % at_cut,
		int(p["peak_index"]) == 2 and _close(float(p["peak_mpa"]), at_cut, 1.0e-9) and _close(float(p["peak_mm"]), 50.0), "%s at %s" % [p["peak_mpa"], p["peak_mm"]]))
	out.append(_r("the slot place says material left 5 mm of 12 mm, and is marked cut", _close(float(p["width_mm"][2]), 5.0) and _close(float(p["gross_mm"][2]), 12.0) and bool(p["cut"][2]) and not bool(p["cut"][0]), str(p["cut"])))
	var pts := StrengthMap.weak_points(p)
	out.append(_r("the first place listed is the slot, named so, 50 mm from the grip with 5 mm left", int(pts[0]["index"]) == 2 and str(pts[0]["kind"]) == StrengthMap.KIND_CUT and _close(float(pts[0]["s_mm"]), 50.0) and _close(float(pts[0]["width_mm"]), 5.0), str(pts[0])))
	out.append(_r("the grip is the second place, 55.56 MPa", pts.size() >= 2 and int(pts[1]["index"]) == 0 and str(pts[1]["kind"]) == StrengthMap.KIND_GRIP and _close(float(pts[1]["stress_mpa"]), 55.5556, 1.0e-5), str(pts)))
	var side := StrengthMap.profile(slotted, 10.0, PushCases.SIDE)
	var side_cut := _hand_side(10.0, 0.0, 0.05, 0.005)
	var side_grip := _hand_side(10.0, 0.0, 0.0, B)
	out.append(_r("sideways the same slot is judged on its own second moment: (F (L - s) c / I) = %.2f MPa there against %.2f at the grip" % [side_cut, side_grip],
		_close(float(side["stress_mpa"][2]), side_cut, 1.0e-9) and _close(float(side["stress_mpa"][0]), side_grip, 1.0e-9), "%s %s" % [side["stress_mpa"][2], side["stress_mpa"][0]]))
	var three := arm_of([B, B, 0.005, 0.004], [B, B, B, B])
	var tp := StrengthMap.profile(three, 10.0, PushCases.UP)
	var three_pts := StrengthMap.weak_points(tp)
	out.append(_r("three real places on one arm (the slot at 50 mm, the grip, the slot at 75 mm) come out highest first, 66.7, 55.6 and 41.7 MPa",
		three_pts.size() == 3 and list_is_sound(tp, three_pts) and _close(float(three_pts[0]["stress_mpa"]), _hand_up(10.0, 0.05, 0.005), 1.0e-9) and _close(float(three_pts[1]["stress_mpa"]), 55.5556, 1.0e-5) and _close(float(three_pts[2]["stress_mpa"]), _hand_up(10.0, 0.075, 0.004), 1.0e-9), str(three_pts)))
	var no_cut := arm_of([B, B, B, B, B])
	out.append(_r("an arm with nothing cut never calls a place a slot", not (StrengthMap.weak_points(StrengthMap.profile(no_cut, 10.0, PushCases.UP)) as Array).any(func(w: Dictionary) -> bool: return str(w["kind"]) == StrengthMap.KIND_CUT), ""))
	return out


static func _frames() -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var mats := ArmStrength.shared_materials()
	var five := DesignSession.default_for_class("five_inch").build(catalog)
	var five_arms := PushCases.plate_arms(AirframeDocument.from_catalog_frame(five.frame), mats)
	var weak_doc := TestArmAll._doc(2)
	var weak_arms := PushCases.plate_arms(weak_doc, mats)
	var tube_b := TestTubeBeam._tube_build(620.0, [])
	var tube_arms := PushCases.tube_arm(tube_b.frame, mats, VibrationModel.tube_tip_mass_kg(tube_b), 4)
	return {"5 inch": [five_arms, PushCases.context_of_build(five)], "weakened arm": [weak_arms, PushCases.context_of(0.6, 4, 40.0, 0.05)],
		"tube frame": [tube_arms, PushCases.context_of_build(tube_b)]}


static func _peaks() -> Array:
	var out: Array = []
	var frames := _frames()
	for fname in frames:
		var arms: Array = frames[fname][0]
		var ctx: Dictionary = frames[fname][1]
		for id in PushCases.IDS:
			var one := _answer(id, arms, ctx, {"own_dir": PushCases.SIDE, "own_n": 30.0})
			var one_map := StrengthMap.of_answer(one)
			out.append(_r("%s, %s: the map's highest stress and place are the push case's" % [fname, id], peak_matches_case(one, one_map), str(one_map.get("reason", ""))))
	var weak: Array = frames["weakened arm"][0]
	out.append(_r("the weakened-arm frame has two distinct arms, so two profiles", weak.size() == 2, str(weak.size())))
	var ans := _answer(PushCases.FULL, weak, frames["weakened arm"][1])
	var map := StrengthMap.of_answer(ans)
	out.append(_r("the weakened arm's own peak is the frame's, and the first place listed is on it", int(map["points"][0]["arm"]) == int(map["worst_arm"]) and bool(weak[int(map["worst_arm"])]["weakest"]), str(map["points"][0])))
	var tube_map := StrengthMap.of_answer(_answer(PushCases.TWIST, frames["tube frame"][0], frames["tube frame"][1]))
	out.append(_r("the motor's torque is in the tube map: the torque case's sideways root stress is above the push alone", float(tube_map["frame_peak_mpa"]) > float(StrengthMap.of_answer(_answer(PushCases.TWIST, frames["tube frame"][0], frames["tube frame"][1], {"side_n": 0.0}))["frame_peak_mpa"]) - 1.0e-12, str(tube_map["frame_peak_mpa"])))
	return out


static func _weak() -> Array:
	var out: Array = []
	# Two nearby places: a taper's grip and a notch 3 mm along are one place, not two.
	var prof := {"known": true, "stress_mpa": PackedFloat64Array([10.0, 9.0, 3.0, 5.0, 2.0, 1.0]), "s_mm": PackedFloat64Array([0.0, 3.0, 40.0, 60.0, 80.0, 95.0]),
		"width_mm": PackedFloat64Array([12.0, 11.0, 12.0, 12.0, 12.0, 12.0]), "gross_mm": PackedFloat64Array([12.0, 12.0, 12.0, 12.0, 12.0, 12.0]),
		"cut": [false, true, false, false, false, false], "times": PackedFloat64Array([60.0, 66.7, 200.0, 120.0, 300.0, 600.0]), "free_mm": 100.0, "peak_index": 0}
	var pts := StrengthMap.weak_points(prof)
	out.append(_r("the notch 3 mm from the grip is merged into it: one place, not two", pts.size() == 2 and int(pts[0]["index"]) == 0 and int(pts[1]["index"]) == 3, str(pts)))
	out.append(_r("the list is sound: highest first, no two within 8% of the free length", list_is_sound(prof, pts), str(pts)))
	out.append(_r("never more than three places for one arm", StrengthMap.weak_points(prof, 3).size() <= 3 and StrengthMap.weak_points(prof, 1).size() == 1, ""))
	prof["stress_mpa"] = PackedFloat64Array([4.0, 9.0, 3.0, 5.0, 2.0, 1.0])
	prof["peak_index"] = 1
	out.append(_r("the first place is the profile's own peak even when it is not at the grip", int(StrengthMap.weak_points(prof)[0]["index"]) == 1, ""))
	var narrow := {"known": true, "stress_mpa": PackedFloat64Array([5.0, 4.0, 3.5, 3.0]), "s_mm": PackedFloat64Array([0.0, 25.0, 50.0, 75.0]),
		"width_mm": PackedFloat64Array([12.0, 12.0, 6.0, 12.0]), "gross_mm": PackedFloat64Array([12.0, 12.0, 12.0, 12.0]),
		"cut": [false, false, false, false], "times": PackedFloat64Array([1.0, 1.0, 1.0, 1.0]), "free_mm": 100.0, "peak_index": 0}
	var np := StrengthMap.weak_points(narrow)
	out.append(_r("the narrowest part is listed when it is narrower than the rest, with its 6 mm left", np.any(func(w: Dictionary) -> bool: return str(w["kind"]) == StrengthMap.KIND_NARROW and _close(float(w["width_mm"]), 6.0)), str(np)))
	var all := StrengthMap.of_answer(_answer(PushCases.LANDING, _frames()["weakened arm"][0], PushCases.context_of(0.6, 4, 40.0, 0.05)))
	var numbered := true
	for i in all["points"].size():
		numbered = numbered and int(all["points"][i]["n"]) == i + 1
		if i > 0:
			numbered = numbered and float(all["points"][i]["share_limit"]) <= float(all["points"][i - 1]["share_limit"]) + 1.0e-12
	out.append(_r("places over all arms are numbered 1.. by how little they hold, so 1 breaks first", numbered and not all["points"].is_empty(), str(all["points"].size())))
	out.append(_r("each place carries its share of the frame's highest and of the limit", _close(float(all["points"][0]["share_peak"]), 1.0, 1.0e-9) and float(all["points"][0]["share_limit"]) > 0.0, str(all["points"][0])))
	return out


static func _unchecked() -> Array:
	var out: Array = []
	var frames := _frames()
	for fname in ["5 inch", "weakened arm"]:
		var arms: Array = frames[fname][0]
		var doc: AirframeDocument = AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame) if fname == "5 inch" else TestArmAll._doc(2)
		var map := StrengthMap.of_answer(_answer(PushCases.FULL, arms, frames[fname][1]))
		var stations: Array = []
		for a in map["arms"]:
			stations.append(a["profile"]["s_mm"])
		var shapes := StrengthMapShapes.build(doc, arms, stations)
		var free_of := func(ai: int) -> float: return float(map["arms"][ai]["profile"]["free_mm"])
		out.append(_r("%s: no slice is drawn on the held part of an arm, the centre plates or beyond the motor end" % fname, slices_inside_free(shapes, free_of) and shapes["slices"].size() > 0, str(shapes["slices"].size())))
		var arm_plates := 0
		for pl in shapes["plates"]:
			arm_plates += 1 if bool(pl["arm"]) else 0
		out.append(_r("%s: the centre plates are drawn (and hatched) but give no slice: slices come from arm plates only" % fname, shapes["plates"].size() > arm_plates and shapes["hatch"].size() > 0, "%d plates" % shapes["plates"].size()))
		var stock := true
		for sl in shapes["slices"]:
			stock = stock and int(sl["station"]) < (stations[int(shapes["insts"][int(sl["inst"])]["arm"])] as PackedFloat64Array).size()
		out.append(_r("%s: every slice stands for a place that was computed" % fname, stock, ""))
	var map5 := StrengthMap.of_answer(_answer(PushCases.FULL, frames["5 inch"][0], frames["5 inch"][1]))
	out.append(_r("what the map does not check is said: the held part, centre plates and corners, bolt holes, standoffs", (map5["unchecked"] as Array).size() == 4 and str(map5["unchecked"]).contains("standoffs") and str(map5["unchecked"]).contains("bolt holes"), str(map5["unchecked"])))
	return out


static func _none() -> Array:
	var out: Array = []
	var ctx := PushCases.context_of(0.6, 4, 40.0, 0.05)
	var moulded := StrengthMap.of_answer(_answer(PushCases.FULL, [], ctx))
	out.append(_r("a moulded frame (no arms) has no map and says why", not bool(moulded["known"]) and str(moulded["reason"]).contains("not computed"), str(moulded["reason"])))
	var no_build := StrengthMap.of_answer(PushCases.evaluate(PushCases.FULL, PushCases.context_of_build(null), [arm_of([B, B, B, B, B])], PushCases.default_inputs()))
	out.append(_r("a case that cannot be worked out (no build) has no map and gives the case's reason", not bool(no_build["known"]) and str(no_build["reason"]).begins_with("not computed"), str(no_build["reason"])))
	var bare := arm_of([B, B, B, B, B])
	bare["beam"].material_id = "no_such_material"
	var weak := StrengthMap.of_answer(_answer(PushCases.OWN, [bare], ctx))
	out.append(_r("an arm whose material states no strength still has a map of stress, but no limit scale", bool(weak["known"]) and not bool(weak["limit_available"]) and is_nan(StrengthMap.value_at(weak["arms"][0]["profile"], 0, StrengthMap.COMPARE_LIMIT, 1.0)), str(weak["limit_available"])))
	out.append(_r("a frame that was not drawn (no document) gives no shapes", (StrengthMapShapes.build(null, [], []) as Dictionary)["slices"].is_empty(), ""))
	return out


static func _planted() -> Array:
	var out: Array = []
	var frames := _frames()
	var arms: Array = frames["5 inch"][0]
	var ans := _answer(PushCases.FULL, arms, frames["5 inch"][1])
	var map := StrengthMap.of_answer(ans)
	out.append(_r("planted 0: the real map passes the checks used below", peak_matches_case(ans, map)))
	var bad := map.duplicate(true)
	bad["arms"][0]["profile"]["peak_mpa"] = float(bad["arms"][0]["profile"]["peak_mpa"]) * 1.01
	out.append(_r("planted 1: a peak 1% high is caught", not peak_matches_case(ans, bad)))
	bad = map.duplicate(true)
	bad["arms"][0]["profile"]["peak_mm"] = float(bad["arms"][0]["profile"]["peak_mm"]) + 5.0
	out.append(_r("planted 2: a peak 5 mm from the case's place is caught", not peak_matches_case(ans, bad)))
	# Calculation errors, caught by the hand numbers: the slotted arm's stress with the slot ignored, sideways read as up, torque dropped.
	var slotted := arm_of([B, B, 0.005, B, B], [B, B, B, B, B])
	var gross_only := arm_of([B, B, B, B, B])
	var at_cut := _hand_up(10.0, 0.05, 0.005)
	out.append(_r("planted 3: a slot ignored (stress taken on the full width) misses the hand value at the slot", not _close(float(StrengthMap.profile(gross_only, 10.0, PushCases.UP)["stress_mpa"][2]), at_cut, 1.0e-3)
		and _close(float(StrengthMap.profile(slotted, 10.0, PushCases.UP)["stress_mpa"][2]), at_cut, 1.0e-9)))
	out.append(_r("planted 4: sideways read with the vertical section misses the sideways hand value", not _close(float(StrengthMap.profile(arm_of([B, B, B, B, B]), 10.0, PushCases.UP)["stress_mpa"][0]), _hand_side(10.0, 0.0, 0.0, B), 1.0e-3)))
	out.append(_r("planted 5: the motor's torque dropped misses the hand value with torque", not _close(float(StrengthMap.profile(arm_of([B, B, B, B, B]), 10.0, PushCases.SIDE, 0.0)["stress_mpa"][0]), _hand_side(10.0, 0.05, 0.0, B), 1.0e-3)))
	out.append(_r("planted 6: a taper read as a constant width misses the hand value at 75 mm", not _close(float(StrengthMap.profile(arm_of([B, B, B, B, B]), 10.0, PushCases.UP)["stress_mpa"][3]), _hand_up(10.0, 0.075, 0.0075), 1.0e-3)))
	# Not-checked: a slice on the held part, and one past the motor.
	var doc := AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame)
	var st: Array = []
	for a in map["arms"]:
		st.append(a["profile"]["s_mm"])
	var shapes := StrengthMapShapes.build(doc, arms, st)
	var free_of := func(ai: int) -> float: return float(map["arms"][ai]["profile"]["free_mm"])
	var inst: Dictionary = shapes["insts"][0]
	var held := shapes.duplicate(true)
	var back := PackedVector2Array([(inst["origin"] as Vector2) - (inst["dir"] as Vector2) * 10.0, (inst["origin"] as Vector2) - (inst["dir"] as Vector2) * 2.0, (inst["origin"] as Vector2) + Vector2(0, 1)])
	held["slices"].append({"inst": 0, "station": 0, "poly": back})
	out.append(_r("planted 7: a coloured patch on the held part of an arm is caught", slices_inside_free(shapes, free_of) and not slices_inside_free(held, free_of)))
	var past := shapes.duplicate(true)
	var far := PackedVector2Array([(inst["origin"] as Vector2) + (inst["dir"] as Vector2) * 400.0, (inst["origin"] as Vector2) + (inst["dir"] as Vector2) * 410.0, (inst["origin"] as Vector2) + Vector2(0, 1)])
	past["slices"].append({"inst": 0, "station": 0, "poly": far})
	out.append(_r("planted 8: a coloured patch beyond the motor end is caught", not slices_inside_free(past, free_of)))
	# The list.
	var prof := {"known": true, "stress_mpa": PackedFloat64Array([10.0, 9.0, 3.0, 5.0]), "s_mm": PackedFloat64Array([0.0, 3.0, 40.0, 60.0]), "free_mm": 100.0, "peak_index": 0}
	var twice := [{"index": 0, "s_mm": 0.0, "stress_mpa": 10.0}, {"index": 1, "s_mm": 3.0, "stress_mpa": 9.0}]
	out.append(_r("planted 9: the same place listed twice (3 mm apart) is caught", not list_is_sound(prof, twice)))
	var unsorted := [{"index": 0, "s_mm": 0.0, "stress_mpa": 5.0}, {"index": 3, "s_mm": 60.0, "stress_mpa": 9.0}]
	out.append(_r("planted 10: a list not in falling order is caught", not list_is_sound(prof, unsorted)))
	var wrong_lead := [{"index": 3, "s_mm": 60.0, "stress_mpa": 5.0}, {"index": 0, "s_mm": 0.0, "stress_mpa": 4.0}]
	out.append(_r("planted 11: a list not led by the peak is caught", not list_is_sound(prof, wrong_lead)))
	# The tube sample that misses a step.
	var step := _tube_arm([ArmSection.segment(150.0, ArmSection.round_section(30.0, 1.5)), ArmSection.segment(150.0, ArmSection.round_section(20.0, 1.5))])
	var sp := StrengthMap.profile(step, 20.0, PushCases.UP)
	var rows_only := float(TubeBeam.strength(step["model"], FrameMaterials.load_default(), 20.0)[0]["stress_mpa"])
	out.append(_r("planted 12: reading only the case's rows would put the stepped tube's highest stress at the root and miss the step", rows_only < float(sp["peak_mpa"]) - 1.0 and bool(sp["beyond_rows"])))
	# A scale that cannot tell. (45 deg weave fix: the limit was 0.017 against 600 MPa; the arms are now rated at the 45-deg 77.911 MPa, so 0.13.)
	var a0: Dictionary = map["arms"][0]["profile"]
	out.append(_r("planted 13: the two scales differ (places 1.0 at the peak, limit 0.13) so one cannot stand for the other",
		_close(StrengthMap.value_at(a0, 0, StrengthMap.COMPARE_PLACES, float(map["frame_peak_mpa"])), 1.0, 1.0e-9) and StrengthMap.value_at(a0, 0, StrengthMap.COMPARE_LIMIT, float(map["frame_peak_mpa"])) < 0.2))
	return out


# Item 8e: on the stock 5" flat landing the map's line said "standoffs ... right at its limit" while the Hardware tab gave buckling 58.5x.
# They are two checks of the same push: bending 1.0025x (hand-worked in test_body_plates: 313.5 N x 21.5 / 2 / 12.243 = 275.3 MPa against
# 276) and buckling. The line now names every standoff check of the push, with four decimals at the limit; the tab's row names its check.
static func _named_standoff_checks() -> Array:
	var out: Array = []
	PushCases.forget()
	var s := DesignSession.default_for_class("five_inch")
	var inp := FrameTestReport.inputs_of(s, PartsCatalog.load_default())
	var doc: AirframeDocument = inp["shape_doc"]
	# 45 deg weave fix: the stock arms run 45 deg to the weave and now break before the standoffs, so the line would name the arm. This check is
	# about the standoff wording, so the arms are nested along the weave (0 deg, the Cut tab's advice), where the standoffs go first again.
	var aset := ArmStrength.arm_set(inp["arms_doc"], inp["materials"])
	for a in aset["arms"]:
		(a["beam"] as ArmBeam).cut_angle_deg = 0.0
		# The maker does not give the weave direction (item 22), so it is set here, known, along the weave.
		(a["beam"] as ArmBeam).weave_known = true
	var arms := FrameTestReport.push_arms(inp, aset)
	var ctx := PushCases.context_of_build(inp["build"])
	var land := PushCases.evaluate(PushCases.LANDING, ctx, arms, PushCases.remembered())
	var fb := FirstBreak.for_answer(doc, inp["materials"], JointStrength.with_motor(ctx, inp["build"]), land)
	var hw := HardwareStrength.for_answer(doc, inp["materials"], land, BodyPlates.for_answer(doc, inp["materials"], land))
	var buckle := NAN
	for c in hw["checks"]:
		if str(c["id"]) == HardwareStrength.ID_BUCKLE:
			buckle = float(c["times"])
	var text := str(fb.get("text", ""))
	var want := "(standoff bending 1.0025x; buckling %sx)" % PushCases.times_number(buckle)
	out.append(_r("8e flat landing, stock 5\": the map's line names both standoff checks, '%s'" % want,
		text.contains("right at its limit") and text.ends_with(want) and absf(buckle - 58.5) < 0.05, text))
	var rows := FrameTestReport.hardware_rows(s, PartsCatalog.load_default())
	var named := 0
	for r in rows:
		if str(r["result"]) != FrameTestReport.NOT_PREDICTED and str(r["id"]) in ["hw_standoff_bending", "hw_standoff_buckling"]:
			named += 1 if str(r["value"]).begins_with(str(r["title"]).to_lower() + ", ") else 0
	out.append(_r("8e Hardware tab: the standoff bending and buckling rows each begin with their check's name", named == 2, str(rows.map(func(r): return [r["id"], r["value"]]))))
	PushCases.forget()
	return out
