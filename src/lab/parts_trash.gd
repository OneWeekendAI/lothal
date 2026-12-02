class_name PartsTrash
extends RefCounted
## Parts a builder deleted from custom_parts.json, kept in a top-level "trash" array of the same
## file (every category's save hands unknown blocks back verbatim, so no writer needs to know).
## CustomParts.remove stashes here; this lists, restores and forgets them.
##
## Works on the raw JSON so it needs no category class. Entries: {array_key, record, deleted_at}.

const KEY := "trash"


static func stash(document_top: Dictionary, array_key: String, record: Dictionary) -> void:
	var trash: Array = document_top.get(KEY, [])
	trash.append({"array_key": array_key, "record": record.duplicate(true),
		"deleted_at": int(Time.get_unix_time_from_system())})
	document_top[KEY] = trash


## `[{index, array_key, name, part_id, deleted_at}]`, newest first.
static func list(path: String = CustomParts.SAVE_PATH) -> Array:
	var out: Array = []
	var trash: Variant = JsonStore.read_document(path).get(KEY, [])
	if not (trash is Array):
		return out
	for i in (trash as Array).size():
		var e: Variant = trash[i]
		if not (e is Dictionary) or not (e.get("record") is Dictionary):
			continue
		var rec: Dictionary = e["record"]
		out.append({"index": i, "array_key": str(e.get("array_key", "")),
			"name": str(rec.get("name", rec.get("part_id", "part"))),
			"part_id": str(rec.get("part_id", "")), "deleted_at": int(e.get("deleted_at", 0))})
	out.sort_custom(func(a, b) -> bool: return int(a["deleted_at"]) > int(b["deleted_at"]))
	return out


## Puts the entry at `index` back into its array. An id already in use gets a fresh one and the
## name gains " (restored)", so nothing is overwritten. Returns {ok, kept_both}.
static func restore(index: int, path: String = CustomParts.SAVE_PATH) -> Dictionary:
	var doc := JsonStore.read_document(path)
	var trash: Variant = doc.get(KEY, [])
	if not (trash is Array) or index < 0 or index >= (trash as Array).size():
		return {"ok": false, "kept_both": false}
	var entry: Dictionary = trash[index]
	var key := str(entry.get("array_key", ""))
	if key == "":
		return {"ok": false, "kept_both": false}
	var rec: Dictionary = (entry["record"] as Dictionary).duplicate(true)
	var arr: Array = doc.get(key, [])
	var used := {}
	for r in arr:
		if r is Dictionary:
			used[str(r.get("part_id", ""))] = true
	var kept_both := false
	var id := str(rec.get("part_id", ""))
	if used.has(id):
		kept_both = true
		var n := 2
		while used.has("%s_restored%s" % [id, "" if n == 2 else str(n)]):
			n += 1
		rec["part_id"] = "%s_restored%s" % [id, "" if n == 2 else str(n)]
		rec["name"] = "%s (restored)" % str(rec.get("name", id))
	arr.append(rec)
	doc[key] = arr
	(trash as Array).remove_at(index)
	doc[KEY] = trash
	return {"ok": JsonStore.write_document(path, doc, true), "kept_both": kept_both}


## Forgets the entries at `indexes` for good. Cannot be undone.
static func delete_forever(indexes: Array, path: String = CustomParts.SAVE_PATH) -> bool:
	var doc := JsonStore.read_document(path)
	var trash: Variant = doc.get(KEY, [])
	if not (trash is Array):
		return false
	var sorted := indexes.duplicate()
	sorted.sort()
	sorted.reverse()
	for i in sorted:
		if int(i) >= 0 and int(i) < (trash as Array).size():
			(trash as Array).remove_at(int(i))
	doc[KEY] = trash
	return JsonStore.write_document(path, doc, true)


static func empty(path: String = CustomParts.SAVE_PATH) -> bool:
	var doc := JsonStore.read_document(path)
	if not doc.has(KEY):
		return true
	doc.erase(KEY)
	return JsonStore.write_document(path, doc, true)
