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
##   - the arm (at its weakest section, worded by ArmStrength.where_text): ArmStrength.capacity (bending, sigma_u b t^2 / 6(L - s) at the weakest station);
##   - motor mount (plate at the motor screws): NOT COMPUTED. Bearing at the screws needs a BEARING strength for the plate, and none is
##     sourced (materials.json holds tensile figures only). Using the tensile strength in its place gave a number (36 000 N for the
##     reference) that read as a result and was not one, so it was removed and no figure for the mount is shown;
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

const MOTOR_MOUNT := "motor mount (plate at the motor screws)"
const NOT_COMPUTED_MOUNT := "not computed: no bearing strength is sourced for the plate (only tensile figures are), so no load is quoted"
const NOT_COMPUTED_ARM_BOLTS := "not computed: a crash on the arm is not worked through the arm bolts (their checks under a push are on the Tests tab)"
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
##
## `arms` is `ArmStrength.arm_set` of the document, when the caller has it. The BREAKING LOAD is the lowest-load arm's (the beam),
## but the crash SPEED is the lowest over EVERY arm: a softer arm stores more energy before it reaches its load, so the arm that
## breaks under the lowest load is not always the one that breaks at the lowest speed. `speed_arm` names that arm only when it is
## alone in being lowest ("" when arms tie, as all four of an unedited frame do, or when several do).
static func for_document(document: AirframeDocument, materials: FrameMaterials, mass_whole_kg: float, mass_tip_kg: float,
		beam_override: ArmBeam = null, arms: Dictionary = {}) -> Dictionary:
	var beam := beam_override if beam_override != null else ArmStrength.beam_of(document, materials)
	var capacity := ArmStrength.capacity(beam, materials)
	var out: Dictionary
	if beam == null or not beam.is_valid():
		out = bracket(0.0, 0.0, mass_whole_kg, mass_tip_kg)
		out["reason"] = "this frame has no plate arm to analyse"
	elif not bool(capacity["known"]):
		out = bracket(0.0, beam.k_tip_n_per_m(), mass_whole_kg, mass_tip_kg)
	else:
		out = bracket(float(capacity["break_load_n"]), beam.k_tip_n_per_m(), mass_whole_kg, mass_tip_kg)
	out["speed_arm"] = ""
	if bool(out["known"]) and (beam_override == null or not arms.is_empty()):
		_lowest_speed_over_arms(out, arms if not arms.is_empty() else ArmStrength.arm_set(document, materials), materials,
			mass_whole_kg, mass_tip_kg)
	out["order"] = failure_order(document, beam, capacity, materials)
	out["breaks_first"] = breaks_first_text(out["order"])
	out["replaceable"] = replaceability(document)
	return out


## Replaces the speeds in `out` (a known single-beam answer) by the lowest over every measured arm, and names that arm when alone.
static func _lowest_speed_over_arms(out: Dictionary, arms: Dictionary, materials: FrameMaterials, mass_whole_kg: float, mass_tip_kg: float) -> void:
	var rows: Array = []   # {name, one} per measured arm with a known answer
	for a in arms.get("arms", []):
		var beam: ArmBeam = a["beam"]
		var one := bracket(float(ArmStrength.capacity(beam, materials).get("break_load_n", 0.0)), beam.k_tip_n_per_m(), mass_whole_kg, mass_tip_kg)
		if bool(one["known"]):
			rows.append({"name": str(a["name"]), "one": one})
	if rows.is_empty():
		return
	# The FIRST arm unless another is lower beyond the alike band, so a frame of four alike arms keeps the figure it had.
	var best: Dictionary = rows[0]["one"]
	var v_tip_low := INF
	for r in rows:
		var one: Dictionary = r["one"]
		v_tip_low = minf(v_tip_low, float(one["v_break_tip_ms"]))
		if float(one["v_break_whole_ms"]) < float(best["v_break_whole_ms"]) * (1.0 - ArmStrength.ALIKE_FRACTION):
			best = one
	out["v_break_whole_ms"] = best["v_break_whole_ms"]
	out["drop_whole_m"] = best["drop_whole_m"]
	if v_tip_low < float(out["v_break_tip_ms"]) * (1.0 - ArmStrength.ALIKE_FRACTION):
		out["v_break_tip_ms"] = v_tip_low
	out["drop_tip_m"] = pow(float(out["v_break_tip_ms"]), 2.0) / (2.0 * STANDARD_GRAVITY)
	# Named only when ONE arm is alone in being lowest: nothing when they all tie, and nothing when several do (a name for three of
	# four arms would say little and hide that the figure is the same on each).
	var lowest := float(best["v_break_whole_ms"])
	var names: Array = []
	for r in rows:
		if float((r["one"] as Dictionary)["v_break_whole_ms"]) <= lowest * (1.0 + ArmStrength.ALIKE_FRACTION):
			names.append(str(r["name"]))
	if names.size() == 1 and rows.size() > 1:
		out["speed_arm"] = names[0]


## For a build: the document of its catalogue frame, with the arm width PUBLISHED or the whole thing "not computed" (as FrameMode does:
## a figure from a generated width would be a new guess). Masses from the build.
static func for_build(build: Build) -> Dictionary:
	var document := FittedFrame.arm_document(build.frame)
	var whole := build.mass_properties.total_mass_kg if build.mass_properties != null else 0.0
	var tip := VibrationModel.tip_mass_kg_for(build)
	# An edited frame carries the beam of the drawing it was edited into; the document only supplies the parts that break after the arm.
	var carried: Dictionary = (build.frame.get("specs", {}) as Dictionary).get("arm_profile", {})
	var result := for_document(document, ArmStrength.shared_materials(), whole, tip,
		ArmStrength.beam_from_profile(carried, ArmStrength.shared_materials()))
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
static func failure_order(_document: AirframeDocument, beam: ArmBeam, capacity: Dictionary, _materials: FrameMaterials) -> Array:
	var computed: Array = []
	if beam != null and bool(capacity.get("known", false)):
		# Where, in the words the push block uses for the same place: the weakest section is not always the root (a slot or hole is
		# weaker), and "arm root" next to "4 mm beyond the grip, where a slot or hole is cut" was two answers to one question.
		var where := ArmStrength.where_text(float(capacity["weakest_s_m"]) * 1000.0, bool(capacity["weakest_in_cut"]))
		computed.append({"part": "the arm, %s" % where, "computed": true, "tip_load_n": float(capacity["break_load_n"]),
			"note": "bending at the weakest section, material strength from materials.json"})
	computed.sort_custom(func(a, b): return float(a["tip_load_n"]) < float(b["tip_load_n"]))
	var out: Array = computed.duplicate()
	if beam == null or not bool(capacity.get("known", false)):
		out.append({"part": "the arm", "computed": false, "tip_load_n": 0.0, "note": "not computed: no arm or no sourced strength"})
	out.append({"part": MOTOR_MOUNT, "computed": false, "tip_load_n": 0.0, "note": NOT_COMPUTED_MOUNT})
	out.append({"part": "plate around the arm bolts", "computed": false, "tip_load_n": 0.0, "note": NOT_COMPUTED_ARM_BOLTS})
	out.append({"part": "standoffs", "computed": false, "tip_load_n": 0.0, "note": NOT_COMPUTED_STANDOFFS})
	return out


## "the arm, 4 mm beyond the grip, where a slot or hole is cut" / "motor mount (...)": the first COMPUTED part, or "not computed".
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
