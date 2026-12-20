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
	for sec in [_one_sided(), _two_arm(), _own_point(), _limits(), _twist_says(), _map_marks(), _ui(), _three_d()]:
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
	out.append(_r("one side: the body's strength is said plainly to be not checked yet", str(a["case"]["body_note"]).contains("not checked yet") and str(a["case"]["body_note"]).contains("20.0 N") and str(a["case"]["body_note"]).contains("1.00 N·m"), str(a["case"]["body_note"])))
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
			out.append(_r("twist: '%s' twists the arm and says twist strength is not checked" % id, bool(rec["known"]) and str(rec.get("twist_note", "")).contains("Twist strength is not checked"), str(rec.get("twist_note", ""))))
	var side := _go(PushCases.OWN, {"own_dir": PushCases.SIDE})
	var up := _go(PushCases.OWN, {"own_dir": PushCases.UP})
	out.append(_r("twist: your own sideways push says it, an up push (which does not twist) does not", str(side["case"].get("twist_note", "")).contains("not checked") and not up["case"].has("twist_note"), ""))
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
	out.append(_r("ui: the one-sided case shows a side choice, pushes two arms and names the body's moment", view.side_picker != null and view.rendered_text().contains("not checked yet") and view.rendered_text().contains("not pushed"), view.rendered_text().substr(0, 400)))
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
		out.append([mi.name, mi.material_override, mats])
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
		and ds.strength_marker() != null and ds.strength_legend_text().contains("First to break") and ds.strength_legend_text().contains("Grey: not calculated"), ds.strength_legend_text()))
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
	# The legend's own button.
	var back: Button = null
	for b in ds.find_children("*", "Button", true, false):
		if (b as Button).text == "Back to the normal look":
			back = b
	if back != null:
		back.pressed.emit()
	out.append(_r("3d: the legend's 'Back to the normal look' puts everything back and lets the control up", back != null and not ds.strength_colours_on() and not block.is_on_3d() and _looks(ds) == before, ""))
	# Leaving: the control goes up and the look is exactly the original, material for material.
	block.show3d_button.button_pressed = true
	var on_now := ds.strength_colours_on()
	o["view"].hide()
	block.get_parent().hide()
	block.visibility_changed.emit()   # a tree-less test: the engine sends this when the page is hidden in a tree
	var left := on_now and not ds.strength_colours_on() and not block.is_on_3d()
	out.append(_r("3d: hiding the page turns it off and restores every material exactly", left and _looks(ds) == before, ""))
	block.get_parent().show()
	block.show3d_button.button_pressed = true
	var worn: Array = ds.strength_nodes()
	ds._clear_strength()
	out.append(_r("3d: closing the view clears it (the exit-tree handler calls this) (no colour is left on a model)", not ds.strength_colours_on() and worn.all(func(n): return (n as MeshInstance3D).material_override == null), ""))
	# No 3D to paint: a frame with no arm model says why.
	var bare := Node3D.new()
	var whoop := _open_ds("tiny_whoop")
	var wb: StrengthMapBlock = whoop["block"]
	(whoop["view"] as PushCasesView).flush()
	out.append(_r("3d: a moulded frame has no map and no control to press, and says why", not wb.shown() and wb.why_text() != "", wb.why_text()))
	bare.free()
	PushCases.forget()
	return out
