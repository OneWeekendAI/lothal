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
	results.append_array(_rules(cells, packs))
	return results


## The rules behind the figures, checked against the chemistry, the names and each other, not against today's numbers.
static func _rules(cells: Array, packs: Array) -> Array:
	var results: Array = []
	# A page is one product's page: a sourced figure that cites another product's page is a swapped source.
	var owner := {}
	var shared: Array = []
	for r in cells + packs:
		var id := String(r.get("cell_id", r.get("part_id", "")))
		for k in r.get("provenance", {}):
			var p: Dictionary = r["provenance"][k]
			if String(p.get("tag", "")) != SourceTag.SOURCED:
				continue
			var url := String(p.get("url", ""))
			if owner.get(url, id) != id:
				shared.append("%s.%s cites the page of %s" % [id, k, owner[url]])
			owner[url] = owner.get(url, id)
	results.append(_t("no sourced figure cites another product's page", shared.is_empty(), str(shared.slice(0, 4))))

	var per_cell := {"LiPo": 3.7, "LiPo HV": 3.8, "Li-ion": 3.6, "LiFePO4": 3.3}
	var volts: Array = []
	for p in packs:
		var s: Dictionary = p["specs"]
		var named := RegEx.create_from_string("(\\d+)S").search(String(p["name"]))
		if named != null and int(named.get_string(1)) != int(s["cells"]):
			volts.append("%s: %s cells against its name" % [p["part_id"], s["cells"]])
		if String(p["provenance"]["nominal_v"]["tag"]) != SourceTag.SOURCED \
				and absf(float(s["nominal_v"]) - float(s["cells"]) * float(per_cell[s["chemistry"]])) > 1e-6:
			volts.append("%s: %s V is not its cells at the chemistry's nominal" % [p["part_id"], s["nominal_v"]])
	results.append(_t("pack voltage and cell count follow the name and the chemistry", volts.is_empty(), str(volts)))

	# Each chemistry's limit is the flight model's, and no higher than the 60 C the cylindrical cell sheets print.
	var limits: Array = []
	for chem in ["LiPo", "Li-ion", "LiFePO4"]:
		var r := PackRatingCheck.check(0.02, 2000.0, 20.0, 14.8, chem, 200.0)
		var want := BatteryModel.max_temp_c(chem)
		# 20 A through 20 mOhm is 8 W into 0.2 kg x 900 = 180 J/K, so (limit - 25) x 22.5 s.
		if absf(float(r["limit_c"]) - want) > 1e-9 or absf(float(r["time_to_limit_s"]) - (want - 25.0) * 22.5) > 1e-6 or want > 60.0:
			limits.append("%s: %s" % [chem, r])
	results.append(_t("Li-ion, LiFePO4 and LiPo are each checked against their own limit", limits.is_empty(), str(limits)))

	var heat: Array = []
	for c in cells:
		var s: Dictionary = c["specs"]
		var amps := float(s["max_cont_a"])
		var want := amps * amps * float(s["r_mohm"]) / 1000.0
		var r := PackRatingCheck.cell(c)
		if absf(float(r.get("heat_w", 0.0)) - want) > want * 1e-9:
			heat.append("%s: %s W, want %s" % [c["cell_id"], r.get("heat_w"), want])
	results.append(_t("every cell's heat is I x I x its milliohms in ohms", heat.is_empty(), str(heat.slice(0, 3))))

	var kinds: Array = []
	for c in cells:
		if not String(c["provenance"]["r_mohm"].get("kind", "")) in ["AC", "DC"]:
			kinds.append(c["cell_id"])
	results.append(_t("every cell says whether its resistance is AC or DC", kinds.is_empty(), str(kinds)))
	return results
