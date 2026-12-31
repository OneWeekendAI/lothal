class_name OpCtx
extends RefCounted
## What an operation (see Ops) runs against. The UI and the MCP server each build one from what they hold:
##
##   UI, a live design:   OpCtx.for_session(design_space.session, catalog, parts_path[, project])
##   UI, a project:       OpCtx.for_project(project)
##   MCP / a file:        OpCtx.for_file(path, root, parts_path, catalog)   (opens the container)
##
## Fields an op may read (any can be empty; an op that needs one says so with an error, never a crash):
##   project    the Project being edited (the UI's container.project, or the file's, opened by McpCore)
##   session    the DesignSession; built lazily from `project` by session_of() when only a project is held
##   catalog    PartsCatalog (lazy: load_with_custom(parts_path))
##   parts_path the custom-parts file; root the folder of .lothal files; trash lives under it
##   path/id/container  set when the op acts on a file on disk (MCP, or the UI's file-level handlers)

var project: Project
var session: DesignSession
var catalog: PartsCatalog
var parts_path: String = CustomParts.SAVE_PATH
var root: String = ProjectLibrary.DIR
## The builder's saved PID tunes (PidTunes.SAVE_PATH by default).
var tunes_path: String = PidTunes.SAVE_PATH
## The pack charge file (PackCharge.SAVE_PATH by default) and the drawn-blade library folder (BladeLibrary.DIRECTORY).
var charge_path: String = PackCharge.SAVE_PATH
var blades_dir: String = BladeLibrary.DIRECTORY
## UI only: the designers' OPEN stores and charge, when they hold them (the ops then edit those objects, so the room's
## in-memory copy stays in step) instead of loading the file; likewise the prop designer's materials and the motor
## designer's configs. MCP leaves them null and every op loads from the paths above.
var charge: PackCharge
var motor_store: CustomMotors
var pack_store: DesignedPacks
var materials: FrameMaterials
var motor_cfg: MotorConfigs
## The Lab's global assembly-tweaks file (AssemblyTweaks.SAVE_PATH), and the Lab screen's OPEN tweaks object when it passes one.
var tweaks_path: String = AssemblyTweaks.SAVE_PATH
var lab_tweaks: AssemblyTweaks
## The drawn-frame library folder (FrameLibrary.DIRECTORY by default).
var frames_dir: String = FrameLibrary.DIRECTORY
## The frame workbench's OPEN document, when the UI holds one: the frame_* ops then edit it in place (the room keeps
## its own undo and decides when to save) instead of loading / saving a library frame by id as MCP does.
var frame_doc: AirframeDocument
## UI only: false when the room holds the new document itself (New / a layout / Open as copy); the creating ops then
## return it in `_document` and write nothing. MCP always persists.
var frame_persist := true
## The Field room's files (area A6): the courses file (CourseLibrary.SAVE_PATH by default), the sites and conditions
## files that pair with it (empty = SiteLibrary / ConditionsLibrary.path_beside(field_path); a UI that holds its own
## paths sets them), the worlds folder and the flight-log folder.
var field_path: String = CourseLibrary.SAVE_PATH
var sites_path := ""
var conditions_path := ""
var worlds_dir: String = WorldLibrary.DEFAULT_DIR
var logs_dir: String = FlightLogLibrary.LOG_DIR
## UI only: the Field room's / Sim's OPEN libraries. When set the field ops edit these objects (so the room's in-memory
## copy stays in step) and still write the files; MCP leaves them null and every op loads from the paths above.
var courses: CourseLibrary
var sites: SiteLibrary
var conditions: ConditionsLibrary
var worlds: WorldLibrary
## The Studio's open log library (ops then remove from it instead of loading logs_dir).
var flight_logs: FlightLogLibrary
## UI only (export ops): the live Build the room shows (the Lab's, with its open harness) and the open motor mesh / prop designer,
## so a file is written from exactly what is on screen. MCP leaves them null and each op builds from the project.
var build: Build
var motor_mesh: MotorMesh
var prop_shell: PropDesigner
var path := ""
var id := ""
var container: ProjectContainer
## McpCore only: true when it had to build a fresh session because none was kept for this file at this revision
## (so undo / redo can say why there is no history).
var history_lost := false


static func for_session(p_session: DesignSession, p_catalog: PartsCatalog = null, p_parts_path: String = CustomParts.SAVE_PATH, p_project: Project = null) -> OpCtx:
	var c := OpCtx.new()
	c.session = p_session
	c.catalog = p_catalog
	c.parts_path = p_parts_path
	c.project = p_project
	return c


static func for_project(p_project: Project, p_catalog: PartsCatalog = null, p_parts_path: String = CustomParts.SAVE_PATH) -> OpCtx:
	var c := OpCtx.new()
	c.project = p_project
	c.catalog = p_catalog
	c.parts_path = p_parts_path
	return c


## A project file on disk. `open` also opens its container (project-targeted ops).
static func for_file(p_path: String, p_root: String, p_parts_path: String, p_catalog: PartsCatalog = null, open := true) -> OpCtx:
	var c := OpCtx.new()
	c.path = p_path
	c.id = p_path.get_file().get_basename()
	c.root = p_root
	c.parts_path = p_parts_path
	c.catalog = p_catalog
	if open:
		c.container = ProjectContainer.open(p_path)
		if c.container != null:
			c.project = c.container.project
	return c


func get_catalog() -> PartsCatalog:
	if catalog == null:
		catalog = PartsCatalog.load_with_custom(parts_path)
	return catalog


## The session ops edit: the live one, or a copy built from `project` (then written back by sync_back).
func session_of() -> DesignSession:
	if session == null and project != null:
		session = DesignSession.from_project(project)
	return session


## The file's revision: the SHA-256 of its bytes (ProjectContainer's own disk fingerprint).
func revision() -> String:
	return revision_of(path)


static func revision_of(p_path: String) -> String:
	return FileAccess.get_sha256(p_path) if p_path != "" and FileAccess.file_exists(p_path) else ""


## THE copy-back from a design session into its project (formerly design_app `_sync_design_space`): the
## UI's autosave and every project operation use this one function, so a file edited by either carries
## exactly the same fields. The frame document goes in `Project.airframe` only when the session has one.
static func sync_back(p_session: DesignSession, p_project: Project, p_catalog: PartsCatalog) -> void:
	p_project.parts = p_session.selection.duplicate(true)
	p_project.assembly = p_session.tweaks.to_dict()
	p_project.config = p_session.config()
	p_project.printing = p_session.printing()
	p_project.payload = p_session.payload()
	p_project.set_pack_temp_c(p_session.pack_temp_c())
	p_project.cells = p_session.cell_entries()
	p_project.mission = p_session.mission_block()   # the goals: left out, they were lost whenever the project was saved
	p_project.harness = p_session.harness_overrides.duplicate(true)
	p_project.print_records = p_session.print_records()
	var doc := p_session.frame_document()
	if doc != null:
		p_project.airframe = doc.to_dictionary() if not p_session.frame_edit(p_catalog).is_empty() else {}


# ---------------------------------------------------------------------------
# Shared result shapes (the numbers and warnings the Design Space shows)
# ---------------------------------------------------------------------------

## One warning as an agent sees it: the fields BuildWarning carries and the HUD prints from.
static func warning_view(w: BuildWarning) -> Dictionary:
	return {"id": String(w.id), "severity": BuildWarning.severity_name(w.severity), "item": String(w.item),
		"short": w.short, "message": w.message}


## The numbers and warnings the Design Space shows for `p_project`, built through DesignSession.build (the
## app's path: frame edit, harness, tweaks, printing). `warnings` is Build.warnings() in its own order;
## `hud_lines` is exactly what the warnings panel prints (DsHud.warning_lines).
static func results_for(p_project: Project, p_catalog: PartsCatalog) -> Dictionary:
	var s := DesignSession.from_project(p_project)
	var flight := s.flight_state(p_catalog)
	var b := s.build(p_catalog)
	if b == null:
		return {"builds": false, "flies": false, "missing": flight["missing"], "line": flight["line"],
			"warnings": [], "hud_lines": [], "hud_serious": false}
	return results_of(b, flight)


static func results_of(b: Build, flight: Dictionary) -> Dictionary:
	var entries := b.warnings()
	var views: Array = []
	for w in entries:
		views.append(warning_view(w))
	var hud := DsHud.warning_lines(entries)
	return {
		"builds": true, "flies": flight["flies"], "line": flight["line"], "missing": flight["missing"],
		"auw_g": b.all_up_weight_g(), "thrust_to_weight": b.thrust_to_weight(),
		"reachable_thrust_to_weight": b.reachable_thrust_to_weight(), "can_hover": b.can_hover(),
		"hover_throttle": b.hover_throttle(), "flight_time_min": b.flight_time_min(),
		"top_speed_kmh": b.top_speed_kmh(), "top_speed_basis": b.top_speed_basis(), "motor_count": b.motor_count(),
		"warnings": views, "hud_lines": Array(hud["lines"]), "hud_serious": hud["serious"],
	}


static func summary(p_project: Project) -> Dictionary:
	return {"name": p_project.name, "drone_class": p_project.drone_class, "parts": p_project.parts.duplicate(true),
		"payload": p_project.payload.duplicate(true), "updated_at": p_project.updated_at}
