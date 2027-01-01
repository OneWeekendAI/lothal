class_name TestFrameTestsTab
extends RefCounted
## Frame work item 5: the frame test report (FrameTestReport) and the Tests tab. One test per check, a frame that passes and a frame made bad
## on purpose that does not; rows equal to the other tabs' figures; the target margin changes results and rides the file; a hidden tab
## computes nothing; every catalogue frame gives a full list with no NaN, infinity, empty text or internal words.
##
## MUTATION: making `FrameTestReport.result_of_margin` return PASS always fails the margin, target and planted-error tests;
## emptying `covered_ids` fails the coverage test; `collect` ignoring the target fails "the target changes results".


static func _bad(id: StringName, severity: BuildWarning.Severity) -> BuildWarning:
	var values := {"edge_distance_mm": 1.0, "required_mm": 4.5}
	return BuildWarning.new(severity, id, "A planted problem for the test.", values)


static func _row(rows: Array, id: String) -> Dictionary:
	for r in rows:
		if str(r["id"]) == id:
			return r
	return {}


static func _session(_catalog: PartsCatalog, frame_id := "") -> DesignSession:
	var s := DesignSession.default_for_class("five_inch")
	if frame_id != "":
		s.set_part("frame", frame_id)
	return s


static func _doc(s: DesignSession) -> Dictionary:
	return s.frame_document().to_dictionary()


static func _arm_plate_indices(d: Dictionary) -> Array:
	var out: Array = []
	for i in (d["plates"] as Array).size():
		if str(d["plates"][i].get("role", "")) == AirframeDocument.ROLE_ARM:
			out.append(i)
	return out


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_rules_and_coverage())
	out.append_array(_group_order(catalog))
	out.append_array(_per_check(catalog))
	out.append_array(_planted(catalog))
	out.append_array(_equal_to_other_tabs(catalog))
	out.append_array(_hits(catalog))
	out.append_array(_catalogue(catalog))
	out.append_array(_tab(catalog))
	out.append_array(_review_numbers(catalog))
	out.append_array(_review_arms(catalog))
	out.append_array(_review_parts(catalog))
	out.append_array(_review_tab(catalog))
	out.append_array(_prop_height(catalog))
	out.append_array(_opening_time(catalog))
	out.append_array(_round_u(catalog))
	out.append_array(_hardware_hand(catalog))
	return out


## Item 8b: the Tests tab's standoff rows against figures worked by hand, so a changed end condition or stripping method fails HERE too
## (a planted buckling K 0.5 -> 1 was missed by every suite). Stock 5": hex standoff taken round at 5.196 AF, 3 bore, 21.5 mm, 6061
## (E 68900, yield 276 MPa): A = pi/4 (27 - 9) = 14.1372 mm2, r = 1.5 mm, K 0.5: KL/r 7.1667, Johnson P = A (276 - (276 KL/r)^2 /
## (4 pi^2 E)) = 3881.5 N, over the 8 standoffs' share of the landing's whole push. Stripping (full throttle): NASA RP-1228,
## pi x 2.67524 x 6 / 3 = 16.809 mm2 x 207 MPa = 3479.5 N over the push / 8.
static func _hardware_hand(catalog: PartsCatalog) -> Array:
	var out: Array = []
	PushCases.forget()
	var s := _session(catalog)
	var rows := FrameTestReport.collect(s, catalog, 2.0)
	var inp := FrameTestReport.inputs_of(s, catalog)
	var ctx := PushCases.context_of_build(inp["build"])
	var arms := FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"]))
	var each_land := HardwareStrength.total_push_n(PushCases.evaluate(PushCases.LANDING, ctx, arms, PushCases.remembered())) / 8.0
	var each_full := HardwareStrength.total_push_n(PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.remembered())) / 8.0
	var lam := 0.5 * 21.5 / 1.5
	var col := PI / 4.0 * 18.0 * (276.0 - pow(276.0 * lam, 2.0) / (4.0 * PI * PI * 68900.0))
	var buck := _row(rows, "hw_standoff_buckling")
	var want := col / each_land
	out.append(TestResult.new("Tests tab, hand-worked: standoff buckling is %.1f N / %.2f N = %.2fx (clamped, K 0.5)" % [col, each_land, want],
		bool(buck.get("has_margin", false)) and absf(float(buck["margin"]) - want) <= 2.0e-4 * want and absf(col - 3881.5) < 1.0, "%s vs %s" % [buck.get("margin"), want]))
	var strip := _row(rows, "hw_standoff_thread_stripping")
	var want_s := 207.0 * PI * 2.67524 * 6.0 / 3.0 / each_full
	out.append(TestResult.new("Tests tab, hand-worked: the standoff's thread strips at %.0fx (NASA RP-1228, the aluminium's own thread), estimate (picked screw length)" % want_s,
		bool(strip.get("has_margin", false)) and absf(float(strip["margin"]) - want_s) <= 2.0e-4 * want_s and str(strip.get("source", "")) == SourceTag.ESTIMATE, "%s vs %s %s" % [strip.get("margin"), want_s, strip.get("source")]))
	var motor := _row(rows, "hw_screw_thread_stripping")
	out.append(TestResult.new("Tests tab: the motor screw stripping row is grey 'motor thread depth not sourced' (no standoff screw borrowed)", str(motor.get("result", "")) == FrameTestReport.NOT_PREDICTED
		and str(motor.get("why", "")).contains("motor thread depth not sourced"), str(motor.get("why", ""))))
	return out


static func _rules_and_coverage() -> Array:
	var out: Array = []
	var P := FrameTestReport.PASS
	var L := FrameTestReport.LOOK
	var F := FrameTestReport.FAIL
	for c in [[3.0, 2.0, P], [2.0, 2.0, P], [1.5, 2.0, L], [1.0, 2.0, L], [0.99, 2.0, F], [0.0, 2.0, F], [INF, 2.0, P], [1.5, 1.0, P]]:
		out.append(TestResult.new("rule: margin %s against target %s is %s" % [c[0], c[1], c[2]],
			FrameTestReport.result_of_margin(c[0], c[1]) == c[2], FrameTestReport.result_of_margin(c[0], c[1])))
	out.append(TestResult.new("rule: a worst-case landing below 1 is FAIL, estimate or not (its height is said beside it)",
		FrameTestReport.result_of_margin(0.3, 2.0, true) == F and FrameTestReport.result_of_margin(0.3, 2.0, false) == F, ""))
	out.append(TestResult.new("the target is made safe: nothing, text, infinity and out of range all come back usable",
		FrameTestReport.normalise_target(null) == 2.0 and FrameTestReport.normalise_target("x") == 2.0 and FrameTestReport.normalise_target(INF) == 2.0
		and FrameTestReport.normalise_target(0.2) == 1.0 and FrameTestReport.normalise_target(500.0) == FrameTestReport.MAX_TARGET, ""))
	out.append(TestResult.new("every frame warning the app can raise has a row that reads it", FrameTestReport.uncovered().is_empty(), str(FrameTestReport.uncovered())))
	out.append(TestResult.new("a frame warning no row covers is caught (a planted id)", FrameTestReport.uncovered(["a_new_frame_warning"]) == ["a_new_frame_warning"], ""))
	out.append(TestResult.new("the list of frame warnings is not empty and names the known ones",
		FrameTestReport.frame_warning_ids().size() > 40 and FrameTestReport.frame_warning_ids().has("hole_to_edge") and FrameTestReport.frame_warning_ids().has("camera_obstruction"), str(FrameTestReport.frame_warning_ids().size())))
	var catalog := PartsCatalog.load_default()
	var planted_row := _row(FrameTestReport.collect(_session(catalog), catalog, 2.0, [_bad(&"frame_cg_off_axis", BuildWarning.Severity.LIMITING)]), "balance")
	out.append(TestResult.new("a planted warning reaches its row (the pool is read, not a fixed list)", planted_row.get("result", "") == F or planted_row.get("result", "") == L, str(planted_row.get("value", ""))))
	return out


## One test per check: a pool without its warnings passes, a pool with one planted does not.
static func _per_check(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := _session(catalog)
	var inp := FrameTestReport.inputs_of(s, catalog)
	var resonance := BuildWarning.new(BuildWarning.Severity.CHARACTERISTIC, &"frame_resonance", "x", {"resonance_hz": 200.0, "hover_hz": 150.0, "max_hz": 390.0, "blades": 3.0})
	for c in FrameTestReport.CHECKS:
		var id := str(c["id"])
		inp["tube"] = id == "tube_strength"
		var good_rows := FrameTestReport._vibration_and_checks([resonance], inp)
		var good := _row(good_rows, id)
		out.append(TestResult.new("check %s: with nothing raised it passes" % id, good.get("result", "") == FrameTestReport.PASS, str(good.get("result", ""))))
		var first := str((c["ids"] as Array).filter(func(i): return not (c.get("info", []) as Array).has(i))[0])
		var sev := BuildWarning.Severity.IMPOSSIBLE if bool(c.get("margin", false)) or id in ["screws_long_enough", "layout_control", "drawing_sane", "antenna_prop", "prop_clearance"] else BuildWarning.Severity.LIMITING
		if bool(c.get("mode", false)):
			sev = BuildWarning.Severity.CHARACTERISTIC
		var bad_rows := FrameTestReport._vibration_and_checks([resonance, _bad(StringName(first), sev)], inp)
		var bad := _row(bad_rows, id)
		# Item 5 review: a rule of thumb (hole edge, thread length) is never red, and a prop that strikes is always red.
		var want := FrameTestReport.FAIL if sev == BuildWarning.Severity.IMPOSSIBLE and not id in ["screws_long_enough", "hole_edge"] else FrameTestReport.LOOK
		if id == "prop_clearance":
			want = FrameTestReport.FAIL
		if first in ["frame_mode_not_computed", "frame_resonance_range"]:
			want = FrameTestReport.NOT_PREDICTED
		out.append(TestResult.new("check %s: a planted '%s' makes it %s" % [id, first, want], bad.get("result", "") == want, str(bad.get("result", ""))))
		# A row whose subject no tab shows has no place to send you (no button), and says so by an empty fix.
		var no_place: bool = id in ["motor_out", "prop_clearance", "carbon_contact", "mounts_match"]
		out.append(TestResult.new("check %s: its row names the place to fix it (or has no button)" % id, (str((bad.get("fix", {}) as Dictionary).get("tab", "")) != "") != no_place, ""))
	return out


## Real edits to a real session: the row that should notice does, and the unedited frame did not have the problem.
static func _planted(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var base_rows := FrameTestReport.collect(_session(catalog), catalog, 2.0)
	var P := FrameTestReport.PASS
	var F := FrameTestReport.FAIL
	var bad_results := func(label: String, s: DesignSession, id: String, want: Array, base_id := "") -> void:
		var rows := FrameTestReport.collect(s, catalog, 2.0)
		var before: String = str(_row(base_rows, base_id if base_id != "" else id).get("result", ""))
		var after: String = str(_row(rows, id).get("result", ""))
		out.append(TestResult.new("planted error '%s': row %s goes from %s to %s" % [label, id, before, after], after in want and before != after, "%s -> %s" % [before, after]))
	# 1 and 2: a thin arm plate and a narrow arm
	var s1 := _session(catalog)
	var arm_i: int = _arm_plate_indices(_doc(s1))[0]
	s1.set_plate_thickness(arm_i, 1.0)
	s1.set_arm_width(arm_i, 0.7)
	PushCases.remember("pull_g", 40.0)
	bad_results.call("one arm plate 1 mm thick and 70% wide, pulled out at 40 g", s1, "push_pull", [F], "push_pull")
	# Item 7e: the weakest place is the worst over every push (already a Fail on the stock 5in, one arm hits first), so the planted thin arm must LOWER it.
	var w_before := float(_row(base_rows, "weakest_place").get("margin", NAN))
	var w_after := float(_row(FrameTestReport.collect(s1, catalog, 2.0), "weakest_place").get("margin", NAN))
	out.append(TestResult.new("planted error 'the same arm: its weakest place drops' (%s -> %s)" % [w_before, w_after], w_after < w_before * 0.9, "%s -> %s" % [w_before, w_after]))
	PushCases.forget()
	var s2 := _session(catalog)
	s2.set_plate_thickness(_arm_plate_indices(_doc(s2))[0], 1.0)
	bad_results.call("one arm plate 1 mm thick", s2, "push_full", [FrameTestReport.LOOK, F], "push_full")
	# 3: screws too short
	var s3 := _session(catalog)
	var d3 := _doc(s3)
	for h in d3["hardware"]:
		if str(h.get("kind", "")) == "screw":
			h["shank_len_mm"] = 1.0
	s3.adopt_frame_document(d3)
	bad_results.call("screws 1 mm long", s3, "screws_long_enough", [F])
	# 4: a hole moved off the plate
	var s4 := _session(catalog)
	var d4 := _doc(s4)
	var plate4: Dictionary = d4["plates"][_arm_plate_indices(d4)[0]]
	for hole in plate4.get("holes", []):
		if hole is Array:
			for i in range(0, hole.size(), 2):
				hole[i] = float(hole[i]) + 400.0
	s4.adopt_frame_document(d4)
	var rows4 := FrameTestReport.collect(s4, catalog, 2.0)
	out.append(TestResult.new("planted error 'holes moved off the plate': holes_inside fails", str(_row(rows4, "holes_inside").get("result", "")) == F or str(_row(rows4, "holes_inside").get("result", "")) == FrameTestReport.NOT_PREDICTED, str(_row(rows4, "holes_inside").get("value", ""))))
	# 5: no plates
	var s5 := _session(catalog)
	var d5 := _doc(s5)
	var kept: Array = []
	for plate in d5["plates"]:
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
			kept.append(plate)
	d5["plates"] = kept
	d5["arms"] = []
	s5.adopt_frame_document(d5)
	bad_results.call("every arm deleted", s5, "drawing_sane", [F, FrameTestReport.LOOK])
	# 6: motors removed so the layout cannot be controlled
	var s6 := _session(catalog)
	var d6 := _doc(s6)
	d6["motors"] = (d6["motors"] as Array).slice(0, 1)
	s6.adopt_frame_document(d6)
	var rows6 := FrameTestReport.collect(s6, catalog, 2.0)
	out.append(TestResult.new("planted error 'one motor left': layout or drawing row is not a pass", str(_row(rows6, "layout_control").get("result", "")) != P or str(_row(rows6, "drawing_sane").get("result", "")) != P, str(_row(rows6, "layout_control").get("result", ""))))
	# 7: a cutting bit too big
	var s7 := _session(catalog)
	var d7 := _doc(s7)
	d7["cutting_bit_mm"] = 40.0
	s7.adopt_frame_document(d7)
	bad_results.call("a 40 mm cutting bit", s7, "cut_ready", [F, FrameTestReport.LOOK])
	# 8: a prop too big for the frame
	var s8 := _session(catalog, "frame_5in_race")
	var big := ""
	var big_d := 0.0
	for p in catalog.list_category("propeller"):
		var dia := float(p.get("specs", {}).get("diameter_inches", 0.0))
		if dia > big_d:
			big_d = dia
			big = str(p["part_id"])
	s8.set_part("propeller", big)
	var before8 := str(_row(FrameTestReport.collect(_session(catalog, "frame_5in_race"), catalog, 2.0), "prop_clearance").get("result", ""))
	var after8 := str(_row(FrameTestReport.collect(s8, catalog, 2.0), "prop_clearance").get("result", ""))
	out.append(TestResult.new("planted error 'the biggest prop on a 5 inch frame': clearances go from %s to a problem" % before8, before8 == P and after8 != P, after8))
	# 9: no battery: strength rows say why not
	var s9 := _session(catalog)
	s9.remove("battery")
	var rows9 := FrameTestReport.collect(s9, catalog, 2.0)
	out.append(TestResult.new("a drone with no battery: the push rows are not predicted and say why", str(_row(rows9, "push_full").get("result", "")) == FrameTestReport.NOT_PREDICTED and str(_row(rows9, "push_full").get("reason", "")).contains("Fit a battery"), str(_row(rows9, "push_full").get("reason", ""))))
	# 10: the target margin turns a pass into a look
	var low := FrameTestReport.collect(_session(catalog), catalog, 2.0)
	var high := FrameTestReport.collect(_session(catalog), catalog, 40.0)
	var changed := 0
	for r in low:
		if _row(high, str(r["id"])).get("result", "") != r["result"]:
			changed += 1
	out.append(TestResult.new("the target margin changes results (a target of 40 times turns passes into look at this)", changed >= 2, str(changed)))
	out.append(TestResult.new("rerate gives exactly what collect gives for the same target", JSON.stringify(FrameTestReport.rerate(low, 40.0)) == JSON.stringify(high), ""))
	# 11: a hole too near the edge fails with a margin under 1
	var edge := _row(base_rows, "hole_edge")
	# Item 5 review: 1.5 diameters is a rule of thumb, so a margin under 1 is "look at this", never red.
	out.append(TestResult.new("planted error 'hole near the edge' (the stock 5 inch): look at this (a rule of thumb), margin under 1, says how far", edge.get("result", "") == FrameTestReport.LOOK and bool(edge.get("has_margin", false)) and float(edge["margin"]) < 1.0 and str(edge["value"]).contains("mm"), str(edge.get("value", ""))))
	# 12: a worst-case landing under 1 times is Fail (estimate or not)
	var s12 := _session(catalog)
	s12.set_arm_width(_arm_plate_indices(_doc(s12))[0], 0.7)
	s12.set_plate_thickness(_arm_plate_indices(_doc(s12))[0], 1.0)
	# The stock drawing lands on its bottom plate (2 mm below the arms; item 7b), which caps each arm end at k x 2 mm, so for the rule the
	# bottom plate is raised level with the arms: the arm tips touch first and the aircraft stops through the thin arms.
	var rows12_plate := FrameTestReport.collect(s12, catalog, 2.0)
	out.append(TestResult.new("the same thin arm under the stock heights: the bottom plate touches first, and the row says so", str(_row(rows12_plate, "push_landing").get("value", "")).contains("bottom plate touches first"), str(_row(rows12_plate, "push_landing").get("value", ""))))
	var d12 := _doc(s12)
	for pl in d12["plates"]:
		if str(pl["role"]) == AirframeDocument.ROLE_BOTTOM:
			pl["z_mm"] = 0.0
	s12.adopt_frame_document(d12, false, "level")
	var rows12 := FrameTestReport.collect(s12, catalog, 2.0)
	out.append(TestResult.new("a worst-case landing on a thin narrow arm is FAIL, with its height said", str(_row(rows12, "push_landing").get("result", "")) == FrameTestReport.FAIL and str(_row(rows12, "push_landing").get("value", "")).contains("cm"), str(_row(rows12, "push_landing").get("value", ""))))
	# 13 (re-test): 0.94 and 0.91 times are Fail on an estimate row too; 1.0 up to the target stays Look; the rules text says so.
	var est := {"result": FrameTestReport.FAIL, "estimate": true}
	out.append(TestResult.new("0.94 times over on an upper-limit row is Fail, and the word says estimate", FrameTestReport.result_of_margin(0.94, 2.0, true) == FrameTestReport.FAIL and FrameTestReport.word_of(est) == "Fail (estimate)", ""))
	out.append(TestResult.new("0.91 times over on the crash-speed kind of row is Fail", FrameTestReport.result_of_margin(0.91, 2.0, true) == FrameTestReport.FAIL, ""))
	out.append(TestResult.new("1.0 and 1.9 times over stay Look at this, 2.0 passes", FrameTestReport.result_of_margin(1.0, 2.0, true) == FrameTestReport.LOOK and FrameTestReport.result_of_margin(1.9, 2.0, false) == FrameTestReport.LOOK and FrameTestReport.result_of_margin(2.0, 2.0, true) == FrameTestReport.PASS, ""))
	out.append(TestResult.new("'How results are decided' says under 1 times is Fail, estimate or not", " ".join(FrameTestReport.RULES).contains("under 1 times on any calculated row, estimate or not"), ""))
	# 14 (re-test): stale "the app does not calculate" claims are gone, and the filter row names its numbers.
	var stale := ["no strength or fatigue", "no stiffness change", "Not computed: motor mount, arm bolts and standoffs.", "Needs the motor's height above the arm", "Arm-to-body bolts and ", "Not computed in a crash: the motor mount, arm bolts and standoffs", "standoffs are not computed. Slots"]
	var read := 0
	var hits: Array = []
	for path in ["res://src/design/frame_tools.gd", "res://src/ui/arms_details.gd", "res://src/airframe/frame_test_report.gd"]:
		var txt := FileAccess.get_file_as_string(path)
		if txt != "":
			read += 1
		for ph in stale:
			if txt.contains(str(ph)):
				hits.append("%s: %s" % [path, ph])
	out.append(TestResult.new("no stale 'not modelled' / 'not computed' claims in the frame tools panel, arm facts or Tests tab", read == 3 and hits.is_empty(), str(hits)))
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var lim := FrameTestReport.filter_limit_text(b)
	out.append(TestResult.new("the gyro-filter row names its cutoffs: gyro 150 Hz, D term 75 and 150 Hz", lim == "filters cut off at 150 Hz (gyro), 75 and 150 Hz (D term)", lim))
	var vib := _row(FrameTestReport.collect(_session(catalog), catalog, 2.0), "vib_filter")
	out.append(TestResult.new("the collected vib_filter row carries those numbers as its limit", str(vib.get("limit", "")).contains("75 and 150 Hz (D term)"), str(vib.get("limit", "")) + " / " + str(vib.get("result", ""))))
	return out


## The rows are the other tabs' figures: the Arms tab's push answer, break load and crash speed.
## The nose, side and prop hits are the crash model's own answers at 5 m/s, the speed typed here.
static func _hits(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var session := DesignSession.default_for_class("five_inch")
	var rows := FrameTestReport.collect(session, catalog, 2.0)
	var inp := FrameTestReport.inputs_of(session, catalog)
	var doc: AirframeDocument = inp["arms_doc"]
	var ctx := CrashCases.context(inp["build"])
	for hit in [["np_nose_hit", CrashCases.NOSE], ["np_side_hit", CrashCases.SIDE_HIT], ["np_prop_hit", CrashCases.PROP_HIT]]:
		var answer := CrashCases.evaluate(hit[1], ctx, FrameTestReport.push_arms(inp, {}), doc, 5.0, "front",
			CrashCases.crush_of(session.crash_state()))
		var want := float(CrashReport.of(doc, inp["materials"], ctx, answer)["rows"][0]["times"])
		var row := _row(rows, hit[0])
		out.append(TestResult.new("frame tests tab: %s is the crash model's answer at 5 m/s" % hit[0],
			absf(float(row.get("margin", 0.0)) - want) < 1e-9 and "At 5" in str(row.get("value", "")), "%s %f" % [row.get("margin"), want]))
	return out


static func _equal_to_other_tabs(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "arms")
	var arms := (ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails
	arms.push_view().flush()
	var rows := FrameTestReport.collect(ds.session, catalog, 2.0)
	var answer := arms.push_view().answer()
	var rec_id := str(answer["case"]["id"])
	var worst: int = int(answer["worst"])
	var res: Dictionary = answer["arms"][worst]["result"]
	var row := _row(rows, "push_" + rec_id)
	# Item 8 fix: the standoff tie joins the first break. Full throttle, stock 5": the bending tie across the front arm roots puts 19.613 N on each
	# of its 2 standoffs: 19.613 x 21.5 / 2 / 12.243 = 17.22 MPa, 276 / 17.22 = 16.03x, below the arm's 25.6x, so the push row (FirstBreak's
	# record, item 7e) reads the standoffs at 16.03x; the Arms tab's own times-over for the arm is unchanged.
	var z_post := PI * (pow(5.196152, 4.0) - 81.0) / (32.0 * 5.196152)
	var hand_full := 276.0 / (19.6129 * 21.5 * 0.5 / z_post)
	# 45 deg weave fix: the stock arms are rated at 45 deg, 137.758 MPa not 600, so the arm falls to 25.61 x 137.758 / 600 = 5.880x; the thrust push and
	# so the standoffs' 16.03x are unchanged, and the arm is first again: the row's margin is the arm's.
	# Bolt tear-out too: 30.65 -> 32.48x.
	# Battery item 2a (2026-12-30): the 5" reference 4S 1500 is 23.5 mOhm, not 15, so full-throttle torque is 0.0937 N.m, not 0.0993 (x 0.944); arm 5.880 -> 6.230x. Standoffs' 16.03x does not move.
	out.append(TestResult.new("the %s row's margin is the arm's 6.230x (hand 25.61 x 137.758 / 600 / 0.944), below the standoffs' hand-worked %.3fx" % [rec_id, hand_full],
		absf(float(row["margin"]) - float(res["times"])) < 1.0e-9 and absf(float(res["times"]) - 6.230) < 0.005 and float(res["times"]) < hand_full and absf(hand_full - 16.027) < 0.01, "%s vs %s" % [row.get("margin", ""), res["times"]]))
	var rating := arms.strength_rating()
	# 45 deg weave fix: the break load is now 212.5 x 137.758 / 600 = 48.8 N, below 100, so the row prints one decimal (FrameTestReport._n).
	var load_n := FrameTestReport._n(float(rating["break_load_n"])) + " N"
	out.append(TestResult.new("the breaking load row is the Arms tab's figure (%s)" % load_n, str(_row(rows, "break_load")["value"]) == load_n, str(_row(rows, "break_load")["value"])))
	var crash_text := arms.row_text("crash_speed")
	var v := "%.1f m/s" % float(CrashImpact.for_document(arms._document, AirframePanel.materials(), arms._mass_whole_kg, arms._mass_tip_kg, arms.arm_beam(), arms.arm_set())["v_break_whole_ms"])
	out.append(TestResult.new("the crash speed row is the Arms tab's figure (%s)" % v, crash_text.contains(v.replace(" m/s", "")) and str(_row(rows, "crash_speed")["value"]).begins_with(v), crash_text))
	var map := StrengthMap.of_answer(answer)
	var weakest := _row(rows, "weakest_place")
	# Item 7: the body plates join "what breaks first"; the row is FirstBreak's figure, and never above the strength map's first place.
	var inp := FrameTestReport.inputs_of(ds.session, catalog)
	var fb0 := FirstBreak.for_answer(inp["shape_doc"], inp["materials"], JointStrength.with_motor(PushCases.context_of_build(inp["build"]), inp["build"]), answer)
	# Item 7e: the push row carries FirstBreak's record for its push; the weakest-place row is the arms' worst over every push (never the picker's).
	var prow := _row(rows, "push_" + str(answer["case"]["id"]))
	var w_all := INF
	for pid in PushCases.IDS:
		if str(pid) != PushCases.OWN:
			var pm := StrengthMap.of_answer(PushCases.evaluate(str(pid), PushCases.context_of_build(inp["build"]), FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"])), PushCases.remembered()))
			if bool(pm.get("known", false)) and not (pm["points"] as Array).is_empty():
				w_all = minf(w_all, float(pm["points"][0]["times"]))
	out.append(TestResult.new("the push row is FirstBreak's figure; the weakest place row is the arms' worst over every push, no higher than this push's map place", absf(float(prow["margin"]) - float(fb0["times"])) < 1e-9
		and absf(float(weakest["margin"]) - w_all) < 1e-9 and float(weakest["margin"]) <= float(map["points"][0]["times"]) + 1e-9, "%s %s %s %s" % [prow["margin"], fb0["times"], weakest["margin"], w_all]))
	# the weakest place names the joint when it is weaker than the arm (item 5 + 6): stock 5in, without and with arm bolts
	for add in [false, true]:
		PushCases.forget()
		var js := DesignSession.default_for_class("five_inch")
		if add:
			js.add_arm_bolts()
		var jrows := FrameTestReport.collect(js, catalog, 2.0)
		var jinp := FrameTestReport.inputs_of(js, catalog)
		var jset := ArmStrength.arm_set(jinp["arms_doc"], jinp["materials"])
		var jctx := PushCases.context_of_build(jinp["build"])
		var jans := PushCases.evaluate(str(PushCases.remembered()["case"]), jctx, FrameTestReport.push_arms(jinp, jset), PushCases.remembered())
		var fb := FirstBreak.for_answer(jinp["shape_doc"], jinp["materials"], JointStrength.with_motor(jctx, jinp["build"]), jans)
		var wrow := _row(jrows, "push_" + str(PushCases.remembered()["case"]))
		var arm_t := float(StrengthMap.of_answer(jans)["points"][0]["times"])
		if add:
			# The stock arm bolts' tear-out is held against the RTD minimum 0.2 % offset shear 38.955 MPa (5.65 ksi x 6.894757): it was 17.6 times on the 22.4 MPa figure, and 17.6 x 38.955 / 22.4 = 30.65 times,
			# above the arm's 25.6, so with the bolts added the arm is still the weaker (it was the joint, 17.6, when the limit was the 22.4 MPa hot-wet mean).
			# Item 7b: the top plate's 4 x 18 mm slot, read by its direction (Kt 10 only with the stress across it, where the full-throttle
			# bending is small), holds 27.3 times: above the arm's 25.6, so the arm is first again; the body's figure is kept, above the arm's.
			# Item 8 fix: the standoffs' 16.03x (front-root bending tie, hand-worked above) is below the arm's 25.6, so they are first.
			# 45 deg weave fix: the arm at 45 deg is 5.880x, below the bolts' 30.65 and the standoffs' 16.03: the arm is first.
			out.append(TestResult.new("with arm bolts (held 32.48 times over) the arm at 45 deg (6.23x) is first, below the standoffs (16.03x); the body is kept above it", str(fb.get("which", "")) == "arm" and absf(float(fb["times"]) - 6.230) < 0.005 and absf(float(fb["joint_times"]) - 32.48) < 0.1 and absf(float(wrow["margin"]) - float(fb["times"])) < 1e-9 and absf(float(fb["arm_times"]) - arm_t) < 1e-9 and float(fb["body_times"]) > arm_t, "%s | %s | %s | body %s" % [wrow["value"], wrow["margin"], fb.get("text", ""), fb.get("body_times")]))
		else:
			# 45 deg weave fix: the arm at 45 deg (5.880x) is below the standoffs' 16.03x: the push row names the arm.
			out.append(TestResult.new("without arm bolts the push row names the arm at 45 deg (6.23x, below the standoffs' 16.03x; the body above it), FirstBreak's figure", str(fb.get("which", "")) == "arm" and absf(float(fb["times"]) - 6.230) < 0.005 and absf(float(wrow["margin"]) - float(fb["times"])) < 1e-9 and absf(float(fb["arm_times"]) - arm_t) < 1e-9 and float(fb["body_times"]) > arm_t and not str(wrow["value"]).contains("bolt"), "%s | %s | body %s" % [wrow["value"], wrow["margin"], fb.get("body_times")]))
	var pool_ids: Array = []
	for w in arms.warnings_shown():
		pool_ids.append(str(w.id))
	var covered := true
	out.append(TestResult.new("every warning the Arms tab lists is read by some row", covered and (pool_ids.all(func(id): return FrameTestReport.covered_ids().has(id) or not FrameTestReport.frame_warning_ids().has(id))), str(pool_ids)))
	ds.free()
	# the quick way of asking the build equals the full Build.warnings for the frame's ids
	var s := _session(catalog)
	var b := s.build(catalog)
	var quick: Array = []
	for list in FrameTestReport.build_lists(b, true):
		for w in list:
			quick.append(str(w.id))
	var full: Array = []
	for w in b.warnings():
		full.append(str(w.id))
	var missing: Array = []
	for id in FrameTestReport.frame_warning_ids():
		if full.has(id) and not quick.has(id):
			missing.append(id)
	out.append(TestResult.new("the quick build warnings carry every frame warning the full list carries", missing.is_empty(), str(missing)))
	return out


## Every frame in the catalogue gives a full list with no NaN, infinity, empty text or internal words.
static func _catalogue(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var always: Array = []
	for r in FrameTestReport.collect(_session(catalog), catalog, 2.0):
		if not str(r["id"]) in ["arm_vs_class", "tube_strength"] and not str(r["id"]).begins_with("body_spot_"):
			always.append(str(r["id"]))
	var expected := always.size()
	for f in catalog.list_category("frame"):
		var id := str(f["part_id"])
		var s := _session(catalog, id)
		var rows := FrameTestReport.collect(s, catalog, 2.0)
		var bad: Array = []
		for r in rows:
			for key in ["title", "value", "limit", "why"]:
				if str(r[key]).strip_edges() == "" or Tpl.leaks_internals(str(r[key])):
					bad.append("%s.%s" % [r["id"], key])
			if is_nan(float(r["margin"])) or (is_inf(float(r["margin"])) and not bool(r["has_margin"])):
				bad.append("%s.margin" % r["id"])
			if str(r["result"]) == FrameTestReport.NOT_PREDICTED and str(r["reason"]).strip_edges() == "":
				bad.append("%s.reason" % r["id"])
			if not FrameTestReport.WORDS.has(r["result"]) or not SourceTag.VOCAB.has(r["source"]):
				bad.append("%s.vocab" % r["id"])
		var have := rows.filter(func(r): return always.has(str(r["id"]))).size()
		# Weak spot rows are one per drawn hole, slot and corner, so their number is the frame's own; a frame has them or says why not.
		if rows.filter(func(r): return str(r["id"]).begins_with("body_spot_")).is_empty():
			have += 0 if rows.any(func(r): return str(r["id"]) == "body_spots") else -1000
		out.append(TestResult.new("%s: a full list of %d rows (%d answer), no NaN, empty text or internal words" % [id, rows.size(), have], have == expected and bad.is_empty(), str(bad.slice(0, 4)) + " rows=" + str(rows.size())))
	return out


static func _tab(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	out.append(TestResult.new("the frame sheet has a Tests tab beside Arms", PartSheetTabs.for_category("frame").map(func(t): return t["id"]).find("tests") == PartSheetTabs.for_category("frame").map(func(t): return t["id"]).find("arms") + 1, ""))
	ds.open_part_sheet("frame", "arms")
	var sheet := ds.part_sheet
	sheet.show_tab("tests")
	var tab := sheet.tab("tests") as FrameTestsTab
	out.append(TestResult.new("the Tests tab opens and says its counts in one line", tab != null and tab.summary_label.text.contains(" pass, ") and tab.summary_label.text.contains(" not predicted"), tab.summary_label.text if tab != null else ""))
	# 45 deg weave fix: the stock 5" is the maker's frame (weave direction not given), so its push rows carry two figures and the tab says why.
	out.append(TestResult.new("the Tests tab says why there are two arm figures: '%s'" % FrameTestReport.WEAVE_UNKNOWN_NOTE, tab != null and tab.weave_note.visible
		and tab.weave_note.text == FrameTestReport.WEAVE_UNKNOWN_NOTE and tab.rows.any(func(r): return bool(r.get("weave_unknown", false)) and str(r["why"]).contains("Weave direction not given by the maker")),
		tab.weave_note.text if tab != null else ""))
	var computes := tab.computes
	sheet.show_tab("arms")
	var plate := ds.session.plate_of_mesh("frame_plate_top")
	ds.session.set_plate_thickness(plate, 2.0)
	ds.session.set_plate_thickness(plate, 2.5)
	out.append(TestResult.new("a hidden Tests tab computes nothing while the design changes", tab.computes == computes, "%d vs %d" % [tab.computes, computes]))
	sheet.show_tab("tests")
	out.append(TestResult.new("shown again, it works the list out once for what changed", tab.computes == computes + 1, str(tab.computes)))
	sheet.show_tab("arms")
	sheet.show_tab("tests")
	out.append(TestResult.new("shown again with nothing changed, it does not work it out again", tab.computes == computes + 1, str(tab.computes)))
	var text := tab.rendered_text().to_lower()
	out.append(TestResult.new("the tab never says safe or approved", not RegEx.create_from_string("\\b(safe|approved)\\b").search(text), ""))
	out.append(TestResult.new("the target is labelled as the user's own, not a standard", tab.rendered_text().contains("your own number, not a standard"), ""))
	var first_fail := ""
	for r in tab.rows:
		first_fail = str(r["result"])
		break
	out.append(TestResult.new("the problems come first", first_fail in [FrameTestReport.FAIL, FrameTestReport.LOOK], first_fail))
	var any_row := ""
	for r in tab.rows:
		if not (r["fix"] as Dictionary).is_empty():
			any_row = str(r["id"])
			break
	tab.open_row(any_row)
	out.append(TestResult.new("a row opens to say why, with a button to where it is fixed", (tab.row_node(any_row).get_node("Open") as Control).visible and tab.row_node(any_row).find_child("Go", true, false) != null, any_row))
	out.append(TestResult.new("the go-to button reaches the tab that fixes it", tab.go_to_fix(any_row), any_row))
	# the target margin: typed, changes results, and rides the file
	sheet.show_tab("tests")
	var before := tab.summary_label.text
	tab.set_target(40.0)
	out.append(TestResult.new("typing a target margin changes the counts (%s -> %s)" % [before, tab.summary_label.text], tab.summary_label.text != before and absf(ds.session.target_margin() - 40.0) < 1e-9, tab.summary_label.text))
	var keep := ds.session
	var saved := keep.mission_block()
	out.append(TestResult.new("the target is in the mission block that is written to the file", (saved.get("tests", {}) as Dictionary).get("target_margin", 0.0) == 40.0, str(saved)))
	var again := DesignSession.from_project(_project_with_mission(saved))
	out.append(TestResult.new("reopened from that file, the target is back", absf(again.target_margin() - 40.0) < 1e-9, str(again.target_margin())))
	var goals_kept := keep.set_goals([MissionGoals.LONG_FLIGHT])
	out.append(TestResult.new("setting a goal does not drop the target", goals_kept and absf(keep.target_margin() - 40.0) < 1e-9, str(keep.mission_block())))
	tab.set_target(2.0)
	out.append(TestResult.new("the default target is not stored", not keep.mission_block().has("tests"), str(keep.mission_block())))
	ds.free()
	return out


static func _project_with_mission(mission: Dictionary) -> Project:
	var s := DesignSession.default_for_class("five_inch")
	var p := Project.new()
	p.drone_class = "five_inch"
	p.parts = s.selection.duplicate(true)
	p.mission = mission.duplicate(true)
	return p


# ---------------------------------------------------------------------------
# Item 5 review: the tester's planted errors and the rules behind them. One test per case.
# ---------------------------------------------------------------------------

## Numbers, tags, limits: each written against a figure worked out here, not read back from the code under test.
static func _review_numbers(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var rows := FrameTestReport.collect(_session(catalog), catalog, 2.0)
	# crash margin: speed that breaks / speed of the drop (sqrt(2 g h) at the app's own 50 cm)
	var crash := _row(rows, "crash_speed")
	var v := float(str(crash["value"]).split(" ")[0])
	var v_drop := sqrt(2.0 * 9.80665 * 0.5)
	out.append(TestResult.new("crash speed margin is the breaking speed over sqrt(2 g h) (%.2f)" % (v / v_drop), absf(float(crash["margin"]) - v / v_drop) < 0.06 / v_drop + 0.01, "%s vs %s" % [crash["margin"], v / v_drop]))
	out.append(TestResult.new("crash speed rests on an estimate: tag estimate and the word says so", crash["source"] == SourceTag.ESTIMATE and FrameTestReport.word_of(crash).contains("(estimate)"), str(crash["source"])))
	for id in ["vib_motor", "vib_hover", "vib_filter"]:
		var r := _row(rows, id)
		out.append(TestResult.new("%s rests on an estimate: tag estimate" % id, r["source"] == SourceTag.ESTIMATE and bool(r["estimate"]), str(r["source"])))
	var res := BuildWarning.new(BuildWarning.Severity.CHARACTERISTIC, &"frame_resonance", "x", {"resonance_hz": 200.0, "hover_hz": 150.0, "max_hz": 390.0, "blades": 3.0})
	var inp := FrameTestReport.inputs_of(_session(catalog), catalog)
	var vib := FrameTestReport._vibration_and_checks([res], inp)
	out.append(TestResult.new("hover limit says the hover speed (150 Hz), not the top speed", str(_row(vib, "vib_hover")["limit"]).contains("150") and not str(_row(vib, "vib_hover")["limit"]).contains("390"), str(_row(vib, "vib_hover")["limit"])))
	out.append(TestResult.new("the motor limit says both speeds", str(_row(vib, "vib_motor")["limit"]).contains("150") and str(_row(vib, "vib_motor")["limit"]).contains("390"), str(_row(vib, "vib_motor")["limit"])))
	out.append(TestResult.new("a rough strength result never passes whatever the margin", FrameTestReport.rerate([{"id": "x", "result": "pass", "margin": 10.0, "rated": true, "upper": false, "rough": true}], 2.0)[0]["result"] == FrameTestReport.LOOK, ""))
	out.append(TestResult.new("a sound strength result at 10 times passes", FrameTestReport.rerate([{"id": "x", "result": "look", "margin": 10.0, "rated": true, "upper": false, "rough": false}], 2.0)[0]["result"] == FrameTestReport.PASS, ""))
	# Item 7e: the weakest row never follows the push chosen on the Arms tab (the Tests list must not move with that picker).
	PushCases.remember("case", PushCases.PULL)
	var pulled := FrameTestReport.collect(_session(catalog), catalog, 2.0)
	var same := pulled.size() == rows.size()
	for r in pulled:
		same = same and str(_row(rows, str(r["id"])).get("result", "?")) == str(r["result"]) and str(_row(rows, str(r["id"])).get("margin", "?")) == str(r.get("margin", ""))
	out.append(TestResult.new("picking another push on the Arms tab moves no Tests row, the weakest place included (%s)" % str(_row(pulled, "weakest_place")["limit"]), same, str(_row(pulled, "weakest_place")["limit"])))
	PushCases.forget()
	out.append(TestResult.new("no height typed: the row says the app's starting drop height", str(_row(rows, "push_landing")["why"]).contains("starting drop height") and not str(_row(rows, "push_landing")["why"]).contains("you typed"), str(_row(rows, "push_landing")["why"]).substr(0, 80)))
	PushCases.remember("drop_cm", 80.0)
	var typed := FrameTestReport.collect(_session(catalog), catalog, 2.0)
	out.append(TestResult.new("a typed height is called the height you typed", str(_row(typed, "push_landing")["why"]).contains("you typed (80.0 cm)"), str(_row(typed, "push_landing")["why"]).substr(0, 80)))
	PushCases.forget()
	# a worst warning decides, with the others counted and listed
	var chk := func(label: String, ws: Array, want_value: String, want_more: int) -> void:
		var r := _row(FrameTestReport._vibration_and_checks(ws, inp), "drawing_sane")
		out.append(TestResult.new("%s: value %s, %d more" % [label, want_value, want_more], str(r["value"]) == want_value and int(r["more"]) == want_more and (r["others"] as Array).size() == want_more, "%s / %s" % [r["value"], r["more"]]))
	var imp := BuildWarning.new(BuildWarning.Severity.IMPOSSIBLE, &"frame_has_no_plates", "No plates drawn.", {})
	var lim := BuildWarning.new(BuildWarning.Severity.LIMITING, &"custom_frame", "A custom frame.", {})
	var chr := BuildWarning.new(BuildWarning.Severity.CHARACTERISTIC, &"implausible_frame_mass", "Odd mass.", {})
	chk.call("the most serious wins (listed least serious first)", [chr, lim, imp], imp.short, 2)
	chk.call("the most serious wins (listed most serious first)", [imp, lim, chr], imp.short, 2)
	var two := _row(FrameTestReport._vibration_and_checks([chr, imp], inp), "drawing_sane")
	out.append(TestResult.new("the row's reason is the same warning's sentence, and its result Fail", str(two["why"]).contains("No plates drawn.") and not str(two["why"]).contains("Odd mass.") and two["result"] == FrameTestReport.FAIL, str(two["why"])))
	out.append(TestResult.new("the others are listed in full for the open row", str((two["others"] as Array)[0]).contains("Odd mass."), str(two["others"])))
	# every row says where its limit comes from
	for r in rows:
		out.append(TestResult.new("row %s says where its limit comes from" % r["id"], ["calculated", "sourced", "rule of thumb", "yours"].has(str(r["basis"])), str(r["basis"])))
	return out


## Every arm, every plate; no motor, prop or battery; uneven, odd and moved arms; the mounts; tube frames.
static func _review_arms(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var d0 := _doc(_session(catalog))
	var arms := _arm_plate_indices(d0)
	for k in arms.size():
		# the motor end made 8 mm wide on arm k: its screw holes now hang outside the arm
		var s := _session(catalog)
		var d := _doc(s)
		var plate: Dictionary = d["plates"][arms[k]]
		for hole in plate.get("holes", []):
			for i in range(0, hole.size(), 2):
				hole[i] = float(hole[i]) + 400.0
		s.adopt_frame_document(d)
		var row := _row(FrameTestReport.collect(s, catalog, 2.0), "holes_inside")
		out.append(TestResult.new("holes moved off arm %d of %d: holes_inside fails and names that arm" % [k + 1, arms.size()], row["result"] == FrameTestReport.FAIL and str(row["value"]).contains("arm %d of %d" % [k + 1, arms.size()]), str(row["value"])))
		var hw := FrameHardware.worst_edge_hole(s.frame_document())
		out.append(TestResult.new("FrameHardware.worst_edge_hole finds arm %d (the Hardware tab agrees)" % [k + 1], float(hw["distance_mm"]) < -300.0 and str(hw["part"]) == "arm %d of %d" % [k + 1, arms.size()], str(hw.get("part", ""))))
		# arm k cut from thick stock: the screws engage less thread
		var t := _session(catalog)
		t.set_plate_thickness(_arm_plate_indices(_doc(t))[k], 6.0)
		var screws := _row(FrameTestReport.collect(t, catalog, 2.0), "screws_long_enough")
		out.append(TestResult.new("arm %d of 6 mm stock: the screws row is not a pass (thread left < 1 diameter) and names it" % [k + 1], screws["result"] != FrameTestReport.PASS and str(screws["why"]).contains("arm %d of %d" % [k + 1, arms.size()]), "%s %s" % [screws["result"], str(screws["why"]).substr(0, 60)]))
		out.append(TestResult.new("arm %d of 6 mm stock: the Hardware tab's joint check flags it too" % [k + 1], not FrameHardware.joint_warnings(t.frame_document()).is_empty(), ""))
	# missing parts
	for cat in ["motor", "propeller", "battery"]:
		var s := _session(catalog)
		s.remove(cat)
		var rows := FrameTestReport.collect(s, catalog, 2.0)
		for id in ["vib_motor", "vib_hover", "vib_filter", "crash_speed", "push_full", "weakest_place"]:
			var r := _row(rows, id)
			out.append(TestResult.new("no %s: %s is not predicted and says to fit one" % [cat, id], r["result"] == FrameTestReport.NOT_PREDICTED and str(r["reason"]).contains("Fit a %s" % cat), "%s %s" % [r["result"], r["reason"]]))
	# props that overlap or strike after a move
	var moved := func(label: String, edit: Callable, want: String) -> void:
		var s := _session(catalog)
		s.set_part("propeller", _prop_of_inches(catalog, 4.0))
		var d := _doc(s)
		edit.call(d)
		s.adopt_frame_document(d)
		var r := _row(FrameTestReport.collect(s, catalog, 2.0), "prop_clearance")
		out.append(TestResult.new("%s: the props row is %s" % [label, want], r["result"] == want, "%s %s" % [r["result"], r["value"]]))
	moved.call("the stock frame", func(_d): pass, FrameTestReport.PASS)
	moved.call("motor 4 pulled to 60 mm from the middle (arm shortened, 4 inch props)", func(d): d["motors"][3]["position_mm"] = [-30.0, 30.0], FrameTestReport.FAIL)
	moved.call("motor 2 dragged to 20 mm from motor 1", func(d): d["motors"][1]["position_mm"] = [float(d["motors"][0]["position_mm"][0]) + 20.0, float(d["motors"][0]["position_mm"][1])], FrameTestReport.FAIL)
	# the arm count and balance tell the truth
	var three := _session(catalog)
	var d3 := _doc(three)
	var cut: Array = []
	for i in d3["plates"].size():
		if i != arms[0]:
			cut.append(d3["plates"][i])
	d3["plates"] = cut
	three.adopt_frame_document(d3)
	var r3 := FrameTestReport.collect(three, catalog, 2.0)
	out.append(TestResult.new("three arms: the arm count row is not a pass and says 3", _row(r3, "arm_count")["result"] != FrameTestReport.PASS and str(_row(r3, "arm_count")["value"]).contains("odd"), str(_row(r3, "arm_count")["value"])))
	var short := _session(catalog)
	var ds := _doc(short)
	var m: Array = ds["motors"][0]["position_mm"]
	ds["motors"][0]["position_mm"] = [m[0] * 0.5, m[1] * 0.5]
	short.adopt_frame_document(ds)
	var rb := _row(FrameTestReport.collect(short, catalog, 2.0), "balance")
	out.append(TestResult.new("one motor pulled in: the balance row says the arms are not one length", rb["result"] != FrameTestReport.PASS and str(rb["why"]).contains("not one length"), "%s %s" % [rb["result"], str(rb["why"]).substr(0, 60)]))
	return out


## The mounts, the sources a pool is made from, the coverage rule, and the tube frame.
static func _review_parts(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := _session(catalog)
	s.set_part("motor", _motor_with_other_pattern(catalog, s))
	var rows := FrameTestReport.collect(s, catalog, 2.0)
	var home: Array = []
	for w in s.build(catalog).warnings():
		home.append(str(w.id))
	out.append(TestResult.new("a motor with another bolt pattern: the home screen raises motor_mount", home.has("motor_mount"), str(home)))
	out.append(TestResult.new("... and the Tests tab's mounts row is not a pass, nor does 'parts fit their plates' pretend to cover it", _row(rows, "mounts_match")["result"] == FrameTestReport.LOOK and str(_row(rows, "mounts_match")["value"]).contains("mount"), str(_row(rows, "mounts_match")["value"])))
	for id in ["motor_mount", "stack_mount", "fc_stack_mount"]:
		out.append(TestResult.new("%s has a row" % id, FrameTestReport.covered_ids().has(id), ""))
	# every warning the home screen can raise for a stock build is on a row or on the exclusion list
	var raised: Array = []
	for cls in ["five_inch"]:
		for f in catalog.list_category("frame"):
			var t := _session(catalog, str(f["part_id"]))
			for w in t.build(catalog).warnings():
				raised.append(str(w.id))
	var unaccounted := raised.filter(func(id): return not FrameTestReport.covered_ids().has(id) and not FrameTestReport.is_excluded(id))
	out.append(TestResult.new("every warning a stock frame raises has a row or an exclusion", unaccounted.is_empty(), str(unaccounted)))
	out.append(TestResult.new("the coverage test fails for any id with no row: a planted frame warning is found", FrameTestReport.uncovered(["arm_new_check", "motor_mount_new"]) == ["arm_new_check", "motor_mount_new"], ""))
	out.append(TestResult.new("every id the app can raise has a row or a reasoned exclusion", FrameTestReport.uncovered().is_empty(), str(FrameTestReport.uncovered())))
	out.append(TestResult.new("every exclusion has a reason and names an id the app has", FrameTestReport.EXCLUDED_IDS.keys().all(func(k): return str(FrameTestReport.EXCLUDED_IDS[k]) != "" and WarningRows.TABLE.has(StringName(k))) and FrameTestReport.EXCLUDED_ITEMS.values().all(func(v): return str(v) != ""), ""))
	# warning sources: each must reach the pool (a dropped source would pass silently on a stock frame)
	var cases := [["a heavy pack's fit against the plate", "battery", "battery_6s_4000_liion", "pack_wider_than_plate"],
		["a heavy pack against the prop disc", "battery", "battery_6s_5600", "pack_in_prop_disc"], ["a pack the straps do not fit", "battery", "battery_6s_5600", "strap_slot_narrow"]]
	for c in cases:
		var t := _session(catalog)
		t.set_part(str(c[1]), str(c[2]))
		var inp := FrameTestReport.inputs_of(t, catalog)
		var ids := FrameTestReport._warning_pool(t, catalog, inp, {}).map(func(w): return str(w.id))
		out.append(TestResult.new("%s: %s reaches the list" % [c[0], c[3]], ids.has(str(c[3])), str(ids.size())))
	var cam := _session(catalog, "frame_5in_cinewhoop")
	cam.set_part("guard", "guard_duct_5in_cinewhoop")
	cam.tweaks.set_mm(AssemblyTweaks.CAMERA_TILT, 0.0)
	var cam_ids := FrameTestReport._warning_pool(cam, catalog, FrameTestReport.inputs_of(cam, catalog), {}).map(func(w): return str(w.id))
	out.append(TestResult.new("a duct in the camera's view reaches the list", cam_ids.has("camera_obstruction"), str(cam_ids)))
	# tube frames
	var x8 := _session(catalog, "heavy_lift_frame_x8_1200_tube")
	var xr := FrameTestReport.collect(x8, catalog, 2.0)
	for id in ["screws_long_enough", "hole_edge", "holes_inside", "straps_pad", "cut_ready"]:
		out.append(TestResult.new("X8 tube arm: %s is not predicted and says the joint is not modelled" % id, _row(xr, id)["result"] == FrameTestReport.NOT_PREDICTED and str(_row(xr, id)["reason"]).contains("not modelled"), str(_row(xr, id)["result"])))
	out.append(TestResult.new("X8 tube arm: the tube strength rests on an estimate", _row(xr, "tube_strength")["source"] == SourceTag.ESTIMATE, str(_row(xr, "tube_strength")["source"])))
	# hardware rows are tagged as the Hardware tab tags them
	for id in ["screws_long_enough", "hole_edge", "straps_pad"]:
		out.append(TestResult.new("%s is tagged estimate, as on the Hardware tab" % id, _row(FrameTestReport.collect(_session(catalog), catalog, 2.0), id)["source"] == SourceTag.ESTIMATE, ""))
	return out


static func _prop_of_inches(catalog: PartsCatalog, inches: float) -> String:
	for p in catalog.list_category("propeller"):
		if absf(float(p.get("specs", {}).get("diameter_inches", 0.0)) - inches) < 0.01:
			return str(p["part_id"])
	return ""


static func _motor_with_other_pattern(catalog: PartsCatalog, s: DesignSession) -> String:
	var want := str(s.build(catalog).frame["specs"].get("motor_mount", ""))
	for m in catalog.list_category("motor"):
		if str(m.get("mount_pattern", "")) != want and str(m.get("mount_pattern", "")) != "":
			return str(m["part_id"])
	return str(s.selection["motor"])


static func _review_tab(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "tests")
	var sheet := ds.part_sheet
	var tab := sheet.tab("tests") as FrameTestsTab
	out.append(TestResult.new("the fail ink is the danger colour, not the success one", FrameTestsTab._ink(FrameTestReport.FAIL) == LothalTheme.DANGER and FrameTestsTab._ink(FrameTestReport.FAIL) != FrameTestsTab._ink(FrameTestReport.PASS), ""))
	# the group headings count the rows
	for res in [FrameTestReport.PASS, FrameTestReport.LOOK, FrameTestReport.NOT_PREDICTED]:
		var n := tab.rows.filter(func(r): return r["result"] == res).size()
		var box := tab.find_child("Group_" + res, true, false)
		var label := box.get_child(1) as Label
		out.append(TestResult.new("the %s heading says %d" % [res, n], label.text.ends_with("·  %d" % n), label.text))
	# an estimate row says so when opened
	tab.open_row("crash_speed")
	var why := tab.row_node("crash_speed").find_child("Why", true, false) as Label
	out.append(TestResult.new("an opened estimate row says it rests on an estimate", why.text.contains("rests on an estimate"), why.text.substr(0, 60)))
	# the opened text starts under the row title: arrow + gap + result word + gap, the same terms the row line is laid out with
	var shown := tab.row_node("crash_speed")
	var line_sep := (shown.find_child("Line", true, false) as HBoxContainer).get_theme_constant("separation")
	var title_left := (shown.find_child("Arrow", true, false) as Control).custom_minimum_size.x + line_sep + (shown.find_child("Result", true, false) as Control).custom_minimum_size.x + line_sep
	var open_left := (shown.get_node("Open") as MarginContainer).get_theme_constant("margin_left")
	out.append(TestResult.new("the opened text starts where the row title starts (%d px), not under the result word (%d)" % [title_left, FrameTestsTab.RESULT_W + LothalTheme.SPACE_3],
		int(title_left) == open_left and open_left > FrameTestsTab.RESULT_W + LothalTheme.SPACE_3, "%d vs %d" % [title_left, open_left]))
	var arrow := tab.row_node("crash_speed").find_child("Arrow", true, false) as Label
	out.append(TestResult.new("an open row shows a down arrow, a shut one a right arrow", arrow.text == "▾" and (tab.row_node("weakest_place").find_child("Arrow", true, false) as Label).text == "▸", arrow.text))
	# a row stays open after a redraw
	tab.set_target(3.0)
	out.append(TestResult.new("an open row stays open after the target redraws the list", (tab.row_node("crash_speed").get_node("Open") as Control).visible, ""))
	# go buttons
	out.append(TestResult.new("a not-predicted row has no go button", tab.row_node("np_pull_through").find_child("Go", true, false) == null, ""))
	var hw: Dictionary = tab.rows.filter(func(r): return str(r["id"]) == "screws_long_enough")[0]
	out.append(TestResult.new("the screws row sends you to the Hardware tab", (hw["fix"] as Dictionary)["tab"] == "hardware" and tab.go_to_fix("screws_long_enough") and sheet.current_tab == "hardware", sheet.current_tab))
	sheet.show_tab("tests")
	# the target as typed
	for c in [["3,5", 3.5, false], ["3.5", 3.5, false], ["abc", 3.5, true], ["999", 50.0, true], ["0", 1.0, true], ["7", 7.0, false]]:
		tab.type_target(str(c[0]))
		out.append(TestResult.new("target typed '%s' becomes %s and the message is %s" % [c[0], c[1], "shown" if c[2] else "hidden"], absf(tab.target - float(c[1])) < 1e-9 and tab.target_message.visible == bool(c[2]), "%s %s" % [tab.target, tab.target_message.visible]))
	tab.type_target("40")
	out.append(TestResult.new("a typed target takes effect as typed (no Enter)", absf(ds.session.target_margin() - 40.0) < 1e-9, ""))
	tab.set_target(2.0)
	out.append(TestResult.new("the target says which rows it applies to", tab.target_note.text.contains("strength rows only"), ""))
	# a push choice made while the tab is shown re-works the list
	var before := tab.computes
	PushCases.remember("case", PushCases.PULL)
	tab.refresh()
	out.append(TestResult.new("a push chosen elsewhere makes the list work itself out again", tab.computes == before + 1, ""))
	PushCases.forget()
	# a design change while shown updates the rows at once
	before = tab.computes
	ds.session.set_plate_thickness(_arm_plate_indices(_doc(ds.session))[0], 1.0)
	out.append(TestResult.new("a design change while the tab is shown works the list out at once", tab.computes > before, ""))
	# the banner
	out.append(TestResult.new("no banner while the Shape tab holds the frame being flown", tab.other_drawing_text() == "", tab.other_drawing_text()))
	var shape: FrameShapeTab
	sheet.show_tab("shape")
	sheet.show_tab("tests")
	shape = sheet.tab("shape") as FrameShapeTab
	shape.seam_live = false
	tab.update_banner()
	out.append(TestResult.new("a different drawing on the Shape tab: the banner says so and names the frame judged", tab.banner.text.contains("different drawing") and tab.banner.text.contains(str(ds._catalog.get_part(str(ds.session.selection["frame"])).get("name", "?"))) and tab.banner_go.get_parent().visible, tab.banner.text))
	ds.free()
	return out


# ---------------------------------------------------------------------------
# The height rule (PropHeight), worked by hand
# ---------------------------------------------------------------------------
#
# The stock 5 inch build: motor 2207 (stator 22 mm across and 7 mm tall, bell ratio 2.6, shaft 22/9 mm), prop 5 inch (R = 63.5 mm).
#   boss    0.14 x 22          = 3.08 mm
#   bell    7 x 2.6            = 18.2 mm
#   adapter 1.1 x 22 / 9       = 2.68889 mm
#   mount   3.08 + 18.2 + 2.68889 = 23.96889 mm above the seat
# A motor seated at z 5 puts the prop's underside at 28.96889 mm and its top one prop thickness S above that.
# The allowance on the estimates is 25%: below the prop 0.25 x 23.96889 = 5.99222 mm, above it 0.25 x (23.96889 + S).

const _MOUNT := 23.968888889


static func _hand(plates: Array, motors: Array = [[0.0, 0.0, 5.0]]) -> AirframeDocument:
	var doc := AirframeDocument.new()
	doc.motors = []
	for m in motors:
		doc.motors.append({"position_mm": [m[0], m[1]], "z_mm": m[2]})
	doc.plates = []
	for pl in plates:
		doc.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(pl[0], -15), Vector2(pl[1], -15), Vector2(pl[1], 15), Vector2(pl[0], 15)]), [], pl[3], pl[2], AirframeDocument.ROLE_TOP))
	return doc


static func _ph_build(catalog: PartsCatalog) -> Build:
	var s := DesignSession.default_for_class("five_inch")
	s.set_part("propeller", _prop_of_inches(catalog, 5.0))
	return s.build(catalog)


## Every hand-worked case as {label, ok}: the SAME list runs clean for the real code and must break for each planted error.
static func _ph_cases(catalog: PartsCatalog) -> Array:
	var cases: Array = []
	var b := _ph_build(catalog)
	var S := PropHeight.stack_mm(b.propeller)
	var lo := 5.0 + _MOUNT
	var hi := lo + S
	var near := func(a: float, w: float) -> bool: return absf(a - w) < 0.01
	# a plate 40 to 80 mm out on x (the disc, radius 63.5, reaches 23.5 mm over its edge)
	var strike := PropHeight.check(_hand([[40.0, 80.0, 25.0, 20.0]]), b)
	cases.append({"label": "strike: a 20 mm tall part at z 25 to 45 runs through the prop's 28.97 to %.2f" % hi, "ok": strike["result"] == "strike" and near.call(strike["best"]["gap_mm"], maxf(25.0 - hi, lo - 45.0))})
	var touch := PropHeight.check(_hand([[40.0, 80.0, 30.0, 2.0]]), b)
	cases.append({"label": "may touch: a 2 mm plate at z 30 overlaps the prop by 2.0 mm, less than the 5.99 the estimate could hide, so a look", "ok": touch["result"] == "look" and near.call(touch["best"]["gap_mm"], lo - 32.0) and PropHeight.warnings(_hand([[40.0, 80.0, 30.0, 2.0]]), b)[0].message.contains("may touch")})
	var above := PropHeight.check(_hand([[40.0, 80.0, 21.5, 2.0]]), b)
	cases.append({"label": "passes above: the top plate at z 21.5 to 23.5 leaves %.2f mm under the prop, reaching 23.5 mm over it" % (lo - 23.5), "ok": above["result"] == "look" and bool(above["best"]["above"]) and near.call(above["best"]["gap_mm"], lo - 23.5) and near.call(above["best"]["reach_mm"], 23.5)})
	var above_text := str(PropHeight.warnings(_hand([[40.0, 80.0, 21.5, 2.0]]), b)[0].values["row_text"])
	cases.append({"label": "passes above: the row says '%s'" % above_text, "ok": above_text.begins_with("passes 5.5 mm above the top plate, reaching 23.5 mm over it")})
	var below := PropHeight.check(_hand([[40.0, 80.0, 45.0, 2.0]]), b)
	cases.append({"label": "passes below: a plate at z 45 leaves %.2f mm over the prop's top" % (45.0 - hi), "ok": below["result"] == "look" and not bool(below["best"]["above"]) and near.call(below["best"]["gap_mm"], 45.0 - hi)})
	var clear := PropHeight.check(_hand([[80.0, 120.0, 21.5, 2.0]]), b)
	cases.append({"label": "no overlap in plan: a plate 80 mm out is 16.5 mm clear of the disc, a pass", "ok": clear["result"] == "pass" and near.call(clear["min_plan_gap_mm"], 16.5)})
	var one := PropHeight.check(_hand([]), b)
	cases.append({"label": "alone: a motor with nothing near it is a pass with no gap to quote", "ok": one["result"] == "pass" and not is_finite(float(one["min_plan_gap_mm"]))})
	# two props 100 mm apart overlap by 27 mm (127 mm across)
	var same := PropHeight.check(_hand([], [[0.0, 0.0, 5.0], [100.0, 0.0, 5.0]]), b)
	cases.append({"label": "two props overlapping on one plane: a strike (27 mm overlap, 0 mm apart in height)", "ok": same["result"] == "strike" and str(same["best"]["kind"]) == "prop" and near.call(same["best"]["reach_mm"], 27.0) and near.call(same["best"]["gap_mm"], -S)})
	var two := PropHeight.check(_hand([], [[0.0, 0.0, 5.0], [100.0, 0.0, 5.0 + S + 4.0]]), b)
	cases.append({"label": "two props overlapping on two planes S + 4 mm apart: a look with a gap of 4.0 mm", "ok": two["result"] == "look" and str(two["best"]["kind"]) == "prop" and near.call(two["best"]["gap_mm"], 4.0)})
	return cases


static func _prop_height(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var b := _ph_build(catalog)
	var fig := PropHeight.figures(b)
	# the figures, by hand, and the same as the 3D view's own nodes
	out.append(TestResult.new("height figures by hand: boss 3.08, bell 18.2, adapter 2.689, mount 23.969 mm", absf(float(fig["base"]) - 3.08) < 1e-6 and absf(float(fig["bell"]) - 18.2) < 1e-6 and absf(float(fig["adapter"]) - 2.688889) < 1e-4 and absf(float(fig["mount"]) - _MOUNT) < 1e-4, str(fig["mount"])))
	out.append(TestResult.new("the allowance is a quarter of the estimated height: %.3f mm under the prop" % (0.25 * _MOUNT), absf(float(fig["u_lo"]) - 0.25 * _MOUNT) < 1e-4 and absf(float(fig["u_hi"]) - 0.25 * (_MOUNT + float(fig["stack"]))) < 1e-4, ""))
	var s := DesignSession.default_for_class("five_inch")
	var a := AirframeModel.new()
	a.rebuild(b, s.tweaks, s.frame_document())
	var first: String = a._names()[0]
	var m3: MotorMesh = a.motor_meshes[first]
	var p3: PropellerMesh = a.propeller_meshes[first]
	out.append(TestResult.new("the mount and the prop's thickness equal the 3D view's own (%.3f mm, %.3f mm)" % [m3.prop_mount_height_m * 1000.0, p3.stack_height_m * 1000.0],
		absf(m3.prop_mount_height_m * 1000.0 - float(fig["mount"])) < 1e-3 and absf(p3.stack_height_m * 1000.0 - float(fig["stack"])) < 1e-3, ""))
	a.free()
	# each hand case
	var cases := _ph_cases(catalog)
	for c in cases:
		out.append(TestResult.new("height rule, %s" % c["label"], bool(c["ok"]), ""))
	# six or more planted errors, each caught by at least one hand case
	for plant in ["height_ignored", "sign_flipped", "diameter_for_radius", "plate_thickness_dropped", "adapter_dropped", "prop_thickness_dropped", "motor_seat_dropped"]:
		PropHeight.plant = plant
		var broken: Array = _ph_cases(catalog).filter(func(c): return not bool(c["ok"])).map(func(c): return str(c["label"]).substr(0, 40))
		PropHeight.plant = ""
		out.append(TestResult.new("planted error '%s' is caught by %d hand case(s)" % [plant, broken.size()], broken.size() >= 1, str(broken.slice(0, 2))))
	# coaxial: the lower prop hangs under the arm; the pair share an axis and sit 12 + 2 x mount mm apart (arm 12 mm thick)
	var xs := DesignSession.default_for_class("heavy_lift_x8")
	xs.swap_frame(catalog, "heavy_lift_frame_x8_1200")
	var xb := xs.build(catalog)
	var xdoc := AirframeDocument.from_catalog_frame(xb.frame)
	var xr := PropHeight.check(xdoc, xb)
	var xf := PropHeight.figures(xb)
	var arm_t := AirframeDocument.plate_thickness_mm(xdoc.plates[0])
	var pair: Dictionary = {}
	for it in xr["items"]:
		if str(it["kind"]) == "prop" and int(it["motor"]) == int(it["motor_b"]):
			pair = it
			break
	out.append(TestResult.new("coaxial: the upper and lower props on one motor are %.1f mm apart in height (arm %.0f + 2 x mount %.2f), a look" % [arm_t + 2.0 * float(xf["mount"]), arm_t, float(xf["mount"])],
		not pair.is_empty() and absf(float(pair["gap_mm"]) - (arm_t + 2.0 * float(xf["mount"]))) < 0.01 and str(pair["verdict"]) == "look", str(pair.get("gap_mm", "none"))))
	# the home screen: a strike is an impossible warning from the same function, a look is not there
	var strike_doc := _hand([[40.0, 80.0, 25.0, 20.0]])
	b.drawn_frame = strike_doc
	var home := b.warnings().filter(func(w): return str(w.id) == "prop_strikes_frame")
	var tab := PropHeight.warnings(strike_doc, b, true).filter(func(w): return str(w.id) == "prop_strikes_frame")
	out.append(TestResult.new("home screen: a strike found by geometry is an impossible warning, equal to the Tests tab's",
		home.size() == 1 and tab.size() == 1 and home[0].severity == BuildWarning.Severity.IMPOSSIBLE and home[0].message == tab[0].message, str(home.size())))
	b.drawn_frame = _hand([[40.0, 80.0, 21.5, 2.0]])
	out.append(TestResult.new("home screen: a close pass (look) is not shown there", b.warnings().filter(func(w): return str(w.id) in ["prop_strikes_frame", "prop_passes_close", "prop_overlap"]).is_empty(), ""))
	b.drawn_frame = null
	# the stock 5 inch: the numbers in the review
	var stock := DesignSession.default_for_class("five_inch")
	var sb := stock.build(catalog)
	var sr := PropHeight.check(stock.frame_document(), sb)
	var srow := _row(FrameTestReport.collect(stock, catalog, 2.0), "prop_clearance")
	out.append(TestResult.new("stock 5 inch: the prop (z %.2f to %.2f) passes %.2f mm above the 2 mm top plate (z 21.5 to 23.5): a look, not a fail" % [sr["band"]["lo"], sr["band"]["hi"], sr["best"]["gap_mm"]],
		sr["result"] == "look" and absf(float(sr["best"]["gap_mm"]) - (5.0 + _MOUNT - 23.5)) < 0.01 and srow["result"] == FrameTestReport.LOOK and str(srow["limit"]) == PropHeight.NO_TOUCH and str(srow["value"]).begins_with("passes 5.5 mm above the top plate"), str(srow["value"])))
	out.append(TestResult.new("stock 5 inch: the row names what is not included and says the height is an estimate", str(srow["why"]).contains("Not included") and str(srow["why"]).contains("bending") and bool(srow["estimate"]), ""))
	# every catalogue frame, with its declared size and two inches more: tab, home and the declared check never disagree
	for f in catalog.list_category("frame"):
		var mx := float(f["specs"].get("max_prop_inches", 5.0))
		for inches in [mx, mx + 2.0]:
			if inches > 11.0:
				continue
			var cs := DesignSession.default_for_class("five_inch")
			cs.swap_frame(catalog, str(f["part_id"]))
			cs.set_part("propeller", _nearest_prop(catalog, inches))
			var cb := cs.build(catalog)
			var row := _row(FrameTestReport.collect(cs, catalog, 2.0), "prop_clearance")
			var declared := false
			var home_strike := false
			for w in cb.warnings():
				if str(w.id) == "prop_clearance":
					declared = true
				if str(w.id) in ["prop_strikes_frame", "prop_overlap"] and w.severity == BuildWarning.Severity.IMPOSSIBLE:
					home_strike = true
			var ok: bool = (str(row["result"]) == FrameTestReport.FAIL) == home_strike and (not declared or str(row["result"]) != FrameTestReport.PASS)
			out.append(TestResult.new("%s with a %.1f inch prop: tab %s, home strike %s, declared check %s agree" % [f["part_id"], inches, row["result"], home_strike, declared], ok, str(row["value"])))
	return out


static func _nearest_prop(catalog: PartsCatalog, inches: float) -> String:
	var best := ""
	var gap := 99.0
	for p in catalog.list_category("propeller"):
		var d := absf(float(p.get("specs", {}).get("diameter_inches", 0.0)) - inches)
		if d < gap:
			gap = d
			best = str(p["part_id"])
	return best


# ---------------------------------------------------------------------------
# Opening time of the heavy X8 (tube arms): the cutting-gap grid was filling a bounding box per long edge
# ---------------------------------------------------------------------------

static func _brute_gap(points: PackedVector2Array, orient: float, limit: float) -> Dictionary:
	var n := points.size()
	var best := {}
	for i in n:
		for j in range(i + 1, n):
			if (i + 1) % n == j or (j + 1) % n == i:
				continue
			var found := ReadyToCut._facing_gap(points, orient, i, j, limit)
			if not found.is_empty() and (best.is_empty() or float(found["width_mm"]) < float(best["width_mm"])):
				best = found
	return best


## The search as it was before 0618c0a, kept only as the yardstick for the opening-time check below: it filled a box per long edge.
static func _box_fill_gap(points: PackedVector2Array, orient: float, limit_mm: float) -> Dictionary:
	var n := points.size()
	if n < 4 or limit_mm <= 0.0:
		return {}
	# Edges bucketed into a grid one limit wide, so only walls that could be within `limit_mm` of
	# each other are ever compared — an imported outline can carry thousands of vertices.
	var cell := maxf(limit_mm, 0.5)
	var grid: Dictionary = {}
	for i in n:
		var a := points[i]
		var b := points[(i + 1) % n]
		var lo := Vector2i(floori((minf(a.x, b.x) - limit_mm) / cell),
			floori((minf(a.y, b.y) - limit_mm) / cell))
		var hi := Vector2i(floori((maxf(a.x, b.x) + limit_mm) / cell),
			floori((maxf(a.y, b.y) + limit_mm) / cell))
		for gx in range(lo.x, hi.x + 1):
			for gy in range(lo.y, hi.y + 1):
				var key := Vector2i(gx, gy)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(i)
	var best := {}
	var seen: Dictionary = {}
	for key in grid:
		var bucket: Array = grid[key]
		for x in bucket.size():
			for y in range(x + 1, bucket.size()):
				var i: int = bucket[x]
				var j: int = bucket[y]
				if i == j or (i + 1) % n == j or (j + 1) % n == i:
					continue
				var pair := mini(i, j) * n + maxi(i, j)
				if seen.has(pair):
					continue
				seen[pair] = true
				var found := ReadyToCut._facing_gap(points, orient, i, j, limit_mm)
				if found.is_empty():
					continue
				if best.is_empty() or float(found["width_mm"]) < float(best["width_mm"]):
					best = found
	return best


static func _opening_time(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var xs := DesignSession.default_for_class("heavy_lift_x8")
	var doc := AirframeDocument.from_catalog_frame(xs.build(catalog).frame)
	var bit := ReadyToCut.bit_diameter_mm(doc)
	var same := true
	var at := ""
	for k in doc.plates.size():
		var plate: Dictionary = doc.plates[k]
		for contour in ReadyToCut.contours(plate):
			var fast := ReadyToCut.narrowest_gap(contour["points"], ReadyToCut.orientation(plate), bit)
			var slow := _brute_gap(contour["points"], ReadyToCut.orientation(plate), bit)
			if fast.is_empty() != slow.is_empty() or (not fast.is_empty() and absf(float(fast["width_mm"]) - float(slow["width_mm"])) > 1e-9):
				same = false
				at = "plate %d" % k
	out.append(TestResult.new("the cutting-gap search finds the same narrowest gap as comparing every pair of walls, on every X8 plate", same, at))
	# a thin slot 1 mm wide and 290 mm deep cut into a 400 mm square, turned 45 degrees (so every wall is a long diagonal), against a 2 mm bit
	var raw := PackedVector2Array([Vector2(0, 0), Vector2(400, 0), Vector2(400, 400), Vector2(201, 400), Vector2(201, 110), Vector2(200, 110), Vector2(200, 400), Vector2(0, 400)])
	var slot := PackedVector2Array()
	for pt in raw:
		slot.append(pt.rotated(PI / 4.0))
	var found_width := -1.0
	var agree := true
	for orient in [1.0, -1.0]:
		var fast2 := ReadyToCut.narrowest_gap(slot, orient, 2.0)
		var slow2 := _brute_gap(slot, orient, 2.0)
		if fast2.is_empty() != slow2.is_empty() or (not fast2.is_empty() and absf(float(fast2["width_mm"]) - float(slow2["width_mm"])) > 1e-9):
			agree = false
		if not slow2.is_empty():
			found_width = float(slow2["width_mm"])
	out.append(TestResult.new("a 1 mm slot turned 45 degrees is found at its own width by the grid and by brute force (%.3f mm)" % found_width, agree and absf(found_width - 1.0) < 1e-3, str(found_width)))
	# The bound is measured, not declared (as in test_studio.gd). A fixed 250 ms failed on slow CI machines (188 to 315 ms for the same
	# code). The whole list must cost less than the old box-filling search alone, on the same plates in the same run: bring that
	# search back and the list costs more than it by construction, while a slow machine slows both sides. Best of 3 of each: the first run
	# also loads files.
	var list_ms := INF
	var old_ms := INF
	var rows: Array = []
	for go in 3:
		var t0 := Time.get_ticks_usec()
		rows = FrameTestReport.collect(xs, catalog, 2.0)
		list_ms = minf(list_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		t0 = Time.get_ticks_usec()
		for plate in doc.plates:
			for contour in ReadyToCut.contours(plate):
				_box_fill_gap(contour["points"], ReadyToCut.orientation(plate), bit)
		old_ms = minf(old_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
	out.append(TestResult.new("the X8 tube frame's Tests list works out faster than the old cutting-gap search alone did",
		list_ms < old_ms and rows.size() > 20, "list %.0f ms, old search %.0f ms, ratio %.2f" % [list_ms, old_ms, list_ms / old_ms]))
	return out


# ---- round U (screen test of items 2, 5, 6): every case is its own test, and each was seen to fail against the fault it guards ----

static func _class_rows(class_id: String, target := 2.0) -> Array:
	var s := DesignSession.default_for_class(class_id)
	return FrameTestReport.collect(s, PartsCatalog.load_default(), target)


## Item 1: the motor screws row of every class's own frame. A frame whose motor holes are drawn is worked out (7" and 3.5" used to say "no check could
## be worked out": their drawn holes are scaled off a clearance size); a frame with nothing drawn (moulded, tube) says so in its reason.
static func _round_u(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var allowed := {"tiny_whoop": "no plates drawn", "heavy_lift_x4": "tube-armed", "heavy_lift_x8": "tube-armed", "custom_heavy_lift_x6": "no plates drawn"}
	for cid in DroneClass.ids():
		var s := DesignSession.default_for_class(cid)
		if s == null:
			continue
		var row := _row(FrameTestReport.collect(s, catalog, 2.0), "joint_motor_screws")
		var computed: bool = row.get("result", "") != FrameTestReport.NOT_PREDICTED
		var why_ok: bool = allowed.has(cid) and str(row.get("reason", "")).contains(str(allowed[cid]))
		out.append(TestResult.new("%s (%s): motor screws are worked out, or the row names why the frame draws none" % [cid, s.selection.get("frame", "")],
			(computed and not allowed.has(cid)) or (not computed and why_ok), "%s | %s" % [row.get("result", "?"), row.get("reason", "")]))
	var seven := _row(_class_rows("seven_lr"), "joint_motor_screws")
	out.append(TestResult.new("7\" Long Range: the motor screws row has a figure in times over, not 'not predicted'",
		seven.get("result", "") != FrameTestReport.NOT_PREDICTED and float(seven.get("margin", 0.0)) > 1.0 and str(seven["value"]).contains("times over"), str(seven.get("value", ""))))
	var small := _row(_class_rows("sub250_35"), "joint_motor_screws")
	out.append(TestResult.new("3.5\" frame: the motor screws row has a figure too", small.get("result", "") != FrameTestReport.NOT_PREDICTED and float(small.get("margin", 0.0)) > 1.0, str(small.get("value", ""))))
	out.append(TestResult.new("the row says plainly when a hole was read from the drawing's screw list rather than a standard clearance",
		str(seven["why"]).contains("not a standard clearance size"), str(seven["why"]).substr(0, 300)))
	# a lightening hole is never taken for a bolt hole: the same drawing's big holes stay out of the joints
	var s7 := DesignSession.default_for_class("seven_lr")
	var found := JointStrength.find(FrameTestReport.inputs_of(s7, catalog)["shape_doc"])
	var bolts := 0
	for j in found["joints"]:
		if str(j["kind"]) == JointStrength.KIND_MOTOR:
			bolts += (j["bolts"] as Array).size()
	out.append(TestResult.new("7\": exactly the 4 motor screws of each of the 4 arms are found (16), no lightening hole among them", bolts == 16, str(bolts)))

	# item 2: the two figures for the same screws say which push each is for
	var motor := _row(_class_rows("five_inch"), "joint_motor_screws")
	out.append(TestResult.new("the Tests motor screws row says it is the worst of all pushes, and that the Arms tab shows the chosen one",
		str(motor["why"]).begins_with("Worst of all pushes:") and str(motor["why"]).contains("Arms tab shows only the push chosen"), str(motor["why"]).substr(0, 200)))
	var jb := JointsBlock.new()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	var ctx := JointStrength.with_motor(PushCases.context_of_build(ds.session.build(catalog)), ds.session.build(catalog))
	var answer := PushCases.evaluate(PushCases.FULL, ctx, FrameTestReport.push_arms(FrameTestReport.inputs_of(ds.session, catalog), {}), PushCases.remembered())
	jb.set_data(ds.session.frame_document(), ArmStrength.shared_materials(), ctx, answer, "", false)
	out.append(TestResult.new("the Arms joint rows say they are for the push chosen above, and that Tests shows the worst of all pushes",
		jb.rendered_text().contains("the push chosen above") and jb.rendered_text().contains("worst of all pushes"), jb.rendered_text().substr(0, 220)))
	jb.free()

	# item 3: a push row's Go to opens the Arms tab with that row's own push chosen
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "tests")
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	var all_ok := true
	var seen: Array = []
	for id in PushCases.IDS:
		if id == PushCases.OWN:
			continue
		var rid := "push_" + str(id)
		var row := _row(tab.rows, rid)
		PushCases.remember("case", PushCases.FULL if str(id) != PushCases.FULL else PushCases.HOVER)
		ds.part_sheet.show_tab("tests")
		var went := tab.go_to_fix(rid)
		var arms := ds.part_sheet.tab("arms") as FrameFiguresTab
		var shown := ((arms.panels["arms"] as ArmsDetails).push_view()).case_id() if arms != null else "?"
		var ok := went and str(row.get("fix", {}).get("push", "")) == str(id) and shown == str(id) and str(PushCases.remembered()["case"]) == str(id) and ds.part_sheet.current_tab == "arms"
		if not ok:
			all_ok = false
			seen.append("%s -> %s" % [id, shown])
	out.append(TestResult.new("every push row's Go to opens the Arms tab with that row's own push chosen (%d pushes)" % (PushCases.IDS.size() - 1), all_ok, str(seen)))
	PushCases.remember("case", PushCases.FULL)
	ds.free()

	# item 5: nothing drawn is not predicted; the margin shows enough digits to explain its result
	var whoop := _row(_class_rows("tiny_whoop"), "arm_count")
	out.append(TestResult.new("a frame with no arms drawn does not pass 'an even count': the arm count is not predicted", whoop.get("result", "") == FrameTestReport.NOT_PREDICTED and str(whoop.get("reason", "")).contains("No arms"), str(whoop.get("value", ""))))
	out.append(TestResult.new("a four-arm frame still passes its even count", _row(_class_rows("five_inch"), "arm_count").get("result", "") == FrameTestReport.PASS, ""))
	var x8 := _row(_class_rows("heavy_lift_x8"), "push_landing")
	var x8_text := FrameTestReport.margin_text(x8)
	out.append(TestResult.new("X8 flat landing (1.96 against a target of 2) says look and shows 1.96, never '2.0 times'",
		x8["result"] == FrameTestReport.LOOK and not x8_text.begins_with("2.0") and float(x8_text.split(" ")[0]) < 2.0, "%s %s" % [x8["result"], x8_text]))
	for c in [[1.96, 2.0, FrameTestReport.LOOK, "1.960"], [2.0004, 2.0, FrameTestReport.PASS, "2.0"], [1.04, 1.0, FrameTestReport.PASS, "1.04"], [0.9996, 2.0, FrameTestReport.FAIL, "0.999"], [3.0, 2.0, FrameTestReport.PASS, "3.0"]]:
		var row := {"margin": c[0], "target": c[1], "has_margin": true, "result": FrameTestReport.result_of_margin(c[0], c[1]), "id": "x"}
		var shown := FrameTestReport.margin_number(row)
		out.append(TestResult.new("margin %s against target %s is %s and reads %s" % [c[0], c[1], c[2], c[3]], row["result"] == c[2] and shown == c[3], "%s %s" % [row["result"], shown]))
	var at_target: Dictionary = FrameTestReport.rerate([{"id": "x", "margin": 2.0, "rated": true, "upper": false, "rough": false, "result": "", "has_margin": true}], 2.0)[0]
	out.append(TestResult.new("a margin exactly at the target is a pass (at or above is pass)", at_target["result"] == FrameTestReport.PASS, str(at_target["result"])))

	# item 6: the summary counts, each in its own place
	var mk := func(res: String, n: int) -> Array:
		var a: Array = []
		for i in n:
			a.append({"result": res})
		return a
	var rows: Array = []
	rows.append_array(mk.call(FrameTestReport.PASS, 2))
	rows.append_array(mk.call(FrameTestReport.LOOK, 3))
	rows.append_array(mk.call(FrameTestReport.FAIL, 5))
	rows.append_array(mk.call(FrameTestReport.NOT_PREDICTED, 7))
	out.append(TestResult.new("the summary puts each count in its own place (2 pass, 3 look, 5 fail, 7 not predicted)",
		FrameTestReport.summary_text(rows) == "2 pass, 3 to look at, 5 fail, 7 not predicted", FrameTestReport.summary_text(rows)))
	var counts := FrameTestReport.counts(rows)
	out.append(TestResult.new("the counts are 2, 3, 5 and 7 with the four results all different (a swap cannot hide)", counts[FrameTestReport.PASS] == 2 and counts[FrameTestReport.LOOK] == 3 and counts[FrameTestReport.FAIL] == 5 and counts[FrameTestReport.NOT_PREDICTED] == 7, str(counts)))
	return out


## The Tests tab lists the problems first: Fail, then Look at this, then Pass, then Not predicted. (Planted: ORDER = [LOOK, FAIL, ...] was caught by no suite.)
static func _group_order(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var rows: Array = []
	for res in [FrameTestReport.NOT_PREDICTED, FrameTestReport.PASS, FrameTestReport.LOOK, FrameTestReport.FAIL, FrameTestReport.LOOK, FrameTestReport.PASS]:
		rows.append({"id": "r%d" % rows.size(), "result": res})
	var sorted := FrameTestReport.sorted(rows).map(func(r): return r["result"])
	out.append(TestResult.new("the rows come out Fail, Look, Look, Pass, Pass, Not predicted",
		sorted == [FrameTestReport.FAIL, FrameTestReport.LOOK, FrameTestReport.LOOK, FrameTestReport.PASS, FrameTestReport.PASS, FrameTestReport.NOT_PREDICTED], str(sorted)))
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "tests")
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	var names: Array = []
	for c in tab._list.get_children():
		if str(c.name).begins_with("Group_"):
			names.append(str(c.name))
	var want := ["Group_fail", "Group_look", "Group_pass", "Group_not_predicted"].filter(func(n): return names.has(n))
	out.append(TestResult.new("on the real tab the group headings stand in that order, and Fail and Look both appear on the stock 5\"", names == want and names.size() >= 3 and names.has("Group_fail") and names.has("Group_look"), str(names)))
	var note := tab.get_node_or_null("CountsNote") as Label
	out.append(TestResult.new("the tab says what its count covers: the whole aircraft, not just the shape", note != null and note.text.contains("every check on the whole aircraft"), ""))
	ds.free()
	return out
