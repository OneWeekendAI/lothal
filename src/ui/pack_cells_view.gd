class_name PackCellsView
extends VBoxContainer
## The battery sheet's "Cells" tab (battery item 7): the builder's figures for single cells, a row for each series group, the
## first to reach a limit marked, and how far apart cells may be before it matters. The sums are PackCells.

const COLS := [["Group", 90], ["Entered", 300], ["Lowest", 90], ["Temp", 70], ["Time to its limit", 230]]

var ds: DesignSpace
const TWO_TIMES := "Why two times differ: the table uses the current really drawn; the flight time counts the current the legs out of reach would need."

## The group, cell and load picked on screen; not part of the design.
var choice := {"s": 0, "c": 0, "load": "flight"}
## Why the last figure typed was turned down ("" when it was not).
var refused := ""
var _build: Build


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "CellsTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	if ds != null and ds.session != null:
		ds.session.changed.connect(refresh)
		refresh()


func refresh() -> void:
	var build := ds.session.build(ds._catalog)
	if build != null:
		show_build(build)


func show_build(build: Build) -> void:
	_build = build
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	head.add_child(SectionHeading.new("Cell by cell"))
	var tag := SourceTag.new(SourceTag.ESTIMATE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(tag)
	add_child(head)
	if not build.pack_cells_mismatch and (not build.absent.is_empty() or not build.can_hover()):
		add_child(_line("Missing", "Nothing to work out until the drone has its parts and can hover.", LothalTheme.TEXT_MAIN))
		return
	if build.pack_cells_mismatch:
		add_child(_line("Missing", PackCells.MISMATCH_LINE, LothalTheme.TEXT_MAIN))
		return
	if not build.battery_extras.is_empty():
		add_child(_line("Missing", "Not calculated for more than one pack.", LothalTheme.TEXT_MAIN))
		return
	var lay := PackCells.layout(build)
	var series: int = lay["series"]
	var side: int = lay["parallel"]
	choice["s"] = clampi(choice["s"], 0, series - 1)
	choice["c"] = clampi(choice["c"], 0, side - 1)
	add_child(_line("Lead", "%dS%dP. The same current runs through every group; cells side by side share it. Flights in the simulator treat all cells alike." % [series, side],
		LothalTheme.TEXT_MUTED))
	var other: String = build.cell_entries.get("pack", lay["id"])
	if other != lay["id"]:
		add_child(_line("OtherPack", "Your cell figures were typed for another pack and are not used here.", LothalTheme.TEXT_MAIN))
	_entry_rows(build, lay)
	_results(build, lay)


func _entry_rows(build: Build, lay: Dictionary) -> void:
	var row := HFlowContainer.new()
	row.name = "Entry"
	row.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	row.add_child(_picker("Group", range(lay["series"]).map(func(i: int) -> String: return "Group %d" % (i + 1)), choice["s"], "s"))
	if int(lay["parallel"]) > 1:
		row.add_child(_picker("Cell", range(lay["parallel"]).map(func(i: int) -> String: return "Cell %d" % (i + 1)), choice["c"], "c"))
	var typed: Dictionary = PackCells.entries(build).get(PackCells.key_of(choice["s"], choice["c"]), {})
	for f in [["mah", "mAh", float(lay["mah"])], ["r_mohm", "mΩ", float(lay["r"]) * 1000.0], ["soc", "% charged", 100.0]]:
		var box := HBoxContainer.new()
		var edit := LineEdit.new()
		edit.name = f[0]
		edit.custom_minimum_size = Vector2(90, 0)
		edit.placeholder_text = BatteryCard.number(snappedf(f[2], 0.01))
		edit.text = BatteryCard.number(snappedf(float(typed[f[0]]), 0.01)) if typed.has(f[0]) else ""
		var shown := {"text": edit.text}
		var commit := func(_t := "") -> void:
			if edit.text != shown["text"]:
				shown["text"] = edit.text
				type_figure.call_deferred(f[0], edit.text)
		edit.text_submitted.connect(commit)
		edit.focus_exited.connect(commit)
		box.add_child(edit)
		box.add_child(Tpl.text(f[1], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
		row.add_child(box)
	add_child(row)
	if refused != "":
		add_child(_line("Refused", refused, LothalTheme.TEXT_MAIN))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	var typical := Button.new()
	typical.name = "Typical"
	typical.text = "Typical spread"
	typical.tooltip_text = "A matched pack: one cell a little weak. Replaces your cell figures."
	typical.pressed.connect(func() -> void: ds.session.set_cell_entries.call_deferred(PackCells.typical_block(lay)))
	buttons.add_child(typical)
	var equal := Button.new()
	equal.name = "AllEqual"
	equal.text = "All equal"
	equal.disabled = build.cell_entries.is_empty()
	equal.pressed.connect(func() -> void: ds.session.set_cell_entries.call_deferred({}))
	buttons.add_child(equal)
	buttons.add_child(_picker("Load", PackCells.CASES.map(func(k: String) -> String: return PackCells.CASE_NAMES[k]),
		PackCells.CASES.find(choice["load"]), "load"))
	add_child(buttons)


## One figure of the picked cell, as typed: "" takes it back, a figure no cell can have is refused in words.
func type_figure(field: String, text: String) -> void:
	var value := NAN
	refused = ""
	var words := text.strip_edges()
	if words != "":
		if not words.is_valid_float():
			refused = "That is not a number."
		else:
			value = words.to_float()
			refused = PackCells.refusal(field, value)
	if refused == "":
		var block := PackCells.with_entry(ds.session.cell_entries(), PackCells.layout(_build), choice["s"], choice["c"], field, value)
		if ds.session.set_cell_entries(block):
			return
	show_build(_build)


func _results(build: Build, lay: Dictionary) -> void:
	var typed := PackCells.entries(build)
	var r := PackCells.picked(build, choice["load"], typed)
	var rows: Array = []
	rows.resize(lay["series"])
	for gi in r["groups"].size():
		for s in r["groups"][gi]["members"]:
			rows[s] = [r["groups"][gi], gi]
	var grid := GridContainer.new()
	grid.name = "Groups"
	grid.columns = COLS.size()
	grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	grid.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	for col in COLS:
		var h := Tpl.text(col[0], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		h.custom_minimum_size = Vector2(col[1], 0)
		grid.add_child(h)
	for s in rows.size():
		var g: Dictionary = rows[s][0]
		var first: bool = rows[s][1] == PackCells.sole_first(r)
		var limit := "not before another group is flat"
		if not is_inf(float(g["limit_s"])):
			limit = "%s, %s" % [BatteryCard.duration(float(g["limit_s"])), g["why"]]
		if g["why"] == PackCells.CANNOT:
			limit = PackCells.CANNOT
		var words := ["%d%s" % [s + 1, "  ◆ first" if first else ""], entered_words(lay, typed, s),
			volts_words(float(g["min_v"])), "%.0f °C" % float(g["temp_c"]), limit]
		for i in words.size():
			var label := Tpl.text(words[i], LothalTheme.FONT_SIZE_BODY, LothalTheme.ACCENT if first else LothalTheme.TEXT_MAIN)
			label.custom_minimum_size = Vector2(COLS[i][1], 0)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			grid.add_child(label)
	add_child(grid)
	var stuck: bool = choice["load"] == "flight" and not typed.is_empty() and PackCells.flight_share(build) <= 0.0
	add_child(_line("Verdict", verdict(r, choice["load"], PackCells.no_flight_words(build, typed) if stuck else ""), LothalTheme.TEXT_MAIN))
	for s in int(lay["series"]):
		var even := even_words(lay, typed, s)
		if even != "":
			add_child(_line("Even%d" % (s + 1), even, LothalTheme.TEXT_MAIN))
	add_child(_line("RowNote", "Volts and temperature are the worst before the first group reaches its limit, from a full pack. A flight's limit is the 20% reserve of a group's own charge.",
		LothalTheme.TEXT_MUTED))
	if not typed.is_empty():
		add_child(_line("Effect", effect_words(build, typed), LothalTheme.TEXT_MAIN))
		if choice["load"] == "flight" and not FlightLegs.unflown(build).is_empty():
			add_child(_line("TwoTimes", TWO_TIMES, LothalTheme.TEXT_MUTED))

	add_child(SectionHeading.new("How far apart before it matters"))
	add_child(_line("Rule", PackCells.RULE, LothalTheme.TEXT_MUTED))
	var far := PackCells.tolerance(build)
	add_child(_line("FarMah", "Capacity: " + far_words(far["mah"], "less", PackCells.MAH_MAX_PCT), LothalTheme.TEXT_MAIN))
	add_child(_line("FarR", "Resistance: " + far_words(far["r"], "more", PackCells.R_MAX_PCT), LothalTheme.TEXT_MAIN))
	var doc := DocSection.new()
	doc.name = "Basis"
	doc.add_prose("Typical spread (estimate). " + PackCells.TYPICAL_WHY.trim_prefix("Estimate. "), 2)
	doc.add_prose("Each cell takes an even share of the pack's mass and surface; no heat passes between cells. Cells side by side share the current by their resistance and voltage.", 2)
	doc.add_sources([PackCells.SPREAD_URL])
	add_child(doc)


static func entered_words(lay: Dictionary, typed: Dictionary, s: int) -> String:
	var out := PackedStringArray()
	for c in int(lay["parallel"]):
		var e: Dictionary = typed.get(PackCells.key_of(s, c), {})
		if e.is_empty():
			continue
		var bits := PackedStringArray()
		for f in [["mah", "%s mAh"], ["r_mohm", "%s mΩ"], ["soc", "%s%% charged"]]:
			if e.has(f[0]):
				bits.append(f[1] % BatteryCard.number(snappedf(float(e[f[0]]), 0.01)))
		out.append(("cell %d: " % (c + 1) if int(lay["parallel"]) > 1 else "") + ", ".join(bits))
	if out.size() > 2:
		return "%s; and %d more cells" % ["; ".join(out.slice(0, 2)), out.size() - 2]
	return "; ".join(out) if not out.is_empty() else "as the pack"


static func volts_words(volts: float) -> String:
	return "%.2f V" % volts if volts > 0.0 else "no volts"


## For a group entered with different charges: where it starts, and the warning for a cell far below the rest. Else "".
static func even_words(lay: Dictionary, typed: Dictionary, s: int) -> String:
	var start := PackCells.group_start(lay, typed, s)
	if not start["uneven"]:
		return ""
	var out := "Group %d. %s" % [s + 1, PackCells.EVEN_WORDS % (100.0 * float(start["share"]))]
	if float(start["points"]) > PackCells.LOW_CELL_POINTS + 1e-6:
		out += " " + PackCells.LOW_CELL_WORDS
	return out


## `load_id` names the case: one the pack cannot give is not a drone that cannot fly, unless the flight is impossible at once.
## `no_flight` is PackCells.no_flight_words where the flight mix cannot start: it says whether the hover still can.
static func verdict(r: Dictionary, load_id := "flight", no_flight := "") -> String:
	if no_flight != "":
		return no_flight
	if int(r["first"]) < 0:
		return "No group reaches a limit."
	var g: Dictionary = r["groups"][r["first"]]
	var when := "%s after %s" % [r["why"], BatteryCard.duration(float(r["first_s"]))]
	if r["why"] == PackCells.CANNOT:
		var who := PackMap.group_name(g["members"])
		var after := "" if float(r["first_s"]) <= 0.0 else " after %s" % BatteryCard.duration(float(r["first_s"]))
		if load_id == "full":
			return "%s cannot give full throttle%s." % [who, after]
		if after == "":
			return "%s %s. The drone cannot fly on this pack." % [who, PackCells.CANNOT]
		return "%s cannot give the %s's current%s." % [who, "hover" if load_id == "hover" else "flight", after]
	if r["why"] == PackCells.RESERVE and float(r["first_s"]) <= 0.0:
		return "%s has no charge to fly on. The drone cannot fly on this pack." % PackMap.group_name(g["members"])
	if r["groups"].size() == 1:
		return "All groups alike: they reach a limit (%s) after %s, at %s a cell." % [r["why"],
			BatteryCard.duration(float(r["first_s"])), volts_words(float(r["group_v"]))]
	if PackCells.sole_first(r) >= 0:
		return "First: %s, %s. The pack's total then reads %s a cell; this group reads %s." % [
			PackMap.group_name(g["members"]).to_lower(), when, volts_words(float(r["pack_v"])),
			volts_words(float(r["group_v"]))]
	var together := 0
	for gi in PackCells.tied(r):
		together += r["groups"][gi]["members"].size()
	var lowest: Dictionary = g
	for other in r["groups"]:
		if float(other["min_v"]) < float(lowest["min_v"]):
			lowest = other
	return "None is first: %d groups reach a limit together (%s). Lowest volts: %s, %s." % [together, when,
		PackMap.group_name(lowest["members"]).to_lower(), volts_words(float(lowest["min_v"]))]


static func effect_words(build: Build, typed: Dictionary) -> String:
	var share := PackCells.flight_share(build)
	var alike := build.flight_time_min(Build.WIND_FROM_FIELD, false)
	var words := "Flight time %.1f min; with cells all alike %.1f min." % [build.flight_time_min(), alike]
	if share <= 0.0:
		return "%s With cells all alike it flies %.1f min." % [PackCells.no_flight_words(build, typed), alike]
	var punch := PackCells.punch_s(build, typed)
	if not is_inf(punch):
		words += " Full throttle takes a cell under its low limit after %.1f s." % punch
	return words


static func far_words(one: Dictionary, way: String, most: float) -> String:
	if is_inf(float(one["pct"])):
		return "one cell up to %.0f%% %s does not reach the rule." % [most, way]
	return "one cell %s%% %s (%s)." % [BatteryCard.number(snappedf(float(one["pct"]), 0.1 if float(one["pct"]) < 20.0 else 1.0)), way, one["why"]]


func _picker(node_name: String, items: Array, at: int, key: String) -> OptionButton:
	var pick := OptionButton.new()
	pick.name = node_name
	for item in items:
		pick.add_item(item)
	pick.select(at)
	pick.item_selected.connect(func(i: int) -> void:
		choice[key] = PackCells.CASES[i] if key == "load" else i
		refused = ""
		show_build.call_deferred(_build))
	return pick


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label
