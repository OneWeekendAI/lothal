class_name JointStrength
extends RefCounted
## The loaded bolted joints of a frame (frame work item 6): the motor screws on each arm and the bolts that hold each arm to the
## centre plates. Found from the real drawing, loaded by the push cases, and checked bolt by bolt. No UI here.
##
## ## Finding the joints (`find`)
##
## A round hole on an arm plate is a bolt hole when `FrameHardware.bolt_hole_thread_mm` reads it as one (a clearance hole for M2, M2.5, M3 or
## M4). It is an ARM BOLT when a hole of another plan-view plate (bottom, top or mid; not an arm, not an upright side) drilled for the same screw coincides with it: the
## two centres are no further apart than the larger hole's clearance over the screw, which is exactly when one screw still passes both.
## Otherwise, lying nearer the arm's motor end than its root, it is a MOTOR SCREW. A hole that is neither is left out and counted.
## The stock catalogue presets (`AirframeDocument.from_catalog_frame`) draw only the motor pattern on each arm: none has arm bolts, and the
## result then says "not calculated: no arm bolts drawn". `propose_arm_bolts` is a pure function that says where bolts could go (never applied).
##
## ## Loads (`for_case`)
##
## Each push case (`PushCases.evaluate`) gives, per arm, a force at the motor end, its direction (up/down: lift; side: sideways) and for the
## torque case the motor torque. Thrust cases (hover, full, pull, one side) also carry the motor's torque, scaled with the thrust (torque
## goes with thrust, `k_q/k_t` constant); the landings, the one-arm hit and your own push carry none.
##
##   Motor screws: in the thrust cases, lift in tension, F/n each. In a landing or an arm hit the ground pushes the ARM against the motor and
##   the screws do not carry that push: they carry only what it takes to slow the motor and prop (their mass x the aircraft's slowing, the
##   ground's push over the aircraft's mass): none in tension for a motor on top of the arm (it is pressed on), that load shared by the screws
##   for a motor under the arm and for the lower motor of a coaxial pair. A strike on the motor or prop itself is not included. Sideways force and torque in shear by the elastic bolt-group method, V/n plus T r / sum r^2, the worse sign. Overturning from a
##   thrust offset is NOT included: the build holds no height for the motor above the arm.
##   Arm bolts: the arm is levered about the edge of the plate that holds it (`LOAD_MODEL_TEXT`): bolt i, a_i mm inboard of that edge, pulls
##   M a_i / sum a^2 with M = F x lever from the edge, never less than F shared between them; a sideways force and the torque turn the arm in the plane,
##   and are carried in shear, V/n plus M r / sum r^2. Where the plates clamp the arm, friction is ignored (safe: it is never counted as help; no friction value is
##   sourced). One bolt alone cannot carry a moment: that part is said as not worked out.
##
## ## Checks, per bolt and per plate it bears on
##
##   crushing    F / (d t) against bearing strength (`FrameMaterials.bearing`, 2% offset; the ultimate figure only when no offset is printed)
##   tear-out    F / (2 e t) against the in-plane shear strength; e is the shorter way to the nearest edge or other hole along the force
##   splitting   F / ((w - d) t) against the material's tensile strength; w - d is the material either side of the bolt across the force
##   snapping    the screw in shear and in tension, from the stress area and the ASSUMED class (`DEFAULT_CLASS`, an input)
##   pull-through of the head: no source found, always "not calculated"
## A check with no sourced strength is "not calculated" and stays in the list. A strength borrowed from another material is marked so.

const DEFAULT_CLASS := "8.8"
## `rm`: minimum tensile strength, MPa (ISO 898-1 for the steel classes, ISO 3506-1 for stainless; both read from pages that opened, see
## the notes). `alpha`: shear strength over tensile strength for a shear plane through the thread (EN 1993-1-8 prints 0.6 for 8.8, 0.5 for
## 10.9; the others have no printed factor and borrow one: estimate).
const CLASSES := {
	"8.8": {"rm": 800.0, "alpha": 0.6, "alpha_tag": "estimate", "note": "ISO 898-1 class 8.8, Rm 800 MPa (trfastenings.com/knowledge-base/metric-screws/screws-and-bolts-mechanical-properties); shear factor 0.6: NASA RP-1228 printed p. 21 (PDF p. 25) prints F_su = 0.6 F_tu for alloy and carbon steels (data/hardware_sources.json shear_ratio); the class itself is assumed, so estimate"},
	"10.9": {"rm": 1040.0, "alpha": 0.5, "alpha_tag": "estimate", "note": "ISO 898-1 class 10.9, Rm 1040 MPa; shear factor 0.5 from EN 1993-1-8 (structural bolts, used by analogy)"},
	"12.9": {"rm": 1220.0, "alpha": 0.5, "alpha_tag": "estimate", "note": "ISO 898-1 class 12.9, Rm 1220 MPa; no printed shear factor, the 10.9 one is borrowed"},
	"A2-70": {"rm": 700.0, "alpha": 0.6, "alpha_tag": "estimate", "note": "ISO 3506-1 class 70, Rm 700 MPa (secondary pages: totalmateria.com, fastenal.com); no printed shear factor, the 8.8 one is borrowed"},
}
## Thread profile constants of ISO 68-1 / ISO 724, for the stress area A_s = pi/4 ((d2 + d3)/2)^2 (formula printed by Fastenal's
## "Mechanical Properties of Metric Fasteners"). d2 = d - 0.6495 P, d3 = d - 1.2269 P. It gives 5.03 mm2 for M3 and 8.78 for M4, the
## printed values (Bossard; Engineering ToolBox citing ISO 724), and is what M2 and M2.5 (whose areas no page read prints) use.
const PITCH_MM := {2.0: 0.4, 2.5: 0.45, 3.0: 0.5, 4.0: 0.7}
const COMPARABLE_BEARING := {"carbon_3k_twill_0_90": "carbon_aero_prepreg_qi_reference", "carbon_quasi_isotropic": "carbon_aero_prepreg_qi_reference"}

## What the tear-out limit is: not the strength at failure, the stress at which permanent damage begins (the 0.2 % offset in-plane shear in materials.json).
const TEAR_OUT_LIMIT_LABEL := "0.2 % offset shear, the onset of permanent damage (conservative)"
const KIND_MOTOR := "motor"
const KIND_ARM := "arm"
const NO_ARM_BOLTS := "not calculated: no arm bolts drawn"

## The edge rule, as the sources say it (the app's own flag stays at 1.5, the lowest of the metal range; see `edge_rule`).
const EDGE_METAL_LOW := 1.5
const EDGE_METAL_HIGH := 2.0
const EDGE_CARBON := 3.0
const EDGE_RULE_TEXT := "Guideline, not a calculated limit: the NASA handbook for 7075 sheet tabulates bearing at e/D 1.5 and 2.0 (ntrs.nasa.gov/api/citations/19720022809/downloads/19720022809.pdf); a 2024 CFRP bolted-joint study (pmc.ncbi.nlm.nih.gov/articles/PMC10975377/) found shear failure below e/D 2.0 and advised e/D of at least 3.0 and w/D of at least 6.0 (one study on aerospace prepreg, not a standard)."

static var _loads: FastenerLoads = null


static func fastener_loads() -> FastenerLoads:
	if _loads == null:
		_loads = FastenerLoads.load_default()
	return _loads


# ---------------------------------------------------------------------------
# The screw
# ---------------------------------------------------------------------------

## Tensile stress area, mm2, from the thread formula.
static func stress_area_mm2(thread_d_mm: float) -> float:
	var p := float(PITCH_MM.get(thread_d_mm, 0.0))
	if p <= 0.0:
		return 0.0
	var d2 := thread_d_mm - 0.6495 * p
	var d3 := thread_d_mm - 1.2269 * p
	var mean := (d2 + d3) * 0.5
	return PI * 0.25 * mean * mean


## `{n, tag, source}` of a screw's breaking load in tension: the ISO 898-1 table where a page printed it (M3, M4), else A_s x Rm.
static func tension_limit(thread_d_mm: float, screw_class: String) -> Dictionary:
	var cls: Dictionary = CLASSES.get(screw_class, {})
	if cls.is_empty():
		return {"n": NAN, "tag": SourceTag.NOT_SOURCED, "source": "screw class %s is not in the table" % screw_class}
	var name := "M%s" % FrameHardware._trim(thread_d_mm)
	var printed := fastener_loads().min_breaking_n(name, screw_class)
	if is_finite(printed):
		return {"n": printed, "tag": SourceTag.SOURCED, "source": "ISO 898-1 minimum breaking load, %s class %s (data/fastener_loads.json)" % [name, screw_class]}
	var area := stress_area_mm2(thread_d_mm)
	if area <= 0.0:
		return {"n": NAN, "tag": SourceTag.NOT_SOURCED, "source": "no thread data for M%s" % FrameHardware._trim(thread_d_mm)}
	return {"n": area * float(cls["rm"]), "tag": SourceTag.DERIVED, "source": "stress area %.2f mm2 (thread formula) x Rm %.0f MPa, %s" % [area, float(cls["rm"]), cls["note"]]}


static func shear_limit(thread_d_mm: float, screw_class: String) -> Dictionary:
	var t := tension_limit(thread_d_mm, screw_class)
	var cls: Dictionary = CLASSES.get(screw_class, {})
	if cls.is_empty() or not is_finite(float(t["n"])):
		return t
	return {"n": float(t["n"]) * float(cls["alpha"]), "tag": SourceTag.ESTIMATE,
		"source": "%.1f x the breaking load; %s" % [float(cls["alpha"]), cls["note"]]}


# ---------------------------------------------------------------------------
# Finding the joints
# ---------------------------------------------------------------------------

## ISO 273 clearance holes, `[fine, medium, coarse]` in mm, by thread. Read from a page that opened (2026-12-22):
## https://www.amesweb.info/Screws/metric-clearance-hole-chart.aspx lists these same figures as close / normal / loose, under ASME B18.2.8; the page does
## not name ISO 273, so the ISO names are carried over as the same numbers, not read from the standard itself.
const CLEARANCE_MM := {2.0: [2.2, 2.4, 2.6], 2.5: [2.7, 2.9, 3.1], 3.0: [3.2, 3.4, 3.6], 4.0: [4.3, 4.5, 4.8], 5.0: [5.3, 5.5, 5.8]}
const CLEARANCE_SOURCE := "https://www.amesweb.info/Screws/metric-clearance-hole-chart.aspx"


## The coarse clearance for this thread, or 0 when the table has none.
static func coarse_clearance_mm(thread_d_mm: float) -> float:
	for t in CLEARANCE_MM:
		if absf(float(t) - thread_d_mm) < 1.0e-6:
			return float((CLEARANCE_MM[t] as Array)[2])
	return 0.0


## Whether this hole is wider than even the coarse clearance class of the screw it is read as.
static func looser_than_coarse(thread_d_mm: float, hole_d_mm: float) -> bool:
	var coarse := coarse_clearance_mm(thread_d_mm)
	return coarse > 0.0 and hole_d_mm > coarse + 0.005


## The sentence a row carries for such a hole ("" when it is not one).
static func looseness_note(thread_d_mm: float, hole_d_mm: float) -> String:
	if not looser_than_coarse(thread_d_mm, hole_d_mm):
		return ""
	return "%.2f mm: looser than an M%s clearance hole (coarse %s mm, ISO 273)" % [hole_d_mm, FrameHardware._trim(thread_d_mm), FrameHardware._trim(coarse_clearance_mm(thread_d_mm))]


## The width the plate sums use for this bolt: the real hole where it is looser than the coarse class, else the screw (a normal clearance hole bears on its screw).
static func plate_sum_d(bolt: Dictionary) -> float:
	var d := float(bolt["thread_d_mm"])
	return float(bolt["hole_d_mm"]) if looser_than_coarse(d, float(bolt.get("hole_d_mm", d))) else d


static func _hole_d(hole: PackedVector2Array) -> float:
	var c := PolygonProps.centroid(hole)
	var r := 0.0
	for p in hole:
		r = maxf(r, p.distance_to(c))
	return r * 2.0


static func _is_centre_layer(plate: Dictionary) -> bool:
	var role := str(plate.get("role", ""))
	return role == AirframeDocument.ROLE_BOTTOM or role == AirframeDocument.ROLE_TOP or role == AirframeDocument.ROLE_MID


## `{joints: [...], arm_bolts_drawn, motor_screws_drawn, left_out, note}`. A joint is `{id, kind, plate_index, arm_name, bolts: [{centre,
## thread_d_mm, hole_d_mm, plates: [plate indices the bolt bears on, the arm first]}], centre, axis (unit, root to tip), tip, root}`.
static func find(document: AirframeDocument) -> Dictionary:
	var out := {"joints": [], "arm_bolts_drawn": false, "motor_screws_drawn": false, "left_out": 0, "unpaired_near_root": 0, "note": NO_ARM_BOLTS}
	if document == null:
		return out
	var arm_count := 0
	var stated := _stated_threads(document)
	var listed := _stated_threads(document, true)
	var mismatch_read: Array = []
	var mismatch_hole := 0.0
	for index in document.plates.size():
		var plate: Dictionary = document.plates[index]
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		arm_count += 1
		var hold := ArmClamp.hold(document, plate)
		var root: Vector2 = hold["root"]
		var tip: Vector2 = hold["tip"]
		var axis := (tip - root).normalized() if root.distance_to(tip) > 0.0 else Vector2.RIGHT
		var motor_bolts: Array = []
		var arm_bolts: Array = []
		for hole in AirframeDocument.plate_holes(plate):
			var thread := FrameHardware.bolt_hole_thread_mm(hole)
			if thread <= 0.0:
				thread = _thread_from_drawing(hole, stated)
				if thread > 0.0:
					out["read_from_screw_list"] = int(out.get("read_from_screw_list", 0)) + 1
					if not listed.is_empty() and not listed.has(thread) and not mismatch_read.has(thread):
						mismatch_read.append(thread)
						mismatch_hole = _hole_d(hole)
			if thread <= 0.0:
				out["left_out"] = int(out["left_out"]) + 1
				continue
			var centre := PolygonProps.centroid(hole)
			var d := _hole_d(hole)
			var bears: Array = [index]
			for j in document.plates.size():
				var other: Dictionary = document.plates[j]
				if j == index or not _is_centre_layer(other):
					continue
				for oh in AirframeDocument.plate_holes(other):
					# Only a hole drilled for the same screw can be its partner: a big lightening hole whose middle happens to be near is not one.
					var oth := FrameHardware.bolt_hole_thread_mm(oh)
					if oth <= 0.0:
						oth = _thread_from_drawing(oh, stated)
					if absf(oth - thread) > 1.0e-6:
						continue
					var od := _hole_d(oh)
					if PolygonProps.centroid(oh).distance_to(centre) <= maxf(maxf(d, od) - thread, AirframeDocument.BOLT_CLEARANCE_MM):
						bears.append(j)
						break
			var bolt := {"centre": centre, "thread_d_mm": thread, "hole_d_mm": d, "plates": bears}
			if bears.size() > 1:
				arm_bolts.append(bolt)
			elif centre.distance_to(tip) < centre.distance_to(root):
				motor_bolts.append(bolt)
			else:
				out["left_out"] = int(out["left_out"]) + 1
				out["unpaired_near_root"] = int(out["unpaired_near_root"]) + 1
		var name := FrameHardware.arm_name(document, plate)
		if not motor_bolts.is_empty():
			out["motor_screws_drawn"] = true
			out["joints"].append(_joint("%s_motor_%d" % [KIND_MOTOR, index], KIND_MOTOR, index, name, motor_bolts, root, tip, axis))
		if not arm_bolts.is_empty():
			out["arm_bolts_drawn"] = true
			var pivot := Vector2(NAN, NAN)
			var held := 0.0
			if bool(hold.get("held", false)) and float(hold.get("held_mm", 0.0)) > 0.0:
				held = float(hold["held_mm"])
				pivot = root + axis * held
			out["joints"].append(_joint("%s_bolts_%d" % [KIND_ARM, index], KIND_ARM, index, name, arm_bolts, root, tip, axis, pivot, held))
	if not mismatch_read.is_empty():
		out["stated_mismatch"] = {"stated": listed, "read": mismatch_read, "hole_d_mm": mismatch_hole, "text": mismatch_text(listed, mismatch_read, mismatch_hole)}
	if bool(out["arm_bolts_drawn"]):
		out["note"] = ""
	elif arm_count == 0:
		out["note"] = "not calculated: this frame has no plate arm drawn"
	elif int(out["unpaired_near_root"]) > 0:
		out["note"] = NO_ARM_BOLTS + " (%d bolt-size holes near the arm roots have no matching hole in a centre plate, so no bolt goes through both)" % int(out["unpaired_near_root"])
	return out


## The words for a parts list and a drawing that name different screws.
static func mismatch_text(stated: Array, read: Array, hole_d_mm: float) -> String:
	var a: Array = []
	for t in stated:
		a.append("M" + FrameHardware._trim(float(t)))
	var b: Array = []
	for t in read:
		b.append("M" + FrameHardware._trim(float(t)))
	return "the parts list says %s but the drawn holes fit %s. A %.2f mm hole is too small for the larger screw, so the hole checks use the drawing" % [" and ".join(a), " and ".join(b), hole_d_mm]


## The screw sizes the drawing itself lists (its hardware), smallest first. `listed_only` leaves out the screws "Add arm bolts" drew.
static func _stated_threads(document: AirframeDocument, listed_only := false) -> Array:
	var out: Array = []
	for screw in FrameHardware.items_of_kind(document, "screw"):
		if listed_only and bool((screw as Dictionary).get(ARM_BOLT_TAG, false)):
			continue
		var t := float((screw as Dictionary).get("thread_d_mm", 0.0))
		if t > 0.0 and not out.has(t):
			out.append(t)
	out.sort()
	return out


## How much wider than the screw a drawing's own hole may be and still be read as that screw's (a drawing scaled up leaves 0.6 mm over an M3 at 7").
const STATED_SLACK_MM := 1.0


## A round hole that is no standard clearance (a drawing scaled from another size leaves a 3.8 mm hole for an M3, a 2.1 mm one for an M2) is still read
## as the screw the DRAWING says it carries when it is wider than that screw and no more than `STATED_SLACK_MM` over it. 0 when it is not round, too
## tight or too loose, so a big lightening hole is never taken for a bolt hole.
static func _thread_from_drawing(hole: PackedVector2Array, stated: Array) -> float:
	var shape := StrapSlots.measure(hole)
	var length := float(shape["length_mm"])
	if length <= 0.0 or float(shape["width_mm"]) / length < FrameHardware.ROUND_HOLE_MIN_RATIO:
		return 0.0
	var d := _hole_d(hole)
	var best := 0.0
	for t in stated:
		if d > float(t) + 0.05 and d <= float(t) + STATED_SLACK_MM:
			best = float(t)
	if best > 0.0:
		return best
	# The drawing's screw list names no screw this hole could take (a 2.1 mm hole beside a list of M3): the standard screw it is just wider than.
	for t in FrameHardware.BOLT_THREADS_MM:
		if d > float(t) + 0.05 and d <= float(t) + FrameHardware.BOLT_HOLE_LOOSE_MM:
			best = float(t)
	return best


static func _joint(id: String, kind: String, plate_index: int, name: String, bolts: Array, root: Vector2, tip: Vector2, axis: Vector2, pivot := Vector2(NAN, NAN), held_mm := 0.0) -> Dictionary:
	var c := Vector2.ZERO
	for b in bolts:
		c += b["centre"]
	c /= float(bolts.size())
	return {"id": id, "kind": kind, "plate_index": plate_index, "arm_name": name, "bolts": bolts, "centre": c, "axis": axis, "tip": tip, "root": root,
		"pivot": pivot, "held_mm": held_mm, "thread_d_mm": float((bolts[0] as Dictionary)["thread_d_mm"])}


## Where arm bolts could go, as `[{plate_index, centre_mm, thread_d_mm, edge_mm, spacing_mm, relaxed, held_mm, smaller_than}]`: two bolts on each arm's centreline, both
## inside the arm AND inside the first centre plate that holds it, and each whole hole clear of both plates' outlines and of every other hole by at least `WEB_MIN_MM`
## of material. The edge distance sought is `EDGE_RULE_D` hole widths (the app's own flag, 1.5, from the lowest of the metals' range) from either plate's outline or from
## any other hole; where the overlap is too short for that, the rule is given up in steps, never below the web, until the two bolts can stand `SPACING_MIN_D` hole widths
## apart (a stated minimum: it clears the screw heads and lets the pair carry a couple). `relaxed` says the rule was given up; `edge_mm` is the nearest edge of either
## bolt, centre to edge; `spacing_mm` the distance between the two. The screw is the one the motor screws use (else M3); where the arm cannot take two of it, the next
## smaller (M2.5, then M2) is tried, and `smaller_than` names the size it gave way from (0 when it did not). An arm that cannot take two bolts of any size is left out
## (no entry). Pure: nothing is changed, and mass is not touched. Empty for an arm that is not held by a plate or already has bolts.
static func propose_arm_bolts(document: AirframeDocument) -> Array:
	var out: Array = []
	if document == null:
		return out
	var found := find(document)
	var has := {}
	for j in found["joints"]:
		if str(j["kind"]) == KIND_ARM:
			has[int(j["plate_index"])] = true
	var thread := 3.0
	var screws := FrameHardware.items_of_kind(document, "screw")
	if not screws.is_empty():
		thread = float((screws[0] as Dictionary).get("thread_d_mm", 3.0))
	for index in document.plates.size():
		var plate: Dictionary = document.plates[index]
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM or has.has(index):
			continue
		var hold := ArmClamp.hold(document, plate)
		if not bool(hold["held"]) or float(hold["held_mm"]) <= 0.0:
			continue
		var root: Vector2 = hold["root"]
		var tip: Vector2 = hold["tip"]
		var axis := (tip - root).normalized()
		var held := float(hold["held_mm"])
		var partner := -1
		for f in [0.5, 0.25, 0.75, 0.1, 0.9]:
			partner = _partner_of(document, index, root + axis * held * f)
			if partner >= 0:
				break
		if partner < 0:
			continue
		for size in SCREW_SIZES:
			if float(size) > thread + 1.0e-9:
				continue
			var spot := _spread_along(document, [index, partner], root, axis, held, float(size) + AirframeDocument.BOLT_CLEARANCE_MM)
			if spot.is_empty():
				continue
			for s_mm in [spot["a"], spot["b"]]:
				out.append({"plate_index": index, "centre_mm": root + axis * float(s_mm), "thread_d_mm": float(size), "edge_mm": float(spot["edge_mm"]),
					"spacing_mm": float(spot["b"]) - float(spot["a"]), "relaxed": bool(spot["relaxed"]), "held_mm": held, "smaller_than": thread if float(size) < thread - 1.0e-9 else 0.0})
			break
	return out


const SCREW_SIZES := [4.0, 3.0, 2.5, 2.0]
const WEB_MIN_MM := 0.5
const EDGE_RULE_D := 1.5
const SPACING_MIN_D := 2.0
const SAMPLE_MM := 0.1


## The nearest edge to `p`, centre to edge, over the plates `plates` (indices): the outline of each, and every hole of each other than a hole `p` sits in
## when `skip_own_hole` (a bolt's own hole is not an edge to it). Negative when `p` is outside an outline.
static func edge_gap(document: AirframeDocument, plates: Array, p: Vector2, skip_own_hole := true) -> float:
	var best := INF
	for pi in plates:
		var rings := _rings(document.plates[int(pi)])
		for k in rings.size():
			var ring: PackedVector2Array = rings[k]
			if ring.size() < 3:
				continue
			var inside := Geometry2D.is_point_in_polygon(p, ring)
			if k > 0 and inside and skip_own_hole:
				continue
			var d := INF
			for i in ring.size():
				d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()])))
			if (k == 0 and not inside) or (k > 0 and inside):
				d = -d
			best = minf(best, d)
	return best


## The two stations (mm from the arm's root end, along its centreline) for a pair of bolts, or {}: see `propose_arm_bolts`.
static func _spread_along(document: AirframeDocument, plates: Array, root: Vector2, axis: Vector2, held: float, hole_d: float) -> Dictionary:
	var n := int(floor(held / SAMPLE_MM)) + 1
	var margin := PackedFloat64Array()
	for i in n:
		margin.append(edge_gap(document, plates, root + axis * (float(i) * SAMPLE_MM), false))
	var floor_gap := hole_d * 0.5 + WEB_MIN_MM
	var g := EDGE_RULE_D * hole_d
	while g >= floor_gap - 1.0e-9:
		var lo := -1
		var hi := -1
		for i in n:
			if margin[i] >= g:
				if lo < 0:
					lo = i
				hi = i
		if lo >= 0 and float(hi - lo) * SAMPLE_MM >= SPACING_MIN_D * hole_d:
			return {"a": float(lo) * SAMPLE_MM, "b": float(hi) * SAMPLE_MM, "edge_mm": minf(margin[lo], margin[hi]), "relaxed": g < EDGE_RULE_D * hole_d - 1.0e-9}
		g -= 0.05
	return {}


## The tag on a screw item of `AirframeDocument.hardware` that `add_arm_bolts` put there. `sync_arm_bolt_screws` keeps these items one per arm
## bolt found, so a bolt you delete or move takes its screw (and its mass) with it.
const ARM_BOLT_TAG := "arm_bolt"
const SCREW_MASS_NOTE := "No sourced screw mass is in the app (no weighed screw is on file), so the mass of each added bolt is DERIVED: the steel's density (materials.json) times the screw's volume (shank at 0.85 of its diameter, head as a plain cylinder: HardwareMass.screw_mass_g), a few percent off a real screw. The nut is not counted. The holes' mass is taken out of the arm and the centre plate by the plate's own area."


## The centre plate that holds the arm at `at` (plan mm): of the plates `ArmClamp` says hold it, the one whose outline contains the point (ties: the
## better holding, then the lower index). -1 when none does.
static func _partner_of(document: AirframeDocument, arm_index: int, at: Vector2) -> int:
	var arm: Dictionary = document.plates[arm_index]
	var best := -1
	var best_w := 0.0
	for j in document.plates.size():
		var other: Dictionary = document.plates[j]
		if j == arm_index or not _is_centre_layer(other):
			continue
		var w := ArmClamp.holding_weight(arm, other)
		if w > best_w + 1.0e-12 and Geometry2D.is_point_in_polygon(at, AirframeDocument.plate_outline(other)):
			best = j
			best_w = w
	return best


static func _screw_item(thread: float, at: Vector2, plate_indices: Array, document: AirframeDocument, template: Dictionary = {}) -> Dictionary:
	var t_sum := 0.0
	var z_low := INF
	for i in plate_indices:
		var pl: Dictionary = document.plates[int(i)]
		t_sum += AirframeDocument.plate_thickness_mm(pl)
		z_low = minf(z_low, AirframeDocument.plate_z_mm(pl))
	var item := template.duplicate(true)
	if item.is_empty():
		item = {"kind": "screw", "material_id": FrameEdits.DEFAULT_SCREW_MATERIAL, ARM_BOLT_TAG: true}
	item["thread_d_mm"] = thread
	item["shank_len_mm"] = t_sum + 0.8 * thread
	item["head_d_mm"] = thread * 1.9
	item["head_h_mm"] = thread * 0.6
	item["position_mm"] = [at.x, at.y]
	item["z_mm"] = z_low if is_finite(z_low) else 0.0
	return item


## Draws the proposed arm bolts for real: a clearance hole at each place in the arm and in the centre plate that holds it, and a screw in
## `hardware` for each (tagged `ARM_BOLT_TAG`). A proposal whose place is outside either plate is left out and counted. Works on `document`
## itself: a caller that must be able to refuse (the session) hands it a copy. Returns `{ok, reason, bolts, skipped, plan}`; not ok (nothing
## changed) when the frame already has arm bolts everywhere or none could be placed.
static func add_arm_bolts(document: AirframeDocument) -> Dictionary:
	var plan := propose_arm_bolts(document)
	if plan.is_empty():
		return {"ok": false, "reason": "There is nowhere to add arm bolts: every arm that a centre plate holds already has them, or no plate holds an arm.", "bolts": 0, "skipped": 0, "plan": plan}
	var added := 0
	var skipped := 0
	var made: Array = []
	for p in plan:
		var ai := int(p["plate_index"])
		var at: Vector2 = p["centre_mm"]
		var thread := float(p["thread_d_mm"])
		var partner := _partner_of(document, ai, at)
		if partner < 0 or not Geometry2D.is_point_in_polygon(at, AirframeDocument.plate_outline(document.plates[ai])):
			skipped += 1
			continue
		for pi in [ai, partner]:
			var plate: Dictionary = document.plates[int(pi)]
			var holes: Array = plate.get("holes", [])
			holes.append(AirframeDocument.flatten(PolygonProps.tessellate_circle(at, (thread + AirframeDocument.BOLT_CLEARANCE_MM) * 0.5, FrameEdits.HOLE_CHORD_TOLERANCE_MM, true)))
			plate["holes"] = holes
		document.hardware.append(_screw_item(thread, at, [ai, partner], document))
		made.append(at)
		added += 1
	if added == 0:
		return {"ok": false, "reason": "No arm bolt could be placed: the proposed places lie outside the arm or the centre plate.", "bolts": 0, "skipped": skipped, "plan": plan}
	return {"ok": true, "reason": "", "bolts": added, "skipped": skipped, "plan": plan}


## What "Add arm bolts" would do, in one sentence, worked out on a copy (nothing is changed): the count and the mass it would add. "" when it would add none.
static func add_preview(document: AirframeDocument, materials: FrameMaterials) -> String:
	var trial := AirframeDocument.from_dictionary(document.to_dictionary())
	var done := add_arm_bolts(trial)
	if not bool(done["ok"]):
		return ""
	var before := AirframeProperties.compute(document, materials).total_mass_g()
	var after := AirframeProperties.compute(trial, materials).total_mass_g()
	return "Adds %d arm bolts (two on each arm): a matching hole in each arm and in the plate that holds it, and a screw each. The frame's mass would change by about %+.1f g (derived from steel density and the screw's size: no weighed screw is on file)." % [
		int(done["bolts"]), after - before]


## The hole of `plate` that is one half of `bolt` (a bolt of `find`): the bolt-size hole whose centre is nearest the bolt's, within a hole width. -1 when none.
static func _bolt_hole_index(plate: Dictionary, bolt: Dictionary) -> int:
	var best := -1
	var best_d := INF
	var at: Vector2 = bolt["centre"]
	var holes := AirframeDocument.plate_holes(plate)
	for k in holes.size():
		var hole: PackedVector2Array = holes[k]
		if absf(FrameHardware.bolt_hole_thread_mm(hole) - float(bolt["thread_d_mm"])) > 1.0e-6:
			continue
		var d := PolygonProps.centroid(hole).distance_to(at)
		if d < best_d and d <= maxf(float(bolt["hole_d_mm"]), AirframeDocument.BOLT_CLEARANCE_MM + float(bolt["thread_d_mm"])):
			best = k
			best_d = d
	return best


## The arm bolt of `find` (a joint of kind arm) at plan point `at` on plate `arm_index`, as `{arm, centre, thread_d_mm, hole_d_mm, plates}`; {} when none is
## within `tol_mm`. The one place a bolt picked on the canvas is turned into the thing the edits below take.
static func arm_bolt_at(document: AirframeDocument, arm_index: int, at: Vector2, tol_mm := 0.5) -> Dictionary:
	var best := {}
	var best_d := tol_mm
	for j in find(document)["joints"]:
		if str(j["kind"]) != KIND_ARM or int(j["plate_index"]) != arm_index:
			continue
		for b in j["bolts"]:
			var d := (b["centre"] as Vector2).distance_to(at)
			if d <= best_d:
				best_d = d
				best = {"arm": arm_index, "centre": b["centre"], "thread_d_mm": b["thread_d_mm"], "hole_d_mm": b["hole_d_mm"], "plates": (b["plates"] as Array).duplicate()}
	return best


## Whether `move_arm_bolt` would accept `target`, without touching the document (the cheap check a drag makes on every mouse move).
static func bolt_can_go(document: AirframeDocument, bolt: Dictionary, target: Vector2) -> bool:
	for pi in bolt["plates"]:
		var plate: Dictionary = document.plates[int(pi)]
		if _bolt_hole_index(plate, bolt) < 0 or not Geometry2D.is_point_in_polygon(target, AirframeDocument.plate_outline(plate)):
			return false
	return true


## Moves one arm bolt: BOTH its holes (in the arm and in the centre plate that holds it) go to `target`, together, and the bolt stays one bolt. Refused
## (nothing changes) when `target` lies outside either plate, since a hole that leaves a plate is no bolt through both. The screw follows in
## `sync_arm_bolt_screws`. Returns `{ok, reason, centre}`.
static func move_arm_bolt(document: AirframeDocument, bolt: Dictionary, target: Vector2) -> Dictionary:
	var at: Vector2 = bolt["centre"]
	var delta := target - at
	var picks: Array = []
	for pi in bolt["plates"]:
		var plate: Dictionary = document.plates[int(pi)]
		var k := _bolt_hole_index(plate, bolt)
		if k < 0:
			return {"ok": false, "reason": "that bolt's hole is no longer drawn", "centre": at}
		if not Geometry2D.is_point_in_polygon(target, AirframeDocument.plate_outline(plate)):
			return {"ok": false, "reason": "a bolt stays inside the arm and the plate that holds it", "centre": at}
		picks.append([int(pi), k])
	for pick in picks:
		var plate: Dictionary = document.plates[int(pick[0])]
		var holes: Array = plate["holes"]
		var pts := AirframeDocument.points_of(holes[int(pick[1])])
		for i in pts.size():
			pts[i] += delta
		holes[int(pick[1])] = AirframeDocument.flatten(pts)
	return {"ok": true, "reason": "", "centre": at + delta}


## Removes one arm bolt: both its holes. The screw goes in `sync_arm_bolt_screws`. A countersink mark on a later hole keeps pointing at its own hole.
static func delete_arm_bolt(document: AirframeDocument, bolt: Dictionary) -> Dictionary:
	var picks: Array = []
	for pi in bolt["plates"]:
		var k := _bolt_hole_index(document.plates[int(pi)], bolt)
		if k < 0:
			return {"ok": false, "reason": "that bolt's hole is no longer drawn"}
		picks.append([int(pi), k])
	for pick in picks:
		var plate: Dictionary = document.plates[int(pick[0])]
		var holes: Array = plate["holes"]
		var k := int(pick[1])
		holes.remove_at(k)
		if plate.has(AirframeDocument.PLATE_COUNTERSUNK_HOLES):
			var kept: Array = []
			for entry in plate[AirframeDocument.PLATE_COUNTERSUNK_HOLES]:
				if int(entry) != k:
					kept.append(int(entry) - 1 if int(entry) > k else int(entry))
			plate[AirframeDocument.PLATE_COUNTERSUNK_HOLES] = kept
	return {"ok": true, "reason": ""}


## Keeps the tagged screws one per arm bolt found: after a bolt hole is deleted or dragged, its screw goes or follows. Does nothing (false) while
## the frame holds no tagged screw. True when it changed the hardware.
static func sync_arm_bolt_screws(document: AirframeDocument) -> bool:
	if document == null:
		return false
	var tagged: Array = []
	var rest: Array = []
	for item in document.hardware:
		if bool((item as Dictionary).get(ARM_BOLT_TAG, false)):
			tagged.append(item)
		else:
			rest.append(item)
	if tagged.is_empty():
		return false
	var made: Array = []
	for j in find(document)["joints"]:
		if str(j["kind"]) != KIND_ARM:
			continue
		for b in j["bolts"]:
			made.append(_screw_item(float(b["thread_d_mm"]), b["centre"], b["plates"], document, tagged[0]))
	if str(made) == str(tagged):
		return false
	document.hardware = rest + made
	return true


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

static func _rings(plate: Dictionary) -> Array:
	var rings: Array = [AirframeDocument.plate_outline(plate)]
	rings.append_array(AirframeDocument.plate_holes(plate))
	return rings


## Distance from `origin` along `dir` to the nearest edge of the plate's outline or of a hole other than the one `origin` sits in. INF when none.
static func ray_to_edge(plate: Dictionary, origin: Vector2, dir: Vector2) -> float:
	var best := INF
	var rings := _rings(plate)
	for k in rings.size():
		var ring: PackedVector2Array = rings[k]
		if ring.size() < 3:
			continue
		if k > 0 and Geometry2D.is_point_in_polygon(origin, ring):
			continue
		for i in ring.size():
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			var e := b - a
			var denom := dir.x * e.y - dir.y * e.x
			if absf(denom) < 1.0e-12:
				continue
			var ao := a - origin
			var t := (ao.x * e.y - ao.y * e.x) / denom
			var u := (ao.x * dir.y - ao.y * dir.x) / denom
			if t > 1.0e-9 and u >= -1.0e-9 and u <= 1.0 + 1.0e-9:
				best = minf(best, t)
	return best


# ---------------------------------------------------------------------------
# Loads
# ---------------------------------------------------------------------------

## The forces on each bolt of `joint` for one arm's push: `{ok, bolts: [{axial_n, shear: Vector2}], notes, not_included}`.
## `axial_n` lift on the arm at the motor end, `side_n` the sideways force at the motor end, `torque_nm` the motor torque on the arm, `from_tip_mm`
## where the push acts along the arm (0 = the motor end).
static func bolt_loads(joint: Dictionary, axial_n: float, side_n: float, torque_nm: float, from_tip_mm: float = 0.0) -> Dictionary:
	var bolts: Array = joint["bolts"]
	var n := bolts.size()
	var c: Vector2 = joint["centre"]
	var axis: Vector2 = joint["axis"]
	var perp := Vector2(-axis.y, axis.x)
	var out := {"ok": true, "bolts": [], "notes": [], "not_included": []}
	var rs: Array = []
	var sum_r2 := 0.0
	for b in bolts:
		var r: Vector2 = (b["centre"] as Vector2) - c
		rs.append(r)
		sum_r2 += r.length_squared()
	if str(joint["kind"]) == KIND_MOTOR:
		out["not_included"].append("overturning of the motor from its thrust acting above the arm (the build holds no height for the motor)")
		for i in n:
			var r: Vector2 = rs[i]
			var v := perp * (side_n / float(n))
			var tang := Vector2.ZERO
			if sum_r2 > 0.0:
				tang = Vector2(-r.y, r.x) * (absf(torque_nm) * 1000.0 / sum_r2)
			var s1 := (v + tang).length()
			var s2 := (-v + tang).length()
			out["bolts"].append({"axial_n": absf(axial_n) / float(n), "shear": (v + tang) if s1 >= s2 else (-v + tang)})
		if sum_r2 <= 0.0 and absf(torque_nm) > 0.0:
			out["not_included"].append("the motor torque (a single screw cannot carry a turning moment)")
		return out
	# Arm bolts. In-plane: the lever from the group's centre to the push point turns the arm in the plane. Bending: the arm is levered about the edge of
	# the plate that holds it (see LOAD_MODEL_TEXT), so each bolt pulls in proportion to its distance inboard of that edge.
	var lever := maxf(0.0, ((joint["tip"] as Vector2) - c).dot(axis) - from_tip_mm) / 1000.0
	var m_turn := absf(side_n) * lever + absf(torque_nm)
	var pivot_u := pivot_station(joint)
	var lever_b := maxf(0.0, ((joint["tip"] as Vector2) - c).dot(axis) - pivot_u - from_tip_mm)
	var arms_in: Array = []
	var sum_a2 := 0.0
	for b in bolts:
		var a := maxf(pivot_u - ((b["centre"] as Vector2) - c).dot(axis), 0.0)
		arms_in.append(a)
		sum_a2 += a * a
	var m_bend_nmm := absf(axial_n) * lever_b
	if sum_a2 <= 1.0e-9 and absf(axial_n) > 0.0:
		out["not_included"].append("the bending moment (no bolt lies inboard of the plate's edge to resist it)")
	if sum_r2 <= 0.0 and m_turn > 0.0:
		out["not_included"].append("the turning moment of the sideways force and torque (one bolt cannot carry it)")
	var pull: Array = []
	var total := 0.0
	for i in n:
		var t := m_bend_nmm * float(arms_in[i]) / sum_a2 if sum_a2 > 1.0e-9 else absf(axial_n) / float(n)
		pull.append(t)
		total += t
	# The bolts must hold at least the whole lift between them (the plate's edge can only push, never pull).
	if total > 0.0 and total < absf(axial_n):
		for i in n:
			pull[i] = float(pull[i]) * absf(axial_n) / total
	for i in n:
		var r: Vector2 = rs[i]
		var v := perp * (side_n / float(n))
		var tang := Vector2.ZERO
		if sum_r2 > 0.0:
			tang = Vector2(-r.y, r.x) * (m_turn * 1000.0 / sum_r2)
		var s1 := (v + tang).length()
		var s2 := (-v + tang).length()
		out["bolts"].append({"axial_n": float(pull[i]), "shear": (v + tang) if s1 >= s2 else (-v + tang)})
	return out


## Where an arm joint's bending pivot is, along the arm from the group's centre (mm, toward the tip positive): the edge of the plate that holds the arm
## (where the arm's centreline leaves the plate), else, for a joint with no plate edge known, the outermost bolt.
static func pivot_station(joint: Dictionary) -> float:
	var c: Vector2 = joint["centre"]
	var axis: Vector2 = joint["axis"]
	var pv: Vector2 = joint.get("pivot", Vector2(NAN, NAN))
	if is_finite(pv.x) and is_finite(pv.y):
		return (pv - c).dot(axis)
	var best := -INF
	for b in joint["bolts"]:
		best = maxf(best, ((b["centre"] as Vector2) - c).dot(axis))
	return best


const LOAD_MODEL_TEXT := "Load model: the arm is levered about the edge of the plate it is bolted to (the plate's edge is the fulcrum, where the arm leaves it and is pressed onto it); each bolt pulls in proportion to how far it lies inboard of that edge, so the bolt nearer the middle of the plate carries the most and a bolt close to the edge carries little. Chosen over a pivot at the outer bolt because the plate's edge is where the arm really bears, and over the middle of the bolt group because that would count both bolts pulling and then be far from equilibrium. A rigid-arm, rigid-plate estimate: the plate flexing and the clamp friction are not counted (friction is never counted as help)."


# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------

static func _check(id: String, label: String, force: float, limit: float, unit: String, source: String, tag: String, plate := "") -> Dictionary:
	var times := INF if force <= 0.0 else limit / force
	return {"id": id, "label": label, "state": "ok", "force": force, "limit": limit, "unit": unit, "times": times, "source": source, "tag": tag,
		"reason": "", "plate": plate}


static func _missing(id: String, label: String, reason: String, plate := "") -> Dictionary:
	return {"id": id, "label": label, "state": "not_calculated", "force": NAN, "limit": NAN, "unit": "", "times": NAN, "source": "", "tag": SourceTag.NOT_SOURCED,
		"reason": reason, "plate": plate}


## Bearing strength for a joint: `{value, tag, source, reason}` (value NAN with a reason when none is sourced). A carbon plate with no figure of
## its own reads the aerospace prepreg's, marked as from another material and an estimate.
static func bearing_of(materials: FrameMaterials, material_id: String, e_over_d: float, w_over_d: float) -> Dictionary:
	var ids: Array = [material_id]
	if COMPARABLE_BEARING.has(material_id):
		ids.append(COMPARABLE_BEARING[material_id])
	var reason := ""
	for k in ids.size():
		var id := str(ids[k])
		for ultimate in [false, true]:
			var ans := materials.bearing(id, ultimate, e_over_d, w_over_d)
			if is_finite(float(ans["value"])):
				var own := k == 0
				var word := "2% offset" if not ultimate else "ultimate (no offset figure printed)"
				var src := "%s bearing, %s, tested at e/D %s, w/D %s (%s)" % [str(ans.get("product", id)), word, str(ans.get("e_over_d", "")), str(ans.get("w_over_d", "not stated")), str(ans.get("source_url", ""))]
				if not own:
					src = "from another material (%s), estimate: %s" % [materials.get_material(id).get("name", id), src]
				return {"value": float(ans["value"]), "tag": SourceTag.SOURCED if own else SourceTag.ESTIMATE, "source": src, "reason": ""}
			if str(ans["reason"]) != "" and reason == "":
				reason = str(ans["reason"])
			elif str(ans["reason"]).begins_with(FrameMaterials.BEARING_BELOW_RANGE):
				reason = str(ans["reason"])
	return {"value": NAN, "tag": SourceTag.NOT_SOURCED, "source": "", "reason": reason if reason != "" else "no bearing strength sourced for this material"}


## The three plate checks for one bolt on one plate under `force` (a vector in the plate's plane).
static func plate_checks(document: AirframeDocument, materials: FrameMaterials, plate_index: int, bolt: Dictionary, force: Vector2) -> Array:
	var plate: Dictionary = document.plates[plate_index]
	var pname := FrameHardware.arm_name(document, plate)
	var t := AirframeDocument.plate_thickness_mm(plate)
	var d := plate_sum_d(bolt)
	var f := force.length()
	var mat := document.plate_material_id(plate)
	var out: Array = []
	if t <= 0.0:
		return [_missing("crushing", "Hole crushing", "the plate has no thickness", pname)]
	if f <= 0.0:
		for pair in [["crushing", "Hole crushing"], ["tear_out", "Tear-out to the edge"], ["splitting", "Plate splitting"]]:
			out.append(_check(pair[0], pair[1], 0.0, 1.0, "MPa", "no load", SourceTag.DERIVED, pname))
		return out
	var dir := force / f
	var perp := Vector2(-dir.y, dir.x)
	var centre: Vector2 = bolt["centre"]
	var e := minf(ray_to_edge(plate, centre, dir), ray_to_edge(plate, centre, -dir))
	var l1 := ray_to_edge(plate, centre, perp) - d * 0.5
	var l2 := ray_to_edge(plate, centre, -perp) - d * 0.5
	var open := is_inf(e) or is_inf(l1) or is_inf(l2)
	var outside := not Geometry2D.is_point_in_polygon(centre, AirframeDocument.plate_outline(plate))
	var why_open := "the hole's centre lies outside this plate's outline, so nothing bears on it" if outside else "the hole is not enclosed by the plate's outline"
	# Crushing.
	var sigma_b := f / (d * t)
	if open:
		out.append(_missing("crushing", "Hole crushing", why_open, pname))
	else:
		var net := maxf(l1 + l2, 0.0)
		var br := bearing_of(materials, mat, e / d, (net + d) / d)
		if is_finite(float(br["value"])):
			var c := _check("crushing", "Hole crushing", sigma_b, float(br["value"]), "MPa", str(br["source"]), str(br["tag"]), pname)
			c["e_over_d"] = e / d
			out.append(c)
		else:
			out.append(_missing("crushing", "Hole crushing", str(br["reason"]), pname))
	# Tear-out.
	var shear := materials.shear_strength_mpa(mat, "any")
	var borrowed := false
	if not is_finite(shear):
		# A woven carbon sheet with no in-plane shear figure of its own may borrow one printed for another woven carbon laminate, said so in the tag.
		shear = materials.shear_strength_mpa(mat, "0/90")
		borrowed = is_finite(shear)
	if open:
		out.append(_missing("tear_out", "Tear-out to the edge", why_open, pname))
	elif borrowed:
		var rec0 := materials.strength(mat, "shear_strength", "0/90")
		out.append(_check("tear_out", "Tear-out to the edge", f / (2.0 * e * t), shear, "MPa", "estimate, from another material (%s): %s, room temperature, dry, the lowest of 26 specimens, fibres along the load (%s)" % [str(rec0.get("product", mat)), TEAR_OUT_LIMIT_LABEL, str(rec0.get("source_url", ""))], SourceTag.ESTIMATE, pname))
	elif is_finite(shear):
		var rec := materials.strength(mat, "shear_strength", "any")
		out.append(_check("tear_out", "Tear-out to the edge", f / (2.0 * e * t), shear, "MPa", "%s; %s (%s)" % [TEAR_OUT_LIMIT_LABEL, str(rec.get("product", mat)), str(rec.get("source_url", ""))], SourceTag.SOURCED, pname))
	else:
		out.append(_missing("tear_out", "Tear-out to the edge", "no in-plane shear strength is sourced for %s" % str(materials.get_material(mat).get("name", mat)), pname))
	# Splitting.
	# The plate is pulled along the bolt's force, so its tensile limit is the one for that direction on the sheet (0/90 weave along
	# the plan's x axis): at 45 deg it is the 45-degree record, never the 0/90 figure (ArmBeam.strength_at).
	var pull_deg := ArmStrength.weave_off_deg(Vector2.ZERO, dir)
	var printing := document.plate_printing(plate).duplicate()
	printing["load"] = ArmBeam.LOAD_TENSION
	var pull := ArmBeam.strength_at(materials, mat, pull_deg, document.weave_given, printing)
	var tensile := float(pull["mpa"])
	var printed := materials.process(mat) == FrameMaterials.PROCESS_PRINTED
	if open:
		out.append(_missing("splitting", "Plate splitting", why_open, pname))
	elif printed and str(printing["orientation"]) != ArmBeam.ORIENT_FLAT:
		# Only a plate printed flat has every in-plane pull along its layers; on edge or upright a bolt pull crosses some of them at an
		# angle no record covers (the makers print X-Y and Z bars only).
		out.append(_missing("splitting", "Plate splitting", "not calculated: printed %s, so the bolt's pull crosses the layers at an angle no X-Y or Z figure covers" % str(printing["orientation"]), pname))
	elif not bool(pull["known"]) and str(pull["reason"]).begins_with("not calculated"):
		out.append(_missing("splitting", "Plate splitting", str(pull["reason"]), pname))
	elif not bool(pull["known"]) and str(pull["reason"]) == ArmBeam.NOT_SOURCED_45:
		out.append(_missing("splitting", "Plate splitting", "%s (pulled %.0f deg to the weave)" % [ArmBeam.NOT_SOURCED_45, pull_deg], pname))
	elif tensile > 0.0:
		var tier := str(pull["tier"]) if str(pull["tier"]) != "" else ArmStrength.strength_tier_of(materials, mat)
		var tag := SourceTag.ESTIMATE if tier.contains("character") or tier.contains("estimat") else SourceTag.DERIVED
		var section := maxf(l1 + l2, 0.0)
		out.append(_check("splitting", "Plate splitting", f / maxf(section * t, 1.0e-9), tensile, "MPa", "the material's tensile strength%s (materials.json, %s tier), no notch factor" % [" at 45 deg to the weave" if str(pull["direction"]) == ArmBeam.DIR_45 else "", tier], tag, pname))
	else:
		out.append(_missing("splitting", "Plate splitting", "no tensile strength is stated for this material", pname))
	return out


static func screw_checks(bolt: Dictionary, axial_n: float, shear_n: float, screw_class: String) -> Array:
	var d := float(bolt["thread_d_mm"])
	var out: Array = []
	var sh := shear_limit(d, screw_class)
	if is_finite(float(sh["n"])):
		out.append(_check("screw_shear", "Screw snapping in shear", shear_n, float(sh["n"]), "N", str(sh["source"]), str(sh["tag"])))
	else:
		out.append(_missing("screw_shear", "Screw snapping in shear", str(sh["source"])))
	var te := tension_limit(d, screw_class)
	if is_finite(float(te["n"])):
		out.append(_check("screw_tension", "Screw snapping in tension", axial_n, float(te["n"]), "N", str(te["source"]), str(te["tag"])))
	else:
		out.append(_missing("screw_tension", "Screw snapping in tension", str(te["source"])))
	out.append(_missing("pull_through", "Head pulling through the plate", "no source was found for the head pull-through strength of a plate this thin"))
	return out


# ---------------------------------------------------------------------------
# One case, every joint
# ---------------------------------------------------------------------------

static func _thrust_case(id: String) -> bool:
	return id in [PushCases.HOVER, PushCases.FULL, PushCases.PULL, PushCases.ONE_SIDED]


## Every joint's answer for ONE push case's `answer` (`PushCases.evaluate`). `ctx` is the build's context (`PushCases.context_of_build`).
## Returns `[{joint, arm_name, kind, position_mm, thread_d_mm, state, times, worst, checks, missing, not_included, reason, case}]`; `state` is
## "ok" (a check was worked out), "no_load" or "not_calculated". The worst check is the joint's answer.
static func for_case(document: AirframeDocument, materials: FrameMaterials, found: Dictionary, answer: Dictionary, ctx: Dictionary, screw_class: String = DEFAULT_CLASS) -> Array:
	var out: Array = []
	var rec: Dictionary = answer["case"]
	if not bool(rec.get("known", false)):
		return out
	var tips: Array = []
	for row in answer["arms"]:
		for tip in (row["arm"] as Dictionary).get("tips", []):
			tips.append({"tip": tip, "row": row})
	var direction := str(rec.get("direction", PushCases.UP))
	var peak := float(ctx.get("peak_per_arm_n", 0.0))
	for joint in found["joints"]:
		var row := _row_at(tips, joint["tip"])
		if row.is_empty():
			continue
		var force := float(row["force_n"])
		var axial := force if direction != PushCases.SIDE else 0.0
		var side := force if direction == PushCases.SIDE else 0.0
		var torque := 0.0
		if str(rec["id"]) == PushCases.TWIST:
			torque = float(rec.get("torque_nm", 0.0))
		elif _thrust_case(str(rec["id"])) and peak > 0.0:
			torque = float(ctx.get("torque_nm", 0.0)) * minf(force / peak, 1.0)
		var loads: Dictionary
		if str(joint["kind"]) == KIND_MOTOR and str(rec["id"]) in IMPACT_CASES:
			loads = bolt_loads(joint, motor_inertia_tension_n(ctx, answer), side, torque, float(rec.get("from_tip_mm", 0.0)))
			loads["not_included"].append(MOTOR_STRIKE_NOT_INCLUDED)
			loads["not_included"].append_array(_inertia_missing(ctx))
		else:
			loads = bolt_loads(joint, axial, side, torque, float(rec.get("from_tip_mm", 0.0)))
		out.append(_joint_answer(document, materials, joint, loads, screw_class, str(rec["id"]), force, ctx))
	return out


## The cases where the ground hits the ARM and the arm pushes up on the motor (the landings and the arm hits). The motor screws do not carry that
## push: they carry only what it takes to slow the motor and prop down.
const IMPACT_CASES := [PushCases.LANDING, PushCases.ONE_ARM, PushCases.TWO_ARM]
const MOTOR_STRIKE_NOT_INCLUDED := "the ground hitting the motor or the prop itself (a different case, not included)"
const MOUNT_TOP := "top"
const MOUNT_UNDER := "under"
const MOUNT_COAXIAL := "coaxial"


## The context with the motor's and prop's mass from the build (kg, together) and where the motor sits on the arm: "top" unless the frame has a
## coaxial pair (an upper motor on top of the arm and a lower one hanging under it). A single motor mounted under the arm is set by the caller
## (`motor_mount` = "under"); the build holds no height for the motor, so "top", the usual way, is an assumption.
static func with_motor(ctx: Dictionary, build: Build) -> Dictionary:
	var out := ctx.duplicate()
	if build != null and not build.motor.is_empty() and not build.propeller.is_empty():
		out["motor_prop_mass_kg"] = (float(build.motor.get("mass_g", 0.0)) + float(build.propeller.get("mass_g", 0.0))) / 1000.0
	# Item 8: the soft-mount pad between motor and arm is the gap a motor screw spans (0: none fitted).
	if build != null:
		out["soft_mount_mm"] = maxf(float(build.assembly_value("soft_mount_m")), 0.0) * 1000.0
		# Item 8: the motor's own screws (its listing's thread, length and count), never a drawn screw elsewhere on the frame.
		out["motor_screw"] = HardwareStrength.motor_screw_spec(build)
	return out


static func motor_mount_of(ctx: Dictionary) -> String:
	if int(ctx.get("motors_per_arm", 1)) >= 2:
		return MOUNT_COAXIAL
	return str(ctx.get("motor_mount", MOUNT_TOP))


## The pull on ONE motor's screws, together, in a landing or arm hit: the motor's and prop's mass times the aircraft's slowing, which is the
## total push of the ground on the aircraft over the aircraft's mass (the same case's numbers). A motor on top of its arm is pressed onto it by this
## (no tension, 0); a motor under the arm, and the lower motor of a coaxial pair, hangs from the screws.
static func motor_inertia_tension_n(ctx: Dictionary, answer: Dictionary) -> float:
	var m_motor := float(ctx.get("motor_prop_mass_kg", 0.0))
	var mass := float(ctx.get("mass_kg", 0.0))
	if m_motor <= 0.0 or mass <= 0.0:
		return 0.0
	var total := 0.0
	for row in answer["arms"]:
		# A row stands for `count` equal arms (a plate frame groups its arms), each pushed `force_n`.
		total += float((row as Dictionary).get("force_n", 0.0)) * float(((row as Dictionary).get("arm", {}) as Dictionary).get("count", 1))
	if motor_mount_of(ctx) == MOUNT_TOP:
		return 0.0
	# The case's own slowing when it gives one: a flat landing on the bottom plate stops the body first, and each motor is then slowed by its
	# own arm's push alone (`PushCases.flat_landing`), far harder than the whole aircraft's total over its mass.
	var rec: Dictionary = answer.get("case", {})
	if rec.has("slowing_mps2"):
		return m_motor * float(rec["slowing_mps2"])
	return m_motor * total / mass


static func _inertia_missing(ctx: Dictionary) -> Array:
	if float(ctx.get("motor_prop_mass_kg", 0.0)) <= 0.0:
		return ["the motor screws' pull in this hit (the motor and prop mass is not known here, so none is counted)"]
	return []


## The push row (an arm model's) whose motor end is the nearest to `tip`, within half the distance from the middle: the drawing the joints were
## found on may be a different document of the same frame than the one the arm models were measured from, so arms are matched by place.
static func _row_at(tips: Array, tip: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for t in tips:
		var d := (t["tip"] as Vector2).distance_to(tip)
		if d < best_d:
			best_d = d
			best = t["row"]
	return best if best_d <= maxf(tip.length() * 0.5, 1.0) else {}


static func _joint_answer(document: AirframeDocument, materials: FrameMaterials, joint: Dictionary, loads: Dictionary, screw_class: String, case_id: String, force: float, ctx: Dictionary = {}) -> Dictionary:
	var all: Array = []
	var bolts: Array = joint["bolts"]
	for i in bolts.size():
		var ld: Dictionary = loads["bolts"][i]
		var shear: Vector2 = ld["shear"]
		var cs := screw_checks(bolts[i], float(ld["axial_n"]), shear.length(), screw_class)
		# Item 8: a motor screw's bending across the soft-mount gap and its thread stripping into the motor (HardwareStrength).
		if str(joint["kind"]) == KIND_MOTOR:
			var arm_t := AirframeDocument.plate_thickness_mm(document.plates[int(joint["plate_index"])])
			cs.append_array(HardwareStrength.motor_screw_checks(document, bolts[i], arm_t, float(ld["axial_n"]), shear.length(), ctx, screw_class))
		for c in cs:
			c["bolt"] = i
		all.append_array(cs)
		for pi in bolts[i]["plates"]:
			# The bolt pushes this plate with the force the plate pushes the bolt with: the same vector, the plate's own thickness and strength.
			for c in plate_checks(document, materials, int(pi), bolts[i], shear):
				c["bolt"] = i
				all.append(c)
	# One line per check id: the worst bolt's, the missing ones kept visible.
	var worst := {}
	var per_id := {}
	var missing: Array = []
	for c in all:
		var key := str(c["id"])
		if str(c["state"]) != "ok":
			var mkey := "%s|%s|%s|missing" % [key, str(c["plate"]), str(c["reason"])]
			if not per_id.has(mkey):
				per_id[mkey] = c
				missing.append(c)
			continue
		if not per_id.has(key) or float(c["times"]) < float((per_id[key] as Dictionary)["times"]):
			per_id[key] = c
		if worst.is_empty() or float(c["times"]) < float(worst["times"]):
			worst = c
	var checks: Array = []
	for key in per_id:
		if not str(key).ends_with("|missing"):
			checks.append(per_id[key])
	var state := "ok"
	var reason := ""
	if worst.is_empty():
		state = "not_calculated"
		reason = str((missing[0] as Dictionary)["reason"]) if not missing.is_empty() else "nothing could be worked out"
	elif force <= 0.0 and is_inf(float(worst["times"])):
		state = "no_load"
	var centres: Array = []
	var hole_ds: Array = []
	for b in bolts:
		centres.append(b["centre"])
		hole_ds.append(float(b["hole_d_mm"]))
	var geo := geometry_of(document, joint)
	var notes: Array = []
	for b in bolts:
		var n := looseness_note(float(b["thread_d_mm"]), float(b["hole_d_mm"]))
		if n != "" and not notes.has(n):
			notes.append(n)
	return {"hole_notes": notes, "joint": str(joint["id"]), "arm_name": str(joint["arm_name"]), "kind": str(joint["kind"]), "position_mm": joint["centre"], "geometry": geo,
		"model": LOAD_MODEL_TEXT if str(joint["kind"]) == KIND_ARM else "",
		"tip_mm": joint["tip"], "bolt_centres": centres, "bolt_hole_d_mm": hole_ds, "plate_index": int(joint["plate_index"]),
		"thread_d_mm": float(joint["thread_d_mm"]), "bolts": bolts.size(), "state": state, "times": float(worst["times"]) if not worst.is_empty() else NAN,
		"worst": worst, "checks": checks, "missing": missing, "not_included": loads["not_included"], "reason": reason, "case": case_id,
		"screw_class": screw_class, "screw_class_assumed": true}


## Where a joint's bolts stand: `{spacing_mm (the widest distance between two bolts, 0 for one), edge_mm (the nearest edge of any bolt, centre to edge, over the
## plates it bears on), edge_over_d (that over the bolt's hole width), held_mm (how far the plate holds the arm: 0 where unknown), short_overlap, text}`. `short_overlap`
## is true when the guideline is not met and the arm is held over less than two M3 bolts need to stand `SPACING_MIN_D` apart with `EDGE_RULE_D` of edge each (a plain consequence of how
## far the arm reaches into the plate, not of where a bolt was dragged); `text` says it in words.
static func geometry_of(document: AirframeDocument, joint: Dictionary) -> Dictionary:
	var bolts: Array = joint["bolts"]
	var spacing := 0.0
	var edge := INF
	var d := 0.0
	for i in bolts.size():
		var bi: Dictionary = bolts[i]
		d = maxf(d, float(bi["hole_d_mm"]))
		for j in range(i + 1, bolts.size()):
			spacing = maxf(spacing, (bi["centre"] as Vector2).distance_to((bolts[j] as Dictionary)["centre"]))
		edge = minf(edge, edge_gap(document, bi["plates"], bi["centre"], true))
	var held := float(joint.get("held_mm", 0.0))
	# What overlap two M3 bolts (3.2 mm holes; a smaller screw needs less) would need to keep both rules, edge to edge: 2 widths apart, 1.5 widths from each end.
	var need := (SPACING_MIN_D + 2.0 * EDGE_RULE_D) * maxf(d, 3.2)
	var unmet := is_finite(edge) and d > 0.0 and (edge < EDGE_RULE_D * d - 1.0e-6 or (bolts.size() > 1 and spacing < SPACING_MIN_D * d - 1.0e-6))
	var short := str(joint["kind"]) == KIND_ARM and held > 0.0 and held < need and unmet
	var text := ""
	if str(joint["kind"]) == KIND_ARM and not bolts.is_empty():
		text = "%d bolts, %s mm apart; the nearest edge is %s mm from a bolt's centre (%s hole widths; the guideline is %s)." % [
			bolts.size(), _mm(spacing), _mm(edge), _mm(edge / d) if d > 0.0 else "?", FrameHardware._trim(EDGE_RULE_D)]
		if short:
			text += " The arm reaches only %s mm into the plate that holds it; two M3 bolts %s hole widths apart, each %s hole widths from an edge, need about %s mm, so the bolts stand close together and close to an edge." % [
				_mm(held), FrameHardware._trim(SPACING_MIN_D), FrameHardware._trim(EDGE_RULE_D), _mm(need)]
	return {"spacing_mm": spacing, "edge_mm": edge, "edge_over_d": edge / d if d > 0.0 else NAN, "held_mm": held, "short_overlap": short, "text": text}


static func _mm(v: float) -> String:
	return "%.1f" % v


## Every joint's answer over EVERY push case but your own (so also each landing and the one-arm hit): the weakest case per joint. `inputs` as
## `PushCases.evaluate`. Returns `{found, joints: [...for_case rows plus case_label, by_case: {case: row}], note}`.
static func over_cases(document: AirframeDocument, materials: FrameMaterials, ctx: Dictionary, arms: Array, inputs: Dictionary, screw_class: String = DEFAULT_CLASS) -> Dictionary:
	var found := find(document)
	var out := {"found": found, "joints": [], "note": str(found["note"]), "screw_class": screw_class}
	var best := {}
	for id in PushCases.IDS:
		if str(id) == PushCases.OWN:
			continue
		var answer := PushCases.evaluate(str(id), ctx, arms, inputs)
		for row in for_case(document, materials, found, answer, ctx, screw_class):
			row["case_label"] = str(PushCases.LABELS.get(str(id), id))
			var key := str(row["joint"])
			if not best.has(key):
				best[key] = row
				best[key]["by_case"] = {}
			var held: Dictionary = best[key]
			(held["by_case"] as Dictionary)[str(id)] = row
			if _worse(row, held):
				var by: Dictionary = held["by_case"]
				best[key] = row
				row["by_case"] = by
	for key in best:
		out["joints"].append(best[key])
	return out


static func _worse(a: Dictionary, b: Dictionary) -> bool:
	var ta := float(a["times"]) if str(a["state"]) != "not_calculated" else INF
	var tb := float(b["times"]) if str(b["state"]) != "not_calculated" else INF
	if str(b["state"]) == "not_calculated" and str(a["state"]) != "not_calculated":
		return true
	return ta < tb


## What a map needs, one record per joint: position, kind, which check is worst, how many times over, and why it is grey. The colour itself is the
## screen's: `state` "ok" with `times`, "no_load" (no push) or "not_calculated" (grey, with `reason`).
static func map_data(result: Dictionary) -> Array:
	var rows: Array = []
	for j in result["joints"]:
		var worst: Dictionary = j["worst"]
		rows.append({"id": j["joint"], "kind": j["kind"], "arm_name": j["arm_name"], "position_mm": j["position_mm"], "state": j["state"],
			"worst_check": str(worst.get("id", "")), "worst_label": str(worst.get("label", "")), "times": j["times"],
			"reason": j["reason"], "case": j["case_label"], "tag": str(worst.get("tag", SourceTag.NOT_SOURCED))})
	return rows


## The edge rule: what the app flags and what the sources say. `{flag_ratio, metals, carbon, text}`.
static func edge_rule() -> Dictionary:
	return {"flag_ratio": HardwareMass.EDGE_DISTANCE_RATIO, "metals": [EDGE_METAL_LOW, EDGE_METAL_HIGH], "carbon": EDGE_CARBON, "text": EDGE_RULE_TEXT}
