class_name ArmTwist
extends RefCounted
## Twisting along an arm (frame work item 3): a sideways force acting ABOVE the arm's centre line turns the arm about its own axis.
##
##     T = F x h        F the side force on the arm (N), h the height it acts above the arm's centre line (m)
##
## The torque is the same from the motor end back to the grip (a push `from_tip_mm` in from the end twists only the part inboard of it).
## Nothing else twists an arm here: a thrust, a landing or a weight on the arm's own centre line is straight up or down and has no
## lever; the motor's torque about the upright shaft bends the arm sideways (counted in the bending, not here).
##
## The shear stress in the section, T over the section's torsion constant:
##   a plate / solid rectangle of half-sides a >= b (maximum shear at the middle of the long side):
##       tau = 3 T / (8 a b^2) x [1 + 0.6095 (b/a) + 0.8865 (b/a)^2 - 1.8023 (b/a)^3 + 0.9100 (b/a)^4]
##       Roark's Formulas for Stress and Strain, Table 10.1, solid rectangle. The coefficients were NOT read from an opened copy of the
##       book (none could be opened): they were checked against the exact Saint-Venant series computed independently, which they match
##       within 0.2 % (12 x 3 mm: 6.575 MPa exact, 6.573 here, 6.389 for the earlier two-term form). The angle-of-twist constant of the
##       same table, K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)], is confirmed by Wikipedia's Torsion constant page; no angle is shown.
##   a round tube, outer radius r_o = OD / 2, J = pi/32 (OD^4 - id^4):          tau = T r_o / J, at the outer skin
##       the exact elastic torsion formula of a hollow circular shaft (any strength-of-materials text; Roark's Table 10.1 case 16). The thin-wall
##       form T / (2 pi r_mean^2 wall) reads 5 % low on the 30 x 1.5 mm X8 arm (2.98 MPa against 3.127 MPa at 5702 N.mm), so it is not used.
##   a rectangular tube, mean area A = (w - wall)(h - wall):                      tau = T / (2 A wall)
##       thin-walled closed section (Bredt shear flow), Roark's Formulas for Stress and Strain, Table 10.7 (thin-walled closed sections). No exact
##       closed form exists for a rectangular tube with real corners, so this is an average over a uniform wall and a corner can read higher.
## It is compared with the material's own SHEAR strength only when one is sourced (`FrameMaterials.shear_strength_mpa`); otherwise the
## stress is shown with "limit not sourced" and nothing is predicted: no pass, no fail.

const SRC_RECT := "Roark's Formulas for Stress and Strain, Table 10.1: torsion of a solid rectangle, tau = 3T / (8 a b^2) x [1 + 0.6095 (b/a) + 0.8865 (b/a)^2 - 1.8023 (b/a)^3 + 0.9100 (b/a)^4], a and b the half sides (a the longer)"
const SRC_TUBE_ROUND := "Torsion of a hollow circular shaft, exact elastic formula tau = T r_o / J, J = pi/32 (OD^4 - id^4), at the outer skin (Roark's Formulas for Stress and Strain, Table 10.1)"
const SRC_TUBE := "Roark's Formulas for Stress and Strain, Table 10.7: torsion of a thin-walled closed tube, tau = T / (2 A wall)"
const NO_LIMIT := "limit not sourced"
const NOT_PREDICTED := "not predicted"
const NO_LEVER := "No twisting: the push is straight up or down on the arm's centre line, which has no lever to turn the arm. Only a sideways force above the arm twists it."
const NO_HEIGHT := "not computed: the height of the prop above the arm is not known for this build"
const SAMPLES := 32


## Shear stress in Pa of a section under torque `t_nm`; -1 when the section cannot be measured.
static func tau_pa(sec: Dictionary, t_nm: float) -> float:
	match str(sec.get("kind", "")):
		ArmSection.KIND_PLATE:
			return rect_tau_pa(float(sec.get("width_mm", 0.0)) * 1.0e-3, float(sec.get("thickness_mm", 0.0)) * 1.0e-3, t_nm)
		ArmSection.KIND_ROUND:
			var wall := float(sec.get("wall_mm", 0.0)) * 1.0e-3
			var od := float(sec.get("od_mm", 0.0)) * 1.0e-3
			var id_m := od - 2.0 * wall
			if od <= 0.0 or wall <= 0.0 or id_m < 0.0:
				return -1.0
			var j := PI / 32.0 * (pow(od, 4.0) - pow(id_m, 4.0))
			return t_nm * od * 0.5 / j
		ArmSection.KIND_RECT:
			var wall2 := float(sec.get("wall_mm", 0.0)) * 1.0e-3
			var area := (float(sec.get("width_mm", 0.0)) * 1.0e-3 - wall2) * (float(sec.get("height_mm", 0.0)) * 1.0e-3 - wall2)
			return t_nm / (2.0 * area * wall2) if area > 0.0 and wall2 > 0.0 else -1.0
	return -1.0


## The solid-rectangle formula: `w_m` and `c_m` are the two sides, either way round.
static func rect_tau_pa(w_m: float, c_m: float, t_nm: float) -> float:
	var b := maxf(w_m, c_m)
	var c := minf(w_m, c_m)
	if b <= 0.0 or c <= 0.0:
		return -1.0
	var a_h := b * 0.5
	var b_h := c * 0.5
	var r := b_h / a_h
	return 3.0 * t_nm / (8.0 * a_h * b_h * b_h) * (1.0 + 0.6095 * r + 0.8865 * r * r - 1.8023 * r * r * r + 0.9100 * r * r * r * r)


## What twisting does to `arm` under `force_n` sideways acting `height_mm` above its centre line, `from_tip_mm` in from the motor end:
## `{applies, known, reason, torque_nm, height_mm, tau_mpa, where_mm, twisted_length_mm, limit_known, limit_mpa, times, formula, source, verdict}`.
static func of_arm(arm: Dictionary, force_n: float, direction: String, height_mm: float, from_tip_mm: float = 0.0) -> Dictionary:
	var out := {"applies": false, "known": false, "reason": "", "torque_nm": 0.0, "height_mm": height_mm, "tau_mpa": 0.0, "where_mm": 0.0,
		"limit_known": false, "limit_mpa": 0.0, "times": 0.0, "formula": "", "source": "", "verdict": "", "twisted_length_mm": 0.0, "limit_borrowed": false, "limit_label": ""}
	if direction != PushCases.SIDE:
		out["reason"] = NO_LEVER
		return out
	out["applies"] = true
	if height_mm < 0.0:
		out["reason"] = NO_HEIGHT
		return out
	var t_nm := absf(force_n) * height_mm * 1.0e-3
	out["torque_nm"] = t_nm
	if height_mm <= 0.0 or force_n == 0.0:
		out["known"] = true
		out["reason"] = "No twisting: the push acts on the arm's centre line (height 0)." if height_mm <= 0.0 else "No push on this arm."
		return out
	var free_mm := PushCases._free_length_mm(arm)
	var reach_mm := maxf(free_mm - maxf(from_tip_mm, 0.0), 0.0)
	# The torque acts from the push point back to the grip and is zero beyond it: only the part inboard of the push is twisted.
	out["twisted_length_mm"] = reach_mm
	var peak := -1.0
	var at := 0.0
	var mats: FrameMaterials = null
	var mat_id := ""
	if str(arm.get("kind", "")) == "plate":
		var beam: ArmBeam = arm["beam"]
		mats = beam.materials
		mat_id = beam.material_id
		for i in beam.profile_s_m.size():
			var s_mm := beam.profile_s_m[i] * 1000.0
			if s_mm >= reach_mm - 1.0e-9 or beam.profile_s_m[i] >= beam.length_m:
				continue
			var v := rect_tau_pa(beam.profile_b_m[i], beam.thickness_m, t_nm)
			if v > peak:
				peak = v
				at = s_mm
		out["formula"] = "tau = 3T / (8 a b^2) x [1 + 0.6095 (b/a) + 0.8865 (b/a)^2 - 1.8023 (b/a)^3 + 0.9100 (b/a)^4], a and b the half sides of the section left at that place (a the longer)"
		out["source"] = SRC_RECT
	elif str(arm.get("kind", "")) == "tube":
		var model: Dictionary = arm["model"]
		mats = arm["materials"]
		mat_id = str(model.get("material_id", ""))
		for k in SAMPLES + 1:
			var s_mm2 := free_mm * float(k) / float(SAMPLES)
			if s_mm2 >= reach_mm - 1.0e-9:
				continue
			var v2 := tau_pa(ArmSection.section_at(model, s_mm2 * 1.0e-3), t_nm)
			if v2 > peak:
				peak = v2
				at = s_mm2
		var round_tube := str(ArmSection.section_at(model, 0.0).get("kind", "")) == ArmSection.KIND_ROUND
		out["formula"] = "tau = T r_o / J, J = pi/32 (OD^4 - id^4), at the outer skin" if round_tube else "tau = T / (2 A wall), A the area inside the tube's mean line (thin-wall average)"
		out["source"] = SRC_TUBE_ROUND if round_tube else SRC_TUBE
	if peak < 0.0:
		out["reason"] = "not computed: no section of this arm could be measured for twisting"
		return out
	out["known"] = true
	out["tau_mpa"] = peak * 1.0e-6
	out["where_mm"] = at
	var lim := mats.shear_strength_mpa(mat_id) if mats != null and mat_id != "" else NAN
	# The same rule as tear-out's: a limit printed for another woven carbon laminate (0/90) may stand in, only when it says
	# "estimate, from another material (name)". Nothing else is borrowed.
	var borrowed := false
	if not is_finite(lim) and mats != null and mat_id != "":
		lim = mats.shear_strength_mpa(mat_id, "0/90")
		borrowed = is_finite(lim)
	if is_finite(lim) and lim > 0.0:
		out["limit_known"] = true
		out["limit_mpa"] = lim
		out["limit_borrowed"] = borrowed
		if borrowed:
			out["limit_label"] = "estimate, from another material (%s): in-plane shear at the 0.2 %% offset, room temperature, dry, the lowest of 26 specimens (aerospace prepreg)" % str(mats.strength(mat_id, "shear_strength", "0/90").get("product", mat_id))
		out["times"] = lim / float(out["tau_mpa"]) if float(out["tau_mpa"]) > 0.0 else INF
		out["verdict"] = PushCases.verdict(float(out["times"]), true, false)
	else:
		out["verdict"] = "%s, %s" % [NO_LIMIT, NOT_PREDICTED]
	return out
