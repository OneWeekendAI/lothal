class_name TubeBeam
extends RefCounted
## Bending and strength of a TUBE arm (tube-arm spec sections 5 and 6): the arm of an ArmSection model with ArmJoint joints,
## as a cantilever from the hub with the motor at the tip. The plate arm keeps ArmBeam untouched; nothing here runs for it.
##
## TIP FLEXIBILITY (m per N) = beam integral + sum of joint terms
##     delta/F = (1/E) * integral_0^L (L - s)^2 / I(s) ds   +   sum_j  c_j * (L - x_j)^2
## The first term is the textbook cantilever integral over the section (exact for a uniform tube: L^3/(3 E I)). The second is
## each joint's rotation: a moment M = F (L - x) at the joint turns it by c * M (c in rad per N.m) and that rotation swings the
## tip by (L - x) more. A root joint is x = 0 so it costs c * L^2. Drop the square and a joint near the tip would cost as much
## as one at the root, which is not what a lever does (tests/test_tube_beam.gd holds this).
##
## FIRST MODE by the same Rayleigh method ArmBeam uses: f = 1/(2 pi) sqrt(k / m_eff), m_eff = m_tip + 33/140 m_arm + sum over
## MID joints of m_j * phi(x_j)^2, phi(x) = (3 L x^2 - x^3) / (2 L^3) the static tip-loaded shape (1 at the tip, 0 at the root,
## so a root joint adds nothing and a joint near the tip adds almost its whole mass).
##
## UNKNOWN COMPLIANCE: if the root joint, or any mid joint, has no compliance typed, the model does not know how the arm is
## held, so it multiplies k by ArmBeam.ROOT_FIXITY_BOLTED, today's bolted-root guess, and the answer is CHARACTERISTIC. Typed
## compliance on every joint (and a declared root joint) removes the guess, and the tier becomes "yours": a number the builder
## typed, never better than that. THE OUTPUT TIER IS THE WEAKEST INPUT TIER (TIER_ORDER).

const TIER_ORDER := ["published", "derived", "estimated", "yours", "characteristic"]
const STATIONS_PER_SEGMENT := 120
## Rayleigh effective-mass fraction of a cantilever's own mass (same constant as ArmBeam, 33/140).
const RAYLEIGH_MASS_FRACTION := 33.0 / 140.0


static func weakest(tiers: Array) -> String:
	var worst := 0
	for t in tiers:
		var i: int = TIER_ORDER.find(String(t))
		worst = maxi(worst, i if i >= 0 else TIER_ORDER.size() - 1)
	return TIER_ORDER[worst]


## True when a frame record carries a tube arm model that can be evaluated (the plate path never gets here).
static func applies(frame: Dictionary) -> bool:
	var model: Variant = frame.get("arm_model", {})
	if not (model is Dictionary) or not ArmSection.is_set(model) or not ArmSection.problems(model).is_empty():
		return false
	if not ArmJoint.problems(model).is_empty():
		return false
	return bool(ArmSection.resolve_material(model, FrameMaterials.load_default())["ok"])


static func _segment_section(seg: Dictionary, u: float) -> Dictionary:
	if seg.has("section_end"):
		return ArmSection.lerp_section(seg["section"], seg["section_end"], u)
	return seg["section"]


## integral_0^L (L - s)^2 / I(s) ds in 1/m^3, Simpson per segment so no panel straddles a step or a kink.
static func compliance_integral(model: Dictionary) -> float:
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var total := 0.0
	var start_m := 0.0
	for seg in ArmSection.segments_of(model):
		var len_m := float(seg["length_mm"]) * 1.0e-3
		var n := STATIONS_PER_SEGMENT
		var h := len_m / float(n)
		var acc := 0.0
		for i in range(n + 1):
			var u := float(i) / float(n)
			var s := start_m + u * len_m
			var inertia := ArmSection.second_moment_m4(_segment_section(seg, u))
			var f := (length_m - s) * (length_m - s) / inertia
			var w := 1.0 if (i == 0 or i == n) else (4.0 if i % 2 == 1 else 2.0)
			acc += w * f
		total += acc * h / 3.0
		start_m += len_m
	return total


## integral_0^L (L - s) / I(s) ds in 1/m^2: the tip's movement per N.m of a moment that is constant along the arm, times E. Same
## stations as `compliance_integral` with the lever to the first power (a moment, not a force at the tip).
static func moment_compliance_integral(model: Dictionary) -> float:
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var total := 0.0
	var start_m := 0.0
	for seg in ArmSection.segments_of(model):
		var len_m := float(seg["length_mm"]) * 1.0e-3
		var n := STATIONS_PER_SEGMENT
		var h := len_m / float(n)
		var acc := 0.0
		for i in range(n + 1):
			var u := float(i) / float(n)
			var s := start_m + u * len_m
			var f := (length_m - s) / ArmSection.second_moment_m4(_segment_section(seg, u))
			acc += (1.0 if (i == 0 or i == n) else (4.0 if i % 2 == 1 else 2.0)) * f
		total += acc * h / 3.0
		start_m += len_m
	return total


## Sum of c_j (L - x_j)^2 over joints that have a compliance, m per N. Joints without one add nothing here (their flexibility
## is unknown, which `analyse` reports and answers with the fixity guess).
static func joint_flexibility_m_per_n(model: Dictionary) -> float:
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var sum := 0.0
	for j in ArmJoint.joints_of(model):
		if ArmJoint.has_compliance(j):
			var lever := length_m - float(j["station_mm"]) * 1.0e-3
			sum += float(j["compliance"]) * lever * lever
	return sum


static func _shape(x_m: float, length_m: float) -> float:
	return (3.0 * length_m * x_m * x_m - x_m * x_m * x_m) / (2.0 * length_m * length_m * length_m)


## Everything about the arm's first bending mode, with tiers. `tip_mass_kg` is motor + prop + mount at the tip.
static func analyse(model: Dictionary, materials: FrameMaterials, tip_mass_kg: float) -> Dictionary:
	var mat := ArmSection.resolve_material(model, materials)
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var e_pa := float(mat["youngs_modulus_gpa"]) * 1.0e9
	var beam_term := compliance_integral(model) / e_pa
	var joint_term := joint_flexibility_m_per_n(model)
	var unknown: Array = []
	var root := ArmJoint.root_of(model)
	if root.is_empty() or not ArmJoint.has_compliance(root):
		unknown.append("root joint")
	for j in ArmJoint.joints_of(model):
		if float(j["station_mm"]) > 0.0 and not ArmJoint.has_compliance(j):
			unknown.append("joint at %.0f mm" % float(j["station_mm"]))
	var guessed := not unknown.is_empty()
	var k := 1.0 / (beam_term + joint_term)
	if guessed:
		k *= ArmBeam.ROOT_FIXITY_BOLTED
	var arm_kg := ArmSection.mass_kg(model, float(mat["density_kg_m3"]))
	var joint_lump_kg := 0.0
	for j in ArmJoint.joints_of(model):
		var phi := _shape(float(j["station_mm"]) * 1.0e-3, length_m)
		joint_lump_kg += float(j.get("mass_g", 0.0)) * 1.0e-3 * phi * phi
	var m_eff := tip_mass_kg + RAYLEIGH_MASS_FRACTION * arm_kg + joint_lump_kg
	var tiers: Array = [String(mat["provenance"]), "characteristic" if guessed else "yours" if not ArmJoint.joints_of(model).is_empty() else "derived"]
	return {
		"resonance_hz": sqrt(k / m_eff) / TAU if m_eff > 0.0 and k > 0.0 else 0.0,
		"k_tip_n_per_m": k, "beam_flexibility_m_per_n": beam_term, "joint_flexibility_m_per_n": joint_term,
		"effective_mass_kg": m_eff, "arm_mass_kg": arm_kg, "joint_lump_kg": joint_lump_kg,
		"root_fixity_guess": guessed, "unknown_compliance": unknown,
		"tier": weakest(tiers),
		"material": String(mat["name"]), "material_tier": String(mat["provenance"]),
	}


## Half the section's depth in the bending direction, m (the distance c in sigma = M c / I).
static func _c_m(sec: Dictionary) -> float:
	match String(sec.get("kind", "")):
		ArmSection.KIND_ROUND: return float(sec["od_mm"]) * 0.5e-3
		ArmSection.KIND_RECT: return float(sec["height_mm"]) * 0.5e-3
		ArmSection.KIND_PLATE: return float(sec["thickness_mm"]) * 0.5e-3
	return 0.0


## Pa. The bending stress at `x_m` along the tube from its root under a tip load `force_n` (and a constant moment): M c / I with
## M = F (L - x) + M0 and the section found at x. `strength` takes its rows from this, and so does the strength map, which
## samples it between the rows too: one formula.
static func stress_pa_at(model: Dictionary, x_m: float, force_n: float, extra_moment_nm: float = 0.0) -> float:
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var moment := force_n * (length_m - x_m) + extra_moment_nm
	var sec := ArmSection.section_at(model, x_m)
	return moment * _c_m(sec) / ArmSection.second_moment_m4(sec)


## Strength at the root and at each joint under a tip load `force_n`: sigma = M c / I with M = F (L - x). Each row has the
## stress, the safety factor against the material's strength (0 = no strength known: not answerable) with the material's
## tier, and for a joint with a rated moment the factor rated / M; without one, "not checked" (never "fine").
## Tensile strength stands in for flexural: no source gives a tube's flexural strength (tube-materials-sources.md).
## `extra_moment_nm` is a moment that is the same all along the arm (a motor's torque bending it sideways): it adds to F (L - x) at
## every station. Default 0: every caller before it is unchanged.
static func strength(model: Dictionary, materials: FrameMaterials, force_n: float, extra_moment_nm: float = 0.0) -> Array:
	var mat := ArmSection.resolve_material(model, materials)
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var strength_pa := float(mat["strength_mpa"]) * 1.0e6
	var rows: Array = []
	# A model the hub has already been taken off (ArmSection.free_model) measures from where the hub lets go: a joint is still
	# named by its place along the tube as built, so the hinge at 175 mm stays "at 175 mm" while its station in the free part is 43.
	var cut_mm := float(model.get(ArmSection.FREE_CUT_KEY, 0.0))
	var stations: Array = [{"where": "root", "station_mm": 0.0, "joint": ArmJoint.root_of(model)}]
	for j in ArmJoint.joints_of(model):
		if float(j["station_mm"]) > 0.0:
			stations.append({"where": "%s at %.0f mm" % [String(j["kind"]), float(j["station_mm"]) + cut_mm], "station_mm": float(j["station_mm"]), "joint": j})
	for st in stations:
		var x_m := float(st["station_mm"]) * 1.0e-3
		var moment := force_n * (length_m - x_m) + extra_moment_nm
		var sigma := stress_pa_at(model, x_m, force_n, extra_moment_nm)
		var joint: Dictionary = st["joint"]
		var row := {"where": st["where"], "station_mm": st["station_mm"], "moment_nm": moment, "stress_mpa": sigma * 1.0e-6,
			"safety_factor": strength_pa / sigma if strength_pa > 0.0 and sigma > 0.0 else 0.0,
			"tube_station_mm": float(st["station_mm"]) + cut_mm, "strength_known": strength_pa > 0.0, "tier": String(mat["provenance"]),
			"rated_moment_nm": 0.0, "rated_factor": 0.0, "rated": "not checked"}
		if not joint.is_empty() and float(joint.get("rated_moment_nm", 0.0)) > 0.0 and moment > 0.0:
			row["rated_moment_nm"] = float(joint["rated_moment_nm"])
			row["rated_factor"] = float(joint["rated_moment_nm"]) / moment
			row["rated"] = "checked"
		rows.append(row)
	return rows
