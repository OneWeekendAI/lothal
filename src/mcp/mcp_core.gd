class_name McpCore
extends RefCounted
## The logic behind Lothal's MCP server (mcp/lothal-mcp.mjs -> tools/mcp_bridge.gd -> here).
##
## Every read and every write goes through the app's own classes: ProjectContainer / ProjectLibrary for
## files, DesignSession for the aircraft (the path the Design Space builds through), PartSwap for swap
## verdicts, PartsCatalog.load_with_custom + the Custom* documents for parts, Build for numbers and
## Build.warnings() for warnings (formatted by DsHud.warning_lines, the function the HUD itself uses).
## Nothing here re-derives physics.
##
## handle({id?, tool, args}) -> {id?, ok: true, result} or {id?, ok: false, error}.
##
## CONCURRENCY. The app and an agent edit the same file. Every project response carries `revision`, the
## SHA-256 of the file's bytes (the very hash ProjectContainer keeps as its disk fingerprint and
## `changed_on_disk` compares). Every write tool requires it; if the file no longer hashes to it the
## write is refused with "changed by app, re-read ..." and nothing is touched. Writes go through
## ProjectContainer.write, which is atomic (temp file beside, then rename) and itself refuses to replace a
## file that changed after it was opened. The app then sees the new bytes through its normal
## `changed_on_disk` -> reload path (design_app.gd `_take_disk_version`).
##
## POLICY (no limits): a part choice is never refused for fit. PartSwap.judge refuses only an unknown id,
## a part of the wrong category, or an empty required slot; this mirrors that and returns its reason.

const STALE_PREFIX := "changed by app, re-read"
const NEEDS_REVISION := "revision required: pass the `revision` from open_project / get_results / the last write"

## Custom-part document per category (the same classes the Lab's designers save through).
const CUSTOM_DOCS := {
	"propeller": "CustomPropellers", "frame": "CustomFrames", "motor": "CustomMotors", "battery": "DesignedPacks",
	"esc": "CustomEscs", "flight_controller": "CustomFlightControllers", "camera": "CustomCameras",
	"vtx": "CustomVtxs", "antenna": "CustomAntennas", "receiver": "CustomReceivers", "gps": "CustomGps",
	"buzzer": "CustomBuzzers", "guard": "CustomGuards", "capacitor": "CustomCapacitors",
	"mount": "CustomMounts", "strap": "CustomStraps", "connector": "CustomConnectors",
}
const HOVER_SIM_MAX_S := 30.0

## Where `.lothal` files live (ProjectLibrary.root while this core handles a call).
var root: String
## The custom-parts file (the app's own `user://custom_parts.json` by default).
var parts_path: String

var _catalog: PartsCatalog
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
		"list_projects": reply = _list_projects()
		"open_project": reply = _open_project(args)
		"create_project": reply = _create_project(args)
		"rename_project": reply = _rename_project(args)
		"delete_project": reply = _delete_project(args)
		"list_parts": reply = _list_parts(args)
		"get_part": reply = _get_part(args)
		"swap_part": reply = _swap_part(args)
		"add_part": reply = _edit_part(args, "add")
		"remove_part": reply = _edit_part(args, "remove")
		"create_part": reply = _create_part(args)
		"set_payload": reply = _set_payload(args)
		"suggest": reply = _suggest(args)
		"apply_suggestion": reply = _apply_suggestion(args)
		"get_results": reply = _get_results(args)
		"run_check": reply = _run_check(args)
		_: reply = _fail("unknown tool \"%s\"" % tool_name)
	if reply.has("error"):
		out["ok"] = false
		out["error"] = reply["error"]
		for key in ["revision", "details"]:
			if reply.has(key):
				out[key] = reply[key]
	else:
		out["ok"] = true
		out["result"] = _clean(reply)
	return out


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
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
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY:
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
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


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


## For write tools: the file must still hash to the revision the caller read.
func _check_revision(path: String, args: Dictionary) -> Dictionary:
	var given := String(args.get("revision", ""))
	if given == "":
		return _fail(NEEDS_REVISION)
	var current := revision_of(path)
	if current != given:
		return _fail("%s: the file is now at revision %s, you held %s. Call open_project and redo the change on the current file." % [
			STALE_PREFIX, current, given], {"revision": current})
	return {}


## Opens the file, applies `mutate` (Callable(container) -> Dictionary, an {error} aborts), writes atomically.
func _write_tool(args: Dictionary, mutate: Callable) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var path: String = found["path"]
	var stale := _check_revision(path, args)
	if not stale.is_empty():
		return stale
	var container := ProjectContainer.open(path)
	if container == null:
		return _fail("%s will not open" % path)
	var outcome: Dictionary = mutate.call(container)
	if outcome.has("error"):
		return outcome
	if not container.write("", parts_path):
		return _fail("%s: the file changed while it was being written, nothing was replaced. Call open_project and redo the change." % STALE_PREFIX,
			{"revision": revision_of(path)})
	outcome["id"] = found["id"]
	outcome["revision"] = revision_of(path)
	outcome["project"] = _summary(container.project)
	outcome["results"] = results_for(container.project)
	return outcome


static func _summary(project: Project) -> Dictionary:
	return {"name": project.name, "drone_class": project.drone_class, "parts": project.parts.duplicate(true),
		"payload": project.payload.duplicate(true), "updated_at": project.updated_at}


## One warning as an agent sees it: the fields BuildWarning carries and the HUD prints from.
static func warning_view(w: BuildWarning) -> Dictionary:
	return {"id": String(w.id), "severity": BuildWarning.severity_name(w.severity), "item": String(w.item),
		"short": w.short, "message": w.message}


## The numbers and warnings the Design Space shows for `project`, built through DesignSession.build (the
## app's path: frame edit, harness, tweaks, printing). `warnings` is Build.warnings() in its own order;
## `hud_lines` is exactly what the warnings panel prints (DsHud.warning_lines).
func results_for(project: Project) -> Dictionary:
	var session := DesignSession.from_project(project)
	var cat := catalog()
	var flight := session.flight_state(cat)
	var b := session.build(cat)
	if b == null:
		return {"builds": false, "flies": false, "missing": flight["missing"], "line": flight["line"],
			"warnings": [], "hud_lines": [], "hud_serious": false}
	return _results_of(b, flight)


static func _results_of(b: Build, flight: Dictionary) -> Dictionary:
	var entries := b.warnings()
	var views: Array = []
	for w in entries:
		views.append(warning_view(w))
	var hud := DsHud.warning_lines(entries)
	return {
		"builds": true, "flies": flight["flies"], "line": flight["line"], "missing": flight["missing"],
		"auw_g": b.all_up_weight_g(), "thrust_to_weight": b.thrust_to_weight(),
		"reachable_thrust_to_weight": b.reachable_thrust_to_weight(), "can_hover": b.can_hover(),
		"hover_throttle": b.hover_throttle(), "flight_time_min": b.flight_time_min(),
		"top_speed_kmh": b.top_speed_kmh(), "motor_count": b.motor_count(),
		"warnings": views, "hud_lines": Array(hud["lines"]), "hud_serious": hud["serious"],
	}


## The Design Space's own copy-back (design_app.gd `_sync_design_space`), so a file edited here carries
## exactly what the app would have written.
func _sync_back(session: DesignSession, project: Project) -> void:
	project.parts = session.selection.duplicate(true)
	project.assembly = session.tweaks.to_dict()
	project.config = session.config()
	project.printing = session.printing()
	project.payload = session.payload()
	project.harness = session.harness_overrides.duplicate(true)
	var doc := session.frame_document()
	if doc != null:
		project.airframe = doc.to_dictionary() if not session.frame_edit(catalog()).is_empty() else {}


## Fits `part_id` in `category` (a slot key: "battery", "battery#2") through PartEdit, the SAME module the Design
## Space calls, so a tool call and a click give byte-identical results. {ok, reason, verdict}.
func _swap_in(project: Project, category: String, part_id: String) -> Dictionary:
	return _edit(project, "swap", category, part_id)


## mode "swap" | "add" | "remove". An empty optional slot that is "swapped" into is an add (as before).
func _edit(project: Project, mode: String, slot: String, part_id: String) -> Dictionary:
	var session := DesignSession.from_project(project)
	var cat := catalog()
	var base := ProjectSchema.base_category(slot)
	var done: Dictionary
	match mode:
		"remove":
			done = PartEdit.remove(session, cat, slot)
		"add":
			done = PartEdit.add(session, cat, base, part_id)
		_:
			if slot != "frame" and not session.selection.has(slot) and ProjectSchema.OPTIONAL_CATEGORIES.has(slot):
				done = PartEdit.add(session, cat, slot, part_id)
			elif part_id == "" and slot != "frame":
				done = PartEdit.remove(session, cat, slot)
			else:
				done = PartEdit.swap(session, cat, slot, part_id)
	if not done.get("ok", false):
		return {"ok": false, "reason": String(done.get("reason", "refused"))}
	_sync_back(session, project)
	return {"ok": true, "verdict": {"slot": done["slot"], "part_id": done["part_id"], "replaced": done["replaced"],
		"warnings": done["warnings"], "fit_problems": done["fit_problems"]}}


static func _verdict_view(verdict: Dictionary) -> Dictionary:
	var problems: Array = []
	for w in verdict.get("fit_problems", []):
		problems.append(warning_view(w))
	return {"warnings": verdict.get("warnings", []), "fit_problems": problems, "dropped_edits": verdict.get("dropped_edits", false)}


# ---------------------------------------------------------------------------
# Projects
# ---------------------------------------------------------------------------

func _list_projects() -> Dictionary:
	var rows := ProjectRows.sorted(ProjectRows.list(catalog()), ProjectRows.SORT_EDITED)
	var out: Array = []
	for row in rows:
		var path: String = row["path"]
		out.append({"id": path.get_file().get_basename(), "name": row["name"], "updated_unix": row["updated_unix"],
			"size": row["size"], "auw_g": row["auw_g"], "revision": revision_of(path)})
	return {"projects": out, "folder": ProjectSettings.globalize_path(root)}


func _open_project(args: Dictionary) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var container := ProjectContainer.open(found["path"])
	if container == null:
		return _fail("%s will not open" % found["path"])
	var project := container.project
	return {"id": found["id"], "revision": revision_of(found["path"]), "path": found["path"],
		"project": project.to_dict(), "load_warnings": container.load_warnings,
		"results": results_for(project)}


func _create_project(args: Dictionary) -> Dictionary:
	var name := String(args.get("name", "")).strip_edges()
	var class_id := String(args.get("drone_class", ""))
	ProjectLibrary.ensure_dir()
	var project: Project
	if class_id != "":
		if not DroneClass.is_available(class_id):
			return _fail("unknown drone_class \"%s\". Known: %s" % [class_id, ", ".join(DroneClass.ids())])
		project = DroneClass.starting_project(class_id, name)
	else:
		project = ProjectLibrary.starting_project(name)
	var overrides: Variant = args.get("parts", {})
	if overrides is Dictionary:
		for category in overrides:
			var swapped := _swap_in(project, String(category), String(overrides[category]))
			if not swapped["ok"]:
				return _fail("parts.%s: %s" % [category, swapped["reason"]])
	if args.has("arm_count"):
		var made := _fit_arm_count(project, args["arm_count"])
		if made.has("error"):
			return made
	var path := ProjectLibrary.path_for(project)
	if not ProjectContainer.make(project).write(path, parts_path):
		return _fail("could not write %s" % path)
	return {"id": path.get_file().get_basename(), "revision": revision_of(path), "path": path,
		"project": project.to_dict(), "results": results_for(project)}


## Gives the project a frame with `count` arms: a custom copy of its fitted frame whose specs carry
## `arm_count` (the field MotorGeometry reads). Saved in the custom-parts file, like any frame a builder makes.
func _fit_arm_count(project: Project, count: Variant) -> Dictionary:
	if not (count is float or count is int) or float(count) != floorf(float(count)) or int(count) < 1:
		return _fail("arm_count must be a whole number of at least 1 (an aircraft needs an arm)")
	var base := catalog().get_part(String(project.parts.get("frame", "")))
	if base.is_empty():
		return _fail("the project has no frame to take the arm count from")
	var record := base.duplicate(true)
	record["name"] = "%s, %d arms" % [base.get("name", "Frame"), int(count)]
	record["source"] = "%s with arm_count %d, made through the MCP server" % [base.get("name", "frame"), int(count)]
	var specs: Dictionary = record.get("specs", {})
	specs["arm_count"] = int(count)
	record["specs"] = specs
	var created := _store_part("frame", record)
	if created.has("error"):
		return created
	var swapped := _swap_in(project, "frame", created["part_id"])
	if not swapped["ok"]:
		return _fail(swapped["reason"])
	return {}


func _rename_project(args: Dictionary) -> Dictionary:
	var name := String(args.get("name", "")).strip_edges()
	if name == "":
		return _fail("A drone needs a name.")
	return _write_tool(args, func(container: ProjectContainer) -> Dictionary:
		container.project.name = name
		return {})


func _delete_project(args: Dictionary) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var path: String = found["path"]
	var stale := _check_revision(path, args)
	if not stale.is_empty():
		return stale
	ProjectLibrary.delete(path)
	if FileAccess.file_exists(path):
		return _fail("could not move %s to the trash" % path)
	var trashed := "%s/%s/%s" % [root, ProjectLibrary.TRASH_SUBDIR, path.get_file()]
	if not FileAccess.file_exists(trashed):
		var stem := path.get_file().get_basename()
		for file in DirAccess.get_files_at(ProjectSettings.globalize_path("%s/%s" % [root, ProjectLibrary.TRASH_SUBDIR])):
			if file.begins_with(stem) and file.ends_with(".%s" % ProjectContainer.EXTENSION):
				trashed = "%s/%s/%s" % [root, ProjectLibrary.TRASH_SUBDIR, file]
	return {"id": found["id"], "trash_path": ProjectSettings.globalize_path(trashed)}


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


func _list_parts(args: Dictionary) -> Dictionary:
	var cat := catalog()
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


func _get_part(args: Dictionary) -> Dictionary:
	var part := catalog().get_part(String(args.get("part_id", "")))
	if part.is_empty():
		return _fail("no part \"%s\" in the catalog" % args.get("part_id", ""))
	return {"part": part, "custom": PartsCatalog.is_custom(String(part.get("part_id", "")))}


func _swap_part(args: Dictionary) -> Dictionary:
	var category := String(args.get("category", ""))
	var part_id := String(args.get("part_id", ""))
	return _write_tool(args, func(container: ProjectContainer) -> Dictionary:
		var swapped := _swap_in(container.project, category, part_id)
		if not swapped["ok"]:
			return _fail(String(swapped["reason"]))
		return {"swap": swapped["verdict"]})


## add_part {category, part_id}: one MORE of the category (a second battery, a spare camera, a part put back after a
## remove). remove_part {slot}: takes the slot's part off (a required one too: the drone still builds and warns).
func _edit_part(args: Dictionary, mode: String) -> Dictionary:
	var slot := String(args.get("slot", args.get("category", "")))
	var part_id := String(args.get("part_id", ""))
	return _write_tool(args, func(container: ProjectContainer) -> Dictionary:
		var done := _edit(container.project, mode, slot, part_id)
		if not done["ok"]:
			return _fail(String(done["reason"]))
		return {"edit": done["verdict"]})


## suggest {project, slot?|category?|warning?, limit?, suggestion?}: the ranked suggestions the Design Space card shows
## (Suggestions.suggest on the same session path), each with a one-line explanation, the before/after figures and the
## exact edit. `suggestion` (an id) returns just that candidate's preview. Writes nothing; the revision comes back so
## `apply_suggestion` can be told which file state the list was made from.
func _suggest(args: Dictionary) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var container := ProjectContainer.open(found["path"])
	if container == null:
		return _fail("%s will not open" % found["path"])
	var session := DesignSession.from_project(container.project)
	var started := Time.get_ticks_msec()
	var result: Dictionary
	if String(args.get("suggestion", "")) != "":
		var one := Suggestions.item_for(session, catalog(), String(args["suggestion"]))
		if one.is_empty():
			return _fail("no such suggestion \"%s\" for this drone (ids look like swap:esc:<part_id> or add:battery:<part_id>)" % args["suggestion"])
		result = {"items": [one]}
	else:
		result = Suggestions.suggest(session, catalog(), _suggest_opts(args))
	return {"id": found["id"], "revision": revision_of(found["path"]), "suggestions": result,
		"elapsed_ms": Time.get_ticks_msec() - started}


static func _suggest_opts(args: Dictionary) -> Dictionary:
	var opts := {}
	for key in ["slot", "category", "warning"]:
		if String(args.get(key, "")) != "":
			opts[key] = String(args[key])
	if args.has("limit"):
		opts["limit"] = int(args["limit"])
	return opts


## apply_suggestion {project, revision, suggestion}: makes the suggestion `suggest` returned (by id) through
## PartEdit, the path a click takes. The file must still be at `revision`, so the preview the caller read is what is
## applied; `applied.matches_preview` says the resulting selection and figures are the preview's, byte for byte.
func _apply_suggestion(args: Dictionary) -> Dictionary:
	var id := String(args.get("suggestion", ""))
	if id == "":
		return _fail("`suggestion` is required: an id from suggest (e.g. swap:esc:<part_id>)")
	return _write_tool(args, func(container: ProjectContainer) -> Dictionary:
		var session := DesignSession.from_project(container.project)
		var item := Suggestions.item_for(session, catalog(), id)
		if item.is_empty():
			return _fail("no such suggestion \"%s\" for this drone" % id)
		var done := Suggestions.apply(session, catalog(), item)
		if not done["ok"]:
			return _fail(String(done["reason"]))
		_sync_back(session, container.project)
		return {"applied": {"suggestion": id, "slot": done["slot"], "part_id": done["part_id"],
			"before": item["before"], "after": done["after"], "matches_preview": done["matches_preview"]}})


func _create_part(args: Dictionary) -> Dictionary:
	var category := String(args.get("category", ""))
	var record: Variant = args.get("record", null)
	if not (record is Dictionary):
		return _fail("`record` (an object of the part's fields) is required")
	var made := _store_part(category, (record as Dictionary).duplicate(true))
	if made.has("error"):
		return made
	return {"part_id": made["part_id"], "part": catalog().get_part(made["part_id"])}


## Saves a custom part through the category's own document (what the Lab's designers do). Refusals are the
## document's own and are returned in its words; only true impossibilities and missing fields refuse.
func _store_part(category: String, record: Dictionary) -> Dictionary:
	if not CUSTOM_DOCS.has(category):
		return _fail("cannot create a \"%s\" part. Categories: %s" % [category, ", ".join(PackedStringArray(CUSTOM_DOCS.keys()))])
	var script_path := ""
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == CUSTOM_DOCS[category]:
			script_path = str(entry.get("path", ""))
	var script: Script = load(script_path)
	var doc: CustomParts = script.load_from(parts_path)
	record["category"] = category
	if String(record.get("source", "")).strip_edges() == "":
		record["source"] = "entered through the MCP server; not measured"
	record["part_id"] = doc._fresh_id(String(record.get("name", "")))
	var problems := doc.add(record)
	if not problems.is_empty():
		return _fail("not created: %s" % "; ".join(problems), {"details": problems})
	if not doc.save(parts_path):
		return _fail("could not write %s" % parts_path)
	return {"part_id": record["part_id"]}


# ---------------------------------------------------------------------------
# Payload, results, checks
# ---------------------------------------------------------------------------

func _set_payload(args: Dictionary) -> Dictionary:
	var payload: Variant = args.get("payload", null)
	if not (payload is Dictionary):
		return _fail("`payload` is required: {} clears it; otherwise {\"kind\": \"payload_custom\", \"mass_g\": 500} (kinds: %s)" % ", ".join(PackedStringArray(PayloadPart.kinds().map(func(e): return str(e.get("part_id", ""))))))
	var spec: Dictionary = payload
	if not spec.is_empty():
		if String(spec.get("kind", "")) == "":
			return _fail("payload needs a `kind` (e.g. payload_custom)")
		if spec.has("mass_g") and not (spec["mass_g"] is float or spec["mass_g"] is int and true):
			return _fail("payload mass_g must be a number")
		if spec.has("mass_g") and (not is_finite(float(spec["mass_g"])) or float(spec["mass_g"]) < 0.0):
			return _fail("payload mass_g cannot be negative or not a number")
	return _write_tool(args, func(container: ProjectContainer) -> Dictionary:
		var session := DesignSession.from_project(container.project)
		session.set_payload(spec)
		_sync_back(session, container.project)
		return {})


func _get_results(args: Dictionary) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var container := ProjectContainer.open(found["path"])
	if container == null:
		return _fail("%s will not open" % found["path"])
	return {"id": found["id"], "revision": revision_of(found["path"]), "results": results_for(container.project)}


## A check on a COPY of the project (the file is never written): the build's numbers with the payload
## mass and/or the air (altitude, temperature) overridden, and optionally `hover_seconds` of a short
## closed-loop hover in the same DroneCore + FlightController the sim flies. This is what exists headless
## for one project; the mission runners (tools/run_mission.gd) take a drone CLASS, not a project, and are
## not exposed here.
func _run_check(args: Dictionary) -> Dictionary:
	var found := _resolve(args)
	if found.has("error"):
		return found
	var container := ProjectContainer.open(found["path"])
	if container == null:
		return _fail("%s will not open" % found["path"])
	var project := Project.from_dict(container.project.to_dict())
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
	var session := DesignSession.from_project(project)
	var cat := catalog()
	var b := session.build(cat)
	var out := {"id": found["id"], "revision": revision_of(found["path"]), "applied": applied,
		"results": results_for(project),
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
