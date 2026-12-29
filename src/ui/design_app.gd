class_name DesignApp
extends Control
## THE APPLICATION ROOT: the Design Space and the screens around it, in one language.
##
## Boot lands on the Projects screen; a project opens onto the class picker (new) or the Design
## Space (existing); "Fly it" takes the design into the simulator; the DS "..." menu is the door to
## every other room (setup pages, the benches, Studio, the Field, the Mission picker, Projects).
## Every one of those is a Design Space screen: `LothalTheme` tokens, `DsUi` controls, drawers.
##
## It replaced the old glass shell, its dock, its room menu and the eight-tab shell (R9). What survived of them is the
## project lifecycle (open, adopt, autosave, disk changes), the hand-over of the design to the
## simulator and the Field, and the printed-part export. What did not: the system dropdown, the
## bottom dock, the part rail and inspector, the page bar, the finder and the Lab stage. The
## `LabScreen` still exists as the headless model every room reads (`rooms.lab`): it holds the
## catalog, the build and the sheets, and its own viewport is never shown.
##
## Built in code, not in a scene: hand-placed UI does not survive version control (architecture.md).

## The layer the app's floating screens ride on; the sim's HUD has a layer of its own above the tree.
const TOGGLE_LAYER := 10
const AUTOSAVE_SECONDS := 1.0
const EXPORT_DIRECTORY := "user://exports"

var rooms: RoomHost
var lab: LabScreen:
	get:
		return rooms.lab if rooms != null else null
var container: ProjectContainer
var printed_export_dir: String = EXPORT_DIRECTORY
var last_printed_export_summary := ""
## Categories whose saved part the catalog does not know: {category: [saved id, the rail id at that moment]}.
var _kept_missing: Dictionary = {}
## The line said when apply_project kept a part the catalog does not know; "" when none.
var missing_notice := ""
var open_folder_after_export := true
var printed_divergence: Array = []
var projects_screen: ProjectsScreen
var class_picker: ClassPicker
var _class_picker_layer: CanvasLayer
var _picker_new_path := ""
## The label a build carries when it was kept before a saved design replaced it (the kept copy only).
const KEPT_BEFORE_OPEN := " (before opening a saved design)"
var design_space: DesignSpace
var _design_space_layer: CanvasLayer
var settings: AppSettings
var _autosave: Timer
var _open_dialog: FileDialog
var _sheet_dialog: FileDialog
var _field: FieldSystem
## The Setup pages (the lab's sheets in a Design Space frame) and the layer they ride on.
## What the last status message said; a message also shows as a toast.
var _status_text := ""
var _toast: DsToast
var _toast_layer: CanvasLayer
## The room the away bar is standing over ("" when the design is up).
var away_room := ""
## True when this is the running scene: opening a project then lands on its Design Space.
var interactive := false


func _init(p_catalog: PartsCatalog = null, p_tweaks: AssemblyTweaks = null,
		p_pack_charge: PackCharge = null) -> void:
	theme = LothalTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	anchor_right = 1.0
	anchor_bottom = 1.0
	settings = AppSettings.load_from()
	container = ProjectContainer.make(ProjectLibrary.starting_project())
	var catalog := p_catalog if p_catalog != null else PartsCatalog.load_with_custom()
	rooms = RoomHost.new(catalog, p_tweaks, p_pack_charge)
	add_child(rooms)
	# Keep / Reprint on a "Printed before" finding are wired here, not in _ready: an app a test builds
	# outside a tree never runs _ready, and its panel buttons must still reach these two handlers.
	lab.print_panel.divergence_kept.connect(keep_divergence)
	lab.print_panel.divergence_reprint_requested.connect(reprint_part)
	_build_update_notice()
	_build_field()
	_build_projects_screen()
	_build_toast()


func _ready() -> void:
	if get_tree() != null and get_tree().root != null and settings != null:
		get_tree().root.content_scale_factor = settings.ui_scale
	# The lab's own stage is never shown: the Design Space is the stage.
	_hide_lab_stage()
	lab.battery_details.fit_to_content()

	_autosave = Timer.new()
	_autosave.wait_time = AUTOSAVE_SECONDS
	_autosave.timeout.connect(_on_autosave_tick)
	add_child(_autosave)
	_autosave.start()

	_open_dialog = FileDialog.new()
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_open_dialog.filters = PackedStringArray(["*.%s ; Lothal drone" % ProjectContainer.EXTENSION])
	_open_dialog.current_dir = ProjectSettings.globalize_path(ProjectLibrary.DIR)
	_open_dialog.file_selected.connect(open_project)
	add_child(_open_dialog)
	_sheet_dialog = FileDialog.new()
	_sheet_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_sheet_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_sheet_dialog.filters = PackedStringArray(["*.%s ; Build sheet" % DesignBuildSheet.EXTENSION])
	_sheet_dialog.file_selected.connect(export_build_sheet)
	add_child(_sheet_dialog)

	# THE APP OPENS ON THE PROJECTS SCREEN, only when it is the running scene: an app a test
	# constructs is not, and keeps the resume-or-adopt behaviour every suite is written against.
	var boot_to_projects := get_tree() != null and get_tree().current_scene == self
	interactive = boot_to_projects
	var resumed := false
	for path in ([] if boot_to_projects else settings.existing_recent_projects()):
		open_project(path)
		if container.path == path:
			resumed = true
			break
	if not resumed and not boot_to_projects:
		adopt(container.project)
	for picker in [lab.picker, lab.motor_picker, lab.propeller_picker, lab.battery_picker,
			lab.esc_picker, lab.fc_picker]:
		picker.part_selected.connect(func(_part: Dictionary) -> void: _refresh_status())
	for rail in lab.component_rails():
		rail.components_changed.connect(_refresh_status)
	lab.propeller_details.guard_changed.connect(func(_guard_id: String) -> void: _refresh_status())
	lab.motor_details.mount_changed.connect(func(_mount_id: String) -> void: _refresh_status())
	lab.tune_panel.tune_changed.connect(_refresh_status)
	lab.print_panel.export_requested.connect(_on_printed_export_requested)
	lab.motor_details.mount_stl_requested.connect(_on_mount_stl_requested)
	lab.propeller_details.guard_stl_requested.connect(_on_guard_stl_requested)
	if boot_to_projects:
		_clear_project()


## The lab's viewport (its 3D stage) never shows: the Design Space is the stage.
func _hide_lab_stage() -> void:
	var viewport_container := lab.viewport().get_parent()
	if viewport_container is Control:
		(viewport_container as Control).visible = false
	lab.rails().visible = false
	lab.panels.visible = false


func _build_projects_screen() -> void:
	projects_screen = ProjectsScreen.new(rooms.catalog_for_lab())
	projects_screen.visible = false
	projects_screen.new_requested.connect(new_project)
	projects_screen.open_requested.connect(func() -> void: _open_dialog.popup_centered_ratio(0.6))
	projects_screen.project_chosen.connect(open_project)
	projects_screen.project_deleted.connect(func(gone: String) -> void:
		settings.forget_project(gone)
		settings.save())
	add_child(projects_screen)


func _build_toast() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = TOGGLE_LAYER + 20
	add_child(_toast_layer)
	_toast = DsToast.new()
	_toast.offset_left = 24
	_toast.offset_top = 64
	_toast_layer.add_child(_toast)


## What the last message said (a status line is a toast now).
func status_text() -> String:
	return _status_text


func _say(text: String, warn := false) -> void:
	_status_text = text
	if _toast != null and text != "":
		_toast.say(text, warn)


func _refresh_status() -> void:
	_sync_project()


func projects_shown() -> bool:
	return projects_screen != null and projects_screen.visible


## The Flights drawer (Studio) over the design. From the sim or Field it comes back to the design first,
## so a landing can offer "open the flight you just flew" with one call.
func open_flights() -> bool:
	if design_space == null:
		return false
	if away_from_design():
		back_to_drone_from_room()
	design_space.open_flights()
	return true


## The bar that says a newer Lothal exists, and the link out to us.
##
## Both come straight from the old shell, and both ride the toggle's CanvasLayer for the reason the
## toggle does: Sim's HUD is on a layer of its own and would draw over anything in the ordinary
## tree. An update bar that only appeared in the garage would be a bar most people never see.
func _build_update_notice() -> void:
	var layer := CanvasLayer.new()
	layer.layer = TOGGLE_LAYER
	add_child(layer)

	var notice := UpdateNotice.new(LothalVersion.MANIFEST_URL)
	notice.theme = LothalTheme.get_theme()
	notice.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	notice.anchor_top = 1.0
	notice.anchor_right = 1.0
	notice.anchor_bottom = 1.0
	notice.offset_top = -UpdateNotice.BAR_HEIGHT
	layer.add_child(notice)


## The Field room (F10). Built hidden and shown with its system, the way the plan editor is, rather
## than opened on request the way the blade and harness designers are — because there is nothing to
## pick here: choosing Field IS asking to look at the field.
##
## THE THREE LIBRARIES ARE THE SHELL'S, not copies. `RoomHost` holds one of each for the session
## precisely so the garage and the field cannot come to disagree about where the builder is, and a
## room that loaded its own would be a second opinion that saves over the first.
func _build_field() -> void:
	# THE BUILD IS HANDED OVER for exactly one reason — a ring smaller than the aircraft that has
	# to fly through it is impossible, and that is a comparison of two known dimensions. It is also
	# what the footprint on the ground is drawn at. This room changes nothing about it.
	_field = FieldSystem.new(
		rooms.site_library, rooms.course_library, rooms.conditions_library,
		rooms.lab.current_build())
	_field.name = "Field"
	_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	_field.anchor_right = 1.0
	_field.anchor_bottom = 1.0
	# Clear of the floating chrome on three sides. The right edge runs to the margin rather than
	# stopping short of `INSPECTOR_WIDTH`, because this room brings its own three panels — the
	# shell's inspector comes down for it, the way it does for Airframe.
	_field.offset_left = 0
	_field.offset_right = 0
	_field.offset_top = AWAY_BAR_ROOM
	_field.offset_bottom = 0
	_field.visible = false
	_field.selection_changed.connect(_on_field_selection_changed)
	# AND EVERY EDIT MOVES THE GARAGE (F11). Editing the field changes what the aircraft next door
	# CAN DO: without this the builder types 3500 m, walks back to the garage and reads a
	# thrust-to-weight for a place they are not. The old field editor carried this wiring on
	# `RoomHost`; the authoring moved, so the wiring moved with it rather than being left behind.
	_field.course_changed.connect(_on_field_course_changed)
	_field.edit_world_requested.connect(open_world_editor)
	add_child(_field)


## The Field room, for the capture tooling and for a test — `workbench()`'s posture and its reason.
func field_room() -> FieldSystem:
	return _field


## A different site or course picked in the Field room, so the GARAGE'S AIR MOVES WITH IT.
##
## This is the §3.1 rule the whole plan is built on, wired: the air the garage quotes is the air of
## the place the selected course is laid out in. Asked of `RoomHost`, which owns that answer, rather
## than composed here — two spellings of "where are we" is how the two come to disagree.
## An edit in the Field room. The air AND the weather, because this room switches both: a builder
## who picks a hotter day and walks back must see that day's numbers, not the ones Lab opened with.
func _on_field_course_changed() -> void:
	if lab != null:
		lab.set_air(rooms.air_of_selected_course())
		lab.set_conditions(rooms.conditions_library.selected())
	_refresh_status()


func _on_field_selection_changed() -> void:
	if lab != null:
		lab.set_air(rooms.air_of_selected_course())
	_refresh_status()


## The propulsion exports. Both land in the same `user://exports` folder `FrameWorkbench` writes
## to and both open it afterwards, on that room's own argument: a file you cannot find has not been
## exported. The path is in the status line too, because `OS.shell_open` does nothing headless.
func _on_mount_stl_requested(motor: Dictionary) -> void:
	if container == null:
		return
	# The stack on the AIRCRAFT, not a fresh one built from the same parts. It already carries the
	# builder's assembly tweaks — the pad thickness and the shim stack — and rebuilding it here
	# would be a second construction that could silently disagree with the one on screen about
	# exactly the two numbers a fit check is asked about.
	var mesh: MotorMesh = lab.airframe.motor_meshes.get(MotorLayout.MOTOR_NAMES[0])
	if mesh == null:
		return
	var solid_name := _safe_export_name(String(motor.get("part_id", "motor")) + "-mount")
	var path := "%s/%s.stl" % [EXPORT_DIRECTORY, solid_name]
	var ctx := _export_ctx()
	ctx.motor_mesh = mesh
	_report_op(Ops.run("export_mount_stl", ctx, {"path": path}), path)


func _on_guard_stl_requested(guard_id: String) -> void:
	if guard_id == "":
		return
	# PG1: the ring is sized to the open drone's prop, the radius the Printed room's dispatcher
	# passes, so the two doors to this export still write the same bytes.
	var solid_name := _safe_export_name(guard_id)
	var path := "%s/%s.stl" % [EXPORT_DIRECTORY, solid_name]
	_report_op(Ops.run("export_printed_stl", _export_ctx(), {"part_id": PrintedParts.PROP_GUARD, "guard_id": guard_id, "path": path}), path)


## The Printed room's Export buttons. Each id routes into the export that already exists for that
## part — the prop guard goes through the same handler Propulsion's own button uses, so there is one
## guard export and two doors to it, never two exports.
func _on_printed_export_requested(part_id: String) -> void:
	if part_id == PrintedParts.PROP_GUARD:
		_on_guard_stl_requested(lab.propeller_details.guard_id())
		return
	# Every generated part goes through the one dispatcher the whole-room export uses, on the build WITH
	# the assembly on it: the camera mount prints at the Camera tilt, which `current_build()` alone lacks.
	var solid := PrintedParts.solid_for(lab.build_with_open_harness(), part_id)
	if not bool(solid["ok"]):
		_report_export({"ok": false, "reason": String(solid["reason"])}, "")
		return
	var path := printed_export_dir.path_join("%s.stl" % _safe_export_name(String(solid["solid_name"])))
	_report_op(Ops.run("export_printed_stl", _export_ctx(), {"part_id": part_id, "path": path}), path)


## The command layer's context for an export from this window: the open drone's session and file, and the Lab's own Build
## (with the open harness), so what is written is what the room shows.
func _export_ctx() -> OpCtx:
	# From the project (just synced from the Lab), not the Design Space's session: the Lab's printing block is what the
	# Printed room exports from. The records are handed to the session too (`_keep_records`) so its next sync keeps them.
	var ctx := OpCtx.for_project(container.project, rooms.catalog_for_lab())
	ctx.container = container
	ctx.build = lab.build_with_open_harness()
	return ctx


## The Design Space's own session learns of the records an export just put in the project, or its next sync would drop them.
func _keep_records(records: Array) -> void:
	if design_space == null or design_space.session == null:
		return
	for record in records:
		Ops.run("add_print_record", design_space.op_ctx(), {"record": record})


## An export op's reply, said the way `_report_export` says a StlWriter report.
func _report_op(done: Dictionary, path: String) -> void:
	_report_export({"ok": bool(done["ok"]), "reason": String(done.get("error", "")).trim_prefix("NOT EXPORTED: ")}, path)


## "Export printed parts…" — every part this drone prints, written to the exports folder AND into the
## drone's own file under printed/, each with a print record (printed-room PR4). A refused part is
## named and refuses only itself. The container is written at once when it has a home, so the record of
## a print does not wait for the next autosave; a container with no path (a test's) writes nothing.
func export_printed_parts() -> Dictionary:
	if container == null or lab == null:
		return {}
	_sync_project()
	var done := Ops.run("export_printed_parts", _export_ctx(), {"dir": printed_export_dir})
	if not done["ok"]:
		_say("NOT EXPORTED — %s" % String(done["error"]), true)
		return {}
	_keep_records(done["records"])
	var result := {"written": done["records"], "refused": done["refused"], "summary": done["summary"]}
	if not (result["written"] as Array).is_empty() and container.path != "":
		_save_container(true)
	last_printed_export_summary = String(result["summary"])
	_say(last_printed_export_summary)
	return result


## Writes the Design Space's build sheet to `path` (the Save dialog's choice). False, said out loud, when there is
## no design open or the file cannot be written.
func export_build_sheet(path: String) -> bool:
	if container == null or design_space == null:
		return false
	var done := Ops.run("export_build_sheet", _export_ctx(), {"path": path})
	var ok: bool = done["ok"]
	_say("Wrote %s" % path if ok else "NOT EXPORTED — the build sheet could not be written to %s" % path, not ok)
	return ok


## Says what happened, and says it the way `StlWriter` said it. A refusal names the part and the
## reason — "the surface is not closed", "the solid is inside out" — rather than "export failed",
## because the first is something a builder can report and the second is not.
func _report_export(result: Dictionary, path: String) -> void:
	if bool(result["ok"]):
		_say("Wrote %s" % ProjectSettings.globalize_path(path))
		if open_folder_after_export:
			OS.shell_open(ProjectSettings.globalize_path(path.get_base_dir()))
	else:
		_say("NOT EXPORTED — %s" % String(result["reason"]), true)


## One spelling of a safe file name, shared with PrintedExport so a part exported from its button and
## from the project menu lands under the same name.
static func _safe_export_name(text: String) -> String:
	return PrintedExport.safe_name(text)


## What the bottom-left strip reads: the focused system, and how many systems have been DECIDED.
##
## Decided, not scored. §9 forbids an aggregate quality score and the ring is deliberately "how much
## you have decided", not "how good the drone is" — so this counts slots that hold a choice and says
## nothing whatever about whether the choice is good. A system with no model can never be decided,
## which is why the figure starts at five of nine rather than at zero.
##
## **Today it is constant at five of nine, and that is worth saying rather than hiding.** Every rail
## opens on a selection and none can be cleared, so all six modelled systems are decided from the
## first frame and the arc never moves. I expected Video to make it live — a whoop publishes no
## camera or VTX bay — but the picker keeps its ids regardless of the frame, so `selection()` never
## returns an empty one. Checked, not assumed.
##
## Left in anyway, because the ring is a slot in the frame and a frame is what this file is. What it
## must NOT become is a number that looks live and is not: when the four unmodelled systems arrive
## the arc starts moving on its own, and until then this comment is the honest label.
## Keep (PR7): acknowledges the finding for `part_id` in this drone's printing block, writes the drone
## when it has a home, and checks again. The record stays.
func keep_divergence(part_id: String) -> void:
	for finding in printed_divergence:
		if String(finding["part"]) == part_id:
			PrintedDivergence.acknowledge(lab.printing, finding)
	_sync_project()
	if container != null and container.path != "":
		_save_container(true)
	_report_printed_divergence()


## Reprint (PR7): re-exports only `part_id` through the shared export, appending its record, writes the
## drone when it has a home, and checks again.
func reprint_part(part_id: String) -> void:
	if container == null or lab == null:
		return
	_sync_project()
	var done := Ops.run("export_printed_part", _export_ctx(), {"part_id": part_id, "dir": printed_export_dir})
	if bool(done["ok"]):
		_keep_records([done["record"]])
	if bool(done["ok"]) and container.path != "":
		_save_container(true)
	_report_printed_divergence()
	if not bool(done["ok"]):
		_say("NOT REPRINTED — %s" % String(done["error"]).trim_prefix("NOT EXPORTED: "), true)


## The Open dialog chose another drone: the open one is written first (as Projects always did), then the whole project
## is swapped in, class included (`open_project` rebuilds the Design Space from `DesignSession.from_project`).
func _open_project_from_design(path: String) -> void:
	if path == "" or (container != null and path == container.path):
		return
	_on_autosave_tick()
	open_project(path)


## "Save as" under a NEW name: the open project stays as it is, under its own name, and a new project of that name starts from the design on
## screen (a Duplicate with the name you gave) and becomes the open one. The Projects list then holds both. It used to RENAME the open project,
## which took the old name out of the list; the name typed is the new project's name everywhere (Projects, the Open list, the title).
## A build with no file yet (nothing to keep) simply takes the name.
func _on_design_named(new_name: String, save_as := true) -> void:
	if container == null or container.project.name == new_name:
		return
	if container.path == "" or not save_as:
		if Ops.run("rename_project", OpCtx.for_project(container.project), {"name": new_name})["ok"]:
			_sync_design_space()
			if container.path != "":
				_save_container(true)
		return
	_on_autosave_tick()   # the project being left is on disk as it stands, under its own name
	var done := Ops.run("duplicate_project", OpCtx.for_project(container.project), {"name": new_name})
	if not done["ok"]:
		_refresh_status()
		return
	var copy: Project = done["_project"]
	container = ProjectContainer.make(copy)
	container.write(String(done["path"]))
	if lab != null:
		lab.drone_name = new_name
	_remember(container.path)
	_refresh_status()


## The Design Space is about to replace its build with a saved design: the open build is kept as its own project first
## (the same copy a class change keeps). {ok, reason}; a failed copy stops the open.
func _keep_before_open() -> Dictionary:
	if container == null:
		return {"ok": true, "reason": ""}
	_sync_design_space()
	var kept := keep_build(KEPT_BEFORE_OPEN)
	if kept["ok"] and String(kept["path"]) != "":
		_say("Your build was kept as its own project: %s." % ProjectContainer.open(String(kept["path"])).project.name)
	return kept


## Rename is ProjectChip's own; everything else lands here.
func _on_project_action(action_id: String) -> void:
	match action_id:
		"new":
			new_project()
		"duplicate":
			var copy := Ops.run("duplicate_project", OpCtx.for_project(container.project, rooms.catalog_for_lab()), {})
			if copy["ok"]:
				adopt(copy["_project"])
		"open":
			_open_dialog.popup_centered_ratio(0.6)
		"export_printed":
			export_printed_parts()
		"export_build_sheet":
			_sheet_dialog.current_dir = ProjectSettings.globalize_path(ProjectLibrary.DIR)
			_sheet_dialog.current_file = DesignBuildSheet.default_name(container.project.name)
			_sheet_dialog.popup_centered_ratio(0.6)
		"reveal":
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(
				container.path if container.path != "" else ProjectLibrary.DIR))
		"delete":
			# The container is moved to the app's trash, not unlinked — §10 of the projects design,
			# and the reason there is no confirmation dialog. Nothing replaces it: the app closes
			# the drone and shows the empty state, because a delete that handed you a fresh
			# "Untitled build" in the same second looked exactly like a delete that did nothing.
			var gone := container.path
			if gone != "":
				Ops.run_on_file("delete_project", OpCtx.for_file(gone, ProjectLibrary.root, CustomParts.SAVE_PATH, null, false))
				settings.forget_project(gone)
				settings.save()
			_clear_project()
		"projects":
			# Saves first, then closes: the drone is on disk and the table shows it as just edited.
			_on_autosave_tick()
			_clear_project()
		"rename":
			pass
		_:
			push_warning("project action '%s' is not built yet" % action_id)


## New drone: the one path both New entries (the chip and the projects screen) take.
##
## The drone is adopted FIRST — written before it is shown, see `adopt` — as the 5" starting build,
## and the class picker goes up over it. Choosing a class rewrites that same project's parts and
## class; dismissing the picker leaves the 5" starting build with no class chosen. Either way there
## is exactly one new file, and no window of time in which the new drone exists only in memory.
func new_project() -> void:
	var made := Ops.run("create_project", OpCtx.for_file("", ProjectLibrary.root, CustomParts.SAVE_PATH, rooms.catalog_for_lab(), false), {})
	var fresh := ProjectContainer.open(String(made.get("path", ""))) if made["ok"] else null
	adopt(fresh.project if fresh != null else ProjectLibrary.starting_project())
	_picker_new_path = container.path
	show_class_picker()


## Puts the class picker up, over everything including the dock (its own CanvasLayer, above the
## dock's), because nothing behind it is meant to be used until a class is chosen.
func show_class_picker() -> ClassPicker:
	_close_class_picker()
	_class_picker_layer = CanvasLayer.new()
	_class_picker_layer.name = "ClassPickerLayer"
	_class_picker_layer.layer = TOGGLE_LAYER + 5
	add_child(_class_picker_layer)
	class_picker = ClassPicker.new(rooms.catalog_for_lab())
	class_picker.class_chosen.connect(choose_class)
	class_picker.dismissed.connect(_on_picker_dismissed)
	_class_picker_layer.add_child(class_picker)
	return class_picker


## Esc on the picker: it closes, and a Design Space waiting behind it comes back as it was.
##
## Back / Esc on the picker of a NEW drone (no class chosen yet) abandons it: the just-written
## starting file is removed, not trashed (nothing in it was ever the builder's work), and the
## projects screen comes back. Over a Design Space it just returns there.
func _on_picker_dismissed() -> void:
	_close_class_picker()
	if _picker_new_path != "" and container != null and container.path == _picker_new_path \
			and container.project.drone_class == "":
		var gone := _picker_new_path
		_picker_new_path = ""
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gone))
		_clear_project()
		return
	_picker_new_path = ""
	_set_design_space_shown(true)


func _set_design_space_shown(shown: bool) -> void:
	if _design_space_layer != null:
		_design_space_layer.visible = shown
	if design_space != null:
		design_space.visible = shown
		design_space.set_active(shown)


## Back from the Design Space: the picker goes up over it with the current class on show. The
## Design Space is only hidden, so Esc on the picker returns to it unchanged.
func back_to_class_picker() -> ClassPicker:
	if design_space == null:
		return null
	var id := design_space.session.drone_class
	_set_design_space_shown(false)
	var picker := show_class_picker()
	picker.show_class(id)
	return picker


## Writes the chosen class into the open project, fits its parts on the rails and saves.
##
## A build the builder changed is first kept as a project of its own (`keep_build`). If that copy cannot be written the
## class is NOT changed: nothing is lost silently, and the status line says why.
func choose_class(class_id: String) -> bool:
	if container != null:
		_sync_design_space()
		var kept := keep_build(" (%s)" % _class_name(container.project.drone_class))
		if not kept["ok"]:
			_say(String(kept["reason"]), true)
			return false
	if container == null:
		return false
	# A NEW drone (from New): once its class is chosen the short goals form goes up over its Design Space (frame work item 16).
	var starting := _picker_new_path != "" and container.path == _picker_new_path
	var old_name := container.project.name
	var old_suffix := " (%s)" % _class_name(container.project.drone_class)
	if not Ops.run("set_drone_class", OpCtx.for_project(container.project, rooms.catalog_for_lab()), {"drone_class": class_id})["ok"]:
		return false
	# The kept copy carries the old class in its name; the new build does not (a copy re-opened and changed again
	# would otherwise carry "(5")" into an X8).
	# The same goes for "(before opening a saved design)": that label belongs on the kept copy only, so a copy that was opened
	# and then changed to another class does not hand its label to the new drone.
	if container.project.name == old_name:
		var fresh_name := old_name
		var trimmed := true
		while trimmed:
			trimmed = false
			for tail in [old_suffix, KEPT_BEFORE_OPEN]:
				if tail != " ()" and fresh_name.length() > tail.length() and fresh_name.ends_with(tail):
					fresh_name = fresh_name.trim_suffix(tail)
					trimmed = true
		container.project.name = fresh_name
	apply_project(container.project)
	container.write(container.path)
	_refresh_status()
	_picker_new_path = ""
	_close_class_picker()
	show_design_space()
	if starting and design_space != null and GoalStrip.plant != "no_start_form":
		design_space.open_goals_form()
	return true


static func _class_name(class_id: String) -> String:
	return String(DroneClass.by_id(class_id).get("name", class_id))


## A class change rewrites the open project's parts, harness, tune and the rest (and the autosave then writes them over the
## file), so a build the builder has changed is first written out as a project of its own, named for the class it was, and
## shown in the Projects list: the way back. An untouched seed (nothing changed since the class put it there) is not worth a
## file and is not kept; a project with no class yet has nothing of the builder's. Returns the path kept, "" when none was.
func keep_build_before_class_change() -> String:
	var kept := keep_build(" (%s)" % _class_name(container.project.drone_class))
	return String(kept.get("path", ""))


## Writes the open build out as a project of its own before something replaces it (a class change, opening a saved design).
## `suffix` is added to its name. {ok, path, reason}: `ok` is false ONLY when a copy was needed and could not be written;
## nothing to keep (untouched seed, no class yet) is ok with an empty path.
func keep_build(suffix: String) -> Dictionary:
	var project := container.project
	if project.drone_class == "":
		return {"ok": true, "path": "", "reason": ""}
	var seeded := DroneClass.starting_project(project.drone_class, project.name)
	if (project.to_dict()["decisions"] as Dictionary) == (seeded.to_dict()["decisions"] as Dictionary):
		return {"ok": true, "path": "", "reason": ""}
	var keep := Project.from_dict(project.to_dict())
	if keep == null:
		return {"ok": false, "path": "", "reason": "Could not keep your current build as a copy, so nothing was changed."}
	keep.project_id = ProjectSchema.new_id()
	var base := project.name
	var own := " (%s)" % _class_name(project.drone_class)
	if suffix == own:
		base = base.trim_suffix(own)
	# A kept copy that is kept again must not stack its label ("... (before opening a saved design) (before opening ...)").
	while base.ends_with(suffix):
		base = base.trim_suffix(suffix)
	keep.name = base + suffix
	keep.touch()
	ProjectLibrary.ensure_dir()
	var path := ProjectLibrary.path_for(keep)
	if not ProjectContainer.make(keep).write(path):
		return {"ok": false, "path": "", "reason": "Could not write a copy of your current build, so nothing was changed. Check the builds folder is writable."}
	return {"ok": true, "path": path, "reason": ""}


## The Design Space over everything, on the open project's drone (its own CanvasLayer, like the picker).
func show_design_space() -> DesignSpace:
	_close_design_space()
	if container == null:
		return null
	_design_space_layer = CanvasLayer.new()
	_design_space_layer.name = "DesignSpaceLayer"
	_design_space_layer.layer = TOGGLE_LAYER + 5
	add_child(_design_space_layer)
	var opened := DesignSession.from_project(container.project)
	PushCases.bind_store(opened.set_push_state, opened.push_state())   # the Arms tab's chosen case rides this project's file
	CrashCases.bind_crash_store(opened.set_crash_state, opened.crash_state())   # and the crash block's typed crush distance
	design_space = DesignSpace.new(opened, rooms.catalog_for_lab())
	design_space.project_name = container.project.name
	design_space.refresh_identity()
	# A project the builder already changed is a saved project; an untouched one is the class seed.
	var seed_parts := DroneClass.parts_for(container.project.drone_class)
	for category in seed_parts:
		if category == "frame" and DroneClass.is_own_frame(container.project.drone_class, String(container.project.parts.get(category, ""))):
			continue
		if String(container.project.parts.get(category, "")) != String(seed_parts[category]):
			design_space.design_source = "saved project"
			design_space.refresh_identity()
			break
	# Esc at the top of the Design Space (nothing selected, no dialog) is deliberately NOT wired to close it: closing
	# left an empty grey window with nothing to click back to. The drone view is the top; Projects is its own button.
	# (`dismissed` is still emitted, and has no listener here.)
	design_space.back_requested.connect(back_to_class_picker)
	design_space.projects_requested.connect(func() -> void: _on_project_action("projects"))
	design_space.fly_requested.connect(_on_fly_requested)
	design_space.field_requested.connect(open_field_from_design)
	design_space.mission_requested.connect(open_mission_picker)
	design_space.current_project = func() -> String: return container.path if container != null else ""
	design_space.project_open_requested.connect(_open_project_from_design)
	design_space.keep_before_open = _keep_before_open
	design_space.save_in_place = save_project_now
	design_space.project_name_given.connect(_on_design_named)
	design_space.project_deleted.connect(func(gone: String) -> void:
		settings.forget_project(gone)
		settings.save())
	_design_space_layer.add_child(design_space)
	design_space.migrate_old_drafts()
	return design_space


## The Mission picker's Watch: the shell re-emits it (for observers) and itself takes the design into
## the sim and starts the watched flight (`watch_mission_from_design`).
signal mission_watch_requested(opts: Dictionary)


var world_editor: WorldEditor


var mission_picker: MissionPicker


var _pickers_layer: CanvasLayer


## One overlay layer for the Mission picker and World editor, made on first use.
func _pickers_overlay() -> CanvasLayer:
	if _pickers_layer == null:
		_pickers_layer = CanvasLayer.new()
		_pickers_layer.name = "PickersLayer"
		_pickers_layer.layer = TOGGLE_LAYER + 8
		add_child(_pickers_layer)
	return _pickers_layer


## Field room's Edit world: one WorldEditor, reused, loaded with that world (a copy; saved back on change).
func open_world_editor(world_id: String) -> bool:
	if _field == null or _field.worlds == null:
		return false
	var w := _field.worlds.world(world_id)
	if w == null:
		return false
	if world_editor != null:
		_pickers_overlay().remove_child(world_editor)
		world_editor.queue_free()
	world_editor = WorldEditor.new(WorldEditModel.new(w))
	world_editor.set_meta("world_id", world_id)
	world_editor.changed.connect(func(edited: World) -> void:
		var ctx := OpCtx.for_file("", ProjectLibrary.root, CustomParts.SAVE_PATH, null, false)
		ctx.worlds = _field.worlds
		ctx.worlds_dir = _field.worlds_dir
		Ops.run("save_world", ctx, {"document": edited.to_data()}))
	var layer := _pickers_overlay()
	layer.add_child(world_editor)
	world_editor.show()
	return true


## The Design Space's Mission button: one MissionPicker for the open design, reused.
func open_mission_picker() -> bool:
	if design_space == null:
		return false
	if mission_picker == null:
		mission_picker = MissionPicker.new()
		mission_picker.watch_requested.connect(func(opts: Dictionary) -> void:
			mission_watch_requested.emit(opts)
			watch_mission_from_design(opts))
		var layer := _pickers_overlay()
		layer.add_child(mission_picker)
	mission_picker.set_session(design_space.session)
	design_space.identity_sheet.hide()
	# One left drawer at a time: the Parts list closes, and opening Parts closes the drawer.
	design_space.shelf.set_open(false)
	if not design_space.shelf.toggled.is_connected(_hide_mission_picker):
		design_space.shelf.toggled.connect(_hide_mission_picker)
	design_space.side_drawer = mission_picker
	mission_picker.show()
	return true


## "Watch it": the open design flown in view. Same door as Fly it (sync, then the sim with the
## session's Build), the Mission drawer put away, and the sim's `watch_mission` started with the
## params `MissionFlow` itself builds, so the watched result equals the headless one.
func watch_mission_from_design(opts: Dictionary) -> bool:
	if not fly_it():
		return false
	var sim = rooms.sim
	if sim == null:
		return false
	if not sim.watch_finished.is_connected(_on_watch_finished):
		sim.watch_finished.connect(_on_watch_finished)
		sim.back_to_design_requested.connect(back_to_drone_from_room)
	var started: bool = sim.watch_mission(MissionFlow.params_for(design_space.session, opts))
	if mission_picker != null:
		mission_picker.set_watching(started)
	return started


## The watched flight ended: the picker's Watch and Run are free again.
func _on_watch_finished(_result: Dictionary) -> void:
	if mission_picker != null:
		mission_picker.set_watching(false)


func _hide_mission_picker(shelf_open: bool) -> void:
	if shelf_open and mission_picker != null:
		mission_picker.hide()


func _close_design_space() -> void:
	_close_away_bar()
	if mission_picker != null:
		mission_picker.hide()
	if _design_space_layer != null:
		remove_child(_design_space_layer)
		_design_space_layer.queue_free()
	_design_space_layer = null
	design_space = null


func _close_class_picker() -> void:
	if _class_picker_layer != null:
		remove_child(_class_picker_layer)
		_class_picker_layer.queue_free()
	_class_picker_layer = null
	class_picker = null


## Takes on a new drone: gives it a home, fits it on the rails, and points the chip at it.
##
## A new project is WRITTEN BEFORE IT IS SHOWN. §5 removed the save button, and a document with no
## path cannot autosave — so a new drone that waited for a save would be the one document in the
## app whose work is lost by default, which is exactly what the save button used to prevent.
func adopt(project: Project) -> Array:
	_leave_open_build()
	ProjectLibrary.ensure_dir()
	container = ProjectContainer.make(project)
	container.write(ProjectLibrary.path_for(project))
	var missing := apply_project(project)
	_show_project()
	_remember(container.path)
	_refresh_status()
	return missing


## The Design Space on screen holds a COPY of the open build's session (harness, tune, pack plug ...). Left up when another build
## is adopted or opened, the next `_sync_design_space` (choose_class runs one first) copied the old build into the new file: a 5"
## made after an X8 came out with the X8's AS150 battery plug. So the build being left is written as it stands and its Design
## Space is closed; the new build's Design Space is made from the new build's own data.
func _leave_open_build() -> void:
	if design_space == null:
		return
	_on_autosave_tick()
	_close_design_space()


## Opens a container from anywhere on disk. Returns the categories that could not be fitted.
##
## A file that will not open leaves the drone on screen exactly as it was. The alternative — half
## adopting it and leaving the rails on the previous aircraft — would put the chip's name and the
## model on screen out of step, which is the state a builder cannot detect and cannot recover from.
func open_project(path: String) -> Array:
	if container != null and container.path != "" and container.path != path:
		_on_autosave_tick()   # the build being left is on disk as it stands, not as of the last tick
	var opened := ProjectContainer.open(path)
	if opened == null:
		push_warning("%s would not open" % path)
		return [{"category": "", "part_id": path}]
	_leave_open_build()
	container = opened
	var missing := apply_project(opened.project)
	_show_project()
	_remember(opened.path)
	_refresh_status()
	_report_printed_divergence()
	return missing


## Printed-room PR5: generates every printed part again and says which no longer match their print
## records. After `_refresh_status`, so the finding is what the status line ends up saying.
func _report_printed_divergence() -> void:
	printed_divergence = []
	if container == null or lab == null:
		return
	printed_divergence = PrintedDivergence.check(container.project, container,
		lab.build_with_open_harness())
	lab.print_panel.set_divergence(printed_divergence)
	# The Printed rows say it too (amber), and stop saying it once kept or reprinted.
	if printed_divergence.is_empty():
		return
	var lines: Array = []
	for finding in printed_divergence:
		lines.append(String(finding["message"]))
	_say(" ".join(PackedStringArray(lines)), true)


## Fits a project's parts on the rails. Whatever could not be fitted comes back named — see
## LabScreen.apply_selection, which refuses to substitute.
func apply_project(project: Project) -> Array:
	if lab == null:
		return []
	# The drawing is read NOW, before anything below moves a rail. `container` is already this
	# project, and every rail the selection moves fires `_refresh_status`, whose `_sync_project`
	# writes `lab.drawn_frame()` — still the PREVIOUS drone's frame, `{}` for a catalogue one — into
	# `project.airframe`. Read after the selection, the drawing was gone before it was applied: the
	# Lab opened on the catalogue frame and the next autosave wrote `{}` over the file. (Printing
	# and config escape this only because they reach the lab before the first rail moves.)
	var drawn := project.airframe.duplicate(true)
	# AND THE PARTS, for the same reason. `apply_selection` walks the dictionary it is handed while
	# each rail it moves fires `_sync_project` into `project.parts` — the very dictionary — so handed
	# `project.parts` itself it read back the PREVIOUS drone's ids for every category after the first
	# one that moved. Invisible while every drone opened onto the same rails; a reload of a file whose
	# battery had been changed outside (TestDiskChanges) kept the old battery on screen.
	var parts := project.parts.duplicate(true)
	# A part another process made (the MCP server writes the same custom-parts file) is not on the rails the app
	# built at start-up: re-read the store first, so a class or frame made elsewhere is picked live.
	_refresh_lab_catalog_for(parts)
	# One render of the Lab for all of the steps below, not one per step and per rail moved: each
	# render re-derives every panel's stats, and a project opened through here paid about fourteen.
	lab.begin_render_batch()
	# Printing first, so the rebuild the selection triggers already describes this drone's parts.
	lab.set_printing(project.printing)
	# Before the selection too, for the same reason printing is: the rebuild the selection triggers
	# draws the propellers, and they turn the way THIS drone is configured.
	lab.set_config(project.config)
	# And the name, for the sheet's header and its file name (C9). Set here with the rest of the
	# per-drone state, so a sheet cannot go out carrying the previously-opened drone's name.
	lab.drone_name = project.name
	var missing := lab.apply_selection(parts)
	# A part the catalog still does not know is KEPT in the project, never swapped for whatever the rail showed
	# (the rail's 5" frame on a 30" build was the bug), and said out loud.
	_kept_missing = {}
	var sel := lab.selection()
	for m in missing:
		var cat := String(m["category"])
		_kept_missing[cat] = [String(m["part_id"]), str(sel.get(cat, ""))]
	if not missing.is_empty():
		var names: Array = []
		for m in missing:
			names.append("%s \"%s\"" % [m["category"], m["part_id"]])
		missing_notice = "Not in the parts catalog, kept as saved (not swapped): %s." % ", ".join(PackedStringArray(names))
		_say(missing_notice, true)
	else:
		missing_notice = ""
	# After the selection, so the drawing lands on THIS drone's fitted frame — and always, so a drone
	# with no drawing does not inherit the previous drone's on the same catalogue frame.
	lab.set_drawn_frame(drawn)
	lab.end_render_batch()
	project.airframe = lab.drawn_frame()
	return missing


## Re-reads the custom-parts store into the Lab when `parts` names an id the Lab's catalog lacks but the store has.
func _refresh_lab_catalog_for(parts: Dictionary) -> void:
	var absent: Array = []
	for k in parts:
		var id := String(parts[k])
		if id != "" and lab.catalog.get_part(id).is_empty():
			absent.append(id)
	if absent.is_empty():
		return
	var fresh := PartsCatalog.load_with_custom()
	for id in absent:
		if not fresh.get_part(String(id)).is_empty():
			lab.reload_catalog()
			return


func _remember(path: String) -> void:
	settings.remember_project(path)
	settings.save()


## Copies the rails' selection into the document.
##
## ONE DIRECTION ONLY, and that is the honest half of the wiring: the rails are still the source of
## truth for what is fitted, and the Project follows them. The other direction — a project OPENING
## and driving the rails — is what New and Open need, and it is why those two entries are greyed
## rather than half-wired. A shell that could load a drone into the pickers would have to own what
## happens to the one already there, and that question belongs with the container.
func _sync_project() -> void:
	if container == null or lab == null:
		return
	var selection := lab.selection()
	for category in selection:
		if _kept_missing.has(category):
			var kept: Array = _kept_missing[category]
			if str(selection[category]) == String(kept[1]):
				continue   # the rail still shows what it showed when the part was not found: the saved id stands
			_kept_missing.erase(category)
		container.project.parts[category] = str(selection[category])
	# The printing block follows the lab's working copy the same way (printed-room PR0). Copied, not
	# shared, so the dirty check compares two objects rather than one object with itself.
	container.project.printing = lab.printing.duplicate(true)
	# And the config block the same way (Config C1/C3): the motor map is per drone, so it follows
	# the lab's working copy into the document rather than living anywhere global.
	container.project.config = lab.config.duplicate(true)
	# And the drawn frame (Airframe room), `{}` while the fitted frame is untouched.
	container.project.airframe = lab.drawn_frame()


## The autosave tick. Asks, rather than writes: an unchanged project costs one JSON stringify and
## one hash of the file — the hash because a file changed from outside is taken on whether or not
## anything here is unsaved (`_save_container`).
func _on_autosave_tick() -> void:
	if container == null or container.path == "":
		return
	_sync_project()
	_sync_design_space()
	_save_container()


## Cmd+S on a drone that has a file: written now, in place (`DesignSpace.save_shortcut`). False with no file to write to.
func save_project_now() -> bool:
	if container == null or container.path == "":
		return false
	_sync_project()
	_sync_design_space()
	_save_container(true)
	return true


## What the Design Space holds goes into the project: the session is a COPY (`DesignSession.from_project`),
## so without this an edit made there (a part swap, a frame edit, a tweak) reached the file only through
## Fly it, and a quit or the autosave dropped it. After `_sync_project`, whose rails are the older
## copy of the parts. The frame document goes in `Project.airframe` only when the session has one
## (a drawing of another frame is the Airframe room's and is left alone).
func _sync_design_space() -> void:
	if design_space == null or container == null:
		return
	OpCtx.sync_back(design_space.session, container.project, rooms.catalog_for_lab())   # the one copy-back, shared with the command layer


## Coming back to the window is when an outside edit is most likely to be waiting — the builder was
## in the other app making it. Taken only when nothing here is unsaved; with unsaved edits the next
## tick keeps both sides, and doing that on focus as well would only do it a second earlier.
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_IN:
		return
	if container == null or container.path == "" or lab == null:
		return
	_sync_project()
	if container.changed_on_disk() and not container.has_unsaved_changes():
		_take_disk_version()


## The one way the shell writes its drone (ProjectContainer, "THE FILE IS NOT ONLY OURS").
##
## A file that changed from outside is never written over. With nothing unsaved here the outside
## version simply wins: it is reloaded and the Lab rebuilt from it. With unsaved edits here NEITHER
## side is lost — the outside version stays the file, this app's goes to a conflict copy beside it,
## and the Lab shows the file. The other way round (keep ours, copy theirs) would put the newer,
## deliberate edit in a file nobody opens.
##
## `always` is for the writers that changed a member rather than the document — an export puts STL
## bytes in `printed/`, which `has_unsaved_changes` does not see — and wrote unconditionally before.
func _save_container(always: bool = false) -> void:
	if container.changed_on_disk():
		_take_disk_version(always)
	elif always or container.has_unsaved_changes():
		container.write()


## Reloads the drone from its file, keeping this app's unsaved edits in a conflict copy first.
##
## Read BEFORE the copy is written: a file caught half-written by whatever is changing it will not
## open, and then nothing happens at all — the file is not written over, no copy is made, and the
## next tick asks again. A copy per tick of a file mid-write would be a folder full of them.
##
## The notice goes on the status line, where the printed-divergence findings already go: the
## calmest place that is still read, and it gives way to the ordinary readout on the next change.
##
## `keep_ours` copies even when the document has nothing unsaved — `_save_container`'s `always`
## writers, whose change may be member bytes the dirty check cannot see.
func _take_disk_version(keep_ours: bool = false) -> void:
	var opened := ProjectContainer.open(container.path)
	if opened == null:
		_say("This drone's file changed outside Lothal and will not open yet.", true)
		return
	var copy := ""
	if keep_ours or container.has_unsaved_changes():
		copy = container.write_conflict_copy()
		if copy == "":
			# Our side could not be kept, so the file stays as it is and so does the Lab.
			push_warning("could not write a conflict copy beside %s" % container.path)
			return
	container = opened
	apply_project(opened.project)
	# The Design Space holds a copy of the project; left as it was, the next autosave would write that
	# copy over the outside version this just took (`_sync_design_space`). Rebuilt on the file instead.
	if design_space != null and away_room == "":
		show_design_space()
	_refresh_status()
	_report_printed_divergence()
	_say(("Changed outside Lothal — reloaded. Your edits are kept in a copy, %s" % copy.get_file())
			if copy != "" else "Changed outside Lothal — reloaded.")


## The bar over the sim and Field while the Design Space is hidden behind them.
var _sim_identity: DsDrawer


var _away_layer: CanvasLayer




## "Fly it": the build being edited in the Design Space, flown. The sim reads the old Lab's rails,
## so the design's selection (and an edited frame) is pushed into the open project, fitted on the
## rails (`apply_project`, the path Open uses) and autosaved first; then the same `rooms.show_sim()`
## the old Sim button calls. The Design Space is only hidden, so Back finds it exactly as left.
func fly_it() -> bool:
	if design_space == null:
		fly_notice = "Cannot fly: no design is open"
		return false
	if container == null:
		fly_notice = "Cannot fly: no project is open to save the design into"
		return false
	if not _sync_design_to_lab():
		fly_notice = "Cannot fly: the design could not be handed to the simulator"
		return false
	var session := design_space.session
	# The session's own Build crosses the door, not just its ids: the sim flies exactly what the
	# Design Space read out, whatever the Lab rails could or could not hold. A selection that
	# cannot be built is refused here, with the parts named, rather than flown as something else.
	var build := session.build(rooms.catalog_for_lab())
	if build == null:
		fly_notice = "Cannot fly: this design does not build"
		if not last_sync_missing.is_empty():
			fly_notice += " (missing " + ", ".join(last_sync_missing.map(
				func(m: Dictionary) -> String: return "%s %s" % [m["category"], m["part_id"]])) + ")"
		return false
	fly_notice = ""
	_enter_away()
	rooms.show_sim(build, session.selection, session.drone_class)
	return true


## Why the last `fly_it` refused, "" after a successful one.
var fly_notice := ""


## Fly it as the builder presses it: the button goes busy and the sim loads one frame later, so the
## busy state is painted before the (synchronous) load blocks the frame. Outside a tree there is no
## frame to wait for and the load runs at once. A refusal comes back as a toast on the Design Space.
func _on_fly_requested() -> void:
	if not begin_fly():
		return
	if is_inside_tree():
		await get_tree().process_frame
	finish_fly()


## First half of Fly it. False when one is already loading.
func begin_fly() -> bool:
	if design_space == null or design_space.file_bar.fly_busy:
		return false
	design_space.file_bar.set_fly_busy(true)
	return true


## Second half: do the flight, drop the busy state, and say why when it refused.
func finish_fly() -> bool:
	if design_space == null:
		return false
	var bar := design_space.file_bar
	var ok := fly_it()
	bar.set_fly_busy(false)
	if not ok:
		bar.toast.say(fly_notice if fly_notice != "" else "Cannot fly: no design is open", true)
	return ok


## "Field": the Field system of the old shell (courses, sites, weather and the SR3 world picker).
func open_field_from_design() -> bool:
	if design_space == null or not _sync_design_to_lab():
		return false
	_enter_away("field")
	rooms.show_lab()
	lab.visible = false
	_field.visible = true
	_field.build = lab.current_build()
	# From the Design Space the Field room is the WHOLE room, as drawers: the sites, courses,
	# gates, weather and worlds together.
	_field.set_dock_page("")
	_field.refresh()
	return true


var last_sync_missing: Array = []


func _sync_design_to_lab() -> bool:
	if design_space == null or container == null:
		return false
	var session := design_space.session
	var project := container.project
	project.parts = session.selection.duplicate(true)
	_sync_design_space()
	# Parts the Lab rails could not select are kept, not dropped: the sim flies the session's own
	# Build, so they do not stop the flight, but the builder is told which ones.
	last_sync_missing = apply_project(project)
	container.project.touch()
	container.write(container.path)
	return true


const AWAY_BAR_ROOM := 48.0


func _enter_away(room := "sim") -> void:
	if mission_picker != null:
		mission_picker.hide()
	away_room = room
	if _away_layer == null:
		_away_layer = CanvasLayer.new()
		_away_layer.name = "AwayLayer"
		_away_layer.layer = TOGGLE_LAYER + 6
		add_child(_away_layer)
		_away_layer.add_child(_build_sim_bar())
		_sim_identity = DsIdentity.sheet()
		_away_layer.add_child(_sim_identity)
	_set_design_space_shown(false)


func _build_sim_bar() -> Control:
	# A dark Design Space panel behind the row: the sim's sky is bright and the buttons' ink is quiet.
	# Placed right of centre, clear of the sim's own BUILD panel (S2 deletes it) and the lap HUD.
	var frame := PanelContainer.new()
	frame.name = "SimBar"
	var box := DsUi.panel_style()
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	frame.add_theme_stylebox_override("panel", box)
	frame.anchor_left = 0.5
	frame.anchor_right = 0.5
	frame.offset_left = 60
	frame.offset_top = 8
	frame.grow_horizontal = Control.GROW_DIRECTION_END
	var bar := HBoxContainer.new()
	bar.name = "Row"
	bar.add_theme_constant_override("separation", 6)
	frame.add_child(bar)
	var back := DsUi.button("\u2039 Back")
	back.name = "Back"
	back.tooltip_text = "Back to the design (Esc)"
	back.pressed.connect(back_to_drone_from_room)
	bar.add_child(back)
	var id_chip := DsUi.button("")
	id_chip.name = "IdentityChip"
	id_chip.clip_text = true
	id_chip.custom_minimum_size = Vector2(200, 0)
	id_chip.pressed.connect(_toggle_sim_identity)
	if design_space != null:
		var info := design_space.identity()
		id_chip.text = String(info["chip"])
		id_chip.tooltip_text = String(info.get("text", ""))
	bar.add_child(id_chip)
	var mission := DsUi.button("Mission")
	mission.name = "Mission"
	mission.tooltip_text = "Pick a mission and an environment, then watch or run this design"
	mission.pressed.connect(open_mission_picker)
	bar.add_child(mission)
	var field := DsUi.button("Field")
	field.name = "Field"
	field.tooltip_text = "Open the Field room: courses, sites, weather and worlds"
	field.pressed.connect(open_field_from_design)
	bar.add_child(field)
	for child in bar.get_children():
		child.custom_minimum_size.y = 32
		# Over a bright sky the quiet rest ink is faint: full ink on the dark backing.
		(child as Button).add_theme_color_override("font_color", DsUi.INK)
	return frame


## The chip in the sim bar: opens "This build" (or closes it). Mission and this sheet share the left side, so one at a time.
func _toggle_sim_identity() -> void:
	if _sim_identity == null or design_space == null:
		return
	if _sim_identity.visible:
		_sim_identity.hide()
		return
	if mission_picker != null:
		mission_picker.hide()
	DsIdentity.fill(_sim_identity, design_space.identity())
	_sim_identity.show()


## Esc in the sim or Field is the bar's Back button, as its tooltip says. Unhandled, so an open dialog or a field
## being typed in takes the key first.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE or not away_from_design():
		return
	back_to_drone_from_room()
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## Back from the sim or Field: the Design Space layer is shown again, untouched.
func back_to_drone_from_room() -> void:
	if design_space == null:
		return
	_field.visible = false
	away_room = ""
	rooms.show_lab()
	lab.visible = false
	_close_away_bar()
	_set_design_space_shown(true)


func _close_away_bar() -> void:
	if _away_layer != null:
		remove_child(_away_layer)
		_away_layer.queue_free()
	_away_layer = null
	_sim_identity = null


func away_from_design() -> bool:
	return _away_layer != null


# ---------------------------------------------------------------------------
# Which screen is up: Projects, the class picker, or the Design Space
# ---------------------------------------------------------------------------

## Closes the current drone without opening another: the Projects screen is the state after Delete
## and after boot. Autosave has nothing to write (container is null).
func _clear_project() -> void:
	container = null
	_close_design_space()
	_close_class_picker()
	_field.visible = false
	projects_screen.refresh()
	projects_screen.visible = true


## A project is on screen: the Projects screen goes, and an app that is the running scene lands on
## the drone's own Design Space (or the class picker for a drone with no class yet).
func _show_project() -> void:
	projects_screen.visible = false
	if not interactive or container == null:
		return
	if container.project.drone_class == "":
		show_class_picker()
	else:
		show_design_space()
