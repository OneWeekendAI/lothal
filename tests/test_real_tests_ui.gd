class_name TestRealTestsUi
extends RefCounted
## Frame item 20 on screen (RealTestsBlock at the foot of the Tests tab): a guide per test, a form, predicted against measured with the
## difference, saved results with dates, saved and reopened. Figures are RealTests' own (tests/test_real_tests.gd hand-checks them); this
## checks the screen shows them, shows both, and keeps them. One case per claim; planted errors must each break one; the count is asserted.

const CASES := 19
const PLANTS := ["measured_shows_prediction", "save_dropped", "no_undo", "save_unbound"]
## RealTests' own plants that only this screen can show missing (the hint and the band's coverage reach the builder here).
const MODEL_PLANTS := ["no_unit_hint", "covers_unsaid"]


static func _tab(tree: SceneTree, ds: DesignSpace) -> FrameTestsTab:
	ds.open_part_sheet("frame", "tests")
	var sheet := ds.part_sheet
	sheet.show_tab("tests")
	await tree.process_frame
	var tab := sheet.tab("tests") as FrameTestsTab
	tab.refresh()
	return tab


static func _facts(block: RealTestsBlock) -> Dictionary:
	var out := {}
	for f in block.facts.facts():
		out[str(f.get("label", ""))] = "%s %s %s" % [f.get("value", ""), f.get("unit", ""), f.get("tag", "")]
	return out


static func _fill(block: RealTestsBlock, values: Dictionary) -> void:
	for k in values:
		block.set_input(k, str(values[k]))


## A real click: a mouse move then a left press and release pushed into the window, in the window's own pixels (the root's final
## transform carries the stretch the app runs under), after every scroll above `target` has brought it into view. Headless, the
## window never hears the pointer arrive, so it is told (WM_MOUSE_ENTER) as a real pointer entering would.
static func _click(tree: SceneTree, target: Control) -> void:
	var n: Node = target.get_parent()
	while n != null:
		if n is ScrollContainer:
			(n as ScrollContainer).ensure_control_visible(target)
		n = n.get_parent()
	for i in 4:
		await tree.process_frame
	tree.root.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	var at: Vector2 = tree.root.get_final_transform() * target.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	tree.root.push_input(mv, false)
	await tree.process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		tree.root.push_input(ev, false)
		await tree.process_frame
	await tree.process_frame


## The 1024x600 window: the app's canvas_items stretch (base 1280x720, aspect expand) lays it out at 1280x750 and draws it at 0.8;
## the sheet is also checked laid out at a bare 1024x600 and at 853x500 (UI zoom 1.5 on that window). On each, a real click on
## "Save result" saves the entered result. (Review cause, 2026-12-25: the probe clicked layout coordinates in a window drawn at 0.8,
## so its click landed off the button, below the 600 px window; the button itself takes the click once mapped through the stretch.)
static func _small_window_cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	for sz in [Vector2(1280, 750), Vector2(1024, 600), Vector2(853, 500)]:
		var d := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
		d.size = sz
		tree.root.add_child(d)
		var t: FrameTestsTab = await _tab(tree, d)
		var bl := t.real_block
		_fill(bl, {"mass": 118, "scale_step": 1})
		await _click(tree, bl.form.primary)
		out.append({"label": "laid out at %dx%d (a 1024x600 window): a real click on Save result saves it" % [int(sz.x), int(sz.y)],
			"ok": d.session.real_tests().size() == 1 and bl.record_rows.size() == 1, "got": "%d records, button at %s" % [d.session.real_tests().size(), bl.form.primary.get_global_rect()]})
		d.queue_free()
		await tree.process_frame
	return out


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	var tab: FrameTestsTab = await _tab(tree, ds)
	var block := tab.real_block
	var list := tab.get_node("Scroll").get_child(0).get_node("Rows") if tab.has_node("Scroll") else null
	out.append({"label": "the Tests tab carries the real tests block, under the predicted checks",
		"ok": block != null and list != null and block.get_parent() == list.get_parent() and block.get_index() > list.get_index(), "got": str(block != null)})
	var texts := block.guide.paragraphs.map(func(l: Label) -> String: return l.text)
	out.append({"label": "frame mass guide: what you need, numbered steps, what it checks",
		"ok": texts.size() >= 4 and str(texts[0]).begins_with("You need") and str(texts[1]).begins_with("1. ") and str(texts[texts.size() - 1]).begins_with("It checks"), "got": str(texts)})
	block.select_kind(RealTests.KIND_TIP_STIFFNESS)
	var stiff_texts := " ".join(PackedStringArray(block.guide.paragraphs.map(func(l: Label) -> String: return l.text)))
	out.append({"label": "tip stiffness guide works out the hang for this arm: 676 g on a 0.01 mm gauge", "ok": stiff_texts.contains("676 g"), "got": stiff_texts.right(200)})
	_fill(block, {"hang_mass": 100, "mass_step": 1, "deflection": 0.03, "deflection_step": 0.01})
	var f := _facts(block)
	out.append({"label": "100 g, 0.030 mm: predicted 46.4 to 66.3 N/mm (derived) beside measured 32.7 N/mm (measured), -29.6 %, good to 33.8 %",
		"ok": str(f.get("Predicted, 45 deg to weave", "")).begins_with("46.4 N/mm") and str(f.get("Predicted, along weave", "")).begins_with("66.3 N/mm")
			and str(f.get("Measured", "")).begins_with("32.7 N/mm")
			and str(f.get("Measured", "")).contains(SourceTag.MEASURED) and str(f.get("Predicted, 45 deg to weave", "")).contains(SourceTag.DERIVED)
			and block.sources.text.contains("Prediction: Lothal's arm model") and block.sources.text.contains("one 0.01 mm step")
			and str(f.get("Difference", "")).begins_with("−29.6") and str(f.get("Resolution band", "")).begins_with("±33.8"), "got": str(f)})
	out.append({"label": "the verdict is a warning saying it disagrees by 29.6 %", "ok": block.verdict_notice.severity == Notice.Severity.WARNING
		and block.verdict_notice.summary.contains("Disagrees by 29.6"), "got": block.verdict_notice.summary})
	block.conditions_input.text = "bench, plates clamped"
	block.date_input.text = "2026-12-24"
	var saved := block.save()
	out.append({"label": "Save keeps the record in the design and lists it with its date", "ok": saved and ds.session.real_tests().size() == 1
		and block.record_rows.size() == 1 and (block.record_rows[0]["notice"] as Notice).summary.begins_with("2026-12-24"), "got": str(ds.session.real_tests().size())})
	block.select_kind(RealTests.KIND_FRAME_MASS)
	_fill(block, {"mass": 118, "scale_step": 1})
	block.date_input.text = "2026-12-25"
	block.save()
	out.append({"label": "a second result lists newest first, the frame mass disagreeing by 7.27 %", "ok": block.record_rows.size() == 2
		and (block.record_rows[0]["notice"] as Notice).summary.contains("Frame mass") and (block.record_rows[0]["notice"] as Notice).summary.contains("7.27"),
		"got": str(block.record_rows.map(func(r: Dictionary) -> String: return (r["notice"] as Notice).summary.left(60)))})
	block.select_kind(RealTests.KIND_FRAME_MASS)
	_fill(block, {"mass": 118})
	var refused := not block.save()
	out.append({"label": "a missing reading is not saved, and says so", "ok": refused and block.message.visible and ds.session.real_tests().size() == 2, "got": block.message.text})
	_fill(block, {"mass": 118, "scale_step": 1})
	block.date_input.text = "25/12/2026"
	out.append({"label": "a date not written year-month-day is not saved", "ok": not block.save() and ds.session.real_tests().size() == 2, "got": block.message.text})
	block.select_kind(RealTests.KIND_TAP_FREQUENCY)
	block.set_method("spectrum")
	var shown := (block.input_rows["frequency_step"] as Control).visible
	block.set_method("tap_tool")
	out.append({"label": "the frequency step is asked only for a spectrum app", "ok": shown and not (block.input_rows["frequency_step"] as Control).visible, "got": str(shown)})
	var why := (block.record_rows[1]["notice"] as Notice).why if block.record_rows.size() > 1 else ""
	out.append({"label": "a result's Why says the conditions, where the band comes from, and where the prediction comes from",
		"ok": why.contains("bench, plates clamped") and why.contains("Band: ") and why.contains("one 0.01 mm step") and why.contains("Prediction: "), "got": why})
	# Saved and reopened: a new Design Space from the design file's text shows the same two results.
	var before := block.record_rows.map(func(r: Dictionary) -> String: return (r["notice"] as Notice).summary)
	var back := DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(ds.session, "item 20"))), catalog)
	var ds2 := DesignSpace.new(back["session"], catalog)
	ds2.size = Vector2(1280, 800)
	tree.root.add_child(ds2)
	var tab2: FrameTestsTab = await _tab(tree, ds2)
	var after := tab2.real_block.record_rows.map(func(r: Dictionary) -> String: return (r["notice"] as Notice).summary)
	out.append({"label": "saved and reopened: the same results, in the same order, with the same verdicts", "ok": before.size() == 2 and after == before, "got": str(after)})
	var b2 := tab2.real_block
	var order_before: Array = ds2.session.real_tests()
	b2.remove_record(str(b2.record_rows[0]["id"]) if not b2.record_rows.is_empty() else "")
	out.append({"label": "Remove takes one result away, and offers Undo naming it", "ok": b2.record_rows.size() == 1 and ds2.session.real_tests().size() == 1
		and b2.undo_bar.visible and b2.undo_label.text.contains("frame mass") and b2.undo_label.text.contains("2026-12-25"), "got": "%d %s" % [b2.record_rows.size(), b2.undo_label.text]})
	b2.undo_remove()
	out.append({"label": "Undo puts the removed result back, the list exactly as before", "ok": ds2.session.real_tests() == order_before and b2.record_rows.size() == 2
		and not b2.undo_bar.visible, "got": str(ds2.session.real_tests().size())})
	# The kilogram slip on screen: 0.118 typed in the g field gets a hint and is saved as typed, never converted.
	b2.select_kind(RealTests.KIND_FRAME_MASS)
	_fill(b2, {"mass": "0.118", "scale_step": 1})
	var hinted := b2.verdict_notice.summary
	var kept := b2.save()
	var slip: Dictionary = ds2.session.real_tests().back() if not ds2.session.real_tests().is_empty() else {}
	out.append({"label": "0.118 typed in the g field: the screen asks if it was kg, and keeps 0.118 g as typed",
		"ok": hinted.contains("kg") and kept and is_equal_approx(float(slip.get("inputs", {}).get("mass", {}).get("value", NAN)), 0.118), "got": hinted})
	# The band says what it covers and what it does not.
	b2.select_kind(RealTests.KIND_TIP_STIFFNESS)
	_fill(b2, {"hang_mass": 100, "mass_step": 1, "deflection": 0.03, "deflection_step": 0.01})
	var src := b2.sources.text
	out.append({"label": "the tip band says it covers the steps only, not the scale's calibration or how the gauge is mounted",
		"ok": src.contains("steps only") and src.contains("calibration") and src.contains("mounted") and _facts(b2).has("Resolution band"), "got": src.right(220)})
	ds.queue_free()
	ds2.queue_free()
	await tree.process_frame
	out.append_array(await _small_window_cases(tree, catalog))
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	RealTestsBlock.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("real tests ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("real tests ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		RealTestsBlock.plant = p
		var got: Array = await cases(tree, catalog)
		RealTestsBlock.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("real tests ui: planted error '%s' is caught" % p, got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	for p in MODEL_PLANTS:
		RealTests.plant = p
		var got: Array = await cases(tree, catalog)
		RealTests.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("real tests ui: planted model error '%s' is caught" % p, got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
