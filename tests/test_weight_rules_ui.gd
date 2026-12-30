class_name TestWeightRulesUi
extends RefCounted
## Frame item 22 on screen (the frame sheet's Rules tab, and the file bar's note): the saved jurisdiction, the stock 5"'s take-off
## mass and class with the grams over and to go, the requirements with their pages, the dated page list, and the note when an edit
## crosses a line (the 3.5" sub-250 given the 8 g camera; a 249 g build made 251 g). Figures are WeightRules' (tests/test_weight_rules.gd
## hand-checks them). One case per claim; planted errors must each break one; the count is asserted.

const CASES := 14
const PLANTS := ["note_not_shown", "toast_not_shown", "date_hidden", "pick_not_saved", "popup_order", "small_text"]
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


static func _press(tree: SceneTree, at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	tree.root.push_input(mv)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		tree.root.push_input(e)
		await tree.process_frame


## A REAL pick: a press on the picker where it is drawn, then a press on the row whose text is the jurisdiction's name (PopupMenu
## gives no row rect, so rows share its height inside the panel's margins). Returns what the popup showed, for the failure text.
static func _real_pick(tree: SceneTree, tab: FrameRulesTab, id: String) -> String:
	var n: Node = tab.pick.get_parent()
	while n != null:
		if n is ScrollContainer:
			(n as ScrollContainer).ensure_control_visible(tab.pick)
		n = n.get_parent()
	for i in 3:
		await tree.process_frame
	await _press(tree, tree.root.get_final_transform() * (tab.pick.get_global_transform_with_canvas() * (tab.pick.size * 0.5)))
	await tree.process_frame
	var pop := tab.pick.get_popup()
	if not pop.visible:
		return "popup did not open"
	var row := -1
	for i in pop.item_count:
		if pop.get_item_text(i) == WeightRules.name_of(id):
			row = i
	var panel := pop.get_theme_stylebox("panel")
	var top := panel.get_margin(SIDE_TOP) if panel != null else 0.0
	var row_h := (pop.size.y - top - (panel.get_margin(SIDE_BOTTOM) if panel != null else 0.0)) / maxf(1.0, pop.item_count)
	await _press(tree, tree.root.get_final_transform() * (Vector2(pop.position) + Vector2(pop.size.x * 0.5, top + (row + 0.5) * row_h)))
	await tree.process_frame
	return "row %d of %d" % [row, pop.item_count]


## Every Label in the tab that is reading text (not a Notice's one-glyph mark) and the size it draws at.
static func _small_labels(root: Node, least: int) -> Array:
	var bad: Array = []
	var marks: Array = Notice.MARKS.values()
	var stack: Array = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
			if c is Label and (c as Label).is_visible_in_tree() and not marks.has((c as Label).text):
				var fs := (c as Label).get_theme_font_size("font_size")
				if fs < least:
					bad.append("%s %d" % [(c as Label).text.left(24), fs])
	return bad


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
	var in_srcs: Array = WeightRules.sources("IN")
	for i in tab.source_rows.size():
		var r: Dictionary = tab.source_rows[i]
		dates_ok = dates_ok and i < in_srcs.size() and (r["date_label"] as Label).text.begins_with("Opened " + str(in_srcs[i]["opened"])) and str(r["url"]).begins_with("http") and (r["link"] as Button).text == "Open page"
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
	# The camera-swap crossing: the 3.5" sub-250 is 245.90 g with the 3 g camera, the 8 g one fitted makes 250.90 g. It was the 3" cinewhoop
	# until 2026-12-30, whose stock build is now 250.78 g (the 4S 650 pack at 82 g), already over the line.
	var cw: DesignSpace = await _space(tree, catalog, "sub250_35")
	var ctab: FrameRulesTab = await _open(tree, cw)
	var before_note := _note(ctab)
	cw.session.set_part("camera", "cam_micro_analog")
	await tree.process_frame
	var after_note := _note(ctab)
	out.append({"label": "3.5\" sub-250: no note at first; fitting the 8 g camera (245.9 g -> 250.9 g) shows 'now Micro' on the Rules tab", "ok": before_note == "" and after_note.contains("245.9 g -> 250.9 g") and after_note.contains("now Micro"), "got": after_note.left(90)})
	var toast := cw.file_bar.toast if cw.file_bar != null else null
	out.append({"label": "the same edit puts a one-line note on the file bar: 'now Micro at 250.9 g'", "ok": toast != null and toast.visible and toast.message.contains("now Micro at 250.9 g"), "got": toast.message if toast != null else "no file bar"})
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
		var d: DesignSpace = await _space(tree, catalog, "sub250_35", win)
		var ft: FrameRulesTab = await _open(tree, d)
		d.session.set_part("camera", "cam_micro_analog")
		for i in 3:
			await tree.process_frame
		for m in _visible_overrun(ft, win.x + 0.5) + _visible_overrun(d.file_bar, win.x + 0.5):
			fit_bad.append("%d: %s" % [win.x, m])
		d.queue_free()
		await tree.process_frame
	out.append({"label": "at 1280x800 and 1024x600 nothing in the Rules tab or the note runs past the window", "ok": fit_bad.is_empty(), "got": "; ".join(PackedStringArray(fit_bad.slice(0, 4)))})
	# Real clicks: each of the four picked from the popup at 1280x800 (scale 1) and 1024x600 (content scale 0.8), then a fresh
	# Design Space reads the saved choice back.
	var old_scale := tree.root.content_scale_factor
	var pick_bad: Array = []
	var small_bad: Array = []
	for size in [[Vector2(1280, 800), 1.0], [Vector2(1024, 600), 0.8]]:
		tree.root.content_scale_factor = old_scale * float(size[1])
		for id in WeightRules.ORDER:
			WeightRules.save_jurisdiction("US" if id == "IN" else "IN")
			var pd: DesignSpace = await _space(tree, catalog, "five_inch", size[0])
			var pt: FrameRulesTab = await _open(tree, pd)
			var how := await _real_pick(tree, pt, id)
			var saved_id := WeightRules.saved_jurisdiction()
			small_bad.append_array(_small_labels(pt, LothalTheme.FONT_SIZE_BODY).map(func(m: String) -> String: return "%s %s: %s" % [id, size[1], m]))
			pd.queue_free()
			await tree.process_frame
			var rd: DesignSpace = await _space(tree, catalog, "five_inch", size[0])
			var rt: FrameRulesTab = await _open(tree, rd)
			if saved_id != id or rt.jurisdiction() != id or rt.pick.get_item_text(rt.pick.selected) != WeightRules.name_of(id):
				pick_bad.append("%dx%d %s: saved %s, reopened %s (%s)" % [size[0].x, size[0].y, id, saved_id, rt.jurisdiction(), how])
			rd.queue_free()
			await tree.process_frame
	tree.root.content_scale_factor = old_scale
	WeightRules.save_jurisdiction("IN")
	out.append({"label": "real clicks pick India, US, EU and UK from the popup at 1280x800 and 1024x600 (0.8); each is the choice after reopen", "ok": pick_bad.is_empty(), "got": "; ".join(PackedStringArray(pick_bad.slice(0, 4)))})
	out.append({"label": "every reading line in the Rules tab, grey and page dates included, is at least body size (%d)" % LothalTheme.FONT_SIZE_BODY, "ok": small_bad.is_empty(), "got": "; ".join(PackedStringArray(small_bad.slice(0, 3)))})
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
