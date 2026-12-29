class_name TestVibrationMap
extends RefCounted
## Frame work item 10: the vibration map (VibrationMap) and the Vibration tab's one chart (FrameVibrationTab, VibrationChart).
## Hand-worked on the stock 5" (figures written below), one test per case. tests/mutate_vibration_map.gd plants each error in
## VibrationMap.PLANTS and proves this suite catches it (sentinel MUTATE10 OK).

const REL := 1.0e-3


static func _near(a: float, b: float, rel := REL) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-12)


static func _mode(m: Dictionary, id: String) -> Dictionary:
	for md in m["modes"]:
		if str(md["id"]) == id:
			return md
	return {}


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var s5 := DesignSession.default_for_class("five_inch")
	var b5 := s5.build(catalog)
	var m5 := VibrationMap.for_build(b5, s5.frame_document())
	var sx := DesignSession.default_for_class("heavy_lift_x8")
	var bx := sx.build(catalog)
	var mx := VibrationMap.for_build(bx, sx.frame_document())
	var sections := {
		"twist": _twist(m5),
		"uniform": _uniform(b5),
		"tube": _tube(),
		"plate": _plate(m5),
		"bend": _bend(m5, b5, mx, bx),
		"crossing": _crossing(m5, b5),
		"grey": _grey(mx, s5),
		"band": _band(),
		"orders": _orders(),
		"close": _close(m5),
		"labels": _labels(catalog),
		"tab": _tab(catalog),
	}
	for k in sections:
		out.append(TestResult.new("vibration map: section '%s' ran" % k, not (sections[k] as Array).is_empty(), ""))
		out.append_array(sections[k])
	return out


## THE STOCK 5" ARM TWIST, by hand. f = (1 / 2 pi) sqrt(k / (I_tip + I_arm / 3)).
##   motor 2207, 32 g, a uniform cylinder: r = 22 mm stator x 1.27 / 2 = 13.97 mm; h = boss 0.14 x 22 = 3.08 mm + bell 7 x 2.6 = 18.2 mm
##     = 21.28 mm; its centre z = 2.5 mm (half the 5 mm arm) + 0 pad + 10.64 = 13.14 mm above the arm's axis.
##     I_motor = 0.032 (3 x 13.97^2 + 21.28^2) / 12 mm^2 = 2.7689e-6 kg m^2; shift 0.032 x 13.14^2 mm^2 = 5.5252e-6.
##   prop 4.5 g: J_spin 5.0403e-6 (BladeGeometry, published mass x k^2 R^2), half of it about a diameter 2.5202e-6;
##     its centre 31.204 mm above the axis (2.5 + mount 23.97: boss 3.08, bell 18.2, adapter 2.69; + half the 9.47 mm stack): shift 0.0045 x 31.204^2 mm^2 = 4.3816e-6.
##   I_tip = 2.7689 + 5.5252 + 2.5202 + 4.3816 = 15.1959e-6 kg m^2.
##   k = 25.866 N m/rad (G 3.654 GPa NCAMP x the drawn arm's width integral); I_arm = 3.4377e-7.
##   f = sqrt(25.866 / (15.1959e-6 + 1.1459e-7)) / 2 pi = sqrt(1.68943e6) / 6.28319 = 1299.78 / 6.28319 = 206.87 Hz.
static func _twist(m: Dictionary) -> Array:
	var out: Array = []
	var tw := _mode(m, VibrationMap.ID_TWIST)
	var tip: Dictionary = tw.get("tip", {})
	var tor: Dictionary = tw.get("torsion", {})
	var i_motor := 0.032 * (3.0 * 0.01397 * 0.01397 + 0.02128 * 0.02128) / 12.0
	var shift_m := 0.032 * 0.01314 * 0.01314
	var i_prop := 5.0403195e-6 * 0.5
	var shift_p := 0.0045 * 0.031204 * 0.031204
	var i_tip := i_motor + shift_m + i_prop + shift_p
	var hand := sqrt(25.866 / (i_tip + 3.4377e-7 / 3.0)) / TAU
	out.append(TestResult.new("5in arm twist: the inputs are the stock parts' (32 g, r 13.97, h 21.28, z 13.14 mm; 4.5 g at 31.204 mm; G 3.654 GPa)",
		_near(float(tip.get("m_motor_kg", 0.0)), 0.032) and _near(float(tip.get("r_motor_m", 0.0)), 0.01397) and _near(float(tip.get("h_motor_m", 0.0)), 0.02128)
		and _near(float(tip.get("z_motor_m", 0.0)), 0.01314) and _near(float(tip.get("m_prop_kg", 0.0)), 0.0045) and _near(float(tip.get("z_prop_m", 0.0)), 0.031204)
		and _near(float(tip.get("j_prop", 0.0)), 5.0403195e-6) and _near(float(tor.get("g_pa", 0.0)), 3.654e9), str(tip) + " " + str(tor.get("g_pa", 0.0))))
	out.append(TestResult.new("5in arm twist: the tip inertia is the hand-worked 15.196e-6 kg m^2", _near(float(tw.get("i_tip", 0.0)), i_tip), "%s vs %s" % [VibrationMap.sci(float(tw.get("i_tip", 0.0)), 6), VibrationMap.sci(i_tip, 6)]))
	out.append(TestResult.new("5in arm twist: 206.87 Hz by hand", bool(tw.get("computed", false)) and _near(float(tw["hz"]), hand) and _near(hand, 206.87, 2.0e-4),
		"%.3f vs hand %.3f" % [float(tw.get("hz", 0.0)), hand]))
	out.append(TestResult.new("5in arm twist: k is 25.866 N m/rad (the drawn arm's width integral)",
		_near(float(tor.get("k", 0.0)), 25.866, 2.0e-4), "%.4f" % float(tor.get("k", 0.0))))
	# The formula text is readable: the figures written in, no raw template (GDScript's % has no %e; it printed an error on every refresh).
	#   I_tip 15.196e-6 = 1.520 x 10^-5; I_arm 3.4377e-7 = 3.438 x 10^-7.
	var ft := str(tw.get("formula", ""))
	out.append(TestResult.new("5in arm twist: the formula text has its figures written in (k 25.866, I_tip 1.520 x 10^-5, I_arm 3.438 x 10^-7), no raw %",
		ft.contains("k 25.866 N m/rad") and ft.contains("I_tip 1.520 x 10^-5 kg m2") and ft.contains("I_arm 3.438 x 10^-7 kg m2") and ft.contains("G 3.65 GPa") and not ft.contains("%"), ft))
	out.append(TestResult.new("sci(): 1.5196e-5, 9.9996e-4 and -2.5e3 read 1.520 x 10^-5, 1.000 x 10^-3, -2.500 x 10^3",
		VibrationMap.sci(1.5196e-5) == "1.520 x 10^-5" and VibrationMap.sci(9.9996e-4) == "1.000 x 10^-3" and VibrationMap.sci(-2.5e3) == "-2.500 x 10^3",
		"%s | %s | %s" % [VibrationMap.sci(1.5196e-5), VibrationMap.sci(9.9996e-4), VibrationMap.sci(-2.5e3)]))
	out.append(TestResult.new("5in arm twist is tagged an estimate and names its formula", str(tw.get("tag", "")) == SourceTag.ESTIMATE and str(tw.get("formula", "")).contains("I_tip"), str(tw.get("formula", ""))))
	return out


## A uniform 75 x 10 x 5 mm plate arm, by hand: Roark K, a = 5, b = 2.5 mm:
##   K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)] = 5e-3 x 1.5625e-8 x [5.33333 - 1.68 x 0.994792] = 7.8125e-11 x 3.66208 = 2.86100e-10 m^4
##   k = G K / L = 3.654e9 x 2.86100e-10 / 0.075 = 13.9387 N m/rad.
static func _uniform(b5: Build) -> Array:
	var out: Array = []
	var mode := FrameMode.for_frame(b5.frame, b5.arm_m, VibrationModel.tip_mass_kg_for(b5))
	var mat := (mode["beam"] as ArmBeam).material_id
	var beam := ArmBeam.uniform(0.075, 0.010, 0.005, mat, ArmStrength.shared_materials(), 0.0365)
	var t := VibrationMap.beam_torsion(beam, ArmStrength.shared_materials())
	out.append(TestResult.new("uniform 75 x 10 x 5 mm plate arm: k = G K / L = 13.939 N m/rad by hand", _near(float(t["k"]), 3.654e9 * 2.86100e-10 / 0.075), "%.4f" % float(t["k"])))
	return out


## A round 30 x 1.5 mm tube: J = pi/32 (30^4 - 27^4) mm^4 = pi/32 x 278559 = 27347.5 mm^4 = 2.73475e-8 m^4.
static func _tube() -> Array:
	return [TestResult.new("round 30 x 1.5 mm tube: J = pi/32 (OD^4 - ID^4) = 2.73475e-8 m^4", _near(VibrationMap.torsion_k_m4(ArmSection.round_section(30.0, 1.5)), 2.73475e-8), VibrationMap.sci(VibrationMap.torsion_k_m4(ArmSection.round_section(30.0, 1.5)), 6))]


## THE STOCK 5" TOP PLATE, by hand. Its eight standoffs: four of the stack at +-15.25 mm and four of the body at (+-16, +-50) mm; the
## hull is the body's rectangle, a = 100 mm by b = 32 mm, a/b = 3.125; t = 2 mm, carbon E 70 GPa, rho 1525 kg/m^3.
##   Leissa SP-160 Table 4.89 (p. 130) covers a/b 1 to 3, so this plate is PAST the table: a range, support model not sourced.
##   strip (pinned, L 100 mm): f = (pi / (2 L^2)) t sqrt(E / (12 rho)) = 157.080 x 0.002 x sqrt(70e9 / 18300) = 0.314159 x 1955.80 = 614.43 Hz.
##   table's a/b 3 row, lambda 9.429, nu 0.3: f = (9.429 / (2 pi 0.01)) x 0.002 x sqrt(70e9 / (12 x 0.91 x 1525))
##     = 150.069 x 0.002 x sqrt(70e9 / 16653) = 0.300138 x 2050.23 = 615.35 Hz.
##   So 614.43 to 615.35 Hz. (A 100 mm SQUARE on four corners would be 7.117 / (2 pi 0.01) x 0.002 x 2050.23 = 464.4 Hz: the 445 Hz
##   the item-10 test quoted took the plate as square and left nu out; the stock plate is long and narrow, close to the strip.)
static func _plate(m: Dictionary) -> Array:
	var out: Array = []
	var top := {}
	for md in m["modes"]:
		if str(md["label"]) == "Top plate":
			top = md
	var strip := PI / (2.0 * 0.1 * 0.1) * 0.002 * sqrt(70.0e9 / (12.0 * 1525.0))
	var row3 := 9.429 / (TAU * 0.01) * 0.002 * sqrt(70.0e9 / (12.0 * 0.91 * 1525.0))
	out.append(TestResult.new("5in top plate: the inputs are the drawing's (hull 100 x 32 mm, L 100 mm, t 2 mm, E 70 GPa, rho 1525)",
		_near(float(top.get("span_m", 0.0)), 0.1) and _near(float(top.get("a_m", 0.0)), 0.1) and _near(float(top.get("b_m", 0.0)), 0.032)
		and _near(float(top.get("t_m", 0.0)), 0.002) and _near(float(top.get("e_pa", 0.0)), 70.0e9) and _near(float(top.get("rho", 0.0)), 1525.0), str(top)))
	out.append(TestResult.new("5in top plate: the strip bound is 614.43 Hz by hand", _near(float(top.get("strip_hz", 0.0)), strip) and _near(strip, 614.43, 2.0e-4),
		"%.3f vs %.3f" % [float(top.get("strip_hz", 0.0)), strip]))
	out.append(TestResult.new("5in top plate: past the table (a/b 3.125), a range 614.43 to 615.35 Hz, support model not sourced",
		bool(top.get("computed", false)) and bool(top.get("range", false)) and _near(float(top.get("hz_lo", 0.0)), strip) and _near(float(top.get("hz_hi", 0.0)), row3)
		and _near(row3, 615.35, 2.0e-4) and str(top.get("formula", "")).contains("support model not sourced") and str(top.get("source", "")).contains("Table 4.89, p. 130"),
		"%s to %s | %s" % [str(top.get("hz_lo", "")), str(top.get("hz_hi", "")), str(top.get("formula", ""))]))
	# Inside the table: a 100 mm square, lambda 7.117, 464.4 Hz; a 100 x 80 mm (a/b 1.25) reads lambda halfway, (7.117 + 8.927) / 2 = 8.022.
	var sq := 7.117 / (TAU * 0.01) * 0.002 * sqrt(70.0e9 / (12.0 * 0.91 * 1525.0))
	var r125 := 8.022 / (TAU * 0.01) * 0.002 * sqrt(70.0e9 / (12.0 * 0.91 * 1525.0))
	out.append(TestResult.new("corner-supported 100 mm square, 2 mm carbon: 464.4 Hz by hand (Leissa lambda 7.117, nu 0.3)",
		_near(VibrationMap.corner_plate_hz(0.002, 0.1, 0.1, 70.0e9, 1525.0), sq) and _near(sq, 464.4, 3.0e-4), "%.3f vs %.3f" % [VibrationMap.corner_plate_hz(0.002, 0.1, 0.1, 70.0e9, 1525.0), sq]))
	out.append(TestResult.new("corner-supported 100 x 80 mm: lambda 8.022 read halfway between the 1 and 1.5 rows, either side order",
		_near(VibrationMap.corner_plate_hz(0.002, 0.08, 0.1, 70.0e9, 1525.0), r125) and _near(VibrationMap.corner_lambda(1.25), 8.022) and _near(VibrationMap.corner_lambda(3.0), 9.429),
		"%.3f vs %.3f" % [VibrationMap.corner_plate_hz(0.002, 0.08, 0.1, 70.0e9, 1525.0), r125]))
	out.append(TestResult.new("corner-supported: no figure past the table (a/b 3.125)", VibrationMap.corner_plate_hz(0.002, 0.1, 0.032, 70.0e9, 1525.0) == 0.0, ""))
	# A square on four corners IS the table's: its figure is the corner one, the strip only a bound in the text.
	var four := PackedVector2Array([Vector2(-50, -50), Vector2(50, -50), Vector2(50, 50), Vector2(-50, 50)])
	var strip_sq := VibrationMap.plate_hz(0.002, 0.1, 70.0e9, 1525.0)
	var fig: Dictionary = VibrationMap._corner_figure(four, 0.002, 70.0e9, 1525.0, strip_sq, "strip")
	out.append(TestResult.new("four corners of a 100 mm square: the corner figure (464.4 Hz), the strip kept as a labelled bound",
		str(fig.get("support", "")) == "corner" and not bool(fig.get("range", true)) and _near(float(fig.get("hz", 0.0)), sq) and str(fig.get("formula", "")).contains("bound, not the figure"), str(fig)))
	var five := PackedVector2Array([Vector2(0, 50), Vector2(48, 15), Vector2(29, -40), Vector2(-29, -40), Vector2(-48, 15)])
	var fig5: Dictionary = VibrationMap._corner_figure(five, 0.002, 70.0e9, 1525.0, 500.0, "strip")
	out.append(TestResult.new("five standoffs round a pentagon: no corner table, the strip alone, said", str(fig5.get("support", "")) == "strip" and _near(float(fig5.get("hz", 0.0)), 500.0)
		and str(fig5.get("formula", "")).contains(VibrationMap.WHY_CORNER_SHAPE), str(fig5)))
	return out


## The arm bend IS the figure the sim flies (VibrationModel.for_build), on both frames: the X8's is the 24.5 Hz the build warnings quote.
static func _bend(m5: Dictionary, b5: Build, mx: Dictionary, bx: Build) -> Array:
	var out: Array = []
	var v5 := VibrationModel.for_build(b5)
	var vx := VibrationModel.for_build(bx)
	out.append(TestResult.new("5in arm bend equals the sim's first mode", float(_mode(m5, VibrationMap.ID_BEND)["hz"]) == v5.resonance_hz and v5.resonance_hz > 0.0, "%.3f vs %.3f" % [float(_mode(m5, VibrationMap.ID_BEND)["hz"]), v5.resonance_hz]))
	out.append(TestResult.new("X8 arm bend equals the sim's 24.5 Hz", float(_mode(mx, VibrationMap.ID_BEND)["hz"]) == vx.resonance_hz and absf(vx.resonance_hz - 24.5) < 0.05, "%.3f" % float(_mode(mx, VibrationMap.ID_BEND)["hz"])))
	return out


## A crossing at the right rpm: the 5" arm twist (206.87 Hz) meets once per turn at 60 f = 12412 rpm, at the build's own throttle for that rpm;
## the top plate (614.43 Hz) meets blade pass (3 blades) at 60 x 614.43 / 3 = 12289 rpm.
static func _crossing(m: Dictionary, b5: Build) -> Array:
	var out: Array = []
	var f := float(_mode(m, VibrationMap.ID_TWIST)["hz"])
	var hit := {}
	var plate_bp := {}
	for c in m["crossings"]:
		if str(c["mode_id"]) == VibrationMap.ID_TWIST and str(c["excitation_id"]) == "1x":
			hit = c
		if str(c["mode"]) == "Top plate" and str(c["excitation_id"]) == "bp":
			plate_bp = c
	out.append(TestResult.new("5in arm twist meets once per turn at 60 f rpm", not hit.is_empty() and _near(float(hit["rpm"]), 60.0 * f) and bool(hit["in_range"]), str(hit.get("rpm", "none"))))
	out.append(TestResult.new("5in arm twist crossing's throttle is the build's own for that rpm (not rpm over full)", not hit.is_empty() and _near(float(hit["throttle"]), b5.throttle_at_rpm(60.0 * f), 1.0e-6)
		and not _near(float(hit["throttle"]), 60.0 * f / b5.rpm_at_throttle(1.0), 1.0e-3), "%s vs %.4f" % [str(hit.get("throttle", "")), b5.throttle_at_rpm(60.0 * f)]))
	# The plate is the range 614.43 to 615.35 Hz: its centre 614.89 meets blade pass at 60 x 614.89 / 3 = 12298 rpm; the zone runs from the
	# range's low end less the band to its high end plus it, 60 x 614.43 x 0.9 / 3 = 11060 to 60 x 615.35 x 1.1 / 3 = 13538 rpm.
	out.append(TestResult.new("5in top plate meets blade pass at 60 x 614.89 / 3 = 12298 rpm, zone 11060 to 13538 rpm, said as a range",
		not plate_bp.is_empty() and _near(float(plate_bp["rpm"]), 60.0 * 614.89 / 3.0, 2.0e-4) and _near(float(plate_bp["zone_lo_rpm"]), 60.0 * 614.43 * 0.9 / 3.0, 2.0e-4)
		and _near(float(plate_bp["zone_hi_rpm"]), 60.0 * 615.35 * 1.1 / 3.0, 2.0e-4) and str(plate_bp["text"]).contains("614 to 615 Hz: support model not sourced"),
		"%s %s %s %s" % [str(plate_bp.get("rpm", "none")), str(plate_bp.get("zone_lo_rpm", "")), str(plate_bp.get("zone_hi_rpm", "")), str(plate_bp.get("text", ""))]))
	# A range crosses where only its edge reaches: 500 to 700 Hz (centre 600), zero band, once per turn, hover 40000 to full 43000 rpm:
	# 60 x 700 = 42000 rpm is inside, the centre's 36000 is not. A single 600 Hz figure would make no crossing.
	var rng := [{"id": "r", "label": "Range", "computed": true, "hz": 600.0, "hz_lo": 500.0, "hz_hi": 700.0, "range": true, "tag": SourceTag.ESTIMATE}]
	var rc := VibrationMap.crossings(rng, [{"id": "1x", "label": "once per turn", "order": 1.0}], 40000.0, 43000.0, 0.0, func(r: float) -> float: return r / 43000.0)
	out.append(TestResult.new("a range crosses where only its edge reaches (500 to 700 Hz at 40000 to 43000 rpm: zone 40000 to 42000)",
		rc.size() == 1 and _near(float(rc[0]["zone_lo_rpm"]), 40000.0) and _near(float(rc[0]["zone_hi_rpm"]), 42000.0), str(rc)))
	out.append(TestResult.new("the crossing says it in words with a throttle", not hit.is_empty() and str(hit["text"]).begins_with("Arm twist meets once per turn at ") and str(hit["text"]).contains("% throttle"), str(hit.get("text", ""))))
	return out


## A mode that cannot be computed is grey and never a crossing.
static func _grey(mx: Dictionary, s5: DesignSession) -> Array:
	var out: Array = []
	var tw := _mode(mx, VibrationMap.ID_TWIST)
	var crossed := false
	for c in mx["crossings"]:
		if str(c["mode_id"]) == VibrationMap.ID_TWIST:
			crossed = true
	out.append(TestResult.new("X8 arm twist is not computed (the tube's shear modulus is not sourced) and makes no crossing",
		not bool(tw.get("computed", true)) and str(tw.get("reason", "")) == VibrationMap.WHY_NO_G and float(tw.get("hz", 1.0)) == 0.0 and not crossed, str(tw.get("reason", ""))))
	# A grey mode that a stand-in frequency would put right on the once-per-turn line still makes no crossing.
	var grey := [{"id": "g", "label": "Grey", "computed": false, "hz": 0.0, "tag": SourceTag.ESTIMATE}]
	var lines := VibrationMap.crossings(grey, VibrationMap.excitations(3.0), 6000.0, 24000.0, 0.1, func(r: float) -> float: return r / 24000.0)
	out.append(TestResult.new("a grey mode is never a crossing, even where a stand-in figure would cross", lines.is_empty(), str(lines.size())))
	var doc := AirframeDocument.from_dictionary(s5.frame_document().to_dictionary())
	doc.hardware = []
	var plates := VibrationMap.plate_modes(doc)
	var all_grey := not plates.is_empty()
	for p in plates:
		all_grey = all_grey and not bool(p["computed"]) and str(p["reason"]) == VibrationMap.WHY_FEW_STANDOFFS
	out.append(TestResult.new("a plate with no standoffs is grey with its reason", all_grey, str(plates)))
	return out


## The band: a 500 Hz mode is driven once per turn at 30000 rpm, past a 28000 rpm full throttle; within plus or minus 10 % (27000 rpm) it is
## still a zone, from 27000 to 28000 rpm, marked out of range. At 0 % it is not.
static func _band() -> Array:
	var out: Array = []
	var md := [{"id": "m", "label": "Test", "computed": true, "hz": 500.0, "tag": SourceTag.ESTIMATE}]
	var ex := [{"id": "1x", "label": "once per turn", "order": 1.0}]
	var thr := func(r: float) -> float: return r / 28000.0
	var c10 := VibrationMap.crossings(md, ex, 10000.0, 28000.0, 0.10, thr)
	var c0 := VibrationMap.crossings(md, ex, 10000.0, 28000.0, 0.0, thr)
	out.append(TestResult.new("within the band, past full throttle: one zone from 27000 to 28000 rpm, out of range", c10.size() == 1 and _near(float(c10[0]["zone_lo_rpm"]), 27000.0) and _near(float(c10[0]["zone_hi_rpm"]), 28000.0) and not bool(c10[0]["in_range"]), str(c10)))
	out.append(TestResult.new("a zero band: no zone for a crossing past full throttle", c0.is_empty(), str(c0.size())))
	return out


## Two modes within the band of each other can couple: the 5" arm twist 206.87 Hz and bend 207.87 Hz differ by 1.0 Hz, 0.5 % of the higher,
## inside plus or minus 10 %: said on the chart and in the list. 100 and 109 Hz at 10 % are close (9 <= 10.9); 100 and 115 are not (15 > 11.5);
## two identical plates are one mode, not a pair.
static func _close(m5: Dictionary) -> Array:
	var out: Array = []
	# 45 deg weave fix: the maker gives no weave direction, so the stock arm bends at its 45-deg stiffness, 207.87 x sqrt(49/70) = 173.9 Hz, 33 Hz
	# (16 %) below the 206.87 Hz twist: outside plus or minus 10 %, no pair. The pair is the same arms along the weave: put back to 207.87.
	out.append(TestResult.new("5in (weave not given, 45-deg bend 173.9 Hz vs twist 206.9 Hz, 16 % apart): no close pair", (m5.get("close", []) as Array).is_empty(), str(m5.get("close"))))
	m5 = m5.duplicate(true)
	for md in m5["modes"]:
		if str(md["id"]) == VibrationMap.ID_BEND:
			md["hz"] = float(md["hz"]) * sqrt(70.0 / 49.0)
	m5["close"] = VibrationMap.close_pairs(m5["modes"], float(m5["band"]))
	var cl: Array = m5.get("close", [])
	out.append(TestResult.new("5in along the weave: arm twist and arm bend (1.0 Hz apart) are said to be close and able to couple",
		cl.size() == 1 and str(cl[0]["text"]) == "arm twist and arm bend close (207 and 208 Hz): they can couple", str(cl)))
	var mk := func(id: String, hz: float) -> Dictionary: return {"id": id, "label": id.capitalize(), "computed": true, "hz": hz, "tag": SourceTag.ESTIMATE}
	var near: Array = VibrationMap.close_pairs([mk.call("a", 100.0), mk.call("b", 109.0)], 0.10)
	var far: Array = VibrationMap.close_pairs([mk.call("a", 100.0), mk.call("b", 115.0)], 0.10)
	var twin: Array = VibrationMap.close_pairs([mk.call("a", 600.0), mk.call("b", 600.0)], 0.10)
	var grey: Array = VibrationMap.close_pairs([mk.call("a", 100.0), {"id": "g", "label": "G", "computed": false, "hz": 101.0}], 0.10)
	out.append(TestResult.new("close pairs: 100 and 109 Hz at 10 % yes; 100 and 115 no; identical twins no; a grey mode never",
		near.size() == 1 and far.is_empty() and twin.is_empty() and grey.is_empty(), "%d %d %d %d" % [near.size(), far.size(), twin.size(), grey.size()]))
	var lay := VibrationChart.layout(m5, Vector2(1020, FrameVibrationTab.CHART_H))
	var notes: Array = lay.get("notes", [])
	var plot: Rect2 = lay["plot"]
	out.append(TestResult.new("5in chart (along the weave): the close note is drawn inside the plot",
		notes.size() == 1 and str(notes[0]["text"]).contains("they can couple") and plot.encloses(notes[0]["rect"]), str(notes)))
	return out


## No label on the chart sits on another (mode names, rising-line names, the close note), and no mode name sits on a zone: the stock
## 5", the 3.5" (where "Arm twist 325 Hz" and the plate names sat on their zones) and the X8, at 1280 and 1024, band 10 % and 20 %.
static func _labels(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["five_inch", "sub250_35", "heavy_lift_x8"]:
		var s := DesignSession.default_for_class(cls)
		var b := s.build(catalog)
		for band in [0.10, 0.20]:
			var m := VibrationMap.for_build(b, s.frame_document(), band)
			for w in [1280.0, 1024.0]:
				var sz := Vector2(w - 260.0, FrameVibrationTab.CHART_H)
				var lay := VibrationChart.layout(m, sz)
				var labels: Array = lay.get("labels", [])
				var hits: Array = []
				for i in labels.size():
					var ri: Rect2 = labels[i]["rect"]
					if ri.position.x < 0.0 or ri.end.x > sz.x + 0.5:
						hits.append("%s outside" % labels[i]["text"])
					for j in range(i + 1, labels.size()):
						if ri.intersects(labels[j]["rect"]):
							hits.append("%s / %s" % [labels[i]["text"], labels[j]["text"]])
					if str(labels[i]["kind"]) == "mode":
						for z in lay["zones"]:
							if ri.intersects(z["rect"]):
								hits.append("%s on zone %s/%s" % [labels[i]["text"], z["mode"], z["excitation"]])
				var n_modes := (lay["modes"] as Array).size()
				var n_mode_labels := labels.filter(func(l): return str(l["kind"]) == "mode").size()
				out.append(TestResult.new("%s at %d, band %d %%: %d labels, none on another or on a zone, every mode named" % [cls, int(w), roundi(band * 100.0), labels.size()],
					hits.is_empty() and n_modes > 0 and n_mode_labels == n_modes, str(hits)))
	return out


## A two-blade prop's blade pass is twice per turn: one line named both ways, not two lines on top of each other (the X8's props).
static func _orders() -> Array:
	var e2 := VibrationMap.excitations(2.0)
	var e3 := VibrationMap.excitations(3.0)
	return [TestResult.new("two blades: three lines, the second 'twice per turn and blade pass'", e2.size() == 3 and str(e2[1]["label"]) == "twice per turn and blade pass" and float(e2[1]["order"]) == 2.0, str(e2)),
		TestResult.new("three blades: four lines, orders 1, 2, 3, 6", e3.map(func(e): return float(e["order"])) == [1.0, 2.0, 3.0, 6.0], str(e3))]


## The tab: on the frame sheet after Tests; one chart; a zone per crossing; labels apart; grey modes listed; works at 1280 and 1024.
static func _tab(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ids: Array = PartSheetTabs.for_category("frame").map(func(t): return t["id"])
	out.append(TestResult.new("the frame sheet has a Vibration tab right after Tests", ids.find("vibration") == ids.find("tests") + 1, str(ids)))
	for cls in ["five_inch", "heavy_lift_x8"]:
		var ds := DesignSpace.new(DesignSession.default_for_class(cls), catalog)
		ds.size = Vector2(1280, 800)
		ds.open_part_sheet("frame", "tests")
		var tab := ds.part_sheet.tab("vibration") as FrameVibrationTab
		out.append(TestResult.new("%s: the Vibration tab computes nothing until shown" % cls, tab == null or tab.computes == 0, ""))
		ds.part_sheet.show_tab("vibration")
		tab = ds.part_sheet.tab("vibration") as FrameVibrationTab
		var texts: Array = tab.shown_texts() if tab != null else []
		var crossings: Array = tab.map.get("crossings", []) if tab != null else []
		out.append(TestResult.new("%s: shown, it works the map out once" % cls, tab != null and tab.computes == 1 and bool(tab.map.get("known", false)), ""))
		var lines := FrameVibrationTab.crossing_lines(tab.map) if tab != null else []
		var listed := 0
		for l in lines:
			for t in texts:
				if str(t).to_lower().begins_with(str(l).to_lower()):
					listed += 1
					break
		out.append(TestResult.new("%s: every crossing line is in the list" % cls, listed == lines.size(), "%d of %d" % [listed, lines.size()]))
		var greys := 0
		var grey_lines := 0
		for md in (tab.map.get("modes", []) if tab != null else []):
			if not bool(md["computed"]):
				greys += 1
		for t in texts:
			if str(t).contains(": not computed, "):
				grey_lines += 1
		out.append(TestResult.new("%s: each grey mode is listed with its reason (%d)" % [cls, greys], greys == grey_lines, "%d vs %d" % [greys, grey_lines]))
		if cls == "heavy_lift_x8":
			var below := false
			for t in texts:
				below = below or str(t).begins_with("Arm bend (24.5 Hz) is below once per turn at hover")
			out.append(TestResult.new("X8: the 24.5 Hz arm bend under hover's once per turn is said in words, not shaded", below and crossings.is_empty(), str(texts)))
		if cls == "five_inch":
			# 45 deg weave fix: the 45-deg bend (173.9 Hz) is 16 % from the twist, so the stock list has no couple line (the wording is checked along the weave).
			var said := false
			for t in texts:
				said = said or str(t).contains("they can couple")
			out.append(TestResult.new("5in: the list has no close-pair line (45-deg bend 173.9 Hz, twist 206.9 Hz)", not said, str(texts)))
			var why := false
			for t in texts:
				why = why or (str(t).contains("support model not sourced, support table covers a/b up to 3; this plate is 3.125") and str(t).begins_with("Top plate ("))
			out.append(TestResult.new("5in: the tab says why the top plate is a range (support table covers a/b up to 3; this plate is past it)", why, str(texts)))
		var bad := ""
		for t in texts:
			if Tpl.leaks_internals(str(t)) or str(t).contains("nan") or str(t).contains("inf "):
				bad += str(t) + " | "
		out.append(TestResult.new("%s: no internal words, NaN or infinity in the tab" % cls, bad == "", bad))
		for w in [1280.0, 1024.0]:
			var sz := Vector2(w - 260.0, FrameVibrationTab.CHART_H)
			var lay := VibrationChart.layout(tab.map, sz)
			var plot: Rect2 = lay["plot"]
			var ok := (lay["zones"] as Array).size() == crossings.size()
			var apart := true
			var prev := INF
			for md in lay["modes"]:
				ok = ok and float(md["y"]) >= plot.position.y - 0.5 and float(md["y"]) <= plot.end.y + 0.5
				apart = apart and float(md["label_y"]) <= prev - VibrationChart.LABEL_GAP + 0.01
				prev = float(md["label_y"])
				ok = ok and float(md["label_y"]) >= plot.position.y + 8.0
			out.append(TestResult.new("%s at %d: one zone per crossing, every mode line inside the plot, labels inside" % [cls, int(w)], ok, str((lay["zones"] as Array).size())))
			out.append(TestResult.new("%s at %d: mode labels do not overlap" % [cls, int(w)], apart, ""))
	# The band is the user's: setting 0 % drops the zones that only the band made.
	var ds5 := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds5.size = Vector2(1280, 800)
	ds5.open_part_sheet("frame", "vibration")
	var t5 := ds5.part_sheet.tab("vibration") as FrameVibrationTab
	var before := (t5.map["crossings"] as Array).size()
	t5.set_band(0.30)
	var wide := (t5.map["crossings"] as Array).size()
	out.append(TestResult.new("5in: a wider band (30 %%) finds at least as many zones (%d -> %d) and says it is the user's setting" % [before, wide],
		wide >= before and t5.computes == 2 and t5.band_note.text.begins_with("Your setting"), t5.band_note.text))
	# The band rides the files: the mission block (project file) and the design file; absent (every older file) is 10 %.
	var mb := ds5.session.mission_block()
	out.append(TestResult.new("5in: the 30 % band is in the session and the mission block written to the project file",
		_near(ds5.session.vibration_band(), 0.30) and _near(float((mb.get("vibration", {}) as Dictionary).get("band", 0.0)), 0.30), str(mb)))
	var again := DesignSession.from_project(TestFrameTestsTab._project_with_mission(mb))
	var ds6 := DesignSpace.new(again, catalog)
	ds6.size = Vector2(1280, 800)
	ds6.open_part_sheet("frame", "vibration")
	var t6 := ds6.part_sheet.tab("vibration") as FrameVibrationTab
	out.append(TestResult.new("reopened from that project, the tab is back at 30 % (box, map and summary)",
		_near(t6.band, 0.30) and _near(float(t6.band_input.value), 30.0) and _near(float(t6.map.get("band", 0.0)), 0.30) and t6.summary_label.text.contains("plus or minus 30 %"),
		"%s %s %s" % [t6.band, t6.band_input.value, t6.summary_label.text]))
	var old_file := DesignSession.from_project(TestFrameTestsTab._project_with_mission({}))
	var bad_file := DesignSession.from_project(TestFrameTestsTab._project_with_mission({"vibration": {"band": "wide"}}))
	out.append(TestResult.new("a project with no band (every older file) opens at 10 %; a garbled one at 10 %; the default is not stored",
		_near(old_file.vibration_band(), 0.10) and _near(bad_file.vibration_band(), 0.10) and not old_file.mission_block().has("vibration"), str(old_file.mission_block())))
	var dd := DesignFile.to_dict(ds5.session, "band test")
	var back: Dictionary = DesignFile.from_dict(JSON.parse_string(JSON.stringify(dd)), catalog)
	var dd_old := dd.duplicate(true)
	dd_old.erase("vibration")
	var back_old: Dictionary = DesignFile.from_dict(dd_old, catalog)
	out.append(TestResult.new("the design file carries the band (30 %) and reloads it; a design file without it opens at 10 %",
		_near(float((dd.get("vibration", {}) as Dictionary).get("band", 0.0)), 0.30) and bool(back.get("ok", false)) and _near((back["session"] as DesignSession).vibration_band(), 0.30)
		and bool(back_old.get("ok", false)) and _near((back_old["session"] as DesignSession).vibration_band(), 0.10),
		"%s | %s" % [str(dd.get("vibration", "none")), str(back.get("reason", ""))]))
	t5.set_band(0.10)
	out.append(TestResult.new("set back to 10 %, the band leaves the mission block", not ds5.session.mission_block().has("vibration"), str(ds5.session.mission_block())))
	return out
