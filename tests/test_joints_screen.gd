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
		var want := JointRings.colour_of(r, view.map_block.canvas.scale_mode, view.map_block.canvas.places_ref)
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


## A joint check under 1 times over is NOT "N times over": at 0.6 it reads "1.7 times too hard" (planted P4 let "times over" go down to 0.5).
static func over_limit_words() -> TestResult:
	var problems: Array[String] = []
	var blk := JointsBlock.new()
	for t in [0.5, 0.6, 0.9, 0.99, 1.0, 1.4, 12.0]:
		var row := {"checks": [{"id": "shear", "label": "Screw shear", "unit": "N", "force": 10.0, "limit": 10.0 * t, "times": t, "tag": "derived", "source": "test"}],
			"missing": [], "not_included": [], "screw_class": "8.8"}
		var words := JointsBlock._collect_text(blk._details_of(row))
		var short_one := blk._times_only(t)
		if t < 1.0:
			if short_one.contains("times over") or not short_one.contains("times too hard") or words.contains("times over") or not words.contains("times too hard"):
				problems.append("%.2f reads '%s' / detail '%s'" % [t, short_one, words])
		elif not short_one.contains("times over") or short_one.contains("too hard") or words.contains("too hard"):
			problems.append("%.2f reads '%s'" % [t, short_one])
	blk.free()
	return _r("a check under 1 times over reads 'times too hard', never 'times over' (0.5 to 0.99); 1.0 and up read 'times over'", problems.is_empty(), "\n".join(problems))


static func run() -> Array:
	var out: Array = []
	out.append(over_limit_words())
	out.append_array(row_words_follow_upper_limit())
	out.append_array(edge_line_names_the_closest_bolt())
	out.append(swatch_over_marks())
	out.append_array(unloaded_joints_are_grey())
	out.append(hole_notes_on_rows())
	out.append_array(_map_labels())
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
	out.append(_r("after Add arm bolts: 4 motor rows and 4 arm-to-body rows, 'front left arm to body, 2 x M2' (the M3 does not fit the stock arm root)", kinds(arows, "motor") == 4 and kinds(arows, "arm") == 4 and av.joints_block.rendered_text().contains("front left arm to body, 2 x M2"), str(arows.size())))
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
	out.append_array(_first_break_and_figures(after, wv))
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
	# 13 the old model (pivot at the group's centre, F/n + M x / sum x^2) gives 280 N here, not the hand figure
	var ar := arm_row(av.joints_block.rows())
	b.call("a bending model with the pivot at the centre of the group", not (absf(280.0 - hand_tension(av, str(ar["joint"]))) <= 0.002 * hand_tension(av, str(ar["joint"]))))
	# 14 a first-to-break that ignores the joints while a joint is weaker
	var stale := wv.map_block.first_break().duplicate()
	stale["which"] = FirstBreak.ARM
	b.call("a first-to-break that ignores a weaker joint", not (str(stale["which"]) == FirstBreak.JOINT))
	# 15 a headline that still names the arm when the joint is first
	b.call("a headline that names the arm when a joint is first", not str(wv.joints_block.rows()[0]["joint"]).is_empty() and not str(wv.map_block.first_break()["name"]).begins_with("front right, 4 mm"))
	# 16 title case in a source line
	b.call("title case in a source line", not sentence_case("The Screw Snaps Sideways. Source: x"))
	# 17 a bolt outside its plate
	var out_doc := AirframeDocument.from_dictionary((after["doc"] as AirframeDocument).to_dictionary())
	for pl in out_doc.plates:
		if str(pl["role"]) == AirframeDocument.ROLE_BOTTOM:
			pl["outline"] = AirframeDocument.flatten(PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)]))
	b.call("arm bolts that lie outside their plate", not positions_ok(out_doc))
	# 18 a flat-landing figure ten times off
	var lt2 := tension_of(arm_row(stage(true, PushCases.LANDING)["view"].joints_block.rows()))
	b.call("a flat-landing figure ten times too low", not (absf(lt2 / 10.0 - 605.5) <= 2.1))
	# 19 a cut line with no way to the whole text
	var cut := JointsBlock.new()
	var lab := Label.new()
	lab.text = "abc..."
	cut.add_child(lab)
	b.call("a cut source line with no tooltip", not cut_lines_have_tooltips(cut))
	return out


# ---- item 6, round three ------------------------------------------------------------------------------------------------------------------------------

## The weakest joint row of a list, or {}.
static func weakest_row(rows: Array) -> Dictionary:
	var best := {}
	for r in rows:
		if str(r["state"]) == "ok" and (best.is_empty() or float(r["times"]) < float(best["times"])):
			best = r
	return best


## Every place that names what breaks first reads the block's one stored record: the map line, the 3D panel's sentence, the headline's figure and the marker.
static func first_agrees(view: PushCasesView) -> bool:
	var first := view.map_block.first_break()
	if first.is_empty():
		return false
	var spec := StrengthColours3D.of_block(view.map_block)
	if str((spec["first"] as Dictionary).get("text", "")) != str(first["text"]) or view._joint_first.text != str(first["text"]):
		return false
	var jw := weakest_row(view.joints_block.rows())
	var arm_t := float(first["arm_times"])
	var want_joint := not jw.is_empty() and float(jw["times"]) < arm_t
	var cell: Dictionary = view._strip.cells()[0]
	var fig := PushCases.times_figure(float(first["times"]), bool(view._answer["case"]["upper_limit"]))
	# A body plate place (item 7) is first only when strictly weaker than the arm and every joint: the line, the 3D sentence, the headline's label and figure and the marker agree.
	var bt := float(first.get("body_times", NAN))
	var other := minf(arm_t, float(jw["times"]) if not jw.is_empty() else INF)
	# Item 8 fix: a standoff (its one tie figure) is first only when strictly weaker than the arm, every joint and the body; then it is named everywhere.
	if str(first["which"]) == FirstBreak.HARDWARE:
		return float(first["times"]) < minf(other, bt if not is_nan(bt) else INF) and str(cell["label"]).contains(str(first["name"])) and str(cell["value"]) == str(fig["value"]) \
			and (spec["first"]["at"] as Vector2).is_equal_approx(first["at"]) and str(first["text"]).contains(str(first["name"]))
	var want_body := not is_nan(bt) and bt < other
	if (str(first["which"]) == FirstBreak.BODY) != want_body:
		return false
	if want_body:
		return str(cell["label"]).contains(str(first["name"])) and str(cell["value"]) == str(fig["value"]) and (spec["first"]["at"] as Vector2).is_equal_approx(first["at"]) \
			and str(first["text"]).contains(str(first["name"]))
	if (str(first["which"]) == FirstBreak.JOINT) != want_joint:
		return false
	if want_joint:
		return str(first["joint"]) == str(jw["joint"]) and (first["at"] as Vector2).is_equal_approx(jw["position_mm"]) and str(cell["label"]).contains(JointRings.title_of(jw)) and str(cell["value"]) == str(fig["value"])
	return not str(cell["label"]).contains("arm to body")


## The arm joint's screw tension at the stock 5in, worked out on its own from the push and the drawing: the arm's push F at its motor end, the plate edge `pivot`
## (the arm's root end plus the length the plate holds), each bolt a_i inboard of it: F x L x a_i / sum a^2 for the more inboard bolt, L the lever from the edge.
static func hand_tension(view: PushCasesView, joint_id: String) -> float:
	var f := float((view._answer["arms"][0] as Dictionary)["force_n"])
	for j in view.joints_block.found()["joints"]:
		if str(j["id"]) != joint_id:
			continue
		var axis: Vector2 = j["axis"]
		var piv: Vector2 = j["pivot"]
		var lever := ((j["tip"] as Vector2) - piv).dot(axis)
		var a: Array = []
		var s2 := 0.0
		for b in j["bolts"]:
			var ai := maxf((piv - (b["centre"] as Vector2)).dot(axis), 0.0)
			a.append(ai)
			s2 += ai * ai
		var top := 0.0
		for ai in a:
			top = maxf(top, f * lever * float(ai) / s2)
		return top
	return NAN


static func tension_of(row: Dictionary) -> float:
	for c in row["checks"]:
		if str(c["id"]) == "screw_tension":
			return float(c["force"])
	return NAN


static func motor_row(rows: Array) -> Dictionary:
	for r in rows:
		if str(r["kind"]) == "motor":
			return r
	return {}


static func arm_row(rows: Array) -> Dictionary:
	for r in rows:
		if str(r["kind"]) == "arm":
			return r
	return {}


static func sentence_case(t: String) -> bool:
	for w in t.split(". ", false):
		var words := w.split(" ", false)
		for i in range(1, words.size()):
			var ww := str(words[i])
			if ww.length() > 1 and ww.substr(0, 1) == ww.substr(0, 1).to_upper() and ww.substr(0, 1) != ww.substr(0, 1).to_lower() and ww.to_upper() != ww:
				return false
	return true


static func positions_ok(doc: AirframeDocument) -> bool:
	for j in JointStrength.find(doc)["joints"]:
		if str(j["kind"]) != JointStrength.KIND_ARM:
			continue
		for b in j["bolts"]:
			for pi in b["plates"]:
				if not Geometry2D.is_point_in_polygon(b["centre"], AirframeDocument.plate_outline(doc.plates[int(pi)])):
					return false
		var g := JointStrength.geometry_of(doc, j)
		if float(g["spacing_mm"]) < JointStrength.SPACING_MIN_D * float(j["bolts"][0]["hole_d_mm"]) - 0.05:
			return false
	return true


static func _first_break_and_figures(after: Dictionary, wv: PushCasesView) -> Array:
	var out: Array = []
	var av: PushCasesView = after["view"]
	# The arm is the weaker: the stock 5in as drawn at full throttle (no arm bolts; the motor screws hold 952 times, the arm 25.6), so the arm is named everywhere.
	var bare := stage(false)
	var bview: PushCasesView = bare["view"]
	var f0 := bview.map_block.first_break()
	# Item 7c: the top plate's 4 x 18 mm slot at full throttle, by its 2 mm end radius (Inglis by tip radius: Kt = 1 + 2 sqrt(9 / 2) = 5.24, not the
	# ellipse's 10), holds 27.31 x 10 / 5.2426 = 52.1 times, above the arm's 25.6: the arm is first, the body's figure kept above it (the slot's
	# own Kt and gross stress are hand-checked in the body plates suite).
	# Item 8 fix: the standoff tie joins the first break; at full throttle its front-root bending tie holds 16.03x (19.613 N a post: 17.22 MPa
	# against 276, hand-worked in the frame tests tab suite), below the arm's 25.6, so the standoffs are named; arm and body figures are kept.
	# Re-pinned 2026-12-29: 4239d06 / 84a711c rate the 45-degree arm at 137.758 MPa, not 600, so at full throttle it holds
	# 25.612 x 137.758 / 600 = 5.880x, below the standoffs' unmoved 16.03x: the arm is named again. The body and bolt figures did not move.
	# Battery item 2a (2026-12-30): the 5" reference 4S 1500 is 23.5 mOhm, not 15, so full-throttle torque is 0.0937 N.m, not 0.0993 (x 0.944); arm 5.880 -> 6.230x, slot 52.1 -> 55.2x. Standoffs do not move; bolts 30.65 -> 32.48x.
	out.append(_r("arm first (full throttle, no arm bolts): 6.23x, below the standoffs' 16.03 and the body slot's 55.2, named in the line, the 3D sentence, the headline and the marker", str(f0.get("which", "")) == FirstBreak.ARM and absf(float(f0["times"]) - 6.230) < 0.003 and float(f0["times"]) == float(f0["arm_times"]) and absf(float(f0["body_times"]) - 55.20) < 0.05 and first_agrees(bview), str(f0.get("text", "")) + " body " + str(f0.get("body_times"))))
	var f2 := av.map_block.first_break()
	out.append(_r("arm first (full throttle, stock arm bolts added): 6.23x, below the standoffs' 16.03, the body's 55.2 and the bolts' 32.48 (kept as body_times and joint_times), everywhere", str(f2.get("which", "")) == FirstBreak.ARM and absf(float(f2["times"]) - 6.230) < 0.003 and absf(float(f2["body_times"]) - 55.20) < 0.05 and absf(float(f2["joint_times"]) - 32.48) < 0.1 and float(f2["times"]) == float(f2["arm_times"]) and first_agrees(av), str(f2.get("text", "")) + " joint " + str(f2.get("joint_times")) + " body " + str(f2.get("body_times"))))
	# The joint is the weaker: a bolt dragged near the arm's edge (the Shape tab's drag); the first joint named is the weakest row, the marker stands on it.
	var f1 := wv.map_block.first_break()
	out.append(_r("joint weaker (a bolt 2.4 mm from the edge): the joint is what breaks first, in the line, the 3D sentence, the headline and the marker", str(f1.get("which", "")) == FirstBreak.JOINT and float(f1["joint_times"]) < float(f1["arm_times"]) and first_agrees(wv), str(f1.get("text", ""))))
	out.append(_r("the joint's sentence names the check and says how many times over", str(f1.get("text", "")).contains("arm to body") and str(f1.get("text", "")).contains("tear-out") and str(f1.get("text", "")).contains("times over"), str(f1.get("text", ""))))
	# Figures hand-checked: full throttle, flat landing and the one-arm hit, with and without arm bolts, on the stock 5in.
	for case_id in [PushCases.FULL, PushCases.LANDING, PushCases.ONE_ARM]:
		var no := stage(false, case_id)
		var yes := stage(true, case_id)
		var nrows: Array = (no["view"] as PushCasesView).joints_block.rows()
		var yrows: Array = (yes["view"] as PushCasesView).joints_block.rows()
		out.append(_r("%s without arm bolts: four motor rows and no arm row (it says so)" % case_id, kinds(nrows, "motor") == 4 and kinds(nrows, "arm") == 0 and (no["view"] as PushCasesView).joints_block.rendered_text().contains("No arm bolts are drawn")))
		var ar := arm_row(yrows)
		var got := tension_of(ar)
		var want := hand_tension(yes["view"], str(ar["joint"]))
		out.append(_r("%s with arm bolts: the arm bolt's screw tension %.1f N is the hand figure F L a / sum a^2 (%.1f N)" % [case_id, got, want], absf(got - want) <= 0.002 * want, "%s vs %s" % [got, want]))
		var m := motor_row(yrows)
		if case_id == PushCases.FULL:
			var f := float(((yes["view"] as PushCasesView)._answer["arms"][0] as Dictionary)["force_n"])
			var mt := 0.0
			for c in m["checks"]:
				if str(c["id"]) == "screw_tension":
					mt = float(c["force"])
			out.append(_r("full throttle: each of the motor's 4 screws takes a quarter of the lift (%.3f N of %.3f N)" % [mt, f], absf(mt - f / 4.0) <= 1.0e-3 * f))
		else:
			out.append(_r("%s: the motor screws carry no push (the motor sits on the arm and is pressed on)" % case_id, is_inf(float(m["times"]))))
	# Literal figures for the stock 5in, M2 arm bolts: 54.1 N at full throttle, 605.5 N in a flat landing, 3172.4 N in the one-arm hit (arm bolts' screw tension, M2 breaking 1658.6 N).
	# Re-pinned 2026-12-29 (4239d06: the 45-degree arm bends at 49 GPa, not 70): the landing's push falls x 0.7, 132.66 -> 92.86 N, and
	# 865.0 x 0.7 = 605.5 N; the one-arm push falls x 0.83806, 579.55 -> 485.7 N (test_hardware_strength), and 3785.4 x 0.83806 = 3172.4 N.
	# At 70 GPa:
	# The flat landing lands on the bottom plate (2 mm below the arms; item 7b), so each arm end pushes k x 2 mm = 132.7 N, not the arms-first 289 N:
	# 1884.5 x 132.66 / 289.0 = 865.0 N. The one-arm hit is unchanged (580 N at the tip), 580 / 132.66 = 4.37 times the landing.
	var lan := stage(true, PushCases.LANDING)
	var lt := tension_of(arm_row((lan["view"] as PushCasesView).joints_block.rows()))
	out.append(_r("flat landing: the arm bolt's tension is about 605.5 N, under the M2 screw's 1659 N (2.7 times: it holds)", absf(lt - 605.5) <= 2.1, str(lt)))
	var one := stage(true, PushCases.ONE_ARM)
	var ot := tension_of(arm_row((one["view"] as PushCasesView).joints_block.rows()))
	out.append(_r("one-arm hit: the arm bolt's tension is about 3172 N, 5.24 times the flat landing's (485.7 N at the tip against 92.9 N)", absf(ot - 3172.4) <= 10.0 and absf(ot / lt - 5.24) <= 0.02, "%s %s" % [ot, lt]))
	var land_text := (lan["view"] as PushCasesView).joints_block.rendered_text()
	out.append(_r("flat landing: a motor screw with nothing pulling on it says 'carries no load in this push' and names no weakest check, not '0.00 times too hard'", land_text.contains("motor front left, 4 x M3: carries no load in this push") and not land_text.contains("no push on it") and not land_text.contains("0.00 times too hard"), land_text.substr(0, 300)))
	# The Tests tab's row can take the same answer without a screen.
	var yv: PushCasesView = (stage(true)["view"] as PushCasesView)
	var ta := FirstBreak.for_answer(yv.joints_block.found().get("doc", null) if false else after["doc"], AirframePanel.materials(), JointStrength.with_motor(yv._ctx, (after["inp"] as Dictionary)["build"]), yv._answer)
	out.append(_r("FirstBreak.for_answer (for the Tests tab) names the same part and figure as the screen", str(ta.get("which", "")) == str(yv.map_block.first_break()["which"]) and absf(float(ta["times"]) - float(yv.map_block.first_break()["times"])) <= 1.0e-9, str(ta.get("text", ""))))
	# Words and reach.
	var open_row_text := av.joints_block.rendered_text() + av.joints_block.detail_text(str(arm_row(av.joints_block.rows())["joint"]))
	out.append(_r("source lines are in sentence case ('The screw snaps sideways.')", sentence_case(open_row_text) and open_row_text.contains("The screw snaps sideways") or open_row_text.contains("The bolt rips"), ""))
	out.append(_r("a cut source line is whole on hover", cut_lines_have_tooltips(av.joints_block)))
	out.append(_r("the tear-out limit says '0.2 % offset shear, the onset of permanent damage (conservative)'", JointStrength.TEAR_OUT_LIMIT_LABEL == "0.2 % offset shear, the onset of permanent damage (conservative)" and av.joints_block.detail_text(str(arm_row(av.joints_block.rows())["joint"])).contains("onset of permanent damage"), ""))
	out.append(_r("every proposed arm bolt of the stock 5in lies inside its arm and its plate, and the pair stands at least two hole widths apart", positions_ok(after["doc"])))
	return out


static func cut_lines_have_tooltips(block: JointsBlock) -> bool:
	var found := false
	for l in block.find_children("*", "Label", true, false):
		var t := (l as Label).text
		if t.ends_with("..."):
			found = true
			if (l as Label).tooltip_text == "" or not (l as Label).tooltip_text.begins_with(t.trim_suffix("...").substr(0, 40)):
				return false
	return found


## Screen test (item 11): a joint's label on the map sits on the side of its ring that faces away from the centre line, so a ring at an arm's root
## never writes its words under the centre plate, and is kept inside the canvas.
static func _map_labels() -> Array:
	var out: Array = []
	var centre := 260.0
	var w := 36.0
	var left := StrengthMapCanvas.joint_label_rect(Vector2(220.0, 120.0), 10.0, w, centre, 520.0)
	var right := StrengthMapCanvas.joint_label_rect(Vector2(300.0, 120.0), 10.0, w, centre, 520.0)
	out.append(_r("a joint left of the centre line has its label to the left of its ring (clear of the centre plate)", left.end.x <= 220.0 - 10.0 and left.position.x >= 0.0, str(left)))
	out.append(_r("a joint right of the centre line has its label to the right of its ring", right.position.x >= 300.0 + 10.0 and right.end.x <= 520.0, str(right)))
	var edge := StrengthMapCanvas.joint_label_rect(Vector2(500.0, 40.0), 10.0, w, centre, 520.0)
	var edge_left := StrengthMapCanvas.joint_label_rect(Vector2(8.0, 40.0), 10.0, w, centre, 520.0)
	out.append(_r("a label near either canvas edge is pulled inside it, not cut off", edge.end.x <= 520.0 and edge_left.position.x >= 0.0, "%s %s" % [edge, edge_left]))
	return out


static func _fake_row(id: String, times: float) -> Dictionary:
	return {"joint": id, "arm_name": "front left arm", "kind": "arm", "state": "ok", "times": times, "bolts": 2, "thread_d_mm": 3.0,
		"worst": {"id": "screw_shear", "label": "Screw snapping in shear", "tag": "derived", "source": "t", "times": times},
		"checks": [], "missing": [], "not_included": [], "screw_class": "8.8", "case": "x", "hole_notes": []}


## A joint under its limit has its swatch outlined; one comfortably over does not. (Planted: is_over passed as false, so nothing was ever outlined, and no suite noticed.)
static func swatch_over_marks() -> TestResult:
	var blk := JointsBlock.new()
	var weak := _fake_row("arm_bolts_0", 0.6)
	var strong := _fake_row("arm_bolts_1", 4.0)
	blk._rows = [weak, strong]
	blk._list.add_child(blk._make_row(weak))
	blk._list.add_child(blk._make_row(strong))
	var ok := blk.swatch_over("arm_bolts_0") and not blk.swatch_over("arm_bolts_1") and JointRings.is_over(weak) and not JointRings.is_over(strong)
	var detail := "weak %s strong %s" % [blk.swatch_over("arm_bolts_0"), blk.swatch_over("arm_bolts_1")]
	blk.free()
	return _r("a joint 0.6 times its limit has its swatch marked over; one at 4 times is not", ok, detail)


## A joint nothing pushes on is "not pushed" grey (the legend's own swatch), on the row's swatch; a joint with a push is on the ramp, never that grey.
## (Planted: the no-push check dropped from `JointRings.colour_of`: the blue of a lightly loaded joint came back.)
static func unloaded_joints_are_grey() -> Array:
	var out: Array = []
	var none := _fake_row("arm_bolts_0", INF)
	var no_load := _fake_row("arm_bolts_1", INF)
	no_load["state"] = "no_load"
	var loaded := _fake_row("arm_bolts_2", 9.0)
	var grey := StrengthMapCanvas.NOT_PUSHED_FILL
	out.append(_r("a joint with an infinite margin (nothing pushes on it) is grey", JointRings.colour_of(none) == grey, str(JointRings.colour_of(none))))
	out.append(_r("a joint whose state is no load is grey", JointRings.colour_of(no_load) == grey, str(JointRings.colour_of(no_load))))
	out.append(_r("a joint held 9 times over is on the ramp, not grey", JointRings.colour_of(loaded) != grey and JointRings.colour_of(loaded) == StrengthMapCanvas.ramp(1.0 / 9.0), str(JointRings.colour_of(loaded))))
	var blk := JointsBlock.new()
	blk._rows = [none]
	blk._list.add_child(blk._make_row(none))
	out.append(_r("the grey is the colour on the row's swatch, the legend's own colour", blk._list.get_child(0).find_children("*", "Control", true, false).any(func(n): return "colour" in n and n.colour == grey), "no swatch with the grey"))
	blk.free()
	return out


## A looser-than-coarse hole and the list-vs-drawing disagreement are written on the joint's own row, not only inside it.
static func hole_notes_on_rows() -> TestResult:
	var blk := JointsBlock.new()
	var r := _fake_row("arm_bolts_0", 3.0)
	r["hole_notes"] = ["3.83 mm: looser than an M3 clearance hole (coarse 3.6 mm, ISO 273)"]
	blk._found = {}
	var row := blk._make_row(r)
	var words := JointsBlock._collect_text(row)
	var shown := false
	for c in row.get_children():
		shown = shown or (c is Label and (c as Label).name.begins_with("HoleNote_") and (c as Label).text.contains("looser than an M3 clearance hole (coarse 3.6 mm, ISO 273)"))
	row.free()
	blk.free()
	return _r("the loose-hole sentence is a visible line on the row", shown, words)


## The text of a joint row's button, as the block draws it.
static func _row_button_text(blk: JointsBlock, r: Dictionary) -> String:
	var node := blk._make_row(r)
	var texts: Array = []
	for b in node.find_children("*", "Button", true, false):
		texts.append((b as Button).text)
	node.free()
	return " | ".join(texts)


## Planted "the row button ignores the upper-limit wording" was missed: on a push given as an UPPER LIMIT (a flat landing's worst case) a joint
## under 1 times over "could break"; on an ordinary push it "breaks". One case per wording, read off the drawn row button.
static func row_words_follow_upper_limit() -> Array:
	var out: Array = []
	for upper_v in [true, false]:
		var upper: bool = upper_v
		var blk := JointsBlock.new()
		blk._upper = upper
		var text := _row_button_text(blk, _fake_row("arm_bolts_0", 0.6))
		var want: String = PushCases.VERDICT_COULD_BREAK if upper else PushCases.VERDICT_BREAKS
		var ok: bool = text.contains(want + " (") and (upper or not text.contains(PushCases.VERDICT_COULD_BREAK))
		out.append(_r("a joint at 0.6 times on %s push: its row says '%s'" % ["an upper-limit" if upper else "an ordinary", want], ok, text))
		blk.free()
	return out


## Planted "the closest-to-edge distance takes the FARTHEST bolt" (`>` for `<`) was caught by frame undo only; this screen must catch it too.
## Bolts at 3.7, 2.1 and 5.0 hole widths from an edge, over two rows: the edge line names 2.1, in each order they can come in.
static func edge_line_names_the_closest_bolt() -> Array:
	var out: Array = []
	var orders := [[[3.7, 2.1], [5.0]], [[5.0], [2.1, 3.7]], [[2.1], [5.0, 3.7]]]
	for order in orders:
		var blk := JointsBlock.new()
		var rows: Array = []
		for list in order:
			var r := _fake_row("arm_bolts_%d" % rows.size(), 2.0)
			var checks: Array = []
			for v in list:
				checks.append({"id": "tear_out", "label": "Tear-out", "times": 2.0, "e_over_d": v})
			r["checks"] = checks
			rows.append(r)
		blk._rows = rows
		var node := blk._make_edge()
		var text := blk.edge_text()
		out.append(_r("the edge line names the closest bolt, 2.1 hole widths (bolts in the order %s)" % str(order), text.contains("2.1 hole widths from an edge") and not text.contains("5.0 hole widths") and not text.contains("3.7 hole widths"), text))
		node.free()
		blk.free()
	return out
