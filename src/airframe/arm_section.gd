class_name ArmSection
extends RefCounted
## The cross-section model of one arm (tube-arm spec section 1): plate, rect_tube or round_tube, along an arm
## made of 1..n segments, each segment uniform or tapered. Pure data and closed forms: no scene, no catalog.
##
## An arm with NO model is a plate arm, exactly as before: the frame document's plate outline stays the source of
## truth and nothing here is consulted (the plate default is bit-identical). A model is stored on a frame record as
##   {"segments": [segment, ...], "material_id": "<materials.json id>" | "material_custom": {...}}
## segment = {"length_mm", "section", "section_end"?}; section_end present = linear taper from section to it.
## section = {"kind": "plate", "width_mm", "thickness_mm"}
##         | {"kind": "rect_tube", "width_mm", "height_mm", "wall_mm"}   (height = depth in the bending direction)
##         | {"kind": "round_tube", "od_mm", "wall_mm"}
##
## EVERYTHING DERIVED, NOTHING TYPED: area, second moment and mass are closed forms of the dimensions and a
## density. Warnings never block; only a section that cannot be evaluated (non-positive or non-finite size, wall
## that leaves no hole-free solid is a WARNING, not a refusal) is a problem.

const KIND_PLATE := "plate"
const KIND_RECT := "rect_tube"
const KIND_ROUND := "round_tube"
const KINDS := [KIND_PLATE, KIND_RECT, KIND_ROUND]
const MIN_WALL_MM := 0.3


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

static func round_section(od_mm: float, wall_mm: float) -> Dictionary:
	return {"kind": KIND_ROUND, "od_mm": od_mm, "wall_mm": wall_mm}


static func rect_section(width_mm: float, height_mm: float, wall_mm: float) -> Dictionary:
	return {"kind": KIND_RECT, "width_mm": width_mm, "height_mm": height_mm, "wall_mm": wall_mm}


static func plate_section(width_mm: float, thickness_mm: float) -> Dictionary:
	return {"kind": KIND_PLATE, "width_mm": width_mm, "thickness_mm": thickness_mm}


static func segment(len_mm: float, section: Dictionary, section_end: Dictionary = {}) -> Dictionary:
	var out := {"length_mm": len_mm, "section": section}
	if not section_end.is_empty():
		out["section_end"] = section_end
	return out


## A one-segment arm of one section along its whole length.
static func uniform(len_mm: float, section: Dictionary, material_id: String = "") -> Dictionary:
	return {"segments": [segment(len_mm, section)], "material_id": material_id}


# ---------------------------------------------------------------------------
# One section: area and second moment (mm units in, SI out)
# ---------------------------------------------------------------------------

## Solid area of a section, m^2. 0.0 when the section cannot be evaluated.
static func area_m2(sec: Dictionary) -> float:
	var kind := String(sec.get("kind", ""))
	match kind:
		KIND_ROUND:
			var od := float(sec.get("od_mm", 0.0))
			var id := od - 2.0 * float(sec.get("wall_mm", 0.0))
			if id < 0.0:
				id = 0.0
			return PI / 4.0 * (od * od - id * id) * 1.0e-6
		KIND_RECT:
			var w := float(sec.get("width_mm", 0.0))
			var h := float(sec.get("height_mm", 0.0))
			var t := float(sec.get("wall_mm", 0.0))
			var iw := maxf(w - 2.0 * t, 0.0)
			var ih := maxf(h - 2.0 * t, 0.0)
			return (w * h - iw * ih) * 1.0e-6
		KIND_PLATE:
			return float(sec.get("width_mm", 0.0)) * float(sec.get("thickness_mm", 0.0)) * 1.0e-6
	return 0.0


## Second moment of area about the bending axis, m^4 (round: any axis; rect: height is the depth; plate: thickness).
static func second_moment_m4(sec: Dictionary) -> float:
	var kind := String(sec.get("kind", ""))
	match kind:
		KIND_ROUND:
			var od := float(sec.get("od_mm", 0.0))
			var id := maxf(od - 2.0 * float(sec.get("wall_mm", 0.0)), 0.0)
			return PI / 64.0 * (pow(od, 4.0) - pow(id, 4.0)) * 1.0e-12
		KIND_RECT:
			var w := float(sec.get("width_mm", 0.0))
			var h := float(sec.get("height_mm", 0.0))
			var t := float(sec.get("wall_mm", 0.0))
			var iw := maxf(w - 2.0 * t, 0.0)
			var ih := maxf(h - 2.0 * t, 0.0)
			return (w * pow(h, 3.0) - iw * pow(ih, 3.0)) / 12.0 * 1.0e-12
		KIND_PLATE:
			return float(sec.get("width_mm", 0.0)) * pow(float(sec.get("thickness_mm", 0.0)), 3.0) / 12.0 * 1.0e-12
	return 0.0


## Every numeric dimension of a section, interpolated: u = 0 is `a`, u = 1 is `b`.
static func lerp_section(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out := a.duplicate()
	for k in a.keys():
		if k != "kind" and b.has(k):
			out[k] = lerpf(float(a[k]), float(b[k]), u)
	return out


# ---------------------------------------------------------------------------
# The arm (segments)
# ---------------------------------------------------------------------------

static func segments_of(model: Dictionary) -> Array:
	var s: Variant = model.get("segments", [])
	return s if s is Array else []


## True when the model has at least one segment (the arm is NOT a plate default).
static func is_set(model: Dictionary) -> bool:
	return not segments_of(model).is_empty()


static func length_mm(model: Dictionary) -> float:
	var total := 0.0
	for seg in segments_of(model):
		total += float((seg as Dictionary).get("length_mm", 0.0))
	return total


## Section at station s (m from the root). Clamped to the arm's ends. {} with no segments.
static func section_at(model: Dictionary, s_m: float) -> Dictionary:
	var x_mm := clampf(s_m * 1000.0, 0.0, length_mm(model))
	var start := 0.0
	var segs := segments_of(model)
	for i in range(segs.size()):
		var seg: Dictionary = segs[i]
		var seg_len := float(seg.get("length_mm", 0.0))
		if x_mm <= start + seg_len or i == segs.size() - 1:
			var sec: Dictionary = seg["section"]
			if not seg.has("section_end") or seg_len <= 0.0:
				return sec
			return lerp_section(sec, seg["section_end"], clampf((x_mm - start) / seg_len, 0.0, 1.0))
		start += seg_len
	return {}


## Half the section's depth (the up direction), metres: how far its top and bottom surfaces sit from the arm's axis.
static func half_depth_m(sec: Dictionary) -> float:
	match String(sec.get("kind", "")):
		KIND_ROUND: return float(sec.get("od_mm", 0.0)) * 0.5e-3
		KIND_RECT: return float(sec.get("height_mm", 0.0)) * 0.5e-3
		KIND_PLATE: return float(sec.get("thickness_mm", 0.0)) * 0.5e-3
	return 0.0


## Where the arm's root stands from the aircraft's centre when its motor is `arm_m` out, metres. 0 = it runs from the centre.
## An arm shorter than that is drawn ENDING at its motor: the motor's position is the one the physics flies.
static func root_m(model: Dictionary, arm_m: float) -> float:
	var gap := arm_m - length_mm(model) * 1.0e-3
	return gap if gap > 1.0e-6 else 0.0


# ---------------------------------------------------------------------------
# Where the tube is HELD (the arm length rule, shared with ArmClamp's plate arms)
# ---------------------------------------------------------------------------

## Set on a model that `free_model` already cut: the millimetres of tube the hub holds (taken off its root). A second call sees it
## and leaves the model alone, so the held part is never taken off twice.
const FREE_CUT_KEY := "free_cut_mm"


## The radius of the hub plates the tube bolts to, mm; 0 when the model does not say (where the arm is held is then not sourced).
static func hub_radius_mm(model: Dictionary) -> float:
	var hub: Variant = model.get("hub", null)
	if not (hub is Dictionary):
		return 0.0
	var plates: Variant = (hub as Dictionary).get("plates", null)
	if not (plates is Dictionary):
		return 0.0
	var r := float((plates as Dictionary).get("radius_mm", 0.0))
	return r if is_finite(r) and r > 0.0 else 0.0


## Where a tube arm is held and how long its free part is, `arm_m` being the motor's distance from the centre (metres; <= 0 means
## the tube's own length). The tube is clamped where the hub plates let go of it: the bending starts at
## max(hub radius, where the tube itself starts) and runs to the motor.
## Keys: known (the hub radius is stated), hub_mm, root_mm (where the tube starts, from the centre), bend_root_mm, tube_mm (as built),
## held_mm (of the tube: bend root minus root), free_mm (tube_mm - held_mm), inside_hub (the hub covers the whole tube).
static func hold_of(model: Dictionary, arm_m: float = 0.0) -> Dictionary:
	var tube_mm := length_mm(model) + float(model.get(FREE_CUT_KEY, 0.0))
	var hub_mm := hub_radius_mm(model)
	var root_mm := maxf(arm_m * 1000.0 - tube_mm, 0.0) if arm_m > 0.0 else 0.0
	if root_mm < 1.0e-3:
		root_mm = 0.0
	var already := float(model.get(FREE_CUT_KEY, 0.0))
	var held := already
	if already <= 0.0 and hub_mm > 0.0:
		held = maxf(hub_mm - root_mm, 0.0)
	var inside := held >= tube_mm - 1.0e-6
	if inside:
		held = 0.0
	return {"known": hub_mm > 0.0, "hub_mm": hub_mm, "root_mm": root_mm, "bend_root_mm": root_mm + held, "tube_mm": tube_mm,
		"held_mm": held, "free_mm": tube_mm - held, "inside_hub": inside}


## The part of the tube that bends: the model with the held part taken off its root, joints inside the hub gone (they do not flex),
## the others re-measured from the new root. The model itself, untouched, when the hub radius is not stated, the hub does not reach
## past where the tube starts, the hub covers the whole tube, or it is already a free model. Mass is NOT carried by this model: the
## whole tube and joints are the frame's mass (the catalogue's), and the part that bends is all the bending maths needs.
static func free_model(model: Dictionary, arm_m: float = 0.0) -> Dictionary:
	if model.has(FREE_CUT_KEY):
		return model
	var hold := hold_of(model, arm_m)
	var cut := float(hold["held_mm"])
	if cut <= 0.0:
		return model
	var out := model.duplicate(true)
	var segs: Array = []
	var start := 0.0
	for seg in segments_of(model):
		var seg_mm := float((seg as Dictionary)["length_mm"])
		var end := start + seg_mm
		if end <= cut + 1.0e-9:
			start = end
			continue
		var s: Dictionary = (seg as Dictionary).duplicate(true)
		if start < cut:
			var u := (cut - start) / seg_mm
			if s.has("section_end"):
				s["section"] = lerp_section(seg["section"], seg["section_end"], u)
			s["length_mm"] = end - cut
		segs.append(s)
		start = end
	out["segments"] = segs
	var joints: Array = []
	for j in ArmJoint.joints_of(model):
		var st := float((j as Dictionary).get("station_mm", 0.0))
		if st == 0.0 or st >= cut:
			var moved: Dictionary = (j as Dictionary).duplicate(true)
			moved["station_mm"] = 0.0 if st == 0.0 else st - cut
			joints.append(moved)
	if model.has("joints"):
		out["joints"] = joints
	out[FREE_CUT_KEY] = cut
	return out


## `free_model` of a catalogue frame record (its arm_model, with the motor distance of its specs): the one door every figure of a
## tube arm's bending goes through. {} when the frame has no arm model.
static func free_of_frame(frame: Dictionary) -> Dictionary:
	var model: Variant = frame.get("arm_model", {})
	if not (model is Dictionary) or (model as Dictionary).is_empty():
		return {}
	var specs: Variant = frame.get("specs", {})
	var arm_mm := float((specs as Dictionary).get("arm_mm", 0.0)) if specs is Dictionary else 0.0
	return free_model(model, arm_mm * 1.0e-3)


## The hold of a frame record, as `hold_of`.
static func hold_of_frame(frame: Dictionary) -> Dictionary:
	var model: Variant = frame.get("arm_model", {})
	if not (model is Dictionary):
		return hold_of({}, 0.0)
	var specs: Variant = frame.get("specs", {})
	var arm_mm := float((specs as Dictionary).get("arm_mm", 0.0)) if specs is Dictionary else 0.0
	return hold_of(model, arm_mm * 1.0e-3)


## Volume of the arm, m^3. Simpson per segment: the area of a linearly tapered tube is a quadratic in the
## station, which Simpson integrates exactly (uniform segments are trivially exact).
static func volume_m3(model: Dictionary) -> float:
	var v := 0.0
	for seg in segments_of(model):
		var len_m := float((seg as Dictionary).get("length_mm", 0.0)) * 1.0e-3
		var a0 := area_m2(seg["section"])
		var a1 := area_m2(seg["section_end"]) if seg.has("section_end") else a0
		var am := area_m2(lerp_section(seg["section"], seg["section_end"], 0.5)) if seg.has("section_end") else a0
		v += len_m / 6.0 * (a0 + 4.0 * am + a1)
	return v


static func mass_kg(model: Dictionary, density_kg_m3: float) -> float:
	return volume_m3(model) * density_kg_m3


# ---------------------------------------------------------------------------
# Problems (cannot be evaluated) and warnings (can, but look wrong; never block)
# ---------------------------------------------------------------------------

static func _positive(x: Variant) -> bool:
	return (x is float or x is int) and is_finite(float(x)) and float(x) > 0.0


static func _dims_of(kind: String) -> Array:
	match kind:
		KIND_ROUND: return ["od_mm", "wall_mm"]
		KIND_RECT: return ["width_mm", "height_mm", "wall_mm"]
		KIND_PLATE: return ["width_mm", "thickness_mm"]
	return []


static func section_problems(sec: Dictionary, where: String) -> Array[String]:
	var out: Array[String] = []
	var kind := String(sec.get("kind", ""))
	if not (kind in KINDS):
		out.append("%s: section kind \"%s\" is not one of plate, rect_tube, round_tube" % [where, kind])
		return out
	for d in _dims_of(kind):
		if not _positive(sec.get(d)):
			out.append("%s: %s must be a positive number" % [where, d])
	return out


## Reasons the model cannot be evaluated. Empty = every number below is derivable.
static func problems(model: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var segs := segments_of(model)
	if segs.is_empty():
		out.append("an arm section needs at least one segment")
		return out
	for i in range(segs.size()):
		var seg: Variant = segs[i]
		var where := "segment %d" % (i + 1)
		if not (seg is Dictionary) or not (seg as Dictionary).get("section") is Dictionary:
			out.append("%s has no section" % where)
			continue
		if not _positive((seg as Dictionary).get("length_mm")):
			out.append("%s: length_mm must be a positive number" % where)
		out.append_array(section_problems(seg["section"], where))
		if seg.has("section_end"):
			var end: Variant = seg["section_end"]
			if not (end is Dictionary):
				out.append("%s: section_end is not a section" % where)
			else:
				out.append_array(section_problems(end, where + " end"))
				if String(end.get("kind", "")) != String(seg["section"].get("kind", "")):
					out.append("%s: a taper keeps its section kind (start %s, end %s)" % [
						where, seg["section"].get("kind", ""), end.get("kind", "")])
	return out


static func _wall_warnings(sec: Dictionary, where: String) -> Array[String]:
	var out: Array[String] = []
	var kind := String(sec.get("kind", ""))
	if kind != KIND_ROUND and kind != KIND_RECT:
		return out
	var wall := float(sec.get("wall_mm", 0.0))
	var smallest := float(sec.get("od_mm", 0.0)) if kind == KIND_ROUND else minf(float(sec.get("width_mm", 0.0)), float(sec.get("height_mm", 0.0)))
	if wall >= smallest / 2.0:
		out.append("%s: wall %.1f mm leaves no hole (half the %.1f mm outside is %.1f mm): it is a solid bar, not a tube" % [
			where, wall, smallest, smallest / 2.0])
	if wall < MIN_WALL_MM:
		out.append("%s: wall %.2f mm is under %.1f mm; no tube is made that thin and the wall would buckle" % [
			where, wall, MIN_WALL_MM])
	return out


## Never blocks. A length is never warned on here (a long tube gets a real resonance figure, not a refusal).
static func warnings(model: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not problems(model).is_empty():
		return out
	var segs := segments_of(model)
	for i in range(segs.size()):
		var where := "segment %d" % (i + 1)
		out.append_array(_wall_warnings(segs[i]["section"], where))
		if segs[i].has("section_end"):
			out.append_array(_wall_warnings(segs[i]["section_end"], where + " end"))
	return out


# ---------------------------------------------------------------------------
# Words
# ---------------------------------------------------------------------------

static func _mm(x: float) -> String:
	return "%.1f" % x


## One section in words: "round tube 30.0 OD x 1.5 wall", "rect tube 30.0 x 20.0 x 2.0 wall", "plate 12.0 x 3.0".
static func section_text(sec: Dictionary) -> String:
	match String(sec.get("kind", "")):
		KIND_ROUND:
			return "round tube %s OD x %s wall" % [_mm(float(sec["od_mm"])), _mm(float(sec["wall_mm"]))]
		KIND_RECT:
			return "rect tube %s x %s x %s wall" % [_mm(float(sec["width_mm"])), _mm(float(sec["height_mm"])), _mm(float(sec["wall_mm"]))]
		KIND_PLATE:
			return "plate %s x %s" % [_mm(float(sec["width_mm"])), _mm(float(sec["thickness_mm"]))]
	return ""


## The inspector's arm sentence, never with a zero in it: "" when the model is unset or cannot be evaluated.
## One uniform segment: "round tube 30.0 OD x 1.5 wall x 620 mm". Otherwise the root section, then a count.
static func summary(model: Dictionary) -> String:
	if not is_set(model) or not problems(model).is_empty():
		return ""
	var segs := segments_of(model)
	var len_txt := "%.0f mm" % length_mm(model)
	if segs.size() == 1 and not segs[0].has("section_end"):
		return "%s x %s" % [section_text(segs[0]["section"]), len_txt]
	var tapered := false
	for s in segs:
		tapered = tapered or s.has("section_end")
	return "%d segments%s, %s at the root, %s long" % [segs.size(), " (tapered)" if tapered else " (stepped)",
		section_text(segs[0]["section"]), len_txt]


# ---------------------------------------------------------------------------
# Material of the arm
# ---------------------------------------------------------------------------

## A material the builder typed: always available, always "yours". {} (invalid) unless density and modulus are > 0.
static func custom_material(name: String, density_kg_m3: float, youngs_modulus_gpa: float, strength_mpa: float = 0.0) -> Dictionary:
	var specs := {"density_kg_m3": density_kg_m3, "youngs_modulus_gpa": youngs_modulus_gpa}
	if strength_mpa > 0.0:
		specs["strength_mpa"] = strength_mpa
	return {"name": name, "specs": specs, "provenance": "yours"}


## Whose numbers the model's sizes and joints are: "estimated" when the model says so itself (a built-in frame's, F5), else
## "yours" (the only other way to get a model is to type one).
static func owner_tier(model: Dictionary) -> String:
	return String(model.get("tier", "yours"))


## {name, density_kg_m3, youngs_modulus_gpa, strength_mpa, provenance, ok}. provenance is "published" /
## "estimated" for a table row (its own `tier`), "yours" for a custom material. Never borrows another row's
## moduli: an unknown id is not ok.
static func resolve_material(model: Dictionary, table: FrameMaterials) -> Dictionary:
	var custom: Variant = model.get("material_custom", null)
	if custom is Dictionary:
		var sp: Dictionary = (custom as Dictionary).get("specs", {})
		var ok := float(sp.get("density_kg_m3", 0.0)) > 0.0 and float(sp.get("youngs_modulus_gpa", 0.0)) > 0.0
		return {"name": String(custom.get("name", "custom material")), "density_kg_m3": float(sp.get("density_kg_m3", 0.0)),
			"youngs_modulus_gpa": float(sp.get("youngs_modulus_gpa", 0.0)), "strength_mpa": float(sp.get("strength_mpa", 0.0)),
			"provenance": "yours", "ok": ok}
	var row := table.get_material(String(model.get("material_id", ""))) if table != null else {}
	if row.is_empty():
		return {"name": "", "density_kg_m3": 0.0, "youngs_modulus_gpa": 0.0, "strength_mpa": 0.0, "provenance": "unknown", "ok": false}
	var specs: Dictionary = row["specs"]
	return {"name": String(row.get("name", "")), "density_kg_m3": float(specs["density_kg_m3"]),
		"youngs_modulus_gpa": float(specs.get("youngs_modulus_gpa", 0.0)), "strength_mpa": float(specs.get("strength_mpa", 0.0)),
		# A model that is itself an estimate names a tube nobody specified, so a published row is only a stand-in for it.
		"provenance": "estimated" if owner_tier(model) == "estimated" else String((row.get("catalog", {}) as Dictionary).get("tier", "published")), "ok": true}
