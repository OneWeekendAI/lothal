class_name TestF100CCrash
extends RefCounted
## FRAME-100 C1/C2: crash speed that breaks an arm, the failure order, and replaceable arms. Fails without the fix when:
##   - the energy law is wrong (the hand case below: F = 272.7 N, k = 19 722 N/m, 0.5 kg -> 2.75 m/s, 0.385 m);
##   - the mass is ignored (a doubled mass must lower the break speed by sqrt 2);
##   - the motor mount is given a figure again (a tensile strength used as a bearing strength: 36 000 N for the reference);
##   - unibody is not read from the layout (equal arm and plate thickness must say "not replaceable").

static func _near(a: float, b: float, rel: float) -> bool:
	return absf(a - b) <= rel * absf(b)


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	var materials := FrameMaterials.load_default()

	# --- HAND CHECK. Uniform carbon 3K arm, 12 mm x 5 mm, 110 mm; E = 70 GPa, sigma_u = 600 MPa (materials.json).
	#   I = b t^3 / 12 = 0.012 * 1.25e-7 / 12 = 1.25e-10 m^4;  k = 3 E I / L^3 = 26.25 / 1.331e-3 = 19 721.5 N/m
	#   F_break = sigma b t^2 / (6 L) = 600e6 * 0.012 * 25e-6 / 0.66 = 272.73 N
	#   v = F / sqrt(k m):  m = 0.5 kg -> 272.73 / 99.30 = 2.746 m/s;  m = 0.04 kg -> 272.73 / 28.09 = 9.71 m/s
	#   h = v^2 / (2 * 9.80665) = 0.3845 m
	var beam := ArmBeam.uniform(0.11, 0.012, 0.005, "carbon_3k_twill_0_90", materials, 0.04)
	var cap := ArmStrength.capacity(beam, materials)
	r.append(TestResult.new("f100 c1 hand: the beam gives k = 19 721.5 N/m and F_break = 272.73 N",
		_near(beam.k_tip_n_per_m(), 19721.5, 1.0e-3) and _near(float(cap["break_load_n"]), 272.73, 1.0e-3),
		"k %.1f F %.2f" % [beam.k_tip_n_per_m(), float(cap["break_load_n"])]))
	var hand := CrashImpact.bracket(272.73, 19721.5, 0.5, 0.04)
	r.append(TestResult.new("f100 c1 hand: 0.5 kg breaks at 2.746 m/s (0.3845 m drop), the 0.04 kg tip mass at 9.71 m/s",
		bool(hand["known"]) and _near(float(hand["v_break_whole_ms"]), 2.746, 2.0e-3) and _near(float(hand["drop_whole_m"]), 0.3845, 4.0e-3) \
		and _near(float(hand["v_break_tip_ms"]), 9.71, 2.0e-3),
		"%.4f m/s %.4f m %.4f m/s" % [float(hand["v_break_whole_ms"]), float(hand["drop_whole_m"]), float(hand["v_break_tip_ms"])]))
	var heavy := CrashImpact.bracket(272.73, 19721.5, 1.0, 0.04)
	r.append(TestResult.new("f100 c1: twice the mass lowers the break speed by sqrt 2 (the mass is read)",
		_near(float(heavy["v_break_whole_ms"]) * sqrt(2.0), float(hand["v_break_whole_ms"]), 1.0e-9), ""))
	r.append(TestResult.new("f100 c1: no strength, no stiffness or no mass is 'not computed', never a zero speed that reads as weak",
		not bool(CrashImpact.bracket(0.0, 1.0, 1.0, 1.0)["known"]) and not bool(CrashImpact.bracket(1.0, 0.0, 1.0, 1.0)["known"]) \
		and not bool(CrashImpact.bracket(1.0, 1.0, 0.0, 1.0)["known"]) and CrashImpact.phrase(CrashImpact.bracket(0.0, 1.0, 1.0, 1.0)).begins_with("not computed"), ""))

	# --- The reference 5-inch (frame_5in_freestyle, published 12 mm arm width).
	var ref := ReferenceBuild.build()
	var res := CrashImpact.for_build(ref)
	# The arm breaks where the centre plate's edge holds it (ArmClamp): the shipped 5" drawing's plate is 50 mm wide, so the
	# diagonal leaves it 25*sqrt(2) mm out and the free beam is 110 minus that. sigma b t^2 / (6 L) at the width the arm has
	# THERE: the width the drawing's slots and bolt holes leave at its weakest section, at that section's moment arm (the old
	# figures were 272.73 N for the 12 mm root width over the full 110 mm, then the drawing's solid 14 mm width at the grip).
	var fitted_beam := ArmStrength.beam_of(FittedFrame.arm_document(ref.frame), ArmStrength.shared_materials())
	var weakest_s := float(ArmStrength.capacity(fitted_beam, ArmStrength.shared_materials())["weakest_s_m"])
	var free_m := 0.110 - 0.025 * sqrt(2.0)
	# 137.758 MPa, not 600: 4239d06 / 84a711c rate a 45-degree arm in the 0/90 twill at its 45-degree ultimate (NCAMP NCP-RP-2008-003
	# p. 35); the shipped drawing does not say how its sheet lay, so the lower of the two directions is read. Re-pinned 2026-12-29.
	var by_hand_break := 137.758e6 * fitted_beam.width_at(weakest_s) * 0.005 * 0.005 / (6.0 * (free_m - weakest_s))
	var recomputed := float(res["f_break_n"]) / sqrt(float(res["k_tip_n_per_m"]) * ref.mass_properties.total_mass_kg)
	r.append(TestResult.new("f100 c1: the reference 5-inch is computed, from its own mass, stiffness and breaking load",
		bool(res["known"]) and _near(float(res["v_break_whole_ms"]), recomputed, 1.0e-9) \
		and _near(float(res["mass_whole_kg"]), ref.mass_properties.total_mass_kg, 1.0e-9) and _near(float(res["f_break_n"]), by_hand_break, 1.0e-6),
		CrashImpact.phrase(res)))
	r.append(TestResult.new("f100 c1: the bracket is ordered (whole aircraft breaks it slower than the tip mass alone)",
		float(res["v_break_whole_ms"]) < float(res["v_break_tip_ms"]) and float(res["drop_whole_m"]) < float(res["drop_tip_m"]), ""))
	# A frame with no published arm width is not computed from a generated width.
	var race := CrashImpact.for_build(Build.from_ids(catalog, "frame_5in_race", "motor_2207_1960kv", "prop_5x43x3", ReferenceBuild.BATTERY_ID))
	r.append(TestResult.new("f100 c1: a frame whose arm width is not published says so and gives no speed",
		not bool(race["known"]) and str(race["reason"]).contains("not published"), str(race["reason"])))

	# --- Failure order.
	var order: Array = res["order"]
	var names: Array = []
	for e in order:
		names.append(str(e["part"]))
	var arm_bolts_not_computed := false
	var standoffs_not_computed := false
	var mount_not_computed := false
	var any_mount_figure := false
	for e in order:
		if e["part"] == "plate around the arm bolts" and not bool(e["computed"]) and str(e["note"]).begins_with("not computed"):
			arm_bolts_not_computed = true
		if e["part"] == "standoffs" and not bool(e["computed"]) and str(e["note"]).begins_with("not computed"):
			standoffs_not_computed = true
		if str(e["part"]).begins_with("motor mount"):
			mount_not_computed = not bool(e["computed"]) and str(e["note"]).begins_with("not computed") and float(e["tip_load_n"]) == 0.0
			any_mount_figure = bool(e["computed"]) or float(e["tip_load_n"]) != 0.0
	r.append(TestResult.new("f100 c1: the reference breaks at the arm first; the motor mount, arm bolts and standoffs are listed not computed (no bearing strength is sourced, so no mount figure such as 36 000 N appears)",
		str(res["breaks_first"]).begins_with("the arm, ") and order.size() == 4 and mount_not_computed and not any_mount_figure \
		and arm_bolts_not_computed and standoffs_not_computed, str(names)))
	# The fixed-up number must not leak into the page text either (it was the tensile strength standing in for a bearing strength).
	var shown_text := JSON.stringify(order)
	r.append(TestResult.new("f100 c1: no '36000' or '36 000' appears anywhere in the failure order",
		not shown_text.contains("36000") and not shown_text.contains("36 000"), shown_text))
	# --- C2 replaceable arms.
	var sep := CrashImpact.replaceability(AirframeDocument.from_catalog_frame(catalog.get_part("frame_5in_freestyle")))
	r.append(TestResult.new("f100 c2: a frame with 5 mm arms over 2.5 mm plates has separate, replaceable arms",
		bool(sep["known"]) and not bool(sep["unibody"]) and bool(sep["replaceable"]), str(sep)))
	var uni_frame: Dictionary = (catalog.get_part("frame_5in_freestyle") as Dictionary).duplicate(true)
	uni_frame["specs"]["arm_thickness_mm"] = uni_frame["specs"]["plate_thickness_mm"]
	var uni := CrashImpact.replaceability(AirframeDocument.from_catalog_frame(uni_frame))
	r.append(TestResult.new("f100 c2: arms cut from the plate's own thickness are unibody and not replaceable",
		bool(uni["known"]) and bool(uni["unibody"]) and not bool(uni["replaceable"]), str(uni)))
	var moulded := CrashImpact.replaceability_of_frame(catalog.get_part("frame_65mm_whoop"))
	r.append(TestResult.new("f100 c2: a moulded frame is one piece, not replaceable",
		bool(moulded["unibody"]) and not bool(moulded["replaceable"]), str(moulded)))

	# --- The Airframe page shows it.
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(catalog.get_part("frame_5in_freestyle")))
	var before := panel.row_text("crash_speed")
	panel.render_tube(catalog.get_part("frame_5in_freestyle"), ref)
	var speed := panel.row_text("crash_speed")
	var first := panel.row_text("breaks_first")
	var repl := panel.row_text("arm_replaceable")
	var note := panel.strength_note_text()
	panel.free()
	r.append(TestResult.new("f100 c1/c2 ui: with a fitted build the Arms page shows the crash speed, what breaks first and whether the arm is replaceable",
		before.begins_with("—") and before.contains("needs a fitted build") and speed.contains("m/s") and speed.contains("drop") and first.begins_with("the arm, ") \
		and repl.begins_with("yes"), "%s | %s | %s" % [speed, first, repl]))
	r.append_array(_softer_arm(catalog, ref))
	r.append_array(_one_place(catalog, ref))
	r.append(TestResult.new("f100 c1 ui: the page footnote calls the crash speed a bracket and lists what is not computed",
		note.contains("bracket") and note.contains("not computed"), note))
	return r


## The shipped 5-inch drawing with its third arm cut to half width and pinched in the middle (the capture tool's "weak" frame).
static func _weak_doc(catalog: PartsCatalog, pinch_width: float = 0.25, plate_index: int = 2) -> AirframeDocument:
	var doc := FittedFrame.arm_document(catalog.get_part("frame_5in_freestyle"))
	var plate: Dictionary = doc.plates[plate_index]
	var out_pts := AirframeDocument.points_of(plate["outline"])
	var dir := AirframeDocument.point_of(plate["tip_point"]).normalized()
	var across := Vector2(-dir.y, dir.x)
	var squeezed := PackedVector2Array()
	for p in out_pts:
		var along := p.dot(dir)
		squeezed.append(dir * along + across * p.dot(across) * (pinch_width if absf(along - 70.0) < 12.0 else 0.5))
	plate["outline"] = AirframeDocument.flatten(squeezed)
	if pinch_width < 0.5:
		plate["holes"] = []
	return doc


## A softer arm stores more energy, so the arm with the lowest breaking LOAD is not always the one with the lowest crash SPEED.
## Expected figures are worked out here arm by arm from F / sqrt(k m), not through CrashImpact's own choice of arm.
static func _softer_arm(catalog: PartsCatalog, ref: Build) -> Array:
	var r: Array = []
	var m := ArmStrength.shared_materials()
	var doc := _weak_doc(catalog)
	var aset := ArmStrength.arm_set(doc, m)
	var m_whole := ref.mass_properties.total_mass_kg
	var m_tip := VibrationModel.tip_mass_kg_for(ref)
	var speeds: Array = []
	var tips: Array = []
	for a in aset["arms"]:
		var f := float(ArmStrength.capacity(a["beam"], m)["break_load_n"])
		var k := (a["beam"] as ArmBeam).k_tip_n_per_m()
		speeds.append(f / sqrt(k * m_whole))
		tips.append(f / sqrt(k * m_tip))
	var lowest := INF
	var at := -1
	for i in speeds.size():
		if speeds[i] < lowest:
			lowest = speeds[i]
			at = i
	var tip_lowest := INF
	for t in tips:
		tip_lowest = minf(tip_lowest, t)
	var weakest_i := int(aset["weakest"])
	r.append(TestResult.new("f100 c crash: the premise holds, the lowest-load arm is not the lowest-speed arm",
		weakest_i != at and absf(speeds[weakest_i] - lowest) > 0.02, "weakest %d at %.3f, lowest speed arm %d at %.3f" % [weakest_i, speeds[weakest_i], at, lowest]))
	var res := CrashImpact.for_document(doc, m, m_whole, m_tip, ArmStrength.beam_of(doc, m), aset)
	r.append(TestResult.new("f100 c crash: the quoted crash speed is the lowest over all arms, in both ends of the bracket",
		_near(float(res["v_break_whole_ms"]), lowest, 1.0e-9) and _near(float(res["v_break_tip_ms"]), tip_lowest, 1.0e-9),
		"whole %.4f want %.4f, tip %.4f want %.4f" % [float(res["v_break_whole_ms"]), lowest, float(res["v_break_tip_ms"]), tip_lowest]))
	r.append(TestResult.new("f100 c crash: the breaking load is still the lowest-load arm's",
		_near(float(res["f_break_n"]), float(ArmStrength.capacity(aset["arms"][weakest_i]["beam"], m)["break_load_n"]), 1.0e-9), ""))
	var panel := ArmsDetails.new()
	panel.render(doc)
	panel.render_tube(catalog.get_part("frame_5in_freestyle"), ref)
	var row := panel.row_text("crash_speed")
	panel.free()
	r.append(TestResult.new("f100 c crash: the Arms tab row quotes that speed (1.2, not the narrowed arm's 1.5); three arms tie, so none is named",
		row.contains("about %.1f m/s" % lowest) and not row.contains("about %.1f m/s" % speeds[weakest_i]) and not row.contains("arm)"), row))
	# Half width and no pinch: the narrowed arm is now alone in being lowest, so it is named.
	var lone_doc := _weak_doc(catalog, 0.5)
	var lone_set := ArmStrength.arm_set(lone_doc, m)
	var lone := ArmsDetails.new()
	lone.render(lone_doc)
	lone.render_tube(catalog.get_part("frame_5in_freestyle"), ref)
	var lone_row := lone.row_text("crash_speed")
	lone.free()
	var lone_name := str(lone_set["arms"][2]["name"])
	r.append(TestResult.new("f100 c crash: an arm alone in being lowest is named", lone_row.contains("(%s arm)" % lone_name), lone_row))
	# Four alike arms: nothing named, same figure as the first arm.
	var alike := ArmsDetails.new()
	alike.render(FittedFrame.arm_document(catalog.get_part("frame_5in_freestyle")))
	alike.render_tube(catalog.get_part("frame_5in_freestyle"), ref)
	var alike_row := alike.row_text("crash_speed")
	alike.free()
	r.append(TestResult.new("f100 c crash: four alike arms name no arm", not alike_row.contains("arm)"), alike_row))
	return r


## "Breaks first" on the left and the push block's "Where" on the right say where the arm breaks: one answer, one wording.
static func _one_place(catalog: PartsCatalog, ref: Build) -> Array:
	var r: Array = []
	var frame := catalog.get_part("frame_5in_freestyle")
	# The slotted shipped drawing (breaks in a slot) and a plain uniform arm (breaks at its grip).
	var cases := {"a slotted arm": FittedFrame.arm_document(frame), "a plain arm": TestArmAll._doc(-1)}
	for label in cases:
		PushCases.forget()
		var panel := ArmsDetails.new()
		panel.render(cases[label])
		panel.render_tube(frame, ref)
		panel.push_view().flush()
		var view := panel.push_view()
		view.select_case(PushCases.FULL)
		var answer: Dictionary = view.answer()
		var where := str(answer["arms"][maxi(int(answer["worst"]), 0)]["result"]["where"])
		var first := panel.row_text("breaks_first")
		var right_text := view.rendered_text()
		r.append(TestResult.new("f100 c where: %s, 'Breaks first' and the push block's 'Where' say the same place (%s)" % [label, where],
			first.begins_with("the arm, ") and first.contains(where) and right_text.contains(where) and not first.contains("arm root"),
			"left '%s' right '%s'" % [first, where]))
		# The left row names the weakest arm in a crash on ONE arm, the push block's the worst arm for the chosen push: the
		# label must say which question it answers, or two different arms side by side read as a contradiction.
		var row_label := str(panel.fact("breaks_first")["label"])
		r.append(TestResult.new("f100 c label: %s, the left row says it is about a crash on one arm ('%s')" % [label, row_label],
			row_label.contains("crash on one arm"), row_label))
		panel.free()
	PushCases.forget()
	return r
