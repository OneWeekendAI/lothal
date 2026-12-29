class_name OpsLife
extends RefCounted
## Project life-cycle operations (area A1): duplicate, the trash (list / restore / purge / empty), named versions,
## design-file save, undo / redo, frame swap, drone class. Registered like every area (see Ops for how to add one).
##
## UNDO / REDO OVER MCP. The undo history lives in a DesignSession's memory, and every MCP call opens the file afresh.
## McpCore therefore keeps the session of each project it edited, keyed by file path and the file's revision (SHA-256)
## right after its own write. The next call on that path reuses the session only when the file still hashes to that
## revision; if the app, another process, or a non-session edit (set_drone_class, restore_version) moved the file, or the
## server restarted, the history is gone and undo / redo refuse with that reason (OpCtx.history_lost). So undo is
## exactly "step back what THIS server did to the file since the file last changed under it".


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func register() -> void:
	Ops.register({"name": "duplicate_project", "area": "project", "kind": "store", "target": "project",
		"description": "Duplicate a project into a new file (same decisions, new identity, no versions or print records). Returns the new id.",
		"args": {"name": _a("string", "the copy's name (default: the project's name with \"(copy)\")")}, "apply": OpsLife._duplicate_project, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "list_trash", "area": "project", "kind": "read", "target": "none",
		"description": "The projects in the app's Recently deleted folder: file, name, deleted_at, size, legacy.",
		"args": {}, "apply": OpsLife._list_trash, "parity": {"fixture": "trashed", "args": {}}})
	Ops.register({"name": "restore_project", "area": "project", "kind": "store", "target": "none",
		"description": "Put a trashed project back (file name from list_trash). If its old place is taken it comes back as \"<name> (restored)\".",
		"args": {"file": _a("string", "the trashed file name, e.g. abc123.lothal", true)},
		"apply": OpsLife._restore_project, "parity": {"fixture": "trashed", "args": {"file": "parity_fixture.lothal"}}})
	Ops.register({"name": "purge_trashed", "area": "project", "kind": "store", "target": "none",
		"description": "Delete ONE trashed project forever (cannot be undone).",
		"args": {"file": _a("string", "the trashed file name", true)},
		"apply": OpsLife._purge_trashed, "parity": {"fixture": "trashed", "args": {"file": "parity_fixture.lothal"}}})
	Ops.register({"name": "empty_trash", "area": "project", "kind": "store", "target": "none",
		"description": "Delete every trashed project forever (cannot be undone). Returns how many.",
		"args": {}, "apply": OpsLife._empty_trash, "parity": {"fixture": "trashed", "args": {}}})
	Ops.register({"name": "save_version", "area": "project", "kind": "project", "target": "project", "history": "keep",
		"description": "Snapshot the project's whole decisions block under a label (a named version; restore_version brings it back).",
		"args": {"label": _a("string", "the version's name", true)},
		"apply": OpsLife._save_version, "parity": {"fixture": "quad", "args": {"label": "before the swap"}}})
	Ops.register({"name": "restore_version", "area": "project", "kind": "project", "target": "project",
		"description": "Put a named version's decisions back (version_id from open_project's project.versions). The name is kept.",
		"args": {"version_id": _a("string", "a version id", true)},
		"apply": OpsLife._restore_version, "parity": {"fixture": "versioned", "args": {"version_id": "$VERSION_ID"}}})
	Ops.register({"name": "save_design", "area": "project", "kind": "export", "target": "project",
		"description": "Write the design as a .lothaldesign file (the app's Save / Save as). Default place: the app's designs folder.",
		"args": {"name": _a("string", "the design's name", true), "path": _a("string", "full file path to write instead of the designs folder")},
		"apply": OpsLife._save_design, "parity": {"fixture": "quad", "args": {"name": "parity design", "path": "$OUT/parity.lothaldesign"}}})
	Ops.register({"name": "undo", "area": "project", "kind": "project", "target": "project", "syncs": true,
		"description": "Step back one part swap / frame edit. Over MCP the history is what this server did to the file since it last changed under it.",
		"args": {}, "apply": OpsLife._undo, "parity": {"fixture": "quad", "args": {}, "pre": [{"op": "swap_part", "args": {"category": "motor", "part_id": "$ALT_MOTOR"}}]}})
	Ops.register({"name": "redo", "area": "project", "kind": "project", "target": "project", "syncs": true,
		"description": "Re-apply the last undone step.",
		"args": {}, "apply": OpsLife._redo, "parity": {"fixture": "quad", "args": {},
			"pre": [{"op": "swap_part", "args": {"category": "motor", "part_id": "$ALT_MOTOR"}}, {"op": "undo", "args": {}}]}})
	Ops.register({"name": "swap_frame", "area": "parts", "kind": "project", "target": "project", "syncs": true,
		"description": "Swap the frame (any catalog frame on any drone), drawn from its own document; edits to the old frame are dropped (undo brings them back).",
		"args": {"frame_id": _a("string", "catalog frame part id", true)},
		"apply": OpsLife._swap_frame, "parity": {"fixture": "quad", "args": {"frame_id": "$ALT_FRAME"}}})
	Ops.register({"name": "set_drone_class", "area": "project", "kind": "project", "target": "project",
		"description": "Make the project another drone class: its seed parts go on the rails; name, id and other decisions stay.",
		"args": {"class_id": _a("string", "a drone class id (canonical name; `drone_class` is accepted as the same argument)", true)},
		"aliases": {"drone_class": "class_id"},
		"apply": OpsLife._set_drone_class, "parity": {"fixture": "quad", "args": {"class_id": "heavy_lift_x8"}}})


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func _duplicate_project(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var copy := ProjectLibrary.duplicate_of(ctx.project)
	# Save-as under a new name (the app's rename of a saved design): named before the path is chosen, as the app did.
	if String(args.get("name", "")) != "":
		copy.name = String(args["name"])
	ProjectLibrary.ensure_dir()
	var path := ProjectLibrary.path_for(copy)
	if not ProjectContainer.make(copy).write(path, ctx.parts_path):
		return _fail("could not write %s" % path)
	return {"id": path.get_file().get_basename(), "name": copy.name, "path": path, "revision": OpCtx.revision_of(path), "_project": copy}


static func _list_trash(_ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var rows: Array = []
	for entry in ProjectTrash.list():
		rows.append({"file": entry["file"], "name": entry["name"], "deleted_at": entry["deleted_at"],
			"size_bytes": entry["size_bytes"], "legacy": entry["legacy"]})
	return {"trashed": rows}


## A trashed file name is a bare name: no folder part, so a tool call cannot reach outside the trash folder.
static func _bare(file: String) -> bool:
	return file != "" and file == file.get_file() and not file.contains("..")


static func _restore_project(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var file := String(args["file"])
	if not _bare(file) or not FileAccess.file_exists("%s/%s" % [ProjectTrash.dir(), file]):
		return _fail("no trashed project \"%s\" (use list_trash)" % file)
	var result := ProjectTrash.restore(file, ctx.parts_path)
	if not bool(result["ok"]):
		return _fail("could not restore %s" % file)
	var path := String(result["path"])
	return {"id": path.get_file().get_basename(), "path": path, "kept_both": bool(result["kept_both"]), "revision": OpCtx.revision_of(path)}


static func _purge_trashed(_ctx: OpCtx, args: Dictionary) -> Dictionary:
	var file := String(args["file"])
	if not _bare(file) or not FileAccess.file_exists("%s/%s" % [ProjectTrash.dir(), file]):
		return _fail("no trashed project \"%s\" (use list_trash)" % file)
	if not ProjectTrash.delete_forever(file):
		return _fail("could not delete %s" % file)
	return {"deleted": file}


static func _empty_trash(_ctx: OpCtx, _args: Dictionary) -> Dictionary:
	return {"deleted": ProjectTrash.empty()}


static func _save_version(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var label := String(args["label"]).strip_edges()
	if label == "":
		return _fail("A version needs a label.")
	var session := ctx.session_of()
	if session != null:
		OpCtx.sync_back(session, ctx.project, ctx.get_catalog())   # the snapshot is of what the design holds now
	var entry := ctx.project.add_version(label)
	ctx.project.touch()
	return {"version": {"version_id": entry["version_id"], "label": label, "saved_at": entry["saved_at"]}}


static func _restore_version(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	var label := ""
	for entry in ctx.project.versions:
		if String((entry as Dictionary).get("version_id", "")) == String(args["version_id"]):
			label = String((entry as Dictionary).get("label", ""))
	if not ctx.project.restore_version(String(args["version_id"])):
		return _fail("no version \"%s\" in this project" % args["version_id"])
	ctx.session = null   # the design is rebuilt from the restored decisions
	return {"restored": true, "label": label}


static func _save_design(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	var name := String(args["name"]).strip_edges()
	if name == "":
		return _fail("Give the design a name.")
	var r := DesignFile.save(session, name, String(args.get("path", "")))
	if not r["ok"]:
		return _fail(String(r["reason"]))
	return {"name": name, "path": r["path"]}


static func _history(session: DesignSession) -> Dictionary:
	return {"can_undo": session.can_undo(), "can_redo": session.can_redo()}


static func _undo(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	if not session.can_undo():
		return _fail(_no_history("undo", ctx))
	session.undo()
	return _history(session)


static func _redo(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	if not session.can_redo():
		return _fail(_no_history("redo", ctx))
	session.redo()
	return _history(session)


static func _no_history(what: String, ctx: OpCtx) -> String:
	if ctx.history_lost:
		return "nothing to %s: history is kept only for edits this server made to the file since it last changed (the app or another process changed the file, or the server restarted). Make an edit first." % what
	return "nothing to %s" % what


static func _swap_frame(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var session := ctx.session_of()
	if session == null:
		return _fail("no design is open")
	var catalog := ctx.get_catalog()
	var verdict := session.swap_frame(catalog, String(args["frame_id"]))
	if not verdict["ok"]:
		return _fail(String(verdict["reason"]), {"_raw": verdict})
	var done := PartEdit._finish(session, catalog, "frame", String(args["frame_id"]), "", verdict.get("_entries", null))
	return {"swap": {"slot": "frame", "part_id": done["part_id"], "dropped_edits": bool(verdict.get("dropped_edits", false)),
		"warnings": done["warnings"], "fit_problems": done["fit_problems"]}, "_raw": verdict}


static func _set_drone_class(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if ctx.project == null:
		return _fail("no project is open")
	if not DroneClass.apply_to(ctx.project, String(args["class_id"])):
		return _fail("unknown class_id \"%s\". Known: %s" % [args["class_id"], ", ".join(DroneClass.ids())])
	ctx.project.touch()
	ctx.session = null   # a new class is a new design: its history does not carry over
	ctx.catalog = null   # apply_to may have saved a scaled ESC (EscFit) the catalogue has not read
	return {"drone_class": String(args["class_id"]), "class_id": String(args["class_id"])}
