class_name HardwareStrength
extends RefCounted
## Screws, standoffs and signal wires (frame work item 8): the standoffs' bending, buckling and thread stripping, the motor screws'
## bending across a gap and their thread stripping, and the sourced masses of screws, standoffs and signal wires. No UI here.
##
## Every figure and every method is read from data/hardware_sources.json, each with its URL and the date it was opened. A check that
## lacks a sourced input is "not calculated" with its reason, never a pass; a check below 1 times over is a Fail (the report's rule).
##
## ## Standoffs
##
##   bending    the item 7 standoff tie loads (`BodyPlates.tie_check`, through `BodyPlates.for_answer`): the shear each standoff carries
##              between the plates, the post clamped at both ends (M = F L / 2) DECIDES; one end pinned (M = F L) is shown as the worst
##              case "if a standoff end works loose", never deciding. Read, never worked out again here.
##   buckling   the flat landing's compressive load. UPPER BOUND: the whole ground push of the landing (the sum of the arm-end pushes) is
##              taken through the standoffs, shared equally. What really crosses them is only the mass above them times the slowing,
##              which is never more than the whole push, so the bound is on the safe side. Column: the standoff's drawn length, its section
##              an annulus of the drawn outer diameter and bore (the bore taken at the thread's major diameter: the thread's own material
##              is not counted, on the safe side), E from data. Johnson's parabola below the transition slenderness, Euler above it.
##              End condition: clamped at both plates (screwed through both) decides; pinned at both ends is shown as the worst case.
##   stripping  in the thrust cases (hover, full, one side, pull) the plates above the standoffs are pulled up through them: the whole
##              push of the case shared by the standoffs is the same safe-side bound. The screw's engagement is its length less the plate
##              it passes through (from the drawing), never more than half the standoff (a screw from each end). Both threads are
##              checked: the standoff's internal thread (sheared at the screw's minor major diameter, A_n) against the standoff
##              material's shear strength, and the screw's external thread (A_s) against the screw's.
##
## ## Motor screws (added to each motor joint's checks in `JointStrength`, so they join its worst and the first break)
##
##   bending    only where the screw spans a gap: the soft-mount pad between motor and arm (the build's own pad thickness). The screw
##              clamped in the motor and under its head, the side push across the gap: M = V g / 2 decides, M = V g worst case, on the
##              thread's minor diameter, Z = pi d3^3 / 32, against the class's proof stress (proof load over stress area). No pad: no
##              gap, the screw carries the side push in shear only (the snapping check).
##   stripping  the screw's reach past the arm and pad is its engagement (the motor's tapped depth is not in its data). The screw's
##              own thread against the class's shear strength; the motor's thread is not calculated (its material is not in its data).

const DATA_PATH := "res://data/hardware_sources.json"
const OK := "ok"
const NOT_CALCULATED := "not_calculated"
const KIND_STANDOFF := "standoff"
const KIND_SCREW := "screw"
const KIND_WIRE := "wire"
const WIRE_NOT_SOURCED := "not sourced: run length unknown"
const WIRE_EXCLUDED := "excludes the signal wire runs (not sourced: run length unknown)"

const ID_BEND := "standoff_bending"
const ID_BUCKLE := "standoff_buckling"
const ID_STRIP_STANDOFF := "standoff_thread_stripping"
const ID_STRIP_SCREW := "standoff_screw_stripping"
const ID_MOTOR_BEND := "screw_bending"
const ID_MOTOR_STRIP := "screw_thread_stripping"
const ID_MOTOR_STRIP_MOTOR := "motor_thread_stripping"

const LABELS := {
	ID_BEND: "Standoff bending",
	ID_BUCKLE: "Standoff buckling",
	ID_STRIP_STANDOFF: "Standoff thread stripping",
	ID_STRIP_SCREW: "Standoff screw thread stripping",
	ID_MOTOR_BEND: "Motor screw bending across the gap",
	ID_MOTOR_STRIP: "Motor screw thread stripping",
	ID_MOTOR_STRIP_MOTOR: "Motor's thread stripping",
}
const STANDOFF_IDS := [ID_BEND, ID_BUCKLE, ID_STRIP_STANDOFF, ID_STRIP_SCREW]
const THRUST_CASES := [PushCases.HOVER, PushCases.FULL, PushCases.ONE_SIDED, PushCases.PULL]
const BOUND_TEXT := "upper bound: the whole push of the case taken through the standoffs, shared equally (what crosses them is the mass above them times its slowing, never more than the whole push)"
const HEIGHTS_GENERATED := "the standoff length and plate heights are generated, not drawn or published"
const NO_STANDOFFS := "no standoffs drawn"
const MOTOR_MATERIAL_MISSING := "the motor's thread material is not in its data"

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data


static func _key(d_mm: float) -> String:
	return ("M%.1f" % d_mm).trim_suffix(".0")


# ---------------------------------------------------------------------------
# Thread geometry and stripping (pure)
# ---------------------------------------------------------------------------

## The thread stripping area, mm^2, by Roy Mech's method (data/hardware_sources.json `stripping`): half the cylinder at the pitch
## diameter over the engaged length,
##     A_ss = 0.5 pi d_p L_e,   d_p = D - 0.64952 p
## the same area for the internal and the external thread; each is worked against its own material's shear strength. NAN for a thread
## whose pitch is not known.
static func stripping_area_mm2(d_mm: float, le_mm: float) -> float:
	var p := float(JointStrength.PITCH_MM.get(d_mm, 0.0))
	if p <= 0.0:
		return NAN
	if le_mm <= 0.0:
		return 0.0
	return 0.5 * PI * (d_mm - 0.64952 * p) * le_mm


## The screw class's shear strength, MPa, and its source and tag: alpha x Rm (JointStrength.CLASSES; alpha is an estimate, said so).
static func screw_shear_mpa(screw_class: String) -> Dictionary:
	var c: Dictionary = JointStrength.CLASSES.get(screw_class, {})
	if c.is_empty():
		return {"mpa": NAN, "tag": SourceTag.NOT_SOURCED, "text": "no strength for screw class %s" % screw_class}
	return {"mpa": float(c["alpha"]) * float(c["rm"]), "tag": str(c["alpha_tag"]),
		"text": "class %s shear %s x Rm %s MPa (%s)" % [screw_class, str(c["alpha"]), _n0(float(c["rm"])), str(c["note"])]}


## The screw class's proof stress, MPa: its sourced proof load over the thread's stress area (data/fastener_loads.json), NAN when not sourced.
static func proof_stress_mpa(d_mm: float, screw_class: String) -> Dictionary:
	var fl := JointStrength.fastener_loads()
	var p := fl.proof_n(_key(d_mm), screw_class) if fl != null else NAN
	var a := JointStrength.stress_area_mm2(d_mm)
	if not is_finite(p) or a <= 0.0:
		return {"mpa": NAN, "text": "no proof load sourced for an %s class %s screw" % [_key(d_mm), screw_class]}
	return {"mpa": p / a, "text": "proof load %s N over stress area %s mm2, ISO 898-1 class %s (Engineering ToolBox, opened 2026-12-19)" % [_n0(p), _n2(a), screw_class]}


## Both threads of one screw-into-part joint stripped at `force_n` of pull: `[internal (the part's) check, external (the screw's) check]`.
static func stripping_checks(d_mm: float, le_mm: float, force_n: float, part_mat: Dictionary, screw_class: String, ids: Array, part_name: String) -> Array:
	var st: Dictionary = data().get("stripping", {})
	var method := "%s (%s, opened %s)" % [str(st.get("text", "")), str(st.get("source_url", "")), str(st.get("opened", ""))]
	var out: Array = []
	var area := stripping_area_mm2(d_mm, le_mm)
	if not is_finite(area) or st.is_empty():
		for id in ids:
			out.append(_missing(str(id), "no thread pitch or stripping method is sourced for %s" % _key(d_mm)))
		return out
	if le_mm <= 0.0:
		for id in ids:
			out.append(_missing(str(id), "no thread engaged (the screw ends inside the plate)"))
		return out
	if not is_finite(float(part_mat.get("mpa", NAN))):
		out.append(_missing(str(ids[0]), str(part_mat.get("text", "no shear strength sourced for the %s" % part_name))))
	else:
		var c := _check(str(ids[0]), force_n, float(part_mat["mpa"]) * area, "N", "the %s's thread: %s mm2 over %s mm engaged x %s; %s" % [part_name, _n2(area), _n2(le_mm),
			str(part_mat["text"]), method], SourceTag.DERIVED if str(part_mat.get("tag", SourceTag.SOURCED)) == SourceTag.SOURCED else str(part_mat["tag"]))
		c["area_mm2"] = area
		c["engaged_mm"] = le_mm
		out.append(c)
	var sh := screw_shear_mpa(screw_class)
	if not is_finite(float(sh["mpa"])):
		out.append(_missing(str(ids[1]), str(sh["text"])))
	else:
		var c2 := _check(str(ids[1]), force_n, float(sh["mpa"]) * area, "N", "the screw's thread: %s mm2 over %s mm engaged x %s; %s" % [_n2(area), _n2(le_mm),
			str(sh["text"]), method], str(sh["tag"]))
		c2["area_mm2"] = area
		c2["engaged_mm"] = le_mm
		out.append(c2)
	return out


# ---------------------------------------------------------------------------
# Column buckling (pure)
# ---------------------------------------------------------------------------

## The load a tube column of outer `d_out_mm`, bore `d_in_mm`, length `l_mm` carries before it buckles or squashes, N: Johnson's parabola
## P = A [s_y - (s_y K L / r)^2 / (4 pi^2 E)] below the transition slenderness sqrt(2 pi^2 E / s_y), Euler P = pi^2 E I / (K L)^2 above it.
## `{n, slenderness, transition, formula}`; n NAN when an input is missing.
static func column_capacity_n(d_out_mm: float, d_in_mm: float, l_mm: float, k: float, e_mpa: float, sy_mpa: float) -> Dictionary:
	if d_out_mm <= d_in_mm or l_mm <= 0.0 or k <= 0.0 or not is_finite(e_mpa) or not is_finite(sy_mpa) or e_mpa <= 0.0 or sy_mpa <= 0.0:
		return {"n": NAN, "slenderness": NAN, "transition": NAN, "formula": ""}
	var area := PI / 4.0 * (d_out_mm * d_out_mm - d_in_mm * d_in_mm)
	var inertia := PI / 64.0 * (pow(d_out_mm, 4.0) - pow(d_in_mm, 4.0))
	var r := sqrt(inertia / area)
	var lam := k * l_mm / r
	var lam_c := sqrt(2.0 * PI * PI * e_mpa / sy_mpa)
	if lam < lam_c:
		var p := area * (sy_mpa - pow(sy_mpa * lam, 2.0) / (4.0 * PI * PI * e_mpa))
		return {"n": p, "slenderness": lam, "transition": lam_c, "formula": "Johnson", "area_mm2": area, "i_mm4": inertia}
	return {"n": PI * PI * e_mpa * inertia / pow(k * l_mm, 2.0), "slenderness": lam, "transition": lam_c, "formula": "Euler", "area_mm2": area, "i_mm4": inertia}


## A screw's bending stress across a gap, MPa: M = V g / 2 (both ends clamped) or V g (one end pinned), on the minor diameter d3 = d - 1.2269 P.
static func screw_bending_mpa(v_n: float, gap_mm: float, d_mm: float, clamped: bool) -> float:
	var p := float(JointStrength.PITCH_MM.get(d_mm, 0.0))
	if p <= 0.0:
		return NAN
	var d3 := d_mm - 1.2269 * p
	var z := PI * pow(d3, 3.0) / 32.0
	return v_n * gap_mm * (0.5 if clamped else 1.0) / z


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

## A part's shear strength: `{mpa, tag, text}` from its sourced `shear_strength` record.
static func shear_of(mats: FrameMaterials, mat_id: String) -> Dictionary:
	var r := mats.strength(mat_id, "shear_strength") if mats != null else {}
	if not is_finite(float(r.get("value", NAN))):
		return {"mpa": NAN, "tag": SourceTag.NOT_SOURCED, "text": "no shear strength is sourced for %s" % mat_id}
	return {"mpa": float(r["value"]), "tag": SourceTag.SOURCED, "text": "%s MPa shear, %s (%s)" % [_n0(float(r["value"])), str(r.get("product", mat_id)), str(r.get("source_url", ""))]}


## A standoff material's modulus `{mpa, text}` from data/hardware_sources.json (`modulus`), NAN when not sourced there.
static func modulus_of(mat_id: String) -> Dictionary:
	var m: Dictionary = (data().get("modulus", {}) as Dictionary).get(mat_id, {})
	if m.is_empty():
		return {"mpa": NAN, "text": "no Young's modulus sourced for %s" % mat_id}
	return {"mpa": float(m["gpa"]) * 1000.0, "text": "E %s GPa (%s, opened %s)" % [str(m["gpa"]), str(m["source_url"]), str(m.get("opened", ""))]}


# ---------------------------------------------------------------------------
# Standoffs, one push
# ---------------------------------------------------------------------------

## The total push of one case, N: the sum of every arm row's motor-end push times the arms it stands for.
static func total_push_n(answer: Dictionary) -> float:
	var total := 0.0
	for row in answer.get("arms", []):
		total += float((row as Dictionary).get("force_n", 0.0)) * float(((row as Dictionary).get("arm", {}) as Dictionary).get("count", 1))
	return total


## The plate a screw at `at`, height `z_mm`, passes through: the plate containing `at` whose height is nearest `z_mm` (`{}` for none).
static func plate_at(doc: AirframeDocument, at: Vector2, z_mm: float) -> Dictionary:
	var best := {}
	var best_d := INF
	for plate in doc.plates:
		var outline := AirframeDocument.plate_outline(plate)
		if outline.size() < 3 or not Geometry2D.is_point_in_polygon(at, outline):
			continue
		var d := absf(AirframeDocument.plate_z_mm(plate) - z_mm)
		if d < best_d:
			best_d = d
			best = plate
	return best


## The screws drawn into one standoff (same place, within 0.5 mm).
static func screws_of(doc: AirframeDocument, post: Dictionary) -> Array:
	var at := Vector2(float(post["position_mm"][0]), float(post["position_mm"][1]))
	var out: Array = []
	for h in FrameHardware.items_of_kind(doc, "screw"):
		if Vector2(float(h["position_mm"][0]), float(h["position_mm"][1])).distance_to(at) < 0.5:
			out.append(h)
	return out


## The engagement of one screw into its standoff: the screw's length less the plate it passes through, never more than half the standoff.
static func engagement_mm(doc: AirframeDocument, post: Dictionary, screw: Dictionary) -> float:
	var at := Vector2(float(post["position_mm"][0]), float(post["position_mm"][1]))
	var plate := plate_at(doc, at, float(screw.get("z_mm", 0.0)))
	var t := AirframeDocument.plate_thickness_mm(plate) if not plate.is_empty() else 0.0
	return minf(float(screw.get("shank_len_mm", 0.0)) - t, float(post.get("length_mm", 0.0)) * 0.5)


## Every standoff check for ONE push `answer`. `body` is that push's `BodyPlates.for_answer` (its standoff tie loads are the bending
## loads), passed in so nothing is worked out twice. Returns `{checks: [{id, label, state, force, limit, unit, times, source, tag, reason,
## worst (pinned figure, or NAN)}], case}`, one line per check id: the worst standoff's.
static func for_answer(doc: AirframeDocument, mats: FrameMaterials, answer: Dictionary, body: Dictionary = {}, screw_class: String = JointStrength.DEFAULT_CLASS) -> Dictionary:
	var case_id := str((answer.get("case", {}) as Dictionary).get("id", ""))
	var out := {"checks": [], "case": case_id}
	if doc == null or not bool((answer.get("case", {}) as Dictionary).get("known", false)):
		return out
	var posts := FrameHardware.standoffs(doc)
	if posts.is_empty():
		return out
	var checks: Array = []
	checks.append(_bending(body))
	if case_id == PushCases.LANDING:
		checks.append(_buckling(doc, mats, posts, total_push_n(answer)))
	if case_id in THRUST_CASES:
		checks.append_array(_stripping(doc, mats, posts, total_push_n(answer), screw_class))
	var first_at := Vector2(float(posts[0]["position_mm"][0]), float(posts[0]["position_mm"][1]))
	for c in checks:
		c["case"] = case_id
		if not c.has("at"):
			# A check with no place of its own (a missing one) stands at the first drawn standoff.
			c["at"] = first_at
	out["checks"] = checks
	return out


## Bending: THE ONE STANDOFF TIE FIGURE (`BodyPlates.standoff_tie`): the weakest post over every bending and twist tie of this push,
## clamped at both ends deciding, pinned the worst case. Read, never worked out again here; the body text and the markers read the same record.
static func _bending(body: Dictionary) -> Dictionary:
	var st := BodyPlates.standoff_tie(body)
	if st.is_empty():
		var reason := "no standoff tie was worked out for this push"
		for sec in body.get("sections", []):
			for tie in [(sec as Dictionary).get("tie", {}), ((sec as Dictionary).get("twist", {}) as Dictionary).get("tie", {})]:
				if str((tie as Dictionary).get("text", "")) != "":
					reason = str(tie["text"]).trim_prefix("Plates tied: ").trim_prefix("Twist tie: ").trim_suffix(".")
		return _missing(ID_BEND, reason)
	var sigma := float(st["mpa"])
	var limit := sigma * float(st["times"]) if is_finite(float(st["times"])) else NAN
	var best := _check(ID_BEND, sigma, limit, "MPa", "%s at %s (%s tie): %s N shear per standoff over its %s mm; %s; %s" % [BodyPlates.POST_ENDS, str(st["name"]), str(st["kind"]),
		_n0(float(st["each_n"])), _n2(float(st["length_mm"])), BodyPlates.POST_ENDS_TEXT, str(st["strength_text"])], SourceTag.DERIVED)
	best["times"] = float(st["times"])
	best["at"] = st["at"]
	best["posts"] = st["posts"]
	best["worst"] = float(st["pinned"])
	best["worst_text"] = "worst case %s, one end pinned, M = F L: %s MPa, %s times, not deciding" % [BodyPlates.POST_WORST,
		_n0(float(st["mpa_pinned"])), PushCases.times_number(float(st["pinned"]))]
	return best


static func _buckling(doc: AirframeDocument, mats: FrameMaterials, posts: Array, push_n: float) -> Dictionary:
	if BodyPlates.heights_assumed(doc):
		return _missing(ID_BUCKLE, HEIGHTS_GENERATED)
	var b: Dictionary = data().get("buckling", {})
	var each := push_n / float(posts.size())
	var best := {}
	for p in posts:
		var mat := str(p.get("material_id", ""))
		var e := modulus_of(mat)
		var ys := BodyPlates.post_yield(mats, mat)
		if not is_finite(float(e["mpa"])):
			return _missing(ID_BUCKLE, str(e["text"]))
		if not is_finite(float(ys["mpa"])):
			return _missing(ID_BUCKLE, "no yield strength is sourced for %s" % mat)
		var d_out := float(p.get("outer_d_mm", p.get("across_flats_mm", 0.0)))
		var d_in := float(p.get("bore_d_mm", 0.0))
		var l := float(p.get("length_mm", 0.0))
		var cl := column_capacity_n(d_out, d_in, l, float(b.get("k_clamped", NAN)), float(e["mpa"]), float(ys["mpa"]))
		var pn := column_capacity_n(d_out, d_in, l, float(b.get("k_pinned", NAN)), float(e["mpa"]), float(ys["mpa"]))
		if not is_finite(float(cl["n"])):
			return _missing(ID_BUCKLE, "the standoff's size or the buckling method is not known")
		var c := _check(ID_BUCKLE, each, float(cl["n"]), "N", "%s column, %s mm long, %s x %s mm (bore at the thread's major diameter), clamped at both plates (K %s, %s) decides: KL/r %s against the transition %s; %s; %s; %s. Load %s" % [
			str(cl["formula"]), _n2(l), _n2(d_out), _n2(d_in), str(b.get("k_clamped", "")), str(b.get("k_source", "")), _n2(float(cl["slenderness"])), _n2(float(cl["transition"])),
			str(e["text"]), str(ys["text"]), str(b.get("text", "")), BOUND_TEXT], SourceTag.DERIVED)
		c["worst"] = float(pn["n"]) / each if each > 0.0 else INF
		c["worst_text"] = "worst case, pinned at both ends (K %s): %s N, %s times, not deciding" % [str(b.get("k_pinned", "")), _n0(float(pn["n"])), PushCases.times_number(float(c["worst"]))]
		c["formula"] = cl["formula"]
		c["length_mm"] = l
		c["at"] = Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
		if best.is_empty() or float(c["times"]) < float(best["times"]):
			best = c
	return best


static func _stripping(doc: AirframeDocument, mats: FrameMaterials, posts: Array, push_n: float, screw_class: String) -> Array:
	var ids := [ID_STRIP_STANDOFF, ID_STRIP_SCREW]
	if BodyPlates.heights_assumed(doc):
		return [_missing(ID_STRIP_STANDOFF, HEIGHTS_GENERATED), _missing(ID_STRIP_SCREW, HEIGHTS_GENERATED)]
	var each := push_n / float(posts.size())
	var best := {}
	for p in posts:
		var screws := screws_of(doc, p)
		if screws.is_empty():
			return [_missing(ID_STRIP_STANDOFF, "a standoff has no screw drawn into it"), _missing(ID_STRIP_SCREW, "a standoff has no screw drawn into it")]
		var sh := shear_of(mats, str(p.get("material_id", "")))
		for s in screws:
			var le := engagement_mm(doc, p, s)
			var cs := stripping_checks(float(s.get("thread_d_mm", 0.0)), le, each, sh, screw_class, ids, "standoff")
			for c in cs:
				c["at"] = Vector2(float(p["position_mm"][0]), float(p["position_mm"][1]))
				var id := str(c["id"])
				if not best.has(id) or (str(c["state"]) == OK and (str(best[id]["state"]) != OK or float(c["times"]) < float(best[id]["times"]))):
					c["source"] = "%s. Load %s" % [str(c["source"]), BOUND_TEXT] if str(c["state"]) == OK else c["source"]
					best[id] = c
	return [best.get(ID_STRIP_STANDOFF, _missing(ID_STRIP_STANDOFF, NO_STANDOFFS)), best.get(ID_STRIP_SCREW, _missing(ID_STRIP_SCREW, NO_STANDOFFS))]


# ---------------------------------------------------------------------------
# Motor screws (one bolt of a motor joint)
# ---------------------------------------------------------------------------

## The drawn screw nearest `at` that is not an arm bolt, or `{}`.
static func motor_screw_near(doc: AirframeDocument, at: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	if doc == null:
		return best
	for h in FrameHardware.items_of_kind(doc, "screw"):
		if bool(h.get(JointStrength.ARM_BOLT_TAG, false)):
			continue
		var d := Vector2(float(h["position_mm"][0]), float(h["position_mm"][1])).distance_to(at)
		if d < best_d:
			best_d = d
			best = h
	return best


## The motor screw checks for one bolt: bending across the soft-mount gap and thread stripping. `ctx["soft_mount_mm"]` is the pad (0 none).
static func motor_screw_checks(doc: AirframeDocument, bolt: Dictionary, plate_t_mm: float, axial_n: float, shear_n: float, ctx: Dictionary, screw_class: String) -> Array:
	var d := float(bolt["thread_d_mm"])
	var out: Array = []
	var gap := float(ctx.get("soft_mount_mm", 0.0))
	var proof := proof_stress_mpa(d, screw_class)
	if gap <= 0.0:
		var c := _check(ID_MOTOR_BEND, 0.0, 1.0, "MPa", "no gap: no soft-mount pad is fitted, the motor sits on the arm, so the screw is not bent; it carries the side push in shear (the snapping check)", SourceTag.DERIVED)
		c["no_gap"] = true
		out.append(c)
	elif not is_finite(float(proof["mpa"])):
		out.append(_missing(ID_MOTOR_BEND, str(proof["text"])))
	else:
		var s_c := screw_bending_mpa(shear_n, gap, d, true)
		var s_p := screw_bending_mpa(shear_n, gap, d, false)
		var c := _check(ID_MOTOR_BEND, s_c, float(proof["mpa"]), "MPa", "the side push %s N across the %s mm pad; screw clamped in the motor and under its head, M = V g / 2 (Roark table 8.1 case 1e), on the minor diameter (Z = pi d3^3 / 32), against the %s" % [
			_n2(shear_n), _n2(gap), str(proof["text"])], SourceTag.DERIVED)
		c["worst"] = float(proof["mpa"]) / s_p if s_p > 0.0 else INF
		c["worst_text"] = "worst case, the head end loose (M = V g): %s MPa, %s times, not deciding" % [_n0(s_p), PushCases.times_number(float(c["worst"]))]
		out.append(c)
	var screw := motor_screw_near(doc, bolt["centre"])
	if screw.is_empty():
		out.append(_missing(ID_MOTOR_STRIP, "no motor screw is drawn"))
		return out
	var le := float(screw.get("shank_len_mm", 0.0)) - plate_t_mm - gap
	var cs := stripping_checks(d, le, axial_n, {"mpa": NAN, "text": MOTOR_MATERIAL_MISSING}, screw_class, [ID_MOTOR_STRIP_MOTOR, ID_MOTOR_STRIP], "motor")
	for c in cs:
		if str(c["state"]) == OK:
			c["source"] = "engaged: the screw's %s mm less the %s mm arm and %s mm pad (the motor's tapped depth is not in its data); %s" % [_n2(float(screw.get("shank_len_mm", 0.0))), _n2(plate_t_mm), _n2(gap), str(c["source"])]
	out.append_array(cs)
	return out


# ---------------------------------------------------------------------------
# Over every push
# ---------------------------------------------------------------------------

## Every standoff check over every push (your own left out), the worst push per check id: `{checks: [...], reason}`.
static func over_cases(doc: AirframeDocument, mats: FrameMaterials, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var best := {}
	if doc == null or FrameHardware.standoffs(doc).is_empty():
		return {"checks": [], "reason": NO_STANDOFFS}
	for id in PushCases.IDS:
		if str(id) == PushCases.OWN:
			continue
		var answer := PushCases.evaluate(str(id), ctx, arms, inputs)
		var body := BodyPlates.for_answer(doc, mats, answer)
		for c in for_answer(doc, mats, answer, body)["checks"]:
			c["case_label"] = str(PushCases.LABELS.get(str(id), id))
			var key := str(c["id"])
			if not best.has(key) or _worse(c, best[key]):
				best[key] = c
	var out: Array = []
	for id in STANDOFF_IDS:
		out.append(best.get(id, _missing(str(id), "no push loads it")))
	return {"checks": out, "reason": ""}


## The weakest calculated standoff check of one push as a first-break candidate (`{}` when none is calculated).
static func weakest(result: Dictionary, skip: Array = []) -> Dictionary:
	var best := {}
	for c in result.get("checks", []):
		if str(c["id"]) in skip:
			continue
		if str(c["state"]) == OK and is_finite(float(c["times"])) and (best.is_empty() or float(c["times"]) < float(best["times"])):
			best = c
	return best


static func _worse(a: Dictionary, b: Dictionary) -> bool:
	if str(b["state"]) != OK:
		return str(a["state"]) == OK or str(b["reason"]) == ""
	if str(a["state"]) != OK:
		return false
	return float(a["times"]) < float(b["times"])


# ---------------------------------------------------------------------------
# Masses
# ---------------------------------------------------------------------------

## One hardware item's mass `{g, tag, source}`: a catalogue figure where data/hardware_sources.json lists the same part (a screw by thread,
## length and its drawn head standard, else the heaviest listed head; a standoff by thread, length and outer diameter); else density x the
## drawn geometry (`FrameHardware.item_mass_g`'s formula), derived, with both sources named.
static func item_mass(item: Dictionary, mats: FrameMaterials) -> Dictionary:
	var kind := str(item.get("kind", ""))
	var row := catalogue_row(item)
	if not row.is_empty():
		return {"g": float(row["g_each"]), "tag": SourceTag.SOURCED, "source": "%s, %s g each (%s, opened %s)" % [str(row.get("name", "")), str(row["g_each"]), str(row["source_url"]), str(row.get("opened", ""))]}
	var g := FrameHardware.derived_mass_g(item, mats)
	var rec := mats.get_material(str(item.get("material_id", ""))) if mats != null else {}
	var dens: Dictionary = (data().get("density", {}) as Dictionary).get(str(item.get("material_id", "")), {})
	if g <= 0.0:
		return {"g": 0.0, "tag": SourceTag.NOT_SOURCED, "source": "no density for %s" % str(item.get("material_id", ""))}
	var dens_text := "density %s kg/m3 (%s)" % [_n0(mats.density(str(item.get("material_id", "")))), str(dens.get("source_url", "materials.json: %s" % str(rec.get("source", "")).substr(0, 60)))]
	var how := "shank at 0.85 of its diameter, head as a plain cylinder" if kind == "screw" else "the drawn section x length"
	return {"g": g, "tag": SourceTag.DERIVED if not dens.is_empty() else SourceTag.ESTIMATE, "source": "derived: %s x the drawn geometry (%s); no catalogue lists this size" % [dens_text, how]}


## The catalogue row for an item, or `{}`.
static func catalogue_row(item: Dictionary) -> Dictionary:
	var kind := str(item.get("kind", ""))
	if str(item.get("material_id", "")) == "":
		return {}
	if kind == "screw":
		# Matched by thread and length (how a screw is bought). The drawing names no head type unless the item carries `head_standard`;
		# without it the HEAVIEST listed head of that size is taken (an upper bound, said in the source).
		var best := {}
		for r in data().get("screw_masses", []):
			if str(r.get("material_id", "")) != str(item.get("material_id", "")) or absf(float(r["thread_d_mm"]) - float(item.get("thread_d_mm", 0.0))) > 0.01 \
					or absf(float(r["length_mm"]) - float(item.get("shank_len_mm", 0.0))) > 0.01:
				continue
			if item.has("head_standard"):
				if str(r["standard"]) == str(item["head_standard"]):
					return r
				continue
			if best.is_empty() or float(r["g_each"]) > float(best["g_each"]):
				best = r
		if not best.is_empty() and not item.has("head_standard"):
			best = best.duplicate()
			best["name"] = "%s (the head type is not drawn: the heaviest listed head of this size, an upper bound)" % str(best.get("name", ""))
		return best
	if kind in ["standoff_round", "standoff_hex"]:
		for r in data().get("standoff_masses", []):
			if str(r.get("kind", "")) == kind and str(r.get("material_id", "")) == str(item.get("material_id", "")) \
					and absf(float(r["length_mm"]) - float(item.get("length_mm", 0.0))) <= 0.01 \
					and absf(float(r["outer_d_mm"]) - float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))) <= 0.01:
				return r
	return {}


## The hardware grouped for the Hardware tab: screws by thread and length, standoffs by size, `[{key, kind, label, count, g_each, g, tag, source, items}]`.
static func groups(doc: AirframeDocument, mats: FrameMaterials) -> Array:
	var by := {}
	var order: Array = []
	if doc == null:
		return []
	for item in doc.hardware:
		var kind := str(item.get("kind", ""))
		var key := ""
		var label := ""
		if kind == "screw":
			key = "screw|%s|%s" % [_n2(float(item.get("thread_d_mm", 0.0))), _n2(float(item.get("shank_len_mm", 0.0)))]
			label = "%s x %s mm screws" % [_key(float(item.get("thread_d_mm", 0.0))), _n2(float(item.get("shank_len_mm", 0.0)))]
		else:
			key = "%s|%s|%s" % [kind, _n2(float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))), _n2(float(item.get("length_mm", 0.0)))]
			label = "%s x %s mm standoffs (%s mm %s)" % [_key(float(item.get("bore_d_mm", 0.0))), _n2(float(item.get("length_mm", 0.0))),
				_n2(float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))), "round" if kind == "standoff_round" else "hex"]
		if not by.has(key):
			var m := item_mass(item, mats)
			by[key] = {"key": key, "kind": KIND_SCREW if kind == "screw" else KIND_STANDOFF, "label": label, "count": 0, "g_each": float(m["g"]), "g": 0.0,
				"tag": str(m["tag"]), "source": str(m["source"]), "items": []}
			order.append(key)
		var g: Dictionary = by[key]
		g["count"] = int(g["count"]) + 1
		g["g"] = float(g["g"]) + float(g["g_each"])
		(g["items"] as Array).append(item)
	var out: Array = []
	for k in order:
		out.append(by[k])
	return out


## Signal wire runs: each sourced gauge's mass per metre, and the run length (not in the layout: "not sourced", its mass NAN, never 0 g, and
## left out of every mass sum: `WIRE_EXCLUDED` says so wherever the sum is shown).
static func wire_rows() -> Array:
	var out: Array = []
	var w: Dictionary = data().get("signal_wire", {})
	for r in w.get("gauges", []):
		out.append({"key": "wire|%d" % int(r["awg"]), "kind": KIND_WIRE, "label": "%d AWG signal wire" % int(r["awg"]), "g_per_m": float(r["g_per_m"]),
			"per_m_tag": SourceTag.SOURCED, "per_m_source": "%s (%s, opened %s)" % [str(r.get("name", "")), str(r["source_url"]), str(r.get("opened", ""))],
			"length_tag": SourceTag.NOT_SOURCED, "length_reason": str(w.get("length_reason", "")), "g": NAN, "tag": SourceTag.NOT_SOURCED})
	if out.is_empty():
		out.append({"key": "wire", "kind": KIND_WIRE, "label": "Signal wire", "g_per_m": NAN, "per_m_tag": SourceTag.NOT_SOURCED,
			"per_m_source": str(w.get("per_m_reason", "no signal wire mass per metre is sourced")), "length_tag": SourceTag.NOT_SOURCED,
			"length_reason": str(w.get("length_reason", "")), "g": NAN, "tag": SourceTag.NOT_SOURCED})
	return out


# ---------------------------------------------------------------------------

static func _check(id: String, force: float, limit: float, unit: String, source: String, tag: String) -> Dictionary:
	var times := INF if force <= 0.0 else limit / force
	return {"id": id, "label": str(LABELS.get(id, id)), "state": OK, "force": force, "limit": limit, "unit": unit, "times": times, "source": source,
		"tag": tag, "reason": "", "plate": "", "worst": NAN, "worst_text": ""}


static func _missing(id: String, reason: String) -> Dictionary:
	return {"id": id, "label": str(LABELS.get(id, id)), "state": NOT_CALCULATED, "force": NAN, "limit": NAN, "unit": "", "times": NAN, "source": "",
		"tag": SourceTag.NOT_SOURCED, "reason": "not calculated: " + reason, "plate": "", "worst": NAN, "worst_text": ""}


static func _n0(v: float) -> String:
	if not is_finite(v):
		return "–"
	return "%d" % roundi(v) if absf(v) >= 10.0 else _n2(v)


static func _n2(v: float) -> String:
	if not is_finite(v):
		return "–"
	return ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".")
