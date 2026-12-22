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
## centre takes the worse of its two sides; any other cut takes the side away from the centre. A sideways push bends the plates in their
## own plane, where they are 40 mm or more deep: that is not modelled, and says so.
##
## ## The cuts (`SECTIONS`)
##
## Two midline cuts through the centre (across: front half against back; along: left half against right) and one parallel cut through
## each row of arm hold points (`ArmClamp.hold` clamp: item 1's hold point). At a cut, each plate's material along the line is measured
## from the drawing (outline minus holes): strips of width w_i and thickness t. An arm plate whose root crosses the cut (held between
## the plates) counts too, and is checked there: the inboard part of an arm is otherwise not checked anywhere.
##
##   bending: the plates are taken to bend EACH ABOUT ITS OWN MIDDLE. The standoffs are a few pins, not a web, so they are not counted
##            as tying top and bottom into one deep beam (conservative: tied, the stress would be far lower). I = sum w_i t^3 / 12 over every
##            strip of every plate, and a plate of thickness t sees sigma = M (t/2) / I.
##   twist:   each strip as a solid rectangle, the torque shared by torsion constant K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)]
##            (a >= b half sides; Roark Table 10.1), and the shear in each strip from `ArmTwist.rect_tau_pa` (the same Roark series).
## Bending is checked against the plate material's pulling strength (`FrameMaterials.strength_mpa`, as the arms); twisting against its
## in-plane shear strength when sourced, or borrowed from another woven carbon under the same labelled rule as `ArmTwist`.
##
## ## Weak spots (`features`, `spot_check`)
##
## Every hole, slot and pocket (a closed hole contour) and every inside corner of the outline of a body plate. Each takes the local
## nominal bending stress at a cut through it (both directions; the worse is kept) times a stress concentration factor
##
##     Kt = 1 + 2 sqrt(a / rho)     Inglis (1913), the elliptical hole in a wide plate; a circular hole (a = rho) gives 3.
##
## a is half the feature's width across the stress (for an outline corner: how deep the notch is cut in, measured to the outline's convex
## hull) and rho the smallest corner radius the drawing has there (`ReadyToCut.corners`). Read as an UPPER ESTIMATE three ways, all said on
## every row: the far-field formula applied to the net-section stress, a tension figure applied to bending (bending factors are lower), and
## an isotropic factor applied to woven carbon (whose notch sensitivity is lower). rho = 0 (a sharp corner): the stress has no bound, so the
## spot is FLAGGED and never passes: "sharp: Kt not bounded, flagged". Twisting shear at a spot is not raised by a factor here.

const KT_SOURCE := "Inglis (1913), elliptical hole in a wide plate, Kt = 1 + 2 sqrt(a / rho); a circular hole gives 3 (en.wikipedia.org/wiki/Stress_concentration)"
const KT_CAVEAT := "Upper estimate: the wide-plate factor on the net-section stress, a pulling factor used for bending, and an isotropic factor on woven carbon (its notch sensitivity is lower)."
const SHARP := "sharp: Kt not bounded, flagged"
const SHARP_WHY := "A corner of zero radius has no bounded stress concentration (Inglis: as rho goes to 0 the peak stress has no limit), so no margin can be given and it cannot pass. Round it."
const SIDE_NOT_MODELLED := "not calculated: a sideways push bends the plates in their own plane, which is not modelled"
const NO_BODY := "not calculated: no body plates drawn"
const TUBE := "not calculated: a tube-armed frame's body is not modelled"
const MODEL_TEXT := "The arms' pushes taken at the motor ends, the weight at the centre (overstates the bending); each plate bends about its own middle, the standoffs not counted as tying the plates into one deep beam (overstates the stress); twisting by Roark's solid-rectangle series."
const SRC_BEND := "Beam bending sigma = M c / I with I = sum w t^3 / 12 of the plates bending separately (any strength-of-materials text)"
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


## Bending and twisting moment (N.m, magnitudes) at the cut through `p0` along `u` (plan mm).
static func cut_moments(loads: Dictionary, p0: Vector2, u: Vector2) -> Dictionary:
	var nrm := Vector2(-u.y, u.x)
	var dc: float = (loads["centre"] - p0).dot(nrm)
	var sides := [1.0, -1.0] if absf(dc) < 1.0e-6 else [-signf(dc)]
	var best := {"m_nm": 0.0, "t_nm": 0.0}
	for side in sides:
		var m := 0.0
		var t := 0.0
		for pt in loads["points"]:
			var r: Vector2 = pt["at"] - p0
			var d := r.dot(nrm)
			if d * float(side) <= 0.0:
				continue
			m += float(pt["f"]) * d * 1.0e-3
			t += float(pt["f"]) * r.dot(u) * 1.0e-3
		if absf(m) > float(best["m_nm"]) or (absf(m) == float(best["m_nm"]) and absf(t) > float(best["t_nm"])):
			best = {"m_nm": absf(m), "t_nm": absf(t)}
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
static func strips(plate: Dictionary, p0: Vector2, u: Vector2) -> PackedFloat64Array:
	var mat := intervals(AirframeDocument.plate_outline(plate), p0, u)
	for hole in AirframeDocument.plate_holes(plate):
		for cut in intervals(hole, p0, u):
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


## One cut across the body: `{name, p0, u, m_nm, t_nm, plates: [{plate, t_mm, strips, w_mm, sigma_mpa, tau_mpa, strength_mpa, shear_mpa,
## borrowed, times_bend, times_twist}], times, state, decided_by, reason, tag}`.
static func section(doc: AirframeDocument, mats: FrameMaterials, body: Array, loads: Dictionary, p0: Vector2, u: Vector2, name: String, held: Array = []) -> Dictionary:
	var out := {"name": name, "p0": p0, "u": u, "m_nm": 0.0, "t_nm": 0.0, "plates": [], "times": NAN, "state": NOT_CALCULATED, "decided_by": "", "decided_plate": -1, "reason": "",
		"tag": SourceTag.DERIVED}
	if not bool(loads.get("known", false)):
		out["reason"] = str(loads.get("reason", "not computed"))
		return out
	var mo := cut_moments(loads, p0, u)
	out["m_nm"] = mo["m_nm"]
	out["t_nm"] = mo["t_nm"]
	var i_total := 0.0
	var k_total := 0.0
	var any_body := false
	for idx in body + held:
		var plate: Dictionary = doc.plates[int(idx)]
		var t_mm := AirframeDocument.plate_thickness_mm(plate)
		var ws := strips(plate, p0, u)
		if ws.is_empty():
			continue
		any_body = any_body or body.has(idx)
		var w := 0.0
		for x in ws:
			w += x
			i_total += x * 1.0e-3 * pow(t_mm * 1.0e-3, 3.0) / 12.0
			k_total += torsion_k_m4(x * 1.0e-3, t_mm * 1.0e-3)
		var mat_id := doc.plate_material_id(plate)
		var sh := shear_limit(mats, mat_id)
		(out["plates"] as Array).append({"plate": int(idx), "t_mm": t_mm, "strips": ws, "w_mm": w, "sigma_mpa": 0.0, "tau_mpa": 0.0,
			"strength_mpa": mats.strength_mpa(mat_id) if mats != null else 0.0, "shear_mpa": sh["mpa"], "borrowed": sh["borrowed"], "times_bend": NAN, "times_twist": NAN, "arm": held.has(idx)})
	if not any_body:
		out["reason"] = "not calculated: no body plate crosses this line"
		return out
	if float(mo["m_nm"]) == 0.0 and float(mo["t_nm"]) == 0.0:
		out["state"] = NO_LOAD
		out["times"] = INF
		out["reason"] = "no push reaches this cut"
		return out
	var worst := INF
	var any := false
	for pr in out["plates"]:
		var t_m := float(pr["t_mm"]) * 1.0e-3
		pr["sigma_mpa"] = float(mo["m_nm"]) * t_m * 0.5 / i_total * 1.0e-6
		var tau := 0.0
		for x in pr["strips"]:
			var share := float(mo["t_nm"]) * torsion_k_m4(float(x) * 1.0e-3, t_m) / k_total
			tau = maxf(tau, ArmTwist.rect_tau_pa(float(x) * 1.0e-3, t_m, share))
		pr["tau_mpa"] = tau * 1.0e-6
		if float(pr["strength_mpa"]) > 0.0:
			any = true
			pr["times_bend"] = float(pr["strength_mpa"]) / float(pr["sigma_mpa"]) if float(pr["sigma_mpa"]) > 0.0 else INF
			if float(pr["times_bend"]) < worst:
				worst = float(pr["times_bend"])
				out["decided_by"] = "bending"
				out["decided_plate"] = int(pr["plate"])
		if is_finite(float(pr["shear_mpa"])):
			pr["times_twist"] = float(pr["shear_mpa"]) / float(pr["tau_mpa"]) if float(pr["tau_mpa"]) > 0.0 else INF
			if float(pr["times_twist"]) < worst:
				worst = float(pr["times_twist"])
				out["decided_by"] = "twisting"
				out["decided_plate"] = int(pr["plate"])
			if bool(pr["borrowed"]) and out["decided_by"] == "twisting":
				out["tag"] = SourceTag.ESTIMATE
	if not any:
		out["reason"] = "not calculated: no pulling strength is sourced for the body plates' material"
		return out
	out["state"] = OK
	out["times"] = worst
	return out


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


## Inglis' factor for half-width `a_mm` across the stress and tip radius `rho_mm`; INF for a sharp tip.
static func kt(a_mm: float, rho_mm: float) -> float:
	if rho_mm <= RADIUS_EPS_MM:
		return INF
	return 1.0 + 2.0 * sqrt(maxf(a_mm, 0.0) / rho_mm)


## One weak spot under a set of loads: `{id, name, plate, kind, at, state (ok/no_load/not_calculated/flagged), times, kt, nominal_mpa, peak_mpa,
## strength_mpa, dir ("across"/"along": the cut through it that is worse), reason, tag, formula}`.
static func spot_check(doc: AirframeDocument, mats: FrameMaterials, f: Dictionary, loads: Dictionary) -> Dictionary:
	var out := {"id": f["id"], "name": f["name"], "plate": f["plate"], "kind": f["kind"], "at": f["at"], "radius_mm": f["radius_mm"], "sharp": f["sharp"],
		"state": NOT_CALCULATED, "times": NAN, "kt": NAN, "nominal_mpa": 0.0, "peak_mpa": 0.0, "strength_mpa": 0.0, "dir": "", "reason": "", "tag": SourceTag.ESTIMATE,
		"source": KT_SOURCE, "formula": ""}
	var all_body := body_indices(doc)
	if not bool(loads.get("known", false)):
		out["reason"] = str(loads.get("reason", "not computed"))
		if bool(f["sharp"]):
			out["state"] = FLAGGED
			out["reason"] = SHARP
		return out
	var best := {}
	for dir in [[ACROSS, "across", float(f["half_u"])], [ALONG, "along", float(f["half_v"])]]:
		var sec := section(doc, mats, all_body, loads, f["at"], dir[0], "", arm_indices(doc))
		# The cut through a hole's centre runs through the hole; its net strips are what the nominal stress is on.
		var sigma := 0.0
		var strength := 0.0
		for pr in sec["plates"]:
			if int(pr["plate"]) == int(f["plate"]):
				sigma = float(pr["sigma_mpa"])
				strength = float(pr["strength_mpa"])
		if str(sec["state"]) == NOT_CALCULATED and (sec["plates"] as Array).is_empty():
			continue
		var k := kt(float(dir[2]), float(f["radius_mm"]))
		var cand := {"dir": dir[1], "kt": k, "a": float(dir[2]), "nominal": sigma, "strength": strength, "peak": sigma * k if is_finite(k) else INF}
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
	out["formula"] = "peak = Kt x sigma_nominal, Kt = 1 + 2 sqrt(a / rho) with a = %s mm, rho = %s mm" % [_mm(float(best["a"])), _mm(float(f["radius_mm"]))]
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
	out["state"] = OK
	out["times"] = float(best["strength"]) / float(best["peak"])
	return out


## Everything for one answer (the push chosen): `{known, reason, sections, spots, plates: {index: {state, times}}, upper}`.
static func for_answer(doc: AirframeDocument, mats: FrameMaterials, answer: Dictionary) -> Dictionary:
	var out := {"known": false, "reason": "", "sections": [], "spots": [], "plates": {}, "upper": false}
	if doc == null or body_indices(doc).is_empty():
		out["reason"] = NO_BODY
		return out
	for row in answer.get("arms", []):
		if str((row["arm"] as Dictionary).get("kind", "")) == "tube":
			out["reason"] = TUBE
			return out
	var loads := loads_of(answer)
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
		for pr in sec["plates"]:
			if bool(pr.get("arm", false)):
				continue
			var t := minf(float(pr["times_bend"]) if not is_nan(float(pr["times_bend"])) else INF, float(pr["times_twist"]) if not is_nan(float(pr["times_twist"])) else INF)
			if not is_nan(float(pr["times_bend"])) or not is_nan(float(pr["times_twist"])):
				_lower(out["plates"], int(pr["plate"]), t)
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
			best = {"times": float(sec["times"]), "name": str(sec["name"]), "at": sec["p0"], "plate": -1, "spot": ""}
	for sp in result.get("spots", []):
		if str(sp["state"]) == OK and (best.is_empty() or float(sp["times"]) < float(best["times"])):
			best = {"times": float(sp["times"]), "name": str(sp["name"]), "at": sp["at"], "plate": int(sp["plate"]), "spot": str(sp["id"])}
	return best


## The worst of every push (your own push left out) per section name and per spot id, each with `case` and `case_label`.
static func over_cases(doc: AirframeDocument, mats: FrameMaterials, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var secs := {}
	var spots := {}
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
		for sp in res["spots"]:
			sp["case"] = str(id)
			sp["case_label"] = str(PushCases.LABELS.get(str(id), id))
			sp["upper"] = res["upper"]
			if not spots.has(sp["id"]) or _worse(sp, spots[sp["id"]]):
				spots[sp["id"]] = sp
	return {"sections": secs.values(), "spots": spots.values(), "reason": reason}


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
