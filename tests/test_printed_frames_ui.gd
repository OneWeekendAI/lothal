class_name TestPrintedFramesUi
extends RefCounted
## Frame item 19, the screen: a printed frame (PLA Basic) and a moulded frame (PA6-GF30) through the real Part sheet in the tree.
## Every frame tab shows each not-calculated item (from PrintedFrame.of) as a grey row with its reason; the Cut tab says nothing is
## cut and shows no cutting files, cutter or weave; a printed arm's strength shows its direction; the orientation and infill
## controls save on the drawing. A carbon frame shows no block at all. Planted screen errors must each turn a case red.

const PLANTS := ["block:grey_missing", "cut:cut_files_for_printed", "block:orientation_not_saved", "block:no_direction", "block:build_covers_missing", "block:build_grey_missing", "pf:grey_missing", "pf:basis_missing", "pf:moisture_grey_missing", "pf:annealed_grey_missing", "block:labels_old", "block:orient_note_missing", "block:arm_row_missing", "pf:arm_dir_folded"]
const PLA := "pla_bambu_basic"
const GF := "glass_filled_nylon"
const TABS := ["numbers", "arms", "hardware", "layout", "tests", "vibration", "cut"]
const CASES := 83


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _texts(node: Node, out: Array[String]) -> void:
	if node is Label and (node as Control).is_visible_in_tree():
		out.append((node as Label).text)
	elif node is Button and (node as Control).is_visible_in_tree():
		out.append((node as Button).text)
	for c in node.get_children():
		_texts(c, out)


static func _text_of(node: Node) -> String:
	var a: Array[String] = []
	_texts(node, a)
	return "\n".join(a)


static func _set_material(ds: DesignSpace, mid: String) -> bool:
	var dict: Dictionary = ds.session.frame_document().to_dictionary()
	dict["material_id"] = mid
	for p in dict["plates"]:
		(p as Dictionary).erase("material_id")
	return ds.session.adopt_frame_document(dict, true, "material")


static func _open(tree: SceneTree, catalog: PartsCatalog, mid: String) -> DesignSpace:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	if mid != "":
		_set_material(ds, mid)
	ds.open_part_sheet("frame", "sheet")
	return ds


static func _show(tree: SceneTree, ds: DesignSpace, id: String) -> Node:
	ds.part_sheet.show_tab(id)
	await tree.process_frame
	await tree.process_frame
	return ds.part_sheet._built.get(id)


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	for i in 2:
		tree.root.size = Vector2i(1280, 800)
		await tree.process_frame
	var mats := AirframePanel.materials()
	for pair in [["printed", PLA], ["moulded", GF], ["unknown", "mystery_alloy"]]:
		var kind: String = pair[0]
		var ds := _open(tree, catalog, pair[1])
		var doc: AirframeDocument = ds.session.frame_document()
		var info := PrintedFrame.of(doc, mats)
		out.append(_r("%s: the frame reads as %s with grey items to show" % [kind, kind], doc.material_id == pair[1] and str(info["process"]) == kind and not (info["not_calculated"] as Array).is_empty(), str(info["process"])))
		for id in TABS:
			var tab := await _show(tree, ds, id)
			if tab == null:
				out.append(_r("%s: the %s tab builds" % [kind, id], false, "null"))
				continue
			var text := _text_of(tab)
			var missing: Array = []
			for item in info["not_calculated"]:
				if not (text.contains(str(item["figure"])) and text.contains(Tpl.user_text(str(item["reason"])).left(60))):
					missing.append(str(item["figure"]))
			out.append(_r("%s: the %s tab shows every grey item with its reason" % [kind, id], missing.is_empty(), "missing " + str(missing)))
			# Item 19b: named on its own, not read from the same list the tab drew (a grey dropped from that list hid from the check above).
			if kind != "unknown":
				out.append(_r("%s: the %s tab greys %s by name" % [kind, id, PrintedFrame.FIG_FATIGUE], text.contains(PrintedFrame.FIG_FATIGUE), ""))
			if kind == "moulded":
				var note_ok := true
				for n in info["notes"]:
					note_ok = note_ok and text.contains(str(n).left(60))
				out.append(_r("moulded: the %s tab carries the weld-line caveat" % id, note_ok and not (info["notes"] as Array).is_empty(), ""))
		# The Build tab: what the guide covers, and every item it does not cover (torque into inserts or printed threads) greyed.
		var build := await _show(tree, ds, "build")
		var btext := _text_of(build) if build != null else ""
		out.append(_r("%s: the Build tab says what the guide covers" % kind, build != null and btext.contains(PrintedFrame.build_covers(str(info["process"])).left(60)), btext.left(120)))
		var bmiss: Array = []
		for item in PrintedFrame.build_not_covered(str(info["process"])) + (info["not_calculated"] as Array):
			if not (btext.contains(str(item["figure"]) + "") and btext.contains(Tpl.user_text(str(item["reason"])).left(60))):
				bmiss.append(str(item["figure"]))
		out.append(_r("%s: the Build tab greys each thing the guide does not cover, with its reason" % kind, build != null and bmiss.is_empty() and (build as FrameBuildTab).printed_block.visible, "missing " + str(bmiss)))
		var cut := ds.part_sheet._built.get("cut") as FrameCutTab
		await _show(tree, ds, "cut")
		var ctext := _text_of(cut)
		out.append(_r("%s: the Cut tab says nothing is cut and shows no cutter, weave or files" % kind,
			ctext.contains(str(info["cut_text"]).left(50)) and not ctext.contains("weave") and not ctext.contains("Cutter") and not cut.cut_page.visible
			and not cut.export_buttons["svg"].is_visible_in_tree() and cut.export_file("svg") == "", ctext.left(120)))
		# The weight saver, on the Shape tab.
		var shape := await _show(tree, ds, "shape")
		var ws := (shape as FrameShapeTab).workbench.weight_saver if shape != null else null
		if ws != null:
			ws.note_document_changed()
			var wtext := _text_of(ws.printed_block)
			var wmiss: Array = []
			for item in info["not_calculated"]:
				if not wtext.contains(str(item["figure"])):
					wmiss.append(str(item["figure"]))
			out.append(_r("%s: the weight saver shows every grey item" % kind, wmiss.is_empty() and ws.printed_block.visible, "missing " + str(wmiss)))
		else:
			out.append(_r("%s: the weight saver is reachable" % kind, false, "no shape tab"))
		if kind == "printed":
			var arms := await _show(tree, ds, "arms") as FrameFiguresTab
			var block := arms.printed_block
			out.append(_r("printed: the Arms tab has an orientation picker per plate and an infill field, flat by default",
				block.orientation_pickers.size() == doc.plates.size() and block.infill_spin != null and block.orientation_pickers[0].selected == 0 and is_equal_approx(block.infill_spin.value, 100.0), block.orientation_pickers.size()))
			var map_block := (arms.panels["arms"] as ArmsDetails).push_view().map_block
			await tree.process_frame
			out.append(_r("printed: the Arms tab says bending is rated on the flexural bar", _text_of(arms).contains("rated on the maker's flexural strength (ISO 178"), ""))
			out.append(_r("printed: the strength map says X-Y, along the layers for a flat arm", map_block.print_note_text().contains("X-Y, along the layers"), "%s | known %s %s arms %d vis %s" % [map_block.print_note_text(), map_block._map.get("known"), map_block._map.get("reason", ""), map_block._arms.size(), map_block.is_visible_in_tree()]))
			# Item 19d: the choices say what touches the bed; each arm says its direction; a flat X reads X-Y on every arm.
			var labels: Array = []
			for i in block.orientation_pickers[0].item_count:
				labels.append(block.orientation_pickers[0].get_item_text(i))
			out.append(_r("printed 19d: the picker says what touches the bed", labels == ["Flat (face on bed)", "Standing, left-right edge on bed", "Standing, front-back edge on bed"], str(labels)))
			var n_arms: int = (ArmStrength.arm_set(doc, mats)["arms"] as Array).size()
			var flat_ok := block.arm_direction_rows.size() == n_arms and n_arms == 4
			for l in block.arm_direction_rows:
				flat_ok = flat_ok and (l as Label).is_visible_in_tree() and (l as Label).text.contains(Tpl.user_text(PrintedFrame.direction_words(ArmBeam.DIR_XY)))
			out.append(_r("printed 19d: a flat X frame shows one direction row per arm, each X-Y", flat_ok, "%d rows, %d arms" % [block.arm_direction_rows.size(), n_arms]))
			out.append(_r("printed 19d: the flat plate's note says its face is on the bed", block.orientation_notes.size() == doc.plates.size() and (block.orientation_notes[0] as Label).text.contains("face is on the bed"), str(block.orientation_notes.size())))
			block.orientation_pickers[0].select(2)
			block.orientation_pickers[0].item_selected.emit(2)
			await tree.process_frame
			await tree.process_frame
			var saved: Dictionary = ds.session.frame_document().plates[0]
			out.append(_r("printed: choosing upright saves print_orientation on the plate", str(saved.get("print_orientation", "")) == "upright" and block.visible, str(saved.get("print_orientation", ""))))
			out.append(_r("printed: the picker shows the saved choice after the tab redraws", arms.printed_block.orientation_pickers[0].selected == 2, arms.printed_block.orientation_pickers[0].selected))
			await tree.process_frame
			var map2 := (arms.panels["arms"] as ArmsDetails).push_view().map_block
			# Item 19b: the five-inch frame is an X; stood upright its 45 deg arms cross the layers at 45 deg, which no bar covers (it read Z).
			out.append(_r("printed: an upright X arm at 45 deg is not rated: at an angle to the layers", map2.print_note_text().contains("at an angle to the layers, not rated"), map2.print_note_text()))
			var ub := arms.printed_block
			# Only plate 1 was stood up: its 45-deg arm reads at an angle (grey); the three arms still printed flat read X-Y.
			var up_seen: Array = []
			var n_grey := 0
			var n_xy := 0
			for l in ub.arm_direction_rows:
				up_seen.append((l as Label).text)
				n_grey += 1 if (l as Label).text.contains(Tpl.user_text(PrintedFrame.direction_words(ArmBeam.DIR_LAYER_ANGLE))) else 0
				n_xy += 1 if (l as Label).text.contains(Tpl.user_text(PrintedFrame.direction_words(ArmBeam.DIR_XY))) else 0
			out.append(_r("printed 19d: plate 1 stood on its front-back edge: its 45-deg arm row is grey, the three flat arms X-Y", ub.arm_direction_rows.size() == 4 and n_grey == 1 and n_xy == 3, " | ".join(PackedStringArray(up_seen))))
			out.append(_r("printed 19d: plate 1's note names the front-back edge on the bed", ub.orientation_notes.size() > 0 and (ub.orientation_notes[0] as Label).text.contains("Standing on its front-back edge"), ""))
			var across := "front-back arms lie along the layers (X-Y); left-right arms run up across them (Z)"
			out.append(_r("printed 19d: plate 1's note and picker tooltip say left-right arms run across the layers (Z)",
				ub.orientation_notes.size() > 0 and (ub.orientation_notes[0] as Label).text.contains(across) and ub.orientation_pickers[0].tooltip_text.contains("front-back edge")
					and ub.orientation_pickers[0].tooltip_text.contains(across), ub.orientation_pickers[0].tooltip_text))
			out.append(_r("printed 19d: the grey rule is stated on the tab", _text_of(arms).contains(Tpl.user_text(ArmBeam.TOLERANCE_NOTE).left(60)), ""))
			var atext := _text_of(arms)
			out.append(_r("printed: the breaking load row names its direction", atext.contains("at an angle to the layers") or atext.contains("crosses the layers"), ""))
			arms.printed_block.infill_spin.value = 60.0
			await tree.process_frame
			out.append(_r("printed: setting infill to 60 saves print_infill_pct", is_equal_approx(ds.session.frame_document().print_infill_pct, 60.0), ds.session.frame_document().print_infill_pct))
			out.append(_r("printed: the infill that differs from the maker's bars is greyed on the tab", _text_of(arms).contains("Strength at this infill"), ""))
		ds.queue_free()
		await tree.process_frame
	# Item 19c: the moisture and as-printed (not annealed) greys, named on their own on the screen, not read from the drawn list.
	for pair in [["paht_cf_bambu", true], ["petg_bambu_basic", false]]:
		var mds := _open(tree, catalog, pair[0])
		for id in ["arms", "tests"]:
			var mt := _text_of(await _show(tree, mds, id))
			var has_moist := mt.contains(PrintedFrame.FIG_MOISTURE) and mt.contains(Tpl.user_text(PrintedFrame.MOISTURE_REASON).left(50))
			out.append(_r("%s: the %s tab greys %s" % [pair[0], id, PrintedFrame.FIG_AS_PRINTED], mt.contains(PrintedFrame.FIG_AS_PRINTED) and mt.contains("before testing"), ""))
			out.append(_r("%s: the %s tab %s the moisture grey" % [pair[0], id, "shows" if pair[1] else "has no"], has_moist == pair[1], ""))
		mds.queue_free()
		await tree.process_frame
	# A carbon frame shows no block anywhere.
	var carbon := _open(tree, catalog, "")
	var clean := true
	var seen := ""
	for id in ["arms", "tests", "vibration", "cut"]:
		var tab := await _show(tree, carbon, id)
		var blk = tab.get("printed_block")
		if blk != null and (blk as Control).visible:
			clean = false
			seen += id + " "
	var cbuild := await _show(tree, carbon, "build") as FrameBuildTab
	out.append(_r("carbon: the Build tab shows no printed block and no insert greys", cbuild != null and not cbuild.printed_block.visible and not _text_of(cbuild).contains(PrintedFrame.FIG_INSERT_TORQUE), ""))
	var ct := carbon.part_sheet._built.get("cut") as FrameCutTab
	out.append(_r("carbon: no tab shows the printed block, and the Cut tab still shows its cutting page", clean and ct.cut_page.visible and not ct.cut_text_label.visible, seen))
	carbon.queue_free()
	await tree.process_frame
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	PrintedFrameBlock.plant = ""
	FrameCutTab.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("printed frames ui: %s" % str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("printed frames ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		if p.begins_with("block:"):
			PrintedFrameBlock.plant = p.substr(6)
		elif p.begins_with("pf:"):
			PrintedFrame.plant = p.substr(3)
		else:
			FrameCutTab.plant = p.substr(4)
		var got: Array = await cases(tree, catalog)
		PrintedFrameBlock.plant = ""
		FrameCutTab.plant = ""
		PrintedFrame.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(60))
		results.append(TestResult.new("printed frames ui: planted error '%s' is caught (%d cases ran)" % [p, got.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
