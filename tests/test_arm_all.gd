class_name TestArmAll
extends RefCounted
## Every arm is measured, not only the first (frame-arms item 1b), and two pins from the item-1 retest's surviving mutants.
##
## Each check fails without its fix (proved by hand, see the commit):
##   - "a slot in the third arm only" fails if beam_of / profile_of read the first arm again: breaking load, mode, crash speed,
##     sim figure and ranking would all equal the unslotted frame's;
##   - the name and the quiet case fail if the Arms tab names an arm when all are alike, or never names it;
##   - the shared-beam check fails if identical or mirrored arms are measured one by one;
##   - N3 fails if `_hole_cut_width` subtracts two overlapping holes separately (width 2 mm short here);
##   - N6 fails if `weakest_in_cut` is never true (slot case) or always true (neck case).

const T3K := "carbon_3k_twill_0_90"
const ARM_MM := 110.0
const WIDTH := 10.0
const THICK := 4.0
const SLOT_FROM_MM := 20.0     # past the grip
const SLOT_TO_MM := 30.0
const SLOT_HALF_MM := 2.0
const HOLD_MM := 28.284271247461902


static func run() -> Array:
	var sections := {}
	sections["third arm"] = _third_arm()
	sections["shared"] = _shared()
	sections["page"] = _page()
	sections["n3"] = _n3()
	sections["mass"] = _all_arms_mass()
	sections["n6"] = _n6()
	var out: Array = []
	for name in sections:
		var list: Array = sections[name]
		if list.is_empty():
			out.append(TestResult.new("arm all: section '%s' produced results" % name, false, "empty, it aborted"))
		out.append_array(list)
	return out


static func _materials() -> FrameMaterials:
	return FrameMaterials.load_default()


## A slot across the arm of `index` at the given side (+1 or -1 shifts it across the arm's axis by that many mm); -1 index: none.
## A drawn quad X, four 10 x 4 mm arms; `neck_arm` narrows that arm's middle instead of cutting it.
static func _doc(slot_arm: int, side: float = 0.0, neck_arm: int = -1, widths: Array = []) -> AirframeDocument:
	var document := AirframeDocument.new()
	document.id = "test_arm_all"
	document.name = "Drawn"
	document.material_id = T3K
	document.plates.append(AirframeDocument.make_plate(PackedVector2Array([
		Vector2(-20, -20), Vector2(20, -20), Vector2(20, 20), Vector2(-20, 20)]),
		[], 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))
	for index in 4:
		var angle := deg_to_rad(45.0 + 90.0 * float(index))
		var along := Vector2(cos(angle), sin(angle))
		var across := Vector2(-along.y, along.x)
		var half := (float(widths[index]) if not widths.is_empty() else WIDTH) * 0.5
		var outline := PackedVector2Array([-across * half, along * ARM_MM - across * half,
			along * ARM_MM + across * half, across * half])
		if index == neck_arm:
			var n := 3.0
			var lo := HOLD_MM + 40.0
			var hi := HOLD_MM + 45.0
			outline = PackedVector2Array([
				-across * half, along * lo - across * half, along * lo - across * n,
				along * hi - across * n, along * hi - across * half,
				along * ARM_MM - across * half, along * ARM_MM + across * half,
				along * hi + across * half, along * hi + across * n,
				along * lo + across * n, along * lo + across * half, across * half])
		var holes: Array = []
		if index == slot_arm:
			var a := HOLD_MM + SLOT_FROM_MM
			var b := HOLD_MM + SLOT_TO_MM
			var c := side
			holes.append(PackedVector2Array([
				along * a + across * (c - SLOT_HALF_MM), along * b + across * (c - SLOT_HALF_MM),
				along * b + across * (c + SLOT_HALF_MM), along * a + across * (c + SLOT_HALF_MM)]))
		document.plates.append(AirframeDocument.make_arm_plate(outline, holes, THICK, 0.0, Vector2.ZERO, along * ARM_MM))
	return document


static func _frame_with(document: AirframeDocument) -> Dictionary:
	return {"part_id": "x", "specs": {"arm_thickness_mm": THICK, "arm_width_mm": WIDTH,
		"arm_profile": ArmStrength.profile_of(document, _materials())}}


static func _close(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b))


static func _third_arm() -> Array:
	var out: Array = []
	var m := _materials()
	var plain := _doc(-1)
	var slot3 := _doc(2)
	var slot1 := _doc(0)
	var f_plain := float(ArmStrength.capacity(ArmStrength.beam_of(plain, m), m)["break_load_n"])
	var f_third := float(ArmStrength.capacity(ArmStrength.beam_of(slot3, m), m)["break_load_n"])
	var f_first := float(ArmStrength.capacity(ArmStrength.beam_of(slot1, m), m)["break_load_n"])
	out.append(TestResult.new("arm all: a slot in the third arm only lowers the breaking load, to what the same slot in the first arm gives",
		f_third < f_plain * 0.95 and _close(f_third, f_first), "plain %.3f third %.3f first %.3f" % [f_plain, f_third, f_first]))

	var aset := ArmStrength.arm_set(slot3, m)
	out.append(TestResult.new("arm all: the weakest arm is named in plain words (front left, the arm at 225 degrees)",
		bool(aset["differs"]) and str(aset["weakest_name"]) == "front left" and str(aset["modal_name"]) == "front left",
		"differs %s weakest '%s' modal '%s'" % [aset["differs"], aset["weakest_name"], aset["modal_name"]]))

	var hz_plain := ArmStrength.beam_of(plain, m).resonance_hz()
	var hz_third := (aset["modal_beam"] as ArmBeam).resonance_hz()
	var hz_first := (ArmStrength.arm_set(slot1, m)["modal_beam"] as ArmBeam).resonance_hz()
	out.append(TestResult.new("arm all: the first mode follows the third arm too",
		hz_third < hz_plain and _close(hz_third, hz_first), "plain %.4f third %.4f first %.4f Hz" % [hz_plain, hz_third, hz_first]))

	# The sim: FrameMode reads the profile the edit carries.
	var tip := 0.03
	var fm_plain := FrameMode.for_frame(_frame_with(plain), ARM_MM / 1000.0, tip)
	var fm_third := FrameMode.for_frame(_frame_with(slot3), ARM_MM / 1000.0, tip)
	var fm_first := FrameMode.for_frame(_frame_with(slot1), ARM_MM / 1000.0, tip)
	out.append(TestResult.new("arm all: the sim's mode and breaking load follow the third arm",
		bool(fm_third["computed"]) and float(fm_third["hz"]) < float(fm_plain["hz"])
			and _close(float(fm_third["hz"]), float(fm_first["hz"])) and _close(float(fm_third["break_load_n"]), f_third)
			and str(fm_third["weakest_arm"]) == "front left",
		"hz plain %.4f third %.4f first %.4f, break %.3f, arm '%s'" % [fm_plain["hz"], fm_third["hz"], fm_first["hz"], fm_third["break_load_n"], fm_third["weakest_arm"]]))

	var crash_plain := CrashImpact.for_document(plain, m, 0.5, tip)
	var crash_third := CrashImpact.for_document(slot3, m, 0.5, tip)
	var crash_first := CrashImpact.for_document(slot1, m, 0.5, tip)
	out.append(TestResult.new("arm all: the crash speed follows the third arm",
		float(crash_third["v_break_whole_ms"]) < float(crash_plain["v_break_whole_ms"])
			and _close(float(crash_third["v_break_whole_ms"]), float(crash_first["v_break_whole_ms"])),
		"plain %.4f third %.4f first %.4f m/s" % [crash_plain["v_break_whole_ms"], crash_third["v_break_whole_ms"], crash_first["v_break_whole_ms"]]))

	var refs := ArmStrength.default_references(m)
	var rate_plain := ArmStrength.rate(ArmStrength.beam_of(plain, m), m, refs, ARM_MM)
	var rate_third := ArmStrength.rate(ArmStrength.beam_of(slot3, m), m, refs, ARM_MM)
	out.append(TestResult.new("arm all: the ranking against the catalogue follows the third arm",
		float(rate_third["break_load_n"]) < float(rate_plain["break_load_n"]) and int(rate_third["stronger_than"]) <= int(rate_plain["stronger_than"]),
		"%.2f N rank %d against %.2f N rank %d" % [rate_third["break_load_n"], rate_third["stronger_than"], rate_plain["break_load_n"], rate_plain["stronger_than"]]))
	return out


static func _shared() -> Array:
	var out: Array = []
	var m := _materials()
	var plain := ArmStrength.arm_set(_doc(-1), m)
	var arms: Array = plain["arms"]
	out.append(TestResult.new("arm all: four alike arms are one beam, measured once, and nothing differs",
		arms.size() == 4 and not bool(plain["differs"]) and arms[0]["beam"] == arms[1]["beam"] and arms[0]["beam"] == arms[3]["beam"],
		"%d arms, differs %s" % [arms.size(), plain["differs"]]))
	# A slot offset to the left in arm 1 and to the right in arm 2 are mirror images of each other, and turned about the centre.
	var mirror_doc := _doc(0, 1.0)
	var second := _doc(1, -1.0)
	(mirror_doc.plates[2] as Dictionary)["holes"] = (second.plates[2] as Dictionary)["holes"]
	var mirrored := ArmStrength.arm_set(mirror_doc, m)
	var ma: Array = mirrored["arms"]
	var one_slot_only: bool = ma[0]["beam"] != ma[2]["beam"]
	out.append(TestResult.new("arm all: a mirrored, turned arm is the same arm (one beam), a different one is not",
		ma[0]["beam"] == ma[1]["beam"] and one_slot_only and bool(mirrored["differs"]),
		"first==second %s, first!=third %s" % [ma[0]["beam"] == ma[1]["beam"], one_slot_only]))
	return out


static func _page() -> Array:
	var out: Array = []
	var quiet := ArmsDetails.new()
	quiet.render(_doc(-1))
	var q_break := quiet.fact("break_load")
	var q_mode := quiet.fact("mode_bare")
	var q_crash := str(quiet.fact("crash_speed")["value"])
	quiet.free()
	var loud := ArmsDetails.new()
	loud.render(_doc(2))
	var l_break := loud.fact("break_load")
	var l_mode := loud.fact("mode_bare")
	loud.free()
	out.append(TestResult.new("arm all: with alike arms the Arms tab shows no arm name",
		q_break["unit"] == "N" and q_mode["unit"] == "Hz" and str(q_break["arm"]) == "" and str(q_mode["arm"]) == "" and not q_crash.contains("arm)"),
		"'%s' '%s' '%s'" % [q_break["unit"], q_mode["unit"], q_crash]))
	# An arm whose centreline leaves its plate does not vanish: the tab says which one and that the figures cover the others.
	var broken := _doc(-1)
	var bad: Dictionary = broken.plates[2]
	var good_tip: Vector2 = AirframeDocument.point_of(bad["tip_point"])
	bad["tip_point"] = [-good_tip.y, good_tip.x]
	var broken_set := ArmStrength.arm_set(broken, _materials())
	var bp := ArmsDetails.new()
	bp.render(broken)
	var b_note := str(bp.fact("break_load")["note"])
	var m_note := str(bp.fact("mode_bare")["note"])
	var b_value := str(bp.fact("break_load")["value"])
	bp.free()
	out.append(TestResult.new("arm all: an arm that cannot be measured is named and the figures say they cover the other arms only",
		(broken_set["unmeasured"] as Array).size() == 1 and (broken_set["arms"] as Array).size() == 3
			and b_note.contains("The %s arm could not be measured" % str((broken_set["unmeasured"] as Array)[0]))
			and b_note.contains("cover the other arms only") and m_note.contains("cover the other arms only")
			and b_value == str(q_break["value"]),
		"unmeasured %s, note '%s'" % [broken_set["unmeasured"], b_note]))
	out.append(TestResult.new("arm all: with every arm measured no unmeasured-arm sentence appears",
		not str(q_break["note"]).contains("could not be measured") and not str(q_mode["note"]).contains("could not be measured"),
		"'%s'" % q_break["note"]))
	out.append(TestResult.new("arm all: with a weaker arm the Arms tab names it beside the breaking load and the mode",
		str(l_break["unit"]) == "N" and str(l_mode["unit"]) == "Hz" and str(l_break["arm"]) == "front left arm" and str(l_mode["arm"]) == "front left arm",
		"'%s' '%s' '%s' '%s'" % [l_break["unit"], l_mode["unit"], l_break["arm"], l_mode["arm"]]))
	return out


## N3: two holes that overlap across the arm cut the union of their widths, not the sum.
static func _n3() -> Array:
	var out: Array = []
	# A 100 x 10 mm arm along x; hole A spans y -3..1, hole B spans y -1..3, so their union is 6 mm wide where both stand (x 45..60).
	var outline := PackedFloat64Array([0, -5, 100, -5, 100, 5, 0, 5])
	var hole_a := PackedFloat64Array([40, -3, 60, -3, 60, 1, 40, 1])
	var hole_b := PackedFloat64Array([45, -1, 65, -1, 65, 3, 45, 3])
	var profile := ArmProfile.measure_net_flat(outline, [hole_a, hole_b], 0.0, 0.0, 100.0, 0.0)
	var stations: PackedFloat64Array = profile["stations_mm"]
	var widths: PackedFloat64Array = profile["widths_mm"]
	var at_50 := -1.0
	for i in stations.size():
		if absf(stations[i] - 50.0) < 0.01:
			at_50 = widths[i]
	out.append(TestResult.new("arm profile (N3): overlapping holes are merged, 10 mm less the 6 mm union leaves 4 mm (twice-subtracting leaves 2)",
		absf(at_50 - 4.0) < 1.0e-9, "width at 50 mm: %.6f" % at_50))
	return out


## N6: the break row says "a slot or hole leaves X of Y" only when the weakest section is cut, and not for a plain neck.
static func _n6() -> Array:
	var out: Array = []
	var m := _materials()
	var slotted := ArmStrength.capacity(ArmStrength.beam_of(_doc(2), m), m)
	var necked := ArmStrength.capacity(ArmStrength.beam_of(_doc(-1, 0.0, 1), m), m)
	out.append(TestResult.new("arm all (N6): the weakest section is flagged as in a slot for the slotted arm and not for a neck",
		bool(slotted["weakest_in_cut"]) and not bool(necked["weakest_in_cut"])
			and absf(float(slotted["weakest_net_mm"]) - 6.0) < 1.0e-3 and absf(float(slotted["weakest_gross_mm"]) - 10.0) < 1.0e-3,
		"slot %s %.3f of %.3f, neck %s" % [slotted["weakest_in_cut"], slotted["weakest_net_mm"], slotted["weakest_gross_mm"], necked["weakest_in_cut"]]))
	var slot_panel := ArmsDetails.new()
	slot_panel.render(_doc(2))
	var slot_note := str(slot_panel.fact("break_load")["note"])
	slot_panel.free()
	var neck_panel := ArmsDetails.new()
	neck_panel.render(_doc(-1, 0.0, 1))
	var neck_note := str(neck_panel.fact("break_load")["note"])
	neck_panel.free()
	out.append(TestResult.new("arm all (N6): the Arms tab sentence says a slot or hole leaves 6.0 of 10.0 mm for the slot, and says nothing of a slot for the neck",
		slot_note.contains("a slot or hole leaves 6.0 of 10.0 mm") and not neck_note.contains("slot or hole"),
		"slot: '%s' neck: '%s'" % [slot_note, neck_note]))
	return out


## Screen test P5: "Mass, all 4 arms" took the weakest arm and multiplied it by the count, so one arm narrowed at the root
## made all four count as thin (32 g shown, about 38 right). Each arm's own mass is summed. The expected total is built from
## two docs whose four arms are all alike (every arm 10 mm wide, every arm 3 mm wide), so it does not use the sum under test.
static func _all_arms_mass() -> Array:
	var wide := ArmsDetails.new()
	wide.render(_doc(-1))
	var m_wide := wide.arm_beam().arm_mass_kg()
	wide.free()
	var thin := ArmsDetails.new()
	thin.render(_doc(-1, 0.0, -1, [3.0, 3.0, 3.0, 3.0]))
	var m_thin := thin.arm_beam().arm_mass_kg()
	thin.free()
	var mixed := ArmsDetails.new()
	mixed.render(_doc(-1, 0.0, -1, [WIDTH, 3.0, WIDTH, WIDTH]))
	var shown := str(mixed.fact("arms_mass")["value"])
	var one := str(mixed.fact("arm_mass")["value"])
	var exact := mixed._all_arms_mass_kg(mixed.arm_beam()) * 1000.0
	mixed.free()
	var want := (3.0 * m_wide + m_thin) * 1000.0
	return [
		TestResult.new("arm all: Mass, all arms sums each arm's own mass (one narrow arm, three wide)",
			absf(exact - want) < 1.0e-6 * want and shown == "%.0f" % want and exact > 4.0 * m_thin * 1000.0 + 1.0,
			"shown %s g, exact %.4f, expected %.4f, if all four were the thin one %.4f; 'one arm' row %s" % [shown, exact, want, 4.0 * m_thin * 1000.0, one]),
	]
