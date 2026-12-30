class_name Callouts
extends RefCounted
## Callouts that explain why (PLAN Section 8), as pure data and pure arithmetic, so the table and
## the layout are testable headless.
##
## ## The table
##
## One row per callout: the pick address its pin sits on, the addresses that expand it (hover or
## selection), its name, ONE hand-written why-sentence, and the ONE number it drives, named as a
## `Build` method (`method`) and a format string. Nothing here types a number: `number_text` calls
## the method on the current Build, and a test calls the same method and compares the label.
## The confidence tag comes from the fitted part's catalogue source (PartFacts.confidence), or
## "computed" for a number Build works out itself.
##
## ## The layout
##
## `layout` takes generic ITEMS ({id, pin, size, priority, kind}), not callouts: anything that
## wants a pin on a part and a label beside the drone (Section 8's part-anchored warnings next)
## is fed through the same call and obeys the same rules:
## - a label sits beside the drone's silhouette, outside the silhouette's extent along its own rows
##   (left labels left of everything drawn in their rows, right labels right of it), so it can
##   never cover the drone;
## - it never covers an avoid rect (readouts, inspector, shelf, tool row, picker, buttons) or
##   another label, all grown by GAP;
## - labels on one side keep their pins' vertical order, and no leader crosses another leader or
##   passes through another label;
## - of the free rows, the one whose leader runs over the least of the drone wins (then the nearest);
## - items are placed in priority order (1 first). One with no free row beside the drone goes in a gap
##   between its parts; a WARNING with no gap either goes over the drone, so a warning is never lost for want
##   of room. Any other that cannot be placed is dropped, least important first; at most `cap` are shown.

const MAX_SHOWN := 6
const GAP := 8.0             ## label to silhouette, to a UI rect, to another label (px)
const MARGIN := 16.0         ## label to the screen edge (px)
const LEADER_MIN := 18.0     ## shortest leader, where nothing drawn is in the label's rows (px)
const ROW_PX := 2.0          ## the silhouette profile's row height (px)
const SCAN_STEP := 3.0       ## label y candidates (px)
const RUN := 16              ## rows the profile's extent is kept over, as well as row by row (a power of two)
const CELL_PX := 8.0         ## the coverage grid's cell: where on screen the drone is drawn (px)
const COVER_COST := 2.0      ## a leader px over the drone costs this many px of distance
const PIN_CLEAR := 9.0       ## a leader passing this close to another pin runs through its disc (px)
const PIN_COST := 300.0      ## and costs this many px of distance
const SIDE_COST := 60.0      ## what crossing to the other side must save (px), so a label does not hop sides
## Rows `_place` has weighed since the program started: what a test counts to hold the layout's cost down.
static var tried := 0

const GAP_STEP := 24.0       ## the gap search's grid (px)

## Callouts, in priority order. A pin's number is its place among the callouts SHOWN (1..n), not its row.
## anchor: the 5"'s address; `anchor_for` finds the same part on a model that names its arms otherwise.
## method: a Build method returning the number; format: printf for it; confidence: the selection
## category whose catalogue source sets the tag, or "computed".
const TABLE := [
	{"id": "battery", "anchor": "part/battery", "match": ["part/battery"], "name": "Battery",
		"why": "Cells in series set the speed; capacity sets the time. It is also a third of your weight.",
		"method": "battery_mass_g", "format": "%.0f g pack", "confidence": "battery"},
	{"id": "motors", "anchor": "part/motor/FR", "match": ["part/motor/"], "name": "Motors",
		"why": "KV times the pack's volts sets how fast the props can spin; the current limit sets how hard.",
		"method": "max_rpm_at_nominal", "format": "%.0f rpm top", "confidence": "motor"},
	{"id": "props", "anchor": "part/prop/FL", "match": ["part/prop/"], "name": "Props",
		"why": "Diameter and pitch turn spin into thrust; a bigger bite pulls harder and draws more current.",
		"method": "max_total_thrust_n", "format": "%.1f N bench thrust", "confidence": "propeller"},
	{"id": "frame", "anchor": "frame/arm/BL", "match": ["frame/"], "name": "Frame",
		"why": "The arms carry every motor's thrust into one body; the pockets cut weight. How hard each arm bends, and where it would break, is shown in the Arms tab.",
		"method": "frame_mass_g", "format": "%.0f g frame", "confidence": "frame"},
	{"id": "stack", "anchor": "part/stack", "match": ["part/stack", "part/aio"], "name": "FC / ESC stack",
		"why": "The ESC hands the pack's current to the motors; its rating caps how hard they can pull.",
		"method": "esc_max_amps", "format": "%.0f A continuous", "confidence": "esc"},
	{"id": "wiring", "anchor": "part/wires", "match": ["part/wires"], "name": "Wiring",
		"why": "Every amp the motors draw runs through these wires; thin wire costs volts and weighs little.",
		"method": "harness_mass_g", "format": "%.1f g harness", "confidence": "computed"},
]


static func entry(id: String) -> Dictionary:
	for e in TABLE:
		if String(e["id"]) == id:
			return e
	return {}


## The address callout `e`'s pin sits on, given the addresses drawn: the same part on another arm's name (a hex's
## part/motor/M1), or the frame however this model draws it. "" when the part is not drawn at all.
static func anchor_for(e: Dictionary, have: Array) -> String:
	var a := String(e["anchor"])
	var same := WarningPins.same_part(a, have)
	return same if same != "" or not a.begins_with("frame/") else WarningPins.resolve_anchor(a, have)


## Numbers the placed callouts 1..n in table order (warnings keep no number).
static func number_shown(placed: Array) -> void:
	var n := 0
	for e in TABLE:
		for p in placed:
			if String(p["kind"]) == "callout" and String(p["id"]) == String(e["id"]):
				n += 1
				p["number"] = n


## The callout's number, from its named Build method. NAN without a build or a method.
static func value_of(e: Dictionary, b: Build) -> float:
	if b == null or not b.has_method(String(e["method"])):
		return NAN
	return float(b.call(String(e["method"])))


static func number_text(e: Dictionary, b: Build) -> String:
	var v := value_of(e, b)
	return "" if is_nan(v) else String(e["format"]) % v


static func confidence_of(e: Dictionary, session: DesignSession, catalog: PartsCatalog) -> String:
	var cat := String(e["confidence"])
	if cat == "computed":
		return "computed"
	if cat == "frame" and not session.frame_edit(catalog).is_empty():
		return "computed from your edit"
	var part := catalog.get_part(String(session.selection.get(cat, "")))
	# The pack's callout on the 3D view says what the part sheet and the short facts say, by the same rule.
	if cat == "battery" and not part.is_empty():
		return PartFacts.battery_confidence(part)
	return PartFacts.part_confidence(part)


## Whether hovering or selecting `address` expands callout `e`.
static func matches(e: Dictionary, address: String) -> bool:
	if address == "":
		return false
	for p in e["match"]:
		if address == String(p) or (String(p).ends_with("/") and address.begins_with(String(p))):
			return true
	return false


# ---------------------------------------------------------------------------
# Silhouette
# ---------------------------------------------------------------------------

## The convex hull points of a mesh, in its own space (QuickHull through the engine).
static func hull_points(mesh: Mesh) -> PackedVector3Array:
	var shape := mesh.create_convex_shape(true, false)
	return shape.points if shape != null else PackedVector3Array()


## Each hull (stage-space points) projected through `view`: one convex polygon (px, y down) per mesh.
## A point behind the camera drops its mesh (it cannot be outlined on screen).
static func silhouette(view: CameraRig, hulls: Array, size: Vector2) -> Array:
	var out: Array = []
	# The camera once, not once a point: this runs on every frame of an orbit.
	var to_view := Transform3D(view.basis(), view.position()).affine_inverse()
	var t := tan(deg_to_rad(CameraRig.FOV_DEG) * 0.5)
	var half := 0.5 * size
	var scale := Vector2(half.x / (t * view.aspect), half.y / t)
	for pts: PackedVector3Array in hulls:
		var flat := PackedVector2Array()
		var behind := false
		for q in to_view * pts:
			if q.z >= 0.0:
				behind = true
				break
			flat.append(Vector2(half.x - q.x * scale.x / q.z, half.y + q.y * scale.y / q.z))
		if behind or flat.size() < 3:
			continue
		out.append(Geometry2D.convex_hull(flat))
	return out


## Per screen row (ROW_PX tall): the leftmost and rightmost x of anything drawn in it (INF / -INF
## for an empty row). Exact for polygons: within a band, a polygon's extreme x lies on its boundary.
static func row_profile(polys: Array, size: Vector2) -> Dictionary:
	var rows := int(ceil(size.y / ROW_PX)) + 1
	var out := _spans(polys, size, rows, ROW_PX)
	# Each row's extent over the RUN rows from it on, by doubling, so a label's band is two or three reads, not twenty.
	var lo: PackedFloat32Array = out["lo"].duplicate()
	var hi: PackedFloat32Array = out["hi"].duplicate()
	var step := 1
	while step < RUN:
		for r in rows - step:
			var l := lo[r + step]
			var h := hi[r + step]
			if l < lo[r]:
				lo[r] = l
			if h > hi[r]:
				hi[r] = h
		step *= 2
	out["run_lo"] = lo
	out["run_hi"] = hi
	return out


static func _spans(polys: Array, size: Vector2, rows: int, row_px: float) -> Dictionary:
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	lo.resize(rows)
	hi.resize(rows)
	lo.fill(INF)
	hi.fill(-INF)
	for poly in polys:
		var n := (poly as PackedVector2Array).size()
		for i in n:
			var a: Vector2 = poly[i]
			var c: Vector2 = poly[(i + 1) % n]
			if a.y > c.y:
				var top := c
				c = a
				a = top
			var y0 := a.y
			var y1 := c.y
			if y1 < 0.0 or y0 > size.y:
				continue
			var r0 := clampi(int(y0 / row_px), 0, rows - 1)
			var r1 := clampi(int(y1 / row_px), 0, rows - 1)
			if r0 == r1:
				# Within one row (most of a small part's edges): its ends are its extremes.
				var x0 := a.x
				var x1 := c.x
				if y0 < 0.0 or y1 > rows * row_px:
					var k := (c.x - a.x) / (y1 - y0)
					x0 = a.x + (maxf(y0, 0.0) - y0) * k
					x1 = a.x + (minf(y1, rows * row_px) - y0) * k
				if x0 > x1:
					var swap := x0
					x0 = x1
					x1 = swap
				if x0 < lo[r0]:
					lo[r0] = x0
				if x1 > hi[r0]:
					hi[r0] = x1
				continue
			# Down the edge, row by row: where it leaves one row it enters the next.
			var slope := (c.x - a.x) / (y1 - y0)
			var xa := a.x + (maxf(y0, 0.0) - y0) * slope
			var dx := slope * row_px
			var xb := a.x + ((r0 + 1) * row_px - y0) * slope
			var last := a.x + (minf(y1, (r1 + 1) * row_px) - y0) * slope
			for r in range(r0, r1 + 1):
				if r == r1:
					xb = last
				var x0 := xa
				var x1 := xb
				if x0 > x1:
					x0 = xb
					x1 = xa
				if x0 < lo[r]:
					lo[r] = x0
				if x1 > hi[r]:
					hi[r] = x1
				xa = xb
				xb += dx
	return {"lo": lo, "hi": hi}


## The silhouette's extent over the rows [y0, y1]: Vector2(leftmost, rightmost).
static func band_extent(profile: Dictionary, y0: float, y1: float) -> Vector2:
	var lo: PackedFloat32Array = profile["lo"]
	var hi: PackedFloat32Array = profile["hi"]
	var r0 := clampi(int(floor(y0 / ROW_PX)), 0, lo.size() - 1)
	var r1 := clampi(int(floor(y1 / ROW_PX)), 0, lo.size() - 1)
	var out := Vector2(INF, -INF)
	if r1 - r0 + 1 >= RUN:
		lo = profile["run_lo"]
		hi = profile["run_hi"]
		var r := r0
		while r < r1 - RUN + 1:
			out.x = minf(out.x, lo[r])
			out.y = maxf(out.y, hi[r])
			r += RUN
		r0 = r1 - RUN + 1
		r1 = r0
	for r in range(r0, r1 + 1):
		out.x = minf(out.x, lo[r])
		out.y = maxf(out.y, hi[r])
	return out


## Which CELL_PX cells anything is drawn in: {cols, rows, cells (1 = drawn)}. A cell a polygon only touches counts.
static func coverage(polys: Array, size: Vector2) -> Dictionary:
	var cols := int(ceil(size.x / CELL_PX))
	var rows := int(ceil(size.y / CELL_PX))
	var cells := PackedByteArray()
	cells.resize(cols * rows)
	for poly in polys:
		var s := _spans([poly], size, rows, CELL_PX)
		var lo: PackedFloat32Array = s["lo"]
		var hi: PackedFloat32Array = s["hi"]
		var y0 := INF
		var y1 := -INF
		for p: Vector2 in poly:
			y0 = minf(y0, p.y)
			y1 = maxf(y1, p.y)
		for r in range(maxi(0, int(maxf(y0, 0.0) / CELL_PX)), mini(rows - 1, int(minf(y1, size.y) / CELL_PX)) + 1):
			if lo[r] > hi[r] or hi[r] < 0.0 or lo[r] > size.x:
				continue
			for c in range(maxi(0, int(lo[r] / CELL_PX)), mini(cols - 1, int(hi[r] / CELL_PX)) + 1):
				cells[r * cols + c] = 1
	return {"cols": cols, "rows": rows, "cells": cells}


## How much of the segment runs over the drone (px).
static func covered_px(cover: Dictionary, a: Vector2, b: Vector2) -> float:
	var cols: int = cover["cols"]
	var rows: int = cover["rows"]
	var cells: PackedByteArray = cover["cells"]
	var n := maxi(1, int(a.distance_to(b) / (2.0 * CELL_PX)))
	var on := 0
	for k in n:
		var p := a.lerp(b, (k + 0.5) / n) / CELL_PX
		var x := int(p.x)
		var y := int(p.y)
		if x >= 0 and y >= 0 and x < cols and y < rows:
			on += cells[y * cols + x]
	return on * a.distance_to(b) / n


## How many other pins the leader runs through (one beside its own pin is nudged clear when drawn).
static func _pins_hit(pins: Array, pin: Vector2, end: Vector2) -> int:
	var n := 0
	for q: Vector2 in pins:
		if q.distance_to(pin) > 2.0 * PIN_CLEAR and Geometry2D.get_closest_point_to_segment(q, pin, end).distance_to(q) < PIN_CLEAR:
			n += 1
	return n


static func _rect_covered(cover: Dictionary, r: Rect2) -> bool:
	var cols: int = cover["cols"]
	var cells: PackedByteArray = cover["cells"]
	for y in range(maxi(0, int(r.position.y / CELL_PX)), mini(int(cover["rows"]) - 1, int(r.end.y / CELL_PX)) + 1):
		for x in range(maxi(0, int(r.position.x / CELL_PX)), mini(cols - 1, int(r.end.x / CELL_PX)) + 1):
			if cells[y * cols + x] == 1:
				return true
	return false


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

## Places `items` ([{id, pin: Vector2 px, size: Vector2, priority: int, kind?}]) beside the
## silhouette `polys`, clear of `avoid` (Rect2 px) and each other. Returns the placed ones:
## [{id, kind, pin, rect, side ("left"|"right"), end (the leader's label end)}], in priority order.
static func layout(items: Array, polys: Array, avoid: Array, size: Vector2, cap: int = MAX_SHOWN) -> Array:
	var profile := row_profile(polys, size)
	var cover := coverage(polys, size)
	var mid := 0.5 * size.x
	var ext := Vector2(INF, -INF)
	for poly in polys:
		for p in (poly as PackedVector2Array):
			ext.x = minf(ext.x, p.x)
			ext.y = maxf(ext.y, p.x)
	if ext.x < ext.y:
		mid = 0.5 * (ext.x + ext.y)
	var pool := items.filter(func(it):
		var p: Vector2 = it["pin"]
		return p.x >= 0.0 and p.y >= 0.0 and p.x <= size.x and p.y <= size.y)
	pool.sort_custom(func(a, b): return int(a["priority"]) < int(b["priority"]))
	cover["pins"] = pool.map(func(it): return it["pin"])
	# Short leaders first; but a label lost to them is worse than a long leader, so a tighter packing that shows more wins.
	var placed := _place_all(pool, mid, profile, cover, avoid, size, cap, true)
	if placed.size() < mini(cap, pool.size()):
		var tight := _place_all(pool, mid, profile, cover, avoid, size, cap, false)
		if tight.size() > placed.size():
			return tight
	return placed


static func _place_all(pool: Array, mid: float, profile: Dictionary, cover: Dictionary, avoid: Array, size: Vector2, cap: int,
		hop: bool) -> Array:
	var placed: Array = []
	for it in pool:
		if placed.size() >= cap:
			break
		var pin: Vector2 = it["pin"]
		var first := "left" if pin.x < mid else "right"
		var second := "right" if first == "left" else "left"
		var got := _place(it, first, placed, profile, cover, avoid, size)
		if got.is_empty() or (hop and float(got["cost"]) > SIDE_COST):
			# Far across the drone on its own side: the other side may be clear.
			var other := _place(it, second, placed, profile, cover, avoid, size,
				INF if got.is_empty() else float(got["cost"]) - SIDE_COST)
			if not other.is_empty():
				got = other
		if got.is_empty():
			got = _place_in_gap(it, placed, cover, avoid, size, true)
		if got.is_empty() and String(it.get("kind", "callout")) == "warning":
			got = _place_in_gap(it, placed, cover, avoid, size, false)
		if not got.is_empty():
			placed.append(got)
	return placed


## The cheapest free row on `side` that costs less than `under`; {} when there is none.
static func _place(it: Dictionary, side: String, placed: Array, profile: Dictionary, cover: Dictionary,
		avoid: Array, size: Vector2, under: float = INF) -> Dictionary:
	var pin: Vector2 = it["pin"]
	var sz: Vector2 = it["size"]
	# Same-side neighbours by pin y: this label must sit between their labels.
	var top := MARGIN
	var bottom := size.y - MARGIN
	for q in placed:
		if q["side"] != side:
			continue
		var qp: Vector2 = q["pin"]
		var qr: Rect2 = q["rect"]
		if qp.y <= pin.y:
			top = maxf(top, qr.end.y + GAP)
		else:
			bottom = minf(bottom, qr.position.y - GAP)
	if bottom - top < sz.y:
		return {}
	var want := pin.y - 0.5 * sz.y
	# The rows, nearest the pin first: out both ways from it, then the last one, flush with the bottom.
	var count := int(floor((bottom - top - sz.y) / SCAN_STEP)) + 1
	var below := clampi(int(ceil((want - top) / SCAN_STEP)), 0, count)
	var above := below - 1
	var flush := bottom - sz.y
	var flushed := false
	var best := {}
	var best_cost := under
	while true:
		var up := INF if above < 0 else want - (top + above * SCAN_STEP)
		var down := INF if below >= count else top + below * SCAN_STEP - want
		var cy := flush
		if not flushed and absf(flush - want) <= minf(absf(up), absf(down)):
			flushed = true
		elif above >= 0 and absf(up) <= absf(down):
			cy = top + above * SCAN_STEP
			above -= 1
		elif below < count:
			cy = top + below * SCAN_STEP
			below += 1
		else:
			break
		var dist := absf(cy - want)
		# Once the distance alone costs more than the best, nothing further can win.
		if dist >= best_cost:
			break
		tried += 1
		var band := band_extent(profile, cy - GAP, cy + sz.y + GAP)
		var r: Rect2
		if side == "left":
			var right := pin.x - LEADER_MIN
			if band.x < INF:
				right = minf(right, band.x - GAP)
			r = Rect2(right - sz.x, cy, sz.x, sz.y)
		else:
			var left := pin.x + LEADER_MIN
			if band.y > -INF:
				left = maxf(left, band.y + GAP)
			r = Rect2(left, cy, sz.x, sz.y)
		if r.position.x < MARGIN or r.end.x > size.x - MARGIN:
			continue
		var end := Vector2(r.end.x if side == "left" else r.position.x, r.get_center().y)
		if not _free(r, placed, avoid):
			continue
		# The two costs before the leader's own checks: most rows lose on them.
		var cost := dist + COVER_COST * covered_px(cover, pin, end)
		if cost >= best_cost:
			continue
		cost += PIN_COST * _pins_hit(cover["pins"], pin, end)
		if cost < best_cost and _leader_clear(r, pin, end, placed):
			best_cost = cost
			best = {"id": it["id"], "kind": it.get("kind", "callout"), "pin": pin, "rect": r,
				"side": side, "end": end, "cost": cost}
	return best


## The free spot nearest the pin anywhere on screen: clear of the drone too when `off_drone`.
static func _place_in_gap(it: Dictionary, placed: Array, cover: Dictionary, avoid: Array, size: Vector2,
		off_drone: bool) -> Dictionary:
	var pin: Vector2 = it["pin"]
	var sz: Vector2 = it["size"]
	# Every spot's distance and place in the grid, sorted as plain vectors: the engine's sort, not a callback a pair.
	var order := PackedVector2Array()
	var cols := int(floor((size.x - 2.0 * MARGIN - sz.x) / GAP_STEP)) + 1
	var rows := int(floor((size.y - 2.0 * MARGIN - sz.y) / GAP_STEP)) + 1
	for row in maxi(rows, 0):
		var ey := MARGIN + row * GAP_STEP + 0.5 * sz.y
		for col in maxi(cols, 0):
			var x := MARGIN + col * GAP_STEP
			var ex := x + sz.x if x + 0.5 * sz.x < pin.x else x
			# The label is wholly beside its pin, never over it.
			if (ex != x and ex <= pin.x - LEADER_MIN) or (ex == x and ex >= pin.x + LEADER_MIN):
				order.append(Vector2(pin.distance_squared_to(Vector2(ex, ey)), row * cols + col))
	order.sort()
	for o in order:
		@warning_ignore("integer_division")
		var r := Rect2(MARGIN + (int(o.y) % cols) * GAP_STEP, MARGIN + (int(o.y) / cols) * GAP_STEP, sz.x, sz.y)
		var side := "left" if r.get_center().x < pin.x else "right"
		var end := Vector2(r.end.x if side == "left" else r.position.x, r.get_center().y)
		if off_drone and _rect_covered(cover, r.grow(GAP)):
			continue
		if _clear(r, pin, end, placed, avoid):
			return {"id": it["id"], "kind": it.get("kind", "callout"), "pin": pin, "rect": r,
				"side": side, "end": end}
	return {}


static func _clear(r: Rect2, pin: Vector2, end: Vector2, placed: Array, avoid: Array) -> bool:
	return _free(r, placed, avoid) and _leader_clear(r, pin, end, placed)


static func _free(r: Rect2, placed: Array, avoid: Array) -> bool:
	var grown := r.grow(GAP)
	for a: Rect2 in avoid:
		if grown.intersects(a):
			return false
	for q in placed:
		if grown.intersects(q["rect"]):
			return false
	return true


static func _leader_clear(r: Rect2, pin: Vector2, end: Vector2, placed: Array) -> bool:
	for q in placed:
		if leaders_cross(pin, end, q["pin"], q["end"]):
			return false
		if segment_hits_rect(pin, end, q["rect"]) or segment_hits_rect(q["pin"], q["end"], r):
			return false
	return true


## Whether two leaders cross (sharing an end point does not count).
static func leaders_cross(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> bool:
	var x = Geometry2D.segment_intersects_segment(a0, a1, b0, b1)
	if x == null:
		return false
	var p: Vector2 = x
	for e in [a0, a1]:
		if p.distance_to(e) < 0.5 and (p.distance_to(b0) < 0.5 or p.distance_to(b1) < 0.5):
			return false
	return true


static func segment_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false
