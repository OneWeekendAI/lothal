class_name PackCaseBlock
extends VBoxContainer
## One load case on the "Under load" tab: pick a case, or type a current and a time. Its figures from a full pack and from
## the reserve, and the chart of it. What is typed is used as typed; only a non-number or a negative is turned away.

const OWN := "own"
const CHART_SIZE := Vector2(340, 200)

var _build: Build
var _temp_c := 25.0
var _rows: Array = []
var _class_payload: Dictionary = {}
## Kept by the view across redraws: {id, amps (text), seconds (text)}.
var choice: Dictionary
var _pick: OptionButton
var _amps: LineEdit
var _seconds: LineEdit
var _result: VBoxContainer


func _init(build: Build, temp_c: float, rows: Array, class_payload: Dictionary, p_choice: Dictionary) -> void:
	name = "CaseBlock"
	_build = build
	_temp_c = temp_c
	_rows = rows.filter(func(r: Dictionary) -> bool: return not r.has("none"))
	_class_payload = class_payload
	choice = p_choice
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var entry := HFlowContainer.new()
	entry.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	entry.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	add_child(entry)
	_pick = OptionButton.new()
	_pick.name = "CasePick"
	for row in _rows:
		_pick.add_item(row["name"])
	_pick.add_item("Your own")
	entry.add_child(_pick)
	_amps = _field(entry, "Amps", "Current, A")
	_seconds = _field(entry, "Seconds", "Time, s")
	var go := Button.new()
	go.name = "WorkOut"
	go.text = "Work it out"
	go.pressed.connect(_own)
	entry.add_child(go)
	_result = VBoxContainer.new()
	_result.name = "CaseResult"
	_result.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_result)
	_pick.item_selected.connect(func(i: int) -> void:
		choice["id"] = OWN if i >= _rows.size() else String(_rows[i]["id"])
		if choice["id"] == OWN:
			_own()
		else:
			_show_case())
	var at := _rows.size() if choice.get("id", "") == OWN else maxi(_index_of(String(choice.get("id", "punch"))), 0)
	_pick.select(at)
	if at == _rows.size():
		_amps.text = choice.get("amps", "")
		_seconds.text = choice.get("seconds", "")
		_own()
	else:
		_show_case()


func _field(into: Control, field_name: String, words: String) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	row.add_child(Tpl.text(words))
	var edit := LineEdit.new()
	edit.name = field_name
	edit.custom_minimum_size = Vector2(90, 0)
	edit.text_submitted.connect(func(_t: String) -> void: _own())
	row.add_child(edit)
	into.add_child(row)
	return edit


func _index_of(id: String) -> int:
	for i in _rows.size():
		if _rows[i]["id"] == id:
			return i
	return -1


func _show_case() -> void:
	var row: Dictionary = _rows[maxi(_index_of(String(choice.get("id", "punch"))), 0)]
	var amps := float(row["full"]["amps"])
	_amps.text = PowerFigures.amps_text(amps)
	_seconds.text = "%.0f" % float(row["seconds"][0])
	_draw_result(String(row["name"]), row["full"], row["low"], float(row["seconds"][0]))


## The typed current and time, or why they cannot be used.
static func typed(amps_text: String, seconds_text: String) -> Dictionary:
	var out := {}
	for pair in [["amps", "Current", amps_text], ["seconds", "Time", seconds_text]]:
		var s := String(pair[2]).strip_edges()
		if not s.is_valid_float() or not is_finite(s.to_float()):
			return {"error": "%s is not a number." % pair[1]}
		if s.to_float() < 0.0:
			return {"error": "%s cannot be below zero." % pair[1]}
		out[pair[0]] = s.to_float()
	return out


func _own() -> void:
	choice.merge({"id": OWN, "amps": _amps.text, "seconds": _seconds.text}, true)
	_pick.select(_rows.size())
	var got := typed(_amps.text, _seconds.text)
	if got.has("error"):
		_clear()
		_result.add_child(_line("CaseError", got["error"], LothalTheme.TEXT_MAIN))
		return
	var from := PackLoadCases.starts(_build, _temp_c)
	var seconds: float = got["seconds"]
	_draw_result("Your own", PackLoadCases.answer(_build, got["amps"], seconds, from[0], _temp_c),
		PackLoadCases.answer(_build, got["amps"], seconds, from[1], _temp_c), seconds)


func _clear() -> void:
	for c in _result.get_children():
		_result.remove_child(c)
		c.queue_free()


func _draw_result(title: String, full: Dictionary, low: Dictionary, seconds: float) -> void:
	_clear()
	var side := HFlowContainer.new()
	side.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	side.add_theme_constant_override("v_separation", LothalTheme.SPACE_2)
	var grid := GridContainer.new()
	grid.name = "CaseFigures"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	grid.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	var known: bool = PackCanHold.fitted(_build)["ok"]
	for words in ["From full", "From 20% left"]:
		grid.add_child(Tpl.text(words))
	for one in [full, low]:
		var label := Tpl.text(PackLoadView.answer_text(one, known), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
		label.custom_minimum_size = Vector2(220, 0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		grid.add_child(label)
	side.add_child(grid)
	if not full.get("cannot", false):
		side.add_child(_chart(title, full, seconds))
	_result.add_child(side)


## The case from full, then the minute after it.
func _chart(title: String, full: Dictionary, seconds: float) -> Control:
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	var p := PackUnderLoad.pack_of(_build)
	var n := float(p["cells"])
	if full.has("run"):
		var run: Dictionary = full["run"]
		var rest := PackUnderLoad.resting_v(_build, 1.0)
		x.append(0.0)
		y.append(rest / n)
		for point in (run["trace"] as PackedVector2Array):
			x.append(point.x)
			y.append(point.y / n)
		rest = PackUnderLoad.resting_v(_build, float(run["soc"]))
		for i in int(PackUnderLoad.RECOVERY_S) + 1:
			x.append(seconds + float(i))
			y.append((rest - PackSag.step_v(float(run["slow_v"]), 0.0, float(p["r"]), float(i))) / n)
	var low := float(p["floor_v"])
	var high := low
	for v in y:
		low = minf(low, v)
		high = maxf(high, v)
	var chart := PackCharts.new()
	chart.name = "CaseChart"
	chart.custom_minimum_size = CHART_SIZE
	chart.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chart.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chart.set_charts([{"title": "%s from full, then 1 min" % title, "x": x, "y": y, "y_min": floorf(low * 2.0) / 2.0,
		"y_max": ceilf(high * 2.0) / 2.0, "unit": "V", "color": LothalTheme.ACCENT}])
	return chart


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	return label
