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
		"report": _report(),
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


# Roy Mech: A = 0.5 pi d_p L_e, d_p = D - 0.64952 p. M3 (p 0.5), L_e 6 mm: d_p = 2.67524, A = 25.2135 mm2; into 6061 (207 MPa shear)
# the standoff's thread strips at 207 x 25.2135 = 5219.2 N; the 8.8 screw's (0.6 x 800 = 480 MPa) at 12102.5 N.
static func _stripping() -> Array:
	var out: Array = []
	out.append(TestResult.new("stripping, hand-worked: an M3 thread engaged 6 mm has 25.2135 mm2 of shear area", _near(HardwareStrength.stripping_area_mm2(3.0, 6.0), 25.21354), str(HardwareStrength.stripping_area_mm2(3.0, 6.0))))
	var cs := HardwareStrength.stripping_checks(3.0, 6.0, 100.0, {"mpa": 207.0, "text": "6061", "tag": SourceTag.SOURCED}, "8.8", [HardwareStrength.ID_STRIP_STANDOFF, HardwareStrength.ID_STRIP_SCREW], "standoff")
	out.append(TestResult.new("stripping, hand-worked: the 6061 standoff's thread strips at 5219.2 N, 52.19 times a 100 N pull", _near(float(cs[0]["limit"]), 5219.20) and _near(float(cs[0]["times"]), 52.192), "%s" % cs[0]["limit"]))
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
	out.append(TestResult.new("screw bending: no pad, no gap: the screw is not bent (shear only)", bool(flat[0].get("no_gap", false)) and is_inf(float(flat[0]["times"])), ""))
	out.append(TestResult.new("screw bending: a motor screw with none drawn has no stripping figure", str(flat[flat.size() - 1]["state"]) == HardwareStrength.NOT_CALCULATED, ""))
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
	out.append(TestResult.new("mass: the screw is sourced, with its catalogue URL, and says the head type is not drawn", str(m["tag"]) == SourceTag.SOURCED and str(m["source"]).contains("fasten.it") and str(m["source"]).contains("not drawn"), str(m["source"])))
	var button := screw.duplicate()
	button["head_standard"] = "ISO 7380-1"
	out.append(TestResult.new("mass: a drawn ISO 7380-1 button head reads its own 0.5 g", _near(float(HardwareStrength.item_mass(button, mats)["g"]), 0.5), ""))
	var pm := HardwareStrength.item_mass(post, mats)
	out.append(TestResult.new("mass: the standoff (no catalogue lists it) is derived, naming the density's source", str(pm["tag"]) == SourceTag.DERIVED and str(pm["source"]).contains("wikipedia"), str(pm["source"])))
	var odd := screw.duplicate()
	odd["shank_len_mm"] = 7.0
	out.append(TestResult.new("mass: a length no catalogue lists falls back to the derived figure", str(HardwareStrength.item_mass(odd, mats)["tag"]) == SourceTag.DERIVED, ""))
	var groups := HardwareStrength.groups(doc, mats)
	out.append(TestResult.new("mass: the Hardware tab groups two screws in one row and the standoff in another", groups.size() == 2 and int(groups[0]["count"]) == 2 and _near(float(groups[0]["g"]), 1.6), "%d" % groups.size()))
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
	var hand_bend := 276.0 / (966.09 * 21.5 * 0.5 / z)
	var hand_twist := 276.0 / (677.97 * 21.5 * 0.5 / z)
	out.append(TestResult.new("one source: hand-worked 966.09 N x 21.5 / 2 / 12.243 = 848.3 MPa, 276 / 848.3 = 0.3254x; 678 N gives 0.4636x", absf(hand_bend - 0.3254) < 0.0005 and absf(hand_twist - 0.4636) < 0.0005, "%s %s" % [hand_bend, hand_twist]))
	out.append(TestResult.new("one source: the 5\" two-arm standoff tie is 0.3254x, across the front arm roots (bending tie), 966 N a post", not st.is_empty()
		and absf(float(st["times"]) - 0.3254) < 0.0005 and str(st["name"]).contains("front arm roots") and str(st["kind"]) == "bending" and absf(float(st["each_n"]) - 966.09) < 0.05, str(st)))
	out.append(TestResult.new("one source: the Hardware 'Standoff bending' row, the body's governing tie and the record are the SAME figure (0.3254x)", not bend.is_empty()
		and str(bend["state"]) == HardwareStrength.OK and float(bend["times"]) == float(st["times"]) and float(gt.get("times", NAN)) == float(st["times"]), "%s %s %s" % [bend.get("times"), gt.get("times"), st.get("times")]))
	var tw_min := INF
	for sec in body["sections"]:
		var tt: Dictionary = (sec.get("twist", {}) as Dictionary).get("tie", {})
		if str(tt.get("state", "")) == BodyPlates.TIE_FAILS:
			tw_min = minf(tw_min, float(tt["times"]))
	out.append(TestResult.new("one source: the twist tie's 0.4636x is weaker than nothing below it: the record takes the lower 0.3254x, never the twist's", absf(tw_min - 0.4636) < 0.0005 and float(st["times"]) < tw_min, str(tw_min)))
	var txt := FrameTestReport.push_body_text(inp, two)
	out.append(TestResult.new("one source: the body text under the two-arm push names the same tie, 'gives way at 0.33 times'", txt.contains("front arm roots: it gives way at 0.33 times"), txt))
	var fb := FirstBreak.for_answer(doc, mats, JointStrength.with_motor(ctx, inp["build"]), two)
	out.append(TestResult.new("one source: the 5\" two-arm first break is the standoffs' bending, 0.3254x (below 1x: a Fail joins first break)", str(fb.get("which", "")) == FirstBreak.HARDWARE
		and str(fb.get("check", "")) == HardwareStrength.ID_BEND and absf(float(fb["times"]) - 0.3254) < 0.0005, "%s %s %s" % [fb.get("which"), fb.get("name"), fb.get("times")]))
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
	var hand_one := 276.0 / (734.93 * 21.5 * 0.5 / z)
	out.append(TestResult.new("one source: one arm first, the twist tie governs at the hand-worked %.4fx (734.93 N a post), not the bending ties' 0.459x" % hand_one, absf(one_t - hand_one) < 0.0005 and absf(hand_one - 0.4277) < 0.0005, str(one_t)))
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
