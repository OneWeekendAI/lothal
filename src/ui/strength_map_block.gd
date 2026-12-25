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
## A click on the arm's centre line in the "own push" case: the push point, mm in from the motor end.
signal push_point_picked(from_tip_mm: float)

## Said under the map while the own push is chosen, and again when a click lands off the centre line.
const PUSH_LINE_NOTE := "Click the middle of an arm to put the push there. Only points on the arm's centre line are taken: a push off the line would also twist the arm, so only the line is taken."
const PUSH_OFF_NOTE := "That is off the arm's centre line. A push there would also twist the arm: click on the middle of the arm."

const SCALE_KEY := "map_scale"
const HEADINGS := ["", "Place", "From grip", "Left", "Stress", "Times over"]
const COL_W := [26, 130, 76, 66, 90, 118]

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
var _legend_not_pushed: Label
var _legend_not_pushed_swatch: Control
var _readout: Label
## Under the legend while bolted joints are ringed: what the rings are and how they are coloured.
var _rings_note: Label
## Under the rings note while the body plates are coloured (item 7): what the plate fills and the small rings are.
var _body_note: Label
const BODY_NOTE := "Body plates: each plate is filled by how much of its limit the push uses (the same scale); a small ring marks each hole, slot, pocket or inside corner, with its name. A sharp inside corner has no stress figure (its stress concentration is unbounded), so it is ringed in violet and never shown as holding. Grey is not calculated."
const RINGS_NOTE := "Rings: each bolted joint, coloured on this same scale but always against its own weakest limit (0 to 100%). Pink is over the limit, grey is not calculated. Click a ring to open its row below."
var _why: Label
## "Show on the 3D frame": paints the Design Space's frame with these colours. The Design Space binds `overlay_sink`; it takes a spec
## (`StrengthColours3D.of_block`, {} = put the normal look back) and answers `{ok, reason}`.
var show3d_button: Button
var overlay_sink := Callable()
## While the 3D view shows the colours the page is hidden on purpose; the colours then stay on (the Design Space sets this).
var hold_3d := false
## The push chooser's owner, so the 3D view's panel can offer the same choice (a PushCasesView).
var case_view: Control
var _why3d: Label
var _push_note: Label
## 45 deg weave fix: why the arms carry two figures (the weave direction is not given).
var _weave_note: Label
## Item 19: the direction a printed arm's figures were read in ("X-Y, along the layers"), where a carbon frame shows its weave.
var _print_note: Label
var _grid: VBoxContainer
var _rows: Array = []   # the list's row controls, one per listed place (kept and reused)
## Shapes are kept between pages of one frame: they depend on the drawing and the stations, never on the push.
static var _shape_cache := {}
var _map := {}
var _shapes := {}
var _arms: Array = []
var _picked := 0
var _hover := {}
## The spot last clicked on an arm that is not a listed place: its reading stays until another spot or a row is clicked.
var _clicked := {}
var _answer := {}
var _joint_rows: Array = []
## The body plates under this answer (item 7, `BodyPlates.for_answer`): worked out once per answer, read by FirstBreak, the canvas and the 3D frame.
var _body: Dictionary = {}
## The drawing the body answer was worked on (its plates' mesh names say which 3D mesh each body plate is).
var _body_doc: AirframeDocument
var _legend_worst: Label
var _first_row: Label
var _first: Dictionary = {}   # what breaks first, the weakest of the arms and the joints: `FirstBreak.compute`, worked out once per answer or joint list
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
	show3d_button = Button.new()
	show3d_button.text = "Show on the 3D frame"
	show3d_button.toggle_mode = true
	show3d_button.focus_mode = Control.FOCUS_ALL
	show3d_button.tooltip_text = "Go to the 3D view with these colours on the frame. Back or Normal look there puts it all back."
	show3d_button.toggled.connect(_on_3d)
	_head.add_child(show3d_button)
	_why3d = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_why3d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why3d.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_why3d.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_why3d.visible = false
	add_child(_why3d)
	visibility_changed.connect(func() -> void: if not is_visible_in_tree() and not hold_3d: turn_off_3d())
	tree_exiting.connect(turn_off_3d)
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
	_legend_worst = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	_legend_worst.visible = false
	for n in [_legend_scale, _legend_lo, _legend_ramp, _legend_hi]:
		_legend_a.add_child(n)
	_legend_not_pushed = Tpl.text("not pushed", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_legend_not_pushed_swatch = _Swatch.new(_Swatch.NOT_PUSHED)
	for n in [_Swatch.new(_Swatch.UNCHECKED), _legend_unchecked, _legend_not_pushed_swatch, _legend_not_pushed, _legend_over, _legend_over_text, _legend_worst]:
		_legend_b.add_child(n)
	_rings_note = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_rings_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rings_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_rings_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rings_note.visible = false
	add_child(_rings_note)
	_body_note = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_body_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_body_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_body_note.visible = false
	add_child(_body_note)
	_readout = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 36)
	_readout.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_readout)
	_push_note = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_push_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_push_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_push_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_push_note.visible = false
	add_child(_push_note)
	_weave_note = Tpl.text(FrameTestReport.WEAVE_UNKNOWN_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_weave_note.name = "WeaveNote"
	_weave_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weave_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_weave_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_weave_note.visible = false
	add_child(_weave_note)
	_print_note = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_print_note.name = "PrintNote"
	_print_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_print_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_print_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_print_note.visible = false
	add_child(_print_note)
	_first_row = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	_first_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_first_row.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_first_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_first_row.visible = false
	add_child(_first_row)
	_grid = VBoxContainer.new()
	_grid.add_theme_constant_override("separation", 0)
	add_child(_grid)
	_why = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_why.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_why.visible = false
	add_child(_why)


## The 3D frame wears the map's colours now (the button is down and the Design Space took the spec).
func is_on_3d() -> bool:
	return show3d_button != null and show3d_button.button_pressed


func _on_3d(on: bool) -> void:
	_why3d.visible = false
	if not on:
		if overlay_sink.is_valid():
			overlay_sink.call({})
		return
	var res := _send_3d()
	if not bool(res.get("ok", false)):
		show3d_button.set_pressed_no_signal(false)
		_why3d.text = str(res.get("reason", "The 3D view is not open."))
		_why3d.visible = true


func _send_3d() -> Dictionary:
	if not overlay_sink.is_valid():
		return {"ok": false, "reason": "There is no 3D view beside this map to paint."}
	var spec := StrengthColours3D.of_block(self, Callable(self, "_turned_off_in_3d"))
	if spec.is_empty():
		return {"ok": false, "reason": "There is no strength map to paint."}
	return overlay_sink.call(spec)


## The 3D view's own "back to the normal look" button: the toggle follows.
func _turned_off_in_3d() -> void:
	hold_3d = false
	show3d_button.set_pressed_no_signal(false)


## Puts the normal look back and lets the button up (leaving the tab, the room, or the button itself).
func turn_off_3d() -> void:
	hold_3d = false
	if show3d_button != null and show3d_button.button_pressed:
		show3d_button.set_pressed_no_signal(false)
		if overlay_sink.is_valid():
			overlay_sink.call({})


## The legend as the 3D view's panel draws it: scale name, the two end values, and which extra swatches apply.
func legend_parts() -> Dictionary:
	return {"scale": _legend_scale.text, "lo": _legend_lo.text, "hi": _legend_hi.text, "over": _legend_over.visible, "over_text": _legend_over_text.text,
		"unchecked": _legend_unchecked.text, "not_pushed": _legend_not_pushed.visible, "not_pushed_text": _legend_not_pushed.text}


func why_3d() -> String:
	return _why3d.text if _why3d.visible else ""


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
## The answer the map is drawn from (a test seam).
func shown_answer() -> Dictionary:
	return _answer


func set_answer(answer: Dictionary, document: AirframeDocument, specs: Dictionary, arms: Array) -> void:
	_answer = answer
	_arms = arms
	_map = StrengthMap.of_answer(answer)
	_body = BodyPlates.for_answer(document, AirframePanel.materials(), answer) if document != null else {}
	_body_doc = document
	_hardware = HardwareStrength.for_answer(document, AirframePanel.materials(), answer, _body) if document != null else {}
	canvas.set_standoffs(standoff_marks(document, _hardware))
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
		# The shapes follow the models the answer was worked on (a case that pushes only some arms has split them).
		var drawn: Array = []
		for a in _map["arms"]:
			drawn.append(a["arm"])
		var key := hash([document.plates, stations, specs.get("arm_mm", 0.0), specs.get("arm_count", 0), specs.get("arm_angles_deg", []), _kinds(drawn), StrengthMap.unchecked_stations(drawn[0]) if not drawn.is_empty() else []])
		if not _shape_cache.has(key):
			if _shape_cache.size() > 8:
				_shape_cache.clear()
			_shape_cache[key] = StrengthMapShapes.build(document, drawn, stations, specs)
		_shapes = _shape_cache[key]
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
		_first = {}
		_fill_first()
		_push_note.visible = false
		_weave_note.visible = false
		_print_note.visible = false
		turn_off_3d()
		canvas.set_data(_map, {}, StrengthMap.COMPARE_PLACES)
		canvas.set_body({})
		canvas.set_standoffs([])
		_body_note.visible = false
		changed.emit()
		return
	_push_note.visible = bool(_map.get("show_push", false))
	_weave_note.visible = PushCases.weave_unknown(arms)
	_print_note.text = PrintedFrame.direction_line(arms) if PrintedFrameBlock.plant != "no_direction" else ""
	_print_note.visible = _print_note.text != ""
	_push_note.text = PUSH_LINE_NOTE
	var mode := effective_scale()
	limit_button.disabled = not bool(_map["limit_available"])
	places_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_PLACES)
	limit_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_LIMIT)
	canvas.set_data(_map, _shapes, mode)
	canvas.set_body(_body)
	_recompute_first()
	_body_note.text = BODY_NOTE
	_body_note.visible = not (_body.get("plates", {}) as Dictionary).is_empty()
	_clicked = {}
	_keep_readout_height()
	if _picked < 1 or _picked > (_map["points"] as Array).size():
		_picked = 1
	canvas.set_picked(_picked)
	_hover = {}
	_fill_legend(mode)
	_fill_rows()
	_fill_readout()
	if is_on_3d():
		_refresh_3d()
	changed.emit()


## What is on the 3D frame follows the map: a new answer or scale sends its colours again.
func _refresh_3d() -> void:
	var res := _send_3d()
	if not bool(res.get("ok", false)):
		show3d_button.set_pressed_no_signal(false)
		_why3d.text = str(res.get("reason", ""))
		_why3d.visible = true


static func _kinds(arms: Array) -> Array:
	var out: Array = []
	for a in arms:
		out.append([str((a as Dictionary).get("kind", "")), (a as Dictionary).get("plates", []), (a as Dictionary).get("ids", [])])
	return out


## The bolted joints' answers (the Arms tab's "Bolts and holes" rows) the map rings: handed here once per change, read by the canvas and the 3D frame.
func set_joints(joint_list: Array) -> void:
	_joint_rows = joint_list
	_recompute_first()
	canvas.set_joints(joint_list)
	_rings_note.text = RINGS_NOTE
	_rings_note.visible = not joint_list.is_empty() and shown()
	if is_on_3d():
		_refresh_3d()


func joint_rows() -> Array:
	return _joint_rows


## The body plates' answer for the push shown (`BodyPlates.for_answer`), {} when there is no drawing.
var _hardware := {}


## Every drawn standoff with its margin from the ONE standoff tie record (the "Standoff bending" check's `posts`), NAN where no tie loads it.
static func standoff_marks(document: AirframeDocument, hardware: Dictionary) -> Array:
	var by := {}
	for c in hardware.get("checks", []):
		if str(c["id"]) == HardwareStrength.ID_BEND:
			for pp in c.get("posts", []):
				by["%.3f,%.3f" % [(pp["at"] as Vector2).x, (pp["at"] as Vector2).y]] = float(pp["times"])
	var out: Array = []
	if document == null:
		return out
	for p in FrameHardware.standoffs(document):
		var at := Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
		out.append({"at": at, "times": float(by.get("%.3f,%.3f" % [at.x, at.y], NAN))})
	return out


func body() -> Dictionary:
	return _body


## The drawing `body()` was worked on.
func body_document() -> AirframeDocument:
	return _body_doc


## What breaks first, the weakest of the arms' places AND the bolted joints (`FirstBreak`): the one stored answer the 3D panel, the line under the headline, the
## headline's figure and the marker all read. `{}` when nothing is pushed or worked out.
func first_break() -> Dictionary:
	return _first


func _recompute_first() -> void:
	var insts: Array = []
	var drawn: Array = _shapes.get("insts", [])
	for ii in drawn.size():
		insts.append({"arm": int((drawn[ii] as Dictionary)["arm"]), "inst": ii, "dir": (drawn[ii] as Dictionary)["dir"], "name": str((drawn[ii] as Dictionary).get("name", ""))})
	if not bool(_map.get("known", false)) or drawn.is_empty():
		_first = {}
		canvas.set_places_ref(NAN)
		return
	_first = FirstBreak.compute(_map, insts, func(i: int) -> bool: return canvas.is_pushed(i), _joint_rows, _body, _hardware)
	canvas.set_body(_body, str(_first.get("spot", "")) if str(_first.get("which", "")) == FirstBreak.BODY else "")
	canvas.set_places_ref(places_ref_of(_first, _map))
	_fill_first()
	_fill_legend(effective_scale())


## The share the places scale ranks against (item 7d B): the first break's share of its limit, 1 / its times over; NAN (no ranking, the arms' own stress
## pattern) when nothing has a figure, nothing is pushed, or the arms have no strength figure to put them on the same footing as the joints and plates.
static func places_ref_of(first: Dictionary, a_map: Dictionary) -> float:
	if first.is_empty() or not bool(a_map.get("limit_available", false)):
		return NAN
	var t := float(first.get("times", NAN))
	return 1.0 / t if is_finite(t) and t > 0.0 else NAN


## "The worst place", said in the legend and above the list: both from the ONE stored first-break record (`_first`), never from a minimum of their own.
func _fill_first() -> void:
	if _first.is_empty():
		_legend_worst.visible = false
		_first_row.visible = false
		return
	var words := "holds %s times over" % PushCases.times_number(float(_first["times"])) if str(_first["word"]) == PushCases.VERDICT_HOLDS else str(_first["word"])
	_legend_worst.text = "The worst place: %s" % str(_first["name"])
	_legend_worst.visible = true
	# One statement, no contradiction: when the weakest place is on the body, say the list underneath is the arms' places, not that it is.
	var tail := " (on the body plates; the list below is the arms' places)" if str(_first.get("which", "")) == FirstBreak.BODY else \
		(" (a standoff; the list below is the arms' places)" if str(_first.get("which", "")) == FirstBreak.HARDWARE else "")
	_first_row.text = "Weakest place of all: %s, %s%s" % [str(_first["name"]), words, tail]
	_first_row.visible = shown()


func worst_place_text() -> String:
	return _legend_worst.text if _legend_worst.visible else ""


func first_row_text() -> String:
	return _first_row.text if _first_row.visible else ""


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
	if is_on_3d():
		_refresh_3d()
	changed.emit()


## The reading's box is always three lines tall, so the list under it never moves when the reading gets shorter or longer.
func _keep_readout_height() -> void:
	var probe := _readout.text
	_readout.text = "x\nx\nx"
	var h := _readout.get_combined_minimum_size().y
	_readout.text = probe
	_readout.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, h)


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
	_clicked = {}
	canvas.set_marked({})
	canvas.set_picked(n)
	_style_rows()
	_fill_readout()
	changed.emit()


func _on_row_over(on: bool, n: int) -> void:
	canvas.set_hovered(n if on else 0)


func _on_hover(spot: Dictionary) -> void:
	_hover = spot
	canvas.set_hovered(int(spot.get("n", 0)))
	_fill_readout()


func _on_spot_clicked(spot: Dictionary) -> void:
	if spot.is_empty():
		return
	if bool(_map.get("show_push", false)):
		var prof0: Dictionary = _map["arms"][int(spot["arm"])]["profile"]
		var gross: PackedFloat64Array = prof0["gross_mm"]
		var st := clampi(int(spot["station"]), 0, gross.size() - 1)
		if float(spot.get("off_mm", 0.0)) > maxf(1.0, 0.15 * float(gross[st])):
			_push_note.text = PUSH_OFF_NOTE
			return
		_push_note.text = PUSH_LINE_NOTE
		push_point_picked.emit(maxf(float(prof0["free_mm"]) - float(spot["s_mm"]), 0.0))
	# A click on a listed place's own stretch of arm marks that place; elsewhere it reads the spot where you clicked.
	var prof: Dictionary = _map["arms"][int(spot["arm"])]["profile"]
	for pt in _map["points"]:
		if int(pt["arm"]) == int(spot["arm"]) and absf(float(pt["s_mm"]) - float(spot["s_mm"])) < StrengthMap.MERGE_FRACTION * float(prof["free_mm"]) * 0.5:
			select(int(pt["n"]))
			return
	_picked = 0
	_clicked = spot
	canvas.set_picked(0)
	canvas.set_marked(spot)
	_style_rows()
	_fill_readout()


# ---- what is shown ---------------------------------------------------------------------------------------------------------

## The 100% mark of the with-limit scale: each part at its own limit, no single MPa (the parts coloured have different limits).
static func legend_limit_text(upper_limit: bool) -> String:
	return "100%%: it %s (each part at its own limit)" % ("could break" if upper_limit else "breaks")


func _fill_legend(mode: String) -> void:
	var pushed_only := int(_map.get("pushed_arm", -1)) >= 0 or not (_map.get("unpushed", []) as Array).is_empty()
	_legend_not_pushed.visible = pushed_only
	_legend_not_pushed_swatch.visible = pushed_only
	var peak := float(_map["frame_peak_mpa"])
	if mode == StrengthMap.COMPARE_LIMIT:
		# Item 8: each part is coloured against ITS OWN limit (carbon arms, aluminium standoffs, ...), so no single MPa figure is the 100% mark.
		_legend_scale.text = "Compared with the limit"
		_legend_lo.text = "0%"
		_legend_hi.text = legend_limit_text(bool(_map.get("upper_limit", false)))
		_legend_over.visible = true
		_legend_over_text.text = "over the limit (%s)" % ("could break" if bool(_map.get("upper_limit", false)) else "breaks")
		_legend_over_text.visible = true
	elif JointRings.ranks(mode, canvas.places_ref) and str(_first.get("which", "")) != FirstBreak.ARM:
		# Ranked against a joint or a body place that goes before the arms: every part is shown as its share of its limit over that place's share.
		_legend_scale.text = "Compared with the place that goes first"
		_legend_lo.text = "0"
		_legend_hi.text = "the place that goes first (named below)"
		_legend_over.visible = false
		_legend_over_text.visible = false
	else:
		_legend_scale.text = "Compared with the arms' peak"
		_legend_lo.text = "0"
		_legend_hi.text = "%s MPa, the arms' most stressed place" % _n(peak)
		_legend_over.visible = false
		_legend_over_text.visible = false


func legend_text() -> String:
	var parts: Array[String] = [_legend_scale.text, _legend_lo.text, _legend_hi.text]
	if _legend_over.visible:
		parts.append(_legend_over_text.text)
	parts.append(_legend_unchecked.text)
	if _legend_not_pushed.visible:
		parts.append(_legend_not_pushed.text)
	if _legend_worst.visible:
		parts.append(_legend_worst.text)
	return " | ".join(parts)


func _fill_rows() -> void:
	var points: Array = _map["points"]
	if _grid.get_child_count() == 0:
		var head := _Row.new(true)
		head.cells = HEADINGS
		_grid.add_child(head)
	while _rows.size() < points.size():
		var row := _Row.new(false)
		var n := _rows.size() + 1
		row.picked.connect(select.bind(n))
		row.hovered.connect(_on_row_over.bind(n))
		_grid.add_child(row)
		_rows.append(row)
	for i in _rows.size():
		(_rows[i] as _Row).visible = i < points.size()
		if i < points.size():
			var pt: Dictionary = points[i]
			(_rows[i] as _Row).set_cells(_cells_of(pt, _map["arms"][int(pt["arm"])]["profile"]))
	_style_rows()


func _style_rows() -> void:
	for i in _rows.size():
		(_rows[i] as _Row).set_on(i + 1 == _picked)


## The cells of a listed place's row: its number, what it is, how far from the grip, the width left, the stress, the times over.
## When the arms differ a seventh entry names the arm, short; the row draws it under the place, not as another column.
func _cells_of(pt: Dictionary, prof: Dictionary) -> Array:
	var cells := [str(int(pt["n"])), _cap(str(pt["kind"])), "%s mm" % _from(float(pt["s_mm"])), _left_text(pt, prof), "%s MPa" % _n(float(pt["stress_mpa"])), _times_cell(float(pt["times"]), bool(prof["strength_known"]), bool(_map.get("upper_limit", false)))]
	if (_map["arms"] as Array).size() >= 2:
		cells.append(short_arm(str((_map["arms"][int(pt["arm"])]["arm"] as Dictionary).get("name", "arm"))))
	return cells


## An arm's name for a table row: "front right (arm 5)" is "front right 5", "back left" stays.
static func short_arm(arm_name: String) -> String:
	var at := arm_name.find(" (arm ")
	if at < 0:
		return arm_name
	return "%s %s" % [arm_name.substr(0, at), arm_name.substr(at + 6).trim_suffix(")")]


func _left_text(pt: Dictionary, prof: Dictionary) -> String:
	return "%s mm" % _n(float(pt["width_mm"])) if str(prof["kind"]) != "tube" else "%s mm tube" % _n(float(pt["width_mm"]))


static func _times_cell(times: float, strength_known: bool, upper_limit: bool = false) -> String:
	var word := PushCases.verdict(times, strength_known, upper_limit)
	match word:
		PushCases.VERDICT_NO_STRENGTH:
			return "—"
		PushCases.VERDICT_NO_PUSH:
			return "no push"
		PushCases.VERDICT_LIMIT:
			return "%s (%s)" % [PushCases.times_number(times), word]
		PushCases.VERDICT_HOLDS:
			return PushCases.times_number(times)
	return "%s (%s)" % ["%.2f" % times, word]


func rows() -> Array:
	var out: Array = []
	for i in (_map.get("points", []) as Array).size():
		out.append((_rows[i] as _Row).cells.duplicate())
	return out


## The list's row controls (a test seam: a click on one is `picked`).
func row_nodes() -> Array:
	return _rows


func _fill_readout() -> void:
	if not bool(_map.get("known", false)):
		_readout.text = ""
		return
	if not _hover.is_empty():
		_readout.text = _read_spot(_hover)
	elif not _clicked.is_empty():
		_readout.text = _read_spot(_clicked)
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
	return "%s%s: %s mm from the grip, %s, %s MPa, %s" % [arm_name, str(pt["kind"]), _from(float(pt["s_mm"])), _width_phrase(float(pt["width_mm"]), prof), _n(float(pt["stress_mpa"])), _holds_text(float(pt["times"]), bool(prof["strength_known"]), bool(_map.get("upper_limit", false)))]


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
	var width := _width_phrase(float((prof["width_mm"] as PackedFloat64Array)[at]), prof)
	return "%s%s%s mm from the grip, %s, %s MPa, %s" % [lead, _arm_name(int(spot["arm"])), _from(st[at]), width, _n(float((prof["stress_mpa"] as PackedFloat64Array)[at])), _holds_text(float((prof["times"] as PackedFloat64Array)[at]), bool(prof["strength_known"]), bool(_map.get("upper_limit", false)))]


static func _width_phrase(w_mm: float, prof: Dictionary) -> String:
	return "%s mm %s" % [_n(w_mm), "across" if str(prof["kind"]) == "tube" else "left"]


func _arm_name(arm: int) -> String:
	if (_map["arms"] as Array).size() < 2:
		return ""
	return "%s, " % str((_map["arms"][arm]["arm"] as Dictionary).get("name", "arm"))


static func _holds_text(times: float, strength_known: bool, upper_limit: bool = false) -> String:
	var word := PushCases.verdict(times, strength_known, upper_limit)
	match word:
		PushCases.VERDICT_NO_STRENGTH, PushCases.VERDICT_NO_PUSH:
			return word
		PushCases.VERDICT_LIMIT:
			return word
		PushCases.VERDICT_HOLDS:
			return "holds %s times over" % PushCases.times_number(times)
	return "%s (%s times too hard)" % [word, PushCases.ratio_text(1.0 / times)]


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
	const NOT_PUSHED := 3
	var kind := RAMP

	func _init(p_kind: int) -> void:
		kind = p_kind
		custom_minimum_size = Vector2(110, 12) if kind == RAMP else Vector2(16, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clip_contents = true   # the hatch's diagonals start left of the box: they are cut at its edge, never drawn outside it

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
			NOT_PUSHED:
				draw_rect(r, StrengthMapCanvas.NOT_PUSHED_FILL)
			OVER:
				draw_rect(r, StrengthMapCanvas.OVER)
				draw_rect(r, StrengthMapCanvas.OVER_OUTLINE, false, StrengthMapCanvas.OVER_OUTLINE_W)
		draw_rect(r, LothalTheme.BORDER_STRONG, false, 1.0)


## One line of the list, drawn in one control (a row of buttons per place cost more than the rest of the block): the cells in their
## columns, accent ink and a faint fill when it is the chosen place. A click, Enter or Space chooses it; the pointer or focus on it
## lights its pin.
class _Row extends Control:
	signal picked
	signal hovered(on: bool)
	var header := false
	var cells: Array = []
	var on := false
	var _over := false

	func _init(p_header: bool) -> void:
		header = p_header
		custom_minimum_size = Vector2(StrengthMapBlock._sum(StrengthMapBlock.COL_W), 22 if not p_header else 16)
		focus_mode = Control.FOCUS_NONE if header else Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_IGNORE if header else Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_ARROW if header else Control.CURSOR_POINTING_HAND
		clip_contents = true

	func set_cells(p_cells: Array) -> void:
		cells = p_cells
		custom_minimum_size.y = 36 if cells.size() > StrengthMapBlock.COL_W.size() else 22
		queue_redraw()

	func set_on(p_on: bool) -> void:
		if p_on != on:
			on = p_on
			queue_redraw()

	func _notification(what: int) -> void:
		if header:
			return
		if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_FOCUS_ENTER:
			_over = true
			hovered.emit(true)
			queue_redraw()
		elif what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_FOCUS_EXIT:
			_over = false
			hovered.emit(false)
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
		elif event.is_action_pressed("ui_accept"):
			picked.emit()

	func _draw() -> void:
		if on:
			draw_rect(Rect2(Vector2.ZERO, size), LothalTheme.ACCENT_FILL)
		elif _over:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.05))
		if has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), LothalTheme.BORDER_FOCUS, false, 1.0)
		var font := get_theme_default_font()
		var fs := LothalTheme.FONT_SIZE_SMALL if header else LothalTheme.FONT_SIZE_BODY
		var ink := LothalTheme.TEXT_FAINT if header else (LothalTheme.ACCENT if on else LothalTheme.TEXT_MAIN)
		var x := 4.0
		var two_lines := cells.size() > StrengthMapBlock.COL_W.size()
		for i in mini(cells.size(), StrengthMapBlock.COL_W.size()):
			var w := float(StrengthMapBlock.COL_W[i])
			var y := (size.y * 0.5 - 6.0 if two_lines else size.y * 0.5) + fs * 0.36
			draw_string(font, Vector2(x, y), str(cells[i]), HORIZONTAL_ALIGNMENT_LEFT, w - 4.0, fs, ink)
			x += w
		if two_lines:
			var small := LothalTheme.FONT_SIZE_SMALL
			draw_string(font, Vector2(4.0 + float(StrengthMapBlock.COL_W[0]), size.y - 5.0), str(cells[StrengthMapBlock.COL_W.size()]), HORIZONTAL_ALIGNMENT_LEFT, float(StrengthMapBlock.COL_W[1]) + float(StrengthMapBlock.COL_W[2]) - 4.0, small, LothalTheme.TEXT_FAINT)


static func _sum(list: Array) -> float:
	var t := 0.0
	for v in list:
		t += float(v)
	return t


## The printed-arm direction line as shown (item 19): its text when visible, else empty.
func print_note_text() -> String:
	return _print_note.text if _print_note.visible else ""


## The weave line as shown (item 22): its text when visible, else empty.
func weave_note_text() -> String:
	return _weave_note.text if _weave_note.visible else ""
