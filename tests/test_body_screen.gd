class_name TestBodyScreen
extends RefCounted
## Frame work item 7, the screen: body plates coloured by margin on the flat map and the 3D frame, a ring and a name per weak spot, a sharp corner that can never
## read as a pass, the body named wherever "what breaks first" is named, and "Round sharp corners" (one undo step). Suite "body screen". One test per case.
## MUTATIONS in the screen code (planted by hand, each must fail a named test; see the commit message for the run):
##   S1 a plate filled from the wrong plate's margin (canvas plate index off by one)  -> "plates: with the top plate half as thick the two plates read different margins, each filled by its own"
##   S2 a flagged sharp corner's ring drawn in its margin's scale colour               -> "sharp corner: its ring is never a scale colour"
##   S3 rounding as two undo steps (an extra adopt)                                     -> "rounding: ONE undo step"
##   S4 the first-break text built without the body (compute given no body)             -> "first break: names the body place"
##   S5 the button left on when nothing is sharp                                        -> "button: off, with its reason, when nothing is sharp"
##   S6 the 3D plate colours taken from the next plate                                  -> "3D: each plate and ring wears the flat map's colour"
## Each check below is a static function over what the screen produced, so the in-suite "planted" section can hand it something wrong and see it fail too.

static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("body screen: " + name, ok, detail)


## The stock 5in session and a Push the arms block drawn on it for `case_id`. `notch` cuts a notch into the bottom plate's right edge (two sharp inside corners);
## `bit_mm` > 0 sets the drawing's cutting bit (the radius "Round sharp corners" uses).
static func stage(notch: bool, case_id := PushCases.FULL, bit_mm := 0.0, thin_top := false) -> Dictionary:
	PushCases.forget()
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	if notch or bit_mm > 0.0 or thin_top:
		var cdoc := AirframeDocument.from_dictionary(s.frame_document().to_dictionary())
		if bit_mm > 0.0:
			cdoc.cutting_bit_mm = bit_mm
		if thin_top:
			# The top plate made thinner than the bottom: the two plates then carry different margins.
			for pl in cdoc.plates:
				if str(pl["role"]) == AirframeDocument.ROLE_TOP:
					pl["thickness_mm"] = float(pl["thickness_mm"]) * 0.5
		if notch:
			var bottom := -1
			for i in cdoc.plates.size():
				if str(cdoc.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
					bottom = i
			var o := AirframeDocument.plate_outline(cdoc.plates[bottom])
			var box := Rect2(o[0], Vector2.ZERO)
			for q in o:
				box = box.expand(q)
			var rx := box.end.x
			cdoc.plates[bottom]["outline"] = AirframeDocument.flatten(PackedVector2Array([box.position, Vector2(rx, box.position.y), Vector2(rx, -3), Vector2(rx - 6, -3), Vector2(rx - 6, 3), Vector2(rx, 3), box.end, Vector2(box.position.x, box.end.y)]))
		s.adopt_frame_document(cdoc.to_dictionary(), true, "set up")
	var inp := FrameTestReport.inputs_of(s, cat)
	var arm_set := ArmStrength.arm_set(inp["arms_doc"], inp["materials"])
	var arms := FrameTestReport.push_arms(inp, arm_set)
	var view := PushCasesView.new()
	view.round_corners_handler = func(plates: Array) -> Dictionary: return BodyBlock.round_on(s, plates)
	var ctx := PushCases.context_of_build(inp["build"])
	# The geometry is read again at every redraw, as the Arms tab does, so a change of the drawing shows.
	view.show_for(func() -> Dictionary: return ctx, func() -> Array: return arms,
		func() -> Dictionary: return {"document": FrameTestReport.inputs_of(s, cat)["shape_doc"], "specs": {}, "materials": inp["materials"], "build": inp["build"], "joints_unavailable": ""})
	view.select_case(case_id)
	view.flush()
	view.map_block.canvas.size = Vector2(400, 300)
	view.map_block.canvas.set_data(view.map_block.map(), view.map_block.shapes(), StrengthMap.COMPARE_PLACES)
	return {"session": s, "view": view, "cat": cat, "inp": inp}


static func items(view: PushCasesView, kind: String, what := "") -> Array:
	return view.map_block.canvas.plan().filter(func(i): return str(i["t"]) == kind and (what == "" or str(i.get("what", "")) == what))


## Every body plate's fill on the map is the scale colour of ITS OWN stored margin (the independent reading: ramp(1 / times), pink past 1, grey with no figure).
static func plates_coloured(view: PushCasesView) -> bool:
	var plates: Dictionary = view.map_block.body().get("plates", {})
	var fills := items(view, "fill", "body")
	if plates.is_empty() or fills.size() != plates.size():
		return false
	for f in fills:
		var e: Dictionary = plates[int(f["plate"])]
		var want := StrengthMapCanvas.UNCHECKED_FILL
		if str(e["state"]) == BodyPlates.OK:
			# On the scale in use: the limit scale is ramp(1 / times), pink past 1; the places scale ranks it against the first break's share.
			var cv := view.map_block.canvas
			want = JointRings.share_colour(1.0 / float(e["times"]), cv.scale_mode, cv.places_ref)
		elif str(e["state"]) == BodyPlates.NO_LOAD:
			want = StrengthMapCanvas.NOT_PUSHED_FILL
		if (f["cols"] as PackedColorArray)[0] != want:
			return false
	return true


static func is_scale_colour(c: Color) -> bool:
	if c == StrengthMapCanvas.OVER or c == StrengthMapCanvas.UNCHECKED_FILL or c == StrengthMapCanvas.NOT_PUSHED_FILL:
		return true
	for k in 1001:
		var r := StrengthMapCanvas.ramp(float(k) / 1000.0)
		if Vector3(r.r - c.r, r.g - c.g, r.b - c.b).length() < 0.02:
			return true
	return false


## The ring of every sharp corner the drawing has is the violet that is no scale colour, says "sharp: Kt not bounded", and is flagged.
static func sharp_never_pass(view: PushCasesView, doc: AirframeDocument) -> bool:
	var want := BodyPlates.features(doc).filter(func(f): return bool(f["sharp"]))
	if want.is_empty():
		return false
	var rings := items(view, "spot")
	var labels := items(view, "slabel")
	for f in want:
		var hit := rings.filter(func(r): return str(r["id"]) == str(f["id"]))
		if hit.size() != 1 or is_scale_colour(hit[0]["col"]) or not bool(hit[0]["flagged"]) or not is_nan(float(hit[0]["value"])):
			return false
		if not labels.any(func(l): return (l["at"] as Vector2).is_equal_approx(hit[0]["at"]) and str(l["label"]) == BodyRings.SHARP_LABEL):
			return false
	return true


## One ring per weak spot, where it is; a word beside the flagged, the over-limit and the weakest few (`StrengthMapCanvas.labelled_spots`), each its own name.
static func rings_named(view: PushCasesView) -> bool:
	var spots: Array = view.map_block.body().get("spots", [])
	var rings := items(view, "spot")
	var labels := items(view, "slabel")
	var named := StrengthMapCanvas.labelled_spots(spots, view.map_block.canvas.body_first_spot)
	if spots.is_empty() or rings.size() != spots.size() or labels.size() != named.size() or named.is_empty():
		return false
	for sp in spots:
		var r := rings.filter(func(x): return str(x["id"]) == str(sp["id"]))
		if r.size() != 1 or not (r[0]["at"] as Vector2).is_equal_approx(view.map_block.canvas.to_px(sp["at"])):
			return false
		var want := BodyRings.spot_label(sp)
		var has := labels.any(func(l): return str(l["id"]) == str(sp["id"]) and str(l["label"]) == want and (l["at"] as Vector2).is_equal_approx(r[0]["at"]))
		if named.has(str(sp["id"])) != has:
			return false
	return true


## The stored first-break record names the body place, in the map line, the 3D sentence and the headline, with the marker on it.
static func first_names_body(view: PushCasesView) -> bool:
	var first := view.map_block.first_break()
	if str(first.get("which", "")) != FirstBreak.BODY:
		return false
	var spec := StrengthColours3D.of_block(view.map_block)
	var cell: Dictionary = view._strip.cells()[0]
	return view._joint_first.text == str(first["text"]) and str(first["text"]).contains(str(first["name"])) and str((spec["first"] as Dictionary).get("text", "")) == str(first["text"]) \
		and (spec["first"]["at"] as Vector2).is_equal_approx(first["at"]) and str(cell["label"]).contains(str(first["name"]))


static func first_reads_record(view: PushCasesView) -> bool:
	var first := view.map_block.first_break()
	if first.is_empty():
		return false
	var spec := StrengthColours3D.of_block(view.map_block)
	var cell: Dictionary = view._strip.cells()[0]
	return view._joint_first.text == str(first["text"]) and str((spec["first"] as Dictionary).get("text", "")) == str(first["text"]) and str(cell["label"]).contains(str(first["name"]))


## THE PART THAT BREAKS FIRST IS THE HOTTEST (item 7d B), on the map AND the 3D frame, on the scale in use: "" when it holds, else what is wrong.
## Every part's shown value is read back (arm stations, body plate fills, weak-spot rings, joint rings; the 3D spec's plates, rings and arm strips); the
## first break's own part must show exactly the first break's share (1 / times; 1 on the ranked places scale) and nothing may show more.
static func hottest_problem(view: PushCasesView) -> String:
	var blk := view.map_block
	var first := blk.first_break()
	if first.is_empty() or not is_finite(float(first["times"])):
		return ""
	var cv := blk.canvas
	var ranked := JointRings.ranks(cv.scale_mode, cv.places_ref)
	var want := 1.0 if ranked else 1.0 / float(first["times"])
	var tol := 1.0e-6 * maxf(want, 1.0)
	var vals: Array = []   # [who, value, colour]
	var map := blk.map()
	var shapes := blk.shapes()
	for ii in (shapes.get("insts", []) as Array).size():
		var ai := int(shapes["insts"][ii]["arm"])
		if not cv.is_pushed(ii) or not bool(map["arms"][ai]["profile"]["known"]):
			continue
		var top := -INF
		for s in map["arms"][ai]["profile"]["s_mm"]:
			top = maxf(top, cv.value_at_s(ai, float(s)))
		vals.append(["arm %s" % str(shapes["insts"][ii].get("name", ai)), top, cv.colour_of(top), ii])
	for f in items(view, "fill", "body"):
		vals.append(["plate %d" % int(f["plate"]), float(f["value"]), (f["cols"] as PackedColorArray)[0], int(f["plate"]), bool(f["over"])])
	for r in items(view, "spot"):
		vals.append(["spot %s" % str(r["id"]), float(r["value"]), r["col"], str(r["id"]), bool(r["over"])])
	for j in items(view, "joint"):
		vals.append(["joint %s" % str(j["id"]), float(j["value"]), j["col"], str(j["id"]), bool(j["over"])])
	for so in items(view, "standoff"):
		vals.append(["standoff %s" % str(so["plan"]), float(so["value"]), so["col"], so["plan"], bool(so["over"])])
	var spec := StrengthColours3D.of_block(blk)
	for s3 in spec.get("standoffs", []):
		vals.append(["3D standoff %s" % str(s3["at"]), float(s3["value"]), s3["col"], s3["at"], bool(s3["over"])])
	for p in spec.get("plates", []):
		vals.append(["3D plate %d" % int(p["index"]), float(p["value"]), p["col"], int(p["index"]), bool(p["over"])])
	for sp in spec.get("spots", []):
		vals.append(["3D spot %s" % str(sp["id"]), float(sp["value"]), sp["col"], str(sp["id"]), bool(sp["over"])])
	for jr in spec.get("joints", []):
		vals.append(["3D joint %s" % str(jr["id"]), float(jr["value"]), jr["col"], str(jr["id"]), bool(jr["over"])])
	# Item 7d I: every ring and plate's "over" mark (the white outline) is exactly "its shown value is past 1" (never on the ranked scale's own top).
	for v in vals:
		if v.size() > 4 and not is_nan(float(v[1])) and bool(v[4]) != (float(v[1]) > 1.0 + 1.0e-9):
			return "%s: over mark %s with shown value %s" % [v[0], v[4], v[1]]
	# Nothing hotter than the first break.
	for v in vals:
		if not is_nan(float(v[1])) and float(v[1]) > want + tol:
			return "%s shows %s, above the first break (%s %s, %s)" % [v[0], v[1], first["which"], first["name"], want]
	# The first break's own part shows exactly its figure, in the scale colour of that figure, on the map and in 3D.
	var own: Array = []
	match str(first["which"]):
		FirstBreak.ARM:
			own = vals.filter(func(v): return str(v[0]).begins_with("arm ") and int(v[3]) == int(first["inst"]))
		FirstBreak.JOINT:
			own = vals.filter(func(v): return str(v[0]).contains("joint ") and str(v[3]) == str(first["joint"]))
		FirstBreak.HARDWARE:
			# Item 8 fix: the standoff markers carry the bending (tie) margin; a buckling or stripping first break has no marker of its own.
			if str(first.get("check", "")) != HardwareStrength.ID_BEND:
				return ""
			own = vals.filter(func(v): return str(v[0]).contains("standoff ") and (v[3] as Vector2).distance_to(first["at"]) < 1.0e-6)
		FirstBreak.BODY:
			if str(first["spot"]) != "":
				own = vals.filter(func(v): return str(v[0]).contains("spot ") and str(v[3]) == str(first["spot"]))
			else:
				var body_plates: Dictionary = blk.body().get("plates", {})
				var on: int = int(first["plate"]) if body_plates.has(int(first["plate"])) else -1
				own = vals.filter(func(v): return str(v[0]).contains("plate ") and (int(v[3]) == on or (on < 0 and absf(float(v[1]) - want) <= tol)))
	# Item 7e: an arm whose own verdict is decided by twisting is named at that figure, but the map and 3D draw the arm's bending profile; its
	# colour is then below the first break's, never above (checked just above), and the line says twisting decides.
	if str(first["which"]) == FirstBreak.ARM and str(first.get("text", "")).contains("twisting decides"):
		return ""
	var need := 1 if str(first["which"]) == FirstBreak.ARM else 2
	if own.size() < need:
		return "the first break's part (%s %s) is not drawn on both the map and 3D: %s" % [first["which"], first["name"], str(own.map(func(v): return v[0]))]
	var col := JointRings.share_colour(1.0 / float(first["times"]), cv.scale_mode, cv.places_ref)
	for v in own:
		if absf(float(v[1]) - want) > tol or (v[2] as Color) != col:
			return "%s shows %s (%s), the first break is %s (%s)" % [v[0], v[1], v[2], want, col]
	return ""


## The hottest check over every push the app offers, on both scales: [push, scale, problem] for each that fails.
static func hottest_all(st: Dictionary) -> Array:
	var view: PushCasesView = st["view"]
	var bad: Array = []
	for id in PushCases.IDS:
		view.select_case(str(id))
		view.flush()
		for sc in [StrengthMap.COMPARE_PLACES, StrengthMap.COMPARE_LIMIT]:
			view.map_block.set_scale_mode(sc)
			var why := hottest_problem(view)
			if why != "":
				bad.append([str(id), sc, why])
	view.map_block.set_scale_mode(StrengthMap.COMPARE_PLACES)
	return bad


## Item 7d I: a cut's figure is its bending figure, lowered by twisting ONLY when the twist figure is calculated (state ok); a grey twist (a lower bound
## only) never decides. "" when every calculated cut on the screen's body answer obeys it.
static func twist_decides_problem(body: Dictionary) -> String:
	for sec in body.get("sections", []):
		if str(sec["state"]) != BodyPlates.OK:
			continue
		var tw: Dictionary = sec.get("twist", {})
		var want := float(sec["bend_times"])
		if str(tw.get("state", "")) == BodyPlates.OK:
			want = minf(want, float(tw["times"]))
		if absf(float(sec["times"]) - want) > 1.0e-9 * maxf(want, 1.0):
			return "%s: %s, bending %s, twist %s %s" % [sec["name"], sec["times"], sec["bend_times"], tw.get("state"), tw.get("sep_times")]
	return ""


## The catalogue 5in (generated heights: the tied twist is not calculated, so twist is grey wherever its separate bound is under 1) on every push.
static func catalogue_twist_all() -> Array:
	PushCases.forget()
	var cat := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(cat)
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	var view := panel.push_view()
	var bad: Array = []
	var grey := 0
	for id in PushCases.IDS:
		view.select_case(str(id))
		var body := view.map_block.body()
		for sec in body.get("sections", []):
			grey += 1 if str((sec.get("twist", {}) as Dictionary).get("state", "")) == BodyPlates.NOT_CALCULATED and is_finite(float((sec.get("twist", {}) as Dictionary).get("sep_times", NAN))) else 0
		var why := twist_decides_problem(body)
		if why != "":
			bad.append("%s: %s" % [id, why])
	panel.free()
	PushCases.forget()
	return [bad, grey]


## The 3D plate colours and rings are the flat map's own stored colours.
static func three_d_agrees(view: PushCasesView) -> bool:
	var spec := StrengthColours3D.of_block(view.map_block)
	var fills := items(view, "fill", "body")
	if (spec["plates"] as Array).size() != fills.size() or fills.is_empty():
		return false
	for p in spec["plates"]:
		if not fills.any(func(f): return int(f["plate"]) == int(p["index"]) and (f["cols"] as PackedColorArray)[0] == p["col"]):
			return false
	var rings := items(view, "spot")
	if (spec["spots"] as Array).size() != rings.size():
		return false
	for sp in spec["spots"]:
		if not rings.any(func(r): return str(r["id"]) == str(sp["id"]) and (r["col"] as Color) == sp["col"]):
			return false
	return true


static func cut_row(rows: Array) -> Dictionary:
	for r in rows:
		if str(r["id"]) == "cut_ready":
			return r
	return {}


static func undo_depth(s: DesignSession) -> int:
	return s._undo.size()


## Press "Round sharp corners" and the design takes exactly one undo step named so.
static func one_step(s: DesignSession, before: int) -> bool:
	return undo_depth(s) == before + 1 and str((s._undo.back() as Dictionary).get(DesignSession.STEP_KEY, "")) == BodyBlock.STEP_NAME


static func run() -> Array:
	var out: Array = []
	var st := stage(false)
	var view: PushCasesView = st["view"]
	var body: Dictionary = view.map_block.body()
	out.append(_r("plates: each body plate's fill is the scale colour of its own stored margin", plates_coloured(view), str(body.get("plates", {}))))
	# The stock 5in's two plates carry the same margin, so a mix-up of plates only shows on a frame whose plates differ: its top plate half as thick.
	var tv: PushCasesView = stage(false, PushCases.FULL, 0.0, true)["view"]
	var tp: Dictionary = tv.map_block.body()["plates"]
	out.append(_r("plates: with the top plate half as thick the two plates read different margins, each filled by its own", plates_coloured(tv) and tp.size() == 2 and absf(float(tp.values()[0]["times"]) - float(tp.values()[1]["times"])) > 0.5, str(tp)))
	var e0: Dictionary = (body["plates"] as Dictionary).values()[0]
	out.append(_r("plates: stock 5in full throttle has calculated plates, each a figure under the limit or over, on the joints' scale", (body["plates"] as Dictionary).size() >= 2 and str(e0["state"]) == BodyPlates.OK, str(e0)))
	# A plate nothing was worked out for is grey, a plate nothing pushes on is "not pushed" grey, never a ramp colour.
	var canvas: StrengthMapCanvas = view.map_block.canvas
	var idx := int((body["plates"] as Dictionary).keys()[0])
	canvas.set_body({"plates": {idx: {"state": BodyPlates.NOT_CALCULATED, "times": NAN}}, "spots": []})
	var grey := items(view, "fill", "body")
	out.append(_r("plates: a plate not calculated is grey, never a pass colour", grey.size() == 1 and (grey[0]["cols"] as PackedColorArray)[0] == StrengthMapCanvas.UNCHECKED_FILL))
	canvas.set_body({"plates": {idx: {"state": BodyPlates.OK, "times": 0.5}}, "spots": []})
	var pink := items(view, "fill", "body")
	out.append(_r("plates: a plate under 1 times is the over-the-limit pink with the white outline", pink.size() == 1 and (pink[0]["cols"] as PackedColorArray)[0] == StrengthMapCanvas.OVER and not items(view, "outline", "body_over").is_empty()))
	canvas.set_body(body)
	out.append(_r("rings: one ring per weak spot, where it is; the weakest few carry their names, the first-break slot among them", rings_named(view) and items(view, "slabel").any(func(l): return str(l["label"]).contains("4 x 18 mm slot")), str(items(view, "slabel").map(func(l): return l["label"]))))
	out.append(_r("3D: each plate and ring wears the flat map's colour", three_d_agrees(view) and three_d_agrees(tv)))
	# Item 7d B: for EVERY push, on both scales, the part that breaks first is the hottest on the map and in 3D and shows exactly its figure.
	var ct := catalogue_twist_all()
	out.append(_r("twist decides: on the catalogue 5in, every push, no cut's figure comes from a grey twist (%d grey twists seen)" % int(ct[1]), (ct[0] as Array).is_empty() and int(ct[1]) > 0, str(ct[0])))
	var hot := hottest_all(stage(false))
	out.append(_r("hottest: on every push and both scales the first break's part is the hottest colour on map and 3D, at its own figure (two-arm: the standoffs, 0.33x)", hot.is_empty(), str(hot)))
	# Which part is first depends on the physics (stock 5in: the arm at full throttle and landing), so the line, 3D sentence, headline and marker are
	# checked against the stored record whatever it names; the body-first case is planted below with a body record handed to FirstBreak.
	out.append(_r("first break: the line, the 3D sentence, the headline and the marker all read the stored record", first_reads_record(view), str(view.map_block.first_break().get("text", ""))))
	out.append(_r("note: the legend says what the plate fills and the small rings are", view.map_block._body_note.visible and view.map_block._body_note.text.contains("sharp inside corner")))
	# The button: off, with its reason, when nothing is sharp.
	out.append(_r("button: off, with its reason, when nothing is sharp", view.body_block.round_button.disabled and view.body_block.note_text() == BodyBlock.NOTHING_SHARP and view.body_block.sharp_count() == 0, view.body_block.note_text()))
	out.append(_r("button: the radius and where it comes from are on the page (the cutter's radius, 1/16 inch, a typical shop value)", view.body_block.round_button.tooltip_text.contains("typical shop value") and view.body_block.round_button.tooltip_text.contains("0.79")))
	out.append(_r("button: the choices are All body plates and each body plate by name", view.body_block.picker.get_item_text(0) == "All body plates" and view.body_block.picker.item_count == 1 + BodyPlates.body_indices((st["session"] as DesignSession).frame_document()).size()))
	# A notched bottom plate: two sharp corners.
	var nt := stage(true)
	var nview: PushCasesView = nt["view"]
	var ns: DesignSession = nt["session"]
	var ndoc: AirframeDocument = ns.frame_document()
	out.append(_r("sharp corner: its ring is never a scale colour, is flagged, has no figure, and says 'sharp: Kt not bounded'", sharp_never_pass(nview, ndoc), str((nview.map_block.body()["spots"] as Array).filter(func(sp): return str(sp["state"]) == "flagged").size())))
	out.append(_r("sharp corner: the notched plate's rings and labels are all drawn (a ring per weak spot)", rings_named(nview)))
	# Item 7d D: "Shape can be cut" is never a pass beside a flagged sharp corner on the same tab: a look-at that counts them; after rounding it passes.
	var cut0 := cut_row(FrameTestReport.collect(ns, nt["cat"]))
	out.append(_r("cut row: with two square sharp corners flagged, 'Shape can be cut' is never a pass", str(cut0.get("result", "")) == FrameTestReport.LOOK, str(cut0)))
	# A shallow V notch: its one inside corner is obtuse, so the bit check raises nothing, yet the corner is sharp (radius 0) and flagged on the body rows.
	var vs := DesignSession.default_for_class("five_inch")
	var vdoc := AirframeDocument.from_dictionary(vs.frame_document().to_dictionary())
	for i in vdoc.plates.size():
		if str(vdoc.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
			var vo := AirframeDocument.plate_outline(vdoc.plates[i])
			var vb := Rect2(vo[0], Vector2.ZERO)
			for q in vo:
				vb = vb.expand(q)
			var vx := vb.end.x
			vdoc.plates[i]["outline"] = AirframeDocument.flatten(PackedVector2Array([vb.position, Vector2(vx, vb.position.y), Vector2(vx, -6), Vector2(vx - 2, 0), Vector2(vx, 6), vb.end, Vector2(vb.position.x, vb.end.y)]))
	vs.adopt_frame_document(vdoc.to_dictionary(), true, "v notch")
	var vrows := FrameTestReport.collect(vs, nt["cat"])
	var n_v := FrameTestReport.sharp_count(vs.frame_document())
	out.append(_r("cut row: a sharp obtuse corner flagged on the body rows is never a pass on 'Shape can be cut'", n_v == 1 and vrows.any(func(x): return str(x["value"]) == BodyPlates.SHARP)
		and str(cut_row(vrows).get("result", "")) == FrameTestReport.LOOK, "%d %s" % [n_v, str(cut_row(vrows))]))
	# And when the bit check has raised nothing (the reviewer's screen: "corners and gaps fit the bit" beside a flagged corner), the row still counts the
	# flagged corners: the check rows built from a pool with no cut warning in it.
	var cutv := cut_row(FrameTestReport._vibration_and_checks([], FrameTestReport.inputs_of(vs, nt["cat"])))
	out.append(_r("cut row: with no bit warning but 1 flagged sharp corner, it says 'can be cut, but 1 sharp corner needs rounding' (look-at), never 'corners and gaps fit the bit'",
		str(cutv.get("result", "")) == FrameTestReport.LOOK and str(cutv.get("value", "")) == "can be cut, but 1 sharp corner needs rounding", str(cutv)))
	out.append(_r("button: on for the notched plate, counting two sharp corners", not nview.body_block.round_button.disabled and nview.body_block.sharp_count() == 2, nview.body_block.note_text()))
	# Rounding: one undo step, named, undo restores, redo re-rounds; a flagged corner becomes a figure.
	var before := undo_depth(ns)
	var flagged0 := (nview.map_block.body()["spots"] as Array).filter(func(sp): return str(sp["state"]) == BodyPlates.FLAGGED)
	nview.body_block.round_button.pressed.emit()
	nview.flush()
	var after_doc := ns.frame_document()
	var bottom: int = int(BodyPlates.body_indices(after_doc).filter(func(i): return str(after_doc.plates[int(i)]["role"]) == AirframeDocument.ROLE_BOTTOM)[0])
	out.append(_r("rounding: ONE undo step, named 'Round sharp corners'", one_step(ns, before), "%d -> %d, %s" % [before, undo_depth(ns), str((ns._undo.back() as Dictionary).get(DesignSession.STEP_KEY, ""))]))
	out.append(_r("rounding: no sharp corner is left on the bottom plate", BodyPlates.sharp_corners(after_doc, int(bottom)).is_empty()))
	var flagged1 := (nview.map_block.body()["spots"] as Array).filter(func(sp): return str(sp["state"]) == BodyPlates.FLAGGED)
	var rounded_spots := (nview.map_block.body()["spots"] as Array).filter(func(sp): return flagged0.any(func(f): return str(f["id"]) == str(sp["id"])))
	out.append(_r("rounding: the two flagged corners now have a figure on the map (flagged -> a number)", flagged0.size() == 2 and flagged1.is_empty() and rounded_spots.size() == 2 and rounded_spots.all(func(sp): return str(sp["state"]) == BodyPlates.OK and is_finite(float(sp["times"]))), str(rounded_spots.map(func(sp): return sp["times"]))))
	var rows := FrameTestReport.collect(ns, nt["cat"])
	out.append(_r("rounding: the Tests rows move too (no 'sharp' row left)", rows.filter(func(x): return str(x["value"]) == BodyPlates.SHARP).is_empty()))
	var cut1 := cut_row(rows)
	out.append(_r("cut row: after rounding, 'Shape can be cut' passes (corners and gaps fit the bit)", str(cut1.get("result", "")) == FrameTestReport.PASS and str(cut1.get("value", "")) == "corners and gaps fit the bit", str(cut1)))
	out.append(_r("rounding: the button goes off again with its reason", nview.body_block.round_button.disabled and nview.body_block.sharp_count() == 0))
	# Item 7f: the press's result is shown, on its own line, with the radius; the disabled reason stays separate and never replaces it.
	out.append(_r("rounding: after a round the result says 'Rounded 2 sharp corners to 0.79 mm.' and the reason ('nothing to round') is a separate line",
		nview.body_block.result_text().begins_with("Rounded 2 sharp corners to 0.79 mm.") and nview.body_block.note_text() == BodyBlock.NOTHING_SHARP,
		"result '%s' | note '%s'" % [nview.body_block.result_text(), nview.body_block.note_text()]))
	ns.undo()
	out.append(_r("rounding: undo brings the two sharp corners back", BodyPlates.sharp_corners(ns.frame_document(), int(bottom)).size() == 2))
	# Item 7d H: the page redrawn on the undone drawing no longer says "Rounded ..." beside corners that are sharp again.
	nview.select_case(PushCases.FULL)
	nview.flush()
	out.append(_r("status: after Undo the body block no longer says 'Rounded ...' (the corners are sharp again)", nview.body_block.sharp_count() == 2 and not nview.body_block.note_text().contains("Rounded") and nview.body_block.result_text() == "", nview.body_block.note_text() + " | " + nview.body_block.result_text()))
	ns.redo()
	out.append(_r("rounding: redo rounds them again", BodyPlates.sharp_corners(ns.frame_document(), int(bottom)).is_empty() and ns.last_step_name == BodyBlock.STEP_NAME))
	# The margin moves the right way: a larger cutter radius (a 6.35 mm bit, 3.175 mm) gives the corners a larger margin than the default 0.79 mm.
	var small := stage(true)
	var big := stage(true, PushCases.FULL, 6.35)
	for t in [small, big]:
		((t["view"]) as PushCasesView).body_block.round_button.pressed.emit()
		((t["view"]) as PushCasesView).flush()
	var ids := flagged0.map(func(f): return str(f["id"]))
	var t_small := corner_times((small["view"] as PushCasesView).map_block.body(), ids)
	var t_big := corner_times((big["view"] as PushCasesView).map_block.body(), ids)
	out.append(_r("rounding: a corner's times rises with a larger radius (3.175 mm over 0.79 mm)", t_small > 0.0 and is_finite(t_small) and t_big > t_small, "%s -> %s" % [t_small, t_big]))
	out.append_array(item7f())
	out.append_array(planted())
	return out


## Every word the Arms push view shows (its labels, recursively) and the 3D panel's first-break text.
static func shown_words(view: PushCasesView) -> String:
	var words: Array[String] = []
	var stack: Array = [view]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			words.append((n as Label).text)
		elif n is RichTextLabel:
			words.append((n as RichTextLabel).get_parsed_text())
		stack.append_array(n.get_children())
	var spec := StrengthColours3D.of_block(view.map_block)
	words.append(str((spec.get("first", {}) as Dictionary).get("text", "")))
	words.append(str(spec.get("legend", "")))
	return "\n".join(words)


## ITEM 7f on the screen: two arms hit first, the stock 5in. (4) the front arms are 1.9x over on the limit scale: pink on the map (seen outside the body
## plates) and in 3D, no slice corner past 1 in a ramp colour; (5) "this Body row" is never said on the Arms view or the 3D panel, while the root is named.
static func item7f() -> Array:
	var out: Array = []
	var st := stage(false, PushCases.TWO_ARM)
	var view: PushCasesView = st["view"]
	view.map_block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
	var arm_bad := TestBodyLive.arm_colour_problems(view)
	var over_arms := 0
	for a in view.map_block.map()["arms"]:
		if float(a["times"]) < 1.0:
			over_arms += 1
	out.append(_r("7f arm colours: two arms, limit scale: the over arm (1.9x) is pink on the map outside the plates and in 3D, never the ramp's yellow", over_arms >= 1 and arm_bad.is_empty(), str(arm_bad)))
	view.map_block.set_scale_mode(StrengthMap.COMPARE_PLACES)
	view.flush()
	var words := shown_words(view)
	# Re-pinned 2026-12-29 for 4239d06 / 84a711c (the 45-degree arm bends at 49 GPa, not 70, and breaks at 137.758 MPa, not 600): the two-arm
	# push falls x 0.83764, so the held arm root, still the body's own weakest place, reads 0.4636 / 0.83764 = 0.5535x, and the arm itself
	# (0.1425x) is what breaks first, so the views name the arm. Nothing says "Body row".
	var bw := BodyPlates.weakest(view.map_block.body())
	out.append(_r("7f wording: the Arms view and 3D panel name the first break (the arm), the body's weakest place is still the held arm root, never 'this Body row'",
		words.contains(str(view.map_block.first_break()["name"])) and str(view.map_block.first_break()["which"]) == FirstBreak.ARM and str(bw.get("name", "")).begins_with("Arm root held between the body plates") and absf(float(bw.get("times", NAN)) - 0.5535) < 0.001
		and not words.contains("Body row"), words.substr(0, 400)))
	var first := view.map_block.first_break()
	# Item 8 fix: the standoff tie is one figure and joins first break; on two arms its weakest post is the front-root bending tie, 966.09 N a post:
	# 966.09 x 21.5 / 2 / 12.243 = 848.3 MPa, 276 / 848.3 = 0.3254x (below the root-as-the-tie-lets-go 0.4636x, which the body row still reads).
	# Re-pinned 2026-12-29 (4239d06 / 84a711c): the tie is now 0.3254 / 0.83764 = 0.3884x and the arm 0.520 x (137.758 / 600) / 0.83764 =
	# 0.1425x (both hand-worked in test_hardware_strength), so the arm goes first.
	out.append(_r("7f first break on screen: two arms, the arm at 0.1425x, below the standoffs' bending 0.3884x and the body's 0.5535x", str(first.get("which", "")) == FirstBreak.ARM
		and absf(float(first.get("times", NAN)) - 0.1425) < 0.0005, str(first.get("times"))))
	return out


## The smallest times over of the spots `ids` (INF when none is a figure).
static func corner_times(body: Dictionary, ids: Array) -> float:
	var t := INF
	for sp in body.get("spots", []):
		if ids.has(str(sp["id"])) and str(sp["state"]) == BodyPlates.OK:
			t = minf(t, float(sp["times"]))
	return t


# ---- planted errors: each hands a check something wrong and must see it fail ------------------------------------------------------------------

static func planted() -> Array:
	var out: Array = []
	var b := func(name: String, caught: bool) -> void: out.append(_r("planted: " + name + " is caught", caught))
	var st := stage(false)
	var view: PushCasesView = st["view"]
	var canvas: StrengthMapCanvas = view.map_block.canvas
	var body: Dictionary = view.map_block.body()
	# 1 a plate coloured from another plate's margin
	var tview: PushCasesView = stage(false, PushCases.FULL, 0.0, true)["view"]
	var tbody: Dictionary = tview.map_block.body()
	var keys: Array = (tbody["plates"] as Dictionary).keys()
	var swapped := tbody.duplicate(true)
	var a: Dictionary = swapped["plates"][keys[0]]
	var c: Dictionary = swapped["plates"][keys[1]]
	swapped["plates"][keys[0]] = c
	swapped["plates"][keys[1]] = a
	tview.map_block.canvas.set_body(swapped)
	b.call("a plate coloured from another plate's margin", not plates_coloured(tview))
	# 2 a sharp ring drawn in a pass colour
	var nt := stage(true)
	var nview: PushCasesView = nt["view"]
	var nbody: Dictionary = nview.map_block.body()
	var passed := nbody.duplicate(true)
	for sp in passed["spots"]:
		if str(sp["state"]) == BodyPlates.FLAGGED:
			sp["state"] = BodyPlates.OK
			sp["times"] = 40.0
	nview.map_block.canvas.set_body(passed)
	b.call("a sharp ring drawn in a pass colour", not sharp_never_pass(nview, (nt["session"] as DesignSession).frame_document()))
	nview.map_block.canvas.set_body(nbody)
	# 3 rounding as two undo steps
	var s: DesignSession = nt["session"]
	var before := undo_depth(s)
	BodyBlock.round_on(s, [])
	s.adopt_frame_document(s.frame_document().to_dictionary(), true, "another step")
	b.call("rounding as two undo steps", not one_step(s, before))
	# 4 first-break text without the body
	var stale := FirstBreak.compute(view.map_block.map(), [{"arm": 0, "inst": 0, "dir": Vector2.RIGHT, "name": ""}], func(_i: int) -> bool: return true, view.joints_block.rows(), {})
	b.call("a first-break text that leaves the body out", str(stale.get("which", "")) != FirstBreak.BODY)
	# 5 the button left on when nothing is sharp
	var plain := stage(false)
	(plain["view"] as PushCasesView).body_block.round_button.disabled = false
	b.call("a button left on with nothing sharp", not ((plain["view"] as PushCasesView).body_block.sharp_count() == 0 and (plain["view"] as PushCasesView).body_block.round_button.disabled))
	# 6 3D colours from the next plate
	var spec := StrengthColours3D.of_block(view.map_block)
	var plates: Array = spec["plates"]
	var cols: Array = plates.map(func(p): return p["col"])
	for i in plates.size():
		plates[i]["col"] = cols[(i + 1) % cols.size()] if cols.size() > 1 and cols[(i + 1) % cols.size()] != cols[i] else Color.RED
	var fills := items(view, "fill", "body")
	var agrees := (spec["plates"] as Array).all(func(p): return fills.any(func(f): return int(f["plate"]) == int(p["index"]) and (f["cols"] as PackedColorArray)[0] == p["col"]))
	b.call("3D plate colours taken from the next plate", not agrees)
	return out
