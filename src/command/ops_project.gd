class_name OpsProject
extends RefCounted
## The project operations: the 16 tools the MCP server shipped with, now registry entries (see Ops for how to add one).
## Each `_x(ctx, args)` is the ONE implementation: the UI handlers and McpCore both reach it through Ops.run.

const CUSTOM_DOCS := {
	"propeller": "CustomPropellers", "frame": "CustomFrames", "motor": "CustomMotors", "battery": "DesignedPacks",
	"esc": "CustomEscs", "flight_controller": "CustomFlightControllers", "camera": "CustomCameras",
	"vtx": "CustomVtxs", "antenna": "CustomAntennas", "receiver": "CustomReceivers", "gps": "CustomGps",
	"buzzer": "CustomBuzzers", "guard": "CustomGuards", "capacitor": "CustomCapacitors",
	"mount": "CustomMounts", "strap": "CustomStraps", "connector": "CustomConnectors",
}
const HOVER_SIM_MAX_S := 30.0


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func register() -> void:
	Ops.register({"name": "list_projects", "area": "project", "kind": "read", "target": "none",
		"description": "List the .lothal projects in the app's folder with id, name, AUW, revision.",
		"args": {}, "apply": OpsProject._list_projects, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "open_project", "area": "project", "kind": "read", "target": "project",
		"description": "Full state of a project (document, results incl. warnings) plus its revision.",
		"args": {}, "apply": OpsProject._open_project, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "create_project", "area": "project", "kind": "store",
		"description": "Create a project, optionally from a drone class, with part overrides and/or an arm count (e.g. 6 for a hex).",
		"args": {"name": _a("string", "project name"), "class_id": _a("string", "a drone class id (canonical name; `drone_class` is accepted as the same argument)"),
			"parts": _a("object", "category -> part_id overrides"), "arm_count": _a("number", "whole number of arms, at least 1")},
		"aliases": {"drone_class": "class_id"},
		"apply": OpsProject._create_project, "parity": {"fixture": "empty", "args": {"name": "Parity Hex", "arm_count": 6}}})
	Ops.register({"name": "rename_project", "area": "project", "kind": "project", "target": "project", "history": "keep",
		"description": "Rename a project.", "args": {"name": _a("string", "the new name", true)},
		"apply": OpsProject._rename_project, "parity": {"fixture": "quad", "args": {"name": "Renamed by parity"}}})
	Ops.register({"name": "delete_project", "area": "project", "kind": "project", "target": "file",
		"description": "Move a project to the app's trash. Returns the trash path.", "args": {},
		"apply": OpsProject._delete_project, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "list_parts", "area": "parts", "kind": "read", "target": "none",
		"description": "Search the parts catalog (shipped + custom). filters: {\"specs.kv\": {\"min\":2000,\"max\":2600}, \"name\": {\"contains\":\"T-Motor\"}, \"specs.x\": value}.",
		"args": {"category": _a("string", "part category"), "query": _a("string", "text in id/name/manufacturer"),
			"filters": _a("object", "dotted field -> value or {min,max,in,contains}"), "limit": _a("number", "max rows (default 50)")},
		"apply": OpsProject._list_parts, "parity": {"fixture": "quad", "args": {"category": "motor", "limit": 5}}})
	Ops.register({"name": "get_part", "area": "parts", "kind": "read", "target": "none",
		"description": "One catalog part's full record.", "args": {"part_id": _a("string", "catalog part id", true)},
		"apply": OpsProject._get_part, "parity": {"fixture": "quad", "args": {"part_id": ReferenceBuild.MOTOR_ID}}})
	Ops.register({"name": "swap_part", "area": "parts", "kind": "project", "target": "project", "syncs": true,
		"description": "Fit a part in a slot (a category, or \"battery#2\"; never refused for fit; warnings say what is wrong).",
		"args": {"category": _a("string", "slot key", true), "part_id": _a("string", "catalog part id", true)},
		"apply": OpsProject._swap_part, "parity": {"fixture": "quad", "args": {"category": "motor", "part_id": "$ALT_MOTOR"}}})
	Ops.register({"name": "add_part", "area": "parts", "kind": "project", "target": "project", "syncs": true,
		"description": "Fit one MORE part of a category (a second battery is wired in parallel; extra camera/antenna/gps...), or put a removed part back.",
		"args": {"category": _a("string", "part category", true), "part_id": _a("string", "catalog part id", true)},
		"apply": OpsProject._add_part, "parity": {"fixture": "quad", "args": {"category": "battery", "part_id": ReferenceBuild.BATTERY_ID}}})
	Ops.register({"name": "remove_part", "area": "parts", "kind": "project", "target": "project", "syncs": true,
		"description": "Take a part off by slot (\"battery\", \"battery#2\", \"camera\"...). A required part may be removed: the drone still builds and warns it cannot fly. Not the frame.",
		"args": {"slot": _a("string", "slot key", true)},
		"apply": OpsProject._remove_part, "parity": {"fixture": "quad", "args": {"slot": "camera"}}})
	Ops.register({"name": "create_part", "area": "parts", "kind": "store",
		"description": "Create a custom part (saved to the app's custom parts file). Only true impossibilities are refused.",
		"args": {"category": _a("string", "part category", true), "record": _a("object", "the part's fields", true)},
		"apply": OpsProject._create_part, "parity": {"fixture": "empty", "args": {"category": "motor", "record": "$MOTOR_RECORD"}}})
	Ops.register({"name": "set_payload", "area": "project", "kind": "project", "target": "project", "syncs": true,
		"description": "Set the payload, e.g. {\"kind\":\"payload_custom\",\"mass_g\":500}; {} clears.",
		"args": {"payload": _a("object", "payload spec; {} clears", true)},
		"apply": OpsProject._set_payload, "parity": {"fixture": "quad", "args": {"payload": {"kind": "payload_custom", "mass_g": 120}}}})
	Ops.register({"name": "suggest", "area": "suggestions", "kind": "read", "target": "project",
		"description": "Ranked, explained suggestions for the project (swap a part, add one more battery, a thicker wire, or two changes together when no single one clears a warning: ids joined by +). Writes nothing.",
		"args": {"slot": _a("string", "focus slot"), "category": _a("string", "focus category"), "warning": _a("string", "a warning id from get_results"),
			"limit": _a("number", "max suggestions"), "suggestion": _a("string", "one candidate's id, for its preview")},
		"apply": OpsProject._suggest, "parity": {"fixture": "quad", "args": {"limit": 3}}})
	Ops.register({"name": "apply_suggestion", "area": "suggestions", "kind": "project", "target": "project", "syncs": true,
		"description": "Make a suggestion (its id from suggest) through the same undoable PartEdit path as the app's Make it work.",
		"args": {"suggestion": _a("string", "suggestion id from suggest", true)},
		"apply": OpsProject._apply_suggestion, "parity": {"fixture": "heavy_loaded", "args": {"suggestion": "$FIRST_SUGGESTION"}}})
	Ops.register({"name": "get_results", "area": "project", "kind": "read", "target": "project",
		"description": "AUW, thrust:weight, hover, flight time, top speed, can_hover and the warnings exactly as the app shows them.",
		"args": {}, "apply": OpsProject._get_results, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "predict_snapshot", "area": "project", "kind": "read", "target": "project",
		"description": "The numbers Lothal predicts for this build before it is flown (mass, hover throttle and current, flight time, top speed, static thrust per motor), with app version and date. Writes nothing; the CLI tools/predict_build.gd saves it to data/validation/predictions.",
		"args": {}, "apply": OpsProject._predict_snapshot, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "run_check", "area": "project", "kind": "read", "target": "project",
		"description": "Check a copy of the project at a payload mass and/or altitude, optionally with a short hover sim (hover_seconds). Writes nothing.",
		"args": {"payload_mass_g": _a("number", "payload mass to try"), "altitude_m": _a("number", "elevation to try"),
			"temperature_c": _a("number", "air temperature to try"), "hover_seconds": _a("number", "seconds of closed-loop hover sim (max 30)")},
		"apply": OpsProject._run_check, "parity": {"fixture": "quad", "args": {"payload_mass_g": 80, "altitude_m": 1500, "hover_seconds": 1}}})


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


# ---------------------------------------------------------------------------
# Projects
# ---------------------------------------------------------------------------

static func _list_projects(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var rows := ProjectRows.sorted(ProjectRows.list(ctx.get_catalog()), ProjectRows.SORT_EDITED)
	var out: Array = []
	for row in rows:
		var p: String = row["path"]
		out.append({"id": p.get_file().get_basename(), "name": row["name"], "updated_unix": row["updated_unix"],
			"size": row["size"], "auw_g": row["auw_g"], "revision": OpCtx.revision_of(p)})
	return {"projects": out, "folder": ProjectSettings.globalize_path(ctx.root)}


static func _open_project(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	return {"id": ctx.id, "revision": ctx.revision(), "path": ctx.path, "project": ctx.project.to_dict(),
		"load_warnings": ctx.container.load_warnings if ctx.container != null else [],
		"results": OpCtx.results_for(ctx.project, ctx.get_catalog())}


static func _get_results(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	return {"id": ctx.id, "revision": ctx.revision(), "results": OpCtx.results_for(ctx.project, ctx.get_catalog())}


static func _predict_snapshot(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var b := DesignSession.from_project(ctx.project).build(ctx.get_catalog())
	if b == null:
		return _fail("the project does not build (missing parts)")
	return {"id": ctx.id, "revision": ctx.revision(), "snapshot": PredictionSnapshot.snapshot(b, ctx.id)}


static func _create_project(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var name := String(args.get("name", "")).strip_edges()
	var class_id := String(args.get("class_id", ""))
	ProjectLibrary.ensure_dir()
	var project: Project
	if class_id != "":
		if not DroneClass.is_available(class_id):
			return _fail("unknown class_id \"%s\". Known: %s" % [class_id, ", ".join(DroneClass.ids())])
		project = DroneClass.starting_project(class_id, name)
	else:
		project = ProjectLibrary.starting_project(name)
	var overrides: Variant = args.get("parts", {})
	if overrides is Dictionary:
		for category in overrides:
			var swapped := _edit_project(ctx, project, "swap", String(category), String(overrides[category]))
			if not swapped["ok"]:
				return _fail("parts.%s: %s" % [category, swapped["reason"]])
	var esc_fit := {}
	if args.has("arm_count"):
		var made := _fit_arm_count(ctx, project, args["arm_count"])
		if made.has("error"):
			return made
		esc_fit = made.get("esc_fit", {})
	elif class_id != "":
		# a custom class's own layout may carry more motors than the base class's ESC has channels
		ctx.catalog = null
		esc_fit = EscFit.fit_project(project, ctx.get_catalog(), ctx.parts_path)
		if bool(esc_fit.get("changed", false)):
			ctx.catalog = null
	# the arm count / ESC may have changed the draw: refit a heavy class's harness to it (HarnessFit)
	HarnessFit.fit_project(project, ctx.get_catalog(), true)
	var path := ProjectLibrary.path_for(project)
	if not ProjectContainer.make(project).write(path, ctx.parts_path):
		return _fail("could not write %s" % path)
	var made_project := {"id": path.get_file().get_basename(), "revision": OpCtx.revision_of(path), "path": path,
		"project": project.to_dict(), "results": OpCtx.results_for(project, ctx.get_catalog())}
	if bool(esc_fit.get("changed", false)):
		made_project["esc_fit"] = esc_fit
	return made_project


## Gives the project a frame with `count` arms: a custom copy of its fitted frame whose specs carry
## `arm_count` (the field MotorGeometry reads). Saved in the custom-parts file, like any frame a builder makes.
static func _fit_arm_count(ctx: OpCtx, project: Project, count: Variant) -> Dictionary:
	if not (count is float or count is int) or float(count) != floorf(float(count)) or int(count) < 1:
		return _fail("arm_count must be a whole number of at least 1 (an aircraft needs an arm)")
	var base := ctx.get_catalog().get_part(String(project.parts.get("frame", "")))
	if base.is_empty():
		return _fail("the project has no frame to take the arm count from")
	var record := base.duplicate(true)
	record["name"] = "%s, %d arms" % [base.get("name", "Frame"), int(count)]
	record["source"] = "%s with arm_count %d, made through the MCP server" % [base.get("name", "frame"), int(count)]
	var specs: Dictionary = record.get("specs", {})
	specs["arm_count"] = int(count)
	record["specs"] = specs
	var created := _store_part(ctx, "frame", record)
	if created.has("error"):
		return created
	var swapped := _edit_project(ctx, project, "swap", "frame", created["part_id"])
	if not swapped["ok"]:
		return _fail(swapped["reason"])
	# the motor count just changed: keep the ESC's channels covering it (EscFit)
	var fit := EscFit.fit_project(project, ctx.get_catalog(), ctx.parts_path)
	if bool(fit["changed"]):
		ctx.catalog = null
	return {"esc_fit": fit}


static func _rename_project(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var name := String(args.get("name", "")).strip_edges()
	if name == "":
		return _fail("A drone needs a name.")
	if ctx.project == null:
		return _fail("no project is open")
	ctx.project.name = name
	ctx.project.touch()
	return {}


static func _delete_project(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var p := ctx.path
	if p == "" or not FileAccess.file_exists(p):
		return _fail("no such project file")
	ProjectLibrary.delete(p)
	if FileAccess.file_exists(p):
		return _fail("could not move %s to the trash" % p)
	var trash_dir := "%s/%s" % [ctx.root, ProjectLibrary.TRASH_SUBDIR]
	var trashed := "%s/%s" % [trash_dir, p.get_file()]
	if not FileAccess.file_exists(trashed):
		var stem := p.get_file().get_basename()
		for file in DirAccess.get_files_at(ProjectSettings.globalize_path(trash_dir)):
			if file.begins_with(stem) and file.ends_with(".%s" % ProjectContainer.EXTENSION):
				trashed = "%s/%s" % [trash_dir, file]
	return {"id": ctx.id, "trash_path": ProjectSettings.globalize_path(trashed)}


# ---------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------

static func _dig(part: Dictionary, dotted: String) -> Variant:
	var cur: Variant = part
	for key in dotted.split("."):
		if cur is Dictionary and (cur as Dictionary).has(key):
			cur = cur[key]
		else:
			return null
	return cur


static func _matches(value: Variant, want: Variant) -> bool:
	if want is Dictionary:
		var spec: Dictionary = want
		if value == null:
			return false
		if spec.has("min") and not (float(value) >= float(spec["min"])):
			return false
		if spec.has("max") and not (float(value) <= float(spec["max"])):
			return false
		if spec.has("in") and not (spec["in"] as Array).has(value):
			return false
		if spec.has("contains") and str(value).to_lower().find(str(spec["contains"]).to_lower()) < 0:
			return false
		return true
	if value is float or value is int:
		return want is float or want is int and is_equal_approx(float(value), float(want))
	return value == want


static func _list_parts(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var cat := ctx.get_catalog()
	var category := String(args.get("category", ""))
	var query := String(args.get("query", "")).to_lower()
	var filters: Variant = args.get("filters", {})
	var limit := int(args.get("limit", 50))
	if category != "" and not cat.by_category.has(category):
		return _fail("unknown category \"%s\". Known: %s" % [category, ", ".join(PackedStringArray(cat.by_category.keys()))])
	var categories: Array = [category] if category != "" else cat.by_category.keys()
	var hits: Array = []
	for c in categories:
		for part in cat.list_category(c):
			var haystack := ("%s %s %s" % [part.get("part_id", ""), part.get("name", ""), part.get("manufacturer", "")]).to_lower()
			if query != "" and haystack.find(query) < 0:
				continue
			var ok := true
			if filters is Dictionary:
				for field in filters:
					if not _matches(_dig(part, String(field)), filters[field]):
						ok = false
						break
			if ok:
				hits.append({"part_id": part.get("part_id", ""), "name": part.get("name", ""),
					"category": part.get("category", c), "mass_g": part.get("mass_g", null),
					"custom": PartsCatalog.is_custom(String(part.get("part_id", ""))), "specs": part.get("specs", {})})
	var total := hits.size()
	if limit > 0 and hits.size() > limit:
		hits = hits.slice(0, limit)
	return {"parts": hits, "total": total, "returned": hits.size()}


static func _get_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var part := ctx.get_catalog().get_part(String(args.get("part_id", "")))
	if part.is_empty():
		return _fail("no part \"%s\" in the catalog" % args.get("part_id", ""))
	return {"part": part, "custom": PartsCatalog.is_custom(String(part.get("part_id", "")))}


## mode "swap" | "add" | "remove" on `session`, through PartEdit (the Design Space's edit path). An empty optional slot
## that is "swapped" into is an add (as before). -> PartEdit's result {ok, reason, ...}.
static func edit_session(session: DesignSession, cat: PartsCatalog, mode: String, slot: String, part_id: String) -> Dictionary:
	match mode:
		"remove":
			return PartEdit.remove(session, cat, slot)
		"add":
			return PartEdit.add(session, cat, ProjectSchema.base_category(slot), part_id)
	if slot != "frame" and not session.selection.has(slot) and ProjectSchema.OPTIONAL_CATEGORIES.has(slot):
		return PartEdit.add(session, cat, slot, part_id)
	if part_id == "" and slot != "frame":
		return PartEdit.remove(session, cat, slot)
	return PartEdit.swap(session, cat, slot, part_id)


## The edit on a bare Project (create_project's overrides): a fresh session, then the shared copy-back.
static func _edit_project(ctx: OpCtx, project: Project, mode: String, slot: String, part_id: String) -> Dictionary:
	var session := DesignSession.from_project(project)
	var done := edit_session(session, ctx.get_catalog(), mode, slot, part_id)
	if done.get("ok", false):
		OpCtx.sync_back(session, project, ctx.get_catalog())
	return done


static func _edit_op(ctx: OpCtx, mode: String, slot: String, part_id: String) -> Dictionary:
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	var done := edit_session(session, ctx.get_catalog(), mode, slot, part_id)
	if not done.get("ok", false):
		return _fail(String(done.get("reason", "refused")), {"_raw": done})
	var key := "swap" if mode == "swap" else "edit"
	var out := {key: {"slot": done["slot"], "part_id": done["part_id"], "replaced": done["replaced"],
		"warnings": done["warnings"], "fit_problems": done["fit_problems"]}, "_raw": done}
	if mode == "swap" and slot == "frame":
		# a frame with another motor count: keep the ESC's channels covering it (EscFit)
		var cat := ctx.get_catalog()
		var fit := EscFit.plan(String(session.selection.get("frame", "")), String(session.selection.get("esc", "")), cat, ctx.parts_path)
		if bool(fit["changed"]):
			ctx.catalog = null
			var esc_done := edit_session(session, ctx.get_catalog(), "swap", "esc", String(fit["esc_id"]))
			if esc_done.get("ok", false):
				out["esc_fit"] = fit
	return out


static func _swap_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _edit_op(ctx, "swap", String(args["category"]), String(args["part_id"]))


static func _add_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _edit_op(ctx, "add", String(args["category"]), String(args["part_id"]))


static func _remove_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _edit_op(ctx, "remove", String(args["slot"]), "")


static func _create_part(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var made := _store_part(ctx, String(args["category"]), (args["record"] as Dictionary).duplicate(true))
	if made.has("error"):
		return made
	return {"part_id": made["part_id"], "part": ctx.get_catalog().get_part(made["part_id"])}


## Saves a custom part through the category's own document (what the Lab's designers do). Refusals are the
## document's own and are returned in its words; only true impossibilities and missing fields refuse.
static func _store_part(ctx: OpCtx, category: String, record: Dictionary) -> Dictionary:
	if not CUSTOM_DOCS.has(category):
		return _fail("cannot create a \"%s\" part. Categories: %s" % [category, ", ".join(PackedStringArray(CUSTOM_DOCS.keys()))])
	var script_path := ""
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == CUSTOM_DOCS[category]:
			script_path = str(entry.get("path", ""))
	var script: Script = load(script_path)
	var doc: CustomParts = script.load_from(ctx.parts_path)
	record["category"] = category
	if String(record.get("source", "")).strip_edges() == "":
		record["source"] = "entered through the MCP server; not measured"
	record["part_id"] = doc._fresh_id(String(record.get("name", "")))
	var problems := doc.add(record)
	if not problems.is_empty():
		return _fail("not created: %s" % "; ".join(problems), {"details": problems})
	if not doc.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	ctx.catalog = null   # the parts file changed: the next get_catalog() reads it again
	return {"part_id": record["part_id"]}


static func _set_payload(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var spec: Dictionary = args["payload"]
	if not spec.is_empty():
		if String(spec.get("kind", "")) == "":
			return _fail("payload needs a `kind` (e.g. payload_custom)")
		if spec.has("mass_g") and not (spec["mass_g"] is float or spec["mass_g"] is int):
			return _fail("payload mass_g must be a number")
		if spec.has("mass_g") and (not is_finite(float(spec["mass_g"])) or float(spec["mass_g"]) < 0.0):
			return _fail("payload mass_g cannot be negative or not a number")
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	session.set_payload(spec)
	return {}


# ---------------------------------------------------------------------------
# Suggestions, checks
# ---------------------------------------------------------------------------

static func _suggest(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var session := DesignSession.from_project(ctx.project)
	var started := Time.get_ticks_msec()
	var result: Dictionary
	if String(args.get("suggestion", "")) != "":
		var one := Suggestions.item_for(session, ctx.get_catalog(), String(args["suggestion"]))
		if one.is_empty():
			return _fail("no such suggestion \"%s\" for this drone (ids look like swap:esc:<part_id> or add:battery:<part_id>)" % args["suggestion"])
		result = {"items": [one]}
	else:
		var opts := {}
		for key in ["slot", "category", "warning"]:
			if String(args.get(key, "")) != "":
				opts[key] = String(args[key])
		if args.has("limit"):
			opts["limit"] = int(args["limit"])
		result = Suggestions.suggest(session, ctx.get_catalog(), opts)
	return {"id": ctx.id, "revision": ctx.revision(), "suggestions": result, "elapsed_ms": Time.get_ticks_msec() - started}


static func _apply_suggestion(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["suggestion"])
	if id == "":
		return _fail("`suggestion` is required: an id from suggest (e.g. swap:esc:<part_id>)")
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	var item := Suggestions.item_for(session, ctx.get_catalog(), id)
	if item.is_empty():
		return _fail("no such suggestion \"%s\" for this drone" % id)
	var done := Suggestions.apply(session, ctx.get_catalog(), item)
	if not done["ok"]:
		return _fail(String(done["reason"]), {"_done": done})
	return {"_done": done, "applied": {"suggestion": id, "slot": done["slot"], "part_id": done["part_id"], "edits": item["edits"],
		"before": item["before"], "after": done["after"], "matches_preview": done["matches_preview"]}}


## A check on a COPY of the project (the file is never written): the build's numbers with the payload
## mass and/or the air (altitude, temperature) overridden, and optionally `hover_seconds` of a short
## closed-loop hover in the same DroneCore + FlightController the sim flies.
static func _run_check(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var project := Project.from_dict(ctx.project.to_dict())
	var applied := {}
	if args.has("payload_mass_g"):
		var mass := float(args["payload_mass_g"])
		if not is_finite(mass) or mass < 0.0:
			return _fail("payload_mass_g cannot be negative or not a number")
		var kind := String(project.payload.get("kind", "payload_custom"))
		var payload := project.payload.duplicate(true)
		payload["kind"] = kind
		payload["mass_g"] = mass
		project.payload = payload
		applied["payload_mass_g"] = mass
	if args.has("altitude_m") or args.has("temperature_c"):
		var air := project.air.duplicate(true)
		if args.has("altitude_m"):
			air["elevation_m"] = float(args["altitude_m"])
			applied["altitude_m"] = float(args["altitude_m"])
		if args.has("temperature_c"):
			air["temperature_c"] = float(args["temperature_c"])
			applied["temperature_c"] = float(args["temperature_c"])
		project.air = air
	var cat := ctx.get_catalog()
	var b := DesignSession.from_project(project).build(cat)
	var out := {"id": ctx.id, "revision": ctx.revision(), "applied": applied,
		"results": OpCtx.results_for(project, cat),
		"scope": "analytic build numbers + optional short hover sim; mission/route sims take a drone class, not a project, and are not run"}
	var seconds := float(args.get("hover_seconds", 0.0))
	if seconds > 0.0 and b != null:
		out["hover_sim"] = hover_sim(b, minf(seconds, HOVER_SIM_MAX_S))
	return out


## Centred-stick hover with a light altitude loop, like tests/test_arm_count_hold.gd's harness.
static func hover_sim(build: Build, seconds: float) -> Dictionary:
	var dt := 1.0 / 500.0
	var core := build.build_drone_core()
	var fc := FlightController.new()
	fc.rate_loop.adopt_tune(PidTunes.new().tune_for(build))
	fc.rate_loop.config = build.config
	fc.set_geometry(build.geometry)
	var start_y := 10.0
	core.rigid_body.position_m = Vector3(0, start_y, 0)
	var thr := build.hover_throttle_for(core.powertrain.battery)
	core.prime_motors(thr)
	var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": thr}
	var max_tilt := 0.0
	var min_y := start_y
	var nan := false
	for i in int(seconds / dt):
		rc["throttle"] = clampf(thr + 0.05 * (start_y - core.rigid_body.position_m.y) - 0.1 * core.rigid_body.velocity_mps.y, 0.0, 1.0)
		var cmds := fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, dt, core.vbat)
		core.step(cmds, dt)
		var up := core.rigid_body.orientation * Vector3.UP
		max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
		min_y = minf(min_y, core.rigid_body.position_m.y)
		if not core.rigid_body.position_m.is_finite() or not is_finite(up.y):
			nan = true
			break
	return {"seconds": seconds, "max_tilt_deg": max_tilt, "altitude_change_m": core.rigid_body.position_m.y - start_y,
		"lowest_m": min_y - start_y, "diverged": nan}
