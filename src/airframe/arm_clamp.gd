class_name ArmClamp
extends RefCounted
## Where an arm is HELD, and so how long its free part is: the ONE rule every beam figure uses.
##
## An arm bends from where the centre plate grips it, not from the craft's centre. "Arm length" stays what it has always
## been (centre to motor: inertia, control authority, the catalogue's arm_mm); the BEAM is the part beyond the grip. Before
## this file the shipped 5" drawing, the catalogue preset and the flown frame each had a different answer (86 mm, 110 mm,
## 110 mm), so an unedited design and the same design after a tiny edit disagreed.
##
## ## The rule
##
## Walk the arm's declared centreline from its root point to its tip. A plate that holds the arm grips it across the span where
## that line is inside the plate; the free length starts where the grip ends and runs to the motor:
##
##     free length = (distance root -> tip) - (how far along the arm it is held)
##
## HOW WELL A PLATE HOLDS is a number from 0 to 1 that depends on the gap between the plate's face and the arm's face (zero when
## they touch or overlap): 1 at no gap, falling in a straight line to 0 when the gap is as big as the arm is thick, and 0 beyond. A
## plate 20 mm up on standoffs does not hold a 5 mm arm; one a thousandth of a millimetre off holds it almost exactly as well as
## one touching. The arm is held out to the best-placed plate's reach, and a plate that holds only part-way counts for that
## fraction of its reach, so the grip moves in proportion to the geometry and never jumps. The arm's thickness is the scale
## because it is the one length of the arm itself that decides how far a bolted plate can be before the arm's own bend is the
## thing between them: characteristic, not measured. Plates that are arms, upright sides and plates that never reach the root do not hold.
## When the root point is not inside any holding plate (a tube arm clamped in a joint, an arm drawn from where it starts) the
## arm is held AT its root point. The centreline is read as drawn, so an arm that is not on a radius is handled the same way.
##
## (The first version held the arm only when the two faces were in contact to a millionth of a millimetre. Thinning a plate by
## a thousandth of a millimetre then released the arm, 11 mm of grip at once; the sweep in the tests is what keeps that out.)
##
## The tube path already says this: `ArmSection.root_m` is `arm_m - tube length`, the arm's free part is the tube. This file
## is the same statement for a plate arm, where the grip is found from the geometry instead of declared as a length.
##
## ## What is and is not sourced
##
## A plate the frame's own drawing (a shipped class drawing, or a plate the builder drew) states is sourced geometry. A
## generated catalogue preset's centre plate is a fraction of arm length (`CENTRE_PLATE_PER_ARM_MM`): nobody published it.
## Those plates carry `AirframeDocument.PLATE_SIZE_ASSUMED`, and `hold` reports `assumed` so every figure that rests on the
## grip says "centre plate size not published" and is an estimate, never a claim.

const NOT_PUBLISHED := "centre plate size not published"
const WHY_INSIDE_PLATE := "the whole arm lies inside the plate that holds it, so nothing is left to bend"


## How the arm is held. `ok` false means there is no arm to measure; `why` says so.
## Keys: ok, why, root (Vector2 mm), tip, clamp (the grip point, mm), arm_mm (root to tip), held_mm (root to grip), free_mm,
## from_centre_mm (grip point's distance from the origin), held (a plate holds it, else the root IS the grip), assumed.
static func hold(document: AirframeDocument, plate: Dictionary) -> Dictionary:
	var out := {"ok": false, "why": "this frame has no plate arm", "root": Vector2.ZERO, "tip": Vector2.ZERO,
		"clamp": Vector2.ZERO, "arm_mm": 0.0, "held_mm": 0.0, "free_mm": 0.0, "from_centre_mm": 0.0,
		"held": false, "assumed": false, "partial": false}
	if document == null or not plate.has("root_point") or not plate.has("tip_point"):
		return out
	var root := AirframeDocument.point_of(plate["root_point"])
	var tip := AirframeDocument.point_of(plate["tip_point"])
	var length := root.distance_to(tip)
	if length <= 0.0:
		out["why"] = "the arm's centreline has no length"
		return out
	var along := (tip - root) / length
	# Each plate that touches the arm in plan: how well it holds (0..1) and how far along the arm it reaches.
	var reaches: Array = []
	var assumed := false
	var best := 0.0
	for other in document.plates:
		var weight := holding_weight(plate, other)
		if weight <= 0.0:
			continue
		var exit_mm := _exit_from_root(other.get("outline", PackedFloat64Array()), root, along, length)
		if exit_mm <= 0.0:
			continue
		reaches.append([exit_mm, weight])
		if exit_mm * weight > best:
			best = exit_mm * weight
			assumed = bool((other as Dictionary).get(AirframeDocument.PLATE_SIZE_ASSUMED, false))
	var any := not reaches.is_empty()
	var held_mm := _held_length(reaches)
	out["root"] = root
	out["tip"] = tip
	out["arm_mm"] = length
	out["held"] = any
	out["held_mm"] = held_mm
	out["partial"] = _partial_acts(reaches)
	out["clamp"] = root + along * held_mm
	out["from_centre_mm"] = (root + along * held_mm).length()
	out["assumed"] = assumed
	out["free_mm"] = length - held_mm
	if length - held_mm <= length * 1.0e-6:
		out["why"] = WHY_INSIDE_PLATE
		return out
	out["ok"] = true
	out["why"] = ""
	return out


## The first arm plate's grip, as `beam_of` takes its arm.
static func hold_of(document: AirframeDocument) -> Dictionary:
	if document != null:
		for plate in document.plates:
			if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
				return hold(document, plate)
	return hold(null, {})


## How well `other` holds `arm`, 0 to 1: 0 for an arm, an upright side or a plate that is a whole arm-thickness or more from the arm's
## layer; 1 when the two layers touch or overlap; in a straight line between. Continuous in the gap, so no edit to a thickness or a
## height can release an arm in one step.
static func holding_weight(arm: Dictionary, other: Dictionary) -> float:
	var role := str(other.get("role", ""))
	# (An upright plate IS the side role: `is_upright` is the same test, so it is not repeated.)
	if role == AirframeDocument.ROLE_ARM or role == AirframeDocument.ROLE_SIDE:
		return 0.0
	var a0 := AirframeDocument.plate_z_mm(arm)
	var a1 := a0 + AirframeDocument.plate_thickness_mm(arm)
	var b0 := AirframeDocument.plate_z_mm(other)
	var b1 := b0 + AirframeDocument.plate_thickness_mm(other)
	var gap := maxf(0.0, maxf(a0 - b1, b0 - a1))
	var scale := AirframeDocument.plate_thickness_mm(arm)
	if scale <= 0.0:
		return 1.0 if gap <= 0.0 else 0.0
	return clampf(1.0 - gap / scale, 0.0, 1.0)


## How far along the arm it is held, from each holding plate's `[reach, weight]`: the area under "the best weight of any plate that
## still reaches this far", so a plate holding half as well counts half its reach, and the answer moves smoothly with every input.
static func _held_length(reaches: Array) -> float:
	var sorted := reaches.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var total := 0.0
	var from := 0.0
	for i in sorted.size():
		var reach := float(sorted[i][0])
		var weight := 0.0
		for j in range(i, sorted.size()):
			weight = maxf(weight, float(sorted[j][1]))
		total += (reach - from) * weight
		from = reach
	return total


## True when some stretch of the arm is held at a weight strictly between 0 and 1: the part-way rule is acting, not only the
## all-or-nothing ends of it. Same walk as `_held_length`.
static func _partial_acts(reaches: Array) -> bool:
	var sorted := reaches.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var from := 0.0
	for i in sorted.size():
		var reach := float(sorted[i][0])
		var weight := 0.0
		for j in range(i, sorted.size()):
			weight = maxf(weight, float(sorted[j][1]))
		if reach > from and weight > 1.0e-9 and weight < 1.0 - 1.0e-9:
			return true
		from = reach
	return false


## Distance along the ray `root + along * s` (s in 0..length) at which it leaves the polygon it starts inside; 0 when it does
## not start inside; `length` when it never leaves.
static func _exit_from_root(outline: PackedFloat64Array, root: Vector2, along: Vector2, length: float) -> float:
	var count := int(outline.size() / 2.0)
	if count < 3:
		return 0.0
	var tol := maxf(1.0e-9, length * 1.0e-6)
	var crossings: Array = []
	for i in count:
		var j := (i + 1) % count
		var a := Vector2(outline[i * 2], outline[i * 2 + 1])
		var b := Vector2(outline[j * 2], outline[j * 2 + 1])
		var edge := b - a
		var denom := along.x * edge.y - along.y * edge.x
		if absf(denom) < 1.0e-12:
			continue
		var to_a := a - root
		var s := (to_a.x * edge.y - to_a.y * edge.x) / denom
		var u := (to_a.x * along.y - to_a.y * along.x) / denom
		if u >= -1.0e-9 and u <= 1.0 + 1.0e-9 and s > tol and s < length + tol:
			crossings.append(s)
	crossings.sort()
	var first := INF
	for s in crossings:
		first = float(s)
		break
	# The root is held when the stretch of line just past it is inside the plate. Probed at the middle of that stretch (or of the
	# whole arm when nothing crosses), so a root exactly on an edge is decided by which side the arm runs to.
	var probe_s := (minf(first, length) * 0.5) if first < INF else length * 0.5
	var probe := root + along * probe_s
	if not _inside(outline, count, probe):
		return 0.0
	return minf(first, length) if first < INF else length


static func _inside(outline: PackedFloat64Array, count: int, p: Vector2) -> bool:
	var inside := false
	var j := count - 1
	for i in count:
		var ax := outline[i * 2]
		var ay := outline[i * 2 + 1]
		var bx := outline[j * 2]
		var by := outline[j * 2 + 1]
		if (ay > p.y) != (by > p.y) and p.x < (bx - ax) * (p.y - ay) / (by - ay) + ax:
			inside = not inside
		j = i
	return inside
