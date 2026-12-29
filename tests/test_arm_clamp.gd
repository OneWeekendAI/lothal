class_name TestArmClamp
extends RefCounted
## One rule for where an arm is held and so how long its free beam is (`ArmClamp`), checked end to end: the document beam, the
## frame mode the sim flies, an edit carried into a build, and the Arms tab row.
##
## Each claim names the mutation that must turn it red:
##   - hand-derived hold on a square plate (h*sqrt2): fails if the beam starts at the declared root (the old rule);
##   - a wider centre plate shortens the free length and raises mode AND break load: fails with the same mutation;
##   - an edit that leaves the plates alone flies the same arm as the unedited frame: fails if `FittedFrame.arm_hold` reads the
##     generated preset's plate (28.6 mm) instead of the shipped drawing's (35.4 mm), or if an edit stops carrying `arm_clamp_mm`;
##   - the unibody, off-radius, root-outside and swallowed-arm cases pin the geometry reading itself.

const T3K := "carbon_3k_twill_0_90"
const ARM_MM := 110.0


static func run() -> Array:
	var sections := {}
	sections["rule"] = _rule()
	sections["same answer"] = _same_answer()
	sections["wider plate"] = _wider_plate()
	sections["sourcing"] = _sourcing()
	sections["one geometry"] = _one_geometry()
	sections["no cliff"] = _no_cliff()
	sections["tolerances"] = _tolerances()
	sections["partial hold note"] = _partial_hold_note()
	var out: Array = []
	for name in sections:
		var list: Array = sections[name]
		if list.is_empty():
			out.append(TestResult.new("arm clamp: section '%s' produced results" % name, false, "empty - it aborted"))
		out.append_array(list)
	return out


## A square centre plate of half-side `half`, one arm on the diagonal from the centre to `tip`.
static func _doc(half: float, arm_z := 0.0, plate_z := 0.0, root := Vector2.ZERO, tip := Vector2(77.78, 77.78), role := AirframeDocument.ROLE_BOTTOM) -> AirframeDocument:
	var document := AirframeDocument.new()
	document.id = "test_clamp"
	document.material_id = T3K
	document.plates.append(AirframeDocument.make_plate(PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]), [], 2.0, plate_z, role))
	var along := (tip - root).normalized()
	var across := Vector2(-along.y, along.x)
	var outline := PackedVector2Array([root - across * 6.0, tip - across * 6.0, tip + across * 6.0, root + across * 6.0])
	document.plates.append(AirframeDocument.make_arm_plate(outline, [], 5.0, arm_z, root, tip))
	return document


static func _close(a: float, b: float, tol: float = 1.0e-6) -> bool:
	return absf(a - b) <= tol * maxf(1.0, absf(b))


static func _rule() -> Array:
	var out: Array = []
	var diagonal := 110.0
	var tip := Vector2(1.0, 1.0).normalized() * diagonal
	# A 20 mm half-side plate, arm on the diagonal: the line leaves at (20, 20), 20*sqrt(2) from the centre.
	var hold := ArmClamp.hold_of(_doc(20.0, 0.0, 0.0, Vector2.ZERO, tip))
	out.append(TestResult.new("arm clamp: held where the centreline leaves the plate (20*sqrt2), free is the rest",
		bool(hold["ok"]) and _close(float(hold["held_mm"]), 20.0 * sqrt(2.0)) and _close(float(hold["free_mm"]), diagonal - 20.0 * sqrt(2.0)),
		"held %.4f free %.4f" % [float(hold["held_mm"]), float(hold["free_mm"])]))
	var beam := ArmStrength.beam_of(_doc(20.0, 0.0, 0.0, Vector2.ZERO, tip), FrameMaterials.load_default())
	out.append(TestResult.new("arm clamp: the beam is the free part, not the arm",
		beam != null and _close(beam.length_m * 1000.0, diagonal - 20.0 * sqrt(2.0), 1.0e-6),
		"" if beam == null else "%.4f mm" % (beam.length_m * 1000.0)))
	# Unibody: the arm and the plate on ONE layer (same z, overlapping) still hold; a plate standing 20 mm above on standoffs does not.
	var above := ArmClamp.hold_of(_doc(20.0, 0.0, 20.0, Vector2.ZERO, tip))
	out.append(TestResult.new("arm clamp: a plate that does not touch the arm's layer does not hold it (held at the root)",
		bool(above["ok"]) and not bool(above["held"]) and _close(float(above["free_mm"]), diagonal), "held %s free %.3f" % [above["held"], float(above["free_mm"])]))
	# Not on a radius: from (-10, -5) toward (100, 40). Leaves the 20 mm plate through x = 20 at t = 30/110 of the way.
	var off_root := Vector2(-10.0, -5.0)
	var off_tip := Vector2(100.0, 40.0)
	var off := ArmClamp.hold_of(_doc(20.0, 0.0, 0.0, off_root, off_tip))
	var length := off_root.distance_to(off_tip)
	out.append(TestResult.new("arm clamp: an arm not on a radius is held where ITS line leaves the plate",
		bool(off["ok"]) and _close(float(off["held_mm"]), length * 30.0 / 110.0, 1.0e-6), "held %.4f want %.4f" % [float(off["held_mm"]), length * 30.0 / 110.0]))
	# An arm drawn from beyond the plate (a tube arm in a joint, a drawn arm that starts at its own root) is held AT its root.
	var outside := ArmClamp.hold_of(_doc(20.0, 0.0, 0.0, Vector2(40.0, 40.0), Vector2(100.0, 100.0)))
	out.append(TestResult.new("arm clamp: a root outside every plate is the grip itself",
		bool(outside["ok"]) and not bool(outside["held"]) and _close(float(outside["held_mm"]), 0.0), "held %s mm %.3f" % [outside["held"], float(outside["held_mm"])]))
	# An arm wholly inside its plate has nothing left to bend: no beam, said plainly, never a zero-length number.
	var swallowed := _doc(200.0, 0.0, 0.0, Vector2.ZERO, tip)
	out.append(TestResult.new("arm clamp: an arm entirely inside its plate has no beam and says why",
		ArmStrength.beam_of(swallowed, FrameMaterials.load_default()) == null and str(ArmClamp.hold_of(swallowed)["why"]) == ArmClamp.WHY_INSIDE_PLATE,
		str(ArmClamp.hold_of(swallowed)["why"])))
	# Tube arms: the free part is the tube (ArmSection.root_m already says arm_m minus tube length); FrameMode's length rule agrees.
	out.append(TestResult.new("arm clamp: free length = centre-to-motor less the held part, the tube path's own statement",
		_close(FrameMode.free_length_m(0.110, 35.355), 0.110 - 0.035355, 1.0e-9) and _close(FrameMode.free_length_m(0.600, 0.0), 0.600, 1.0e-12), ""))
	return out


static func _frame(id: String = "frame_5in_freestyle") -> Dictionary:
	return PartsCatalog.load_default().get_part(id)


static func _same_answer() -> Array:
	var out: Array = []
	var materials := FrameMaterials.load_default()
	var frame := _frame()
	# Document level: the unedited frame's document, and the same geometry after a save/load round trip (what an edited canvas is).
	var unedited := FittedFrame.arm_document(frame)
	var edited := AirframeDocument.from_dictionary(unedited.to_dictionary())
	var a := ArmStrength.beam_of(unedited, materials)
	var b := ArmStrength.beam_of(edited, materials)
	var cap_a := ArmStrength.capacity(a, materials)
	var cap_b := ArmStrength.capacity(b, materials)
	out.append(TestResult.new("arm clamp: edited and unedited, same geometry, give the same free length, mode and breaking load",
		a != null and b != null and _close(a.length_m, b.length_m, 1.0e-9) and _close(a.resonance_hz(), b.resonance_hz(), 1.0e-9)
			and _close(float(cap_a["break_load_n"]), float(cap_b["break_load_n"]), 1.0e-9),
		"" if a == null or b == null else "%.6f/%.6f m, %.3f/%.3f Hz" % [a.length_m, b.length_m, a.resonance_hz(), b.resonance_hz()]))
	# The flown 5" uses the SHIPPED DRAWING's plate: its diagonal exit is 25*sqrt2 (50 mm wide plate), not the generator's.
	var hold := FittedFrame.arm_hold(frame)
	out.append(TestResult.new("arm clamp: the flown 5\" is held at the shipped drawing's plate edge (25*sqrt2 mm)",
		bool(hold["ok"]) and _close(float(hold["from_centre_mm"]), 25.0 * sqrt(2.0), 1.0e-6) and not bool(hold["assumed"]),
		"%.3f assumed %s" % [float(hold["from_centre_mm"]), hold["assumed"]]))
	# Build level: an edit that moves nothing about the plates flies the same arm as no edit at all.
	var path := DesignSession.frame_document_path(str(frame["part_id"]))
	var drawing := AirframeDocument.load_from(path)
	var baseline := FittedFrame.drawn(drawing)
	var touched := AirframeDocument.from_dictionary(drawing.to_dictionary())
	# The TOP plate (it does not hold the arm), so the edit changes the drawn mass and nothing about the arm.
	for plate in touched.plates:
		if str(plate["role"]) == AirframeDocument.ROLE_TOP:
			plate["thickness_mm"] = AirframeDocument.plate_thickness_mm(plate) + 0.5
	var edit := FittedFrame.edit_of(frame, touched, baseline)
	var flown := FittedFrame.apply(frame, edit)
	var tip_kg := 0.045
	var m0 := FrameMode.for_frame(frame, float(frame["specs"]["arm_mm"]) / 1000.0, tip_kg)
	var m1 := FrameMode.for_frame(flown, float(flown["specs"]["arm_mm"]) / 1000.0, tip_kg)
	# 1e-6 relative: the edit carries the clamp through the drawing's float32 vertices (a few parts in 1e7), the unedited frame through doubles.
	out.append(TestResult.new("arm clamp: an edit that leaves the plates alone flies the same free length, mode and breaking load",
		not edit.is_empty() and bool(m0["computed"]) and bool(m1["computed"]) and _close(float(m0["free_length_m"]), float(m1["free_length_m"]), 1.0e-6)
			and _close(float(m0["hz"]), float(m1["hz"]), 1.0e-6) and _close(float(m0["break_load_n"]), float(m1["break_load_n"]), 1.0e-6),
		"%.6f/%.6f m %.3f/%.3f Hz" % [float(m0["free_length_m"]), float(m1["free_length_m"]), float(m0["hz"]), float(m1["hz"])]))
	return out


static func _wider_plate() -> Array:
	var out: Array = []
	var materials := FrameMaterials.load_default()
	var tip := Vector2(1.0, 1.0).normalized() * ARM_MM
	var narrow := ArmStrength.beam_of(_doc(15.0, 0.0, 0.0, Vector2.ZERO, tip), materials)
	var wide := ArmStrength.beam_of(_doc(30.0, 0.0, 0.0, Vector2.ZERO, tip), materials)
	var cn := ArmStrength.capacity(narrow, materials)
	var cw := ArmStrength.capacity(wide, materials)
	out.append(TestResult.new("arm clamp: a wider centre plate shortens the free length and raises both the mode and the breaking load",
		wide.length_m < narrow.length_m and wide.resonance_hz() > narrow.resonance_hz() and float(cw["break_load_n"]) > float(cn["break_load_n"]),
		"free %.1f -> %.1f mm, %.0f -> %.0f Hz, %.0f -> %.0f N" % [narrow.length_m * 1000.0, wide.length_m * 1000.0, narrow.resonance_hz(),
			wide.resonance_hz(), float(cn["break_load_n"]), float(cw["break_load_n"])]))
	# And through an edit into the build: widen the shipped drawing's bottom plate by half and the flown 5" gets stiffer and stronger.
	var frame := _frame()
	var drawing := AirframeDocument.load_from(DesignSession.frame_document_path(str(frame["part_id"])))
	var baseline := FittedFrame.drawn(drawing)
	var widened := AirframeDocument.from_dictionary(drawing.to_dictionary())
	for plate in widened.plates:
		if str(plate["role"]) == AirframeDocument.ROLE_BOTTOM:
			var flat: PackedFloat64Array = plate["outline"]
			for i in range(0, flat.size(), 2):
				flat[i] = flat[i] * 1.5
			plate["outline"] = flat
	var edit := FittedFrame.apply(frame, FittedFrame.edit_of(frame, widened, baseline))
	var arm_m := float(frame["specs"]["arm_mm"]) / 1000.0
	var before := FrameMode.for_frame(frame, arm_m, 0.045)
	var after := FrameMode.for_frame(edit, arm_m, 0.045)
	out.append(TestResult.new("arm clamp: widening the drawn centre plate reaches the flown frame (shorter free length, higher mode and breaking load)",
		bool(after["computed"]) and float(after["free_length_m"]) < float(before["free_length_m"]) and float(after["hz"]) > float(before["hz"])
			and float(after["break_load_n"]) > float(before["break_load_n"]),
		"free %.4f -> %.4f m, %.0f -> %.0f Hz, %.0f -> %.0f N" % [float(before["free_length_m"]), float(after["free_length_m"]),
			float(before["hz"]), float(after["hz"]), float(before["break_load_n"]), float(after["break_load_n"])]))
	return out


static func _sourcing() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var drawn_ids: Array = []
	var assumed_ids: Array = []
	for frame in catalog.list_category("frame"):
		if TubeBeam.applies(frame) or str((frame["specs"] as Dictionary).get("construction", "plate")) == "moulded":
			continue
		(assumed_ids if bool(FittedFrame.arm_hold(frame)["assumed"]) else drawn_ids).append(str(frame["part_id"]))
	out.append(TestResult.new("arm clamp: the six shipped drawings give sourced plates, every other plate frame is 'not published'",
		drawn_ids.size() == DesignSession.FRAME_DOCUMENTS.size() and assumed_ids.size() > drawn_ids.size() and not assumed_ids.has("frame_5in_freestyle"),
		"%d drawn, %d assumed" % [drawn_ids.size(), assumed_ids.size()]))
	# A frame with a published width but no drawing: the mode is a number tagged estimate, with the reason in the tier text.
	var twin: Dictionary = _frame().duplicate(true)
	twin["part_id"] = "frame_5in_freestyle_undrawn"
	var mode := FrameMode.for_frame(twin, 0.110, 0.045)
	out.append(TestResult.new("arm clamp: an undrawn frame's mode is an estimate that says the centre plate size is not published",
		bool(mode["computed"]) and bool(mode["clamp_assumed"]) and str(mode["tier"]).begins_with("estimate") and str(mode["tier"]).contains(ArmClamp.NOT_PUBLISHED),
		str(mode["tier"])))
	var drawn_mode := FrameMode.for_frame(_frame(), 0.110, 0.045)
	out.append(TestResult.new("arm clamp: the drawn 5\" is not tagged as assumed", not bool(drawn_mode["clamp_assumed"]) and not str(drawn_mode["tier"]).begins_with("estimate"), str(drawn_mode["tier"])))
	# The Arms tab row.
	var drawn_panel := ArmsDetails.new()
	drawn_panel.render(FittedFrame.arm_document(_frame()))
	var undrawn_panel := ArmsDetails.new()
	undrawn_panel.render(FittedFrame.arm_document(catalog.get_part("frame_5in_race")))
	var drawn_fact := drawn_panel.fact("free_length")
	var undrawn_fact := undrawn_panel.fact("free_length")
	out.append(TestResult.new("arm clamp: the Arms tab's free-length row shows the rule's value and flags an unpublished plate",
		str(drawn_fact["value"]) == "75" and not str(drawn_fact["note"]).contains("not published")
			and str(undrawn_fact["tag"]) == SourceTag.NOT_SOURCED and str(undrawn_fact["note"]).contains("Not sourced"),
		"drawn %s / undrawn %s %s" % [drawn_fact, undrawn_fact["value"], undrawn_fact["note"]]))
	drawn_panel.free()
	undrawn_panel.free()
	return out


## ONE GEOMETRY: for a frame that ships a drawing, the document, the Arms tab's figures, the sim's frame mode, the crash speed and the
## ranking are all that drawing's beam; an edit that leaves the arm alone (a thicker top plate, an arm vertex nudged by a
## thousandth of a millimetre) changes none of them. Fails if FrameMode goes back to a uniform arm, if `edit_of` stops carrying the
## beam, if the crash speed reads the generated arm, or if the ranking reads the generated arm.
static func _one_geometry() -> Array:
	var out: Array = []
	var materials := FrameMaterials.load_default()
	var frame := _frame()
	var doc := FittedFrame.arm_document(frame)
	var beam := ArmStrength.beam_of(doc, materials)
	var cap := ArmStrength.capacity(beam, materials)
	# The 5" the tester derived by hand: 74.64 mm free, 212.54 N at 4.4 mm past the grip (slot plus bolt holes) at 600 MPa along the weave.
	# Re-pinned 2026-12-29: 4239d06 / 84a711c rate the 45-degree arm at 137.758 MPa (NCAMP p. 35): 212.54 x 137.758 / 600 = 48.80 N.
	out.append(TestResult.new("one geometry: the shipped 5\" is 74.64 mm free, breaks at 48.8 N a few mm past the grip, at a slot and bolt holes",
		_close(beam.length_m * 1000.0, 74.6447, 1.0e-4) and absf(float(cap["break_load_n"]) - 48.798) < 0.023
			and absf(float(cap["weakest_s_m"]) * 1000.0 - 4.38) < 0.05 and bool(cap["weakest_in_cut"]),
		"%.4f mm, %.2f N at %.2f mm, in cut %s" % [beam.length_m * 1000.0, float(cap["break_load_n"]), float(cap["weakest_s_m"]) * 1000.0, cap["weakest_in_cut"]]))
	var tip_kg := 0.045
	var loaded := ArmStrength.beam_from_profile(ArmStrength.profile_of(doc, materials), materials, tip_kg)
	var sim := FrameMode.for_frame(frame, float(frame["specs"]["arm_mm"]) / 1000.0, tip_kg)
	out.append(TestResult.new("one geometry: the sim's frame mode for the unedited 5\" is the drawing's beam (same length, mode, stiffness, breaking load)",
		bool(sim["computed"]) and _close(float(sim["free_length_m"]), beam.length_m, 1.0e-9) and _close(float(sim["hz"]), loaded.resonance_hz(), 1.0e-9)
			and _close(float(sim["k_tip_n_per_m"]), beam.k_tip_n_per_m(), 1.0e-9) and _close(float(sim["break_load_n"]), float(cap["break_load_n"]), 1.0e-9),
		"sim %.2f Hz %.2f N, beam %.2f Hz" % [float(sim["hz"]), float(sim["break_load_n"]), loaded.resonance_hz()]))
	# The ranking's entry for this frame is the same capacity.
	var ranked := 0.0
	for ref in ArmStrength.references(PartsCatalog.load_default(), materials):
		if str(ref["part_id"]) == str(frame["part_id"]):
			ranked = float(ref["break_load_n"])
	out.append(TestResult.new("one geometry: the strength ranking holds the 5\" at the drawing's breaking load", _close(ranked, float(cap["break_load_n"]), 1.0e-9),
		"%.3f vs %.3f N" % [ranked, float(cap["break_load_n"])]))
	# An edit that leaves the arm alone but for a thousandth of a millimetre on one vertex.
	var drawing := AirframeDocument.load_from(DesignSession.frame_document_path(str(frame["part_id"])))
	var baseline := FittedFrame.drawn(drawing)
	var touched := AirframeDocument.from_dictionary(drawing.to_dictionary())
	for plate in touched.plates:
		if str(plate["role"]) == AirframeDocument.ROLE_TOP:
			plate["thickness_mm"] = AirframeDocument.plate_thickness_mm(plate) + 0.5
		if str(plate["role"]) == AirframeDocument.ROLE_ARM and plate == touched.plates[0]:
			var flat: PackedFloat64Array = plate["outline"]
			flat[0] += 0.001
			plate["outline"] = flat
	var edit := FittedFrame.edit_of(frame, touched, baseline)
	var flown := FittedFrame.apply(frame, edit)
	var edited_sim := FrameMode.for_frame(flown, float(flown["specs"]["arm_mm"]) / 1000.0, tip_kg)
	out.append(TestResult.new("one geometry: after a negligible edit the sim's length, mode, stiffness and breaking load are the unedited ones (within 0.1%)",
		not edit.is_empty() and bool(edited_sim["computed"]) and _close(float(edited_sim["free_length_m"]), float(sim["free_length_m"]), 1.0e-3)
			and _close(float(edited_sim["hz"]), float(sim["hz"]), 1.0e-3) and _close(float(edited_sim["k_tip_n_per_m"]), float(sim["k_tip_n_per_m"]), 1.0e-3)
			and _close(float(edited_sim["break_load_n"]), float(sim["break_load_n"]), 1.0e-3),
		"%.3f/%.3f Hz %.3f/%.3f N" % [float(sim["hz"]), float(edited_sim["hz"]), float(sim["break_load_n"]), float(edited_sim["break_load_n"])]))
	# Crash speed: the edited build reads the edit's beam, the unedited the drawing's: one breaking load.
	var plain := ReferenceBuild.build()
	var edited_build := ReferenceBuild.build()
	edited_build.set_frame_edit(edit)
	var crash_plain := CrashImpact.for_build(plain)
	var crash_edited := CrashImpact.for_build(edited_build)
	out.append(TestResult.new("one geometry: the crash speed's breaking load is the same for the unedited and the negligibly edited 5\"",
		bool(crash_plain["known"]) and bool(crash_edited["known"]) and _close(float(crash_plain["f_break_n"]), float(crash_edited["f_break_n"]), 1.0e-3)
			and _close(float(crash_plain["f_break_n"]), float(cap["break_load_n"]), 1.0e-9),
		"%.3f / %.3f N" % [float(crash_plain["f_break_n"]), float(crash_edited["f_break_n"])]))
	# The Arms tab: its free length, section and break load rows read the same beam.
	var panel := ArmsDetails.new()
	panel.render(doc)
	out.append(TestResult.new("one geometry: the Arms tab shows the same free length and breaking load as the beam",
		panel.row_text("free_length").begins_with("75 mm") and panel.row_text("break_load").begins_with("%.0f N" % float(cap["break_load_n"])),
		"%s | %s" % [panel.row_text("free_length"), panel.row_text("break_load")]))
	# The tab measures the beam once per render (every row asks for it; a slotted drawn arm is ~100 stations, 160 ms a tick before),
	# and measures again when it is handed another document.
	var first := panel.arm_beam()
	var same := panel.arm_beam() == first
	panel.render(AirframeDocument.from_dictionary(doc.to_dictionary()))
	out.append(TestResult.new("one geometry: the Arms tab measures its beam once per render, and again for a new document",
		first != null and same and panel.arm_beam() != first, "same within a render %s" % same))
	panel.free()
	return out


## NO CLIFF IN THE HOLD. The rule, in words: a plate holds the arm fully when its face touches or overlaps the arm's, not at all once
## it stands off by a whole arm thickness, in proportion between, and the arm is held out to the best-placed plate's reach (a
## part-holding plate counting for that fraction of it). So a tiny change of a thickness or a height can only make a tiny change
## of the grip. Fails with the old rule (touching to a millionth of a millimetre): thinning the 5" bottom plate by 0.001 mm
## released 11 mm of grip.
static func _no_cliff() -> Array:
	var out: Array = []
	var frame := _frame()
	var drawing := AirframeDocument.load_from(DesignSession.frame_document_path(str(frame["part_id"])))
	var worst_t := 0.0
	var monotone := true
	var previous := -1.0
	var held_at_contact := 0.0
	# Plate thickness 2.0 down to 0.5 mm at 0.001 mm steps (the bottom plate sits z -2..0 under the arm at 0; thinning leaves a gap).
	var thickness := 2.0
	var step := 0.001
	while thickness >= 0.5:
		var doc := AirframeDocument.from_dictionary(drawing.to_dictionary())
		for plate in doc.plates:
			if str(plate["role"]) == AirframeDocument.ROLE_BOTTOM:
				plate["thickness_mm"] = thickness
		var held := float(ArmClamp.hold_of(doc)["held_mm"])
		if previous >= 0.0:
			worst_t = maxf(worst_t, absf(held - previous) / step)
			monotone = monotone and held <= previous + 1.0e-9
		else:
			held_at_contact = held
		previous = held
		thickness -= step
	# The grip changes by (11.36 mm held) / (5 mm arm thickness) = 2.27 mm of grip per mm of gap at most.
	out.append(TestResult.new("no cliff: thinning the holding plate 2.0 -> 0.5 mm in 0.001 steps moves the grip at most 2.3 mm per mm (11.36 mm of grip over a 5 mm arm), never a step, and never back up",
		worst_t < 2.3 and monotone and held_at_contact > 11.0, "worst slope %.3f mm/mm, monotone %s, grip at contact %.3f" % [worst_t, monotone, held_at_contact]))
	# Plate height from 9 mm below to 12 mm above its drawn place at 0.01 mm steps: the 2 mm plate holds from touching (z -2..5) out to a gap of 5 either side (z -7, z 10).
	var worst_z_step := 0.0
	var last := -1.0
	var zero_far := true
	var z := -9.0
	while z <= 12.0:
		var doc := AirframeDocument.from_dictionary(drawing.to_dictionary())
		for plate in doc.plates:
			if str(plate["role"]) == AirframeDocument.ROLE_BOTTOM:
				plate["z_mm"] = z
		var held := float(ArmClamp.hold_of(doc)["held_mm"])
		if last >= 0.0:
			worst_z_step = maxf(worst_z_step, absf(held - last) / 0.01)
		if (z < -7.01 or z > 10.01) and held > 1.0e-9:
			zero_far = false
		last = held
		z += 0.01
	out.append(TestResult.new("no cliff: sliding the plate through 21 mm of height moves the grip at most 2.3 mm per mm, and a plate a whole arm thickness off holds nothing",
		worst_z_step < 2.3 and zero_far, "worst slope %.3f mm/mm, nothing held far off %s" % [worst_z_step, zero_far]))
	# The same on the numbers a builder reads: breaking load and mode move by well under 1% for a 0.001 mm thinning.
	var a_doc := AirframeDocument.from_dictionary(drawing.to_dictionary())
	var b_doc := AirframeDocument.from_dictionary(drawing.to_dictionary())
	for plate in b_doc.plates:
		if str(plate["role"]) == AirframeDocument.ROLE_BOTTOM:
			plate["thickness_mm"] = AirframeDocument.plate_thickness_mm(plate) - 0.001
	var materials := FrameMaterials.load_default()
	var ba := ArmStrength.beam_of(a_doc, materials)
	var bb := ArmStrength.beam_of(b_doc, materials)
	out.append(TestResult.new("no cliff: a plate 0.001 mm thinner changes the free length, mode and breaking load by under 0.1%",
		_close(ba.length_m, bb.length_m, 1.0e-3) and _close(ba.resonance_hz(), bb.resonance_hz(), 1.0e-3)
			and _close(float(ArmStrength.capacity(ba, materials)["break_load_n"]), float(ArmStrength.capacity(bb, materials)["break_load_n"]), 1.0e-3),
		"%.4f/%.4f mm" % [ba.length_m * 1000.0, bb.length_m * 1000.0]))
	# ITEM 4: where the centre plate size is not published, the Arms tab rows that rest on the grip, the ranking rows and the Shape
	# canvas's grip label all say so and carry estimate. Fails if any one of the three stops saying it.
	var race := PartsCatalog.load_default().get_part("frame_5in_race")
	var undrawn := ArmsDetails.new()
	undrawn.render(FittedFrame.arm_document(race))
	var drawn := ArmsDetails.new()
	drawn.render(FittedFrame.arm_document(_frame()))
	var said := true
	var tagged := true
	for key in ["break_load", "mode_bare", "k_tip", "strength_like", "strength_rank"]:
		var fact: Dictionary = undrawn.fact(key)
		if not str(fact["note"]).contains("Centre plate size not published") and not str(fact["note"]).contains("centre plate size not published"):
			said = false
		if str(fact["tag"]) != SourceTag.ESTIMATE:
			tagged = false
	out.append(TestResult.new("arm clamp: an undrawn frame's grip-dependent rows and its ranking rows say 'centre plate size not published' and are estimates",
		said and tagged, "break %s | rank %s" % [undrawn.fact("break_load"), undrawn.fact("strength_rank")]))
	# Even the drawn 5" is ranked against frames that rest on unpublished plates: the ranking says so.
	out.append(TestResult.new("arm clamp: the drawn 5\"'s own ranking is an estimate and names how many of the frames it is ranked against are unpublished",
		str(drawn.fact("strength_rank")["tag"]) == SourceTag.ESTIMATE and str(drawn.fact("strength_rank")["note"]).contains("centre plate size not published"),
		str(drawn.fact("strength_rank"))))
	undrawn.free()
	drawn.free()
	var assumed_label := FramePlanEditor.grip_label(ArmClamp.hold_of(FittedFrame.arm_document(race)))
	var drawn_label := FramePlanEditor.grip_label(ArmClamp.hold_of(FittedFrame.arm_document(_frame())))
	out.append(TestResult.new("arm clamp: the grip label on the Shape canvas says 'not sourced: the app uses N mm, its own guess' only when it is",
		assumed_label.contains("not sourced: the app uses") and assumed_label.contains("its own guess") and not drawn_label.contains("not sourced") and drawn_label.begins_with("held here"),
		"'%s' / '%s'" % [assumed_label, drawn_label]))
	return out


## The cases the mutation run showed no test could tell apart: which plate wins when two hold, a plate that reaches the arm only at
## an edge, a side plate in the arm's layer, and the strength ranking carrying "centre plate size not published".
static func _tolerances() -> Array:
	var out: Array = []
	var tip := Vector2(1.0, 1.0).normalized() * ARM_MM
	# TWO PLATES hold the arm (a 10 mm half-side and a 20 mm half-side, both on its layer): it is held out to the BEST-PLACED one's
	# reach, 20*sqrt2, not the nearer edge's 10*sqrt2. Fails if the nearest edge wins again (the old rule) or the smaller reach is taken.
	var two := _doc(20.0, 0.0, 0.0, Vector2.ZERO, tip)
	two.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10)]), [], 2.0, 0.0, AirframeDocument.ROLE_TOP))
	var hold_two := ArmClamp.hold_of(two)
	out.append(TestResult.new("arm clamp: with two holding plates the arm is held out to the better-placed one's reach (20*sqrt2), not the nearer edge",
		_close(float(hold_two["held_mm"]), 20.0 * sqrt(2.0), 1.0e-6), "held %.4f want %.4f" % [float(hold_two["held_mm"]), 20.0 * sqrt(2.0)]))
	# The smaller plate lifting away costs nothing until it is the best: moving the 10 mm plate 2.5 mm off leaves the grip at 20*sqrt2.
	two.plates[two.plates.size() - 1]["z_mm"] = 7.5
	out.append(TestResult.new("arm clamp: a second plate part-way off does not shorten the grip the first gives",
		_close(float(ArmClamp.hold_of(two)["held_mm"]), 20.0 * sqrt(2.0), 1.0e-6), "held %.4f" % float(ArmClamp.hold_of(two)["held_mm"])))
	# A ROOT ON THE EDGE. The plate is x in [-20, 20]. An arm rooted at (20, 0): running out (to +x) is not held at all; running in
	# (to -x) is held across the whole plate, 40 mm. Fails if a crossing at the root itself (s = 0) counts as the exit.
	var out_doc := _doc(20.0, 0.0, 0.0, Vector2(20.0, 0.0), Vector2(120.0, 0.0))
	var in_doc := _doc(20.0, 0.0, 0.0, Vector2(20.0, 0.0), Vector2(-80.0, 0.0))
	out.append(TestResult.new("arm clamp: a root exactly on the plate's edge is held across the plate when the arm runs in, and not at all when it runs out",
		not bool(ArmClamp.hold_of(out_doc)["held"]) and _close(float(ArmClamp.hold_of(in_doc)["held_mm"]), 40.0, 1.0e-6),
		"out held %s, in %.4f mm" % [ArmClamp.hold_of(out_doc)["held"], float(ArmClamp.hold_of(in_doc)["held_mm"])]))
	# An upright side plate standing in the arm's layer holds nothing.
	var side_doc := _doc(20.0, 0.0, 20.0, Vector2.ZERO, tip)
	side_doc.plates.append(AirframeDocument.make_side_plate(PackedVector2Array([Vector2(-30, 0), Vector2(30, 0), Vector2(30, 10), Vector2(-30, 10)]), [], 2.0, 0.0, 0.0))
	out.append(TestResult.new("arm clamp: an upright side plate does not hold the arm", not bool(ArmClamp.hold_of(side_doc)["held"]), "held %s" % ArmClamp.hold_of(side_doc)["held"]))
	# The ranking says which of its figures rest on an unpublished plate.
	var drawn_ref := false
	var undrawn_ref := false
	var frames_seen := 0
	for ref in ArmStrength.references(PartsCatalog.load_default(), FrameMaterials.load_default()):
		if str(ref["part_id"]) == "frame_5in_freestyle":
			drawn_ref = bool(ref["clamp_assumed"])
			frames_seen += 1
		if str(ref["part_id"]) == "frame_5in_race":
			undrawn_ref = bool(ref["clamp_assumed"])
			frames_seen += 1
	out.append(TestResult.new("arm clamp: the strength ranking flags a frame whose centre plate size is not published, and not the drawn 5\"",
		frames_seen == 2 and undrawn_ref and not drawn_ref, "drawn %s undrawn %s" % [drawn_ref, undrawn_ref]))
	return out


## The part-way hold is our assumption, and the Arms tab says so, in one note, only while it is acting: not for a plate that touches
## the arm (full hold), nor one a whole arm thickness or more away (no hold). Fails if the note is always shown, never shown, or
## if `hold` stops reporting `partial`.
static func _partial_hold_note() -> Array:
	var out: Array = []
	var tip := Vector2(1.0, 1.0).normalized() * 110.0
	var cases := [["touching", 0.0, false], ["half an arm thickness off", 7.5, true], ["a full arm thickness off", 10.0, false], ["far off", 20.0, false]]
	# Arm 5 mm thick at z 0; the plate is 2 mm thick, so its bottom at z sits (z - 5) above the arm's top: gap = z - 5 for z > 5.
	for c in cases:
		var doc := _doc(20.0, 0.0, float(c[1]) - 0.0 if float(c[1]) <= 0.0 else float(c[1]) - 0.0, Vector2.ZERO, tip)
		var hold := ArmClamp.hold_of(doc)
		var page := ArmsDetails.new()
		page.render(doc)
		var shown := str(page.fact("free_length")["note"]).contains("our assumption")
		var count := str(page.fact("free_length")["note"]).count("our assumption")
		page.free()
		out.append(TestResult.new("arm clamp: plate %s: partial hold %s, and the Arms tab note is %s" % [c[0], "acting" if bool(c[2]) else "not acting", "shown once" if bool(c[2]) else "absent"],
			bool(hold["partial"]) == bool(c[2]) and shown == bool(c[2]) and count == (1 if bool(c[2]) else 0),
			"partial %s note %s x%d (weight at gap %s)" % [hold["partial"], shown, count, c[1]]))
	return out
