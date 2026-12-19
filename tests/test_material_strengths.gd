class_name TestMaterialStrengths
extends RefCounted
## Sourced material strengths (frame item 2). The failure this guards is a number with no provenance, or a missing number that
## shows as zero or as the pull strength. Each check below was run against a deliberate break (see the mutation list in the commit).

static func run() -> Array:
	var out: Array = []
	var table := FrameMaterials.load_default()
	out.append(TestResult.new("materials load clean with strengths", table.is_valid(), str(table.load_errors)))
	out.append(_every_record_cites(table))
	out.append(_loader_refuses_broken_records())
	out.append(_absent_is_nan_and_not_sourced(table))
	out.append(_no_fallback(table))
	out.append(_known_values(table))
	out.append(_reference_not_stock(table))
	out.append(_card_text(table))
	out.append(_sheet_opens_card())
	return out


static func _raw_records() -> Array:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(FrameMaterials.MATERIALS_PATH))
	var recs: Array = []
	for m in raw["materials"]:
		for r in m.get("strengths", []):
			recs.append([str(m["material_id"]), r])
	return recs


static func _every_record_cites(_table: FrameMaterials) -> TestResult:
	var recs := _raw_records()
	var bad: Array[String] = []
	for pair in recs:
		var problem := FrameMaterials.record_problem(pair[1])
		if problem != "":
			bad.append("%s/%s: %s" % [pair[0], pair[1].get("property", "?"), problem])
	return TestResult.new("%d stored strength records each carry https URL, standard, conditions, source, tier and a positive value" % recs.size(),
		recs.size() >= 10 and bad.is_empty(), "\n".join(bad))


static func _loader_refuses_broken_records() -> TestResult:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(FrameMaterials.MATERIALS_PATH))
	var seen := 0
	var refused := 0
	for key in ["source_url", "standard", "conditions", "tier"]:
		var copy: Dictionary = raw.duplicate(true)
		for m in copy["materials"]:
			if m.has("strengths"):
				(m["strengths"][0] as Dictionary).erase(key)
				break
		var path := "user://material_strengths_probe.json"
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(copy))
		f.close()
		var t := FrameMaterials.load_default(path)
		seen += 1
		if not t.load_errors.is_empty():
			refused += 1
	DirAccess.remove_absolute("user://material_strengths_probe.json")
	return TestResult.new("a record missing its URL, standard, conditions or tier is refused at load", seen == 4 and refused == 4, "%d of %d refused" % [refused, seen])


static func _absent_is_nan_and_not_sourced(table: FrameMaterials) -> TestResult:
	var s := table.strength("carbon_3k_twill_0_90", "compression_strength")
	var tpu := table.strength("tpu_95a", "bending_strength")
	var ok := is_nan(float(s["value"])) and str(s["reason"]) == "not sourced" and is_nan(table.shear_strength_mpa("aluminium_7075")) \
		and is_nan(float(tpu["value"])) and is_nan(table.bearing_strength_mpa("carbon_3k_twill_0_90")) \
		and is_nan(table.strength_value("no_such_material", "bending_strength"))
	return TestResult.new("a property nothing was found for answers NAN and \"not sourced\", never 0", ok, str(s))


static func _no_fallback(table: FrameMaterials) -> TestResult:
	# The pull strength exists for 6061 (310) and for the twill (600); a bending / bearing question must not return it.
	var al := table.bending_strength_mpa("aluminium_6061")
	var twill_45 := table.strength("carbon_3k_twill_0_90", "bending_strength", "45")
	var twill_any := table.strength("carbon_3k_twill_0_90", "bending_strength", "any")
	var ok := is_nan(al) and table.strength_mpa("aluminium_6061") > 0.0 and is_nan(float(twill_45["value"])) and is_nan(float(twill_any["value"]))
	return TestResult.new("no silent fallback: not to the pull strength, not across weave directions", ok, "%s %s" % [al, twill_45])


static func _known_values(table: FrameMaterials) -> TestResult:
	var b := table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_offset")
	var u := table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate")
	var ti := table.strength("titanium_ti6al4v", "compression_strength")
	var ok := is_equal_approx(float(b["value"]), 789.0) and is_equal_approx(float(u["value"]), 949.0) and str(b["tier"]) == "published" \
		and str(b["standard"]).begins_with("ASTM D5961") and str(b["source_url"]).contains("PMC10975377") \
		and is_equal_approx(float(ti["value_high"]), 1080.0) and is_equal_approx(table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90"), 840.5) \
		and is_equal_approx(table.strength_value("pa12_sls", "vicat_c"), 175.0)
	var detail := "%s %s %s %s" % [b["value"], u["value"], ti["value_high"], table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90")]
	return TestResult.new("known values read back with tier, standard and URL (bearing 789 / 949, Ti range, twill bending, PA12 Vicat)", ok, detail)


static func _reference_not_stock(table: FrameMaterials) -> TestResult:
	var ok := not table.frame_stock_ids().has("carbon_aero_prepreg_qi_reference") and table.ids().has("carbon_aero_prepreg_qi_reference") \
		and str(table.get_material("carbon_aero_prepreg_qi_reference")["name"]).contains("Aerospace") \
		and str(table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_offset")["source"]).contains("not drone sheet")
	return TestResult.new("aerospace prepreg is its own labelled material and is never offered as frame stock", ok, "")


static func _card_text(table: FrameMaterials) -> TestResult:
	var problems: Array[String] = []
	for id in table.ids():
		var card := MaterialCard.new(id, table)
		var text := card.shown_text()
		if Tpl.leaks_internals(text):
			problems.append("%s leaks an internal word" % id)
		if not text.contains("Layers splitting") or not text.contains("not predicted"):
			problems.append("%s lacks layers-splitting line" % id)
		if text.contains(" 0 MPa") or text.contains("\n0\n") or text.contains("nan"):
			problems.append("%s shows a zero or nan" % id)
		card.free()
	var tpu := MaterialCard.new("tpu_95a", table)
	var tpu_text := tpu.shown_text()
	var twill := MaterialCard.new("carbon_3k_twill_0_90", table)
	var tw := twill.shown_text()
	var dashes := tpu_text.count("not sourced")
	var ok := problems.is_empty() and dashes >= 8 and tw.contains("840") and tw.contains("along the weave") and tw.contains("Bending strength") \
		and tw.contains("Compression strength")
	tpu.free()
	twill.free()
	return TestResult.new("material card: every material renders, not-sourced rows say so, the twill shows 840 along the weave, no zero/nan/internal words", ok,
		"\n".join(problems) + " dashes=%d" % dashes)


static func _sheet_opens_card() -> TestResult:
	var parts := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), parts)
	var tab := PartSheetTabs.build("frame", "sheet", ds, null)
	var link := tab.find_child("MaterialCardLink", true, false) as Button
	var closed := tab.find_child("MaterialCard", true, false) == null
	if link != null:
		link.pressed.emit()
	var opened := tab.find_child("MaterialCard", true, false) != null
	var had_link := link != null
	tab.free()
	ds.free()
	return TestResult.new("frame Sheet tab: the Material card link opens the card", had_link and closed and opened, "%s %s %s" % [had_link, closed, opened])
