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
	_rm(path)
	shell.free()
	return results


static func _rm(path: String) -> void:
	if path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
