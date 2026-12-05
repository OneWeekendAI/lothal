class_name TestArmSection
extends RefCounted
## Tube-arm phase T1: the section model (closed forms by hand), the sourced tube materials, the inspector's arm
## row and provenance, and migration. Every hand number is worked in the comment beside it, independently of the
## code under test.

static func run() -> Array:
	var r: Array = []
	_section_forms(r)
	return r


static func _near(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-30)


static func _section_forms(r: Array) -> void:
	# Round 30 OD x 1.5 wall: ID 27. A = pi/4 (900 - 729) = 134.3 mm2. I = pi/64 (810000 - 531441) = 13674 mm4.
	var rd := ArmSection.round_section(30.0, 1.5)
	r.append(TestResult.new("round tube area by hand (pi/4 (30^2-27^2) mm2)",
		_near(ArmSection.area_m2(rd), PI / 4.0 * 171.0e-6), str(ArmSection.area_m2(rd))))
	r.append(TestResult.new("round tube I by hand (pi/64 (30^4-27^4) mm4)",
		_near(ArmSection.second_moment_m4(rd), PI / 64.0 * 278559.0e-12), str(ArmSection.second_moment_m4(rd))))
	# Rect 30 x 20 x 2 wall: inner 26 x 16. A = 600 - 416 = 184 mm2. I = (30*8000 - 26*4096)/12 = 11125.33 mm4.
	var rc := ArmSection.rect_section(30.0, 20.0, 2.0)
	r.append(TestResult.new("rect tube area and I by hand (184 mm2, 11125.33 mm4)",
		_near(ArmSection.area_m2(rc), 184.0e-6) and _near(ArmSection.second_moment_m4(rc), 11125.333333333334e-12),
		"%s %s" % [ArmSection.area_m2(rc), ArmSection.second_moment_m4(rc)]))
	# Mass: 1520 kg/m3 x 134.3 mm2 x 620 mm = 0.12650 kg.
	var model := ArmSection.uniform(620.0, rd, "x")
	var want := 1520.0 * PI / 4.0 * 171.0e-6 * 0.62
	r.append(TestResult.new("uniform round tube mass = density x area x length",
		_near(ArmSection.mass_kg(model, 1520.0), want), "%s vs %s" % [ArmSection.mass_kg(model, 1520.0), want]))
	# Tapered 30->20 OD, wall 1.5, 600 mm: compared with a 20000-slice midpoint sum of the area (independent of Simpson).
	var tap := {"segments": [ArmSection.segment(600.0, ArmSection.round_section(30.0, 1.5), ArmSection.round_section(20.0, 1.5))]}
	var n := 20000
	var vol := 0.0
	for i in range(n):
		var od := lerpf(30.0, 20.0, (float(i) + 0.5) / float(n))
		var id := od - 3.0
		vol += PI / 4.0 * (od * od - id * id) * 1.0e-6 * 0.6 / float(n)
	r.append(TestResult.new("tapered tube volume matches a fine numeric integral",
		_near(ArmSection.volume_m3(tap), vol, 1.0e-7), "%s vs %s" % [ArmSection.volume_m3(tap), vol]))
	# Stepped: 300 mm of 30x1.5 then 300 mm of 20x1.5: lengths add, mass is the sum of the two uniform tubes.
	var st := {"segments": [ArmSection.segment(300.0, rd), ArmSection.segment(300.0, ArmSection.round_section(20.0, 1.5))]}
	var sum := ArmSection.mass_kg(ArmSection.uniform(300.0, rd), 1500.0) + ArmSection.mass_kg(ArmSection.uniform(300.0, ArmSection.round_section(20.0, 1.5)), 1500.0)
	r.append(TestResult.new("stepped arm: length adds, mass is the sum of its segments",
		_near(ArmSection.length_mm(st), 600.0) and _near(ArmSection.mass_kg(st, 1500.0), sum), str(ArmSection.mass_kg(st, 1500.0))))
	r.append(TestResult.new("section_at follows the step and the taper",
		_near(float(ArmSection.section_at(st, 0.1)["od_mm"]), 30.0) and _near(float(ArmSection.section_at(st, 0.45)["od_mm"]), 20.0)
		and _near(float(ArmSection.section_at(tap, 0.3)["od_mm"]), 25.0), str(ArmSection.section_at(tap, 0.3))))
	# Warnings never block.
	var thick := ArmSection.uniform(300.0, ArmSection.round_section(30.0, 15.0))
	var thin := ArmSection.uniform(300.0, ArmSection.round_section(30.0, 0.2))
	var long_ok := ArmSection.uniform(1500.0, rd)
	r.append(TestResult.new("wall >= OD/2 and wall < 0.3 mm warn, and neither blocks (no problems)",
		ArmSection.warnings(thick).size() == 1 and ArmSection.warnings(thin).size() == 1
		and ArmSection.problems(thick).is_empty() and ArmSection.problems(thin).is_empty(),
		str([ArmSection.warnings(thick), ArmSection.warnings(thin)])))
	r.append(TestResult.new("a 1.5 m tube has no length warning and no problem",
		ArmSection.warnings(long_ok).is_empty() and ArmSection.problems(long_ok).is_empty(), str(ArmSection.warnings(long_ok))))
	r.append(TestResult.new("zero, negative or NaN sizes are problems, not warnings",
		not ArmSection.problems(ArmSection.uniform(300.0, ArmSection.round_section(0.0, 1.5))).is_empty()
		and not ArmSection.problems(ArmSection.uniform(-5.0, rd)).is_empty()
		and not ArmSection.problems(ArmSection.uniform(300.0, ArmSection.round_section(30.0, NAN))).is_empty()
		and not ArmSection.problems({}).is_empty(), ""))
	r.append(TestResult.new("summary words: round tube 30.0 OD x 1.5 wall x 620 mm",
		ArmSection.summary(model) == "round tube 30.0 OD x 1.5 wall x 620 mm", ArmSection.summary(model)))
	r.append(TestResult.new("summary of an unset or broken model is empty, never zeros",
		ArmSection.summary({}) == "" and ArmSection.summary(ArmSection.uniform(300.0, ArmSection.round_section(0.0, 0.0))) == "", ""))
