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
	# The nose hit at 5 m/s.
	view.select_crash(CrashCases.NOSE)
	view.set_speed(5.0)
	var rep5: Dictionary = view.report()
	var rows5: Array = rep5["rows"]
	var text5 := view.rendered_text()
	out.append(_r("nose hit at 5 m/s: the first part listed is a Fail", str(rows5[0]["verdict"]) == "Fail" and text5.contains("Fail, "), str(rows5[0]["verdict"])))
	out.append(_r("nose hit: the 'Touches first' line is shown", text5.contains("Touches first:"), text5.substr(0, 300)))
	var rep_rep: Array = rep5["replace"]
	var plate_two := false
	for rp in rep_rep:
		plate_two = plate_two or (str(rp["part"]) == "arm plate" and int(rp["count"]) == 2)
	out.append(_r("nose hit at 5 m/s: the replace list is the arm plate x 2", plate_two and text5.contains("arm plate x 2"), str(rep_rep)))
	out.append(_r("replace list: the spare mass is shown in g with its tag, or 'mass not known'", (text5.contains("spares ") and text5.contains(" g")) or text5.contains("mass not known"), text5))
	var first_row_text := ""
	for l in text5.split("\n"):
		if l.begins_with("Fail, "):
			first_row_text = l
			break
	out.append(_r("a row's figure is PushCases.times_number of its times", first_row_text == "Fail, %s times" % PushCases.times_number(float(rows5[0]["times"])), first_row_text))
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
	var f5 := float(view.answer()["arms"][0]["force_n"])
	view.set_speed(10.0)
	var f10 := float(view.answer()["arms"][0]["force_n"])
	out.append(_r("at 10 m/s the arm's push is twice the 5 m/s one", absf(f10 - 2.0 * f5) <= 1.0e-9 * f10 and f5 > 100.0, "%s vs %s" % [f5, f10]))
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
	panel.free()
	PushCases.forget()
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
