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
	shell.container.project.parts["battery"] = String(DroneClass.parts_for("six_inch")["battery"])
	shell.container.project.harness = {"main_lead_awg": 10, "capacitor_id": "cap_1000uf_63v"}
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
