class_name TestPackFixes
extends RefCounted
## The battery fix round (battery-38-fixes.md). Expected values are this file's own arithmetic, from each record's figures
## and typed constants; the one borrowed thing is the app's resting curve, which test_pack_can_hold checks by itself.

const STEPS := 3000


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack fixes: " + name, ok, str(detail))


static func _build(catalog: PartsCatalog, cls: String, temp_c := 25.0) -> Build:
	var build: Build = DesignSession.default_for_class(cls).build(catalog)
	build.set_pack_temp_c(temp_c)
	return build


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_held(catalog))
	out.append_array(_volts(catalog))
	out.append_array(_flight(catalog))
	out.append_array(_percent(catalog))
	out.append_array(_map(catalog))
	out.append_array(_cell_cold())
	out.append_array(_two_limits(catalog))
	out.append_array(_time_left(catalog))
	out.append_array(_words(catalog))
	out.append_array(_weather())
	out.append_array(_kept_legs(catalog))
	out.append_array(_uneven(catalog))
	out.append_array(_evened(catalog))
	out.append_array(_cannot_words(catalog))
	out.append_array(_finite(catalog))
	out.append_array(_altitude(catalog))
	out.append_array(_map_tie())
	out.append_array(_two_times(catalog))
	out.append_array(_mismatched(catalog))
	out.append_array(_low_from_takeoff(catalog))
	out.append_array(_tie_dot(catalog))
	return out


## Cells side by side start evened out: 14S6P, one cell low, the group holds (5 + x) / 6 of its charge and lands with a fifth
## left, so the flight is ((5 + x) / 6 - 0.2) / 0.8 of the whole.
static func _evened(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var times: Array = []
	var alike := _big(catalog).flight_time_min()
	for pct in [0.0, 0.1, 1.0, 5.0]:
		var big := _big(catalog)
		_type(big, 0, 0, "soc", pct)
		var want: float = ((5.0 + float(pct) / 100.0) / 6.0 - 0.2) / 0.8
		var share := PackCells.flight_share(big)
		times.append(big.flight_time_min())
		out.append(_t("a cell at %s%% of six: %.3f of the flight" % [pct, want], absf(share - want) < 0.004, share))
		var r := PackCells.picked(big, "flight", PackCells.entries(big))
		out.append(_t("and it ends on the reserve, not on heat (%s%%)" % pct, r["why"] == PackCells.RESERVE, r["why"]))
	var sorted := times.duplicate()
	sorted.sort()
	out.append(_t("an emptier cell never flies longer", times == sorted and float(times[3]) < alike
		and absf(float(times[0]) - alike * (5.0 / 6.0 - 0.2) / 0.8) < 0.15, [times, alike]))
	print("14S6P one cell at 0/0.1/1/5%%: %s min, alike %.2f" % [times, alike])
	var one := _big(catalog)
	var lay := PackCells.layout(one)
	var said := func(soc: float) -> String:
		one.cell_entries = {}
		_type(one, 0, 0, "soc", soc)
		return PackCellsView.even_words(PackCells.layout(one), PackCells.entries(one), 0)
	var empty: String = said.call(0.0)
	out.append(_t("the tab says where the group starts", empty.contains(
		"Cells side by side even out before the flight: this group starts at 83%."), empty))
	var warn := "Joining a cell this empty makes the others charge it in a rush, which can damage it. Charge them to match first."
	out.append(_t("and warns of an empty cell", empty.ends_with(warn), empty))
	out.append(_t("19 and 20 points below: no warning; 21: warned", not String(said.call(81.0)).contains(warn)
		and not String(said.call(80.0)).contains(warn) and String(said.call(79.0)).contains(warn),
		[said.call(80.0), said.call(79.0)]))
	one.cell_entries = {}
	_type(one, 0, 0, "mah", float(lay["mah"]) * 0.5)
	out.append(_t("cells at one charge are not said to even out", PackCellsView.even_words(lay, PackCells.entries(one), 0) == ""))
	# 1000 mAh at 100% beside 500 mAh at 40%: 1200 of 1500 mAh.
	var pair := {"series": 1, "parallel": 2, "mah": 1000.0, "r": 0.01}
	var start := PackCells.group_start(pair, {"1/2": {"mah": 500.0, "soc": 40.0}}, 0)
	out.append(_t("the group's total is kept, by capacity", absf(float(start["share"]) - 0.8) < 1e-9
		and start["cells"].all(func(c: Dictionary) -> bool: return absf(float(c["soc"]) - 0.8) < 1e-9), start))
	return out


## A case the pack cannot give is named; "cannot fly" is kept for a flight that cannot be.
static func _cannot_words(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch")
	_type(build, 1, 0, "r_mohm", 66.0)
	var typed := PackCells.entries(build)
	var full := PackCellsView.verdict(PackCells.picked(build, "full", typed), "full")
	var out: Array = [_t("66 mOhm: cannot give full throttle, and no word of not flying", full.begins_with(
		"Cell group 2 cannot give full throttle") and not full.contains("cannot fly") and build.flight_time_min() > 5.0, full)]
	var view := PackCellsView.new(null)
	view.choice["load"] = "full"
	view.show_build(build)
	var shown := _texts(view)
	out.append(_t("so says the tab", shown.contains("cannot give full throttle") and not shown.contains("cannot fly"), shown))
	view.free()
	_type(build, 1, 0, "r_mohm", 1.0e9)
	var never := PackCellsView.verdict(PackCells.picked(build, "flight", PackCells.entries(build)), "flight")
	out.append(_t("a flight that cannot start still says cannot fly", never.contains("cannot fly"), never))
	return out


static func _texts(node: Node) -> String:
	var out := PackedStringArray()
	for label in node.find_children("*", "Label", true, false):
		out.append((label as Label).text)
	return "\n".join(out)


## No "inf" or "nan" on any battery tab, whatever is typed for a cell.
static func _finite(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var bad_word := RegEx.create_from_string("(?i)(?<![a-z])(inf|nan)(?![a-z])")
	var cases := [[["soc", 0.0]], [["r_mohm", 30.0]], [["r_mohm", 1.0e9]], [["r_mohm", 1.0e300]], [["r_mohm", 1.0e-300]],
		[["mah", 1.0e-300]], [["mah", 1.0e300]], [["soc", 0.0], ["r_mohm", 1.0e300]], [["mah", 1.0e-300], ["r_mohm", 1.0e-300]]]
	for figures in cases:
		var session := DesignSession.default_for_class("five_inch")
		var build := session.build(catalog)
		for f in figures:
			_type(build, 0, 0, f[0], f[1])
		session.set_cell_entries(build.cell_entries)
		var found := PackedStringArray()
		var views: Array = []
		for load_id in PackCells.CASES:
			var view := PackCellsView.new(null)
			view.choice["load"] = load_id
			views.append(view)
		for case_id in PackMap.CASES:
			var view := PackMapView.new(null)
			view.case_id = case_id
			views.append(view)
		views.append(PackPowerView.new(null))
		views.append(PackLoadView.new(null))
		for view in views:
			view.show_build(build)
			for line in _texts(view).split("\n"):
				if bad_word.search(line) != null:
					found.append("%s: %s" % [view.name, line.left(80)])
			view.free()
		for row in PackTestReport.collect(session, catalog):
			var words := "%s %s %s" % [row["title"], row["value"], row["why"]]
			if bad_word.search(words) != null:
				found.append("Tests: %s" % words.left(100))
		out.append(_t("no inf or nan with %s" % str(figures), not session.cell_entries().is_empty() and found.is_empty(),
			"; ".join(found.slice(0, 4))))
	# Group 1 empty: its time limit comes at once, and the other groups still have their volts.
	var empty := _build(catalog, "five_inch")
	_type(empty, 0, 0, "soc", 0.0)
	var r := PackCells.picked(empty, "flight", PackCells.entries(empty))
	var volts: Array = r["groups"].map(func(g: Dictionary) -> float: return g["min_v"])
	out.append(_t("group 1 empty: every group's volts are a cell's", volts.all(func(v: float) -> bool: return v > 2.0 and v < 4.3), volts))
	return out


## The kept peak thrust is not another drone's: the same one at 2500 m, asked after it was asked at sea level.
static func _altitude(catalog: PartsCatalog) -> Array:
	var low := _build(catalog, "five_inch")
	var high := low.at_air(AirDensity.new(2500.0, 15.0))
	var scan := func(b: Build) -> float:
		var most := 0.0
		for i in 401:
			most = maxf(most, b.thrust_at_throttle_n(b.max_throttle_fraction() * i / 400.0))
		return most
	Build._peaks.clear()
	var at_sea := float(low.peak_thrust()["thrust_n"])
	var aloft := float(high.peak_thrust()["thrust_n"])
	var want: float = scan.call(high)
	return [_t("peak thrust at 2500 m is its own, not the sea level one", absf(aloft - want) < 1e-6 and aloft < at_sea * 0.9
		and absf(at_sea - float(scan.call(low))) < 1e-6, "%.2f at sea, %.2f aloft, %.2f by scan" % [at_sea, aloft, want])]


## Parts within 0.5% of each other reach their limit together on the map.
static func _map_tie() -> Array:
	var rows := func(second: float) -> Array:
		var make := func(id: String, name: String, share: float, group: Array) -> Dictionary:
			return {"id": id, "name": name, "share": share, "group": group, "all_time": false, "reason": "r", "seconds": 30.0}
		return [make.call("group0", "Cell group 1", 0.8, [0]), make.call("group1", "Cell group 2", 0.8 * second, [1]),
			make.call("plug", "XT60 plug", 0.3, [])]
	var together: String = PackMapView.first_words(rows.call(0.996))
	var apart: String = PackMapView.first_words(rows.call(0.99))
	var out: Array = [_t("0.4% apart: none is first", together.begins_with(
		"None is first to give up: Cell group 1 and Cell group 2 reach 80%"), together),
		_t("1% apart: the highest is", apart.begins_with("First to give up: Cell group 1,"), apart)]
	var lead: Array = rows.call(0.996)
	lead.push_front({"id": "pack_lead", "name": "Pack's own leads", "share": 0.9, "group": [], "all_time": false, "reason": "r", "seconds": 30.0})
	var cells := PackMapView.cells_words(lead)
	out.append(_t("and the cells line says the same of the cells", cells.begins_with("Of the cells: none is first, Cell group 1 and Cell group 2"), cells))
	return out


## The mapper's legs out of reach count at a current it does not draw; the Cells tab says why its two times differ.
static func _two_times(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for case in [["mapper", true], ["five_inch", false]]:
		var build := _build(catalog, case[0])
		_type(build, 0, 0, "mah", float(PackCells.layout(build)["mah"]) * 0.99)
		var view := PackCellsView.new(null)
		view.show_build(build)
		var said := view.find_child("TwoTimes", true, false) != null
		out.append(_t("%s: why the two times differ is said only where they can" % case[0], said == case[1], _texts(view).right(600)))
		view.free()
	return out


## A 4S pack beside a 6S: the four tabs say so and show no figure of the pack that does not exist.
static func _mismatched(catalog: PartsCatalog) -> Array:
	var session := DesignSession.default_for_class("five_inch")
	for part in catalog.list_category("battery"):
		if int((part["specs"] as Dictionary).get("cells", 0)) == 6:
			session.add_slot("battery#2", String(part["part_id"]))
			break
	var build := session.build(catalog)
	var figure := RegEx.create_from_string("[0-9](\\.[0-9]+)? ?(V|A|W|C|min|%|°C|mΩ)(?![a-zA-Z])")
	var out: Array = [_t("the fixture's packs do not match", build.pack_cells_mismatch)]
	for view in [PackPowerView.new(null), PackLoadView.new(null), PackCellsView.new(null), PackMapView.new(null)]:
		view.show_build(build)
		var shown := _texts(view)
		out.append(_t("mismatched packs: %s says so and gives no figure" % view.name, shown.contains("packs do not match")
			and figure.search(shown) == null, shown.left(300)))
		view.free()
	# The temperature line (Sheet, Power and Under load tabs), warm and cold.
	for temp_c in [25.0, 0.0]:
		session.set_pack_temp_c(temp_c)
		var ds := DesignSpace.new(session, catalog)
		ds.session = session
		ds._catalog = catalog
		var block := PackTempBlock.new(ds)
		var mine := ""
		for label in block.find_children("*", "Label", true, false):
			mine += (label as Label).text + "\n"
		out.append(_t("mismatched packs: the temperature line at %.0f C says so and gives no flight figure" % temp_c,
			mine.contains("packs do not match") and not mine.contains("flight ") and not mine.contains("thrust") and not mine.contains("V a cell"), mine))
		block.free()
		ds.free()
	return out


## X-Class at 0 C with one cell at 44 mOhm: the flight mix's 13 A takes it under its low voltage at once, the hover's 7 A does
## not. The tab, the warning and the Tests row say that and not that the drone cannot fly.
static func _low_from_takeoff(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "x_class")
	build.set_pack_temp_c(0.0)
	_type(build, 0, 0, "r_mohm", 44.0)
	var specs: Dictionary = build.battery["specs"]
	# The hover lasts the usable charge over its current.
	var minutes := 0.8 * PackCold.capacity_factor(build.battery, 0.0) * float(specs["mah"]) * 0.06 / PowerFigures.hover_draw_a(build)
	var warning := ""
	for w in PackCells.warnings(build):
		warning += w.message
	var view := PackCellsView.new(null)
	view.show_build(build)
	var places := {"the Cells tab": _texts(view), "the warning": warning,
		"the Tests tab": String(PackTestReport._cell_row(build)["value"])}
	view.free()
	var words := "Cell group 1 is under its low-voltage limit from take-off in the flight mix. The drone can still hover, for about "
	var out: Array = [_t("the X-Class fixture: no flight, a hover of over 20 min", PackCells.flight_share(build) == 0.0 and minutes > 20.0, minutes)]
	for place in places:
		var said: String = places[place]
		out.append(_t("%s says what is true of a cell low from take-off" % place, said.contains(words) and not said.contains("cannot fly")
			and not said.contains("nothing to give"), said))
		var got := said.get_slice("for about ", 1).to_float()
		out.append(_t("%s: and how long the hover lasts" % place, absf(got - minutes) <= 1.0, "%s, %s" % [got, minutes]))
	var dead := _build(catalog, "five_inch")
	_type(dead, 1, 0, "soc", 0.0)
	out.append(_t("a pack that cannot carry the hover still cannot fly, in the warning and the Tests tab",
		PackCells.warnings(dead)[0].message.contains("cannot fly on this pack, not even hover: cell group 2 has no charge")
		and String(PackTestReport._cell_row(dead)["value"]).contains("cannot fly on this pack, not even hover"), PackCells.warnings(dead)[0].message))
	return out


## The white dot marks the first part to give up, and is not drawn when two reach their limit together.
static func _tie_dot(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build := _build(catalog, "five_inch")
	_type(build, 1, 0, "r_mohm", float(PackCells.layout(build)["r"]) * 1300.0)
	for case in [[0.797, false], [0.7, true]]:
		var rows := PackMap.parts(build, "hover")
		var cells := rows.filter(func(r: Dictionary) -> bool: return not r["group"].is_empty())
		for r in rows:
			if not is_nan(r["share"]):
				r["share"] = 0.1
		cells[0]["share"] = 0.8
		cells[1]["share"] = case[0]
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not is_nan(a["share"]) and (is_nan(b["share"]) or a["share"] > b["share"]))
		var map := PackMap3D.new()
		map.show_map(build, rows)
		out.append(_t("shares 0.8 and %.3f: a white dot %s" % [case[0], "is drawn" if case[1] else "is not drawn"], (map._dot != null) == case[1], map._dot))
		map.free()
	return out


## The flight legs are solved once and kept on the build. After each kind of edit they must be what a build that was never
## asked before says, and not what was kept.
static func _kept_legs(catalog: PartsCatalog) -> Array:
	var edits := {
		"the temperature": func(b: Build) -> void: b.set_pack_temp_c(-5.0),
		"a payload": func(b: Build) -> void:
			b.payload_mass_g += 120.0
			b._recompute(),
		"the pack's resistance, no recompute": func(b: Build) -> void:
			b.battery = b.battery.duplicate(true)
			b.battery["specs"]["internal_r_ohm"] = float(b.battery["specs"]["internal_r_ohm"]) * 1.6,
		"the pack's rating": func(b: Build) -> void:
			b.battery = b.battery.duplicate(true)
			b.battery["specs"]["c_rating"] = 12.0
			b._recompute(),
		"the thrust, no recompute": func(b: Build) -> void: b.k_t *= 0.93,
		"the drag": func(b: Build) -> void:
			b.drag_field_m2 = Vector3(0.05, 0.05, 0.05)
			b._recompute(),
		"the motor": func(b: Build) -> void:
			b.motor = b.motor.duplicate(true)
			b.motor["specs"]["kv"] = float(b.motor["specs"]["kv"]) * 0.9
			b._recompute(),
	}
	var out: Array = []
	for temp in [25.0, 0.0]:
		for name in edits:
			var asked := _build(catalog, "five_inch", temp)
			var before := var_to_str(FlightLegs.legs(asked, Build.AT_NOMINAL, 2.0))
			edits[name].call(asked)
			# The throttle limits are the build's own older cache, emptied here for the edits made without a recompute.
			asked._throttle_limits.clear()
			asked._ceiling_rpm_cache = -1.0
			var fresh := _build(catalog, "five_inch", temp)
			edits[name].call(fresh)
			var now := var_to_str(FlightLegs.legs(asked, Build.AT_NOMINAL, 2.0))
			var want := var_to_str(FlightLegs.legs(fresh, Build.AT_NOMINAL, 2.0))
			out.append(_t("kept legs are dropped by %s at %.0f C" % [name, temp], now == want and now != before,
				"same as before" if now == before else now.left(160)))
	var build := _build(catalog, "five_inch", 0.0)
	build.flight_time_min()
	var held := not build.flight_legs.is_empty() and not build.flight_temps.is_empty()
	build._recompute()
	out.append(_t("a recompute empties the kept legs and temperatures",
		held and build.flight_legs.is_empty() and build.flight_temps.is_empty(), held))
	var wind := _build(catalog, "five_inch")
	out.append(_t("another wind is another flight", wind.flight_time_min(0.0) != wind.flight_time_min(8.0)))
	return out


static func _big(catalog: PartsCatalog) -> Build:
	var d := PackDesign.new()
	d.cell = CellLibrary.load_default().cells()[0]
	d.series = 14
	d.parallel = 6
	d.lead_awg = 8
	var build := _build(catalog, "heavy_lift_x4")
	build.battery = d.to_record()
	build._recompute()
	return build


static func _type(build: Build, s: int, c: int, field: String, value: float) -> void:
	build.cell_entries = PackCells.with_entry(build.cell_entries, PackCells.layout(build), s, c, field, value)


## Ties, one empty cell among six, and cells that can give nothing.
static func _uneven(catalog: PartsCatalog) -> Array:
	var out: Array = []
	# One of six cells empty: its group holds 5/6 of its charge and lands with 1/5 of a full group's left, so the flight is
	# (5/6 - 1/5) / (4/5) = 19/24 of the whole.
	var big := _big(catalog)
	var alike := big.flight_time_min()
	_type(big, 0, 0, "soc", 0.0)
	var share := PackCells.flight_share(big)
	out.append(_t("one empty cell of six leaves 19/24 of the flight", absf(share - 19.0 / 24.0) < 0.004, share))
	out.append(_t("and the flight time says so", absf(big.flight_time_min() - alike * 19.0 / 24.0) < 0.15,
		[big.flight_time_min(), alike]))
	var group: Dictionary = PackMap.parts(big, "hover").filter(func(row: Dictionary) -> bool: return row["id"] == "group0")[0]
	var other: Dictionary = PackMap.parts(big, "hover").filter(func(row: Dictionary) -> bool: return row["id"] == "group1")[0]
	out.append(_t("the map shows that group worked harder", float(group["share"]) > float(other["share"]),
		[group["share"], other["share"]]))
	var tie := _big(catalog)
	_type(tie, 1, 0, "r_mohm", float(PackCells.layout(tie)["r"]) * 1300.0)
	var r := PackCells.picked(tie, "flight", PackCells.entries(tie))
	var said := PackCellsView.verdict(r)
	out.append(_t("fourteen groups landing together: none is first", PackCells.sole_first(r) < 0
		and said.begins_with("None is first: 14 groups"), said))
	out.append(_t("and the lowest volts are named: group 2", said.contains("Lowest volts: cell group 2,"), said))
	# One group better than the rest: the thirteen alike are one line of figures, and still thirteen groups.
	var better := _big(catalog)
	_type(better, 1, 0, "mah", float(PackCells.layout(better)["mah"]) * 1.2)
	var rest := PackCells.picked(better, "flight", PackCells.entries(better))
	out.append(_t("thirteen alike groups first together: none is first", PackCells.sole_first(rest) < 0
		and PackCellsView.verdict(rest).begins_with("None is first: 13 groups"), PackCellsView.verdict(rest)))
	var weak := _build(catalog, "five_inch")
	_type(weak, 2, 0, "mah", float(PackCells.layout(weak)["mah"]) * 0.9)
	var one := PackCells.picked(weak, "flight", PackCells.entries(weak))
	out.append(_t("a group 10% short is first, alone", PackCells.sole_first(one) >= 0
		and PackCellsView.verdict(one).begins_with("First: cell group 3,"), PackCellsView.verdict(one)))
	var usual := _build(catalog, "five_inch").flight_time_min()
	for dead in [["soc", 0.0], ["r_mohm", 1.0e9]]:
		var build := _build(catalog, "five_inch")
		_type(build, 1, 0, dead[0], dead[1])
		var typed := PackCells.entries(build)
		var verdict := PackCellsView.verdict(PackCells.picked(build, "flight", typed))
		var effect := PackCellsView.effect_words(build, typed)
		out.append(_t("a dead cell (%s %s): the drone cannot fly" % dead, verdict.contains("cannot fly")
			and effect.contains("cannot fly") and PackCells.flight_share(build) == 0.0, [verdict, effect]))
		out.append(_t("with its time for cells all alike (%s)" % dead[0], effect.contains("%.1f min" % usual), effect))
		var negative := RegEx.create_from_string("-[0-9]")
		out.append(_t("and no negative volts (%s)" % dead[0], negative.search(verdict + effect) == null
			and PackCellsView.volts_words(-3.0) == "no volts", verdict))
	return out


## Full throttle in the cold: the draw rises to the printed current as the pack warms, and stays there.
static func _held(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build := _build(catalog, "mapper", 0.0)
	var s: Dictionary = build.battery["specs"]
	var printed := float(s["mah"]) / 1000.0 * float(s["c_rating"])
	var climb: Dictionary = PackLoadCases.rows(build)[3]["full"]["run"]
	out.append(_t("a cold mapper's climb ends at the printed %.0f A" % printed,
		absf(float(climb["end_a"]) - printed) < 0.001 * printed, climb["end_a"]))
	var free: float = build.draw_at_a(build.max_throttle_fraction(), float(climb["end_v"]) + float(climb["end_a"])
		* float(s["internal_r_ohm"]) * exp(3578.9 * (1.0 / (float(climb["temp_c"]) + 273.15) - 1.0 / 298.15)),
		float(s["internal_r_ohm"]) * exp(3578.9 * (1.0 / (float(climb["temp_c"]) + 273.15) - 1.0 / 298.15)))
	out.append(_t("with the motors not held back it would draw more", free > printed * 1.01, free))
	# The payload climb: thrust falls with the current, as a propeller's does (current about as thrust to the 3/2).
	var payload := DroneClass.payload_for("mapper")
	var row: Dictionary = PackLoadCases.rows(build, NAN, payload)[4]
	var one: Dictionary = row["full"]
	var end: Dictionary = one["run"]
	var volts := float(end["end_v"])
	var top := build.max_throttle_fraction()
	var flat_out := build.draw_at_a(top, volts, 0.0)
	var was := {"w": build.payload_w, "mass_g": build.payload_mass_g}
	build.apply_class_payload(payload)
	var motors := float(end["end_a"]) - build.payload_load_w() / volts
	var flat_lift: float = build.with_unrated_pack(func() -> float:
		return build.thrust_at_throttle_n(top, volts)) / build.weight_n()
	build.apply_class_payload(was)
	var want := flat_lift * pow(motors / flat_out, 2.0 / 3.0)
	out.append(_t("the held climb's thrust is the held current's", motors < flat_out * 0.99
		and absf(float(one["lift"]) - want) < 0.06 * want and float(one["lift"]) < flat_lift * 0.99,
		"lift %.3f, about %.3f from %.1f of %.1f A, %.3f flat out" % [one["lift"], want, motors, flat_out, flat_lift]))
	return out


## This file's own run at a steady current: Euler on the temperature and the slow drop, from a full pack at `air`.
## {floor_s (first time a cell is under `floor`, INF), peak_c (hottest)}.
static func _walk(q: Dictionary, beta: float, share: float, floor_v: float, amps: float, seconds: float, air: float) -> Dictionary:
	var charge := float(q["mah"]) * 3.6
	var dt := seconds / STEPS
	var ha := 10.0 * float(q["area_m2"])
	var capacity := float(q["mass_g"]) / 1000.0 * float(q["cp"])
	var model := BatteryModel.create(float(q["nominal_v"]), float(q["r"]), float(q["mah"]), int(q["cells"]), String(q["chemistry"]))
	var temp := air
	var slow := 0.0
	var peak := air
	for i in STEPS + 1:
		var t := dt * i
		var soc := 1.0 - amps * t / charge
		var inverse := 1.0 / (temp + 273.15) - 1.0 / 298.15
		var cold := exp(beta * inverse) if temp <= 25.0 else 0.5 + 0.5 * exp(3545.0 * inverse)
		var fast := float(q["r"]) * cold * (0.1562 * exp(-24.37 * soc) + 0.07446) / (0.1562 * exp(-24.37) + 0.07446)
		var deep := float(q["r"]) * cold * (0.3208 * exp(-29.14 * soc) + 0.04669) / (0.3208 * exp(-29.14) + 0.04669)
		model.used_mah = model.capacity_mah * (1.0 - soc)
		if (model.resting_voltage_v() - slow - amps * fast) / float(q["cells"]) < floor_v:
			return {"floor_s": t, "peak_c": peak}
		temp += (amps * (amps * fast + slow) - ha * (temp - air)) * dt / capacity
		slow += (amps * deep * share - slow) * dt / 31.0
		var rise := temp - air
		peak = maxf(peak, temp + (0.8 * clampf(rise / 20.0, 0.0, 1.0) if int(q["side"]) >= 3 else 0.0))
	return {"floor_s": INF, "peak_c": peak}


## "Can hold" where volts are the limit (a cold pack), by this file's own run: no cell under its limit until 20% is left.
static func _volts(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for case in [["five_inch", 0.0, 3545.0, 3.0, 0.85], ["toothpick", 0.0, 3545.0, 3.0, 0.85],
			["six_inch", 0.0, 3545.0, 3.0, 0.85], ["five_inch", -10.0, 3545.0, 3.0, 0.85]]:
		var build := _build(catalog, case[0], case[1])
		var pack := PackCanHold.fitted(build)
		var q: Dictionary = pack["inputs"]
		var air: float = case[1]
		var there := float(q["mah"]) * 3.6 * (1.0 - (1.0 - float(case[4])) * (25.0 - air) / 25.0)
		var share := float(q["slow_share"])
		var low := 1.0
		var high := 2000.0
		for _i in 22:
			var mid := (low + high) * 0.5
			if is_inf(float(_walk(q, case[2], share, case[3], mid, 0.8 * there / mid, air)["floor_s"])):
				low = mid
			else:
				high = mid
		out.append(_t("%s at %.0f C holds %.1f A on volts" % [case[0], air, low],
			absf(float(pack["voltage_a"]) - low) < 0.02 * low, pack["voltage_a"]))
	# The warm stock drones whose line said low voltage: heat comes first.
	for cls in ["six_inch", "seven_lr", "sub250_35"]:
		var build := _build(catalog, cls)
		var d := PackCanHold.drone(build)
		var q: Dictionary = d["pack"]["inputs"]
		var amps: float = d["states"]["full"]["amps"]
		var empty_s := float(q["mah"]) * 3.6 / amps
		var mine := _walk(q, 3545.0, float(q["slow_share"]), 3.0, amps, empty_s, 25.0)
		var hot_s := INF
		var low := 0.0
		var high := empty_s
		if float(_walk(q, 3545.0, float(q["slow_share"]), 0.0, amps, empty_s, 25.0)["peak_c"]) > 60.0:
			for _i in 20:
				var mid := (low + high) * 0.5
				if float(_walk(q, 3545.0, float(q["slow_share"]), 0.0, amps, mid, 25.0)["peak_c"]) > 60.0:
					high = mid
				else:
					low = mid
			hot_s = high
		out.append(_t("%s at 25 C: full throttle reaches the heat limit before 3.0 V" % cls,
			hot_s < float(mine["floor_s"]) and PackPowerView.limit_line(d).ends_with("Heat limits how long full throttle lasts."),
			"heat %.1f s, volts %.1f s, %s" % [hot_s, mine["floor_s"], PackPowerView.limit_line(d)]))
		out.append(_t("%s says that time" % cls, absf(float(d["states"]["full"]["hold"]["seconds"]) - hot_s) < 0.04 * hot_s,
			d["states"]["full"]["hold"]["seconds"]))
	return out


## Under 25 C the flight time takes the resistance at the pack's own average temperature in that flight.
static func _flight(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["x_class", "mapper"]:
		var build := _build(catalog, cls, 0.0)
		var minutes := build.flight_time_min()
		var trace := PackHeat.flight(build)
		var t: PackedFloat64Array = trace["t"]
		var average: PackedFloat64Array = trace["average"]
		var area := 0.0
		for i in range(1, t.size()):
			area += (average[i - 1] + average[i]) * 0.5 * (t[i] - t[i - 1])
		var mean := minf(area / float(t[t.size() - 1]), 25.0)
		var legs: Array = build.at_r_temp(mean, func() -> Array:
			return FlightLegs.legs(build, Build.AT_NOMINAL, 0.0))
		var amps := 0.0
		for leg in legs:
			amps += float(leg["fraction"]) * float(leg["amps"])
		var share := 0.95   # Li-ion at 0 C
		var want := 0.8 * share * float(build.battery["specs"]["mah"]) / 1000.0 / amps * 60.0
		out.append(_t("%s at 0 C: minutes at the flight's average %.0f C" % [cls, mean],
			mean > 5.0 and absf(minutes - want) < 0.01 * want, "%.2f, %.2f" % [minutes, want]))
		var cold_legs: Array = build.at_r_temp(0.0, func() -> Array:
			return FlightLegs.legs(build, Build.AT_NOMINAL, 0.0))
		var cold_amps := 0.0
		for leg in cold_legs:
			cold_amps += float(leg["fraction"]) * float(leg["amps"])
		var stayed := 0.8 * share * float(build.battery["specs"]["mah"]) / 1000.0 / cold_amps * 60.0
		build.set_pack_temp_c(25.0)
		var warm := build.flight_time_min()
		out.append(_t("%s: longer than a pack that stayed cold, no longer than 25 C less the cold charge" % cls,
			minutes > stayed * 1.05 and minutes <= warm * share * 1.001, "%.2f in %.2f..%.2f" % [minutes, stayed, warm * share]))
	var whoop := _build(catalog, "tiny_whoop")
	var chart := PackHeat.flight(whoop)
	out.append(_t("the tiny whoop's chart says its own flight time", PackFlightBlock.verdict(chart).contains(
		"%.1f min flight" % whoop.flight_time_min()), PackFlightBlock.verdict(chart)))
	return out


## 15% of a LiPo's charge is locked at 0 C: "20% left" is 20% of the other 85%, 0.32 of the rating.
static func _percent(catalog: PartsCatalog) -> Array:
	var sag := PackUnderLoad.sag(_build(catalog, "five_inch", 0.0))
	var got := [sag[0]["start_soc"], sag[1]["start_soc"], sag[2]["start_soc"]]
	return [_t("sag table columns at 0 C start at 1.00, 0.575 and 0.32 of the rating", absf(float(got[0]) - 1.0) < 1e-9
		and absf(float(got[1]) - 0.575) < 1e-9 and absf(float(got[2]) - 0.32) < 1e-9, got)]


## The 5 inch's 14 AWG main lead is rated 32 A for all the time and carries about 101 A: over, in a climb, but no figure
## says what 30 s does, so the cells are first to give up. In a hover the rating applies.
static func _map(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch")
	var climb := PackMap.parts(build, "climb")
	var words := PackMapView.first_words(climb)
	var lead: Dictionary = climb[0]
	var out: Array = [
		_t("the climb lists the lead first, to look at", lead["id"] != "group0" and lead["all_time"]
			and float(lead["share"]) > 2.5, lead),
		_t("and does not call it first to give up", String(PackMap.first_of(climb)["id"]) == "group0"
			and words.begins_with("Look at first") and words.contains("First to give up: 4 cell groups alike")
			or words.contains("First to give up: Cell group"), words),
		_t("the words say what is not known", words.contains("for 30 s is not known") and words.contains("all-the-time rating"), words),
	]
	var hover := PackMap.parts(build, "hover")
	out.append(_t("in a hover every rating applies", hover.all(func(r: Dictionary) -> bool: return not r["all_time"])
		and PackMapView.first_words(hover).begins_with("First to give up: %s" % hover[0]["name"]), PackMapView.first_words(hover)))
	return out


## A cell with its own cold capacity, 80% at 0 C: 0.90 at 12.5 C.
static func _cell_cold() -> Array:
	var record := {"specs": {"chemistry": "Li-ion", "cold_capacity_pct": 80}}
	return [_t("a cell's own cold capacity is used", absf(PackCold.capacity_factor(record, 0.0) - 0.8) < 1e-9
		and absf(PackCold.capacity_factor(record, 12.5) - 0.9) < 1e-9, PackCold.capacity_factor(record, 0.0))]


## Two packs: the lower of the two temperature limits, whichever is first.
static func _two_limits(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for limits in [[80.0, 60.0], [60.0, 80.0]]:
		var build := _build(catalog, "five_inch")
		var first: Dictionary = build.battery.duplicate(true)
		first["specs"]["limit_c"] = limits[0]
		var second: Dictionary = build.battery.duplicate(true)
		second["specs"]["limit_c"] = limits[1]
		build.battery = first
		build.battery_primary = first
		build.battery_extras = [second]
		var got: float = PackCanHold.fitted(build)["inputs"]["limit_c"]
		out.append(_t("packs limited at %.0f and %.0f C are held to 60" % limits, got == 60.0, got))
	return out


## "Time left" in a cold flight counts only the charge there is: 80% of 85% of the rating, less what is used.
static func _time_left(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch", 0.0)
	var model := build.battery_model()
	var mah := float(build.battery["specs"]["mah"])
	model.used_mah = 0.3 * mah
	var amps := build.average_flight_current_a(model.resting_voltage_v())
	var want := (0.8 * 0.85 - 0.3) * mah / 1000.0 / amps * 60.0
	var got := build.remaining_flight_time_min(model)
	return [_t("time left counts the cold charge", absf(got - want) < 1e-6, "%.3f, %.3f" % [got, want])]


static func _words(catalog: PartsCatalog) -> Array:
	var x := _build(catalog, "x_class")
	var hot: Array = x.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_hot_in_flight")
	var out: Array = [_t("the X-Class says its pack passes 60 C in its own flight", hot.size() == 1
		and String(hot[0].message).contains("60 °C"), hot)]
	out.append(_t("the 5 inch says no such thing", not _build(catalog, "five_inch").warnings().any(
		func(w: BuildWarning) -> bool: return w.id == &"pack_hot_in_flight")))
	var pack := PackCanHold.fitted(x)
	var at_once := PackCanHold.time_words(pack, {"by": PackCanHold.VOLTAGE, "seconds": 0.0})
	out.append(_t("no time at all reads \"at once\"", at_once == "a cell reaches 2.5 V at once", at_once))
	var line := ""
	var names := 0
	for ohm in [0.08, 0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.24]:
		var weak := _build(catalog, "five_inch")
		weak.battery = weak.battery.duplicate(true)
		weak.battery["specs"]["internal_r_ohm"] = ohm
		weak.set_pack_temp_c(25.0)
		names = FlightLegs.unflown(weak).size()
		if names >= 3 and weak.can_hover():
			line = PackLoadView.flight_time_line(weak)
			break
	out.append(_t("three or more legs are joined with one \"and\"", names >= 3
		and line.get_slice("cannot fly ", 1).get_slice(";", 0).count(" and ") == 1, line))
	return out


## A weather change in flight keeps the design's pack temperature, in the build and in the flying pack.
static func _weather() -> Array:
	var conditions := "user://fixes_conditions.json"
	var sites := "user://fixes_sites.json"
	for path in [conditions, sites]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var m: Node = load("res://src/scenes/main.tscn").instantiate()
	m.conditions_path = conditions
	m.sites_path = sites
	m.conditions_library = ConditionsLibrary.with_default()
	m.notification(Node.NOTIFICATION_READY)
	m.build.set_pack_temp_c(0.0)
	m.core = m.build.build_drone_core(SimRun.FREE_FLIGHT_PHYSICS)
	m.core.wind = m.wind
	m.apply_conditions_edit({"wind_speed_mps": 6.0, "temperature_c": 35.0})
	var got := [m.build.pack_temp_c, m.core.powertrain.battery.temp_c]
	m.free()
	return [_t("a weather change in flight keeps the pack at 0 C", got[0] == 0.0 and got[1] == 0.0, got)]
