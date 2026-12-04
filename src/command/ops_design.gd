class_name OpsDesign
extends RefCounted
## Design decisions beyond the part rails (area A2): Config (rates, expo, ports, failsafe, motor spin), the assembly
## tweaks (Fit, camera tilt, battery offset), the authored harness, the printing settings and the print records, and
## the saved PID tune. Registered like every area (see Ops for how to add one).
##
## The blocks are SPARSE dictionaries that the session stores whole (DesignSession.set_config / set_printing /
## set_tweaks / set_harness_overrides), so each op REPLACES its block: read it with get_decisions, change what you
## want, send it back. The UI panels do the same (read a copy, mutate it, hand it to the session). set_tweak is the
## one-key shortcut for the assembly tweaks.


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func register() -> void:
	Ops.register({"name": "get_decisions", "area": "design", "kind": "read", "target": "project",
		"description": "The design's decision blocks: config (motor_spin, rates, expo, uart count, failsafe...), printing, tweaks (assembly), harness (authored overrides), print_records.",
		"args": {}, "apply": OpsDesign._get_decisions, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "set_config", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Replace the Config decisions block (sparse: motor_spin, max rate / expo, uart count, failsafe stage 2, bidir dshot). Read it with get_decisions first.",
		"args": {"config": _a("object", "the whole sparse config block", true)},
		"apply": OpsDesign._set_config, "parity": {"fixture": "quad", "args": {"config": {"motor_spin": "reversed"}}}})
	Ops.register({"name": "set_tweaks", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Replace the assembly tweaks (Fit tab: prop spacer, soft mount, plate gap, battery mount / offset, camera tilt, mast height, prop imbalance). Keys: *_mm / *_deg / *_g numbers, battery_mount a mount id.",
		"args": {"tweaks": _a("object", "the whole assembly tweak table", true)},
		"apply": OpsDesign._set_tweaks, "parity": {"fixture": "quad", "args": {"tweaks": {"camera_tilt_deg": 30.0, "battery_offset_mm": 4.0}}}})
	Ops.register({"name": "set_tweak", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Set ONE assembly tweak (camera_tilt_deg, battery_offset_mm, plate_gap_mm, ...; battery_mount takes a mount id as a string).",
		"args": {"key": _a("string", "a tweak key", true), "value": {"type": "number", "required": false, "description": "the number, in the key's unit"},
			"choice": _a("string", "the option, for a choice key (battery_mount)")},
		"apply": OpsDesign._set_tweak, "parity": {"fixture": "quad", "args": {"key": "camera_tilt_deg", "value": 35.0}}})
	Ops.register({"name": "set_harness", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Replace the authored harness (the sparse override table the Harness tab edits).",
		"args": {"overrides": _a("object", "the whole harness override table", true)},
		"apply": OpsDesign._set_harness, "parity": {"fixture": "quad", "args": {"overrides": {}}}})
	Ops.register({"name": "set_printing", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Replace the printing decisions (clearance, generated mounts, arm guard, battery pad, kept findings).",
		"args": {"printing": _a("object", "the whole sparse printing block", true)},
		"apply": OpsDesign._set_printing, "parity": {"fixture": "quad", "args": {"printing": {"clearance_mm": 0.3}}}})
	Ops.register({"name": "add_print_record", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Note that a part was printed (the record the Keep / Reprint divergence check compares against). Not undoable. export_printed_part writes the STL and adds its own record.",
		"args": {"record": _a("object", "a print record (part, file, printed_at, generator, geometry_sha256, ...)", true)},
		"apply": OpsDesign._add_print_record, "parity": {"fixture": "quad", "args": {"record": {"part": "camera_mount", "printed_at": "2026-01-01T00:00:00Z", "quantity": 1}}}})
	Ops.register({"name": "export_printed_part", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Write one printed part's STL (checked closed) into a folder and note the print record in the design (the Printed tab's Export).",
		"args": {"part_id": _a("string", "a printed part id (e.g. camera_mount, battery_pad, arm_guard, frame)", true), "dir": _a("string", "folder to write the STL into (default: the app's exports folder)")},
		"apply": OpsDesign._export_printed_part, "parity": {"fixture": "quad", "args": {"part_id": "$PRINTED_PART", "dir": "$OUT"}}})
	Ops.register({"name": "keep_print_divergence", "area": "design", "kind": "project", "target": "project", "syncs": true,
		"description": "Keep: acknowledge the divergence finding for a printed part (what differs from what was printed) in the printing block.",
		"args": {"part_id": _a("string", "the printed part id", true)},
		"apply": OpsDesign._keep_divergence, "parity": {"fixture": "quad", "args": {"part_id": "camera_mount"}}})
	Ops.register({"name": "set_tune", "area": "design", "kind": "store", "target": "project",
		"description": "Save the builder's PID gains for this build in the app's tune file (per build, keyed by the six part ids). Only the axes sent are stored; an empty table removes the entry.",
		"args": {"overrides": _a("object", "{roll|pitch|yaw: {p, i, d}} (normalised units)", true), "fingerprint": _a("string", "build fingerprint (default: this project's build)")},
		"apply": OpsDesign._set_tune, "parity": {"fixture": "quad", "args": {"overrides": {"roll": {"p": 2.5, "i": 0.2, "d": 0.04}}}}})
	Ops.register({"name": "save_lab_tweaks", "area": "design", "kind": "store", "target": "none",
		"description": "Replace the Lab's global assembly tweaks (the file the Lab workbench's Fit sliders keep; new designs start from it). Unlike set_tweaks this is not a project's own table.",
		"args": {"tweaks": _a("object", "the whole assembly tweak table (as get_decisions' tweaks)", true)},
		"apply": OpsDesign._save_lab_tweaks, "parity": {"fixture": "quad", "args": {"tweaks": {"camera_tilt_deg": 30.0, "battery_offset_mm": 4.0}}}})
	Ops.register({"name": "delete_tune", "area": "design", "kind": "store", "target": "project",
		"description": "Forget the saved PID tune for this build (back to the derived tune).",
		"args": {"fingerprint": _a("string", "build fingerprint (default: this project's build)")},
		"apply": OpsDesign._delete_tune, "parity": {"fixture": "quad", "args": {}}})


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func _session(ctx: OpCtx) -> DesignSession:
	return ctx.session_of() if ctx.session != null or ctx.project != null else null


static func _get_decisions(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return {"config": s.config(), "printing": s.printing(), "tweaks": s.tweaks.to_dict(), "harness": s.harness_overrides.duplicate(true),
		"print_records": s.print_records()}


static func _set_config(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return {"changed": s.set_config(args["config"])}


static func _set_tweaks(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var tweaks := AssemblyTweaks.from_dict(args["tweaks"])
	if tweaks.to_dict().size() != (args["tweaks"] as Dictionary).size():
		var unknown: Array = []
		for key in args["tweaks"]:
			if not tweaks.to_dict().has(key):
				unknown.append(String(key))
		return _fail("not an assembly tweak (or a wrong value type): %s. Keys: %s" % [", ".join(PackedStringArray(unknown)), ", ".join(PackedStringArray(AssemblyTweaks.KEYS + AssemblyTweaks.CHOICE_KEYS))])
	return {"changed": s.set_tweaks(tweaks)}


static func _set_tweak(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var key := String(args["key"])
	var tweaks := AssemblyTweaks.from_dict(s.tweaks.to_dict())
	if AssemblyTweaks.CHOICE_KEYS.has(key):
		if not args.has("choice"):
			return _fail("%s is a choice: pass `choice`" % key)
		tweaks.set_choice(key, String(args["choice"]))
	elif AssemblyTweaks.KEYS.has(key):
		if not args.has("value"):
			return _fail("%s is a number: pass `value`" % key)
		tweaks.set_mm(key, float(args["value"]))
	else:
		return _fail("unknown tweak \"%s\". Keys: %s" % [key, ", ".join(PackedStringArray(AssemblyTweaks.KEYS + AssemblyTweaks.CHOICE_KEYS))])
	return {"changed": s.set_tweaks(tweaks)}


static func _set_harness(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return {"changed": s.set_harness_overrides(args["overrides"])}


static func _set_printing(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return {"changed": s.set_printing(args["printing"])}


static func _add_print_record(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	s.add_print_record(args["record"])
	return {"records": s.print_records().size()}


static func _export_printed_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var build := s.build(ctx.get_catalog())
	if build == null:
		return _fail("this design does not build")
	var result := PrintedExport.export_part(build, String(args["part_id"]), String(args.get("dir", "user://exports")), null)
	if not bool(result["ok"]):
		return _fail("NOT EXPORTED: %s" % String(result["reason"]))
	s.add_print_record(result["record"])
	return {"record": result["record"], "wrote": ProjectSettings.globalize_path(String(result["record"]["exported_to"]))}


static func _keep_divergence(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var p := s.printing()
	var kept := 0
	for finding in s.print_divergence(ctx.get_catalog()):
		if String(finding["part"]) == String(args["part_id"]):
			PrintedDivergence.acknowledge(p, finding)
			kept += 1
	s.set_printing(p)
	return {"kept": kept}


## The fingerprint of the build the tune belongs to: given, or this design's own.
static func _fingerprint(ctx: OpCtx, args: Dictionary) -> String:
	if String(args.get("fingerprint", "")) != "":
		return String(args["fingerprint"])
	var s := _session(ctx)
	var b := s.build(ctx.get_catalog()) if s != null else null
	return b.fingerprint() if b != null else ""


static func _set_tune(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var key := _fingerprint(ctx, args)
	if key == "":
		return _fail("no build to tune (open a project that builds, or pass fingerprint)")
	var clean := {}
	for axis in args["overrides"]:
		var row: Variant = args["overrides"][axis]
		if not (["roll", "pitch", "yaw"].has(String(axis)) and row is Dictionary and RateTune._is_number(row.get("p")) \
				and RateTune._is_number(row.get("i")) and RateTune._is_number(row.get("d"))):
			return _fail("overrides must be {roll|pitch|yaw: {p, i, d}} with numbers; \"%s\" is not" % String(axis))
		clean[String(axis)] = {"p": float(row["p"]), "i": float(row["i"]), "d": float(row["d"])}
	var store := PidTunes.load_from(ctx.tunes_path)
	store.remember_key(key, clean)
	if not store.save(ctx.tunes_path):
		return _fail("could not write %s" % ctx.tunes_path)
	return {"fingerprint": key, "stored": clean}


static func _save_lab_tweaks(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var wanted := AssemblyTweaks.from_dict(args["tweaks"])
	if wanted.to_dict().size() != (args["tweaks"] as Dictionary).size():
		var unknown: Array = []
		for key in args["tweaks"]:
			if not wanted.to_dict().has(key):
				unknown.append(String(key))
		return _fail("unknown or mistyped tweak(s): %s" % ", ".join(PackedStringArray(unknown)))
	var store := ctx.lab_tweaks if ctx.lab_tweaks != null else AssemblyTweaks.load_from(ctx.tweaks_path)
	store.reset()
	var table := wanted.to_dict()
	for key in table:
		if table[key] is String:
			store.set_choice(String(key), String(table[key]))
		else:
			store.set_mm(String(key), float(table[key]))
	if not store.save(ctx.tweaks_path):
		return _fail("could not write %s" % ctx.tweaks_path)
	return {"tweaks": store.to_dict()}


static func _delete_tune(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var key := _fingerprint(ctx, args)
	if key == "":
		return _fail("no build (open a project that builds, or pass fingerprint)")
	var store := PidTunes.load_from(ctx.tunes_path)
	var had := store.has_key(key)
	store.forget_key(key)
	if not store.save(ctx.tunes_path):
		return _fail("could not write %s" % ctx.tunes_path)
	return {"fingerprint": key, "had_tune": had}
