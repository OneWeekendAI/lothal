class_name OpsCustom
extends RefCounted
## Custom parts a builder enters by form (area A5): the creator dialogs' Save, the pickers' Delete, and the parts trash
## (restore / forget / empty). All are kind store ops on the custom parts file (ctx.parts_path).
##
## `save_custom_part` takes the record the form built (CustomX.make_record's dictionary, part_id included) and runs the
## category document's own add + save, so the refusals are the document's words and a taken id is refused exactly as in
## the dialogs. (create_part is the agent's shorter way: a fresh id and a default source.) `check_only` asks the document
## without writing: the forms use it to list every problem at once when their own boxes already refused.
## `delete_custom_part` moves a saved part to the parts trash; saved motors, props and packs go through their designers' ops
## (delete_motor / delete_prop / delete_pack) so their own refusals apply.


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func register() -> void:
	Ops.register({"name": "save_custom_part", "area": "custom_parts", "kind": "store", "target": "none",
		"description": "Save a part entered by a creator form (ESC, flight controller, frame, camera, VTX, guard, capacitor, mount, strap, connector, prop by numbers ...). `record` is the form's finished record, part_id included; refusals come back in the document's own words (`details` lists them all).",
		"args": {"category": _a("string", "the part category (create_part lists them)", true), "record": _a("object", "the catalogue-shaped record, with part_id (custom_...) and source", true),
			"check_only": _a("boolean", "only ask the document; write nothing (default false)")},
		"apply": OpsCustom._save, "parity": {"fixture": "custom_parts", "args": {"category": "esc", "record": "$ESC_RECORD"}}})
	Ops.register({"name": "delete_custom_part", "area": "custom_parts", "kind": "store", "target": "none",
		"description": "Delete a part you saved (a picker's Delete) into the parts trash, where it can be restored. Shelf parts cannot be deleted.",
		"args": {"category": _a("string", "the part's category", true), "part_id": _a("string", "a custom part's id", true)},
		"apply": OpsCustom._delete, "parity": {"fixture": "custom_parts", "args": {"category": "esc", "part_id": "$KEPT_ESC"}}})
	Ops.register({"name": "list_parts_trash", "area": "custom_parts", "kind": "read", "target": "none",
		"description": "The deleted custom parts waiting in the parts trash, newest first (index, category array, name, part_id, deleted_at).",
		"args": {}, "apply": OpsCustom._list_trash, "parity": {"fixture": "custom_parts", "args": {}}})
	Ops.register({"name": "restore_trashed_part", "area": "custom_parts", "kind": "store", "target": "none",
		"description": "Put a trashed custom part back (index from list_parts_trash). An id already in use gets a fresh one and the name gains \" (restored)\"; `kept_both` says so.",
		"args": {"index": _a("integer", "the entry's index in list_parts_trash", true)},
		"apply": OpsCustom._restore, "parity": {"fixture": "custom_parts", "args": {"index": 0}}})
	Ops.register({"name": "purge_trashed_parts", "area": "custom_parts", "kind": "store", "target": "none",
		"description": "Forget trashed custom parts for good (indexes from list_parts_trash). Cannot be undone.",
		"args": {"indexes": _a("array", "entry indexes to forget", true)},
		"apply": OpsCustom._purge, "parity": {"fixture": "custom_parts", "args": {"indexes": [0]}}})
	Ops.register({"name": "empty_parts_trash", "area": "custom_parts", "kind": "store", "target": "none",
		"description": "Forget every trashed custom part for good. Cannot be undone.",
		"args": {}, "apply": OpsCustom._empty_trash, "parity": {"fixture": "custom_parts", "args": {}}})


## The category's document, read from `path`; null when the category has no custom-part document.
static func document_for(category: String, path: String) -> CustomParts:
	if not OpsProject.CUSTOM_DOCS.has(category):
		return null
	var script_path := ""
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("class", "")) == OpsProject.CUSTOM_DOCS[category]:
			script_path = str(entry.get("path", ""))
	var script: Script = load(script_path)
	return script.load_from(path)


## What a creator form runs on Save: the problems (empty = saved, or fine when check_only). The forms' one door to
## save_custom_part, so a click and an agent's call take the same path.
static func submit(category: String, record: Dictionary, path: String, check_only := false) -> Array[String]:
	var done := Ops.run("save_custom_part", OpCtx.for_file("", ProjectLibrary.root, path, null, false),
		{"category": category, "record": record, "check_only": check_only})
	var problems: Array[String] = []
	if bool(done["ok"]):
		return problems
	for p in done.get("details", [String(done.get("error", "not saved"))]):
		problems.append(String(p))
	return problems


static func _unknown(category: String) -> Dictionary:
	return _fail("no custom parts for category \"%s\". Categories: %s" % [category, ", ".join(PackedStringArray(OpsProject.CUSTOM_DOCS.keys()))])


static func _save(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var category := String(args["category"])
	var document := document_for(category, ctx.parts_path)
	if document == null:
		return _unknown(category)
	var record: Dictionary = (args["record"] as Dictionary).duplicate(true)
	var problems := document.add(record)
	if not problems.is_empty():
		return _fail("not saved: %s" % "; ".join(problems), {"details": problems})
	if bool(args.get("check_only", false)):
		return {"part_id": String(record.get("part_id", "")), "saved": false}
	if not document.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	ctx.catalog = null
	return {"part_id": String(record.get("part_id", "")), "saved": true}


static func _delete(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var category := String(args["category"])
	var id := String(args["part_id"])
	if not PartsCatalog.is_custom(id):
		return _fail("\"%s\" is not a part you saved (shelf parts cannot be deleted)" % id)
	match category:
		"motor":
			return OpsParts._delete_motor(ctx, {"part_id": id})
		"propeller":
			return OpsParts._delete_prop(ctx, {"part_id": id})
		"battery":
			return OpsParts._delete_pack(ctx, {"part_id": id})
	var document := document_for(category, ctx.parts_path)
	if document == null:
		return _unknown(category)
	if not document.remove(id):
		return _fail("no saved %s \"%s\"" % [category, id])
	if not document.save(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	ctx.catalog = null
	return {"deleted": id}


static func _list_trash(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	return {"trash": PartsTrash.list(ctx.parts_path)}


static func _restore(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var done := PartsTrash.restore(int(args["index"]), ctx.parts_path)
	if not bool(done["ok"]):
		return _fail("could not restore trash entry %d (list_parts_trash)" % int(args["index"]))
	ctx.catalog = null
	return {"restored": true, "kept_both": bool(done["kept_both"])}


static func _purge(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if not PartsTrash.delete_forever(args["indexes"], ctx.parts_path):
		return _fail("could not forget the trash entries (nothing in the trash?)")
	return {"purged": (args["indexes"] as Array).size()}


static func _empty_trash(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	if not PartsTrash.empty(ctx.parts_path):
		return _fail("could not write %s" % ctx.parts_path)
	return {"emptied": true}
