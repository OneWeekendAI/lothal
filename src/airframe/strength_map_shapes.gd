class_name StrengthMapShapes
extends RefCounted
## The shapes the strength map draws (frame work item 4): the frame's real outlines, with each arm cut into the slices its stations
## stand for. Pure geometry, no UI and no colour: the colour of a slice is the map's value at its station, chosen when it is drawn,
## so a change of push (or scale) never rebuilds the shapes, only the colours.
##
## `build` returns `{plates, insts, slices, hatch, bounds, tube}`, all in plan mm like the Airframe plan view:
##   plates  - every drawn plate: `{outline, holes, arm, index}` (`index` the plate's place in the document; `arm` true for a plate that is an arm of a plate frame)
##   insts   - every arm drawn, `{arm, origin, dir}`: which distinct arm (an index into the arm models), where its free length starts
##             (the grip) and the unit direction towards the motor
##   slices  - `{inst, station, poly}`: the part of the arm between two stations, cut from the arm's own outline (slots included)
##   hatch   - line segments (pairs of points) that mark every plate as "not checked yet"; the coloured slices are drawn over them
##   joints  - a tube frame's joints with no rated moment: `{inst, poly, hatch}`, a short band across the bar that is drawn as "not checked yet"
##   held    - a tube frame's held part of each arm, where the hub plates grip it: `{inst, poly}`, drawn flat grey (never coloured)
##   bounds  - the Rect2 of everything
## A tube frame has no arm outlines in its drawing (it draws four whatever the class has), so its arms are drawn as bars of the tube's
## own depth, as many as the frame has, along the frame's own arm angles; its drawing's centre plates are kept.

const BIG_MM := 4000.0
## A joint with no rated moment is drawn as a band this wide (at least, in mm, and as a fraction of the arm's length) across its bar.
const JOINT_BAND_MM := 6.0
const JOINT_BAND_FRACTION := 0.03
## Slices overlap by this much so no hairline of background shows between two colours.
const OVERLAP_MM := 0.2
## A tube bar is drawn at least this fraction of its length wide, so a thin tube can still be seen and picked.
const MIN_BAR_FRACTION := 0.045


static func build(document: AirframeDocument, arms: Array, stations_of: Array, specs: Dictionary = {}) -> Dictionary:
	var out := {"plates": [], "insts": [], "slices": [], "hatch": PackedVector2Array(), "bounds": Rect2(), "tube": false, "joints": [], "held": []}
	if document == null:
		return out
	var tube := not arms.is_empty() and str((arms[0] as Dictionary).get("kind", "")) == "tube"
	out["tube"] = tube
	var rect := Rect2()
	var first := true
	for i in document.plates.size():
		var plate: Dictionary = document.plates[i]
		var is_arm := str(plate.get("role", "")) == AirframeDocument.ROLE_ARM
		if is_arm and tube:
			continue
		var poly := AirframeDocument.plate_plan_outline(plate)
		if poly.size() < 3:
			continue
		(out["plates"] as Array).append({"outline": poly, "holes": AirframeDocument.plate_holes(plate), "arm": is_arm, "index": i})
		for p in poly:
			rect = Rect2(p, Vector2.ZERO) if first else rect.expand(p)
			first = false
	if tube:
		for ai in arms.size():
			rect = _tube_insts(out, arms[ai], stations_of[ai], specs, rect, first and ai == 0, ai)
	else:
		for ai in arms.size():
			for pi in (arms[ai] as Dictionary).get("plates", []):
				var plate: Dictionary = document.plates[int(pi)]
				var hold := ArmClamp.hold(document, plate)
				var tip: Vector2 = hold["tip"]
				var grip: Vector2 = hold["clamp"]
				if tip.distance_to(grip) <= 0.0:
					continue
				var inst := {"arm": ai, "origin": grip, "dir": (tip - grip).normalized(), "name": ArmStrength._arm_name(tip)}
				(out["insts"] as Array).append(inst)
				var outline := AirframeDocument.plate_plan_outline(plate)
				var stations: PackedFloat64Array = stations_of[ai]
				var free := float((arms[ai] as Dictionary)["beam"].length_m) * 1000.0
				_slice(out, (out["insts"] as Array).size() - 1, outline, stations, free)
	out["bounds"] = rect.grow(2.0)
	var pad := maxf(rect.size.x, rect.size.y)
	var step := maxf(pad / 42.0, 1.0)
	var lines := PackedVector2Array()
	for plate in out["plates"]:
		lines.append_array(hatch_of(plate["outline"], step))
	out["hatch"] = lines
	return out


static func _tube_insts(out: Dictionary, arm: Dictionary, stations: PackedFloat64Array, specs: Dictionary, rect: Rect2, empty: bool, arm_i: int = 0) -> Rect2:
	var model: Dictionary = arm["model"]
	var length := ArmSection.length_mm(model)
	var arm_mm := float(specs.get("arm_mm", length))
	var root := maxf(arm_mm - length, 0.0)
	var geometry := MotorLayout.geometry_from_specs(specs)
	var depth := 0.0
	for seg in ArmSection.segments_of(model):
		var sec: Dictionary = (seg as Dictionary)["section"]
		depth = maxf(depth, float(sec.get("od_mm", sec.get("width_mm", 0.0))))
	var half := maxf(depth, MIN_BAR_FRACTION * length) * 0.5
	var ids: Array = arm.get("ids", [])
	if ids.is_empty() or ids.size() == geometry.count:
		ids = range(geometry.count)
	for k in ids:
		var p := geometry.position_at(int(k), 1.0)
		var dir := Vector2(p.x, p.z).normalized()
		var origin := dir * root
		(out["insts"] as Array).append({"arm": arm_i, "origin": origin, "dir": dir, "name": ArmStrength._arm_name(Vector2(p.x, p.z))})
		var n := Vector2(-dir.y, dir.x) * half
		var bar := PackedVector2Array([origin - n, origin + dir * length - n, origin + dir * length + n, origin + n])
		for q in bar:
			rect = Rect2(q, Vector2.ZERO) if empty else rect.expand(q)
			empty = false
		_slice(out, (out["insts"] as Array).size() - 1, bar, stations, length)
		(out["plates"] as Array).append({"outline": bar, "holes": [], "arm": true})
		var hold: Dictionary = arm.get("hold", {})
		if float(hold.get("held_mm", 0.0)) > 0.0:
			var from_mm := float(hold["root_mm"])
			var to_mm := float(hold["bend_root_mm"])
			var held_bar := PackedVector2Array([dir * from_mm - n, dir * to_mm - n, dir * to_mm + n, dir * from_mm + n])
			(out["held"] as Array).append({"inst": (out["insts"] as Array).size() - 1, "poly": held_bar})
			for q in held_bar:
				rect = rect.expand(q)
		for at in StrengthMap.unchecked_stations(arm):
			var w := maxf(JOINT_BAND_MM, JOINT_BAND_FRACTION * length)
			var lo := maxf(float(at) - w * 0.5, 0.0)
			var hi := minf(float(at) + w * 0.5, length)
			var band := PackedVector2Array([origin + dir * lo - n, origin + dir * hi - n, origin + dir * hi + n, origin + dir * lo + n])
			(out["joints"] as Array).append({"inst": (out["insts"] as Array).size() - 1, "poly": band, "hatch": hatch_of(band, maxf(w / 3.0, 0.5))})
	return rect


static func _slice(out: Dictionary, inst_i: int, outline: PackedVector2Array, stations: PackedFloat64Array, free_mm: float) -> void:
	var inst: Dictionary = out["insts"][inst_i]
	var origin: Vector2 = inst["origin"]
	var dir: Vector2 = inst["dir"]
	var nrm := Vector2(-dir.y, dir.x) * BIG_MM
	for k in stations.size():
		var lo := stations[k] if k > 0 else 0.0
		var hi := stations[k + 1] if k + 1 < stations.size() else free_mm
		var hi_over := hi + (OVERLAP_MM if k + 1 < stations.size() else 0.0)
		var rect := PackedVector2Array([origin + dir * lo - nrm, origin + dir * hi_over - nrm, origin + dir * hi_over + nrm, origin + dir * lo + nrm])
		for piece in Geometry2D.intersect_polygons(outline, rect):
			if (piece as PackedVector2Array).size() >= 3:
				var along := PackedFloat64Array()
				for q in piece:
					along.append(((q as Vector2) - origin).dot(dir))
				(out["slices"] as Array).append({"inst": inst_i, "station": k, "poly": piece, "s": along})


## Parallel 45 degree lines `step` mm apart, cut to the polygon: the "not checked yet" hatch. `[a0, b0, a1, b1, ...]`.
static func hatch_of(poly: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if poly.size() < 3 or step <= 0.0:
		return out
	var rect := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		rect = rect.expand(p)
	var reach := rect.size.x + rect.size.y
	var c := 0.0
	while c <= reach:
		var from := Vector2(rect.position.x, rect.position.y + c)
		var line := PackedVector2Array([from, from + Vector2(reach, -reach)])
		for seg in Geometry2D.intersect_polyline_with_polygon(line, poly):
			if (seg as PackedVector2Array).size() >= 2:
				out.append(seg[0])
				out.append(seg[seg.size() - 1])
		c += step
	return out


## Where the centreline of an instance stands `s_mm` beyond its grip.
static func point_on(inst: Dictionary, s_mm: float) -> Vector2:
	return (inst["origin"] as Vector2) + (inst["dir"] as Vector2) * s_mm
