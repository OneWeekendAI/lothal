class_name McpCore
extends RefCounted
## The logic behind Lothal's MCP server (mcp/lothal-mcp.mjs -> tools/mcp_bridge.gd -> here).
##
## This is an ENVELOPE around the command layer (src/command/ops.gd): every tool is an operation in the Ops
## registry, the same one the UI handlers call. McpCore only resolves the project, checks the revision, opens
## the container, hands the op an OpCtx, writes the container back atomically and shapes the reply. Nothing
## here re-derives physics or re-implements an edit.
##
## handle({id?, tool, args}) -> {id?, ok: true, result} or {id?, ok: false, error}.
##
## TOOLS. The 16 original tools (list_projects ... run_check) are aliases: tool name == op name, `project` and
## `revision` ride in `args` beside the op's own arguments. The generic ones are
##   list_operations {area?}            every registered op (name, area, kind, description)
##   describe_operation {name}          one op's argument schema and envelope (project / revision needed?)
##   run_operation {name, args?, project?, revision?}   run ANY op
##   get_room_results {project, room, args?} / get_sheet {project, kind, args?} / get_curves {project, kind, args?}
##                                       readers registered with Ops.register_reader (A8 fills them in)
##
## CONCURRENCY. The app and an agent edit the same file. Every project response carries `revision`, the
## SHA-256 of the file's bytes (the very hash ProjectContainer keeps as its disk fingerprint and
## `changed_on_disk` compares). A mutating op (kind "project") requires it; if the file no longer hashes to it the
## write is refused with "changed by app, re-read ..." and nothing is touched. Writes go through
## ProjectContainer.write, which is atomic (temp file beside, then rename) and itself refuses to replace a
## file that changed after it was opened. The app then sees the new bytes through its normal
## `changed_on_disk` -> reload path (design_app.gd `_take_disk_version`).
##
## POLICY (no limits): a part choice is never refused for fit. PartSwap.judge refuses only an unknown id,
## a part of the wrong category, or an empty required slot; the ops mirror that and return its reason.

const STALE_PREFIX := "changed by app, re-read"
const NEEDS_REVISION := "revision required: pass the `revision` from open_project / get_results / the last write"

const CUSTOM_DOCS := OpsProject.CUSTOM_DOCS
const HOVER_SIM_MAX_S := OpsProject.HOVER_SIM_MAX_S

## The original 15+1 tools: each is the op of the same name.
const ALIAS_TOOLS := ["list_projects", "open_project", "create_project", "rename_project", "delete_project",
	"list_parts", "get_part", "swap_part", "add_part", "remove_part", "create_part", "set_payload", "suggest",
	"apply_suggestion", "get_results", "run_check", "predict_snapshot"]

## Where `.lothal` files live (ProjectLibrary.root while this core handles a call).
var root: String
## The custom-parts file (the app's own `user://custom_parts.json` by default).
var parts_path: String
## The saved PID tunes file (the app's own by default; tests point it at a scratch file).
var tunes_path: String = PidTunes.SAVE_PATH
## The Lab's global assembly-tweaks file.
var tweaks_path: String = AssemblyTweaks.SAVE_PATH
## The drawn-frame library folder (the app's own by default).
var frames_dir: String = FrameLibrary.DIRECTORY
## The pack charge file and the drawn-blade folder (the app's own by default).
var charge_path: String = PackCharge.SAVE_PATH
var blades_dir: String = BladeLibrary.DIRECTORY
## The Field room's courses file (its sites and conditions files pair with it), the worlds folder and the flight logs folder.
var field_path: String = CourseLibrary.SAVE_PATH
var worlds_dir: String = WorldLibrary.DEFAULT_DIR
var logs_dir: String = FlightLogLibrary.LOG_DIR

var _catalog: PartsCatalog
## Undo history across calls: path -> {revision, session}. The session each project edit used, valid only while the
## file still hashes to the revision this core wrote (see OpsLife's header). Capped; the oldest goes first.
var _sessions: Dictionary = {}
const SESSIONS_KEPT := 8
var _catalog_key := "unset"


func _init(p_root: String = ProjectLibrary.DIR, p_parts_path: String = CustomParts.SAVE_PATH) -> void:
	root = p_root
	parts_path = p_parts_path


# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

func handle(request: Dictionary) -> Dictionary:
	var out := {}
	if request.has("id"):
		out["id"] = request["id"]
	var tool_name := String(request.get("tool", ""))
	var args: Variant = request.get("args", {})
	if not (args is Dictionary):
		args = {}
	ProjectLibrary.root = root
	var reply: Dictionary
	match tool_name:
		"list_operations":
			reply = {"operations": Ops.list(String(args.get("area", ""))),
				"readers": {"room": Ops.reader_keys("room"), "sheet": Ops.reader_keys("sheet"), "curves": Ops.reader_keys("curves")}}
		"describe_operation":
			var d := Ops.describe(String(args.get("name", "")))
			reply = d if not d.is_empty() else _fail("unknown operation \"%s\" (use list_operations)" % args.get("name", ""))
		"run_operation":
			var inner: Variant = args.get("args", {})
			reply = _run_op(String(args.get("name", "")), inner if inner is Dictionary else {}, args)
		"get_room_results": reply = _read("room", String(args.get("room", "")), args)
		"get_sheet": reply = _read("sheet", String(args.get("kind", "")), args)
		"get_curves": reply = _read("curves", String(args.get("kind", "")), args)
		_:
			if ALIAS_TOOLS.has(tool_name):
				var op_args: Dictionary = args.duplicate()
				op_args.erase("project")
				op_args.erase("revision")
				if tool_name == "remove_part" and op_args.has("category") and not op_args.has("slot"):
					op_args["slot"] = op_args["category"]
					op_args.erase("category")
				reply = _run_op(tool_name, op_args, args)
			else:
				reply = _fail("unknown tool \"%s\"" % tool_name)
	if reply.has("error"):
		out["ok"] = false
		out["error"] = reply["error"]
		for key in ["revision", "details"]:
			if reply.has(key):
				out[key] = reply[key]
	else:
		out["ok"] = true
		out["result"] = _clean(_public(reply))
	return out


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


## An op's reply without its in-process keys ("ok", and anything starting with "_").
static func _public(reply: Dictionary) -> Dictionary:
	var out := {}
	for key in reply:
		if String(key) != "ok" and not String(key).begins_with("_"):
			out[key] = reply[key]
	return out


## JSON-safe copy: non-finite floats become null, StringNames strings, vectors arrays.
static func _clean(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			return value if is_finite(value) else null
		TYPE_STRING_NAME:
			return String(value)
		TYPE_DICTIONARY:
			var d := {}
			for k in value:
				d[String(k) if not (k is String) else k] = _clean(value[k])
			return d
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, \
		TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var a := []
			for v in value:
				a.append(_clean(v))
			return a
		TYPE_VECTOR2:
			return [_clean(value.x), _clean(value.y)]
		TYPE_VECTOR3:
			return [_clean(value.x), _clean(value.y), _clean(value.z)]
		TYPE_NIL, TYPE_OBJECT:
			if value == null:
				return null
			return str(value)
	return value


# ---------------------------------------------------------------------------
# Running an op
# ---------------------------------------------------------------------------

## `envelope` carries `project` and `revision`. -> the op's reply (with id/revision/project/results appended for a
## project op that wrote), or {"error"}.
func _run_op(op_name: String, op_args: Dictionary, envelope: Dictionary) -> Dictionary:
	var def := Ops.get_def(op_name)
	if def.is_empty():
		return _fail("unknown operation \"%s\" (use list_operations)" % op_name)
	var ctx: OpCtx
	if def["target"] == "none":
		ctx = OpCtx.for_file("", root, parts_path, catalog(), false)
	else:
		var found := _resolve(envelope)
		if found.has("error"):
			return found
		if def["kind"] == "project":
			var stale := _check_revision(found["path"], envelope)
			if not stale.is_empty():
				return stale
		ctx = OpCtx.for_file(found["path"], root, parts_path, catalog(), def["target"] == "project")
		ctx.id = found["id"]
		if def["kind"] == "project" and def["target"] == "project":
			_attach_history(ctx)
	ctx.tunes_path = tunes_path
	ctx.tweaks_path = tweaks_path
	ctx.frames_dir = frames_dir
	ctx.charge_path = charge_path
	ctx.blades_dir = blades_dir
	ctx.field_path = field_path
	ctx.worlds_dir = worlds_dir
	ctx.logs_dir = logs_dir
	var reply := Ops.run_on_file(op_name, ctx, op_args)
	if reply["ok"] and def["kind"] == "project" and def["target"] == "project":
		_keep_history(ctx, def)
	elif reply["ok"] and def["target"] == "file":
		_sessions.erase(ctx.path)   # e.g. the file was moved to the trash
	if not reply["ok"]:
		var err := _fail(String(reply["error"]), {"details": reply["details"]} if reply.has("details") else {})
		if reply.has("stale"):
			err["revision"] = ctx.revision()
		return err
	if def["kind"] == "project" and def["target"] == "project":
		reply["id"] = ctx.id
		reply["revision"] = ctx.revision()
		reply["project"] = OpCtx.summary(ctx.project)
		reply["results"] = results_for(ctx.project)
	return reply


## The session kept for this file, if the file is still exactly as this core left it; else a fresh one is built later
## by the op (OpCtx.session_of) and `history_lost` says why an undo has nothing.
func _attach_history(ctx: OpCtx) -> void:
	var kept: Variant = _sessions.get(ctx.path, null)
	if kept is Dictionary and String(kept["revision"]) == ctx.revision():
		ctx.session = kept["session"]
	else:
		_sessions.erase(ctx.path)
		ctx.history_lost = true


## After a successful project op: keep its session under the file's NEW revision when the session is still the truth
## about the file (an op that syncs it, or one flagged history "keep"); otherwise forget it.
func _keep_history(ctx: OpCtx, def: Dictionary) -> void:
	if ctx.session == null or not (def["syncs"] or def["history"] == "keep"):
		_sessions.erase(ctx.path)
		return
	_sessions[ctx.path] = {"revision": ctx.revision(), "session": ctx.session}
	while _sessions.size() > SESSIONS_KEPT:
		_sessions.erase(_sessions.keys()[0])


## get_room_results / get_sheet / get_curves: a reader registered in Ops, run on the opened project.
func _read(family: String, key: String, envelope: Dictionary) -> Dictionary:
	var found := _resolve(envelope)
	if found.has("error"):
		return found
	var ctx := OpCtx.for_file(found["path"], root, parts_path, catalog())
	if ctx.container == null:
		return _fail("%s will not open" % found["path"])
	var inner: Variant = envelope.get("args", {})
	var reply := Ops.read(family, key, ctx, inner if inner is Dictionary else {})
	if not reply["ok"]:
		return _fail(String(reply["error"]))
	reply["id"] = ctx.id
	reply["revision"] = ctx.revision()
	return reply


# ---------------------------------------------------------------------------
# Shared pieces
# ---------------------------------------------------------------------------

## The catalog the app builds with (PartsCatalog.load_with_custom on the custom-parts file), reloaded
## whenever that file's bytes change, so a part created here or in the app is seen on the next call.
func catalog() -> PartsCatalog:
	var key := FileAccess.get_sha256(parts_path) if FileAccess.file_exists(parts_path) else ""
	if _catalog == null or key != _catalog_key:
		_catalog = PartsCatalog.load_with_custom(parts_path)
		_catalog_key = key
	return _catalog


func _path_of(id: String) -> String:
	return "%s/%s.%s" % [root, id, ProjectContainer.EXTENSION]


static func revision_of(path: String) -> String:
	return OpCtx.revision_of(path)


## A project's file path from `project` (file id, or its exact name when that is unambiguous).
func _resolve(args: Dictionary) -> Dictionary:
	var ref := String(args.get("project", "")).strip_edges()
	if ref == "":
		return _fail("`project` is required (an id from list_projects, or the exact name)")
	if FileAccess.file_exists(_path_of(ref)):
		return {"path": _path_of(ref), "id": ref}
	var hits: Array = []
	ProjectLibrary.ensure_dir()
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(root)):
		if file.ends_with(".%s" % ProjectContainer.EXTENSION):
			var path := "%s/%s" % [root, file]
			if ProjectContainer.read_name(path) == ref:
				hits.append({"path": path, "id": file.get_basename()})
	if hits.size() == 1:
		return hits[0]
	if hits.is_empty():
		return _fail("no project \"%s\" (use list_projects)" % ref)
	return _fail("%d projects are named \"%s\"; use the id from list_projects" % [hits.size(), ref])


## For mutating ops: the file must still hash to the revision the caller read.
func _check_revision(path: String, args: Dictionary) -> Dictionary:
	var given := String(args.get("revision", ""))
	if given == "":
		return _fail(NEEDS_REVISION)
	var current := revision_of(path)
	if current != given:
		return _fail("%s: the file is now at revision %s, you held %s. Call open_project and redo the change on the current file." % [
			STALE_PREFIX, current, given], {"revision": current})
	return {}


static func warning_view(w: BuildWarning) -> Dictionary:
	return OpCtx.warning_view(w)


func results_for(project: Project) -> Dictionary:
	return OpCtx.results_for(project, catalog())


static func hover_sim(build: Build, seconds: float) -> Dictionary:
	return OpsProject.hover_sim(build, seconds)
