class_name StructureDetails
extends AirframePanel
## The Structure tab — airframe.md §3.2–§3.4. What the frame weighs, where its centre of gravity
## is, and how hard it is to rotate, all integrated over the plates rather than looked up.
##
## ## The row that is allowed to be embarrassing
##
## `Mass from geometry` prints its disagreement with the published figure, always, including when
## that disagreement is −48%. §9a is explicit that the residual is outline topology — this document
## models a centre plate and four arms, and a real Evoque has five plate thicknesses, side plates,
## a camera plate and a stack cage — so the gap is a statement about what is not modelled yet, not
## about a wrong spec. Hiding it would turn a known, diagnosed limitation into a silent one.
##
## ## Why the inertias are here and not on a physics screen
##
## Inertia is the single most consequential thing a frame decides and the least visible. §2 already
## flags `arm_mm` as the sleeper spec because it is SQUARED — a 7" frame has roughly four times the
## roll inertia of a 3" from geometry alone — and until this tab there was nowhere in the app a
## builder could see that happen while flipping between frames. The three figures are quoted about
## the axes the flight model actually integrates (physics.md §1), not about the plate normal, which
## is the transposition trap AirframeProperties' header spends a screen on.

const SPEC_ROWS := [
	{"key": "stock", "label": "Plate · arm stock"},
	{"key": "plates", "label": "Plates modelled"},
	{"key": "flown_mass", "label": "Frame mass (flies)"},
	{"key": "computed_mass", "label": "Drawn plates, from geometry"},
	{"key": "published_mass", "label": "Published by the vendor"},
	{"key": "mass_gap", "label": "Difference"},
	# ---- WHERE THE MASS IS (§3.3, §3.4) ----
	{"key": "cg", "label": "Centre of gravity"},
	{"key": "roll_inertia", "label": "Roll inertia, frame only"},
	{"key": "pitch_inertia", "label": "Pitch inertia, frame only"},
	{"key": "yaw_inertia", "label": "Yaw inertia, frame only"},
	{"key": "agility", "label": "Roll : pitch"},
	{"key": "heaviest", "label": "Largest contributor"},
]


## The arm tube of the catalogue frame being shown, "30.0 × 1.5 mm" (outer diameter × wall), or "" for a plate arm.
var tube_arm := ""
## The mass the aircraft flies for this frame (the build's own), 0 when unknown. Set by the Design Space's tab.
var flown_mass_g := 0.0
## The fitted frame's own arm description when its arms are tubes (`FittedFrame.tube_arm_text`), "" for plate arms: the plate mass
## the plan weighs is then not the arms' and the row says so.
var tube_arm_note := ""
## `FittedFrame.tube_arm_figures` of that frame: the arms' own mass, which the "largest contributor" row quotes in place of the plan's flat plates.
var tube_arms: Dictionary = {}


func _init() -> void:
	super(SPEC_ROWS)


static var _catalog: PartsCatalog


## A count of plates is read straight off the drawing; every other figure is only as good as the geometry behind it.
func default_tag(key: String) -> String:
	return SourceTag.DERIVED if key == "plates" else geometry_tag()


func groups() -> Array:
	return [
		{"title": "Plates and mass", "keys": ["stock", "plates", "flown_mass", "computed_mass", "published_mass", "mass_gap", "heaviest"]},
		{"title": "Balance and inertia", "keys": ["cg", "roll_inertia", "pitch_inertia", "yaw_inertia", "agility"]},
	]


## The vendor's figure is as sourced as the part record it came from: a representative frame's mass is an estimate.
func fact(key: String) -> Dictionary:
	var out := super(key)
	if key == "mass_gap" and out["value"] == "—" and _document != null and _document.published_mass_g <= 0.0:
		# Nothing to compare against: absent by choice (a frame of your own has no vendor), not unknown.
		return {"label": out["label"], "value": "not applicable", "unit": "", "tag": SourceTag.ABSENT, "note": "", "tooltip": ""}
	if key == "published_mass" and out["tag"] != SourceTag.ABSENT and out["value"] != "—":
		if _catalog == null:
			_catalog = PartsCatalog.load_default()
		var record: Dictionary = _catalog.get_part(_document.id) if _document != null else {}
		out["tag"] = SourceTag.truth(SourceTag.SOURCED, record)
		# "Published by the vendor" is only true of a figure a vendor published. A record whose own source says estimate or
		# class-typical (the 9700 g X8) is called that here, as its part card calls it, and wears the estimate tag.
		if not record.is_empty() and PartFacts.part_confidence(record) != "published":
			out["label"] = "Catalogue figure (not a vendor's)"
			out["tag"] = SourceTag.ESTIMATE
	return out


func row_text(key: String) -> String:
	match key:
		"stock":
			if tube_arm != "" and _document != null and not _document.plates.is_empty():
				# A tube-arm frame's arms are tubes: the plates' stock is real, the "arm stock" of its generated plates is not.
				var plate_stock := _thicknesses(false)
				return "%s plate · %s tube arm" % [_thickness_list(plate_stock) if not plate_stock.is_empty() else "—", tube_arm]
			# The two thicknesses are shown SEPARATELY and never averaged into one number. A real
			# arm is thicker stock than the centre plates, and collapsing them was exactly the
			# assumption that put the computed resonance a factor of 6.7 off (§9a).
			#
			# Read off the PLATES, not off a catalog spec: an authored frame has no catalog row, and
			# a frame with three different plate thicknesses (which every real one has) can say so.
			if _document == null:
				return "—"
			if _document.plates.is_empty():
				# A moulded frame has no plates by construction (§0), which is a different statement
				# from "nobody has drawn any yet" — and the difference is the one this row exists to
				# make, since every figure below it is an integral over plates.
				return "— (not a plate frame)" if not _document.motors.is_empty() else "—"
			var structural := _thicknesses(false)
			var arms := _thicknesses(true)
			if structural.is_empty() and arms.is_empty():
				return "—"
			if arms.is_empty():
				return "%s plate" % _thickness_list(structural)
			if structural.is_empty():
				return "%s arm" % _thickness_list(arms)
			return "%s plate · %s arm" % [_thickness_list(structural), _thickness_list(arms)]

		"plates":
			if _document == null:
				return "—"
			var roles: Dictionary = {}
			for plate in _document.plates:
				var role := str(plate.get("role", "plate"))
				roles[role] = int(roles.get(role, 0)) + 1
			if roles.is_empty():
				return "—"
			var parts: Array[String] = []
			for role in roles:
				parts.append("%d %s" % [int(roles[role]), role])
			return ", ".join(parts)

		"flown_mass":
			return "%.0f g" % flown_mass_g if flown_mass_g > 0.0 else "not fitted to a drone"

		"computed_mass":
			if tube_arm_note != "":
				# The plates here are the plan editor's flat-plate stand-ins for tube arms; their weight is not the arms'.
				return "— (not applicable: arms are %s)" % tube_arm_note
			if _props == null or _props.total_mass_g() <= 0.0:
				return "—"
			return "%.0f g" % _props.total_mass_g()

		"published_mass":
			# Absent for a frame somebody drew, and that is not a missing value: a frame you cut
			# yourself has no vendor to disagree with.
			var published := _document.published_mass_g if _document != null else 0.0
			if published <= 0.0:
				return "— (no vendor figure — this frame is yours)"
			return "%.0f g" % published

		"mass_gap":
			if tube_arm_note != "":
				return "—"
			var published := _document.published_mass_g if _document != null else 0.0
			if _props == null or _props.total_mass_g() <= 0.0 or published <= 0.0:
				return "—"
			var computed := _props.total_mass_g()
			var delta := (computed - published) / published * 100.0
			# The diagnosis travels with the number. A reader seeing −48% deserves to know it is a
			# topology gap that A7/A8 closes, not a spec somebody typed wrong.
			var note := "outline is incomplete" if delta < -10.0 else (
				"modelled outline is larger than the real one" if delta > 10.0 else "within 10%")
			return "%+.0f%%  (%s)" % [delta, note]

		"cg":
			if _props == null or tube_arm_note != "":
				return _not_for_tube_arms() if tube_arm_note != "" else "—"
			# Reported as an OFFSET from the geometric origin, because zero is the answer a
			# symmetric frame should give and a reader can check that at a glance. A raw coordinate
			# triple would make "is this frame balanced" an arithmetic exercise.
			var cg := _props.cg_m
			var offset := Vector2(cg.x, cg.z).length() * 1000.0
			if offset < 0.5:
				return "centred  (< 0.5 mm off axis)"
			return "%.1f mm off axis  (x %+.1f, aft %+.1f)" % [
				offset, cg.x * 1000.0, cg.z * 1000.0]

		"roll_inertia":
			if tube_arm_note != "":
				return _not_for_tube_arms()
			return _inertia(_props.roll_inertia_kg_m2() if _props != null else 0.0)

		"pitch_inertia":
			if tube_arm_note != "":
				return _not_for_tube_arms()
			return _inertia(_props.pitch_inertia_kg_m2() if _props != null else 0.0)

		"yaw_inertia":
			if tube_arm_note != "":
				return _not_for_tube_arms()
			return _inertia(_props.yaw_inertia_kg_m2() if _props != null else 0.0)

		"agility":
			if tube_arm_note != "":
				return _not_for_tube_arms()
			if _props == null:
				return "—"
			var roll := _props.roll_inertia_kg_m2()
			var pitch := _props.pitch_inertia_kg_m2()
			if roll <= 0.0 or pitch <= 0.0:
				return "—"
			# A symmetric X is 1.00 by construction; a deadcat or a stretched frame is not, and the
			# ratio is the shortest way to say "this one rolls faster than it pitches".
			var ratio := roll / pitch
			var reading := "rolls and pitches alike"
			if ratio < 0.95:
				reading = "rolls faster than it pitches"
			elif ratio > 1.05:
				reading = "pitches faster than it rolls"
			return "%.2f : 1  (%s)" % [ratio, reading]

		"heaviest":
			if _props == null or _props.contributions.is_empty():
				return "—"
			if not tube_arms.is_empty():
				return _tube_heaviest()
			var best: Dictionary = {}
			var best_mass := -1.0
			for item in _props.contributions:
				var mass := float(item.get("mass_kg", 0.0))
				if mass > best_mass:
					best_mass = mass
					best = item
			if best.is_empty() or _props.total_mass_kg <= 0.0:
				return "—"
			return "%s  (%.0f g, %.0f%%)" % [
				_contributor_name(str(best.get("label", "?"))), best_mass * 1000.0,
				best_mass / _props.total_mass_kg * 100.0]

	return super(key)


## The plan draws a tube frame's arms as flat plates (on the X8, 3377 g against the tubes' 832 g), so any figure integrated over them
## (centre of gravity, the three inertias, their ratio) would describe arms the frame does not have.
func _not_for_tube_arms() -> String:
	return "— (not computed for tube arms: the plan draws them as flat plates)"


## A tube frame's largest part, from its arm record (`FittedFrame.tube_arm_figures`), never the flat arm plates the plan draws
## for it: the arms (tubes and joints) against the hub, as a share of the frame's flown mass.
func _tube_heaviest() -> String:
	var arms_g := float(tube_arms["total_g"])
	var hub_g := float(tube_arms.get("hub_g", 0.0))
	var whole := flown_mass_g if flown_mass_g > 0.0 else maxf(arms_g + hub_g, 1.0)
	var is_hub := hub_g > arms_g
	return "%s  (%.0f g, %.0f%%)" % ["hub" if is_hub else "%d tube arms" % int(tube_arms["count"]),
		hub_g if is_hub else arms_g, (hub_g if is_hub else arms_g) / whole * 100.0]


## "4arm" is the mass model's own name for four arm plates: said as a person would, "4 arms", "bottom plate".
static func _contributor_name(label: String) -> String:
	var digits := 0
	while digits < label.length() and label[digits] >= "0" and label[digits] <= "9":
		digits += 1
	if digits == 0 or digits == label.length():
		return label
	var count := int(label.substr(0, digits))
	var role := label.substr(digits)
	if role == "bottom" or role == "top":
		role += " plate"
	return "%d %s%s" % [count, role, "s" if count > 1 else ""]


## Every distinct plate thickness in the document, arms or not, in ascending order. Distinct rather
## than averaged: a frame is cut from the stock it is cut from, and the mean of 2 mm and 5 mm is a
## thickness nobody sells.
func _thicknesses(arms: bool) -> Array:
	var seen: Array = []
	for plate in _document.plates:
		var is_arm := str(plate.get("role", "")) == AirframeDocument.ROLE_ARM
		if is_arm != arms:
			continue
		var thickness := AirframeDocument.plate_thickness_mm(plate)
		if thickness > 0.0 and not seen.has(thickness):
			seen.append(thickness)
	seen.sort()
	return seen


static func _thickness_list(thicknesses: Array) -> String:
	var parts: Array[String] = []
	for value in thicknesses:
		parts.append("%.1f" % float(value))
	return "%s mm" % " / ".join(parts)


## An inertia in the units a reader can hold. kg·m² is the SI figure and it is four leading zeros
## on every frame in the catalog, so it is quoted in g·m² — same number, readable magnitude — with
## the SI value beside it for anyone checking against the flight model.
static func _inertia(value_kg_m2: float) -> String:
	if value_kg_m2 <= 0.0:
		return "—"
	# Godot's % operator has no %e, and String.num_scientific prints the full double — seventeen
	# digits of "0.00044491802460333633", which is not a number anybody reads. Fixed to six decimals
	# instead: enough to check against the flight model, short enough to sit in a row.
	return "%.2f g·m²  (%s kg·m²)" % [value_kg_m2 * 1000.0, String.num(value_kg_m2, 6)]
