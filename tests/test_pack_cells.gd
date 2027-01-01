class_name TestPackCells
extends RefCounted
## Battery item 7, cell by cell. Expected values are worked here from the figures typed in, not read back from PackCells.

const STOCK := ["tiny_whoop", "toothpick", "sub250_35", "cinewhoop_3", "four_inch", "five_inch", "six_inch", "seven_lr",
	"cinelifter", "mapper", "x_class", "heavy_lift_x4", "heavy_lift_x8"]


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack cells: " + name, ok, str(detail))


static func _build(catalog: PartsCatalog, cls: String) -> Build:
	return DesignSession.default_for_class(cls).build(catalog)


static func _with(build: Build, s: int, c: int, figures: Dictionary) -> Dictionary:
	var lay := PackCells.layout(build)
	var block := build.cell_entries
	for field in figures:
		block = PackCells.with_entry(block, lay, s, c, field, figures[field])
	build.cell_entries = block
	return lay


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_equal(catalog))
	out.append_array(_sums(catalog))
	out.append_array(_saved(catalog))
	out.append_array(_low_start(catalog))
	out.append_array(_cold_reserve(catalog))
	out.append_array(await _screen(tree))
	return out


## A load case "from 20% left" has 80% of the pack's charge gone: a group with 90% of the capacity has about a tenth of its charge left there (too little for a punch), and
## over four tenths from half (enough).
static func _low_start(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch")
	var lay := _with(build, 0, 0, {"mah": float(PackCells.layout(build)["mah"]) * 0.9})
	var ctx := PackCells.context(build)
	var got := PackCells.cases(build, ctx, PackCells.groups(lay, PackCells.entries(build)))
	return [_t("a punch from 20% left starts from 20%", got.get("punch low") != "" and got.get("punch full") == "", got)]


## At 0 °C 15% of a LiPo's charge is locked, and the reserve is a fifth of what is left: 0.8 x 0.85 of the rating is flown.
static func _cold_reserve(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, "five_inch")
	build.set_pack_temp_c(0.0)
	var ctx := PackCells.context(build)
	var lay: Dictionary = ctx["lay"]
	var r := PackCells.steady(ctx, PackCells.groups(lay, {}), 5.0, 0.0, true)
	var want := 0.8 * 0.85 * float(lay["mah"]) * 3.6 / 5.0
	return [_t("the cells' reserve counts the cold charge", r["why"] == PackCells.RESERVE and absf(float(r["first_s"]) - want) < 0.005 * want,
		[r["first_s"], want, r["why"]])]


## Every cell typed as the pack has it: no figure moves, on every stock drone.
static func _equal(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in STOCK:
		var build := _build(catalog, cls)
		var minutes := build.flight_time_min()
		var ids := build.warnings().map(func(w: BuildWarning) -> StringName: return w.id)
		var lay := PackCells.layout(build)
		for s in int(lay["series"]):
			_with(build, s, 0, {"mah": lay["mah"], "r_mohm": float(lay["r"]) * 1000.0, "soc": 100.0})
		out.append(_t("%s: equal cells change nothing" % cls, not PackCells.entries(build).is_empty()
			and PackCells.flight_share(build) == 1.0 and build.flight_time_min() == minutes
			and build.warnings().map(func(w: BuildWarning) -> StringName: return w.id) == ids,
			[PackCells.flight_share(build), minutes, build.flight_time_min()]))
	return out


static func _sums(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build := _build(catalog, "five_inch")
	var minutes := build.flight_time_min()
	var lay := PackCells.layout(build)
	out.append(_t("the 5 inch is 4S1P", lay["series"] == 4 and lay["parallel"] == 1, lay))
	_with(build, 1, 0, {"mah": float(lay["mah"]) * 0.9})
	# The weak group reaches 20% of its own charge after 90% of the time.
	out.append(_t("10% less capacity: 10% less flight", absf(build.flight_time_min() - 0.9 * minutes) < 0.004 * minutes,
		[build.flight_time_min(), minutes]))
	var r := PackCells.picked(build, "flight", PackCells.entries(build))
	var first: Dictionary = r["groups"][r["first"]]
	out.append(_t("group 2 is first, on its reserve", first["members"] == [1] and r["why"] == PackCells.RESERVE, [first["members"], r["why"]]))
	out.append(_t("a bad pack is warned about", build.warnings().any(func(w: BuildWarning) -> bool: return w.id == &"pack_cells")))
	out.append(_t("another pack's figures are not used", PackCells.entries(_other(build)).is_empty()))
	# A high-resistance group goes under the low limit while the pack's total looks fine.
	build.cell_entries = {}
	_with(build, 2, 0, {"r_mohm": float(lay["r"]) * 3000.0})
	r = PackCells.picked(build, "full", PackCells.entries(build))
	out.append(_t("a weak group is too low while the total is not", r["why"] == PackCells.LOW_V
		and r["group_v"] <= float(lay["floor_v"]) + 0.02 and r["pack_v"] > float(lay["floor_v"]) + 0.05,
		[r["why"], r["group_v"], r["pack_v"]]))
	out.append(_t("and the screen says both volts", PackCellsView.verdict(r).contains("%.2f V a cell" % r["pack_v"])
		and PackCellsView.verdict(r).contains("%.2f V" % r["group_v"]), PackCellsView.verdict(r)))
	# Two cells side by side, 10 and 5 mOhm, 30 A: they share it 10 A and 20 A.
	var ctx := PackCells.context(_build(catalog, "five_inch"))
	ctx["lay"] = {"series": 1, "parallel": 2, "mah": 1000.0, "r": 0.01, "lead": 0.0, "floor_v": 2.0, "id": "x"}
	var pair := PackCells.groups(ctx["lay"], {"1/2": {"r_mohm": 5.0}})
	var one := PackCells.run(ctx, pair, PackUnderLoad.steady(30.0), 0.001)
	out.append(_t("parallel cells share by resistance", absf(one["groups"][0]["peak_a"] - 20.0) < 0.05,
		one["groups"][0]["peak_a"]))
	# 1000 mAh at 10 A: 80% of it is gone after 288 s.
	ctx["lay"] = {"series": 1, "parallel": 1, "mah": 1000.0, "r": 0.001, "lead": 0.0, "floor_v": 2.0, "id": "x"}
	var plain := PackCells.steady(ctx, PackCells.groups(ctx["lay"], {}), 10.0, 0.0, true)
	out.append(_t("1000 mAh at 10 A is at its reserve after 288 s", absf(float(plain["first_s"]) - 288.0) < 0.5, plain["first_s"]))
	# A designed pack: its own leads are not part of any cell's resistance. 4S2P: four cells' worth, halved.
	var made := TestPackMap._designed(catalog)
	var made_lay := PackCells.layout(made)
	var cell_r: float = BatteryCard.design_cell(made.battery)["specs"]["r_mohm"]
	out.append(_t("a designed pack's leads are kept apart from its cells", absf(float(made_lay["r"]) * 1000.0 - cell_r) < 1e-6
		and made_lay["lead"] > 0.0 and absf(float(made_lay["lead"]) + cell_r / 1000.0 * 4.0 / 2.0 - float(made.battery["specs"]["internal_r_ohm"])) < 1e-9,
		[made_lay, cell_r]))
	# Only the resistance is off, so only the full-throttle warning can speak.
	var sagging := _build(catalog, "five_inch")
	_with(sagging, 0, 0, {"r_mohm": float(lay["r"]) * 5000.0})
	var said := PackCells.warnings(sagging)
	out.append(_t("a cell under its low limit at full throttle is warned about", said.size() == 1
		and said[0].message.contains("under its low limit after"), said.map(func(w: BuildWarning) -> String: return w.message)))
	out.append(_t("alike groups are worked once", PackCells.groups({"series": 14, "parallel": 6, "mah": 1.0, "r": 1.0}, {}).size() == 1))
	var bad := [PackCells.refusal("mah", 0.0), PackCells.refusal("r_mohm", -1.0), PackCells.refusal("soc", 101.0)]
	out.append(_t("impossible figures are refused in words", bad.all(func(w: String) -> bool: return w.ends_with("."))
		and PackCells.refusal("mah", 9999999.0) == "", bad))
	var far := PackCells.tolerance(_build(catalog, "five_inch"))
	# 1P: the weak cell is its group, so 5% less capacity is 5% less flight.
	out.append(_t("5 inch: capacity matters at 5%", far["mah"]["pct"] > 4.8 and far["mah"]["pct"] < 5.1, far["mah"]))
	out.append(_t("resistance: a rule is named", far["r"]["pct"] > 1.0 and far["r"]["why"] != "", far["r"]))
	var typical: float = PackCells.typical_block(lay)["cells"]["1/1"]["mah"]
	out.append(_t("typical spread is 1% short", absf(typical - 0.99 * float(lay["mah"])) < 0.01, typical))
	out.append(_t("designer advice: 6 side by side, 30%", PackCells.match_advice(6).contains("30%"), PackCells.match_advice(6)))
	return out


static func _other(build: Build) -> Build:
	var twin := _build(PartsCatalog.load_default(), "mapper")
	twin.cell_entries = build.cell_entries
	return twin


static func _saved(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	var lay := PackCells.layout(s.build(catalog))
	var block := PackCells.with_entry({}, lay, 0, 0, "mah", 900.0)
	out.append(_t("no entries: nothing written", not DesignFile.to_dict(s).has("cells")))
	s.set_cell_entries(block)
	var opened: Dictionary = DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(s))), catalog)
	out.append(_t("a design file keeps them, with no history", opened["ok"] and opened["session"].cell_entries() == block
		and not opened["session"].can_undo(), opened.get("reason", "")))
	var project := Project.from_dict({})
	project.drone_class = "five_inch"
	project.parts = s.selection.duplicate(true)
	OpCtx.sync_back(s, project, catalog)
	var again := Project.from_dict(JSON.parse_string(JSON.stringify(project.to_dict())))
	out.append(_t("a project keeps them, and its drone has them", again.cells == block
		and DesignSession.from_project(again).cell_entries() == block and again.to_build(catalog).cell_entries == block, again.cells))
	s.set_cell_entries(PackCells.with_entry(block, lay, 0, 0, "r_mohm", 12.0))
	s.undo()
	out.append(_t("one undo takes one entry back", s.cell_entries() == block, s.cell_entries()))
	s.undo()
	out.append(_t("and the next takes the first", s.cell_entries().is_empty()))
	s.redo()
	s.redo()
	out.append(_t("redo puts both back", s.cell_entries()["cells"]["1/1"] == {"mah": 900.0, "r_mohm": 12.0}, s.cell_entries()))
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
	ds.open_part_sheet("battery", "cells")
	for i in 4:
		await tree.process_frame
	var tab: PackCellsView = ds.part_sheet.tab("cells")
	var rows := func() -> int: return tab.find_child("Groups", true, false).get_child_count()
	out.append(_t("a row for each of 4 groups", rows.call() == 25, rows.call()))
	var equal_words := (tab.find_child("Verdict", true, false) as Label).text
	out.append(_t("alike groups: none is marked first", equal_words.begins_with("All groups alike: they reach a limit (down to its reserve) after ")
		and not tab.find_child("Groups", true, false).find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains("first")),
		equal_words))
	tab.type_figure("mah", "0")
	var refused := tab.find_child("Refused", true, false) as Label
	out.append(_t("0 mAh is refused on screen", refused != null and ds.session.cell_entries().is_empty()))
	var edit := tab.find_child("mah", true, false) as LineEdit
	edit.text = "1000"
	edit.text_submitted.emit("1000")
	for i in 4:
		await tree.process_frame
	out.append(_t("typing a capacity saves it", ds.session.cell_entries().get("cells", {}).get("1/1", {}).get("mah", 0.0) == 1000.0,
		ds.session.cell_entries()))
	var verdict := tab.find_child("Verdict", true, false) as Label
	out.append(_t("and the first group is named", verdict != null and verdict.text.begins_with("First: cell group 1"),
		"" if verdict == null else verdict.text))
	(tab.find_child("AllEqual", true, false) as Button).pressed.emit()
	for i in 4:
		await tree.process_frame
	out.append(_t("All equal clears them", ds.session.cell_entries().is_empty()))
	(tab.find_child("Typical", true, false) as Button).pressed.emit()
	for i in 4:
		await tree.process_frame
	out.append(_t("Typical spread fills one cell", ds.session.cell_entries().get("cells", {}).size() == 1))
	ds.open_part_sheet("battery", "power")
	for i in 4:
		await tree.process_frame
	var note := ds.part_sheet.tab("power").find_child("CellsNote", true, false) as Label
	out.append(_t("the Power tab says it treats cells alike", note != null and note.text.contains("all cells alike")))
	ds.session.set_cell_entries({})
	ds.open_part_sheet("battery", "power")
	for i in 4:
		await tree.process_frame
	out.append(_t("and says nothing with no entries", ds.part_sheet.tab("power").find_child("CellsNote", true, false) == null))
	shell.queue_free()
	await tree.process_frame
	return out
