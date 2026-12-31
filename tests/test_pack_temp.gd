class_name TestPackTemp
extends RefCounted
## The design's air and pack temperature: 25 °C changes nothing, the cold moves resistance and charge once, it is saved,
## undone, warned about and shown with the 25 °C figures beside it. Expected values are typed here.


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack temp: " + name, ok, str(detail))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_law())
	out.append_array(_read(catalog))
	out.append_array(_drone(catalog))
	out.append_array(_saved(catalog))
	out.append_array(await _screen(tree))
	return out


static func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


static func _law() -> Array:
	var cold := exp(log(3.0))
	return [
		_t("at 25 °C resistance is exactly the record's", PackCold.r_factor(25.0, "Li-ion") == 1.0 and PackCold.r_factor(25.0, "LiPo") == 1.0),
		_t("Li-ion is 3.0 x at 0 °C", _near(PackCold.r_factor(0.0, "Li-ion"), cold, 0.001), PackCold.r_factor(0.0, "Li-ion")),
		_t("LiPo is 2.97 x at 0 °C", _near(PackCold.r_factor(0.0, "LiPo"), 2.969, 0.002), PackCold.r_factor(0.0, "LiPo")),
		_t("warm: 0.78 and 0.64 x at 40 and 60 °C", _near(PackCold.r_factor(40.0, "LiPo"), 0.78, 0.006)
			and _near(PackCold.r_factor(60.0, "Li-ion"), 0.64, 0.006)),
		_t("the simulator's pack holds the same law", _rust(0.0, "Li-ion", 3.0) and _rust(0.0, "LiPo", 2.969)
			and _rust(60.0, "LiPo", 0.64)),
		_t("a cold take-off: nothing at 15 °C, a warning under it, a stronger one under 10",
			PackCold.warning_words(15.0) == "" and PackCold.warning_words(14.0).contains("warm it before take-off")
			and PackCold.warning_words(10.0).contains("warm it before take-off") and PackCold.warning_words(9.0).contains("do not take off"),
			[PackCold.warning_words(14.0), PackCold.warning_words(9.0)]),
	]


static func _rust(temp: float, chem: String, want: float) -> bool:
	var pack := BatteryModel.create(14.8, 0.02, 1000.0, 4, chem)
	pack.enable_field_realism(temp)
	return absf(pack.r_temp_factor() - want) < 0.006


## The share of current x resistance the slow drop adds, by how the resistance was read.
static func _read(catalog: PartsCatalog) -> Array:
	var lib := CellLibrary.load_default()
	var lipo := catalog.get_part("battery_4s_1500")
	var liion := catalog.get_part("mapper_battery_4s3p_15000_liion")
	var cell := lib.get_cell("cell_samsung_40t")
	var typed := liion.duplicate(true)
	typed["specs"]["internal_r_ohm"] = 0.05
	var cards: Array = [BatteryCard.for_cell(cell), BatteryCard.for_pack(liion), BatteryCard.for_pack(lipo)]
	var noted: Array = cards.map(func(c: BatteryCard) -> bool: return c.find_child("AcNote", true, false) != null)
	for c in cards:
		c.free()
	return [
		_t("a charger reading: 0.63", PackSag.share_of(lipo) == 0.63),
		_t("a shelf Li-ion pack, a DC reading or scaled from one: 0.35", PackSag.share_of(liion) == 0.35
			and PackSag.share_of(catalog.get_part("battery_4s_3000_liion")) == 0.35
			and PackSag.share_of(catalog.get_part("battery_6s_4000_liion")) == 0.35),
		_t("a 1 kHz cell: 0.63", PackSag.share_of(cell, true) == 0.63 and PackSag.reading_of(cell, true) == "AC"),
		_t("a resistance someone changed has no reading left: 0.63", PackSag.share_of(typed) == 0.63),
		_t("only the 1 kHz card says its real drop is probably larger", noted == [true, false, false], noted),
		_t("can hold is worked with the pack's share", PackCanHold.pack(liion)["inputs"]["slow_share"] == 0.35
			and PackCanHold.pack(lipo)["inputs"]["slow_share"] == 0.63),
	]


static func _build(catalog: PartsCatalog, id: String, temp: float) -> Build:
	var s := DesignSession.default_for_class(id)
	s.set_pack_temp_c(temp)
	return s.build(catalog)


static func _drone(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var warm := _build(catalog, "five_inch", 25.0)
	var cold := _build(catalog, "five_inch", 0.0)
	var r := float(warm.battery["specs"]["internal_r_ohm"])
	out.append(_t("5 inch at 25 °C: the record's resistance, 9.06 min", warm.pack_r_ohm() == r
		and _near(warm.flight_time_min(), 9.06, 0.005), [warm.pack_r_ohm(), warm.flight_time_min()]))
	out.append(_t("at 0 °C the pack is 2.97 x the resistance", _near(cold.pack_r_ohm(), r * 2.969, r * 0.002)))
	# LiPo holds 85% at 0 °C; the legs' current is the drone's own.
	var minutes := 0.8 * 0.85 * float(cold.battery["specs"]["mah"]) / cold.average_flight_current_a() * 0.06
	out.append(_t("flight time counts the cold charge once", _near(cold.flight_time_min(), minutes, 0.001)
		and cold.flight_time_min() < 0.87 * warm.flight_time_min(), [cold.flight_time_min(), minutes, warm.flight_time_min()]))
	var now := PackTempBlock.figures(cold)
	var was := PackTempBlock.figures(warm)
	out.append(_t("the punch is weaker cold", now["thrust"] < was["thrust"] and now["punch_v"] < was["punch_v"] - 0.1, [now, was]))
	# The simulator's pack: cold is a ceiling on the charge, never a faster drain.
	var sim := cold.battery_model()
	sim.enable_field_realism(0.0)
	var plain := warm.battery_model()
	plain.enable_field_realism(25.0)
	out.append(_t("the simulator drains no faster in the cold", sim.drain_multiplier(20.0) == plain.drain_multiplier(20.0)))
	sim.used_mah = sim.capacity_mah * 0.84
	var before := sim.below_cutoff(0.0)
	sim.used_mah = sim.capacity_mah * 0.86
	out.append(_t("and is flat at 85% of its charge", not before and sim.below_cutoff(0.0), [before, sim.below_cutoff(0.0)]))
	var ids: Array = _build(catalog, "five_inch", 12.0).warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cold")
	var strong: Array = _build(catalog, "five_inch", 5.0).warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cold")
	out.append(_t("the drone warns at 12 °C, harder at 5 °C, not at 25", ids.size() == 1 and strong.size() == 1
		and ids[0].severity == BuildWarning.Severity.CHARACTERISTIC and strong[0].severity == BuildWarning.Severity.LIMITING
		and warm.warnings().all(func(w: BuildWarning) -> bool: return w.id != &"pack_cold"), [ids.size(), strong.size()]))
	out.append(_t("and never blocks", _build(catalog, "five_inch", 5.0).can_hover()))
	return out


static func _saved(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	out.append(_t("25 °C is the default and is not written", s.pack_temp_c() == 25.0 and not DesignFile.to_dict(s).has("pack_temp_c")))
	out.append(_t("setting 25 again is no undo step", not s.set_pack_temp_c(25.0) and not s.can_undo()))
	s.set_pack_temp_c(0.0)
	var opened: Dictionary = DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(s))), catalog)
	out.append(_t("a design file keeps it, with no history", opened["ok"] and opened["session"].pack_temp_c() == 0.0
		and not opened["session"].can_undo(), opened.get("reason", "")))
	var project := Project.from_dict({})
	project.drone_class = "five_inch"
	project.parts = s.selection.duplicate(true)
	OpCtx.sync_back(s, project, catalog)
	var again := Project.from_dict(JSON.parse_string(JSON.stringify(project.to_dict())))
	out.append(_t("a project keeps it, and its drone is built cold", again.pack_temp_c() == 0.0
		and DesignSession.from_project(again).pack_temp_c() == 0.0 and again.to_build(catalog).pack_temp_c == 0.0,
		[again.pack_temp_c(), again.air]))
	out.append(_t("air density does not move", again.to_air().density_kg_m3() == Project.from_dict({}).to_air().density_kg_m3())
		if again.to_air().has_method("density_kg_m3") else _t("air is untouched", not again.air.has("temperature_c")))
	s.undo()
	out.append(_t("undo goes back to 25", s.pack_temp_c() == 25.0))
	s.redo()
	out.append(_t("redo goes forward to 0", s.pack_temp_c() == 0.0))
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
	for tab_id in ["sheet", "power", "load"]:
		ds.session.set_pack_temp_c(25.0)
		ds.open_part_sheet("battery", tab_id)
		for i in 4:
			await tree.process_frame
		var tab: Control = ds.part_sheet.tab(tab_id)
		var block := tab.find_child("PackTemp", true, false)
		out.append(_t("the %s tab has the control, at 25 with one line" % tab_id, block != null
			and block.find_child("TempNow", true, false) != null and block.find_child("TempReference", true, false) == null))
		if block == null:
			continue
		var pick := block.find_child("Temperature", true, false) as OptionButton
		pick.select(3)
		pick.item_selected.emit(3)
		for i in 4:
			await tree.process_frame
		block = ds.part_sheet.tab(tab_id).find_child("PackTemp", true, false)
		var now := (block.find_child("TempNow", true, false) as Label).text
		var was := block.find_child("TempReference", true, false) as Label
		out.append(_t("%s: picking 0 °C shows both, and warns" % tab_id, ds.session.pack_temp_c() == 0.0
			and now.begins_with("At 0 °C: flight") and was != null and was.text.begins_with("At 25 °C: flight 9.1 min")
			and block.find_child("ColdWarning", true, false) != null, [ds.session.pack_temp_c(), now]))
	shell.queue_free()
	await tree.process_frame
	return out
