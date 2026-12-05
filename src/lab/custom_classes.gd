class_name CustomClasses
extends CustomParts
## The drone classes a builder defined themselves (custom-class button). Read CustomParts first; this file is only what
## is about a CLASS. Spec: CUSTOM_CLASS_SPEC.md.
##
## A custom class is a record in custom_parts.json under "classes". It owns no physics of its own: it names a layout
## (arm count, angles, coaxial or not), an arm length, a prop size, mounts and a frame mass, and from those it makes
## ONE custom frame (CustomFrames, a normal frame part carrying arm_count / arm_angles_deg / motors_per_arm) that the
## class seeds. Build, the sim, warnings, suggestions and the MCP read the frame through the code paths they have. So
## deleting a class (to the trash) leaves the frame, and every project that uses it, flying.
##
## MASS IS LABELLED. `mass_basis` is "user" when the builder typed the number (the number is theirs, shown as entered)
## or "derived" when they left it blank; a derived mass always carries `mass_note`, the formula with its inputs.
##
## NOTHING IS LIMITED. Refused: fewer than one arm, an angle list whose length is not the arm count, NaN, a
## non-positive arm length or mass (no geometry, infinite thrust-to-weight). Any other value builds and is warned on by
## the plausibility checks that already exist.

const CLASSES_KEY := "classes"
const FRAME_SUFFIX := " frame"
const DEFAULT_BASE := "five_inch"
const DEFAULT_SOURCE := "Entered in the custom class form"
## Tube-arm frame mass model (_tube_frame_mass). Labels: see that function's note.
const TUBE_RHO_G_CM3 := 1.54       # PUBLISHED: 140 g / 91.1 cm3 for a 30x28x1000 mm CF tube (Vortex-RC 140 g, Carbonwebshop 148 g, Hobby RC BD 125 g)
const TUBE_OD_MM := 35.0           # ESTIMATED: Sirin client spec (sirin-a1-replica-spec.md, 35 mm OD, a photo guess)
const TUBE_WALL_MM := 1.5          # ESTIMATED: same
const JOINT_G := 148.0             # DERIVED/ESTIMATED: ~300 g per arm incl. fold joint (client spec) minus 152 g tube
const MOUNT_G := 100.0             # ESTIMATED: per motor mount (plate, clamp, fasteners), as in the X4 frame record
const PLATE_MM := 6.0              # ESTIMATED: the heavy frame records' plate_thickness_mm
const HUB_RADIUS_FRACTION := 0.22  # ESTIMATED: Sirin hub 350 mm dia over its 800 mm arm = 0.22


func array_key() -> String:
	return CLASSES_KEY


## The mass label of a stored class record: "yours" (the builder typed it) or "derived". Records written before the
## tube-arm work say "user" for yours; they read as yours, with no rewrite of the file.
static func basis_of(rec: Dictionary) -> String:
	var b := String(rec.get("mass_basis", ""))
	return "yours" if b == "user" or b == "yours" else "derived"


func category() -> String:
	return "class"


func classes() -> Array:
	return records()


static func load_from(path: String = SAVE_PATH) -> CustomClasses:
	var doc := CustomClasses.new()
	doc.read_from(path)
	return doc


# ---------------------------------------------------------------------------
# The spec: what a builder states, completed with defaults
# ---------------------------------------------------------------------------

## The built-in class whose typical prop range is closest to `prop_in` (its midpoint), and the arm / mounts a frame for
## that prop usually has: the base frame's figures scaled by prop size. DEFAULTS ONLY, typed over freely.
static func defaults_for_prop(prop_in: float) -> Dictionary:
	var base_id := DEFAULT_BASE
	var best := INF
	for entry in DroneClass.CLASSES:
		var entry_range: Vector2 = entry["prop_in"]
		var d := absf(prop_in - 0.5 * (entry_range.x + entry_range.y))
		if d < best:
			best = d
			base_id = String(entry["id"])
	var base := base_frame(base_id)
	var specs: Dictionary = base.get("specs", {})
	var range_in: Vector2 = DroneClass.by_id(base_id)["prop_in"]
	var mid := maxf(0.5 * (range_in.x + range_in.y), 0.1)
	return {"base_class": base_id, "arm_mm": snappedf(float(specs.get("arm_mm", 110.0)) * prop_in / mid, 0.1),
		"motor_mount": String(specs.get("motor_mount", "16x16")), "stack_mount": String(specs.get("stack_mount", "30.5x30.5"))}


## The size fields a class made FROM `base_id` starts with: the base's own frame figures (its arm, biggest prop and
## mounts), not the 5 inch defaults. {} when the base has no frame. DEFAULTS ONLY, typed over freely.
static func base_defaults(base_id: String) -> Dictionary:
	var specs: Dictionary = base_frame(base_id).get("specs", {})
	if specs.is_empty():
		return {}
	return {"max_prop_inches": float(specs.get("max_prop_inches", 5.0)), "arm_mm": float(specs.get("arm_mm", 110.0)),
		"motor_mount": String(specs.get("motor_mount", "16x16")), "stack_mount": String(specs.get("stack_mount", "30.5x30.5"))}


## The seed frame record of a built-in class ({} when unknown).
static func base_frame(base_id: String) -> Dictionary:
	var seed_frame := String((DroneClass.by_id(base_id).get("seed", {}) as Dictionary).get("frame", ""))
	return PartsCatalog.load_default().get_part(seed_frame)


## What a builder states (any subset) merged over `previous` (a stored class record, or {}) and then over defaults.
## -> a spec: name, arm_count, arm_angles_deg, coaxial, arm_mm, max_prop_inches, motor_mount, stack_mount, base_class,
## use, source, user_mass_g (-1 = derive it), plus `frame_id` carried from the previous record.
static func spec_from(args: Dictionary, previous: Dictionary = {}) -> Dictionary:
	var lay: Dictionary = previous.get("layout", {})
	# A NEW class made from a named base inherits that base's size fields (the heavy base is not a 5 inch); an edit keeps
	# what the class already has.
	var from_base: Dictionary = base_defaults(String(args["base_class"])) if previous.is_empty() and args.has("base_class") else {}
	var prop_in := float(args.get("max_prop_inches", previous.get("max_prop_inches", from_base.get("max_prop_inches", 5.0))))
	var defaults := defaults_for_prop(prop_in)
	defaults.merge(from_base, true)
	defaults["base_class"] = String(args.get("base_class", defaults["base_class"]))
	var user_mass := -1.0
	if args.has("mass_g"):
		user_mass = float(args["mass_g"])
	elif basis_of(previous) == "yours" and not bool(args.get("derive_mass", false)):
		user_mass = float(previous.get("mass_g", -1.0))
	var angles: Array = []
	var raw_angles: Variant = args.get("arm_angles_deg", lay.get("arm_angles_deg", []))
	if raw_angles is Array:
		for a in raw_angles:
			angles.append(float(a))
	var base_id := String(args.get("base_class", previous.get("base_class", defaults["base_class"])))
	# The arm's cross-section model (ArmSection), {} = a plate arm as before. A given model whose length is the arm's
	# length unless arm_mm is also given: one length, not two.
	var arm_model: Dictionary = {}
	var raw_model: Variant = args.get("arm_section", previous.get("arm_model", {}))
	if raw_model is Dictionary:
		arm_model = raw_model
	if args.has("arm_section") and raw_model is Dictionary:
		# The shared door (ArmModelArgs): a flat section or a stored model, joints and hub kept unless given.
		arm_model = ArmModelArgs.section_model(raw_model, previous.get("arm_model", {}), float(args.get("arm_mm", previous.get("arm_mm", defaults["arm_mm"]))))
	if not arm_model.is_empty() and args.get("arm_joints") is Array:
		arm_model = ArmModelArgs.with_joints(arm_model, args["arm_joints"])
	if not arm_model.is_empty() and args.get("arm_hub") is Dictionary:
		arm_model = ArmModelArgs.with_hub(arm_model, args["arm_hub"])
	var arm_mm_default := float(defaults["arm_mm"])
	if (args.has("arm_section") or args.has("arm_joints") or args.has("arm_hub")) and not arm_model.is_empty() and ArmSection.length_mm(arm_model) > 0.0 and not args.has("arm_mm"):
		arm_mm_default = ArmSection.length_mm(arm_model)
	return {
		"name": String(args.get("name", previous.get("name", ""))).strip_edges(),
		"arm_count": int(args.get("arm_count", lay.get("arm_count", 4))),
		"arm_angles_deg": angles,
		"coaxial": bool(args.get("coaxial", lay.get("coaxial", false))),
		"arm_mm": float(args.get("arm_mm", arm_mm_default if args.has("arm_section") else previous.get("arm_mm", defaults["arm_mm"]))),
		"arm_model": arm_model,
		"max_prop_inches": prop_in,
		"motor_mount": String(args.get("motor_mount", previous.get("motor_mount", defaults["motor_mount"]))),
		"stack_mount": String(args.get("stack_mount", previous.get("stack_mount", defaults["stack_mount"]))),
		"base_class": base_id,
		"use": String(args.get("use", previous.get("use", "Custom"))),
		"source": String(args.get("source", previous.get("source", DEFAULT_SOURCE))),
		"user_mass_g": user_mass,
		"frame_id": String(previous.get("frame_id", "")),
	}


## The problems that make a spec impossible to build, in words. Empty = it builds (maybe oddly, and warned on).
static func spec_problems(spec: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if String(spec["name"]) == "":
		out.append("a class needs a name")
	var n := int(spec["arm_count"])
	if n < 1:
		out.append("arm_count must be at least 1 (an aircraft needs an arm)")
	var angles: Array = spec["arm_angles_deg"]
	if not angles.is_empty() and angles.size() != n:
		out.append("arm_angles_deg has %d angles for %d arms: give one per arm, or none for an even spread" % [angles.size(), n])
	for a in angles:
		if not is_finite(float(a)):
			out.append("an arm angle is not a number")
			break
	if not (float(spec["arm_mm"]) > 0.0) or not is_finite(float(spec["arm_mm"])):
		out.append("arm_mm must be positive: the whole frame is drawn from it")
	if not is_finite(float(spec["max_prop_inches"])):
		out.append("max_prop_inches is not a number")
	var model: Dictionary = spec.get("arm_model", {})
	if not model.is_empty():
		out.append_array(ArmSection.problems(model))
		if not bool(ArmSection.resolve_material(model, FrameMaterials.load_default())["ok"]):
			out.append("the arm material is not a known material row and has no custom density and modulus")
	var m := float(spec["user_mass_g"])
	if m != -1.0 and not (m > 0.0 and is_finite(m)):
		out.append("mass_g must be positive: a zero-mass frame has infinite thrust-to-weight")
	if DroneClass.by_id(String(spec["base_class"])).is_empty() or DroneClass.is_custom(String(spec["base_class"])):
		out.append("base_class \"%s\" is not a built-in class (it supplies the motor, prop, pack and electronics the class starts from)" % spec["base_class"])
	return out


## {mass_g, basis, note}. User mass is the user's own number; otherwise the base frame's mass scaled by arm count and
## arm length (a frame is mostly arms), with the formula and its inputs written out.
static func mass_of(spec: Dictionary) -> Dictionary:
	var user := float(spec["user_mass_g"])
	if user != -1.0:
		return {"mass_g": user, "basis": "yours", "note": "%s g: the mass you entered" % _g(user)}
	var base := base_frame(String(spec["base_class"]))
	if not (spec.get("arm_model", {}) as Dictionary).is_empty() or String((base.get("catalog", {}) as Dictionary).get("frame_type", "")) == "heavy lift":
		return _tube_frame_mass(spec)
	var specs: Dictionary = base.get("specs", {})
	var base_mass := float(base.get("mass_g", 100.0))
	var base_arms := maxi(int(specs.get("arm_count", 4)), 1)
	var base_arm := maxf(float(specs.get("arm_mm", 110.0)), 1.0)
	var n := maxi(int(spec["arm_count"]), 1)
	var mass := snappedf(base_mass * float(n) / float(base_arms) * float(spec["arm_mm"]) / base_arm, 0.1)
	return {"mass_g": mass, "basis": "derived",
		"note": "%s g derived: base frame %s g x (%d arms / %d arms) x (arm %s mm / %s mm)" % [
			_g(mass), _g(base_mass), n, base_arms, _g(float(spec["arm_mm"])), _g(base_arm)]}


## A heavy (tube-arm) frame's mass from its geometry, never from scaling a base frame: mass_g = n x (lambda x arm_mm +
## JOINT_G) + n x motors_per_arm x MOUNT_G + 2 x rho x plate_mm x pi x r_hub^2, lambda = rho x pi/4 x (OD^2 - ID^2) and
## r_hub = HUB_RADIUS_FRACTION x arm_mm. Every constant is labelled at its declaration. Excludes landing gear, payload
## mounts, harness and the electronics (parts of their own), and fold hardware / fasteners / electronics tray (no
## source gives a mass for them, so they are NOT in the number: type mass_g to include them).
static func _tube_frame_mass(spec: Dictionary) -> Dictionary:
	var n := maxi(int(spec["arm_count"]), 1)
	var arm := float(spec["arm_mm"])
	var motors := n * (2 if bool(spec["coaxial"]) else 1)
	var id_mm := TUBE_OD_MM - 2.0 * TUBE_WALL_MM
	var lam := TUBE_RHO_G_CM3 * PI / 4.0 * (TUBE_OD_MM * TUBE_OD_MM - id_mm * id_mm) / 100.0  # g per cm of tube
	var tube_g := lam * arm / 10.0
	var model: Dictionary = spec.get("arm_model", {})
	var mat := {}
	if not model.is_empty():
		mat = ArmSection.resolve_material(model, FrameMaterials.load_default())
		tube_g = ArmSection.mass_kg(model, float(mat["density_kg_m3"])) * 1000.0
	var hub_r_cm := HUB_RADIUS_FRACTION * arm / 10.0
	var plates_g := 2.0 * TUBE_RHO_G_CM3 * (PLATE_MM / 10.0) * PI * hub_r_cm * hub_r_cm
	# Declared joints replace the single ESTIMATED JOINT_G, and a declared hub replaces the ESTIMATED plates (tube-arm T2):
	# their masses are the ones the builder entered or the hub's geometry derives, so the estimate steps aside.
	var joint_g := JOINT_G
	var hub_note := ""
	if not ArmJoint.joints_of(model).is_empty():
		joint_g = ArmJoint.mass_per_arm_kg(model) * 1000.0
	if model.get("hub") is Dictionary and not (model["hub"] as Dictionary).is_empty():
		var hub := ArmHub.mass(model, FrameMaterials.load_default())
		plates_g = float(hub["mass_g"])
		hub_note = "Hub %s g %s%s. " % [_g(snappedf(plates_g, 0.1)), "YOURS (typed)" if String(hub["basis"]) == "yours" else "DERIVED from plates, standoffs and clamp seats",
			"" if (hub["missing"] as Array).is_empty() else " (not counted, no size or material given: %s)" % ", ".join(hub["missing"])]
	var mass := snappedf(float(n) * (tube_g + joint_g) + float(motors) * MOUNT_G + plates_g, 0.1)
	var note := "%s g derived from geometry: %d arms x (tube %s g + joint %s g) + %d motor mounts x %s g + 2 hub plates %s g. " % [
		_g(mass), n, _g(snappedf(tube_g, 0.1)), _g(snappedf(joint_g, 0.1)), motors, _g(MOUNT_G), _g(snappedf(plates_g, 0.1))]
	if not mat.is_empty():
		note += "THE ARM TUBE IS YOUR SECTION: %s, %s (%s, %s kg/m3), mass = density x derived area x length. " % [
			ArmSection.summary(model), String(mat["name"]), String(mat["provenance"]), _g(float(mat["density_kg_m3"]))]
	if mat.is_empty():
		note += "Tube = %s g/cm3 x pi/4 x (OD %s^2 - ID %s^2) mm x arm %s mm; plates = 2 x %s g/cm3 x %s mm x pi x (%s x arm)^2. " % [
			_g2(TUBE_RHO_G_CM3), _g(TUBE_OD_MM), _g(id_mm), _g(arm), _g2(TUBE_RHO_G_CM3), _g(PLATE_MM), _g2(HUB_RADIUS_FRACTION)]
		note += "Density %s g/cm3 PUBLISHED (a 30x28x1000 mm CF tube sells at 125-148 g, matching data/materials.json). " % _g2(TUBE_RHO_G_CM3)
		note += "Tube OD %s mm and wall %s mm ESTIMATED from the Sirin client spec (no published heavy arm tube). " % [_g(TUBE_OD_MM), _g(TUBE_WALL_MM)]
	else:
		note += "Plates = 2 x %s g/cm3 x %s mm x pi x (%s x arm)^2 ESTIMATED. " % [_g2(TUBE_RHO_G_CM3), _g(PLATE_MM), _g2(HUB_RADIUS_FRACTION)]
	note += hub_note
	if not ArmJoint.joints_of(model).is_empty():
		note += "Joints are the %d you declared, %s g per arm, in the frame mass and, at their stations, in the inertia. " % [ArmJoint.joints_of(model).size(), _g(snappedf(joint_g, 0.1))]
	else:
		note += "Joint %s g DERIVED from the client's ~300 g per arm incl. fold joint less its 152 g tube (ESTIMATED). " % _g(JOINT_G)
	if hub_note == "":
		note += "Mount %s g per motor, plate %s mm and hub radius %s x arm ESTIMATED. " % [
			_g(MOUNT_G), _g(PLATE_MM), _g2(HUB_RADIUS_FRACTION)]
	else:
		note += "Mount %s g per motor ESTIMATED. " % _g(MOUNT_G)
	note += "Excludes landing gear, payload mounts, harness, electronics and fold hardware"
	return {"mass_g": mass, "basis": "derived", "note": note}


## Two decimals, trailing zeros trimmed (1.54, 0.22): the tube density and hub fraction would read 1.5 and 0.2 with _g.
static func _g2(x: float) -> String:
	var t := "%.2f" % x
	return t.trim_suffix("0").trim_suffix(".0") if "." in t else t


static func _g(x: float) -> String:
	var t := "%.1f" % x
	return t.trim_suffix(".0")


# ---------------------------------------------------------------------------
# The records
# ---------------------------------------------------------------------------

## The frame record this class seeds, catalog-shaped (CustomFrames). `frame_id` is its part_id.
static func frame_record(spec: Dictionary, frame_id: String) -> Dictionary:
	var mass := mass_of(spec)
	var rec := CustomFrames.make_record(String(spec["name"]) + FRAME_SUFFIX, float(mass["mass_g"]), float(spec["arm_mm"]),
		float(spec["max_prop_inches"]), String(spec["motor_mount"]), String(spec["stack_mount"]),
		CustomFrames.MATERIALS[0], "Custom class \"%s\": %s. Mass %s." % [spec["name"], String(spec["source"]), mass["note"]])
	rec["part_id"] = frame_id
	var specs: Dictionary = rec["specs"]
	var n := int(spec["arm_count"])
	var angles: Array = spec["arm_angles_deg"]
	# A plain even quad stays the standard quad (M1..M4, bit-identical); anything else names its layout.
	if n != 4 or not angles.is_empty():
		specs["arm_count"] = n
		if not angles.is_empty():
			specs["arm_angles_deg"] = angles.duplicate()
	if bool(spec["coaxial"]):
		specs["motors_per_arm"] = 2
	rec["catalog"]["frame_type"] = "custom class"
	# What the mass number rests on, as a field (PartFacts reads it) rather than guessed from the source prose.
	rec["provenance"] = "yours" if String(mass["basis"]) == "yours" else "derived"
	if not (spec.get("arm_model", {}) as Dictionary).is_empty():
		rec["arm_model"] = (spec["arm_model"] as Dictionary).duplicate(true)
	return rec


## The class record stored under "classes". Deterministic: the same spec gives the same bytes.
static func class_record(spec: Dictionary, class_id: String, frame_id: String) -> Dictionary:
	var mass := mass_of(spec)
	var rec := {
		"part_id": class_id, "name": String(spec["name"]), "category": "class", "mass_g": float(mass["mass_g"]),
		"mass_basis": String(mass["basis"]), "mass_note": String(mass["note"]),
		"source": String(spec["source"]), "use": String(spec["use"]),
		"layout": {"arm_count": int(spec["arm_count"]), "arm_angles_deg": (spec["arm_angles_deg"] as Array).duplicate(),
			"coaxial": bool(spec["coaxial"])},
		"arm_mm": float(spec["arm_mm"]), "max_prop_inches": float(spec["max_prop_inches"]),
		"motor_mount": String(spec["motor_mount"]), "stack_mount": String(spec["stack_mount"]),
		"base_class": String(spec["base_class"]), "frame_id": frame_id,
	}
	if not (spec.get("arm_model", {}) as Dictionary).is_empty():
		rec["arm_model"] = (spec["arm_model"] as Dictionary).duplicate(true)
	return rec


## The DroneClass entry (the shape DroneClass.CLASSES uses) for a stored class record.
static func entry_of(rec: Dictionary) -> Dictionary:
	var base_id := String(rec.get("base_class", DEFAULT_BASE))
	var base := DroneClass.builtin_by_id(base_id)
	if base.is_empty():
		base = DroneClass.builtin_by_id(DEFAULT_BASE)
	var lay: Dictionary = rec.get("layout", {})
	var n := int(lay.get("arm_count", 4))
	var coax := bool(lay.get("coaxial", false))
	var arm_mm := float(rec.get("arm_mm", 110.0))
	var prop_in := float(rec.get("max_prop_inches", 5.0))
	var seed_parts: Dictionary = (base["seed"] as Dictionary).duplicate()
	seed_parts["frame"] = String(rec.get("frame_id", ""))
	var entry := {
		"id": String(rec["part_id"]), "name": String(rec.get("name", "Custom")), "use": String(rec.get("use", "Custom")),
		"props": "%s\"" % _g(prop_in), "wheelbase": "%d mm" % int(round(2.0 * arm_mm)),
		"battery": String(base["battery"]),
		"auw": "frame %s g (%s)" % [_g(float(rec.get("mass_g", 0.0))), basis_of(rec)],
		"wheelbase_mm": 2.0 * arm_mm,
		"cells": base["cells"], "prop_in": Vector2(prop_in, prop_in),
		"seed": seed_parts, "custom": true, "base_class": base_id,
		"layout": "%d arm%s%s" % [n, "" if n == 1 else "s", ", coaxial" if coax else ""],
		"mass_note": String(rec.get("mass_note", "")),
	}
	if base.has("payload"):
		entry["payload"] = base["payload"]
	return entry


func _category_problems(record: Dictionary, _catalog: PartsCatalog) -> Array[String]:
	var problems: Array[String] = []
	var lay: Variant = record.get("layout", null)
	if not (lay is Dictionary) or int((lay as Dictionary).get("arm_count", 0)) < 1:
		problems.append("layout.arm_count (at least 1) is required: a class is drawn from its arms")
	if float(record.get("arm_mm", 0.0)) <= 0.0:
		problems.append("arm_mm must be positive: there is no geometry to draw at zero")
	if String(record.get("frame_id", "")) == "":
		problems.append("frame_id is required: the frame this class seeds")
	return problems
