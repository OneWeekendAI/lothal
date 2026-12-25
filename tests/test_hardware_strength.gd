class_name TestHardwareStrength
extends RefCounted
## Frame work item 8: screws, standoffs and signal wires. Every expected figure below is worked by hand from the formula beside it
## (not read back from the code), one test per case.


static func run() -> Array:
	var sections := {
		"buckling": _buckling(),
		"stripping": _stripping(),
		"bending": _bending(),
		"mass": _mass(),
		"wire": _wire(),
		"first_break": _first_break(),
		"one_source": _one_source(),
		"five_inch": _five_inch(),
		"motor_screws": _motor_screws(),
		"report": _report(),
		"one_mass_path": _one_mass_path(),
		"screw_count": _screw_count(),
		"engagement_tag": _engagement_tag(),
		"no_gap": _no_gap(),
		"weaker_thread": _weaker_thread(),
		"item8d": _item8d(),
	}
	var out: Array = []
	for k in sections:
		out.append(TestResult.new("hardware strength section '%s' ran" % k, not (sections[k] as Array).is_empty(), ""))
		out.append_array(sections[k])
	return out


static func _near(a: float, b: float, rel := 1.0e-3) -> bool:
	return is_finite(a) and absf(a - b) <= rel * maxf(absf(b), 1.0e-9)


# Johnson: D 5, d 3, L 20 mm, K 0.5, E 68900, s_y 276 MPa. A = pi/4 (25 - 9) = 12.566 mm2, I = pi/64 (625 - 81) = 26.704 mm4,
# r = sqrt(I/A) = 1.4577, KL/r = 6.860 < (KL/r)_c = sqrt(2 pi^2 68900 / 276) = 70.197, so
# P = A [s_y - (s_y KL/r)^2 / (4 pi^2 E)] = 12.566 x (276 - 1.318) = 3451.8 N.
# Euler: the same tube 400 mm long pinned (K 1): KL/r = 274.4 > 70.2, P = pi^2 E I / L^2 = pi^2 x 68900 x 26.704 / 160000 = 113.49 N.
static func _buckling() -> Array:
	var out: Array = []
	var j := HardwareStrength.column_capacity_n(5.0, 3.0, 20.0, 0.5, 68900.0, 276.0)
	out.append(TestResult.new("buckling, hand-worked: a 5 x 3 x 20 mm 6061 standoff clamped at both ends carries 3451.8 N (Johnson)", _near(float(j["n"]), 3451.76) and str(j["formula"]) == "Johnson", "%s %s" % [j["n"], j["formula"]]))
	out.append(TestResult.new("buckling: its slenderness is 6.860 against the transition 70.197", _near(float(j["slenderness"]), 6.85994) and _near(float(j["transition"]), 70.1972), "%s %s" % [j["slenderness"], j["transition"]]))
	var e := HardwareStrength.column_capacity_n(5.0, 3.0, 400.0, 1.0, 68900.0, 276.0)
	out.append(TestResult.new("buckling, hand-worked: the same tube 400 mm long, pinned, buckles at 113.49 N (Euler)", _near(float(e["n"]), 113.4927) and str(e["formula"]) == "Euler", "%s %s" % [e["n"], e["formula"]]))
	var pinned := HardwareStrength.column_capacity_n(5.0, 3.0, 20.0, 1.0, 68900.0, 276.0)
	out.append(TestResult.new("buckling: pinned at both ends (the worst case) carries less than clamped", float(pinned["n"]) < float(j["n"]), "%s" % pinned["n"]))
	out.append(TestResult.new("buckling: a missing modulus is no figure, never a pass", is_nan(float(HardwareStrength.column_capacity_n(5.0, 3.0, 20.0, 0.5, NAN, 276.0)["n"])), ""))
	var b: Dictionary = HardwareStrength.data()["buckling"]
	out.append(TestResult.new("buckling: clamped K is the sourced 0.5 and pinned K the sourced 1.0", float(b["k_clamped"]) == 0.5 and float(b["k_pinned"]) == 1.0, ""))
	return out


# Roy Mech (same material, used for the steel screw's own thread): A = 0.5 pi d_p L_e, d_p = D - 0.64952 p. M3 (p 0.5), L_e 6 mm:
# d_p = 2.67524, A = 25.2135 mm2; the 8.8 screw's thread (0.6 x 800 = 480 MPa, NASA RP-1228's shear ratio) at 12102.5 N.
# NASA RP-1228 printed p. 21 (PDF p. 25) (a tapped hole of a different, weaker material): P = pi d_m F_s L / 3: A = pi x 2.67524 x 6 / 3 = 16.8090 mm2; into
# 6061 (207 MPa shear) the standoff's thread strips at 207 x 16.8090 = 3479.5 N, 34.795 times a 100 N pull. The lower (the aluminium) decides.
static func _stripping() -> Array:
	var out: Array = []
	out.append(TestResult.new("stripping, hand-worked: an M3 thread engaged 6 mm has 25.2135 mm2 of shear area", _near(HardwareStrength.stripping_area_mm2(3.0, 6.0), 25.21354), str(HardwareStrength.stripping_area_mm2(3.0, 6.0))))
	out.append(TestResult.new("stripping, hand-worked: NASA's internal-thread area for M3 engaged 6 mm is pi 2.67524 x 6 / 3 = 16.8090 mm2", _near(HardwareStrength.internal_stripping_area_mm2(3.0, 6.0), 16.80903), str(HardwareStrength.internal_stripping_area_mm2(3.0, 6.0))))
	var cs := HardwareStrength.stripping_checks(3.0, 6.0, 100.0, {"mpa": 207.0, "text": "6061", "tag": SourceTag.SOURCED}, "8.8", [HardwareStrength.ID_STRIP_STANDOFF, HardwareStrength.ID_STRIP_SCREW], "standoff")
	out.append(TestResult.new("stripping, hand-worked: the 6061 standoff's thread strips at 3479.5 N, 34.795 times a 100 N pull (NASA RP-1228, dissimilar materials)", _near(float(cs[0]["limit"]), 3479.47) and _near(float(cs[0]["times"]), 34.7947), "%s" % cs[0]["limit"]))
	out.append(TestResult.new("stripping: the aluminium's thread is the lower of the two and names NASA RP-1228 with an openable URL", float(cs[0]["limit"]) < float(cs[1]["limit"]) and str(cs[0]["source"]).contains("RP-1228") and str(cs[1]["source"]).contains("ntrs.nasa.gov"), str(cs[0]["source"]).left(200)))
	var pinned_le := HardwareStrength.stripping_checks(3.0, 6.0, 100.0, {"mpa": 207.0, "text": "6061", "tag": SourceTag.SOURCED}, "8.8", ["a", "b"], "standoff", SourceTag.ESTIMATE)
	out.append(TestResult.new("stripping: an engagement from a picked screw length tags both threads estimate", str(pinned_le[0]["tag"]) == SourceTag.ESTIMATE and str(pinned_le[1]["tag"]) == SourceTag.ESTIMATE, "%s %s" % [pinned_le[0]["tag"], pinned_le[1]["tag"]]))
	var sh := HardwareStrength.screw_shear_mpa("8.8")
	out.append(TestResult.new("stripping: the 0.6 shear ratio is NASA RP-1228's (alloy and carbon steels), and the assumed class 8.8 says so", _near(float(sh["mpa"]), 480.0) and str(sh["text"]).contains("ntrs.nasa.gov") and str(sh["text"]).contains("assumed") and str(sh["tag"]) == SourceTag.ESTIMATE, str(sh["text"])))
	out.append(TestResult.new("stripping: a stainless A2-70 screw reads NASA's 0.55 ratio: 0.55 x 700 = 385 MPa", _near(float(HardwareStrength.screw_shear_mpa("A2-70")["mpa"]), 385.0), ""))
	out.append(TestResult.new("stripping, hand-worked: the 8.8 screw's own thread strips at 12102.5 N", _near(float(cs[1]["limit"]), 12102.5), "%s" % cs[1]["limit"]))
	out.append(TestResult.new("stripping: the screw's thread is tagged estimate (its shear factor is borrowed)", str(cs[1]["tag"]) == SourceTag.ESTIMATE, str(cs[1]["tag"])))
	var none := HardwareStrength.stripping_checks(3.0, 0.0, 100.0, {"mpa": 207.0, "text": ""}, "8.8", ["a", "b"], "standoff")
	out.append(TestResult.new("stripping: no thread engaged is not calculated, never a pass", str(none[0]["state"]) == HardwareStrength.NOT_CALCULATED, ""))
	var motor := HardwareStrength.stripping_checks(3.0, 3.0, 100.0, {"mpa": NAN, "text": HardwareStrength.MOTOR_MATERIAL_MISSING}, "8.8", [HardwareStrength.ID_MOTOR_STRIP_MOTOR, HardwareStrength.ID_MOTOR_STRIP], "motor")
	out.append(TestResult.new("stripping: the motor's thread with no sourced material is not calculated, with the reason", str(motor[0]["state"]) == HardwareStrength.NOT_CALCULATED and str(motor[0]["reason"]).contains("not in its data"), str(motor[0]["reason"])))
	out.append(TestResult.new("stripping: a thread with no sourced pitch (M5) is not calculated", str(HardwareStrength.stripping_checks(5.0, 6.0, 100.0, {"mpa": 207.0, "text": ""}, "8.8", ["a", "b"], "x")[0]["state"]) == HardwareStrength.NOT_CALCULATED, ""))
	return out


# M3: d3 = 3 - 1.2269 x 0.5 = 2.38655, Z = pi d3^3 / 32 = 1.33448 mm3. V 100 N over a 2 mm pad, clamped: M = V g / 2 = 100 N.mm,
# s = 74.936 MPa; pinned M = V g: 149.87 MPa. Proof stress 2920 / 5.03 = 580.52 MPa: 7.747 times clamped, 3.873 pinned.
static func _bending() -> Array:
	var out: Array = []
	out.append(TestResult.new("screw bending, hand-worked: 100 N across a 2 mm gap, clamped, bends an M3 to 74.936 MPa", _near(HardwareStrength.screw_bending_mpa(100.0, 2.0, 3.0, true), 74.9357), str(HardwareStrength.screw_bending_mpa(100.0, 2.0, 3.0, true))))
	out.append(TestResult.new("screw bending, hand-worked: pinned at one end it is 149.87 MPa", _near(HardwareStrength.screw_bending_mpa(100.0, 2.0, 3.0, false), 149.871), ""))
	var bolt := {"thread_d_mm": 3.0, "centre": Vector2.ZERO}
	var cs := HardwareStrength.motor_screw_checks(null, bolt, 5.0, 0.0, 100.0, {"soft_mount_mm": 2.0}, "8.8")
	out.append(TestResult.new("screw bending, hand-worked: against the 580.52 MPa proof stress it holds 7.747 times", _near(float(cs[0]["times"]), 7.7468) and _near(float(cs[0]["limit"]), 580.517), "%s %s" % [cs[0]["times"], cs[0]["limit"]]))
	out.append(TestResult.new("screw bending: the pinned worst case (3.873 times) is shown, not deciding", _near(float(cs[0]["worst"]), 3.8734) and str(cs[0]["worst_text"]).contains("not deciding"), str(cs[0]["worst"])))
	var flat := HardwareStrength.motor_screw_checks(null, bolt, 5.0, 0.0, 100.0, {"soft_mount_mm": 0.0}, "8.8")
	out.append(TestResult.new("screw bending: no pad, no gap: the check does not apply (grey, not calculated, no margin)", bool(flat[0].get("no_gap", false)) and str(flat[0]["state"]) == HardwareStrength.NOT_CALCULATED and not is_finite(float(flat[0]["times"])), ""))
	out.append(TestResult.new("screw bending: a motor whose listing states no screw has no stripping figure", str(flat[flat.size() - 1]["state"]) == HardwareStrength.NOT_CALCULATED, ""))
	return out


static func _doc_with(items: Array) -> AirframeDocument:
	var d := AirframeDocument.new()
	d.hardware = items
	return d


# Two M3 x 8 steel screws with no head drawn: the heaviest listed head, ISO 4762, 0.8 g each (fasten.it); one 5 x 3 x 12 mm 6061 round
# standoff, no catalogue row: pi/4 (25 - 9) x 12 mm3 x 2700 kg/m3 = 0.40715 g. Sum 2.00715 g.
static func _mass() -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	var screw := {"kind": "screw", "material_id": "steel_fastener", "thread_d_mm": 3.0, "shank_len_mm": 8.0, "head_d_mm": 5.7, "head_h_mm": 1.8, "position_mm": [0, 0], "z_mm": 0}
	var post := {"kind": "standoff_round", "material_id": "aluminium_6061", "outer_d_mm": 5.0, "bore_d_mm": 3.0, "length_mm": 12.0, "position_mm": [0, 0], "z_mm": 0}
	var doc := _doc_with([screw, screw.duplicate(), post])
	out.append(TestResult.new("mass sum, hand-worked: two M3 x 8 screws (0.8 g each, ISO 4762) and a 5 x 3 x 12 mm standoff (0.40715 g) weigh 2.00715 g", _near(FrameHardware.mass_g(doc, mats), 2.00715, 1.0e-4), str(FrameHardware.mass_g(doc, mats))))
	var m := HardwareStrength.item_mass(screw, mats)
	out.append(TestResult.new("mass: a screw with no head stored is the heaviest listed head (0.8 g), ESTIMATE, saying so", str(m["tag"]) == SourceTag.ESTIMATE and str(m["source"]).contains("fasten.it") and str(m["source"]).contains("head type not stored") and _near(float(m["g"]), 0.8), str(m["source"])))
	var button := screw.duplicate()
	button["head"] = "button"
	var bm := HardwareStrength.item_mass(button, mats)
	out.append(TestResult.new("mass: a stored button head reads ISO 7380-1's own 0.5 g, sourced, never 'not drawn'", _near(float(bm["g"]), 0.5) and str(bm["tag"]) == SourceTag.SOURCED and str(bm["source"]).contains("7380-1") and not str(bm["source"]).contains("not drawn"), str(bm["source"])))
	var picked := button.duplicate()
	picked["shank_len_is_assumed"] = true
	var pk := HardwareStrength.item_mass(picked, mats)
	out.append(TestResult.new("mass: a picked screw length is never sourced: estimate, 'length not sourced'", str(pk["tag"]) == SourceTag.ESTIMATE and str(pk["source"]).contains("length not sourced"), str(pk["source"])))
	var pm := HardwareStrength.item_mass(post, mats)
	out.append(TestResult.new("mass: the standoff (no catalogue lists it) is derived, naming the density's source", str(pm["tag"]) == SourceTag.DERIVED and str(pm["source"]).contains("wikipedia"), str(pm["source"])))
	var odd := screw.duplicate()
	odd["shank_len_mm"] = 7.0
	out.append(TestResult.new("mass: a length no catalogue lists falls back to the derived figure", str(HardwareStrength.item_mass(odd, mats)["tag"]) == SourceTag.DERIVED, ""))
	var groups := HardwareStrength.groups(doc, mats)
	out.append(TestResult.new("mass: the Hardware tab groups two screws in one row and the standoff in another", groups.size() == 2 and int(groups[0]["count"]) == 2 and _near(float(groups[0]["g"]), 1.6), "%d" % groups.size()))
	var mt := HardwareStrength.mass_total(doc, mats)
	out.append(TestResult.new("mass: the sum's tag is the weakest of its parts (estimate: a head not stored)", str(mt["tag"]) == SourceTag.ESTIMATE and _near(float(mt["g"]), 2.00715, 1.0e-4), str(mt)))
	var src := _doc_with([button, post])
	out.append(TestResult.new("mass: a sum of sourced and derived parts is derived, not estimate", str(HardwareStrength.mass_total(src, mats)["tag"]) == SourceTag.DERIVED, str(HardwareStrength.mass_total(src, mats))))
	return out


static func _wire() -> Array:
	var out: Array = []
	var rows := HardwareStrength.wire_rows()
	var w28 := {}
	for r in rows:
		if str(r["label"]).begins_with("28"):
			w28 = r
	out.append(TestResult.new("wire: 28 AWG is 2 g/m, sourced from the maker's datasheet", not w28.is_empty() and _near(float(w28["g_per_m"]), 2.0) and str(w28["per_m_tag"]) == SourceTag.SOURCED and str(w28["per_m_source"]).contains("http"), ""))
	out.append(TestResult.new("wire: the run length is not sourced, so its mass is not calculated (NAN, never 0 g)", not w28.is_empty() and str(w28["length_tag"]) == SourceTag.NOT_SOURCED and is_nan(float(w28["g"])), str(w28.get("g"))))
	var tab := FastenersDetails.new()
	var key := ""
	for i in rows.size():
		if str(rows[i]["label"]).begins_with("28"):
			key = "wire:%d" % i
	var f: Dictionary = tab.fact(key) if key != "" else {}
	out.append(TestResult.new("wire: the Hardware tab's row reads grey 'not sourced: run length unknown', no gram figure", str(f.get("value", "")).ends_with("not sourced: run length unknown")
		and not str(f.get("value", "")).contains(", 0") and str(f.get("unit", "x")) == "" and f.get("colour", Color.BLACK) == FrameTestsTab._ink(FrameTestReport.NOT_PREDICTED), str(f)))
	tab.free()
	return out


static func _first_break() -> Array:
	var out: Array = []
	var hw := {"case": PushCases.LANDING, "checks": [{"id": HardwareStrength.ID_BUCKLE, "label": "Standoff buckling", "state": "ok", "times": 0.8, "tag": SourceTag.DERIVED}]}
	var joint := [{"state": "ok", "times": 0.9, "position_mm": Vector2.ZERO, "case": PushCases.LANDING, "joint": "j", "kind": "motor", "arm_name": "arm 1 of 4", "worst": {"label": "x", "tag": "derived"}}]
	var fb := FirstBreak.compute({}, [], func(_i: int) -> bool: return true, joint, {}, hw)
	out.append(TestResult.new("first break: a standoff weaker than every joint is first", str(fb.get("which", "")) == FirstBreak.HARDWARE and _near(float(fb["times"]), 0.8), str(fb.get("which", ""))))
	hw["checks"][0]["times"] = 0.9
	var tie := FirstBreak.compute({}, [], func(_i: int) -> bool: return true, joint, {}, hw)
	out.append(TestResult.new("first break: a tie goes to the joint, not the standoff", str(tie.get("which", "")) == FirstBreak.JOINT, str(tie.get("which", ""))))
	var bend := {"case": PushCases.LANDING, "checks": [{"id": HardwareStrength.ID_BEND, "label": "Standoff bending", "state": "ok", "times": 0.1, "tag": SourceTag.DERIVED}]}
	var bfb := FirstBreak.compute({}, [], func(_i: int) -> bool: return true, joint, {}, bend)
	out.append(TestResult.new("first break: standoff bending below 1x (0.1) is a Fail and goes first, ahead of a 0.9x joint", str(bfb.get("which", "")) == FirstBreak.HARDWARE and _near(float(bfb["times"]), 0.1), str(bfb.get("which", ""))))
	hw["checks"][0]["state"] = HardwareStrength.NOT_CALCULATED
	hw["checks"][0]["times"] = 0.1
	var grey := FirstBreak.compute({}, [], func(_i: int) -> bool: return true, joint, {}, hw)
	out.append(TestResult.new("first break: a not-calculated standoff check is never first", str(grey.get("which", "")) == FirstBreak.JOINT, ""))
	return out


# ONE STANDOFF TIE FIGURE (item 8 fix), stock 5", two arms hit first. Post: 5.196 mm across, 3 mm bore, 21.5 mm long, clamped at both plates
# (M = F L / 2), 6061 yield 276 MPa. Z = pi (5.196^4 - 3^4) / (32 x 5.196) = 12.243 mm^3.
#   Bending tie across the front arm roots: 1932.2 N crosses the 2 standoffs outboard of the cut, 966.09 N each:
#     966.09 x 21.5 / 2 / 12.243 = 848.3 MPa, 276 / 848.3 = 0.3254x.
#   Twist tie along the left arm roots: 2712 N over 4 standoffs, 678.0 N each: 678.0 x 21.5 / 2 / 12.243 = 595.3 MPa, 0.4636x.
# Same post, same length, same end condition, same section: only the load differs (966 vs 678 N, ratio 1.425 = 0.4636 / 0.3254).
# The old Hardware row read the bending ties only (0.33) while the body text read the twist tie (0.46): now both read the weakest, 0.3254x.
static func _one_source() -> Array:
	var out: Array = []
	PushCases.forget()
	var s := DesignSession.default_for_class("five_inch")
	var inp := FrameTestReport.inputs_of(s, PartsCatalog.load_default())
	var arms := FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"]))
	var ctx := PushCases.context_of_build(inp["build"])
	var doc: AirframeDocument = inp["shape_doc"]
	var mats: FrameMaterials = inp["materials"]
	var two := PushCases.evaluate(PushCases.TWO_ARM, ctx, arms, PushCases.remembered())
	var body := BodyPlates.for_answer(doc, mats, two)
	var hw := HardwareStrength.for_answer(doc, mats, two, body)
	var bend := {}
	for c in hw["checks"]:
		if str(c["id"]) == HardwareStrength.ID_BEND:
			bend = c
	var st := BodyPlates.standoff_tie(body)
	var gt := BodyPlates.governing_tie(body)
	var z := PI * (pow(5.196152, 4.0) - 81.0) / (32.0 * 5.196152)
	# 45 deg weave fix: the 45-deg arms are softer (E 49 not 70), so the two-arm push falls x 0.83764 (F 408.77 -> 342.4 N): 966.09 -> 809.24 N a post,
	# 677.97 -> 567.9 N.
	var hand_bend := 276.0 / (809.24 * 21.5 * 0.5 / z)
	var hand_twist := 276.0 / (567.9 * 21.5 * 0.5 / z)
	out.append(TestResult.new("one source: hand-worked 809.24 N x 21.5 / 2 / 12.243 = 710.6 MPa, 276 / 710.6 = 0.3884x; 568 N gives 0.5535x", absf(hand_bend - 0.3884) < 0.0005 and absf(hand_twist - 0.5535) < 0.0005, "%s %s" % [hand_bend, hand_twist]))
	out.append(TestResult.new("one source: the 5\" two-arm standoff tie is 0.3884x, across the front arm roots (bending tie), 809 N a post", not st.is_empty()
		and absf(float(st["times"]) - hand_bend) < 0.0005 and str(st["name"]).contains("front arm roots") and str(st["kind"]) == "bending" and absf(float(st["each_n"]) - 809.24) < 0.5, str(st)))
	out.append(TestResult.new("one source: the Hardware 'Standoff bending' row, the body's governing tie and the record are the SAME figure (0.3884x)", not bend.is_empty()
		and str(bend["state"]) == HardwareStrength.OK and float(bend["times"]) == float(st["times"]) and float(gt.get("times", NAN)) == float(st["times"]), "%s %s %s" % [bend.get("times"), gt.get("times"), st.get("times")]))
	var tw_min := INF
	for sec in body["sections"]:
		var tt: Dictionary = (sec.get("twist", {}) as Dictionary).get("tie", {})
		if str(tt.get("state", "")) == BodyPlates.TIE_FAILS:
			tw_min = minf(tw_min, float(tt["times"]))
	out.append(TestResult.new("one source: the twist tie's 0.5535x is weaker than nothing below it: the record takes the lower 0.3884x, never the twist's", absf(tw_min - hand_twist) < 0.0005 and float(st["times"]) < tw_min, str(tw_min)))
	var txt := FrameTestReport.push_body_text(inp, two)
	# 45 deg weave fix: 0.3884x rounds to 0.39.
	out.append(TestResult.new("one source: the body text under the two-arm push names the same tie, 'gives way at 0.39 times'", txt.contains("front arm roots: it gives way at 0.39 times"), txt))
	var fb := FirstBreak.for_answer(doc, mats, JointStrength.with_motor(ctx, inp["build"]), two)
	# 45 deg weave fix: the arm's two-arm figure, 0.520 x (137.758 / 600) / 0.83764 = 0.1425x, is now below the tie's 0.3884x: the arm goes first.
	var arm2_t := float(two["arms"][0]["result"]["times"])
	out.append(TestResult.new("one source: the 5\" two-arm first break is the arm, 0.1425x, below the standoffs' bending 0.3884x", str(fb.get("which", "")) == "arm"
		and absf(float(fb["times"]) - arm2_t) < 1.0e-9 and absf(arm2_t - 0.1425) < 0.002 and float(st["times"]) > arm2_t, "%s %s %s" % [fb.get("which"), fb.get("name"), fb.get("times")]))
	# EVERY PUSH: the Hardware row, the body's governing tie and the record agree. One arm hits first is where the twist tie governs: its front
	# arm-root half puts 734.93 N on each post: 734.93 x 21.5 / 2 / 12.243 = 645.3 MPa, 276 / 645.3 = 0.4277x (the bending ties there: 0.459x).
	var disagree: Array = []
	var one_t := NAN
	for pid in PushCases.IDS:
		if str(pid) == PushCases.OWN:
			continue
		var a := PushCases.evaluate(str(pid), ctx, arms, PushCases.remembered())
		var b := BodyPlates.for_answer(doc, mats, a)
		var rec := BodyPlates.standoff_tie(b)
		var row := {}
		for c in HardwareStrength.for_answer(doc, mats, a, b)["checks"]:
			if str(c["id"]) == HardwareStrength.ID_BEND:
				row = c
		var g := BodyPlates.governing_tie(b)
		if rec.is_empty():
			# No tie loaded (the twist push): all three say so, the row grey.
			if str(row.get("state", "")) != HardwareStrength.NOT_CALCULATED or not g.is_empty():
				disagree.append([pid, row.get("state"), g])
		elif float(row.get("times", NAN)) != float(rec["times"]) or float(g.get("times", NAN)) != float(rec["times"]):
			disagree.append([pid, row.get("times"), g.get("times"), rec.get("times")])
		if str(pid) == PushCases.ONE_ARM:
			one_t = float(rec.get("times", NAN))
	out.append(TestResult.new("one source: on every push the Hardware row, the body's governing tie and the record are one figure", disagree.is_empty(), str(disagree)))
	# 45 deg weave fix: the one-arm push falls x 0.83806 (F 579.55 -> 485.7 N): 734.93 -> 615.92 N a post, 540.8 MPa, 0.5103x (bending ties 0.459 -> 0.548x).
	var hand_one := 276.0 / (615.92 * 21.5 * 0.5 / z)
	out.append(TestResult.new("one source: one arm first, the twist tie governs at the hand-worked %.4fx (615.92 N a post), not the bending ties' 0.548x" % hand_one, absf(one_t - hand_one) < 0.0005 and absf(hand_one - 0.5103) < 0.0005, str(one_t)))
	var marks := StrengthMapBlock.standoff_marks(doc, hw)
	var lo := INF
	var n_fig := 0
	for m in marks:
		if not is_nan(float(m["times"])):
			n_fig += 1
			lo = minf(lo, float(m["times"]))
	out.append(TestResult.new("markers: one mark per drawn standoff (%d), the weakest mark is the row's 0.3254x" % FrameHardware.standoffs(doc).size(), marks.size() == FrameHardware.standoffs(doc).size()
		and n_fig > 0 and lo == float(st["times"]), "%d marks, %d with a figure, low %s" % [marks.size(), n_fig, lo]))
	out.append(TestResult.new("markers: on the limit scale a 0.3254x standoff is the over-the-limit pink; a 2x one is the ramp at 0.5; a not-calculated one grey",
		StrengthMapCanvas.standoff_colour(0.3254, StrengthMap.COMPARE_LIMIT, NAN) == StrengthMapCanvas.OVER and StrengthMapCanvas.standoff_colour(2.0, StrengthMap.COMPARE_LIMIT, NAN) == StrengthMapCanvas.ramp(0.5)
		and StrengthMapCanvas.standoff_colour(NAN, StrengthMap.COMPARE_LIMIT, NAN) == StrengthMapCanvas.UNCHECKED_FILL, ""))
	return out


static func _report() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var rows := FrameTestReport.collect(DesignSession.default_for_class("five_inch"), catalog, 2.0)
	var by := {}
	for r in rows:
		by[str(r["id"])] = r
	out.append(TestResult.new("report: the old 'standoffs bending or stripping' not-predicted row is gone", not by.has("np_standoffs"), ""))
	for spec in FrameTestReport.HARDWARE_ROWS:
		out.append(TestResult.new("report: the 5\" has a '%s' row going to the Hardware tab" % spec[0], by.has(spec[0]) and str((by[spec[0]]["fix"] as Dictionary).get("tab", "")) == "hardware", ""))
	var bend: Dictionary = by.get("hw_standoff_bending", {})
	out.append(TestResult.new("report: a calculated row under 1 times over is Fail (the 5\"'s standoff bending)", bend.get("has_margin", false) and (float(bend["margin"]) >= 1.0 or str(bend["result"]) == FrameTestReport.FAIL), "%s %s" % [bend.get("margin"), bend.get("result")]))
	var motor: Dictionary = by.get("hw_motor_thread_stripping", {})
	out.append(TestResult.new("report: the motor's thread (no material) is not predicted, grey, never a pass", str(motor.get("result", "")) == FrameTestReport.NOT_PREDICTED, str(motor.get("result", ""))))
	var buck: Dictionary = by.get("hw_standoff_buckling", {})
	out.append(TestResult.new("report: the 5\"'s standoff buckling is worked out in the landing, with its source", buck.get("has_margin", false) and str(buck["value"]).contains("landing") and str(buck["why"]).contains("wikipedia"), str(buck.get("value", ""))))
	return out


static func _five_inputs() -> Dictionary:
	PushCases.forget()
	return FrameTestReport.inputs_of(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())


# STOCK 5", hand-worked.
#   Mass: 8 hex standoffs 5.196 AF x 3 bore x 21.5 mm, 6061 2.70 g/cm3: the hex section (sqrt3/2) AF^2 - pi/4 d^2 = 23.383 - 7.0686
#   = 16.314 mm2 x 21.5 x 2.7e-3 = 0.94703 g; x 8 = 7.5763 g.
#   16 button-head M3 x 8 standoff screws, ISO 7380-1 0.50 g each = 8.00 g. Sum 15.576 g (the old socket-head price was 20.38 g).
#   The motor (2207 1960KV) has no listing stating its screws: 16 motor screws (4 drawn holes x 4 motors) listed, length not sourced, no mass.
#   Buckling in the flat landing: A = pi/4 (27 - 9) = 14.1372 mm2, I = pi/64 (729 - 81) = 31.8086 mm4, r = 1.5 mm, K 0.5 (clamped):
#   KL/r = 7.1667 < 70.197 (Johnson): P = A (276 - (276 x 7.1667)^2 / (4 pi^2 68900)) = 3881.5 N. Pinned (K 1): 3820.6 N.
static func _hand_column(k: float) -> float:
	var a := PI / 4.0 * (27.0 - 9.0)
	var lam := k * 21.5 / 1.5
	return a * (276.0 - pow(276.0 * lam, 2.0) / (4.0 * PI * PI * 68900.0))


static func _five_inch() -> Array:
	var out: Array = []
	var inp := _five_inputs()
	var doc: AirframeDocument = inp["shape_doc"]
	var mats: FrameMaterials = inp["materials"]
	var spec := HardwareStrength.motor_screw_spec(inp["build"])
	var groups := HardwareStrength.groups(doc, mats, spec)
	var screws := {}
	var motor := {}
	for g in groups:
		if bool(g.get("motor", false)):
			motor = g
		elif str(g["kind"]) == HardwareStrength.KIND_SCREW:
			screws = g
	out.append(TestResult.new("5\": the 16 standoff screws are the drawn button heads, ISO 7380-1 0.50 g each = 8.0 g, tagged estimate (length picked)", int(screws.get("count", 0)) == 16
		and _near(float(screws.get("g", 0.0)), 8.0) and str(screws.get("tag", "")) == SourceTag.ESTIMATE and str(screws.get("source", "")).contains("7380-1") and str(screws.get("source", "")).contains("length not sourced"), str(screws)))
	out.append(TestResult.new("5\": the 16 motor screws are listed (4 drawn holes x 4 motors), M3, length not sourced, no mass (never 0 g)", int(motor.get("count", 0)) == 16
		and str(motor.get("label", "")).begins_with("M3") and is_nan(float(motor.get("g", 0.0))) and str(motor.get("tag", "")) == SourceTag.NOT_SOURCED and str(motor.get("source", "")).contains("length not sourced"), str(motor)))
	var mt := HardwareStrength.mass_total(doc, mats, spec)
	out.append(TestResult.new("5\": hardware mass, hand-worked, 7.5763 + 8.00 = 15.576 g, estimate, leaving out the wires and the motor screws", _near(float(mt["g"]), 15.5763, 1.0e-4)
		and str(mt["tag"]) == SourceTag.ESTIMATE and (mt["excluded"] as Array).size() == 2, str(mt)))
	out.append(TestResult.new("5\": FrameHardware.mass_g with the motor agrees with the sum", _near(FrameHardware.mass_g(doc, mats, spec), float(mt["g"]), 1.0e-9), ""))
	# Buckling: the landing's row against the hand column (a K that is not the clamped 0.5 moves it 1.6 %).
	var ctx := PushCases.context_of_build(inp["build"])
	var arms := FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], mats))
	var land := PushCases.evaluate(PushCases.LANDING, ctx, arms, PushCases.remembered())
	var buck := {}
	for c in HardwareStrength.for_answer(doc, mats, land, BodyPlates.for_answer(doc, mats, land))["checks"]:
		if str(c["id"]) == HardwareStrength.ID_BUCKLE:
			buck = c
	var hand := _hand_column(0.5)
	out.append(TestResult.new("5\": standoff buckling, hand-worked Johnson column with K 0.5 = %.1f N, so %.2fx in the landing" % [hand, hand / float(buck.get("force", NAN))],
		not buck.is_empty() and _near(float(buck["limit"]), hand, 2.0e-4) and _near(float(buck["times"]), hand / float(buck["force"]), 2.0e-4) and absf(hand - 3881.5) < 1.0, "%s %s" % [buck.get("limit"), hand]))
	out.append(TestResult.new("5\": its pinned worst case is the hand-worked K 1 column (%.1f N)" % _hand_column(1.0), not buck.is_empty() and _near(float(buck["worst"]), _hand_column(1.0) / float(buck["force"]), 2.0e-4), str(buck.get("worst"))))
	return out


# Motor screws come from the motor's listing, never from a drawn screw elsewhere (the old row priced a standoff screw 100 mm away).
# A listed XING2 2207: 4 x M3 x 8 a motor. Over a 5 mm arm and no pad it reaches 3 mm into the motor; no motor's tapped depth is sourced,
# so both threads are grey. Given a depth of 4 mm and a 6061 bell: engaged min(3, 4) = 3 mm, NASA area pi 2.67524 x 3 / 3 = 8.4045 mm2,
# x 207 = 1739.7 N.
static func _motor_screws() -> Array:
	var out: Array = []
	var inp := _five_inputs()
	var b: Build = inp["build"]
	var listed := b.motor.duplicate()
	listed["name"] = "iFlight XING2 2207 1800KV"
	var saved := b.motor
	b.motor = listed
	var spec := HardwareStrength.motor_screw_spec(b)
	var g := HardwareStrength.motor_group(HardwareStrength.for_doc(spec, inp["shape_doc"]))
	b.motor = saved
	out.append(TestResult.new("motor screws: a listed XING2 2207 gives 4 x M3 x 8 a motor, 16 on 4 motors, length sourced", _near(float(spec.get("length_mm", 0.0)), 8.0) and int(spec.get("count", 0)) == 16
		and str(spec.get("length_tag", "")) == SourceTag.SOURCED, str(spec)))
	out.append(TestResult.new("motor screws: no head type is listed, so 16 x 0.80 g (ISO 4762, the heaviest) = 12.8 g, estimate, naming the 0.5 g lightest", _near(float(g["g"]), 12.8)
		and str(g["tag"]) == SourceTag.ESTIMATE and str(g["source"]).contains("upper bound") and str(g["source"]).contains("7380-1"), str(g)))
	var bolt := {"thread_d_mm": 3.0, "centre": Vector2(100, 0)}
	var cs := HardwareStrength.motor_screw_checks(null, bolt, 5.0, 50.0, 10.0, {"soft_mount_mm": 0.0, "motor_screw": spec}, "8.8")
	var strip := {}
	for c in cs:
		if str(c["id"]) == HardwareStrength.ID_MOTOR_STRIP:
			strip = c
	out.append(TestResult.new("motor screws: no tapped depth in the motor's data: grey 'motor thread depth not sourced', with the 3 mm reach", str(strip.get("state", "")) == HardwareStrength.NOT_CALCULATED
		and str(strip.get("reason", "")).contains("motor thread depth not sourced") and str(strip.get("reason", "")).contains("reaches 3 mm"), str(strip)))
	out.append(TestResult.new("motor screws: one reach figure, 8 - 5 - 0 = 3 mm", _near(HardwareStrength.motor_screw_reach_mm(spec, 5.0, 0.0), 3.0), ""))
	var deep := spec.duplicate()
	deep["thread_depth_mm"] = 4.0
	deep["thread_material_id"] = "aluminium_6061"
	var dc := HardwareStrength.motor_screw_checks(null, bolt, 5.0, 50.0, 10.0, {"soft_mount_mm": 0.0, "motor_screw": deep}, "8.8")
	var inner := {}
	for c in dc:
		if str(c["id"]) == HardwareStrength.ID_MOTOR_STRIP_MOTOR:
			inner = c
	out.append(TestResult.new("motor screws: given a 4 mm tapped depth into 6061 the motor's thread strips at the hand-worked 1739.7 N (34.79x a 50 N pull)", str(inner.get("state", "")) == HardwareStrength.OK
		and _near(float(inner["limit"]), 1739.73) and _near(float(inner["times"]), 34.7947), str(inner.get("limit"))))
	# The stock 5" (no listing): the report's motor-stripping rows are grey with the reason, never a standoff screw's figure.
	var rows := FrameTestReport.hardware_rows(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var row := {}
	for r in rows:
		if str(r["id"]) == "hw_screw_thread_stripping":
			row = r
	out.append(TestResult.new("motor screws: the 5\"'s motor screw stripping row is grey 'motor thread depth not sourced', not 2917x", str(row.get("result", "")) == FrameTestReport.NOT_PREDICTED
		and str(row.get("why", "")).contains("motor thread depth not sourced"), str(row.get("why", ""))))
	return out


# ---------------------------------------------------------------------------
# Item 8c
# ---------------------------------------------------------------------------

## The four builds every mass caller is checked on: the stock 5", the Heavy Lift X8 (16 drawn motor screws, picked length), the 3.5"
## and the 5" with a listed XING2 2207 (4 x M3 x 8 a motor, length sourced).
static func _builds() -> Array:
	var catalog := PartsCatalog.load_default()
	var out: Array = []
	for pair in [["5\"", "five_inch"], ["X8", "heavy_lift_x8"], ["3.5\"", "sub250_35"]]:
		PushCases.forget()
		var inp := FrameTestReport.inputs_of(DesignSession.default_for_class(pair[1]), catalog)
		out.append({"name": pair[0], "doc": inp["shape_doc"], "build": inp["build"], "spec": HardwareStrength.motor_screw_spec(inp["build"])})
	PushCases.forget()
	var five := FrameTestReport.inputs_of(DesignSession.default_for_class("five_inch"), catalog)
	var b: Build = five["build"]
	var listed := b.motor.duplicate()
	listed["name"] = "iFlight XING2 2207 1800KV"
	b.motor = listed
	out.append({"name": "5\" + XING2", "doc": five["shape_doc"], "build": b, "spec": HardwareStrength.motor_screw_spec(b)})
	return out


static func _tab_for(doc: AirframeDocument, spec: Variant) -> FastenersDetails:
	var tab := FastenersDetails.new()
	tab.render(doc)
	tab.motor_screws = spec
	return tab


static func _motor_g(groups: Array) -> float:
	for g in groups:
		if bool(g.get("motor", false)) and is_finite(float(g["g"])):
			return float(g["g"])
	return 0.0


static func _hardware_in_frame_g(doc: AirframeDocument, mats: FrameMaterials) -> float:
	var bare := AirframeDocument.from_dictionary(doc.to_dictionary())
	bare.hardware = []
	return AirframeProperties.compute(doc, mats).total_mass_g() - AirframeProperties.compute(bare, mats).total_mass_g()


# ONE MASS PATH: the Hardware tab's figure, and every other caller equal to it for the same design. The X8 used to price its 16 drawn
# motor screws (picked 8 mm length, 0.80 g each) on the build sheet and the section rows: 21.9 g there against the tab's 9.1 g.
static func _one_mass_path() -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	for b in _builds():
		var doc: AirframeDocument = b["doc"]
		var tab := _tab_for(doc, b["spec"])
		var tab_g := float(tab.mass_total()["g"])
		var groups := tab._groups()
		tab.free()
		var n := str(b["name"])
		var ctx := {"frame_document": doc}
		out.append(TestResult.new("one mass path, %s: the Hardware tab's figure is a real figure (%.2f g)" % [n, tab_g], tab_g > 0.0, str(tab_g)))
		var sheet_g := float(BuildSheet.compose(doc, {}, b["spec"])["mass"]["hardware_g"])
		out.append(TestResult.new("one mass path, %s: the build sheet's hardware equals the Hardware tab's" % n, _near(sheet_g, tab_g, 1.0e-9), "%s vs %s" % [sheet_g, tab_g]))
		out.append(TestResult.new("one mass path, %s: FrameHardware.mass_g equals the Hardware tab's" % n, _near(FrameHardware.mass_g(doc, mats, b["spec"]), tab_g, 1.0e-9), ""))
		var row := SectionRows.number_of(&"hardware", b["build"], ctx)
		out.append(TestResult.new("one mass path, %s: the section row reads the Hardware tab's ~%d g" % [n, roundi(tab_g)], row == "~%d g hardware" % roundi(tab_g), row))
		var page := SectionRows.page_numbers(&"hardware", b["build"], ctx)
		out.append(TestResult.new("one mass path, %s: the section page reads the Hardware tab's ~%d g" % [n, roundi(tab_g)], not page.is_empty() and page[0] == ["Hardware", "~%d g" % roundi(tab_g)], str(page)))
		# The frame's own mass carries the drawn hardware without any motor screw: the tab's figure less its motor-screw group.
		var in_frame := _hardware_in_frame_g(doc, mats)
		out.append(TestResult.new("one mass path, %s: the frame (aircraft) mass carries the tab's hardware less the motor's own screws (%.2f g)" % [n, tab_g - _motor_g(groups)],
			_near(in_frame, tab_g - _motor_g(groups), 1.0e-6), "%s vs %s" % [in_frame, tab_g - _motor_g(groups)]))
		if n == "X8":
			out.append(TestResult.new("one mass path, X8: with no build known, FrameHardware.mass_g still prices no drawn motor screw (the tab's %.2f g, never 21.9)" % tab_g,
				_near(FrameHardware.mass_g(doc, mats), tab_g, 1.0e-9), str(FrameHardware.mass_g(doc, mats))))
			out.append(TestResult.new("one mass path, X8: no unsourced motor screw is priced (the tab's figure has no motor-screw grams)", _motor_g(groups) == 0.0 and tab_g < 15.0, str(tab_g)))
		if n.contains("XING2"):
			out.append(TestResult.new("one mass path, 5\" + XING2: the listed motor screws are in (15.576 + 16 x 0.80 = 28.376 g)", _near(tab_g, 28.3763, 1.0e-4), str(tab_g)))
	return out


# The "Screws" header counts from the same list as the rows: X8 8 frame + 32 motor = 40 x M3; 5" + XING2 16 + 16 = 32 x M3.
static func _screw_count() -> Array:
	var out: Array = []
	for b in _builds():
		var tab := _tab_for(b["doc"], b["spec"])
		var counted := 0
		for g in tab._groups():
			if str(g["kind"]) == HardwareStrength.KIND_SCREW and is_finite(float(g.get("thread_d_mm", NAN))):
				counted += int(g["count"])
		var header := tab.row_text("screws")
		tab.free()
		var head_n := 0
		for part in header.split(", "):
			head_n += int(part.split(" ")[0])
		out.append(TestResult.new("screw count, %s: the header's count (%s) is the rows' %d" % [b["name"], header, counted], counted > 0 and head_n == counted, header))
		if str(b["name"]) == "X8":
			out.append(TestResult.new("screw count, X8: 40 x M3 (8 frame + 32 motor)", header.begins_with("40 × M3"), header))
		if str(b["name"]).contains("XING2"):
			out.append(TestResult.new("screw count, 5\" + XING2: 32 x M3", header.begins_with("32 × M3"), header))
	return out


# The engagement figure (screw length less the arm and pad) is tagged the weakest of its inputs: the stock 5"'s arm is an estimate on the
# Arms tab, so 8 (sourced) - 5.0 (estimate) is an estimate, never derived.
static func _engagement_tag() -> Array:
	var out: Array = []
	var bs := _builds()
	var x: Dictionary = bs[3]
	var tab := _tab_for(x["doc"], x["spec"])
	var f := tab.fact("engagement")
	var geo := tab.geometry_tag()
	tab.free()
	out.append(TestResult.new("engagement tag: the stock 5\"'s arm thickness is an estimate on the Arms tab (the precondition)", geo == SourceTag.ESTIMATE, geo))
	out.append(TestResult.new("engagement tag: 3.0 mm with the XING2, tagged estimate (the weakest of sourced length and estimate arm)", str(f.get("value", "")).begins_with("3.0 mm") and str(f.get("tag", "")) == SourceTag.ESTIMATE, str(f)))
	# The engagement into the standoffs: a picked screw length makes the stripping rows estimate (the Tests tab caught this alone before).
	var inp := _five_inputs()
	var res := HardwareStrength.for_answer(inp["shape_doc"], inp["materials"], PushCases.evaluate(PushCases.HOVER, PushCases.context_of_build(inp["build"]),
		FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"])), PushCases.remembered()), {})
	var seen := 0
	for c in res["checks"]:
		if str(c["id"]) in [HardwareStrength.ID_STRIP_STANDOFF, HardwareStrength.ID_STRIP_SCREW]:
			seen += 1
			out.append(TestResult.new("engagement tag: the 5\"'s %s is estimate (its screws' 8 mm is a picked length)" % str(c["id"]), str(c["state"]) == HardwareStrength.OK and str(c["tag"]) == SourceTag.ESTIMATE, str(c["tag"])))
	out.append(TestResult.new("engagement tag: both stripping rows were read in the hover", seen == 2, str(seen)))
	return out


# No soft-mount gap: the bending check does not apply. Grey "not applicable: no gap", never a pass with a margin.
static func _no_gap() -> Array:
	var out: Array = []
	var cs := HardwareStrength.motor_screw_checks(null, {"thread_d_mm": 3.0}, 5.0, 50.0, 10.0, {"soft_mount_mm": 0.0}, "8.8")
	var bend: Dictionary = cs[0]
	out.append(TestResult.new("no gap: the motor screw bending check is not calculated, 'not applicable: no gap', with no margin", str(bend["state"]) == HardwareStrength.NOT_CALCULATED
		and str(bend["reason"]).begins_with("not applicable: no gap") and not is_finite(float(bend["times"])), str(bend)))
	var rows := FrameTestReport.hardware_rows(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var row := {}
	for r in rows:
		if str(r["id"]) == "hw_screw_bending":
			row = r
	out.append(TestResult.new("no gap: the 5\"'s Tests row is grey (not predicted), never a pass", str(row.get("result", "")) == FrameTestReport.NOT_PREDICTED and not bool(row.get("has_margin", true)), str(row.get("result", ""))))
	var tab := FastenersDetails.new()
	tab.hardware_rows = rows
	var f := {}
	for i in rows.size():
		if str(rows[i]["id"]) == "hw_screw_bending":
			f = tab.fact("hwc:%d" % i)
	tab.free()
	out.append(TestResult.new("no gap: the Hardware tab's row reads grey 'not applicable: no gap'", str(f.get("value", "")) == "not applicable: no gap" and f.get("colour", Color.BLACK) == FrameTestsTab._ink(FrameTestReport.NOT_PREDICTED), str(f)))
	return out


# The weaker thread decides: on the stock 5" (6061 standoffs, steel screws) the aluminium thread is the lower, and it is the one the
# stripping pick returns, at the hand-worked 207 MPa x pi 2.67524 x L / 3. Taking the higher (the steel's) must fail here.
static func _weaker_thread() -> Array:
	var out: Array = []
	var inp := _five_inputs()
	var res := HardwareStrength.for_answer(inp["shape_doc"], inp["materials"], PushCases.evaluate(PushCases.HOVER, PushCases.context_of_build(inp["build"]),
		FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"])), PushCases.remembered()), {})
	var by := {}
	for c in res["checks"]:
		by[str(c["id"])] = c
	var al: Dictionary = by.get(HardwareStrength.ID_STRIP_STANDOFF, {})
	var st: Dictionary = by.get(HardwareStrength.ID_STRIP_SCREW, {})
	var both := not al.is_empty() and not st.is_empty() and str(al.get("state", "")) == HardwareStrength.OK and str(st.get("state", "")) == HardwareStrength.OK
	out.append(TestResult.new("weaker thread: both threads are calculated on the 5\"", both, "%s %s" % [al.get("state"), st.get("state")]))
	var le := float(al.get("engaged_mm", NAN))
	var hand := 207.0 * PI * (3.0 - 0.64952 * 0.5) * le / 3.0
	out.append(TestResult.new("weaker thread: the aluminium's limit is the hand-worked 207 x pi 2.6752 x %s / 3 = %.1f N" % [le, hand], both and _near(float(al["limit"]), hand, 1.0e-4), str(al.get("limit"))))
	var pick := HardwareStrength.weakest(res, [HardwareStrength.ID_BEND, HardwareStrength.ID_BUCKLE, HardwareStrength.ID_MOTOR_BEND, HardwareStrength.ID_MOTOR_STRIP, HardwareStrength.ID_MOTOR_STRIP_MOTOR])
	out.append(TestResult.new("weaker thread: the stripping pick is the aluminium's (the lower), never the steel's", both and str(pick.get("id", "")) == HardwareStrength.ID_STRIP_STANDOFF
		and float(pick["times"]) < float(st["times"]), str(pick.get("id", ""))))
	return out


# ---------------------------------------------------------------------------
# Item 8d
# ---------------------------------------------------------------------------

# Three single-figure rules on the four builds: the weigh sheet's motor-screw line is the tab's motor group (12.8 g estimate with the
# XING2, 0 g not sourced without a listing); "Share of frame mass" counts frame hardware only; the no-gap bending row is tagged absent.
static func _item8d() -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	for b in _builds():
		var n := str(b["name"])
		var doc: AirframeDocument = b["doc"]
		var tab := _tab_for(doc, b["spec"])
		var tab_motor_g := _motor_g(tab._groups())
		tab.flown_mass_g = 110.0
		tab._props = AirframeProperties.compute(doc, mats)
		var share := tab.row_text("hardware_share")
		tab.free()
		var line := {}
		for l in WeighSheet.lines(b["build"]):
			if str(l["id"]) == "hw_motor_screws":
				line = l
		var want_tag := SourceTag.ESTIMATE if tab_motor_g > 0.0 else "not sourced"
		out.append(TestResult.new("8d one figure, %s: the weigh sheet's motor-screw line is the Hardware tab's %.2f g (%s)" % [n, tab_motor_g, want_tag],
			not line.is_empty() and _near(float(line.get("estimate_g", line["mass_g"])), tab_motor_g, 1.0e-9) and str(line["source"]) == want_tag, str(line)))
		var frame_only := FrameHardware.mass_g(doc, mats)
		var pct := roundi(frame_only / 110.0 * 100.0)
		out.append(TestResult.new("8d share, %s: the share of frame mass counts frame hardware only (%.2f g, %d%%), and says so" % [n, frame_only, pct],
			share.begins_with(FastenersDetails._share_text(frame_only / 110.0 * 100.0) + " of the 110 g frame") and share.contains("motor screws not counted"), share))
	var rows := FrameTestReport.hardware_rows(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var row := {}
	for r in rows:
		if str(r["id"]) == "hw_screw_bending":
			row = r
	var cs := HardwareStrength.motor_screw_checks(null, {"thread_d_mm": 3.0}, 5.0, 50.0, 10.0, {"soft_mount_mm": 0.0}, "8.8")
	var hw_tab := FastenersDetails.new()
	hw_tab.hardware_rows = rows
	var f := {}
	for i in rows.size():
		if str(rows[i]["id"]) == "hw_screw_bending":
			f = hw_tab.fact("hwc:%d" % i)
	hw_tab.free()
	var node := FrameTestsTab.source_node(row)
	var shown := (node as Label).text if node is Label else "a %s tag" % str(node.get("word"))
	node.free()
	out.append(TestResult.new("8d no gap: the bending row is tagged not applicable, never 'not sourced': the check, the Hardware tab row, the Tests row",
		str(cs[0]["tag"]) == SourceTag.ABSENT and str(f.get("tag", "")) == SourceTag.ABSENT and shown == "not applicable", "%s / %s / %s" % [cs[0]["tag"], f.get("tag", ""), shown]))
	return out


# ---------------------------------------------------------------------------
# Item 8e: every caller against the Hardware tab, run from each caller's own suite
# ---------------------------------------------------------------------------

## The four callers of the Hardware tab's ONE mass path, on the four builds, each against the tab: the exported HTML build sheet (written
## directly and through export_frame with the build), the weigh sheet's motor-screw line, the tab's "Share of frame mass" (frame hardware
## only), and the section row and page. Called from the build sheet, section list, weigh sheet and frame export suites, so a caller that
## takes its own path (drops the motor, prices its own screws, counts the motor screws in the share) fails in the suite that owns it too.
static func callers_agree(suite: String) -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	var catalog := PartsCatalog.load_default()
	var k := 0
	for b in _builds():
		var n := str(b["name"])
		var doc: AirframeDocument = b["doc"]
		var tab := _tab_for(doc, b["spec"])
		var tab_g := float(tab.mass_total()["g"])
		var tab_n := TestBuildSheet._summary_count(tab.row_text("screws").split(" — ")[0])
		var tab_motor_g := _motor_g(tab._groups())
		tab.flown_mass_g = 110.0
		tab._props = AirframeProperties.compute(doc, mats)
		var share := tab.row_text("hardware_share")
		tab.free()
		# Export, direct.
		var path := "user://item8e_%s_%d.html" % [suite.to_snake_case(), k]
		var wrote := FrameExport.write(doc, path, FrameExport.LAYOUT_ASSEMBLY, b["spec"])
		var f := TestBuildSheet._html_figures(FileAccess.get_file_as_string(path))
		out.append(TestResult.new("8e %s, %s: the exported HTML sheet prints the tab's %.1f g and %d screws" % [suite, n, tab_g, tab_n],
			wrote and is_equal_approx(float(f["g"]), snappedf(tab_g, 0.1)) and int(f["screws"]) == tab_n, "%s vs %.1f g / %d" % [f, tab_g, tab_n]))
		# Export, through the op with the room's build.
		var op_path := "user://item8e_%s_op_%d.html" % [suite.to_snake_case(), k]
		var ctx := OpCtx.for_session(null, catalog)
		ctx.frame_doc = doc
		ctx.frame_persist = false
		ctx.build = b["build"]
		var done := Ops.run("export_frame", ctx, {"path": op_path, "layout": FrameExport.LAYOUT_ASSEMBLY})
		var g := TestBuildSheet._html_figures(FileAccess.get_file_as_string(op_path))
		out.append(TestResult.new("8e %s, %s: export_frame with the build prints the tab's figures" % [suite, n],
			bool(done.get("ok", false)) and is_equal_approx(float(g["g"]), snappedf(tab_g, 0.1)) and int(g["screws"]) == tab_n, "%s %s" % [done, g]))
		for p in [path, op_path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
		# Weigh sheet: the motor-screw line's figure is the tab's motor group, and it stays out of the total.
		var line := {}
		for l in WeighSheet.lines(b["build"]):
			if str(l["id"]) == "hw_motor_screws":
				line = l
		var line_g := float(line.get("estimate_g", line.get("mass_g", NAN)))
		out.append(TestResult.new("8e %s, %s: the weigh sheet's motor-screw figure is the tab's %.2f g, and not in the total" % [suite, n, tab_motor_g],
			not line.is_empty() and _near(line_g, tab_motor_g, 1.0e-9) and float(line["mass_g"]) == 0.0, str(line)))
		# Share: frame hardware only.
		var frame_only := FrameHardware.mass_g(doc, mats)
		out.append(TestResult.new("8e %s, %s: the share of frame mass counts frame hardware only (%.2f g of 110 g)" % [suite, n, frame_only],
			share.begins_with(FastenersDetails._share_text(frame_only / 110.0 * 100.0) + " of the 110 g frame"), share))
		# Section row and page.
		var sctx := {"frame_document": doc}
		var row := SectionRows.number_of(&"hardware", b["build"], sctx)
		var page := SectionRows.page_numbers(&"hardware", b["build"], sctx)
		out.append(TestResult.new("8e %s, %s: the section row and page read the tab's ~%d g" % [suite, n, roundi(tab_g)],
			row == "~%d g hardware" % roundi(tab_g) and not page.is_empty() and page[0] == ["Hardware", "~%d g" % roundi(tab_g)], "%s / %s" % [row, page]))
		k += 1
	return out
