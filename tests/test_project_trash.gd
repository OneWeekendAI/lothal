class_name TestProjectTrash
extends RefCounted
## Delete is a move into Recently deleted, and only "Delete forever" / "Empty trash" take a file off
## the disk. Runs against a scratch library (ProjectLibrary.root is repointed and restored), so the
## builder's real builds and parts are never touched.
##
## The checks that matter are the ones a plausible wrong version passes: a delete that unlinks passes
## "the row is gone" but fails "the file is in the trash"; a "forever" that only forgets the sidecar
## passes the list check but fails FileAccess.file_exists on the container; a restore that
## overwrites on a name clash passes "restored" but fails "both exist, original bytes intact".

const SCRATCH := "user://test_project_trash"


static func _clean() -> void:
	var root := ProjectSettings.globalize_path(SCRATCH)
	for sub in ["trash", ""]:
		var dir: String = root if sub == "" else root + "/" + sub
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(root + "/trash")
	DirAccess.remove_absolute(root)


static func _make(project_name: String) -> String:
	var p := Project.create(project_name)
	ProjectContainer.make(p).write(ProjectLibrary.path_for(p), SCRATCH + "/parts.json")
	return ProjectLibrary.path_for(p)


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	ProjectLibrary.root = SCRATCH
	_clean()
	ProjectLibrary.ensure_dir()

	# --- soft delete moves the file, with metadata -----------------------------------------------
	var a := _make("Alpha")
	var a_bytes := FileAccess.get_file_as_bytes(a)
	ProjectLibrary.delete(a)
	var trash := ProjectTrash.list()
	r.append(TestResult.new("soft delete: file leaves builds and sits in the trash",
		not FileAccess.file_exists(a) and trash.size() == 1
		and FileAccess.file_exists(trash[0]["path"]), "trash=%s" % [trash]))
	r.append(TestResult.new("soft delete: metadata has name, original path, a deleted_at",
		trash.size() == 1 and trash[0]["name"] == "Alpha" and trash[0]["original_path"] == a
		and int(trash[0]["deleted_at"]) > 0 and not trash[0]["legacy"] and int(trash[0]["size_bytes"]) > 0,
		"%s" % [trash]))

	# --- restore brings it back intact -----------------------------------------------------------
	var res: Dictionary = ProjectTrash.restore(str(trash[0]["file"]), SCRATCH + "/parts.json")
	r.append(TestResult.new("restore: back at its original path, byte-identical, trash empty",
		res["ok"] and res["path"] == a and not res["kept_both"]
		and FileAccess.get_file_as_bytes(a) == a_bytes and ProjectTrash.count() == 0
		and not FileAccess.file_exists(ProjectTrash.meta_path(trash[0]["path"])), "%s" % [res]))

	# --- delete forever really removes it --------------------------------------------------------
	ProjectLibrary.delete(a)
	var t: Dictionary = ProjectTrash.list()[0]
	var tpath := str(t["path"])
	r.append(TestResult.new("trashed file exists before delete forever", FileAccess.file_exists(tpath), tpath))
	r.append(TestResult.new("delete forever: container and sidecar are gone from disk",
		ProjectTrash.delete_forever(str(t["file"])) and not FileAccess.file_exists(tpath)
		and not FileAccess.file_exists(ProjectTrash.meta_path(tpath)) and ProjectTrash.count() == 0,
		"exists=%s" % FileAccess.file_exists(tpath)))

	# --- empty trash -----------------------------------------------------------------------------
	var kept := _make("Kept")
	var e1 := _make("E1")
	var e2 := _make("E2")
	ProjectLibrary.delete(e1)
	ProjectLibrary.delete(e2)
	var before_paths: Array = ProjectTrash.list().map(func(x) -> String: return x["path"])
	var removed: int = ProjectTrash.empty()
	var any_left := false
	for p in before_paths:
		any_left = any_left or FileAccess.file_exists(p)
	r.append(TestResult.new("empty trash: removes every trashed file, leaves live drones",
		removed == 2 and before_paths.size() == 2 and not any_left and ProjectTrash.count() == 0
		and FileAccess.file_exists(kept), "removed=%d left=%s" % [removed, any_left]))

	# --- batch delete over 3 projects, through the screen ----------------------------------------
	var b1 := _make("Batch 1")
	var b2 := _make("Batch 2")
	var b3 := _make("Batch 3")
	var screen := ProjectsScreen.new(null)
	screen.custom_parts_path = SCRATCH + "/parts.json"
	screen.refresh()
	var deleted: Array = []
	screen.project_deleted.connect(func(p: String) -> void: deleted.append(p))
	for p in [b1, b2, b3]:
		screen.toggle_selected(p)
	r.append(TestResult.new("batch: three rows ticked, Delete 3 offered",
		screen.selected.size() == 3 and screen._delete_sel_btn.visible and screen._delete_sel_btn.text == "Delete 3",
		"sel=%d text=%s" % [screen.selected.size(), screen._delete_sel_btn.text]))
	screen.request_delete_selected()
	r.append(TestResult.new("batch: asks first and touches nothing until confirmed",
		screen._confirm.visible and FileAccess.file_exists(b1) and FileAccess.file_exists(b2)
		and FileAccess.file_exists(b3) and ProjectTrash.count() == 0, "visible=%s" % screen._confirm.visible))
	screen._confirm.canceled.emit()
	r.append(TestResult.new("batch: cancel leaves all three on disk",
		FileAccess.file_exists(b1) and FileAccess.file_exists(b3) and ProjectTrash.count() == 0, ""))
	screen.request_delete_selected()
	screen._on_delete_confirmed()
	r.append(TestResult.new("batch: confirm moves all three to the trash, none unlinked",
		not FileAccess.file_exists(b1) and not FileAccess.file_exists(b2) and not FileAccess.file_exists(b3)
		and ProjectTrash.count() == 3 and deleted.size() == 3 and FileAccess.file_exists(kept)
		and screen.selected.is_empty(), "trash=%d deleted=%d" % [ProjectTrash.count(), deleted.size()]))

	# --- the Recently deleted view: restore many, forever asks first -----------------------------
	screen.show_trash()
	var view := screen.trash_view
	r.append(TestResult.new("view: shows the 3 trashed drones, table hidden",
		view.visible and not screen._table_panel.visible and view.drones.size() == 3, "n=%d" % view.drones.size()))
	view.select_all()
	view.request_forever_selected()
	var said := (view._confirm.get_meta("message") as Label).text
	r.append(TestResult.new("view: delete forever asks, and says it can't be undone, before touching anything",
		view._confirm.visible and said.contains("can't be undone") and ProjectTrash.count() == 3, said))
	view._confirm.canceled.emit()
	r.append(TestResult.new("view: cancel keeps all three", ProjectTrash.count() == 3, ""))
	var first_file := str(view.drones[0]["file"])
	view.toggle("d:" + first_file)
	view.request_forever_selected()
	r.append(TestResult.new("view: only the ticked row is queued for forever",
		view._pending_keys.size() == 2, "pending=%d" % view._pending_keys.size()))
	view._on_forever_confirmed()
	r.append(TestResult.new("view: confirming deletes just those two forever",
		ProjectTrash.count() == 1, "count=%d" % ProjectTrash.count()))
	view.select_all()
	var n := view.restore_selected()
	r.append(TestResult.new("view: restore puts the last one back and refreshes",
		n == 1 and ProjectTrash.count() == 0 and view.total() == 0, "n=%d" % n))
	view._confirm.visible = false  # a dialog out of the tree never closes itself
	view.request_empty()
	r.append(TestResult.new("view: empty trash on an empty trash asks nothing", not view._confirm.visible, ""))
	screen.hide_trash()
	r.append(TestResult.new("view: back shows the table again", screen._table_panel.visible and not view.visible, ""))
	screen.free()

	# --- a name clash on restore keeps both ------------------------------------------------------
	_clean()
	ProjectLibrary.ensure_dir()
	var c := _make("Clash")
	var c_bytes := FileAccess.get_file_as_bytes(c)
	ProjectLibrary.delete(c)
	# Something new now lives at the original path.
	var impostor := Project.create("Impostor")
	ProjectContainer.make(impostor).write(c, SCRATCH + "/parts.json")
	var impostor_bytes := FileAccess.get_file_as_bytes(c)
	var cres: Dictionary = ProjectTrash.restore(str(ProjectTrash.list()[0]["file"]), SCRATCH + "/parts.json")
	var restored_ok: bool = cres["ok"] and cres["kept_both"] and cres["path"] != c and FileAccess.file_exists(cres["path"])
	r.append(TestResult.new("clash: both files exist, the one in place is untouched",
		restored_ok and FileAccess.get_file_as_bytes(c) == impostor_bytes and ProjectTrash.count() == 0,
		"%s" % [cres]))
	r.append(TestResult.new("clash: the restored copy is named so it can be told apart",
		restored_ok and ProjectContainer.read_name(cres["path"]) == "Clash (restored)"
		and c_bytes != impostor_bytes, "name=%s" % ProjectContainer.read_name(cres["path"])))
	var again := _make("Clash2")
	ProjectLibrary.delete(again)
	ProjectContainer.make(Project.create("Z")).write(again, SCRATCH + "/parts.json")
	var r1: Dictionary = ProjectTrash.restore(str(ProjectTrash.list()[0]["file"]), SCRATCH + "/parts.json")
	ProjectLibrary.delete(r1["path"])
	ProjectContainer.make(Project.create("Z2")).write(r1["path"], SCRATCH + "/parts.json")
	r.append(TestResult.new("clash: a second clash picks another name, never overwrites",
		r1["ok"] and r1["path"] != again and FileAccess.file_exists(again) and FileAccess.file_exists(r1["path"]),
		"%s" % [r1]))

	# --- drones deleted before this existed ------------------------------------------------------
	_clean()
	ProjectLibrary.ensure_dir()
	var old := _make("Old trash")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH + "/trash"))
	var old_trashed := SCRATCH + "/trash/" + old.get_file()
	DirAccess.rename_absolute(old, old_trashed)  # the pre-sidecar way: a bare move
	var legacy := ProjectTrash.list()
	r.append(TestResult.new("legacy: a bare file in trash/ is listed, flagged, named from its contents",
		legacy.size() == 1 and legacy[0]["legacy"] and legacy[0]["name"] == "Old trash"
		and int(legacy[0]["deleted_at"]) > 0, "%s" % [legacy]))
	var lres: Dictionary = ProjectTrash.restore(str(legacy[0]["file"]), SCRATCH + "/parts.json")
	r.append(TestResult.new("legacy: it restores to the builds folder", lres["ok"] and lres["path"] == old
		and FileAccess.file_exists(old), "%s" % [lres]))

	# --- custom parts ----------------------------------------------------------------------------
	var parts_path := SCRATCH + "/parts.json"
	var doc := CustomFrames.new()
	doc._records = [{"part_id": "custom_f1", "name": "Frame One"}, {"part_id": "custom_f2", "name": "Frame Two"}]
	doc._unknown_top = {"motors": [{"part_id": "custom_m", "name": "M"}]}
	var removed_part := doc.remove("custom_f1")
	doc.save(parts_path)
	var plist := PartsTrash.list(parts_path)
	var raw := JsonStore.read_document(parts_path)
	r.append(TestResult.new("parts: remove is soft - the record moves to the trash block, neighbours untouched",
		removed_part and plist.size() == 1 and plist[0]["name"] == "Frame One"
		and (raw[CustomFrames.new().array_key()] as Array).size() == 1 and (raw["motors"] as Array).size() == 1,
		"%s" % [plist]))
	var pr: Dictionary = PartsTrash.restore(int(plist[0]["index"]), parts_path)
	var raw2 := JsonStore.read_document(parts_path)
	r.append(TestResult.new("parts: restore puts the record back and empties the trash",
		pr["ok"] and PartsTrash.list(parts_path).is_empty()
		and (raw2[CustomFrames.new().array_key()] as Array).size() == 2, "%s" % [pr]))
	var doc2 := CustomFrames.load_from(parts_path)
	doc2._records = [{"part_id": "custom_f2", "name": "Frame Two"}]
	doc2.save(parts_path)
	var d3 := CustomFrames.new()
	d3._records = [{"part_id": "custom_f9", "name": "Nine"}]
	d3.remove("custom_f9")
	d3._records = [{"part_id": "custom_f9", "name": "Nine again"}]
	d3.save(parts_path)
	var clash_list := PartsTrash.list(parts_path)
	var pr2: Dictionary = PartsTrash.restore(int(clash_list[0]["index"]), parts_path)
	var raw3 := JsonStore.read_document(parts_path)
	var ids: Array = []
	for rec in raw3[d3.array_key()]:
		ids.append(rec["part_id"])
	r.append(TestResult.new("parts: restoring onto a taken id keeps both under a new id",
		pr2["ok"] and pr2["kept_both"] and ids.has("custom_f9") and ids.has("custom_f9_restored"), "%s" % [ids]))
	d3.remove("custom_f9")
	d3.save(parts_path)
	r.append(TestResult.new("parts: delete forever and empty drop them from the file",
		PartsTrash.delete_forever([0], parts_path) and PartsTrash.empty(parts_path)
		and PartsTrash.list(parts_path).is_empty() and not JsonStore.read_document(parts_path).has("trash"), ""))

	_clean()
	ProjectLibrary.root = saved_root
	return r
