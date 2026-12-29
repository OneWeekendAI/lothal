class_name ArmStrength
extends RefCounted
## How hard an arm is to break, said against frames a builder knows (airframe gaps G4, airframe.md §4.5).
##
## ## Why not MPa
##
## The Arms page already prints root stress per newton. It is correct and nobody can use it: a
## builder does not know what 4.2 MPa/N means for their arm, and the only thing they would do with it
## is compare it against another frame's — which they cannot, because no vendor prints one. So this
## file does that comparison for them. It computes ONE capacity figure per arm, computes the same
## figure for every plate frame in the catalog from the preset the app already generates for it, and
## says where the arm falls: "about as strong as the 5" Freestyle, stronger than 9 of 14".
##
## ## The capacity figure
##
## The tip load that first brings some section of the arm to the material's strength:
##
##     F_break = min over s of  sigma_u * b(s) * t^2 / (6 * (L - s))
##
## — `ArmBeam.bending_stress_pa` per newton, inverted, at every authored station. The minimum is
## taken over the whole span, not only the root: a necked arm (a lightening cut, a narrow waist
## between root and motor) breaks at the neck, and a root-only figure would rank it as strong as the
## un-necked arm. On a piecewise-linear width profile b/(L-s) is linear-over-linear on each segment
## and so monotone there, which means the minimum lies ON a station: checking the stations is exact,
## not a sampling. The tip station (s = L, zero moment) is excluded.
##
## Also reported: the ROOT MOMENT CAPACITY, sigma_u * b(0) * t^2 / 6 — the bending moment the root
## section takes before it reaches strength. Both are ENGINEERING-GRADE physics (§8: root stress is
## a standard closed form) multiplied by a strength figure whose own tier is read from
## materials.json (`FrameMaterials.strength_tier`) and printed beside it.
##
## ## What this does NOT say, and must never say
##
## A crash is an impact. How hard an arm is hit depends on the motor's mass, the speed, what it lands
## on and how much the frame gives — none of which is modelled. §4.5's crash case is an `n`-g tip
## load with `n` a stated assumption, CHARACTERISTIC. So this file never names a fall height and never
## says an arm "survives" anything. It says which arms are stronger than which, under the same tip
## load: a RANKING (§8 characteristic), and the page footnote says so in those words.
##
## ## The references, honestly
##
## Every reference is a catalog frame's GENERATED preset (`AirframeDocument.from_catalog_frame`):
## its arm thickness is sourced (A2b), but its arm WIDTH is the generator's assumption for every
## frame that publishes none — which is all of them but one (§9a). The ranking is therefore against
## what the app believes those frames are, and the page says that, rather than implying the vendor's
## real arm was measured. Moulded frames (the 65 mm whoop) have no plate arm and are left out, and
## the count says "of N plate frames" so the omission is visible.

## Within this fraction of a reference's capacity, the arm is "about as strong as" it. Beyond it the
## wording becomes "between A and B". Not fitted to anything: ±10% is half the ±20% §8 allows the
## engineering-grade stress itself, so "about as strong" never claims more precision than the physics
## underneath has.
const ABOUT_SAME_FRACTION := 0.10

## A drawn arm belongs to a size class when the nearest catalog frame's arm length is within this
## fraction of its own AND every catalog frame inside that window is of the same `size_class`. When
## either fails, the class is not decidable and the comparison is against all frames (the brief:
## compare against all rather than guess a class).
const CLASS_ARM_FRACTION := 0.10

## Two references closer than this are the same capacity to print (the 5" Deadcat and the Evoque F5
## V3 are both 6 mm arms at 118 mm on the same generator — the same arm). Relative.
const TIE_FRACTION := 1.0e-6

## How the strength figure is labelled when materials.json states no tier for it. Not
## "engineering": an unstated tier is not a claimed one.
const UNSTATED_TIER := "tier unstated"

static var _default_references: Array = []
static var _shared_materials: FrameMaterials


## The shipped material table, loaded once — for callers (FrameWarnings) that are handed no table.
static func shared_materials() -> FrameMaterials:
	if _shared_materials == null:
		_shared_materials = FrameMaterials.load_default()
	return _shared_materials


# ---------------------------------------------------------------------------
# The arm
# ---------------------------------------------------------------------------

## The weakest arm of a document as a beam, measured off its own outline, or null. The ONE definition: `AirframePanel.arm_beam`
## calls this, so the Arms page and the reference table cannot be measuring two different arms. EVERY arm is measured (`arm_set`)
## and the one that breaks under the lowest tip load is the answer, so weakening any arm moves the figure; a frame whose arms are
## all alike gives the first arm's beam, exactly as before.
##
## The beam starts where the arm is HELD (`ArmClamp`: the edge of the plate that grips it), not at the arm's declared root, so
## `length_m` is the FREE length and every figure that follows from the beam (mode, stiffness, break load, crash speed) is
## about the part of the arm that bends. Null when no arm can be measured or every arm lies wholly inside its plate.
static func beam_of(document: AirframeDocument, materials: FrameMaterials) -> ArmBeam:
	return arm_set(document, materials)["weakest_beam"]


## Every arm plate of a document measured: `{arms, count, differs, weakest, modal, weakest_beam, modal_beam, weakest_name,
## modal_name}`. `arms` has one `{index, name, beam, group}` per measurable arm in document order (`index` is the plate's place
## among the arms). `weakest` / `modal` are positions in `arms` of the arm with the lowest breaking load and the lowest bare
## first mode (-1 when none can be measured; the FIRST such arm when several are equal). `differs` is true when the measurable
## arms are not all the same shape up to rotation or mirroring. Arms of one shape are measured once and share their beam.
static func arm_set(document: AirframeDocument, materials: FrameMaterials) -> Dictionary:
	var out := {"arms": [], "count": 0, "differs": false, "weakest": -1, "modal": -1,
		"weakest_beam": null, "modal_beam": null, "weakest_name": "", "modal_name": "", "unmeasured": []}
	if document == null:
		return out
	var plates: Array = []
	var plate_at: Array = []   # where each arm plate sits in `document.plates` (the arm's ordinal is NOT that: plates come first in a drawn frame)
	for pi in document.plates.size():
		var candidate: Dictionary = document.plates[pi]
		if str(candidate.get("role", "")) == AirframeDocument.ROLE_ARM:
			plates.append(candidate)
			plate_at.append(pi)
	out["count"] = plates.size()
	var measured: Array = []   # one entry per distinct shape: {shape, beam, break_n, hz}
	var arms: Array = []
	var unmeasured: Array = []
	for k in plates.size():
		var plate: Dictionary = plates[k]
		var hold := ArmClamp.hold(document, plate)
		if not bool(hold["ok"]):
			unmeasured.append(_unmeasured_name(plate, k))
			continue
		var shape := shape_of(document, plate, hold)
		# The arm's angle to the sheet's 0/90 weave (laid along the plan's x axis, as the Cut tab draws it): grip to motor end.
		var off := weave_off_deg(hold["clamp"] as Vector2, hold["tip"] as Vector2)
		# Only a printed arm is rated by its plan angle (which way it crosses the layers): four alike cut arms are measured once.
		var printed := materials != null and materials.process(document.plate_material_id(plate)) == FrameMaterials.PROCESS_PRINTED
		var entry: Dictionary = {}
		for seen in measured:
			if same_shape(seen["shape"], shape) and absf(float(seen["off"]) - off) < 0.01 \
					and (not printed or absf(float(seen.get("plan", 0.0)) - plan_deg(hold["clamp"] as Vector2, hold["tip"] as Vector2)) < 0.01) \
					and seen.get("printing", {}) == document.plate_printing(plate):
				entry = seen
				break
		if entry.is_empty():
			var grip: Vector2 = hold["clamp"]
			var tip: Vector2 = hold["tip"]
			var beam := ArmProfile.beam_flat(
				plate.get("outline", PackedFloat64Array()), grip.x, grip.y, tip.x, tip.y,
				AirframeDocument.plate_thickness_mm(plate), document.plate_material_id(plate),
				materials, 0.0, plate.get("holes", []))
			if beam != null:
				beam.cut_angle_deg = off
				beam.print_angle_deg = plan_deg(grip, tip)
				beam.weave_known = document.weave_given
				var printing := document.plate_printing(plate)
				beam.print_orientation = str(printing["orientation"])
				beam.print_infill_pct = float(printing["infill_pct"])
				beam.print_shape = str(printing["shape"])
			var cap := capacity(beam, materials)
			entry = {"shape": shape, "beam": beam, "off": off, "plan": plan_deg(hold["clamp"] as Vector2, hold["tip"] as Vector2), "printing": document.plate_printing(plate),
				"break_n": float(cap["break_load_n"]) if bool(cap["known"]) else INF,
				"hz": beam.resonance_hz() if beam != null else INF}
			measured.append(entry)
		if entry["beam"] == null:
			unmeasured.append(_unmeasured_name(plate, k))
			continue
		arms.append({"index": k, "plate_index": int(plate_at[k]), "name": _arm_name(hold["tip"] as Vector2), "beam": entry["beam"],
			"group": 0, "break_n": float(entry["break_n"]), "hz": float(entry["hz"])})
	out["unmeasured"] = unmeasured
	if arms.is_empty():
		return out
	var names := {}
	for a in arms:
		names[a["name"]] = int(names.get(a["name"], 0)) + 1
	for a in arms:
		if int(names[a["name"]]) > 1:
			a["name"] = "%s (arm %d)" % [a["name"], int(a["index"]) + 1]
	# Arms whose breaking load, first mode and free length agree to 0.01% are one arm: a drawing's four arms differ by a hundredth of
	# a micrometre of CAD rounding, which must not make one of them "the weakest" or put a name on the screen.
	var first_of: Array = []
	for i in arms.size():
		var same := i
		for j in i:
			if int(first_of[j]) == j and _alike(arms[i], arms[j]):
				same = j
				break
		first_of.append(same)
		arms[i]["group"] = same
	var weakest := 0
	var modal := 0
	var groups := {}
	for i in arms.size():
		groups[arms[i]["group"]] = true
		if float(arms[i]["break_n"]) < float(arms[weakest]["break_n"]) * (1.0 - ALIKE_FRACTION):
			weakest = i
		if float(arms[i]["hz"]) < float(arms[modal]["hz"]) * (1.0 - ALIKE_FRACTION):
			modal = i
	out["arms"] = arms
	out["differs"] = groups.size() > 1
	out["weakest"] = weakest
	out["modal"] = modal
	out["weakest_beam"] = arms[weakest]["beam"]
	out["modal_beam"] = arms[modal]["beam"]
	out["weakest_name"] = arms[weakest]["name"]
	out["modal_name"] = arms[modal]["name"]
	# What a page may SAY about which arm: every arm that ties for the lowest (within the same band), and nothing when they all do,
	# so an arm nobody touched is never named as weakest while the figure is the same on all four.
	out["weakest_label"] = _tied_names(arms, "break_n")
	out["modal_label"] = _tied_names(arms, "hz")
	return out


## Degrees, 0..180: the line grip -> tip measured from the plan's x axis (left-right), folded only by half a turn (a line).
static func plan_deg(grip: Vector2, tip: Vector2) -> float:
	var d := tip - grip
	if d.length() < 1.0e-9:
		return 0.0
	var a := fposmod(rad_to_deg(atan2(d.y, d.x)), 180.0)
	return 0.0 if a > 180.0 - 1.0e-6 else a


## Degrees (0..45) between the line grip -> tip and the nearest axis of a 0/90 weave laid along the plan's x axis. The cut sheet
## keeps the drawn rotation (CutSuppliers.weave), so the drawing IS the layout.
static func weave_off_deg(grip: Vector2, tip: Vector2) -> float:
	var d := tip - grip
	if d.length() < 1.0e-9:
		return 0.0
	var a := fposmod(rad_to_deg(atan2(d.y, d.x)), 90.0)
	return minf(a, 90.0 - a)


## Where along an arm a place is, in the ONE wording every page uses (the Arms tab's "Breaks first" and the push block's "Where"):
## "at the grip" or "4 mm beyond the grip", with ", where a slot or hole is cut" when the place is in a cut.
static func where_text(from_grip_mm: float, in_cut: bool) -> String:
	var text := "at the grip" if from_grip_mm < 0.5 else "%.0f mm beyond the grip" % from_grip_mm
	return text + (", where a slot or hole is cut" if in_cut else "")


## The names of the arms whose `key` is within the alike band of the lowest, joined; "" when that is every arm.
static func _tied_names(arms: Array, key: String) -> String:
	var lowest := INF
	for a in arms:
		lowest = minf(lowest, float(a[key]))
	var names: Array = []
	for a in arms:
		if float(a[key]) <= lowest * (1.0 + ALIKE_FRACTION):
			names.append(str(a["name"]))
	if names.size() == arms.size():
		return ""
	return " and ".join(PackedStringArray(names)) if names.size() <= 2 else ", ".join(PackedStringArray(names))


## An arm that cannot be measured, in words: its direction when it has a centreline, else its number.
static func _unmeasured_name(plate: Dictionary, index: int) -> String:
	if plate.has("tip_point"):
		return _arm_name(AirframeDocument.point_of(plate["tip_point"]))
	return "arm %d" % (index + 1)


## Where an arm points, in the words a builder uses for a quad seen from above with the nose up the page: "front right", "back".
## An arm within about 15 degrees of an axis is named by that axis alone.
static func _arm_name(tip: Vector2) -> String:
	var ax := absf(tip.x)
	var ay := absf(tip.y)
	var fb := "front" if tip.y < 0.0 else "back"
	var lr := "right" if tip.x > 0.0 else "left"
	if ax < ay * 0.27:
		return fb
	if ay < ax * 0.27:
		return lr
	return "%s %s" % [fb, lr]


## Two arms are one arm when their breaking load, bare first mode and free length each agree within this fraction.
const ALIKE_FRACTION := 1.0e-4


static func _alike(a: Dictionary, b: Dictionary) -> bool:
	for key in ["break_n", "hz"]:
		var x := float(a[key])
		var y := float(b[key])
		if is_finite(x) != is_finite(y) or (is_finite(x) and absf(x - y) > ALIKE_FRACTION * maxf(absf(x), absf(y))):
			return false
	var la: float = (a["beam"] as ArmBeam).length_m
	var lb: float = (b["beam"] as ArmBeam).length_m
	return absf(la - lb) <= ALIKE_FRACTION * maxf(la, lb)


## What makes two arms the same arm: the outline and holes in the arm's own frame (origin at its root, x along it), the same up to
## rotation of the arm about the centre or its mirror image, with the thickness, material, grip and length. Compared to 1
## micrometre (a drawn arm's points are only good to that). `shape_of` builds the comparable form once per arm; `same_shape` asks.
static func shape_of(document: AirframeDocument, plate: Dictionary, hold: Dictionary) -> Dictionary:
	var root: Vector2 = hold["root"]
	var along := ((hold["tip"] as Vector2) - root).normalized()
	var outline: PackedFloat64Array = plate.get("outline", PackedFloat64Array())
	var holes: Array = plate.get("holes", [])
	return {
		"scalars": "%d|%d|%.3f|%.3f|%s|%.3f" % [outline.size(), holes.size(), AirframeDocument.plate_thickness_mm(plate),
			float(hold["held_mm"]), document.plate_material_id(plate), float(hold["arm_mm"])],
		"root": root, "along": along, "outline": outline, "holes": holes, "forms": {}}


## True when two arms (`shape_of`) are one shape, turned about the centre and/or mirrored.
static func same_shape(a: Dictionary, b: Dictionary) -> bool:
	if a["scalars"] != b["scalars"]:
		return false
	for mirror in [false, true]:
		if _rings_match(_forms(a, false), _forms(b, mirror)):
			return true
	return false


## `[outline_rings, hole_rings]` of a shape as comparable integer rings, plain or mirrored; built once and kept on the shape.
static func _forms(shape: Dictionary, mirror: bool) -> Array:
	var key := "m" if mirror else "p"
	var forms: Dictionary = shape["forms"]
	if not forms.has(key):
		var holes: Array = []
		for hole in shape["holes"]:
			holes.append(_ring_forms(hole, shape["root"], shape["along"], mirror))
		forms[key] = [_ring_forms(shape["outline"], shape["root"], shape["along"], mirror), holes]
	return forms[key]


static func _rings_match(a: Array, b: Array) -> bool:
	if not _ring_equal(a[0], b[0]):
		return false
	var spare: Array = (b[1] as Array).duplicate()
	for ring in a[1]:
		var found := -1
		for i in spare.size():
			if _ring_equal(ring, spare[i]):
				found = i
				break
		if found < 0:
			return false
		spare.remove_at(found)
	return true


## Rings are `[forwards, backwards]` read from the lowest vertex; they are equal when either way round of one is the other.
static func _ring_equal(a: Array, b: Array) -> bool:
	return a[0] == b[0] or a[0] == b[1]


## One ring in the arm's frame (x along the arm, y across; y negated when `mirror`) as integer micrometres, read from its lowest
## vertex, forwards and backwards.
static func _ring_forms(pts: PackedFloat64Array, root: Vector2, along: Vector2, mirror: bool) -> Array:
	var n := int(pts.size() / 2.0)
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	xs.resize(n)
	ys.resize(n)
	var sign_y := -1.0 if mirror else 1.0
	var low := 0
	for i in n:
		var dx := pts[i * 2] - root.x
		var dy := pts[i * 2 + 1] - root.y
		xs[i] = roundi((dx * along.x + dy * along.y) * 1.0e3)
		ys[i] = roundi(sign_y * (dy * along.x - dx * along.y) * 1.0e3)
		if xs[i] < xs[low] or (xs[i] == xs[low] and ys[i] < ys[low]):
			low = i
	var fwd := PackedInt32Array()
	var bwd := PackedInt32Array()
	fwd.resize(n * 2)
	bwd.resize(n * 2)
	for i in n:
		var f := (low + i) % n
		var g := (low - i + n) % n
		fwd[i * 2] = xs[f]
		fwd[i * 2 + 1] = ys[f]
		bwd[i * 2] = xs[g]
		bwd[i * 2 + 1] = ys[g]
	return [fwd, bwd]


## The weakest arm's free beam as plain data, so a frame that flies can carry it without carrying the document: `{s_m, b_m,
## gross_b_m, length_m, thickness_m, material_id, assumed}` (stations and NET widths in metres, as plain Arrays so a saved
## edit round-trips), or {} when no arm can be measured. `assumed` is `ArmClamp`'s: the centre plate size is a guess. When the
## arms are not all alike it also carries `name` (the arm this is) and `others`: one profile of the same form, with its `name`, for
## each other shape of arm, so the sim can take the lowest first mode over all of them.
static func profile_of(document: AirframeDocument, materials: FrameMaterials) -> Dictionary:
	var arms := arm_set(document, materials)
	var beam: ArmBeam = arms["weakest_beam"]
	if beam == null:
		return {}
	var assumed := bool(ArmClamp.hold_of(document)["assumed"])
	var out := _profile_of_beam(beam, assumed)
	if bool(arms["differs"]):
		out["name"] = str(arms["weakest_name"])
		var others: Array = []
		var seen := {int(arms["arms"][int(arms["weakest"])]["group"]): true}
		for a in arms["arms"]:
			if seen.has(int(a["group"])):
				continue
			seen[int(a["group"])] = true
			var p := _profile_of_beam(a["beam"], assumed)
			p["name"] = str(a["name"])
			others.append(p)
		out["others"] = others
	return out


static func _profile_of_beam(beam: ArmBeam, assumed: bool) -> Dictionary:
	var s_m: Array = []
	var b_m: Array = []
	var gross: Array = []
	for i in beam.profile_s_m.size():
		s_m.append(beam.profile_s_m[i])
		b_m.append(beam.profile_b_m[i])
		gross.append(beam.profile_gross_b_m[i] if i < beam.profile_gross_b_m.size() else beam.profile_b_m[i])
	return {"s_m": s_m, "b_m": b_m, "gross_b_m": gross, "length_m": beam.length_m, "thickness_m": beam.thickness_m,
		"material_id": beam.material_id, "assumed": assumed, "cut_angle_deg": beam.cut_angle_deg, "weave_known": beam.weave_known,
		"print_orientation": beam.print_orientation, "print_angle_deg": beam.print_angle_deg, "print_infill_pct": beam.print_infill_pct, "print_shape": beam.print_shape}


## The beam `profile_of` described, with a motor and prop on its tip. Null when the profile is empty or invalid.
static func beam_from_profile(profile: Dictionary, materials: FrameMaterials, tip_mass_kg: float = 0.0) -> ArmBeam:
	if profile.is_empty():
		return null
	var beam := ArmBeam.make(float(profile["length_m"]), PackedFloat64Array(profile["s_m"]),
		PackedFloat64Array(profile["b_m"]), float(profile["thickness_m"]), str(profile["material_id"]), materials, tip_mass_kg)
	beam.profile_gross_b_m = PackedFloat64Array(profile.get("gross_b_m", []))
	# A profile that does not say which way its arm lay on the sheet is judged both ways (ArmBeam.weave_known).
	beam.cut_angle_deg = float(profile.get("cut_angle_deg", 0.0))
	beam.weave_known = bool(profile.get("weave_known", false)) and profile.has("cut_angle_deg")
	beam.print_orientation = str(profile.get("print_orientation", ArmBeam.ORIENT_FLAT))
	beam.print_angle_deg = float(profile.get("print_angle_deg", NAN))
	beam.print_infill_pct = float(profile.get("print_infill_pct", 100.0))
	beam.print_shape = str(profile.get("print_shape", ArmBeam.SHAPE_PLATE))
	return beam if beam.is_valid() else null


## The capacity of one arm. `known` false when the beam is missing or its material quotes no
## strength — "not answerable", never a zero that would rank as the weakest arm on the list.
static func capacity(beam: ArmBeam, materials: FrameMaterials) -> Dictionary:
	var out := {
		"known": false, "break_load_n": 0.0, "root_moment_nm": 0.0, "weakest_s_m": 0.0,
		"length_m": 0.0, "strength_mpa": 0.0, "strength_tier": UNSTATED_TIER,
		"weakest_in_cut": false, "weakest_net_mm": 0.0, "weakest_gross_mm": 0.0,
	}
	if beam == null or not beam.is_valid() or materials == null:
		return out
	# The limit for this arm's direction on the sheet (ArmBeam.strength_answer): 45 deg to a 0/90 weave reads the 45-degree record.
	var answer := beam.strength_answer()
	var strength_mpa := float(answer["mpa"])
	out["length_m"] = beam.length_m
	out["strength_mpa"] = strength_mpa
	out["strength_tier"] = beam_strength_tier(beam, materials)
	out["strength_reason"] = str(answer["reason"])
	out["weave_direction"] = str(answer["direction"])
	if strength_mpa <= 0.0:
		return out
	var strength_pa := strength_mpa * 1.0e6

	var best := INF
	var best_s := 0.0
	var best_i := 0
	for i in range(beam.profile_s_m.size()):
		var s: float = beam.profile_s_m[i]
		if s >= beam.length_m:
			continue
		# Stress per newton at this station, from ArmBeam's own §4.5 law.
		var per_newton := beam.bending_stress_pa(1.0, s)
		if per_newton <= 0.0:
			continue
		var force := strength_pa / per_newton
		if force < best:
			best = force
			best_s = s
			best_i = i
	if not is_finite(best):
		return out

	var root_b := beam.width_at(0.0)
	out["known"] = true
	out["break_load_n"] = best
	out["weakest_s_m"] = best_s
	# Net width is what the strength rests on; when it is narrower than the outline there, the arm breaks at a slot or hole.
	out["weakest_net_mm"] = beam.profile_b_m[best_i] * 1000.0
	if best_i < beam.profile_gross_b_m.size():
		out["weakest_gross_mm"] = beam.profile_gross_b_m[best_i] * 1000.0
		out["weakest_in_cut"] = beam.profile_gross_b_m[best_i] - beam.profile_b_m[best_i] > 1.0e-9
	out["root_moment_nm"] = strength_pa * root_b * beam.thickness_m * beam.thickness_m / 6.0
	return out


## The tier of the strength an arm is rated at: its direction's figure's (ArmBeam.strength_answer), or UNSTATED_TIER.
static func beam_strength_tier(beam: ArmBeam, materials: FrameMaterials) -> String:
	if beam == null:
		return UNSTATED_TIER
	var t := str(beam.strength_answer()["tier"])
	return t if t != "" else strength_tier_of(materials, beam.material_id)


## materials.json's `catalog.strength_tier` for a material, or UNSTATED_TIER.
static func strength_tier_of(materials: FrameMaterials, material_id: String) -> String:
	var tier := str((materials.get_material(material_id).get("catalog", {}) as Dictionary).get(
		"strength_tier", ""))
	return tier if tier != "" else UNSTATED_TIER


# ---------------------------------------------------------------------------
# The references
# ---------------------------------------------------------------------------

## Every plate frame in `catalog` with an analysable arm, weakest first: `{part_id, name,
## size_class, arm_mm, break_load_n, root_moment_nm, width_assumed, clamp_assumed}`. The order is stable — ties
## are broken by part_id — so a rank is a function of the data and not of dictionary iteration.
static func references(catalog: PartsCatalog, materials: FrameMaterials) -> Array:
	return references_of_frames(catalog.list_category("frame"), materials)


## `references` over a plain list of frame records — the seam a test uses to hand in a tie.
static func references_of_frames(frames: Array, materials: FrameMaterials) -> Array:
	var out: Array = []
	for frame in frames:
		# A tube frame has no plate arm to rank: its generated plates are not its arms.
		if TubeBeam.applies(frame):
			continue
		var document := FittedFrame.arm_document(frame)
		var beam := beam_of(document, materials)
		var cap := capacity(beam, materials)
		if not bool(cap["known"]):
			continue
		var assumed := false
		var clamp_assumed := bool(ArmClamp.hold_of(document)["assumed"])
		for plate in document.plates:
			if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
				assumed = bool(plate.get(AirframeDocument.PLATE_WIDTH_ASSUMED, false))
				break
		out.append({
			"part_id": str(frame.get("part_id", "")),
			"name": str(frame.get("name", "")),
			"size_class": str((frame.get("catalog", {}) as Dictionary).get("size_class", "")),
			"arm_mm": float((frame.get("specs", {}) as Dictionary).get("arm_mm", 0.0)),
			"break_load_n": float(cap["break_load_n"]),
			"root_moment_nm": float(cap["root_moment_nm"]),
			"width_assumed": assumed,
			# The grip rests on a centre plate nobody published or drew: the figure is an estimate (ArmClamp.NOT_PUBLISHED).
			"clamp_assumed": clamp_assumed,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["break_load_n"]) != float(b["break_load_n"]):
			return float(a["break_load_n"]) < float(b["break_load_n"])
		return str(a["part_id"]) < str(b["part_id"]))
	return out


## The shipped catalog's references, computed once. Shipped only — never a builder's custom frames,
## which would make one builder's rating move when they add a part.
static func default_references(materials: FrameMaterials) -> Array:
	if _default_references.is_empty():
		_default_references = references(PartsCatalog.load_default(), materials)
	return _default_references


## The size class an arm of `arm_mm` belongs to: `{clean, size_class, members}`. `members` are the
## references to compare against for the weaker-than-class note — the class's frames when the class
## is decidable, otherwise every reference.
static func size_class_of(arm_mm: float, refs: Array) -> Dictionary:
	var all := {"clean": false, "size_class": "", "members": refs.duplicate()}
	if arm_mm <= 0.0 or refs.is_empty():
		return all
	var nearest: Dictionary = {}
	var nearest_gap := INF
	for ref in refs:
		var gap := absf(float(ref["arm_mm"]) - arm_mm) / arm_mm
		if gap < nearest_gap:
			nearest_gap = gap
			nearest = ref
	if nearest_gap > CLASS_ARM_FRACTION:
		return all
	var size_class := str(nearest["size_class"])
	if size_class == "":
		return all
	for ref in refs:
		var gap := absf(float(ref["arm_mm"]) - arm_mm) / arm_mm
		if gap <= CLASS_ARM_FRACTION and str(ref["size_class"]) != size_class:
			# Two classes inside the window: an arm between a 3" and a 3.5" is not either.
			return all
	var members: Array = []
	for ref in refs:
		if str(ref["size_class"]) == size_class:
			members.append(ref)
	return {"clean": true, "size_class": size_class, "members": members}


# ---------------------------------------------------------------------------
# The rating
# ---------------------------------------------------------------------------

## Where this arm sits among `refs`. Keys: `known`, the capacity's own keys, `stronger_than` (count
## of references with a strictly lower capacity), `total`, `nearest` (Array of names at the nearest
## capacity), `nearest_ratio` (this / nearest), `phrase` (the sentence's comparison half),
## `size_class`, `class_clean`, `class_count`, `weaker_than_class`, `class_weakest` (name).
static func rate(beam: ArmBeam, materials: FrameMaterials, refs: Array, arm_mm: float = -1.0) -> Dictionary:
	var cap := capacity(beam, materials)
	var out := cap.duplicate()
	out["total"] = refs.size()
	out["stronger_than"] = 0
	out["nearest"] = []
	out["nearest_ratio"] = 0.0
	out["phrase"] = ""
	out["size_class"] = ""
	out["class_clean"] = false
	out["class_count"] = 0
	out["weaker_than_class"] = false
	out["class_weakest"] = ""
	if not bool(cap["known"]) or refs.is_empty():
		return out
	var force := float(cap["break_load_n"])

	var stronger_than := 0
	for ref in refs:
		if float(ref["break_load_n"]) < force * (1.0 - TIE_FRACTION):
			stronger_than += 1
	out["stronger_than"] = stronger_than

	# Nearest on a LOG scale: 2x and 0.5x are equally far. Every reference tied at that distance is
	# named, so a tie is never resolved by list order into a claim about one frame.
	var best_gap := INF
	for ref in refs:
		best_gap = minf(best_gap, absf(log(float(ref["break_load_n"]) / force)))
	var nearest: Array = []
	var nearest_load := 0.0
	for ref in refs:
		if absf(log(float(ref["break_load_n"]) / force)) <= best_gap + TIE_FRACTION:
			nearest.append(str(ref["name"]))
			nearest_load = float(ref["break_load_n"])
	out["nearest"] = nearest
	out["nearest_ratio"] = force / nearest_load
	out["phrase"] = _phrase(force, refs, nearest)

	# The class is read off the arm's CENTRE-TO-MOTOR length, which is what the references' arm_mm is; the beam's own length is
	# only the part beyond the grip.
	var size := size_class_of(arm_mm if arm_mm > 0.0 else beam.length_m * 1000.0, refs)
	var members: Array = size["members"]
	out["size_class"] = size["size_class"]
	out["class_clean"] = size["clean"]
	out["class_count"] = members.size()
	var weakest: Dictionary = {}
	for ref in members:
		if weakest.is_empty() or float(ref["break_load_n"]) < float(weakest["break_load_n"]):
			weakest = ref
	if not weakest.is_empty():
		out["class_weakest"] = str(weakest["name"])
		# STRICTLY below the weakest of the class, beyond the tie band: an arm equal to the class's
		# weakest IS in the class's range, and saying otherwise about a catalog frame's own preset
		# would be the note firing on the frame it is measured against.
		out["weaker_than_class"] = force < float(weakest["break_load_n"]) * (1.0 - TIE_FRACTION)
	return out


static func _phrase(force: float, refs: Array, nearest: Array) -> String:
	var weakest: Dictionary = refs[0]
	var strongest: Dictionary = refs[refs.size() - 1]
	var near_load := 0.0
	for ref in refs:
		if str(ref["name"]) == str(nearest[0]):
			near_load = float(ref["break_load_n"])
	if absf(force / near_load - 1.0) <= ABOUT_SAME_FRACTION:
		return "about as strong as the %s" % _names(nearest)
	if force < float(weakest["break_load_n"]):
		return "weaker than all (%.0f%% of the %s)" % [
			force / float(weakest["break_load_n"]) * 100.0, str(weakest["name"])]
	if force > float(strongest["break_load_n"]):
		return "stronger than all (%.1f× the %s)" % [
			force / float(strongest["break_load_n"]), str(strongest["name"])]
	# refs are sorted weakest first: the last one at or below, and the first one above.
	var below: Dictionary = weakest
	var above: Dictionary = strongest
	for ref in refs:
		if float(ref["break_load_n"]) <= force:
			below = ref
	for i in range(refs.size() - 1, -1, -1):
		if float(refs[i]["break_load_n"]) > force:
			above = refs[i]
	return "between the %s and the %s" % [str(below["name"]), str(above["name"])]


static func _names(names: Array) -> String:
	if names.size() == 1:
		return str(names[0])
	if names.size() == 2:
		return "%s and the %s" % [str(names[0]), str(names[1])]
	return "%s and %d others" % [str(names[0]), names.size() - 1]


## The CHARACTERISTIC note for FrameWarnings: this arm breaks under a lower tip load than every frame
## of its size class in the catalog — or, when no class can be decided cleanly (`size_class_of`),
## than every catalog frame. Null when it does not, or when nothing is answerable.
static func warning(document: AirframeDocument, materials: FrameMaterials,
		refs: Array = [], arms: Dictionary = {}) -> BuildWarning:
	# `arms` is `arm_set`, when the caller has already measured it: the arms are not measured twice for one refresh.
	var beam: ArmBeam = (arms if not arms.is_empty() else arm_set(document, materials))["weakest_beam"]
	if beam == null:
		return null
	var used := refs if not refs.is_empty() else default_references(materials)
	# Centre to motor, off the drawn motors; a drawing with none is measured to the end of its arm's centreline.
	var arm_mm := float(FittedFrame.drawn(document)["arm_mm"])
	if arm_mm <= 0.0:
		arm_mm = (ArmClamp.hold_of(document)["tip"] as Vector2).length()
	var rating := rate(beam, materials, used, arm_mm)
	if not bool(rating["known"]) or not bool(rating["weaker_than_class"]):
		return null
	var class_name_text := ("%s frame" % str(rating["size_class"])) if bool(rating["class_clean"]) \
		else "catalog frame"
	return BuildWarning.new(
		BuildWarning.Severity.CHARACTERISTIC,
		&"arm_weaker_than_class",
		("This arm breaks under a lower tip force than every %s in the catalog (%.0f N against the "
			+ "%s's %.0f N). A ranking, not a crash prediction.") % [
			class_name_text, float(rating["break_load_n"]), str(rating["class_weakest"]),
			_load_of(used, str(rating["class_weakest"]))],
		{"size_class": str(rating["size_class"]), "class_clean": bool(rating["class_clean"]),
			"break_load_n": float(rating["break_load_n"]),
			"class_weakest": str(rating["class_weakest"])})


static func _load_of(refs: Array, frame_name: String) -> float:
	for ref in refs:
		if str(ref["name"]) == frame_name:
			return float(ref["break_load_n"])
	return 0.0
