class_name TestWeightRulesUi
extends RefCounted
## Frame item 22 on screen (the frame sheet's Rules tab, and the file bar's note): the saved jurisdiction, the stock 5"'s take-off
## mass and class with the grams over and to go, the requirements with their pages, the dated page list, and the note when an edit
## crosses a line (the 3" cinewhoop given the 8 g camera; a 249 g build made 251 g). Figures are WeightRules' (tests/test_weight_rules.gd
## hand-checks them). One case per claim; planted errors must each break one; the count is asserted.

const CASES := 12
const PLANTS := ["note_not_shown", "toast_not_shown", "date_hidden", "pick_not_saved"]
const SETTINGS := "user://test_weight_rules_ui_settings.json"


static func _open(tree: SceneTree, ds: DesignSpace) -> FrameRulesTab:
	ds.open_part_sheet("frame", "rules")
	ds.part_sheet.show_tab("rules")
	for i in 3:
		await tree.process_frame
	return ds.part_sheet.tab("rules") as FrameRulesTab


static func _space(tree: SceneTree, catalog: PartsCatalog, cls: String, win := Vector2(1280, 800)) -> DesignSpace:
	var d := DesignSpace.new(DesignSession.default_for_class(cls), catalog)
	d.size = win
	tree.root.add_child(d)
	await tree.process_frame
	return d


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


static func _note(tab: FrameRulesTab) -> String:
	for c in tab.note_box.get_children():
		if c is Notice:
			return (c as Notice).summary
	return ""


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	WeightRules.save_jurisdiction("IN")
	var ds: DesignSpace = await _space(tree, catalog, "five_inch")
	var tab: FrameRulesTab = await _open(tree, ds)
	var labels: Array = PartSheetTabs.for_category("frame").map(func(t: Dictionary) -> String: return str(t["label"]))
	out.append({"label": "the frame sheet has a Rules tab, after Build", "ok": tab != null and labels.find("Rules") == labels.find("Build") + 1, "got": str(labels)})
	out.append({"label": "India is the saved choice and the picker shows it", "ok": tab.jurisdiction() == "IN" and tab.pick.get_item_text(tab.pick.selected) == "India (DGCA)", "got": tab.pick.get_item_text(tab.pick.selected)})
	out.append({"label": "stock 5\": take-off mass 507.5 g with the frame's 110.0 g said apart; Micro; 1492.5 g to go to 2 kg; 257.5 g over 250 g",
		"ok": tab.mass_label.text.begins_with("Take-off mass 507.5 g") and tab.mass_label.text.contains("frame alone is 110.0 g") and tab.class_label.text == "Micro" and tab.next_label.text.begins_with("1492.5 g to go") and tab.over_label.text == "257.5 g over 250 g.",
		"got": "%s | %s | %s" % [tab.class_label.text, tab.next_label.text, tab.over_label.text]})
	var needs_ok: bool = tab.needs_box.get_children().filter(func(c: Node) -> bool: return c is Notice).size() == (tab.shown["class"]["needs"] as Array).size()
	var in_mark := tab.marking_box.get_child(0) is Label and (tab.marking_box.get_child(0) as Label).text.begins_with("Not checked")
	out.append({"label": "one row per requirement, each with Why; India's marking rule is grey 'Not checked'", "ok": needs_ok and in_mark and tab.grey_box.get_child_count() == 3, "got": "%s %s" % [needs_ok, in_mark]})
	var dates_ok: bool = tab.source_rows.size() == WeightRules.sources("IN").size()
	for r in tab.source_rows:
		dates_ok = dates_ok and (r["date_label"] as Label).text.begins_with("Opened 2026-12-25") and str(r["url"]).begins_with("http") and (r["link"] as Button).text == "Open page"
	out.append({"label": "every page is listed with the date it was opened and a link", "ok": dates_ok, "got": str(tab.source_rows.map(func(r: Dictionary) -> String: return (r["date_label"] as Label).text.left(30)))})
	# Synthetic pick: the OptionButton's own signal, as a click on an item sends it.
	tab.pick.select(WeightRules.ORDER.find("UK"))
	tab.pick.item_selected.emit(tab.pick.selected)
	var saved := WeightRules.saved_jurisdiction()
	out.append({"label": "picking the UK saves it, and the class reads '250 g to under 25 kg' with the Operator ID label rule", "ok": saved == "UK" and tab.class_label.text == "250 g to under 25 kg" and (tab.marking_box.get_child(0) as Notice).summary.begins_with("Operator ID on every drone"), "got": saved + " " + tab.class_label.text})
	var reopened: DesignSpace = await _space(tree, catalog, "five_inch")
	var tab2: FrameRulesTab = await _open(tree, reopened)
	out.append({"label": "a fresh Design Space opens on the saved UK", "ok": tab2.jurisdiction() == "UK", "got": tab2.jurisdiction()})
	tab2.choose("US")
	out.append({"label": "US: 'Over 0.55 lb, under 55 lb', 258.0 g over 0.55 lb (249.48 g)", "ok": tab2.class_label.text == "Over 0.55 lb, under 55 lb" and tab2.over_label.text == "258.0 g over 0.55 lb (249.48 g).", "got": tab2.over_label.text})
	reopened.queue_free()
	ds.queue_free()
	WeightRules.save_jurisdiction("IN")
	# The cinewhoop crossing: 246.78 g with the 3 g camera, the 8 g one fitted makes 251.78 g.
	var cw: DesignSpace = await _space(tree, catalog, "cinewhoop_3")
	var ctab: FrameRulesTab = await _open(tree, cw)
	var before_note := _note(ctab)
	cw.session.set_part("camera", "cam_micro_analog")
	await tree.process_frame
	var after_note := _note(ctab)
	out.append({"label": "3\" cinewhoop: no note at first; fitting the 8 g camera (246.8 g -> 251.8 g) shows 'now Micro' on the Rules tab", "ok": before_note == "" and after_note.contains("246.8 g -> 251.8 g") and after_note.contains("now Micro"), "got": after_note.left(90)})
	var toast := cw.file_bar.toast if cw.file_bar != null else null
	out.append({"label": "the same edit puts a one-line note on the file bar: 'now Micro at 251.8 g'", "ok": toast != null and toast.visible and toast.message.contains("now Micro at 251.8 g"), "got": toast.message if toast != null else "no file bar"})
	cw.queue_free()
	var sub: DesignSpace = await _space(tree, catalog, "sub250_35")
	var stab: FrameRulesTab = await _open(tree, sub)
	var base := float(stab.shown["take_off"]["mass_g"])
	var kind := str((PayloadPart.kinds()[0] as Dictionary)["part_id"])
	sub.session.set_payload({"kind": kind, "mass_g": 248.0 - base})
	sub.session.set_payload({"kind": kind, "mass_g": 249.0 - base})
	var quiet := _note(stab)
	sub.session.set_payload({"kind": kind, "mass_g": 251.0 - base})
	var loud := _note(stab)
	out.append({"label": "248 g -> 249 g: no note; 249 g -> 251 g: 'now Micro'", "ok": quiet == "" and loud.contains("249.0 g -> 251.0 g") and loud.contains("now Micro"), "got": "[%s] [%s]" % [quiet.left(30), loud.left(60)]})
	sub.queue_free()
	await tree.process_frame
	var fit_bad: Array = []
	for win in [Vector2(1280, 800), Vector2(1024, 600)]:
		var d: DesignSpace = await _space(tree, catalog, "cinewhoop_3", win)
		var ft: FrameRulesTab = await _open(tree, d)
		d.session.set_part("camera", "cam_micro_analog")
		for i in 3:
			await tree.process_frame
		for m in _visible_overrun(ft, win.x + 0.5) + _visible_overrun(d.file_bar, win.x + 0.5):
			fit_bad.append("%d: %s" % [win.x, m])
		d.queue_free()
		await tree.process_frame
	out.append({"label": "at 1280x800 and 1024x600 nothing in the Rules tab or the note runs past the window", "ok": fit_bad.is_empty(), "got": "; ".join(PackedStringArray(fit_bad.slice(0, 4)))})
	await tree.process_frame
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	WeightRules.settings_path = SETTINGS
	FrameRulesTab.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("weight rules ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("weight rules ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		FrameRulesTab.plant = p
		var got: Array = await cases(tree, catalog)
		FrameRulesTab.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("weight rules ui: planted error '%s' is caught" % p, got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	WeightRules.settings_path = AppSettings.SAVE_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	return results
