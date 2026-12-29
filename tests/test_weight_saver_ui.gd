class_name TestWeightSaverUi
extends RefCounted
## Frame work item 15 on screen: the "Weight saver" block under the controls of the frame editor (WeightSaverBlock). The rows must be the
## backend's own figures (WeightSaver.suggest, called independently here); a Fail row is listed; preview draws and never writes;
## Apply writes pockets as one undo step that restores the document exactly; finding changes nothing; the grey list is shown;
## the block fits at 1280x800 and 1024x600 in the real room. Planted errors (WeightSaverBlock.plant) must each break a case.

const CASES := 20
const PLANTS := ["fail_hidden", "preview_writes", "apply_no_history", "grams_one_arm", "why_hidden", "target_ignored", "cramped", "target_change_ignored", "redo_broken", "verdict_no_frame", "no_room_hidden", "tube_offer"]  # verdict_no_kt is caught by the backend suite (the 8 mm rows fail by the frame)
const SIZES := [Vector2i(1280, 800), Vector2i(1024, 600)]


static func _json(doc: AirframeDocument) -> String:
	return JSON.stringify(doc.to_dictionary())


## A standalone workbench in the tree on `doc`, the block pointed at `build`.
static func _bench(tree: SceneTree, catalog: PartsCatalog, doc: AirframeDocument, build: Build) -> FrameWorkbench:
	var wb := FrameWorkbench.new(catalog)
	wb.open_in_desktop = false
	wb.set_anchors_preset(Control.PRESET_FULL_RECT)
	wb.build_source = func() -> Build: return build
	tree.root.add_child(wb)
	wb.reopen_from_design(doc, "")
	return wb


static func _row_text(r: Dictionary, label: String) -> String:
	for f in (r["table"] as FactTable).facts():
		if str(f["label"]) == label:
			return str(f["value"])
	return ""


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	var session := DesignSession.default_for_class("five_inch")
	var stock_doc := session.frame_document()
	var stock_build := session.build(catalog)
	PushCases.forget()
	var ws := _bench(tree, catalog, AirframeDocument.from_dictionary(stock_doc.to_dictionary()), stock_build)
	await tree.process_frame
	# 1a. 45 deg weave fix: the stock 5" arms lie at 45 deg to the weave (137.758 MPa, not 600), so no material sits under 30 % of
	# its limit for 3 mm: no rows, and the panel says why (the backend's why_none).
	ws.weight_saver.find_now()
	await tree.process_frame
	var st0 := ws.weight_saver._status.text
	out.append({"label": "stock 5\": no rows, and the panel says \"No cutout found: no material below 30 % of its limit in every push.\"",
		"ok": ws.weight_saver.rows.is_empty() and st0 == "No cutout found: no material below 30 % of its limit in every push.", "got": st0})
	ws.queue_free()
	await tree.process_frame
	# 45 deg weave fix: checks 1-5 moved from the stock 5" to the Quad I (arms along the 0/90 weave), which still offers slots.
	var plus := FrameLayouts.build("quad_plus", {})
	PushCases.forget()
	var wb := _bench(tree, catalog, plus, stock_build)
	await tree.process_frame
	var block := wb.weight_saver
	# 1. the Quad I: every backend row, and the one decided by the frame is a Fail with its reason in the row and the backend's figures
	block.find_now()
	await tree.process_frame
	var want := WeightSaver.suggest(wb.editor.document, mats, stock_build, WeightSaver.DEFAULT_THRESHOLD)
	var fi := -1
	for k in (want["suggestions"] as Array).size():
		if str(want["suggestions"][k]["worst_by"]) == "frame":
			fi = k
	var ok1 := block.rows.size() == 4 and (want["suggestions"] as Array).size() == 4 and fi >= 0
	var got1 := "rows %d, backend %d, frame row %d" % [block.rows.size(), (want["suggestions"] as Array).size(), fi]
	if ok1:
		var sg: Dictionary = want["suggestions"][fi]
		var r: Dictionary = block.rows[fi]
		var grams_ok := _row_text(r, "Weight saved") == "%.2f" % float(sg["grams"])
		# every row's grams, so a slot cut into several arms (count above 1) is checked too, not only the frame row's
		var multi := false
		for k in block.rows.size():
			grams_ok = grams_ok and _row_text(block.rows[k], "Weight saved") == "%.2f" % float(want["suggestions"][k]["grams"])
			multi = multi or int(want["suggestions"][k]["count"]) > 1
		grams_ok = grams_ok and multi
		var arm_ok := _row_text(r, "Cut arm, worst margin") == WeightSaverBlock.margin_pair(float(sg["arm_before"]), float(sg["arm_after"]))
		var fr_ok := _row_text(r, "Frame, worst margin") == WeightSaverBlock.margin_pair(float(sg["frame_before"]), float(sg["frame_after"]))
		var first_ok := _row_text(r, "First to break after") == str(sg["first_after"])
		var word := (r["verdict_label"] as Label).text
		# The Fail's reason is in the row, right under the verdict (not only in the footnote).
		var why_l := r["why_label"] as Label
		var why_ok := why_l.text == str(sg["verdict_why"]) and why_l.text.begins_with("frame already under 1x before this cut: ") and why_l.get_parent() == (r["verdict_label"] as Label).get_parent().get_parent()
		ok1 = str(sg["verdict"]) == WeightSaver.FAIL and word == WeightSaver.WORDS[WeightSaver.FAIL] and grams_ok and arm_ok and fr_ok and first_ok and why_ok
		got1 = "verdict %s/%s grams %s arm %s frame %s first %s why '%s'" % [sg["verdict"], word, grams_ok, arm_ok, fr_ok, first_ok, why_l.text]
	out.append({"label": "Quad I: every backend row; the frame-decided one a Fail with its reason in the row, the backend's grams, arm and frame margins and first break", "ok": ok1, "got": got1})
	# 1b. the Tests tab's target reaches the search (Look against Pass)
	block.target_source = func() -> float: return 2.5
	block.find_now()
	var tgt := float(block.result.get("target", NAN))
	block.target_source = Callable()
	block.find_now()
	out.append({"label": "the search is judged against the target margin the room hands in (2.5x here), else the default", "ok": tgt == 2.5 and float(block.result.get("target", NAN)) == FrameTestReport.DEFAULT_TARGET,
		"got": "%s then %s" % [tgt, block.result.get("target", NAN)]})
	# 2. finding changes nothing, and a stale list says so
	var before_json := _json(wb.editor.document)
	block.find_now()
	var unchanged := _json(wb.editor.document) == before_json
	out.append({"label": "finding cutouts does not change the document", "ok": unchanged and wb.editor.history.can_undo() == false, "got": str(unchanged)})
	# 3. preview draws, never writes
	var id := int(block.shown[0]["id"]) if not block.shown.is_empty() else 1
	block.set_preview(id)
	await tree.process_frame
	var drawn: bool = wb.editor.preview_cuts.size() >= 1
	var same := _json(wb.editor.document) == before_json and not wb.editor.history.can_undo()
	block.set_preview(0)
	out.append({"label": "preview draws the cut on the plan and leaves the document and its history untouched; clearing removes it",
		"ok": drawn and same and wb.editor.preview_cuts.is_empty(), "got": "drawn %s, same %s, cleared %s" % [drawn, same, wb.editor.preview_cuts.is_empty()]})
	# 4. apply then undo restores exactly, pockets named pick_pocket_*
	var applied := false
	var pockets := 0
	if not block.shown.is_empty():
		applied = wb.apply_weight_saver(block.shown[0])
		for p in wb.editor.document.plates:
			for n in FrameTools.hole_names(p):
				if str(n).begins_with("pick_pocket_"):
					pockets += 1
	var changed := _json(wb.editor.document) != before_json
	var stale_now := block.stale
	var applied_json := _json(wb.editor.document)
	var said := wb._status.text
	wb.undo_edit()
	var restored := _json(wb.editor.document) == before_json
	out.append({"label": "Apply adds pick_pocket_* pockets, marks the list stale, and Undo restores the document exactly",
		"ok": applied and pockets >= 1 and changed and stale_now and restored,
		"got": "applied %s pockets %d changed %s stale %s restored %s" % [applied, pockets, changed, stale_now, restored]})
	# 4b. Redo after the Undo gives back the applied cut exactly (and the list is stale again)
	var redone := wb.redo_edit()
	var redo_same := _json(wb.editor.document) == applied_json
	out.append({"label": "after Apply and Undo, Redo restores the cut exactly (the document equals the applied one) and the list is stale",
		"ok": applied and redone and redo_same and block.stale, "got": "redo %s same %s stale %s" % [redone, redo_same, block.stale]})
	wb.undo_edit()
	# 4c. the status after Apply names plates, never "every front left arm"
	# 45 deg weave fix: the Quad I front slot cuts 2 plates (front and back), not the stock 5"'s 4.
	var want_said := "Cut the same slot into 2 arm plates (the %s arm and the arms like it), saving %.2f g. Undo takes it back." % [str(block.shown[0]["arm"]) if not block.shown.is_empty() else "?", float(block.shown[0]["grams"]) if not block.shown.is_empty() else 0.0]
	out.append({"label": "the status after Apply: \"Cut the same slot into 2 arm plates (the <arm> arm and the arms like it), saving <g> g\", no \"every\"",
		"ok": said == want_said and not said.contains("every"), "got": said})
	# 5. the grey list is shown
	var greys := 0
	var body_grey := false
	for c in block._notes.get_children():
		if c is FactTable:
			for f in (c as FactTable).facts():
				if str(f["tag"]) == SourceTag.ABSENT or str(f["value"]) == "not calculable":
					greys += 1
					body_grey = body_grey or str(f["note"]) == WeightSaver.GREY_BODY
	out.append({"label": "the grey list is shown as not-calculable facts, the body-plate one among them",
		"ok": greys == (want["grey"] as Array).size() and greys >= 3 and body_grey, "got": "%d shown, %d backend" % [greys, (want["grey"] as Array).size()]})
	wb.queue_free()
	await tree.process_frame
	# 6. the generated quad at 0.3: a Fail row (arm under 1x after) and the others, all listed. 45 deg weave fix: the Quad I (arms
	# along the weave), whose last Fail row is the left tip slot, 0.91x to 0.91x; the quad X arms are now rated at 45 deg.
	var quad := FrameLayouts.build("quad_plus", {})
	PushCases.forget()
	var wq := _bench(tree, catalog, quad, stock_build)
	await tree.process_frame
	wq.weight_saver.set_threshold(0.3)
	wq.weight_saver.find_now()
	var wantq := WeightSaver.suggest(wq.editor.document, mats, stock_build, 0.3)
	var verdicts_ui: Array = wq.weight_saver.rows.map(func(r: Dictionary) -> String: return (r["verdict_label"] as Label).text)
	var verdicts_be: Array = (wantq["suggestions"] as Array).map(func(s: Dictionary) -> String: return str(WeightSaver.WORDS[s["verdict"]]))
	var has_fail := verdicts_ui.has(WeightSaver.WORDS[WeightSaver.FAIL])
	var arm_text := ""
	var arm_text_want := "?"
	var arm_nums := ""
	for s in wantq["suggestions"]:
		if str(s["verdict"]) == WeightSaver.FAIL:
			arm_nums = "%.2f/%.2f" % [float(s["arm_before"]), float(s["arm_after"])]
			arm_text_want = WeightSaverBlock.margin_pair(float(s["arm_before"]), float(s["arm_after"]))
	for r in wq.weight_saver.rows:
		if (r["verdict_label"] as Label).text == WeightSaver.WORDS[WeightSaver.FAIL]:
			arm_text = _row_text(r, "Cut arm, worst margin")
	out.append({"label": "generated quad at 0.3: every backend suggestion is a row, the Fail ones included (Quad I left tip slot 0.91x to 0.91x)",
		"ok": wq.weight_saver.rows.size() == (wantq["suggestions"] as Array).size() and verdicts_ui == verdicts_be and has_fail and arm_text == arm_text_want and arm_nums == "0.91/0.91",
		"got": "%s / %s, fail arm '%s'" % [verdicts_ui, verdicts_be, arm_text]})
	# 6b. item 15c: the 8 mm quad through the user's own path (the Arm width root and tip boxes on the controls), target 1.0x:
	# the slot rows over 4 g are Fail, never a Pass. 45 deg weave fix: on the Quad I the 23.3 mm front slot is Fail by its own
	# slot/Kt 0.471x (frame 0.638x after), not the quad X's frame 0.245x.
	wq.weight_saver.target_source = func() -> float: return 1.0
	(wq.controls._fields["arm_root_width_mm"] as SpinBox).value = 8.0
	(wq.controls._fields["arm_tip_width_mm"] as SpinBox).value = 8.0
	await tree.process_frame
	PushCases.forget()
	wq.weight_saver.find_now()
	var w8 := WeightSaver.suggest(wq.editor.document, mats, stock_build, 0.3, 1.0)
	var row8 := ""
	var be8 := ""
	for k in wq.weight_saver.rows.size():
		var sgk: Dictionary = wq.weight_saver.shown[k]
		if float(sgk["grams"]) > 4.0:
			row8 = (wq.weight_saver.rows[k]["verdict_label"] as Label).text + " / " + _row_text(wq.weight_saver.rows[k], "Frame, worst margin")
	for x in w8["suggestions"]:
		if float(x["grams"]) > 4.0:
			be8 = "%s %.4f %.4f %.1f" % [x["verdict"], x["frame_after"], x["arm_after_kt"], x["length_mm"]]
	# (the drawn root reads back 8 mm; the tip reads back the motor pad's width, 32 mm, so only the root is read back)
	var p8 := FrameLayouts.params_of(wq.editor.document)
	var drawn8 := absf(float(p8.get("arm_root_width_mm", 0.0)) - 8.0) < 0.01
	out.append({"label": "8 mm arms set in the controls, target 1.0x: the Quad I's 23.3 mm slot rows are Fail (slot/Kt about 0.47x), the backend's own verdict",
		"ok": drawn8 and row8.begins_with(WeightSaver.WORDS[WeightSaver.FAIL]) and be8.begins_with(WeightSaver.FAIL), "got": "drawn %s (%s/%s) row '%s' backend '%s'" % [drawn8, p8.get("arm_root_width_mm"), p8.get("arm_tip_width_mm"), row8, be8]})
	# 6c. the target moves after the search: the rows are judged again (not left on the old target), with no new search
	var searched := wq.weight_saver.result
	wq.weight_saver.target_source = func() -> float: return 6.0
	wq.weight_saver.note_document_changed()
	var again := WeightSaver.suggest(wq.editor.document, mats, stock_build, 0.3, 6.0)
	var whys_ui: Array = wq.weight_saver.rows.map(func(r: Dictionary) -> String: return (r["why_label"] as Label).text)
	var whys_be: Array = (again["suggestions"] as Array).map(func(x: Dictionary) -> String: return str(x["verdict_why"]))
	out.append({"label": "changing the target after a search re-judges every row against it (6.0x here: the backend's reasons at 6.0x), same search",
		"ok": float(wq.weight_saver.result.get("target", NAN)) == 6.0 and wq.weight_saver.result == searched and whys_ui == whys_be and not wq.weight_saver.stale,
		"got": "target %s, %s vs %s" % [wq.weight_saver.result.get("target"), whys_ui, whys_be]})
	wq.queue_free()
	await tree.process_frame
	# 6d. keep-outs that block every slot: the status says which ("no room: blocked by the stack mount")
	# 45 deg weave fix: on the Quad I (the quad X keeps only a sliver).
	var ko := FrameLayouts.build("quad_plus", {})
	var rko0 := WeightSaver.suggest(ko, mats, stock_build, 0.3)
	for x in rko0["suggestions"]:
		for k in (x["plates"] as Array).size():
			TestWeightSaver._add_stack_across(ko, int(x["plates"][k]), x["cuts"][k], float(x["width_mm"]))
	PushCases.forget()
	var wk := _bench(tree, catalog, ko, stock_build)
	await tree.process_frame
	wk.weight_saver.set_threshold(0.3)
	wk.weight_saver.find_now()
	var st := wk.weight_saver._status.text
	out.append({"label": "keep-outs on every slot: no rows, and the status says \"no room: blocked by the stack mount\"",
		"ok": wk.weight_saver.rows.is_empty() and st.begins_with("No cutout found.") and st.contains("no room: blocked by the stack mount"), "got": st})
	wk.queue_free()
	await tree.process_frame
	# 6e. a re-judge the builder can SEE: a frame whose row sits above 1x, so the Tests tab's target decides Pass or Look
	out.append(await _target_flips_a_row(tree, catalog))
	# 6f. the frame actually edited: tube builds get the tube line and no plate cut; a plate build still gets its rows
	for c in [["heavy_lift_x4", "heavy_lift_frame_x4_1200_tube", true], ["heavy_lift_x8", "heavy_lift_frame_x8_1200_tube", true], ["cinelifter", "", false], ["five_inch", "", false]]:
		out.append(await _tube_or_plate(tree, catalog, str(c[0]), str(c[1]), bool(c[2])))
	# 7-8. fits at both sizes in the real room
	for sz in SIZES:
		out.append(await _fit(tree, sz, catalog))
	return out


## The 3.5" room with a stiffer generated quad (16 mm arms, 3 mm plates, 10 mm standoffs, made by a chip click and typed boxes): one slot row's worst margin is about
## 1.3x, between targets 1.0x and 1.5x. The target is typed into the Tests tab's own field (no `target_source` stand-in), and
## that row's verdict on screen goes Pass -> Look -> Pass with no new search.
static func _target_flips_a_row(tree: SceneTree, catalog: PartsCatalog) -> Dictionary:
	# A real window size, so the click lands on the chip (the headless root is 64 px square).
	var saved_size := tree.root.size
	tree.root.size = Vector2i(1280, 720)
	var ds := DesignSpace.new(DesignSession.default_for_class("sub250_35"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("tests")
	await tree.process_frame
	var tests := ds.part_sheet.tab("tests") as FrameTestsTab
	tests.set_target(1.0)
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	# The stiff quad is made the way a builder makes it: a click on the Quad I chip, then each number typed into its box. 45 deg
	# weave fix: the Quad I (arms along the 0/90 weave), since the quad X arms are now rated at 45 deg and offer no slot.
	var wb := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench
	var chip: Button = null
	for b in wb.shelf.find_children("*", "Button", true, false):
		if (b as Button).get_meta("layout_id", "") == "quad_plus":
			chip = b
	var made := false
	if chip != null and chip.is_visible_in_tree():
		var at := chip.get_global_rect().get_center()
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = at
			click.global_position = at
			tree.root.push_input(click)
		await tree.process_frame
		var typed := {"standoff_len_mm": 15.0, "arm_thickness_mm": 5.0, "plate_thickness_mm": 3.0, "arm_root_width_mm": 16.0,
			"arm_tip_width_mm": 16.0, "standoff_od_mm": 10.0}
		for key in typed:
			var box := wb.controls.field_box(key)
			if box != null and box.is_visible_in_tree():
				await TestFrameEditsUi._type_keys(tree, box, float(typed[key]), true)
		var p := FrameLayouts.params_of(wb.editor.document) if FrameLayouts.layout_id_of(wb.editor.document) == "quad_plus" else {}
		made = not p.is_empty()
		for key in typed:
			made = made and float(p.get(key, NAN)) == float(typed[key])
	var block := wb.weight_saver
	PushCases.forget()
	block.set_threshold(0.5)
	block.find_now()
	await tree.process_frame
	var pick := -1
	for k in block.shown.size():
		var w := float((block.shown[k] as Dictionary).get("worst_after", NAN))
		if w > 1.0 and w < 1.5:
			pick = k
	var worsts: Array = block.shown.map(func(x: Dictionary) -> String: return "%.3f" % float(x.get("worst_after", NAN)))
	var seen: Array = []
	for t in [1.0, 1.5, 1.0]:
		ds.part_sheet.show_tab("tests")
		await tree.process_frame
		tests.set_target(t)
		ds.part_sheet.show_tab("shape")
		await tree.process_frame
		seen.append((block.rows[pick]["verdict_label"] as Label).text if pick >= 0 and pick < block.rows.size() else "?")
	var want := [WeightSaver.WORDS[WeightSaver.PASS], WeightSaver.WORDS[WeightSaver.LOOK], WeightSaver.WORDS[WeightSaver.PASS]]
	var stale := block.stale
	ds.queue_free()
	await tree.process_frame
	tree.root.size = saved_size
	return {"label": "3.5\" room, stiffer quad: a row at about 1.3x reads Pass at target 1.0x, Look at 1.5x, Pass again, typed in the Tests tab",
		"ok": made and seen == want and not stale, "got": "made through the controls %s, row %d, seen %s, worst after %s" % [made, pick, seen, worsts]}


static func _tube_or_plate(tree: SceneTree, catalog: PartsCatalog, class_id: String, frame_id: String, tube: bool) -> Dictionary:
	var ds := DesignSpace.new(DesignSession.default_for_class(class_id), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	if frame_id != "":
		ds.session.set_part("frame", frame_id)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var block := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.weight_saver
	if not tube and class_id == "five_inch":
		# 45 deg weave fix: the stock 5" drawing offers no slot (arms at 45 deg to the weave), so the plate frame here is the
		# Quad I chosen on its canvas (arms along the weave).
		(ds.part_sheet.tab("shape") as FrameShapeTab).workbench._on_layout_chosen("quad_plus")
		await tree.process_frame
	PushCases.forget()
	block.find_now()
	await tree.process_frame
	var tube_line := false
	for c in block._notes.get_children():
		if c is FactTable:
			for f in (c as FactTable).facts():
				tube_line = tube_line or str(f["note"]) == WeightSaver.GREY_TUBE
	var copy_line := false
	for c in block._notes.get_children():
		if c is FactTable:
			for f in (c as FactTable).facts():
				copy_line = copy_line or str(f["note"]) == WeightSaverBlock.GREY_COPY
	var no_cut := block.shown.is_empty() and block.rows.is_empty()
	var ok := false
	if tube:
		ok = no_cut and tube_line and block._status.text.contains("tube arms")
	elif class_id == "cinelifter":
		# No tube arms and no drawing: the canvas is a catalogue copy, so no cut, the copy line, and no tube line.
		ok = no_cut and copy_line and not tube_line
	else:
		ok = not block.shown.is_empty() and not tube_line and not copy_line
	var got := "%d rows, tube line %s, status '%s'" % [block.rows.size(), tube_line, block._status.text]
	ds.queue_free()
	await tree.process_frame
	return {"label": ("%s%s: no plate cut on the drawn copy, the grey tube line is shown" if tube else ("%s%s: no cut on the catalogue copy, the grey copy line is shown" if class_id == "cinelifter" else "%s%s: a plate frame still gets its rows, no tube line")) % [class_id, (" + " + frame_id) if frame_id != "" else ""],
		"ok": ok, "got": got}


static func _fit(tree: SceneTree, sz: Vector2i, catalog: PartsCatalog) -> Dictionary:
	var saved := tree.root.size
	tree.root.size = sz
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var wb: FrameWorkbench = (ds.part_sheet.tab("shape") as FrameShapeTab).workbench
	var block := wb.weight_saver
	# 45 deg weave fix: the stock 5" offers no slot, so the block is fitted with the Quad I's rows (chosen on the canvas).
	wb._on_layout_chosen("quad_plus")
	await tree.process_frame
	PushCases.forget()
	block.find_now()
	await tree.process_frame
	await tree.process_frame
	var view := tree.root.get_visible_rect()
	var scroll := wb.weight_saver_scroll
	var col := scroll.get_global_rect().intersection(view)
	var bad: Array = []
	if col.size.y < 100.0:
		bad.append("block column only %s tall" % col.size.y)
	if wb.controls.get_global_rect().intersects(scroll.get_global_rect(), false):
		bad.append("block overlaps the controls")
	var sr := scroll.get_global_rect()
	if sr.position.x < view.position.x - 0.5 or sr.end.x > view.end.x + 0.5:
		bad.append("block column %s leaves the window %s sideways" % [sr, view])
	var content_w := block.get_combined_minimum_size().x
	if content_w > scroll.size.x + 0.5:
		bad.append("content %s wider than column %s" % [content_w, scroll.size.x])
	for r in block.rows:
		var rr := (r["card"] as Control).get_global_rect()
		if rr.end.x > scroll.get_global_rect().end.x + 0.5:
			bad.append("row %s past the column" % rr)
	# Fit: the control line and status take under 30% of the column, and the first row's verdict and its reason show without scrolling.
	if block.rows.size() >= 1:
		var top := (block.rows[0]["card"] as Control).get_global_rect().position.y - sr.position.y
		if top > 0.3 * sr.size.y:
			bad.append("the list starts %.0f px down a %.0f px column" % [top, sr.size.y])
		for key in ["verdict_label", "why_label"]:
			var lr := (block.rows[0][key] as Control).get_global_rect()
			if not sr.encloses(lr) or not view.encloses(lr):
				bad.append("%s %s not in the column %s" % [key, lr, sr])
	if (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.weight_saver.target_source.is_valid() == false or not is_equal_approx(block.target_margin(), ds.session.target_margin()):
		bad.append("the Tests tab's target does not reach the block")
	# The Tests tab's own field: setting 3.0 there re-judges the block's rows (seen on coming back to the Shape tab).
	ds.part_sheet.show_tab("tests")
	await tree.process_frame
	(ds.part_sheet.tab("tests") as FrameTestsTab).set_target(3.0)
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	if float(block.result.get("target", NAN)) != 3.0 or block.stale:
		bad.append("the Tests tab's target 3.0 did not re-judge the rows (target %s, stale %s)" % [block.result.get("target"), block.stale])
	var shown := block.is_visible_in_tree() and block.rows.size() >= 1 and (block.rows[0]["table"] as FactTable).facts().size() >= 5
	ds.queue_free()
	await tree.process_frame
	tree.root.size = saved
	return {"label": "%dx%d: the weight saver block shows in the Shape tab beside the controls, rows inside the column, no overlap" % [sz.x, sz.y],
		"ok": shown and bad.is_empty(), "got": "shown %s; %s" % [shown, "; ".join(PackedStringArray(bad))]}


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	WeightSaverBlock.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("weight saver ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("weight saver ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		# The backend's and the history's own planted errors are set on their classes; the rest on the block.
		if p in ["verdict_no_frame", "no_room_hidden"]:
			WeightSaver.plant = p
		elif p == "redo_broken":
			FrameHistory.plant = p
		else:
			WeightSaverBlock.plant = p
		var got: Array = await cases(tree, catalog)
		WeightSaverBlock.plant = ""
		WeightSaver.plant = ""
		FrameHistory.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("weight saver ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
