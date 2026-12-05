class_name OpsClasses
extends RefCounted
## Custom drone classes (the class picker's "Custom class" button): create, update, duplicate, delete (to the trash) and
## list. All are kind store ops on the custom parts file (ctx.parts_path); a class and the frame it seeds are written
## together. Spec: CUSTOM_CLASS_SPEC.md. Deleting a class leaves its frame, so projects that use it keep their geometry.
## Restoring a deleted class is restore_trashed_part (the trash is shared with every custom part).


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


## The arguments a class is made from, shared by create_class and update_class.
static func _fields(required_name: bool) -> Dictionary:
	return {
		"name": _a("string", "the class name", required_name),
		"arm_count": _a("integer", "arms in all (any whole number of at least 1; a plain quad is 4)"),
		"arm_angles_deg": _a("array", "one angle per arm, degrees clockwise from the nose; omit for an even spread"),
		"coaxial": _a("boolean", "two motors per arm, one above the other (a coaxial X8 is 4 arms, coaxial)"),
		"arm_mm": _a("number", "centre to motor, mm (default from the prop size)"),
		"max_prop_inches": _a("number", "the biggest prop the frame takes, inches (default 5)"),
		"motor_mount": _a("string", "motor bolt pattern, e.g. 16x16 (default from the prop size)"),
		"stack_mount": _a("string", "ESC/FC stack pattern, e.g. 30.5x30.5 (default from the prop size)"),
		"mass_g": _a("number", "frame mass, g: YOUR number. Leave it out and the mass is derived from the base frame, with the formula shown"),
		"base_class": _a("string", "a built-in class id that supplies the motor, prop, pack and electronics (default: nearest by prop size)"),
		"arm_section": _a("object", "the arm's tube section (a plate arm if omitted): {kind: round_tube|rect_tube|plate, od_mm, wall_mm, width_mm, height_mm, length_mm (default arm_mm), material_id, material_custom {name, density_kg_m3, youngs_modulus_gpa, strength_mpa}}. {} goes back to a plate arm. Same shape as set_arm_section"),
		"arm_joints": _a("array", "joints on every arm, replacing the list: [{station_mm (0 = root), kind rigid|clamp|fold_hinge|custom, mass_g, compliance (rad per N.m, optional), rated_moment_nm (optional)}]. Same as set_arm_joint"),
		"arm_hub": _a("object", "the hub: {plates {count, radius_mm, thickness_mm, material_id}, standoffs {count, od_mm, wall_mm, length_mm, material_id}, clamp_seats {count, mass_g_each}, mass_g (yours)}; {} removes it. Same as set_hub"),
		"use": _a("string", "one line on what it is for"),
		"source": _a("string", "where these numbers came from (default: the custom class form)"),
	}


static func register() -> void:
	Ops.register({"name": "create_class", "area": "classes", "kind": "store", "target": "none",
		"description": "Define a custom drone class: layout (arm count and angles, coaxial or not), arm length, prop size, mounts and frame mass. Saves the class and the frame it seeds; any values are accepted (odd ones are warned on), only an impossible one is refused with a reason. The class then works like a built-in one in create_project / set_drone_class and the picker.",
		"args": _fields(true), "apply": OpsClasses._create,
		"parity": {"fixture": "custom_parts", "args": {"name": "Parity Hex", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 5.1, "mass_g": 140.0}}})
	var update_args := _fields(false)
	update_args["class_id"] = _a("string", "the custom class's id (list_classes). `class_id` is the canonical name of a class everywhere; `drone_class` is accepted as the same argument", true)
	update_args["derive_mass"] = _a("boolean", "go back to the derived mass (ignored when mass_g is given)")
	Ops.register({"name": "update_class", "area": "classes", "kind": "store", "target": "none",
		"description": "Change a custom class (any field; the rest stay). Its frame is rewritten under the same id, so projects that use the class see the new geometry.",
		"args": update_args, "aliases": {"drone_class": "class_id"}, "apply": OpsClasses._update,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}}],
			"args": {"class_id": "custom_parity_hex", "arm_mm": 170.0, "name": "Parity Hex Long"}}})
	Ops.register({"name": "duplicate_class", "area": "classes", "kind": "store", "target": "none",
		"description": "Copy a custom class (and its own frame) under a new name (default \"<name> copy\").",
		"args": {"class_id": _a("string", "the custom class's id", true), "name": _a("string", "the copy's name")},
		"aliases": {"drone_class": "class_id"}, "apply": OpsClasses._duplicate,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}}],
			"args": {"class_id": "custom_parity_hex"}}})
	Ops.register({"name": "delete_class", "area": "classes", "kind": "store", "target": "none",
		"description": "Delete a custom class into the parts trash (restore_trashed_part brings it back). Built-in classes cannot be deleted. Its frame stays, so every project that uses the class keeps flying (with a \"class missing, geometry kept\" warning).",
		"args": {"class_id": _a("string", "the custom class's id", true)}, "aliases": {"drone_class": "class_id"}, "apply": OpsClasses._delete,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}}],
			"args": {"class_id": "custom_parity_hex"}}})
	Ops.register({"name": "list_classes", "area": "classes", "kind": "read", "target": "none",
		"description": "Every drone class, built-in and custom: id, name, custom flag, layout, wheelbase, and for a custom class its mass with its basis (yours or derived, with the formula).",
		"args": {}, "apply": OpsClasses._list, "parity": {"fixture": "custom_parts", "args": {}}})


static func _create(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _write(ctx, CustomClasses.spec_from(args), "")


static func _update(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["class_id"])
	var previous := CustomClasses.load_from(ctx.parts_path).get_record(id)
	if previous.is_empty():
		return _fail("no custom class \"%s\" (list_classes; built-in classes cannot be changed)" % id)
	return _write(ctx, CustomClasses.spec_from(args, previous), id)


static func _duplicate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["class_id"])
	var previous := CustomClasses.load_from(ctx.parts_path).get_record(id)
	if previous.is_empty():
		return _fail("no custom class \"%s\" (list_classes)" % id)
	var spec := CustomClasses.spec_from({"name": String(args.get("name", "%s copy" % previous["name"]))}, previous)
	spec["frame_id"] = ""
	return _write(ctx, spec, "")


static func _delete(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["class_id"])
	if not DroneClass.builtin_by_id(id).is_empty():
		return _fail("\"%s\" is a built-in class (only classes you defined can be deleted)" % id)
	var doc := CustomClasses.load_from(ctx.parts_path)
	if not doc.remove(id):
		return _fail("no custom class \"%s\" (list_classes)" % id)
	if not doc.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	DroneClass.refresh_custom()
	return {"deleted": id, "kept_frame": true}


static func _list(_ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var out: Array = []
	for entry in DroneClass.all():
		var row := {"id": entry["id"], "name": entry["name"], "custom": bool(entry.get("custom", false)),
			"wheelbase_mm": entry["wheelbase_mm"], "use": entry["use"]}
		if bool(entry.get("custom", false)):
			row["layout"] = entry["layout"]
			row["base_class"] = entry["base_class"]
			row["frame_id"] = String(entry["seed"]["frame"])
			row["mass_note"] = entry["mass_note"]
		out.append(row)
	return {"classes": out}


## Writes the class and its frame. `class_id` "" = a new class. Everything is checked in memory first, so a refusal
## leaves both files as they were.
static func _write(ctx: OpCtx, spec: Dictionary, class_id: String) -> Dictionary:
	var problems := CustomClasses.spec_problems(spec)
	if not problems.is_empty():
		return _fail("not saved: %s" % "; ".join(problems), {"details": problems})
	var frames := CustomFrames.load_from(ctx.parts_path)
	var classes := CustomClasses.load_from(ctx.parts_path)
	var id := class_id if class_id != "" else classes._fresh_id(String(spec["name"]))
	var frame_id := String(spec["frame_id"])
	if frame_id == "" or frames.get_record(frame_id).is_empty():
		frame_id = _fresh_frame_id(frames, id)
	var frame := CustomClasses.frame_record(spec, frame_id)
	var record := CustomClasses.class_record(spec, id, frame_id)
	# Dry run on fresh copies of both documents: nothing is written unless both accept.
	var problems_all: Array[String] = _put(CustomFrames.load_from(ctx.parts_path), frame, frame_id)
	problems_all.append_array(_put(CustomClasses.load_from(ctx.parts_path), record, class_id))
	if not problems_all.is_empty():
		return _fail("not saved: %s" % "; ".join(problems_all), {"details": problems_all})
	# Real write: the frame first, then a fresh read of the classes (the file now holds the new frame).
	var real_frames := CustomFrames.load_from(ctx.parts_path)
	_put(real_frames, frame, frame_id)
	if not real_frames.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	var real_classes := CustomClasses.load_from(ctx.parts_path)
	_put(real_classes, record, class_id)
	if not real_classes.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	ctx.catalog = null
	DroneClass.refresh_custom()
	return {"class_id": id, "frame_id": frame_id, "mass_g": record["mass_g"], "mass_basis": record["mass_basis"], "mass_note": record["mass_note"]}


## Stores `rec` in `doc`: in place when the id is already there (an edit keeps its place on the shelf), else added.
## The problems that refused it, empty when it went in.
static func _put(doc: CustomParts, rec: Dictionary, id: String) -> Array[String]:
	if not doc.get_record(id).is_empty():
		var kept := doc.put_record(rec.duplicate(true), id)
		var out: Array[String] = []
		if kept == "":
			out.append("the %s was refused (see the log)" % doc.category())
		return out
	return doc.add(rec.duplicate(true))


static func _fresh_frame_id(frames: CustomFrames, class_id: String) -> String:
	var base := class_id + "_frame"
	var id := base
	var n := 2
	while not frames.get_record(id).is_empty():
		id = "%s_%d" % [base, n]
		n += 1
	return id
