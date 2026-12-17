class_name CrashImpact
extends RefCounted
## FRAME-100 C1/C2: what crash speed or drop height breaks an arm, which part breaks first, and whether that part can be replaced.
##
## ## The method (energy method for impact on a beam, as in a strength-of-materials text)
##
## A mass `m` arriving at speed `v` and stopped by an elastic arm of tip stiffness `k` (the arm as a cantilever, ArmBeam.k_tip)
## stores all its kinetic energy as strain energy at the moment of greatest deflection:
##
##     (1/2) m v^2  =  (1/2) k d^2        (strain energy of a linear spring, U = (1/2) k x^2:
##                                         https://en.wikipedia.org/wiki/Harmonic_oscillator, opened 2026-12-18)
##     F_max = k d  =  v * sqrt(k m)
##
## so the arm reaches its breaking tip load F_break (ArmStrength.capacity: the load at which the weakest section reaches the
## material's strength, materials.json) at   v_break = F_break / sqrt(k m).
## A drop is the same thing from the speed at contact: h = v^2 / (2 g), g = 9.80665 m/s^2 (standard gravity, exactly,
## https://en.wikipedia.org/wiki/Standard_gravity, opened 2026-12-18), free fall with no air drag.
## The textbook method (Gere and Goodno, Mechanics of Materials, "Impact loading"; Roark's Formulas for Stress and Strain) is NAMED here,
## not opened: the formula above is energy conservation plus the cited spring energy, and uses no other constant.
##
## ## What mass is struck: a BRACKET, not a point
##
## What the arm decelerates is not known without a crash model, and none is invented here. Two masses bound it:
##   - the WHOLE aircraft on this one arm (all the kinetic energy goes through this arm: the largest load it can see, so the
##     LOWEST break speed). This is the headline, the conservative end;
##   - the TIP MASS only (motor + prop), the smallest mass that can load the arm: the highest break speed.
## The truth lies between. Assumptions, all stated: elastic linear arm to failure; rigid ground and rigid centre body; a tip impact
## along the arm's weak axis (the plate's thin direction, the one k_tip is computed for); the arm's own mass and damping neglected
## (both lower the load, so the bracket stays on the conservative side); gravity's work during the deflection neglected.
## Tier: CHARACTERISTIC. The strength it divides is a characteristic figure for carbon (materials.json strength_tier), tensile and not
## flexural, and the load case is an assumption. It ranks and brackets; it does not put an error bar on a crash.
##
## ## Failure order (C1) and what is NOT computed
##
## Compared by the TIP load at which each part reaches its limit, only for parts whose strength is a sourced material figure:
##   - arm root: ArmStrength.capacity (bending, sigma_u b t^2 / 6(L - s) at the weakest station);
##   - motor mount: the plate bearing at the motor screws, F = sigma_u * d * t * n (the screws' own diameter d and count n from the
##     frame document, the plate's thickness t), comparing bearing stress with the material's quoted TENSILE strength because no
##     bearing strength is sourced (ArmBeam.strength_report does the same). The screws are taken to share the load equally.
##   - plate around the arm-to-body bolts: NOT COMPUTED, the catalogue and the generated documents carry no arm-to-body bolt holes;
##   - standoffs: NOT COMPUTED, the aluminium's strength is sourced (materials.json) but how an arm impact loads them depends on
##     the clamp geometry, which is not modelled.
##
## ## Replaceable arms (C2)
##
## Unibody vs separate arm is read from the layout: an arm plate that overlaps a centre plate on ONE layer (same height, thickness
## and material: PlateLayers) is cut from the same piece as it, so a broken arm is a broken frame; an arm on its own layer, or a
## tube clamped into a joint, is its own part and is replaceable. A moulded frame is one piece. Whether a vendor sells a spare is not
## known from frame data and is not claimed: "replaceable" here means the arm is a separate part.

## Standard gravity, exactly, m/s^2 (CGPM 1901 conventional value; see the page cited above).
const STANDARD_GRAVITY := 9.80665

const TIER := "characteristic (strength is a characteristic figure; the load case is an assumed bracket)"

const NOT_COMPUTED_ARM_BOLTS := "not computed: the frame data holds no arm-to-body bolt holes"
const NOT_COMPUTED_STANDOFFS := "not computed: how an arm impact loads the standoffs depends on the clamp geometry, which is not modelled"


## `{known, v_break_whole_ms, v_break_tip_ms, drop_whole_m, drop_tip_m, f_break_n, k_tip_n_per_m, mass_whole_kg, mass_tip_kg, tier, reason}`.
## `known` false (with `reason`) when the arm's breaking load, stiffness or a mass is not available: never a zero that reads as "weak".
static func bracket(f_break_n: float, k_tip_n_per_m: float, mass_whole_kg: float, mass_tip_kg: float) -> Dictionary:
	var out := {
		"known": false, "reason": "", "tier": TIER,
		"f_break_n": f_break_n, "k_tip_n_per_m": k_tip_n_per_m,
		"mass_whole_kg": mass_whole_kg, "mass_tip_kg": mass_tip_kg,
		"v_break_whole_ms": 0.0, "v_break_tip_ms": 0.0, "drop_whole_m": 0.0, "drop_tip_m": 0.0,
	}
	if f_break_n <= 0.0:
		out["reason"] = "the arm's material states no strength"
		return out
	if k_tip_n_per_m <= 0.0:
		out["reason"] = "the arm's stiffness could not be computed"
		return out
	if mass_whole_kg <= 0.0 or mass_tip_kg <= 0.0:
		out["reason"] = "the aircraft's mass is not known"
		return out
	var v_whole := f_break_n / sqrt(k_tip_n_per_m * mass_whole_kg)
	var v_tip := f_break_n / sqrt(k_tip_n_per_m * mass_tip_kg)
	out["known"] = true
	out["v_break_whole_ms"] = v_whole
	out["v_break_tip_ms"] = v_tip
	out["drop_whole_m"] = v_whole * v_whole / (2.0 * STANDARD_GRAVITY)
	out["drop_tip_m"] = v_tip * v_tip / (2.0 * STANDARD_GRAVITY)
	return out


## The sentence a builder reads: the conservative figure first, the bracket after it.
static func phrase(result: Dictionary) -> String:
	if not bool(result.get("known", false)):
		return "not computed: %s" % str(result.get("reason", ""))
	return "about %.1f m/s (%.0f cm drop) with the whole aircraft on one arm; up to %.1f m/s (%.0f cm) if only the motor and prop load it" % [
		float(result["v_break_whole_ms"]), float(result["drop_whole_m"]) * 100.0,
		float(result["v_break_tip_ms"]), float(result["drop_tip_m"]) * 100.0]


## Whole-answer for a drawn arm document and the aircraft that hangs on it.
## `{...bracket, order: Array, breaks_first: String, replaceable: Dictionary}`.
static func for_document(document: AirframeDocument, materials: FrameMaterials, mass_whole_kg: float, mass_tip_kg: float) -> Dictionary:
	var beam := ArmStrength.beam_of(document, materials)
	var capacity := ArmStrength.capacity(beam, materials)
	var out: Dictionary
	if beam == null or not beam.is_valid():
		out = bracket(0.0, 0.0, mass_whole_kg, mass_tip_kg)
		out["reason"] = "this frame has no plate arm to analyse"
	elif not bool(capacity["known"]):
		out = bracket(0.0, beam.k_tip_n_per_m(), mass_whole_kg, mass_tip_kg)
	else:
		out = bracket(float(capacity["break_load_n"]), beam.k_tip_n_per_m(), mass_whole_kg, mass_tip_kg)
	out["order"] = failure_order(document, beam, capacity, materials)
	out["breaks_first"] = breaks_first_text(out["order"])
	out["replaceable"] = replaceability(document)
	return out


## For a build: the document of its catalogue frame, with the arm width PUBLISHED or the whole thing "not computed" (as FrameMode does:
## a figure from a generated width would be a new guess). Masses from the build.
static func for_build(build: Build) -> Dictionary:
	var document := AirframeDocument.from_catalog_frame(build.frame)
	var whole := build.mass_properties.total_mass_kg if build.mass_properties != null else 0.0
	var tip := VibrationModel.tip_mass_kg_for(build)
	var result := for_document(document, ArmStrength.shared_materials(), whole, tip)
	for plate in document.plates:
		if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM and bool(plate.get(AirframeDocument.PLATE_WIDTH_ASSUMED, false)):
			result["known"] = false
			result["reason"] = "this frame's arm width is not published (a generated width would be a guess)"
			break
	return result


# ---------------------------------------------------------------------------
# Failure order
# ---------------------------------------------------------------------------

## Parts in order of the tip load that brings them to their limit, weakest first, then the parts that are not computed.
## `{part, computed, tip_load_n, note}`.
static func failure_order(document: AirframeDocument, beam: ArmBeam, capacity: Dictionary, materials: FrameMaterials) -> Array:
	var computed: Array = []
	if beam != null and bool(capacity.get("known", false)):
		computed.append({"part": "arm root", "computed": true, "tip_load_n": float(capacity["break_load_n"]),
			"note": "bending at the weakest section, material strength from materials.json"})
		var mount := _motor_mount_load(document, beam, materials)
		if mount > 0.0:
			computed.append({"part": "motor mount (plate at the motor screws)", "computed": true, "tip_load_n": mount,
				"note": "bearing at the screws against the plate's tensile strength (no bearing strength is sourced)"})
	computed.sort_custom(func(a, b): return float(a["tip_load_n"]) < float(b["tip_load_n"]))
	var out: Array = computed.duplicate()
	if beam == null or not bool(capacity.get("known", false)):
		out.append({"part": "arm root", "computed": false, "tip_load_n": 0.0, "note": "not computed: no arm or no sourced strength"})
		out.append({"part": "motor mount (plate at the motor screws)", "computed": false, "tip_load_n": 0.0, "note": "not computed: no arm or no sourced strength"})
	elif _motor_mount_load(document, beam, materials) <= 0.0:
		out.append({"part": "motor mount (plate at the motor screws)", "computed": false, "tip_load_n": 0.0,
			"note": "not computed: the frame document has no motor screws at the arm tip"})
	out.append({"part": "plate around the arm bolts", "computed": false, "tip_load_n": 0.0, "note": NOT_COMPUTED_ARM_BOLTS})
	out.append({"part": "standoffs", "computed": false, "tip_load_n": 0.0, "note": NOT_COMPUTED_STANDOFFS})
	return out


## Tip load, N, at which the arm plate's bearing at the motor screws reaches the plate's strength: sigma * d * t * n. 0 when the
## document has no screws at the arm tip.
static func _motor_mount_load(document: AirframeDocument, beam: ArmBeam, materials: FrameMaterials) -> float:
	var strength_pa := materials.strength_mpa(beam.material_id) * 1.0e6
	if strength_pa <= 0.0:
		return 0.0
	for plate in document.plates:
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM or not plate.has("tip_point"):
			continue
		var tip := AirframeDocument.point_of(plate["tip_point"])
		var count := 0
		var diameter_mm := 0.0
		for item in document.hardware:
			if str(item.get("kind", "")) != "screw" or not item.has("position_mm"):
				continue
			var at := AirframeDocument.point_of(item["position_mm"])
			if at.distance_to(tip) < 1.0:
				count += 1
				diameter_mm = float(item.get("thread_d_mm", 0.0))
		if count == 0 or diameter_mm <= 0.0:
			return 0.0
		return strength_pa * diameter_mm / 1000.0 * AirframeDocument.plate_thickness_mm(plate) / 1000.0 * float(count)
	return 0.0


## "arm root" / "motor mount (...)": the first COMPUTED part, or "not computed".
static func breaks_first_text(order: Array) -> String:
	for entry in order:
		if bool(entry["computed"]):
			return str(entry["part"])
	return "not computed"


# ---------------------------------------------------------------------------
# Replaceable arms
# ---------------------------------------------------------------------------

## `{known, unibody, replaceable, why}`. See the header.
static func replaceability(document: AirframeDocument) -> Dictionary:
	var out := {"known": false, "unibody": false, "replaceable": false, "why": "this frame has no arm plate to classify"}
	if document == null:
		return out
	var arm_index := -1
	for i in document.plates.size():
		if str((document.plates[i] as Dictionary).get("role", "")) == AirframeDocument.ROLE_ARM:
			arm_index = i
			break
	if arm_index < 0:
		return out
	for group in PlateLayers.flat_groups(document, true):
		if (group as Array).has(arm_index):
			# Other ARMS in the group do not count: arms all reach the centre and overlap each other in the drawing, and each is still
			# its own plate record. A centre plate (any non-arm role) on the arm's layer means one cut piece.
			var shared := false
			for member in group:
				if str((document.plates[int(member)] as Dictionary).get("role", "")) != AirframeDocument.ROLE_ARM:
					shared = true
			out["known"] = true
			out["unibody"] = shared
			out["replaceable"] = not shared
			out["why"] = "the arm is cut from the same piece as the centre plate" if shared \
				else "the arm is its own plate on its own layer"
			return out
	return out


static func replaceable_text(info: Dictionary) -> String:
	if not bool(info.get("known", false)):
		return "not known: %s" % str(info.get("why", ""))
	return "%s (%s)" % ["yes" if bool(info["replaceable"]) else "no", str(info["why"])]


## Tube-arm and moulded frames, which have no plate document: from the frame record.
static func replaceability_of_frame(frame: Dictionary) -> Dictionary:
	var specs: Dictionary = frame.get("specs", {})
	if str(specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED:
		return {"known": true, "unibody": true, "replaceable": false, "why": "a one-piece moulded frame"}
	if TubeBeam.applies(frame):
		return {"known": true, "unibody": false, "replaceable": true, "why": "separate tube arms held in joints"}
	return replaceability(AirframeDocument.from_catalog_frame(frame))
