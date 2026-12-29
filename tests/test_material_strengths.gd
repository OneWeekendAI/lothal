class_name TestMaterialStrengths
extends RefCounted
## Sourced material strengths (frame item 2). The failure this guards is a number with no provenance, or a missing number that
## shows as zero or as the pull strength. Each check below was run against a deliberate break (see the mutation list in the commit).

static func run(tree: SceneTree = null) -> Array:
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
	out.append(_card_shows_45(table))
	out.append(_sheet_opens_card())
	if tree != null:
		out.append(await _card_settles_in_tree(tree))
	out.append(_ranges_keep_every_record(table))
	out.append(_lowest_wins_in_any_order())
	out.append(_card_ranges_and_tags(table))
	out.append(_fastener_table())
	out.append(_sheet_labels_the_hold())
	out.append(_card_uses_the_page_height())
	out.append(_stored_figures_match_the_documents())
	out.append(_fastener_figures_match_the_documents())
	out.append(_prepreg_bearing_by_joint())
	out.append(_nasa_bearing_by_joint())
	out.append(_bearing_loader_rules())
	out.append(_veneer_direction_not_stated())
	out.append(_tube_frame_card_has_two_headings())
	out.append(_moulded_whoop_card())
	out.append(_hybrid_card_names_the_nylon())
	out.append(_old_figures_say_no_page())
	out.append(_range_row_is_in_the_value_column())
	out.append(_new_records_complete())
	out.append(_every_material_has_every_row())
	out.append(_reread_new_values())
	out.append(_not_sourced_notes_are_real())
	out.append(_card_rows_never_deny_or_invent_a_source())
	out.append(_tpu_pulling_row_reads_the_sheet())
	out.append(_pa12_pulling_row_is_plain_about_no_page())
	out.append(_unknown_only_filter_fails())
	out.append(_shear_conditions_not_swapped())
	out.append(_hot_wet_shear_row_on_the_card())
	out.append(_printed_and_moulded_cite_page_2())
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
		pc_all = pc_all and is_nan(table.strength_value("steel_fastener", str(p["property"])))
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
	# With no joint given the lowest tested condition answers: the paper's w/D 3, e/D 3 figures.
	var b := table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_offset")
	var u := table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate")
	var ti := table.strength("titanium_ti6al4v", "compression_strength")
	var ok := is_equal_approx(float(b["value"]), 548.0) and is_equal_approx(float(u["value"]), 664.0) and str(b["tier"]) == "published" \
		and str(b["standard"]).begins_with("ASTM D5961") and str(b["source_url"]).contains("PMC10975377") \
		and is_equal_approx(float(ti["value"]), 848.0) and is_equal_approx(float(ti["value_high"]), 1080.0) \
		and is_equal_approx(table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90"), 840.5) \
		and is_equal_approx(table.strength_value("pa12_sls", "vicat_c"), 175.0)
	var detail := "%s %s %s %s" % [b["value"], u["value"], ti["value_high"], table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90")]
	return TestResult.new("known values read back with tier, standard and URL (bearing lowest 548 / 664, Ti range, twill bending, PA12 Vicat)", ok, detail)


static func _reference_not_stock(table: FrameMaterials) -> TestResult:
	var ok := not table.frame_stock_ids().has("carbon_aero_prepreg_qi_reference") and table.ids().has("carbon_aero_prepreg_qi_reference") \
		and str(table.get_material("carbon_aero_prepreg_qi_reference")["name"]).contains("Aerospace") \
		and str(table.strength("carbon_aero_prepreg_qi_reference", "bearing_strength_offset")["source"]).contains("not drone sheet")
	return TestResult.new("aerospace prepreg is its own labelled material and is never offered as frame stock", ok, "")


## A shown "nan" as its own word (any case); 45 deg weave fix: a bare substring test matched the "nan" inside "St Venant".
static func _shows_nan(text: String) -> bool:
	var re := RegEx.new()
	re.compile("(?i)\\bnan\\b")
	return re.search(text) != null


static func _card_text(table: FrameMaterials) -> TestResult:
	var problems: Array[String] = []
	for id in table.ids():
		var card := MaterialCard.new(id, table)
		var text := card.shown_text()
		if Tpl.leaks_internals(text):
			problems.append("%s leaks an internal word" % id)
		if not text.contains("Layers splitting") or not text.contains("not predicted"):
			problems.append("%s lacks layers-splitting line" % id)
		if text.contains(" 0 MPa") or text.contains("\n0\n") or _shows_nan(text):
			problems.append("%s shows a zero or nan" % id)
		card.free()
	var tpu := MaterialCard.new("tpu_95a", table)
	var tpu_text := tpu.shown_text()
	var twill := MaterialCard.new("carbon_3k_twill_0_90", table)
	var tw := twill.shown_text()
	var dashes := tpu_text.count("not sourced")
	var ok := problems.is_empty() and dashes == 5 and tw.contains("840") and tw.contains("along the weave") and tw.contains("Bending strength") \
		and tw.contains("Compression strength")
	tpu.free()
	twill.free()
	return TestResult.new("material card: every material renders, not-sourced rows say so, the twill shows 840 along the weave, no zero/nan/internal words", ok,
		"\n".join(problems) + " dashes=%d" % dashes)


# 45 deg weave fix: the twill's 45-deg figures (NCAMP NCP-RP-2008-003 Rev D p35: the 5 % strain ultimate 2 x 9.99 ksi = 137.758 MPa that the
# margins use, and the 0.2 % offset first damage 2 x 5.65 ksi = 77.911 MPa) are on the card, under the across-the-weave heading, with the page.
static func _card_shows_45(table: FrameMaterials) -> TestResult:
	var twill := MaterialCard.new("carbon_3k_twill_0_90", table)
	var tw := twill.shown_text()
	twill.free()
	var at := tw.find("Across the weave (45°)")
	var after := tw.substr(at) if at >= 0 else ""
	var ok := at >= 0 and after.contains("137.8") and after.contains("77.9") and after.contains("first damage") and after.contains("page 35")
	return TestResult.new("material card: the twill shows its 45-deg figures (137.8 MPa ultimate, 77.9 MPa first damage) with NCAMP page 35", ok,
		after.substr(0, 600).replace("\n", " | "))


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
	var b := table.strength("carbon_3k_twill_0_90", "bending_strength", "not stated")
	var sh := table.strength("aluminium_7075", "shear_strength")
	var tpu := table.strength("tpu_95a", "bending_strength")
	# The two twill bending figures are two directions now (one stated 0/90, one not stated), so each is its own single record.
	var ok := int(b["count"]) == 1 and is_equal_approx(float(b["value"]), 882.0) \
		and is_equal_approx(table.bending_strength_mpa("carbon_3k_twill_0_90", "0/90"), 840.5) \
		and int(sh["count"]) == 2 and is_equal_approx(float(sh["value"]), 317.2) and is_equal_approx(float(sh["value_high"]), 331.0) \
		and is_equal_approx(table.shear_strength_mpa("aluminium_7075"), 317.2) \
		and is_equal_approx(float(tpu["value"]), 3.8) and is_equal_approx(float(tpu["value_high"]), 4.3) and int(tpu["count"]) == 1 \
		and is_equal_approx(table.compression_strength_mpa("carbon_3k_twill_0_90", "not stated"), 615.0) \
		and is_equal_approx(table.compression_strength_mpa("carbon_3k_twill_0_90", "0/90"), 554.0) \
		and is_equal_approx(table.interlaminar_shear_strength_mpa("carbon_3k_twill_0_90"), 69.8) \
		and is_equal_approx(table.strength_value("aluminium_7075", "bearing_strength_ultimate"), 786.0) \
		and is_equal_approx(table.strength_value("tpu_95a", "hdt_0p45_c"), 50.3) and is_equal_approx(table.strength_value("tpu_95a", "vicat_c"), 115.7)
	return TestResult.new("two datasheets for one property are two records: the range, the product count and the lowest as the getter", ok, "%s %s %s" % [b, sh, tpu])


static func _lowest_wins_in_any_order() -> TestResult:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(FrameMaterials.MATERIALS_PATH))
	for m in raw["materials"]:
		if str(m["material_id"]) == "aluminium_7075":
			(m["strengths"] as Array).reverse()
	var path := "user://material_strengths_order_probe.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var t := FrameMaterials.load_default(path)
	DirAccess.remove_absolute(path)
	var ok := t.is_valid() and is_equal_approx(t.shear_strength_mpa("aluminium_7075"), 317.2) \
		and is_equal_approx(float(t.strength("aluminium_7075", "shear_strength")["value_high"]), 331.0) \
		and is_equal_approx(t.bearing_strength_mpa("aluminium_7075", true, 1.5), 786.0)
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
	var bearing := _fact(prepreg, "Bolt-hole bearing, 2% offset, w/D 6, e/D 3")
	# Case 1: a figure measured on a DIFFERENT product is an estimate, says so beside the tag, and the footnote names the product.
	var other_ok := str(bend["tag"]) == SourceTag.ESTIMATE and bool(bend["inline"]) and tw_text.contains("other product") \
		and tw_text.contains("Rock West") and tw_text.contains("Customised Composites") and str(comp["tag"]) == SourceTag.ESTIMATE
	# Case 2: a figure published for this very product stays "sourced".
	var own_ok := str(bearing["tag"]) == SourceTag.SOURCED and not bool(bearing["inline"]) and not prepreg.shown_text().contains("other product")
	# Ranges: both ends printed, and the count of products.
	# A range of several products still shows both ends and the count (7075 shear: two datasheets).
	var al := MaterialCard.new("aluminium_7075", table)
	var al_text := al.shown_text()
	var range_ok := al_text.contains("317.2 to 331") and al_text.contains("2 different products") and al_text.contains("uses the lowest")
	al.free()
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


## ---------------------------------------------------------------------------------------------------------------------------------
## Figures pinned from the documents themselves (typed here from the opened pages, not read back from the JSON under test).
const U_ROCKWEST := "https://www.rockwestcomposites.com/plate-ht025-base.html"
const U_VENEER := "https://customisedcomposites.squarespace.com/s/Technical-data-sheet-Veneer.pdf"
const U_FORMLABS := "https://formlabs-media.formlabs.com/datasheets/2001447-TDS-ENUS-0.pdf"
const U_ULTIMAKER := "https://um-support-files.ultimaker.com/materials/2.85mm/tds/TPU-95A/TDS-TPU95A-V2.01-250915.pdf"
const U_AZOM_6061 := "https://www.azom.com/article.aspx?ArticleID=6636"
const U_NASA := "https://ntrs.nasa.gov/api/citations/19720022809/downloads/19720022809.pdf"
const U_QUICKPARTS := "https://quickparts.com/wp-content/uploads/2024/05/Aluminum-7075.pdf"
const U_AZOM_TI := "https://www.azom.com/properties.aspx?ArticleID=1547"
const U_PMC := "https://pmc.ncbi.nlm.nih.gov/articles/PMC10975377/"
## [material, property, direction, value, value_high, tier, url, e/D (-1 = none), w/D (-1 = none)]. NASA ksi x 6.894757; the paper's
## Tables 2 and 3 (offset / ultimate, MPa): w/D 3 e/D 3 548/664; w/D 4 e/D 3 730/859; w/D 6 e/D 3 789/949; w/D 6 e/D 1.5 668/721; w/D 6 e/D 2 774/901.
const PINNED := [
	["carbon_3k_twill_0_90", "compression_strength", "0/90", 588.3, 685.5, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "compression_strength", "0/90", 554.0, 611.4, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "shear_strength_5pct_strain", "0/90", 68.9, 74.3, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	# RTD 0.2 % offset: minimum 5.65 ksi x 6.894757 = 38.955 MPa, mean 6.12 ksi = 42.196 MPa (the figure the app uses). ETW2 (hot, wet): minimum 2.98 ksi = 20.546, mean 3.25 ksi = 22.408.
	["carbon_3k_twill_0_90", "shear_strength", "0/90", 38.955, 42.196, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	# Item 22, NCAMP NCP-RP-2008-003 Rev D p35, [+45/-45]2s D3518 coupon, pulled stress = 2 x tau12, RTD: F12s5%strain min 9.99 / mean 10.77 ksi
	# x 2 x 6.894757 = 137.757 / 148.513 MPa (the 45-deg ultimate; 45 deg weave fix: the file had 148.517, corrected to 148.513 = 10.77 ksi mean, NCAMP p35, x 2 x 6.894757); F12s0.2% min 5.65 / mean 6.12 ksi x 2 = 77.911 / 84.392 MPa (first damage).
	["carbon_3k_twill_0_90", "tensile_strength", "45", 137.757, 148.513, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "tensile_first_damage", "45", 77.911, 84.392, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "shear_strength_hot_wet", "0/90", 20.546, 22.408, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "shear_strength_5pct_strain", "0/90", 39.1, 39.1, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "interlaminar_shear_strength", "0/90", 68.7, 70.9, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "compression_strength", "0/90", 883.0, 883.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "interlaminar_shear_strength", "0/90", 84.0, 84.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "glass_transition_c", "any", 121.1, 121.1, "handbook", "https://dragonplate.com/quasi-isotropic-carbon-fiber-twill_uni-sheet-1_8-x-12-x-24", -1.0, -1.0],
	# 45 deg weave fix: NCAMP p35 row G12s, min 0.53 / mean 0.56 Msi x 6.894757 = 3.654 / 3.861 GPa; the record had no pin.
	["carbon_3k_twill_0_90", "shear_modulus", "0/90", 3.654, 3.861, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_quasi_isotropic", "compression_strength", "any", 455.6, 510.6, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_quasi_isotropic", "interlaminar_shear_strength", "any", 65.7, 68.9, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", -1.0, -1.0],
	["carbon_quasi_isotropic", "bearing_strength_offset", "any", 547.0, 547.0, "handbook", "https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf", 3.0, 6.0],
	["polycarbonate", "hdt_1p8_c", "any", 124.0, 124.0, "handbook", "https://www.uqgoptics.com/wp-content/uploads/2019/11/Makrolon_2407.pdf", -1.0, -1.0],
	["polycarbonate", "hdt_0p45_c", "any", 136.0, 136.0, "handbook", "https://www.uqgoptics.com/wp-content/uploads/2019/11/Makrolon_2407.pdf", -1.0, -1.0],
	["polycarbonate", "glass_transition_c", "any", 143.0, 143.0, "handbook", "https://www.uqgoptics.com/wp-content/uploads/2019/11/Makrolon_2407.pdf", -1.0, -1.0],
	["polycarbonate", "vicat_c", "any", 143.0, 145.0, "handbook", "https://www.uqgoptics.com/wp-content/uploads/2019/11/Makrolon_2407.pdf", -1.0, -1.0],
	["polycarbonate", "bending_strength", "any", 98.0, 98.0, "handbook", "https://www.uqgoptics.com/wp-content/uploads/2019/11/Makrolon_2407.pdf", -1.0, -1.0],
	["glass_filled_nylon", "hdt_1p8_c", "any", 210.0, 210.0, "handbook", "https://download.basf.com/p1/8a8081c57fd4b609017fd640cfa907fa/en/ULTRAMID%25C2%25AE_B3EG6", -1.0, -1.0],
	["glass_filled_nylon", "hdt_0p45_c", "any", 220.0, 220.0, "handbook", "https://download.basf.com/p1/8a8081c57fd4b609017fd640cfa907fa/en/ULTRAMID%25C2%25AE_B3EG6", -1.0, -1.0],
	["glass_filled_nylon", "bending_strength", "any", 180.0, 270.0, "handbook", "https://download.basf.com/p1/8a8081c57fd4b609017fd640cfa907fa/en/ULTRAMID%25C2%25AE_B3EG6", -1.0, -1.0],
	# Item 19, typed from the Bambu Lab V2.0 data sheets (page 2) and BASF B3EG6 (page 2), opened 2026-12-25.
	["pla_bambu_basic", "tensile_strength", "X-Y", 39.0, 39.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPLA%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["pla_bambu_basic", "tensile_strength", "Z", 35.0, 35.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPLA%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["pla_bambu_basic", "bending_strength", "X-Y", 76.0, 76.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPLA%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["pla_bambu_basic", "bending_strength", "Z", 68.0, 68.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPLA%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["petg_bambu_basic", "tensile_strength", "X-Y", 48.0, 48.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPETG%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["petg_bambu_basic", "tensile_strength", "Z", 39.0, 39.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPETG%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["petg_bambu_basic", "bending_strength", "X-Y", 81.0, 81.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPETG%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["petg_bambu_basic", "bending_strength", "Z", 64.0, 64.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPETG%5FBasic%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["paht_cf_bambu", "tensile_strength", "X-Y", 88.0, 88.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPAHT-CF%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["paht_cf_bambu", "tensile_strength", "Z", 64.0, 64.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPAHT-CF%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["paht_cf_bambu", "bending_strength", "X-Y", 140.0, 140.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPAHT-CF%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["paht_cf_bambu", "bending_strength", "Z", 68.0, 68.0, "handbook", "https://cdn.shopify.com/s/files/1/0380/5149/files/Bambu%5FPAHT-CF%5FTechnical%5FData%5FSheet.pdf", -1.0, -1.0],
	["glass_filled_nylon", "tensile_strength", "any", 115.0, 185.0, "handbook", "https://download.basf.com/p1/8a8081c57fd4b609017fd640cfa907fa/en/ULTRAMID%25C2%25AE_B3EG6", -1.0, -1.0],
	["carbon_filled_nylon", "hdt_1p8_c", "any", 173.0, 173.0, "handbook", "https://fiberon.polymaker.com/wp-content/uploads/TDS_FIBERON-PA6-CF20_V1.1_EN.pdf", -1.0, -1.0],
	["carbon_filled_nylon", "hdt_0p45_c", "any", 215.0, 215.0, "handbook", "https://fiberon.polymaker.com/wp-content/uploads/TDS_FIBERON-PA6-CF20_V1.1_EN.pdf", -1.0, -1.0],
	["carbon_filled_nylon", "glass_transition_c", "any", 74.2, 74.2, "handbook", "https://fiberon.polymaker.com/wp-content/uploads/TDS_FIBERON-PA6-CF20_V1.1_EN.pdf", -1.0, -1.0],
	["carbon_filled_nylon", "vicat_c", "any", 219.2, 219.2, "handbook", "https://fiberon.polymaker.com/wp-content/uploads/TDS_FIBERON-PA6-CF20_V1.1_EN.pdf", -1.0, -1.0],
	["carbon_filled_nylon", "bending_strength", "any", 29.2, 161.0, "handbook", "https://fiberon.polymaker.com/wp-content/uploads/TDS_FIBERON-PA6-CF20_V1.1_EN.pdf", -1.0, -1.0],
	["carbon_roll_wrapped_uni_tube", "compression_strength", "along fibres", 1531.0, 1531.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_roll_wrapped_uni_tube", "shear_strength", "along fibres", 114.0, 114.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_roll_wrapped_uni_tube", "interlaminar_shear_strength", "along fibres", 128.0, 128.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_roll_wrapped_uni_tube", "tensile_strength", "across fibres", 81.0, 81.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_roll_wrapped_uni_tube", "glass_transition_c", "any", 200.0, 200.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_pultruded_tube", "compression_strength", "along fibres", 1531.0, 1531.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_pultruded_tube", "shear_strength", "along fibres", 114.0, 114.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_pultruded_tube", "interlaminar_shear_strength", "along fibres", 128.0, 128.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_pultruded_tube", "tensile_strength", "across fibres", 81.0, 81.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_pultruded_tube", "glass_transition_c", "any", 200.0, 200.0, "handbook", "https://energy.ornl.gov/CFCrush/materials/uou/8552_eu.pdf", -1.0, -1.0],
	["carbon_3k_twill_0_90", "bending_strength", "0/90", 840.5, 840.5, "handbook", U_ROCKWEST, -1.0, -1.0],
	["carbon_3k_twill_0_90", "glass_transition_c", "any", 205.6, 205.6, "handbook", U_ROCKWEST, -1.0, -1.0],
	["carbon_3k_twill_0_90", "bending_strength", "not stated", 882.0, 882.0, "handbook", U_VENEER, -1.0, -1.0],
	["carbon_3k_twill_0_90", "compression_strength", "not stated", 615.0, 615.0, "handbook", U_VENEER, -1.0, -1.0],
	["carbon_3k_twill_0_90", "interlaminar_shear_strength", "any", 69.8, 69.8, "handbook", U_VENEER, -1.0, -1.0],
	["pa12_sls", "bending_strength", "any", 66.0, 66.0, "handbook", U_FORMLABS, -1.0, -1.0],
	["pa12_sls", "hdt_1p8_c", "any", 87.0, 87.0, "handbook", U_FORMLABS, -1.0, -1.0],
	["pa12_sls", "hdt_0p45_c", "any", 171.0, 171.0, "handbook", U_FORMLABS, -1.0, -1.0],
	["pa12_sls", "vicat_c", "any", 175.0, 175.0, "handbook", U_FORMLABS, -1.0, -1.0],
	["tpu_95a", "bending_strength", "any", 3.8, 4.3, "handbook", U_ULTIMAKER, -1.0, -1.0],
	["tpu_95a", "tensile_strength", "any", 6.4, 37.9, "handbook", U_ULTIMAKER, -1.0, -1.0],
	["tpu_95a", "hdt_0p45_c", "any", 50.3, 50.3, "handbook", U_ULTIMAKER, -1.0, -1.0],
	["tpu_95a", "vicat_c", "any", 115.7, 115.7, "handbook", U_ULTIMAKER, -1.0, -1.0],
	["aluminium_6061", "shear_strength", "any", 207.0, 207.0, "handbook", U_AZOM_6061, -1.0, -1.0],
	# 45 deg weave fix: AZoM 6061 table prints yield 276 MPa (40000 psi); the record had no pin.
	["aluminium_6061", "yield_strength", "any", 276.0, 276.0, "handbook", U_AZOM_6061, -1.0, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 786.0, 786.0, "handbook", U_NASA, 1.5, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 799.8, 799.8, "handbook", U_NASA, 1.5, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 992.8, 992.8, "handbook", U_NASA, 2.0, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 1006.6, 1006.6, "handbook", U_NASA, 2.0, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 806.7, 806.7, "handbook", U_NASA, 1.5, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 820.5, 820.5, "handbook", U_NASA, 1.5, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 1020.4, 1020.4, "handbook", U_NASA, 2.0, -1.0],
	["aluminium_7075", "bearing_strength_ultimate", "any", 1034.2, 1034.2, "handbook", U_NASA, 2.0, -1.0],
	["aluminium_7075", "shear_strength", "any", 317.2, 317.2, "handbook", U_NASA, -1.0, -1.0],
	["aluminium_7075", "shear_strength", "any", 331.0, 331.0, "handbook", U_QUICKPARTS, -1.0, -1.0],
	["aluminium_7075", "shear_modulus", "any", 26.9, 26.9, "handbook", U_QUICKPARTS, -1.0, -1.0],
	["titanium_ti6al4v", "compression_strength", "any", 848.0, 1080.0, "handbook", U_AZOM_TI, -1.0, -1.0],
	["titanium_ti6al4v", "bending_strength", "any", 786.0, 1080.0, "handbook", U_AZOM_TI, -1.0, -1.0],
	["titanium_ti6al4v", "shear_modulus", "any", 40.0, 45.0, "handbook", U_AZOM_TI, -1.0, -1.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_offset", "any", 548.0, 548.0, "published", U_PMC, 3.0, 3.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_offset", "any", 730.0, 730.0, "published", U_PMC, 3.0, 4.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_offset", "any", 789.0, 789.0, "published", U_PMC, 3.0, 6.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_offset", "any", 668.0, 668.0, "published", U_PMC, 1.5, 6.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_offset", "any", 774.0, 774.0, "published", U_PMC, 2.0, 6.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate", "any", 664.0, 664.0, "published", U_PMC, 3.0, 3.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate", "any", 859.0, 859.0, "published", U_PMC, 3.0, 4.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate", "any", 949.0, 949.0, "published", U_PMC, 3.0, 6.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate", "any", 721.0, 721.0, "published", U_PMC, 1.5, 6.0],
	["carbon_aero_prepreg_qi_reference", "bearing_strength_ultimate", "any", 901.0, 901.0, "published", U_PMC, 2.0, 6.0],
]


static func _stored_figures_match_the_documents() -> TestResult:
	var recs := _raw_records()
	var problems: Array[String] = []
	if recs.size() != PINNED.size():
		problems.append("%d stored records, %d pinned" % [recs.size(), PINNED.size()])
	var matched := 0
	for pair in recs:
		var r: Dictionary = pair[1]
		var found := false
		for pin in PINNED:
			if str(pin[0]) != str(pair[0]) or str(pin[1]) != str(r["property"]) or str(pin[2]) != str(r.get("direction", "any")) \
					or not is_equal_approx(float(pin[3]), float(r["value"])):
				continue
			var e_ok := is_equal_approx(float(pin[7]), float(r.get("e_over_d", -1.0)))
			var w_ok := is_equal_approx(float(pin[8]), float(r.get("w_over_d", -1.0)))
			if e_ok and w_ok:
				found = true
				if not is_equal_approx(float(pin[4]), float(r.get("value_high", r["value"]))):
					problems.append("%s/%s value_high %s" % [pair[0], r["property"], r.get("value_high")])
				if str(pin[5]) != str(r["tier"]):
					problems.append("%s/%s tier %s, documents say %s" % [pair[0], r["property"], r["tier"], pin[5]])
				if str(pin[6]) != str(r["source_url"]):
					problems.append("%s/%s url %s, expected %s" % [pair[0], r["property"], r["source_url"], pin[6]])
				matched += 1
				break
		if not found:
			problems.append("%s/%s %s is not a pinned figure" % [pair[0], r["property"], r["value"]])
	return TestResult.new("every stored strength record equals the figure typed from its document (value, range, tier, URL, e/D, w/D) and none is extra",
		problems.is_empty() and matched == PINNED.size(), "\n".join(problems))


static func _fastener_figures_match_the_documents() -> TestResult:
	# Engineering ToolBox's table (ISO 898-1), N: [thread, class, minimum breaking, proof].
	var want := [["M3", "8.8", 4020.0, 2920.0], ["M3", "10.9", 5230.0, 4180.0], ["M3", "12.9", 6140.0, 4880.0],
		["M4", "8.8", 7020.0, 5100.0], ["M4", "10.9", 9130.0, 7290.0], ["M4", "12.9", 10700.0, 8520.0]]
	var f := FastenerLoads.load_default()
	var bad: Array[String] = []
	for w in want:
		if not is_equal_approx(f.min_breaking_n(str(w[0]), str(w[1])), float(w[2])):
			bad.append("%s %s breaking %s" % [w[0], w[1], f.min_breaking_n(str(w[0]), str(w[1]))])
		if not is_equal_approx(f.proof_n(str(w[0]), str(w[1])), float(w[3])):
			bad.append("%s %s proof %s" % [w[0], w[1], f.proof_n(str(w[0]), str(w[1]))])
	return TestResult.new("all twelve screw figures (breaking and proof, M3/M4 by class) equal the printed table", bad.is_empty() and f.is_valid(), "\n".join(bad))


static func _close(a: float, b: float) -> bool:
	return is_equal_approx(a, b)


static func _prepreg_bearing_by_joint() -> TestResult:
	var t := FrameMaterials.load_default()
	var id := "carbon_aero_prepreg_qi_reference"
	var checks := {
		"offset w6 e3": _close(t.bearing_strength_mpa(id, false, 3.0, 6.0), 789.0),
		"offset w4 e3": _close(t.bearing_strength_mpa(id, false, 3.0, 4.0), 730.0),
		"offset w5 e3 reads the w/D 4 test": _close(t.bearing_strength_mpa(id, false, 3.0, 5.0), 730.0),
		"offset w3 e3": _close(t.bearing_strength_mpa(id, false, 3.0, 3.0), 548.0),
		"offset w6 e2": _close(t.bearing_strength_mpa(id, false, 2.0, 6.0), 774.0),
		"offset w6 e1.5": _close(t.bearing_strength_mpa(id, false, 1.5, 6.0), 668.0),
		"offset w7 e2.5 reads e/D 2, no interpolation": _close(t.bearing_strength_mpa(id, false, 2.5, 7.0), 774.0),
		"ultimate w6 e3": _close(t.bearing_strength_mpa(id, true, 3.0, 6.0), 949.0),
		"ultimate w6 e2": _close(t.bearing_strength_mpa(id, true, 2.0, 6.0), 901.0),
		"ultimate w6 e1.5": _close(t.bearing_strength_mpa(id, true, 1.5, 6.0), 721.0),
		"ultimate w3 e3": _close(t.bearing_strength_mpa(id, true, 3.0, 3.0), 664.0),
		"ultimate big joint": _close(t.bearing_strength_mpa(id, true, 8.0, 12.0), 949.0),
		"no geometry offset is the lowest": _close(t.bearing_strength_mpa(id), 548.0),
		"no geometry ultimate is the lowest": _close(t.bearing_strength_mpa(id, true), 664.0),
	}
	var below := t.bearing(id, false, 1.0, 6.0)
	var narrow := t.bearing(id, false, 3.0, 2.0)
	checks["e/D 1.0 is below the range: NAN with the reason"] = is_nan(float(below["value"])) and str(below["reason"]).contains("joint below the tested range")
	checks["w/D 2 is below the range"] = is_nan(float(narrow["value"])) and str(narrow["reason"]).contains("below the tested range")
	checks["e/D 1.5 w/D 4 is below every combination tested (no 1.5 test that narrow)"] = is_nan(t.bearing_strength_mpa(id, false, 1.5, 4.0))
	checks["the answer names its conditions"] = _close(float(t.bearing(id, false, 2.0, 6.0)["e_over_d"]), 2.0) and _close(float(t.bearing(id, false, 2.0, 6.0)["w_over_d"]), 6.0)
	checks["offset and ultimate stay apart"] = not _close(t.bearing_strength_mpa(id, false, 3.0, 6.0), t.bearing_strength_mpa(id, true, 3.0, 6.0))
	checks["every tested condition is listed"] = int(t.bearing(id)["count"]) == 5
	return _all("prepreg bearing: the figure of the nearest lower tested e/D and w/D, NAN below the range, lowest with no geometry, ultimate apart from 2% offset", checks)


static func _nasa_bearing_by_joint() -> TestResult:
	var t := FrameMaterials.load_default()
	var id := "aluminium_7075"
	var checks := {
		"e/D 1.5 reads 114 ksi, the lowest of the tested e/D 1.5 figures": _close(t.bearing_strength_mpa(id, true, 1.5), 786.0),
		"e/D 2.0 reads 144 ksi": _close(t.bearing_strength_mpa(id, true, 2.0), 992.8),
		"e/D 1.8 reads the 1.5 test": _close(t.bearing_strength_mpa(id, true, 1.8), 786.0),
		"e/D 2.9 reads the 2.0 test": _close(t.bearing_strength_mpa(id, true, 2.9), 992.8),
		"e/D 1.2 is below the tested range": is_nan(t.bearing_strength_mpa(id, true, 1.2)),
		"no geometry is the lowest": _close(t.bearing_strength_mpa(id, true), 786.0),
		"no 2% offset figure is printed there": is_nan(t.bearing_strength_mpa(id, false, 2.0)),
		"a width does not matter where none is stated": _close(t.bearing_strength_mpa(id, true, 2.0, 1.0), 992.8),
	}
	return _all("7075 bearing: 786 MPa at e/D 1.5 and 993 at e/D 2.0 (the table's A basis), not one merged figure", checks)


static func _all(name: String, checks: Dictionary) -> TestResult:
	var failed: Array[String] = []
	for k in checks:
		if not bool(checks[k]):
			failed.append(str(k))
	return TestResult.new(name, failed.is_empty(), "failed: " + ", ".join(failed))


static func _bearing_loader_rules() -> TestResult:
	var base := {"property": "bearing_strength_offset", "value": 500.0, "unit": "MPa", "source": "s", "product": "p", "standard": "x",
		"conditions": "c", "source_url": "https://example.org/a", "tier": "published", "e_over_d": 2.0}
	var no_e := base.duplicate()
	no_e.erase("e_over_d")
	var bad_e := base.duplicate()
	bad_e["e_over_d"] = 0.0
	var backwards := base.duplicate()
	backwards["value_high"] = 400.0
	var checks := {
		"a complete bearing record loads": FrameMaterials.record_problem(base) == "",
		"a bearing record without e/D is refused": FrameMaterials.record_problem(no_e) != "",
		"a zero e/D is refused": FrameMaterials.record_problem(bad_e) != "",
		"a range whose top is below its bottom is refused": FrameMaterials.record_problem(backwards) != "",
	}
	return _all("bearing records must carry the e/D they were tested at; a backwards range is refused", checks)


static func _veneer_direction_not_stated() -> TestResult:
	var table := FrameMaterials.load_default()
	var card := MaterialCard.new("carbon_3k_twill_0_90", table)
	var comp := _fact(card, "Compression strength (fibre direction not stated)")
	var bend_stated := _fact(card, "Bending strength (along the weave)")
	var bend_unknown := _fact(card, "Bending strength (fibre direction not stated)")
	var checks := {
		"direction stored as not stated, not 0/90": table.directions_of("carbon_3k_twill_0_90", "compression_strength").has("not stated") and not _close(table.compression_strength_mpa("carbon_3k_twill_0_90", "not stated"), 554.0),
		"compression row says the direction is not stated": str(comp.get("label", "")).contains("not stated") and not str(comp.get("label", "")).contains("along the weave"),
		"compression value is the datasheet's 615": str(comp.get("value", "")) == "615",
		"bending 882 sits on the not-stated row": str(bend_unknown.get("value", "")) == "882",
		"bending 840.5 stays on the stated 0/90 row": str(bend_stated.get("value", "")) == "840.5",
		"the not-stated figure is never offered for 0/90": not _close(table.compression_strength_mpa("carbon_3k_twill_0_90", "0/90"), 615.0),
	}
	card.free()
	return _all("the veneer datasheet's bending 882 and compression 615 say the fibre direction is not stated, never along the weave", checks)


static func _frame_part(id: String) -> Dictionary:
	return PartsCatalog.load_default().get_part(id)


static func _tube_frame_card_has_two_headings() -> TestResult:
	var part := _frame_part("heavy_lift_frame_x8_1200_tube")
	var card := MaterialCard.new("carbon_3k_twill_0_90", null, part)
	var text := card.shown_text()
	var checks := {
		"a record was found": not part.is_empty(),
		"two tables": card.tables.size() == 2,
		"arm tube heading with the tube's name": text.contains("Arm tube: Carbon tube, roll-wrapped unidirectional"),
		"plates heading with the plate's name": text.contains("Plates: Carbon plate, 3K twill 0/90"),
		"the tube's 1896 pulling strength is shown": text.contains("1896"),
		"the plate's 600 pulling strength is shown": text.contains("600"),
		"tube heading comes before plate heading": text.find("Arm tube:") >= 0 and text.find("Arm tube:") < text.find("Plates:"),
	}
	card.free()
	return _all("tube-arm frame card: arm tube and plate, each under its own heading with its own figures", checks)


static func _moulded_whoop_card() -> TestResult:
	var part := _frame_part("frame_65mm_whoop")
	var card := MaterialCard.new("pa12_sls", null, part)
	var text := card.shown_text()
	var checks := {
		"a record was found": not part.is_empty(),
		"the frame's own words are the heading": text.contains("Injection-moulded nylon (PA12)"),
		"it says the material is not sourced": text.contains("Material not sourced"),
		"it is never called SLS nylon": not text.contains("SLS"),
		"no printed-nylon strength is shown for it": not text.contains("Formlabs") and not text.contains("66"),
	}
	card.free()
	return _all("moulded whoop card shows its record's words and \"material not sourced\", never SLS nylon figures", checks)


static func _hybrid_card_names_the_nylon() -> TestResult:
	var part := _frame_part("frame_25in_whoop")
	var card := MaterialCard.new("carbon_3k_twill_0_90", null, part)
	var text := card.shown_text()
	var ok := not part.is_empty() and text.contains("also names nylon") and text.contains("nylon part is not sourced")
	card.free()
	return TestResult.new("a nylon + carbon hybrid's card says it covers the carbon only and the nylon is not sourced", ok, text.substr(0, 200))


static func _old_figures_say_no_page() -> TestResult:
	var table := FrameMaterials.load_default()
	var missing: Array[String] = []
	var checked := 0
	for id in table.ids():
		var m := table.get_material(id)
		if not (m["specs"] as Dictionary).has("strength_mpa"):
			continue
		var has_page := str(m.get("source_url", "")).begins_with("https://")
		var card := MaterialCard.new(id, table)
		var pull := _fact(card, "Pulling strength")
		var text := card.shown_text().to_lower()
		checked += 1
		if not has_page:
			if str(pull.get("tag", "")) != SourceTag.ESTIMATE or not text.contains("no source page recorded"):
				missing.append(id)
		elif text.contains("no source page recorded for this figure. the one figure"):
			missing.append(id + " (has a page but says none)")
		card.free()
	# The named ones, whatever else is in the file.
	var named_ok := true
	for id in ["carbon_quasi_isotropic", "steel_fastener", "titanium_ti6al4v"]:
		named_ok = named_ok and not table.get_material(id).has("source_url")
	return TestResult.new("every older strength with no page URL (quasi-isotropic 500, steel 800, Ti 950, ...) shows estimate and \"no source page recorded\"; tube rows with a URL do not",
		missing.is_empty() and checked >= 10 and named_ok, "%d checked; %s" % [checked, ", ".join(missing)])


static func _range_row_is_in_the_value_column() -> TestResult:
	var table := FrameMaterials.load_default()
	var card := MaterialCard.new("aluminium_7075", table)
	var range_fact := _fact(card, "In-plane shear strength")
	var ok := str(range_fact.get("value", "")) == "317.2 to 331" and not bool(range_fact.get("wide", true))
	card.free()
	return TestResult.new("a printed range (317.2 to 331) is an ordinary right-aligned row, not a left-aligned wide one", ok, str(range_fact))


static func _unknown_only_filter_fails() -> TestResult:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/run_tests.gd", "--", "only=no_such_suite_name", "notail"], out, true)
	var text := " / ".join(PackedStringArray(out.map(func(x): return str(x).replace("\n", " / "))))
	var ok := code != 0 and text.contains("no_such_suite_name") and not text.contains("TESTS PASSED")
	return TestResult.new("run_tests.gd with an only= filter that matches no suite exits non-zero and names the filter", ok, "exit %d, output ends: %s" % [code, text.substr(max(0, text.length() - 160)).replace("[FAIL]", "(child) fail:")])


## Item 2b: every record, old and new, carries all nine fields, a dated "opened" line, a tier word and an https page.
static func _new_records_complete() -> TestResult:
	var bad: Array[String] = []
	var n := 0
	for pair in _raw_records():
		var r: Dictionary = pair[1]
		n += 1
		for key in ["property", "direction", "value", "unit", "source_url", "source", "tier", "standard", "conditions", "product"]:
			if not r.has(key) or str(r[key]).strip_edges() == "":
				bad.append("%s/%s has no %s" % [pair[0], r.get("property", "?"), key])
		if not str(r.get("source", "")).contains("opened 2026-12-"):
			bad.append("%s/%s source has no date opened" % [pair[0], r.get("property", "?")])
		if not (str(r.get("tier", "")) in FrameMaterials.RECORD_TIERS):
			bad.append("%s/%s bad tier" % [pair[0], r.get("property", "?")])
	return TestResult.new("every stored strength record (%d) has all ten fields, a date opened, a tier and an https page" % n, bad.is_empty() and n > 60, "\n".join(bad))


## The card gives every material every row: bending, squashing, twisting and bolt hole in each of its directions (a value, or "not sourced"),
## the heat limits for each plastic, the resin's glass transition for carbon, and the layers-splitting line. A row is never blank.
static func _every_material_has_every_row() -> TestResult:
	var table := FrameMaterials.load_default()
	var problems: Array[String] = []
	for id in table.ids():
		var card := MaterialCard.new(id, table)
		var labels: Array[String] = []
		for t in card.tables:
			for f in (t as FactTable).facts():
				labels.append(str(f["label"]))
				if str(f["value"]).strip_edges() == "" and str(f["tag"]) != SourceTag.ABSENT:
					problems.append("%s: blank value on %s" % [id, f["label"]])
				if str(f["value"]) == "—" and str(f["tag"]) != SourceTag.NOT_SOURCED:
					problems.append("%s: dash without not sourced on %s" % [id, f["label"]])
		var text := card.shown_text()
		for d in MaterialCard.directions_for(table, id):
			for stem in ["Bending strength", "Compression strength", "In-plane shear strength", "Bolt-hole bearing"]:
				var found := false
				for l in labels:
					var words := str(MaterialCard.DIRECTION_WORDS.get(str(d), "")).strip_edges()
					if l.begins_with(stem) and (words == "" or l.contains(words)):
						found = true
				if not found:
					problems.append("%s: no %s row for %s" % [id, stem, d])
		if id == "carbon_3k_twill_0_90":
			for stem in ["Bending strength (across the weave, 45°)", "Compression strength (across the weave, 45°)", "In-plane shear strength (across the weave, 45°)", "Bolt-hole bearing, 2% offset (along the weave)"]:
				if not labels.has(stem):
					problems.append("%s: no explicit row %s" % [id, stem])
		if id.begins_with("carbon_") and id.ends_with("tube"):
			for stem in ["Bending strength (across the fibres)", "Compression strength (across the fibres)", "Compression strength (along the fibres)"]:
				if not labels.has(stem):
					problems.append("%s: no explicit row %s" % [id, stem])
		var is_metal: bool = id.begins_with("aluminium") or id.begins_with("steel") or id.begins_with("titanium")
		var has_heat := text.contains("Heat limits")
		if has_heat == is_metal:
			problems.append("%s: heat limits shown=%s" % [id, has_heat])
		if not is_metal and not id.begins_with("carbon") and not (text.contains("Softens under 1.8 MPa load") and text.contains("Glass transition")):
			problems.append("%s: a plastic lacks its heat rows" % id)
		if id.begins_with("carbon") and not text.contains("Glass transition of the resin"):
			problems.append("%s: carbon lacks the resin glass transition row" % id)
		if not text.contains("Layers splitting") or not text.contains("not predicted"):
			problems.append("%s: no layers-splitting line" % id)
		card.free()
	return TestResult.new("every material's card has every strength row in every direction, heat limits where they belong, and no blank row", problems.is_empty(), "\n".join(problems))


## Five-plus values reread against text typed from the opened pages (ksi converted at 6.894757 MPa per ksi).
static func _reread_new_values() -> TestResult:
	var table := FrameMaterials.load_default()
	var K := 6.894757
	var checks := {}
	# NCAMP 3K plain weave, 2.3.3 warp compression, RTD normalised: "Mean 99.43", "Minimum 85.32".
	var warp := table.strength("carbon_3k_twill_0_90", "compression_strength", "0/90")
	var recs: Array = warp["records"]
	var w := recs.filter(func(r): return is_equal_approx(float(r["value"]), snappedf(85.32 * K, 0.1)))
	checks["warp compression 85.32 to 99.43 ksi"] = w.size() == 1 and is_equal_approx(float(w[0]["value_high"]), snappedf(99.43 * K, 0.1))
	# 2.3.5 in-plane shear, [+45/-45]2s, RTD measured, 0.2% offset: "Mean 6.12", "Minimum 5.65".
	var sh := table.strength("carbon_3k_twill_0_90", "shear_strength", "0/90")
	# The app's failure figure is the 0.2 % offset at room temperature, dry, the MINIMUM: 5.65 ksi x 6.894757 = 38.955 MPa (was 22.4 MPa, the
	# hot-wet mean, 3.25 ksi). The hot-wet minimum 2.98 ksi x 6.894757 = 20.546 MPa is its own property and never the limit.
	checks["in-plane shear 0.2% offset used by the app: RTD minimum 38.955 MPa, one record"] = is_equal_approx(float(sh["value"]), 38.955) and int(sh["count"]) == 1 and is_equal_approx(float(sh["value_high"]), 42.196)
	checks["hot-wet shear is its own row: 20.546 MPa minimum"] = is_equal_approx(table.strength_value("carbon_3k_twill_0_90", "shear_strength_hot_wet", "0/90"), 20.546)
	checks["5 % strain shear is its own property, never the failure limit"] = is_equal_approx(table.strength_value("carbon_3k_twill_0_90", "shear_strength_5pct_strain", "0/90"), 39.1)
	# Makrolon 2407 ISO datasheet: "Temperature of deflection under load 1.80 MPa  ISO 75-1,-2  124".
	checks["polycarbonate HDT 1.8 MPa 124"] = is_equal_approx(table.strength_value("polycarbonate", "hdt_1p8_c"), 124.0)
	# BASF Ultramid B3EG6: "Deflection temp. under load 1.8 MPa (HDT A)  ISO 75-1/-2  C  210".
	checks["PA6-GF30 HDT A 210"] = is_equal_approx(table.strength_value("glass_filled_nylon", "hdt_1p8_c"), 210.0)
	# Hexcel 8552 UD AS4: "0 deg Compression MPa (ksi)  25(77)  Dry  1531 (222)".
	checks["UD along-fibre compression 1531"] = is_equal_approx(table.strength_value("carbon_roll_wrapped_uni_tube", "compression_strength", "along fibres"), 1531.0)
	# DragonPlate: "Tg 250 deg f".
	checks["DragonPlate Tg 250 F is 121.1 C, the lowest of the two Tg records"] = is_equal_approx(table.strength_value("carbon_3k_twill_0_90", "glass_transition_c"), snappedf((250.0 - 32.0) * 5.0 / 9.0, 0.1))
	# NCAMP 2.3.26 pin bearing 1: e/D 3 w/D 6, RTD "Minimum 79.34".
	var br := table.bearing("carbon_quasi_isotropic", false, 3.0, 6.0)
	checks["quasi-isotropic pin bearing 79.34 ksi at e/D 3, w/D 6"] = is_equal_approx(float(br["value"]), snappedf(79.34 * K, 0.1))
	return _all("new values reread against text typed from the opened pages (NCAMP, Makrolon, BASF, Hexcel, DragonPlate)", checks)


static func _not_sourced_notes_are_real() -> TestResult:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(FrameMaterials.MATERIALS_PATH))
	var table := FrameMaterials.load_default()
	var bad: Array[String] = []
	var n := 0
	for m in raw["materials"]:
		for g in m.get("not_sourced", []):
			n += 1
			var id := str(m["material_id"])
			if str(g.get("searched", "")).length() < 30 or not str(g["searched"]).contains("Searched 2026-12-"):
				bad.append("%s/%s says nothing about what was searched" % [id, g.get("property", "?")])
			if not is_nan(table.strength_value(id, str(g["property"]), str(g.get("direction", "any")))):
				bad.append("%s/%s is noted not sourced but has a record" % [id, g["property"]])
	return TestResult.new("each 'not sourced' note says what was searched and really has no record (%d)" % n, bad.is_empty() and n >= 15, "\n".join(bad))


## Which stored property and direction a card row label stands for (longest label stem, then the direction words).
static func _row_property(label: String) -> Array:
	var best := ""
	for p in FrameMaterials.STRENGTH_PROPERTIES:
		var l := str(p["label"])
		if label.begins_with(l) and l.length() > best.length():
			best = str(p["property"])
	if best == "":
		return []
	var dir := "any"
	for d in MaterialCard.DIRECTION_WORDS:
		var w := str(MaterialCard.DIRECTION_WORDS[d]).strip_edges()
		if w != "" and label.contains(w):
			dir = str(d)
	return [best, dir]


## Walks every material's card, every row. A row that says "not sourced" must have no record in the data; a row with a record
## must show a number; every shown number carries a tag other than "not sourced", and one with no page URL is an estimate.
static func _card_rows_never_deny_or_invent_a_source() -> TestResult:
	var table := FrameMaterials.load_default()
	var problems: Array[String] = []
	var rows := 0
	for id in table.ids():
		var m := table.get_material(id)
		var card := MaterialCard.new(id, table)
		var shown_props := {}
		for t in card.tables:
			for f in (t as FactTable).facts():
				var label := str(f["label"])
				var tag := str(f["tag"])
				var dash := str(f["value"]) == "—"
				if tag == SourceTag.ABSENT:
					continue
				rows += 1
				if dash != (tag == SourceTag.NOT_SOURCED):
					problems.append("%s / %s: value %s but tag %s" % [id, label, f["value"], tag])
				var key := _row_property(label)
				if label == "Pulling strength":
					var held := (m["specs"] as Dictionary).has("strength_mpa") or not MaterialCard._records_for(m, "tensile_strength", "any").is_empty()
					if held == dash:
						problems.append("%s / Pulling strength: data holds a value=%s, row dash=%s" % [id, held, dash])
					if not dash and (m["specs"] as Dictionary).has("strength_mpa") and not str(m.get("source_url", "")).begins_with("https://") and tag != SourceTag.ESTIMATE:
						problems.append("%s / Pulling strength has no page but reads %s" % [id, tag])
					continue
				if label.begins_with("Stiffness across the weave"):
					if tag != SourceTag.ESTIMATE:
						problems.append("%s / %s has no page but reads %s" % [id, label, tag])
					continue
				if key.is_empty():
					continue
				shown_props["%s|%s" % [key[0], key[1]]] = true
				var held_here: bool
				if str(key[0]) in FrameMaterials.BEARING_PROPERTIES:
					held_here = false
					for r in m.get("strengths", []):
						if str(r["property"]) == str(key[0]) and str(r.get("direction", "any")) == str(key[1]):
							held_here = true
				else:
					held_here = not MaterialCard._records_for(m, str(key[0]), str(key[1])).is_empty()
				if held_here == dash:
					problems.append("%s / %s: data holds a record=%s, row dash=%s" % [id, label, held_here, dash])
				if not dash and tag == SourceTag.SOURCED:
					for r in MaterialCard._records_for(m, str(key[0]), str(key[1])):
						if str(r["tier"]) != "published" or not str(r["source_url"]).begins_with("https://"):
							problems.append("%s / %s reads sourced from a non-published or pageless record" % [id, label])
		# Every stored record shows somewhere (a record the card hides is a figure shown as nothing).
		for r in m.get("strengths", []):
			var k := "%s|%s" % [r["property"], r.get("direction", "any")]
			var pulled: bool = str(r["property"]) == "tensile_strength" and str(r.get("direction", "any")) == "any" and not (m["specs"] as Dictionary).has("strength_mpa")
			var heat: bool = str(r["property"]) in MaterialCard.HEAT_PROPERTIES
			if not shown_props.has(k) and not pulled and not heat:
				problems.append("%s: stored %s is not on the card" % [id, k])
		card.free()
	return TestResult.new("walk every material card (%d rows): no figure the data holds is shown as not sourced, no dash without it, no pageless figure called sourced" % rows,
		problems.is_empty() and rows > 150, "\n".join(problems))


static func _tpu_pulling_row_reads_the_sheet() -> TestResult:
	var table := FrameMaterials.load_default()
	var card := MaterialCard.new("tpu_95a", table)
	var pull := _fact(card, "Pulling strength")
	var text := card.shown_text()
	# The UltiMaker V2.01 sheet: tensile stress at break (ASTM D3039, 50 mm/min, no yield) flat 23.7, side 37.9, upright 6.4 MPa.
	var ok := str(pull.get("value", "")) == "6.4 to 37.9" and str(pull.get("tag", "")) == SourceTag.ESTIMATE and text.contains("ASTM D3039") \
		and text.contains("23.7") and text.contains("upright") and not text.contains("Tensile strength")
	var lowest := table.strength_value("tpu_95a", "tensile_strength", "any")
	card.free()
	return TestResult.new("TPU 95A pulling strength reads the UltiMaker sheet: 6.4 to 37.9 MPa at break (ASTM D3039), one row, an estimate for another product's print", ok and is_equal_approx(lowest, 6.4), str(pull))


static func _pa12_pulling_row_is_plain_about_no_page() -> TestResult:
	var table := FrameMaterials.load_default()
	var card := MaterialCard.new("pa12_sls", table)
	var pull := _fact(card, "Pulling strength")
	var text := card.shown_text()
	var ok := str(pull.get("value", "")) == "48" and str(pull.get("tag", "")) == SourceTag.ESTIMATE and text.contains("No source page recorded") \
		and text.contains("Xometry") and text.contains("not a page that can be opened")
	card.free()
	return TestResult.new("PA12 48 MPa is an estimate and the card says the record names a datasheet range in words but no page", ok, text.substr(0, 400))


## The twill's in-plane shear, every test condition kept as its own entry. Typed from NIAR report NCP-RP-2008-003 Rev D section 2.3.5
## (ASTM D3518-94, [+45/-45]2s, measured), ksi: [condition, F, mean, minimum, specimens] at the 0.2 % offset, then at 5 % strain.
const SHEAR_0P2 := [["CTD", -65, 8.27, 7.58, 18], ["RTD", 75, 6.12, 5.65, 26], ["ETW", 200, 3.88, 3.63, 20], ["ETW2", 250, 3.25, 2.98, 21]]
const SHEAR_5PCT := [["CTD", -65, 14.08, 13.01, 13], ["RTD", 75, 10.77, 9.99, 26], ["ETW", 200, 6.80, 6.13, 17], ["ETW2", 250, 5.67, 5.14, 19]]


## Fails if RTD and ETW2 are swapped (or any condition mislabelled): each entry is looked up by its condition and must carry that
## condition's own temperature, specimen count, mean and minimum; and the figure the app uses must be the RTD one, not the ETW2 one.
static func _shear_conditions_not_swapped() -> TestResult:
	var t := FrameMaterials.load_default()
	var K := 6.894757
	var problems: Array[String] = []
	for grp in [["in_plane_shear_0p2_offset", SHEAR_0P2], ["in_plane_shear_5pct_strain", SHEAR_5PCT]]:
		var entries := t.test_conditions("carbon_3k_twill_0_90", str(grp[0]))
		if entries.size() != 4:
			problems.append("%s has %d entries, not 4" % [grp[0], entries.size()])
		for want in grp[1]:
			var hit := entries.filter(func(x): return str(x["condition"]) == str(want[0]))
			if hit.size() != 1:
				problems.append("%s %s: %d entries" % [grp[0], want[0], hit.size()])
				continue
			var e: Dictionary = hit[0]
			if int(e["temperature_f"]) != int(want[1]) or int(e["specimens"]) != int(want[4]) \
					or not is_equal_approx(float(e["mean_ksi"]), float(want[2])) or not is_equal_approx(float(e["minimum_ksi"]), float(want[3])) \
					or absf(float(e["mean_mpa"]) - float(want[2]) * K) > 0.001 or absf(float(e["minimum_mpa"]) - float(want[3]) * K) > 0.001:
				problems.append("%s %s does not carry its own figures: %s" % [grp[0], want[0], str(e)])
			for key in ["moisture", "section", "page", "source", "source_url"]:
				if str(e.get(key, "")).strip_edges().is_empty():
					problems.append("%s %s has no %s" % [grp[0], want[0], key])
			if not str(e.get("source", "")).contains("opened 2026-12-22 from the user's downloaded copy"):
				problems.append("%s %s: source does not say when and from what it was opened" % [grp[0], want[0]])
	# The swap itself: RTD is 75 F dry and the app's limit; ETW2 is 250 F wet and lower.
	var all02 := t.test_conditions("carbon_3k_twill_0_90", "in_plane_shear_0p2_offset")
	var rtd := all02.filter(func(x): return str(x["condition"]) == "RTD")
	var hot := all02.filter(func(x): return str(x["condition"]) == "ETW2")
	var used := t.shear_strength_mpa("carbon_3k_twill_0_90", "0/90")
	if rtd.size() == 1 and hot.size() == 1:
		if not (float(rtd[0]["minimum_mpa"]) > float(hot[0]["minimum_mpa"])) or str(rtd[0]["moisture"]) != "dry" or str(hot[0]["moisture"]).contains("dry"):
			problems.append("RTD must be dry and stronger than ETW2")
		if absf(used - float(rtd[0]["minimum_mpa"])) > 0.001 or absf(used - float(hot[0]["minimum_mpa"])) < 1.0:
			problems.append("the app's limit %s is not the RTD minimum %s" % [used, rtd[0]["minimum_mpa"]])
	return TestResult.new("shear conditions: CTD/RTD/ETW/ETW2 each carry their own figures for both properties, RTD and ETW2 cannot be swapped, and the app's limit is the RTD minimum 38.955 MPa", problems.is_empty(), "\n".join(problems))


## The hot-wet shear figure is its own row on the twill's card (20.5 MPa minimum to 22.4 mean), beside the room-temperature one.
static func _hot_wet_shear_row_on_the_card() -> TestResult:
	var t := FrameMaterials.load_default()
	var card := MaterialCard.new("carbon_3k_twill_0_90", t)
	var shown := MaterialCard.value_text(t.strength("carbon_3k_twill_0_90", "shear_strength_hot_wet", "0/90"))
	var text := card.shown_text()
	card.free()
	return TestResult.new("the card shows the hot-wet shear as its own row: 20.5 to 22.4 MPa (minimum 2.98 ksi, mean 3.25 ksi)", text.contains("hot and wet") and text.contains("20.5") and shown == "20.5 to 22.4", shown)


# Item 19c: the tensile and flexural tables are on PAGE 2 of each sheet (Bambu Lab PLA/PETG/PAHT-CF TDS V2.0, 'Mechanical
# Properties'; BASF Ultramid B3EG6, 'Mechanical properties dry / cond.'), checked against the PDFs on 2026-12-25. Every such
# record must cite page 2 and no other page for its table; a wrong page sends a reader to the wrong table.
static func _printed_and_moulded_cite_page_2() -> TestResult:
	var table := FrameMaterials.load_default()
	var bad: Array[String] = []
	var checked := 0
	for id in ["pla_bambu_basic", "petg_bambu_basic", "paht_cf_bambu", "glass_filled_nylon"]:
		for rec in table.get_material(id).get("strengths", []):
			var prop := str(rec.get("property", ""))
			if prop != "tensile_strength" and prop != "bending_strength":
				continue
			checked += 1
			var src := str(rec.get("source", ""))
			var rx := RegEx.create_from_string("page (\\d+)( table|,? 'Mechanical)")
			var m := rx.search(src)
			if m == null or m.get_string(1) != "2":
				bad.append("%s %s %s" % [id, prop, str(rec.get("direction", ""))])
	return TestResult.new("printed and moulded strength records cite page 2 of their sheet for the mechanical table (B3EG6, Bambu TDS)",
		checked >= 10 and bad.is_empty(), "%d checked; wrong or missing page: %s" % [checked, bad])


## The card opened in the tree, as a builder opens it: its window must settle. It used to refit on every resize of the clipping
## body, and each refit resized that body again, until the message queue ran out of memory (capture A2, 2026-12-27).
static func _card_settles_in_tree(tree: SceneTree) -> TestResult:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	ds.open_part_sheet("frame", "sheet")
	for i in 3:
		await tree.process_frame
	var link := ds.part_sheet.find_child("MaterialCardLink", true, false) as Button
	var got := "no link"
	var ok := false
	if link != null:
		link.pressed.emit()
		var heights: Array = []
		for i in 40:
			await tree.process_frame
			var w := ds.part_sheet.find_child("MaterialWindow", true, false) as Control
			heights.append(w.custom_minimum_size.y if w != null else -1.0)
		var tail: Array = heights.slice(30)
		ok = heights[-1] > 0.0 and tail.min() == tail.max()
		got = "heights %s" % [heights.slice(0, 8) + ["..."] + tail]
	ds.queue_free()
	await tree.process_frame
	return TestResult.new("material card opened in the tree settles: window height fixed over the last 10 frames (no refit loop)", ok, got)
