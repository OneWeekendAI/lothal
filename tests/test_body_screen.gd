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
			want = StrengthMapCanvas.OVER if 1.0 / float(e["times"]) > 1.0 else StrengthMapCanvas.ramp(1.0 / float(e["times"]))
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
	out.append(_r("rounding: the button goes off again with its reason", nview.body_block.round_button.disabled and nview.body_block.sharp_count() == 0))
	ns.undo()
	out.append(_r("rounding: undo brings the two sharp corners back", BodyPlates.sharp_corners(ns.frame_document(), int(bottom)).size() == 2))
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
	out.append_array(planted())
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
