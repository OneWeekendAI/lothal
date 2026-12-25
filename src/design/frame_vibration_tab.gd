class_name FrameVibrationTab
extends VBoxContainer
## The frame sheet's Vibration tab (frame work item 10): ONE chart, Campbell-style, from `VibrationMap` (the back end). Across: throttle,
## hover to full. Up: frequency, on a log scale so a 25 Hz arm and a 600 Hz plate both read. Flat lines are the frame's modes, each with
## its figure and tag; the rising lines are what the motors and props drive (once and twice per turn, blade pass and its double). Where a
## rising line comes within the band of a flat one the chart shades a problem zone, and the list under it names each one in words. A mode
## that cannot be computed has no line: it is listed in grey with the reason, and never makes a zone. The band is the user's setting.

const CHART_H := 300
const BAND_STEP := 0.01

var ds: DesignSpace
var sheet: PartSheet
var map: Dictionary = {}
var band := VibrationMap.BAND_DEFAULT
var chart: VibrationChart
var band_input: SpinBox
var band_note: Label
var summary_label: Label
var list_box: VBoxContainer
var computes := 0
## Item 19: the grey block of a printed, moulded or unknown-material frame.
var printed_block: PrintedFrameBlock
var _stale := true
## Soft mounts under the FC and camera (item 11), fed the same map.
var mounts: MountIsolationPanel
var _scroll: ScrollContainer


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	band = ds.session.vibration_band()
	name = "FrameVibrationTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_scroll.add_child(body)
	summary_label = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	summary_label.name = "Summary"
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.custom_minimum_size = Vector2(80, 0)
	printed_block = PrintedFrameBlock.new(ds)
	printed_block.tab_id = "vibration"
	body.add_child(printed_block)
	body.add_child(summary_label)
	chart = VibrationChart.new()
	chart.name = "Chart"
	chart.custom_minimum_size = Vector2(320, CHART_H)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(chart)
	var band_row := HBoxContainer.new()
	band_row.name = "BandRow"
	band_row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	band_row.add_child(Tpl.text("Problem band, plus or minus", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	band_input = SpinBox.new()
	band_input.name = "Band"
	band_input.min_value = VibrationMap.BAND_MIN * 100.0
	band_input.max_value = VibrationMap.BAND_MAX * 100.0
	band_input.step = BAND_STEP * 100.0
	band_input.suffix = "%"
	band_input.value = band * 100.0
	band_input.value_changed.connect(func(v: float) -> void: set_band(v / 100.0))
	band_row.add_child(band_input)
	band_note = Tpl.text("Y" + VibrationMap.BAND_SOURCE.substr(1) + ".", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	band_note.name = "BandNote"
	band_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	band_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	band_note.custom_minimum_size = Vector2(80, 0)
	band_row.add_child(band_note)
	body.add_child(band_row)
	list_box = VBoxContainer.new()
	list_box.name = "Crossings"
	list_box.add_theme_constant_override("separation", 2)
	body.add_child(list_box)
	mounts = MountIsolationPanel.new()
	mounts.session = ds.session
	body.add_child(mounts)
	ds.session.changed.connect(_on_design_changed)


func _exit_tree() -> void:
	if ds != null and ds.session != null and ds.session.changed.is_connected(_on_design_changed):
		ds.session.changed.disconnect(_on_design_changed)


func is_showing() -> bool:
	return visible and (not is_inside_tree() or is_visible_in_tree())


## The sheet calls this each time the tab is brought to the front.
func on_shown() -> void:
	refresh()


func _on_design_changed() -> void:
	_stale = true
	if is_showing():
		refresh()


## The band as a fraction (the SpinBox's handler calls this; tests call it directly, since value_changed does not fire from code).
func set_band(fraction: float) -> void:
	var b := clampf(fraction, VibrationMap.BAND_MIN, VibrationMap.BAND_MAX)
	if is_equal_approx(b, band) and not _stale:
		return
	band = b
	ds.session.set_vibration_band(band)
	if not is_equal_approx(band_input.value, band * 100.0):
		band_input.set_value_no_signal(band * 100.0)
	_stale = true
	refresh()


## Works the map out again when stale, only while shown.
func refresh() -> void:
	if not is_showing():
		return
	printed_block.render(PrintedFrameBlock.doc_of(ds))
	if not _stale:
		return
	var saved := ds.session.vibration_band()
	if not is_equal_approx(saved, band):
		band = saved
		band_input.set_value_no_signal(band * 100.0)
	var build := ds.session.build(ds._catalog)
	map = VibrationMap.for_build(build, ds.session.frame_document(), band)
	computes += 1
	_stale = false
	chart.set_map(map)
	_show_list()
	mounts.set_build(build, map)


## The modes that share one frequency exactly (two identical plates) as one entry: [{label, hz, tag, ids}].
static func grouped_modes(modes: Array) -> Array:
	var out: Array = []
	for m in modes:
		if not bool(m.get("computed", false)):
			continue
		var hit := false
		for g in out:
			if absf(float(g["hz"]) - float(m["hz"])) <= 1.0e-6 * float(m["hz"]) and str(g["tag"]) == str(m["tag"]) \
					and bool(g["range"]) == bool(m.get("range", false)):
				g["labels"].append(m["label"])
				g["ids"].append(m["id"])
				hit = true
		if not hit:
			out.append({"labels": [m["label"]], "ids": [m["id"]], "hz": float(m["hz"]), "tag": str(m["tag"]),
				"hz_lo": float(m.get("hz_lo", m["hz"])), "hz_hi": float(m.get("hz_hi", m["hz"])), "range": bool(m.get("range", false))})
	for g in out:
		g["label"] = _join(g["labels"])
	return out


## The crossing lines, one per mode group and excitation (two identical plates say it once).
static func crossing_lines(m: Dictionary) -> Array:
	var groups := grouped_modes(m.get("modes", []))
	var out: Array = []
	var done := {}
	for c in m.get("crossings", []):
		var label := str(c["mode"])
		var key := str(c["mode_id"])
		for g in groups:
			if (g["ids"] as Array).has(c["mode_id"]):
				label = str(g["label"])
				key = str(g["ids"][0])
		key += "/" + str(c["excitation_id"])
		if done.has(key):
			continue
		done[key] = true
		var verb := "meet" if label.contains(" and ") else "meets"
		out.append(str(c["text"]).replace("%s meets" % c["mode"], "%s %s" % [label, verb]))
	return out


static func _join(parts: Array) -> String:
	if parts.size() <= 1:
		return str(parts[0]) if parts.size() == 1 else ""
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + str(parts[parts.size() - 1])


func _show_list() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	if not bool(map.get("known", false)):
		summary_label.text = "No chart: %s." % map.get("reason", "")
		return
	var lines := crossing_lines(map)
	summary_label.text = "%d problem zone%s from hover (%d %%) to full throttle, band plus or minus %d %%." % [
		lines.size(), "" if lines.size() == 1 else "s", roundi(float(map["hover_throttle"]) * 100.0), roundi(float(map["band"]) * 100.0)]
	if lines.is_empty():
		_line("No motor or prop speed comes within the band of a mode between hover and full throttle.", LothalTheme.TEXT_MUTED, "None")
	for i in lines.size():
		_line(str(lines[i]).substr(0, 1).to_upper() + str(lines[i]).substr(1) + ".", LothalTheme.TEXT_MAIN, "Crossing%d" % i)
	# A mode under once per turn at hover is passed only on the way up to hover, outside the hover-to-full range: said, not shaded.
	var hover_1x := float(map["hover_rpm"]) / 60.0
	for g in grouped_modes(map.get("modes", [])):
		if float(g["hz"]) < hover_1x * (1.0 - float(map["band"])):
			_line("%s (%s Hz) is below once per turn at hover (%s Hz): the props pass it only on the way up to hover." % [
				g["label"], VibrationChart.hz_text(float(g["hz"])), VibrationChart.hz_text(hover_1x)], LothalTheme.TEXT_MUTED, "Below%s" % str(g["ids"][0]).replace("_", ""))
	for i in (map.get("close", []) as Array).size():
		var cp: Dictionary = map["close"][i]
		var t := str(cp["text"])
		_line(t.substr(0, 1).to_upper() + t.substr(1) + ". Each mode here is worked out alone; how they couple is not modelled.", LothalTheme.TEXT_MUTED, "Close%d" % i)
	# A plate drawn as a range: why its support model is not sourced, on screen (it lived only in the code's comment).
	for md in map.get("modes", []):
		if bool(md.get("range", false)) and str(md.get("why_range", "")) != "" and VibrationMap.plant != "range_reason_hidden":
			_line("%s (%s to %s Hz): support model not sourced, %s." % [md["label"], VibrationChart.hz_text(float(md["hz_lo"])), VibrationChart.hz_text(float(md["hz_hi"])),
				md["why_range"]], LothalTheme.TEXT_MUTED, "Range%s" % str(md["id"]).replace("_", ""))
	for md in map.get("modes", []):
		if not bool(md.get("computed", false)) and VibrationMap.plant != "grey_not_listed":
			_line("%s: not computed, %s." % [md["label"], md["reason"]], LothalTheme.TEXT_FAINT, "Grey_%s" % str(md["id"]).replace("_", ""))
	_line(str(map.get("left_out", "")), LothalTheme.TEXT_FAINT, "LeftOut", LothalTheme.FONT_SIZE_SMALL)


func _line(s: String, ink: Color, node_name: String, font_size := LothalTheme.FONT_SIZE_BODY) -> void:
	var l := Tpl.text(s, font_size, ink)
	l.name = node_name
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(80, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_child(l)


## The texts the tab shows, for the tests (summary, list lines).
func shown_texts() -> Array:
	var out: Array = [summary_label.text]
	for c in list_box.get_children():
		if c is Label:
			out.append((c as Label).text)
	return out
