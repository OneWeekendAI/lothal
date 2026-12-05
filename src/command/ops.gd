class_name Ops
extends RefCounted
## THE command layer: one registry of named operations. The UI handlers and the MCP server both change
## things ONLY by calling Ops.run, so a click and a tool call take the same code path and give the same bytes.
## (tests/test_mcp_coverage.gd scans src/ and fails if a UI file calls a banned mutator directly;
## tests/test_mcp_parity.gd runs every registered op through the UI path and the MCP path and compares.)
##
## ADDING AN OPERATION (an area agent's whole job):
##   1. Write a static `func(ctx: OpCtx, args: Dictionary) -> Dictionary` in a src/command/ops_<area>.gd file. Return the
##      result data, or {"error": "reason"} (optionally "details": []) to refuse. Keys starting with "_" are
##      in-process only (a UI handler may want the raw verdict); the MCP layer strips them.
##   2. Register it in that file's `static func register()`:
##        Ops.register({
##          "name": "swap_part", "area": "project", "description": "...",
##          "kind": "project",          # project: mutates the open project (MCP needs `revision`, writes it back atomically)
##                                      # store: mutates a library/file store, read: pure, export: writes a file at an agent-given path
##          "target": "project",        # none | project (container opened, ctx.project set) | file (ctx.path only). Default by kind.
##          "syncs": true,              # kind project: copy the DesignSession back into the project after (OpCtx.sync_back)
##          "args": {"category": {"type": "string", "required": true, "description": "..."}},   # string|number|integer|boolean|object|array, enum?, default?
##          "apply": OpsX._swap_part,
##          "parity": {"fixture": "quad", "args": {...}},   # example call for the generated parity test
##        })
##   3. Add `OpsX.register()` to Ops._load_all() below, call Ops.run from the UI handler, add the old direct call to the
##      banned list in tests/test_mcp_coverage.gd. The MCP tools list_operations / describe_operation / run_operation pick it up.
##
## Reads that are too big to be ops (room figures, sheets, curves) register as readers: Ops.register_reader(family, key, ...)
## with family "room" | "sheet" | "curves"; MCP get_room_results / get_sheet / get_curves call Ops.read.

const KINDS := ["project", "store", "read", "export"]
const TARGETS := ["none", "project", "file"]
const TYPES := ["string", "number", "integer", "boolean", "object", "array"]
const READER_FAMILIES := ["room", "sheet", "curves"]

static var _defs: Dictionary = {}
static var _readers: Dictionary = {}
static var _loaded := false


## Every area's register() is called from here, once.
static func _load_all() -> void:
	if _loaded:
		return
	_loaded = true
	OpsProject.register()
	OpsLife.register()
	OpsDesign.register()
	OpsFrame.register()
	OpsParts.register()
	OpsCustom.register()
	OpsClasses.register()
	OpsField.register()
	OpsExport.register()
	OpsReads.register()


static func register(def: Dictionary) -> void:
	var name := String(def.get("name", ""))
	assert(name != "" and not _defs.has(name), "op name missing or duplicate: %s" % name)
	assert(KINDS.has(String(def.get("kind", ""))), "op %s: bad kind" % name)
	assert(def.get("apply") is Callable, "op %s: apply must be a Callable" % name)
	var d := def.duplicate()
	if not d.has("target"):
		d["target"] = "project" if d["kind"] == "project" else "none"
	assert(TARGETS.has(String(d["target"])), "op %s: bad target" % name)
	d["area"] = String(d.get("area", "misc"))
	d["syncs"] = bool(d.get("syncs", false))
	d["history"] = String(d.get("history", ""))   # "keep": a project op that leaves McpCore's cached undo session valid
	d["args"] = d.get("args", {})
	d["description"] = String(d.get("description", ""))
	_defs[name] = d


static func names() -> Array:
	_load_all()
	var out := _defs.keys()
	out.sort()
	return out


static func get_def(name: String) -> Dictionary:
	_load_all()
	return _defs.get(name, {})


## What an agent sees: everything but the Callable. `area` filters ("" = all).
static func describe(name: String) -> Dictionary:
	var d := get_def(name)
	if d.is_empty():
		return {}
	var envelope: Array = []
	if d["target"] != "none":
		envelope.append("project")
	if d["kind"] == "project":
		envelope.append("revision")
	return {"name": name, "area": d["area"], "kind": d["kind"], "target": d["target"], "description": d["description"],
		"args": d["args"], "envelope": envelope}


static func list(area: String = "") -> Array:
	var out: Array = []
	for n in names():
		var d: Dictionary = _defs[n]
		if area == "" or d["area"] == area:
			out.append({"name": n, "area": d["area"], "kind": d["kind"], "description": d["description"]})
	return out


## Args checked against the op's schema: unknown / missing / wrongly typed -> "" is fine, else the reason.
static func validate(def: Dictionary, args: Dictionary) -> String:
	var schema: Dictionary = def["args"]
	for key in args:
		if not schema.has(key):
			return "unknown argument \"%s\" for %s (known: %s)" % [key, def["name"], ", ".join(PackedStringArray(schema.keys()))]
	for key in schema:
		var spec: Dictionary = schema[key]
		if not args.has(key):
			if bool(spec.get("required", false)):
				return "argument \"%s\" is required for %s" % [key, def["name"]]
			continue
		var v: Variant = args[key]
		var ok := true
		match String(spec.get("type", "string")):
			"string": ok = v is String or v is StringName
			"number": ok = (v is float or v is int) and is_finite(float(v))
			"integer": ok = (v is int) or (v is float and is_finite(v) and v == floorf(v))
			"boolean": ok = v is bool
			"object": ok = v is Dictionary
			"array": ok = v is Array
		if not ok:
			return "argument \"%s\" must be a %s" % [key, spec.get("type", "string")]
		if spec.has("enum") and not (spec["enum"] as Array).has(v):
			return "argument \"%s\" must be one of %s" % [key, str(spec["enum"])]
	return ""


## An op may name aliases ({"drone_class": "class_id"}): the second spelling of an argument, accepted everywhere and
## renamed to the canonical one before validation. Giving both with different values is an error, not a guess.
## -> {args} (a renamed copy) or {error}.
static func normalise_aliases(def: Dictionary, args: Dictionary) -> Dictionary:
	var aliases: Dictionary = def.get("aliases", {})
	if aliases.is_empty():
		return {"args": args}
	var out := args.duplicate()
	for alias in aliases:
		if not out.has(alias):
			continue
		var canonical := String(aliases[alias])
		if out.has(canonical) and out[canonical] != out[alias]:
			return {"error": "\"%s\" and \"%s\" are the same argument (canonical: %s) but were given different values" % [alias, canonical, canonical]}
		out[canonical] = out[alias]
		out.erase(alias)
	return {"args": out}


## Runs one operation: validate, apply, and (for a project op that `syncs`, when a project is held) copy the session
## back into the project. -> {ok: true, ...data} or {ok: false, error, details?}. No file is written here.
static func run(name: String, ctx: OpCtx, args: Dictionary = {}) -> Dictionary:
	var d := get_def(name)
	if d.is_empty():
		return {"ok": false, "error": "unknown operation \"%s\" (use list_operations)" % name}
	var renamed := normalise_aliases(d, args)
	if renamed.has("error"):
		return {"ok": false, "error": renamed["error"]}
	args = renamed["args"]
	var problem := validate(d, args)
	if problem != "":
		return {"ok": false, "error": problem}
	DroneClass.use_file(ctx.parts_path)   # custom classes live in the parts file; every op sees the file it was given
	var out: Dictionary = (d["apply"] as Callable).call(ctx, args)
	if d["kind"] == "store":
		DroneClass.use_file(ctx.parts_path)   # a store op may have changed the file (a class restored from the trash)
	if out.has("error"):
		out["ok"] = false
		return out
	if d["syncs"] and ctx.project != null and ctx.session != null:
		OpCtx.sync_back(ctx.session, ctx.project, ctx.get_catalog())
	out["ok"] = true
	return out


## Runs an op on a file opened by OpCtx.for_file, then writes the container back atomically when it is a project op
## (this is what the UI's file-level handlers and McpCore both call; the revision check is the caller's).
static func run_on_file(name: String, ctx: OpCtx, args: Dictionary = {}) -> Dictionary:
	var d := get_def(name)
	if not d.is_empty() and d["target"] == "project" and ctx.container == null:
		return {"ok": false, "error": "%s will not open" % ctx.path}
	var out := run(name, ctx, args)
	if out["ok"] and d["kind"] == "project" and d["target"] == "project":
		if not ctx.container.write("", ctx.parts_path):
			return {"ok": false, "error": "changed by app, re-read: the file changed while it was being written, nothing was replaced. Call open_project and redo the change.", "stale": true}
	return out


# ---------------------------------------------------------------------------
# Readers: room figures, sheets, curves (A8 fills these in)
# ---------------------------------------------------------------------------

## family "room" | "sheet" | "curves"; `read` is a static func(ctx, args) -> Dictionary (or {"error"}).
static func register_reader(family: String, key: String, description: String, reader: Callable) -> void:
	assert(READER_FAMILIES.has(family), "bad reader family %s" % family)
	if not _readers.has(family):
		_readers[family] = {}
	_readers[family][key] = {"description": description, "read": reader}


static func unregister_reader(family: String, key: String) -> void:
	if _readers.has(family):
		(_readers[family] as Dictionary).erase(key)


static func reader_keys(family: String) -> Array:
	_load_all()
	return (_readers.get(family, {}) as Dictionary).keys()


static func read(family: String, key: String, ctx: OpCtx, args: Dictionary = {}) -> Dictionary:
	_load_all()
	var table: Dictionary = _readers.get(family, {})
	if not table.has(key):
		var noun: String = {"room": "room", "sheet": "sheet kind", "curves": "curve kind"}[family]
		return {"ok": false, "error": "unknown %s \"%s\" (known: %s)" % [noun, key, ", ".join(PackedStringArray(table.keys()))]}
	DroneClass.use_file(ctx.parts_path)   # as run() does: a reader builds the project, and its custom class lives in this file
	var out: Dictionary = (table[key]["read"] as Callable).call(ctx, args)
	out["ok"] = not out.has("error")
	return out
