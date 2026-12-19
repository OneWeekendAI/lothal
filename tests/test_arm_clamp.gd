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
			and str(undrawn_fact["tag"]) == SourceTag.ESTIMATE and str(undrawn_fact["note"]).contains("Centre plate size not published"),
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
	# The 5" the tester derived by hand: 74.64 mm free, 212.6 N at 4.4 mm past the grip (slot plus bolt holes), slots alone 331 N.
	out.append(TestResult.new("one geometry: the shipped 5\" is 74.64 mm free, breaks at 212.5 N a few mm past the grip, at a slot and bolt holes",
		_close(beam.length_m * 1000.0, 74.6447, 1.0e-4) and absf(float(cap["break_load_n"]) - 212.54) < 0.1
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
	panel.free()
	return out
