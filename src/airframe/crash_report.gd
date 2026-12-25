class_name CrashReport
extends RefCounted
## What a crash (`CrashCases.evaluate`) does to every part, ranked first to break first, and what to replace (frame work item 9). No UI.
##
## Every row REUSES the check the other tabs make, under the crash's own forces, so a figure here is the same figure the Arms, Joints, Body
## and Hardware tabs give for the same push:
##   - arms: `PushCases.apply` (through `evaluate_record`), one row per distinct arm that is pushed;
##   - arm in compression (nose and side hits only): the along-arm part of the hit, F cos phi, over the arm's smallest net section, ADDED to its
##     peak bending stress (an upper bound: the two may peak at different sections), against the material's compression strength
##     (materials.json, its lowest listed direction); not calculated where none is sourced;
##   - joints and motor screws: `JointStrength.for_case`. In a nose or side hit the motor screws pass the WHOLE in-plane push F into the arm,
##     not only its bending part F sin phi; each screw check is linear in that push, so the motor joint's figure is read at F: times x sin phi;
##   - body plates: `BodyPlates.for_answer`; standoffs: `HardwareStrength.for_answer` (both as on their tabs);
##   - camera cage: the camera's mass times the aircraft's deceleration, shared by the cage's screws (one per hole and slot of its side plates),
##     against the M2 screw's shear limit (`JointStrength.shear_limit`); only when the frame has a cage and the deceleration is known;
##   - battery strap: the pack's mass times the deceleration, shown; NO STRAP STRENGTH IS IN DATA, so it is not calculated;
##   - props: no prop strength or stiffness in data, not calculated.
## A calculated row below 1x is a Fail; a row that cannot be worked out is grey with its reason, never a figure.
##
## ## Order of failure, and the load path after the first break
##
## Calculated rows are ranked by times over, lowest first. Every load here grows in step with the one contact force (linear elastic parts,
## inertia loads from the deceleration that force makes), and every part checked sits on the path from the contact to the aircraft's mass.
## So THE RULE: the part with the lowest figure breaks first, at the moment the contact force reaches (its times) x (the crash force); the
## path through it then ends, and no part behind it ever carries more than that. Each other part is then at (its times) / (the first's times)
## (`after_times`, never below 1: it does not break in this hit). Parts tied with the first (within half a percent, `PushCases.verdict`'s
## "at its limit" band) break with it. What the rest of the energy does after that (a tumble, a second contact) is NOT worked out.

const PASS := "Pass"
const FAIL := "Fail"
const GREY := "not calculated"
const NONE := "not applicable"
## Ties with the first break: within this share of its figure (the same half percent `PushCases.verdict` calls "right at its limit").
const TIE := 0.005
const NO_STRAP := "not calculated: no battery strap strength is in data (the push on it is shown)"
const NO_PROP := "not calculated: no prop strength or stiffness is in data"
const NO_DECEL := "not calculated: the aircraft's deceleration is not known for this crash (in a landing the bottom plate touched first, or the case gives none)"


static func _row(id: String, part: String, kind: String, count: int, times: float, tag: String, note: String) -> Dictionary:
	var state := "ok" if not is_nan(times) else "not_calculated"
	return {"id": id, "part": part, "kind": kind, "count": count, "times": times, "state": state, "tag": tag, "note": note,
		"verdict": GREY if state != "ok" else (FAIL if times < 1.0 else PASS), "after_times": NAN, "breaks": false, "force_n": NAN,
		"spares_mass_g": NAN, "spares_tag": SourceTag.NOT_SOURCED}


static func _grey(id: String, part: String, kind: String, note: String, applicable := true) -> Dictionary:
	var r := _row(id, part, kind, 0, NAN, SourceTag.NOT_SOURCED, note)
	if not applicable:
		r["verdict"] = NONE
		r["state"] = "not_applicable"
	return r


## `{known, reason, case, rows (ranked), first (rows that break, [] when none), after_text, replace, check, decel_mps2}`.
static func of(document: AirframeDocument, materials: FrameMaterials, ctx: Dictionary, answer: Dictionary) -> Dictionary:
	var rec: Dictionary = answer.get("case", {})
	var out := {"known": bool(rec.get("known", false)), "reason": str(rec.get("reason", "")), "case": rec, "rows": [], "first": [],
		"after_text": "", "replace": [], "check": [], "decel_mps2": float(rec.get("slowing_mps2", NAN))}
	if not bool(out["known"]):
		return out
	var rows: Array = []
	var horizontal := str(rec.get("id", "")) in CrashCases.HORIZONTAL
	var spares := _arm_spares(document, materials, answer, ctx)
	# Arms.
	for i in (answer.get("arms", []) as Array).size():
		var row: Dictionary = answer["arms"][i]
		if not bool(row.get("pushed", true)) or float(row["force_n"]) <= 0.0:
			continue
		var res: Dictionary = row["result"]
		var model: Dictionary = row["arm"]
		var t := float(res["times"]) if bool(res.get("known", false)) and bool(res.get("strength_known", false)) else NAN
		var n := int(model.get("count", 1))
		var label := arms_label(model)
		var bend: String = {PushCases.SIDE: "bending sideways", PushCases.UP: "bending up", PushCases.DOWN: "bending down"}.get(str(rec.get("direction", "")), "bending")
		var r := _row("arm:%d" % i, "%s, %s" % [label, str(res.get("where", ""))], "arm", n, t,
			PushCases.tier_tag(str(res.get("tier", ""))), "%s at %s N at the motor end" % [bend, str(roundi(float(row["force_n"])))] if not is_nan(t) else str(res.get("reason", "not calculated")))
		r["force_n"] = float(row["force_n"])
		_spares_onto(r, spares)
		rows.append(r)
		var axial_n := float((rec.get("axial", []) as Array)[i]) if i < (rec.get("axial", []) as Array).size() else 0.0
		if horizontal and axial_n > 0.0:
			rows.append(_compression(materials, document, model, res, axial_n, i, spares))
	# Joints and motor screws.
	var found := JointStrength.find(document) if document != null else {}
	var joints: Array = JointStrength.for_case(document, materials, found, answer, ctx) if document != null and materials != null else []
	var sin_of := _sin_by_tip(document, answer) if horizontal and str(rec.get("id", "")) != CrashCases.PROP_HIT else {}
	var on_path := _pushed_tips(answer)
	for j in joints:
		var jr: Dictionary = j
		# A joint on an arm this crash does not push carries nothing of it: not on the path, not listed.
		if jr.has("tip_mm") and not on_path.has(_tip_key(jr["tip_mm"])):
			continue
		var title := JointRings.title_of(jr)
		if str(jr["state"]) != "ok" or is_nan(float(jr["times"])):
			var gj := _grey("joint:%s" % str(jr["joint"]), title, "joint", "not calculated: %s" % str(jr.get("reason", "")).trim_prefix("not calculated: "))
			gj["joint_kind"] = str(jr["kind"])
			rows.append(gj)
			continue
		var t := float(jr["times"])
		var note := str((jr["worst"] as Dictionary).get("label", ""))
		if jr["kind"] == JointStrength.KIND_MOTOR and sin_of.has(_tip_key(jr.get("tip_mm", Vector2.ZERO))):
			var s := float(sin_of[_tip_key(jr["tip_mm"])])
			if s > 0.0 and is_finite(t):
				t *= s
				note += "; read at the whole push through the motor (x sin %.0f deg = %.3f)" % [rad_to_deg(asin(clampf(s, 0.0, 1.0))), s]
		if is_inf(t):
			continue
		var r := _row("joint:%s" % str(jr["joint"]), title, "joint", 1, t, str((jr["worst"] as Dictionary).get("tag", SourceTag.ESTIMATE)), note)
		r["replace_name"] = "%d x M%s screw%s" % [int(jr.get("bolts", 0)), FrameHardware._trim(float(jr.get("thread_d_mm", 0.0))), "s" if int(jr.get("bolts", 0)) != 1 else ""]
		r["replace_count"] = int(jr.get("bolts", 0))
		r["joint_kind"] = str(jr["kind"])
		rows.append(r)
	# Body plates and standoffs.
	var body := BodyPlates.for_answer(document, materials, answer) if document != null and materials != null else {}
	if not body.is_empty() and bool(body.get("known", false)):
		for sec in body.get("sections", []):
			if str(sec["state"]) == BodyPlates.OK and is_finite(float(sec["times"])):
				var r := _row("body:%s" % str(sec["name"]), str(sec["name"]), "body", 1, float(sec["times"]), SourceTag.DERIVED, str(sec.get("fails_text", "")))
				r["replace_name"] = "the body plate"
				rows.append(r)
		for sp in body.get("spots", []):
			if str(sp["state"]) == BodyPlates.OK and is_finite(float(sp["times"])):
				var r := _row("spot:%s" % str(sp["id"]), str(sp["name"]), "body", 1, float(sp["times"]), SourceTag.ESTIMATE, "")
				r["replace_name"] = "the body plate"
				rows.append(r)
	elif not body.is_empty():
		rows.append(_grey("body", "body plates", "body", str(body.get("reason", "not calculated"))))
	var hw := HardwareStrength.for_answer(document, materials, answer, body) if document != null and materials != null else {}
	var in_plane := horizontal and not (rec.get("inplane_points", []) as Array).is_empty()
	for c in hw.get("checks", []):
		if in_plane and str(c["id"]) == HardwareStrength.ID_BEND and str(c["state"]) == HardwareStrength.OK and is_finite(float(c["times"])):
			# IN-PLANE STANDOFF BENDING IS A BOUND HERE, NEVER DECIDING: it takes the WHOLE push through the standoffs (all of the mass on the
			# plate the arm roots are not held on). How the push really shares between the plates is not worked out, so the row is grey and
			# carries the bound, as the upper force bound is shown and never decides.
			var g := _grey("hw:%s" % str(c["id"]), "standoffs (%s)" % str(c["label"]).to_lower(), "hardware",
				"not calculated: at worst %s times, if all of the push passes through the standoffs; how it shares between the top and bottom plates is not known (%s)" % [
				PushCases.times_number(float(c["times"])), str(c.get("source", ""))])
			g["bound_times"] = float(c["times"])
			rows.append(g)
			continue
		if str(c["state"]) == HardwareStrength.OK and is_finite(float(c["times"])):
			var r := _row("hw:%s" % str(c["id"]), "standoffs (%s)" % str(c["label"]).to_lower(), "hardware", FrameHardware.standoffs(document).size(), float(c["times"]), str(c["tag"]), str(c.get("source", "")))
			r["replace_name"] = "standoffs"
			rows.append(r)
		elif str(c["state"]) != HardwareStrength.OK:
			rows.append(_grey("hw:%s" % str(c["id"]), "standoffs (%s)" % str(c["label"]).to_lower(), "hardware", str(c.get("reason", "not calculated"))))
	# Camera cage, battery strap, props.
	var decel := float(out["decel_mps2"])
	rows.append(_cage(document, ctx, decel, rec))
	rows.append(_strap(ctx, decel))
	var prop_note := NO_PROP
	if str(rec.get("touch", "")) == CrashCases.TOUCH_ARMS and float(rec.get("prop_radius_mm", -1.0)) > 0.0:
		prop_note += "; the props touch first in this hit, so check them"
	rows.append(_grey("props", "props", "prop", prop_note))
	out["rows"] = rank(rows)
	_after(out)
	return out


## Calculated rows by times over, lowest first (a stable order among equals), then grey rows, then rows that do not apply.
static func rank(rows: Array) -> Array:
	var calc: Array = []
	var grey: Array = []
	var none: Array = []
	for r in rows:
		match str(r["state"]):
			"ok": calc.append(r)
			"not_applicable": none.append(r)
			_: grey.append(r)
	calc.sort_custom(func(a, b): return float(a["times"]) < float(b["times"]))
	return calc + grey + none


## The load-path rule (see the header): which rows break, each other row's figure after the first break, and the replace list.
static func _after(out: Dictionary) -> void:
	var rows: Array = out["rows"]
	if rows.is_empty() or str(rows[0]["state"]) != "ok":
		out["after_text"] = "Nothing here could be worked out for this crash."
		return
	var t0 := float(rows[0]["times"])
	var first: Array = []
	for r in rows:
		if str(r["state"]) != "ok":
			continue
		if t0 < 1.0 and float(r["times"]) <= t0 * (1.0 + TIE):
			r["breaks"] = true
			first.append(r)
		r["after_times"] = float(r["times"]) / t0 if t0 < 1.0 else float(r["times"])
	out["first"] = first
	if first.is_empty():
		out["after_text"] = "Nothing breaks: the weakest part, %s, holds %s times over." % [str(rows[0]["part"]), PushCases.times_number(t0)]
	else:
		out["after_text"] = "Breaks first: %s, at %s of this crash's push. Once it breaks the path through it ends: no part behind it carries more than it did then, so every other part is at its own figure over %s and does not break in this hit. What the rest of the energy does next (a tumble, a second contact) is not worked out." % [
			str(first[0]["part"]), PushCases.times_number(t0), PushCases.times_number(t0)]
	# Every part that breaks is listed, one line per DIFFERENT part to buy: two checks on the same part (an arm in bending and in
	# compression) are one line, at the larger count; two different parts tied for first are two lines.
	var replace: Array = []
	var at := {}
	for r in first:
		var name := str(r.get("replace_name", r["part"]))
		var count := int(r.get("replace_count", r["count"]))
		if at.has(name):
			var e: Dictionary = replace[int(at[name])]
			e["count"] = maxi(int(e["count"]), count)
			e["what"] = "%s; %s" % [str(e["what"]), str(r["part"])]
			continue
		at[name] = replace.size()
		var what := str(r["part"])
		if r.has("replace_note"):
			what += " (%s)" % str(r["replace_note"])
		replace.append({"part": name, "what": what, "count": count,
			"spares_mass_g": float(r["spares_mass_g"]), "spares_tag": str(r["spares_tag"])})
	out["replace"] = replace
	var check: Array = []
	for r in rows:
		if str(r["state"]) == "not_calculated":
			check.append({"part": str(r["part"]), "why": str(r["note"])})
	out["check"] = check


## The along-arm part of a nose or side hit, added to the arm's bending stress, against the compression strength.
static func _compression(materials: FrameMaterials, document: AirframeDocument, model: Dictionary, res: Dictionary, axial_n: float, i: int, spares: Dictionary) -> Dictionary:
	var name := "%s, along %s length (compression with bending)" % [arms_label(model), "its" if int(model.get("count", 1)) == 1 else "their"]
	if str(model.get("kind", "")) != "plate" or document == null:
		return _grey("comp:%d" % i, name, "arm", "not calculated: only a plate arm's section is read here")
	var beam: ArmBeam = model["beam"]
	var mat := beam.material_id
	var best := {}
	for dir in materials.directions_of(mat, "compression_strength"):
		var s := materials.strength(mat, "compression_strength", str(dir))
		if s.has("value") and is_finite(float(s.get("value", NAN))) and (best.is_empty() or float(s["value"]) < float(best["value"])):
			best = s
	if best.is_empty():
		return _grey("comp:%d" % i, name, "arm", "not calculated: no compression strength is sourced for %s" % mat)
	var b_min := INF
	for b in beam.profile_b_m:
		b_min = minf(b_min, b)
	var area := b_min * beam.thickness_m
	if area <= 0.0 or not bool(res.get("known", false)):
		return _grey("comp:%d" % i, name, "arm", "not calculated: the arm's section is not known")
	var sigma := float(res.get("stress_mpa", 0.0)) + axial_n / area / 1.0e6
	var t := float(best["value"]) / sigma if sigma > 0.0 else INF
	var r := _row("comp:%d" % i, name, "arm", int(model.get("count", 1)), t, SourceTag.ESTIMATE,
		"%s N along the arm over %s mm2, plus %s MPa bending = %s MPa against %s MPa compression (%s)" % [str(roundi(axial_n)), str(snappedf(area * 1.0e6, 0.01)),
			str(snappedf(float(res.get("stress_mpa", 0.0)), 0.1)), str(snappedf(sigma, 0.1)), str(best["value"]), str(best.get("source", best.get("url", "materials.json")))])
	r["force_n"] = axial_n
	_spares_onto(r, spares)
	return r


static func _spares_onto(r: Dictionary, spares: Dictionary) -> void:
	r["replace_name"] = str(spares.get("name", "arm"))
	r["spares_mass_g"] = float(spares.get("mass_g", NAN))
	r["spares_tag"] = str(spares.get("tag", SourceTag.NOT_SOURCED))
	if spares.has("note"):
		r["replace_note"] = str(spares["note"])


## The arms a (split) model stands for, by where each stands: "front right and back right arms", "front left arm and 3 alike".
static func arms_label(model: Dictionary) -> String:
	var names: Array = []
	for tip in model.get("tips", []):
		names.append(ArmStrength._arm_name(tip))
	if names.is_empty():
		return "%s arm" % str(model.get("name", "arm"))
	if names.size() == 1:
		return "%s arm" % names[0]
	if names.size() == 2:
		return "%s and %s arms" % [names[0], names[1]]
	return "%s arm and %d alike" % [names[0], names.size() - 1]


static func _tip_key(p: Vector2) -> String:
	return "%d,%d" % [roundi(p.x * 10.0), roundi(p.y * 10.0)]


## The arm-end positions (keyed) of every arm this crash pushes.
static func _pushed_tips(answer: Dictionary) -> Dictionary:
	var out := {}
	for row in answer.get("arms", []):
		if bool(row.get("pushed", true)) and float(row["force_n"]) > 0.0:
			for tip in (row["arm"] as Dictionary).get("tips", []):
				out[_tip_key(tip)] = true
	return out


## sin phi per arm-end position (plan mm, keyed), for the motor-screw reading of a nose or side hit.
static func _sin_by_tip(document: AirframeDocument, answer: Dictionary) -> Dictionary:
	var out := {}
	var rec: Dictionary = answer["case"]
	var d := CrashCases.direction_of(str(rec["id"]))
	for row in answer.get("arms", []):
		var model: Dictionary = row["arm"]
		if not bool(row.get("pushed", true)):
			continue
		var axes := CrashCases.axes_of(document, model)
		for k in (model.get("tips", []) as Array).size():
			out[_tip_key(model["tips"][k])] = absf((axes[k] as Vector2).cross(d))
	return out


## The spare for a broken arm: `{name, mass_g, tag, unibody, note?}`.
##   - A TUBE ARM (the answer's arms are tube models): the tube, its mass from its own section and density (`FittedFrame.tube_arm_figures`,
##     tagged the weakest of its inputs: an estimate on a built-in frame, whose tube sizes are assumed), with the joint on it named in the note; the plan drawing's flat "arm plates" of a tube frame are a drawing aid, never priced.
##     No tube figures: "tube arm", mass not known.
##   - A plate arm: a separate arm plate's mass (area x thickness x density), or the whole piece it is cut from when unibody.
static func _arm_spares(document: AirframeDocument, materials: FrameMaterials, answer: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	var out := {"name": "arm", "mass_g": NAN, "tag": SourceTag.NOT_SOURCED, "unibody": false}
	var tube := false
	for row in answer.get("arms", []):
		tube = tube or str(((row as Dictionary).get("arm", {}) as Dictionary).get("kind", "")) == "tube"
	if tube:
		out["name"] = "tube arm"
		var fig: Dictionary = ctx.get("tube_arm", {})
		if not fig.is_empty() and float(fig.get("each_g", 0.0)) > 0.0:
			out["mass_g"] = float(fig["each_g"])
			# The weakest of the tube's inputs (its assumed sizes, its material), not "derived" (`FittedFrame.tube_mass_tag`).
			out["tag"] = str(fig.get("mass_tag", SourceTag.NOT_SOURCED))
			var kind := str(fig.get("joint_kind", ""))
			var joint: String = {ArmJoint.KIND_FOLD: "fold hinge", ArmJoint.KIND_CLAMP: "arm clamp", ArmJoint.KIND_RIGID: "root joint"}.get(kind, "joint")
			out["name"] = "tube arm (%s)" % str(fig.get("text", "")).split(",")[0]
			out["note"] = "tube only, %s g each from its section and density; the %s on each arm (%s g, %s) is not counted: check it for cracks" % [
				str(roundi(float(fig["each_g"]))), joint, str(roundi(float(fig.get("joint_g", 0.0)))), str(fig.get("joint_tier", "")) if str(fig.get("joint_tier", "")) != "" else "not sourced"]
		else:
			out["note"] = "the tube's mass could not be worked out from the frame's arm model"
		return out
	if document == null or materials == null:
		return out
	var info := CrashImpact.replaceability(document)
	for i in document.plates.size():
		var plate: Dictionary = document.plates[i]
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		if bool(info.get("unibody", false)):
			out["unibody"] = true
			out["name"] = "the plate the arms are cut from (unibody: %s)" % str(info.get("why", ""))
			return out
		var area := absf(_area(AirframeDocument.plate_outline(plate)))
		for h in AirframeDocument.plate_holes(plate):
			area -= absf(_area(h))
		var rho := materials.density(document.plate_material_id(plate))
		if area > 0.0 and rho > 0.0:
			out["mass_g"] = area * 1.0e-6 * AirframeDocument.plate_thickness_mm(plate) * 1.0e-3 * rho * 1000.0
			out["tag"] = SourceTag.DERIVED
		out["name"] = "arm plate"
		return out
	return out


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return 0.5 * a


static func _cage(document: AirframeDocument, ctx: Dictionary, decel: float, rec: Dictionary) -> Dictionary:
	var screws := 0
	if document != null:
		for plate in document.plates:
			if AirframeDocument.is_upright(plate):
				screws += AirframeDocument.plate_holes(plate).size()
	if screws == 0:
		return _grey("cage", "camera cage", "cage", "no camera cage on this frame (none in its drawing; add a camera cage to the frame to check its screws)", false)
	var m := float(ctx.get("camera_mass_kg", 0.0))
	if m <= 0.0:
		return _grey("cage", "camera cage screws", "cage", "not calculated: the build gives no camera mass")
	if is_nan(decel) or decel <= 0.0:
		return _grey("cage", "camera cage screws", "cage", NO_DECEL)
	if str(rec.get("touch_text", "")).contains("camera cage"):
		return _grey("cage", "camera cage", "cage", "not calculated: the cage touches first, and its plates' stiffness is not in data")
	var lim := JointStrength.shear_limit(CameraCage.SCREW_D_MM, JointStrength.DEFAULT_CLASS)
	var each := m * decel / float(screws)
	if not is_finite(float(lim.get("n", NAN))):
		return _grey("cage", "camera cage screws", "cage", "not calculated: no shear limit for an M2 screw")
	var r := _row("cage", "camera cage screws (%d x M2, shear)" % screws, "cage", screws, float(lim["n"]) / each, str(lim["tag"]),
		"camera %s g x %s m/s2 = %s N, %s N a screw, against %s N (%s)" % [str(snappedf(m * 1000.0, 0.1)), str(roundi(decel)), str(snappedf(m * decel, 0.1)),
			str(snappedf(each, 0.01)), str(snappedf(float(lim["n"]), 0.1)), str(lim["source"])])
	r["force_n"] = m * decel
	r["replace_name"] = "M2 cage screws"
	return r


static func _strap(ctx: Dictionary, decel: float) -> Dictionary:
	var m := float(ctx.get("battery_mass_kg", 0.0))
	if m <= 0.0:
		return _grey("strap", "battery strap", "strap", "not calculated: the build gives no battery mass")
	if is_nan(decel) or decel <= 0.0:
		return _grey("strap", "battery strap", "strap", NO_DECEL)
	var r := _grey("strap", "battery strap", "strap", "%s; pack %s g x %s m/s2 = %s N on it" % [NO_STRAP, str(roundi(m * 1000.0)), str(roundi(decel)), str(snappedf(m * decel, 0.1))])
	r["force_n"] = m * decel
	return r
