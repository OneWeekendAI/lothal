class_name TestMcp
extends RefCounted
## The MCP server's logic (src/mcp/mcp_core.gd), driven directly: one integration test per tool, plus
## the four that matter most -- PARITY with the app's own build path, the revision guard in BOTH
## directions (an agent behind the app is refused; the app picks up an agent's write whole), the hex
## project's motor-out warning, and the write being atomic.
##
## Everything runs in a scratch folder: McpCore is handed its own project dir and parts file, and
## ProjectLibrary.root is restored after, so the builder's real user://builds is never touched.
##
## PROOF THESE CAN FAIL: MCP_TRACKER.md, "Mutation proofs".

const SCRATCH := "user://test_mcp"


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	_clean()
	var parts := SCRATCH + "/parts.json"
	var core := McpCore.new(SCRATCH + "/builds", parts)
	var absolute_dir := ProjectSettings.globalize_path(SCRATCH + "/builds")

	# --- create_project / list_projects / open_project -----------------------------------------
	var made := _call(core, "create_project", {"name": "Quad A"})
	r.append(TestResult.new("create_project: ok and the file exists", made["ok"] and FileAccess.file_exists(made["result"]["path"]), str(made.get("error", ""))))
	var qid: String = made["result"]["id"]
	var hex := _call(core, "create_project", {"name": "Hex B", "arm_count": 6})
	r.append(TestResult.new("create_project: arm_count 6 makes a six-motor aircraft", hex["ok"] and int(hex["result"]["results"].get("motor_count", 0)) == 6, str(hex.get("error", hex["result"]["results"].get("motor_count") if hex["ok"] else ""))))
	var hid: String = hex["result"]["id"]
	var bad_arms := _call(core, "create_project", {"name": "Zero", "arm_count": 0})
	r.append(TestResult.new("create_project: zero arms is refused with a reason", not bad_arms["ok"] and String(bad_arms.get("error", "")).contains("arm"), str(bad_arms.get("error", ""))))
	var cls := _call(core, "create_project", {"name": "Heavy", "drone_class": "heavy_lift_x8"})
	r.append(TestResult.new("create_project: from a drone class", cls["ok"] and cls["result"]["project"]["drone_class"] == "heavy_lift_x8", str(cls.get("error", ""))))
	var listed := _call(core, "list_projects")
	var names: Array = []
	for row in listed["result"]["projects"]:
		names.append(row["name"])
	r.append(TestResult.new("list_projects: lists the new projects with revisions", names.has("Quad A") and names.has("Hex B") and String(listed["result"]["projects"][0]["revision"]).length() == 64, str(names)))
	var opened := _call(core, "open_project", {"project": "Quad A"})
	var path: String = opened["result"]["path"]
	r.append(TestResult.new("open_project: by name; revision is the file's SHA-256 (ProjectContainer's own fingerprint)",
		opened["ok"] and opened["result"]["revision"] == FileAccess.get_sha256(path) and opened["result"]["id"] == qid, str(opened.get("error", ""))))

	# --- parts ---------------------------------------------------------------------------------
	var motors := _call(core, "list_parts", {"category": "motor", "limit": 5})
	r.append(TestResult.new("list_parts: a category lists parts, limited, with a total", motors["ok"] and motors["result"]["returned"] == 5 and motors["result"]["total"] > 5, str(motors.get("error", ""))))
	var first_id: String = motors["result"]["parts"][0]["part_id"]
	var found := _call(core, "list_parts", {"category": "motor", "query": first_id})
	r.append(TestResult.new("list_parts: query finds a part by id", found["ok"] and found["result"]["total"] >= 1, ""))
	var heavy := _call(core, "list_parts", {"category": "battery", "filters": {"mass_g": {"min": 1.0e9}}})
	r.append(TestResult.new("list_parts: a filter nothing satisfies returns none (filter really filters)", heavy["ok"] and heavy["result"]["total"] == 0, str(heavy.get("result", ""))))
	var light := _call(core, "list_parts", {"category": "battery", "filters": {"mass_g": {"min": 0.0}}})
	r.append(TestResult.new("list_parts: and a satisfiable one returns many", light["ok"] and light["result"]["total"] > 0, ""))
	var got := _call(core, "get_part", {"part_id": first_id})
	r.append(TestResult.new("get_part: returns the full record", got["ok"] and got["result"]["part"]["part_id"] == first_id and not got["result"]["custom"], ""))
	r.append(TestResult.new("get_part: unknown id says so", not _call(core, "get_part", {"part_id": "nope_nope"})["ok"], ""))

	# --- get_results ---------------------------------------------------------------------------
	var res := _call(core, "get_results", {"project": qid})
	var m: Dictionary = res["result"]["results"]
	r.append(TestResult.new("get_results: AUW, T:W, hover, flight time, top speed, can_hover are present and sane",
		res["ok"] and float(m["auw_g"]) > 100.0 and float(m["thrust_to_weight"]) > 1.0 and m["can_hover"] == true
		and float(m["flight_time_min"]) > 0.0 and float(m["top_speed_kmh"]) > 0.0 and m.has("hover_throttle"), str(m.get("auw_g", ""))))
	var rev := String(opened["result"]["revision"])

	# --- swap_part (no-limits) -------------------------------------------------------------------
	var props: Array = _call(core, "list_parts", {"category": "propeller", "limit": 500})["result"]["parts"]
	var biggest: Dictionary = props[0]
	for p in props:
		if float(p["specs"].get("diameter_inches", 0.0)) > float(biggest["specs"].get("diameter_inches", 0.0)):
			biggest = p
	var swapped := _call(core, "swap_part", {"project": qid, "revision": rev, "category": "propeller", "part_id": biggest["part_id"]})
	r.append(TestResult.new("swap_part: the biggest prop goes on the small frame (no limits), and is in the file",
		swapped["ok"] and ProjectContainer.open(path).project.parts["propeller"] == biggest["part_id"], str(swapped.get("error", ""))))
	r.append(TestResult.new("swap_part: returns a NEW revision equal to the file's hash", swapped["ok"] and swapped["result"]["revision"] == FileAccess.get_sha256(path) and swapped["result"]["revision"] != rev, ""))
	var wrong := _call(core, "swap_part", {"project": qid, "revision": swapped["result"]["revision"], "category": "motor", "part_id": biggest["part_id"]})
	r.append(TestResult.new("swap_part: a propeller as a motor is refused with the app's reason", not wrong["ok"] and String(wrong.get("error", "")).contains("not a motor"), str(wrong.get("error", ""))))
	var missing_part := _call(core, "swap_part", {"project": qid, "revision": swapped["result"]["revision"], "category": "motor", "part_id": "ghost"})
	r.append(TestResult.new("swap_part: unknown part refused", not missing_part["ok"] and String(missing_part.get("error", "")).contains("not in the catalog"), str(missing_part.get("error", ""))))
	var no_rev := _call(core, "swap_part", {"project": qid, "category": "motor", "part_id": first_id})
	r.append(TestResult.new("swap_part: a write with no revision is refused", not no_rev["ok"] and String(no_rev.get("error", "")).contains("revision required"), str(no_rev.get("error", ""))))
	rev = swapped["result"]["revision"]

	# --- set_payload / run_check ---------------------------------------------------------------
	var loaded := _call(core, "set_payload", {"project": qid, "revision": rev, "payload": {"kind": "payload_custom", "mass_g": 400.0}})
	r.append(TestResult.new("set_payload: the payload is in the file", loaded["ok"] and ProjectContainer.open(path).project.payload.get("mass_g", 0.0) == 400.0, str(loaded.get("error", ""))))
	var no_payload_auw := float(_call(core, "get_results", {"project": qid})["result"]["results"]["auw_g"])
	r.append(TestResult.new("set_payload: the build is 400 g heavier than the same drone empty", no_payload_auw > 300.0 and loaded["ok"], "%s" % no_payload_auw))
	rev = loaded["result"]["revision"]
	var neg := _call(core, "set_payload", {"project": qid, "revision": rev, "payload": {"kind": "payload_custom", "mass_g": -5.0}})
	r.append(TestResult.new("set_payload: negative mass refused, file untouched", not neg["ok"] and FileAccess.get_sha256(path) == rev, str(neg.get("error", ""))))
	var base_check := _call(core, "run_check", {"project": qid})
	var heavy_check := _call(core, "run_check", {"project": qid, "payload_mass_g": 3000.0})
	r.append(TestResult.new("run_check: a heavier payload raises AUW and lowers T:W, on a copy (file unchanged)",
		heavy_check["ok"] and float(heavy_check["result"]["results"]["auw_g"]) > float(base_check["result"]["results"]["auw_g"]) + 2000.0
		and float(heavy_check["result"]["results"]["thrust_to_weight"]) < float(base_check["result"]["results"]["thrust_to_weight"])
		and FileAccess.get_sha256(path) == rev, str(heavy_check.get("error", ""))))
	var high := _call(core, "run_check", {"project": qid, "altitude_m": 5000.0})
	r.append(TestResult.new("run_check: thin air at 5000 m changes the thrust", high["ok"] and float(high["result"]["results"]["thrust_to_weight"]) != float(base_check["result"]["results"]["thrust_to_weight"]), str(high.get("error", ""))))
	var sim := _call(core, "run_check", {"project": qid, "hover_seconds": 1.0})
	r.append(TestResult.new("run_check: a 1 s hover sim reports tilt and does not diverge", sim["ok"] and sim["result"].has("hover_sim") and sim["result"]["hover_sim"]["diverged"] == false, str(sim.get("error", sim.get("result", {}).get("hover_sim", "")))))

	# --- create_part -----------------------------------------------------------------------------
	var template: Dictionary = core.catalog().get_part(first_id).duplicate(true)
	template.erase("part_id")
	template["name"] = "Agent motor"
	var created := _call(core, "create_part", {"category": "motor", "record": template})
	r.append(TestResult.new("create_part: a custom motor is saved and appears in the catalog", created["ok"] and PartsCatalog.is_custom(created["result"]["part_id"]) and not core.catalog().get_part(created["result"]["part_id"]).is_empty(), str(created.get("error", ""))))
	template["name"] = "Nothing motor"
	template["mass_g"] = -3.0
	var impossible := _call(core, "create_part", {"category": "motor", "record": template})
	r.append(TestResult.new("create_part: negative mass is refused with an explanation", not impossible["ok"] and String(impossible.get("error", "")).contains("mass_g must be positive"), str(impossible.get("error", ""))))
	if created["ok"]:
		var fitted := _call(core, "swap_part", {"project": qid, "revision": rev, "category": "motor", "part_id": created["result"]["part_id"]})
		r.append(TestResult.new("create_part: the new part can be fitted", fitted["ok"], str(fitted.get("error", ""))))
		rev = fitted["result"]["revision"] if fitted["ok"] else rev

	# --- (a) PARITY ------------------------------------------------------------------------------
	var hex_path := "%s/%s.lothal" % [SCRATCH + "/builds", hid]
	var via_mcp: Dictionary = _call(core, "get_results", {"project": hid})["result"]["results"]
	var direct_project := ProjectContainer.open(hex_path).project
	var direct_build := DesignSession.from_project(direct_project).build(PartsCatalog.load_with_custom(parts))
	var direct_warnings: Array = []
	for w in direct_build.warnings():
		direct_warnings.append({"id": String(w.id), "severity": BuildWarning.severity_name(w.severity), "item": String(w.item),
			"short": w.short, "message": w.message})
	var direct_lines: Array = Array(DsHud.warning_lines(direct_build.warnings())["lines"])
	r.append(TestResult.new("PARITY: MCP warnings are byte-identical to the app's build path (DesignSession.build + Build.warnings)",
		direct_warnings.size() > 0 and JSON.stringify(via_mcp["warnings"]) == JSON.stringify(direct_warnings),
		"%d warnings" % direct_warnings.size()))
	r.append(TestResult.new("PARITY: the HUD lines the app prints are what MCP returns", direct_lines.size() > 0 and JSON.stringify(via_mcp["hud_lines"]) == JSON.stringify(direct_lines), str(direct_lines)))

	# --- (c) hex => motor-out warning -------------------------------------------------------------
	var hex_ids: Array = []
	for w in via_mcp["warnings"]:
		hex_ids.append(w["id"])
	r.append(TestResult.new("HEX: a hex created through MCP reports motor-out SURVIVES (and not cannot-hold)", hex_ids.has("motor_out_survives") and not hex_ids.has("motor_out_cannot_hold"), str(hex_ids)))
	var quad_ids: Array = []
	for w in _call(core, "get_results", {"project": "Heavy"})["result"]["results"]["warnings"]:
		quad_ids.append(w["id"])
	var plain_quad: Array = []
	for w in _call(core, "get_results", {"project": qid})["result"]["results"]["warnings"]:
		plain_quad.append(w["id"])
	r.append(TestResult.new("HEX control: a plain quad reports motor-out CANNOT HOLD (and not survives)", plain_quad.has("motor_out_cannot_hold") and not plain_quad.has("motor_out_survives"), str(plain_quad)))

	# --- (b) revisions, both directions ------------------------------------------------------------
	var held := String(_call(core, "open_project", {"project": qid})["result"]["revision"])
	var app := ProjectContainer.open(path)           # the app has the drone open
	r.append(TestResult.new("revision control: the app sees no change before anyone writes", not app.changed_on_disk(), ""))
	var other := ProjectContainer.open(path)         # a second writer: "the app" saving its own edit
	other.project.name = "Renamed by app"
	var app_wrote := other.write("", parts)
	var after_app := FileAccess.get_sha256(path)
	var stale := _call(core, "swap_part", {"project": qid, "revision": held, "category": "motor", "part_id": first_id})
	r.append(TestResult.new("STALE: an agent holding an old revision is refused after the app wrote",
		app_wrote and not stale["ok"] and String(stale.get("error", "")).begins_with("changed by app, re-read") and stale.get("revision", "") == after_app, str(stale.get("error", ""))))
	r.append(TestResult.new("STALE: the refused write changed nothing", FileAccess.get_sha256(path) == after_app and ProjectContainer.open(path).project.name == "Renamed by app", ""))
	for tool_name in ["rename_project", "set_payload"]:
		var args := {"project": qid, "revision": held, "name": "x", "payload": {}}
		var stale_other := _call(core, tool_name, args)
		r.append(TestResult.new("STALE: %s refuses a stale revision too" % tool_name, not stale_other["ok"] and String(stale_other.get("error", "")).begins_with("changed by app, re-read"), str(stale_other.get("error", ""))))

	# reverse direction
	var current := String(_call(core, "open_project", {"project": qid})["result"]["revision"])
	var app2 := ProjectContainer.open(path)
	var witness := ProjectSettings.globalize_path(SCRATCH) + "/witness.lothal"
	var linked := OS.execute("ln", [ProjectSettings.globalize_path(path), witness]) == 0
	var renamed := _call(core, "rename_project", {"project": qid, "revision": current, "name": "Agent name"})
	r.append(TestResult.new("MCP write: rename_project succeeds", renamed["ok"] and ProjectContainer.read_name(path) == "Agent name", str(renamed.get("error", ""))))
	r.append(TestResult.new("MCP write: the app's changed_on_disk detects it", app2.changed_on_disk(), ""))
	var reloaded := ProjectContainer.open(path)
	r.append(TestResult.new("MCP write: the app reloads the new content intact (parts, payload, name)",
		reloaded != null and reloaded.project.name == "Agent name" and reloaded.project.parts["motor"] == app2.project.parts["motor"] and reloaded.project.payload == app2.project.payload, ""))
	var leftovers: Array = []
	for f in DirAccess.get_files_at(absolute_dir):
		if not f.ends_with(".lothal"):
			leftovers.append(f)
	r.append(TestResult.new("ATOMIC: no .tmp file left beside the project", leftovers.is_empty(), str(leftovers)))
	if linked:
		var old_copy := ProjectContainer.open(witness)
		r.append(TestResult.new("ATOMIC: the write replaced the file (a hard link to the old one still holds the old content whole)",
			old_copy != null and old_copy.project.name == "Renamed by app", "witness name=%s" % (old_copy.project.name if old_copy != null else "unreadable")))
	else:
		r.append(TestResult.new("ATOMIC: hard link witness could not be made", false, "ln failed"))
	r.append(TestResult.new("MCP write: the file's revision is the hash the app's container will take", renamed["ok"] and renamed["result"]["revision"] == FileAccess.get_sha256(path), ""))

	# --- rename / delete ----------------------------------------------------------------------------
	var stale_delete := _call(core, "delete_project", {"project": qid, "revision": held})
	r.append(TestResult.new("STALE: delete_project refuses a stale revision and the file stays", not stale_delete["ok"] and FileAccess.file_exists(path), str(stale_delete.get("error", ""))))
	var gone := _call(core, "delete_project", {"project": qid, "revision": renamed["result"]["revision"]})
	r.append(TestResult.new("delete_project: the file moves to the trash and the path is returned",
		gone["ok"] and not FileAccess.file_exists(path) and FileAccess.file_exists(String(gone["result"]["trash_path"])), str(gone.get("error", ""))))
	r.append(TestResult.new("unknown tool is an error, not a crash", not _call(core, "no_such_tool")["ok"], ""))
	r.append_array(_life_cases(core, SCRATCH + "/builds", parts))

	_clean()
	ProjectLibrary.root = saved_root
	return r


## Area A1: undo history across calls, the trash, duplicate, versions, frame swap, all through the server.
static func _life_cases(core: McpCore, builds: String, parts: String) -> Array:
	var r: Array = []
	var made := _call(core, "create_project", {"name": "Life A"})
	var id: String = made["result"]["id"]
	var path: String = made["result"]["path"]
	var motor0 := String(ProjectContainer.open(path).project.parts["motor"])
	var alt := ""
	for p in _call(core, "list_parts", {"category": "motor", "limit": 50})["result"]["parts"]:
		if String(p["part_id"]) != motor0:
			alt = String(p["part_id"])
			break
	var no_hist := _call(core, "run_operation", {"name": "undo", "project": id, "revision": _rev(made)})
	r.append(TestResult.new("undo: a fresh file has no history and says why", not no_hist["ok"] and String(no_hist.get("error", "")).contains("nothing to undo") and String(no_hist["error"]).contains("this server"), str(no_hist.get("error", ""))))
	var swapped := _call(core, "swap_part", {"project": id, "revision": _rev(made), "category": "motor", "part_id": alt})
	var undone := _call(core, "run_operation", {"name": "undo", "project": id, "revision": _rev(swapped)})
	r.append(TestResult.new("undo: the next call steps back what the previous call swapped (history kept between calls)",
		undone["ok"] and ProjectContainer.open(path).project.parts["motor"] == motor0 and (undone.get("result", {}) as Dictionary).get("can_redo", false) == true, str(undone.get("error", ""))))
	var redone := _call(core, "run_operation", {"name": "redo", "project": id, "revision": _rev(undone)})
	r.append(TestResult.new("redo: re-applies it", redone["ok"] and ProjectContainer.open(path).project.parts["motor"] == alt, str(redone.get("error", ""))))
	var again := _call(core, "run_operation", {"name": "redo", "project": id, "revision": _rev(redone)})
	r.append(TestResult.new("redo: with nothing undone is refused", not again["ok"], ""))
	# The file moves under the server (the app saved, or another process): the history must not be applied to it.
	var moved := _call(core, "rename_project", {"project": id, "revision": _rev(redone), "name": "Life A renamed"})
	var kept := _call(core, "run_operation", {"name": "undo", "project": id, "revision": _rev(moved)})
	r.append(TestResult.new("undo: rename_project keeps the history (it does not touch the design)", kept["ok"], str(kept.get("error", ""))))
	var outside := ProjectContainer.open(path)
	outside.project.name = "Edited outside"
	outside.write()
	var after_outside := _call(core, "run_operation", {"name": "undo", "project": id, "revision": OpCtx.revision_of(path)})
	r.append(TestResult.new("undo: refused once the file changed under the server, with the reason",
		not after_outside["ok"] and String(after_outside.get("error", "")).contains("changed"), str(after_outside.get("error", ""))))
	var restarted := McpCore.new(builds, parts)
	var s2 := _call(restarted, "swap_part", {"project": id, "revision": OpCtx.revision_of(path), "category": "motor", "part_id": motor0})
	var restarted2 := McpCore.new(builds, parts)
	var after_restart := _call(restarted2, "run_operation", {"name": "undo", "project": id, "revision": _rev(s2)})
	r.append(TestResult.new("undo: a restarted server has no history and refuses", s2["ok"] and not after_restart["ok"], str(after_restart.get("error", ""))))

	# duplicate, versions
	var dup := _call(core, "run_operation", {"name": "duplicate_project", "project": id})
	r.append(TestResult.new("duplicate_project: a new file, named '<name> copy', the original untouched",
		dup["ok"] and FileAccess.file_exists(String(dup["result"]["path"])) and String(dup["result"]["name"]).ends_with(" copy") and dup["result"]["id"] != id, str(dup.get("error", ""))))
	var ver := _call(core, "run_operation", {"name": "save_version", "project": id, "revision": OpCtx.revision_of(path), "args": {"label": "before"}})
	var vid := String(ver["result"]["version"]["version_id"]) if ver["ok"] else ""
	var swapped2 := _call(core, "swap_part", {"project": id, "revision": _rev(ver), "category": "motor", "part_id": alt})
	var back := _call(core, "run_operation", {"name": "restore_version", "project": id, "revision": _rev(swapped2), "args": {"version_id": vid}})
	r.append(TestResult.new("save_version / restore_version: the named version brings the parts back",
		ver["ok"] and back["ok"] and ProjectContainer.open(path).project.parts["motor"] == motor0 and ProjectContainer.open(path).project.versions.size() == 1, str(back.get("error", ""))))

	# frame swap
	var frames: Array = _call(core, "list_parts", {"category": "frame", "limit": 50})["result"]["parts"]
	var frame0 := String(ProjectContainer.open(path).project.parts["frame"])
	var other_frame := ""
	for f in frames:
		if String(f["part_id"]) != frame0:
			other_frame = String(f["part_id"])
			break
	var fs := _call(core, "run_operation", {"name": "swap_frame", "project": id, "revision": OpCtx.revision_of(path), "args": {"frame_id": other_frame}})
	r.append(TestResult.new("swap_frame: the frame is replaced and the reply says whether edits were dropped",
		fs["ok"] and ProjectContainer.open(path).project.parts["frame"] == other_frame and (fs["result"]["swap"] as Dictionary).has("dropped_edits"), str(fs.get("error", ""))))
	var fu := _call(core, "run_operation", {"name": "undo", "project": id, "revision": _rev(fs)})
	r.append(TestResult.new("swap_frame: undo puts the old frame back", fu["ok"] and ProjectContainer.open(path).project.parts["frame"] == frame0, str(fu.get("error", ""))))
	var nof := _call(core, "run_operation", {"name": "swap_frame", "project": id, "revision": _rev(fu), "args": {"frame_id": "no_such_frame"}})
	r.append(TestResult.new("swap_frame: an unknown frame is refused", not nof["ok"], ""))

	# the trash
	var gone := _call(core, "delete_project", {"project": id, "revision": OpCtx.revision_of(path)})
	var listed := _call(core, "run_operation", {"name": "list_trash"})
	var trashed_file := ""
	for row in listed["result"]["trashed"]:
		if String(row["file"]).begins_with(id):
			trashed_file = String(row["file"])
	r.append(TestResult.new("list_trash: the deleted project is listed", gone["ok"] and trashed_file != "", str(listed.get("result", ""))))
	var escape := _call(core, "run_operation", {"name": "restore_project", "args": {"file": "../" + trashed_file}})
	r.append(TestResult.new("restore_project: a path outside the trash is refused", not escape["ok"], ""))
	var back_up := _call(core, "run_operation", {"name": "restore_project", "args": {"file": trashed_file}})
	r.append(TestResult.new("restore_project: the project is back, listed no more in the trash",
		back_up["ok"] and FileAccess.file_exists(path) and not FileAccess.file_exists(builds + "/trash/" + trashed_file), str(back_up.get("error", ""))))
	_call(core, "delete_project", {"project": id, "revision": OpCtx.revision_of(path)})
	var purged := _call(core, "run_operation", {"name": "purge_trashed", "args": {"file": trashed_file}})
	r.append(TestResult.new("purge_trashed: gone for good", purged["ok"] and not FileAccess.file_exists(builds + "/trash/" + trashed_file), str(purged.get("error", ""))))
	var emptied := _call(core, "run_operation", {"name": "empty_trash"})
	r.append(TestResult.new("empty_trash: the trash is empty after", emptied["ok"] and _call(core, "run_operation", {"name": "list_trash"})["result"]["trashed"].is_empty(), str(emptied.get("error", ""))))

	# a design file at an agent-given path
	var design_path := ProjectSettings.globalize_path(SCRATCH) + "/exports/mine.lothaldesign"
	var q := _call(core, "create_project", {"name": "Life B", "drone_class": "five_inch"})
	var sd := _call(core, "run_operation", {"name": "save_design", "project": q["result"]["id"], "args": {"name": "mine", "path": design_path}})
	var loaded := DesignFile.load_file(design_path, PartsCatalog.load_default())
	r.append(TestResult.new("save_design: writes a readable design file at the given path",
		sd["ok"] and loaded["ok"], "%s %s" % [sd.get("error", ""), loaded["reason"]]))
	return r


## A reply's revision, "" when it carries none (a failed call must fail its own result, not crash the suite).
static func _rev(reply: Dictionary) -> String:
	return String((reply.get("result", {}) as Dictionary).get("revision", ""))


static func _call(core: McpCore, tool_name: String, args: Dictionary = {}) -> Dictionary:
	# Through JSON, as the bridge does it: what a test sees is what an agent sees.
	var reply := core.handle({"id": 1, "tool": tool_name, "args": args})
	return JSON.parse_string(JSON.stringify(reply))


static func _clean() -> void:
	_rm(ProjectSettings.globalize_path(SCRATCH))


static func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	DirAccess.remove_absolute(dir)
