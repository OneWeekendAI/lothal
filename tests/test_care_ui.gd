class_name TestCareUi
extends RefCounted
## Frame item 21 on screen (CareBlock on the Build tab, below Build checks): the checklist with saved ticks, the crash record with what the
## crash model expected, the spares in CareLog's order, the flight log. Figures are CareLog's (tests/test_care.gd hand-checks them); this
## checks the screen shows them and keeps them. One case per claim; planted errors must each break one; the count is asserted.

const CASES := 18
const PLANTS := ["tick_not_saved", "save_unbound", "preview_hidden", "spares_reordered", "speed_clamped_ui"]


static func _tab(tree: SceneTree, ds: DesignSpace) -> FrameBuildTab:
	ds.open_part_sheet("frame", "build")
	ds.part_sheet.show_tab("build")
	for i in 3:
		await tree.process_frame
	var tab := ds.part_sheet.tab("build") as FrameBuildTab
	tab.refresh()
	return tab


static func _visible_overrun(root: Control, limit: float) -> Array:
	var bad: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if c is Control and (c as Control).is_visible_in_tree():
				if (c as Control).get_global_rect().end.x > limit:
					bad.append("%s ends at %d" % [c.name, int((c as Control).get_global_rect().end.x)])
				stack.append(c)
	return bad


static func _fit(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var bad: Array = []
	for win in [Vector2(1280, 800), Vector2(1024, 600)]:
		var d := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
		d.size = win
		tree.root.add_child(d)
		var tab: FrameBuildTab = await _tab(tree, d)
		var b := tab.care_block
		b.set_speed("5")
		b.save_crash()
		b.f_minutes.text = "12"
		b.save_flight()
		for i in 3:
			await tree.process_frame
		for m in _visible_overrun(b, win.x + 0.5):
			bad.append("%d: %s" % [win.x, m])
		d.queue_free()
		await tree.process_frame
	return bad


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	var tab: FrameBuildTab = await _tab(tree, ds)
	var b := tab.care_block
	var body := tab.check_box.get_parent()
	out.append({"label": "the Build tab carries the care block, below the build checks", "ok": b != null and b.get_parent() == body and b.get_index() > tab.check_box.get_index(), "got": str(b != null)})
	var ids: Array = CareLog.inspection(ds.session, catalog).map(func(c: Dictionary) -> String: return str(c["id"]))
	var have: Array = b.ticks.keys()
	var all_boxes := not ids.is_empty() and ids.size() == have.size()
	for id in ids:
		all_boxes = all_boxes and b.ticks.has(id) and b.ticks[id] is CheckBox
	out.append({"label": "the checklist has a tick box for every inspection check", "ok": all_boxes, "got": "%s vs %s" % [str(ids), str(have)]})
	var sched := CareLog.schedule()
	var sched_text := " ".join(PackedStringArray(b.schedule_box.get_children().map(func(l: Label) -> String: return l.text)))
	var grey_ok := true
	for r in sched:
		grey_ok = grey_ok and sched_text.contains(str(r["text"])) and (str(r["grey"]) == "" or sched_text.contains(str(r["grey"])))
	out.append({"label": "when to inspect lists every row, the grey ones with their grey reason", "ok": grey_ok, "got": sched_text.left(200)})
	(b.ticks[ids[0]] as CheckBox).button_pressed = true
	var saved_ticks: Dictionary = ds.session.care()["ticks"]
	var back := DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(ds.session, "item 21"))), catalog)
	var back_ticks: Dictionary = (back["session"] as DesignSession).care()["ticks"]
	out.append({"label": "ticking a check saves it in the design, and it survives the design file", "ok": saved_ticks.has(ids[0]) and back_ticks.has(ids[0]), "got": str(saved_ticks) + str(back_ticks)})
	b.clear_ticks()
	out.append({"label": "Clear ticks empties the saved ticks and the boxes", "ok": ds.session.care()["ticks"].is_empty() and not (b.ticks[ids[0]] as CheckBox).button_pressed, "got": str(ds.session.care()["ticks"])})
	var fat := b.replace_box.get_node_or_null("Fatigue") as Label
	var rep := CareLog.replace_arm()
	out.append({"label": "the fatigue line is the grey text, in muted ink", "ok": fat != null and fat.text == str(rep["fatigue"]) and fat.get_theme_color("font_color") == LothalTheme.TEXT_MUTED, "got": fat.text if fat != null else "none"})
	b.select_case(CrashCases.NOSE)
	b.set_speed("5")
	var pred := CareLog.prediction(ds.session, catalog, CrashCases.NOSE, 5.0)
	var ptxt: String = b.preview_notice.summary if b.preview_notice != null and b.preview_box.get_child_count() > 0 else ""
	out.append({"label": "a 5 m/s nose crash previews the first part to go (front left and front right arms) at 1.1 times over", "ok": ptxt.contains(str(pred["part"])) and ptxt.contains("front left") and ptxt.contains("front right") and ptxt.contains("1.1"), "got": ptxt})
	b.hit_input.text = "a tree"
	b.damaged_input.text = "front left arm, prop"
	b.crash_form.primary.pressed.emit()
	var ok1: bool = ds.session.care()["crashes"].size() == 1
	var shown := (b.crash_rows[0]["notice"] as Notice).summary if not b.crash_rows.is_empty() else ""
	out.append({"label": "Save lists the 5 m/s crash with its date, direction, what it hit, speed, damage and the model's expectation",
		"ok": ok1 and ds.session.care()["crashes"].size() == 1 and shown.contains("Nose hit") and shown.contains("5 m/s") and shown.contains("a tree") and shown.contains("front left arm, prop") and shown.contains(CareLog.prediction_text(pred)), "got": shown})
	b.set_speed("abc")
	var refused := not b.save_crash()
	out.append({"label": "a speed of abc is not saved and says so", "ok": refused and b.message.visible and ds.session.care()["crashes"].size() == 1 and b.speed_row.validation_label.text != "", "got": b.message.text})
	b.set_speed("-3")
	out.append({"label": "a negative speed is not saved", "ok": not b.save_crash() and ds.session.care()["crashes"].size() == 1, "got": b.message.text})
	b.set_speed("150")
	var warn := b.preview_box.get_node_or_null("Warning") as Label
	var ok150 := b.save_crash()
	var recs: Array = ds.session.care()["crashes"]
	var speeds: Array = recs.map(func(r: Dictionary) -> float: return float(r["speed_ms"]))
	out.append({"label": "a speed of 150 m/s is saved as 150 (not clamped) and the outside-range warning is shown", "ok": ok150 and speeds.has(150.0) and warn != null and warn.text.contains("outside"), "got": "%s %s" % [str(speeds), warn.text if warn != null else "no warning"]})
	b.set_speed("")
	b.select_case(CareLog.UNKNOWN_CASE)
	b.date_input.text = "2099-01-02"
	b.save_crash()
	var first := (b.crash_rows[0]["notice"] as Notice).summary if not b.crash_rows.is_empty() else ""
	out.append({"label": "a crash with no direction and no speed saves, reads 'speed not known', and the model says why it is not worked out; newest first",
		"ok": first.begins_with("2099-01-02") and first.contains("speed not known") and first.contains("not calculated"), "got": first})
	var before_n := b.crash_rows.size()
	b.remove_crash(str(b.crash_rows[0]["id"]))
	var removed := b.crash_rows.size() == before_n - 1 and b.undo_bar.visible
	b.undo_remove()
	out.append({"label": "Remove takes a crash away and Undo puts it back", "ok": removed and b.crash_rows.size() == before_n and not b.undo_bar.visible, "got": str(b.crash_rows.size())})
	var sp := CareLog.spares(ds.session, catalog, float(CareLog.rank_speed(ds.session.care())["speed_ms"]))
	var want: Array = (sp["rows"] as Array).map(func(r: Dictionary) -> String: return "%d|%s|%s" % [int(r["count"]), r["part"], r["size"]])
	var got_rows: Array = b.spare_rows.map(func(r: Dictionary) -> String: return "%d|%s|%s" % [r["count"], r["part"], r["size"]])
	out.append({"label": "the spares are listed in CareLog's order, with count and size", "ok": not want.is_empty() and want == got_rows and b.rank_note.text.contains(str(CareLog.rank_speed(ds.session.care())["note"])), "got": str(got_rows)})
	var not_modelled_grey := true
	for i in b.spare_rows.size():
		if str(b.spare_rows[i]["note"]) == CareLog.NOT_MODELLED:
			var lab := b.spares_box.get_child(i).get_child(1) as Label
			not_modelled_grey = not_modelled_grey and lab.get_theme_color("font_color") == LothalTheme.TEXT_MUTED
	out.append({"label": "a part the model does not check is listed with 'not calculated' in grey", "ok": not_modelled_grey and b.spare_rows.any(func(r: Dictionary) -> bool: return str(r["note"]) == CareLog.NOT_MODELLED), "got": str(b.spare_rows.map(func(r: Dictionary) -> String: return str(r["note"]).left(24)))})
	b.f_date.text = "2026-12-20"
	b.f_minutes.text = "0"
	var bad_min := not b.save_flight()
	b.f_minutes.text = "12.5"
	b.f_where.text = "the park"
	var f_ok := b.save_flight()
	out.append({"label": "a flight of 0 minutes is not saved; 12.5 minutes at the park is saved, listed and totalled",
		"ok": bad_min and f_ok and b.flight_rows.size() == 1 and (b.flight_rows[0]["label"] as Label).text.contains("12.5 min") and b.totals_label.text.contains("1 flight") and b.totals_label.text.contains("12.5"), "got": b.totals_label.text})
	var sim_text := " ".join(PackedStringArray(b.sim_box.get_children().map(func(l: Label) -> String: return l.text)))
	out.append({"label": "the sim flights list says the sim's logs record no impact speed", "ok": sim_text.contains("no impact speed"), "got": sim_text})
	var fit_bad: Array = await _fit(tree, catalog)
	out.append({"label": "at 1280x800 and 1024x600 nothing in the care block runs past the window", "ok": fit_bad.is_empty(), "got": "; ".join(PackedStringArray(fit_bad.slice(0, 4)))})
	ds.queue_free()
	await tree.process_frame
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	CareBlock.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("care ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("care ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		CareBlock.plant = p
		var got: Array = await cases(tree, catalog)
		CareBlock.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("care ui: planted error '%s' is caught" % p, got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
