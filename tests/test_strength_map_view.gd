class_name TestStrengthMapView
extends RefCounted
## The strength map's screen (frame work item 4): colours, scales, legend, pins, list, hover, sizes. Part of the "strength map" suite.
## Checks that the real screen passes are static functions, so the planted section can hand each one something wrong.

const BG := Color(0.145, 0.160, 0.195)


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("strength map: " + name, ok, detail)


static func sections() -> Dictionary:
	var s := {}
	s["colours"] = _colours()
	s["scales"] = _scales()
	s["controls"] = _controls()
	s["pins and list"] = _pins()
	s["no map"] = _no_map()
	s["sizes"] = _sizes()
	s["one verdict and controls"] = _verdicts()
	s["pins beside"] = _pins_beside()
	s["planted: screen"] = _planted()
	return s


# ---- checks -------------------------------------------------------------------------------------------------------------

static func lum_rises(stops: Array) -> bool:
	for i in range(1, stops.size()):
		if StrengthMapCanvas.luminance(stops[i]) <= StrengthMapCanvas.luminance(stops[i - 1]):
			return false
	return true


static func contrast_ok(c: Color, bg: Color, minimum: float = 3.0) -> bool:
	return StrengthMapCanvas.contrast(c, bg) >= minimum


## Machado et al. 2009, severity 1.0, applied in linear light.
static func simulate(c: Color, m: Array) -> Color:
	var lin := func(x: float) -> float: return x / 12.92 if x <= 0.04045 else pow((x + 0.055) / 1.055, 2.4)
	var v := [lin.call(c.r), lin.call(c.g), lin.call(c.b)]
	var o := []
	for row in m:
		o.append(clampf(float(row[0]) * v[0] + float(row[1]) * v[1] + float(row[2]) * v[2], 0.0, 1.0))
	return Color(o[0], o[1], o[2])


const PROTAN := [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
const DEUTAN := [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]


static func apart(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2.0) + pow(a.g - b.g, 2.0) + pow(a.b - b.b, 2.0))


static func legend_ok(text: String, mode: String, peak_text: String) -> bool:
	if mode == StrengthMap.COMPARE_LIMIT:
		# Item 8b: each part is coloured against its own limit (carbon, aluminium): no single MPa figure may stand at 100%.
		return text.contains("Compared with the limit") and text.contains("0%") and text.contains("100%") and text.contains("over the limit") and text.contains("not checked yet") \
			and text.contains("its own limit") and not text.contains("MPa")
	return text.contains("arms' most stressed place") and text.contains(peak_text) and text.contains("not checked yet") and not text.contains("over the limit")


static func pins_apart(positions: Array, radius: float) -> bool:
	for i in positions.size():
		for j in range(i + 1, positions.size()):
			if (positions[i] as Vector2).distance_to(positions[j]) < radius * 2.0 - 0.01:
				return false
	return true


static func unchecked_plain(colour_of: Callable) -> bool:
	var c: Color = colour_of.call(NAN)
	for i in 21:
		if c.is_equal_approx(StrengthMapCanvas.ramp(float(i) / 20.0)):
			return false
	return not c.is_equal_approx(StrengthMapCanvas.OVER)


static func fits(width: float, limit: float) -> bool:
	return width > 0.0 and width <= limit


static func _panel(class_id: String) -> ArmsDetails:
	PushCases.forget()
	var b := DesignSession.default_for_class(class_id).build(PartsCatalog.load_default())
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	panel.push_view().flush()
	return panel


# ---- sections -----------------------------------------------------------------------------------------------------------

static func _colours() -> Array:
	var out: Array = []
	var stops: Array = StrengthMapCanvas.STOPS
	out.append(_r("the ramp gets lighter at every step (it reads in greyscale and for colour-blind eyes)", lum_rises(stops)))
	var samples: Array = []
	for i in 33:
		samples.append(StrengthMapCanvas.ramp(float(i) / 32.0))
	out.append(_r("and stays lighter at every one of 33 samples between the stops", lum_rises(samples)))
	for i in stops.size():
		out.append(_r("ramp stop %d is at least 3:1 against the panel and the drawing's ground" % i, contrast_ok(stops[i], BG) and contrast_ok(stops[i], LothalTheme.SURFACE_BASE), "%.2f" % StrengthMapCanvas.contrast(stops[i], BG)))
	out.append(_r("the over-the-limit colour is at least 3:1 against the panel", contrast_ok(StrengthMapCanvas.OVER, BG), ""))
	for sim in [["protanopia", PROTAN], ["deuteranopia", DEUTAN]]:
		var ok := true
		var worst := 9.0
		for i in 4:
			var a := simulate(stops[i], sim[1])
			var b := simulate(stops[i + 1] if i < 3 else StrengthMapCanvas.OVER, sim[1])
			worst = minf(worst, apart(a, b))
			ok = ok and apart(a, b) > 0.12
		out.append(_r("seen with %s, neighbouring ramp stops and the over-limit colour stay apart (smallest gap %.2f)" % [sim[0], worst], ok))
	out.append(_r("a place that is not checked is never given a ramp or over-limit colour", unchecked_plain(func(v: float) -> Color: return StrengthMapCanvas.new().colour_of(v))))
	out.append(_r("the hatch ink of 'not checked yet' is readable against the ground", contrast_ok(StrengthMapCanvas.UNCHECKED_HATCH, LothalTheme.SURFACE_BASE, 3.0), ""))
	return out


static func _scales() -> Array:
	var out: Array = []
	var panel := _panel("five_inch")
	var view := panel.push_view()
	view.select_case(PushCases.FULL)
	var block := view.map_block
	var map: Dictionary = block.map()
	var peak: float = float(map["frame_peak_mpa"])
	out.append(_r("the map is shown for the 5 inch and starts on 'compare places'", block.shown() and block.effective_scale() == StrengthMap.COMPARE_PLACES and block.places_button.button_pressed, block.rendered_text()))
	# Item 7d B: when a joint or a body place goes before the arms (the catalogue 5in at full throttle: its top plate's pocket), the places scale ranks every
	# part against that place, and the legend says so and names it; with the arms first it is the arms' most stressed place, as before.
	var first0 := block.first_break()
	var lt := block.legend_text()
	# The legend writes two decimals under 10 MPa (battery item 2a took this peak to 9.66).
	var peak_text := ("%.1f" if peak >= 10.0 else "%.2f") % peak
	var legend_places := legend_ok(lt, StrengthMap.COMPARE_PLACES, peak_text) if str(first0.get("which", "")) == FirstBreak.ARM else \
		(lt.contains("Compared with the place that goes first") and lt.contains(str(first0.get("name", "?"))) and lt.contains("not checked yet") and not lt.contains("over the limit"))
	out.append(_r("places: the legend says so and gives its end value (the arms' most stressed place, %.1f MPa, or the place that goes first when it is not an arm: %s)" % [peak, str(first0.get("name", ""))], legend_places, lt))
	var prof: Dictionary = map["arms"][0]["profile"]
	var last := (prof["stress_mpa"] as PackedFloat64Array).size() - 1
	var spread_places := StrengthMap.value_at(prof, 0, StrengthMap.COMPARE_PLACES, peak) - StrengthMap.value_at(prof, last, StrengthMap.COMPARE_PLACES, peak)
	var top_limit := StrengthMap.value_at(prof, 0, StrengthMap.COMPARE_LIMIT, peak)
	# 45 deg weave fix: the bound was 10% against 600 MPa; the 45-deg arms are rated at 77.911 MPa, so full throttle uses 13% of the limit.
	out.append(_r("full throttle: on 'places' the pattern spans most of the ramp (%.2f), on the limit scale the whole arm is under %.0f%% (a blank map)" % [spread_places, top_limit * 100.0 + 1.0], spread_places > 0.5 and top_limit < 0.2, "%s %s" % [spread_places, top_limit]))
	block.limit_button.pressed.emit()
	out.append(_r("pressing 'with the limit' switches the drawing and the legend (0% to 100%, over the limit, not checked)", block.effective_scale() == StrengthMap.COMPARE_LIMIT and block.canvas.scale_mode == StrengthMap.COMPARE_LIMIT and legend_ok(block.legend_text(), StrengthMap.COMPARE_LIMIT, ""), block.legend_text()))
	out.append(_r("the scale chosen is remembered with the push (one state): a new page opens on it", str(PushCases.remembered().get("map_scale", "")) == StrengthMap.COMPARE_LIMIT, ""))
	view.select_case(PushCases.ONE_ARM)
	var over_map: Dictionary = view.map_block.map()
	var over_prof: Dictionary = over_map["arms"][0]["profile"]
	var any_over := false
	var plain := true
	for i in (over_prof["stress_mpa"] as PackedFloat64Array).size():
		var v := StrengthMap.value_at(over_prof, i, StrengthMap.COMPARE_LIMIT, 1.0)
		if v > 1.0:
			any_over = true
			plain = plain and view.map_block.canvas.colour_of(v).is_equal_approx(StrengthMapCanvas.OVER)
	out.append(_r("the one-arm landing is over the limit somewhere on the 5 inch, and that place is drawn in the over-limit colour (and outlined)", any_over and plain))
	out.append(_r("an over-limit place is a different colour from the top of the ramp", not StrengthMapCanvas.OVER.is_equal_approx(StrengthMapCanvas.ramp(1.0))))
	view.map_block.places_button.pressed.emit()
	var in_places := true
	for i in (over_prof["stress_mpa"] as PackedFloat64Array).size():
		in_places = in_places and not view.map_block.canvas.colour_of(StrengthMap.value_at(over_prof, i, StrengthMap.COMPARE_PLACES, float(over_map["frame_peak_mpa"]))).is_equal_approx(StrengthMapCanvas.OVER)
	out.append(_r("on 'places' nothing is ever drawn as over the limit", in_places))
	panel.free()
	PushCases.forget()
	return out


static func _controls() -> Array:
	var out: Array = []
	var panel := _panel("five_inch")
	var view := panel.push_view()
	var block := view.map_block
	out.append(_r("the real controls exist: two scale buttons, a canvas, one row per listed place", block.places_button != null and block.limit_button != null and block.canvas != null and block.rows().size() >= 1))
	var first := float(block.map()["points"][0]["stress_mpa"])
	view.select_case(PushCases.LANDING)
	var landed := float(block.map()["points"][0]["stress_mpa"])
	out.append(_r("the map follows the case chosen in 'Push the arms': a flat landing is a harder push than full throttle", landed > first * 5.0, "%s -> %s" % [first, landed]))
	var ans: Dictionary = view.answer()
	var res: Dictionary = ans["arms"][int(ans["worst"])]["result"]
	out.append(_r("one state: the map's first place is the answer's own highest stress (%.1f MPa) and place" % float(res["stress_mpa"]), absf(float(block.map()["points"][0]["stress_mpa"]) - float(res["stress_mpa"])) < 1.0e-9 * float(res["stress_mpa"]), ""))
	view.set_input("drop_cm", 20.0)
	out.append(_r("typing a drop height moves the map with it", float(block.map()["points"][0]["stress_mpa"]) < landed, str(block.map()["points"][0]["stress_mpa"])))
	var before := block.map()
	view.flush()
	view._draw()
	out.append(_r("it is worked out once per change: drawing again with nothing changed keeps the stored map", is_same(before, block.map())))
	var bare_doc := TestArmAll._doc(-1)
	var bare_arms := PushCases.plate_arms(bare_doc, ArmStrength.shared_materials())
	for a in bare_arms:
		a["beam"].material_id = "no_such_material"
	var bare := PushCasesView.new()
	PushCases.forget()
	PushCases.remember(StrengthMapBlock.SCALE_KEY, StrengthMap.COMPARE_LIMIT)
	bare.show_for(func() -> Dictionary: return PushCases.context_of(0.6, 4, 40.0, 0.05), func() -> Array: return bare_arms, func() -> Dictionary: return {"document": bare_doc, "specs": {}})
	bare.flush()
	out.append(_r("a material with no strength figure: 'with the limit' is off and the drawing falls back to 'places'", bare.map_block.limit_button.disabled and bare.map_block.effective_scale() == StrengthMap.COMPARE_PLACES, str(bare.map_block.why_text())))
	bare.free()
	panel.free()
	PushCases.forget()
	return out


static func _pins() -> Array:
	var out: Array = []
	var panel := _panel("five_inch")
	var view := panel.push_view()
	view.select_case(PushCases.LANDING)
	var block := view.map_block
	var canvas := block.canvas
	canvas.size = Vector2(520, 290)
	canvas.set_data(block.map(), block.shapes(), canvas.scale_mode)
	var pts: Array = block.map()["points"]
	var pins: Array = []
	for pt in pts:
		pins.append(canvas.pin_px(int(pt["n"])))
	out.append(_r("every listed place has a pin and the first is the place that breaks first", pins.size() == pts.size() and int(pts[0]["n"]) == 1 and float(pts[0]["share_limit"]) >= float(pts[pts.size() - 1]["share_limit"]), str(pins.size())))
	out.append(_r("no two pins sit on each other", pins_apart(pins, StrengthMapCanvas.PIN_RADIUS), str(pins)))
	var inside := true
	for p in pins:
		inside = inside and (p as Vector2).x >= StrengthMapCanvas.PIN_RADIUS and (p as Vector2).y >= StrengthMapCanvas.PIN_RADIUS and (p as Vector2).x <= 520.0 - StrengthMapCanvas.PIN_RADIUS and (p as Vector2).y <= 290.0 - StrengthMapCanvas.PIN_RADIUS
	out.append(_r("every pin is inside the drawing's box", inside, str(pins)))
	for n in range(1, pts.size() + 1):
		block.select(1)
		block.row_nodes()[n - 1].picked.emit()
		out.append(_r("clicking row %d marks its pin on the drawing and reads its place" % n, block.picked() == n and canvas.picked == n and block.readout_text().begins_with("%d " % n), block.readout_text()))
	block.select(1)
	canvas.pin_clicked.emit(2 if pts.size() > 1 else 1)
	out.append(_r("clicking a pin picks its row", block.picked() == (2 if pts.size() > 1 else 1)))
	var pin2 := canvas.pin_px(2 if pts.size() > 1 else 1)
	out.append(_r("a pin is found at its own pixel and not far from it", canvas.pin_at(pin2) == (2 if pts.size() > 1 else 1) and canvas.pin_at(pin2 + Vector2(40, 40)) == 0))
	var crowded: Dictionary = block.map().duplicate(true)
	for extra in 2:
		var twin: Dictionary = (crowded["points"][0] as Dictionary).duplicate()
		twin["n"] = (crowded["points"] as Array).size() + 1
		(crowded["points"] as Array).append(twin)
	canvas.set_data(crowded, block.shapes(), canvas.scale_mode)
	var stacked: Array = []
	for pt in crowded["points"]:
		stacked.append(canvas.pin_px(int(pt["n"])))
	out.append(_r("three pins asked for the very same spot are moved apart, each still tied to it by a line", pins_apart(stacked, StrengthMapCanvas.PIN_RADIUS), str(stacked)))
	canvas.set_data(block.map(), block.shapes(), canvas.scale_mode)
	# Hover and click a spot on an arm; and on a plate that is not checked.
	var inst: Dictionary = block.shapes()["insts"][0]
	var mid := canvas.to_px(StrengthMapShapes.point_on(inst, 40.0))
	var spot := canvas.spot_at(mid)
	out.append(_r("a spot on an arm's free length is found, 40 mm from the grip, and read with its stress and times over", int(spot.get("arm", -1)) == 0 and absf(float(spot.get("s_mm", 0.0)) - 40.0) < 1.0, str(spot)))
	canvas.spot_hovered.emit(spot)
	var said := block.readout_text()
	# 45 deg weave fix: at 77.911 MPa the 45-deg arm reads "could break (N times too hard)" at this spot, not "times over".
	out.append(_r("hovering reads position, width left, stress and times over", said.contains("from the grip") and said.contains("left") and said.contains("MPa") and (said.contains("times over") or said.contains("times too hard")), said))
	canvas.spot_hovered.emit({})
	out.append(_r("leaving the drawing goes back to the chosen place", block.readout_text().begins_with("%d " % block.picked()), block.readout_text()))
	var plate_px := canvas.to_px(Vector2(0, 0))
	out.append(_r("the centre plate (not checked yet) gives no spot and no reading", canvas.spot_at(plate_px).is_empty(), str(canvas.spot_at(plate_px))))
	var held_px := canvas.to_px((inst["origin"] as Vector2) - (inst["dir"] as Vector2) * 8.0)
	out.append(_r("the held part of an arm (behind the grip) gives no spot either", canvas.spot_at(held_px).is_empty(), str(canvas.spot_at(held_px))))
	panel.free()
	PushCases.forget()
	return out


static func _no_map() -> Array:
	var out: Array = []
	var whoop := _panel("tiny_whoop")
	var wb := whoop.push_view().map_block
	out.append(_r("a moulded frame shows no map and says why", not wb.shown() and wb.why_text().begins_with("No strength map") and wb.why_text().contains("moulded"), wb.why_text()))
	whoop.free()
	var view := PushCasesView.new()
	PushCases.forget()
	view.show_for(func() -> Dictionary: return PushCases.context_of(0.6, 4, 40.0, 0.05), func() -> Array: return [TestStrengthMap.arm_of([0.012, 0.012, 0.012, 0.012, 0.012])], func() -> Dictionary: return {"document": null, "specs": {}})
	view.flush()
	out.append(_r("a frame with no drawing shows no map and says so", not view.map_block.shown() and view.map_block.why_text().contains("no drawing"), view.map_block.why_text()))
	view.free()
	var tube_b := TestTubeBeam._tube_build(620.0, [])
	var tp := ArmsDetails.new()
	tp.render(AirframeDocument.from_catalog_frame(tube_b.frame))
	tp.render_tube(tube_b.frame, tube_b)
	tp.push_view().flush()
	var tb := tp.push_view().map_block
	out.append(_r("a tube frame is mapped: its arms are drawn as bars, four of them, each cut in slices", tb.shown() and bool(tb.shapes()["tube"]) and (tb.shapes()["insts"] as Array).size() == 4 and (tb.shapes()["slices"] as Array).size() > 4, tb.rendered_text()))
	out.append(_r("a tube frame's list names the tube's root first", tb.rows().size() >= 1 and str(tb.rows()[0][0]) == "1", str(tb.rows())))
	tp.free()
	PushCases.forget()
	return out


static func _sizes() -> Array:
	var out: Array = []
	for class_id in ["five_inch", "tiny_whoop"]:
		var panel := _panel(class_id)
		var view := panel.push_view()
		for id in PushCases.IDS:
			view.select_case(id)
			var w := view.map_block.get_combined_minimum_size().x
			out.append(_r("%s, %s: the map block is at most the page's text column wide (%.0f px of %d)" % [class_id, id, w, Tpl.TEXT_MAX_W], fits(w, float(Tpl.TEXT_MAX_W) + 1.0), "%.0f" % w))
		panel.free()
	var panel2 := _panel("five_inch")
	var block := panel2.push_view().map_block
	var row_w := 0.0
	for w in StrengthMapBlock.COL_W:
		row_w += float(w)
	out.append(_r("a list row is exactly as wide as its columns, so none can run past the edge", absf(block.row_nodes()[0].get_combined_minimum_size().x - row_w) < 0.01, "%s" % block.row_nodes()[0].get_combined_minimum_size()))
	out.append(_r("the list's columns add up to less than the text column", row_w <= float(Tpl.TEXT_MAX_W), "%.0f" % row_w))
	for dims in [Vector2(520, 290), Vector2(340, 290), Vector2(240, 290)]:
		block.canvas.size = dims
		block.canvas.set_data(block.map(), block.shapes(), block.canvas.scale_mode)
		var pins: Array = []
		for pt in block.map()["points"]:
			pins.append(block.canvas.pin_px(int(pt["n"])))
		var inside := true
		for p in pins:
			inside = inside and (p as Vector2).x >= 0.0 and (p as Vector2).y >= 0.0 and (p as Vector2).x <= dims.x and (p as Vector2).y <= dims.y
		out.append(_r("a drawing box %dx%d keeps every pin inside it" % [int(dims.x), int(dims.y)], inside, str(pins)))
		out.append(_r("and keeps the pins off each other (the drawing is small there, so they are moved apart)", pins_apart(pins, StrengthMapCanvas.PIN_RADIUS), str(pins)))
	panel2.free()
	PushCases.forget()
	return out


static func _verdicts() -> Array:
	var out: Array = []
	var panel := _panel("five_inch")
	var view := panel.push_view()
	var block := view.map_block
	# One function gives the words: the headline's "could break" is the map's list and line too (a landing is an upper-limit case).
	view.select_case(PushCases.LANDING)
	view.set_input("drop_cm", 400.0)
	var times := float(view.answer()["arms"][int(view.answer()["worst"])]["result"]["times"])
	var word := str(PushCases.times_figure(times, true)["value"])
	out.append(_r("landing: the headline says '%s' and so does the map's first row and its reading" % word, word == "could break" and str(block.rows()[0][5]).contains(word) and block.readout_text().contains(word), "%s | %s | %s" % [word, block.rows()[0][5], block.readout_text()]))
	# A push of exactly the arm's breaking load is 'right at its limit' in both places, not 'breaks' in one.
	view.select_case(PushCases.OWN)
	view.set_input("own_n", 10.0)
	var t10 := float(view.answer()["arms"][0]["result"]["times"])
	view.set_input("own_n", 10.0 * t10 * 1.0004)
	var tl := float(view.answer()["arms"][0]["result"]["times"])
	out.append(_r("a push at the limit: 'right at its limit' in the headline, the list and the reading (times %.5f)" % tl, str(PushCases.times_figure(tl)["value"]) == "right at its limit" and str(block.rows()[0][5]).contains("right at its limit") and block.readout_text().contains("right at its limit"), "%s | %s" % [block.rows()[0][5], block.readout_text()]))
	out.append(_r("the verdict words are one function's: 0.74 breaks, 0.74 could break in an upper-limit case, 0.998 right at its limit, 2 holds, no strength figure", PushCases.verdict(0.74) == "breaks" and PushCases.verdict(0.74, true, true) == "could break" and PushCases.verdict(0.998) == "right at its limit" and PushCases.verdict(2.0) == "holds" and PushCases.verdict(2.0, false) == "no strength figure" and PushCases.verdict(INF) == "no push"))
	# One arm hits first: only that arm is pushed; the others are not coloured and are said to be not pushed.
	view.select_case(PushCases.ONE_ARM)
	var canvas := block.canvas
	canvas.size = Vector2(520, 290)
	canvas.set_data(block.map(), block.shapes(), canvas.scale_mode)
	var pushed := canvas.pushed_inst()
	var insts: Array = block.shapes()["insts"]
	var others_ok := pushed >= 0 and insts.size() == 4
	var found_pushed := false
	var found_other := false
	for i in insts.size():
		var spot := canvas.spot_at(canvas.to_px(StrengthMapShapes.point_on(insts[i], 40.0)))
		if i == pushed:
			found_pushed = not spot.is_empty()
		elif not spot.is_empty():
			found_other = true
	out.append(_r("one arm hits first: one arm of four is pushed, the pushed arm gives a reading and none of the other three does", others_ok and found_pushed and not found_other, "pushed %d, found %s %s" % [pushed, found_pushed, found_other]))
	out.append(_r("one arm hits first: the legend says 'not pushed' and every listed place is on the pushed arm", block.legend_text().contains("not pushed") and block.map()["points"].all(func(p): return int(p["arm"]) == int(block.map()["pushed_arm"])), block.legend_text()))
	view.select_case(PushCases.LANDING)
	out.append(_r("a landing pushes every arm (no 'not pushed' in the legend) and says the legs are not worked in", not block.legend_text().contains("not pushed") and canvas.pushed_inst() == -1, block.legend_text()))
	# Pull-out and the sideways push show what 0 means.
	view.select_case(PushCases.PULL)
	var twr := float(view._ctx["twr"])
	out.append(_r("pull-out shows the pull used (%.2f g), not 0.0, and what is remembered is still 0 (the build's own limit)" % twr, absf(view.shown_value("pull_g") - twr) < 0.006 and float(PushCases.remembered()["pull_g"]) == 0.0, str(view.shown_value("pull_g"))))
	view.select_case(PushCases.TWIST)
	var share := float(view._ctx["weight_n"]) / float(view._ctx["arms"])
	out.append(_r("the sideways push shows one arm's share of the weight (%.2f N), not 0" % share, absf(view.shown_value("side_n") - share) < 0.006, str(view.shown_value("side_n"))))
	# A number past the box's range is said and the note stays.
	view.select_case(PushCases.PULL)
	var spin: SpinBox = view.spins["pull_g"]
	spin.get_line_edit().text = "5000"
	view._typed("pull_g")
	view.settle_typing()
	out.append(_r("5000 g typed into a box that takes 60: used 60, and the note says so and stays after the box is applied", view.rendered_text().contains("The most this box takes") and view.shown_value("pull_g") == 60.0, view.rendered_text().right(260)))
	var legs := str(PushCases.flat_landing(view._ctx, view._arms, 30.0)["warnings"])
	out.append(_r("a 5 inch quad has no landing legs, so its landing says nothing of them", not legs.contains("landing legs") and not bool(view._ctx.get("gear", true)), legs))
	panel.free()
	# X8 with a fold hinge that has no rating: hatched as not checked, no reading there, and the landing says its legs are not worked in.
	var hinge := TestStrengthMap._tube_arm([ArmSection.segment(300.0, ArmSection.round_section(30.0, 1.5))])
	hinge["model"]["joints"] = [ArmJoint.make(150.0, "hinge", 10.0)]
	var hprof := StrengthMap.profile(hinge, 20.0, PushCases.UP)
	var hdoc := AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame)
	var hshapes := StrengthMapShapes.build(hdoc, [hinge], [hprof["s_mm"]], {"arm_mm": 300.0, "arm_count": 4})
	var hmap := {"known": true, "arms": [{"arm": hinge, "profile": hprof}], "points": [], "frame_peak_mpa": hprof["peak_mpa"], "pushed_arm": -1}
	var tc := StrengthMapCanvas.new()
	tc.size = Vector2(520, 290)
	tc.set_data(hmap, hshapes, StrengthMap.COMPARE_PLACES)
	var joints: Array = hshapes["joints"]
	var inst: Dictionary = hshapes["insts"][int(joints[0]["inst"])] if joints.size() > 0 else {}
	out.append(_r("a tube frame's hinge with no rated moment is a hatched band on each of the four arms, and gives no reading", joints.size() == 4 and (joints[0]["hatch"] as PackedVector2Array).size() >= 2 and tc.spot_at(tc.to_px(StrengthMapShapes.point_on(inst, 150.0))).is_empty() and not tc.spot_at(tc.to_px(StrengthMapShapes.point_on(inst, 60.0))).is_empty(), str(joints.size())))
	tc.free()
	var x8 := DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var x8_ctx := PushCases.context_of_build(x8)
	var warned := str(PushCases.flat_landing(x8_ctx, [TestStrengthMap.arm_of([0.012, 0.012, 0.012, 0.012, 0.012])], 30.0)["warnings"])
	out.append(_r("an aircraft drawn on landing legs (the X8) says the arms are not what takes a landing if the legs touch first", bool(x8_ctx.get("gear", false)) and warned.contains("arms are not what takes this landing"), warned))
	var hit := str(PushCases.one_arm_first(x8_ctx, [TestStrengthMap.arm_of([0.012, 0.012, 0.012, 0.012, 0.012])], 30.0)["warnings"])
	out.append(_r("and so does one arm hits first", hit.contains("landing legs"), hit))
	PushCases.forget()
	return out


static func _planted() -> Array:
	var out: Array = []
	var stops: Array = StrengthMapCanvas.STOPS.duplicate()
	out.append(_r("planted 0: the real screen passes the checks used below", lum_rises(stops) and contrast_ok(stops[0], BG) and unchecked_plain(func(_v: float) -> Color: return StrengthMapCanvas.UNCHECKED_FILL)))
	var swapped := stops.duplicate()
	var t: Color = swapped[1]
	swapped[1] = swapped[2]
	swapped[2] = t
	out.append(_r("planted 1: a ramp with two stops swapped is caught", not lum_rises(swapped)))
	out.append(_r("planted 2: a dark first stop (below 3:1 on the panel) is caught", not contrast_ok(Color("20365a"), BG)))
	var wide := TestStrengthMap.arm_of([0.012, 0.012, 0.012, 0.012, 0.012])
	out.append(_r("planted 3: a legend with no scale name is caught", not legend_ok("0 | 10.2 MPa | not checked yet", StrengthMap.COMPARE_PLACES, "10.2") and wide.size() > 0))
	out.append(_r("planted 4: a limit legend missing 'over the limit' is caught", not legend_ok("Compared with the limit | 0% | 100% | not checked yet", StrengthMap.COMPARE_LIMIT, "")))
	out.append(_r("planted 5: two pins on one spot are caught", not pins_apart([Vector2(100, 100), Vector2(104, 100)], StrengthMapCanvas.PIN_RADIUS)))
	out.append(_r("planted 6: 'not checked' painted with a ramp colour is caught", not unchecked_plain(func(_v: float) -> Color: return StrengthMapCanvas.ramp(0.5))))
	out.append(_r("planted 7: 'not checked' painted as over the limit is caught", not unchecked_plain(func(_v: float) -> Color: return StrengthMapCanvas.OVER)))
	var long_label := Tpl.text("Where a slot or hole is cut, and the stress is the highest the arm has anywhere along its length under this push", LothalTheme.FONT_SIZE_BODY)
	out.append(_r("planted 8: a long unwrapped label is wider than the column and is caught", not fits(long_label.get_combined_minimum_size().x, float(Tpl.TEXT_MAX_W)) or long_label.get_combined_minimum_size().x == 0.0))
	long_label.free()
	var olive := Color(0.55, 0.55, 0.1)
	var brown := Color(0.75, 0.35, 0.1)
	var real_gap := apart(simulate(StrengthMapCanvas.STOPS[0], DEUTAN), simulate(StrengthMapCanvas.STOPS[3], DEUTAN))
	out.append(_r("planted 9: a red-green pair that deuteranopes cannot tell apart is caught: its gap %.2f is under the 0.12 the real ramp's neighbours keep, and the ramp's own ends are %.2f apart" % [apart(simulate(olive, DEUTAN), simulate(brown, DEUTAN)), real_gap],
		apart(simulate(olive, DEUTAN), simulate(brown, DEUTAN)) < 0.12 and real_gap > 0.12))
	return out


## The numbered pins stand beside the arm and tie to the exact spot by a line: not on a plate, not on a marked spot (any arm's), not on each
## other, inside the box. Measured from the canvas's own geometry, at three box sizes, for the five-inch and for one weakened arm.
static func pin_faults(canvas: StrengthMapCanvas, dims: Vector2) -> Array:
	var faults: Array = []
	var pts: Array = canvas.map["points"]
	var r := StrengthMapCanvas.PIN_RADIUS
	var anchors := {}
	for pt in pts:
		var inst := canvas._inst_of(int(pt["arm"]))
		anchors[int(pt["n"])] = canvas.to_px(StrengthMapShapes.point_on(inst, float(pt["s_mm"])))
	for pt in pts:
		var n := int(pt["n"])
		var p := canvas.pin_px(n)
		if p.x < r or p.y < r or p.x > dims.x - r or p.y > dims.y - r:
			faults.append("pin %d outside the box at %s" % [n, p])
		for pl in canvas.shapes["plates"]:
			var poly := canvas._px_poly(pl["outline"])
			var near := Geometry2D.is_point_in_polygon(p, poly)
			for i in poly.size():
				near = near or Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p) < r
			if near:
				faults.append("pin %d touches a plate at %s" % [n, p])
				break
		for m in anchors:
			if (anchors[m] as Vector2).distance_to(p) < r + 2.0:
				faults.append("pin %d covers the spot of place %d" % [n, int(m)])
		for pt2 in pts:
			if int(pt2["n"]) > n and canvas.pin_px(int(pt2["n"])).distance_to(p) < r * 2.0 + 1.0:
				faults.append("pins %d and %d touch" % [n, int(pt2["n"])])
		if not (canvas._anchors[n] as Vector2).is_equal_approx(anchors[n]):
			faults.append("pin %d's line does not end on its spot" % n)
	return faults


static func _pins_beside() -> Array:
	var out: Array = []
	PushCases.forget()
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var docs := {"the five-inch": AirframeDocument.from_catalog_frame(b.frame), "one weakened arm": TestF100CCrash._weak_doc(catalog, 0.25, 0)}
	for label in docs:
		var panel := ArmsDetails.new()
		panel.render(docs[label])
		panel.render_tube(b.frame, b)
		panel.push_view().flush()
		var view := panel.push_view()
		for id in [PushCases.FULL, PushCases.LANDING, PushCases.ONE_ARM]:
			view.select_case(id)
			var canvas := view.map_block.canvas
			for dims in [Vector2(520, 290), Vector2(340, 290), Vector2(240, 290), Vector2(420, 360)]:
				canvas.size = dims
				canvas.set_data(view.map_block.map(), view.map_block.shapes(), canvas.scale_mode)
				var faults := pin_faults(canvas, dims)
				var lines := 0
				for pt in canvas.map["points"]:
					lines += 1 if canvas.pin_px(int(pt["n"])).distance_to(canvas._anchors[int(pt["n"])]) > StrengthMapCanvas.PIN_RADIUS else 0
				out.append(_r("%s, %s, box %dx%d: pins beside the arm, each on a line to its own spot, none over a spot, a plate or each other" % [label, id, int(dims.x), int(dims.y)],
					faults.is_empty() and lines == (canvas.map["points"] as Array).size(), "; ".join(PackedStringArray(faults))))
		panel.free()
	PushCases.forget()
	return out
