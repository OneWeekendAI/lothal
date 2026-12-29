class_name FrameMode
extends RefCounted
## The frame's first arm-bending mode, COMPUTED for a build from its real arm section (ArmBeam) and
## checked against what drives it (frame-100 batch A).
##
## It replaces the use of VibrationModel.REFERENCE_RESONANCE_HZ (180 Hz, a guess with no source) in
## `VibrationModel.for_build`. A frame either yields a computed mode or says WHY it cannot — there
## is no third answer and in particular no silent fall-back to 180.
##
## ## What counts as an input
##
## Only figures the catalog PUBLISHES: `arm_mm`, `arm_thickness_mm`, `arm_width_mm` (frames.json
## specs, A2b), the material's Young's modulus and density (materials.json, with its own tier), the
## motor and prop masses. Arm width is published for one frame in the catalog; for every other plate
## frame it is the preset generator's assumption, and a frequency computed from an assumption would
## be a new guess in a better coat. So those frames are "not computed", and the Airframe designer —
## where the width is drawn, not assumed — still shows its own measured figure on the Arms page.
##
## ## What the number is
##
## The arm is taken as UNIFORM at its published root width. The taper (tip width) is not published,
## so it is not invented; a uniform arm is at least as stiff as the tapered one, so the figure is an
## UPPER bound on the real mode for that width. The root is assumed an ideal clamp (ArmBeam.ROOT_FIXITY_BOLTED = 1.0, the
## textbook boundary condition, an assumption shown in the UI), as in every other ArmBeam figure. Tier: engineering-grade
## shape, characteristic scale.

## The reasons a mode is not computed, as the builder reads them.
const WHY_MOULDED := "this frame is moulded, not a plate assembly, so there is no plate arm to compute"
const WHY_NO_THICKNESS := "its arm thickness is not published"
const WHY_NO_WIDTH := "its arm width is not published"
const WHY_NO_ARM := "its arm length is not known"
const WHY_NO_TIP_MASS := "the motor and prop masses are not known"
const WHY_BAD_BEAM := "its arm section or material could not be read"
const WHY_TUBE := "its tube arm section could not be analysed"


## `{computed, hz, reason, tier, k_tip_n_per_m, break_load_n, root_fixity_is_a_guess, ...}` for one
## catalog frame. `arm_m` is the arm length that FLIES (an edited frame's, not the catalog's), and
## `tip_mass_kg` is motor + prop (+ pad) at the tip.
static func for_frame(frame: Dictionary, arm_m: float, tip_mass_kg: float) -> Dictionary:
	var out := {
		"computed": false, "hz": 0.0, "reason": "", "tier": "",
		"k_tip_n_per_m": 0.0, "break_load_n": 0.0, "arm_mass_kg": 0.0,
		"second_moment_m4": 0.0, "youngs_modulus_pa": 0.0, "strength_mpa": 0.0,
		"root_fixity_is_a_guess": true, "free_length_m": 0.0, "clamp_assumed": false,
		"weakest_arm": "", "modal_arm": "",
	}
	var specs: Dictionary = frame.get("specs", {})
	if str(specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED:
		out["reason"] = WHY_MOULDED
		return out
	# A frame that ships a drawing (or carries an edited one) is measured off that drawing, whose arm has its own thickness and
	# width at every section; the published `arm_thickness_mm` / `arm_width_mm` are the generated plate's inputs and only that
	# path needs them. So the sim and the Arms tab, which read the same drawn arm, give one answer instead of a number and a refusal.
	var drawn_arm: bool = specs.has("arm_profile") or FittedFrame.has_drawing(frame)
	if not drawn_arm:
		if not specs.has("arm_thickness_mm"):
			out["reason"] = WHY_NO_THICKNESS
			return out
		if not specs.has("arm_width_mm"):
			out["reason"] = WHY_NO_WIDTH
			return out
	if arm_m <= 0.0:
		out["reason"] = WHY_NO_ARM
		return out
	if tip_mass_kg <= 0.0:
		out["reason"] = WHY_NO_TIP_MASS
		return out
	# THE BEAM IS THE FREE PART of the frame's own drawing: from where the centre plate holds the arm to the motor, with the width
	# the drawing's slots and holes leave (`ArmClamp`, `ArmProfile.measure_net_flat`). An edit carries the beam of the drawing it
	# came from; an unedited frame that ships a drawing reads that drawing; one that does not has only its published section,
	# taken uniform from the generated plate's grip, and says so.
	var materials := ArmStrength.shared_materials()
	var profile: Dictionary = {}
	profile = FittedFrame.carried_profile(specs)
	if not profile.is_empty():
		pass
	elif FittedFrame.has_drawing(frame):
		profile = FittedFrame.arm_profile(frame)
	var beam: ArmBeam = null
	var modal_beam: ArmBeam = null
	var clamp_assumed := false
	var from_drawing := false
	if not profile.is_empty():
		beam = ArmStrength.beam_from_profile(profile, materials, tip_mass_kg)
		clamp_assumed = bool(profile.get("assumed", false))
		from_drawing = true
		if beam == null:
			out["reason"] = WHY_BAD_BEAM
			return out
		out["free_length_m"] = beam.length_m
		# A drawing whose arms are not all alike carries each other shape too: the first mode is the lowest of them all, the
		# breaking load and stiffness are the weakest arm's (the profile's own).
		modal_beam = beam
		out["modal_arm"] = str(profile.get("name", ""))
		out["weakest_arm"] = str(profile.get("name", ""))
		for other in profile.get("others", []):
			var other_beam := ArmStrength.beam_from_profile(other, materials, tip_mass_kg)
			if other_beam != null and other_beam.resonance_hz() < modal_beam.resonance_hz() * (1.0 - 1.0e-9):
				modal_beam = other_beam
				out["modal_arm"] = str(other.get("name", ""))
	else:
		var hold_from_centre_mm := 0.0
		if specs.has("arm_clamp_mm"):
			hold_from_centre_mm = float(specs["arm_clamp_mm"])
			clamp_assumed = bool(specs.get("arm_clamp_assumed", false))
		else:
			var fitted := FittedFrame.arm_hold(frame)
			if bool(fitted["ok"]):
				hold_from_centre_mm = float(fitted["from_centre_mm"])
				clamp_assumed = bool(fitted["assumed"])
		var free_m := free_length_m(arm_m, hold_from_centre_mm)
		if free_m <= 0.0:
			out["reason"] = ArmClamp.WHY_INSIDE_PLATE
			return out
		out["free_length_m"] = free_m
		var material_id := AirframeDocument.material_id_for_catalog(
			str((frame.get("catalog", {}) as Dictionary).get("material", "")))
		beam = ArmBeam.uniform(free_m, float(specs["arm_width_mm"]) / 1000.0,
			float(specs["arm_thickness_mm"]) / 1000.0, material_id, materials, tip_mass_kg)
		modal_beam = beam
	out["clamp_assumed"] = clamp_assumed
	if not beam.is_valid():
		out["reason"] = WHY_BAD_BEAM
		return out
	var hz := modal_beam.resonance_hz()
	if hz <= 0.0:
		out["reason"] = WHY_BAD_BEAM
		return out
	var capacity := ArmStrength.capacity(beam, materials)
	out["computed"] = true
	out["hz"] = hz
	out["tier"] = "engineering-grade shape, characteristic scale (root assumed an ideal clamp; taper not published, arm taken uniform)"
	if from_drawing:
		out["tier"] = "engineering-grade shape, characteristic scale (root assumed an ideal clamp; section from the frame's drawing, slots and holes taken out)"
	if clamp_assumed:
		out["tier"] = "estimate: %s; %s" % [ArmClamp.NOT_PUBLISHED, out["tier"]]
	out["k_tip_n_per_m"] = beam.k_tip_n_per_m()
	out["break_load_n"] = float(capacity["break_load_n"]) if bool(capacity["known"]) else 0.0
	out["arm_mass_kg"] = beam.arm_mass_kg()
	out["second_moment_m4"] = beam.second_moment_at(0.0)
	out["youngs_modulus_pa"] = beam.youngs_modulus_pa()
	out["strength_mpa"] = float(capacity["strength_mpa"])
	# The beam whose mode this is, for the vibration map's twist of the same arm (VibrationMap.arm_torsion).
	out["beam"] = modal_beam
	return out


## The free length, m: the arm's centre-to-motor length less the part inside the plate that holds it.
static func free_length_m(arm_m: float, hold_from_centre_mm: float) -> float:
	return arm_m - maxf(hold_from_centre_mm, 0.0) * 1.0e-3


## The line a row shows in place of a frequency when none was computed.
static func not_computed_text(reason: String) -> String:
	return "not computed: %s" % reason


## Gain of a first-order low-pass (PT1) of cutoff `cutoff_hz` at `hz`: 1/sqrt(1+(f/fc)^2). At the
## cutoff it is 1/sqrt(2), the half-power point, which is what makes "at or under the cutoff" a
## derived threshold and not a chosen one.
static func pt1_gain(hz: float, cutoff_hz: float) -> float:
	if cutoff_hz <= 0.0:
		return 0.0
	var r := hz / cutoff_hz
	return 1.0 / sqrt(1.0 + r * r)


## The overlap checks (A3), as plain-English warnings. Pure: every number is passed in.
##
##   hover_hz / max_hz   once-per-turn rotation at hover and at full throttle, in Hz
##   blades              blade count; blade passage is rotation x blades
##   filters             Array of {"name", "cutoff_hz"} for the gyro and D-term low-passes
##
## BANDS ARE EXACT, no margin: the mode is a peak whose width depends on a damping ratio that is
## itself a guess, so a margin would be a guessed number. Warns only; nothing is blocked or moved.
static func overlap_warnings(mode_hz: float, hover_hz: float, max_hz: float, blades: float,
		filters: Array) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if mode_hz <= 0.0:
		return out
	var bands := [
		{"what": "once-per-turn rotation", "lo": hover_hz, "hi": max_hz},
		{"what": "blade passage", "lo": hover_hz * blades, "hi": max_hz * blades},
	]
	var hits: Array[String] = []
	for band in bands:
		if float(band["lo"]) > 0.0 and mode_hz >= float(band["lo"]) and mode_hz <= float(band["hi"]):
			hits.append("%s (%.0f to %.0f Hz from hover to full throttle)" % [
				band["what"], float(band["lo"]), float(band["hi"])])
	if not hits.is_empty():
		out.append(BuildWarning.characteristic(&"frame_mode_in_motor_band",
			"The arms' first bending mode is about %.0f Hz, inside the range the motors drive: %s. Somewhere between hover and full throttle the props will shake the arms at their own ring, and the gyro will be noisiest there." % [
				mode_hz, " and ".join(hits)],
			{"resonance_hz": mode_hz, "hover_hz": hover_hz, "max_hz": max_hz, "blades": blades}))
	var passed: Array[String] = []
	for f in filters:
		var fc := float(f["cutoff_hz"])
		if fc > 0.0 and mode_hz <= fc:
			passed.append("%s (%.0f Hz, passes %.0f%% of it)" % [
				f["name"], fc, pt1_gain(mode_hz, fc) * 100.0])
	if not passed.is_empty():
		out.append(BuildWarning.characteristic(&"frame_mode_below_filter",
			"The arms' first bending mode (about %.0f Hz) is at or under the cutoff of %s. A low-pass lets everything below its cutoff through, so the filter will not remove arm ringing and the D term will amplify it." % [
				mode_hz, ", ".join(passed)],
			{"resonance_hz": mode_hz}))
	return out
