class_name PackLoadView
extends VBoxContainer
## The battery sheet's "Under load" tab: the voltage through full throttle and after it (PackUnderLoad), the load cases
## (PackLoadCases) and one picked or typed case (PackCaseBlock). Every figure on it is an estimate and the tags say so.

const SAG_ROWS := [["rest_v", "At rest"], ["start_v", "Full throttle starts"], ["v10", "After 10 s"], ["v30", "After 30 s"],
	["off0", "Throttle cut at 30 s"], ["off10", "10 s after the cut"], ["off60", "1 min after"], ["rest_after_v", "Fully recovered"]]
const CHARGE_NAMES := ["Full", "Half used", "20% left"]
const TEMPS_C := [-10, 0, 10, 25, 40]

var ds: DesignSpace
## The pack temperature everything on the tab is worked at.
var temp_c := 25
var _choice := {"id": "punch"}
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
	add_child(_temp_row())
	add_child(_heading("Sag and recovery"))
	add_child(_line("SagLead", "Volts per cell, full throttle from a rested pack. Low limit %.1f V." % float(p["floor_v"]),
		LothalTheme.TEXT_MUTED))
	var sag := PackUnderLoad.sag(build, temp_c)
	var grid := _grid("SagTable", 4)
	_cells(grid, [""] + CHARGE_NAMES, LothalTheme.TEXT_MUTED, [180, 90, 90, 90])
	for row in SAG_ROWS:
		var cells: Array = [row[1]]
		for one in sag:
			# A pack run flat has no voltage worth quoting at 30 s or after.
			var flat: bool = one["flat"] and not row[0] in ["rest_v", "start_v", "v10"]
			cells.append("flat" if flat else "%.2f V" % float(one[row[0]]))
		_cells(grid, cells, LothalTheme.TEXT_MAIN)
	var amps: Array = ["Current, start to 30 s"]
	var over: Array = ["Most throttle over %.1f V" % float(p["floor_v"])]
	for one in sag:
		var to := "flat" if one["flat"] else "%s A" % PowerFigures.amps_text(float(one["end_a"]))
		amps.append("%s to %s" % [PowerFigures.amps_text(float(one["start_a"])) + (" A" if to == "flat" else ""), to])
		over.append("%.0f%%" % (100.0 * float(one["throttle_ok"])))
	_cells(grid, amps, LothalTheme.TEXT_MAIN)
	_cells(grid, over, LothalTheme.TEXT_MAIN)
	add_child(grid)
	var cap := PackLoadCases.cap_words(build)
	if cap != "":
		add_child(_line("Cap", cap, LothalTheme.TEXT_MUTED))

	add_child(_heading("Load cases"))
	var payload := DroneClass.payload_for(ds.session.drone_class) if ds != null and ds.session != null else {}
	var rows := PackLoadCases.rows(build, temp_c, payload)
	var cases := _grid("CaseTable", 3)
	cases.add_theme_constant_override("v_separation", LothalTheme.SPACE_3)
	_cells(cases, ["Case", "From full", "From 20% left"], LothalTheme.TEXT_MUTED, [170, 260, 260])
	for row in rows:
		if row.has("none"):
			_cells(cases, [row["name"], row["none"], ""], LothalTheme.TEXT_MAIN)
		else:
			_cells(cases, [row["name"], answer_text(row["full"], row["known"]), answer_text(row["low"], row["known"])],
				LothalTheme.TEXT_MAIN)
	add_child(cases)
	add_child(_line("CaseNote", "Volts are per cell. Hover and cruise run from full to 20% left. From 20%, after a hover: 30 s of each (the landing), or the same punch or climb.",
		LothalTheme.TEXT_MUTED))
	add_child(_line("FlightTime", flight_time_line(build), LothalTheme.TEXT_MAIN))
	add_child(_heading("One case"))
	add_child(PackCaseBlock.new(build, temp_c, rows, payload, _choice))

	var doc := DocSection.new()
	doc.name = "Basis"
	var share := float(PackCanHold.fitted(build)["inputs"]["slow_share"])
	var dc := share == PackSag.DC_SHARE
	var span: Array = PackSag.DC_SHARE_RANGE if dc else PackSag.SHARE_RANGE
	doc.add_prose("Estimates from one small cell's tests; no drone pack test was found. Expect the real pack to differ. " \
		+ ("A second, slower drop of %.2f × the resistance builds and clears in about %.0f s (range %.2f to %.2f ×, %.0f to %.0f s). " % [
			share, PackSag.SLOW_TAU_S, span[0], span[1], PackSag.TAU_RANGE_S[0], PackSag.TAU_RANGE_S[1]]) \
		+ ("It is smaller here because this pack's resistance was read over some seconds, which already holds part of it. " if dc else "") \
		+ "Resistance also rises when cold (a Li-ion fit, borrowed) and below a fifth of the charge (the same small cell). " \
		+ "The pack warms as it works; its resistance falls with it, to about 0.64 × at 60 °C (from three Li-ion cells, borrowed for LiPo). Heat is current times the whole drop; still air, except cruise, which is cooled by its airspeed.", 2)
	doc.add_sources([PackSag.SOURCE_URL])
	add_child(doc)


## One answer of a load case, on two lines: current, power and volts per cell start to end, then whether the pack can.
static func answer_text(one: Dictionary, known: bool) -> String:
	if one.get("cannot", false):
		return "No: this pack cannot give that current"
	var verdict := "Yes"
	if not (one["stops"] as Array).is_empty():
		verdict = "No: %s" % ", ".join(PackedStringArray(one["stops"]))
	elif not known:
		verdict = "Not calculated"
	if one.has("lift"):
		verdict += ". Thrust %.1f × weight" % float(one["lift"])
	if float(one["amps"]) <= 0.0:
		return verdict if one.has("run") == false else "No load\n%.2f V" % float(one["start_v"])
	var end := "flat" if float(one["empty_s"]) >= 0.0 else "%.2f V" % float(one["end_v"])
	return "%s A, %.0f W, %.2f to %s\n%s" % [PowerFigures.amps_text(float(one["amps"])), float(one["power_w"]),
		float(one["start_v"]), end, verdict]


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


## The flight time, and the legs of it the pack cannot fly.
static func flight_time_line(build: Build) -> String:
	if not build.can_hover():
		return "Flight time: none, it cannot hover."
	var out := PackedStringArray(FlightLegs.unflown(build))
	var minutes := build.flight_time_min()
	if out.is_empty():
		return "Flight time %.1f min (estimate): the pack can fly every leg of it." % minutes
	return "Flight time %.1f min (estimate). This pack cannot fly %s; %s still counted, at the current the thrust needs." % [
		minutes, " and ".join(out), "it is" if out.size() == 1 else "they are"]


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
