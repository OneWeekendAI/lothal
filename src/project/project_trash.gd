class_name ProjectTrash
extends RefCounted
## The Recently deleted folder: `user://builds/trash/`. ProjectLibrary.delete moves a drone in;
## this lists what is there, puts it back, or removes it from the disk for good.
##
## Each trashed container gets a sidecar `<file>.meta` (JSON: name, original_path, deleted_at) so a
## restore knows where the file came from and the list knows when it was deleted. A container with
## no sidecar was trashed before this existed; it is still listed, dated by the file's own
## modified time (a rename keeps it) and flagged `legacy`, and restored to the builds folder.
##
## Deleting forever is the only function here that unlinks anything, and it is the only way a
## drone leaves the disk.

const META_EXT := "meta"


static func dir() -> String:
	return "%s/%s" % [ProjectLibrary.root, ProjectLibrary.TRASH_SUBDIR]


static func meta_path(file_path: String) -> String:
	return "%s.%s" % [file_path, META_EXT]


## Records where `trashed_path` came from. Called by ProjectLibrary.delete right after the move.
static func write_meta(trashed_path: String, original_path: String, project_name: String) -> void:
	var f := FileAccess.open(meta_path(trashed_path), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"name": project_name, "original_path": original_path,
		"deleted_at": int(Time.get_unix_time_from_system()),
	}))


static func _read_meta(trashed_path: String) -> Dictionary:
	var mp := meta_path(trashed_path)
	if not FileAccess.file_exists(mp):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mp))
	return parsed if parsed is Dictionary else {}


## Every trashed drone, newest deletion first:
## `[{file, path, name, deleted_at, size_bytes, original_path, legacy}]`.
static func list() -> Array:
	var out: Array = []
	var absolute := ProjectSettings.globalize_path(dir())
	if not DirAccess.dir_exists_absolute(absolute):
		return out
	for file in DirAccess.get_files_at(absolute):
		if not file.ends_with(".%s" % ProjectContainer.EXTENSION):
			continue
		var path := "%s/%s" % [dir(), file]
		var meta := _read_meta(path)
		var f := FileAccess.open(path, FileAccess.READ)
		var size := f.get_length() if f != null else 0
		var legacy := meta.is_empty()
		var name := str(meta.get("name", ""))
		if name == "":
			name = ProjectContainer.read_name(path)
		out.append({
			"file": file, "path": path, "name": name if name != "" else file.get_basename(),
			"deleted_at": int(meta.get("deleted_at", FileAccess.get_modified_time(path))),
			"size_bytes": size,
			"original_path": str(meta.get("original_path", "%s/%s" % [ProjectLibrary.root, file])),
			"legacy": legacy,
		})
	out.sort_custom(func(a, b) -> bool: return int(a["deleted_at"]) > int(b["deleted_at"]))
	return out


static func count() -> int:
	return list().size()


## Puts the trashed `file` back. Returns `{ok, path, kept_both}`. It goes to where it came from; if
## a file is already there, or that folder is gone, it goes into the builds folder under a fresh
## name and the drone is renamed "<name> (restored)", so neither file is overwritten.
static func restore(file: String, custom_parts_path: String = CustomParts.SAVE_PATH) -> Dictionary:
	var src := "%s/%s" % [dir(), file]
	if not FileAccess.file_exists(src):
		return {"ok": false, "path": "", "kept_both": false}
	var meta := _read_meta(src)
	var target := str(meta.get("original_path", "%s/%s" % [ProjectLibrary.root, file]))
	var folder := target.get_base_dir()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder)):
		target = "%s/%s" % [ProjectLibrary.root, target.get_file()]
		folder = ProjectLibrary.root
	var kept_both := false
	if FileAccess.file_exists(target):
		kept_both = true
		var stem := target.get_file().get_basename()
		var n := 1
		while true:
			var suffix := "-restored" if n == 1 else "-restored-%d" % n
			target = "%s/%s%s.%s" % [folder, stem, suffix, ProjectContainer.EXTENSION]
			if not FileAccess.file_exists(target):
				break
			n += 1
	ProjectLibrary.ensure_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir()))
	if DirAccess.rename_absolute(src, target) != OK:
		return {"ok": false, "path": "", "kept_both": false}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(meta_path(src)))
	if kept_both:
		var current := ProjectContainer.read_name(target)
		ProjectLibrary.rename(target, "%s (restored)" % current, custom_parts_path)
	return {"ok": true, "path": target, "kept_both": kept_both}


## Removes the trashed `file` from the disk. Cannot be undone.
static func delete_forever(file: String) -> bool:
	var src := "%s/%s" % [dir(), file]
	var gone := DirAccess.remove_absolute(ProjectSettings.globalize_path(src)) == OK
	var mp := ProjectSettings.globalize_path(meta_path(src))
	if FileAccess.file_exists(meta_path(src)):
		DirAccess.remove_absolute(mp)
	return gone


## Deletes everything in the trash forever, orphaned sidecars included. Returns how many drones.
static func empty() -> int:
	var removed := 0
	for entry in list():
		if delete_forever(str(entry["file"])):
			removed += 1
	var absolute := ProjectSettings.globalize_path(dir())
	if DirAccess.dir_exists_absolute(absolute):
		for file in DirAccess.get_files_at(absolute):
			if file.ends_with(".%s" % META_EXT):
				DirAccess.remove_absolute("%s/%s" % [absolute, file])
	return removed
