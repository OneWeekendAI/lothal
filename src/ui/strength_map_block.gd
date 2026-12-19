class_name StrengthMapBlock
extends VBoxContainer
## "Where it would break" (frame work item 4): the strength map under "Push the arms". It follows the case chosen there (one state, not
## two): `PushCasesView` hands it each answer once per change, and it draws from what it stored.
##
## A scale switch ("Compare places" / "Compare with the limit"), the frame drawn from above (`StrengthMapCanvas`), a legend that says
## which scale is in use and its end values, one line that reads the place the pointer is on (or the one chosen), and the few worst
## places as a list whose numbers are the pins on the drawing. Clicking a row marks its pin; clicking a pin picks its row.
## What the beam does not cover is "not checked yet", in the legend, never coloured.
##
## Why two scales: at full throttle an arm uses about 2 to 4% of its limit, so 0 to 100% of the limit shows a blank frame.
## "Compare places" is each place against this frame's own worst, so the pattern is always visible; "Compare with the limit" is the
## honest 0 to 100% (over 1 breaks, outlined as well as coloured). The legend always says which one you are looking at.
##
## No exaggerated bend control: it is not cheap to do honestly, so it is left out.

signal changed

const SCALE_KEY := "map_scale"
const HEADINGS := ["", "Place", "From grip", "Left", "Stress", "Times over"]
const COL_W := [24, 124, 72, 62, 84, 104]

var places_button: Button
var limit_button: Button
var canvas: StrengthMapCanvas

var _title: Label
var _head: HFlowContainer
var _legend: VBoxContainer
var _legend_a: HFlowContainer
var _legend_b: HFlowContainer
var _legend_ramp: Control
var _legend_over: Control
var _legend_over_text: Label
var _legend_scale: Label
var _legend_lo: Label
var _legend_hi: Label
var _legend_unchecked: Label
var _readout: Label
var _why: Label
var _grid: GridContainer
var _row_buttons: Array = []   # per row: Array of Buttons
var _map := {}
var _shapes := {}
var _shapes_key := 0
var _arms: Array = []
var _picked := 0
var _hover := {}
var _answer := {}
var _group := ButtonGroup.new()


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_title = Tpl.text("Where it would break", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	add_child(_title)
	_head = HFlowContainer.new()
	_head.add_theme_constant_override("h_separation", LothalTheme.SPACE_2)
	_head.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	add_child(_head)
	_head.add_child(Tpl.text("Compare", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	places_button = _scale_button("Places", "Each place against this frame's own worst place: the pattern shows however gentle the push.")
	limit_button = _scale_button("With the limit", "Each place against the arm's own limit: 0 to 100%, and over 100% breaks.")
	places_button.pressed.connect(func() -> void: set_scale_mode(StrengthMap.COMPARE_PLACES))
	limit_button.pressed.connect(func() -> void: set_scale_mode(StrengthMap.COMPARE_LIMIT))
	_head.add_child(places_button)
	_head.add_child(limit_button)
	canvas = StrengthMapCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.spot_hovered.connect(_on_hover)
	canvas.spot_clicked.connect(_on_spot_clicked)
	canvas.pin_clicked.connect(select)
	add_child(canvas)
	_legend = VBoxContainer.new()
	_legend.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_legend)
	_legend_a = _flow()
	_legend_b = _flow()
	_legend.add_child(_legend_a)
	_legend.add_child(_legend_b)
	_legend_scale = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	_legend_lo = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_legend_ramp = _Swatch.new(_Swatch.RAMP)
	_legend_hi = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_legend_over = _Swatch.new(_Swatch.OVER)
	_legend_over_text = Tpl.text("over the limit", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_legend_unchecked = Tpl.text("not checked yet", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	for n in [_legend_scale, _legend_lo, _legend_ramp, _legend_hi]:
		_legend_a.add_child(n)
	for n in [_Swatch.new(_Swatch.UNCHECKED), _legend_unchecked, _legend_over, _legend_over_text]:
		_legend_b.add_child(n)
	_readout = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 36)
	_readout.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_readout)
	_grid = GridContainer.new()
	_grid.columns = HEADINGS.size()
	_grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_1)
	_grid.add_theme_constant_override("v_separation", 0)
	add_child(_grid)
	_why = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_why.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_why.visible = false
	add_child(_why)


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", LothalTheme.SPACE_2)
	f.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	return f


func _scale_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = _group
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	return b


## Hands the block one answer of `PushCases.evaluate` and what it needs to draw it. Everything is worked out here, once; drawing
## and hovering only read it. `document` and `specs` are the frame's drawing and its catalogue specs; `arms` its arm models.
func set_answer(answer: Dictionary, document: AirframeDocument, specs: Dictionary, arms: Array) -> void:
	_answer = answer
	_arms = arms
	_map = StrengthMap.of_answer(answer)
	var why := ""
	if not bool(_map["known"]):
		why = str(_map["reason"]).trim_prefix("not computed: ")
		_shapes = {}
	elif document == null or document.plates.is_empty():
		why = "this frame has no drawing to colour"
		_shapes = {}
	else:
		var stations: Array = []
		for a in _map["arms"]:
			stations.append(a["profile"]["s_mm"] if bool(a["profile"]["known"]) else PackedFloat64Array())
		var key := hash([document.plates, stations, specs.get("arm_mm", 0.0), specs.get("arm_count", 0), specs.get("arm_angles_deg", []), _kinds(arms)])
		if key != _shapes_key or _shapes.is_empty():
			var known_arms: Array = []
			var known_stations: Array = []
			for i in arms.size():
				known_arms.append(arms[i])
				known_stations.append(stations[i] if i < stations.size() else PackedFloat64Array())
			_shapes = StrengthMapShapes.build(document, known_arms, known_stations, specs)
			_shapes_key = key
		if (_shapes["slices"] as Array).is_empty():
			why = "this frame's drawing has no arm outline to colour"
	var has_map := why == ""
	for n in [_head, canvas, _legend, _readout, _grid]:
		(n as Control).visible = has_map
	_title.visible = true
	_why.visible = not has_map
	_why.text = "No strength map: %s." % why if not has_map else ""
	if not has_map:
		_map = {"known": false, "points": [], "arms": []}
		canvas.set_data(_map, {}, StrengthMap.COMPARE_PLACES)
		changed.emit()
		return
	var mode := effective_scale()
	limit_button.disabled = not bool(_map["limit_available"])
	places_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_PLACES)
	limit_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_LIMIT)
	canvas.set_data(_map, _shapes, mode)
	if _picked < 1 or _picked > (_map["points"] as Array).size():
		_picked = 1
	canvas.set_picked(_picked)
	_hover = {}
	_fill_legend(mode)
	_fill_rows()
	_fill_readout()
	changed.emit()


static func _kinds(arms: Array) -> Array:
	var out: Array = []
	for a in arms:
		out.append([str((a as Dictionary).get("kind", "")), (a as Dictionary).get("plates", [])])
	return out


## The scale in use: the one chosen, except that "with the limit" needs a strength figure and falls back to "places" without one.
func effective_scale() -> String:
	var want := str(PushCases.remembered().get(SCALE_KEY, StrengthMap.COMPARE_PLACES))
	if want == StrengthMap.COMPARE_LIMIT and not bool(_map.get("limit_available", false)):
		return StrengthMap.COMPARE_PLACES
	return want


## The scale chosen from code or a test: the same path as the two buttons.
func set_scale_mode(mode: String) -> void:
	PushCases.remember(SCALE_KEY, mode)
	if not bool(_map.get("known", false)):
		return
	var eff := effective_scale()
	places_button.set_pressed_no_signal(eff == StrengthMap.COMPARE_PLACES)
	limit_button.set_pressed_no_signal(eff == StrengthMap.COMPARE_LIMIT)
	canvas.use_scale(eff)
	_fill_legend(eff)
	changed.emit()


func shown() -> bool:
	return _head.visible


func why_text() -> String:
	return _why.text if _why.visible else ""


func map() -> Dictionary:
	return _map


func shapes() -> Dictionary:
	return _shapes


func picked() -> int:
	return _picked


## Marks listed place `n` (a row or a pin was chosen); the same place again clears it back to the first.
func select(n: int) -> void:
	if n < 1 or n > (_map.get("points", []) as Array).size():
		return
	_picked = n
	_hover = {}
	canvas.set_picked(n)
	_style_rows()
	_fill_readout()
	changed.emit()


func _on_row_over(n: int, on: bool) -> void:
	canvas.set_hovered(n if on else 0)


func _on_hover(spot: Dictionary) -> void:
	_hover = spot
	canvas.set_hovered(int(spot.get("n", 0)))
	_fill_readout()


func _on_spot_clicked(spot: Dictionary) -> void:
	if spot.is_empty():
		return
	# A click on a listed place's own stretch of arm marks that place; elsewhere it reads the spot where you clicked.
	var prof: Dictionary = _map["arms"][int(spot["arm"])]["profile"]
	for pt in _map["points"]:
		if int(pt["arm"]) == int(spot["arm"]) and absf(float(pt["s_mm"]) - float(spot["s_mm"])) < StrengthMap.MERGE_FRACTION * float(prof["free_mm"]) * 0.5:
			select(int(pt["n"]))
			return
	_picked = 0
	_hover = spot
	canvas.set_picked(0)
	_style_rows()
	_fill_readout()


# ---- what is shown ---------------------------------------------------------------------------------------------------------

func _fill_legend(mode: String) -> void:
	var peak := float(_map["frame_peak_mpa"])
	if mode == StrengthMap.COMPARE_LIMIT:
		var lim := 0.0
		for a in _map["arms"]:
			if bool(a["profile"]["known"]):
				lim = float(a["profile"]["strength_mpa"])
				break
		_legend_scale.text = "Compared with the limit"
		_legend_lo.text = "0%"
		_legend_hi.text = "100%%: it breaks (%s MPa)" % _n(lim)
		_legend_over.visible = true
		_legend_over_text.visible = true
	else:
		_legend_scale.text = "Compared with this frame's worst place"
		_legend_lo.text = "0"
		_legend_hi.text = "%s MPa, the worst place" % _n(peak)
		_legend_over.visible = false
		_legend_over_text.visible = false


func legend_text() -> String:
	var parts: Array[String] = [_legend_scale.text, _legend_lo.text, _legend_hi.text]
	if _legend_over.visible:
		parts.append(_legend_over_text.text)
	parts.append(_legend_unchecked.text)
	return " | ".join(parts)


func _fill_rows() -> void:
	var points: Array = _map["points"]
	_ensure_rows(points.size())
	for i in _row_buttons.size():
		for b in _row_buttons[i]:
			(b as Button).visible = i < points.size()
	for i in points.size():
		var pt: Dictionary = points[i]
		var arm: Dictionary = _map["arms"][int(pt["arm"])]["profile"]
		var cells := _cells_of(pt, arm)
		for c in cells.size():
			(_row_buttons[i][c] as Button).text = cells[c]
	_style_rows()


func _ensure_rows(count: int) -> void:
	if _grid.get_child_count() == 0:
		for h in HEADINGS.size():
			var l := Tpl.text(HEADINGS[h], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
			l.custom_minimum_size.x = COL_W[h]
			l.clip_text = true
			_grid.add_child(l)
	while _row_buttons.size() < count:
		var i := _row_buttons.size()
		var row: Array = []
		for c in HEADINGS.size():
			var b := Tpl.link_button("")
			b.custom_minimum_size.x = COL_W[c]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.pressed.connect(select.bind(i + 1))
			b.mouse_entered.connect(_on_row_over.bind(i + 1, true))
			b.mouse_exited.connect(_on_row_over.bind(i + 1, false))
			b.focus_entered.connect(_on_row_over.bind(i + 1, true))
			b.focus_exited.connect(_on_row_over.bind(i + 1, false))
			_grid.add_child(b)
			row.append(b)
		_row_buttons.append(row)


func _style_rows() -> void:
	for i in _row_buttons.size():
		var on := i + 1 == _picked
		for b in _row_buttons[i]:
			(b as Button).add_theme_color_override("font_color", LothalTheme.ACCENT if on else LothalTheme.TEXT_MAIN)
			(b as Button).add_theme_color_override("font_hover_color", LothalTheme.ACCENT)


## The cells of a listed place's row: its number, what it is, how far from the grip, the width left, the stress, the times over.
func _cells_of(pt: Dictionary, prof: Dictionary) -> Array:
	return [str(int(pt["n"])), _cap(str(pt["kind"])), "%s mm" % _from(float(pt["s_mm"])), _left_text(pt, prof), "%s MPa" % _n(float(pt["stress_mpa"])), _times_cell(float(pt["times"]), bool(prof["strength_known"]))]


func _left_text(pt: Dictionary, prof: Dictionary) -> String:
	return "%s mm" % _n(float(pt["width_mm"])) if str(prof["kind"]) != "tube" else "%s mm tube" % _n(float(pt["width_mm"]))


static func _times_cell(times: float, strength_known: bool) -> String:
	if not strength_known:
		return "—"
	if is_inf(times):
		return "no push"
	if times < 1.0:
		return "%s (breaks)" % ("%.2f" % times)
	return "%.2f" % times if times < 1.1 else "%.1f" % times if times < 100.0 else "%.0f" % times


func rows() -> Array:
	var out: Array = []
	for i in (_map.get("points", []) as Array).size():
		var cells: Array = []
		for b in _row_buttons[i]:
			cells.append((b as Button).text)
		out.append(cells)
	return out


func _fill_readout() -> void:
	if not bool(_map.get("known", false)):
		_readout.text = ""
		return
	if not _hover.is_empty():
		_readout.text = _read_spot(_hover)
	elif _picked >= 1:
		var pt: Dictionary = _map["points"][_picked - 1]
		_readout.text = "%d  %s" % [_picked, _read_place(pt)]
	else:
		_readout.text = ""


func readout_text() -> String:
	return _readout.text


## What a place reads as, in one line, for a listed place.
func _read_place(pt: Dictionary) -> String:
	var prof: Dictionary = _map["arms"][int(pt["arm"])]["profile"]
	var arm_name := _arm_name(int(pt["arm"]))
	return "%s%s: %s mm from the grip, %s left, %s MPa, %s" % [arm_name, str(pt["kind"]), _from(float(pt["s_mm"])), _left_text(pt, prof).replace(" tube", " across"), _n(float(pt["stress_mpa"])), _holds_text(float(pt["times"]), bool(prof["strength_known"]))]


## The same for any spot on an arm (a station of its profile, nearest to `s_mm`).
func _read_spot(spot: Dictionary) -> String:
	var prof: Dictionary = _map["arms"][int(spot["arm"])]["profile"]
	var st: PackedFloat64Array = prof["s_mm"]
	var at := 0
	for i in st.size():
		if absf(st[i] - float(spot["s_mm"])) < absf(st[at] - float(spot["s_mm"])):
			at = i
	var n := int(spot.get("n", 0))
	var lead := "%d  " % n if n > 0 else ""
	var width := "%s mm %s" % [_n(float((prof["width_mm"] as PackedFloat64Array)[at])), "across" if str(prof["kind"]) == "tube" else "left"]
	return "%s%s%s mm from the grip, %s, %s MPa, %s" % [lead, _arm_name(int(spot["arm"])), _from(st[at]), width, _n(float((prof["stress_mpa"] as PackedFloat64Array)[at])), _holds_text(float((prof["times"] as PackedFloat64Array)[at]), bool(prof["strength_known"]))]


func _arm_name(arm: int) -> String:
	if (_map["arms"] as Array).size() < 2:
		return ""
	return "%s, " % str((_map["arms"][arm]["arm"] as Dictionary).get("name", "arm"))


static func _holds_text(times: float, strength_known: bool) -> String:
	if not strength_known:
		return "no strength figure"
	if is_inf(times):
		return "no push"
	if times < 1.0:
		return "breaks (%s times too hard)" % ("%.1f" % (1.0 / times))
	return "holds %s times over" % ("%.2f" % times if times < 1.1 else "%.1f" % times if times < 100.0 else "%.0f" % times)


static func _from(v: float) -> String:
	return "0" if v < 0.05 else _n(v)


static func _cap(s: String) -> String:
	return s if s == "" else s[0].to_upper() + s.substr(1)


static func _n(v: float) -> String:
	return "%.0f" % v if v >= 100.0 else "%.1f" % v if v >= 10.0 else "%.2f" % v


## Everything the block says, one line each, for tests and the text seam of the page.
func rendered_text() -> String:
	var lines: Array[String] = [_title.text]
	if not shown():
		lines.append(_why.text)
		return "\n".join(lines)
	lines.append("Compare: %s / %s" % [places_button.text, limit_button.text])
	lines.append(legend_text())
	lines.append(_readout.text)
	for r in rows():
		lines.append(" ".join(r))
	return "\n".join(lines)


## A small legend sample: the ramp, a hatched "not checked yet" square, or the "over the limit" square.
class _Swatch extends Control:
	const RAMP := 0
	const UNCHECKED := 1
	const OVER := 2
	var kind := RAMP

	func _init(p_kind: int) -> void:
		kind = p_kind
		custom_minimum_size = Vector2(110, 12) if kind == RAMP else Vector2(16, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		match kind:
			RAMP:
				var steps := int(size.x)
				for i in steps:
					draw_rect(Rect2(float(i), 0.0, 1.5, size.y), StrengthMapCanvas.ramp(float(i) / float(maxi(steps - 1, 1))))
			UNCHECKED:
				draw_rect(r, StrengthMapCanvas.UNCHECKED_FILL)
				var x := -size.y
				while x < size.x:
					draw_line(Vector2(x, size.y), Vector2(x + size.y, 0.0), StrengthMapCanvas.UNCHECKED_HATCH, 1.0)
					x += 4.0
			OVER:
				draw_rect(r, StrengthMapCanvas.OVER)
				draw_rect(r, StrengthMapCanvas.OVER_OUTLINE, false, 1.5)
		draw_rect(r, LothalTheme.BORDER_STRONG, false, 1.0)
