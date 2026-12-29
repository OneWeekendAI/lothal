class_name TestPushMore
extends RefCounted
## Frame item 3 and 4, the parts the first briefs left out: one side at full throttle, two arms landing, your own push point.
## Every number is worked by hand in this file for the uniform 100 x 12 x 3 mm carbon arm of `TestPushCases` (E 70 GPa, 600 MPa; k 5670 N/m;
## breaks at 108 N up), four of them at (+-50, +-50) mm, a 0.6 kg aircraft with 40 N of peak thrust (10 N an arm).

const L := TestPushCases.L
const E := TestPushCases.E
const T := TestPushCases.T
const I_UP := TestPushCases.I_UP
const G := TestPushCases.G


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("push more: " + name, ok, detail)


static func _close(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return TestPushCases._close(a, b, rel)


static func _arm4() -> Dictionary:
	var a := TestPushCases._arm(4)
	a["tips"] = [Vector2(-50, -50), Vector2(50, -50), Vector2(-50, 50), Vector2(50, 50)]
	a["plates"] = [0, 1, 2, 3]
	return a


static func _go(id: String, inputs: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	var state := PushCases.default_inputs()
	for k in inputs:
		state[k] = inputs[k]
	return PushCases.evaluate(id, ctx if not ctx.is_empty() else TestPushCases._ctx(), [_arm4()], state)


## The force an impact of `m` kg dropped `h` m onto stiffness `k` makes: m g + sqrt((m g)^2 + 2 k m g h), written out again here.
static func _impact(m: float, k: float, h: float) -> float:
	var mg := m * G
	return mg + sqrt(mg * mg + 2.0 * k * mg * h)


static func run() -> Array:
	var out: Array = []
	for sec in [_one_sided(), _two_arm(), _own_point(), _limits(), _twist_says(), _map_marks(), _ui(), _three_d(), _fix(), _twist_frames(), _clicks_3d(), _no_3d_words(), _plain_words(), _pill_and_home(), _x8_grip(), _fix_r()]:
		out.append_array(sec)
	return out


static func _one_sided() -> Array:
	var out: Array = []
	for side in ["left", "right", "front", "back"]:
		var ans := _go(PushCases.ONE_SIDED, {"one_side": side})
		var rows: Array = ans["arms"]
		var pushed := 0
		var idle := 0
		var f_ok := true
		for row in rows:
			if bool(row["pushed"]):
				pushed += int(row["arm"]["count"])
				f_ok = f_ok and _close(float(row["force_n"]), 10.0)
			else:
				idle += int(row["arm"]["count"])
				f_ok = f_ok and float(row["force_n"]) == 0.0 and is_inf(float(row["result"]["times"]))
		out.append(_r("one side (%s): 2 arms push 10 N each, 2 do not push and hold 'no push'" % side, pushed == 2 and idle == 2 and f_ok, "%d %d" % [pushed, idle]))
	var a := _go(PushCases.ONE_SIDED, {"one_side": "left"})
	var pushed_row: Dictionary = a["arms"][0]
	# By hand: M c / I at the grip with 10 N at 100 mm, 108 N breaks it: 10.8 times over.
	out.append(_r("one side: the pushing arm's stress is F L c / I and it holds 10.8 times over",
		_close(float(pushed_row["result"]["stress_mpa"]), 10.0 * L * (T / 2.0) / I_UP * 1.0e-6) and _close(float(pushed_row["result"]["times"]), 10.8), str(pushed_row["result"])))
	var body: Dictionary = a["case"]["body"]
	# The body carries the 2 x 10 N and 2 x 10 N x 0.05 m = 1.0 N.m across the centre plate.
	out.append(_r("one side: the body carries 20 N and 1.0 N.m (two arms 10 N at 50 mm across the frame)", _close(float(body["force_n"]), 20.0) and _close(float(body["moment_nm"]), 1.0), str(body)))
	# Item 7d F: the record itself has no drawing, so it says where the body is worked out (the page works it with the body-plate model; see _ui).
	out.append(_r("one side: the record names the body's force and moment and says the body-plate model works it where a drawing exists (never 'not worked out yet')", not str(a["case"]["body_note"]).contains("not worked out yet") and str(a["case"]["body_note"]).contains("body-plate model") and str(a["case"]["body_note"]).contains("20.0 N") and str(a["case"]["body_note"]).contains("1.00 N·m"), str(a["case"]["body_note"])))
	var off := _go(PushCases.ONE_SIDED, {}, PushCases.context_of(0.6, 4, 0.0, 0.0))
	out.append(_r("one side: zero throttle pushes nothing (every arm 'no push')", off["arms"].all(func(r): return float(r["force_n"]) == 0.0 and is_inf(float(r["result"]["times"]))), str(off["arms"][0]["result"])))
	return out


static func _two_arm() -> Array:
	var out: Array = []
	var k := 5670.0
	var two := _go(PushCases.TWO_ARM, {"drop_cm": 50.0, "pair_side": "front"})
	var per_two := 0.0
	for row in two["arms"]:
		if bool(row["pushed"]):
			per_two = float(row["force_n"])
	var want := _impact(0.6, 2.0 * k, 0.5) / 2.0
	var flat := _impact(0.6, 4.0 * k, 0.5) / 4.0
	var one := _impact(0.6, k, 0.5)
	out.append(_r("two arms: each takes half of m g + sqrt((m g)^2 + 2 (2k) m g h) = %.3f N" % want, _close(per_two, want, 1.0e-9), "%s vs %s" % [per_two, want]))
	out.append(_r("two arms: the force on an arm lies between flat landing and one arm (%.2f < %.2f < %.2f)" % [flat, per_two, one], flat < per_two and per_two < one, ""))
	var flat_got := float(_go(PushCases.LANDING, {"drop_cm": 50.0})["arms"][0]["force_n"])
	var one_got := float(_go(PushCases.ONE_ARM, {"drop_cm": 50.0})["arms"][0]["force_n"])
	out.append(_r("two arms: the flat landing and one-arm cases it is set between are the existing ones", _close(flat_got, flat, 1.0e-9) and _close(one_got, one, 1.0e-9), "%s %s" % [flat_got, one_got]))
	var rest := _go(PushCases.TWO_ARM, {"drop_cm": 0.0})
	var at_rest := 0.0
	for row in rest["arms"]:
		if bool(row["pushed"]):
			at_rest = float(row["force_n"])
	out.append(_r("two arms: dropped from 0 cm each arm carries half the weight", _close(at_rest, 0.6 * G / 2.0), str(at_rest)))
	var plain := _go(PushCases.TWO_ARM, {"pair_side": "back"})
	out.append(_r("two arms: the pair is the arms on the chosen side, the other two carry nothing", plain["arms"].filter(func(r): return bool(r["pushed"])).size() == 1 and plain["arms"].filter(func(r): return not bool(r["pushed"]))[0]["arm"]["count"] == 2, ""))
	out.append(_r("two arms: it is an upper limit with the worst-case note", bool(two["case"]["upper_limit"]) and str(two["case"]["worst_case"]) != "", ""))
	return out


static func _own_point() -> Array:
	var out: Array = []
	var arm := TestPushCases._arm()
	var f := 10.0
	var d := 0.05
	var at_tip := PushCases.apply(arm, f, PushCases.UP)
	var mid := PushCases.apply(arm, f, PushCases.UP, 0.0, 50.0)
	# xp = 50 mm: M = F xp = 0.5 N.m; sigma = M c / I; breaks at S I / (c xp) = 216 N; tip = F xp^2 (3L - xp) / (6 E I).
	out.append(_r("point: moment at the grip is F x its distance to the push (0.5 N.m)", _close(float(mid["moment_nm"]), f * (L - d)), str(mid["moment_nm"])))
	out.append(_r("point: stress is M c / I and times-over doubles to 21.6 (it breaks at 216 N)", _close(float(mid["stress_mpa"]), f * (L - d) * (T / 2.0) / I_UP * 1.0e-6) and _close(float(mid["times"]), 21.6) and _close(float(mid["break_n"]), 216.0), str(mid)))
	out.append(_r("point: the motor end moves F xp^2 (3L - xp) / (6 E I)", _close(float(mid["tip_m"]), f * (L - d) * (L - d) * (3.0 * L - (L - d)) / (6.0 * E * I_UP), 1.0e-6), str(mid["tip_m"])))
	out.append(_r("point: the breaking force depends on the point (108 N at the motor, 216 N at 50 mm)", float(at_tip["break_n"]) < float(mid["break_n"]) and _close(float(at_tip["break_n"]), 108.0), "%s %s" % [at_tip["break_n"], mid["break_n"]]))
	var side := PushCases.apply(arm, 10.0, PushCases.SIDE, 0.0, 50.0)
	out.append(_r("point: sideways, the same lever (sigma = F xp c_side / I_side)", _close(float(side["stress_mpa"]), 10.0 * (L - d) * 0.006 / TestPushCases.I_SIDE * 1.0e-6), str(side["stress_mpa"])))
	# The real 5 inch plate arm: stress at each station is F (xp - s) c / I, zero beyond the push.
	var doc := AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame)
	var arms5 := PushCases.plate_arms(doc, FrameMaterials.load_default())
	var beam: ArmBeam = arms5[0]["beam"]
	var xp := beam.length_m - 0.05
	var prof := PushCases.plate_profile(arms5[0], 10.0, false, 0.0, 0.05)
	var good := true
	var zero_beyond := false
	for i in beam.profile_s_m.size():
		var s := beam.profile_s_m[i]
		if s >= beam.length_m:
			continue
		var want := 10.0 * maxf(xp - s, 0.0) * (beam.thickness_m / 2.0) / beam.second_moment_at(s)
		good = good and _close(float(prof["stress_pa"][i]), want, 1.0e-9)
		zero_beyond = zero_beyond or (s > xp and float(prof["stress_pa"][i]) == 0.0)
	out.append(_r("point: on the 5 inch arm every station reads F (xp - s) c / I and nothing past the push", good and zero_beyond, "zero beyond: %s" % zero_beyond))
	# At the motor end the answer is today's, key for key.
	var base := _go(PushCases.OWN, {"own_n": 12.0, "own_dir": PushCases.UP})
	var zero := _go(PushCases.OWN, {"own_n": 12.0, "own_dir": PushCases.UP, "own_from_tip_mm": 0.0})
	out.append(_r("point: at the motor end the whole answer equals the one without a point", str(base["arms"][0]["result"]) == str(zero["arms"][0]["result"]) and str(base["case"]["where"]) == str(zero["case"]["where"]), ""))
	var old_style := PushCases.apply(arm, 12.0, PushCases.UP)
	var new_style := PushCases.apply(arm, 12.0, PushCases.UP, 0.0, 0.0)
	out.append(_r("point: apply with no point is unchanged in every key (stress, moment, tip, times)", str(old_style) == str(new_style) and _close(float(old_style["tip_m"]), 12.0 / 5670.0), str(old_style["tip_m"])))
	# A tube: M = F xp, sigma = F xp c / I, hand I of a 30 x 1.5 round tube.
	var tf := TestPushCases._tube_frame(ArmSection.round_section(30.0, 1.5), 300.0)
	var tarm: Dictionary = PushCases.tube_arm(tf, FrameMaterials.load_default(), 0.0, 4)[0]
	var ri := 0.0135
	var ro := 0.015
	var inertia := PI / 4.0 * (pow(ro, 4) - pow(ri, 4))
	var tube_mid := PushCases.apply(tarm, 20.0, PushCases.UP, 0.0, 100.0)
	out.append(_r("point: a tube arm's root stress under a push 100 mm in is F xp c / I", _close(float(tube_mid["stress_mpa"]), 20.0 * 0.2 * ro / inertia * 1.0e-6, 1.0e-6), str(tube_mid["stress_mpa"])))
	return out


static func _limits() -> Array:
	var out: Array = []
	var arm := TestPushCases._arm()
	var grip := PushCases.apply(arm, 10.0, PushCases.UP, 0.0, 100.0)
	out.append(_r("limit: a push at the grip bends nothing: no stress, 'no push' times-over, the force kept", float(grip["stress_mpa"]) == 0.0 and is_inf(float(grip["times"])) and _close(float(grip["force_n"]), 10.0) and float(grip["moment_nm"]) == 0.0, str(grip)))
	var past := PushCases.apply(arm, 10.0, PushCases.UP, 0.0, 400.0)
	out.append(_r("limit: a point beyond the arm is the grip", is_inf(float(past["times"])), str(past["times"])))
	var zero := PushCases.apply(arm, 0.0, PushCases.UP, 0.0, 50.0)
	out.append(_r("limit: zero force at a point is no push", is_inf(float(zero["times"])) and float(zero["stress_mpa"]) == 0.0, str(zero)))
	return out


static func _twist_says() -> Array:
	var out: Array = []
	for id in PushCases.IDS:
		var a := _go(id)
		var rec: Dictionary = a["case"]
		if PushCases.TWISTING.has(id):
			out.append(_r("twist: '%s' twists the arm and says the twisting is worked from the prop height and the twill limit is a labelled borrow" % id, bool(rec["known"]) and str(rec.get("twist_note", "")).contains("sideways force acting above the arm") and str(rec.get("twist_note", "")).contains("estimate, from another material"), str(rec.get("twist_note", ""))))
	var side := _go(PushCases.OWN, {"own_dir": PushCases.SIDE})
	var up := _go(PushCases.OWN, {"own_dir": PushCases.UP})
	out.append(_r("twist: your own sideways push says it, an up push (which does not twist) does not", str(side["case"].get("twist_note", "")).contains("another material") and not up["case"].has("twist_note"), ""))
	return out


static func _map_marks() -> Array:
	var out: Array = []
	var one := StrengthMap.of_answer(_go(PushCases.ONE_SIDED, {"one_side": "left"}))
	out.append(_r("map: one side at full throttle marks the arms that do not push", (one["unpushed"] as Array).size() == 1 and (one["points"] as Array).all(func(p): return not (one["unpushed"] as Array).has(int(p["arm"]))), str(one["unpushed"])))
	var own := StrengthMap.of_answer(_go(PushCases.OWN, {"own_from_tip_mm": 40.0}))
	out.append(_r("map: your own push shows its point (from the motor end) on the map", bool(own["show_push"]) and _close(float(own["from_tip_mm"]), 40.0), ""))
	var members := PushCases.side_members([_arm4()], "left")
	out.append(_r("sides: left of four arms at (+-50,+-50) is the two with x < 0, in order", members["in"] == [true, false, true, false] and int(members["n_in"]) == 2, str(members["in"])))
	var bad := PushCases.side_members([TestPushCases._arm()], "left")
	out.append(_r("sides: an arm model that does not know where its arms stand says so, never a guess", not bool(bad["ok"]) and str(bad["reason"]).begins_with("not computed"), str(bad["reason"])))
	return out


static func _ui() -> Array:
	var out: Array = []
	PushCases.forget()
	var panel := TestPushCases._panel_for("five_inch")
	var view := panel.push_view()
	view.select_case(PushCases.ONE_SIDED)
	# Item 7d F: the body under one side at full throttle is worked with the body-plate model: its weakest place and the SAME figure BodyPlates gives.
	var w1 := BodyPlates.weakest(view.map_block.body())
	var t1 := float(w1.get("times", NAN))
	out.append(_r("ui: the one-sided case shows a side choice, pushes two arms, and works the body with the body-plate model (%s, %s times)" % [str(w1.get("name", "?")), PushCases.times_number(t1)], view.side_picker != null and not view.rendered_text().contains("not worked out yet") and view.rendered_text().contains("not pushed")
		and not w1.is_empty() and view.rendered_text().contains("the weakest body place is %s, " % str(w1["name"])) and view.rendered_text().contains(PushCases.times_number(t1)), view.rendered_text().substr(0, 600)))
	view.side_picker.select(2)
	view.side_picker.item_selected.emit(2)
	out.append(_r("ui: choosing another side through the real picker changes the answer and is remembered", str(PushCases.remembered()["one_side"]) == "front" and str(view.answer()["case"]["side"]) == "front", ""))
	view.select_case(PushCases.TWO_ARM)
	out.append(_r("ui: two arms landing has its own side choice and the drop height", view.side_picker != null and view.spins.has("drop_cm") and str(view.answer()["case"]["side"]) == "front", ""))
	view.select_case(PushCases.OWN)
	view.set_input("own_from_tip_mm", 30.0)
	out.append(_r("ui: your own push has a point box and the map shows the point", view.spins.has("own_from_tip_mm") and bool(view.map_block.map()["show_push"]) and view.map_block.canvas.plan().any(func(i): return str(i["t"]) == "push"), ""))
	var block := view.map_block
	var picked := []
	block.push_point_picked.connect(func(mm: float) -> void: picked.append(mm))
	var arm0: int = 0
	var prof: Dictionary = block.map()["arms"][arm0]["profile"]
	var free := float(prof["free_mm"])
	block._on_spot_clicked({"arm": arm0, "station": 0, "s_mm": free * 0.5, "inst": 0, "off_mm": 0.2})
	out.append(_r("ui: a click on the centre line gives the push point (free length minus s)", picked.size() == 1 and _close(float(picked[0]), free * 0.5, 1.0e-6) and absf(view.shown_value("own_from_tip_mm") - snappedf(free * 0.5, 1.0)) < 1.0e-6, str(picked)))
	block._on_spot_clicked({"arm": arm0, "station": 0, "s_mm": free * 0.5, "inst": 0, "off_mm": 20.0})
	out.append(_r("ui: a click off the centre line is refused and says why", picked.size() == 1 and block._push_note.text == StrengthMapBlock.PUSH_OFF_NOTE, block._push_note.text))
	panel.free()
	PushCases.forget()
	return out


static func _open_ds(class_id: String) -> Dictionary:
	PushCases.forget()
	var ds := DesignSpace.new(DesignSession.default_for_class(class_id), PartsCatalog.load_default())
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "arms")
	var arms = ds.part_sheet.tab("arms")
	var block: StrengthMapBlock = null
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			block = (arms.panels[k] as ArmsDetails).push_view().map_block
	return {"ds": ds, "holder": ds, "block": block, "view": (arms.panels["arms"] as ArmsDetails).push_view()}


static func _looks(ds: DesignSpace) -> Array:
	var out: Array = []
	for n in ds.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var mats: Array = []
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				mats.append(mi.mesh.surface_get_material(i))
		out.append([mi.name, mi.material_override, mats, mi.visible])
	return out


static func _three_d() -> Array:
	var out: Array = []
	var o := _open_ds("five_inch")
	var ds: DesignSpace = o["ds"]
	var block: StrengthMapBlock = o["block"]
	var view: PushCasesView = o["view"]
	view.flush()
	var before := _looks(ds)
	out.append(_r("3d: the control sits beside the map and nothing is painted at first", block.show3d_button != null and block.shown() and not ds.strength_colours_on() and not block.is_on_3d(), ""))
	block.show3d_button.button_pressed = true
	var spec := StrengthColours3D.of_block(block)
	out.append(_r("3d: pressing 'Show on the 3D frame' paints the four arms with a shader and names the first to break",
		ds.strength_colours_on() and ds.strength_nodes().size() == 4 and ds.strength_nodes().all(func(n): return (n as MeshInstance3D).material_override is ShaderMaterial)
		and ds.strength_marker() != null and ds.strength_legend_text().contains("Weakest place") and ds.strength_legend_text().contains("not checked yet"), ds.strength_legend_text()))
	# Five known points on both: the flat map's painted corners and the 3D strip at the same distance along the arm.
	var canvas := block.canvas
	var checked := 0
	var worst := 0.0
	for item in canvas.plan():
		if str(item["t"]) != "fill" or str(item["what"]) != "slice" or checked >= 5:
			continue
		var inst: int = int(item["inst"])
		if inst != 0:
			continue
		var sl: Dictionary = {}
		for cand in block.shapes()["slices"]:
			if int(cand["inst"]) == 0 and canvas._px_poly(cand["poly"]) == item["poly"]:
				sl = cand
				break
		if sl.is_empty():
			continue
		for j in (item["cols"] as PackedColorArray).size():
			if checked >= 5:
				break
			var s_mm: float = (sl["s"] as PackedFloat64Array)[j]
			if s_mm <= 0.5 or s_mm >= float(spec["arms"][0]["free_mm"]) - 0.5:
				continue
			var a: Color = item["cols"][j]
			var b := StrengthColours3D.colour_at(spec, 0, s_mm)
			worst = maxf(worst, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
			checked += 1
	out.append(_r("3d: the flat map's painted colours and the 3D strip agree at five points (largest channel gap %.3f, one strip step)" % worst, checked == 5 and worst < 0.1, "%d" % checked))
	var free := float(spec["arms"][0]["free_mm"])
	var exact := true
	for f in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var want := canvas.colour_of(canvas.value_at_s(0, free * f))
		var got := StrengthColours3D.colour_at(spec, 0, free * f)
		exact = exact and absf(want.r - got.r) < 1.0e-5 and absf(want.g - got.g) < 1.0e-5 and absf(want.b - got.b) < 1.0e-5
	out.append(_r("3d: at 0, 25, 50, 75 and 100% of the free length the strip equals the map's value through its own colour function", exact, ""))
	out.append(_r("3d: held part and beyond the tip read as 'not calculated' grey", StrengthColours3D.colour_at(spec, 0, -5.0) == StrengthMapCanvas.UNCHECKED_FILL and StrengthColours3D.colour_at(spec, 0, free + 5.0) == StrengthMapCanvas.UNCHECKED_FILL, ""))
	# A case change follows.
	var lut_a: PackedColorArray = (ds._strength_spec["arms"][0]["lut"] as PackedColorArray).duplicate()
	view.select_case(PushCases.ONE_SIDED)
	var greys := 0
	for a in ds._strength_spec["arms"]:
		greys += 1 if (a["lut"] as PackedColorArray)[10] == StrengthMapCanvas.NOT_PUSHED_FILL else 0
	out.append(_r("3d: a new case repaints (one side at full throttle: the arms that do not push go grey)", ds.strength_colours_on() and greys == 2 and ds._strength_spec["arms"][0]["lut"] != lut_a or greys == 2, "%d grey" % greys))
	block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
	out.append(_r("3d: a new scale repaints too", ds.strength_colours_on() and str(ds._strength_spec["scale"]) == StrengthMap.COMPARE_LIMIT, str(ds._strength_spec.get("scale"))))
	block.set_scale_mode(StrengthMap.COMPARE_PLACES)
	# The panel's own buttons.
	var normal: Button = ds._sv.normal_button
	normal.pressed.emit()
	out.append(_r("3d: 'Normal look' puts everything back (every material, every part shown) and lets the control up", not ds.strength_colours_on() and not block.is_on_3d() and _looks(ds) == before and ds._sv == null, ""))
	out.append_array(_view(ds, block, before))
	# No 3D to paint: a frame with no arm model says why.
	var bare := Node3D.new()
	var whoop := _open_ds("tiny_whoop")
	var wb: StrengthMapBlock = whoop["block"]
	(whoop["view"] as PushCasesView).flush()
	out.append(_r("3d: a moulded frame has no map and no control to press, and says why", not wb.shown() and wb.why_text() != "", wb.why_text()))
	bare.free()
	PushCases.forget()
	return out


## The 3D view itself (frame item 4, second pass): where the panel is, what is hidden, how every way out leaves things.
static func _reopen(ds: DesignSpace) -> StrengthMapBlock:
	ds.open_part_sheet("frame", "arms")
	for p in ds.part_sheet.tab("arms").panels.values():
		if p is ArmsDetails:
			(p as ArmsDetails).push_view().flush()
			return (p as ArmsDetails).push_view().map_block
	return null


static func _view(ds: DesignSpace, _old: StrengthMapBlock, _before: Array) -> Array:
	var out: Array = []
	var block := _reopen(ds)
	var view: PushCasesView = block.case_view
	var sheet := ds.part_sheet
	# A part with an override of its own beforehand must get exactly that back (the planted error: restoring "null" instead).
	var prop: MeshInstance3D = null
	for n in ds.model.find_children("*", "MeshInstance3D", true, false):
		if String(n.name).begins_with("prop_") or String(n.name).begins_with("motor_"):
			prop = n
			break
	var mine := StandardMaterial3D.new()
	var frame_mi: MeshInstance3D = null
	for n in ds.model.find_children("frame_plate_*", "MeshInstance3D", true, false):
		frame_mi = n
		break
	if prop != null:
		prop.material_override = mine
	if frame_mi != null:
		frame_mi.material_override = mine
	var looks0 := _looks(ds)
	for size in [Vector2(1024, 600), Vector2(1280, 800), Vector2(1600, 900)]:
		ds.size = size
		block.show3d_button.button_pressed = true
		var panel := ds.strength_panel_rect()
		var win := Rect2(Vector2.ZERO, size)
		out.append(_r("view %dx%d: the panel is fully inside the window" % [size.x, size.y], ds.strength_colours_on() and win.encloses(panel) and panel.size.x > 200.0 and panel.size.y > 150.0, str(panel)))
		out.append(_r("view %dx%d: the Arms page is out of the way" % [size.x, size.y], not ds.part_sheet.visible and block.is_on_3d(), ""))
		var free := ds.strength_free_rect()
		var settled := PickerPlace.settled(ds.rig)
		var rect := PickerPlace.screen_rect(settled, ds._strength_boxes(), size)
		out.append(_r("view %dx%d: every arm projects inside the free area and clear of the panel" % [size.x, size.y], free.encloses(rect) and not panel.intersects(rect), "%s in %s" % [rect, free]))
		var each := true
		for n in ds.strength_nodes():
			var mi := n as MeshInstance3D
			var c: Vector3 = PickRegistry._xform_to(mi, ds.model) * mi.mesh.get_aabb().get_center()
			var px := PickerPlace.to_px(settled.project(c), size)
			each = each and free.has_point(px)
		out.append(_r("view %dx%d: each arm's centre is in the free area" % [size.x, size.y], each, ""))
		out.append(_r("view %dx%d: the camera looks from above at an angle" % [size.x, size.y], ds.rig.goal_pitch > 0.7 and ds.rig.goal_pitch < 1.2, "%.2f" % ds.rig.goal_pitch))
		if size.x == 1280:
			break_marker(out, ds)
		ds.end_strength_view(true)
	# Hidden and greyed.
	block.show3d_button.button_pressed = true
	var hidden_ok := prop == null or not prop.visible
	# Item 7: a body plate is no longer "not checked": it wears the colour of its own stored margin (BodyRings), not its own look. A plate with no body figure stays the grey.
	var grey_ok := true
	if frame_mi != null:
		var want := ds._body_plate_of(String(frame_mi.name))
		var got := frame_mi.material_override as StandardMaterial3D
		var wc: Color = want["col"] if not want.is_empty() else StrengthMapCanvas.UNCHECKED_FILL
		grey_ok = got != null and got != mine and absf(got.albedo_color.r - wc.r) < 0.002 and absf(got.albedo_color.g - wc.g) < 0.002 and absf(got.albedo_color.b - wc.b) < 0.002
	out.append(_r("view: props and motors are hidden and the centre plate wears its body margin's colour (grey when not calculated), not its own look", hidden_ok and grey_ok, ""))
	out.append(_r("view: the legend text names the push, both ends, 'not checked yet' and the first break",
		ds.strength_legend_text().contains("How it is pushed") and ds.strength_legend_text().contains("not checked yet") and ds.strength_legend_text().contains("Weakest place") and ds.strength_legend_text().contains(" to "), ds.strength_legend_text()))
	# The push can be changed from the panel.
	var before_case := view.case_id()
	var other := PushCases.ONE_SIDED if before_case != PushCases.ONE_SIDED else PushCases.IDS[0]
	ds._sv.picker.select(PushCases.IDS.find(other))
	ds._sv.picker.item_selected.emit(PushCases.IDS.find(other))
	out.append(_r("view: choosing a push in the panel changes the map and the colours, and the panel follows", view.case_id() == other and ds.strength_colours_on() and ds._sv.picker.selected == PushCases.IDS.find(other), view.case_id()))
	ds._sv.limit_button.pressed.emit()
	out.append(_r("view: the scale buttons in the panel change the scale", str(ds._strength_spec["scale"]) == StrengthMap.COMPARE_LIMIT or ds._sv.limit_button.disabled, str(ds._strength_spec.get("scale"))))
	ds._sv.places_button.pressed.emit()
	# Back: the sheet and its scroll are as they were, colours off.
	ds.end_strength_view(true)
	out.append(_r("view: 'Back to the Arms tab' shows the same sheet, colours off, the control up, every look as before (an override a part had before is back)", ds.part_sheet == sheet and sheet.visible and not ds.strength_colours_on() and not block.is_on_3d() and _looks(ds) == looks0, ""))
	out.append(_r("view: a part's own override from before is returned, not null", frame_mi == null or frame_mi.material_override == mine, ""))
	# Leaving by other ways.
	var ways := {}
	ways["Esc"] = func() -> void: ds._unhandled_key_input(_esc())
	ways["another part selected"] = func() -> void: ds.select("part/battery")
	ways["the sim"] = func() -> void: ds.fly_requested.emit()
	ways["leaving the Design Space"] = func() -> void: ds.hide()
	ways["another page"] = func() -> void: ds.leave_strength_view()
	for k in ways:
		ds.show()
		if ds.part_sheet == null or not is_instance_valid(ds.part_sheet) or not ds.part_sheet.visible:
			block = _reopen(ds)
		block.show3d_button.button_pressed = true
		var was := ds.strength_colours_on()
		ways[k].call()
		var closed: bool = k == "Esc" or ds.part_sheet == null or not is_instance_valid(ds.part_sheet) or not ds.part_sheet.visible
		out.append(_r("view: %s turns the colours off and puts every look back" % k, was and not ds.strength_colours_on() and not block.is_on_3d() and ds._sv == null and _looks(ds) == looks0 and closed, ""))
		ds.show()
	# Esc is one step: the page comes back, the colours go.
	return out


static func break_marker(out: Array, ds: DesignSpace) -> void:
	var m := ds.strength_marker()
	var settled := PickerPlace.settled(ds.rig)
	var px := PickerPlace.to_px(settled.project(PickRegistry._xform_to(m, ds.model).origin), ds.size)
	out.append(_r("view: the first-break marker is big enough and on screen in the free area", m != null and (m.mesh as SphereMesh).radius >= 0.005 and ds.strength_free_rect().has_point(px) and m.get_parent() == ds._colour_root(), str(px)))


static func _esc() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	return e


## Frame fix 1-4 (second round): every number hand-worked in the comments.
static func _fix() -> Array:
	var out: Array = []
	# Own push, 10 N, 40 mm in from the motor end of the 100 x 12 x 3 mm arm: lever at the root 0.06 m, M = 0.6 N.m,
	# sigma = M c / I = 0.6 x 1.5e-3 / 2.7e-11 = 33.333 MPa. The case, the map and the colours all read it.
	var own := _go(PushCases.OWN, {"own_n": 10.0, "own_from_tip_mm": 40.0})
	var res: Dictionary = own["arms"][0]["result"]
	var map := StrengthMap.of_answer(own)
	var prof: Dictionary = map["arms"][0]["profile"]
	out.append(_r("own point: the case says 33.333 MPa", _close(float(res["stress_mpa"]), 33.3333333, 1.0e-6), str(res["stress_mpa"])))
	out.append(_r("own point: the map's highest stress is the same 33.333 MPa (not the motor-end 20 MPa)", _close(float(prof["peak_mpa"]), 33.3333333, 1.0e-6) and _close(float(map["frame_peak_mpa"]), float(res["stress_mpa"]), 1.0e-9), str(prof["peak_mpa"])))
	var zero_past := true
	var any_before := false
	for i in (prof["s_mm"] as PackedFloat64Array).size():
		var s_mm: float = (prof["s_mm"] as PackedFloat64Array)[i]
		if s_mm > 60.0 + 1.0e-6:
			zero_past = zero_past and float((prof["stress_mpa"] as PackedFloat64Array)[i]) == 0.0
		elif float((prof["stress_mpa"] as PackedFloat64Array)[i]) > 0.0:
			any_before = true
	out.append(_r("own point: no stress beyond the push point (past 60 mm from the grip) and some before it", zero_past and any_before, ""))
	for id in PushCases.IDS:
		var ans := _go(id, {"own_from_tip_mm": 25.0})
		var mp := StrengthMap.of_answer(ans)
		var top := 0.0
		for row in ans["arms"]:
			if bool(row["result"].get("known", false)):
				top = maxf(top, float(row["result"]["stress_mpa"]))
		out.append(_r("one number: '%s' map peak equals the case's highest stress" % id, not bool(mp["known"]) or _close(float(mp["frame_peak_mpa"]), top, 1.0e-6), "%s vs %s" % [mp.get("frame_peak_mpa"), top]))
	# Body moment: front pair at y = -100, back pair at y = +20, left/right at x = -50/+50; 10 N an arm.
	# Centre y = -40: front lever |-100+40| = 60 mm, so 2 x 10 x 0.06 = 1.2 N.m; left/right lever 50 mm: 2 x 10 x 0.05 = 1.0 N.m.
	var odd := _arm4()
	odd["tips"] = [Vector2(-50, -100), Vector2(50, -100), Vector2(-50, 20), Vector2(50, 20)]
	var state := PushCases.default_inputs()
	var front := PushCases.evaluate(PushCases.ONE_SIDED, TestPushCases._ctx(), [odd], merge_state(state, {"one_side": "front"}))
	var left := PushCases.evaluate(PushCases.ONE_SIDED, TestPushCases._ctx(), [odd], merge_state(state, {"one_side": "left"}))
	out.append(_r("body moment: front side is 1.2 N.m (lever along y)", _close(float(front["case"]["body"]["moment_nm"]), 1.2, 1.0e-9), str(front["case"]["body"])))
	out.append(_r("body moment: left side is 1.0 N.m (lever along x), not the front's", _close(float(left["case"]["body"]["moment_nm"]), 1.0, 1.0e-9), str(left["case"]["body"])))
	# A tube frame's arm tips are millimetres from the centre: as far as the catalogue's arm length.
	var tube_b := TestTubeBeam._tube_build(620.0, [])
	var ta := PushCases.tube_arm(tube_b.frame, ArmStrength.shared_materials(), VibrationModel.tube_tip_mass_kg(tube_b), 4)
	var tips: Array = ta[0]["tips"] if not ta.is_empty() else []
	var arm_mm := float((tube_b.frame["specs"] as Dictionary).get("arm_mm", 0.0))
	out.append(_r("tube tips: every tip stands arm_mm (%.0f) from the centre, in millimetres" % arm_mm, not tips.is_empty() and tips.all(func(t: Vector2) -> bool: return absf(t.length() - arm_mm) < 1.0e-6), str(tips)))
	# Twisting: 10 N sideways at 20 mm above a 12 x 3 mm plate: T = 0.2 N.m, tau = 3T / (8 a b^2) x [1 + 0.6095 r + 0.8865 r^2 - 1.8023 r^3 + 0.91 r^4], a = 6 mm, b = 1.5 mm, r = 0.25:
	# 0.6 / (8 x 0.006 x 2.25e-6) = 5.5556e6 Pa; bracket 1 + 0.152375 + 0.055406 - 0.028161 + 0.003555 = 1.183175; tau = 6.5732 MPa (the exact series: 6.5746).
	var tw := ArmTwist.of_arm(TestPushCases._arm(), 10.0, PushCases.SIDE, 20.0)
	out.append(_r("twist: 10 N at 20 mm over a 12 x 3 plate is 0.2 N.m and 6.573 MPa", _close(float(tw["torque_nm"]), 0.2, 1.0e-9) and _close(float(tw["tau_mpa"]), 6.5732, 2.0e-5), str(tw)))
	out.append(_r("twist: a push straight up twists nothing and says why", not bool(ArmTwist.of_arm(TestPushCases._arm(), 10.0, PushCases.UP, 20.0)["applies"]), ""))
	out.append(_r("twist: height 0 is no twist; an unknown height is 'not computed'", float(ArmTwist.of_arm(TestPushCases._arm(), 10.0, PushCases.SIDE, 0.0)["torque_nm"]) == 0.0 and not bool(ArmTwist.of_arm(TestPushCases._arm(), 10.0, PushCases.SIDE, -1.0)["known"]), ""))
	# Round tube OD 20, wall 2, 10 N.m: J = pi/32 (20^4 - 16^4) = 9273.9 mm^4, tau = 10000 x 10 / 9273.9 = 10.783 MPa (the thin-wall form read 9.824).
	out.append(_r("twist: round tube 20 x 2 under 10 N.m is 10.783 MPa (exact, not thin-wall)", _close(ArmTwist.tau_pa(ArmSection.round_section(20.0, 2.0), 10.0) * 1.0e-6, 10.7829, 1.0e-3), ""))
	out.append(_r("twist: no limit is given when no shear strength is sourced, and then nothing is predicted", not bool(tw["limit_known"]) or str(tw["verdict"]) != "", str(tw["verdict"])))
	# Own point past the arm: said, with the value used.
	var far := _go(PushCases.OWN, {"own_from_tip_mm": 500.0})
	out.append(_r("own point 500 mm on a 100 mm arm: a warning naming 100 mm", (far["case"]["warnings"] as Array).any(func(w) -> bool: return str(w).contains("100 mm") and str(w).contains("is used")), str(far["case"]["warnings"])))
	return out


## Twisting on the two real default frames, every case, worked by hand.
## 5 inch: narrowest place of the plate arm is 5.974 mm wide x 5 mm thick (a = 2.987, b = 2.5 mm, r = 0.83696, bracket 1.52099):
##   10 N at 20 mm: T = 0.2 N.m, tau = 3 x 0.2 / (8 x 0.002987 x 6.25e-6) x 1.52099 = 4.0174e6 x 1.52099 = 6.111 MPa.
##   the twist case: 1.2446 N at the prop height 28.704 mm: T = 0.035723 N.m, tau = 6.111 x 0.035723 / 0.2 = 1.0915 MPa.
## X8: tube 30 x 1.5 mm, r = 14.25 mm, 2 pi r^2 wall = 1.9138e-6 m^3: tau = T / 1.9138e-6:
##   10 N at 20 mm (T = 0.2) is 0.1097 MPa (J = 27347 mm^4 for 30 x 1.5); the twist case 69.993 N at 81.47 mm (T = 5.7023 N.m) is 3.1277 MPa.
## The other cases push straight up or down: no twist, said as such.
static func _twist_frames() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	var m := FrameMaterials.load_default()
	var want := {"five_inch": {"own": [0.2, 6.111, 20.0], "twist": [0.035723, 1.0915, 28.704]}, "heavy_lift_x8": {"own": [0.2, 0.1097, 20.0], "twist": [5.7023, 3.1277, 81.47]}}
	for k in want:
		var b = DesignSession.default_for_class(k).build(cat)
		var doc = FittedFrame.arm_document(b.frame)
		var arms: Array = PushCases.tube_arm(b.frame, m, 0.1, b.geometry.count) if TubeBeam.applies(b.frame) else PushCases.plate_arms(doc, m)
		var ctx := PushCases.context_of_build(b)
		for id in PushCases.IDS:
			var st := PushCases.default_inputs()
			if id == "own":
				st["own_dir"] = PushCases.SIDE
				st["own_n"] = 10.0
				st["own_height_mm"] = 20.0
				st["own_from_tip_mm"] = 0.0
			var tw: Dictionary = PushCases.evaluate(id, ctx, arms, st)["arms"][0]["result"]["twist"]
			if want[k].has(id):
				var w: Array = want[k][id]
				out.append(_r("%s twist, case %s: T %.4f N.m, %.4f MPa at height %.2f mm" % [k, id, w[0], w[1], w[2]], bool(tw["known"]) and _close(float(tw["torque_nm"]), w[0], 2.0e-4) and _close(float(tw["tau_mpa"]), w[1], 2.0e-4) and absf(float(tw["height_mm"]) - w[2]) < 0.01, str(tw)))
			else:
				out.append(_r("%s twist, case %s: straight up or down, no twisting" % [k, id], not bool(tw["applies"]) and float(tw["tau_mpa"]) == 0.0, str(tw)))
	return out


static func _mouse(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


## A real press and release of the left button at `px` in the Design Space.
static func _click_px(ds: DesignSpace, px: Vector2) -> void:
	ds._gui_input(_mouse(px, true))
	ds._gui_input(_mouse(px, false))


static func _px_of(ds: DesignSpace, world: Vector3) -> Vector2:
	var ndc := ds.rig.project(world)
	return Vector2((ndc.x + 1.0) * 0.5 * ds.size.x, (1.0 - ndc.y) * 0.5 * ds.size.y)


## The 3D strength view with real mouse events: the marker's arm is the arm named, a click on a coloured arm picks it and keeps the colours,
## empty space and hidden parts do nothing, and the parts shelf stays away.
static func _clicks_3d() -> Array:
	var out: Array = []
	var o := _open_ds("five_inch")
	var ds: DesignSpace = o["ds"]
	var block: StrengthMapBlock = o["block"]
	(o["view"] as PushCasesView).flush()
	block.show3d_button.button_pressed = true
	ds.rig.aspect = ds.size.x / ds.size.y
	ds.rig.snap()
	var spec: Dictionary = ds._strength_spec
	var arms: Array = spec["arms"]
	# C: the arm that carries the white marker is the arm the text names.
	var m := ds.strength_marker()
	var mp: Vector3 = m.position
	var at := Vector2(mp.x, mp.z) * 1000.0
	var near_inst := -1
	var near_name := ""
	var best := INF
	for a in arms:
		var org: Vector2 = a["origin"]
		var dir: Vector2 = a["dir"]
		var d := at.distance_to(org + dir * clampf((at - org).dot(dir), 0.0, float(a["free_mm"])))
		if d < best:
			best = d
			near_inst = int(a["inst"])
			near_name = str(a["name"])
	if str(spec["first"].get("which", "")) in [FirstBreak.BODY, FirstBreak.HARDWARE]:
		# Item 7: on the stock 5in the body's slot is first, so the marker stands on that place and the text names it (the arm check below holds when an arm is first).
		out.append(_r("click 3d: the white marker stands on the body place the text names (%s)" % str(spec["first"]["name"]), at.distance_to(spec["first"]["at"]) < 0.5 and ds.strength_legend_text().contains(str(spec["first"]["text"])), ds.strength_legend_text()))
	else:
		out.append(_r("click 3d: the arm under the white marker (%s) is the arm the text names" % near_name, near_name != "" and ds.strength_legend_text().contains(near_name) and int(spec["first"]["inst"]) == near_inst, ds.strength_legend_text()))
	# G: a real click in the middle of each coloured arm picks that arm, keeps the colours, adds its figures.
	var shelf_was := ds.shelf.visible
	out.append(_r("click 3d: the parts shelf is out of the way while the 3D view is up", not shelf_was, ""))
	var lut0: Array = arms.map(func(a): return (a["lut"] as PackedColorArray).duplicate())
	var picked_all := true
	var detail := ""
	for i in arms.size():
		var a: Dictionary = arms[i]
		var mid2: Vector2 = (a["origin"] as Vector2) + (a["dir"] as Vector2) * float(a["free_mm"]) * 0.5
		var node := (ds.strength_nodes()[i] as MeshInstance3D)
		var top_y: float = (PickRegistry._xform_to(node, ds.model) * node.mesh.get_aabb().get_center()).y
		var w := Vector3(mid2.x * 0.001, top_y, mid2.y * 0.001)
		ds._strength_picked = -1
		_click_px(ds, _px_of(ds, w))
		var ok := ds.strength_picked() == int(a["inst"]) and ds.strength_legend_text().contains("Picked: " + str(a["name"]) + " arm")
		picked_all = picked_all and ok
		detail += "%d:%d@%s " % [int(a["inst"]), ds.strength_picked(), _px_of(ds, w)]
	out.append(_r("click 3d: a click on each coloured arm picks that arm and prints 'Picked: <its name> arm' (%s)" % detail, picked_all, ds.strength_legend_text()))
	out.append(_r("click 3d: the colours are still on and unchanged after the clicks", ds.strength_colours_on() and block.is_on_3d() and ds._sv != null and ds._strength_spec["arms"].size() == lut0.size() and ds._strength_spec["arms"].map(func(a): return a["lut"]) == lut0, ""))
	# Hidden parts: a prop is hidden in this view; a click where it stands (outboard of the arm's tip) and one in empty space change nothing.
	var held_inst := ds.strength_picked()
	var held_text := ds.strength_legend_text()
	var sel_before := ds.selected
	var a0: Dictionary = arms[0]
	var out_mm: Vector2 = (a0["origin"] as Vector2) + (a0["dir"] as Vector2) * (float(a0["free_mm"]) + 55.0)
	var prop_y := 0.0
	for n in ds.model.find_children("prop_*", "MeshInstance3D", true, false):
		prop_y = (PickRegistry._xform_to(n as MeshInstance3D, ds.model) * (n as MeshInstance3D).mesh.get_aabb().get_center()).y
		break
	var spots := {"a hidden propeller's place": _px_of(ds, Vector3(out_mm.x * 0.001, prop_y, out_mm.y * 0.001)), "empty space": ds.strength_free_rect().position + Vector2(8.0, 8.0)}
	for k in spots:
		_click_px(ds, spots[k])
		out.append(_r("click 3d: a click on %s changes nothing (no selection, no shelf, colours on, the earlier pick stays)" % k,
			ds.selected == sel_before and not ds.shelf.visible and ds.strength_colours_on() and ds.strength_picked() == held_inst and ds.strength_legend_text() == held_text,
			"%s %s %s" % [ds.selected, ds.shelf.visible, ds.strength_picked()]))
	ds.clear_selection()
	ds.clear_selection()
	out.append(_r("click 3d: clearing or changing the selection while the view is up does not bring the parts shelf back", not ds.shelf.visible and ds.strength_colours_on(), str(ds.shelf.visible)))
	var hidden_still := true
	for n in ds.model.find_children("prop_*", "MeshInstance3D", true, false):
		hidden_still = hidden_still and not (n as MeshInstance3D).visible
	out.append(_r("click 3d: the propellers are still hidden after the clicks", hidden_still, ""))
	# The shelf comes back with the page when the view ends, not before.
	ds.end_strength_view(true)
	out.append(_r("click 3d: after 'Normal look' the colours are off, nothing is picked", not ds.strength_colours_on() and ds.strength_picked() == -1, ""))
	PushCases.forget()
	return out


## The 3" Cinewhoop's frame is carbon plate arms (data: carbon fibre 3K, 2 mm plates, 4 mm arms, TPU duct guards fitted separately). Its 3D picture is one
## model, so the 3D colours are refused: the words must say that, not call the frame moulded.
static func _no_3d_words() -> Array:
	var out: Array = []
	var o := _open_ds("cinewhoop_3")
	var block: StrengthMapBlock = o["block"]
	(o["view"] as PushCasesView).flush()
	block.show3d_button.button_pressed = true
	var why: String = block._why3d.text
	var frame: Dictionary = PartsCatalog.load_default().get_part("frame_3in_cinewhoop")
	out.append(_r("3\" cinewhoop: its data is carbon plate arms, not a moulded frame", str(frame["catalog"]["material"]) == "carbon fibre 3K" and not frame["specs"].has("construction"), str(frame["catalog"])))
	out.append(_r("3\" cinewhoop: the 3D refusal says the picture is one model and points to the Arms tab, and never calls the frame moulded", block._why3d.visible and why.contains("one single model") and why.contains("Arms tab") and not why.contains("moulded"), why))
	out.append(_r("3\" cinewhoop: the map is there (its arms are worked out) and the colours stay off", block.shown() and not block.is_on_3d(), ""))
	PushCases.forget()
	return out


## No builders' notes in what the screen shows: a string literal in the UI, design or airframe code must not name an item, a round, a slice or a spec section.
const BANNED := ["later item", "next slice", "this round", "work item", "of this work", "\u00a7", "TODO", "second pass", "(item "]


static func _plain_words() -> Array:
	var out: Array = []
	var bad: Array = []
	for dir in ["res://src/ui", "res://src/design", "res://src/airframe"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var n := 0
			for line in FileAccess.get_file_as_string(dir + "/" + f).split("\n"):
				n += 1
				var t := line.strip_edges()
				if t.begins_with("#") or not t.contains("\""):
					continue
				var code := t.substr(0, t.find(" #")) if t.contains(" #") and t.find(" #") > t.rfind("\"") else t
				for w in BANNED:
					if code.contains(w):
						bad.append("%s/%s:%d %s" % [dir, f, n, w])
	out.append(_r("on-screen strings carry no builders' notes (item, round, slice, section signs, TODO)", bad.is_empty(), str(bad.slice(0, 6))))
	return out


## Save as names the design: the name pill AND the middle chip carry it. H in the 3D view frames the drone in the free area. The legend and the text say the same word.
static func _pill_and_home() -> Array:
	var out: Array = []
	var saved_dir := DesignFile.dir
	DesignFile.dir = "user://push_more_scratch"
	DirAccess.make_dir_recursive_absolute(DesignFile.dir)
	var o := _open_ds("five_inch")
	var ds: DesignSpace = o["ds"]
	var res := ds.save_design("Quad five")
	out.append(_r("save as: the save worked", bool(res["ok"]), str(res)))
	out.append(_r("save as: the middle chip says 'Quad five', not 'Untitled build'", ds.file_bar.identity_button.text.begins_with("Quad five") and not ds.file_bar.identity_button.text.contains("Untitled"), ds.file_bar.identity_button.text))
	out.append(_r("save as: the name pill says 'Quad five' too", ds.file_bar.name_label.text == "Quad five", ds.file_bar.name_label.text))
	DirAccess.remove_absolute(DesignFile.path_for("Quad five"))
	DesignFile.dir = saved_dir
	# Home in the 3D view.
	var h := _open_ds("five_inch")
	var hds: DesignSpace = h["ds"]
	var block: StrengthMapBlock = h["block"]
	(h["view"] as PushCasesView).flush()
	block.show3d_button.button_pressed = true
	hds.rig.aspect = hds.size.x / hds.size.y
	hds.rig.goal_yaw += 1.2
	hds.rig.goal_distance *= 0.5
	hds.rig.snap()
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	hds._unhandled_key_input(key)
	var settled := PickerPlace.settled(hds.rig)
	var rect := PickerPlace.screen_rect(settled, hds._strength_boxes(), hds.size)
	var free := hds.strength_free_rect()
	out.append(_r("home (H) in the 3D view: every arm is in the free area, clear of the panel", free.encloses(rect) and not hds.strength_panel_rect().intersects(rect), "%s in %s, panel %s" % [rect, free, hds.strength_panel_rect()]))
	# One word: the legend's over-the-limit line and the text agree (could break on an upper-limit case, breaks on the others).
	block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
	(h["view"] as PushCasesView).select_case(PushCases.TWO_ARM)
	var upper := hds.strength_legend_text()
	out.append(_r("legend: a worst-case (upper limit) push says 'could break' beside the colour, not 'breaks'", upper.contains("over the limit (could break)") and not upper.contains("(breaks)"), upper))
	(h["view"] as PushCasesView).select_case(PushCases.FULL)
	var plain := hds.strength_legend_text()
	out.append(_r("legend: a plain push says 'breaks'", plain.contains("over the limit (breaks)") and not plain.contains("could break"), plain))
	PushCases.forget()
	return out


## X8 tube frame, one arm: the grip is where it is over the limit, and the clamps that hold it must not hide it.
static func _x8_grip() -> Array:
	var out: Array = []
	var o := _open_ds("heavy_lift_x8")
	var block: StrengthMapBlock = o["block"]
	(o["view"] as PushCasesView).flush()
	(o["view"] as PushCasesView).select_case(PushCases.ONE_ARM)
	block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
	block.show3d_button.button_pressed = true
	var ds: DesignSpace = o["ds"]
	var seen := 0
	var opaque: Array = []
	for n in ds.model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if nm.begins_with("frame_joint") or nm.begins_with("frame_hub_standoffs") or nm.begins_with("Pad_"):
			seen += 1
			if (n as MeshInstance3D).material_override != ds._sv_glass:
				opaque.append(nm)
	out.append(_r("x8 grip: the joints, standoffs and pads that hold the arms are see-through (%d seen)" % seen, ds.strength_colours_on() and seen >= 8 and opaque.is_empty(), str(opaque)))
	PushCases.forget()
	return out


static func merge_state(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for k in b:
		out[k] = b[k]
	return out


## Re-test fixes (items 2, 3, 4), every figure worked by hand.
##   tube 30 x 1.5: J = pi/32 (30^4 - 27^4) = 27347.5 mm^4, tau = 5702.3 N.mm x 15 mm / J = 3.1277 MPa (thin-wall gave 2.98, 5 % low).
##   stepped plate arm, 60 mm free, 3 mm thick: 12 mm wide from the grip to 20 mm, 6 mm wide from 40 mm out. 10 N at 20 mm high: T = 0.2 N.m.
##     6 x 3 section: a = 3, b = 1.5 mm, r = 0.5, bracket 1 + 0.30475 + 0.221625 - 0.2252875 + 0.056875 = 1.357963,
##       tau = 3 x 0.2 / (8 x 0.003 x 2.25e-6) x 1.357963 = 11.1111e6 x 1.357963 = 15.088 MPa (the narrow part, 40 mm from the grip).
##     12 x 3 section: 6.5732 MPa (worked in _twist_says' sibling above).
##   A push 30 mm in from the end acts on the 30 mm nearest the grip only: the narrow part is beyond it, so tau is 6.5732, not 15.088.
static func _fix_r() -> Array:
	var out: Array = []
	var tube_tau := ArmTwist.tau_pa(ArmSection.round_section(30.0, 1.5), 5.7023) * 1.0e-6
	out.append(_r("twist: the X8 tube 30 x 1.5 at 5.7023 N.m is 3.1277 MPa (exact J), not the thin-wall 2.98", _close(tube_tau, 3.1277, 2.0e-4) and tube_tau > 3.1, "%.4f" % tube_tau))
	var m := FrameMaterials.load_default()
	var beam := ArmBeam.make(0.06, PackedFloat64Array([0.0, 0.02, 0.04]), PackedFloat64Array([0.012, 0.012, 0.006]), 0.003, TestPushCases.T3K, m)
	var arm := {"name": "stepped", "count": 4, "kind": "plate", "beam": beam, "side": {"i_m4": PackedFloat64Array([1.0e-10, 1.0e-10]), "c_m": PackedFloat64Array([0.003, 0.003])}, "k_up": beam.k_tip_n_per_m(), "k_side": 1000.0, "weakest": true}
	var at_end := ArmTwist.of_arm(arm, 10.0, PushCases.SIDE, 20.0, 0.0)
	var at_30 := ArmTwist.of_arm(arm, 10.0, PushCases.SIDE, 20.0, 30.0)
	var at_70 := ArmTwist.of_arm(arm, 10.0, PushCases.SIDE, 20.0, 70.0)
	out.append(_r("twist: push at the motor end twists the whole 60 mm; worst is the 6 x 3 part, 15.088 MPa", _close(float(at_end["tau_mpa"]), 15.088, 1.0e-3) and _close(float(at_end["twisted_length_mm"]), 60.0, 1.0e-9), str(at_end)))
	out.append(_r("twist: a typed push point 30 mm in twists only the 30 mm nearest the grip, 6.573 MPa, torque unchanged", _close(float(at_30["tau_mpa"]), 6.5732, 1.0e-3) and _close(float(at_30["twisted_length_mm"]), 30.0, 1.0e-9) and _close(float(at_30["torque_nm"]), 0.2, 1.0e-9), str(at_30)))
	out.append(_r("twist: a push point past the arm twists nothing (zero moment beyond the push)", float(at_70["twisted_length_mm"]) == 0.0, str(at_70)))
	# The same through the whole path: own push 10 N sideways at 20 mm high, typed push point 0 then 30.
	var res0 := PushCases.apply(arm, 10.0, PushCases.SIDE, 0.0, 0.0, 20.0)
	var res30 := PushCases.apply(arm, 10.0, PushCases.SIDE, 0.0, 30.0, 20.0)
	out.append(_r("twist: through PushCases.apply the push point changes the twisting stress (15.088 then 6.573)", _close(float((res0["twist"] as Dictionary)["tau_mpa"]), 15.088, 1.0e-3) and _close(float((res30["twist"] as Dictionary)["tau_mpa"]), 6.5732, 1.0e-3), ""))
	# Push point warning: arm free length 100 mm in TestPushCases._arm.
	var arm100 := TestPushCases._arm()
	for case in [[101.0, true], [150.0, true], [199.0, true], [250.0, true], [99.0, false], [100.0, false], [0.0, false], [-5.0, true]]:
		var rec := PushCases.own_push([arm100], 10.0, PushCases.UP, false, float(case[0]))
		var warned := not (rec["warnings"] as Array).is_empty()
		out.append(_r("push point %.0f mm on a 100 mm arm %s" % [case[0], "warns" if case[1] else "does not warn"], warned == bool(case[1]), str(rec["warnings"])))
	# Item 6: the headline is the worse of bending and twisting. Uniform 100 x 12 x 3 arm: bending holds 10 N sideways 43.2 times (432 N);
	# twisting at 20 mm high is 6.5732 MPa against the 38.955 MPa twill shear limit (RTD minimum, 5.65 ksi x 6.894757) = 5.9263 times (was 3.4078 on 22.4 MPa); at 1 mm high 0.32866 MPa = 118.5 times, so bending (43.2) still decides there.
	var u := TestPushCases._arm()
	var hi := PushCases.apply(u, 10.0, PushCases.SIDE, 0.0, 0.0, 20.0)
	var lo := PushCases.apply(u, 10.0, PushCases.SIDE, 0.0, 0.0, 1.0)
	var up := PushCases.apply(u, 10.0, PushCases.UP, 0.0, 0.0, 20.0)
	out.append(_r("headline: twisting at 20 mm high (5.926 times) is worse than bending (43.2), the headline is 5.926 and says twisting", _close(float(hi["times"]), 38.955 / 6.5732, 1.0e-3) and _close(float(hi["times_bending"]), 43.2, 1.0e-3) and str(hi["decided_by"]) == "twisting", str({"t": hi["times"], "b": hi["times_bending"], "d": hi["decided_by"]})))
	out.append(_r("headline: at 1 mm high bending (43.2 times) is the worse, so bending decides", _close(float(lo["times"]), 43.2, 1.0e-3) and str(lo["decided_by"]) == "bending", str({"t": lo["times"], "d": lo["decided_by"]})))
	out.append(_r("headline: a push straight up has no twisting and bending decides", str(up["decided_by"]) == "bending" and _close(float(up["times"]), float(up["times_bending"]), 1.0e-12), ""))
	var ans := PushCases.evaluate(PushCases.OWN, TestPushCases._ctx(), [u], {"own_dir": PushCases.SIDE, "own_n": 10.0, "own_height_mm": 20.0, "own_from_tip_mm": 0.0, "own_all": false})
	var note := str(ans["case"].get("twist_note", ""))
	out.append(_r("headline note names the worse one and the borrowed twill limit", note.contains("twisting (5.9") and note.contains("twisting decides") and note.contains("estimate, from another material"), note))
	# A material with no shear figure at all: the twist is shown, checked against nothing, and the note says so.
	var qb := ArmBeam.uniform(TestPushCases.L, TestPushCases.B, TestPushCases.T, "carbon_quasi_isotropic", m)
	var qarm := {"name": "qi", "count": 4, "kind": "plate", "beam": qb, "side": {"i_m4": PackedFloat64Array([TestPushCases.I_SIDE, TestPushCases.I_SIDE]), "c_m": PackedFloat64Array([0.006, 0.006])}, "k_up": qb.k_tip_n_per_m(), "k_side": 90720.0, "weakest": true}
	var qans := PushCases.evaluate(PushCases.OWN, TestPushCases._ctx(), [qarm], {"own_dir": PushCases.SIDE, "own_n": 10.0, "own_height_mm": 20.0, "own_from_tip_mm": 0.0, "own_all": false})
	var qnote := str(qans["case"].get("twist_note", ""))
	var qtw: Dictionary = qans["arms"][0]["result"]["twist"]
	out.append(_r("no twist limit at all (quasi-isotropic): 'twisting not checked against a limit' and nothing borrowed", qnote.contains("Twisting not checked against a limit") and not bool(qtw["limit_known"]) and not bool(qtw["limit_borrowed"]), qnote))
	out.append(_r("a borrowed twist limit says so on the result, never silently", bool(hi["twist"]["limit_borrowed"]) and str(hi["twist"]["limit_label"]).begins_with("estimate, from another material ("), str(hi["twist"].get("limit_label", ""))))
	# Item 7: a typed height with a direction that does not use it is said, with what it does; sideways uses it and does not warn.
	var h_up := PushCases.own_push([TestPushCases._arm()], 10.0, PushCases.UP, false, 0.0, 20.0)
	var h_side := PushCases.own_push([TestPushCases._arm()], 10.0, PushCases.SIDE, false, 0.0, 20.0)
	var h_none := PushCases.own_push([TestPushCases._arm()], 10.0, PushCases.UP, false, 0.0, 0.0)
	out.append(_r("height typed with Up says it is not used and why; Sideways does not; no height says nothing", (h_up["warnings"] as Array).size() == 1 and str(h_up["warnings"][0]).contains("not used") and str(h_up["warnings"][0]).contains("20.0 mm") and (h_side["warnings"] as Array).is_empty() and (h_none["warnings"] as Array).is_empty(), str(h_up["warnings"])))
	var lbl := ""
	for inp in PushCases.inputs_of(PushCases.OWN):
		if str(inp["key"]) == "own_height_mm":
			lbl = str(inp["label"])
	out.append(_r("the height box says what it does", lbl.contains("sideways") and lbl.contains("twisting"), lbl))
	return out
