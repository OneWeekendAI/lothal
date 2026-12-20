class_name TestStrengthMapDraw
extends RefCounted
## The strength map's DRAWING, read from the list of shapes the canvas is given to paint (`StrengthMapCanvas.plan()`), not from
## pixels: every fill with its colour at each corner, every hatch, outline, lead line and pin. Part of the "strength map" suite.
##
## Every expected number is worked out here from the hand fixtures below (a 40 mm centre plate, four 10 mm arms at 45, 135, 225 and
## 315 degrees leaving it at 20 x sqrt(2) = 28.284 mm, stresses typed in as numbers), with this file's own copy of the colour ramp,
## never by asking the canvas. Pixels of the real window are read by tests/capture_push_app.gd (shots), not here.

const GRIP := 28.284271247461902   # the centre plate's half width 20 over cos 45
const ARM_END := 110.0
const FREE := ARM_END - GRIP
const STATIONS := [0.0, 20.0, 40.0, 60.0]
## This file's own copy of the ramp's four stops and of the two flat colours.
const RAMP := ["3f7fd6", "3bb3c4", "a5d36a", "ffe14d"]
const OVER := "ff4fa8"
const UNCHECKED := Color(0.30, 0.32, 0.37)
## Which arm and which plate each drawn arm (inst) is, in the order the shapes are built.
const INSTS := [[0, 1], [0, 3], [1, 2], [1, 4]]


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("strength map draw: " + name, ok, detail)


static func sections() -> Dictionary:
	var s := {}
	s["draw: merge"] = _merge()
	s["draw: shapes"] = _shapes()
	s["draw: colours"] = _colours()
	s["draw: over the limit"] = _over()
	s["draw: marks"] = _marks()
	s["draw: screen"] = _screen()
	return s


static func hand_ramp(v: float) -> Color:
	var t := clampf(v, 0.0, 1.0) * 3.0
	var i := mini(int(t), 2)
	return Color(RAMP[i]).lerp(Color(RAMP[i + 1]), t - float(i))


## Linear interpolation of a typed list of values at the typed stations, held flat past the last one.
static func hand_at(values: Array, s: float) -> float:
	if s <= 0.0:
		return float(values[0])
	for i in 3:
		if s <= float(STATIONS[i + 1]):
			return lerpf(float(values[i]), float(values[i + 1]), (s - float(STATIONS[i])) / 20.0)
	return float(values[3])


static func prof(stress: Array, strength: float = 600.0) -> Dictionary:
	var peak := 0.0
	for x in stress:
		peak = maxf(peak, float(x))
	var times := PackedFloat64Array()
	for x in stress:
		times.append(strength / float(x))
	return {"known": true, "kind": "plate", "s_mm": PackedFloat64Array(STATIONS), "stress_mpa": PackedFloat64Array(stress),
		"width_mm": PackedFloat64Array([10, 10, 10, 10]), "gross_mm": PackedFloat64Array([10, 10, 10, 10]), "cut": [false, false, false, false],
		"times": times, "strength_mpa": strength, "strength_known": true, "peak_mpa": peak, "peak_index": 0, "peak_mm": 0.0, "free_mm": FREE}


static func hand_map(stress_a: Array, stress_b: Array, points: Array = []) -> Dictionary:
	var pa := prof(stress_a)
	var pb := prof(stress_b)
	return {"known": true, "arms": [{"arm": {"name": "front left"}, "profile": pa}, {"arm": {"name": "back right"}, "profile": pb}],
		"points": points, "frame_peak_mpa": maxf(float(pa["peak_mpa"]), float(pb["peak_mpa"])), "limit_available": true, "pushed_arm": -1, "upper_limit": false}


static func hand_shapes() -> Dictionary:
	var doc := TestArmAll._doc(-1)
	var arms: Array = []
	for a in 2:
		var arm := TestStrengthMap.arm_of([0.01, 0.01, 0.01, 0.01, 0.01])
		arm["plates"] = [int(INSTS[a * 2][1]), int(INSTS[a * 2 + 1][1])]
		arm["beam"].length_m = FREE / 1000.0
		arms.append(arm)
	return StrengthMapShapes.build(doc, arms, [PackedFloat64Array(STATIONS), PackedFloat64Array(STATIONS)])


static func canvas_of(map: Dictionary, mode: String) -> StrengthMapCanvas:
	var c := StrengthMapCanvas.new()
	c.size = Vector2(520, 290)
	c.set_data(map, hand_shapes(), mode)
	return c


static func dir_of(inst_i: int) -> Vector2:
	var a := deg_to_rad(45.0 + 90.0 * float(int(INSTS[inst_i][1]) - 1))
	return Vector2(cos(a), sin(a))


static func s_of(c: StrengthMapCanvas, inst_i: int, px: Vector2) -> float:
	return (c.to_mm(px) - dir_of(inst_i) * GRIP).dot(dir_of(inst_i))


static func area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(a) * 0.5


static func items(c: StrengthMapCanvas, kind: String, what: String = "") -> Array:
	var out: Array = []
	for it in c.plan():
		if str(it["t"]) == kind and (what == "" or str(it["what"]) == what):
			out.append(it)
	return out


## The worst colour error over every corner of every slice of the drawn arms `arm` (0 or 1), against the hand values.
static func colour_error(c: StrengthMapCanvas, arm: int, stress: Array, divisor: float) -> float:
	var worst := 0.0
	var seen := 0
	for it in items(c, "fill", "slice"):
		var inst_i := int(it["inst"])
		if int(INSTS[inst_i][0]) != arm:
			continue
		var poly: PackedVector2Array = it["poly"]
		for k in poly.size():
			var want := hand_ramp(hand_at(stress, s_of(c, inst_i, poly[k])) / divisor)
			var got: Color = (it["cols"] as PackedColorArray)[k]
			worst = maxf(worst, maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b))))
			seen += 1
	return worst if seen > 0 else 9.0


# ---- sections -----------------------------------------------------------------------------------------------------------

## Places closer than 8% of the free length (here 100 mm: 8 mm) are one place.
static func _merge() -> Array:
	var out: Array = []
	for gap in [7.0, 9.0]:
		var prof_d := {"known": true, "stress_mpa": PackedFloat64Array([10.0, 2.0, 9.0, 1.0]), "s_mm": PackedFloat64Array([0.0, gap * 0.5, gap, 90.0]),
			"width_mm": PackedFloat64Array([10.0, 10.0, 10.0, 10.0]), "gross_mm": PackedFloat64Array([10.0, 10.0, 10.0, 10.0]),
			"cut": [false, false, false, false], "times": PackedFloat64Array([1.0, 1.0, 1.0, 1.0]), "free_mm": 100.0, "peak_index": 0}
		var kept := StrengthMap.weak_points(prof_d, 8)
		var near := 0
		for p in kept:
			near += 1 if float(p["s_mm"]) < 20.0 else 0
		var want := 1 if gap < 8.0 else 2
		out.append(_r("two peaks %.0f mm apart on a 100 mm arm are %d place(s) (the merge distance is 8 mm)" % [gap, want], near == want, str(kept.size())))
	return out


static func _shapes() -> Array:
	var out: Array = []
	var shapes := hand_shapes()
	out.append(_r("the hand frame has four drawn arms, two of each distinct arm", (shapes["insts"] as Array).size() == 4 and int(shapes["insts"][2]["arm"]) == 1 and int(shapes["insts"][3]["arm"]) == 1, str((shapes["insts"] as Array).size())))
	var covered := [0, 0, 0, 0]
	for sl in shapes["slices"]:
		covered[int(sl["inst"])] += 1
	out.append(_r("every one of the four arms has slices (the fourth is not left out)", covered.all(func(n): return n > 0), str(covered)))
	var behind := 0
	var ahead := 0
	for sl in shapes["slices"]:
		var inst_i := int(sl["inst"])
		for pt in [-3.0, -8.0, -15.0]:
			behind += 1 if Geometry2D.is_point_in_polygon(dir_of(inst_i) * (GRIP + float(pt)), sl["poly"]) else 0
		ahead += 1 if Geometry2D.is_point_in_polygon(dir_of(inst_i) * (GRIP + 1.0), sl["poly"]) else 0
	out.append(_r("no colour inside the grip: the arm plate runs on under the centre plate and none of 3, 8 or 15 mm behind the grip is in a slice", behind == 0, str(behind)))
	out.append(_r("colour starts at the grip: 1 mm past it is in a slice on each of the four arms", ahead >= 4, str(ahead)))
	var far := 0.0
	for sl in shapes["slices"]:
		for q in sl["poly"]:
			far = maxf(far, (q - dir_of(int(sl["inst"])) * GRIP).dot(dir_of(int(sl["inst"]))))
	out.append(_r("colour ends at the arm's end, %.2f mm past the grip" % FREE, absf(far - FREE) < 0.3, str(far)))
	return out


static func _colours() -> Array:
	var out: Array = []
	var a := [10.0, 8.0, 6.0, 4.0]
	var b := [5.0, 4.0, 3.0, 2.0]
	var c := canvas_of(hand_map(a, b), StrengthMap.COMPARE_PLACES)
	out.append(_r("places scale, arm 0: every corner of every slice has the colour of its own distance from the grip (10 MPa at the grip is the top of the ramp, 8 at 20 mm is 0.8)", colour_error(c, 0, a, 10.0) < 0.01, str(colour_error(c, 0, a, 10.0))))
	out.append(_r("places scale, arm 1 (unlike arm 0, peak 5 MPa): its corners use ITS stresses over the FRAME's 10 MPa, so its grip is 0.5 and not the top", colour_error(c, 1, b, 10.0) < 0.01, str(colour_error(c, 1, b, 10.0))))
	var first: PackedColorArray = []
	for it in items(c, "fill", "slice"):
		if int(it["inst"]) == 0:
			first = it["cols"]
			break
	var near := Color(RAMP[3])
	var far_end := hand_ramp(0.8)
	var ends_differ := false
	for k in (first as PackedColorArray).size():
		ends_differ = ends_differ or ((first[k].r - far_end.r) < 0.01 and absf(first[k].g - far_end.g) < 0.01 and absf(first[k].b - far_end.b) < 0.01)
	var has_near := false
	for k in first.size():
		has_near = has_near or (absf(first[k].r - near.r) < 0.01 and absf(first[k].g - near.g) < 0.01 and absf(first[k].b - near.b) < 0.01)
	out.append(_r("the first slice runs from the top colour at the grip to the 0.8 colour at 20 mm, corner by corner (not one flat colour)", ends_differ and has_near, str(first)))
	var every_coloured := true
	for inst_i in 4:
		var n := 0
		for it in items(c, "fill", "slice"):
			if int(it["inst"]) == inst_i:
				n += 1
				for col in it["cols"]:
					every_coloured = every_coloured and not (col as Color).is_equal_approx(UNCHECKED)
		every_coloured = every_coloured and n > 0
	out.append(_r("all four arms are drawn in the ramp (none left as 'not checked')", every_coloured))
	var l := canvas_of(hand_map([30.0, 24.0, 18.0, 12.0], [15.0, 12.0, 9.0, 6.0]), StrengthMap.COMPARE_LIMIT)
	out.append(_r("limit scale, arm 1: its corners are its stress over the 600 MPa limit (15 MPa is 0.025), not over the frame's worst", colour_error(l, 1, [15.0, 12.0, 9.0, 6.0], 600.0) < 0.01, str(colour_error(l, 1, [15.0, 12.0, 9.0, 6.0], 600.0))))
	var hatch := items(c, "hatch", "plate")
	var segs := 0
	for h in hatch:
		var sg: PackedVector2Array = h["segs"]
		for i in range(0, sg.size() - 1, 2):
			var m0 := c.to_mm(sg[i])
			var m1 := c.to_mm(sg[i + 1])
			segs += 1 if maxf(maxf(absf(m0.x), absf(m0.y)), maxf(absf(m1.x), absf(m1.y))) < 20.01 else 0
	out.append(_r("the centre plate is hatched as 'not checked yet': at least 10 lines lie wholly inside its 40 mm square", segs >= 10, "%d lines" % segs))
	var grey := items(c, "fill", "plate")
	out.append(_r("the centre plate and the five plates' outlines are flat 'not checked' grey, never a ramp colour", grey.size() == 5 and grey.all(func(it): return (it["cols"] as PackedColorArray)[0].is_equal_approx(UNCHECKED)), str(grey.size())))
	c.free()
	l.free()
	return out


static func _over() -> Array:
	var out: Array = []
	var a := [700.0, 650.0, 500.0, 300.0]
	var c := canvas_of(hand_map(a, [100.0, 90.0, 80.0, 70.0]), StrengthMap.COMPARE_LIMIT)
	# Arm 0 over 600 MPa: 700 at the grip, 650 at 20 mm, 500 at 40 mm: it crosses 1.0 at 20 + (650 - 600) / (650 - 500) x 20 = 26.667 mm.
	var cross := 20.0 + (650.0 - 600.0) / (650.0 - 500.0) * 20.0
	var fills := items(c, "fill", "over")
	out.append(_r("over the limit: one solid area per arm that is over (two arms of the first kind, none of the second)", fills.size() == 2, str(fills.size())))
	var solid := fills.all(func(it): return (it["cols"] as PackedColorArray).size() == 1 and (it["cols"] as PackedColorArray)[0].is_equal_approx(Color(OVER)))
	out.append(_r("and each is the one over-the-limit colour all through, not blended with the ramp", solid and not Color(RAMP[3]).is_equal_approx(Color(OVER))))
	var ok_area := not fills.is_empty()
	var ok_end := not fills.is_empty()
	for it in fills:
		var mm_poly := PackedVector2Array()
		var far := 0.0
		var inst_i := 0 if s_of(c, 0, (it["poly"] as PackedVector2Array)[0]) > -1.0 and absf((c.to_mm((it["poly"] as PackedVector2Array)[0]) - dir_of(0) * GRIP).cross(dir_of(0))) < 6.0 else 1
		for q in it["poly"]:
			mm_poly.append(c.to_mm(q))
			far = maxf(far, s_of(c, inst_i, q))
		ok_area = ok_area and absf(area(mm_poly) - 10.0 * cross) < 0.01 * 10.0 * cross
		ok_end = ok_end and absf(far - cross) < 0.1
	out.append(_r("the area runs from the grip to where the stress passes the limit, %.2f mm: 10 mm wide x %.2f mm = %.1f mm2" % [cross, cross, 10.0 * cross], ok_area and ok_end))
	var outlines := items(c, "outline", "over")
	var thin := outlines.all(func(it): return float(it["w"]) <= 1.5 and float(it["w"]) > 0.0)
	out.append(_r("one thin outline (1.5 px at most) goes round each over-limit area as a whole, not round each slice: 2 outlines for 2 areas", outlines.size() == 2 and thin, "%d outlines" % outlines.size()))
	var contrast := StrengthMapCanvas.contrast(Color(OVER), LothalTheme.SURFACE_BASE)
	out.append(_r("the over-limit colour is at least 3:1 against the panel (%.2f)" % contrast, contrast >= 3.0))
	var p := canvas_of(hand_map(a, [100.0, 90.0, 80.0, 70.0]), StrengthMap.COMPARE_PLACES)
	out.append(_r("on the places scale nothing is drawn as over the limit, whatever the stress", items(p, "fill", "over").is_empty() and items(p, "outline", "over").is_empty()))
	var lo := canvas_of(hand_map([500.0, 400.0, 300.0, 200.0], [100.0, 90.0, 80.0, 70.0]), StrengthMap.COMPARE_LIMIT)
	out.append(_r("under the limit everywhere there is no over-limit area and no outline", items(lo, "fill", "over").is_empty() and items(lo, "outline", "over").is_empty()))
	c.free()
	p.free()
	lo.free()
	return out


## Points: place 1 on arm 0 at 10 mm from the grip, place 2 on arm 1 at 30 mm, place 3 on arm 0 at 55 mm.
static func _marks() -> Array:
	var out: Array = []
	var spec := [[1, 0, 10.0], [2, 1, 30.0], [3, 0, 55.0]]
	var pts: Array = []
	for sp in spec:
		pts.append({"n": sp[0], "arm": sp[1], "index": 0, "kind": "the grip", "s_mm": sp[2], "width_mm": 10.0, "stress_mpa": 5.0, "times": 100.0})
	var c := canvas_of(hand_map([10.0, 8.0, 6.0, 4.0], [5.0, 4.0, 3.0, 2.0], pts), StrengthMap.COMPARE_PLACES)
	var leads := items(c, "lead")
	var pins := items(c, "pin")
	out.append(_r("three pins are drawn, each with a lead line to its spot", pins.size() == 3 and leads.size() == 3, "%d pins %d leads" % [pins.size(), leads.size()]))
	var lead_ok := true
	var label_ok := true
	for sp in spec:
		var inst_i := 0 if int(sp[1]) == 0 else 2
		var want_from := c.to_px(dir_of(inst_i) * (GRIP + float(sp[2])))
		var found := false
		for ld in leads:
			if (ld["from"] as Vector2).distance_to(want_from) < 0.05:
				found = true
				lead_ok = lead_ok and (ld["to"] as Vector2).distance_to(c.pin_px(int(sp[0]))) < 0.05
				for pn in pins:
					if (pn["at"] as Vector2).distance_to(ld["to"]) < 0.05:
						label_ok = label_ok and str(pn["label"]) == str(sp[0])
		lead_ok = lead_ok and found
	out.append(_r("each lead line starts exactly on its place (arm start + distance from the grip along the arm) and ends at its pin", lead_ok))
	out.append(_r("the pin at the end of the line to place 1, 2 and 3 reads '1', '2' and '3'", label_ok))
	var ok_apart := true
	for i in pins.size():
		for j in range(i + 1, pins.size()):
			ok_apart = ok_apart and (pins[i]["at"] as Vector2).distance_to(pins[j]["at"]) >= 2.0 * StrengthMapCanvas.PIN_DRAWN + 2.0
	for pn in pins:
		for ld in leads:
			ok_apart = ok_apart and (pn["at"] as Vector2).distance_to(ld["from"]) >= StrengthMapCanvas.PIN_DRAWN + 3.0 or (pn["at"] as Vector2).distance_to(ld["to"]) < 0.05 and (pn["at"] as Vector2).distance_to(ld["from"]) >= StrengthMapCanvas.PIN_DRAWN
	out.append(_r("pins are 24 px apart at least (the drawn disc is 11 px) and none covers a spot", ok_apart))
	c.picked = 2
	c.hovered = 1
	var on := items(c, "pin").filter(func(it): return bool(it["on"]))
	out.append(_r("the picked and the hovered place are marked, and no other", on.size() == 2))
	c.free()
	return out


static func _screen() -> Array:
	var out: Array = []
	PushCases.forget()
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	# Unlike arms: the fourth arm is a copy of the first, pointing the same way, so two names repeat and gain "(arm N)".
	var doc := TestArmAll._doc(-1, 0.0, -1, [10.0, 10.0, 10.0, 6.0])
	var panel := ArmsDetails.new()
	panel.render(doc)
	panel.render_tube(b.frame, b)
	panel.push_view().flush()
	var view := panel.push_view()
	var block := view.map_block
	var rows := block.rows()
	var named := rows.size() > 0 and rows.all(func(r): return (r as Array).size() == 7 and str(r[6]) != "")
	out.append(_r("unlike arms: every row names its arm, short", named, str(rows.slice(0, 2))))
	var short_ok := StrengthMapBlock.short_arm("front right (arm 5)") == "front right 5" and StrengthMapBlock.short_arm("back left") == "back left"
	out.append(_r("the short name drops the brackets: 'front right (arm 5)' is 'front right 5'", short_ok))
	var numbered := true
	for i in rows.size():
		numbered = numbered and str(rows[i][0]) == str(i + 1)
	out.append(_r("the rows are numbered 1, 2, 3 ... as the pins are", numbered and rows.size() >= 2))
	panel.free()
	# The longest name a frame gets: a fifth arm pointing the same way as the fourth, "front right (arm 5)".
	var long_doc := TestArmAll._doc(-1, 0.0, -1, [10.0, 10.0, 10.0, 6.0])
	long_doc.plates.append((long_doc.plates[4] as Dictionary).duplicate(true))
	var long_panel := ArmsDetails.new()
	long_panel.render(long_doc)
	long_panel.render_tube(b.frame, b)
	long_panel.push_view().flush()
	var brk := long_panel.fact("break_load")
	var mode := long_panel.fact("mode_bare")
	out.append(_r("the longest name sits on a line of its own: the unit stays 'N' and 'Hz' and the arm is 'front right (arm 5) arm' or another of the long names", str(brk["unit"]) == "N" and str(mode["unit"]) == "Hz" and (str(brk["arm"]) + str(mode["arm"])).contains("(arm "), "'%s' '%s' '%s'" % [brk["unit"], brk["arm"], mode["arm"]]))
	var widest := 0.0
	for g in long_panel._tables:
		widest = maxf(widest, (long_panel._tables[g] as Control).get_combined_minimum_size().x)
	var base_panel := ArmsDetails.new()
	base_panel.render(TestArmAll._doc(-1, 0.0, -1, [10.0, 10.0, 10.0, 6.0]))
	base_panel.render_tube(b.frame, b)
	base_panel.push_view().flush()
	var base_widest := 0.0
	for g in base_panel._tables:
		base_widest = maxf(base_widest, (base_panel._tables[g] as Control).get_combined_minimum_size().x)
	base_panel.free()
	out.append(_r("with the long names the page's tables are no wider than with the short names of four unlike arms (%.0f against %.0f)" % [widest, base_widest], widest > 0.0 and widest <= base_widest + 0.01, "%.0f %.0f" % [widest, base_widest]))
	var bw := long_panel.push_view().map_block.get_combined_minimum_size().x
	var long_rows := long_panel.push_view().map_block.rows()
	out.append(_r("and the strength map's list is no wider either (%.0f), each row naming its arm short" % bw, bw <= float(Tpl.TEXT_MAX_W) and long_rows.all(func(r): return str(r[6]).length() <= 13), "%.0f" % bw))
	long_panel.free()
	var alike := _alike_panel()
	var block2 := alike.push_view().map_block
	var map2 := block2.map()
	var free2 := float(map2["arms"][0]["profile"]["free_mm"])
	var at := -1.0
	for k in range(1, 40):
		var cand := free2 * float(k) / 40.0
		var clear := true
		for pt in map2["points"]:
			clear = clear and absf(float(pt["s_mm"]) - cand) > 0.1 * free2
		if clear:
			at = cand
			break
	var spot := {"arm": 0, "station": 0, "s_mm": at}
	block2.canvas.spot_clicked.emit(spot)
	var clicked_text := block2.readout_text()
	block2.canvas.spot_hovered.emit({})
	var after_leave := block2.readout_text()
	block2.canvas.spot_hovered.emit({"arm": 0, "station": 0, "s_mm": 3.0})
	var hovering := block2.readout_text()
	block2.canvas.spot_hovered.emit({})
	var back_again := block2.readout_text()
	block2.row_nodes()[1].picked.emit()
	var row_text := block2.readout_text()
	out.append(_r("a clicked spot (%.1f mm) is read, and the reading stays when the pointer leaves the drawing" % at, at > 0.0 and clicked_text.contains("%s mm from the grip" % StrengthMapBlock._from(at)) and after_leave == clicked_text and clicked_text != "", clicked_text))
	out.append(_r("hovering another spot shows that one for now (3 mm), and leaving it goes back to the clicked one", hovering != clicked_text and hovering.contains("from the grip") and back_again == clicked_text, hovering))
	out.append(_r("clicking a row replaces the clicked spot's reading with that place's", row_text.begins_with("2 ") and row_text != clicked_text, row_text))
	var arows := block2.rows()
	out.append(_r("alike arms: no row names an arm (six cells, nothing extra)", arows.size() > 0 and arows.all(func(r): return (r as Array).size() == 6)))
	alike.free()
	PushCases.forget()
	return out


static func _alike_panel() -> ArmsDetails:
	PushCases.forget()
	var b := DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default())
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	panel.push_view().flush()
	return panel
