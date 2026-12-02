extends SceneTree
## Dev tool, not a test: the Projects screen in select mode and the Recently deleted view, drawn
## against a scratch library (never the real builds).
##   godot --path <wt> --script res://tests/capture_project_trash.gd -- <out_dir>

func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	root.size = size
	ProjectLibrary.root = "user://capture_project_trash"
	var scratch := ProjectSettings.globalize_path(ProjectLibrary.root)
	for sub in ["/trash", ""]:
		if DirAccess.dir_exists_absolute(scratch + sub):
			for f in DirAccess.get_files_at(scratch + sub):
				DirAccess.remove_absolute(scratch + sub + "/" + f)
	var parts_path := ProjectLibrary.root + "/parts.json"
	ProjectLibrary.ensure_dir()
	var paths: Array = []
	for n in ["5 inch freestyle", "Cinewhoop v2", "Long range 7in", "Weekend rip", "Tinywhoop", "Heavy lifter", "Race 5in"]:
		var p := ProjectLibrary.starting_project(n)
		ProjectContainer.make(p).write(ProjectLibrary.path_for(p), parts_path)
		paths.append(ProjectLibrary.path_for(p))
	for i in [5, 6, 4]:
		ProjectLibrary.delete(paths[i])
	var doc := CustomFrames.new()
	doc._records = [{"part_id": "custom_f1", "name": "My 3 inch plate"}, {"part_id": "custom_f2", "name": "Keeper"}]
	doc.remove("custom_f1")
	doc.save(parts_path)
	var screen := ProjectsScreen.new(PartsCatalog.load_default())
	screen.custom_parts_path = parts_path
	root.add_child(screen)
	screen.refresh()
	screen.toggle_selected(paths[1])
	screen.toggle_selected(paths[3])
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/projects_multiselect.png")
	screen.request_delete_selected()
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/projects_delete_confirm.png")
	screen._confirm.hide()
	screen.show_trash()
	screen.trash_view.toggle("d:" + str(screen.trash_view.drones[0]["file"]))
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/recently_deleted.png")
	screen.trash_view.request_empty()
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out_dir + "/empty_trash_confirm.png")
	quit()
