class_name FrameHardware
extends RefCounted
## The screws and standoffs of one `AirframeDocument` — airframe.md §5 — as pure functions, so the
## Lab list's "Screws & standoffs" row and the Fasteners page read ONE computation.
##
## This was the Fasteners tab's private arithmetic. The row could not reach it (a row is a function
## of data, not of a panel), so the row said "derived from the frame" and stayed green while the page
## under it flagged a hole too close to the plate edge. Lifting it here is what lets both say the
## same thing: `mass_g` for the row's number and the page's "Hardware mass", `joint_warnings` for the
## row's ⚠ and the page's "Why?".


## Every hardware item of one kind (`screw`, `standoff_round`, `standoff_hex`), in document order.
static func items_of_kind(document: AirframeDocument, kind: String) -> Array:
	var out: Array = []
	if document == null:
		return out
	for item in document.hardware:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


## Every standoff, round or hex.
static func standoffs(document: AirframeDocument) -> Array:
	return items_of_kind(document, "standoff_round") + items_of_kind(document, "standoff_hex")


## Grams of one hardware item (item 8): the catalogue's figure where data/hardware_sources.json lists the same part
## (`HardwareStrength.item_mass`, with its source), else density x the drawn geometry (`derived_mass_g`).
static func item_mass_g(item: Dictionary, materials: FrameMaterials) -> float:
	return float(HardwareStrength.item_mass(item, materials)["g"])


## Grams of one hardware item from its geometry, through HardwareMass and never through a table. The density comes
## from FrameMaterials by the item's own `material_id`.
static func derived_mass_g(item: Dictionary, materials: FrameMaterials) -> float:
	var density := materials.density(str(item.get("material_id", "")))
	if density <= 0.0:
		return 0.0
	match str(item.get("kind", "")):
		"standoff_round":
			return HardwareMass.standoff_round_mass_g(
				float(item.get("outer_d_mm", 0.0)), float(item.get("bore_d_mm", 0.0)),
				float(item.get("length_mm", 0.0)), density)
		"standoff_hex":
			return HardwareMass.standoff_hex_mass_g(
				float(item.get("across_flats_mm", 0.0)), float(item.get("bore_d_mm", 0.0)),
				float(item.get("length_mm", 0.0)), density)
		"screw":
			return HardwareMass.screw_mass_g(
				float(item.get("thread_d_mm", 0.0)), float(item.get("shank_len_mm", 0.0)),
				float(item.get("head_d_mm", 0.0)), float(item.get("head_h_mm", 0.0)), density)
	return 0.0


## Grams of all the hardware the document carries: ONE path, `HardwareStrength.mass_total`, for every caller (the Hardware tab, the
## build sheet, the section rows). `motor`: the motor's screws (`HardwareStrength.motor_screw_spec`); null when no build is known, which
## prices like a motor whose listing states no screws: a drawn `motor_screw` (its length picked) is never priced, so motor screws enter
## the mass only when the motor's listing gives their length.
static func mass_g(document: AirframeDocument, materials: FrameMaterials, motor: Variant = null) -> float:
	if document == null:
		return 0.0
	return float(HardwareStrength.mass_total(document, materials, motor)["g"])


## "M3 · 4 standoffs": the thread sizes, then the standoff count. "" for no bolted joint.
static func choice(document: AirframeDocument) -> String:
	var threads: Array = []
	for item in items_of_kind(document, "screw"):
		var label := "M%s" % _trim(float(item.get("thread_d_mm", 0.0)))
		if not threads.has(label):
			threads.append(label)
	var count := standoffs(document).size()
	if threads.is_empty() and count == 0:
		return ""
	var parts: Array[String] = []
	if not threads.is_empty():
		parts.append("/".join(threads))
	if count > 0:
		parts.append("%d standoff%s" % [count, "" if count == 1 else "s"])
	return " · ".join(parts)


## "40 × M3": screws grouped by thread size, the line on a build sheet. "" for none. Counted from the SAME list as the Hardware tab's rows
## (`HardwareStrength.groups`, with the motor's screws as their own group: `motor` as in `mass_g`), so the header and the rows agree.
static func screw_summary(document: AirframeDocument, motor: Variant = null) -> String:
	var by_thread: Dictionary = {}
	var order: Array = []
	if document == null:
		return ""
	for g in HardwareStrength.groups(document, FrameMaterials.load_default(), motor):
		if str(g["kind"]) != HardwareStrength.KIND_SCREW or int(g.get("count", 0)) <= 0:
			continue
		var thread := float(g.get("thread_d_mm", NAN))
		if not is_finite(thread):
			continue
		if not by_thread.has(thread):
			order.append(thread)
		by_thread[thread] = int(by_thread.get(thread, 0)) + int(g["count"])
	var parts: Array[String] = []
	for thread in order:
		parts.append("%d × M%s" % [int(by_thread[thread]), _trim(float(thread))])
	return ", ".join(parts)


## The §5.3 checks for the frame's motor joint, measured off EVERY arm: thread engagement, bottoming out, and the hole-to-edge
## margin (the real hole to the real outline). Each arm plate is checked against its own stock and its own holes, and a check that
## more than one arm raises is said once, for the worst arm, with the arm named in its sentence and in `values.part`, and the
## other arms that raise it counted in `values.also`. Most severe first; empty for a frame with no screws or no measurable arm.
static func joint_warnings(document: AirframeDocument) -> Array[BuildWarning]:
	var empty: Array[BuildWarning] = []
	var screws := items_of_kind(document, "screw")
	if screws.is_empty():
		return empty
	var screw: Dictionary = screws[0]
	var arms := arm_plates(document)
	# id -> {warning, badness, count, part}: the worst arm's warning of that id.
	var worst: Dictionary = {}
	for i in arms.size():
		var plate: Dictionary = arms[i]
		var thickness := AirframeDocument.plate_thickness_mm(plate)
		var hole := _worst_hole_of(plate)
		if thickness <= 0.0 or hole.is_empty():
			continue
		for w in HardwareMass.joint_warnings(float(screw.get("shank_len_mm", 0.0)), float(screw.get("thread_d_mm", 0.0)),
				thickness, thickness, float(hole["distance_mm"])):
			var key := str(w.id)
			# Smaller is worse: engagement and edge distance fall as it gets worse, the screw overshoot rises.
			var badness: float = float(w.values.get("engagement_mm", 0.0)) if key == "thread_engagement" else \
				(-float(w.values.get("overshoot_mm", 0.0)) if key == "screw_bottoms_out" else float(w.values.get("edge_distance_mm", 0.0)))
			if not worst.has(key):
				worst[key] = {"warning": w, "badness": badness, "count": 1, "part": arm_name(document, plate)}
			else:
				var entry: Dictionary = worst[key]
				entry["count"] = int(entry["count"]) + 1
				if badness < float(entry["badness"]):
					entry["warning"] = w
					entry["badness"] = badness
					entry["part"] = arm_name(document, plate)
	var out: Array[BuildWarning] = []
	for key in worst:
		var entry: Dictionary = worst[key]
		var w: BuildWarning = entry["warning"]
		w.values["part"] = str(entry["part"])
		w.values["also"] = int(entry["count"]) - 1
		if arms.size() > 1:
			w.message += " (worst on the %s%s)" % [entry["part"], "" if int(entry["count"]) == 1 else ", and %d more arm%s the same" % [int(entry["count"]) - 1, "" if int(entry["count"]) == 2 else "s"]]
		out.append(w)
	return BuildWarning.by_severity(out)


static func arm_plates(document: AirframeDocument) -> Array:
	var out: Array = []
	if document == null:
		return out
	for plate in document.plates:
		if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
			out.append(plate)
	return out


## What a plate is called in a sentence: "arm 2 of 4" for an arm, else its role ("top plate", "second side plate").
static func arm_name(document: AirframeDocument, plate: Dictionary) -> String:
	var role := str(plate.get("role", ""))
	var same: Array = []
	for p in document.plates:
		if str(p.get("role", "")) == role:
			same.append(p)
	var n := 0
	for i in same.size():
		if is_same(same[i], plate):
			n = i
			break
	if role == AirframeDocument.ROLE_ARM:
		return "arm %d of %d" % [n + 1, same.size()]
	return "%s plate%s" % [role, "" if same.size() < 2 else " %d" % (n + 1)]


## The stock the arms are cut from, mm: the THICKEST arm's, because a motor screw that is long enough for a thin arm has the least
## thread left in a thick one. Zero without an arm.
static func arm_thickness_mm(document: AirframeDocument) -> float:
	var thickest := 0.0
	for plate in arm_plates(document):
		thickest = maxf(thickest, AirframeDocument.plate_thickness_mm(plate))
	return thickest


## The thinnest bolt-hole margin on any arm plate: hole centre to the plate's outline. The worst one is the one that tears out.
## Zero when there is nothing to measure.
static func motor_hole_edge_distance_mm(document: AirframeDocument) -> float:
	var hole := worst_edge_hole(document)
	return float(hole.get("distance_mm", 0.0))


## Hole centre to plate edge, mm, NEGATIVE when the centre is outside the outline. The unsigned
## distance read a hole hanging off the end of an arm as one with plenty of material behind it — a
## generated arm that stopped at the motor centre passed the tear-out check with half its motor holes
## in the air.
static func signed_edge_distance_mm(outline: PackedVector2Array, point: Vector2) -> float:
	var distance := PolygonProps.distance_to_boundary(outline, point)
	return distance if Geometry2D.is_point_in_polygon(point, outline) else -distance


## `{centre_mm, distance_mm}` of one plate's hole nearest its edge (signed), or `{}`.
static func _worst_hole_of(plate: Dictionary) -> Dictionary:
	var outline := AirframeDocument.plate_outline(plate)
	var holes := AirframeDocument.plate_holes(plate)
	if outline.size() < 3 or holes.is_empty():
		return {}
	var worst := INF
	var at := Vector2.ZERO
	for hole in holes:
		var centre := PolygonProps.centroid(hole)
		var distance := signed_edge_distance_mm(outline, centre)
		if distance < worst:
			worst = distance
			at = centre
	if worst == INF:
		return {}
	return {"centre_mm": at, "distance_mm": worst}


## `{centre_mm, distance_mm, plate_index, part}` of the hole nearest its plate edge on ANY ARM, or `{}`. `distance_mm` is signed
## (`signed_edge_distance_mm`); `part` names the arm ("arm 2 of 4"). The centre is what the Screws & standoffs page marks.
static func worst_edge_hole(document: AirframeDocument) -> Dictionary:
	return _worst_over(document, true)


## The same over EVERY plate with a hole (arms, centre plates, side plates): what "every hole is inside its plate" is judged on.
static func worst_hole_any(document: AirframeDocument) -> Dictionary:
	return _worst_over(document, false)


static func _worst_over(document: AirframeDocument, arms_only: bool) -> Dictionary:
	if document == null:
		return {}
	var best := {}
	for index in document.plates.size():
		var plate: Dictionary = document.plates[index]
		if arms_only and str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		var hole := _worst_hole_of(plate)
		if hole.is_empty():
			continue
		if best.is_empty() or float(hole["distance_mm"]) < float(best["distance_mm"]):
			best = hole
			best["plate_index"] = index
			best["part"] = arm_name(document, plate)
	return best


# ---------------------------------------------------------------------------
# Bolt holes off the arms: stack mounts and any other drilled hole (airframe gaps G2)
# ---------------------------------------------------------------------------

## Standard metric threads a frame is bolted with, smallest first. A round hole is read as a bolt
## hole for the largest of these whose clearance it matches.
const BOLT_THREADS_MM := [2.0, 2.5, 3.0, 4.0]
## How much looser than a close clearance (`AirframeDocument.BOLT_CLEARANCE_MM`) a hole may be drilled
## and still be read as that screw's hole. Half a millimetre covers a "normal" fit; past it a round
## hole is a lightening hole and nobody bolts through it.
const BOLT_HOLE_LOOSE_MM := 0.5
## A hole is round when its two principal extents agree to this fraction. A tessellated circle
## reads above 0.98; a strap slot reads below 0.5.
const ROUND_HOLE_MIN_RATIO := 0.9


## The screw a hole was drilled for, read off its shape: the thread diameter when the hole is round
## and its diameter is that screw's clearance (close to `BOLT_HOLE_LOOSE_MM` over), else 0.
##
## FOUND BY SHAPE, as `StrapSlots` finds a slot: there is no "bolt hole" record in the document, so a
## stack hole cut by "+ Stack mount", one a preset cut and one a builder drilled by hand are all found
## by one rule. The SCREW's diameter comes back, not the hole's — `HardwareMass.hole_to_edge_warning`
## is written on the bolt, and reading it off the clearance hole would loosen it by the clearance.
static func bolt_hole_thread_mm(hole: PackedVector2Array) -> float:
	var shape := StrapSlots.measure(hole)
	var length := float(shape["length_mm"])
	if length <= 0.0 or float(shape["width_mm"]) / length < ROUND_HOLE_MIN_RATIO:
		return 0.0
	var centre: Vector2 = shape["centre"]
	var radius := 0.0
	for p in hole:
		radius = maxf(radius, p.distance_to(centre))
	var diameter := radius * 2.0
	var best := 0.0
	for thread in BOLT_THREADS_MM:
		var close := float(thread) + AirframeDocument.BOLT_CLEARANCE_MM
		if diameter >= close - 0.05 and diameter <= close + BOLT_HOLE_LOOSE_MM:
			best = float(thread)
	return best


## `{plate_index, centre_mm, distance_mm, thread_d_mm}` of the bolt hole on a NON-ARM plate whose
## edge margin is smallest against the 1.5×d it needs, or `{}` when there is none.
##
## Arm plates are left to `joint_warnings`, which checks them against the motor screws the document
## carries; reading them here too would say the same tear-out twice. Everything else — the centre
## plates' stack holes above all — had no edge check until this, which is why a stack mount placed
## near a plate edge on a drawn frame said nothing.
static func worst_mount_hole(document: AirframeDocument) -> Dictionary:
	var worst: Dictionary = {}
	if document == null:
		return worst
	var worst_ratio := INF
	for index in document.plates.size():
		var plate: Dictionary = document.plates[index]
		if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
			continue
		var outline := AirframeDocument.plate_outline(plate)
		if outline.size() < 3:
			continue
		for hole in AirframeDocument.plate_holes(plate):
			var thread := bolt_hole_thread_mm(hole)
			if thread <= 0.0:
				continue
			var centre := PolygonProps.centroid(hole)
			var distance := signed_edge_distance_mm(outline, centre)
			var ratio := distance / (HardwareMass.EDGE_DISTANCE_RATIO * thread)
			if ratio < worst_ratio:
				worst_ratio = ratio
				worst = {"plate_index": index, "centre_mm": centre, "distance_mm": distance,
					"thread_d_mm": thread}
	return worst


## The §5.3 hole-to-edge check on every bolt hole off the arms — at most one warning, the worst hole,
## so four stack holes on one tight plate are one thing to fix and not four lines. Empty when every
## margin holds.
static func mount_hole_warnings(document: AirframeDocument) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var worst := worst_mount_hole(document)
	if worst.is_empty():
		return out
	var warning := HardwareMass.hole_to_edge_warning(
		float(worst["distance_mm"]), float(worst["thread_d_mm"]))
	if warning != null:
		out.append(warning)
	return out


static func _trim(value: float) -> String:
	var text := "%.1f" % value
	return text.trim_suffix(".0")
