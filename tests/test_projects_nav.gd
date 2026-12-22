class_name TestProjectsNav
extends RefCounted

## The projects list is always reachable: new drone -> picker -> Back lands on it, and the design
## page's "Projects" control saves and lands on it. Rule: the picker's Back returns to the design
## page only when the picker was opened FROM a drone's design page ("Classes", to change class).


static func run() -> Array:
	var results: Array = []
	# projects -> new -> picker -> Back
	var shell := DesignApp.new()
	shell._on_project_action("projects")
	results.append(TestResult.new("starts on the projects list", shell.projects_screen.visible, ""))
	shell.new_project()
	var path := shell.container.path
	results.append(TestResult.new("New puts the picker up", shell.class_picker != null, ""))
	shell.class_picker.back_button.pressed.emit()
	results.append(TestResult.new("picker Back (new drone) lands on the projects list",
		shell.class_picker == null and shell.projects_screen.visible and shell.design_space == null, ""))
	_rm(path)
	shell.free()

	# design -> Projects
	shell = DesignApp.new()
	shell.new_project()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	path = shell.container.path
	var ds := shell.design_space
	results.append(TestResult.new("design page has a visible Projects control, top-left",
		ds.projects_button != null and ds.projects_button.visible and ds.projects_button.offset_left <= 32.0
			and ds.projects_button.offset_top < 40.0 and ds.projects_button.text.contains("Projects"), ""))
	# Classes -> picker -> Back is the change-class path: returns to the design, and Projects is still one click away.
	ds.back_button.pressed.emit()
	results.append(TestResult.new("Classes opens the picker over the design", shell.class_picker != null, ""))
	shell.class_picker.back_button.pressed.emit()
	results.append(TestResult.new("change-class Back returns to the same design",
		shell.class_picker == null and shell.design_space == ds and ds.visible, ""))
	ds.projects_button.pressed.emit()
	results.append(TestResult.new("Projects lands on the projects list (no loop)",
		shell.projects_screen.visible and shell.design_space == null and shell.class_picker == null, ""))
	results.append(TestResult.new("the drone was saved first", FileAccess.file_exists(path), path))
	_rm(path)
	shell.free()

	# Esc at the top of the drone view must never leave an empty window (screen test P1).
	shell = DesignApp.new()
	shell.new_project()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	path = shell.container.path
	ds = shell.design_space
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ds._unhandled_key_input(esc)
	results.append(TestResult.new("Esc at the top of the drone view leaves the drone view up (no blank window)",
		shell.design_space == ds and ds.visible and not shell.projects_screen.visible, ""))
	ds._unhandled_key_input(esc)
	results.append(TestResult.new("a second Esc still leaves it up", shell.design_space == ds and ds.visible, ""))
	# Over each overlay Esc goes back ONE step: the frame sheet closes to the drone view; the class picker (opened from
	# a drone) returns to it; neither leaves an empty window.
	ds.open_part_sheet("frame", "shape")
	ds.part_sheet._unhandled_key_input(esc)
	results.append(TestResult.new("Esc on the frame sheet closes the sheet and shows the drone view",
		(ds.part_sheet == null or not ds.part_sheet.visible) and shell.design_space == ds and ds.visible, ""))
	shell.back_to_class_picker()
	shell.class_picker._unhandled_input(esc)
	results.append(TestResult.new("Esc on the class picker (opened from a drone) returns to that drone",
		shell.class_picker == null and shell.design_space == ds and ds.visible, ""))
	_rm(path)
	shell.free()
	results.append_array(run_class_change())
	results.append_array(run_open_and_names())
	results.append(run_title_after_reopen())
	return results


static func _rm(path: String) -> void:
	if path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Screen test P8: changing the class of a drone the builder has changed. The change must give the NEW class's own default
## build (an X8 turned Tiny Whoop weighed 114 g and "cannot hover"; a fresh whoop is 49 g), and the old build must not
## vanish under the autosave: it is kept as a project of its own.
static func run_class_change() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var shell := DesignApp.new()
	shell.new_project()
	shell.class_picker.show_class("heavy_lift_x8")
	shell.class_picker.choose()
	var path := shell.container.path
	var untouched_files := _build_files()
	# An untouched seed: switching away keeps nothing (no clutter from browsing classes).
	shell.back_to_class_picker()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	out.append(TestResult.new("changing class on an untouched drone writes no extra project", _build_files().size() == untouched_files.size(),
		"%d files before, %d after" % [untouched_files.size(), _build_files().size()]))
	# The builder changes it: a different battery, a long main lead.
	# Through the Design Space's session (the build being edited); the class change copies it back before keeping.
	shell.design_space.session.selection["battery"] = String(DroneClass.parts_for("six_inch")["battery"])
	shell.design_space.session.harness_overrides = {"main_lead_awg": 10, "capacitor_id": "cap_1000uf_63v"}
	shell.container.project.name = "My long build"
	var before := _build_files()
	shell.back_to_class_picker()
	shell.class_picker.show_class("tiny_whoop")
	shell.class_picker.choose()
	var added := _new_files(before)
	var kept: Project = ProjectContainer.open(added[0]).project if added.size() == 1 else null
	out.append(TestResult.new("changing class on a changed drone keeps the old build as a project of its own",
		kept != null and kept.drone_class == "five_inch" and kept.name.begins_with("My long build")
			and kept.harness.get("main_lead_awg", 0) == 10 and kept.project_id != shell.container.project.project_id,
		"%d new files" % added.size()))
	var fresh := DroneClass.starting_project("tiny_whoop", "fresh")
	var got := float(DesignSession.from_project(shell.container.project).readouts(catalog).get("auw_g", 0.0))
	var want := float(DesignSession.from_project(fresh).readouts(catalog).get("auw_g", 0.0))
	out.append(TestResult.new("the new class gets its own default build: same mass as a fresh one, not the old harness",
		absf(got - want) < 1.0e-6 and shell.container.project.harness == fresh.harness, "%.2f g vs fresh %.2f g" % [got, want]))
	_rm(path)
	for f in added:
		_rm(f)
	shell.free()
	return out


static func _build_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open(ProjectLibrary.DIR)
	if dir != null:
		for f in dir.get_files():
			if f.ends_with("." + ProjectContainer.EXTENSION):
				out.append(ProjectLibrary.DIR.path_join(f))
	return out


static func _new_files(before: Array) -> Array:
	return _build_files().filter(func(f): return not before.has(f))


## Screen test 2, item 1: "Open" of a saved design replaces the open build, so the build is kept as its own project first
## (the same copy a class change keeps), through the real Open button. And a copy that cannot be written stops the open.
## Item 7: the new class's build carries no class suffix; the kept copy does.
static func run_open_and_names() -> Array:
	var out: Array = []
	var saved_dir := DesignFile.dir
	DesignFile.dir = "user://test_nav_designs_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DesignFile.dir))
	var shell := DesignApp.new()
	shell.new_project()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	var path := shell.container.path
	var ds := shell.design_space
	# Save a design, then change the open build and open the saved one through the dialog's button.
	var original_name := shell.container.project.name
	ds.save_design("copy one")
	# Save as KEEPS the open project under its own name and starts a new project called "copy one" (file, Projects list and shell agree).
	var copy_path := shell.container.path
	var listed_new := ""
	var listed_old := ""
	for row in ProjectRows.list(null):
		if String(row["path"]) == copy_path:
			listed_new = String(row["name"])
		if String(row["path"]) == path:
			listed_old = String(row["name"])
	out.append(TestResult.new("Save as makes a NEW project of that name: its file, the Projects list and the shell all say \"copy one\"",
		copy_path != path and ProjectContainer.open(copy_path).project.name == "copy one" and listed_new == "copy one" and shell.container.project.name == "copy one",
		"file %s list %s" % [ProjectContainer.open(copy_path).project.name, listed_new]))
	out.append(TestResult.new("and the project it was saved from stays on disk and in the Projects list under its own name (it is not renamed)",
		ProjectContainer.open(path).project.name == original_name and listed_old == original_name and original_name != "copy one", "file %s list %s" % [ProjectContainer.open(path).project.name, listed_old]))
	ds.session.selection["battery"] = String(DroneClass.parts_for("six_inch")["battery"])
	ds.session.changed.emit()
	shell.container.project.name = "My open build"
	var battery_before := String(ds.session.selection["battery"])
	var before := _build_files()
	ds.open_open_dialog()
	var btn: Button = null
	for b in ds.file_bar.recent_buttons:
		if b is Button and String(b.get_meta("file", "")) == "copy one.lothaldesign":
			btn = b
	if btn != null:
		btn.pressed.emit()
	var added := _new_files(before)
	var kept: Project = ProjectContainer.open(added[0]).project if added.size() == 1 else null
	out.append(TestResult.new("Open on a saved design keeps the open build as a project of its own",
		btn != null and kept != null and String(kept.parts["battery"]) == battery_before and kept.name.begins_with("My open build")
			and kept.project_id != shell.container.project.project_id,
		"%d new files" % added.size()))
	out.append(TestResult.new("and the design is then open", String(ds.session.selection["battery"]) != battery_before, ""))
	for f in added:
		_rm(f)

	# A copy that cannot be written stops the open.
	ds.session.selection["battery"] = battery_before
	ds.session.changed.emit()
	var real_root := ProjectLibrary.root
	ProjectLibrary.root = "/nonexistent_lothal_dir/builds"
	ds.open_open_dialog()
	btn = null
	for b in ds.file_bar.recent_buttons:
		if b is Button and String(b.get_meta("file", "")) == "copy one.lothaldesign":
			btn = b
	if btn != null:
		btn.pressed.emit()
	ProjectLibrary.root = real_root
	out.append(TestResult.new("a copy that cannot be written stops the open and says so",
		btn != null and String(ds.session.selection["battery"]) == battery_before and ds.file_bar.dialog_open(),
		str(ds.session.selection["battery"])))

	# Names: a kept copy re-opened and changed to another class does not carry the old class into the new build.
	shell.container.project.name = "Untitled build 1 (5\")"
	var before2 := _build_files()
	shell.back_to_class_picker()
	shell.class_picker.show_class("heavy_lift_x8")
	shell.class_picker.choose()
	var added2 := _new_files(before2)
	out.append(TestResult.new("after a class change the new build has no old-class suffix",
		shell.container.project.name == "Untitled build 1", shell.container.project.name))
	var kept2: Project = ProjectContainer.open(added2[0]).project if added2.size() == 1 else null
	out.append(TestResult.new("and the kept copy is named once for the class it was",
		kept2 != null and kept2.name == "Untitled build 1 (5\")", kept2.name if kept2 != null else "no copy"))
	for f in added2:
		_rm(f)
	# A kept copy that was opened and changed to another class: the new drone does not take the "(before opening ...)" label.
	shell.container.project.name = "Untitled build 2" + DesignApp.KEPT_BEFORE_OPEN
	var before3 := _build_files()
	# (an untouched seed is not kept, so give the build something of the builder's)
	shell.design_space.session.selection["battery"] = String(DroneClass.parts_for("four_inch")["battery"])
	shell.design_space.session.changed.emit()
	shell.back_to_class_picker()
	shell.class_picker.show_class("six_inch")
	shell.class_picker.choose()
	var added3 := _new_files(before3)
	out.append(TestResult.new("a class change on an opened kept copy: the new drone is plain \"Untitled build 2\" (%s)" % shell.container.project.name,
		shell.container.project.name == "Untitled build 2", shell.container.project.name))
	var kept3: Project = ProjectContainer.open(added3[0]).project if added3.size() == 1 else null
	out.append(TestResult.new("and the label stays on the kept copy",
		kept3 != null and kept3.name.begins_with("Untitled build 2" + DesignApp.KEPT_BEFORE_OPEN), kept3.name if kept3 != null else "no copy"))
	for f in added3:
		_rm(f)
	_rm(path)
	_rm(copy_path)
	shell.free()
	for f in DirAccess.get_files_at(DesignFile.dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DesignFile.dir + "/" + f))
	DesignFile.dir = saved_dir
	return out


## Screen test item 10: after reopening, the title beside the file buttons read "Untitled" next to the project name "Bolt test" (the Design Space is
## built first, and the shell hands it the project's name afterwards). Save as, close, reopen, three times over: the title is the project's name each
## time, and a project with no name of its own still reads Untitled.
static func run_title_after_reopen() -> TestResult:
	var shell := DesignApp.new()
	shell.new_project()
	var path := shell.container.path
	var seen: Array[String] = []
	var ds := shell.show_design_space()
	ds.save_design("Bolt test")
	shell._on_autosave_tick()
	var original_path := path
	path = shell.container.path   # Save as started a new project: that is the one named "Bolt test"
	for i in 3:
		shell.back_to_class_picker()
		shell._on_project_action("projects")
		shell.open_project(path)
		ds = shell.show_design_space()
		seen.append(ds.file_bar.name_label.text)
	var blank := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var blank_text := blank.file_bar.name_label.text
	blank.free()
	_rm(path)
	_rm(original_path)
	shell.free()
	return TestResult.new("after save-as, close and reopen (three times) the title beside the file buttons is the project's name, never Untitled; a nameless design still says Untitled",
		seen == ["Bolt test", "Bolt test", "Bolt test"] and blank_text == "Untitled", "%s / blank '%s'" % [str(seen), blank_text])
