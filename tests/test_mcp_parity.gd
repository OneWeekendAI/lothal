class_name TestMcpParity
extends RefCounted
## PARITY of the command layer: for EVERY registered operation (Ops.names()) one TestResult, named after the op.
##
## One op, two paths, two scratch dirs built from the same fixture, the clock frozen (Project.frozen_now_iso):
##   path A = what the UI handlers do: a live DesignSession + OpCtx.for_session, Ops.run (which copies the session
##            back with OpCtx.sync_back), then the container write; file-level ops use Ops.run_on_file;
##   path B = McpCore.handle({tool: "run_operation", ...}), JSON round trip, as an agent calls it.
## Compared: the op's reply (JSON, sorted keys, dir and new project id normalised) and the bytes of every
## project file's members + the custom-parts file. (Whole-file bytes would differ by the zip's own mtime stamps.)
## An op with no `parity` entry, or whose example call does not succeed, FAILS its own result: a parity run over a
## refusal would be green and say nothing.
##
## PROOF THESE CAN FAIL: MCP_FULL_TRACKER.md, "Mutation proofs".

const SCRATCH := "user://test_mcp_parity"
const FROZEN := "2026-01-01T00:00:00Z"
const FIXTURE_ID := "parity_fixture"


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	var saved_clock := Project.frozen_now_iso
	Project.frozen_now_iso = FROZEN
	var names := Ops.names()
	for op_name in names:
		var problem: Variant = _one(String(op_name), {})
		# A script error inside _one returns null, which must read as a FAILURE, never as "no difference".
		r.append(TestResult.new("parity: %s (UI path == MCP path)" % op_name, problem is String and problem == "", str(problem)))
	# The comparator itself must be able to see a difference: the same op with a different argument on the MCP side.
	var seen: Variant = _one("rename_project", {"name": "A different name"})
	r.append(TestResult.new("parity comparator: a differing MCP call is reported as a mismatch", seen is String and seen != "", "no mismatch was reported"))
	r.append(TestResult.new("parity: one result per registered op (%d)" % names.size(), r.size() - 1 == names.size() and names.size() >= 16, "%d results for %d ops" % [r.size() - 1, names.size()]))
	_rm(ProjectSettings.globalize_path(SCRATCH))
	Project.frozen_now_iso = saved_clock
	ProjectLibrary.root = saved_root
	return r


## "" when the two paths agree, else what differed. `b_args` replaces the example args on the MCP side (the comparator check).
static func _one(op_name: String, b_args: Dictionary) -> Variant:
	var def := Ops.get_def(op_name)
	if def.is_empty() or not (def.get("parity", null) is Dictionary) or (def["parity"] as Dictionary).is_empty():
		return "op %s has no `parity` entry (fixture + example args)" % op_name
	var parity: Dictionary = def["parity"]
	var a := _world("a", String(parity["fixture"]))
	var b := _world("b", String(parity["fixture"]))
	var args_a: Dictionary = _resolve(parity["args"], a)
	var args_b: Dictionary = b_args if not b_args.is_empty() else _resolve(parity["args"], b)

	# --- path A: the UI ---
	ProjectLibrary.root = a["builds"]
	var pre: Array = parity.get("pre", [])
	var reply_a := _ui_path(def, a, args_a, pre)
	if not reply_a.get("ok", false):
		return "path A (UI) refused its own example: %s" % reply_a.get("error", "?")

	# --- path B: MCP ---
	var core := McpCore.new(b["builds"], b["parts"])
	core.tunes_path = b["dir"] + "/tunes.json"
	# The steps that give the op something to act on (an undo needs a swap before it) run first through the same core,
	# one call each, as an agent would: this is also what proves the server keeps undo history between calls.
	for step in pre:
		var step_def := Ops.get_def(String(step["op"]))
		var step_reply: Dictionary = core.handle({"id": 0, "tool": "run_operation", "args": {"name": step["op"], "args": _resolve(step["args"], b),
			"project": FIXTURE_ID, "revision": OpCtx.revision_of(b["fixture_path"])}})
		if not step_reply["ok"] or step_def.is_empty():
			return "path B (MCP) refused its setup step %s: %s" % [step["op"], step_reply.get("error", "?")]
	var request := {"name": op_name, "args": args_b}
	if def["target"] != "none":
		request["project"] = FIXTURE_ID
	if def["kind"] == "project":
		request["revision"] = OpCtx.revision_of(b["fixture_path"])
	var reply_b: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "run_operation", "args": request})))
	if not reply_b["ok"]:
		return "path B (MCP) refused: %s" % reply_b.get("error", "?")

	# --- compare the reply ---
	var public_a: Dictionary = JSON.parse_string(JSON.stringify(McpCore._clean(McpCore._public(reply_a))))
	var public_b: Dictionary = (reply_b["result"] as Dictionary).duplicate(true)
	if def["kind"] == "project" and def["target"] == "project":
		for key in ["id", "revision", "project", "results"]:   # the envelope's additions, derived from the file
			public_b.erase(key)
		var rev_b := String(reply_b["result"]["revision"])
		if rev_b != OpCtx.revision_of(_only_project_file(b)):
			return "MCP reply's revision is not the file's SHA-256"
	var sa := _normal(public_a, a, "")
	var sb := _normal(public_b, b, "")
	if sa != sb:
		return "replies differ:\nUI  %s\nMCP %s" % [sa.left(400), sb.left(400)]

	# --- compare the files ---
	var fa := _files(a)
	var fb := _files(b)
	if fa.keys() != fb.keys():
		return "different files written: UI %s vs MCP %s" % [str(fa.keys()), str(fb.keys())]
	for key in fa:
		if fa[key] != fb[key]:
			return "file %s differs between the UI path and the MCP path" % key
	return ""


# ---------------------------------------------------------------------------
# Path A
# ---------------------------------------------------------------------------

static func _ui_path(def: Dictionary, w: Dictionary, args: Dictionary, pre: Array = []) -> Dictionary:
	var op_name: String = def["name"]
	var catalog := PartsCatalog.load_with_custom(w["parts"])
	match String(def["target"]):
		"none":
			return Ops.run(op_name, OpCtx.for_file("", w["builds"], w["parts"], catalog, false), args)
		"file":
			return Ops.run_on_file(op_name, OpCtx.for_file(w["fixture_path"], w["builds"], w["parts"], catalog, false), args)
	# A project: the UI holds a live session over the project; Ops.run copies it back; the container is written.
	var ctx := OpCtx.for_file(w["fixture_path"], w["builds"], w["parts"], catalog)
	ctx.tunes_path = w["dir"] + "/tunes.json"
	ctx.session = DesignSession.from_project(ctx.project)
	for step in pre:
		var done: Dictionary = Ops.run(String(step["op"]), ctx, _resolve(step["args"], w))
		if not done["ok"]:
			return {"ok": false, "error": "setup step %s refused: %s" % [step["op"], done.get("error", "?")]}
	var out := Ops.run(op_name, ctx, args)
	if out["ok"] and def["kind"] == "project":
		ctx.container.write("", w["parts"])
	return out


# ---------------------------------------------------------------------------
# Worlds, fixtures, placeholders
# ---------------------------------------------------------------------------

## A scratch dir with the fixture project saved in it.
static func _world(tag: String, fixture: String) -> Dictionary:
	var dir := ProjectSettings.globalize_path("%s/%s" % [SCRATCH, tag])
	_rm(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/builds")
	var w := {"dir": dir, "builds": dir + "/builds", "parts": dir + "/parts.json", "fixture_path": ""}
	if fixture == "quad" or fixture == "heavy_loaded" or fixture == "trashed" or fixture == "versioned":
		ProjectLibrary.root = w["builds"]
		var project := ProjectLibrary.starting_project("Parity quad") if fixture == "quad" else DroneClass.starting_project("heavy_lift_x8", "Parity heavy")
		project.project_id = FIXTURE_ID
		if fixture == "heavy_loaded":   # an overloaded heavy-lift, so there is something to suggest
			project.payload = {"kind": "payload_custom", "mass_g": 22000.0}
		if fixture == "versioned":
			project.add_version("fixture version")
		var path := ProjectLibrary.path_for(project)
		assert(ProjectContainer.make(project).write(path, w["parts"]))
		w["fixture_path"] = path
		if fixture == "trashed":   # the project is in the trash folder, with its sidecar
			ProjectLibrary.delete(path)
	return w


static func _only_project_file(w: Dictionary) -> String:
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal"):
			return "%s/%s" % [w["builds"], f]
	return ""


## "$NAME" strings in the example args are filled from the world's own catalog / fixture.
static func _resolve(value: Variant, w: Dictionary) -> Variant:
	if value is Dictionary:
		var d := {}
		for k in value:
			d[k] = _resolve(value[k], w)
		return d
	if value is String and (value as String).begins_with("$OUT"):   # a file the op exports, inside this world
		return (value as String).replace("$OUT", "%s/out" % w["builds"])
	if value is String and (value as String).begins_with("$"):
		var catalog := PartsCatalog.load_with_custom(w["parts"])
		match String(value):
			"$ALT_MOTOR":
				for p in catalog.list_category("motor"):
					if String(p["part_id"]) != ReferenceBuild.MOTOR_ID:
						return String(p["part_id"])
			"$MOTOR_RECORD":
				var template: Dictionary = catalog.get_part(String(catalog.list_category("motor")[0]["part_id"])).duplicate(true)
				template.erase("part_id")
				template["name"] = "Parity motor"
				return template
			"$ALT_FRAME":
				for p in catalog.list_category("frame"):
					if String(p["part_id"]) != ReferenceBuild.FRAME_ID:
						return String(p["part_id"])
			"$PRINTED_PART":
				var build := DesignSession.from_project(ProjectContainer.open(w["fixture_path"]).project).build(catalog)
				return String(PrintedParts.for_build(build)[0]["id"])
			"$VERSION_ID":
				return String(ProjectContainer.open(w["fixture_path"]).project.versions[0]["version_id"])
			"$FIRST_SUGGESTION":
				var session := DesignSession.from_project(ProjectContainer.open(w["fixture_path"]).project)
				return String(Suggestions.suggest(session, catalog, {})["items"][0]["id"])
		return value
	return value


# ---------------------------------------------------------------------------
# Comparison helpers
# ---------------------------------------------------------------------------

## JSON text with the two scratch dirs and the fresh project id unified.
static func _normal(value: Variant, w: Dictionary, _unused: String) -> String:
	var text := _same_ids(JSON.stringify(_drop_clock(value), "", true))
	text = text.replace(w["dir"], "<DIR>")
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal") and f.get_basename() != FIXTURE_ID:
			text = text.replace(f.get_basename(), "<ID>")
	return text


## Version ids are random by design (ProjectSchema.new_id): two worlds saving "the same" version differ only there.
static func _same_ids(text: String) -> String:
	return RegEx.create_from_string("\"version_id\":\\s*\"[^\"]*\"").sub(text, "\"version_id\":\"<VID>\"", true)


## Fields that are wall-clock by nature.
static func _drop_clock(value: Variant) -> Variant:
	if value is Dictionary:
		var d := {}
		for k in value:
			if String(k) in ["elapsed_ms", "updated_unix", "revision", "deleted_at"]:
				continue
			d[k] = _drop_clock(value[k])
		return d
	if value is Array:
		return (value as Array).map(func(v): return _drop_clock(v))
	return value


## Every .lothal under the world (builds and trash), as {relative name: {member: text}}, plus the custom-parts file.
static func _files(w: Dictionary) -> Dictionary:
	var out := {}
	for sub in ["", "/trash"]:
		var dir: String = String(w["builds"]) + String(sub)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".lothal"):
				var name: String = (String(sub) + "/" + f).replace(_new_id(w), "<ID>")
				out[name] = _members("%s/%s" % [dir, f], _new_id(w))
	for f in DirAccess.get_files_at(String(w["builds"]) + "/out"):   # what an export op wrote at an agent-given path
		out["out/" + f] = FileAccess.get_file_as_string("%s/out/%s" % [w["builds"], f])
	if FileAccess.file_exists(w["dir"] + "/tunes.json"):
		out["tunes.json"] = FileAccess.get_file_as_string(w["dir"] + "/tunes.json")
	if FileAccess.file_exists(w["parts"]):
		out["parts.json"] = FileAccess.get_file_as_string(w["parts"])
	return out


static func _new_id(w: Dictionary) -> String:
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal") and f.get_basename() != FIXTURE_ID:
			return f.get_basename()
	return "\u0001none"


static func _members(path: String, new_id: String) -> Dictionary:
	var zip := ZIPReader.new()
	var out := {}
	if zip.open(path) != OK:
		return {"unreadable": path}
	for member in zip.get_files():
		out[member] = _same_ids(zip.read_file(member).get_string_from_utf8().replace(new_id, "<ID>")).replace(String(path).get_base_dir().get_base_dir(), "<DIR>")
	zip.close()
	return out


static func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	DirAccess.remove_absolute(dir)
