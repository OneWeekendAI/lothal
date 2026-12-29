class_name TestCrashScreen
extends RefCounted
## The crash screen (frame work item 9): the block under "Push the arms" on the Arms tab (CrashView), on the stock 5in with its shipped drawing.
## One test per claim. Planted bugs for the screen are in the commit message.


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("crash screen: " + name, ok, detail)


## The Arms tab as the app builds it, on the stock 5in.
static func _panel() -> Dictionary:
	PushCases.forget()
	var b := DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default())
	var doc: AirframeDocument = FittedFrame.arm_document(b.frame)
	var panel := ArmsDetails.new()
	panel.render(doc)
	panel.render_tube(b.frame, b)
	return {"panel": panel, "view": panel.crash_view(), "push": panel.push_view(), "build": b}


static func run() -> Array:
	var out: Array = []
	var held_store := CrashCases.store
	var held_crush := CrashCases.saved_crush_mm
	CrashCases.store = Callable()
	CrashCases.forget_crash()
	var fx := _panel()
	var panel: ArmsDetails = fx["panel"]
	var view: CrashView = fx["view"]
	out.append(_r("the block is on the Arms tab, under the push block", view != null and view.get_parent() == panel.push_view().get_parent() and view.get_index() == panel.push_view().get_index() + 1))
	# The picker.
	var names: Array[String] = []
	for i in view.picker.item_count:
		names.append(view.picker.get_item_text(i))
	var want: Array[String] = []
	for id in CrashCases.IDS:
		want.append(str(CrashCases.LABELS[id]))
	out.append(_r("the picker lists the six crashes by their words", names.size() == 6 and names == want, str(names)))
	# The nose hit at 20 m/s (at 5 m/s, with the default crush, nothing breaks: tested in "crash cases").
	view.select_crash(CrashCases.NOSE)
	view.set_speed(20.0)
	var rep5: Dictionary = view.report()
	var rows5: Array = rep5["rows"]
	var text5 := view.rendered_text()
	out.append(_r("nose hit at 20 m/s: the first part listed is a Fail", str(rows5[0]["verdict"]) == "Fail" and text5.contains("Fail, "), str(rows5[0]["verdict"])))
	out.append(_r("nose hit: the 'Touches first' line is shown", text5.contains("Touches first:"), text5.substr(0, 300)))
	var rep_rep: Array = rep5["replace"]
	var plate_two := false
	for rp in rep_rep:
		plate_two = plate_two or (str(rp["part"]) == "arm plate" and int(rp["count"]) == 2)
	out.append(_r("nose hit at 20 m/s: the replace list is the arm plate x 2", plate_two and text5.contains("arm plate x 2"), str(rep_rep)))
	out.append(_r("replace list: the spare mass is shown in g with its tag, or 'mass not known'", (text5.contains("spares ") and text5.contains(" g")) or text5.contains("mass not known"), text5))
	var first_row_text := ""
	for l in text5.split("\n"):
		if l.begins_with("Fail, "):
			first_row_text = l
			break
	# Item 21: one figure, one precision. The crash screen says a margin as the care record does (CareLog.times_text: 3 decimals under 2).
	out.append(_r("a row's figure is CareLog.times_text of its times (the care record's precision, 3 decimals under 2)",
		float(rows5[0]["times"]) < 2.0 and first_row_text == "Fail, %s times" % CareLog.times_text(float(rows5[0]["times"]))
			and first_row_text == "Fail, %.3f times" % float(rows5[0]["times"]), first_row_text))
	# Greyed rows.
	var props_row := {}
	for r in rows5:
		if str(r["part"]) == "props":
			props_row = r
	out.append(_r("the props row is listed as not calculated, with its reason", str(props_row.get("verdict", "")) == "not calculated" and text5.contains("props") and text5.contains("no prop strength or stiffness is in data"), str(props_row.get("verdict", "?"))))
	out.append(_r("the check-yourself list names the props", text5.contains("Check these yourself") and text5.contains("props: no prop strength"), ""))
	var grey_ink := _ink_of(view, "props")
	out.append(_r("a grey row is drawn faint, a failing row in the fail colour", grey_ink == LothalTheme.TEXT_FAINT and _ink_of(view, str(rows5[0]["part"]).substr(0, 20)) == LothalTheme.DANGER, str(grey_ink)))
	# Speed doubling.
	view.set_speed(5.0)
	var f5 := float(view.answer()["arms"][0]["force_n"])
	view.set_speed(10.0)
	var f10 := float(view.answer()["arms"][0]["force_n"])
	out.append(_r("at 10 m/s the arm's push is four times the 5 m/s one (m v^2 / d)", absf(f10 - 4.0 * f5) <= 1.0e-9 * f10 and f5 > 100.0, "%s vs %s" % [f5, f10]))
	out.append(_r("the speed box takes the speed set from code", is_equal_approx(view.speed_box.value, 10.0), str(view.speed_box.value)))
	# Presets.
	var all_say := true
	for b in view.preset_buttons:
		all_say = all_say and b.text.contains("preset")
	out.append(_r("every speed button says preset, and the note says they are not measured", view.preset_buttons.size() == CrashCases.PRESETS_MS.size() and all_say and view.rendered_text().contains(CrashCases.PRESET_NOTE), str(view.preset_buttons.size())))
	view.preset_buttons[1].pressed.emit()
	out.append(_r("a preset button sets the speed", is_equal_approx(float(view.answer()["case"]["speed_ms"]), 5.0), str(view.answer()["case"].get("speed_ms"))))
	# A speed past the box warns, never clamps.
	view.set_speed(150.0)
	out.append(_r("a speed past the box is worked out as given, with the warning shown", is_equal_approx(float(view.answer()["case"]["speed_ms"]), 150.0) and view.rendered_text().contains("is outside the box"), ""))
	view.set_speed(5.0)
	out.append_array(_crush_and_force(view))
	out.append_array(_keyboard_and_click(view))
	out.append_array(_model_labels(view))
	# The map button.
	var push: PushCasesView = fx["push"]
	view.select_crash(CrashCases.NOSE)
	view.map_button.pressed.emit()
	var shown: Dictionary = push.map_block.shown_answer()
	out.append(_r("'Show this crash on the map' gives the map the crash's answer", view.map_button.text == "Show this crash on the map" and str(shown.get("case", {}).get("id", "")) == CrashCases.NOSE, str(shown.get("case", {}).get("id", "?"))))
	# Every crash and the words.
	var leaks: Array[String] = []
	var unknown: Array[String] = []
	for id in CrashCases.IDS:
		view.select_crash(id)
		var t := view.rendered_text()
		for line in t.split("\n"):
			if Tpl.leaks_internals(line):
				leaks.append("%s: %s" % [id, line])
		if not bool(view.report()["known"]):
			unknown.append(id)
	out.append(_r("no crash shows an internal name, file or identifier", leaks.is_empty(), "\n".join(leaks)))
	out.append(_r("all six crashes are worked out on the stock 5in", unknown.is_empty(), str(unknown)))
	# A camera cage: no stock build has one, so one is drawn on the 5in (the Airframe room's own edit) and the screen reads its screws.
	var no_cage := text5.contains("no camera cage on this frame")
	var cdoc: AirframeDocument = FittedFrame.arm_document((fx["build"] as Build).frame)
	FrameEdits.add_camera_cage(cdoc, 19.0)
	panel.render(cdoc)
	view.select_crash(CrashCases.SIDE_HIT)
	view.set_speed(5.0)
	view.rendered_text()
	# The cage row is far down the ranking (hundreds of times over): it shows under "Show N more parts".
	if view.all_button != null and view.all_button.text.begins_with("Show") and view.all_button.text.contains("more"):
		view.all_button.pressed.emit()
	var cage_t := view.rendered_text()
	var cage_row := {}
	for r in view.report()["rows"]:
		if str(r["id"]) == "cage":
			cage_row = r
	out.append(_r("the stock 5in says it has no cage; with a cage drawn the side hit lists its screws with a figure", no_cage and cage_t.contains("camera cage screws (")
		and str(cage_row.get("state", "")) == "ok" and is_finite(float(cage_row.get("times", NAN))), "no_cage %s; %s" % [no_cage, cage_t.substr(cage_t.find("camera cage") - 40, 200)]))
	out.append_array(_one_precision(view))
	panel.free()
	PushCases.forget()
	CrashCases.forget_crash()
	CrashCases.saved_crush_mm = held_crush
	CrashCases.store = held_store
	return out


## The crush-distance field and the decided push beside its labelled upper bound.
static func _crush_and_force(view: CrashView) -> Array:
	var out: Array = []
	view.select_crash(CrashCases.NOSE)
	view.set_speed(5.0)
	var t := view.rendered_text()
	var rec: Dictionary = view.answer()["case"]
	out.append(_r("the crush field shows the derived default, 21.8 mm, with its note", is_equal_approx(view.crush_box.value, 21.8) and t.contains(CrashCases.CRUSH_NOTE)
		and t.contains("derived from a ducted DJI Avata, not a bare carbon frame"), str(view.crush_box.value)))
	out.append(_r("the nose row shows the deciding push (582 N) and the upper bound (5659 N: item 22's 45-deg arm stiffness, 6763.2 x sqrt(49/70), as tests/test_crash_cases.gd works it), labelled, the cap",
		t.contains("Push: 582 N, deciding") and t.contains("Upper bound if nothing gives but the arm: 5659 N. The push can never pass it."), CrashView.upper_text(rec) + " / " + CrashView.force_text(rec)))
	var f_def := float(view.answer()["case"]["total_n"])
	view.crush_box.value_changed.emit(10.9)
	var by_box := float(view.answer()["case"]["total_n"])
	view.set_crush(10.9)
	var f_half := float(view.answer()["case"]["total_n"])
	var written: Array = []
	CrashCases.store = func(state: Dictionary) -> void: written.append(state)
	view.set_crush(10.9)
	CrashCases.store = Callable()
	var reopened: CrashView = _panel()["view"]
	out.append(_r("a typed crush is kept: written to the open project, and a reopened Arms sheet comes back on 10.9 mm, not 21.8",
		written == [{"crush_mm": 10.9}] and reopened.crush_mm() == 10.9 and reopened.crush_box.value == 10.9
		and reopened.answer()["case"]["crush_mm"] == 10.9, "%s %s" % [written, reopened.crush_mm()]))
	out.append(_r("a crush typed in decides: 10.9 mm gives twice the push of 21.8 mm (to the rounding of the default)", absf(f_half / f_def - CrashCases.default_crush_mm() / 10.9) < 1.0e-9
		and absf(by_box - f_half) < 1.0e-9 and view.rendered_text().contains("over a 10.9 mm crush"), "%s %s %s" % [f_def, by_box, f_half]))
	view.set_crush(0.0)
	out.append(_r("a crush of 0 mm is not clamped: the crash says it cannot be worked out", view.rendered_text().contains("0 mm or less gives no finite force"), ""))
	view.reset_crush()
	out.append(_r("back to the default crush", absf(float(view.answer()["case"]["total_n"]) - f_def) < 1.0e-9 and is_nan(float(view._crush_mm)), ""))
	return out


## Each crash says which model it is on: landings the landing model (items 3-8), hits the stopping-distance model, and why they scale apart.
static func _model_labels(view: CrashView) -> Array:
	var out: Array = []
	var landing := {PushCases.LANDING: true, PushCases.TWO_ARM: true, PushCases.ONE_ARM: true}
	for id in CrashCases.IDS:
		view.select_crash(id)
		var t := view.rendered_text()
		var want := "from the landing model (items 3-8)" if landing.has(id) else "from the stopping-distance model"
		var other := "from the stopping-distance model" if landing.has(id) else "from the landing model (items 3-8)"
		out.append(_r("'%s' is labelled '%s', and the line on why landings and hits scale differently is shown" % [CrashCases.LABELS[id], want],
			t.contains("%s: %s" % [CrashCases.LABELS[id], want]) and not t.contains(other) and t.contains("Why landings and hits scale differently")
			and t.contains("speed squared"), id))
	view.select_crash(CrashCases.NOSE)
	return out


## The picker by keyboard (Up / Down on the focused, closed picker) and by a click in its open list.
static func _keyboard_and_click(view: CrashView) -> Array:
	var out: Array = []
	view.select_crash(CrashCases.NOSE)
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	view.picker.gui_input.emit(down)
	var after_down := view.crash_id()
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	view.picker.gui_input.emit(up)
	var after_up := view.crash_id()
	var released := InputEventKey.new()
	released.keycode = KEY_DOWN
	released.pressed = false
	view.picker.gui_input.emit(released)
	out.append(_r("keyboard: Down on the picker chooses the next crash, Up the one before; a key release does nothing",
		after_down == CrashCases.SIDE_HIT and after_up == CrashCases.NOSE and view.crash_id() == CrashCases.NOSE and view.picker.selected == 0
		and str(view.answer()["case"]["id"]) == CrashCases.NOSE and view.picker.focus_mode == Control.FOCUS_ALL, "%s %s %s" % [after_down, after_up, view.crash_id()]))
	# A click on an item of the open list: the popup's own index_pressed, which OptionButton turns into item_selected.
	view.picker.get_popup().index_pressed.emit(2)
	out.append(_r("a click on 'Prop or arm-end hit' in the open list chooses it", view.crash_id() == CrashCases.PROP_HIT and str(view.answer()["case"]["id"]) == CrashCases.PROP_HIT
		and view.picker.selected == 2, view.crash_id()))
	view.select_crash(CrashCases.NOSE)
	return out


## The colour of the first label whose text contains `part`.
static func _ink_of(n: Node, part: String) -> Color:
	if n is Label and String((n as Label).text).contains(part):
		return (n as Label).get_theme_color("font_color")
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		var got := _ink_of(c, part)
		if got != Color(0, 0, 0, 0):
			return got
	return Color(0, 0, 0, 0)


## Fix-leftovers 1: the "times over once the first part has broken" line and the How-worked inputs say a figure as the care record and the
## spares table do (CareLog.times_text: 3 decimals under 2), not PushCases.times_number's one decimal ("1.1" for 1.142). Each fails on it.
static func _one_precision(view: CrashView) -> Array:
	var out: Array = []
	# The reference build never puts a passing after-break margin between 1.1 and 2 (a sweep of every crash, 1-40 m/s, found none: the margin
	# after a break is many times the first), so the screen's own row drawer is handed one: 1.142 after, 3 before.
	var row := view._row({"state": "ok", "verdict": CrashReport.PASS, "times": 3.0, "after_times": 1.142, "breaks": false, "part": "test arm",
		"tag": SourceTag.ESTIMATE})
	var words: Array[String] = []
	view._collect(row, words)
	row.free()
	out.append(_r("an after-break margin of 1.142 is said 1.142, as the care record says it, not 1.1",
		words.has("1.142 times over once the first part has broken"), str(words)))
	view.select_crash(CrashCases.NOSE)
	view._how_open = true
	view.set_speed(1.25)
	var t := view.rendered_text()
	out.append(_r("a How-worked input of 1.25 m/s is said 1.250, not 1.2", t.contains("Speed: 1.250 m/s"), t.substr(t.find("Speed:"), 40)))
	return out
