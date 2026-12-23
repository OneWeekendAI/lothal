class_name StrengthMapCanvas
extends Control
## The strength map drawn (frame work item 4): the frame from above, every plate in its real outline with its slots and holes, each
## arm coloured along its length by how hard it works, the places that would break first marked with numbered pins.
##
## It draws from results stored once per change (`set_data`): the map (`StrengthMap.of_answer`) and the shapes
## (`StrengthMapShapes.build`). Nothing is worked out in `_draw` beyond turning stored numbers into colours.
##
## Never colour alone. A plate or part of an arm that is not checked is a flat grey with a hatch (the legend says "not checked yet")
## and is never given a colour of the ramp; an area over the limit is one solid `OVER` fill with a thin outline round the whole area
## (not round each slice); the place that breaks first has a numbered pin, and the pins are the rows of the list beside it.
##
## What is drawn is first worked out as a list of shapes (`plan()`: fills with their colour at every corner, hatch lines, outlines,
## lead lines, pins), and `_draw` only paints that list. The list is the test seam: a suite reads it instead of pixels.
##
## The ramp runs from blue through teal and green to yellow and gets lighter at every step, so it reads in greyscale and for the
## common colour-blindnesses; every stop is at least 3:1 against the panel it sits on (the tests measure both).

signal spot_hovered(spot: Dictionary)
signal spot_clicked(spot: Dictionary)
signal pin_clicked(n: int)
## A ring on a bolted joint was clicked (frame work item 6): the joint's id (`JointStrength` row `joint`).
signal joint_clicked(id: String)

const STOPS := [Color("3f7fd6"), Color("3bb3c4"), Color("a5d36a"), Color("ffe14d")]
## Over the limit: a colour no stop has, and always outlined.
const OVER := Color("ff4fa8")
const OVER_OUTLINE := Color(1.0, 1.0, 1.0, 0.95)
const OVER_OUTLINE_W := 1.0
const UNCHECKED_FILL := Color(0.30, 0.32, 0.37)
const UNCHECKED_HATCH := Color(0.62, 0.65, 0.71, 0.75)
## An arm the case does not push (one arm hits first: the others): flat, no hatch, a lighter grey than "not checked yet".
const NOT_PUSHED_FILL := Color(0.42, 0.46, 0.55)
const PLATE_EDGE := Color(0.80, 0.83, 0.90, 0.85)
const PIN_RADIUS := 9.0
const PIN_FILL := Color(0.06, 0.07, 0.10)
## The picked or hovered pin: an opaque blue, white digit on it.
const PIN_ON_FILL := Color("2f6fd0")
## Every pin is drawn at this size (ring included), picked or not, so the room each needs is the same.
const PIN_DRAWN := PIN_RADIUS + 2.0
const MARGIN := 14.0
const PIN_HIT := 13.0

var map := {}
var shapes := {}
var scale_mode := StrengthMap.COMPARE_PLACES
## The first break's share of its limit (1 / its times over), set by the block: on the places scale every part is shown against it (`JointRings.ranks`).
var places_ref := NAN
## The listed place the page has chosen (a row or a pin), 0 for none; and the one the pointer is over.
var picked := 0
var hovered := 0
## Per distinct arm, the value of each station on the chosen scale (cached by `set_data`).
var _values: Array = []
var _k := 1.0
var _origin := Vector2.ZERO
var _last_spot := {}
## Where each listed place's pin stands (pixels) and the point on the arm it stands for. A pin that would sit on another is moved
## sideways, with a line back to its place.
var _pins := {}
var _anchors := {}
## A spot clicked on an arm (`{arm, s_mm}`) that is not one of the listed places: ringed on the drawing while its reading stays.
var marked := {}
var _base_plan: Array = []
## The bolted joints' answers for this push (`JointStrength.for_case` rows, the Arms tab's "Bolts and holes" rows): each is ringed where it is, in the
## colour `JointRings.colour_of` gives it (the same scale as the arms, over the limit pink with the white outline, grey for not calculated).
var joints: Array = []
var joint_picked := ""
## The body plates' answer (item 7, `BodyPlates.for_answer`): each body plate is filled by its margin (`BodyRings`, the joints' scale and grey), each weak spot ringed.
var body: Dictionary = {}
## The standoffs (item 8 fix): `[{at (plan mm), times}]`, each post's weakest figure over every standoff tie of this push
## (`BodyPlates.standoff_tie`, the Hardware tab's "Standoff bending" row's own record); `times` NAN where no tie loads it: grey.
var standoffs: Array = []
## The id of the weak spot that breaks first overall (`FirstBreak` "body"), "" when it is not a spot: always labelled.
var body_first_spot := ""


func _init() -> void:
	custom_minimum_size = Vector2(240, 290)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


## The colour of a value on the ramp (0 to 1). Values past 1 are `OVER`'s business, not the ramp's.
static func ramp(v: float) -> Color:
	var t := clampf(v, 0.0, 1.0) * float(STOPS.size() - 1)
	var i := mini(int(t), STOPS.size() - 2)
	return (STOPS[i] as Color).lerp(STOPS[i + 1], t - float(i))


## Relative luminance (WCAG) of a colour.
static func luminance(c: Color) -> float:
	var lin := func(x: float) -> float: return x / 12.92 if x <= 0.03928 else pow((x + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## The index of the arm drawing that is pushed (-1: every one is).
func pushed_inst() -> int:
	var pushed := int(map.get("pushed_arm", -1))
	if pushed < 0:
		return -1
	for i in (shapes.get("insts", []) as Array).size():
		if int(shapes["insts"][i]["arm"]) == pushed:
			return i
	return -1


func is_pushed(inst_i: int) -> bool:
	if inst_i >= 0 and inst_i < (shapes.get("insts", []) as Array).size() and (map.get("unpushed", []) as Array).has(int(shapes["insts"][inst_i]["arm"])):
		return false
	var p := pushed_inst()
	return p < 0 or p == inst_i


func set_data(p_map: Dictionary, p_shapes: Dictionary, p_scale: String) -> void:
	map = p_map
	shapes = p_shapes
	scale_mode = p_scale
	marked = {}
	_refresh_values()
	_fit()
	queue_redraw()


func use_scale(p_scale: String) -> void:
	scale_mode = p_scale
	_refresh_values()
	_base_plan = []
	queue_redraw()


func set_places_ref(ref: float) -> void:
	if ref == places_ref or (is_nan(ref) and is_nan(places_ref)):
		return
	places_ref = ref
	_refresh_values()
	_base_plan = []
	queue_redraw()


func set_marked(spot: Dictionary) -> void:
	var m := {} if spot.is_empty() else {"arm": int(spot["arm"]), "s_mm": float(spot["s_mm"])}
	if m != marked:
		marked = m
		queue_redraw()


func set_joints(rows: Array) -> void:
	joints = rows
	queue_redraw()


## How many of the weakest calculated spots get their words beside the ring.
const WEAK_LABELS := 3


## The ids of the spots that get a label: the one that breaks first (`first_id`), flagged, over the limit, and the WEAK_LABELS lowest margins.
static func labelled_spots(spots: Array, first_id := "") -> Dictionary:
	var out := {}
	for id in label_order(spots, first_id):
		out[id] = true
	return out


## The same spots, most important first: the one that breaks first, flagged, over the limit (lowest margin first), then the weakest few. The room for words on
## the map is small, so `place_labels` gives them out in this order and the later ones may go without.
static func label_order(spots: Array, first_id := "") -> Array:
	var out: Array = []
	if first_id != "":
		out.append(first_id)
	var flagged: Array = []
	var over: Array = []
	var calc: Array = []
	for sp in spots:
		if str(sp["state"]) == BodyPlates.FLAGGED:
			flagged.append(sp)
		elif BodyRings.spot_is_over(sp):
			over.append(sp)
		elif str(sp["state"]) == BodyPlates.OK:
			calc.append(sp)
	var by_times := func(a, b): return float(a["times"]) < float(b["times"])
	over.sort_custom(by_times)
	calc.sort_custom(by_times)
	for sp in flagged + over + calc.slice(0, WEAK_LABELS):
		if not out.has(str(sp["id"])):
			out.append(str(sp["id"]))
	return out


## Where each wanted label goes so that no two labels (nor a fixed one in `obstacles`) touch and every one lies inside `bounds`. `wanted`: `[{id, at, r, w}]`
## most important first; `rings`: every ring's centre (a label avoids sitting on a ring, but may when nothing else is free). Returns `{id: {rect, leader}}`;
## `leader` is true when the label sits away from its ring (a line is drawn to it). A label that fits nowhere is left out, never overlapped.
static func place_labels(wanted: Array, obstacles: Array, rings: Array, bounds: Vector2, centre_x: float) -> Dictionary:
	var placed: Array = []
	for o in obstacles:
		placed.append(o)
	var out := {}
	for wnt in wanted:
		var at: Vector2 = wnt["at"]
		var w := float(wnt["w"])
		var r := float(wnt["r"])
		var best := Rect2()
		var best_cost := INF
		var sides: Array = [1.0, -1.0] if at.x >= centre_x else [-1.0, 1.0]
		for side in sides:
			for ex in LABEL_DX:
				for dy in LABEL_DY:
					var x: float = at.x + r + 3.0 + ex if side > 0.0 else at.x - r - 3.0 - ex - w
					var rect := Rect2(Vector2(clampf(x, 0.0, maxf(bounds.x - w, 0.0)), clampf(at.y - 9.0 + dy, 0.0, maxf(bounds.y - LABEL_H, 0.0))), Vector2(w, LABEL_H))
					if rect.end.x > bounds.x + 0.01 or rect.end.y > bounds.y + 0.01:
						continue
					var clash := false
					for q in placed:
						if rect.grow(1.0).intersects(q):
							clash = true
							break
					if clash:
						continue
					var cost := rect.get_center().distance_to(at) + (0.0 if side * (1.0 if at.x >= centre_x else -1.0) > 0.0 else 15.0)
					for c in rings:
						if rect.grow(r + 1.0).has_point(c) and not (c as Vector2).is_equal_approx(at):
							cost += 60.0
					if cost < best_cost:
						best_cost = cost
						best = rect
		if best_cost < INF:
			placed.append(best)
			var near := Vector2(clampf(at.x, best.position.x, best.end.x), clampf(at.y, best.position.y, best.end.y))
			out[str(wnt["id"])] = {"rect": best, "leader": near.distance_to(at) > r + 5.0}
	return out


## Label height, and the offsets tried from a ring: further out sideways, then up and down in steps.
const LABEL_H := 12.0
const LABEL_DX: Array = [0.0, 20.0, 45.0, 80.0, 120.0, 170.0]
const LABEL_DY: Array = [0.0, -13.0, 13.0, -26.0, 26.0, -39.0, 39.0, -52.0, 52.0, -65.0, 65.0, -78.0, 78.0, -91.0, 91.0, -104.0, 104.0, -117.0, 117.0]


func set_body(p_body: Dictionary, first_spot: Variant = null) -> void:
	body = p_body
	if first_spot != null:
		body_first_spot = str(first_spot)
	_base_plan = []
	queue_redraw()


func set_standoffs(posts: Array) -> void:
	standoffs = posts
	_base_plan = []
	queue_redraw()


## A standoff marker's colour: its share 1 / times on the scale in use (pink past the limit, as a joint), grey where not calculated.
static func standoff_colour(times: float, scale_id: String, ref: float) -> Color:
	if is_nan(times):
		return UNCHECKED_FILL
	return JointRings.share_colour(0.0 if is_inf(times) else 1.0 / times, scale_id, ref)


## A standoff's share of its limit, 1 / times (0 with no load, NAN not calculated): the joints' own value rule.
static func standoff_share(times: float) -> float:
	if is_nan(times):
		return NAN
	return 0.0 if is_inf(times) or times <= 0.0 else 1.0 / times


## Its over mark (the white outline): past the limit on the limit scale, past the first break on the ranked scale, as a joint's.
static func standoff_is_over(times: float, scale_id: String, ref: float) -> bool:
	var v := standoff_share(times)
	return not is_nan(v) and (v / ref > 1.0 + 1.0e-9 if JointRings.ranks(scale_id, ref) else v > 1.0)


func set_joint_picked(id: String) -> void:
	if id != joint_picked:
		joint_picked = id
		queue_redraw()


## The ring of a joint, in pixels: its centre and radius (round every bolt of it, at least RING_MIN_R).
func joint_ring(row: Dictionary) -> Dictionary:
	var at := to_px(row["position_mm"])
	var r := RING_MIN_R
	var hole: Array = row.get("bolt_hole_d_mm", [])
	var i := 0
	for c in row.get("bolt_centres", []):
		r = maxf(r, to_px(c).distance_to(at) + maxf(float(hole[i]) * 0.5 * _k, 2.5) + 6.0)
		i += 1
	return {"at": at, "r": r}


const RING_MIN_R := 12.0
## A weak spot of a body plate (a hole, slot, pocket or corner) is ringed this big, in pixels.
const SPOT_R := 8.0


## The joint whose ring is under a pixel ("" for none).
func joint_at(px: Vector2) -> String:
	var best := ""
	var best_d := INF
	for row in joints:
		var ring := joint_ring(row)
		var d := (ring["at"] as Vector2).distance_to(px)
		if d <= float(ring["r"]) + 4.0 and d < best_d:
			best_d = d
			best = str(row["joint"])
	return best


func set_picked(n: int) -> void:
	if n != picked:
		picked = n
		queue_redraw()


func set_hovered(n: int) -> void:
	if n != hovered:
		hovered = n
		queue_redraw()


func _refresh_values() -> void:
	_values.clear()
	if not bool(map.get("known", false)):
		return
	for a in map["arms"]:
		var prof: Dictionary = a["profile"]
		var vals := PackedFloat64Array()
		if bool(prof["known"]):
			var ranked := JointRings.ranks(scale_mode, places_ref) and float(prof["strength_mpa"]) > 0.0
			for i in (prof["stress_mpa"] as PackedFloat64Array).size():
				# Ranked (item 7d B): the arm's share of its limit over the first break's share, the same scale the joints and body plates are shown on.
				vals.append(StrengthMap.value_at(prof, i, StrengthMap.COMPARE_LIMIT, 0.0) / places_ref if ranked else StrengthMap.value_at(prof, i, scale_mode, float(map["frame_peak_mpa"])))
		_values.append(vals)


func _fit() -> void:
	_pins.clear()
	_anchors.clear()
	_base_plan = []
	if shapes.is_empty():
		return
	var b: Rect2 = shapes["bounds"]
	var avail := size - Vector2(MARGIN, MARGIN) * 2.0
	if b.size.x <= 0.0 or b.size.y <= 0.0 or avail.x <= 0.0 or avail.y <= 0.0:
		_k = 1.0
		return
	_k = minf(avail.x / b.size.x, avail.y / b.size.y)
	_origin = size * 0.5 - (b.position + b.size * 0.5) * _k
	_layout_pins()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT and not _last_spot.is_empty():
		_last_spot = {}
		spot_hovered.emit({})


func to_px(p: Vector2) -> Vector2:
	return _origin + p * _k


func to_mm(p: Vector2) -> Vector2:
	return (p - _origin) / _k


## The value of an arm's profile at `s_mm` from its grip, interpolated between stations (held at the last place past it).
func value_at_s(arm: int, s_mm: float) -> float:
	if arm >= _values.size():
		return 0.0
	var vals: PackedFloat64Array = _values[arm]
	var st: PackedFloat64Array = map["arms"][arm]["profile"]["s_mm"]
	if vals.is_empty():
		return 0.0
	if s_mm <= st[0]:
		return vals[0]
	for i in range(st.size() - 1):
		if s_mm <= st[i + 1]:
			var span := st[i + 1] - st[i]
			return lerpf(vals[i], vals[i + 1], (s_mm - st[i]) / span) if span > 0.0 else vals[i + 1]
	return vals[vals.size() - 1]


## The colour a value gets on the current scale: the ramp, or `OVER` past the limit.
func colour_of(v: float) -> Color:
	if is_nan(v):
		return UNCHECKED_FILL
	if scale_mode == StrengthMap.COMPARE_LIMIT and v > 1.0:
		return OVER
	return ramp(v)


## Where the pin of listed place `n` stands, in pixels, or (-1e9, -1e9).
func pin_px(n: int) -> Vector2:
	return _pins.get(n, Vector2(-1.0e9, -1.0e9))


func _pin_mm(n: int) -> Vector2:
	for pt in map.get("points", []):
		if int(pt["n"]) == n:
			for inst in shapes.get("insts", []):
				if int(inst["arm"]) == int(pt["arm"]):
					return StrengthMapShapes.point_on(inst, float(pt["s_mm"]))
	return Vector2(-1.0e9, -1.0e9)


## Every pin stands BESIDE the arm, never on it, with a thin line to the exact spot it marks (a dot on the spot). A pin is tried
## on both sides of its arm at growing distances and along the arm, and takes the nearest place that is inside the drawing, clear of
## every plate, clear of every pin already placed and clear of every marked spot (its own and the others': a pin must never cover
## a worst place). Pins go in number order, so place 1 gets the nearest free spot.
func _layout_pins() -> void:
	_pins.clear()
	_anchors.clear()
	if not bool(map.get("known", false)) or shapes.is_empty():
		return
	var gap := PIN_DRAWN * 2.0 + 4.0
	var anchors := {}
	for pt in map["points"]:
		var mm := _pin_mm(int(pt["n"]))
		if mm.x > -1.0e8:
			anchors[int(pt["n"])] = to_px(mm)
	var outlines: Array = []
	for pl in shapes["plates"]:
		outlines.append(_px_poly(pl["outline"]))
	for pt in map["points"]:
		var n := int(pt["n"])
		if not anchors.has(n):
			continue
		var anchor: Vector2 = anchors[n]
		var inst := _inst_of(int(pt["arm"]))
		var dir: Vector2 = inst["dir"] if not inst.is_empty() else Vector2.RIGHT
		var across := Vector2(-dir.y, dir.x)
		var half := _half_width_px(pt)
		var best := anchor
		var best_cost := INF
		for h in [0.0, 5.0, 10.0, 16.0, 24.0, 34.0, 46.0]:
			for side in [1.0, -1.0]:
				for k in [0, 1, -1, 2, -2, 3, -3, 4, -4]:
					var cand: Vector2 = anchor + across * float(side) * (half + PIN_DRAWN + 3.0 + float(h)) + dir * gap * 0.75 * float(k)
					var cost := anchor.distance_to(cand) + absf(float(k)) * 0.5
					cost += 1.0e5 * float(_pin_clashes(cand, n, anchors, outlines, gap))
					if cost < best_cost:
						best_cost = cost
						best = cand
		_pins[n] = best
		_anchors[n] = anchor


## How many rules a pin centred on `at` breaks: outside the box, on a plate or touching its edge, on another pin, on a marked spot.
func _pin_clashes(at: Vector2, n: int, anchors: Dictionary, outlines: Array, gap: float) -> int:
	var bad := 0
	var r := PIN_DRAWN
	if at.x < r or at.y < r or at.x > size.x - r or at.y > size.y - r:
		bad += 1
	for poly in outlines:
		var p: PackedVector2Array = poly
		if Geometry2D.is_point_in_polygon(at, p):
			bad += 1
			break
		var near := false
		for i in p.size():
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(at, p[i], p[(i + 1) % p.size()])
			near = near or q.distance_to(at) < r
		if near:
			bad += 1
			break
	for other in _pins:
		if int(other) != n and (_pins[other] as Vector2).distance_to(at) < gap - 0.5:
			bad += 1
			break
	for other in anchors:
		if (anchors[other] as Vector2).distance_to(at) < r + 3.0:
			bad += 1
			break
	return bad


## Half the width of the arm where place `pt` is, in pixels (the whole outline's width there, a slot's cut included).
func _half_width_px(pt: Dictionary) -> float:
	var prof: Dictionary = map["arms"][int(pt["arm"])]["profile"]
	var gross: PackedFloat64Array = prof["gross_mm"]
	var i := int(pt["index"])
	return (gross[i] if i < gross.size() else 8.0) * 0.5 * _k


## The listed place whose pin is under a pixel, 0 for none.
func pin_at(px: Vector2) -> int:
	for pt in map.get("points", []):
		var p := pin_px(int(pt["n"]))
		if p.x > -1.0e8 and p.distance_to(px) <= PIN_HIT:
			return int(pt["n"])
	return 0


## The place of an arm under a pixel: `{arm, station, s_mm, inst}` or `{}` (a plate that is not checked, or the background).
func spot_at(px: Vector2) -> Dictionary:
	if not bool(map.get("known", false)):
		return {}
	var mm := to_mm(px)
	for jt in shapes.get("joints", []):
		if Geometry2D.is_point_in_polygon(mm, jt["poly"]):
			return {}
	for sl in shapes.get("slices", []):
		if Geometry2D.is_point_in_polygon(mm, sl["poly"]) and is_pushed(int(sl["inst"])):
			var inst: Dictionary = shapes["insts"][int(sl["inst"])]
			var s := (mm - (inst["origin"] as Vector2)).dot(inst["dir"])
			var prof: Dictionary = map["arms"][int(inst["arm"])]["profile"]
			var across := Vector2(-(inst["dir"] as Vector2).y, (inst["dir"] as Vector2).x)
			return {"arm": int(inst["arm"]), "station": int(sl["station"]), "s_mm": clampf(s, 0.0, float(prof["free_mm"])), "inst": int(sl["inst"]),
				"off_mm": absf((mm - (inst["origin"] as Vector2)).dot(across))}
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var px: Vector2 = (event as InputEventMouseMotion).position
		var pin := pin_at(px)
		var spot := spot_at(px) if pin == 0 and joint_at(px) == "" else {}
		if pin != 0:
			var pt := _point(pin)
			spot = {"arm": int(pt["arm"]), "station": int(pt["index"]), "s_mm": float(pt["s_mm"]), "inst": -1, "n": pin}
		if spot != _last_spot:
			_last_spot = spot
			spot_hovered.emit(spot)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not spot.is_empty() or (pin == 0 and joint_at(px) != "") else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var px2: Vector2 = (event as InputEventMouseButton).position
		var pin2 := pin_at(px2)
		if pin2 != 0:
			pin_clicked.emit(pin2)
		elif joint_at(px2) != "":
			joint_clicked.emit(joint_at(px2))
		else:
			spot_clicked.emit(spot_at(px2))


func _point(n: int) -> Dictionary:
	for pt in map.get("points", []):
		if int(pt["n"]) == n:
			return pt
	return {}


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LothalTheme.SURFACE_BASE)
	for item in plan():
		_paint(item)


## The drawing as a list of shapes in pixels, back to front. Each item is a Dictionary with `t`:
##   fill     `poly`, `cols` (one colour per corner: the ramp runs across a slice), `what` (plate, slice, not_pushed, joint, over, hole)
##   hatch    `segs` (pairs of points), `col`, `what` (plate, joint)
##   outline  `poly` (closed), `col`, `w`, `what` (over, plate, hole)
##   lead     `from`, `to`: the line from a pin to the spot it marks, with a dot on the spot
##   cross    `from`, `to`: the line across the arm at the picked or hovered place
##   ring     `at`, `r`: the ring round a clicked spot
##   pin      `n`, `at`, `label`, `on` (picked or hovered)
func plan() -> Array:
	if _base_plan.is_empty():
		_base_plan = _build_base()
	var out := _base_plan.duplicate()
	if bool(map.get("known", false)) and not shapes.is_empty():
		out.append_array(_build_marks())
	return out


func _build_base() -> Array:
	var out: Array = []
	if shapes.is_empty():
		return out
	# Everything first as "not checked yet": plates in flat grey with their hatch.
	for pl in shapes["plates"]:
		out.append({"t": "fill", "what": "plate", "poly": _px_poly(pl["outline"]), "cols": PackedColorArray([UNCHECKED_FILL])})
	var seg := PackedVector2Array()
	for p in shapes["hatch"]:
		seg.append(to_px(p))
	if seg.size() >= 2:
		out.append({"t": "hatch", "what": "plate", "segs": seg, "col": UNCHECKED_HATCH})
	# The body plates (item 7), each filled by its own margin on the joints' scale; one not worked out stays the grey above.
	var bplates: Dictionary = body.get("plates", {})
	if bool(map.get("known", false)):
		for pl in shapes["plates"]:
			var bi := int(pl.get("index", -1))
			if not bplates.has(bi):
				continue
			var entry: Dictionary = bplates[bi]
			out.append({"t": "fill", "what": "body", "plate": bi, "poly": _px_poly(pl["outline"]), "cols": PackedColorArray([BodyRings.colour_of(entry, scale_mode, places_ref)]),
				"over": BodyRings.is_over(entry, scale_mode, places_ref), "value": BodyRings.value_of(entry, scale_mode, places_ref), "flagged": bool(entry.get("flagged", false))})
			if BodyRings.is_over(entry, scale_mode, places_ref):
				out.append({"t": "outline", "what": "body_over", "poly": _closed(_px_poly(pl["outline"])), "col": OVER_OUTLINE, "w": OVER_OUTLINE_W})
	# The part of a tube arm the hub plates hold is never checked: flat grey, never a colour.
	for held in shapes.get("held", []):
		out.append({"t": "fill", "what": "held", "poly": _px_poly(held["poly"]), "cols": PackedColorArray([UNCHECKED_FILL])})
		out.append({"t": "outline", "what": "held", "poly": _closed(_px_poly(held["poly"])), "col": PLATE_EDGE, "w": 1.0})
	if bool(map.get("known", false)):
		# Then the checked free length of each arm, in colour; where it is over the limit, one solid fill over it.
		for sl in shapes["slices"]:
			out.append(_slice_item(sl))
		var regions := _over_regions()
		for region in regions:
			out.append({"t": "fill", "what": "over", "inst": int(region["inst"]), "poly": _px_poly(region["poly"]), "cols": PackedColorArray([OVER])})
		for region in regions:
			out.append({"t": "outline", "what": "over", "inst": int(region["inst"]), "poly": _closed(_px_poly(region["poly"])), "col": OVER_OUTLINE, "w": OVER_OUTLINE_W})
		# A joint with no rated moment is not checked, whatever the tube beside it reads: grey and hatched over the colour.
		for jt in shapes.get("joints", []):
			out.append({"t": "fill", "what": "joint", "poly": _px_poly(jt["poly"]), "cols": PackedColorArray([UNCHECKED_FILL])})
			var js := PackedVector2Array()
			for q in jt["hatch"]:
				js.append(to_px(q))
			if js.size() >= 2:
				out.append({"t": "hatch", "what": "joint", "segs": js, "col": UNCHECKED_HATCH})
	for pl in shapes["plates"]:
		for hole in pl["holes"]:
			var hp := _px_poly(hole)
			if hp.size() >= 3:
				out.append({"t": "fill", "what": "hole", "poly": hp, "cols": PackedColorArray([LothalTheme.SURFACE_BASE])})
				out.append({"t": "outline", "what": "hole", "poly": _closed(hp), "col": PLATE_EDGE, "w": 1.0})
		out.append({"t": "outline", "what": "plate", "poly": _closed(_px_poly(pl["outline"])), "col": PLATE_EDGE, "w": 1.0})
	return out


## One slice of an arm: its corners coloured by the value of THIS arm at each corner's distance from the grip.
func _slice_item(sl: Dictionary) -> Dictionary:
	var inst: Dictionary = shapes["insts"][int(sl["inst"])]
	var arm := int(inst["arm"])
	var poly: PackedVector2Array = sl["poly"]
	if not is_pushed(int(sl["inst"])):
		return {"t": "fill", "what": "not_pushed", "inst": int(sl["inst"]), "poly": _px_poly(poly), "cols": PackedColorArray([NOT_PUSHED_FILL])}
	var s_list: PackedFloat64Array = sl["s"]
	var cols := PackedColorArray()
	for i in poly.size():
		var v := value_at_s(arm, s_list[i])
		# Item 7f: a corner past the limit is the over colour, never the ramp's top (yellow), so an arm over its limit is never drawn as if it held.
		cols.append(colour_of(v))
	return {"t": "fill", "what": "slice", "inst": int(sl["inst"]), "poly": _px_poly(poly), "cols": cols}


## The parts of the arms over the limit (only on the limit scale), in mm: each slice's part past the place where its value crosses 1,
## and the parts of one arm joined into one area, so the outline goes round the area and not round each slice.
func _over_regions() -> Array:
	var out: Array = []
	if scale_mode != StrengthMap.COMPARE_LIMIT:
		return out
	var per_inst := {}
	for sl in shapes["slices"]:
		var ii := int(sl["inst"])
		if not is_pushed(ii):
			continue
		for piece in _over_pieces(sl):
			var list: Array = per_inst.get(ii, [])
			var merged := false
			for k in list.size():
				var m := Geometry2D.merge_polygons(list[k], piece)
				if m.size() == 1:
					list[k] = m[0]
					merged = true
					break
			if not merged:
				list.append(piece)
			per_inst[ii] = list
	for ii in per_inst:
		for poly in per_inst[ii]:
			out.append({"inst": int(ii), "poly": poly})
	return out


func _over_pieces(sl: Dictionary) -> Array:
	var inst: Dictionary = shapes["insts"][int(sl["inst"])]
	var arm := int(inst["arm"])
	var poly: PackedVector2Array = sl["poly"]
	var s_list: PackedFloat64Array = sl["s"]
	var s0 := INF
	var s1 := -INF
	for x in s_list:
		s0 = minf(s0, x)
		s1 = maxf(s1, x)
	var v0 := value_at_s(arm, s0)
	var v1 := value_at_s(arm, s1)
	if is_nan(v0) or is_nan(v1) or (v0 <= 1.0 and v1 <= 1.0):
		return []
	if v0 > 1.0 and v1 > 1.0:
		return [poly]
	var cross := s0 + (1.0 - v0) / (v1 - v0) * (s1 - s0)
	var origin: Vector2 = inst["origin"]
	var dir: Vector2 = inst["dir"]
	var nrm := Vector2(-dir.y, dir.x) * StrengthMapShapes.BIG_MM
	var lo := cross if v1 > 1.0 else s0 - 1.0
	var hi := s1 + 1.0 if v1 > 1.0 else cross
	var rect := PackedVector2Array([origin + dir * lo - nrm, origin + dir * hi - nrm, origin + dir * hi + nrm, origin + dir * lo + nrm])
	var out: Array = []
	for piece in Geometry2D.intersect_polygons(poly, rect):
		if (piece as PackedVector2Array).size() >= 3:
			out.append(piece)
	return out


func _build_marks() -> Array:
	var out: Array = []
	var order: Array = []
	for pt in map["points"]:
		order.append(int(pt["n"]))
	order.reverse()
	if not marked.is_empty():
		var minst := _inst_of(int(marked["arm"]))
		if not minst.is_empty():
			out.append({"t": "ring", "at": to_px(StrengthMapShapes.point_on(minst, float(marked["s_mm"]))), "r": 6.0})
	if bool(map.get("show_push", false)):
		for ii in (shapes["insts"] as Array).size():
			var pinst: Dictionary = shapes["insts"][ii]
			var pprof: Dictionary = map["arms"][int(pinst["arm"])]["profile"]
			if is_pushed(ii) and bool(pprof["known"]):
				var at_s := maxf(float(pprof["free_mm"]) - float(map.get("from_tip_mm", 0.0)), 0.0)
				out.append({"t": "push", "at": to_px(StrengthMapShapes.point_on(pinst, at_s)), "inst": ii, "s_mm": at_s})
	for row in joints:
		var ring := joint_ring(row)
		var bolts: Array = []
		var hole: Array = row.get("bolt_hole_d_mm", [])
		for i in (row.get("bolt_centres", []) as Array).size():
			bolts.append({"at": to_px(row["bolt_centres"][i]), "r": maxf(float(hole[i]) * 0.5 * _k, 2.5) + 1.0})
		out.append({"t": "joint", "id": str(row["joint"]), "at": ring["at"], "r": ring["r"], "col": JointRings.colour_of(row, scale_mode, places_ref), "over": JointRings.is_over(row, scale_mode, places_ref),
			"calculated": str(row["state"]) != "not_calculated", "picked": str(row["joint"]) == joint_picked, "bolts": bolts,
			"label": "%d x M%s" % [int(row["bolts"]), FrameHardware._trim(float(row["thread_d_mm"]))], "value": JointRings.shown(JointRings.value_of(row), scale_mode, places_ref)})
	for n in order:
		var p := pin_px(n)
		if p.x < -1.0e8:
			continue
		var from: Vector2 = _anchors[n]
		if from.distance_to(p) > 1.0:
			out.append({"t": "lead", "n": n, "from": from, "to": p})
		var on: bool = n == picked or n == hovered
		if on:
			var pt := _point(n)
			var inst := _inst_of(int(pt["arm"]))
			if not inst.is_empty():
				var across := Vector2(-(inst["dir"] as Vector2).y, (inst["dir"] as Vector2).x)
				var half := _arm_half_px(inst)
				out.append({"t": "cross", "n": n, "from": from - across * half, "to": from + across * half})
		out.append({"t": "pin", "n": n, "at": p, "label": str(n), "on": on})
	# The body plates' weak spots (item 7): a ring where each is, in the colour its margin has; a sharp corner has no margin and its own ring.
	for sp in body.get("spots", []):
		out.append({"t": "spot", "id": str(sp["id"]), "plate": int(sp["plate"]), "at": to_px(sp["at"]), "r": SPOT_R, "col": BodyRings.spot_colour(sp, scale_mode, places_ref), "flagged": str(sp["state"]) == "flagged",
			"over": BodyRings.spot_is_over(sp, scale_mode, places_ref), "label": BodyRings.spot_label(sp), "value": BodyRings.spot_value(sp, scale_mode, places_ref)})
	# The standoffs (item 8 fix): a small square at each, in the colour its tie margin has.
	for so in standoffs:
		var st := float(so.get("times", NAN))
		out.append({"t": "standoff", "plan": so["at"], "at": to_px(so["at"]), "times": st, "col": standoff_colour(st, scale_mode, places_ref),
			"value": JointRings.shown(standoff_share(st), scale_mode, places_ref), "over": standoff_is_over(st, scale_mode, places_ref)})
	# The joints' words last, so no pin or lead line is drawn over them.
	var taken: Array = []
	var font := ThemeDB.fallback_font
	for item in out.duplicate():
		if str(item["t"]) == "joint":
			var jw := font.get_string_size(str(item["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 4.0
			var jrect := joint_label_rect(item["at"], float(item["r"]), jw, to_px(Vector2.ZERO).x, size.x, size.y)
			taken.append(jrect)
			out.append({"t": "jlabel", "at": item["at"], "r": item["r"], "label": item["label"], "rect": jrect})
	# Every weak spot has its ring, but a plate can have a dozen holes: the words go only beside the places that matter (the one that breaks first, a sharp corner,
	# one over the limit, the WEAK_LABELS weakest), laid out so no two labels touch and none leaves the canvas (a line joins a label that had to move to its ring).
	# A place that finds no room goes without words; the full name of every spot is on the Tests tab.
	var spots: Array = body.get("spots", [])
	var by_id := {}
	var ring_at: Array = []
	for item in out:
		if str(item["t"]) == "spot":
			by_id[str(item["id"])] = item
			ring_at.append(item["at"])
	var wanted: Array = []
	for id in label_order(spots, body_first_spot):
		if by_id.has(id):
			var it: Dictionary = by_id[id]
			wanted.append({"id": id, "at": it["at"], "r": it["r"], "w": font.get_string_size(str(it["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 4.0})
	var spot_boxes := place_labels(wanted, taken, ring_at, size, to_px(Vector2.ZERO).x)
	for id in label_order(spots, body_first_spot):
		if spot_boxes.has(id):
			var it2: Dictionary = by_id[id]
			out.append({"t": "slabel", "id": id, "at": it2["at"], "r": it2["r"], "label": it2["label"], "rect": spot_boxes[id]["rect"], "leader": spot_boxes[id]["leader"]})
	return out


func _paint(item: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	match str(item["t"]):
		"fill":
			var cols: PackedColorArray = item["cols"]
			var poly: PackedVector2Array = item["poly"]
			if poly.size() < 3:
				return
			if cols.size() == 1:
				draw_colored_polygon(poly, cols[0])
			else:
				draw_polygon(poly, cols)
		"hatch":
			draw_multiline(item["segs"], item["col"], 1.0)
		"outline":
			draw_polyline(item["poly"], item["col"], float(item["w"]))
		"lead":
			draw_line(item["from"], item["to"], Color(1, 1, 1, 0.9), 1.5)
			draw_circle(item["from"], 2.5, Color.WHITE)
		"cross":
			draw_line(item["from"], item["to"], Color.WHITE, 2.0)
		"push":
			var q: Vector2 = item["at"]
			var dia := PackedVector2Array([q + Vector2(0, -7), q + Vector2(7, 0), q + Vector2(0, 7), q + Vector2(-7, 0)])
			draw_colored_polygon(dia, Color.WHITE)
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -4), q + Vector2(4, 0), q + Vector2(0, 4), q + Vector2(-4, 0)]), PIN_FILL)
		"ring":
			draw_arc(item["at"], float(item["r"]), 0.0, TAU, 24, Color.WHITE, 2.0)
		"joint":
			var q: Vector2 = item["at"]
			var rr := float(item["r"])
			for b in item["bolts"]:
				draw_arc(b["at"], float(b["r"]), 0.0, TAU, 16, Color.WHITE, 1.0)
			# A white halo under the colour, so the ring reads over any plate or arm colour; over the limit it is outlined again outside.
			draw_arc(q, rr, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 7.0)
			draw_arc(q, rr, 0.0, TAU, 32, item["col"], 4.5)
			if bool(item["over"]) or bool(item["picked"]):
				draw_arc(q, rr + 3.0, 0.0, TAU, 32, Color.WHITE, 2.0 if bool(item["picked"]) else 1.0)
		"spot":
			var sq: Vector2 = item["at"]
			var sr := float(item["r"])
			draw_arc(sq, sr, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 6.0)
			draw_arc(sq, sr, 0.0, TAU, 24, item["col"], 3.5)
			if bool(item["flagged"]):
				# A sharp corner: two crossing white strokes through the ring say "no figure", whatever the plate beside it reads.
				draw_line(sq + Vector2(-sr, -sr) * 0.7, sq + Vector2(sr, sr) * 0.7, Color.WHITE, 2.0)
				draw_line(sq + Vector2(-sr, sr) * 0.7, sq + Vector2(sr, -sr) * 0.7, Color.WHITE, 2.0)
			elif bool(item["over"]):
				draw_arc(sq, sr + 3.0, 0.0, TAU, 24, Color.WHITE, 1.0)
		"standoff":
			var c: Vector2 = item["at"]
			draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color(1, 1, 1, 0.9))
			draw_rect(Rect2(c - Vector2(3.5, 3.5), Vector2(7, 7)), item["col"])
			if bool(item["over"]):
				draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), Color.WHITE, false, 1.0)
		"slabel":
			var sbox: Rect2 = item["rect"]
			if bool(item["leader"]):
				var sat: Vector2 = item["at"]
				var snear := Vector2(clampf(sat.x, sbox.position.x, sbox.end.x), clampf(sat.y, sbox.position.y, sbox.end.y))
				draw_line(sat, snear, Color(1, 1, 1, 0.9), 1.0)
			draw_rect(sbox, Color(PIN_FILL, 0.8))
			draw_string(font, sbox.position + Vector2(2.0, 9.0), str(item["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
		"jlabel":
			var box: Rect2 = item["rect"]
			draw_rect(box, Color(PIN_FILL, 0.8))
			draw_string(font, box.position + Vector2(2.0, 9.0), str(item["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
		"pin":
			var p: Vector2 = item["at"]
			var on: bool = item["on"]
			draw_circle(p, PIN_DRAWN, Color(1, 1, 1, 0.95))
			draw_circle(p, PIN_RADIUS, PIN_ON_FILL if on else PIN_FILL)
			var label: String = item["label"]
			var fs := 12 if label.length() < 2 else 10
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, p + Vector2(-w * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Where a joint's label sits: on the side of its ring that faces AWAY from the frame's centre line (`centre_x`), so a ring at the arm's root never
## puts its words under the centre plate, and kept inside the canvas (`width`) so the end of a long label is never cut off at the edge.
## `height` < 0 leaves the label's height unclamped (callers that only lay out sideways); the map passes its own height, so a ring near the top or
## bottom edge keeps its words inside the canvas (item 7c: at 1024x600 a ring at the top wrote its label above the canvas).
static func joint_label_rect(ring_at: Vector2, ring_r: float, label_w: float, centre_x: float, width: float, height := -1.0) -> Rect2:
	var left := ring_at.x < centre_x
	var x := ring_at.x - ring_r - 3.0 - label_w if left else ring_at.x + ring_r + 3.0
	x = clampf(x, 0.0, maxf(width - label_w, 0.0))
	var y := ring_at.y - 9.0
	if height >= 0.0:
		y = clampf(y, 0.0, maxf(height - LABEL_H, 0.0))
	return Rect2(Vector2(x, y), Vector2(label_w, LABEL_H))


func _inst_of(arm: int) -> Dictionary:
	for inst in shapes.get("insts", []):
		if int(inst["arm"]) == arm:
			return inst
	return {}


func _arm_half_px(_inst: Dictionary) -> float:
	return 14.0


func _px_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(to_px(p))
	return out


static func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	if poly.size() > 0:
		out.append(poly[0])
	return out
