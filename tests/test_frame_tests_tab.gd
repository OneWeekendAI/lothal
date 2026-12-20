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
	out.append_array(_per_check(catalog))
	out.append_array(_planted(catalog))
	out.append_array(_equal_to_other_tabs(catalog))
	out.append_array(_catalogue(catalog))
	out.append_array(_tab(catalog))
	return out


static func _rules_and_coverage() -> Array:
	var out: Array = []
	var P := FrameTestReport.PASS
	var L := FrameTestReport.LOOK
	var F := FrameTestReport.FAIL
	for c in [[3.0, 2.0, P], [2.0, 2.0, P], [1.5, 2.0, L], [1.0, 2.0, L], [0.99, 2.0, F], [0.0, 2.0, F], [INF, 2.0, P], [1.5, 1.0, P]]:
		out.append(TestResult.new("rule: margin %s against target %s is %s" % [c[0], c[1], c[2]],
			FrameTestReport.result_of_margin(c[0], c[1]) == c[2], FrameTestReport.result_of_margin(c[0], c[1])))
	out.append(TestResult.new("rule: a worst-case landing below 1 is look at this, never fail (the height is typed in)",
		FrameTestReport.result_of_margin(0.3, 2.0, true) == L and FrameTestReport.result_of_margin(0.3, 2.0, false) == F, ""))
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
		var sev := BuildWarning.Severity.IMPOSSIBLE if bool(c.get("margin", false)) or id in ["screws_long_enough", "layout_control", "drawing_sane", "antenna_prop"] else BuildWarning.Severity.LIMITING
		if bool(c.get("mode", false)):
			sev = BuildWarning.Severity.CHARACTERISTIC
		var bad_rows := FrameTestReport._vibration_and_checks([resonance, _bad(StringName(first), sev)], inp)
		var bad := _row(bad_rows, id)
		var want := FrameTestReport.FAIL if sev == BuildWarning.Severity.IMPOSSIBLE else FrameTestReport.LOOK
		if first in ["frame_mode_not_computed", "frame_resonance_range"]:
			want = FrameTestReport.NOT_PREDICTED
		out.append(TestResult.new("check %s: a planted '%s' makes it %s" % [id, first, want], bad.get("result", "") == want, str(bad.get("result", ""))))
		out.append(TestResult.new("check %s: its row names the place to fix it" % id, str((bad.get("fix", {}) as Dictionary).get("tab", "")) != "" or str((bad.get("fix", {}) as Dictionary).get("category", "")) != "", ""))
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
	bad_results.call("the same arm: its weakest place is not a pass", s1, "weakest_place", [FrameTestReport.LOOK, F])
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
	out.append(TestResult.new("a drone with no battery: the push rows are not predicted and say why", str(_row(rows9, "push_full").get("result", "")) == FrameTestReport.NOT_PREDICTED and str(_row(rows9, "push_full").get("reason", "")).contains("complete build"), str(_row(rows9, "push_full").get("reason", ""))))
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
	out.append(TestResult.new("planted error 'hole near the edge' (the stock 5 inch): the row fails with a margin under 1 and says how far", edge.get("result", "") == F and bool(edge.get("has_margin", false)) and float(edge["margin"]) < 1.0 and str(edge["value"]).contains("mm"), str(edge.get("value", ""))))
	# 12: a worst-case landing never fails by itself
	var s12 := _session(catalog)
	s12.set_arm_width(_arm_plate_indices(_doc(s12))[0], 0.7)
	s12.set_plate_thickness(_arm_plate_indices(_doc(s12))[0], 1.0)
	var rows12 := FrameTestReport.collect(s12, catalog, 2.0)
	out.append(TestResult.new("a worst-case landing on a thin narrow arm is look at this, with its height said, never fail", str(_row(rows12, "push_landing").get("result", "")) == FrameTestReport.LOOK and str(_row(rows12, "push_landing").get("value", "")).contains("cm"), str(_row(rows12, "push_landing").get("value", ""))))
	return out


## The rows are the other tabs' figures: the Arms tab's push answer, break load and crash speed.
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
	out.append(TestResult.new("the %s row's margin is the Arms tab's times-over, to the digit" % rec_id, absf(float(row["margin"]) - float(res["times"])) < 1e-9, "%s vs %s" % [row.get("margin", ""), res["times"]]))
	var rating := arms.strength_rating()
	var load_n := "%.0f N" % float(rating["break_load_n"])
	out.append(TestResult.new("the breaking load row is the Arms tab's figure (%s)" % load_n, str(_row(rows, "break_load")["value"]) == load_n, str(_row(rows, "break_load")["value"])))
	var crash_text := arms.row_text("crash_speed")
	var v := "%.1f m/s" % float(CrashImpact.for_document(arms._document, AirframePanel.materials(), arms._mass_whole_kg, arms._mass_tip_kg, arms.arm_beam(), arms.arm_set())["v_break_whole_ms"])
	out.append(TestResult.new("the crash speed row is the Arms tab's figure (%s)" % v, crash_text.contains(v.replace(" m/s", "")) and str(_row(rows, "crash_speed")["value"]).begins_with(v), crash_text))
	var map := StrengthMap.of_answer(answer)
	var weakest := _row(rows, "weakest_place")
	out.append(TestResult.new("the weakest place row is the strength map's first place", absf(float(weakest["margin"]) - float(map["points"][0]["times"])) < 1e-9, str(weakest["margin"])))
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
		if not str(r["id"]) in ["arm_vs_class", "tube_strength"]:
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
	var any_row := str(tab.rows[0]["id"])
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
