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
	out.append(_ranges_keep_every_record(table))
	out.append(_lowest_wins_in_any_order())
	out.append(_card_ranges_and_tags(table))
	out.append(_fastener_table())
	out.append(_sheet_labels_the_hold())
	out.append(_card_uses_the_page_height())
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
	var s := table.strength("carbon_3k_twill_0_90", "shear_strength")
	var tpu := table.strength("tpu_95a", "compression_strength")
	var pc_all := true
	for p in FrameMaterials.STRENGTH_PROPERTIES:
		pc_all = pc_all and is_nan(table.strength_value("polycarbonate", str(p["property"])))
	var ok := is_nan(float(s["value"])) and str(s["reason"]) == "not sourced" and is_nan(table.strength_value("aluminium_7075", "bending_strength")) \
		and is_nan(float(tpu["value"])) and is_nan(table.bearing_strength_mpa("carbon_3k_twill_0_90")) \
		and is_nan(table.strength_value("no_such_material", "bending_strength")) and pc_all \
		and is_nan(table.strength_value("carbon_3k_twill_0_90", "compression_strength", "45")) and int(s["count"]) == 0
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



static func _ranges_keep_every_record(table: FrameMaterials) -> TestResult:
	var b := table.strength("carbon_3k_twill_0_90", "bending_strength", "0/90")
	var sh := table.strength("aluminium_7075", "shear_strength")
	var tpu := table.strength("tpu_95a", "bending_strength")
	var ok := int(b["count"]) == 2 and is_equal_approx(float(b["value"]), 840.5) and is_equal_approx(float(b["value_high"]), 882.0) \
		and is_equal_approx(table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90"), 840.5) \
		and int(sh["count"]) == 2 and is_equal_approx(float(sh["value"]), 317.2) and is_equal_approx(float(sh["value_high"]), 331.0) \
		and is_equal_approx(table.shear_strength_mpa("aluminium_7075"), 317.2) \
		and is_equal_approx(float(tpu["value"]), 3.8) and is_equal_approx(float(tpu["value_high"]), 4.3) and int(tpu["count"]) == 1 \
		and is_equal_approx(table.compression_strength_mpa("carbon_3k_twill_0_90", "0/90"), 615.0) \
		and is_equal_approx(table.interlaminar_shear_strength_mpa("carbon_3k_twill_0_90"), 69.8) \
		and is_equal_approx(table.strength_value("aluminium_7075", "bearing_strength_ultimate"), 992.8) \
		and is_equal_approx(table.strength_value("tpu_95a", "hdt_0p45_c"), 50.3) and is_equal_approx(table.strength_value("tpu_95a", "vicat_c"), 115.7)
	return TestResult.new("two datasheets for one property are two records: the range, the product count and the lowest as the getter", ok, "%s %s %s" % [b, sh, tpu])


static func _lowest_wins_in_any_order() -> TestResult:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(FrameMaterials.MATERIALS_PATH))
	for m in raw["materials"]:
		if str(m["material_id"]) == "carbon_3k_twill_0_90":
			(m["strengths"] as Array).reverse()
	var path := "user://material_strengths_order_probe.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var t := FrameMaterials.load_default(path)
	DirAccess.remove_absolute(path)
	var ok := t.is_valid() and is_equal_approx(t.bending_strength_mpa("carbon_3k_twill_0_90", "0/90"), 840.5) \
		and is_equal_approx(float(t.strength("carbon_3k_twill_0_90", "bending_strength", "0/90")["value_high"]), 882.0)
	return TestResult.new("the lowest record is chosen whatever order the file lists them in (not the first, not the best looking)", ok, str(t.load_errors))


static func _fact(card: MaterialCard, label_start: String) -> Dictionary:
	for f in card.table.facts():
		if str(f["label"]).begins_with(label_start):
			return f
	return {}


static func _card_ranges_and_tags(table: FrameMaterials) -> TestResult:
	var twill := MaterialCard.new("carbon_3k_twill_0_90", table)
	var prepreg := MaterialCard.new("carbon_aero_prepreg_qi_reference", table)
	var tw_text := twill.shown_text()
	var bend := _fact(twill, "Bending strength")
	var comp := _fact(twill, "Compression strength")
	var bearing := _fact(prepreg, "Bolt-hole bearing, 2%")
	# Case 1: a figure measured on a DIFFERENT product is an estimate, says so beside the tag, and the footnote names the product.
	var other_ok := str(bend["tag"]) == SourceTag.ESTIMATE and bool(bend["inline"]) and tw_text.contains("other product") \
		and tw_text.contains("Rock West") and tw_text.contains("Customised Composites") and str(comp["tag"]) == SourceTag.ESTIMATE
	# Case 2: a figure published for this very product stays "sourced".
	var own_ok := str(bearing["tag"]) == SourceTag.SOURCED and not bool(bearing["inline"]) and not prepreg.shown_text().contains("other product")
	# Ranges: both ends printed, and the count of products.
	var range_ok := tw_text.contains("840.5 to 882") and tw_text.contains("2 different products") and tw_text.contains("uses the lowest")
	var tpu := MaterialCard.new("tpu_95a", table)
	var tpu_ok := tpu.shown_text().contains("3.8 to 4.3")
	var detail := "%s | %s" % [str(bend), str(bearing)]
	twill.free()
	prepreg.free()
	tpu.free()
	return TestResult.new("card: another product's figure is estimate + \"other product\" + the product in the footnote; this product's own stays sourced; ranges show both ends and the count",
		other_ok and own_ok and range_ok and tpu_ok, "%s %s %s %s\n%s" % [other_ok, own_ok, range_ok, tpu_ok, detail])


static func _fastener_table() -> TestResult:
	var f := FastenerLoads.load_default()
	var ok := f.is_valid() and is_equal_approx(f.min_breaking_n("M3", "8.8"), 4020.0) and is_equal_approx(f.min_breaking_n("M4", "12.9"), 10700.0) \
		and is_equal_approx(f.proof_n("M3", "10.9"), 4180.0) and is_equal_approx(f.proof_n("M4", "8.8"), 5100.0) \
		and is_nan(f.min_breaking_n("M2", "8.8")) and is_nan(f.min_breaking_n("M2.5", "12.9")) and is_nan(f.min_breaking_n("M3", "")) \
		and is_nan(f.min_breaking_n("M3", "4.6")) and f.reason("M2", "8.8") == "not sourced" and f.classes_of("M3") == ["8.8", "10.9", "12.9"] \
		and f.tier == "handbook" and f.standard.begins_with("ISO 898-1")
	# Every figure must be the standard's own arithmetic: minimum breaking load = stress area x minimum tensile strength of the class.
	var rm := {"8.8": 800.0, "10.9": 1040.0, "12.9": 1220.0}
	var arith := true
	for th in f.thread_names():
		for c in f.classes_of(str(th)):
			var want := float(f.threads[th]["stress_area_mm2"]) * float(rm[c])
			arith = arith and absf(f.min_breaking_n(str(th), str(c)) - want) / want < 0.01
	return TestResult.new("fastener loads: M3/M4 by class read back, M2/M2.5/unlisted class are NAN (no assumed class), and the figures equal stress area x class strength",
		ok and arith, "%s arith=%s" % [ok, arith])


static func _sheet_labels_the_hold() -> TestResult:
	var parts := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), parts)
	var tab := PartSheetTabs.build("frame", "sheet", ds, null)
	var strip := tab.find_child("FrameStrip", true, false)
	var text := ""
	if strip != null:
		var labels: Array[String] = []
		_labels(strip, labels)
		text = "|".join(labels)
	tab.free()
	ds.free()
	return TestResult.new("the Sheet's arm section is labelled as the section where the arm is held", text.contains("Arm section at the hold") and not text.contains("|Arm section|"), text)


static func _labels(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_labels(c, out)


static func _card_uses_the_page_height() -> TestResult:
	# The card window asks for the room from where it starts to the bottom of the page, never a fixed 300 px: a taller page
	# gives a taller card by exactly the extra, and a start low on the page still gets the floor.
	var at_800 := PartSheetTabs.card_height(800.0, 330.0)
	var at_900 := PartSheetTabs.card_height(900.0, 330.0)
	var low := PartSheetTabs.card_height(800.0, 700.0)
	var ok := is_equal_approx(at_900 - at_800, 100.0) and at_800 > PartSheetTabs.MATERIAL_CARD_H and is_equal_approx(low, PartSheetTabs.MATERIAL_CARD_H)
	# Ending on a row edge: 250 of room with rows ending at 100/200/300 ends at 200, never 250 (half a row); a card that fits ends where it ends.
	var snap_ok := is_equal_approx(PartSheetTabs.snap_height([100.0, 200.0, 300.0], 250.0, 900.0), 200.0) \
		and is_equal_approx(PartSheetTabs.snap_height([100.0, 200.0, 300.0], 500.0, 320.0), 320.0)
	return TestResult.new("the card window height follows the page height (room under its start), with a floor, and ends on a row edge", ok and snap_ok, "%s %s %s" % [at_800, at_900, low])
