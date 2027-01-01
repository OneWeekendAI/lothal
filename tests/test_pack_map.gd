class_name TestPackMap
extends RefCounted
## Battery item 8, the battery map. Expected shares are worked here: wire = current over the printed chassis-wiring table,
## groups from the older whole-pack sums (PackLoadCases), which know nothing of PackCells or PackMap.

## Chassis-wiring amps by AWG, typed from the published table.
const TABLE_A := {1: 211.0, 2: 181.0, 4: 135.0, 6: 101.0, 8: 73.0, 10: 55.0, 12: 41.0, 14: 32.0, 16: 22.0, 18: 16.0, 20: 11.0, 22: 7.0,
	24: 3.5, 26: 2.2, 28: 1.4}


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack map: " + name, ok, str(detail))


static func _build(catalog: PartsCatalog, cls: String) -> Build:
	return DesignSession.default_for_class(cls).build(catalog)


static func _row(rows: Array, id: String) -> Dictionary:
	for row in rows:
		if row["id"] == id:
			return row
	return {}


## The plug is held against the highest current of the case, which in a cold climb is not the first: the pack warms.
static func _plug_current(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch")
	build.set_pack_temp_c(0.0)
	var ctx := PackCells.context(build)
	var seen: Array = []
	var motors := PackUnderLoad.at_throttle(build, build.max_throttle_fraction())
	var draw := func(v: float, r: float) -> float:
		var amps: float = motors.call(v, r)
		seen.append(amps)
		return amps
	PackCells.run(ctx, PackCells.groups(ctx["lay"], {}), draw, PackLoadCases.CLIMB_S, 0.0, build.field_wind_mps, false, true)
	var most: float = seen.max()
	var rating := float((HarnessChecks.connector_row(build)["specs"] as Dictionary)["continuous_a"])
	var share := float(_row(PackMap.parts(build, "climb"), "plug").get("share", NAN))
	return [_t("the plug's share is of the climb's highest current", most > float(seen[0]) * 1.01
		and absf(share * rating - most) < 1e-6 * most, "%.2f A at most, %.2f first, plug %.2f" % [most, seen[0], share * rating])]


static func _weak(build: Build, s: int, field: String, times: float) -> void:
	var lay := PackCells.layout(build)
	var whole: float = lay["mah"] if field == "mah" else float(lay["r"]) * 1000.0
	build.cell_entries = PackCells.with_entry({}, lay, s, 0, field, whole * times)


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_stock(catalog))
	out.append_array(_wires(catalog))
	out.append_array(_cells(catalog))
	out.append_array(_whole_case(catalog))
	out.append_array(_plug_current(catalog))
	out.append_array(_drawing(catalog))
	out.append_array(await _screen(tree))
	return out


## Every stock drone: the group share is the older sums' worst of volts, heat and printed current; joints never have a
## figure; typing every cell as the pack has it moves nothing.
static func _stock(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in TestPackCells.STOCK:
		var build := _build(catalog, cls)
		var p := PackUnderLoad.pack_of(build)
		var n: int = p["cells"]
		var held := PackCanHold.fitted(build)
		var floor_v: float = p["floor_v"]
		var cases := PackLoadCases.rows(build)
		var before := {}
		var far := PackedStringArray()
		var joints := true
		var sorted := true
		for i in PackMap.CASES.size():
			var id: String = PackMap.CASES[i]
			var rows := PackMap.parts(build, id)
			before[id] = rows
			var groups := rows.filter(func(r: Dictionary) -> bool: return not r["group"].is_empty())
			var load_run: Dictionary = cases[i]["full"]["run"]
			var soc := 1.0 - Build.USABLE_CAPACITY_FRACTION if id in ["hover", "cruise"] \
				else 1.0 - float(load_run["start_a"]) * float(cases[i]["seconds"][0]) / 3.6 / float(p["mah"])
			var rest := PackUnderLoad.resting_v(build, soc) / n
			var want := (rest - float(load_run["end_v"]) / n) / (rest - floor_v)
			want = maxf(want, float(load_run["peak_rise"]) / (float(held["inputs"]["limit_c"]) - build.pack_temp_c))
			want = maxf(want, float(load_run["start_a"]) / float(held["printed_a"]))
			var got: float = groups[0]["share"]
			if groups.size() != 1 or groups[0]["group"].size() != n or absf(got - want) > 0.04 * maxf(want, 0.5):
				far.append("%s: %.3f, expected %.3f" % [id, got, want])
			joints = joints and is_nan(_row(rows, "joints")["share"])
			for k in rows.size() - 1:
				sorted = sorted and (is_nan(rows[k + 1]["share"]) or rows[k]["share"] >= rows[k + 1]["share"])
		out.append(_t("%s: groups match the whole-pack sums" % cls, far.is_empty(), far))
		out.append(_t("%s: joints are not calculated, closest to its limit first" % cls, joints and sorted))
		var lay := PackCells.layout(build)
		for s in n:
			for f in [["mah", lay["mah"]], ["r_mohm", float(lay["r"]) * 1000.0], ["soc", 100.0]]:
				build.cell_entries = PackCells.with_entry(build.cell_entries, lay, s, 0, f[0], f[1])
		var same := not PackCells.entries(build).is_empty()
		for id in PackMap.CASES:
			same = same and str(PackMap.parts(build, id)) == str(before[id])
		out.append(_t("%s: equal cells change nothing" % cls, same))
	return out


static func _wires(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["five_inch", "mapper", "heavy_lift_x8"]:
		var build := _build(catalog, cls)
		var amps := PowerFigures.hover_draw_a(build)
		var rows := PackMap.parts(build, "hover")
		var segments := HarnessChecks.segments(build)
		var main: float = amps / TABLE_A[segments[0]["awg"]]
		var motor: float = amps / build.motor_count() / TABLE_A[segments[1]["awg"]]
		out.append(_t("%s: hover current over the wire table" % cls, absf(_row(rows, "main_lead")["share"] - main) < 1e-6
			and absf(_row(rows, "motor_lead")["share"] - motor) < 1e-6, [_row(rows, "main_lead"), main, _row(rows, "motor_lead"), motor]))
		var plug := amps / float(HarnessChecks.connector_row(build)["specs"]["continuous_a"])
		out.append(_t("%s: hover current over the plug's rating" % cls, absf(_row(rows, "plug")["share"] - plug) < 1e-6, [_row(rows, "plug"), plug]))
		# 10 s is longer than the 5 s the wire's punch figure is for.
		var full: float = PackLoadCases.rows(build)[2]["full"]["amps"]
		var punch: float = _row(PackMap.parts(build, "punch"), "main_lead")["share"]
		out.append(_t("%s: a 10 s punch uses the all-the-time rating" % cls, absf(punch - full / TABLE_A[segments[0]["awg"]]) < 0.02 * punch, [punch, full]))
	out.append(_t("a 5 s punch may use the wire's punch figure", absf(float(PackMap._wire("x", "X", 14, 100.0, 5.0)["share"])
		- 100.0 / WireGauge.burst_a(14)) < 1e-6 and absf(float(PackMap._wire("x", "X", 14, 16.0, 30.0)["share"]) - 0.5) < 1e-6))
	var shelf := _build(catalog, "five_inch")
	out.append(_t("a shelf pack's own leads are not calculated", is_nan(_row(PackMap.parts(shelf, "climb"), "pack_lead")["share"])))
	var made := _designed(catalog)
	var lead := _row(PackMap.parts(made, "hover"), "pack_lead")
	out.append(_t("a designed pack's own leads are: 14 AWG, 32 A", absf(lead["share"] - PowerFigures.hover_draw_a(made) / 32.0) < 1e-6
		and lead["name"].contains("14 AWG"), lead))
	shelf.battery_extras = [shelf.battery]
	out.append(_t("two packs: nothing is made up", PackMap.parts(shelf, "climb").is_empty()))
	return out


static func _designed(catalog: PartsCatalog) -> Build:
	var d := PackDesign.new()
	d.cell = CellLibrary.load_default().cells()[0]
	d.series = 4
	d.parallel = 2
	d.lead_awg = 14
	var build := _build(catalog, "five_inch")
	build.battery = d.to_record()
	return build


static func _cells(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["five_inch", "mapper", "heavy_lift_x8"]:
		var build := _build(catalog, cls)
		var alike: float = _row(PackMap.parts(build, "climb"), "group0")["share"]
		_weak(build, 2, "mah", 0.9)
		var groups := PackMap.parts(build, "climb").filter(func(r: Dictionary) -> bool: return not r["group"].is_empty())
		out.append(_t("%s: 10%% less capacity puts group 3 above the others" % cls, groups.size() == 2 and groups[0]["group"] == [2]
			and groups[0]["share"] > alike * 1.03, [groups, alike]))
		_weak(build, 1, "r_mohm", 10.0)
		var rows := PackMap.parts(build, "climb")
		var bad := _row(rows, "group1")
		var said := PackMapView.first_words(rows)
		out.append(_t("%s: a cell of ten times the resistance is over its limit" % cls, bad["group"] == [1] and bad["share"] > 1.01
			and PackMapView.share_words(bad).ends_with("over its limit"), bad))
		# A lead over its all-the-time rating is listed to look at, and the cells are still the first to give up.
		out.append(_t("%s: the first to give up is Cell group 2" % cls, said.contains("First to give up: Cell group 2,")
			and said.ends_with("That is over the limit."), said))
	# A 1500 mAh cell printed 100C is due 150 A; the same print on a cell 10% short is 135 A: the share grows by 1/0.9.
	var five := _build(catalog, "five_inch")
	var base: float = _row(PackMap.parts(five, "punch"), "group0")["share"]
	_weak(five, 0, "mah", 0.9)
	var short: float = _row(PackMap.parts(five, "punch"), "group0")["share"]
	out.append(_t("a cell 10% short is due 10% less current", absf(short / base - 1.0 / 0.9) < 0.005, [base, short]))
	var names := [PackMap.group_name([1]), PackMap.group_name([0, 2, 3]), PackMap.group_name(range(1, 12))]
	out.append(_t("groups are named in words", names == ["Cell group 2", "Cell groups 1, 3 and 4", "11 cell groups alike"], names))
	return out


## The whole case counts: a pack under its low limit at once still warms for the full 30 s, and a flight ends at the first
## group's reserve.
static func _whole_case(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ctx := PackCells.context(_build(catalog, "five_inch"))
	ctx["lay"] = {"series": 1, "parallel": 1, "mah": 5000.0, "r": 0.01, "lead": 0.0, "floor_v": 4.19, "id": "x"}
	var one := PackCells.groups(ctx["lay"], {})
	var cut := PackCells.run(ctx, one, PackUnderLoad.steady(50.0), 30.0)
	var whole := PackCells.run(ctx, one, PackUnderLoad.steady(50.0), 30.0, 0.0, 0.0, false, true)
	out.append(_t("a case is played to its end", cut["groups"][0]["share_h"] < 0.01 and whole["groups"][0]["share_h"] > 0.01
		and whole["first_s"] == 0.0, [cut["groups"][0]["share_h"], whole["groups"][0]["share_h"]]))
	# 1000 mAh beside 2000 mAh, 10 A: the small one is at 20% after 288 s; the big one has then used 800 of 2000.
	ctx["lay"] = {"series": 2, "parallel": 1, "mah": 1000.0, "r": 0.001, "lead": 0.0, "floor_v": 2.0, "id": "x"}
	var pair := PackCells.groups(ctx["lay"], {"2/1": {"mah": 2000.0}})
	var flight := PackCells.steady(ctx, pair, 10.0, 0.0, true, true)
	var soc: float = flight["groups"][1]["cells"][0]["soc"]
	out.append(_t("a flight ends at the first group's reserve", absf(flight["first_s"] - 288.0) < 2.0 and absf(soc - 0.6) < 0.01, [flight["first_s"], soc]))
	return out


static func _drawing(catalog: PartsCatalog) -> Array:
	var out: Array = []
	out.append(_t("colours: grey, ramp, pink", PackMap3D.colour_of(NAN) == StrengthMapCanvas.UNCHECKED_FILL
		and PackMap3D.colour_of(0.5) == StrengthMapCanvas.ramp(0.5) and PackMap3D.colour_of(1.0) == StrengthMapCanvas.ramp(1.0)
		and PackMap3D.colour_of(1.02) == StrengthMapCanvas.OVER))
	for cls in ["five_inch", "heavy_lift_x8", "designed"]:
		var build := _designed(catalog) if cls == "designed" else _build(catalog, cls)
		_weak(build, 0, "r_mohm", 10.0)
		var rows := PackMap.parts(build, "climb")
		var map := PackMap3D.new()
		map.size = Vector2(520, 250)
		map.show_map(build, rows)
		var n: int = PackCells.layout(build)["series"]
		var side: int = PackCells.layout(build)["parallel"]
		var groups := map.pieces.filter(func(p: Dictionary) -> bool: return p["part"] == "group")
		var joints := map.pieces.filter(func(p: Dictionary) -> bool: return p["part"] == "joints")
		out.append(_t("%s: every cell or group is drawn, a joint between each two" % cls, groups.size() == n * side and joints.size() == n - 1,
			[groups.size(), joints.size()]))
		var painted := {}
		for node in map._root.get_children():
			painted[(node as MeshInstance3D).material_override.albedo_color] = true
		out.append(_t("%s: the bad group is pink, the joints grey" % cls, painted.has(StrengthMapCanvas.OVER)
			and painted.has(StrengthMapCanvas.UNCHECKED_FILL), painted.keys()))
		var frame := Rect2(Vector2.ZERO, map.size)
		var inside := true
		for i in 8:
			inside = inside and frame.has_point(map.screen_of(map._box.get_endpoint(i)))
		out.append(_t("%s: the whole pack is in the picture" % cls, inside))
		var room: float = absf(map.screen_of(groups[-1]["at"]).x - map.screen_of(groups[0]["at"]).x) / (n - 1)
		out.append(_t("%s: group numbers have room" % cls, room >= 15.0, room))
		map.free()
	return out


static func _screen(tree: SceneTree) -> Array:
	var out: Array = []
	var shell := DesignApp.new()
	tree.root.add_child(shell)
	for i in 4:
		await tree.process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	for i in 20:
		await tree.process_frame
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("battery", "map")
	for i in 4:
		await tree.process_frame
	var tab: PackMapView = ds.part_sheet.tab("map")
	var said := func() -> Array: return tab.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	var pick := tab.find_child("Case", true, false) as OptionButton
	out.append(_t("opens on the 30 s full climb", pick.get_item_text(pick.selected) == "30 s full climb"))
	var build := ds.session.build(ds._catalog)
	var rows := PackMap.parts(build, "climb")
	var words: Array = said.call()
	out.append(_t("the first to give up is named", words.has(PackMapView.first_words(rows)), words))
	var listed := rows.all(func(r: Dictionary) -> bool: return words.has(r["name"]) and words.has(PackMapView.share_words(r)))
	out.append(_t("the list says every part in words", listed and words.has("not calculated")))
	out.append(_t("a shelf pack's layout is said to be assumed", words.any(func(w: String) -> bool: return w.begins_with(PackMapView.SHELF_NOTE))))
	out.append(_t("tagged an estimate", words.has("estimate"), words))
	out.append(_t("a lead over its rating does not hide the cells", words.any(func(w: String) -> bool: return w.contains("First to give up: Cell group")), words))
	pick.select(0)
	pick.item_selected.emit(0)
	for i in 4:
		await tree.process_frame
	out.append(_t("picking hover shows hover", said.call().has(PackMapView.first_words(PackMap.parts(build, "hover")))))
	var block := PackCells.with_entry({}, PackCells.layout(build), 0, 0, "r_mohm", float(PackCells.layout(build)["r"]) * 10000.0)
	tab.case_id = "climb"
	ds.session.set_cell_entries(block)
	for i in 4:
		await tree.process_frame
	out.append(_t("a bad cell reaches the map", (tab.find_child("First", true, false) as Label).text.contains("First to give up: Cell group 1,"),
		(tab.find_child("First", true, false) as Label).text))
	shell.queue_free()
	await tree.process_frame
	return out
