class_name TestTubeBeam
extends RefCounted
## Tube-arm phase T2: joints, hub, bending (beam integral + joint compliance), first mode, strength, and what the build does
## with them. Every expected number is worked by hand in the comment beside it, from the formulas and not from the code.
##
## Fixture: round tube 30 OD x 1.5 wall, 600 mm, custom material E = 100 GPa, density 1500, strength 800 MPa.
##   A = pi/4 (30^2 - 27^2) = 134.30 mm2, I = pi/64 (30^4 - 27^4) mm4, arm mass = 1500 x A x 0.6 m.
##   Beam flexibility L^3/(3 E I). Tip mass 0.1 kg. Rayleigh m_eff = m_tip + (33/140) m_arm + sum m_j phi(x_j)^2.

const L := 0.6
const E_PA := 100.0e9
const TIP_KG := 0.1


static func _model(joints: Array = []) -> Dictionary:
	var m := ArmSection.uniform(600.0, ArmSection.round_section(30.0, 1.5), "")
	m["material_custom"] = ArmSection.custom_material("test tube", 1500.0, 100.0, 800.0)
	if not joints.is_empty():
		m["joints"] = joints
	return m


static func _i() -> float:
	return PI / 64.0 * (pow(30.0, 4.0) - pow(27.0, 4.0)) * 1.0e-12


static func _arm_kg() -> float:
	return 1500.0 * PI / 4.0 * (900.0 - 729.0) * 1.0e-6 * L


static func _hz(flex: float, m_eff: float, _guess: bool) -> float:
	var k := 1.0 / flex * 1.0  # FRAME-100 batch A: the assumed root fixity is the ideal clamp, 1.0 (the unsourced 0.85 was removed); `guess` still marks the tier
	return sqrt(k / m_eff) / TAU


static func _near(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-30)


static func run() -> Array:
	var r: Array = []
	_bending(r)
	_strength(r)
	_hub_and_mass(r)
	_build(r)
	return r


static func _bending(r: Array) -> void:
	var mats := FrameMaterials.load_default()
	var flex0 := L * L * L / (3.0 * E_PA * _i())
	var m_base := TIP_KG + 33.0 / 140.0 * _arm_kg()
	# 1. No joints declared: compliance is unknown, so the assumed ideal-clamp root (fixity 1.0) applies and the tier is CHARACTERISTIC.
	var a := TubeBeam.analyse(_model(), mats, TIP_KG)
	r.append(TestResult.new("tube beam: no joint compliance falls back to the assumed ideal-clamp root, tier characteristic",
		a["tier"] == "characteristic" and bool(a["root_fixity_guess"]) and _near(float(a["resonance_hz"]), _hz(flex0, m_base, true), 1.0e-6),
		"%s Hz vs %s tier %s" % [a["resonance_hz"], _hz(flex0, m_base, true), a["tier"]]))
	# 2. A root joint with compliance 0 and nothing else is KNOWN and exactly stiff: no guess, f = hand value, tier yours.
	var rigid := TubeBeam.analyse(_model([ArmJoint.make(0.0, "rigid", 0.0, 0.0)]), mats, TIP_KG)
	r.append(TestResult.new("tube beam: a typed root compliance of 0 removes the guess (f from L^3/3EI by hand), tier yours",
		not bool(rigid["root_fixity_guess"]) and rigid["tier"] == "yours" and _near(float(rigid["resonance_hz"]), _hz(flex0, m_base, false), 1.0e-6),
		"%s vs %s" % [rigid["resonance_hz"], _hz(flex0, m_base, false)]))
	# 3. Root compliance 1e-3 rad/N.m: flex = flex0 + 1e-3 x 0.6^2 = flex0 + 3.6e-4 m/N. Lowers the mode by the hand amount.
	var soft := TubeBeam.analyse(_model([ArmJoint.make(0.0, "clamp", 0.0, 1.0e-3)]), mats, TIP_KG)
	var want_soft := _hz(flex0 + 1.0e-3 * 0.36, m_base, false)
	r.append(TestResult.new("tube beam: root compliance 1e-3 lowers the mode by the hand amount (+c L^2 = 3.6e-4 m/N)",
		_near(float(soft["resonance_hz"]), want_soft, 1.0e-6) and float(soft["resonance_hz"]) < float(rigid["resonance_hz"]),
		"%s vs %s" % [soft["resonance_hz"], want_soft]))
	# 4. A MID joint at 300 mm, c = 2e-3: its lever is (L - x) = 0.3, so +2e-3 x 0.09 = 1.8e-4 (NOT 2e-3 x 0.3 = 6e-4: the
	# square is the lever twice). Its 50 g sits where phi = (3 L x^2 - x^3)/(2 L^3) = (0.162 - 0.027)/0.432 = 0.3125,
	# so it adds 0.05 x 0.3125^2 to the modal mass.
	var mid := TubeBeam.analyse(_model([ArmJoint.make(0.0, "rigid", 0.0, 0.0), ArmJoint.make(300.0, "fold_hinge", 50.0, 2.0e-3)]), mats, TIP_KG)
	var want_mid := _hz(flex0 + 2.0e-3 * 0.3 * 0.3, m_base + 0.05 * 0.3125 * 0.3125, false)
	r.append(TestResult.new("tube beam: a mid joint adds c (L-x)^2 to flexibility and m phi^2 to modal mass (hand value)",
		_near(float(mid["resonance_hz"]), want_mid, 1.0e-6), "%s vs %s" % [mid["resonance_hz"], want_mid]))
	# 5. A mid joint with NO compliance puts the guess back (the joint's flexibility is unknown) and says which joint.
	var unk := TubeBeam.analyse(_model([ArmJoint.make(0.0, "rigid", 0.0, 0.0), ArmJoint.make(300.0, "clamp", 10.0)]), mats, TIP_KG)
	r.append(TestResult.new("tube beam: a mid joint without compliance brings the guess back, named",
		bool(unk["root_fixity_guess"]) and unk["tier"] == "characteristic" and (unk["unknown_compliance"] as Array) == ["joint at 300 mm"],
		str(unk["unknown_compliance"])))
	# 6. Tier is the weakest input: published material + typed compliance = yours; a published tube with the guess = characteristic.
	var pub := _model([ArmJoint.make(0.0, "clamp", 0.0, 1.0e-3)])
	pub.erase("material_custom")
	pub["material_id"] = "carbon_pultruded_tube"
	var pa := TubeBeam.analyse(pub, mats, TIP_KG)
	r.append(TestResult.new("tube beam: tier is the weakest input (published tube + typed compliance = yours)",
		pa["tier"] == "yours" and pa["material_tier"] == "published", "%s %s" % [pa["tier"], pa["material_tier"]]))
	# 7. Tapered tube compliance integral against an independent fine midpoint sum.
	var tap := {"segments": [ArmSection.segment(600.0, ArmSection.round_section(30.0, 1.5), ArmSection.round_section(20.0, 1.5))]}
	var n := 20000
	var acc := 0.0
	for i in range(n):
		var u := (float(i) + 0.5) / float(n)
		var od := lerpf(30.0, 20.0, u)
		var inertia := PI / 64.0 * (pow(od, 4.0) - pow(od - 3.0, 4.0)) * 1.0e-12
		acc += (L - u * L) * (L - u * L) / inertia * (L / float(n))
	r.append(TestResult.new("tube beam: tapered compliance integral matches a fine numeric integral",
		_near(TubeBeam.compliance_integral(tap), acc, 1.0e-6), "%s vs %s" % [TubeBeam.compliance_integral(tap), acc]))
	# 8. Uniform: the integral is exactly L^3 / (3 I).
	r.append(TestResult.new("tube beam: uniform integral is L^3/(3 I)", _near(TubeBeam.compliance_integral(_model()), L * L * L / (3.0 * _i())), ""))


static func _strength(r: Array) -> void:
	var mats := FrameMaterials.load_default()
	var model := _model([ArmJoint.make(0.0, "clamp", 8.0, 1.0e-3, 10.0), ArmJoint.make(300.0, "fold_hinge", 86.0)])
	# F = 20 N. Root: M = 20 x 0.6 = 12 N.m, sigma = M c / I = 12 x 0.015 / I. Joint at 300 mm: M = 6 N.m.
	var rows := TubeBeam.strength(model, mats, 20.0)
	var sig_root := 12.0 * 0.015 / _i() * 1.0e-6
	r.append(TestResult.new("tube strength: root stress M c / I by hand, safety factor against the material",
		rows.size() == 2 and _near(float(rows[0]["stress_mpa"]), sig_root) and _near(float(rows[0]["safety_factor"]), 800.0 / sig_root),
		"%s vs %s" % [rows[0]["stress_mpa"], sig_root]))
	r.append(TestResult.new("tube strength: the joint at 300 mm sees half the root moment",
		_near(float(rows[1]["moment_nm"]), 6.0) and _near(float(rows[1]["stress_mpa"]), sig_root / 2.0), str(rows[1])))
	# Clamp rated 10 N.m against 12 N.m = 0.8333 (slips). The hinge has no rating: "not checked", never fine.
	r.append(TestResult.new("tube strength: rated moment gives a factor, no rating says not checked",
		rows[0]["rated"] == "checked" and _near(float(rows[0]["rated_factor"]), 10.0 / 12.0) and rows[1]["rated"] == "not checked", str(rows)))


static func _hub_and_mass(r: Array) -> void:
	var mats := FrameMaterials.load_default()
	# Hub by hand: 2 plates r 80 mm x 3 mm of 1525 kg/m3 = 2 x pi x 0.08^2 x 0.003 x 1525 = 0.18400 kg = 184.0 g (r^2 = 0.0064, pi x 0.0064 = 0.020106, x 0.003 = 6.0319e-5 m3 each, x 1525 = 0.09198 kg, x 2 = 0.18396 kg).
	# 4 standoffs OD 10 wall 1 length 40 of 2700: area pi/4 (100 - 64) mm2 = 28.274 mm2, x 40 mm = 1130.97 mm3 = 1.13097e-6 m3, x 2700 = 3.0536 g, x 4 = 12.214 g.
	# 4 clamp seats x 12 g = 48 g.
	var model := _model()
	model["hub"] = {"plates": {"count": 2, "radius_mm": 80.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
		"standoffs": {"count": 4, "od_mm": 10.0, "wall_mm": 1.0, "length_mm": 40.0, "material_id": "aluminium_6061"},
		"clamp_seats": {"count": 4, "mass_g_each": 12.0}}
	var ids := mats.ids()
	var al := "aluminium_6061"
	for id in ids:
		if String(id).begins_with("aluminium_6061") and not String(id).ends_with("tube"):
			al = String(id)
	model["hub"]["standoffs"]["material_id"] = al
	var h := ArmHub.mass(model, mats)
	var want := 2.0 * PI * 0.0064 * 0.003 * 1525.0 * 1000.0 + 4.0 * PI / 4.0 * 36.0 * 40.0e-9 * mats.density(al) * 1000.0 + 48.0
	r.append(TestResult.new("hub: mass is DERIVED from plates + standoffs + clamp seats (hand %.2f g)" % want,
		h["basis"] == "derived" and (h["missing"] as Array).is_empty() and _near(float(h["mass_g"]), want, 1.0e-6), str(h)))
	var typed: Dictionary = model.duplicate(true)
	typed["hub"]["mass_g"] = 300.0
	var ht := ArmHub.mass(typed, mats)
	r.append(TestResult.new("hub: a typed mass wins and is labelled yours", ht["basis"] == "yours" and _near(float(ht["mass_g"]), 300.0), str(ht)))
	var part := {"hub": {"plates": {"count": 2, "radius_mm": 80.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"}}}
	var hp := ArmHub.mass(part, mats)
	r.append(TestResult.new("hub: a part with no size or material is named missing, never silently light",
		(hp["missing"] as Array) == ["standoffs", "clamp_seats"], str(hp)))
	# Joint mass into frame mass: 4 arms, joint mass per arm 30 g vs 80 g -> frame mass differs by 4 x 50 = 200 g.
	var lo := CustomClasses.mass_of(CustomClasses.spec_from({"name": "A", "arm_count": 4, "arm_section": _model([ArmJoint.make(0.0, "clamp", 30.0)])}))
	var hi := CustomClasses.mass_of(CustomClasses.spec_from({"name": "A", "arm_count": 4, "arm_section": _model([ArmJoint.make(0.0, "clamp", 80.0)])}))
	r.append(TestResult.new("joint mass goes into frame mass (+50 g per arm x 4 = +200 g)",
		_near(float(hi["mass_g"]) - float(lo["mass_g"]), 200.0, 1.0e-6), "%s -> %s" % [lo["mass_g"], hi["mass_g"]]))
	var withhub := CustomClasses.mass_of(CustomClasses.spec_from({"name": "A", "arm_count": 4, "arm_section": model}))
	var plain := CustomClasses.mass_of(CustomClasses.spec_from({"name": "A", "arm_count": 4, "arm_section": _model()}))
	r.append(TestResult.new("a declared hub replaces the estimated plates in the frame mass",
		not _near(float(withhub["mass_g"]), float(plain["mass_g"])) and "Hub " in String(withhub["note"]), str(withhub["note"]).substr(0, 200)))


static func _tube_build(arm_mm: float, joints: Array) -> Build:
	var catalog := PartsCatalog.load_default()
	var m := ArmSection.uniform(arm_mm, ArmSection.round_section(30.0, 1.5), "")
	m["material_custom"] = ArmSection.custom_material("test tube", 1500.0, 100.0, 800.0)
	if not joints.is_empty():
		m["joints"] = joints
	var spec := CustomClasses.spec_from({"name": "Tubey", "arm_count": 4, "arm_section": m})
	var rec := CustomClasses.frame_record(spec, "custom_tube_t2_frame")
	catalog.by_id[rec["part_id"]] = rec
	catalog.by_category["frame"].append(rec)
	var parts := DroneClass.parts_for("heavy_lift_x8")
	return Build.from_ids(catalog, String(rec["part_id"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))


static func _ids(b: Build) -> Array:
	var out: Array = []
	for w in b.warnings():
		out.append(String(w.id))
	return out


static func _build(r: Array) -> void:
	# A 620 mm tube arm: a real resonance, and not the 400 mm refusal or the implausible_arm guess.
	var b := _tube_build(620.0, [])
	var ids := _ids(b)
	var vib := VibrationModel.for_build(b)
	r.append(TestResult.new("tube arm over 400 mm: frame_resonance is given, with no frame_resonance_range and no implausible_arm",
		ids.has("frame_resonance") and not ids.has("frame_resonance_range") and not ids.has("implausible_arm") and vib.in_model_range and vib.tube_tier == "characteristic",
		str(ids)))
	# That resonance IS the tube result: the build's tip load through TubeBeam.
	var direct := TubeBeam.analyse(b.frame["arm_model"], FrameMaterials.load_default(), vib.tip_load_kg)
	r.append(TestResult.new("the build's frame mode is TubeBeam's number", _near(vib.resonance_hz, float(direct["resonance_hz"])), "%s vs %s" % [vib.resonance_hz, direct["resonance_hz"]]))
	# Plate path: frame-100 A2 replaced the scaling law with FrameMode (the arm section), and a plate build has no tube tier.
	var ref := Build.from_ids(PartsCatalog.load_default(), String(DroneClass.parts_for("five_inch")["frame"]), String(DroneClass.parts_for("five_inch")["motor"]),
		String(DroneClass.parts_for("five_inch")["propeller"]), String(DroneClass.parts_for("five_inch")["battery"]))
	var rv := VibrationModel.for_build(ref)
	var plate_mode := FrameMode.for_frame(ref.frame, ref.arm_m, rv.tip_load_kg + SoftMount.mount_mass_kg(float(ref.assembly_value("soft_mount_m")), rv.soft_mount_spec))
	r.append(TestResult.new("plate golden: a plate build takes FrameMode's resonance (not the scaling law) and has no tube tier",
		rv.tube_tier == "" and rv.mode_computed == bool(plate_mode["computed"]) and _near(rv.resonance_hz, float(plate_mode["hz"]), 1.0e-12), str(rv.resonance_hz)))
	# Joint mass in the inertia, at its station: the same joint mass at the root (no lever) against at 500 mm. Total mass equal.
	# 4 joints x 50 g at r = 0.5 m: delta I_yy (vertical axis) = 4 x 0.05 x 0.5^2 = 0.05 kg m2.
	var at_root := _tube_build(620.0, [ArmJoint.make(0.0, "clamp", 50.0)])
	var at_500 := _tube_build(620.0, [ArmJoint.make(500.0, "clamp", 50.0)])
	var d_i := at_500.mass_properties.inertia.y.y - at_root.mass_properties.inertia.y.y
	r.append(TestResult.new("joint mass is in the inertia at its station (+0.05 kg m2 yaw) and the mass is the same",
		_near(at_500.mass_properties.total_mass_kg, at_root.mass_properties.total_mass_kg, 1.0e-9) and _near(d_i, 0.05, 1.0e-4),
		"dI %s, mass %s vs %s" % [d_i, at_500.mass_properties.total_mass_kg, at_root.mass_properties.total_mass_kg]))
	# And joint mass is in the aircraft's mass: 4 x 50 g more than the same frame with 0 g joints (frame mass derives from it).
	var none := _tube_build(620.0, [ArmJoint.make(0.0, "clamp", 0.0)])
	r.append(TestResult.new("joint mass is in the aircraft's mass (+200 g for four 50 g joints)",
		_near((at_root.mass_properties.total_mass_kg - none.mass_properties.total_mass_kg) * 1000.0, 200.0, 1.0e-3), str((at_root.mass_properties.total_mass_kg - none.mass_properties.total_mass_kg) * 1000.0)))
