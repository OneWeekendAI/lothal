class_name TestBatteryData
extends RefCounted
## Item 1a: every battery figure has its own provenance, resistance is in the right unit, and the printed rating is
## cross-checked against resistance.

static func _t(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func run() -> Array:
	var results: Array = []
	var cells: Array = CellLibrary.load_default().cells()
	var packs: Array = JsonStore.read_document("res://data/parts/batteries.json").get("parts", [])
	results.append(_t("14 cells and 22 packs are read", cells.size() == 14 and packs.size() == 22,
		"%d cells, %d packs" % [cells.size(), packs.size()]))

	var bad: Array = []
	var units: Array = []
	for c in cells:
		var id := String(c.cell_id)
		bad.append_array(BatteryProvenance.problems(id, BatteryProvenance.cell_figures(c), c.get("provenance", {})))
		units.append(BatteryProvenance.resistance_problem(id, float(c.specs.r_mohm) / 1000.0, float(c.specs.mah)))
	for p in packs:
		var id := String(p.part_id)
		bad.append_array(BatteryProvenance.problems(id, BatteryProvenance.pack_figures(p), p.get("provenance", {})))
		units.append(BatteryProvenance.resistance_problem(id, float(p.specs.internal_r_ohm) / float(p.specs.cells), float(p.specs.mah)))
	units = units.filter(func(u: String) -> bool: return u != "")
	results.append(_t("every figure has a tag, a source or reason, and matches", bad.is_empty(), str(bad.slice(0, 6))))
	results.append(_t("every resistance is in the unit its field says", units.is_empty(), str(units)))

	var doc := JsonStore.read_document(CellLibrary.DEFAULT_PATH)
	var heat: Dictionary = doc.get("_specific_heat", {})
	var heat_ok := true
	for chem in BatteryModel.known_chemistries():
		var h: Dictionary = heat.get(chem, {})
		heat_ok = heat_ok and float(h.get("value", 0.0)) == PackRatingCheck.SPECIFIC_HEAT_J_PER_KG_K \
			and String(h.get("tag", "")) in SourceTag.VOCAB and String(h.get("reason", "")) != ""
	results.append(_t("specific heat is tagged per chemistry", heat_ok, ""))
	# One second at 10 A into 100 g through 10 mOhm from ambient: 1 J into 90 J/K, if the Rust model also uses 900.
	var step := BatteryModel.cell_temp_step(25.0, 10.0, 0.01, 100.0, 1.0) - 25.0
	results.append(_t("the thermal model uses the same specific heat", absf(step - 1.0 / 90.0) < 1e-6, "%.8f" % step))

	var by := {}
	for p in packs:
		by[String(p.part_id)] = p
	var a := PackRatingCheck.pack(by.get("battery_4s_1500", {}))
	results.append(_t("4S 1500: 112.5 A, 190 W, 31 s against 48 s, does not agree",
		a.verdict == PackRatingCheck.DOES_NOT_AGREE and absf(float(a.get("current_a", 0)) - 112.5) < 1e-6
		and roundi(a.get("heat_w", 0)) == 190 and roundi(a.get("time_to_limit_s", 0)) == 31 and roundi(a.get("time_to_empty_s", 0)) == 48
		and absf(float(a.get("sag_fraction", 0)) - 112.5 * 0.015 / 14.8) < 1e-9, str(a)))
	var b := PackRatingCheck.pack(by.get("battery_2s_450", {}))
	results.append(_t("2S 450: 55 s against 48 s, agrees", b.verdict == PackRatingCheck.AGREES
		and roundi(b.get("time_to_limit_s", 0)) == 55 and roundi(b.get("time_to_empty_s", 0)) == 48, str(b)))
	var agree: Array = []
	for p in packs:
		if PackRatingCheck.pack(p).verdict == PackRatingCheck.AGREES:
			agree.append(String(p.part_id))
	results.append(_t("every pack is calculated", packs.all(func(p: Dictionary) -> bool:
		return PackRatingCheck.pack(p).verdict != PackRatingCheck.NOT_CALCULATED), str(agree)))
	results.append(_t("every cell is calculated", cells.all(func(c: Dictionary) -> bool:
		return PackRatingCheck.cell(c).verdict != PackRatingCheck.NOT_CALCULATED), ""))
	var none := PackRatingCheck.check(0.0, 1500.0, 100.0, 14.8, "LiPo", 185.0)
	results.append(_t("no resistance is 'not calculated', with the reason",
		none.verdict == PackRatingCheck.NOT_CALCULATED and String(none.reason).contains("resistance"), str(none)))
	return results
