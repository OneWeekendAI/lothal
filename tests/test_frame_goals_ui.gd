class_name TestFrameGoalsUi
extends RefCounted
## Frame work item 16 on screen: the short goals form (GoalsForm) when a new drone starts and from the frame sheet's Goals button, and
## the goal strip (GoalStrip) under the frame sheet's header, on every tab, with the goals relevant to that tab. The strip's lines must be
## the backend's own (FrameGoals.compare called independently here). One case per claim; planted errors (FrameGoals.plant and
## GoalStrip/GoalsForm plants) must each break at least one case; the count of cases run is asserted.
##
## Hand expectations of the tab table (`FrameGoals.TAB_GOALS`, written out again here so a changed table is caught):
##   Sheet: all five. Tests: mass, crash (rows always in FrameGoals.KEYS order). Bench: top speed, flight time. Vibration: mass only.

const CASES := 12
const PLANTS := ["ui:strip_all_tabs", "ui:strip_stale", "ui:shown_when_empty", "ui:bad_box_blocks", "ui:no_start_form",
	"goals:distance_flipped", "goals:crash_meets_inverted"]
## Five targets on the stock 5": mass 500 g (short), payload 100 g (short), top speed 150 km/h (short), flight 5 min (meets),
## crash 1 m/s (holds).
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
		var expect := Notice.Severity.SUCCESS if bool(want[i]["meets"]) else Notice.Severity.WARNING
		sev_ok = sev_ok and int(shown[i]["severity"]) == expect
	out.append({"label": "Sheet tab: five goal lines, each the backend's target, current and distance",
		"ok": strip.visible and lines_ok and _line(strip, FrameGoals.AUW).ends_with("507 g now, 7.48 g over"), "got": str(shown.map(func(e: Dictionary) -> String: return str(e["text"]).left(60)))})
	var sev := {}
	for e in shown:
		sev[e["key"]] = e["severity"]
	out.append({"label": "mass, payload and top speed short (triangle); flight time and the 1 m/s crash meet (check)",
		"ok": sev_ok and sev.get(FrameGoals.AUW) == Notice.Severity.WARNING and sev.get(FrameGoals.TOP_SPEED) == Notice.Severity.WARNING
			and sev.get(FrameGoals.PAYLOAD) == Notice.Severity.WARNING and sev.get(FrameGoals.FLIGHT) == Notice.Severity.SUCCESS
			and sev.get(FrameGoals.CRASH) == Notice.Severity.SUCCESS and strip.heading.text.contains("freestyle"), "got": str(sev)})
	# 4. each tab shows its own goals
	var per := {}
	for tab in ["tests", "bench", "vibration"]:
		sheet.show_tab(tab)
		per[tab] = _keys(strip)
	out.append({"label": "Tests shows crash and mass, Bench top speed and flight time, Vibration mass",
		"ok": per["tests"] == [FrameGoals.AUW, FrameGoals.CRASH] and per["bench"] == [FrameGoals.TOP_SPEED, FrameGoals.FLIGHT]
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
		else:
			GoalStrip.plant = p.substr(3)
		var got: Array = await cases(tree, catalog)
		GoalStrip.plant = ""
		FrameGoals.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame goals ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
