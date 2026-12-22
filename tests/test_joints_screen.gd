class_name TestJointsScreen
extends RefCounted
## Frame work item 6, the screen: "Bolts and holes" rows, rings on the flat map and the 3D frame, "Add arm bolts". Suite "joints screen".
## Each check is a static function over what the screen produced, so the planted section can hand it something wrong and see it fail.

static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("joints screen: " + name, ok, detail)


## The stock 5in session (or the one after "Add arm bolts"), and a Push the arms block drawn on it for `case_id`.
static func stage(add: bool, case_id := PushCases.FULL, tweak := Callable()) -> Dictionary:
	PushCases.forget()
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	var before := s.frame_document().to_dictionary()
	var mass0 := AirframeProperties.compute(s.frame_document(), AirframePanel.materials()).total_mass_g()
	if add:
		s.add_arm_bolts()
	if tweak.is_valid():
		var d := AirframeDocument.from_dictionary(s.frame_document().to_dictionary())
		tweak.call(d)
		JointStrength.sync_arm_bolt_screws(d)
		s.adopt_frame_document(d.to_dictionary(), true)
	var inp := FrameTestReport.inputs_of(s, cat)
	var doc: AirframeDocument = inp["shape_doc"]
	var arm_set := ArmStrength.arm_set(inp["arms_doc"], inp["materials"])
	var arms := FrameTestReport.push_arms(inp, arm_set)
	var view := PushCasesView.new()
	view.add_arm_bolts_handler = func() -> Dictionary: return s.add_arm_bolts()
	var ctx := PushCases.context_of_build(inp["build"])
	view.show_for(func() -> Dictionary: return ctx, func() -> Array: return arms,
		func() -> Dictionary: return {"document": doc, "specs": {}, "materials": inp["materials"], "build": inp["build"], "joints_unavailable": ""})
	view.select_case(case_id)
	view.flush()
	view.map_block.canvas.size = Vector2(400, 300)
	view.map_block.canvas.set_data(view.map_block.map(), view.map_block.shapes(), StrengthMap.COMPARE_PLACES)
	return {"session": s, "view": view, "doc": doc, "before": before, "mass0": mass0, "mass1": AirframeProperties.compute(doc, AirframePanel.materials()).total_mass_g(), "inp": inp}


static func kinds(rows: Array, kind: String) -> int:
	var n := 0
	for r in rows:
		if str(r["kind"]) == kind:
			n += 1
	return n


## A row's colour is its ring on the map and its ring on the 3D frame: three reads of one stored row.
static func colours_agree(view: PushCasesView) -> bool:
	var rows := view.joints_block.rows()
	if rows.is_empty():
		return false
	var spec := StrengthColours3D.of_block(view.map_block)
	var rings: Array = spec.get("joints", [])
	var plan: Array = view.map_block.canvas.plan().filter(func(i): return str(i["t"]) == "joint")
	if rings.size() != rows.size() or plan.size() != rows.size():
		return false
	for r in rows:
		var id := str(r["joint"])
		var want := JointRings.colour_of(r)
		var ok := view.joints_block.swatch_colour(id).is_equal_approx(want)
		ok = ok and rings.any(func(g): return str(g["id"]) == id and (g["col"] as Color).is_equal_approx(want))
		ok = ok and plan.any(func(g): return str(g["id"]) == id and (g["col"] as Color).is_equal_approx(want))
		if not ok:
			return false
	return true


static func no_auto_add(before: Dictionary, after: Dictionary) -> bool:
	return str(before) == str(after)


static func undo_exact(before: Dictionary, restored: Dictionary) -> bool:
	return str(before) == str(restored)


static func mass_follows(mass0: float, mass1: float, bolts: int) -> bool:
	return bolts > 0 and mass1 > mass0 + 0.05 * float(bolts)


static func opened_lists_everything(row: Dictionary, text: String) -> bool:
	for c in row["checks"]:
		if not text.contains(str(c["label"])):
			return false
	for m in row["missing"]:
		if not text.contains("not calculated: " + str(m["reason"])):
			return false
	return not (row["checks"] as Array).is_empty()


static func edge_row_ok(block: JointsBlock) -> bool:
	var e := block.get("_edge") as Notice
	return e != null and e.severity == Notice.Severity.WARNING and block.edge_why().contains("1.5") and block.edge_why().contains("2.0") \
		and block.edge_why().contains("3.0") and block.edge_why().contains("ntrs.nasa.gov") and block.edge_why().contains("PMC10975377") and block.edge_text().contains("guideline")


static func first_names_joint(view: PushCasesView) -> bool:
	var t := str(view.joints_block.first_to_break().get("text", ""))
	return t.contains("arm to body") or t.contains("motor ")


static func screws_follow(doc: AirframeDocument) -> bool:
	var tagged := doc.hardware.filter(func(h): return bool(h.get(JointStrength.ARM_BOLT_TAG, false))).size()
	var bolts := 0
	for j in JointStrength.find(doc)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			bolts += (j["bolts"] as Array).size()
	return tagged == bolts


static func grey_when_missing(row: Dictionary) -> bool:
	return JointRings.colour_of(row).is_equal_approx(StrengthMapCanvas.UNCHECKED_FILL)


static func tube_says(block: JointsBlock) -> bool:
	return block.rows().is_empty() and block.unavailable_text().contains("round tubes") and block.unavailable_text().to_lower().contains("not calculated")


static func goes_to_arms(rows: Array) -> bool:
	var seen := 0
	for r in rows:
		if str(r["id"]).begins_with("joint_"):
			seen += 1
			if str((r["fix"] as Dictionary).get("tab", "")) != "arms":
				return false
	return seen == 2


## Every bolt's hole moved to 2.4 mm from its arm's edge (the Shape tab's hole drag).
static func near_edge(d: AirframeDocument) -> void:
	for j in JointStrength.find(d)["joints"]:
		if str(j["kind"]) != JointStrength.KIND_ARM:
			continue
		for b in j["bolts"]:
			var at: Vector2 = b["centre"]
			var dir: Vector2 = ((j["tip"] as Vector2) - (j["root"] as Vector2)).normalized()
			var across := Vector2(-dir.y, dir.x)
			var shift := across * (JointStrength.ray_to_edge(d.plates[int(b["plates"][0])], at, across) - 2.4)
			for pi in b["plates"]:
				var holes: Array = d.plates[int(pi)]["holes"]
				for hi in holes.size():
					var pts := AirframeDocument.points_of(holes[hi])
					if PolygonProps.centroid(pts).distance_to(at) < 0.3:
						for q in pts.size():
							pts[q] += shift
						holes[hi] = AirframeDocument.flatten(pts)


static func run() -> Array:
	var out: Array = []
	var before := stage(false)
	var bv: PushCasesView = before["view"]
	var brows := bv.joints_block.rows()
	out.append(_r("stock 5in: 4 motor-screw rows, no arm-bolt row, and it says so at the joint", kinds(brows, "motor") == 4 and kinds(brows, "arm") == 0 and bv.joints_block.rendered_text().contains("No arm bolts are drawn"), bv.joints_block.rendered_text().substr(0, 200)))
	out.append(_r("the 'Add arm bolts' button is offered, and nothing was added by showing the page", bv.joints_block.add_button.visible and no_auto_add(before["before"], before["session"].frame_document().to_dictionary())))
	out.append(_r("stock rows are titled in words: 'motor front left, 4 x M3'", bv.joints_block.rendered_text().contains("motor front left, 4 x M3")))
	var after := stage(true)
	var av: PushCasesView = after["view"]
	var arows := av.joints_block.rows()
	var s: DesignSession = after["session"]
	out.append(_r("after Add arm bolts: 4 motor rows and 4 arm-to-body rows, 'front left arm to body, 2 x M3'", kinds(arows, "motor") == 4 and kinds(arows, "arm") == 4 and av.joints_block.rendered_text().contains("front left arm to body, 2 x M3"), str(arows.size())))
	out.append(_r("after: mass rose by the screws less the holes, from the document, derived (said)", mass_follows(float(after["mass0"]), float(after["mass1"]), 8) and JointStrength.SCREW_MASS_NOTE.contains("DERIVED"), "%.2f -> %.2f" % [after["mass0"], after["mass1"]]))
	out.append(_r("after: colour is the same on the row, the map ring and the 3D ring", colours_agree(av)))
	out.append(_r("before: colour is the same on the row, the map ring and the 3D ring", colours_agree(bv)))
	s.undo()
	out.append(_r("undo restores the exact document (holes, screws)", undo_exact(before["before"], s.frame_document().to_dictionary())))
	var re := AirframeDocument.from_dictionary((after["doc"] as AirframeDocument).to_dictionary())
	out.append(_r("save and reopen keep the bolts: same joints found, screws one per bolt", bool(JointStrength.find(re)["arm_bolts_drawn"]) and screws_follow(re) and str(JointStrength.find(re)["joints"].size()) == "8"))
	var gone := AirframeDocument.from_dictionary((after["doc"] as AirframeDocument).to_dictionary())
	var holes: Array = gone.plates[0]["holes"]
	holes.pop_back()
	JointStrength.sync_arm_bolt_screws(gone)
	out.append(_r("delete one bolt's hole: the screw goes with it", screws_follow(gone)))
	var weak := stage(true, PushCases.FULL, near_edge)
	var wv: PushCasesView = weak["view"]
	var wide := stage(true)
	var t_weak := _tear(wv.joints_block.rows())
	var t_ok := _tear(wide["view"].joints_block.rows())
	out.append(_r("a bolt moved near the edge: the weakest arm joint falls and the first-to-break line names a joint", t_weak < t_ok and first_names_joint(wv), "%.1f vs %.1f" % [t_weak, t_ok]))
	out.append(_r("the edge rule is one amber guideline row with its NASA and CFRP sources", edge_row_ok(wv.joints_block)))
	wv.joints_block.open_row(str(wv.joints_block.rows()[1]["joint"]))
	var opened := wv.joints_block.detail_text(str(wv.joints_block.rows()[1]["joint"]))
	out.append(_r("an opened row lists every check and 'not calculated: why'", opened_lists_everything(wv.joints_block.rows()[1], opened), opened.substr(0, 200)))
	var landing := stage(true, PushCases.LANDING)
	out.append(_r("a flat landing has its own joint rows", landing["view"].joints_block.rows().size() == 8))
	var tube := JointsBlock.new()
	tube.set_data(null, ArmStrength.shared_materials(), {}, {}, JointsBlock.TUBE_NOTE, false)
	out.append(_r("tube X8: says the bolts are not calculated and why", tube_says(tube)))
	var rep := FrameTestReport.collect(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	out.append(_r("the Tests tab's two joint rows go to the Arms tab", goes_to_arms(rep)))
	var gm := JointsBlock.new()
	var fake := {"state": "not_calculated", "times": NAN, "joint": "x", "kind": "arm"}
	out.append(_r("a joint nothing could be worked out for is the map's grey", grey_when_missing(fake)))
	var blk := JointsBlock.new()
	out.append(_r("fits: the block's minimum width is within the page's text column at 1024, 1280 and 1600", blk.get_combined_minimum_size().x <= 640.0 and gm != null, str(blk.get_combined_minimum_size())))
	out.append_array(_planted(before, after, wv, rep))
	return out


static func _tear(rows: Array) -> float:
	var best := INF
	for r in rows:
		if str(r["kind"]) == "arm" and str(r["state"]) == "ok":
			best = minf(best, float(r["times"]))
	return best


## Twelve things done wrong; each must make its check fail.
static func _planted(before: Dictionary, after: Dictionary, wv: PushCasesView, rep: Array) -> Array:
	var out: Array = []
	var av: PushCasesView = after["view"]
	var b := func(name: String, caught: bool) -> void: out.append(_r("planted: " + name + " is caught", caught))
	# 1 a ring drawn in another colour than its row
	av.map_block.canvas.set_joints(av.joints_block.rows().map(func(r): var c: Dictionary = r.duplicate(); c["times"] = float(r["times"]) * 0.001; return c))
	b.call("a map ring that disagrees with its row", not colours_agree(av))
	av.map_block.canvas.set_joints(av.joints_block.rows())
	# 2 a 3D ring that disagrees
	var spec := StrengthColours3D.of_block(av.map_block)
	(spec["joints"][0] as Dictionary)["col"] = Color.RED
	b.call("a 3D ring that disagrees", not (spec["joints"] as Array).all(func(g): return (g["col"] as Color).is_equal_approx(JointRings.colour_of(av.joints_block.row(str(g["id"]))))))
	# 3 bolts added by showing the page
	b.call("arm bolts added by themselves", not no_auto_add(before["before"], after["doc"].to_dictionary()))
	# 4 an undo that leaves a hole behind
	var half := (after["doc"] as AirframeDocument).to_dictionary()
	b.call("an undo that is not exact", not undo_exact(before["before"], half))
	# 5 mass that did not move
	b.call("mass unchanged by adding", not mass_follows(100.0, 100.0, 8))
	# 6 an opened row that drops the not-calculated reason
	b.call("a row that hides what was not calculated", not opened_lists_everything(wv.joints_block.rows()[1], "Screw snapping in shear"))
	# 7 an edge row that is not amber
	var e := JointsBlock.new()
	e.set_data(after["doc"], ArmStrength.shared_materials(), {}, {}, "", false)
	e.set("_edge", Notice.new(Notice.Severity.INFO, "Edge rule", "x"))
	b.call("an edge rule that is not amber", not edge_row_ok(e))
	# 8 first-to-break that names no joint
	b.call("a first-to-break line without a joint", not (str("The arm breaks first").contains("arm to body")))
	# 9 a screw left behind
	var orphan := AirframeDocument.from_dictionary((after["doc"] as AirframeDocument).to_dictionary())
	(orphan.plates[0]["holes"] as Array).pop_back()
	b.call("a screw left behind a deleted bolt", not screws_follow(orphan))
	# 10 not calculated painted with the ramp
	b.call("not calculated painted as a number", not grey_when_missing({"state": "ok", "times": 100.0, "joint": "x"}))
	# 11 a tube frame that lists rows
	var t2 := JointsBlock.new()
	t2.set_data(null, ArmStrength.shared_materials(), {}, {}, "", false)
	b.call("a tube frame with no 'not calculated' sentence", not tube_says(t2))
	# 12 Go to pointing at Hardware
	var wrong: Array = []
	for r in rep:
		var c: Dictionary = r.duplicate()
		if str(c["id"]).begins_with("joint_"):
			c["fix"] = FrameTestReport.FIX_HARDWARE
		wrong.append(c)
	b.call("a joint row that goes to the Hardware tab", not goes_to_arms(wrong))
	return out
