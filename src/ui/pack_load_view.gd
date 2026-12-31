class_name PackLoadView
extends VBoxContainer
## The battery sheet's "Under load" tab: the voltage through full throttle and after it (PackUnderLoad), and the load cases
## (PackLoadCases). Every figure on it is an estimate and the tags say so.

const SAG_ROWS := [["rest_v", "At rest"], ["start_v", "Full throttle starts"], ["v10", "After 10 s"], ["v30", "After 30 s"],
	["off0", "Throttle cut at 30 s"], ["off10", "10 s after the cut"], ["off60", "1 min after"], ["rest_after_v", "Fully recovered"]]
const CHARGE_NAMES := ["Full", "Half used", "20% left"]
const TEMPS_C := [-10, 0, 10, 25, 40]
const CHART_SIZE := Vector2(340, 200)

var ds: DesignSpace
## The pack temperature the sag figures and chart are worked at. The load cases stay at 25 °C.
var temp_c := 25
var _build: Build


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "LoadTab"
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
	if not build.absent.is_empty():
		add_child(_line("Missing", "A motor, propeller, ESC, flight controller or battery is missing, so there is no load to work out.",
			LothalTheme.TEXT_MAIN))
		return
	var p := PackUnderLoad.pack_of(build)
	add_child(_heading("Sag and recovery"))
	add_child(_line("SagLead", "Volts per cell, full throttle from a rested pack. Low limit %.1f V." % float(p["floor_v"]),
		LothalTheme.TEXT_MUTED))
	add_child(_temp_row())
	var sag := PackUnderLoad.sag(build, temp_c)
	var side := HFlowContainer.new()
	side.name = "SagSide"
	side.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	side.add_theme_constant_override("v_separation", LothalTheme.SPACE_3)
	add_child(side)
	var grid := _grid("SagTable", 4)
	_cells(grid, [""] + CHARGE_NAMES, LothalTheme.TEXT_MUTED, [180, 90, 90, 90])
	for row in SAG_ROWS:
		var cells: Array = [row[1]]
		for one in sag:
			# A pack run flat has no voltage worth quoting at 30 s or after.
			var flat: bool = float(one["soc_after"]) <= 0.0 and not row[0] in ["rest_v", "start_v", "v10"]
			cells.append("flat" if flat else "%.2f V" % float(one[row[0]]))
		_cells(grid, cells, LothalTheme.TEXT_MAIN)
	var amps: Array = ["Current, start to 30 s"]
	var over: Array = ["Most throttle over %.1f V" % float(p["floor_v"])]
	for one in sag:
		var to := "flat" if float(one["soc_after"]) <= 0.0 else "%s A" % PowerFigures.amps_text(float(one["end_a"]))
		amps.append("%s to %s" % [PowerFigures.amps_text(float(one["start_a"])) + (" A" if to == "flat" else ""), to])
		over.append("%.0f%%" % (100.0 * float(one["throttle_ok"])))
	_cells(grid, amps, LothalTheme.TEXT_MAIN)
	_cells(grid, over, LothalTheme.TEXT_MAIN)
	side.add_child(grid)
	side.add_child(_chart(build, float(p["floor_v"])))
	var cap := PackLoadCases.cap_words(build)
	if cap != "":
		add_child(_line("Cap", cap, LothalTheme.TEXT_MUTED))

	add_child(_heading("Load cases"))
	var cases := _grid("CaseTable", 5)
	_cells(cases, ["Case", "Current", "V per cell", "Power", "Can the pack do it?"], LothalTheme.TEXT_MUTED,
		[140, 70, 130, 80, 220])
	for row in PackLoadCases.rows(build):
		var flies := float(row["amps"]) > 0.0
		var verdict := "Yes"
		if not (row["stops"] as Array).is_empty():
			verdict = "No: %s" % ", ".join(PackedStringArray(row["stops"]))
		elif not row["known"]:
			verdict = "Not calculated"
		_cells(cases, [row["name"], "%s A" % PowerFigures.amps_text(float(row["amps"])) if flies else "—",
			"%.2f to %.2f V" % [float(row["start_v"]), float(row["end_v"])] if flies else "—",
			"%.0f W" % float(row["power_w"]) if flies else "—", verdict], LothalTheme.TEXT_MAIN)
	add_child(cases)
	add_child(_line("CaseNote", "Hover and cruise run from full to %.0f%% left; punch and climb start full. Power is at the start." % [
		100.0 * (1.0 - Build.USABLE_CAPACITY_FRACTION)], LothalTheme.TEXT_MUTED))
	add_child(_line("FlightTime", flight_time_line(build), LothalTheme.TEXT_MAIN))

	var doc := DocSection.new()
	doc.name = "Basis"
	doc.add_paragraph("Estimates. A second, slower drop of %.2f × the resistance, about %.0f s to build and to clear (range %.1f to %.1f ×, %.0f to %.0f s), is taken from one small cell tested gently. No test of a drone pack was found. Resistance also rises when cold (a Li-ion fit, borrowed) and under 20%% charge (the same small cell). The app's resistance is taken as a short reading; where one was read over many seconds these volts read low. Load cases are at 25 °C." % [
		PackSag.SLOW_SHARE, PackSag.SLOW_TAU_S, PackSag.SHARE_RANGE[0], PackSag.SHARE_RANGE[1], PackSag.TAU_RANGE_S[0],
		PackSag.TAU_RANGE_S[1]])
	doc.add_sources([PackSag.SOURCE_URL])
	add_child(doc)


func _temp_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	row.add_child(Tpl.text("Pack temperature", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	var pick := OptionButton.new()
	pick.name = "Temperature"
	for t in TEMPS_C:
		pick.add_item("%d °C" % t)
	pick.select(TEMPS_C.find(temp_c))
	pick.item_selected.connect(func(i: int) -> void:
		temp_c = TEMPS_C[i]
		show_build.call_deferred(_build))
	row.add_child(pick)
	return row


func _chart(build: Build, floor_v: float) -> Control:
	var trace := PackUnderLoad.punch_trace(build, 1.0, temp_c)
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	var low := floor_v
	for point in trace:
		x.append(point.x)
		y.append(point.y)
		low = minf(low, point.y)
	var chart := PackCharts.new()
	chart.name = "PunchChart"
	chart.custom_minimum_size = CHART_SIZE
	chart.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chart.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chart.set_charts([{"title": "10 s punch from full, then 1 min", "x": x, "y": y, "y_min": floorf(low * 2.0) / 2.0,
		"y_max": ceilf(trace[0].y * 2.0) / 2.0, "unit": "V", "color": LothalTheme.ACCENT}])
	return chart


## The flight time, and the legs of it the pack cannot fly.
static func flight_time_line(build: Build) -> String:
	if not build.can_hover():
		return "Flight time: none, it cannot hover."
	var out := PackedStringArray(FlightLegs.unflown(build))
	var minutes := build.flight_time_min()
	if out.is_empty():
		return "Flight time %.1f min (estimate): the pack can fly every leg of it." % minutes
	if minutes <= 0.0:
		return "Flight time: none. The pack cannot fly any leg of the flight it is worked out on."
	return "Flight time %.1f min (estimate) leaves out %s: this pack cannot fly %s." % [minutes, " and ".join(out),
		"it" if out.size() == 1 else "them"]


func _heading(words: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	row.add_child(SectionHeading.new(words))
	var tag := SourceTag.new(SourceTag.ESTIMATE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(tag)
	return row


func _grid(grid_name: String, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	grid.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	return grid


func _cells(grid: GridContainer, words: Array, colour: Color, widths: Array = []) -> void:
	for i in words.size():
		var label := Tpl.text(String(words[i]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED if i == 0 else colour)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not widths.is_empty():
			label.custom_minimum_size = Vector2(float(widths[i]), 0)
		label.size_flags_vertical = Control.SIZE_FILL
		grid.add_child(label)


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label
