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
const CRASH_PROP := "crash_prop"
const INPLANE_TEXT := "The crash's push on the aircraft acts in its own plane: the plates are loaded in the plane they lie in, not bent out of it. Each cut takes the pushes on its outer side (the weight and slowing at the centre, as above, with the turning inertia's half moment at a centre cut): the normal force N across the cut, the moment M about the plate normal at the cut's strip centroid and the shear V along it. ASSUMPTION: the plates move together in their plane (held to each other by the standoffs and by the arm clamps), so all the body plates crossing the cut share one section: A = sum t w, I = sum t (w^3 / 12 + w y^2), y from the area centroid along the cut; the arm roots held between the plates are left out of the section (the arm's part). sigma = |N| / A + |M| c / I (the two added in size, the safe side), c the farthest strip edge, against the material's pulling strength and, where N presses, the lower of that and its compression strength where sourced. Shear V is not checked here. An estimate: Kt, where a spot is read, is the same rule as the bending's."
const INPLANE_TIE_TEXT := "UPPER BOUND: in an in-plane crash the standoffs pass the push between the plates; at most the whole push (every N of it, all of the aircraft's mass on the plate the arm roots are not held on) crosses them, shared equally by the drawn standoffs"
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
const INPLANE := "inplane"
const TIED := "tied"
const TIE_HOLDS := "holds"
const TIE_FAILS := "fails"
const TIE_NONE := "none"
const TIE_NOT_CALCULATED := "not_calculated"
const TIE_LIMITED := "tie_limited"
const BASIS_TEXT := {"inplane": "plates moving together in their own plane", "tied": "plates tied by standoffs", "separate": "plates separate", "tie_limited": "plates tied until the standoff tie gives way"}
## THE CAPACITY RULE (item 7e): a tie that gives way at k times the push still carried the push up to k. So where the standoff tie fails, the
## figure is max(min(tied, tie), separate): the tied figure capped by the tie's own, or the separate plates where that is higher. Never the
## separate figure alone, which would throw away a tie that holds up to k.
const CAPACITY_RULE := "the figure used is the larger of (a) the tied figure capped at the tie's own figure (the tie carries the push up to the load it gives way at) and (b) the separate-plates figure"


## The capacity rule (CAPACITY_RULE): `{times, basis}` from the tied figure, the tie's figure and the separate figure. Where the tie holds the
## tied figure; where it fails, max(min(tied, tie), separate).
static func capacity(tied_times: float, tie_times: float, sep_times: float, tie_holds: bool) -> Dictionary:
	if tie_holds and not is_nan(tied_times):
		return {"times": tied_times, "basis": TIED}
	if is_nan(tied_times) or is_nan(tie_times):
		return {"times": sep_times, "basis": SEPARATE}
	var capped := minf(tied_times, tie_times)
	if capped > sep_times:
		return {"times": capped, "basis": TIE_LIMITED}
	return {"times": sep_times, "basis": SEPARATE}
## Said on a Tests-tab Body row only (FrameTestReport.body_row_root_text), never on the Arms tab or the 3D panel.
const ROOT_NOT_BODY_ROW := "it is the arm's part, so it never decides this Body row"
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
		var ip: Array = rec.get("inplane_points", []) if rec.get("inplane_points", []) is Array else []
		if ip.is_empty():
			out["reason"] = SIDE_NOT_MODELLED
			return out
		return _inplane_loads(answer, ip, out)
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


## A crash's in-plane pushes (`inplane_points` on the case record): each {at (plan mm, the motor end), f (Vector2 N, the push ON the aircraft)}.
## `points` keep `f` as the push's size (N) and `fv` as the vector; `centre` is the mean of ALL motor ends of the answer's arms, as everywhere.
static func _inplane_loads(answer: Dictionary, ip: Array, out: Dictionary) -> Dictionary:
	var sum := Vector2.ZERO
	var n := 0
	for row in answer.get("arms", []):
		for tip in (row["arm"] as Dictionary).get("tips", []):
			sum += tip as Vector2
			n += 1
	if n == 0:
		out["reason"] = "not calculated: the motor ends are not placed on the drawing"
		return out
	for pt in ip:
		var fv: Vector2 = pt["f"]
		(out["points"] as Array).append({"at": pt["at"], "f": fv.length(), "fv": fv})
	out["inplane"] = true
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
	var out := PackedFloat64Array()
	for seg in strip_intervals(plate, p0, u, skip):
		out.append(float(seg[1]) - float(seg[0]))
	return out


## The same material strips as [t0, t1] intervals along the cut (mm from `p0`): where each strip sits, for the plate's in-plane bending.
static func strip_intervals(plate: Dictionary, p0: Vector2, u: Vector2, skip: int = -1) -> Array:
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
	var out: Array = []
	for seg in mat:
		if float(seg[1]) - float(seg[0]) > 1.0e-9:
			out.append(seg)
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
	if bool(loads.get("inplane", false)):
		return _inplane_section(doc, mats, body, loads, p0, u, name, skip_plate, skip_hole)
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
		var segs := strip_intervals(plate, p0, u, skip_hole if int(idx) == skip_plate else -1)
		var ws := PackedFloat64Array()
		for sg in segs:
			ws.append(float(sg[1]) - float(sg[0]))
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
			"segs": segs, "e_gpa": mats.modulus_gpa(mat_id) if mats != null else 0.0,
				"g_gpa": shear_modulus(mats, mat_id), "sigma_mpa": 0.0, "sigma_sep_mpa": 0.0, "sigma_tied_mpa": NAN, "tau_mpa": 0.0,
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
	var tie_fails: bool = str(out["tie"]["state"]) == TIE_FAILS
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
		# AN ARM ROOT HELD BETWEEN THE PLATES (item 7e) shares the cut's load (its stiffness is in every sum) but never decides a Body row: it is
		# the arm's part. Its own figure is kept apart (`arm_root`) and named as its own place.
		var held_arm := bool(pr.get("arm", false))
		if is_finite(float(pr["shear_mpa"])):
			pr["times_twist"] = float(pr["shear_mpa"]) / float(pr["tau_mpa"]) if float(pr["tau_mpa"]) > 0.0 else INF
			if not held_arm and float(pr["times_twist"]) < float(tw["sep_times"]):
				tw["sep_times"] = float(pr["times_twist"])
				tw["plate"] = int(pr["plate"])
				tw["tau_mpa"] = float(pr["tau_mpa"])
				tw["shear_mpa"] = float(pr["shear_mpa"])
				tw["borrowed"] = bool(pr["borrowed"])
		# BENDING ALONE decides the cut (TWIST_TEXT: the plates' tied twist is not modelled, so twisting has a lower limit only).
		for basis in [SEPARATE, TIED]:
			var tb := float(pr["times_bend_sep"] if basis == SEPARATE else pr["times_bend_tied"])
			if not held_arm and not is_nan(tb) and tb < float(worst[basis]):
				worst[basis] = tb
				decided[basis] = ["bending", int(pr["plate"])]
	# THE CAPACITY RULE for bending (CAPACITY_RULE): where the tie fails the cut keeps the tied figure up to the tie's own figure.
	var tie_t := float(out["tie"].get("times", NAN))
	if tie_fails and bool(tied["ok"]):
		var cap := capacity(float(worst[TIED]), tie_t, float(worst[SEPARATE]), false)
		out["basis"] = cap["basis"]
	var bb: String = out["basis"]
	for pr in out["plates"]:
		pr["sigma_mpa"] = pr["sigma_sep_mpa"] if bb == SEPARATE else pr["sigma_tied_mpa"]
		if bb == TIE_LIMITED:
			pr["times_bend"] = maxf(minf(float(pr["times_bend_tied"]), tie_t), float(pr["times_bend_sep"]))
		else:
			pr["times_bend"] = pr["times_bend_tied"] if bb == TIED else pr["times_bend_sep"]
	out["twist"] = _twist_verdict(doc, mats, out, loads, tw)
	if not any:
		out["reason"] = "not calculated: no pulling strength is sourced for the body plates' material"
		return out
	out["sep_times"] = worst[SEPARATE]
	out["tied_times"] = worst[TIED] if bool(tied["ok"]) else NAN
	var b: String = out["basis"]
	var bk: String = SEPARATE if b == SEPARATE else TIED
	var b_times := float(worst[bk])
	if b == TIE_LIMITED:
		b_times = minf(b_times, tie_t)
	out["decided_by"] = decided[bk][0]
	out["decided_plate"] = decided[bk][1]
	if b == TIE_LIMITED and tie_t < float(worst[TIED]):
		out["decided_by"] = "the standoff tie"
	# ONE BOUND ONLY: plates at two or more heights whose tie could not be checked have only the separate (pessimistic) figure. At or above
	# 1x that lower bound is an honest pass; below 1x it is not a figure for the frame, so the cut is not calculated (grey), never a Fail.
	out["one_bound"] = str(out["tie"]["state"]) == TIE_NOT_CALCULATED and stacked(out["plates"])
	if bool(out["one_bound"]) and b_times < 1.0:
		out["times"] = NAN
		out["reason"] = one_bound_reason(b_times, str(out["tie"]["text"]))
		return out
	out["state"] = OK
	out["times"] = b_times
	out["bend_times"] = b_times
	# TWISTING decides the cut when its figure (tied when the tie holds, else separate) is calculated and lower than bending.
	var twv: Dictionary = out["twist"]
	if str(twv["state"]) == OK and float(twv["times"]) < float(out["times"]):
		out["times"] = float(twv["times"])
		out["decided_by"] = "twisting"
		out["decided_plate"] = int(twv["plate"])
	out["arm_root"] = _arm_root(out)
	out["fails_text"] = fails_text(doc, out)
	if not (out["arm_root"] as Dictionary).is_empty():
		out["fails_text"] += "; %s" % str(out["arm_root"]["text"]) if str(out["fails_text"]) != "" else str(out["arm_root"]["text"])
	return out


## One cut under an in-plane push (INPLANE_TEXT): the same dict as `section`. `skip_plate`/`skip_hole` leave one hole in, as there.
static func _inplane_section(doc: AirframeDocument, mats: FrameMaterials, body: Array, loads: Dictionary, p0: Vector2, u: Vector2, name: String,
		skip_plate: int = -1, skip_hole: int = -1) -> Dictionary:
	var out := {"name": name, "p0": p0, "u": u, "m_nm": 0.0, "t_nm": 0.0, "side": 1.0, "plates": [], "times": NAN, "state": NOT_CALCULATED, "decided_by": "",
		"decided_plate": -1, "reason": "", "tag": SourceTag.ESTIMATE, "basis": INPLANE, "sep_times": NAN, "tied_times": NAN, "tie": {"state": TIE_NOT_CALCULATED, "times": NAN, "text": ""},
		"touch": "", "touch_text": "", "one_bound": false, "inplane": true, "model_text": INPLANE_TEXT,
		"twist": {"state": NOT_CALCULATED, "sep_times": NAN, "plate": -1, "t_nm": 0.0, "text": "not calculated"}}
	var nrm := Vector2(-u.y, u.x)
	var area := 0.0
	var sy := 0.0
	var strips_all: Array = []
	for idx in body:
		var plate: Dictionary = doc.plates[int(idx)]
		var t_mm := AirframeDocument.plate_thickness_mm(plate)
		var segs := strip_intervals(plate, p0, u, skip_hole if int(idx) == skip_plate else -1)
		if segs.is_empty():
			continue
		var ws := PackedFloat64Array()
		var w := 0.0
		for sg in segs:
			var wi := float(sg[1]) - float(sg[0])
			ws.append(wi)
			w += wi
			area += t_mm * wi
			sy += t_mm * wi * 0.5 * (float(sg[0]) + float(sg[1]))
			strips_all.append({"t": t_mm, "a0": float(sg[0]), "a1": float(sg[1])})
		var mat_id := doc.plate_material_id(plate)
		(out["plates"] as Array).append({"plate": int(idx), "t_mm": t_mm, "z_mm": AirframeDocument.plate_z_mm(plate) + t_mm * 0.5, "strips": ws, "w_mm": w, "segs": segs,
			"e_gpa": mats.modulus_gpa(mat_id) if mats != null else 0.0, "g_gpa": shear_modulus(mats, mat_id), "sigma_mpa": 0.0, "sigma_sep_mpa": NAN, "sigma_tied_mpa": NAN,
			"tau_mpa": 0.0, "strength_mpa": mats.strength_mpa(mat_id) if mats != null else 0.0, "shear_mpa": NAN, "borrowed": false, "times_bend": NAN,
			"times_bend_sep": NAN, "times_bend_tied": NAN, "times_twist": NAN, "arm": false, "mat": mat_id})
	if strips_all.is_empty():
		out["reason"] = "not calculated: no body plate crosses this line"
		return out
	var ybar := sy / area
	var i_mm4 := 0.0
	var c_mm := 0.0
	for s in strips_all:
		var w2 := float(s["a1"]) - float(s["a0"])
		var y := 0.5 * (float(s["a0"]) + float(s["a1"])) - ybar
		i_mm4 += float(s["t"]) * (w2 * w2 * w2 / 12.0 + w2 * y * y)
		c_mm = maxf(c_mm, maxf(absf(float(s["a0"]) - ybar), absf(float(s["a1"]) - ybar)))
	var cc := p0 + u * ybar
	var c: Vector2 = loads["centre"]
	var dc := (c - p0).dot(nrm)
	var centre_cut := absf(dc) < CENTRE_EPS_MM
	var sides := [1.0, -1.0] if centre_cut else [-signf(dc)]
	# THE TURNING INERTIA at a centre cut: each side's own inertia takes half of the whole push's moment about the centre (as `cut_moments`).
	var mg := 0.0
	if centre_cut:
		for pt in loads["points"]:
			var rg: Vector2 = pt["at"] - c
			mg += rg.x * (pt["fv"] as Vector2).y - rg.y * (pt["fv"] as Vector2).x
	var best := {"sigma": -1.0}
	for side in sides:
		var o: Vector2 = nrm * float(side)
		var f := Vector2.ZERO
		var m := -0.5 * mg
		for pt in loads["points"]:
			if ((pt["at"] as Vector2) - p0).dot(nrm) * float(side) <= 0.0:
				continue
			var fv: Vector2 = pt["fv"]
			var r: Vector2 = (pt["at"] as Vector2) - cc
			f += fv
			m += r.x * fv.y - r.y * fv.x
		var n_n := f.dot(o)
		var sg2 := absf(n_n) / area + absf(m) * c_mm / i_mm4
		if sg2 > float(best["sigma"]):
			best = {"sigma": sg2, "n": n_n, "m": m, "v": f.dot(u), "side": float(side)}
	out["side"] = best["side"]
	out["m_nm"] = absf(float(best["m"])) * 1.0e-3
	out["n_n"] = float(best["n"])
	out["v_n"] = float(best["v"])
	out["a_mm2"] = area
	out["i_mm4"] = i_mm4
	out["c_mm"] = c_mm
	out["sigma_inplane_mpa"] = float(best["sigma"])
	if float(best["sigma"]) <= 0.0:
		out["state"] = NO_LOAD
		out["times"] = INF
		out["reason"] = "no push reaches this cut"
		return out
	var worst := INF
	var any := false
	var compress: bool = float(best["n"]) < 0.0
	for pr in out["plates"]:
		pr["sigma_mpa"] = float(best["sigma"])
		pr["sigma_sep_mpa"] = pr["sigma_mpa"]
		var lim := float(pr["strength_mpa"])
		if compress and mats != null:
			var cs := mats.compression_strength_mpa(str(pr["mat"]))
			if is_finite(cs) and cs > 0.0 and lim > 0.0:
				lim = minf(lim, cs)
		pr["strength_mpa"] = lim
		if lim > 0.0:
			any = true
			pr["times_bend"] = lim / float(best["sigma"])
			pr["times_bend_sep"] = pr["times_bend"]
			if float(pr["times_bend"]) < worst:
				worst = float(pr["times_bend"])
				out["decided_plate"] = int(pr["plate"])
	if not any:
		out["reason"] = "not calculated: no pulling strength is sourced for the body plates' material"
		return out
	out["state"] = OK
	out["times"] = worst
	out["sep_times"] = worst
	out["bend_times"] = worst
	out["decided_by"] = "in-plane load"
	out["fails_text"] = "in-plane load decides: %s N across the cut (%s) and %s N.m in its own plane, %s MPa in %s against its %s MPa (%s)" % [_n0(absf(float(best["n"]))),
		"pressing" if compress else "pulling", _n2(float(out["m_nm"])), _n0(float(best["sigma"])), ReadyToCut.plate_label(doc, int(out["decided_plate"])).to_lower(),
		_n0(float(_plate_entry(out, int(out["decided_plate"]))["strength_mpa"])), BASIS_TEXT[INPLANE]]
	return out


static func _plate_entry(sec: Dictionary, plate: int) -> Dictionary:
	for pr in sec["plates"]:
		if int(pr["plate"]) == plate:
			return pr
	return {"strength_mpa": NAN}


## The standoff tie of an in-plane push (INPLANE_TIE_TEXT): the whole push shared by every drawn standoff, each a post clamped both ends. Same dict as `tie_check`.
static func inplane_tie(doc: AirframeDocument, mats: FrameMaterials, loads: Dictionary) -> Dictionary:
	var out := {"state": TIE_NOT_CALCULATED, "times": NAN, "n": 0, "force_n": NAN, "each_n": NAN, "screw_n": NAN, "screw_times": NAN, "post_mpa": NAN,
		"post_strength_mpa": NAN, "post_times": NAN, "text": "", "upper_bound": true}
	if heights_assumed(doc):
		out["text"] = "Plates tied: not calculated (the plate heights and standoff length are generated, not drawn or published)."
		return out
	var posts := FrameHardware.standoffs(doc)
	if posts.is_empty():
		out["text"] = "Plates tied: not calculated (no standoffs drawn)."
		return out
	var total := 0.0
	for pt in loads["points"]:
		total += (pt["fv"] as Vector2).length()
	var each := total / float(posts.size())
	out["force_n"] = total
	out["each_n"] = each
	out["n"] = posts.size()
	var worst_screw := INF
	var worst_post := INF
	for p in posts:
		var pc := post_check(doc, mats, p, each)
		if str(pc["err"]) != "":
			out["text"] = "Plates tied: not calculated (%s)." % str(pc["err"])
			return out
		if not out.has("post_list"):
			out["post_list"] = []
		(out["post_list"] as Array).append({"at": Vector2(float(p["position_mm"][0]), float(p["position_mm"][1])), "times": float(pc["post_times_clamped"]),
			"pinned": float(pc["post_times_pinned"]), "mpa": float(pc["post_mpa_clamped"]), "mpa_pinned": float(pc["post_mpa_pinned"]), "length_mm": float(p.get("length_mm", 0.0))})
		out["screw_n"] = pc["screw_n"]
		out["post_mpa"] = pc["post_mpa"]
		out["post_mpa_clamped"] = pc["post_mpa_clamped"]
		out["post_times_clamped"] = minf(float(out.get("post_times_clamped", INF)), float(pc["post_times_clamped"]))
		out["post_mpa_pinned"] = pc["post_mpa_pinned"]
		out["post_times_pinned"] = minf(float(out.get("post_times_pinned", INF)), float(pc["post_times_pinned"]))
		out["post_strength_mpa"] = pc["strength"]
		out["post_strength_text"] = pc["strength_text"]
		worst_screw = minf(worst_screw, float(pc["screw_times"]))
		worst_post = minf(worst_post, float(pc["post_times"]))
	var worst := minf(worst_screw, worst_post)
	out["screw_times"] = worst_screw
	out["post_times"] = worst_post
	out["times"] = worst
	out["state"] = TIE_HOLDS if worst >= 1.0 else TIE_FAILS
	out["text"] = "Standoff tie, %s: %s N crosses %d standoff%s, %s N each; screw shear %s, standoff sway %s MPa (%s) against %s (%s; worst case %s, one end pinned, M = F L: %s MPa, %s, not deciding)." % [
		INPLANE_TIE_TEXT, _n0(total), posts.size(), "" if posts.size() == 1 else "s", _n0(each), PushCases.times_over_text(worst_screw), _n0(float(out["post_mpa"])), POST_ENDS,
		str(out["post_strength_text"]), PushCases.times_over_text(worst_post), POST_WORST, _n0(float(out["post_mpa_pinned"])), PushCases.times_over_text(float(out["post_times_pinned"]))]
	return out


## The arm root held between the plates at a cut, on the cut's own basis: `{times, plate, by, name, text}` or {} when none is held there. Bending:
## its plate figure on the cut's basis. Twisting: separate, tied, or tied capped by the tie (CAPACITY_RULE), as the cut's twist verdict.
static func _arm_root(sec: Dictionary) -> Dictionary:
	var best := {}
	var tw: Dictionary = sec.get("twist", {})
	var td: Dictionary = tw.get("tied", {})
	for pr in sec["plates"]:
		if not bool(pr.get("arm", false)):
			continue
		# THE TIE RULE ON THE ROOT ITS OWN WAY (item 7f): below the load the tie gives way at, the section acts tied and the held root is not a
		# free strip, so where a tie fails the root's figure is max(min(its tied figure, the tie's), its separate figure), whatever basis the
		# body plates' own figure fell on. Never its separate figure alone while the tie still holds above it.
		var bend_t := float(pr["times_bend"])
		var btie := float((sec.get("tie", {}) as Dictionary).get("times", NAN))
		if str((sec.get("tie", {}) as Dictionary).get("state", "")) == TIE_FAILS and not is_nan(float(pr["times_bend_tied"])) and not is_nan(btie):
			bend_t = maxf(minf(float(pr["times_bend_tied"]), btie), float(pr["times_bend_sep"]))
		var cands: Array = [[bend_t, "bending"]]
		if str(tw.get("state", "")) == OK:
			var tt := NAN
			var arm_tied := float(td.get("arm_times", NAN))
			var tie_tw := float(tw.get("tie_times", NAN))
			if str(tw.get("basis", "")) == TIED:
				tt = arm_tied
			elif not is_nan(tie_tw) and not is_nan(arm_tied):
				tt = maxf(minf(arm_tied, tie_tw), float(pr["times_twist"]))
			else:
				tt = float(pr["times_twist"])
			cands.append([tt, "twisting"])
		for c in cands:
			if not is_nan(float(c[0])) and (best.is_empty() or float(c[0]) < float(best["times"])):
				best = {"times": float(c[0]), "plate": int(pr["plate"]), "by": str(c[1])}
	if best.is_empty() or is_inf(float(best["times"])):
		return {}
	best["name"] = "Arm root held between the body plates, %s" % str(sec["name"]).trim_prefix("Body ").get_slice(" (", 0)
	best["text"] = "the arm root held between the plates here reads %s times (%s): it is the arm's part, named as its own place (%s)" % [
		PushCases.times_number(float(best["times"])), str(best["by"]), str(best["name"])]
	return best


const TWIST_SRC := "Vlasov mixed torsion of an open section as set out in AISC Design Guide 9, Torsional Analysis of Structural Steel Members (Seaburg and Carter, 2003): eq. 3.1 T = G J theta' - E Cw theta''', eq. 3.5 Cw = I_y h^2 / 4 (I_f h^2 / 2 for one flange pair), eq. 3.6 a = sqrt(E Cw / G J) (here lambda = 1 / a), warping normal stress E W_n theta'', warping shear E S_w theta''' / t, St Venant shear from G theta', and the stresses added at the flange tips by eqs. 4.8a and 4.9a (https://user.eng.umd.edu/~ccfu/ref/Design-Guide-9-torsion.pdf); the plates' G from the NCAMP in-plane shear modulus (data/materials.json)"
const TWIST_MODEL := "Tied: the plates are the flanges of an open section and the standoffs its web (Vlasov mixed torsion, AISC Design Guide 9). Over the span between the two rows of arm roots the torque is taken as varying in a straight line between its values at the two root cuts (the aircraft's own turning inertia, spread along the body), and both root rows are taken as fully held against warping (the stiff bound: Design Guide 9, appendix C.2, says full warping restraint is harder to reach than it looks). The torque splits into each plate's own St Venant twist and the opposite in-plane bending of the plates (bimoment); bending and warping stresses are added at the plate edges. The standoffs must carry each plate's in-plane shear at each end and its change along the span, checked as the bending tie is (screw shear, standoff sway). Every standoff in each half of the span counts, inside the span too; the stretch from a root row to its nearest standoff has no web and the plates' own bending carries it. Each standoff, screwed through both plates, is checked as a post clamped at both ends (M = F L / 2) against its yield strength; one end pinned (M = F L) is shown as the worst case if a standoff end works loose, never deciding. Separate: each plate twists on its own (Roark's solid-rectangle series). Where the tie holds the tied figure decides; where it gives way the figure is the larger of the tied figure capped at the tie's figure and the separate figure; where no standoff stands in a half of the span the separate figure decides."
const TWIST_WHY := TWIST_MODEL
const TWIST_EPS_NM := 1.0e-6


## A cut's twist verdict: `{state, basis, times, sep_times, tied_times, plate, t_nm, tau_mpa, shear_mpa, borrowed, tied, tie, text}`. The tied
## figure (`tied_twist`) decides where its standoff tie holds; where the tie fails or nothing stands beyond a root row the plates twist apart and
## the separate figure decides; where the tie cannot be checked (generated heights, no sourced modulus) the separate figure is a lower bound only:
## at or above 1x it passes, below it the twist is not calculated (grey), never a Fail, as bending's one-bound rule.
static func _twist_verdict(doc: AirframeDocument, mats: FrameMaterials, sec: Dictionary, loads: Dictionary, tw: Dictionary) -> Dictionary:
	tw["basis"] = SEPARATE
	tw["times"] = NAN
	tw["tied_times"] = NAN
	tw["tied"] = {}
	tw["tie"] = {"state": TIE_NOT_CALCULATED, "times": NAN, "text": ""}
	# A twist of rounding size (the centre is a mean of motor ends: about 1e-5 mm off) is no twist.
	if absf(float(tw["t_nm"])) <= TWIST_EPS_NM * (1.0 + absf(float(sec["m_nm"]))):
		tw["state"] = NO_LOAD
		tw["sep_times"] = INF
		tw["times"] = INF
		tw["text"] = "no twist reaches this cut"
		return tw
	if int(tw["plate"]) < 0:
		tw["sep_times"] = NAN
		tw["text"] = "not calculated: no shear strength is sourced for the plates"
		return tw
	var tied := tied_twist(doc, mats, sec["plates"], loads, sec["p0"], sec["u"])
	tw["tied"] = tied
	tw["tie"] = tied["tie"]
	tw["tied_times"] = float(tied["times"]) if bool(tied["ok"]) else NAN
	var sep_txt := "separate %s times" % PushCases.times_number(float(tw["sep_times"]))
	var tied_txt := "tied %s times" % PushCases.times_number(float(tw["tied_times"])) if bool(tied["ok"]) else "tied not calculated (%s)" % str(tied["reason"])
	match str(tied["tie"]["state"]):
		TIE_HOLDS:
			tw["state"] = OK
			tw["basis"] = TIED
			tw["times"] = float(tied["times"])
			tw["plate"] = int(tied["plate"])
			tw["text"] = "%s (the standoff tie holds); %s" % [tied_txt, sep_txt]
		TIE_FAILS:
			# THE CAPACITY RULE (CAPACITY_RULE): the tie carries the twist up to the load it gives way at.
			var tie_t := float(tied["tie"]["times"])
			var cap := capacity(float(tw["tied_times"]), tie_t, float(tw["sep_times"]), false)
			tw["state"] = OK
			tw["basis"] = cap["basis"]
			tw["times"] = float(cap["times"])
			tw["tie_times"] = tie_t
			if str(cap["basis"]) == TIE_LIMITED:
				tw["plate"] = int(tied["plate"])
			tw["text"] = "%s times: the standoff tie gives way at %s times; %s; %s. Rule: %s" % [
				PushCases.times_number(float(cap["times"])), PushCases.times_number(tie_t), tied_txt, sep_txt, CAPACITY_RULE]
		TIE_NONE:
			tw["state"] = OK
			tw["times"] = float(tw["sep_times"])
			tw["text"] = "%s (nothing holds the plates against warping); %s" % [sep_txt, tied_txt]
		_:
			if stacked(sec["plates"]) and float(tw["sep_times"]) < 1.0:
				tw["state"] = NOT_CALCULATED
				tw["text"] = "not calculated: only the separate-plates limit is known (%s, a lower bound) because %s" % [sep_txt, str(tied["reason"])]
			else:
				tw["state"] = OK
				tw["times"] = float(tw["sep_times"])
				tw["text"] = "%s (a lower bound; %s)" % [sep_txt, tied_txt]
	return tw


static func shear_modulus(mats: FrameMaterials, mat_id: String) -> float:
	if mats == null:
		return NAN
	var g := mats.shear_modulus_gpa(mat_id)
	if not is_finite(g):
		g = mats.shear_modulus_gpa(mat_id, "0/90")
	return g if is_finite(g) and g > 0.0 else NAN


## Which row of arm roots a coordinate `a` along `axis` names, in words.
static func _row_word(axis: Vector2, a: float) -> String:
	var pt := axis * a
	if absf(axis.y) > absf(axis.x):
		return "front" if pt.y < 0.0 else "back"
	return "left" if pt.x < 0.0 else "right"


## The twisting moment (N.m, signed) at a root row: the moment about the body's length of the motor-end pushes beyond it. `out_side` -1 for the
## row at the low end of the span (its outboard side is the low side), +1 at the high end, where the low-side moment is minus the outboard one
## (the whole push, inertia included, is in balance).
static func _row_torque(loads: Dictionary, at: Vector2, u: Vector2, out_side: float) -> float:
	var nrm := Vector2(-u.y, u.x)
	var t := 0.0
	for pt in loads["points"]:
		var r: Vector2 = pt["at"] - at
		if r.dot(nrm) * out_side > 0.0:
			t += float(pt["f"]) * r.dot(u) * 1.0e-3
	return t if out_side < 0.0 else -t


## THE TIED TWIST of a cut (Vlasov mixed torsion, TWIST_SRC / TWIST_MODEL). The body between its two rows of arm roots (span L along the cut's
## normal) is an open section: the plates the flanges, the standoffs the web. Per plate i, from its strips along the cut: its in-plane second
## moment I_f,i about its own middle, its edge distance c_i and the first moment of half of it Q_i; its height d_i from the shear centre
## z_s = sum E I_f z / sum E I_f. Then
##   G J = sum G_i K_i (Roark per strip),  E Cw = sum E_i d_i^2 I_f,i (two equal plates h apart: E I_f h^2 / 2),  lambda = sqrt(G J / E Cw)
##   T(z) = T0 + (T1 - T0) z / L, both ends held against warping (theta' = 0):
##   theta' = T / G J + A cosh(lambda z) + B sinh(lambda z), A = -T0 / G J, B = -(T1 / G J + A cosh(lambda L)) / sinh(lambda L)
##   St Venant T_sv = G J theta';  warping T_w = T - T_sv;  sigma_w,i = E_i |d_i| c_i |theta''|;  tau_w,i = E_i |d_i| (Q_i / t_i) |theta'''|
## and at the cut the plate's bending stress (its basis) is added to sigma_w, its St Venant shear (Roark, its share of T_sv) to tau_w.
## `{ok, reason, times, plate, l_mm, z_mm, lambda_per_m, t0_nm, t1_nm, t_nm, t_sv_nm, t_w_nm, gj, ecw, per_plate: [...], tie}`.
static func tied_twist(doc: AirframeDocument, mats: FrameMaterials, plates: Array, loads: Dictionary, p0: Vector2, u: Vector2) -> Dictionary:
	var out := {"ok": false, "reason": "", "times": NAN, "plate": -1, "l_mm": NAN, "z_mm": NAN, "lambda_per_m": NAN, "t0_nm": NAN, "t1_nm": NAN, "t_nm": NAN,
		"t_sv_nm": NAN, "t_w_nm": NAN, "gj": NAN, "ecw": NAN, "per_plate": [], "tie": {"state": TIE_NOT_CALCULATED, "times": NAN, "text": ""}}
	var axis := Vector2(-u.y, u.x)
	if heights_assumed(doc):
		return _tt_none(out, "the plate heights and standoff length are generated, not drawn or published")
	var rows: Array = []
	for p in doc.plates:
		if str(p.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		var h := ArmClamp.hold(doc, p)
		if not bool(h.get("ok", false)):
			continue
		var a: float = (h["clamp"] as Vector2).dot(axis)
		if not rows.any(func(x): return absf(float(x) - a) < 1.0):
			rows.append(a)
	if rows.size() < 2:
		return _tt_none(out, "fewer than two rows of arm roots along the body")
	var a0: float = rows.min()
	var a1: float = rows.max()
	var l_mm := a1 - a0
	var zc := p0.dot(axis) - a0
	out["l_mm"] = l_mm
	out["z_mm"] = zc
	if zc < -0.01 or zc > l_mm + 0.01:
		return _tt_none(out, "the cut lies outside the span between the arm roots")
	var t0 := _row_torque(loads, p0 + axis * (a0 - p0.dot(axis) + NUDGE_MM), u, -1.0)
	var t1 := _row_torque(loads, p0 + axis * (a1 - p0.dot(axis) - NUDGE_MM), u, 1.0)
	out["t0_nm"] = t0
	out["t1_nm"] = t1
	# The section, plate by plate (SI).
	var fl: Array = []
	var sum_ei := 0.0
	var sum_eiz := 0.0
	var gj := 0.0
	for pr in plates:
		var e := float(pr["e_gpa"]) * 1.0e9
		var g := float(pr.get("g_gpa", NAN)) * 1.0e9
		if not (e > 0.0) or not is_finite(g):
			return _tt_none(out, "no in-plane shear modulus is sourced for %s" % ReadyToCut.plate_label(doc, int(pr["plate"])).to_lower())
		var t := float(pr["t_mm"]) * 1.0e-3
		var w_sum := 0.0
		var wx := 0.0
		for sg in pr["segs"]:
			var w := (float(sg[1]) - float(sg[0])) * 1.0e-3
			w_sum += w
			wx += w * (float(sg[0]) + float(sg[1])) * 0.5e-3
		if w_sum <= 0.0:
			continue
		var xb := wx / w_sum
		var i_f := 0.0
		var c := 0.0
		var q := 0.0
		var k := 0.0
		for sg in pr["segs"]:
			var lo := float(sg[0]) * 1.0e-3 - xb
			var hi := float(sg[1]) * 1.0e-3 - xb
			var w := hi - lo
			i_f += t * (w * w * w / 12.0 + w * pow((lo + hi) * 0.5, 2.0))
			c = maxf(c, maxf(absf(lo), absf(hi)))
			if hi > 0.0:
				var l2 := maxf(lo, 0.0)
				q += t * (hi * hi - l2 * l2) * 0.5
			k += torsion_k_m4(w, t)
		gj += g * k
		sum_ei += e * i_f
		sum_eiz += e * i_f * float(pr["z_mm"]) * 1.0e-3
		fl.append({"pr": pr, "e": e, "g": g, "t": t, "i_f": i_f, "c": c, "q": q, "k": k, "z": float(pr["z_mm"]) * 1.0e-3})
	if fl.is_empty() or sum_ei <= 0.0 or gj <= 0.0:
		return _tt_none(out, "no material at the cut")
	var zs := sum_eiz / sum_ei
	var ecw := 0.0
	for f in fl:
		f["d"] = float(f["z"]) - zs
		ecw += float(f["e"]) * pow(float(f["d"]), 2.0) * float(f["i_f"])
	if ecw <= 0.0:
		return _tt_none(out, "the plates sit at one height, so nothing resists warping")
	out["gj"] = gj
	out["ecw"] = ecw
	var lam := sqrt(gj / ecw)
	out["lambda_per_m"] = lam
	var big_l := l_mm * 1.0e-3
	var aa := -t0 / gj
	var bb := -(t1 / gj + aa * cosh(lam * big_l)) / sinh(lam * big_l)
	var t_at := func(zz: float) -> float: return t0 + (t1 - t0) * zz / big_l
	var tsv_at := func(zz: float) -> float: return gj * (float(t_at.call(zz)) / gj + aa * cosh(lam * zz) + bb * sinh(lam * zz))
	var z := clampf(zc, 0.0, l_mm) * 1.0e-3
	var th2 := (t1 - t0) / (big_l * gj) + lam * (aa * sinh(lam * z) + bb * cosh(lam * z))
	var th3 := lam * lam * (aa * cosh(lam * z) + bb * sinh(lam * z))
	var t_here := float(t_at.call(z))
	var t_sv := float(tsv_at.call(z))
	out["t_nm"] = t_here
	out["t_sv_nm"] = t_sv
	out["t_w_nm"] = t_here - t_sv
	var worst := INF
	for f in fl:
		var pr: Dictionary = f["pr"]
		var sig_w := float(f["e"]) * absf(float(f["d"])) * float(f["c"]) * absf(th2) * 1.0e-6
		var tau_w := float(f["e"]) * absf(float(f["d"])) * float(f["q"]) / float(f["t"]) * absf(th3) * 1.0e-6
		var tau_sv := 0.0
		for sg in pr["segs"]:
			var w := (float(sg[1]) - float(sg[0])) * 1.0e-3
			tau_sv = maxf(tau_sv, ArmTwist.rect_tau_pa(w, float(f["t"]), absf(t_sv) * float(f["g"]) * torsion_k_m4(w, float(f["t"])) / gj) * 1.0e-6)
		# The plates are tied in this figure, so the bending added is the TIED bending stress (never the separate one beside a tied twist).
		var sig_b := float(pr.get("sigma_tied_mpa", NAN))
		if is_nan(sig_b):
			sig_b = float(pr.get("sigma_mpa", 0.0))
		var sig := sig_b + sig_w
		var tau := tau_sv + tau_w
		var ts := float(pr["strength_mpa"]) / sig if sig > 0.0 and float(pr["strength_mpa"]) > 0.0 else INF
		var tt := float(pr["shear_mpa"]) / tau if tau > 0.0 and is_finite(float(pr["shear_mpa"])) else INF
		var ti := minf(ts, tt)
		(out["per_plate"] as Array).append({"plate": int(pr["plate"]), "sigma_w_mpa": sig_w, "sigma_bend_mpa": sig_b, "tau_w_mpa": tau_w,
			"tau_sv_mpa": tau_sv, "times_normal": ts, "times_shear": tt, "times": ti, "d_mm": float(f["d"]) * 1.0e3, "i_f_mm4": float(f["i_f"]) * 1.0e12})
		if bool(pr.get("arm", false)):
			if ti < float(out.get("arm_times", INF)):
				out["arm_times"] = ti
				out["arm_plate"] = int(pr["plate"])
		elif ti < worst:
			worst = ti
			out["plate"] = int(pr["plate"])
	out["times"] = worst
	out["ok"] = true
	out["tie"] = _twist_tie(doc, mats, fl, ecw, axis, a0, a1, big_l, t_at, tsv_at)
	return out


static func _tt_none(out: Dictionary, why: String) -> Dictionary:
	out["reason"] = why
	out["tie"] = {"state": TIE_NOT_CALCULATED, "times": NAN, "text": "Twist tie: not calculated (%s)." % why}
	return out


## The standoffs' share of the tied twist. The plates above the standoffs carry an in-plane shear V(z) = T_w(z) sum (E d I_f) / E Cw (two equal
## plates: T_w / h). Into each half of the span it has to come through that half's standoffs: its end value (at the root row, with nothing
## else holding the plate there) plus its change to mid-span. A half with no standoff at or beyond its root row cannot hold the plates against
## warping: "none", the plates twist apart. Each standoff is checked by `post_check` (screw shear, standoff sway).
static func _twist_tie(doc: AirframeDocument, mats: FrameMaterials, fl: Array, ecw: float, axis: Vector2, a0: float, a1: float, big_l: float, t_at: Callable, tsv_at: Callable) -> Dictionary:
	var out := {"state": TIE_NOT_CALCULATED, "times": NAN, "text": "", "halves": []}
	var posts := FrameHardware.standoffs(doc)
	if posts.is_empty():
		out["text"] = "Twist tie: not calculated (no standoffs drawn)."
		return out
	var z_hi := -INF
	for p in posts:
		z_hi = maxf(z_hi, float(p.get("z_mm", 0.0)) + float(p.get("length_mm", 0.0)) * 0.5)
	var share := 0.0
	for f in fl:
		if float(f["z"]) * 1.0e3 >= z_hi - 0.01:
			share += float(f["e"]) * float(f["d"]) * float(f["i_f"])
	share /= ecw
	if share == 0.0:
		out["text"] = "Twist tie: not calculated (no plate sits above the standoffs at this cut)."
		return out
	var v_at := func(zz: float) -> float: return absf((float(t_at.call(zz)) - float(tsv_at.call(zz))) * share)
	var mid := (a0 + a1) * 0.5
	var worst := INF
	var parts: Array = []
	for half in [0, 1]:
		var root := a0 if half == 0 else a1
		var z_end := 0.0 if half == 0 else big_l
		var f_half := float(v_at.call(z_end)) + absf(float(v_at.call(z_end)) - float(v_at.call(big_l * 0.5)))
		# EVERY STANDOFF IN THE HALF COUNTS (item 7e): one inboard of the root row, inside the span, still carries the couple between the
		# plates; only the stretch from the root to the nearest post has no web, and the plates' own bending carries it (said on the row).
		var mine: Array = []
		var gap := INF
		for p in posts:
			var pa := Vector2(float(p["position_mm"][0]), float(p["position_mm"][1])).dot(axis)
			if (half == 0 and pa <= mid + 0.5) or (half == 1 and pa >= mid - 0.5):
				mine.append(p)
				gap = minf(gap, maxf(0.0, (pa - root) if half == 0 else (root - pa)))
		var word := _row_word(axis, root)
		if mine.is_empty() and f_half > 1.0e-9:
			out["state"] = TIE_NONE
			out["text"] = "Twist tie: no standoff stands in the %s half of the span, so nothing holds the plates against warping there (%s N would have to cross); the plates twist apart and the separate figure is used." % [word, _n0(f_half)]
			return out
		if mine.is_empty() or f_half <= 1.0e-9:
			continue
		var each := f_half / float(mine.size())
		var ws := INF
		var wp := INF
		var wpp := INF
		var pm := 0.0
		var pmp := 0.0
		var st_text := ""
		var where: Array = []
		var post_list: Array = []
		for p in mine:
			var pc := post_check(doc, mats, p, each)
			if str(pc["err"]) != "":
				out["text"] = "Twist tie: not calculated (%s)." % str(pc["err"])
				return out
			post_list.append({"at": Vector2(float(p["position_mm"][0]), float(p["position_mm"][1])), "times": float(pc["post_times_clamped"]),
				"pinned": float(pc["post_times_pinned"]), "mpa": float(pc["post_mpa_clamped"]), "mpa_pinned": float(pc["post_mpa_pinned"]), "length_mm": float(p.get("length_mm", 0.0))})
			ws = minf(ws, float(pc["screw_times"]))
			wp = minf(wp, float(pc["post_times"]))
			wpp = minf(wpp, float(pc["post_times_pinned"]))
			pm = maxf(pm, float(pc["post_mpa"]))
			pmp = maxf(pmp, float(pc["post_mpa_pinned"]))
			st_text = str(pc["strength_text"])
			where.append("%s, %s" % [_n0(float(p["position_mm"][0])), _n0(float(p["position_mm"][1]))])
		worst = minf(worst, minf(ws, wp))
		(out["halves"] as Array).append({"root": word, "force_n": f_half, "n": mine.size(), "each_n": each, "screw_times": ws, "post_times": wp, "post_mpa": pm,
			"post_mpa_clamped": pm, "post_times_clamped": wp, "post_mpa_pinned": pmp, "post_times_pinned": wpp, "gap_mm": gap, "at": where, "post_list": post_list, "strength_text": st_text})
		parts.append("%s half %s N over %d standoff%s (at %s mm; the nearest %s mm inboard of the root row), %s N each: screw shear %s times, standoff sway %s MPa (%s) against %s (%s times; worst case %s, one end pinned, M = F L: %s MPa, %s times, not deciding)" % [
			word, _n0(f_half), mine.size(), "" if mine.size() == 1 else "s", "; ".join(where), _n0(gap), _n0(each), PushCases.times_number(ws), _n0(pm), POST_ENDS,
			st_text, PushCases.times_number(wp), POST_WORST, _n0(pmp), PushCases.times_number(wpp)])
	if parts.is_empty():
		out["state"] = TIE_HOLDS
		out["times"] = INF
		out["text"] = "Twist tie: no in-plane shear reaches the standoffs."
		return out
	out["times"] = worst
	out["state"] = TIE_HOLDS if worst >= 1.0 else TIE_FAILS
	# THE BOUND, SAID (item 7d review): the force each half's standoffs are checked for is cautious twice over, and the row says so with the net
	# figure beside it. The verdict is left as it is: no source was found for how a sandwich of posts shares the end shear, so the bound stays.
	var net := absf(float(v_at.call(big_l * 0.5)))
	out["net_n"] = net
	out["text"] = "Twist tie: %s: %s. Cautious bound: both arm-root rows held fully against warping (the stiff case), and each half's standoffs carry the plate's in-plane shear at its root row plus its change to mid-span, shared equally; the net shear a half must pass to the plate is %s N." % [
		"; ".join(parts), "the tie holds, so the tied figure is used" if worst >= 1.0 else "the tie gives way at %s times the push, and %s" % [PushCases.times_number(worst), CAPACITY_RULE], _n0(net)]
	return out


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
	if str(sec["decided_by"]) == "twisting":
		var tw: Dictionary = sec["twist"]
		var held := ""
		if str(tw["basis"]) == TIE_LIMITED:
			held = ": the standoff tie gives way at %s times the push and the plates carry it tied up to there; rule: %s" % [PushCases.times_number(float(tw.get("tie_times", NAN))), CAPACITY_RULE]
		return "twisting decides: %s N.m of twist at the cut, %s in %s (%s%s)" % [_n2(float(sec["t_nm"])), PushCases.times_over_text(float(tw["times"])), plate,
			BASIS_TEXT[str(tw["basis"])], held]
	if str(sec["decided_by"]) == "the standoff tie":
		return "the standoff tie decides: %s N.m bending at the cut, the tie gives way at %s times the push (%s); rule: %s" % [_n2(float(sec["m_nm"])),
			PushCases.times_number(float(sec["times"])), BASIS_TEXT[str(sec["basis"])], CAPACITY_RULE]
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
		var pc := post_check(doc, mats, p, each)
		if str(pc["err"]) != "":
			out["text"] = "Plates tied: not calculated (%s)." % str(pc["err"])
			return out
		if not out.has("post_list"):
			out["post_list"] = []
		(out["post_list"] as Array).append({"at": Vector2(float(p["position_mm"][0]), float(p["position_mm"][1])), "times": float(pc["post_times_clamped"]),
			"pinned": float(pc["post_times_pinned"]), "mpa": float(pc["post_mpa_clamped"]), "mpa_pinned": float(pc["post_mpa_pinned"]), "length_mm": float(p.get("length_mm", 0.0))})
		out["screw_n"] = pc["screw_n"]
		out["post_mpa"] = pc["post_mpa"]
		out["post_mpa_clamped"] = pc["post_mpa_clamped"]
		out["post_times_clamped"] = minf(float(out.get("post_times_clamped", INF)), float(pc["post_times_clamped"]))
		out["post_mpa_pinned"] = pc["post_mpa_pinned"]
		out["post_times_pinned"] = minf(float(out.get("post_times_pinned", INF)), float(pc["post_times_pinned"]))
		out["post_strength_mpa"] = pc["strength"]
		out["post_strength_text"] = pc["strength_text"]
		worst_screw = minf(worst_screw, float(pc["screw_times"]))
		worst_post = minf(worst_post, float(pc["post_times"]))
	worst = minf(worst_screw, worst_post)
	out["screw_times"] = worst_screw
	out["post_times"] = worst_post
	out["times"] = worst
	out["state"] = TIE_HOLDS if worst >= 1.0 else TIE_FAILS
	out["text"] = "Standoff tie: %s N crosses %d standoff%s outboard of the cut, %s N each; screw shear %s, standoff sway %s MPa (%s) against %s (%s; worst case %s, one end pinned, M = F L: %s MPa, %s, not deciding): %s." % [
		_n0(force), out_posts.size(), "" if out_posts.size() == 1 else "s", _n0(each), PushCases.times_over_text(worst_screw), _n0(float(out["post_mpa"])), POST_ENDS,
		str(out["post_strength_text"]), PushCases.times_over_text(worst_post), POST_WORST, _n0(float(out["post_mpa_pinned"])), PushCases.times_over_text(float(out["post_times_pinned"])),
		"the tie holds, so the tied figure is used" if worst >= 1.0 else ("the tie FAILS at %s times the push; %s" % [PushCases.times_number(worst), CAPACITY_RULE])]
	return out


## One standoff and its screw carrying `each` N of shear between the plates: the screw in shear (ISO 898-1 via JointStrength) and the post
## swayed as a beam between the plates, sigma = M / Z, Z = pi (D^4 - d^4) / (32 D) (a hex post as its across-flats circle, the smaller).
## THE END CONDITION (user decision 2026-12-23, POST_ENDS_TEXT): two are worked out:
##   both ends clamped (fixed-guided, Roark table 8.1 case 1e): M = V L / 2 -- DECIDES (screwed through both plates);
##   one end clamped, the other pinned (Roark table 8.1 case 1a): M = V L -- the labelled worst case if an end works loose, never deciding.
## Pinned at both ends carries no sway at all, so it is not a case. Against the post material's YIELD strength (a post that yields no
## longer ties), read from the material's sourced `yield_strength` record; with none, the check is not calculated (never the tensile figure).
## `{err, screw_n, screw_times, post_mpa (= clamped, deciding), post_mpa_clamped, post_mpa_pinned (worst case), strength, strength_text, post_times,
## post_times_clamped, post_times_pinned, ends}`.
static func post_check(doc: AirframeDocument, mats: FrameMaterials, p: Dictionary, each: float) -> Dictionary:
	var out := {"err": "", "screw_n": NAN, "screw_times": NAN, "post_mpa": NAN, "post_mpa_clamped": NAN, "strength": NAN, "strength_text": "", "post_times": NAN,
		"post_times_clamped": NAN, "post_mpa_pinned": NAN, "post_times_pinned": NAN, "ends": POST_ENDS}
	var at := Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
	var screw := {}
	for h in FrameHardware.items_of_kind(doc, "screw"):
		if Vector2(float(h["position_mm"][0]), float(h["position_mm"][1])).distance_to(at) < 0.5:
			screw = h
			break
	if screw.is_empty():
		out["err"] = "a standoff has no screw drawn into it"
		return out
	var lim := JointStrength.shear_limit(float(screw.get("thread_d_mm", 0.0)), JointStrength.DEFAULT_CLASS)
	if not is_finite(float(lim["n"])):
		out["err"] = "no sourced shear strength for an M%s screw" % _mm(float(screw.get("thread_d_mm", 0.0)))
		return out
	out["screw_n"] = float(lim["n"])
	out["screw_times"] = float(lim["n"]) / each if each > 0.0 else INF
	var d_out := float(p.get("outer_d_mm", p.get("across_flats_mm", 0.0)))
	var d_in := float(p.get("bore_d_mm", 0.0))
	if d_out <= d_in:
		out["err"] = "a standoff's size is not known"
		return out
	var ys := post_yield(mats, str(p.get("material_id", "")))
	if not is_finite(float(ys["mpa"])):
		out["err"] = "no yield strength is sourced for the standoff's material (%s)" % str(p.get("material_id", ""))
		return out
	var strength := float(ys["mpa"])
	var z := PI * (pow(d_out, 4.0) - pow(d_in, 4.0)) / (32.0 * d_out)
	var length := float(p.get("length_mm", 0.0))
	var sigma := each * length / z
	var sigma_c := each * length * 0.5 / z
	# USER DECISION 2026-12-23: the standoff screwed through both plates is CLAMPED at both ends (M = F L / 2) and that decides;
	# one end pinned (M = F L) is kept only as the labelled worst case, "if a standoff end works loose", never deciding.
	out["post_mpa"] = sigma_c
	out["post_mpa_clamped"] = sigma_c
	out["post_mpa_pinned"] = sigma
	out["strength"] = strength
	out["strength_text"] = str(ys["text"])
	out["post_times"] = strength / sigma_c if sigma_c > 0.0 else INF
	out["post_times_clamped"] = out["post_times"]
	out["post_times_pinned"] = strength / sigma if sigma > 0.0 else INF
	return out


const POST_ENDS := "both ends clamped, M = F L / 2"
const POST_WORST := "if a standoff end works loose"
const POST_ENDS_TEXT := "standoff sway taken with the standoff screwed through both plates as clamped at both ends, M = F L / 2 (Roark's Formulas, table 8.1 case 1e), and that decides; one end pinned, M = F L (case 1a), is shown beside it as the worst case if a standoff end works loose, never deciding; against the post's yield strength"


## The yield strength a standoff is checked against: `{mpa, text}` from the material's sourced `yield_strength` record (NAN when none).
static func post_yield(mats: FrameMaterials, mat_id: String) -> Dictionary:
	if mats == null:
		return {"mpa": NAN, "text": ""}
	var r := mats.strength(mat_id, "yield_strength")
	if not is_finite(float(r.get("value", NAN))):
		return {"mpa": NAN, "text": ""}
	return {"mpa": float(r["value"]), "text": "%s MPa yield, %s (%s)" % [_n0(float(r["value"])), str(r.get("product", "")), str(r.get("source_url", ""))]}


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
	if bool(loads.get("inplane", false)):
		# The standoff tie of an in-plane push is one figure for the whole push; it rides on the first cut.
		(out[0] as Dictionary)["tie"] = inplane_tie(doc, mats, loads)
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
	if (case_id == PushCases.ONE_ARM or (case_id == CRASH_PROP and bool(loads.get("inplane", false)))) and bool(loads["known"]) and (loads["points"] as Array).size() > 1:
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
		var tw: Dictionary = sec.get("twist", {})
		if str(tw.get("state", "")) == OK and int(tw.get("plate", -1)) >= 0 and (out["plates"] as Dictionary).has(int(tw["plate"])):
			_lower(out["plates"], int(tw["plate"]), float(tw["times"]))
		# THE CUT'S DECIDING FIGURE (item 7d B) is on the plate it decided at, so the fill, the 3D plate and the first break read one figure. When it decided
		# at an arm root held between the body plates (inside the body, hidden under its plates on the map and in 3D), it is shown on the body plates that
		# hold that root at this cut, and the plate entry says so (`via`).
		var dp := int(sec.get("decided_plate", -1))
		if (out["plates"] as Dictionary).has(dp):
			_lower(out["plates"], dp, float(sec["times"]))
		var ar: Dictionary = sec.get("arm_root", {})
		if not ar.is_empty():
			for pr in sec["plates"]:
				if not bool(pr.get("arm", false)) and (out["plates"] as Dictionary).has(int(pr["plate"])):
					var before := float(out["plates"][int(pr["plate"])]["times"])
					_lower(out["plates"], int(pr["plate"]), float(ar["times"]))
					if float(out["plates"][int(pr["plate"])]["times"]) != before or is_nan(before):
						out["plates"][int(pr["plate"])]["via"] = "%s (%s), %s" % [str(ar["name"]), ReadyToCut.plate_label(doc, int(ar["plate"])).to_lower(), str(ar["by"])]
	for sp in out["spots"]:
		if str(sp["state"]) == OK or str(sp["state"]) == NO_LOAD:
			_lower(out["plates"], int(sp["plate"]), float(sp["times"]))
		elif str(sp["state"]) == FLAGGED:
			out["plates"][int(sp["plate"])]["flagged"] = true
	return out


## THE GOVERNING TIE (item 7f) of one push's cuts (`for_answer`'s result): the cut whose bending standoff tie has the lowest figure, never the tie of
## whichever cut decided the bending. `{times, name, tie}`, or {} when no cut's tie is checked. Stock 5in landing: across the front arm roots, 2 standoffs
## take 627 N, 314 N each, 275.3 MPa against 276 (1.0025x), below the middle cut's 1.435x.
static func governing_tie(res: Dictionary) -> Dictionary:
	var st := standoff_tie(res)
	if st.is_empty():
		return {}
	return {"times": float(st["times"]), "name": str(st["name"]), "tie": st["tie"], "standoff": st}


## THE ONE STANDOFF TIE FIGURE (item 8 fix): the weakest standoff sway over EVERY tie this push loads, the bending ties of every cut AND
## both halves of every tied-twist tie, each post clamped at both plates (M = F L / 2, deciding) against its yield strength. The Hardware
## tab's "Standoff bending" row, the body text's "weakest standoff tie", the first break and the standoff markers all read this one record.
## `{}` when no tie was worked out, else `{times, pinned, mpa, mpa_pinned, each_n, length_mm, strength_text, name (the cut), kind ("bending"
## or "twist"), at (the weakest post), posts: [{at, times}] (each post's weakest over every tie)}`.
static func standoff_tie(res: Dictionary) -> Dictionary:
	var best := {}
	var per := {}
	for sec in res.get("sections", []):
		var ties: Array = []
		var bt: Dictionary = sec.get("tie", {})
		if str(bt.get("state", "")) in [TIE_HOLDS, TIE_FAILS]:
			ties.append({"kind": "bending", "each": float(bt.get("each_n", NAN)), "list": bt.get("post_list", []), "text": str(bt.get("post_strength_text", "")), "src": bt})
		var tt: Dictionary = (sec.get("twist", {}) as Dictionary).get("tie", {})
		if str(tt.get("state", "")) in [TIE_HOLDS, TIE_FAILS]:
			for h in tt.get("halves", []):
				var hs: Dictionary = (h as Dictionary).duplicate()
				hs["state"] = TIE_HOLDS if minf(float(h["screw_times"]), float(h["post_times"])) >= 1.0 else TIE_FAILS
				ties.append({"kind": "twist", "each": float(h.get("each_n", NAN)), "list": h.get("post_list", []), "text": str(h.get("strength_text", "")), "src": hs})
		for t in ties:
			for pp in t["list"]:
				var key := "%.3f,%.3f" % [(pp["at"] as Vector2).x, (pp["at"] as Vector2).y]
				if not per.has(key) or float(pp["times"]) < float(per[key]["times"]):
					per[key] = {"at": pp["at"], "times": float(pp["times"])}
				if best.is_empty() or float(pp["times"]) < float(best["times"]):
					best = {"times": float(pp["times"]), "pinned": float(pp["pinned"]), "mpa": float(pp["mpa"]), "mpa_pinned": float(pp["mpa_pinned"]),
						"each_n": float(t["each"]), "length_mm": float(pp["length_mm"]), "strength_text": str(t["text"]), "name": str(sec["name"]),
						"kind": str(t["kind"]), "at": pp["at"], "tie": t["src"]}
	if best.is_empty():
		return {}
	best["posts"] = per.values()
	return best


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
			best = {"times": float(sec["times"]), "name": str(sec["name"]), "at": sec["p0"], "plate": int(sec.get("decided_plate", -1)), "spot": "", "fails_text": str(sec.get("fails_text", ""))}
		var ar: Dictionary = sec.get("arm_root", {}) if str(sec["state"]) == OK else {}
		if not ar.is_empty() and (best.is_empty() or float(ar["times"]) < float(best["times"])):
			best = {"times": float(ar["times"]), "name": str(ar["name"]), "at": sec["p0"], "plate": int(ar["plate"]), "spot": "", "fails_text": str(ar["text"])}
	for sp in result.get("spots", []):
		if str(sp["state"]) == OK and (best.is_empty() or float(sp["times"]) < float(best["times"])):
			best = {"times": float(sp["times"]), "name": str(sp["name"]), "at": sp["at"], "plate": int(sp["plate"]), "spot": str(sp["id"]),
				"fails_text": "Kt %s on %s MPa gross: peak %s MPa against the plate's %s MPa (%s)" % [_n2(float(sp.get("kt", NAN))), _n0(float(sp.get("nominal_mpa", NAN))),
					_n0(float(sp.get("peak_mpa", NAN))), _n0(float(sp.get("strength_mpa", NAN))), BASIS_TEXT.get(str(sp.get("basis", "")), "")] if sp.has("kt") else ""}
	return best


## The worst of every push (your own push left out) per section name and per spot id, each with `case` and `case_label`.
static func over_cases(doc: AirframeDocument, mats: FrameMaterials, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var secs := {}
	var bends := {}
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
			# Bending and twisting are each kept per cut over every push on their own (the push that bends a cut hardest need not twist it most).
			if str(sec["state"]) == OK and (not bends.has(sec["name"]) or float(sec["bend_times"]) < float(bends[sec["name"]]["bend_times"])):
				bends[sec["name"]] = sec
			if _twist_rank(sec) < INF and (not twists.has(sec["name"]) or _twist_rank(sec) < _twist_rank(twists[sec["name"]])):
				twists[sec["name"]] = sec
		for sp in res["spots"]:
			sp["case"] = str(id)
			sp["case_label"] = str(PushCases.LABELS.get(str(id), id))
			sp["upper"] = res["upper"]
			if not spots.has(sp["id"]) or _worse(sp, spots[sp["id"]]):
				spots[sp["id"]] = sp
	return {"sections": secs.values(), "bends": bends.values(), "spots": spots.values(), "twists": twists.values(), "reason": reason}


## A cut's twist, ranked for "worst": a calculated figure by itself; a grey one (lower bound only) after every calculated one, lowest first.
static func _twist_rank(sec: Dictionary) -> float:
	var tw: Dictionary = sec.get("twist", {})
	match str(tw.get("state", "")):
		OK: return float(tw["times"])
		NOT_CALCULATED:
			return 1.0e20 + float(tw["sep_times"]) if is_finite(float(tw.get("sep_times", NAN))) else INF
	return INF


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
