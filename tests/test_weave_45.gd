extends RefCounted
## Item 22: arms rated in their direction on the sheet. The four stock X arms run 45 deg to the 0/90 twill, so their bending is
## governed by the 45-deg figures: the sourced 45-deg tensile record (NCAMP MTM45-1 report p35, the [+45/-45]2s coupon's pulled
## stress, 2 x 5.65 ksi = 77.911 MPa) and E(45) 49 GPa, never the 0/90 600 MPa / 70 GPa. With no 45-deg record the arm is grey; with
## the direction unknown it is judged both ways, the worse kept. Six planted errors, each must be caught. Run from the strength map suite.

const T3K := "carbon_3k_twill_0_90"
const S45 := 77.911
const PLANTS := ["direction_ignored", "borrow_0_90", "modulus_not_swapped", "unknown_not_worst", "tag_lost", "ws:old_figure"]


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("weave 45: " + name, ok, detail)


static func _close(a: float, b: float, rel := 1.0e-6) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-12)


## Materials with the 45-deg tensile record taken out (a sheet with no 45-deg strength sourced).
static func _without_45() -> FrameMaterials:
	var m := FrameMaterials.load_default()
	var keep: Array = []
	for rec in m.get_material(T3K).get("strengths", []):
		if not (str(rec.get("property", "")) == "tensile_strength" and str(rec.get("direction", "")) == "45"):
			keep.append(rec)
	m.get_material(T3K)["strengths"] = keep
	return m


static func _stock() -> Dictionary:
	var b := DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default())
	return {"build": b, "doc": FittedFrame.arm_document(b.frame)}


## Every check; the planted runs count how many fail.
static func checks(stock: Dictionary) -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	var doc: AirframeDocument = stock["doc"]
	var aset := ArmStrength.arm_set(doc, mats)
	var beam: ArmBeam = aset["weakest_beam"]
	# 1. Every stock arm is 45 deg off the weave and rated at 45.
	var all45 := not (aset["arms"] as Array).is_empty()
	for a in aset["arms"]:
		var bm: ArmBeam = a["beam"]
		all45 = all45 and absf(bm.cut_angle_deg - 45.0) < 0.01 and bm.weave_direction() == ArmBeam.DIR_45
	out.append(_r("stock 5\": all four arms read 45 deg to the weave and are rated at 45", all45, str(beam.cut_angle_deg)))
	# 2. Hand: the strength is the 45-deg record, the stiffness E(45).
	var ans := beam.strength_answer()
	out.append(_r("stock 5\": arm strength is the 45-deg record 77.911 MPa (2 x 5.65 ksi), not 600", _close(float(ans["mpa"]), S45) and bool(ans["known"]), str(ans)))
	out.append(_r("stock 5\": arm stiffness is E(45) 49 GPa, not 70", _close(beam.youngs_modulus_pa(), 49.0e9), str(beam.youngs_modulus_pa())))
	# 3. Hand-worked: the same arm turned onto the weave holds 600/77.911 = 7.701 times the load and rings sqrt(70/49) = 1.195 times faster.
	var along := ArmStrength.beam_from_profile(ArmStrength._profile_of_beam(beam, false), mats)
	along.cut_angle_deg = 0.0
	var c45 := ArmStrength.capacity(beam, mats)
	var c0 := ArmStrength.capacity(along, mats)
	out.append(_r("hand: break load at 45 = break load along x 77.911/600", _close(float(c45["break_load_n"]), float(c0["break_load_n"]) * S45 / 600.0, 1.0e-6),
		"%s vs %s" % [c45["break_load_n"], c0["break_load_n"]]))
	out.append(_r("hand: first bend mode at 45 = along x sqrt(49/70)", _close(beam.resonance_hz(), along.resonance_hz() * sqrt(49.0 / 70.0), 1.0e-6),
		"%s vs %s" % [beam.resonance_hz(), along.resonance_hz()]))
	# 4. The strength map and the push cases read the same limit and tier; the tier is the weaker of the record's and the sheet's.
	var arms := PushCases.plate_arms(doc, mats, aset)
	var ctx := PushCases.context_of_build(stock["build"])
	var full := PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.default_inputs())
	var res: Dictionary = full["arms"][int(full["worst"])]["result"]
	var prof := StrengthMap.profile(arms[0], 10.0, PushCases.UP)
	out.append(_r("push case and strength map rate the arm at 77.911 MPa", _close(float(res["strength_mpa"]), S45) and _close(float(prof["strength_mpa"]), S45),
		"%s %s" % [res["strength_mpa"], prof["strength_mpa"]]))
	out.append(_r("the 45-deg figure keeps its tier: characteristic (an estimate) on the push, the capacity and the map",
		str(res["tier"]) == "characteristic" and str(c45["strength_tier"]) == "characteristic" and str(prof["strength_tier"]) == "characteristic"
			and SourceTag.truth(str(res["tier"])) == SourceTag.ESTIMATE, "%s %s %s" % [res["tier"], c45["strength_tier"], prof["strength_tier"]]))
	# 5. No 45-deg record: grey, with the reason; never the 0/90 figure.
	var bare := _without_45()
	var aset2 := ArmStrength.arm_set(doc, bare)
	var b2: ArmBeam = aset2["arms"][0]["beam"]
	var a2 := b2.strength_answer()
	var arms2 := PushCases.plate_arms(doc, bare, aset2)
	var full2 := PushCases.evaluate(PushCases.FULL, ctx, arms2, PushCases.default_inputs())
	var r2: Dictionary = full2["arms"][0]["result"]
	var p2 := StrengthMap.profile(arms2[0], 10.0, PushCases.UP)
	out.append(_r("no 45-deg record: the arm is grey, 'strength at 45 deg not sourced', on the push and the map",
		not bool(a2["known"]) and str(a2["reason"]) == ArmBeam.NOT_SOURCED_45 and not bool(r2["strength_known"])
			and str(r2["breaks_first"]).contains(ArmBeam.NOT_SOURCED_45) and not bool(p2["strength_known"])
			and PushCases.verdict(0.0, bool(p2["strength_known"])) == PushCases.VERDICT_NO_STRENGTH, "%s / %s" % [a2, r2["breaks_first"]]))
	# 6. Direction unknown (a stored profile that does not say): both ways judged, the worse kept.
	var p := ArmStrength._profile_of_beam(beam, false)
	p.erase("cut_angle_deg")
	p.erase("weave_known")
	var unk := ArmStrength.beam_from_profile(p, mats)
	var ua := unk.strength_answer()
	out.append(_r("direction unknown: 'weave direction unknown', rated at the worse 77.911 MPa and E(45) 49 GPa",
		unk.weave_direction() == ArmBeam.DIR_UNKNOWN and _close(float(ua["mpa"]), S45) and str(ua["reason"]) == ArmBeam.WEAVE_UNKNOWN
			and _close(unk.youngs_modulus_pa(), 49.0e9), "%s %s" % [ua, unk.youngs_modulus_pa()]))
	var unk2 := ArmStrength.beam_from_profile(p, bare)
	out.append(_r("direction unknown and no 45-deg record: grey, never the 0/90 figure", not bool(unk2.strength_answer()["known"]), str(unk2.strength_answer())))
	# 7. The weight saver's use of each place is stress over the same 45-deg limit: its worst use is 1 / the arm's lowest times-over.
	var ws := WeightSaver.evaluate(doc, mats, stock["build"])
	var umax := 0.0
	for v in (ws["util"] as Array)[0]:
		umax = maxf(umax, float(v))
	var tmin := float((ws["arm_times"] as Array)[0])
	out.append(_r("weight saver: worst use x lowest times-over = 1 (the same 45-deg limit)", bool(ws["known"]) and umax > 0.0 and absf(umax * tmin - 1.0) < 0.01, "%s x %s" % [umax, tmin]))
	return out


static func run() -> Array:
	var stock := _stock()
	var out := checks(stock)
	for name in PLANTS:
		var plant := str(name)
		if plant.begins_with("ws:"):
			WeightSaver.plant = plant.substr(3)
		else:
			ArmBeam.plant = plant
		var failed: Array = []
		for t in checks(stock):
			if not (t as TestResult).passed:
				failed.append((t as TestResult).name)
		ArmBeam.plant = ""
		WeightSaver.plant = ""
		out.append(_r("planted '%s' is caught (%d checks fail)" % [plant, failed.size()], not failed.is_empty(), str(failed)))
	return out
