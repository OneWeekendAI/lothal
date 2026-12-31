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
	# Battery item 2a (2026-12-30), by hand: 4S 1500 is 23.5 mOhm, 112.5^2 x 0.0235 = 297 W, 0.185 x 900 x 35 / 297 = 19.6 s;
	# 2S 450 is 39.1 mOhm, 33.75^2 x 0.0391 = 44.5 W, 0.028 x 900 x 35 / 44.5 = 19.8 s.
	var a := PackRatingCheck.pack(by.get("battery_4s_1500", {}))
	results.append(_t("4S 1500: 112.5 A, 297 W, 20 s against 48 s, does not agree",
		a.verdict == PackRatingCheck.DOES_NOT_AGREE and absf(float(a.get("current_a", 0)) - 112.5) < 1e-6
		and roundi(a.get("heat_w", 0)) == 297 and roundi(a.get("time_to_limit_s", 0)) == 20 and roundi(a.get("time_to_empty_s", 0)) == 48
		and absf(float(a.get("sag_fraction", 0)) - 112.5 * 0.0235 / 14.8) < 1e-9, str(a)))
	var b := PackRatingCheck.pack(by.get("battery_2s_450", {}))
	results.append(_t("2S 450: 20 s against 48 s, does not agree", b.verdict == PackRatingCheck.DOES_NOT_AGREE
		and roundi(b.get("time_to_limit_s", 0)) == 20 and roundi(b.get("time_to_empty_s", 0)) == 48, str(b)))
	var agree: Array = []
	for p in packs:
		if PackRatingCheck.pack(p).verdict == PackRatingCheck.AGREES:
			agree.append(String(p.part_id))
	results.append(_t("every pack is calculated", packs.all(func(p: Dictionary) -> bool:
		return PackRatingCheck.pack(p).verdict != PackRatingCheck.NOT_CALCULATED), str(agree)))
	results.append(_t("every cell is calculated", cells.all(func(c: Dictionary) -> bool:
		return PackRatingCheck.cell(c).verdict != PackRatingCheck.NOT_CALCULATED), ""))
	var none := PackRatingCheck.check(0.0, 1500.0, 100.0, 14.8, "LiPo", 185.0, 0.014)
	results.append(_t("no resistance is 'not calculated', with the reason",
		none.verdict == PackRatingCheck.NOT_CALCULATED and String(none.reason).contains("resistance"), str(none)))
	results.append_array(_rules(cells, packs))
	results.append_array(_thresholds(packs))
	results.append_array(_named_figures(cells, packs))
	results.append_array(_one_limit_per_cell(cells, packs))
	results.append_array(_resistance_kinds(cells, packs))
	results.append_array(_lipo_rule(cells, packs))
	return results


static func _says_not_stated(research: String) -> bool:
	return research.contains("(AC or DC) is not stated") or research.contains("(AC or DC) not stated")


## Every LiPo and LiPo HV pack and pouch cell, recomputed from LipoResistance: the figure, its tag and the card's words.
static func _lipo_rule(cells: Array, packs: Array) -> Array:
	var bad: Array = []
	var seen := 0
	for r in cells + packs:
		var is_cell: bool = r.has("cell_id")
		var id := String(r.get("cell_id", r.get("part_id", "")))
		if not LipoResistance.covers(String(r["chemistry"] if is_cell else r["specs"]["chemistry"])) or id in LipoResistance.OWN_READING:
			continue
		seen += 1
		var mah := float(r["specs"]["mah"])
		var series := 1 if is_cell else int(r["specs"]["cells"])
		var want := LipoResistance.mohm(mah, series)
		var got := float(r["specs"]["r_mohm"]) if is_cell else float(r["specs"]["internal_r_ohm"]) * 1000.0
		var p: Dictionary = r["provenance"]["r_mohm" if is_cell else "internal_r_ohm"]
		if absf(got - want) > 1e-6:
			bad.append("%s: %s mOhm, the rule gives %s" % [id, got, want])
		if String(p["tag"]) != SourceTag.ESTIMATE or String(p["kind"]) != "unknown" or p.has("url") or p.has("cautions"):
			bad.append("%s is not a plain estimate" % id)
		if String(p["reason"]) != LipoResistance.words(mah, series):
			bad.append("%s says '%s'" % [id, p["reason"]])
	var own: Dictionary = packs.filter(func(p: Dictionary) -> bool: return p["part_id"] == "battery_4s_1300")[0]
	# By hand, so the rule itself cannot drift: 8.8 / 1.5 x 4 = 23.47; 9 and 16 / 0.45 x 2 = 40 and 71; 8.8 / 32 x 12 = 3.3.
	var hand := is_equal_approx(LipoResistance.mohm(1500, 4), 23.5) and LipoResistance.spread_mohm(450, 2) == [40, 71] \
		and is_equal_approx(LipoResistance.mohm(32000, 12), 3.3) and LipoResistance.words(32000, 12).contains("Very uncertain") \
		and LipoResistance.words(32000, 12).contains("3 to 18 mΩ") and LipoResistance.spread_mohm(650, 3) == [28, 46]
	# The words, judged from each record's own sentence and the readings, not by calling `words`.
	var products: Array = LipoResistance.READINGS.map(func(r: Array) -> float: return r[1])
	products.sort()
	var median: float = (products[8] + products[9]) / 2.0
	var wrong: Array = []
	var low := 0
	var range_re := RegEx.create_from_string("(Real packs of about this size|Range scaled from other sizes): (\\d+) to (\\d+) mΩ")
	for r in packs + cells:
		var cell: bool = r.has("cell_id")
		var reason := String(r["provenance"]["r_mohm" if cell else "internal_r_ohm"].get("reason", ""))
		var m := range_re.search(reason)
		if m == null:
			continue
		var mah := float(r["provenance"]["mah"]["value"]) if cell else float(r["specs"]["mah"])
		var value := float(r["specs"]["r_mohm"]) if cell else float(r["specs"]["internal_r_ohm"]) * 1000.0
		var read := LipoResistance.READINGS.any(func(x: Array) -> bool: return is_equal_approx(float(x[0]), mah))
		if reason.contains("Probably low") != (value <= float(m.get_string(2))):
			wrong.append("%s: %s against %s, %s" % [r.get("part_id", r.get("cell_id")), value, m.get_string(2), reason])
		if (m.get_string(1) == "Real packs of about this size") != read:
			wrong.append("%s: %s mAh read %s, says %s" % [r.get("part_id", r.get("cell_id")), mah, read, m.get_string(1)])
		low += int(reason.contains("Probably low"))
	return [_t("18 readings, their median the constant; 'probably low' at or under the range; 'real packs' only for a size read",
			products.size() == 18 and absf(median - LipoResistance.R_AH_MOHM) < 0.05 and wrong.is_empty() and low == 5,
			"%d readings, median %.3f, %d low, %s" % [products.size(), median, low, wrong.slice(0, 4)]),
		_t("every LiPo pack and pouch cell is 8.8 / Ah, and says so", bad.is_empty() and seen == 19, "%d: %s" % [seen, bad.slice(0, 4)]),
		_t("4S 1300 keeps its own reading", absf(float(own["specs"]["internal_r_ohm"]) - 0.0223) < 1e-12, str(own["specs"])),
		_t("the rule by hand: figures, spreads and the large-pack words", hand, "")]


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
		var r := PackRatingCheck.check(0.02, 2000.0, 20.0, 14.8, chem, 200.0, 0.02)
		var want := BatteryModel.max_temp_c(chem)
		# 20 A through 20 mOhm is 8 W into 0.2 kg x 900 = 180 J/K with hA 0.2 W/K, so -900 x ln(1 - (limit - 25) / 40) s.
		if absf(float(r["limit_c"]) - want) > 1e-9 or absf(float(r["time_to_limit_s"]) + 900.0 * log(1.0 - (want - 25.0) / 40.0)) > 1e-6 or want > 60.0:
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

	# "Not stated" only where the record says its page does not state the method.
	var kinds: Array = []
	for c in cells:
		var r: Dictionary = c["provenance"]["r_mohm"]
		var kind := String(r.get("kind", ""))
		if not (kind in ["AC", "DC"] or (kind == "unknown" and _says_not_stated(String(r.get("research", ""))))):
			kinds.append(c["cell_id"])
	results.append(_t("every cell says AC, DC, or that its page does not state it", kinds.is_empty(), str(kinds)))
	return results


## Hand-worked threshold of every shelf pack: [mass g, rated A, the pack resistance in mOhm at which heat reaches the limit
## exactly as the pack empties, whether the record's own resistance is under it]. With still-air cooling:
## R = 35 x hA / (I^2 x (1 - exp(-hA t / (m x 900)))), hA = 10 x the box's surface, t = mAh x 3.6 / I, dT = 35 K for every
## chemistry on the shelf. Worked outside the app; only the 1S 300, the mapper 4S 5000 HV and the 12S agree.
const THRESHOLDS := {
	"battery_1s_300": [8.0, 9.0, 31.335, true], "battery_1s_550": [13.0, 22.0, 10.616, false],
	"battery_2s_300": [18.0, 22.5, 24.501, false], "battery_2s_450": [28.0, 33.75, 16.765, false],
	"battery_3s_650": [59.0, 48.75, 16.771, false], "battery_4s_650": [82.0, 61.75, 18.264, false],
	"battery_4s_1300": [166.0, 123.5, 9.19, false], "battery_4s_1500": [185.0, 112.5, 9.779, false],
	"battery_5s_1200": [172.0, 120.0, 10.603, false], "battery_6s_1100": [190.0, 132.0, 11.59, false],
	"battery_6s_1300": [230.0, 130.0, 12.072, false], "battery_4s_3000_liion": [201.0, 30.0, 22.29, false],
	"battery_6s_4000_liion": [434.0, 40.0, 26.245, false], "battery_6s_5600": [892.0, 532.0, 2.643, false],
	"mapper_battery_4s_5000": [335.5, 50.0, 13.441, true], "mapper_battery_4s_10000_liion": [580.0, 40.0, 15.995, false],
	"mapper_battery_4s3p_15000_liion": [870.0, 60.0, 10.426, false], "mapper_battery_4s4p_20000_liion": [1160.0, 80.0, 7.634, false],
	"mapper_battery_4s5p_25000_liion": [1450.0, 100.0, 6.019, false], "mapper_battery_6s2p_10000_liion": [870.0, 40.0, 23.458, false],
	"mapper_battery_6s3p_15000_liion": [1305.0, 60.0, 15.177, false], "battery_12s_32000_heavy": [8500.0, 480.0, 4.985, true],
}


static func _thresholds(packs: Array) -> Array:
	var bad: Array = []
	for p in packs:
		var id := String(p["part_id"])
		if not THRESHOLDS.has(id):
			bad.append("%s has no hand-worked case" % id)
			continue
		var w: Array = THRESHOLDS[id]
		var shipped := PackRatingCheck.pack(p)
		if absf(float(shipped.get("current_a", 0.0)) - float(w[1])) > 1e-6 or absf(float(p["mass_g"]) - float(w[0])) > 1e-6:
			bad.append("%s: %s g at %s A, worked for %s g at %s A" % [id, p["mass_g"], shipped.get("current_a"), w[0], w[1]])
		if (shipped["verdict"] == PackRatingCheck.AGREES) != bool(w[3]):
			bad.append("%s: %s as shipped" % [id, shipped["verdict"]])
		for side in [[0.99, PackRatingCheck.AGREES], [1.01, PackRatingCheck.DOES_NOT_AGREE]]:
			var near: Dictionary = p.duplicate(true)
			near["specs"]["internal_r_ohm"] = float(w[2]) * float(side[0]) / 1000.0
			if PackRatingCheck.pack(near)["verdict"] != side[1]:
				bad.append("%s at %s x the threshold does not say '%s'" % [id, side[0], side[1]])
	return [_t("every pack's verdict flips at its own hand-worked resistance", bad.is_empty() and packs.size() == THRESHOLDS.size(),
		str(bad.slice(0, 5)))]


static func _numbers(text: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("\\d+(?:\\.\\d+)?").search_all(text):
		out.append(m.get_string().to_float())
	return out


## The numbers a sentence gives a unit to, including a list before the unit ("6.1, 5.8 and 4.5 mΩ").
static func _unit_figures(text: String) -> Array:
	var out: Array = []
	var finder := RegEx.create_from_string("(?:\\d+(?:\\.\\d+)?(?:, | and | to ))*\\d+(?:\\.\\d+)? ?(?:mΩ|mOhm|mAh|mm|°C|A\\b|V\\b|g\\b|C\\b)")
	for m in finder.search_all(text):
		out.append_array(_numbers(m.get_string()))
	return out


## Every figure a visible sentence names is the record's value, part of its arithmetic, or in the maintainers' research;
## and "N cells of X" is the N and the X the arithmetic uses.
static func _named_figures(cells: Array, packs: Array) -> Array:
	var bad: Array = []
	var counted := RegEx.create_from_string("(\\d+) cells (?:of|at) (?:about )?(\\d+(?:\\.\\d+)?) ?(mΩ|mAh|V|g|A)\\b")
	var each := RegEx.create_from_string("[Cc]ells at (\\d+(?:\\.\\d+)?) A each")
	for r in cells + packs:
		var id := String(r.get("cell_id", r.get("part_id", "")))
		var known: Array = _numbers(String(r.get("research", "")))
		for k in r["provenance"]:
			var p: Dictionary = r["provenance"][k]
			var v := float(p["value"])
			known.append_array([v, v * 1000.0])
			for n in _numbers(String(p.get("calc", ""))):
				known.append_array([n, n * 1000.0])
			known.append_array(_numbers(String(p.get("research", ""))))
			# What a sourced figure quotes is also in the note of what was read on that page: a figure and its quote
			# edited together still disagree with it.
			if String(p["tag"]) == SourceTag.SOURCED:
				for n in _numbers(String(p.get("quote", ""))):
					if not _numbers(String(p.get("research", ""))).any(func(x: float) -> bool: return absf(x - n) < 1e-9 or (k == "mah" and absf(x * 1000.0 - n) < 1e-6)):
						bad.append("%s.%s quotes %s, which its research does not have" % [id, k, n])
		var texts: Array = [["source", String(r.get("source", ""))]]
		for k in r["provenance"]:
			var p: Dictionary = r["provenance"][k]
			texts.append([k, String(p.get("note", p.get("reason", "")))])
		for pair in texts:
			var said := String(pair[1])
			for n in _unit_figures(said):
				if not known.any(func(x: float) -> bool: return absf(x - n) < 1e-6):
					bad.append("%s.%s names %s, which is nowhere in the record" % [id, pair[0], n])
			if pair[0] == "source" or not r["provenance"][pair[0]].has("calc"):
				continue
			var calc := _numbers(String(r["provenance"][pair[0]]["calc"]))
			var used := func(n: float) -> bool: return calc.any(func(x: float) -> bool: return absf(x - n) < 1e-9)
			for m in counted.search_all(said):
				var x := m.get_string(2).to_float()
				if not (used.call(m.get_string(1).to_float()) and (used.call(x / 1000.0) if m.get_string(3) == "mΩ" else used.call(x))):
					bad.append("%s.%s says '%s', its arithmetic is %s" % [id, pair[0], m.get_string(), r["provenance"][pair[0]]["calc"]])
			for m in each.search_all(said):
				if not used.call(m.get_string(1).to_float()):
					bad.append("%s.%s says '%s', its arithmetic is %s" % [id, pair[0], m.get_string(), r["provenance"][pair[0]]["calc"]])
	return [_t("every figure a visible sentence names matches the record", bad.is_empty(), str(bad.slice(0, 5)))]


## A pack of a library cell rates each cell at the cell card's own steady current.
static func _one_limit_per_cell(cells: Array, packs: Array) -> Array:
	var cell: Dictionary = cells.filter(func(c: Dictionary) -> bool: return c["cell_id"] == "cell_samsung_50s")[0]
	var limit := float(cell["specs"]["max_cont_a"])
	var bad: Array = []
	var seen := 0
	for p in packs:
		var id := String(p["part_id"])
		if not (id.begins_with("mapper_") and id.ends_with("_liion")):
			continue
		seen += 1
		var parallel := float(p["specs"]["mah"]) / float(cell["specs"]["mah"])
		var per_cell := float(p["specs"]["c_rating"]) * float(p["specs"]["mah"]) / 1000.0 / parallel
		if absf(per_cell - limit) > 1e-6:
			bad.append("%s asks %s A of a %s A cell" % [id, per_cell, limit])
	return [_t("the six 50S survey packs rate a cell at the 50S card's %d A" % limit, bad.is_empty() and seen == 6, str(bad))]


## AC or DC is stated only where the record's research says so for that very figure; unstated method is "unknown".
static func _resistance_kinds(cells: Array, packs: Array) -> Array:
	var bad: Array = []
	for r in cells + packs:
		var is_cell: bool = r.has("cell_id")
		var key := "r_mohm" if is_cell else "internal_r_ohm"
		var p: Dictionary = r["provenance"][key]
		var kind := String(p.get("kind", ""))
		var research := String(p.get("research", ""))
		var id := String(r.get("cell_id", r.get("part_id", "")))
		if String(p["tag"]) != SourceTag.ESTIMATE and _says_not_stated(research) and kind != "unknown":
			bad.append("%s: the method is not stated but the kind is '%s'" % [id, kind])
		if String(p["tag"]) == SourceTag.ESTIMATE:
			continue
		if not kind in ["AC", "DC", "unknown"]:
			bad.append("%s: no AC, DC or unknown" % id)
			continue
		if kind == "unknown":
			continue
		var backed := false
		if not is_cell:
			backed = RegEx.create_from_string("\\b%s\\b" % kind).search(research) != null
		else:
			# The method named beside this value ("10 mOhm ... AC", "AC (1 kHz) 10 mOhm", "AC 1 kHz <= 14"), or, where the
			# value was worked out from a printed range, the method named for that range.
			var v := BatteryCard.number(float(p["value"]))
			var pattern := "\\b%s\\b[^;]{0,25}?\\b%s mOhm|\\b%s mOhm[^;]{0,20}?\\b%s\\b" % [kind, v, v, kind]
			if String(p["tag"]) == SourceTag.DERIVED:
				pattern = "mOhm \\(%s\\b" % kind
			backed = RegEx.create_from_string(pattern).search(research) != null
		if not backed:
			bad.append("%s says %s, its research does not for this figure" % [id, kind])
	return [_t("every measured or printed resistance carries the method its source gives", bad.is_empty(), str(bad.slice(0, 5)))]
