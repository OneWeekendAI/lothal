class_name BodyPlates
extends RefCounted
## The body plates (frame work item 7): the centre stack (top, bottom and any mid plate) bent and twisted by the arms, and its weak
## spots (holes, slots, pockets and inside corners of the drawn outline). No UI here.
##
## ## The loads that reach the body
##
## Each push case (`PushCases.evaluate`) puts a force F on every arm's motor end, up or down. The arm carries it to its hold point as a
## force F and a moment F x (free length); the body takes both there. By statics a cut across the body sees the same thing either way:
## the moment at the cut of everything outboard of it, so the forces are taken at the motor ends (`tips`) and each cut adds up
##
##     bending   M = sum F_i d_i       d_i the motor end's distance from the cut line (mm), over the motor ends on the cut's outer side
##     twisting  T = sum F_i s_i       s_i how far along the cut line from its middle the motor end sits
##
## THE REACTION (the aircraft's weight and slowing, or the ground's push in a landing) is taken at the body's centre (the mean of the
## motor ends): the motors' own weight at the arm ends is not subtracted, so the moment is overstated (the safe side). A cut through the
## centre takes the worse of its two sides, less half the whole push's moment about the cut (the aircraft's turning inertia, `cut_moments`);
## any other cut takes the side away from the centre. In a flat landing on the bottom plate the reaction is that plate's contact, also
## taken at the centre (spread under the plate it would take more off). A sideways push bends the plates in their
## own plane, where they are 40 mm or more deep: that is not modelled, and says so.
##
## ## The cuts (`SECTIONS`)
##
## Two midline cuts through the centre (across: front half against back; along: left half against right) and one parallel cut through
## each row of arm hold points (`ArmClamp.hold` clamp: item 1's hold point). At a cut, each plate's material along the line is measured
## from the drawing (outline minus holes): strips of width w_i and thickness t. An arm plate whose root crosses the cut (held between
## the plates) counts too, and is checked there: the inboard part of an arm is otherwise not checked anywhere.
##
##   bending: BOTH BOUNDS (`section`): the plates tied into one beam by the standoffs, and each plate about its own middle (the
##            pessimistic limit, which bends the body far more than the rigid body the loads assume). The tied figure is the margin
##            only where the standoffs outboard of the cut can carry the tie (`tie_check`: screw shear and standoff sway); else separate.
##            Every plate crossing the cut counts, held arm strips included.
##   twist:   NOT CALCULATED (grey, TWIST_TEXT): the plates tied by standoffs resist twist by bending in opposite directions, which is not
##            modelled. Each strip is worked as a solid rectangle (torsion constant K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)], Roark
##            Table 10.1; shear from `ArmTwist.rect_tau_pa`) and that separate-strip figure is kept only as a LOWER LIMIT: never a pass,
##            never a Fail, never the first break. Bending alone decides a cut.
## Bending is checked against the plate material's pulling strength (`FrameMaterials.strength_mpa`, as the arms); twisting against its
## in-plane shear strength when sourced, or borrowed from another woven carbon under the same labelled rule as `ArmTwist`.
##
## ## Weak spots (`features`, `spot_check`)
##
## Every hole, slot and pocket (a closed hole contour) and every inside corner of the outline of a body plate. Each takes the local
## nominal bending stress at a cut through it (both directions; the worse is kept), on the GROSS section (the hole left in), times
##
##     Kt = 1 + 2 sqrt(a / rho)   Inglis (1913) by tip radius: a slot across the stress by its drawn END radius, a pocket by its smallest
##                                drawn corner radius, an outline corner with a its depth; a round hole gives 3
##     Kt = 1 + 2 a / b          the same law in semi-axis form, only for a slot lying along the stress (its peak is on the flat flank)
##
## read from the feature's own contour against the cut's stress direction, so a slot lying along the load gives little and across it a
## lot. Labelled an UPPER ESTIMATE on every row (KT_CAVEAT). rho = 0 (a sharp corner): the stress has no bound, so the
## spot is FLAGGED and never passes: "sharp: Kt not bounded, flagged". Twisting shear at a spot is not raised by a factor here.

const KT_SOURCE := "Inglis (1913), elliptical hole in a wide plate, Kt = 1 + 2 a / b = 1 + 2 sqrt(a / rho), a the half-width across the stress; a circular hole gives 3 (https://en.wikipedia.org/wiki/Stress_concentration)"
const KT_CAVEAT := "Upper estimate: Inglis' law is for an elliptical hole; a round-ended slot is read by its drawn end radius and a pocket by its smallest drawn corner radius (a flat-ended pocket's real factor is lower; no openly published Peterson/Pilkey chart was found to use instead), a pulling factor used for bending, and an isotropic factor on woven carbon (its notch sensitivity is lower)."
const GROSS_TEXT := "Kt on the gross nominal stress (the section with this hole left in), as Kt is defined"
const CORNER_TEXT := "Kt on the stress at the corner's own section (an outline corner has no gross section): reads high"
const SHARP := "sharp: Kt not bounded, flagged"
const SHARP_WHY := "A corner of zero radius has no bounded stress concentration (Inglis: as rho goes to 0 the peak stress has no limit), so no margin can be given and it cannot pass. Round it."
const SIDE_NOT_MODELLED := "not calculated: a sideways push bends the plates in their own plane, which is not modelled"
const NO_BODY := "not calculated: no body plates drawn"
const TUBE := "not calculated: a tube-armed frame's body is not modelled"
const MODEL_TEXT := "The arms' pushes taken at the motor ends, the weight and slowing at the centre (overstates the bending); a push off the centre also turns the aircraft, and its own turning inertia takes half of that turning moment on each side of a cut through the middle (mass taken as mirror-symmetric about the cut; at the arm-root cuts the outboard part's own inertia is left out); bending worked out both with the plates tied into one beam by the standoffs and with each plate bending about its own middle, the tied figure used only when the standoffs can carry the tie; twisting by Roark's solid-rectangle series."
const SRC_BEND := "Beam bending sigma = M c / I: tied, the transformed section about its neutral axis (parallel-axis theorem); separate, I = sum w t^3 / 12 (any strength-of-materials text). Standoff screws: ISO 898-1 breaking loads (JointStrength); standoff sway M = V L / 2 of a post fixed at both plates"
const KIND_HOLE := "hole"
const KIND_SLOT := "slot"
const KIND_POCKET := "pocket"
const KIND_CORNER := "corner"
const ACROSS := Vector2(1, 0)
const ALONG := Vector2(0, 1)
const RADIUS_EPS_MM := 0.001
## A hold point usually sits ON the body plate's edge, where a line through it grazes the outline; the root cut is taken this far inboard.
const NUDGE_MM := 0.0001
const OK := "ok"
const NO_LOAD := "no_load"
const NOT_CALCULATED := "not_calculated"
const FLAGGED := "flagged"
const SEPARATE := "separate"
const TIED := "tied"
const TIE_HOLDS := "holds"
const TIE_FAILS := "fails"
const TIE_NONE := "none"
const TIE_NOT_CALCULATED := "not_calculated"
const BASIS_TEXT := {"tied": "plates tied by standoffs", "separate": "plates separate"}
const TOUCH_PLATE := "bottom plate"
const TOUCH_TIPS := "arm tips"
## Heights closer than this are taken as level (the arm tips touch first).
const GAP_EPS_MM := 0.01
## A cut this close to the centre (mm) goes through it (the centre is a mean of motor ends, so it carries rounding of about 1e-5 mm).
const CENTRE_EPS_MM := 0.001


## The plan-view body plates of a document (bottom, top, mid; not arms, not upright sides), by index.
static func body_indices(doc: AirframeDocument) -> Array:
	var out: Array = []
	if doc == null:
		return out
	for i in doc.plates.size():
		var p: Dictionary = doc.plates[i]
		var role := str(p.get("role", ""))
		if role in [AirframeDocument.ROLE_BOTTOM, AirframeDocument.ROLE_TOP, AirframeDocument.ROLE_MID] and not AirframeDocument.is_upright(p) \
				and AirframeDocument.plate_outline(p).size() >= 3 and AirframeDocument.plate_thickness_mm(p) > 0.0:
			out.append(i)
	return out


## The arm plates (flat): where one crosses a body cut (its root held between the plates) its material carries the cut's moment too.
static func arm_indices(doc: AirframeDocument) -> Array:
	var out: Array = []
	for i in doc.plates.size():
		var p: Dictionary = doc.plates[i]
		if str(p.get("role", "")) == AirframeDocument.ROLE_ARM and not AirframeDocument.is_upright(p) and AirframeDocument.plate_thickness_mm(p) > 0.0:
			out.append(i)
	return out


## The forces an answer puts on the body: `{known, reason, points: [{at, f}], centre, upper}`; f in N, + up.
static func loads_of(answer: Dictionary) -> Dictionary:
	var rec: Dictionary = answer.get("case", {})
	var out := {"known": false, "reason": "", "points": [], "centre": Vector2.ZERO, "upper": bool(rec.get("upper_limit", false))}
	if not bool(rec.get("known", false)):
		out["reason"] = str(rec.get("reason", "not computed"))
		return out
	if str(rec.get("direction", "")) == PushCases.SIDE:
		out["reason"] = SIDE_NOT_MODELLED
		return out
	var sgn := -1.0 if str(rec.get("direction", "")) == PushCases.DOWN else 1.0
	var sum := Vector2.ZERO
	var n := 0
	for row in answer.get("arms", []):
		var arm: Dictionary = row["arm"]
		for tip in arm.get("tips", []):
			var at: Vector2 = tip
			sum += at
			n += 1
			if bool(row.get("pushed", true)):
				(out["points"] as Array).append({"at": at, "f": sgn * float(row["force_n"])})
	if n == 0:
		out["reason"] = "not calculated: the motor ends are not placed on the drawing"
		return out
	out["centre"] = sum / float(n)
	out["known"] = true
	return out


const HEIGHTS_ASSUMED := "not calculated: this frame's plate heights are generated (the catalogue publishes none, and no drawing ships with it), so what touches first in a flat landing is not known"


## Whether any body or arm plate's height is the generator's, not drawn (`AirframeDocument.PLATE_Z_ASSUMED`).
static func heights_assumed(doc: AirframeDocument) -> bool:
	if doc == null:
		return false
	for i in body_indices(doc) + arm_indices(doc):
		if bool((doc.plates[int(i)] as Dictionary).get(AirframeDocument.PLATE_Z_ASSUMED, false)):
			return true
	return false


## FLAT LANDING: how far the lowest body plate's underside sits below the lowest arm plate's underside, mm (the drawn heights), or 0 when it
## is not lower by more than 0.01 mm (the arm tips touch first) or either is missing. `PushCases.plate_arms` puts this on every arm model, so
## the ONE contact model (`PushCases.flat_landing`: what touches first sets every load of the push) is decided from the same drawing.
static func landing_gap_mm(doc: AirframeDocument) -> float:
	if doc == null:
		return 0.0
	var body_low := INF
	for i in body_indices(doc):
		body_low = minf(body_low, AirframeDocument.plate_z_mm(doc.plates[int(i)]))
	var arm_low := INF
	for i in arm_indices(doc):
		arm_low = minf(arm_low, AirframeDocument.plate_z_mm(doc.plates[int(i)]))
	if not is_finite(arm_low) or not is_finite(body_low) or body_low >= arm_low - GAP_EPS_MM:
		return 0.0
	return arm_low - body_low


## FLAT LANDING: the body reads what touches first from the push itself (`PushCases.flat_landing` decided it, and set the arm-end forces the
## arms, joints and motor screws take too), so the loads here are the case's own. It only CHECKS that the push was worked out on this
## drawing's heights: a push that put the case's arms-first figure on a frame whose bottom plate is lower (or the other way round) is not
## calculated here, and says why, rather than giving the body one contact model and the arms another.
static func landing_contact(doc: AirframeDocument, answer: Dictionary, loads: Dictionary) -> Dictionary:
	var rec: Dictionary = answer.get("case", {})
	if str(rec.get("id", "")) != PushCases.LANDING:
		return loads
	var gap := landing_gap_mm(doc)
	var touch := str(rec.get("touch", ""))
	loads["touch"] = touch
	loads["touch_text"] = str(rec.get("touch_text", ""))
	if heights_assumed(doc):
		loads["known"] = false
		loads["reason"] = HEIGHTS_ASSUMED
		return loads
	var want := TOUCH_PLATE if gap > 0.0 else TOUCH_TIPS
	if bool(loads.get("known", false)) and (touch != want or (gap > 0.0 and absf(float(rec.get("body_gap_mm", 0.0)) - gap) > GAP_EPS_MM)):
		loads["known"] = false
		loads["reason"] = "not calculated: this push was worked out with the %s touching first, but this drawing's heights put the %s first (%s mm)" % [
			touch if touch != "" else "arm tips", want, _mm(gap)]
	return loads


## Bending and twisting moment (N.m, magnitudes) at the cut through `p0` along `u` (plan mm).
static func cut_moments(loads: Dictionary, p0: Vector2, u: Vector2) -> Dictionary:
	var nrm := Vector2(-u.y, u.x)
	var dc: float = (loads["centre"] - p0).dot(nrm)
	var sides := [1.0, -1.0] if absf(dc) < CENTRE_EPS_MM else [-signf(dc)]
	var best := {"m_nm": 0.0, "t_nm": 0.0, "side": float(sides[0])}
	# THE TURNING INERTIA at a cut through the centre. A push off the centre (one or two arms, one side) turns the aircraft as well as
	# slowing it: rigid-body statics (d'Alembert) puts an inertia force -dm (a + alpha x r) on every bit of mass. Taken about the cut line,
	# the turning part on one side is alpha I_side, and with the mass mirror-symmetric about the cut I_side = I / 2 whatever its spread, so
	# each side's own inertia takes HALF of the whole push's moment about that line (m_g, t_g below). The slowing part (a) is taken at the
	# centre, on the cut, as before: it would only take more off. A push that is balanced (four arms alike) has m_g = t_g = 0 and is as it was.
	var m_g := 0.0
	var t_g := 0.0
	if sides.size() == 2:
		for pt in loads["points"]:
			var r0: Vector2 = pt["at"] - p0
			m_g += float(pt["f"]) * r0.dot(nrm) * 1.0e-3
			t_g += float(pt["f"]) * r0.dot(u) * 1.0e-3
	for side in sides:
		var m := -0.5 * m_g
		var t := -0.5 * t_g
		for pt in loads["points"]:
			var r: Vector2 = pt["at"] - p0
			var d := r.dot(nrm)
			if d * float(side) <= 0.0:
				continue
			m += float(pt["f"]) * d * 1.0e-3
			t += float(pt["f"]) * r.dot(u) * 1.0e-3
		if absf(m) > float(best["m_nm"]) or (absf(m) == float(best["m_nm"]) and absf(t) > float(best["t_nm"])):
			best = {"m_nm": absf(m), "t_nm": absf(t), "side": float(side)}
	return best


## Parameter intervals [t0, t1] (mm along `u` from `p0`) where the line is inside `poly` (even-odd).
static func intervals(poly: PackedVector2Array, p0: Vector2, u: Vector2) -> Array:
	var ts: Array = []
	var nrm := Vector2(-u.y, u.x)
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var da := (a - p0).dot(nrm)
		var db := (b - p0).dot(nrm)
		if (da > 0.0) == (db > 0.0):
			continue
		var k := da / (da - db)
		ts.append((a.lerp(b, k) - p0).dot(u))
	ts.sort()
	var out: Array = []
	var j := 0
	while j + 1 < ts.size():
		if float(ts[j + 1]) > float(ts[j]):
			out.append([float(ts[j]), float(ts[j + 1])])
		j += 2
	return out


## The material strips of a plate along the cut (widths, mm): the outline's intervals minus every hole's.
## `skip` names one hole contour left IN (the gross section a weak spot's Kt is referred to), -1 for none.
static func strips(plate: Dictionary, p0: Vector2, u: Vector2, skip: int = -1) -> PackedFloat64Array:
	var mat := intervals(AirframeDocument.plate_outline(plate), p0, u)
	var holes := AirframeDocument.plate_holes(plate)
	for hi in holes.size():
		if hi == skip:
			continue
		for cut in intervals(holes[hi], p0, u):
			var next: Array = []
			for seg in mat:
				var a := float(seg[0])
				var b := float(seg[1])
				if float(cut[1]) <= a or float(cut[0]) >= b:
					next.append(seg)
					continue
				if float(cut[0]) > a:
					next.append([a, float(cut[0])])
				if float(cut[1]) < b:
					next.append([float(cut[1]), b])
			mat = next
	var out := PackedFloat64Array()
	for seg in mat:
		if float(seg[1]) - float(seg[0]) > 1.0e-9:
			out.append(float(seg[1]) - float(seg[0]))
	return out


## Roark's torsion constant of a solid rectangle w x t (m), m^4: K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)], a >= b half sides.
static func torsion_k_m4(w_m: float, t_m: float) -> float:
	var a := maxf(w_m, t_m) * 0.5
	var b := minf(w_m, t_m) * 0.5
	if b <= 0.0:
		return 0.0
	return a * b * b * b * (16.0 / 3.0 - 3.36 * (b / a) * (1.0 - pow(b, 4.0) / (12.0 * pow(a, 4.0))))


## The shear limit of a plate material, MPa, and whether it is borrowed (the same rule as `ArmTwist`): {mpa (NAN if none), borrowed}.
static func shear_limit(mats: FrameMaterials, mat_id: String) -> Dictionary:
	var lim := mats.shear_strength_mpa(mat_id) if mats != null else NAN
	var borrowed := false
	if not is_finite(lim) and mats != null:
		lim = mats.shear_strength_mpa(mat_id, "0/90")
		borrowed = is_finite(lim)
	return {"mpa": lim if is_finite(lim) and lim > 0.0 else NAN, "borrowed": borrowed}


## One cut across the body: `{name, p0, u, m_nm, t_nm, side, plates: [...], times, basis, sep_times, tied_times, tie, state, decided_by,
## decided_plate, reason, tag}`. Each plate entry: `{plate, t_mm, z_mm, strips, w_mm, sigma_mpa (the basis used), sigma_sep_mpa,
## sigma_tied_mpa, tau_mpa, strength_mpa, shear_mpa, borrowed, times_bend, times_bend_sep, times_bend_tied, times_twist, arm}`.
##
## BOTH BOUNDS of bending are worked out:
##   plates separate  I = sum w t^3 / 12, each plate about its own middle; sigma = M (t/2) / I. The pessimistic limit: it bends the body
##                    far more than the rigid body the loads assume.
##   plates tied      one beam through the standoffs (transformed section, E_i / E_ref): neutral axis z_bar = sum n A z / sum n A,
##                    I = sum n (w t^3 / 12 + A (z - z_bar)^2), sigma_i = n_i M (|z_i - z_bar| + t_i / 2) / I.
## The tie is CHECKED (`tie_check`): the force the plates above the standoffs carry, F = M Q_top / I, has to pass through the standoffs
## outboard of the cut. The margin used is the tied one only when that tie holds; otherwise the separate one, and the row says which.
## `skip_plate`/`skip_hole` leave one hole in (the gross section a weak spot is referred to).
static func section(doc: AirframeDocument, mats: FrameMaterials, body: Array, loads: Dictionary, p0: Vector2, u: Vector2, name: String, held: Array = [],
		skip_plate: int = -1, skip_hole: int = -1) -> Dictionary:
	var out := {"name": name, "p0": p0, "u": u, "m_nm": 0.0, "t_nm": 0.0, "side": 1.0, "plates": [], "times": NAN, "state": NOT_CALCULATED, "decided_by": "",
		"decided_plate": -1, "reason": "", "tag": SourceTag.DERIVED, "basis": SEPARATE, "sep_times": NAN, "tied_times": NAN, "tie": {"state": TIE_NOT_CALCULATED, "times": NAN, "text": ""},
		"touch": str(loads.get("touch", "")), "touch_text": str(loads.get("touch_text", "")), "one_bound": false,
		"twist": {"state": NOT_CALCULATED, "sep_times": NAN, "plate": -1, "t_nm": 0.0, "text": "not calculated"}}
	if not bool(loads.get("known", false)):
		out["reason"] = str(loads.get("reason", "not computed"))
		return out
	var mo := cut_moments(loads, p0, u)
	out["m_nm"] = mo["m_nm"]
	out["t_nm"] = mo["t_nm"]
	out["side"] = mo["side"]
	var i_sep := 0.0
	var k_total := 0.0
	var any_body := false
	for idx in body + held:
		var plate: Dictionary = doc.plates[int(idx)]
		var t_mm := AirframeDocument.plate_thickness_mm(plate)
		var ws := strips(plate, p0, u, skip_hole if int(idx) == skip_plate else -1)
		if ws.is_empty():
			continue
		any_body = any_body or body.has(idx)
		var w := 0.0
		for x in ws:
			w += x
			i_sep += x * 1.0e-3 * pow(t_mm * 1.0e-3, 3.0) / 12.0
			k_total += torsion_k_m4(x * 1.0e-3, t_mm * 1.0e-3)
		var mat_id := doc.plate_material_id(plate)
		var sh := shear_limit(mats, mat_id)
		(out["plates"] as Array).append({"plate": int(idx), "t_mm": t_mm, "z_mm": AirframeDocument.plate_z_mm(plate) + t_mm * 0.5, "strips": ws, "w_mm": w,
			"e_gpa": mats.modulus_gpa(mat_id) if mats != null else 0.0, "sigma_mpa": 0.0, "sigma_sep_mpa": 0.0, "sigma_tied_mpa": NAN, "tau_mpa": 0.0,
			"strength_mpa": mats.strength_mpa(mat_id) if mats != null else 0.0, "shear_mpa": sh["mpa"], "borrowed": sh["borrowed"], "times_bend": NAN,
			"times_bend_sep": NAN, "times_bend_tied": NAN, "times_twist": NAN, "arm": held.has(idx)})
	if not any_body:
		out["reason"] = "not calculated: no body plate crosses this line"
		return out
	if float(mo["m_nm"]) == 0.0 and float(mo["t_nm"]) == 0.0:
		out["state"] = NO_LOAD
		out["times"] = INF
		out["reason"] = "no push reaches this cut"
		return out
	var tied := tied_section(out["plates"])
	for pr in out["plates"]:
		var t_m := float(pr["t_mm"]) * 1.0e-3
		pr["sigma_sep_mpa"] = float(mo["m_nm"]) * t_m * 0.5 / i_sep * 1.0e-6
		if bool(tied["ok"]):
			pr["sigma_tied_mpa"] = float(mo["m_nm"]) * float(pr["n"]) * (absf(float(pr["z_mm"]) - float(tied["z_bar_mm"])) + float(pr["t_mm"]) * 0.5) * 1.0e-3 / float(tied["i_m4"]) * 1.0e-6
		var tau := 0.0
		for x in pr["strips"]:
			var share := float(mo["t_nm"]) * torsion_k_m4(float(x) * 1.0e-3, t_m) / k_total
			tau = maxf(tau, ArmTwist.rect_tau_pa(float(x) * 1.0e-3, t_m, share))
		pr["tau_mpa"] = tau * 1.0e-6
	out["tie"] = tie_check(doc, mats, out["plates"], tied, float(mo["m_nm"]), p0, u, float(mo["side"]))
	var use_tied: bool = str(out["tie"]["state"]) == TIE_HOLDS
	out["basis"] = TIED if use_tied else SEPARATE
	var worst := {SEPARATE: INF, TIED: INF}
	var decided := {SEPARATE: ["", -1], TIED: ["", -1]}
	var any := false
	var tw := {"state": NOT_CALCULATED, "sep_times": INF, "plate": -1, "t_nm": float(mo["t_nm"]), "tau_mpa": NAN, "shear_mpa": NAN, "borrowed": false, "text": ""}
	for pr in out["plates"]:
		if float(pr["strength_mpa"]) > 0.0:
			any = true
			pr["times_bend_sep"] = float(pr["strength_mpa"]) / float(pr["sigma_sep_mpa"]) if float(pr["sigma_sep_mpa"]) > 0.0 else INF
			if not is_nan(float(pr["sigma_tied_mpa"])):
				pr["times_bend_tied"] = float(pr["strength_mpa"]) / float(pr["sigma_tied_mpa"]) if float(pr["sigma_tied_mpa"]) > 0.0 else INF
		if is_finite(float(pr["shear_mpa"])):
			pr["times_twist"] = float(pr["shear_mpa"]) / float(pr["tau_mpa"]) if float(pr["tau_mpa"]) > 0.0 else INF
			if float(pr["times_twist"]) < float(tw["sep_times"]):
				tw["sep_times"] = float(pr["times_twist"])
				tw["plate"] = int(pr["plate"])
				tw["tau_mpa"] = float(pr["tau_mpa"])
				tw["shear_mpa"] = float(pr["shear_mpa"])
				tw["borrowed"] = bool(pr["borrowed"])
		# BENDING ALONE decides the cut (TWIST_TEXT: the plates' tied twist is not modelled, so twisting has a lower limit only).
		for basis in [SEPARATE, TIED]:
			var tb := float(pr["times_bend_sep"] if basis == SEPARATE else pr["times_bend_tied"])
			if not is_nan(tb) and tb < float(worst[basis]):
				worst[basis] = tb
				decided[basis] = ["bending", int(pr["plate"])]
	out["twist"] = _twist_verdict(tw)
	for pr in out["plates"]:
		pr["sigma_mpa"] = pr["sigma_tied_mpa"] if use_tied else pr["sigma_sep_mpa"]
		pr["times_bend"] = pr["times_bend_tied"] if use_tied else pr["times_bend_sep"]
	if not any:
		out["reason"] = "not calculated: no pulling strength is sourced for the body plates' material"
		return out
	out["sep_times"] = worst[SEPARATE]
	out["tied_times"] = worst[TIED] if bool(tied["ok"]) else NAN
	var b: String = out["basis"]
	out["decided_by"] = decided[b][0]
	out["decided_plate"] = decided[b][1]
	# ONE BOUND ONLY: plates at two or more heights whose tie could not be checked have only the separate (pessimistic) figure. At or above
	# 1x that lower bound is an honest pass; below 1x it is not a figure for the frame, so the cut is not calculated (grey), never a Fail.
	out["one_bound"] = str(out["tie"]["state"]) == TIE_NOT_CALCULATED and stacked(out["plates"])
	if bool(out["one_bound"]) and float(worst[b]) < 1.0:
		out["times"] = NAN
		out["reason"] = one_bound_reason(float(worst[b]), str(out["tie"]["text"]))
		return out
	out["state"] = OK
	out["times"] = worst[b]
	out["fails_text"] = fails_text(doc, out)
	return out


const TWIST_TEXT := "not calculated: tied twist not modelled; separate-plates limit %s times (a lower bound)"
const TWIST_WHY := "Twisting is worked out only with each plate as a separate strip (Roark's solid-rectangle series). Plates tied by standoffs resist twist mostly by bending in opposite directions (a couple carried through the posts), which is not modelled, so the separate figure is only a lower limit: it is shown, but it is never a pass, never a Fail and never the first break."


## The twist verdict of a cut: always not calculated (grey) unless no twist reaches it; the separate-strip figure is kept as a lower limit.
static func _twist_verdict(tw: Dictionary) -> Dictionary:
	if float(tw["t_nm"]) == 0.0:
		tw["state"] = NO_LOAD
		tw["sep_times"] = INF
		tw["text"] = "no twist reaches this cut"
		return tw
	if int(tw["plate"]) < 0:
		tw["sep_times"] = NAN
		tw["text"] = "not calculated: tied twist not modelled, and no shear strength is sourced for the plates"
		return tw
	tw["text"] = TWIST_TEXT % PushCases.times_number(float(tw["sep_times"]))
	return tw


## Whether a cut's plates sit at two or more heights (a stack the standoffs would tie); a single layer's separate figure is exact.
static func stacked(plates: Array) -> bool:
	for pr in plates:
		if absf(float(pr["z_mm"]) - float(plates[0]["z_mm"])) > 0.01:
			return true
	return false


static func one_bound_reason(sep_times: float, tie_text: String) -> String:
	return "not calculated: only the separate-plates limit is known (%s times, a lower bound) because the standoff tie is not calculated (%s)" % [
		PushCases.times_number(sep_times), tie_text.trim_prefix("Plates tied: not calculated (").trim_suffix(").")]


## What fails at a cut and at what load, in words, for the rows that show a figure: the deciding stress against its strength.
static func fails_text(doc: AirframeDocument, sec: Dictionary) -> String:
	var pr := {}
	for p in sec["plates"]:
		if int(p["plate"]) == int(sec["decided_plate"]):
			pr = p
	if pr.is_empty():
		return ""
	var plate := ReadyToCut.plate_label(doc, int(pr["plate"])).to_lower() + (", the arm's root held between the plates" if bool(pr.get("arm", false)) else "")
	return "bending decides: %s N.m at the cut, %s MPa in %s against its %s MPa (%s)" % [_n2(float(sec["m_nm"])), _n0(float(pr["sigma_mpa"])), plate,
		_n0(float(pr["strength_mpa"])), BASIS_TEXT[str(sec["basis"])]]


static func _n2(v: float) -> String:
	return str(snappedf(v, 0.01))


## The transformed section of a cut's plates tied into one beam: `{ok, z_bar_mm, i_m4, e_ref, reason}`; writes `n` (E_i / E_ref) into
## each plate entry. Not ok when a plate's modulus is not sourced (the share each plate takes cannot be worked out).
static func tied_section(plates: Array) -> Dictionary:
	var e_ref := 0.0
	for pr in plates:
		if float(pr["e_gpa"]) <= 0.0:
			return {"ok": false, "reason": "a plate's stiffness (modulus) is not sourced", "z_bar_mm": NAN, "i_m4": NAN, "e_ref": 0.0}
		e_ref = maxf(e_ref, float(pr["e_gpa"]))
	var na := 0.0
	var nz := 0.0
	for pr in plates:
		pr["n"] = float(pr["e_gpa"]) / e_ref
		var area := float(pr["w_mm"]) * float(pr["t_mm"])
		na += float(pr["n"]) * area
		nz += float(pr["n"]) * area * float(pr["z_mm"])
	if na <= 0.0:
		return {"ok": false, "reason": "no material at the cut", "z_bar_mm": NAN, "i_m4": NAN, "e_ref": e_ref}
	var z_bar := nz / na
	var i_mm4 := 0.0
	for pr in plates:
		var t := float(pr["t_mm"])
		var area := float(pr["w_mm"]) * t
		i_mm4 += float(pr["n"]) * (float(pr["w_mm"]) * t * t * t / 12.0 + area * pow(float(pr["z_mm"]) - z_bar, 2.0))
	return {"ok": true, "z_bar_mm": z_bar, "i_m4": i_mm4 * 1.0e-12, "e_ref": e_ref, "reason": ""}


## Whether the standoffs can tie the plates at a cut: the force the plates above the standoffs carry, F = M Q_top / I (Q_top = sum over
## those plates of n A (z - z_bar)), must cross the standoffs OUTBOARD of the cut (between the cut and the free end, where that force is
## zero). Each standoff takes F / n as a shear at the plate face; it is checked two ways:
##   the screw into it, in shear (`JointStrength.shear_limit`, ISO 898-1 breaking loads, the class the joints use);
##   the standoff as a post fixed at both plates and swayed by that shear: M = V L / 2, sigma = M / Z, Z = pi (D^4 - d^4) / (32 D)
##   (a hex post taken as its across-flats circle, the smaller), against its material's pulling strength.
## `{state (holds/fails/not_calculated/none), times, n, force_n, each_n, screw_n, screw_times, post_mpa, post_strength_mpa, post_times, text}`.
static func tie_check(doc: AirframeDocument, mats: FrameMaterials, plates: Array, tied: Dictionary, m_nm: float, p0: Vector2, u: Vector2, side: float) -> Dictionary:
	var out := {"state": TIE_NOT_CALCULATED, "times": NAN, "n": 0, "force_n": NAN, "each_n": NAN, "screw_n": NAN, "screw_times": NAN, "post_mpa": NAN,
		"post_strength_mpa": NAN, "post_times": NAN, "text": ""}
	if not bool(tied["ok"]):
		out["text"] = "Plates tied: not calculated (%s)." % str(tied["reason"])
		return out
	if heights_assumed(doc):
		out["text"] = "Plates tied: not calculated (the plate heights and standoff length are generated, not drawn or published)."
		return out
	var posts := FrameHardware.standoffs(doc)
	if posts.is_empty():
		out["text"] = "Plates tied: not calculated (no standoffs drawn)."
		return out
	var nrm := Vector2(-u.y, u.x)
	var out_posts: Array = []
	var z_hi := -INF
	for p in posts:
		var at := Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
		z_hi = maxf(z_hi, float(p.get("z_mm", 0.0)) + float(p.get("length_mm", 0.0)) * 0.5)
		if (at - p0).dot(nrm) * side > 0.5:
			out_posts.append(p)
	var q_top := 0.0
	for pr in plates:
		if float(pr["z_mm"]) >= z_hi - 0.01:
			q_top += float(pr["n"]) * float(pr["w_mm"]) * float(pr["t_mm"]) * (float(pr["z_mm"]) - float(tied["z_bar_mm"]))
	var force := absf(m_nm * q_top * 1.0e-9 / float(tied["i_m4"]))
	out["force_n"] = force
	if q_top == 0.0:
		out["text"] = "Plates tied: not calculated (no plate sits above the standoffs at this cut)."
		return out
	if out_posts.is_empty():
		out["state"] = TIE_NONE
		out["text"] = "Plates tied: no standoff stands between this cut and the plate's end, so nothing ties the plates here (%s N would have to cross); the separate figure is used." % _n0(force)
		return out
	var each := force / float(out_posts.size())
	out["n"] = out_posts.size()
	out["each_n"] = each
	var worst := INF
	var worst_screw := INF
	var worst_post := INF
	for p in out_posts:
		var at := Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
		var screw := {}
		for h in FrameHardware.items_of_kind(doc, "screw"):
			if Vector2(float(h["position_mm"][0]), float(h["position_mm"][1])).distance_to(at) < 0.5:
				screw = h
				break
		if screw.is_empty():
			out["text"] = "Plates tied: not calculated (a standoff has no screw drawn into it)."
			return out
		var lim := JointStrength.shear_limit(float(screw.get("thread_d_mm", 0.0)), JointStrength.DEFAULT_CLASS)
		if not is_finite(float(lim["n"])):
			out["text"] = "Plates tied: not calculated (no sourced shear strength for an M%s screw)." % _mm(float(screw.get("thread_d_mm", 0.0)))
			return out
		out["screw_n"] = float(lim["n"])
		worst_screw = minf(worst_screw, float(lim["n"]) / each)
		var d_out := float(p.get("outer_d_mm", p.get("across_flats_mm", 0.0)))
		var d_in := float(p.get("bore_d_mm", 0.0))
		var strength := mats.strength_mpa(str(p.get("material_id", ""))) if mats != null else 0.0
		if d_out <= d_in or strength <= 0.0:
			out["text"] = "Plates tied: not calculated (a standoff's size or material strength is not known)."
			return out
		var z := PI * (pow(d_out, 4.0) - pow(d_in, 4.0)) / (32.0 * d_out)
		var sigma := each * float(p.get("length_mm", 0.0)) * 0.5 / z
		out["post_mpa"] = sigma
		out["post_strength_mpa"] = strength
		worst_post = minf(worst_post, strength / sigma if sigma > 0.0 else INF)
	worst = minf(worst_screw, worst_post)
	out["screw_times"] = worst_screw
	out["post_times"] = worst_post
	out["times"] = worst
	out["state"] = TIE_HOLDS if worst >= 1.0 else TIE_FAILS
	out["text"] = "Standoff tie: %s N crosses %d standoff%s outboard of the cut, %s N each; screw shear %s times over, standoff sway %s MPa against %s MPa (%s times over): %s." % [
		_n0(force), out_posts.size(), "" if out_posts.size() == 1 else "s", _n0(each), PushCases.times_number(worst_screw), _n0(float(out["post_mpa"])),
		_n0(strength_of(out)), PushCases.times_number(worst_post), "the tie holds, so the tied figure is used" if worst >= 1.0 else "the tie FAILS, so the separate figure is used"]
	return out


static func strength_of(tie: Dictionary) -> float:
	return float(tie["post_strength_mpa"])


static func _n0(v: float) -> String:
	return "%d" % roundi(v) if absf(v) >= 10.0 else ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".")


## The cuts of a document for a set of loads: the two midlines and a parallel cut through each row of arm hold points.
static func sections(doc: AirframeDocument, mats: FrameMaterials, loads: Dictionary) -> Array:
	var body := body_indices(doc)
	var held := arm_indices(doc)
	var c: Vector2 = loads.get("centre", Vector2.ZERO)
	var out: Array = []
	out.append(section(doc, mats, body, loads, c, ACROSS, "Body across the middle (front half against back)", held))
	out.append(section(doc, mats, body, loads, c, ALONG, "Body along the middle (left half against right)", held))
	var seen_v := {}
	var seen_u := {}
	for p in doc.plates:
		if str(p.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		var h := ArmClamp.hold(doc, p)
		if not bool(h.get("ok", false)):
			continue
		var g: Vector2 = h["clamp"]
		var kv := "%.2f" % g.y
		if not seen_v.has(kv) and absf(g.y - c.y) > 1.0:
			seen_v[kv] = true
			out.append(section(doc, mats, body, loads, Vector2(c.x, g.y - signf(g.y - c.y) * NUDGE_MM), ACROSS, "Body across the %s arm roots" % ("front" if g.y < c.y else "back"), held))
		var ku := "%.2f" % g.x
		if not seen_u.has(ku) and absf(g.x - c.x) > 1.0:
			seen_u[ku] = true
			out.append(section(doc, mats, body, loads, Vector2(g.x - signf(g.x - c.x) * NUDGE_MM, c.y), ALONG, "Body along the %s arm roots" % ("left" if g.x < c.x else "right"), held))
	return out


static func _hull_distance(points: PackedVector2Array, p: Vector2) -> float:
	var hull := Geometry2D.convex_hull(points)
	var best := INF
	for i in hull.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, hull[i], hull[i + 1])))
	return best if is_finite(best) else 0.0


## Every weak spot of the body plates: `{id, plate, kind, name, at, contour, radius_mm, sharp, half_u, half_v, depth_mm}`. `half_u`/`half_v`
## are half the feature's extent along plan u and v (the `a` of Inglis for a cut along that direction); a round hole uses its own radius (its
## drawn polygon sits inside the circle, so its extent reads a hair short), a corner its depth, for both.
static func features(doc: AirframeDocument) -> Array:
	var out: Array = []
	for idx in body_indices(doc):
		var plate: Dictionary = doc.plates[int(idx)]
		var orient := ReadyToCut.orientation(plate)
		var label := ReadyToCut.plate_label(doc, int(idx))
		var holes := AirframeDocument.plate_holes(plate)
		for h in holes.size():
			var pts: PackedVector2Array = holes[h]
			if pts.size() < 3:
				continue
			var cs := ReadyToCut.corners(pts, orient)
			var rho := INF
			var ends := 0
			for cr in cs:
				rho = minf(rho, float(cr["radius_mm"]))
				if float(cr["turn_rad"]) >= PI - 1.0e-3:
					ends += 1
			if cs.is_empty():
				rho = 0.0
			var box := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				box = box.expand(q)
			var kind := KIND_POCKET
			if cs.size() == 1 and float(cs[0]["turn_rad"]) > 1.9 * PI and rho > RADIUS_EPS_MM:
				kind = KIND_HOLE
			elif ends == 2 and cs.size() == 2 and rho > RADIUS_EPS_MM:
				kind = KIND_SLOT
			var size_txt := "%s mm" % _mm(box.size.x) if kind == KIND_HOLE else "%s x %s mm" % [_mm(box.size.x), _mm(box.size.y)]
			out.append({"id": "p%d_h%d" % [int(idx), h], "plate": int(idx), "kind": kind, "name": "%s %s, %s" % [size_txt, kind, label.to_lower()],
				"at": box.get_center(), "contour": h, "radius_mm": rho, "sharp": rho <= RADIUS_EPS_MM, "half_u": rho if kind == KIND_HOLE else maxf(box.size.x * 0.5, rho),
				"half_v": rho if kind == KIND_HOLE else maxf(box.size.y * 0.5, rho), "depth_mm": 0.0})
		var outline := AirframeDocument.plate_outline(plate)
		var k := 0
		for cr in ReadyToCut.corners(outline, orient):
			var at: Vector2 = cr["point"]
			var depth := _hull_distance(outline, at)
			if depth <= RADIUS_EPS_MM:
				continue
			var rho2 := float(cr["radius_mm"])
			out.append({"id": "p%d_c%d" % [int(idx), k], "plate": int(idx), "kind": KIND_CORNER,
				"name": "%s corner, %s" % ["sharp inside" if rho2 <= RADIUS_EPS_MM else "%s mm inside" % _mm(rho2), label.to_lower()],
				"at": at, "contour": ReadyToCut.OUTLINE, "vertex": int(cr["first"]), "radius_mm": rho2, "sharp": rho2 <= RADIUS_EPS_MM, "half_u": depth, "half_v": depth, "depth_mm": depth})
			k += 1
	return out


static func _mm(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0")


static func _mm2(v: float) -> String:
	return ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".")


## Inglis' factor for half-width `a_mm` across the stress and tip radius `rho_mm`; INF for a sharp tip.
static func kt(a_mm: float, rho_mm: float) -> float:
	if rho_mm <= RADIUS_EPS_MM:
		return INF
	return 1.0 + 2.0 * sqrt(maxf(a_mm, 0.0) / rho_mm)


## Inglis' ellipse in its semi-axis form, Kt = 1 + 2 a / b: `a` the half-extent ACROSS the stress, `b` along it. A slot lying along the
## load (a small) gives little; the same slot across it (a large) a lot. A circle (a = b) gives 3.
static func kt_ellipse(a_mm: float, b_mm: float) -> float:
	if b_mm <= RADIUS_EPS_MM:
		return INF
	return 1.0 + 2.0 * maxf(a_mm, 0.0) / b_mm


## Half the extent of `pts` along the unit direction `d`, mm.
static func half_extent(pts: PackedVector2Array, d: Vector2) -> float:
	var lo := INF
	var hi := -INF
	for q in pts:
		lo = minf(lo, q.dot(d))
		hi = maxf(hi, q.dot(d))
	return (hi - lo) * 0.5 if hi >= lo else 0.0


## The Kt of a weak spot for a cut along `u` (the bending stress then runs along the cut's normal): `{kt, a, b, text}`. Holes and slots by
## the ellipse of the drawn extents (a across the stress, b along it, from the contour itself so a slot drawn at any angle is read at its
## angle); pockets and outline corners by the tip-radius form with their smallest drawn corner radius.
static func spot_kt(doc: AirframeDocument, f: Dictionary, u: Vector2) -> Dictionary:
	var nrm := Vector2(-u.y, u.x)
	var rho := float(f["radius_mm"])
	match str(f["kind"]):
		KIND_HOLE:
			return {"kt": kt_ellipse(rho, rho), "a": rho, "b": rho, "text": "Kt = 1 + 2 a / b with a = b = %s mm (a round hole)" % _mm(rho)}
		KIND_SLOT:
			# A ROUND-ENDED SLOT: Inglis' tip-radius form on the slot's own end radius (the drawn half-width), not the ellipse of its
			# extents, whose tip is far sharper (b^2 / a) than the drawn end. Across the stress (a > rho) the round end sits where the
			# stress peaks: Kt = 1 + 2 sqrt(a / rho). Along it (a <= rho) the peak sits on the straight flank, flatter than any ellipse
			# of those extents, so the ellipse 1 + 2 a / b stands as the upper estimate.
			var pts: PackedVector2Array = AirframeDocument.plate_holes(doc.plates[int(f["plate"])])[int(f["contour"])]
			var a := half_extent(pts, u)
			var b := half_extent(pts, nrm)
			if a > rho * (1.0 + 1.0e-3):
				return {"kt": kt(a, rho), "a": a, "b": b, "text": "Kt = 1 + 2 sqrt(a / rho) with a = %s mm across the stress, rho = %s mm the slot's drawn end radius" % [_mm(a), _mm2(rho)]}
			return {"kt": kt_ellipse(a, b), "a": a, "b": b, "text": "Kt = 1 + 2 a / b with a = %s mm across the stress, b = %s mm along it (the slot lies along the stress: its flank, flatter than this ellipse)" % [_mm(a), _mm(b)]}
		KIND_POCKET:
			var pts2: PackedVector2Array = AirframeDocument.plate_holes(doc.plates[int(f["plate"])])[int(f["contour"])]
			var a2 := half_extent(pts2, u)
			return {"kt": kt(a2, rho), "a": a2, "b": NAN, "text": "Kt = 1 + 2 sqrt(a / rho) with a = %s mm across the stress, rho = %s mm" % [_mm(a2), _mm(rho)]}
	var dep := float(f["depth_mm"])
	return {"kt": kt(dep, rho), "a": dep, "b": NAN, "text": "Kt = 1 + 2 sqrt(a / rho) with a = %s mm notch depth, rho = %s mm" % [_mm(dep), _mm(rho)]}


## One weak spot under a set of loads: `{id, name, plate, kind, at, state (ok/no_load/not_calculated/flagged), times, kt, nominal_mpa, peak_mpa,
## strength_mpa, dir ("across"/"along": the cut through it that is worse), basis, convention, reason, tag, formula}`.
## The nominal stress is the GROSS one (the section with this hole left in), the convention Kt is defined on (Wikipedia, Stress
## concentration: "nominal stress ... of the gross cross-section"); an outline corner has no gross section, so its own cut is used. The
## bending basis (tied or separate) is the one the cut through the spot uses (`section`).
static func spot_check(doc: AirframeDocument, mats: FrameMaterials, f: Dictionary, loads: Dictionary) -> Dictionary:
	var out := {"id": f["id"], "name": f["name"], "plate": f["plate"], "kind": f["kind"], "at": f["at"], "radius_mm": f["radius_mm"], "sharp": f["sharp"],
		"state": NOT_CALCULATED, "times": NAN, "kt": NAN, "nominal_mpa": 0.0, "peak_mpa": 0.0, "strength_mpa": 0.0, "dir": "", "reason": "", "tag": SourceTag.ESTIMATE,
		"source": KT_SOURCE, "formula": "", "basis": "", "convention": "", "touch": str(loads.get("touch", "")), "touch_text": str(loads.get("touch_text", ""))}
	var all_body := body_indices(doc)
	if not bool(loads.get("known", false)):
		out["reason"] = str(loads.get("reason", "not computed"))
		if bool(f["sharp"]):
			out["state"] = FLAGGED
			out["reason"] = SHARP
		return out
	var gross := str(f["kind"]) != KIND_CORNER
	var best := {}
	for dir in [[ACROSS, "across"], [ALONG, "along"]]:
		var sec := section(doc, mats, all_body, loads, f["at"], dir[0], "", arm_indices(doc), int(f["plate"]) if gross else -1, int(f["contour"]) if gross else -1)
		var sigma := 0.0
		var strength := 0.0
		for pr in sec["plates"]:
			if int(pr["plate"]) == int(f["plate"]):
				sigma = float(pr["sigma_mpa"])
				strength = float(pr["strength_mpa"])
		if str(sec["state"]) == NOT_CALCULATED and (sec["plates"] as Array).is_empty():
			continue
		var kd := spot_kt(doc, f, dir[0])
		var k := float(kd["kt"])
		var cand := {"dir": dir[1], "kt": k, "kt_text": kd["text"], "nominal": sigma, "strength": strength, "peak": sigma * k if is_finite(k) else INF, "basis": str(sec["basis"]),
			"one_bound": bool(sec.get("one_bound", false)), "tie_text": str((sec.get("tie", {}) as Dictionary).get("text", ""))}
		if best.is_empty() or float(cand["peak"]) > float(best["peak"]) or (float(cand["peak"]) == float(best["peak"]) and float(cand["nominal"]) > float(best["nominal"])):
			best = cand
	if best.is_empty():
		out["reason"] = "not calculated: no cut through this spot crosses the plate"
		if bool(f["sharp"]):
			out["state"] = FLAGGED
			out["reason"] = SHARP
		return out
	out["dir"] = best["dir"]
	out["kt"] = best["kt"]
	out["nominal_mpa"] = best["nominal"]
	out["strength_mpa"] = best["strength"]
	out["basis"] = best["basis"]
	out["convention"] = GROSS_TEXT if gross else CORNER_TEXT
	out["formula"] = "peak = Kt x sigma_nominal, %s" % str(best["kt_text"])
	if bool(f["sharp"]):
		out["state"] = FLAGGED
		out["reason"] = SHARP
		out["peak_mpa"] = INF
		return out
	out["peak_mpa"] = float(best["peak"])
	if float(best["strength"]) <= 0.0:
		out["reason"] = "not calculated: no pulling strength is sourced for this plate's material"
		return out
	if float(best["nominal"]) <= 0.0:
		out["state"] = NO_LOAD
		out["times"] = INF
		out["reason"] = "no bending reaches this spot"
		return out
	var t := float(best["strength"]) / float(best["peak"])
	if bool(best["one_bound"]) and t < 1.0:
		out["reason"] = one_bound_reason(t, str(best["tie_text"]))
		return out
	out["state"] = OK
	out["times"] = t
	return out


## Everything for one answer (the push chosen): `{known, reason, sections, spots, plates: {index: {state, times}}, upper}`.
static func for_answer(doc: AirframeDocument, mats: FrameMaterials, answer: Dictionary) -> Dictionary:
	var out := {"known": false, "reason": "", "sections": [], "spots": [], "plates": {}, "upper": false, "touch": "", "touch_text": ""}
	if doc == null or body_indices(doc).is_empty():
		out["reason"] = NO_BODY
		return out
	for row in answer.get("arms", []):
		if str((row["arm"] as Dictionary).get("kind", "")) == "tube":
			out["reason"] = TUBE
			return out
	var loads := landing_contact(doc, answer, loads_of(answer))
	# ONE ARM HITS FIRST: the case gives every arm model the force of the arm that hits (each arm's own worst), but only ONE motor end is
	# hit. The body takes that force at one motor end at a time, and the worst of them is its answer (not all four ends at once).
	var case_id := str((answer.get("case", {}) as Dictionary).get("id", ""))
	if case_id == PushCases.ONE_ARM and bool(loads["known"]) and (loads["points"] as Array).size() > 1:
		var best := {}
		for pt in loads["points"]:
			var one := loads.duplicate()
			one["points"] = [pt]
			var r := _for_loads(doc, mats, one, out.duplicate(true))
			r["hit_at"] = pt["at"]
			var w := weakest(r)
			var t := float(w["times"]) if not w.is_empty() else INF
			if best.is_empty() or t < float(best["_t"]):
				best = r
				best["_t"] = t
		best.erase("_t")
		return best
	return _for_loads(doc, mats, loads, out)


static func _for_loads(doc: AirframeDocument, mats: FrameMaterials, loads: Dictionary, out: Dictionary) -> Dictionary:
	out["touch"] = str(loads.get("touch", ""))
	out["touch_text"] = str(loads.get("touch_text", ""))
	out["upper"] = loads["upper"]
	out["known"] = bool(loads["known"])
	out["reason"] = str(loads["reason"])
	if bool(loads["known"]):
		out["sections"] = sections(doc, mats, loads)
	for f in features(doc):
		(out["spots"] as Array).append(spot_check(doc, mats, f, loads))
	for idx in body_indices(doc):
		(out["plates"] as Dictionary)[int(idx)] = {"state": NOT_CALCULATED, "times": NAN}
	for sec in out["sections"]:
		if str(sec["state"]) != OK:
			continue
		for pr in sec["plates"]:
			if bool(pr.get("arm", false)) or is_nan(float(pr["times_bend"])):
				continue
			_lower(out["plates"], int(pr["plate"]), float(pr["times_bend"]))
	for sp in out["spots"]:
		if str(sp["state"]) == OK or str(sp["state"]) == NO_LOAD:
			_lower(out["plates"], int(sp["plate"]), float(sp["times"]))
		elif str(sp["state"]) == FLAGGED:
			out["plates"][int(sp["plate"])]["flagged"] = true
	return out


static func _lower(plates: Dictionary, idx: int, t: float) -> void:
	var cur: Dictionary = plates[idx]
	if str(cur["state"]) == NOT_CALCULATED or t < float(cur["times"]):
		cur["state"] = OK if not is_inf(t) else NO_LOAD
		cur["times"] = t


## The weakest calculated place of the body (a section or a spot, `state` ok), or {}: for FirstBreak. Flagged spots are not in it (no figure).
static func weakest(result: Dictionary) -> Dictionary:
	var best := {}
	for sec in result.get("sections", []):
		if str(sec["state"]) == OK and (best.is_empty() or float(sec["times"]) < float(best["times"])):
			best = {"times": float(sec["times"]), "name": str(sec["name"]), "at": sec["p0"], "plate": -1, "spot": "", "fails_text": str(sec.get("fails_text", ""))}
	for sp in result.get("spots", []):
		if str(sp["state"]) == OK and (best.is_empty() or float(sp["times"]) < float(best["times"])):
			best = {"times": float(sp["times"]), "name": str(sp["name"]), "at": sp["at"], "plate": int(sp["plate"]), "spot": str(sp["id"]),
				"fails_text": "Kt %s on %s MPa gross: peak %s MPa against the plate's %s MPa (%s)" % [_n2(float(sp.get("kt", NAN))), _n0(float(sp.get("nominal_mpa", NAN))),
					_n0(float(sp.get("peak_mpa", NAN))), _n0(float(sp.get("strength_mpa", NAN))), BASIS_TEXT.get(str(sp.get("basis", "")), "")] if sp.has("kt") else ""}
	return best


## The worst of every push (your own push left out) per section name and per spot id, each with `case` and `case_label`.
static func over_cases(doc: AirframeDocument, mats: FrameMaterials, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var secs := {}
	var spots := {}
	var twists := {}
	var reason := ""
	for id in PushCases.IDS:
		if str(id) == PushCases.OWN:
			continue
		var res := for_answer(doc, mats, PushCases.evaluate(str(id), ctx, arms, inputs))
		if str(res["reason"]) in [NO_BODY, TUBE]:
			return {"sections": [], "spots": [], "reason": res["reason"]}
		for sec in res["sections"]:
			sec["case"] = str(id)
			sec["case_label"] = str(PushCases.LABELS.get(str(id), id))
			sec["upper"] = res["upper"]
			if not secs.has(sec["name"]) or _worse(sec, secs[sec["name"]]):
				secs[sec["name"]] = sec
			# The twist's lower limit is kept per cut over every push on its own (the push that bends a cut hardest need not twist it most).
			var tl := float((sec.get("twist", {}) as Dictionary).get("sep_times", NAN))
			if not is_nan(tl) and (not twists.has(sec["name"]) or tl < float(twists[sec["name"]]["twist"]["sep_times"])):
				twists[sec["name"]] = sec
		for sp in res["spots"]:
			sp["case"] = str(id)
			sp["case_label"] = str(PushCases.LABELS.get(str(id), id))
			sp["upper"] = res["upper"]
			if not spots.has(sp["id"]) or _worse(sp, spots[sp["id"]]):
				spots[sp["id"]] = sp
	return {"sections": secs.values(), "spots": spots.values(), "twists": twists.values(), "reason": reason}


static func _rank(r: Dictionary) -> float:
	match str(r["state"]):
		FLAGGED: return -1.0
		OK: return float(r["times"])
		NO_LOAD: return 1.0e30
	return INF


static func _worse(a: Dictionary, b: Dictionary) -> bool:
	return _rank(a) < _rank(b)


## Every sharp inside corner (radius 0) of plate `plate_index`, as {contour, vertex}: what "Round sharp corners" rounds.
static func sharp_corners(doc: AirframeDocument, plate_index: int) -> Array:
	var out: Array = []
	var plate: Dictionary = doc.plates[plate_index]
	var orient := ReadyToCut.orientation(plate)
	for c in ReadyToCut.contours(plate):
		for cr in ReadyToCut.corners(c["points"], orient):
			if float(cr["radius_mm"]) <= RADIUS_EPS_MM and float(cr["turn_rad"]) < PI - 0.05:
				out.append({"contour": int(c["index"]), "point": cr["point"]})
	return out


## The radius "Round sharp corners" uses, and what it is: the drawing's cutting bit radius (1/16 inch by default, a typical shop value).
static func rounding_radius_mm(doc: AirframeDocument) -> float:
	return ReadyToCut.bit_diameter_mm(doc) * 0.5


static func rounding_radius_text(doc: AirframeDocument) -> String:
	var d := ReadyToCut.bit_diameter_mm(doc)
	var what := "1/16 inch, a typical shop value, not measured" if absf(d - AirframeDocument.DEFAULT_CUTTING_BIT_MM) < 1.0e-6 else "the cutting bit you set"
	return "%s mm: the cutter's radius (the drawing's %s mm bit, %s)" % [_mm(d * 0.5) if absf(d * 0.5 - snappedf(d * 0.5, 0.1)) < 1e-9 else "%.2f" % (d * 0.5), _mm(d) if absf(d - snappedf(d, 0.1)) < 1e-9 else "%.4f" % d, what]


## Rounds every sharp inside corner of the given body plates (all body plates when `plates` is empty) to `radius_mm` (the bit radius when
## <= 0). Returns how many were rounded. A corner the fix refuses (a slot end, an edge too short) stays sharp and stays flagged.
static func round_sharp_corners(doc: AirframeDocument, plates: Array = [], radius_mm: float = -1.0) -> int:
	var r := radius_mm if radius_mm > 0.0 else rounding_radius_mm(doc)
	var targets := plates if not plates.is_empty() else body_indices(doc)
	var rounded := 0
	for idx in targets:
		var refused := {}
		var passes := 0
		while passes < 1000:
			passes += 1
			var plate: Dictionary = doc.plates[int(idx)]
			var orient := ReadyToCut.orientation(plate)
			var target := {}
			for c in ReadyToCut.contours(plate):
				for cr in ReadyToCut.corners(c["points"], orient):
					var key := "%d:%.4f,%.4f" % [int(c["index"]), (cr["point"] as Vector2).x, (cr["point"] as Vector2).y]
					if float(cr["radius_mm"]) <= RADIUS_EPS_MM and float(cr["turn_rad"]) < PI - 0.05 and not refused.has(key):
						target = {"contour": int(c["index"]), "vertex": int(cr["first"])}
						refused[key] = true
						break
				if not target.is_empty():
					break
			if target.is_empty():
				break
			if FrameEdits.round_inside_corner(doc, int(idx), int(target["contour"]), int(target["vertex"]), r):
				rounded += 1
	return rounded
