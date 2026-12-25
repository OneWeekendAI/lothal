class_name TestFrameGoalsUi
extends RefCounted
## Frame work item 16 on screen: the short goals form (GoalsForm) when a new drone starts and from the frame sheet's Goals button, and
## the goal strip (GoalStrip) under the frame sheet's header, on every tab, with the goals relevant to that tab. The strip's lines must be
## the backend's own (FrameGoals.compare called independently here). One case per claim; planted errors (FrameGoals.plant and
## GoalStrip/GoalsForm plants) must each break at least one case; the count of cases run is asserted.
##
## Hand expectations of the tab table (`FrameGoals.TAB_GOALS`, written out again here so a changed table is caught):
##   Sheet: all five. Tests: mass, crash (rows always in FrameGoals.KEYS order). Bench: top speed, flight time. Vibration: mass only.

const CASES := 23
const PLANTS := ["ui:strip_all_tabs", "ui:strip_stale", "ui:shown_when_empty", "ui:bad_box_blocks", "ui:no_start_form",
	"goals:distance_flipped", "goals:crash_meets_inverted",
	"ui:blocks_unfilled", "ui:no_new_frame_form", "ui:grey_not_shown", "goals:tube_crash_tried", "ws:goal_ignores_saving", "ws:goal_sign_flipped",
	"ui:drawn_not_shown", "goals:no_flown_label", "goals:payload_none_short", "goals:no_arms_old_text", "ui:strip_one_column"]
## Every frame tab's goals with all five set, written out by hand (rows in FrameGoals.KEYS order: mass, payload, speed, flight, crash).
const TAB_WANT := {
	"sheet": ["auw_g", "payload_g", "top_speed_kmh", "flight_time_min", "crash_speed_ms"],
	"shape": ["auw_g", "top_speed_kmh", "flight_time_min", "crash_speed_ms"],
	"numbers": ["auw_g", "top_speed_kmh", "flight_time_min"],
	"arms": ["auw_g", "top_speed_kmh", "flight_time_min", "crash_speed_ms"],
	"tests": ["auw_g", "payload_g", "top_speed_kmh", "flight_time_min", "crash_speed_ms"],
	"vibration": ["auw_g"],
	"hardware": ["auw_g", "crash_speed_ms"],
	"layout": ["auw_g", "payload_g"],
	"fit": ["auw_g", "payload_g"],
	"print": ["auw_g"],
	"cut": ["auw_g", "crash_speed_ms"],
	"build": ["auw_g"],
	"bench": ["top_speed_kmh", "flight_time_min"],
	"rules": ["auw_g"],
}
## Five targets on the stock 5": mass 500 g (short), payload 100 g (short), top speed 150 km/h (short), flight 5 min (meets),
## crash 1 m/s (short: 45 deg weave fix, the stock 5" arms are rated at 45 deg, 0.3078x, tests/test_frame_goals.gd CRASH_1).
const RECORD := {"purpose": "freestyle", "auw_g": 500.0, "payload_g": 100.0, "top_speed_kmh": 150.0, "flight_time_min": 5.0, "crash_speed_ms": 1.0}


static func _space(tree: SceneTree, catalog: PartsCatalog) -> DesignSpace:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	return ds


static func _keys(strip: GoalStrip) -> Array:
	return strip.shown().map(func(e: Dictionary) -> String: return str(e["key"]))


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := _space(tree, catalog)
	ds.open_part_sheet("frame", "sheet")
	var sheet := ds.part_sheet
	var strip := sheet.goal_strip
	# 1. no goals: no strip, and the Goals button is in the header
	out.append({"label": "no goals set: the strip is hidden and Goals sits in the page header",
		"ok": strip != null and not strip.visible and sheet.goals_button != null and sheet.goals_button.get_parent() == sheet.header,
		"got": str(strip.visible) if strip != null else "no strip"})
	# 2. the Goals button opens the form; typed figures and the purpose are saved
	sheet.goals_button.pressed.emit()
	var form := sheet.goals_form
	var opened := form != null and form.get_parent() == sheet
	if opened:
		for k in FrameGoals.KEYS:
			form.type_in(k, str(RECORD[k]))
		form.purpose_picker.select(FrameGoals.PURPOSES.find("freestyle") + 1)
		form.save()
	out.append({"label": "Goals opens the form; Save keeps the purpose and every target as typed",
		"ok": opened and ds.session.frame_targets() == RECORD and sheet.goals_form == null, "got": str(ds.session.frame_targets())})
	# 3. the Sheet tab shows all five, the backend's own lines, coloured meets / short
	var want := FrameGoals.compare(ds.session, catalog, RECORD)
	var shown := strip.shown()
	var lines_ok := shown.size() == 5
	var sev_ok := true
	for i in mini(shown.size(), want.size()):
		lines_ok = lines_ok and str(shown[i]["text"]) == FrameGoals.line(want[i])
		var expect := Notice.Severity.INFO if bool(want[i].get("neutral", false)) else (Notice.Severity.SUCCESS if bool(want[i]["meets"]) else Notice.Severity.WARNING)
		sev_ok = sev_ok and int(shown[i]["severity"]) == expect
	out.append({"label": "Sheet tab: five goal lines, each the backend's target, current and distance",
		"ok": strip.visible and lines_ok and _line(strip, FrameGoals.AUW).ends_with("507 g now, 7.48 g over"), "got": str(shown.map(func(e: Dictionary) -> String: return str(e["text"]).left(60)))})
	var sev := {}
	for e in shown:
		sev[e["key"]] = e["severity"]
	out.append({"label": "mass and top speed short (triangle); no payload fitted neutral, says so; flight time meets (check); the 1 m/s crash short (0.31x, 45 deg weave)",
		"ok": sev_ok and sev.get(FrameGoals.AUW) == Notice.Severity.WARNING and sev.get(FrameGoals.TOP_SPEED) == Notice.Severity.WARNING
			and sev.get(FrameGoals.PAYLOAD) == Notice.Severity.INFO and _line(strip, FrameGoals.PAYLOAD).ends_with(FrameGoals.NO_PAYLOAD)
			and not _line(strip, FrameGoals.PAYLOAD).contains("short") and sev.get(FrameGoals.FLIGHT) == Notice.Severity.SUCCESS
			and sev.get(FrameGoals.CRASH) == Notice.Severity.WARNING and _line(strip, FrameGoals.CRASH).contains("0.31x now") and strip.heading.text.contains("freestyle"), "got": str(sev)})
	# 4. each tab shows its own goals
	var per := {}
	for tab in ["tests", "bench", "vibration"]:
		sheet.show_tab(tab)
		per[tab] = _keys(strip)
	out.append({"label": "Tests shows all five, Bench top speed and flight time, Vibration mass",
		"ok": per["tests"] == FrameGoals.KEYS and per["bench"] == [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT]
			and per["vibration"] == [FrameGoals.AUW], "got": str(per)})
	# 5. every frame tab has the strip, visible with goals set
	var missing: Array = []
	for t in PartSheetTabs.for_category("frame"):
		sheet.show_tab(str(t["id"]))
		if not strip.visible or strip.get_parent() == null or strip.tab_id != str(t["id"]):
			missing.append(t["id"])
	out.append({"label": "every frame tab (%d) shows the strip for itself" % PartSheetTabs.for_category("frame").size(), "ok": missing.is_empty(), "got": str(missing)})
	# 6. a design change redraws the strip (the mass line moves with a 35 g hook)
	sheet.show_tab("sheet")
	var before := _line(strip, FrameGoals.AUW)
	ds.session.set_payload({"kind": "payload_drop_hook"})
	await tree.process_frame
	var after := _line(strip, FrameGoals.AUW)
	var want_after := FrameGoals.line(FrameGoals.compare(ds.session, catalog, RECORD, [FrameGoals.AUW])[0])
	out.append({"label": "fitting a 35 g hook redraws the mass line to the new figure", "ok": after == want_after and after != before, "got": "%s -> %s" % [before, after]})
	# 7. a bad box warns and keeps the rest (never blocks)
	var f2 := sheet.open_goals()
	f2.type_in(FrameGoals.AUW, "heavy")
	f2.type_in(FrameGoals.TOP_SPEED, "160")
	var warned := (f2.rows[FrameGoals.AUW] as FormRow).validation_label.visible and (f2.rows[FrameGoals.AUW] as FormRow).validation_label.text != ""
	f2.save()
	var kept := ds.session.frame_targets()
	out.append({"label": "a box that is not a number warns; Save keeps the others and leaves that goal unset",
		"ok": warned and not kept.has(FrameGoals.AUW) and float(kept.get(FrameGoals.TOP_SPEED, 0.0)) == 160.0 and sheet.goals_form == null, "got": str(kept)})
	# 8. Skip changes nothing
	var f3 := sheet.open_goals()
	f3.type_in(FrameGoals.FLIGHT, "99")
	f3.skip_button.pressed.emit()
	out.append({"label": "Skip closes the form and keeps the goals as they were", "ok": ds.session.frame_targets() == kept and sheet.goals_form == null, "got": str(ds.session.frame_targets())})
	# 9. goals set, none for this tab
	ds.session.set_frame_targets({"purpose": "carrying", "payload_g": 200.0})
	sheet.show_tab("vibration")
	out.append({"label": "a tab with none of the goals set says so", "ok": strip.visible and strip.shown().is_empty() and _faint(strip).contains("No goal for this tab"), "got": _faint(strip)})
	out.append_array(await _more(tree, catalog, ds))
	ds.free()
	# 10-11. the form goes up once a NEW drone's class is chosen, and not when an existing drone changes class
	var shell := DesignApp.new()
	shell.new_project()
	var path := shell.container.path
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	var start_form := shell.design_space.goals_form if shell.design_space != null else null
	var up := start_form != null and start_form.get_parent() == shell.design_space
	if up:
		start_form.skip_button.pressed.emit()
	out.append({"label": "a new drone: the goals form is up over its Design Space once the class is chosen; Skip leaves no goals",
		"ok": up and shell.design_space.goals_form == null and shell.design_space.session.frame_targets().is_empty(), "got": str(up)})
	shell.design_space.back_button.pressed.emit()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	out.append({"label": "changing an existing drone's class does not put the form up again",
		"ok": shell.design_space != null and shell.design_space.goals_form == null, "got": str(shell.design_space.goals_form) if shell.design_space != null else "no space"})
	shell.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return out


## Item 16 part 2: every tab's strip and the block strips inside tabs, other parts' sheets, a new frame's form, the tube frame's grey
## crash goal, and the weight saver's grams against the mass goal. Nine cases.
static func _more(tree: SceneTree, catalog: PartsCatalog, ds: DesignSpace) -> Array:
	var out: Array = []
	ds.session.set_payload({})
	ds.session.set_frame_targets(RECORD)
	var sheet := ds.part_sheet
	var strip := sheet.goal_strip
	# a. every frame tab: its own goals, each line the backend's
	var wrong: Array = []
	for tab in TAB_WANT:
		sheet.show_tab(tab)
		var want_lines: Array = FrameGoals.compare(ds.session, catalog, RECORD, TAB_WANT[tab]).map(func(r: Dictionary) -> String: return FrameGoals.line(r))
		var got_lines: Array = strip.shown().map(func(e: Dictionary) -> String: return str(e["text"]))
		if _keys(strip) != TAB_WANT[tab] or got_lines != want_lines or not strip.visible:
			wrong.append("%s=%s" % [tab, str(_keys(strip))])
	out.append({"label": "every frame tab shows exactly its goals, with the backend's figures (hand table)", "ok": wrong.is_empty() and TAB_WANT.size() == PartSheetTabs.for_category("frame").size(), "got": str(wrong)})
	# b. Shape tab: the weight saver shows mass, the air block speed and flight time
	sheet.show_tab("shape")
	var shape := sheet.tab("shape") as FrameShapeTab
	var ws := shape.workbench.weight_saver.goal_strip
	var air := shape.workbench.controls.air_goal_strip
	var auw_line := FrameGoals.line(FrameGoals.compare(ds.session, catalog, RECORD, [FrameGoals.AUW])[0])
	var air_lines: Array = FrameGoals.compare(ds.session, catalog, RECORD, [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT]).map(func(r: Dictionary) -> String: return FrameGoals.line(r))
	out.append({"label": "Shape tab: the weight saver's strip is the mass goal, the air block's top speed and flight time",
		"ok": ws.visible and _keys(ws) == [FrameGoals.AUW] and _line(ws, FrameGoals.AUW) == auw_line and air.visible
			and _keys(air) == [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT] and air.shown().map(func(e: Dictionary) -> String: return str(e["text"])) == air_lines,
		"got": "%s / %s" % [str(_keys(ws)), str(_keys(air))]})
	# b2. the air block on show: speed and flight say they are the flown figure, and add the drawn frame's figure as a second line
	var ctl := shape.workbench.controls
	ctl.refresh_air_now()
	var dr := air.drawn_lines()
	var air_rows := FrameGoals.compare(ds.session, catalog, RECORD, [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT])
	var dr_ok := bool(ctl.air_report.get("ok", false)) and dr.size() == 2
	for r in air_rows:
		dr_ok = dr_ok and str(dr.get(r["key"], "")) == FrameGoals.drawn_line(r, ctl.air_report) and str(dr.get(r["key"], "")).contains("Drawn frame")
	out.append({"label": "air block: speed and flight read 'as the sim flies it', with the drawn-frame figure as a second line",
		"ok": dr_ok and _line(air, FrameGoals.TOP_SPEED).contains(FrameGoals.AS_FLOWN) and _line(strip, FrameGoals.FLIGHT).contains(FrameGoals.AS_FLOWN)
			and strip.drawn_lines().is_empty(), "got": "%s | %s" % [str(dr), _line(air, FrameGoals.TOP_SPEED)]})
	# c. Arms tab: the crash view's strip is the crash goal (45 deg weave fix: 1 m/s is short on the stock 5", 0.3078x)
	sheet.show_tab("arms")
	var arms_tab := sheet.tab("arms") as FrameFiguresTab
	var crash_strip := (arms_tab.panels["arms"] as ArmsDetails).crash_view().goal_strip
	var crash_shown := crash_strip.shown()
	out.append({"label": "Arms tab: the crash view's strip shows the crash goal, short at 1 m/s (0.31x)",
		"ok": crash_strip.visible and _keys(crash_strip) == [FrameGoals.CRASH] and crash_shown.size() == 1 and int(crash_shown[0]["severity"]) == Notice.Severity.WARNING and str(crash_shown[0]["text"]).contains("0.31x now"),
		"got": str(crash_shown)})
	# d. no goals: the block strips hide too
	ds.session.set_frame_targets({})
	sheet.show_tab("shape")
	sheet.refresh_goals()
	out.append({"label": "no goals: the weight saver's and air block's strips are hidden", "ok": not ws.visible and not air.visible and not strip.visible, "got": "%s %s" % [ws.visible, air.visible]})
	# e. the weight saver: each suggestion's grams against the mass goal (507.48 g now, goal 500 g: over by 7.48 - saved)
	ds.session.set_frame_targets({"auw_g": 500.0})
	var block := shape.workbench.weight_saver
	# 45 deg weave fix: the stock 5" drawing offers no slot (arms at 45 deg to the weave), so the suggestions come from the
	# Quad I chosen on the canvas (arms along the weave). The canvas pick is not adopted, so the design (and its 507.48 g) stays.
	var rev_before := ds.session.revision
	shape.workbench._on_layout_chosen("quad_plus")
	block.find_now()
	var ws_ok := not block.rows.is_empty()
	var ws_got: Array = []
	var cur := float(FrameGoals.compare(ds.session, catalog, {"auw_g": 500.0})[0]["current"])
	for r in block.rows:
		var d := cur - float((r["sg"] as Dictionary)["grams"]) - 500.0
		var want := "%s g %s the goal" % [str(snappedf(absf(d), 0.01)), "over" if d > 0.0 else "under"]
		var got := _fact(r, "Against your mass goal")
		ws_got.append(got)
		ws_ok = ws_ok and got == want
	out.append({"label": "weight saver: each suggestion says the grams still over or under the mass goal once applied", "ok": ws_ok and absf(cur - 507.48) < 0.01 and ds.session.revision == rev_before, "got": "cur %.2f rev %d->%d %s" % [cur, rev_before, ds.session.revision, str(ws_got)]})
	ds.session.set_frame_targets({})
	block.find_now()
	out.append({"label": "weight saver: no mass goal, no goal line on a suggestion", "ok": not block.rows.is_empty() and _fact(block.rows[0], "Against your mass goal") == "", "got": str(block.rows.size())})
	# f. a new frame made in the room puts the goals form up
	sheet.close_goals()
	shape.workbench._on_new()
	out.append({"label": "New in the frame room puts the goals form up over the sheet", "ok": sheet.goals_form != null and sheet.goals_form.get_parent() == sheet, "got": str(sheet.goals_form)})
	sheet.close_goals()
	# g. other parts' sheets: the motor's Bench shows top speed and flight time
	ds.session.set_frame_targets(RECORD)
	ds.open_part_sheet("motor", "bench")
	var ms := ds.part_sheet.goal_strip
	out.append({"label": "motor sheet, Bench tab: the strip shows top speed and flight time", "ok": ms != null and ms.visible and _keys(ms) == [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT], "got": str(_keys(ms)) if ms != null else "none"})
	# h. a tube frame: the crash goal is grey with the reason; the other goals are still worked out
	var x8 := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	x8.size = Vector2(1280, 800)
	tree.root.add_child(x8)
	x8.session.set_part("frame", "heavy_lift_frame_x8_1200_tube")
	x8.session.set_frame_targets(RECORD)
	x8.open_part_sheet("frame", "tests")
	var xs := x8.part_sheet.goal_strip
	var crash_e: Dictionary = {}
	var auw_e: Dictionary = {}
	for e in xs.shown():
		if e["key"] == FrameGoals.CRASH:
			crash_e = e
		if e["key"] == FrameGoals.AUW:
			auw_e = e
	out.append({"label": "tube frame: the crash goal is grey and says the crash cases cannot model its arms (the push test still does)",
		"ok": not crash_e.is_empty() and bool(crash_e["grey"]) and str(crash_e["text"]).contains(FrameGoals.NO_ARMS) and not auw_e.is_empty() and not bool(auw_e["grey"])
			and str(crash_e["text"]).contains("crash cases cannot model") and not str(crash_e["text"]).contains("no arms to model"),
		"got": str(crash_e)})
	x8.free()
	# i. 1024x600: the strip on the Arms tab (four goals) fits under the header: inside the window, two goals a line, at most 100 px.
	var old_size := tree.root.size
	tree.root.size = Vector2i(1024, 600)
	var small := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	small.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(small)
	small.session.set_frame_targets(RECORD)
	small.open_part_sheet("frame", "arms")
	for i in 4:
		await tree.process_frame
	var ss := small.part_sheet.goal_strip
	var view := tree.root.get_visible_rect()
	var sr := ss.get_global_rect()
	var cells_in := ss.shown().size() == 4
	for c in ss.body.get_children():
		cells_in = cells_in and view.encloses((c as Control).get_global_rect())
	out.append({"label": "1024x600, Arms tab, four goals: the strip and every goal line lie inside the window, at most 100 px tall",
		"ok": view.encloses(sr) and sr.size.y <= 100.0 and cells_in, "got": "view %s strip %s" % [view, sr]})
	small.free()
	tree.root.size = old_size
	return out


static func _fact(r: Dictionary, label: String) -> String:
	for f in (r["table"] as FactTable).facts():
		if str(f["label"]) == label:
			return str(f["value"])
	return ""


static func _line(strip: GoalStrip, key: String) -> String:
	for e in strip.shown():
		if str(e["key"]) == key:
			return str(e["text"])
	return ""


static func _faint(strip: GoalStrip) -> String:
	var t := ""
	for c in strip.body.get_children():
		if c is Label:
			t += (c as Label).text
	return t


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	GoalStrip.plant = ""
	FrameGoals.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("frame goals ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("frame goals ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		if p.begins_with("goals:"):
			FrameGoals.plant = p.substr(6)
		elif p.begins_with("ws:"):
			WeightSaverBlock.plant = p.substr(3)
		else:
			GoalStrip.plant = p.substr(3)
		var got: Array = await cases(tree, catalog)
		GoalStrip.plant = ""
		FrameGoals.plant = ""
		WeightSaverBlock.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame goals ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
