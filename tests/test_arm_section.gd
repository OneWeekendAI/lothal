class_name TestArmSection
extends RefCounted
## Tube-arm phase T1: the section model (closed forms by hand), the sourced tube materials, the inspector's arm
## row and provenance, and migration. Every hand number is worked in the comment beside it, independently of the
## code under test.

static func run() -> Array:
	var r: Array = []
	_section_forms(r)
	_materials(r)
	_inspector(r)
	_records(r)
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


const TMP := "user://tube_materials_test.json"


static func _row(extra_catalog: Dictionary, with_url: bool) -> Dictionary:
	var cat := {"form": "tube", "tier": "published", "modulus_tier": "engineering"}
	cat.merge(extra_catalog, true)
	var row := {"material_id": "t_x", "name": "T", "specs": {"density_kg_m3": 1500.0, "youngs_modulus_gpa": 100.0}, "catalog": cat, "source": "a datasheet"}
	if with_url:
		row["source_url"] = "https://example.org/datasheet"
	return row


static func _load_rows(rows: Array) -> FrameMaterials:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(JSON.stringify({"materials": rows}))
	f.close()
	return FrameMaterials.load_default(TMP)


static func _materials(r: Array) -> void:
	var table := FrameMaterials.load_default()
	var tubes: Array = []
	for id in table.ids():
		if String(table.get_material(id).get("catalog", {}).get("form", "")) == "tube":
			tubes.append(id)
	var sourced := true
	for id in tubes:
		var row: Dictionary = table.get_material(id)
		sourced = sourced and String(row.get("source_url", "")).begins_with("https://") \
			and String(row["catalog"].get("tier", "")) in ["published", "estimated"]
	r.append(TestResult.new("the table has sourced tube rows (carbon roll-wrapped and pultruded, 6061, 7075), each with an https source_url and a tier",
		table.is_valid() and tubes.size() == 4 and sourced, str(tubes)))
	# A tube row with no source_url is refused by the loader (unsourced material fails the schema).
	var bad := _load_rows([_row({}, false)])
	r.append(TestResult.new("an unsourced tube row fails the schema",
		bad.get_material("t_x").is_empty() and not bad.load_errors.is_empty(), str(bad.load_errors)))
	var bad_tier := _load_rows([_row({"tier": "guessed"}, true)])
	r.append(TestResult.new("a tube row with a tier that is neither published nor estimated fails the schema",
		bad_tier.get_material("t_x").is_empty(), str(bad_tier.load_errors)))
	var good := _load_rows([_row({}, true)])
	r.append(TestResult.new("a sourced tube row loads", not good.get_material("t_x").is_empty() and good.load_errors.is_empty(), str(good.load_errors)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	# Values as read from the pages (re-checked 2026-12-05).
	r.append(TestResult.new("tube numbers equal what the pages state (TAP 1500/134/1650, 6061 2700/69/290, 7075 2810/71.7/510, ACP 1520/117.2/1896)",
		table.density("carbon_pultruded_tube") == 1500.0 and table.modulus_gpa("carbon_pultruded_tube") == 134.0 and table.strength_mpa("carbon_pultruded_tube") == 1650.0
		and table.density("aluminium_6061_t6_tube") == 2700.0 and table.modulus_gpa("aluminium_6061_t6_tube") == 69.0 and table.strength_mpa("aluminium_6061_t6_tube") == 290.0
		and table.density("aluminium_7075_t6_tube") == 2810.0 and table.modulus_gpa("aluminium_7075_t6_tube") == 71.7 and table.strength_mpa("aluminium_7075_t6_tube") == 510.0
		and table.density("carbon_roll_wrapped_uni_tube") == 1520.0 and table.modulus_gpa("carbon_roll_wrapped_uni_tube") == 117.2 and table.strength_mpa("carbon_roll_wrapped_uni_tube") == 1896.0, ""))
	# The plate-frame stock picker must not offer a tube.
	var stock := table.frame_stock_ids()
	var leaked := false
	for id in tubes:
		leaked = leaked or (id in stock)
	r.append(TestResult.new("the plate-frame material list offers no tube row, and still offers the sheets",
		not leaked and "carbon_3k_twill_0_90" in stock, str(stock)))
	# Resolving: a table row carries its tier; a custom material is yours; an unknown id is not borrowed from anywhere.
	var arm := ArmSection.uniform(620.0, ArmSection.round_section(30.0, 1.5), "carbon_pultruded_tube")
	var m := ArmSection.resolve_material(arm, table)
	r.append(TestResult.new("a table material resolves with its published tier and the arm mass follows its density",
		bool(m["ok"]) and m["provenance"] == "published" and _near(ArmSection.mass_kg(arm, float(m["density_kg_m3"])), 1500.0 * PI / 4.0 * 171.0e-6 * 0.62), str(m)))
	var own := {"segments": arm["segments"], "material_custom": ArmSection.custom_material("my wrap", 1400.0, 80.0)}
	var mo := ArmSection.resolve_material(own, table)
	r.append(TestResult.new("a custom material is always available and labelled yours",
		bool(mo["ok"]) and mo["provenance"] == "yours" and mo["name"] == "my wrap" and mo["density_kg_m3"] == 1400.0, str(mo)))
	var unk := ArmSection.resolve_material({"segments": arm["segments"], "material_id": "carbon_3k_twill_9000"}, table)
	r.append(TestResult.new("an unknown material id is not ok and borrows no sheet modulus",
		not bool(unk["ok"]) and unk["youngs_modulus_gpa"] == 0.0 and unk["provenance"] == "unknown", str(unk)))


const GOLDEN_ARGS := [{"name": "Golden", "arm_count": 4},
	{"name": "Gold6", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 5.1, "mass_g": 140.0},
	{"name": "Gold8", "arm_count": 8, "base_class": "heavy_lift_x8", "arm_mm": 700.0}]


static func _rows_text(rows: Array) -> String:
	var parts: Array[String] = []
	for row in rows:
		parts.append("%s: %s" % [row[0], row[1]])
	return "\n".join(parts)


static func _inspector(r: Array) -> void:
	var plain := CustomClasses.frame_record(CustomClasses.spec_from({"name": "Bare", "arm_count": 4}), "bare")
	var text := _rows_text(PartFacts.arm_rows(plain))
	r.append(TestResult.new("a frame with no arm dimensions says \"Arm section: not set\", never \"0 x 0.0 mm\"",
		text == "Arm section: not set" and not text.contains("0 x 0.0"), text))
	var half := {"specs": {"arm_thickness_mm": 4.0}}
	var half_text := _rows_text(PartFacts.arm_rows(half))
	r.append(TestResult.new("a frame with only a thickness never prints a zero width",
		half_text == "Arm: 4.0 mm thick (the catalogue's; width not set)", half_text))
	var plate := {"specs": {"arm_width_mm": 12.0, "arm_thickness_mm": 4.0}}
	r.append(TestResult.new("a plate arm with both dimensions reads as it always did",
		_rows_text(PartFacts.arm_rows(plate)) == "Arm: 12 x 4.0 mm (width x thickness, the catalogue's; the drawing may differ)", _rows_text(PartFacts.arm_rows(plate))))
	var tube := CustomClasses.frame_record(CustomClasses.spec_from({"name": "Tubey", "arm_count": 4, "arm_section":
		ArmSection.uniform(620.0, ArmSection.round_section(30.0, 1.5), "carbon_pultruded_tube")}), "tubey")
	var ttext := _rows_text(PartFacts.arm_rows(tube))
	r.append(TestResult.new("a tube arm reads Arm: round tube 30.0 OD x 1.5 wall x 620 mm, <material>",
		ttext == "Arm: round tube 30.0 OD x 1.5 wall x 620 mm, Carbon tube, pultruded", ttext))
	# Confidence from provenance: a typed class mass is yours, a derived one is derived, never "published".
	var yours := CustomClasses.frame_record(CustomClasses.spec_from({"name": "Mine", "mass_g": 140.0}), "mine")
	var derived := CustomClasses.frame_record(CustomClasses.spec_from({"name": "Calc"}), "calc")
	r.append(TestResult.new("a user-entered class frame mass reads yours and a derived one reads derived, not published",
		PartFacts.frame_provenance(yours) == "yours" and PartFacts.frame_provenance(derived) == "derived"
		and PartFacts.part_confidence(yours).begins_with("yours") and PartFacts.part_confidence(derived).begins_with("derived"),
		"%s / %s" % [PartFacts.part_confidence(yours), PartFacts.part_confidence(derived)]))
	# The shipped catalog frames keep reading as before.
	var cat := PartsCatalog.load_default()
	var any_published := false
	var all_known := true
	for f in cat.list_category("frame"):
		var p := PartFacts.part_confidence(f)
		all_known = all_known and p == PartFacts.confidence(String(f.get("source", "")))
		any_published = any_published or p == "published"
	r.append(TestResult.new("catalog frames read the same confidence as before (published stays published)", all_known and any_published, ""))
	# Migration, no rewrite: a record from before the provenance field.
	var old_yours := yours.duplicate(true)
	old_yours.erase("provenance")
	var old_derived := derived.duplicate(true)
	old_derived.erase("provenance")
	r.append(TestResult.new("a frame saved before the provenance field migrates: typed mass -> yours, derived -> derived",
		PartFacts.frame_provenance(old_yours) == "yours" and PartFacts.frame_provenance(old_derived) == "derived",
		"%s / %s" % [PartFacts.frame_provenance(old_yours), PartFacts.frame_provenance(old_derived)]))
	# The field wins over the prose: a record that says typical is typical whatever its source line reads.
	var told := yours.duplicate(true)
	told["provenance"] = "typical"
	r.append(TestResult.new("an explicit provenance field is what the inspector reads, not a guess from the source text",
		PartFacts.frame_provenance(told) == "typical" and PartFacts.part_confidence(told).begins_with("typical")
		and yours["provenance"] == "yours", PartFacts.frame_provenance(told)))
	var legacy := {"part_id": "custom_old", "name": "Old", "mass_basis": "user", "mass_g": 99.0}
	var fresh := {"mass_basis": "yours"}
	var derived_rec := {"mass_basis": "derived"}
	r.append(TestResult.new("a class record with the old mass_basis \"user\" reads as yours; yours and derived stay themselves",
		CustomClasses.basis_of(legacy) == "yours" and CustomClasses.basis_of(fresh) == "yours" and CustomClasses.basis_of(derived_rec) == "derived", ""))
	var kept := CustomClasses.spec_from({"name": "Old"}, legacy)
	r.append(TestResult.new("editing a legacy class keeps its typed mass (user -> yours is not a reset)",
		is_equal_approx(float(kept["user_mass_g"]), 99.0), str(kept["user_mass_g"])))


static func _records(r: Array) -> void:
	# Plate default is bit-identical: a class with no arm model writes exactly what it wrote before, no arm_model key.
	var golden: Array[String] = []
	var f := FileAccess.open("res://tests/fixtures/plate_class_golden.jsonl", FileAccess.READ)
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line != "":
			golden.append(line)
	var ok := golden.size() == GOLDEN_ARGS.size()
	var detail := ""
	for i in range(mini(golden.size(), GOLDEN_ARGS.size())):
		var rec := CustomClasses.frame_record(CustomClasses.spec_from(GOLDEN_ARGS[i]), "g")
		var now := JSON.stringify(JSON.parse_string(JSON.stringify({"catalog": rec["catalog"], "mass_g": rec["mass_g"], "source": rec["source"], "specs": rec["specs"]})))
		var want := JSON.stringify(JSON.parse_string(golden[i]))
		if now != want or rec.has("arm_model") or CustomClasses.class_record(CustomClasses.spec_from(GOLDEN_ARGS[i]), "c", "g").has("arm_model"):
			ok = false
			detail += "case %d differs; " % i
	r.append(TestResult.new("plate default: three classes write byte-identical frame data to the pre-tube golden, with no arm_model key", ok, detail))
	# A tube class: the frame mass is built from the derived tube, by hand.
	# 4 arms, 620 mm, 30x1.5 pultruded (1500): tube = 1.5 g/cm3 x 1.343 cm2 x 62 cm = 124.9 g; joint 148; 4 mounts x 100;
	# plates = 2 x 1.54 x 0.6 cm x pi x (0.22 x 62 cm)^2.
	var spec := CustomClasses.spec_from({"name": "Tubey", "arm_count": 4, "arm_section":
		ArmSection.uniform(620.0, ArmSection.round_section(30.0, 1.5), "carbon_pultruded_tube")})
	var tube_g := 1500.0 * PI / 4.0 * 171.0e-6 * 0.62 * 1000.0
	var plates := 2.0 * 1.54 * 0.6 * PI * pow(0.22 * 62.0, 2.0)
	var want_mass := snappedf(4.0 * (tube_g + 148.0) + 4.0 * 100.0 + plates, 0.1)
	var made := CustomClasses.mass_of(spec)
	r.append(TestResult.new("a class with a tube section derives its mass from the section and the material density",
		is_equal_approx(float(made["mass_g"]), want_mass) and made["basis"] == "derived" and "THE ARM TUBE IS YOUR SECTION" in String(made["note"]),
		"%s vs %s" % [made["mass_g"], want_mass]))
	r.append(TestResult.new("the section's length becomes the arm length unless arm_mm is given", is_equal_approx(float(spec["arm_mm"]), 620.0), str(spec["arm_mm"])))
	var rec2 := CustomClasses.class_record(spec, "c", "f")
	var again := CustomClasses.spec_from({}, rec2)
	r.append(TestResult.new("the arm model survives save and reopen (class record -> spec_from)",
		JSON.stringify(again["arm_model"]) == JSON.stringify(spec["arm_model"]), JSON.stringify(again["arm_model"]).left(80)))
	var bad := CustomClasses.spec_from({"name": "Bad", "arm_section": ArmSection.uniform(620.0, ArmSection.round_section(30.0, 1.5), "no_such_tube")})
	var bad2 := CustomClasses.spec_from({"name": "Bad2", "arm_section": ArmSection.uniform(620.0, ArmSection.round_section(0.0, 1.5), "carbon_pultruded_tube")})
	r.append(TestResult.new("an unknown material or an unevaluable section is refused by spec_problems",
		not CustomClasses.spec_problems(bad).is_empty() and not CustomClasses.spec_problems(bad2).is_empty() and CustomClasses.spec_problems(spec).is_empty(),
		str([CustomClasses.spec_problems(bad), CustomClasses.spec_problems(bad2)])))
	# A warning (wall >= OD/2) never blocks saving.
	var solid := CustomClasses.spec_from({"name": "Solid", "arm_section": ArmSection.uniform(300.0, ArmSection.round_section(30.0, 15.0), "carbon_pultruded_tube")})
	r.append(TestResult.new("a warned section still saves (warnings never block)", CustomClasses.spec_problems(solid).is_empty(), ""))

	# Through the real files: the frame and class records are written, read back and still carry the model.
	var path := "user://tube_roundtrip.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var fr := CustomClasses.frame_record(spec, "custom_tubey_frame")
	var frames := CustomFrames.load_from(path)
	var prob_f := frames.put_record(fr, "")
	var saved := frames.save(path)
	var back := CustomFrames.load_from(path).get_record("custom_tubey_frame")
	r.append(TestResult.new("a tube frame record saved to the parts file reads back with its arm model and provenance",
		saved and not back.is_empty() and JSON.stringify(back.get("arm_model", {})) == JSON.stringify(spec["arm_model"]) and back.get("provenance", "") == "derived",
		"%s %s" % [prob_f, JSON.stringify(back).left(120)]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
