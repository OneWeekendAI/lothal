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
##              checked and the lower decides: the standoff's aluminium internal thread by NASA RP-1228's method for a tapped hole of
##              a different, weaker material (P = pi d_m F_s L / 3, `stripping_dissimilar`), and the steel screw's external thread by
##              Roy Mech's same-material area (0.5 pi d_p L_e) against the screw's shear strength (0.6 x Rm, NASA RP-1228).
##
## ## Motor screws (added to each motor joint's checks in `JointStrength`, so they join its worst and the first break)
##
##   bending    only where the screw spans a gap: the soft-mount pad between motor and arm (the build's own pad thickness). The screw
##              clamped in the motor and under its head, the side push across the gap: M = V g / 2 decides, M = V g worst case, on the
##              thread's minor diameter, Z = pi d3^3 / 32, against the class's proof stress (proof load over stress area). No pad: no
##              gap, the screw carries the side push in shear only (the snapping check).
##   stripping  the motor screw is the motor listing's own (thread, length, count: `motor_screw_spec`), never a drawn screw elsewhere.
##              Its reach past the arm and pad is the most it can engage; the motor's tapped depth and thread material are not in
##              any motor's data, so both threads are "not calculated: motor thread depth not sourced". A motor whose data gives them
##              (`thread_depth_mm`, `thread_material_id`) is worked like a standoff.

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
const MOTOR_DEPTH_MISSING := "motor thread depth not sourced"
const NOT_APPLICABLE_NO_GAP := "not applicable: no gap"
const NO_MOTOR_SCREW := "the motor's listing states no screws"
## The screw class is the app's assumed one (`JointStrength.DEFAULT_CLASS`): no build states its screws' class.
const CLASS_ASSUMED := "the class is assumed: no build states its screws' class"
const LENGTH_NOT_SOURCED := "length not sourced"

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


## The internal thread's stripping area for a tapped hole of a different, weaker material, mm^2, by NASA RP-1228's method
## (data/hardware_sources.json `stripping_dissimilar`): P = pi d_m F_s L / 3, so the area is pi d_p L_e x the factor (1/3), at the
## pitch diameter d_p = D - 0.64952 p. NAN for an unknown pitch or a missing method.
static func internal_stripping_area_mm2(d_mm: float, le_mm: float) -> float:
	var p := float(JointStrength.PITCH_MM.get(d_mm, 0.0))
	var f := float((data().get("stripping_dissimilar", {}) as Dictionary).get("factor", NAN))
	if p <= 0.0 or not is_finite(f):
		return NAN
	if le_mm <= 0.0:
		return 0.0
	return f * PI * (d_mm - 0.64952 * p) * le_mm


## The screw class's shear strength, MPa, and its source and tag: the shear ratio (NASA RP-1228, data `shear_ratio`) x Rm (ISO 898-1,
## JointStrength.CLASSES). Tagged ESTIMATE while the class itself is assumed (`assumed`): no build states its screws' class.
static func screw_shear_mpa(screw_class: String, assumed: bool = true) -> Dictionary:
	var c: Dictionary = JointStrength.CLASSES.get(screw_class, {})
	if c.is_empty():
		return {"mpa": NAN, "tag": SourceTag.NOT_SOURCED, "text": "no strength for screw class %s" % screw_class}
	var sr: Dictionary = data().get("shear_ratio", {})
	var stainless := screw_class.begins_with("A")
	var ratio := float(sr.get("stainless_steel" if stainless else "carbon_alloy_steel", NAN))
	if not is_finite(ratio):
		return {"mpa": NAN, "tag": SourceTag.NOT_SOURCED, "text": "no shear ratio sourced for class %s" % screw_class}
	return {"mpa": ratio * float(c["rm"]), "tag": SourceTag.ESTIMATE if assumed else SourceTag.SOURCED,
		"text": "class %s%s: shear %s x Rm %s MPa (Rm: %s; ratio: %s steels, %s, opened %s)" % [screw_class, " (%s)" % CLASS_ASSUMED if assumed else "",
			str(ratio), _n0(float(c["rm"])), str(c["note"]).get_slice(";", 0), "stainless" if stainless else "alloy and carbon", str(sr.get("source_url", "")), str(sr.get("opened", ""))]}


## The screw class's proof stress, MPa: its sourced proof load over the thread's stress area (data/fastener_loads.json), NAN when not sourced.
static func proof_stress_mpa(d_mm: float, screw_class: String) -> Dictionary:
	var fl := JointStrength.fastener_loads()
	var p := fl.proof_n(_key(d_mm), screw_class) if fl != null else NAN
	var a := JointStrength.stress_area_mm2(d_mm)
	if not is_finite(p) or a <= 0.0:
		return {"mpa": NAN, "text": "no proof load sourced for an %s class %s screw" % [_key(d_mm), screw_class]}
	return {"mpa": p / a, "text": "proof load %s N over stress area %s mm2, ISO 898-1 class %s (Engineering ToolBox, opened 2026-12-19)" % [_n0(p), _n2(a), screw_class]}


## Both threads of one screw-into-part joint stripped at `force_n` of pull: `[internal (the part's) check, external (the screw's) check]`.
## `le_tag`: the tag of the engaged length (ESTIMATE when it comes from a picked screw length).
static func stripping_checks(d_mm: float, le_mm: float, force_n: float, part_mat: Dictionary, screw_class: String, ids: Array, part_name: String, le_tag: String = SourceTag.DERIVED) -> Array:
	var st: Dictionary = data().get("stripping", {})
	var sd: Dictionary = data().get("stripping_dissimilar", {})
	var method := "%s (%s, opened %s)" % [str(st.get("text", "")), str(st.get("source_url", "")), str(st.get("opened", ""))]
	var method_in := "%s (opened %s)" % [str(sd.get("text", "")), str(sd.get("opened", ""))]
	var out: Array = []
	var area := stripping_area_mm2(d_mm, le_mm)
	var area_in := internal_stripping_area_mm2(d_mm, le_mm)
	if not is_finite(area) or not is_finite(area_in) or st.is_empty():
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
		var c := _check(str(ids[0]), force_n, float(part_mat["mpa"]) * area_in, "N", "the %s's thread: %s mm2 over %s mm engaged x %s; %s" % [part_name, _n2(area_in), _n2(le_mm),
			str(part_mat["text"]), method_in], le_tag if str(part_mat.get("tag", SourceTag.SOURCED)) == SourceTag.SOURCED else _weakest([str(part_mat["tag"]), le_tag]))
		c["area_mm2"] = area_in
		c["engaged_mm"] = le_mm
		out.append(c)
	var sh := screw_shear_mpa(screw_class)
	if not is_finite(float(sh["mpa"])):
		out.append(_missing(str(ids[1]), str(sh["text"])))
	else:
		var c2 := _check(str(ids[1]), force_n, float(sh["mpa"]) * area, "N", "the screw's thread: %s mm2 over %s mm engaged x %s; %s" % [_n2(area), _n2(le_mm),
			str(sh["text"]), method], _weakest([str(sh["tag"]), le_tag]))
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
			var le_tag := SourceTag.ESTIMATE if bool(s.get("shank_len_is_assumed", false)) else SourceTag.DERIVED
			var cs := stripping_checks(float(s.get("thread_d_mm", 0.0)), le, each, sh, screw_class, ids, "standoff", le_tag)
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

## The motor's own screws, from its listing (data/parts/hardware.json `motor_screws`, matched by motor name): `{thread_d_mm, length_mm,
## per_motor, count, source, head}` (count = per motor x the build's motors), or `{}` when the listing states none. The listing gives the
## count, thread and length (sourced) and never the head type or material. `thread_depth_mm` / `thread_material_id` are carried when
## the motor's own data gives them (no motor's does today).
static func motor_screw_spec(build: Build) -> Dictionary:
	if build == null or build.motor.is_empty():
		return {}
	var name := str(build.motor.get("name", ""))
	var motors := maxi(build.motor_count(), 0)
	for row in WeighSheet.hardware().get("motor_screws", []):
		if not name.contains(str(row["motor_name_contains"])):
			continue
		var parts := str(row["screw"]).to_upper().trim_prefix("M").split("X")
		if parts.size() != 2:
			break
		var out := {"thread_d_mm": float(parts[0]), "length_mm": float(parts[1]), "per_motor": int(row["per_motor"]), "listing": true,
			"count": int(row["per_motor"]) * motors, "motors": motors, "length_tag": SourceTag.SOURCED,
			"source": "%s (accessed %s)" % [str(row["source"]), str(row.get("accessed", ""))]}
		_carry_thread(out, build)
		return out
	# No listing states this motor's screws: their thread and count come from the drawn motor holes (`for_doc`), their length from nowhere.
	var none := {"thread_d_mm": NAN, "length_mm": NAN, "per_motor": 0, "count": 0, "motors": motors, "listing": false, "length_tag": SourceTag.NOT_SOURCED,
		"source": "the motor's listing (%s) states no screws" % name}
	_carry_thread(none, build)
	return none


static func _carry_thread(out: Dictionary, build: Build) -> void:
	for k in ["thread_depth_mm", "thread_material_id"]:
		if build.motor.has(k):
			out[k] = build.motor[k]


## The spec completed from the drawing where the listing is silent: the thread and the screws per motor are the drawn motor holes'
## (the first motor joint's bolts, `JointStrength.find`), so the count is the drawing's; the length stays NOT SOURCED.
static func for_doc(spec: Dictionary, doc: AirframeDocument) -> Dictionary:
	if spec.is_empty() or bool(spec.get("listing", false)) or doc == null:
		return spec
	var out := spec.duplicate()
	for j in JointStrength.find(doc).get("joints", []):
		if str(j["kind"]) == JointStrength.KIND_MOTOR and not (j["bolts"] as Array).is_empty():
			out["thread_d_mm"] = float(j["bolts"][0]["thread_d_mm"])
			out["per_motor"] = (j["bolts"] as Array).size()
			out["count"] = int(out["per_motor"]) * int(out["motors"])
			out["source"] = "%s; %d per motor are the drawn motor holes (%s), x %d motors" % [str(spec["source"]), int(out["per_motor"]), _key(float(out["thread_d_mm"])), int(out["motors"])]
			break
	return out


## How far a motor screw reaches past the arm and pad into the motor, mm: its length less the arm plate and the soft-mount pad. ONE figure,
## read by the stripping rows and the Hardware tab's engagement row. NAN when no motor screw is stated.
static func motor_screw_reach_mm(spec: Dictionary, plate_t_mm: float, pad_mm: float) -> float:
	if spec.is_empty() or not is_finite(float(spec.get("length_mm", NAN))):
		return NAN
	return float(spec["length_mm"]) - plate_t_mm - maxf(pad_mm, 0.0)


## The motor screw checks for one bolt: bending across the soft-mount gap and thread stripping. `ctx["soft_mount_mm"]` is the pad (0 none).
static func motor_screw_checks(_doc: AirframeDocument, bolt: Dictionary, plate_t_mm: float, axial_n: float, shear_n: float, ctx: Dictionary, screw_class: String) -> Array:
	var d := float(bolt["thread_d_mm"])
	var out: Array = []
	var gap := float(ctx.get("soft_mount_mm", 0.0))
	var proof := proof_stress_mpa(d, screw_class)
	if gap <= 0.0:
		# Not a pass: with no gap there is nothing to bend, so the check does not apply (grey, never a computed margin).
		var c := _missing(ID_MOTOR_BEND, "")
		c["reason"] = NOT_APPLICABLE_NO_GAP + " (no soft-mount pad is fitted, the motor sits on the arm, so the screw is not bent; it carries the side push in shear)"
		c["no_gap"] = true
		# Absent by choice, not unknown: "not applicable" is SourceTag's ABSENT marker, never "not sourced".
		c["tag"] = SourceTag.ABSENT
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
	var spec: Dictionary = ctx.get("motor_screw", {})
	if spec.is_empty():
		out.append(_missing(ID_MOTOR_STRIP_MOTOR, NO_MOTOR_SCREW))
		out.append(_missing(ID_MOTOR_STRIP, NO_MOTOR_SCREW))
		return out
	var reach := motor_screw_reach_mm(spec, plate_t_mm, gap)
	if not is_finite(reach):
		out.append(_missing(ID_MOTOR_STRIP_MOTOR, "%s; the motor screw's %s (%s)" % [MOTOR_DEPTH_MISSING, LENGTH_NOT_SOURCED, str(spec.get("source", ""))]))
		out.append(_missing(ID_MOTOR_STRIP, "%s; the motor screw's %s (%s)" % [MOTOR_DEPTH_MISSING, LENGTH_NOT_SOURCED, str(spec.get("source", ""))]))
		return out
	var reach_text := "the %s mm motor screw reaches %s mm past the %s mm arm and %s mm pad" % [_n2(float(spec["length_mm"])), _n2(reach), _n2(plate_t_mm), _n2(gap)]
	if not spec.has("thread_depth_mm") or not spec.has("thread_material_id"):
		out.append(_missing(ID_MOTOR_STRIP_MOTOR, "%s (%s)" % [MOTOR_DEPTH_MISSING, reach_text]))
		out.append(_missing(ID_MOTOR_STRIP, "%s (%s)" % [MOTOR_DEPTH_MISSING, reach_text]))
		return out
	var le := minf(reach, float(spec["thread_depth_mm"]))
	var mats := FrameMaterials.load_default()
	var cs := stripping_checks(float(spec["thread_d_mm"]), le, axial_n, shear_of(mats, str(spec["thread_material_id"])), screw_class, [ID_MOTOR_STRIP_MOTOR, ID_MOTOR_STRIP], "motor")
	for c in cs:
		if str(c["state"]) == OK:
			c["source"] = "engaged %s mm: %s, the motor tapped %s mm deep; %s" % [_n2(le), reach_text, _n2(float(spec["thread_depth_mm"])), str(c["source"])]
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
## length and the head the drawing stores, `head` -> `head_standards`; a standoff by thread, length and outer diameter); else density x the
## drawn geometry (`FrameHardware.item_mass_g`'s formula), derived, with both sources named. A screw whose length the drawing picked
## (`shank_len_is_assumed`) or whose head has no catalogue standard is ESTIMATE, and its source says which.
static func item_mass(item: Dictionary, mats: FrameMaterials) -> Dictionary:
	var kind := str(item.get("kind", ""))
	var row := catalogue_row(item)
	if not row.is_empty():
		var tag := SourceTag.SOURCED
		var notes: Array = []
		if kind == "screw" and bool(row.get("_heaviest", false)):
			tag = SourceTag.ESTIMATE
			notes.append(("head '%s' has no catalogue standard" % str(item["head"]) if str(item.get("head", "")) != "" else "head type not stored") + ": the heaviest listed head of this size, an upper bound")
		if kind == "screw" and bool(item.get("shank_len_is_assumed", false)):
			tag = SourceTag.ESTIMATE
			notes.append("%s: the drawing's %s mm is a picked length" % [LENGTH_NOT_SOURCED, _n2(float(item.get("shank_len_mm", 0.0)))])
		return {"g": float(row["g_each"]), "tag": tag, "source": "%s, %s g each (%s, opened %s)%s" % [str(row.get("name", "")), str(row["g_each"]), str(row["source_url"]), str(row.get("opened", "")),
			"; " + "; ".join(notes) if not notes.is_empty() else ""]}
	var g := FrameHardware.derived_mass_g(item, mats)
	var rec := mats.get_material(str(item.get("material_id", ""))) if mats != null else {}
	var dens: Dictionary = (data().get("density", {}) as Dictionary).get(str(item.get("material_id", "")), {})
	if g <= 0.0:
		return {"g": 0.0, "tag": SourceTag.NOT_SOURCED, "source": "no density for %s" % str(item.get("material_id", ""))}
	var dens_text := "density %s kg/m3 (%s)" % [_n0(mats.density(str(item.get("material_id", "")))), str(dens.get("source_url", "materials.json: %s" % str(rec.get("source", "")).substr(0, 60)))]
	var how := "shank at 0.85 of its diameter, head as a plain cylinder" if kind == "screw" else "the drawn section x length"
	var tag2 := SourceTag.DERIVED if not dens.is_empty() else SourceTag.ESTIMATE
	if kind == "screw" and bool(item.get("shank_len_is_assumed", false)):
		tag2 = SourceTag.ESTIMATE
	return {"g": g, "tag": tag2, "source": "derived: %s x the drawn geometry (%s); no catalogue lists this size" % [dens_text, how]}


## The catalogue standard of the head a screw item stores (`head`: "button" -> ISO 7380-1, "socket" -> ISO 4762), or "".
static func head_standard_of(item: Dictionary) -> String:
	if item.has("head_standard"):
		return str(item["head_standard"])
	if bool(item.get("countersunk", false)):
		return ""
	return str((data().get("head_standards", {}) as Dictionary).get(str(item.get("head", "")), ""))


## The catalogue row for an item, or `{}`. A screw is matched by thread, length and its head's standard; with no standard (head not
## stored, or one no catalogue row covers) the HEAVIEST listed head of that size is returned, marked `_heaviest`.
static func catalogue_row(item: Dictionary) -> Dictionary:
	var kind := str(item.get("kind", ""))
	if str(item.get("material_id", "")) == "":
		return {}
	if kind == "screw":
		return screw_row(str(item.get("material_id", "")), float(item.get("thread_d_mm", 0.0)), float(item.get("shank_len_mm", 0.0)), head_standard_of(item))
	if kind in ["standoff_round", "standoff_hex"]:
		for r in data().get("standoff_masses", []):
			if str(r.get("kind", "")) == kind and str(r.get("material_id", "")) == str(item.get("material_id", "")) \
					and absf(float(r["length_mm"]) - float(item.get("length_mm", 0.0))) <= 0.01 \
					and absf(float(r["outer_d_mm"]) - float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))) <= 0.01:
				return r
	return {}


## The catalogue screw row of this material, thread, length and head standard; `standard` "" = the heaviest listed head (`_heaviest`).
static func screw_row(material_id: String, d_mm: float, l_mm: float, standard: String) -> Dictionary:
	var best := {}
	for r in data().get("screw_masses", []):
		if str(r.get("material_id", "")) != material_id or absf(float(r["thread_d_mm"]) - d_mm) > 0.01 or absf(float(r["length_mm"]) - l_mm) > 0.01:
			continue
		if standard != "":
			if str(r["standard"]) == standard:
				return r
			continue
		if best.is_empty() or float(r["g_each"]) > float(best["g_each"]):
			best = r
	if not best.is_empty():
		best = best.duplicate()
		best["_heaviest"] = true
	return best


## The motor screws as one Hardware group, from the motor's listing (`motor_screw_spec`). The listing states no head type, so the mass is
## the heaviest listed head of that thread and length (an upper bound), ESTIMATE; the lightest is named beside it. No listing: a grey row,
## its mass NAN and left out of the sum.
static func motor_group(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		return {"key": "motor_screw", "kind": KIND_SCREW, "label": "Motor screws", "count": 0, "g_each": NAN, "g": NAN, "tag": SourceTag.NOT_SOURCED,
			"source": "not sourced: %s, so their count, size and mass are not known and they are left out of the hardware mass" % NO_MOTOR_SCREW, "items": [], "motor": true}
	var d := float(spec["thread_d_mm"])
	var l := float(spec["length_mm"])
	if not is_finite(l):
		var n := int(spec.get("count", 0))
		return {"key": "motor_screw", "kind": KIND_SCREW, "label": "%s motor screws" % (_key(d) if is_finite(d) else "Motor"), "count": n, "g_each": NAN, "g": NAN,
			"tag": SourceTag.NOT_SOURCED, "length_tag": SourceTag.NOT_SOURCED, "motor": true, "items": [],
			"source": "%s; %s, so no catalogue mass can be read and they are left out of the hardware mass" % [str(spec.get("source", "")), LENGTH_NOT_SOURCED]}
	var heavy := screw_row("steel_fastener", d, l, "")
	var label := "%s x %s mm motor screws" % [_key(d), _n2(l)]
	var base := "%d per motor x %d motors; thread, length and count from the motor's listing, %s" % [int(spec["per_motor"]), int(spec.get("motors", 0)), str(spec["source"])]
	if heavy.is_empty():
		return {"key": "motor_screw", "kind": KIND_SCREW, "label": label, "count": int(spec["count"]), "g_each": NAN, "g": NAN, "tag": SourceTag.NOT_SOURCED,
			"source": "%s; no catalogue lists an %s x %s screw, so the mass is not sourced and left out" % [base, _key(d), _n2(l)], "items": [], "motor": true}
	var light := {}
	for r in data().get("screw_masses", []):
		if absf(float(r["thread_d_mm"]) - d) <= 0.01 and absf(float(r["length_mm"]) - l) <= 0.01 and (light.is_empty() or float(r["g_each"]) < float(light["g_each"])):
			light = r
	var g_each := float(heavy["g_each"])
	return {"key": "motor_screw", "kind": KIND_SCREW, "label": label, "count": int(spec["count"]), "g_each": g_each, "g": g_each * int(spec["count"]), "tag": SourceTag.ESTIMATE,
		"source": "%s. The listing states no head type or material: %s, %s g each (%s), the heaviest listed head, an upper bound (lightest: %s, %s g)" % [base,
			str(heavy.get("name", "")), str(heavy["g_each"]), str(heavy["source_url"]), str(light.get("name", "")), str(light.get("g_each", ""))], "items": [], "motor": true}


## The hardware grouped for the Hardware tab: screws by thread, length and head, standoffs by size, `[{key, kind, label, count, g_each, g, tag,
## source, items}]`. `motor`: null (no build known) drops the drawn motor screws and lists no motor group; a Dictionary (`motor_screw_spec`, `{}` when the listing states none) adds the
## motor's screws as their own group and drops any screw the drawing tags `motor_screw` (the listing's count replaces the drawing's).
static func groups(doc: AirframeDocument, mats: FrameMaterials, motor: Variant = null) -> Array:
	# No build known: the drawn motor screws (their lengths picked) are still never priced or counted; no motor group is listed.
	var known := motor is Dictionary
	var by := {}
	var order: Array = []
	if doc == null:
		return []
	for item in doc.hardware:
		var kind := str(item.get("kind", ""))
		if kind == "screw" and bool(item.get("motor_screw", false)):
			continue
		var key := ""
		var label := ""
		if kind == "screw":
			var std := head_standard_of(item)
			key = "screw|%s|%s|%s|%s" % [_n2(float(item.get("thread_d_mm", 0.0))), _n2(float(item.get("shank_len_mm", 0.0))), std, str(item.get("shank_len_is_assumed", false))]
			label = "%s x %s mm %sscrews" % [_key(float(item.get("thread_d_mm", 0.0))), _n2(float(item.get("shank_len_mm", 0.0))), "%s head " % str(item["head"]) if str(item.get("head", "")) != "" else ""]
		else:
			key = "%s|%s|%s" % [kind, _n2(float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))), _n2(float(item.get("length_mm", 0.0)))]
			label = "%s x %s mm standoffs (%s mm %s)" % [_key(float(item.get("bore_d_mm", 0.0))), _n2(float(item.get("length_mm", 0.0))),
				_n2(float(item.get("outer_d_mm", item.get("across_flats_mm", 0.0)))), "round" if kind == "standoff_round" else "hex"]
		if not by.has(key):
			var m := item_mass(item, mats)
			by[key] = {"key": key, "kind": KIND_SCREW if kind == "screw" else KIND_STANDOFF, "label": label, "count": 0, "g_each": float(m["g"]), "g": 0.0,
				"thread_d_mm": float(item.get("thread_d_mm", NAN)) if kind == "screw" else NAN,
				"tag": str(m["tag"]), "source": str(m["source"]), "items": []}
			order.append(key)
		var g: Dictionary = by[key]
		g["count"] = int(g["count"]) + 1
		g["g"] = float(g["g"]) + float(g["g_each"])
		(g["items"] as Array).append(item)
	var out: Array = []
	for k in order:
		out.append(by[k])
	if not known:
		return out
	var spec: Dictionary = for_doc(motor, doc)
	var mg := motor_group(spec)
	mg["thread_d_mm"] = float(spec.get("thread_d_mm", NAN))
	out.append(mg)
	return out


## The hardware mass: `{g, tag, excluded}`: the sum of every group with a mass, its tag the weakest of theirs, and what is left out
## (signal wire runs always; motor screws when their mass is not sourced), worded for the row.
static func mass_total(doc: AirframeDocument, mats: FrameMaterials, motor: Variant = null) -> Dictionary:
	var total := 0.0
	var tags: Array = []
	var excluded: Array = ["signal wire runs"]
	for g in groups(doc, mats, motor):
		if is_finite(float(g["g"])):
			total += float(g["g"])
			tags.append(str(g["tag"]))
		else:
			excluded.append(_lower_first(str(g["label"])))
	return {"g": total, "tag": _weakest(tags) if not tags.is_empty() else SourceTag.NOT_SOURCED, "excluded": excluded}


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


## "Motor screws" -> "motor screws", but "M3 motor screws" stays (a thread size keeps its capital).
static func _lower_first(t: String) -> String:
	if t.length() >= 2 and t[0] == "M" and t[1] >= "0" and t[1] <= "9":
		return t
	return t.substr(0, 1).to_lower() + t.substr(1)


## The weakest of several source tags (SourceTag.STRENGTH order: not sourced < estimate < derived < sourced < measured).
static func _weakest(tags: Array) -> String:
	var best := SourceTag.MEASURED
	for t in tags:
		var i := SourceTag.STRENGTH.find(str(t))
		if i >= 0 and i < SourceTag.STRENGTH.find(best):
			best = str(t)
	return best
