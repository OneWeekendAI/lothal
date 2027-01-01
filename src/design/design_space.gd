class_name DesignSpace
extends Control
## The Design Space stage: the chosen class's model on the picker's dark studio, a free camera, and
## a calm side panel of live readouts. Nothing here computes a physical number: the panel reads the
## session's `Build` (DesignSession.readouts) every time the selection changes.
##
## Camera: drag orbits; shift+drag, right drag or middle drag pans; wheel or pinch zooms toward the
## cursor; trackpad two-finger scroll orbits; double-click a part frames it; H (or the Home button)
## eases back to the isometric view; Esc clears the selection, or leaves when nothing is selected.
##
## Picking (PLAN Section 2): a ray against the drawn triangles of every part and frame region, and
## against the export's hole and pocket proxies, through `PickRegistry`. Hover outlines the piece and
## names it; a click (press and release without dragging) selects it and the inspector shows its
## numbers (`PartFacts`); a click on nothing clears. Double-click frames what it hit.

signal dismissed
signal back_requested
## Top-left "\u2039 Projects": save and leave for the projects list (the DesignApp does both).
signal projects_requested
## "Fly it" and "Field": the shell opens the sim / Field room on this design's build.
signal fly_requested
signal field_requested
## The Mission button: the shell opens a MissionPicker for this design.
signal mission_requested
## The Flights drawer opened (the shell may want to know; the sheet itself is DesignSpace's).
signal flights_opened
## The Open dialog's Projects section: open this drone (the shell swaps the whole project) / this drone was deleted.
signal project_open_requested(path: String)
## Save as gave the design a name; the shell starts a NEW project of that name (the open one stays, under its own name). `save_as` is false for a plain Save.
signal project_name_given(new_name: String, save_as: bool)
signal project_deleted(path: String)

const PANEL_FADE_S := 0.2

const INK := Color(0.93, 0.93, 0.93)
const INK_MUTED := Color(0.58, 0.58, 0.58)
const INK_FAINT := Color(0.34, 0.34, 0.34)
const STAGE_BG := Color(0.035, 0.035, 0.038)
const ORBIT_RAD_PER_PX := 0.006
const WHEEL_ZOOM := 0.88
const PINCH_GAIN := 1.0
## A press that moves further than this before release is a drag, not a click.
const CLICK_SLOP_PX := 4.0
## A second click this close (NDC units) to the last, on the same ray, steps one deeper.
const CLICK_AGAIN_NDC := 0.01
## Hover is a clear light grey, selection white: monochrome, and both read against carbon and the
## dark anodised bells (0.58 at 1.5 px was too faint on a motor).
const HOVER_INK := Color(0.80, 0.80, 0.80)
const SELECT_INK := Color(0.96, 0.96, 0.96)
const HOVER_WIDTH_PX := 2.0
const SELECT_WIDTH_PX := 2.5
## The one accent: warnings and refusal reasons.
const WARN_INK := LothalTheme.WARNING
## The blocking tint's opacity over the part (the carbon weave still reads through it).
const TINT_ALPHA := 0.2
## Two warning pins on one part sit this far apart (px).
const WARN_PIN_STEP := 24.0
## The readouts column: narrow, and flush to the right edge (the stage gets the room).
const PANEL_W := 212.0
const PANEL_EDGE := 12.0
## Readout delta bars: a delta of this size fills half the track.
## From this all-up weight the readout is written in kg, so it fits the ring.
const WEIGHT_KG_FROM_G := 10000.0
const DELTA_SCALE := {"auw_g": 150.0, "thrust_to_weight": 4.0, "hover_throttle": 0.2,
	"flight_time_min": 3.0, "top_speed_kmh": 40.0}
const DELTA_TRACK_W := 56.0
## The labels and callouts over the drone fade out after this long without mouse or key input,
## taking LABEL_FADE_S to go and to come back.
const IDLE_HIDE_S := 4.0
const LABEL_FADE_S := 0.3
const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform vec4 ink : source_color = vec4(1.0);
uniform float width_px = 2.0;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 off = (PROJECTION_MATRIX * vec4(n, 0.0)).xy;
	if (length(off) > 1e-6) {
		clip.xy += normalize(off) * width_px * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}
void fragment() {
	ALBEDO = ink.rgb;
}
"""

var session: DesignSession
var rig: CameraRig
var viewport: SubViewport
var camera: Camera3D
var model: Node3D
var title_label: Label
var home_button: Button
var labels_button: Button            ## the eye: hides or shows every label and callout over the drone
## The eye hides (true) or shows the labels; it beats idle. `label_alpha` is what is drawn now.
var labels_hidden := false
var label_alpha := 1.0
var _drawn_label_alpha := -1.0
## How many times the eye button was asked to redraw (tests read this).
var redraw_requests := 0
var _idle_s := 0.0
var back_button: Button
var projects_button: Button
var panel: VBoxContainer
var panel_scroll: ScrollContainer   ## everything under the readouts' title
var panel_body: VBoxContainer       ## what scrolls: charge chip, rings, payload
var panel_alpha := 1.0
var value_labels: Dictionary = {}
var picks := PickRegistry.new()
## The address under the pointer and the selected one ("" for none).
var hovered := ""
var selected := ""
var hover_label: Label
var inspector: VBoxContainer

var _catalog: PartsCatalog
var _stage: Node3D
var _tex: TextureRect
var _drag := ""
var _model_path := ""
var _press_pos := Vector2.ZERO
var _press_moved := false
var _hover_mat: ShaderMaterial
var _select_mat: ShaderMaterial
var _fill_mats := {}
var _marked: Array = []
## The meshes wearing the blocking tint (`tinted_parts()`), and the tint materials by the outline
## they carry as next pass (key 0 = none).
var _tinted: Array = []
var _tint_mats := {}
var _pad_marker: MeshInstance3D
var _last_click_ndc := Vector2(INF, INF)
var _last_click_order: Array = []
## Click to swap (Section 3): the pick slot of the selected part ("" when none); its categories are
## the ones the shelf swaps in place.
var swap_slot := ""
## Section 8 warnings on the parts (WarningPins): the pins of the drone on screen, the panel's count,
## the readout marks, and which pins the inspector is showing.
var warning_pins: Array = []
var issues_label: Label
var charge_chip: ChargeChip
## A battery card clicked on the shelf; it is the one the chip shows until the build changes.
var _clicked_battery := ""
var gauges: Dictionary = {}          ## readout key -> its ReadoutGauge (fill = where the value sits in its range)
var mark_buttons: Dictionary = {}    ## readout key -> its mark Button ("\u25b2 8.0 in air")
var warning_open: Array = []          ## pin ids the inspector shows ([] for none)
var _refusal := {}                    ## the last refused drop's pin, until the next change or drag
var delta_labels: Dictionary = {}
var delta_bars: Dictionary = {}
var previewing := {}
var _motor_hulls := {}
## The drawn parts (the class seed the model was built for) and each swappable node as drawn.
var _drawn_selection: Dictionary = {}
## True when the model on stage is the generated class geometry (ClassModel), not the class GLB.
var class_drawn := false
var _drawn_frame := ""   ## the frame ClassModel draws in the model now, "" for the plain GLB
var _look: Dictionary = {}
var _look_base: Dictionary = {}
var _look_nodes: Dictionary = {}
var _extra_nodes: Array = []
var _pack_label: Label3D
var _plain_wrap: StandardMaterial3D
## Frame edits (Section 4): the tool row, the active tool, and what the plates were as drawn.
var payload_panel: PayloadPanel
var _payload_node: Node3D
var _payload_drop_m := 0.0         ## how far the drone is raised so it stands on its payload
var _payload_rest_y := 0.0         ## _doc_root's resting height with no payload
var tool_row: FrameToolRow
var file_bar: DesignFileBar
## A drawer another layer shows at the left (the shell's Mission picker): callouts keep clear of it.
var side_drawer: DsDrawer
## The name this design is saved under ("" until first saved or opened).
var design_name := ""
## The open project's own name, set by the shell. The identity chip and sheet show it until the design has a
## SAVED design-file name (`design_name`), so a named drone no longer reads "Untitled · Cinelifter". It is
## display only: it is never a save target (the file bar and Save as still start at "Untitled").
var project_name := "":
	set(value):
		project_name = value
		# The title beside the buttons follows the open project's name until the design has a saved file name of its own.
		if file_bar != null:
			file_bar.show_name(shown_title())
## Where the design came from (DsIdentity.SOURCES): the class seed until opened from or saved to a design file.
var design_source := "class seed"
## The identity sheet (B5), a left drawer opened by the chip in the top bar.
var identity_sheet: DsDrawer
## "", "drill", "pocket" or "fill".
var frame_tool := ""
var drill_d_mm: float = FrameTools.DRILL_SIZES["M3"]
## "rect" or "slot".
var pocket_shape := "rect"
const POCKET_SLOT_WIDTH_MM := 4.0
## The last frame op's verdict ({} before any), for tests and the refusal line.
var last_frame_verdict: Dictionary = {}
var _doc_root: Node3D
var _frame_orig: AirframeDocument
var _glb_meshes := {}
var _glb_proxies := {}
var _made_proxies := {}
## Section 6: every plate is drawn by FrameGen. The catalog (unedited) mesh per plate node name, which
## plates are edited, the cut-edge material (surface 1), and the instanced hardware holder.
var _gen_meshes := {}
var _plate_edited := {}
var _added_nodes: Array = []   ## the MeshInstance3Ds of plates drawn on top of the GLB's frame
var edge_material: Material
## Section 6: the carbon twill on every generated plate face (FrameLook.face_material).
var face_material: Material
var hardware_root: Node3D
var _pocket_from := Vector2.ZERO

## Section 5: the shelf, the drag, the drop.
var shelf: PartsShelf
var drop_label: Label
## "" | "shelf" (a part from the shelf) | "off" (a mounted part being dragged off the drone).
var drag_kind := ""
var drag_part := ""
var drag_address := ""
var drag_verdict := {}
var _mount_map := {}
var _ghosts: Array = []
var _ghost_mat: StandardMaterial3D
var _lit: Array = []
var _shelf_verdicts := {}

# Section 8: callouts that explain why (Callouts = table + layout; CalloutLayer draws).
var callouts: CalloutLayer
var callout_focus := ""          ## the callout whose label the pointer is on
var _callout_hulls: Array = []   ## per drawn mesh, its convex hull points in stage space
var _hull_cache := {}            ## mesh RID -> hull points in the mesh's own space
var _callout_numbers := {}       ## callout id -> {number, confidence}; {} without a build
var _callout_inputs: Array = []  ## everything the last layout read, to skip an unchanged frame
var _callout_version := 0        ## bumped when the numbers or the drawn meshes change


func _init(p_session: DesignSession, p_catalog: PartsCatalog = null) -> void:
	session = p_session
	session.changed.connect(_sync)
	session.changed.connect(clear_step_said)
	session.rejudged.connect(_on_rejudged)
	session.rejudged.connect(clear_step_said)
	_catalog = p_catalog if p_catalog != null else PartsCatalog.load_default()
	name = "DesignSpace"
	theme = LothalTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	child_entered_tree.connect(func(n: Node) -> void: if _sv != null and not _sv_adding and n != _sv and n is Control: leave_strength_view())
	visibility_changed.connect(func() -> void: if not visible: leave_strength_view())
	for sig in [fly_requested, field_requested, mission_requested, dismissed, back_requested, projects_requested]:
		sig.connect(leave_strength_view)
	_build_stage()
	_build_panel()
	_build_inspector()
	_build_frame_tools()
	_build_shelf()
	_build_file_bar()
	refresh()
	apply_look()
	refresh_shelf()


# ---------------------------------------------------------------------------
# Behaviour
# ---------------------------------------------------------------------------

## Sets a part with no fit check and no history, and refreshes. The test seam for "the build
## changed"; the user's path is `choose`.
func set_part(category: String, part_id: String) -> bool:
	return session.set_part(category, part_id)


## Click to swap: fits `part_id` as `category` through the session (refused for a hard misfit,
## leaving everything as it was). Returns the verdict {ok, reason, ...}.
func choose(category: String, part_id: String) -> Dictionary:
	var rev := session.revision
	var verdict: Dictionary
	if part_id == "":
		# "Not fitted": the judge decides (read only); when it allows it, taking the part off is the remove_part op.
		verdict = PartSwap.judge(session, _catalog, category, part_id, false)
		if verdict["ok"] and String(session.selection.get(category, "")) != "":
			Ops.run("remove_part", op_ctx(), {"slot": category})
	else:
		var done := Ops.run("swap_part", op_ctx(), {"category": category, "part_id": part_id})
		var raw: Dictionary = done.get("_raw", {})
		verdict = raw.get("verdict", {"ok": done["ok"], "reason": String(done.get("error", ""))})
	# Choosing the part already fitted changes nothing, so the session says nothing; the stage is still re-read.
	if verdict["ok"] and session.revision == rev:
		_after_change()
	return verdict


func undo() -> bool:
	var shape := _front_shape_tab()
	if shape != null and bool(shape.undo_edit()):
		return true
	if undo_design():
		return true
	say_nothing("undo")
	return false


## The design's own step back. The Shape tab's Undo reaches it here (`undo` would hand it straight back).
func undo_design() -> bool:
	_hand_over_shape_tab()
	var ok := bool(Ops.run("undo", op_ctx(), {})["ok"])
	_follow_in_shape_tab()
	if ok:
		say_step("Undid")
	return ok


func redo() -> bool:
	var shape := _front_shape_tab()
	if shape != null and bool(shape.redo_edit()):
		return true
	if redo_design():
		return true
	say_nothing("redo")
	return false


func redo_design() -> bool:
	_hand_over_shape_tab()
	var ok := bool(Ops.run("redo", op_ctx(), {})["ok"])
	_follow_in_shape_tab()
	if ok:
		say_step("Redid")
	return ok


## ONE HISTORY, SO SAY WHAT IT TOOK. The design's history is app-wide: Cmd+Z on the Arms tab can take back a bolt nudged on the Shape
## tab. That is right only if the builder is told, so every Undo and Redo of the design names the step ("Undid: nudge bolt (Shape)")
## on the sheet's status line (whichever tab is in front), on the Shape canvas's own line, and on the file bar.
func say_step(verb: String) -> void:
	var text := "%s: %s" % [verb, session.last_step_name if session.last_step_name != "" else "edit"]
	# With the Shape canvas in front holding a drawing of its own, the step moved the design and not what is on show: said with it.
	var shape := _front_shape_tab()
	if shape != null and shape.not_flown_note() != "":
		text += ". " + shape.not_flown_note()
	_say_everywhere(text)


## An Undo or Redo with no step left says so ("Nothing to undo"), on the same three lines, so the last "Undid: ..." does not stay up and read
## as if it had been taken again. `which` is "undo" or "redo".
func say_nothing(which: String) -> void:
	_say_everywhere("Nothing to %s" % which)


func _say_everywhere(text: String) -> void:
	last_step_said = text
	if part_sheet != null:
		part_sheet.set_status(text)
		var shape := part_sheet.tab("shape")
		if shape != null and shape.get("workbench") != null:
			var wb := shape.get("workbench") as FrameWorkbench
			if not wb.document_changed.is_connected(_on_canvas_changed):
				wb.document_changed.connect(_on_canvas_changed)
			wb.say(text)
	if file_bar != null:
		file_bar.show_status(text)


## What the last Undo or Redo of the design said (`say_step`).
var last_step_said := ""


## THE STEP SAID IS NEWS ONLY UNTIL THE NEXT THING HAPPENS. An "Undid: ..." left up after the next edit, tab change or push change
## reads as if it described that. Each of those calls this: every line still showing what was said goes blank. Lines showing
## something else (a line said since) are left alone. An Undo or Redo itself changes the design first and says its step after,
## so its own change never clears what it says.
func clear_step_said(_arg: Variant = null) -> void:
	if last_step_said == "":
		return
	var said := last_step_said
	last_step_said = ""
	if part_sheet != null and is_instance_valid(part_sheet):
		if part_sheet.header.status_label.text == said:
			part_sheet.set_status("")
		var shape := part_sheet.tab("shape")
		if shape != null and shape.get("workbench") != null:
			var wb := shape.get("workbench") as FrameWorkbench
			if wb.status_text() == said:
				wb.say("")
	if file_bar != null and file_bar.status_label.text == said:
		file_bar.show_status("")


func _on_canvas_changed(_doc: AirframeDocument) -> void:
	clear_step_said()


## The Shape tab while it is the sheet's front tab: Cmd+Z then belongs to the room's one history, whatever holds the keyboard focus.
func _front_shape_tab() -> Control:
	if part_sheet == null or part_sheet.current_tab != "shape":
		return null
	var shape := part_sheet.tab("shape")
	return shape if shape != null and shape.has_method("undo_edit") else null


## Edits the Shape canvas holds but has not yet handed over reach the design before a history step is taken, so the step is taken on them.
func _hand_over_shape_tab() -> void:
	if part_sheet == null:
		return
	var shape := part_sheet.tab("shape")
	if shape != null and shape.has_method("flush"):
		shape.flush()


## An open Shape tab shows the design's frame: after a history step it takes the design's frame, not its own stale copy.
func _follow_in_shape_tab() -> void:
	if part_sheet == null:
		return
	var shape := part_sheet.tab("shape")
	if shape != null and shape.has_method("refresh_from_design"):
		shape.refresh_from_design()


## Everything a changed selection moves: readouts, the drawn parts, pick shapes, picker, inspector.
## The session changed (by any path): re-read everything it feeds. A no-op when `_after_change` already ran
## for this revision, so a change through our own methods does not redraw twice.
## Frame item 22: the last edit that changed the take-off mass or fitted/removed the camera ({before_g, after_g, cam_before, cam_after},
## {} until one does), read by the Rules tab; and the note it gave for the saved jurisdiction ("" when it crossed no line).
var weight_last_edit: Dictionary = {}
var weight_note := ""
var _weight_seen: Dictionary = {}


## Watches every rebuild for an edit that moves the drone across a weight line where the builder flies, and says so on the file bar's
## toast (warns, never blocks). The first build of a session sets the baseline and says nothing.
func _watch_weight(b: Build) -> void:
	if b == null:
		return
	var now := {"g": float(WeightRules.take_off(b, _catalog)["mass_g"]), "cam": str(session.selection.get("camera", "")) != ""}
	if _weight_seen.is_empty():
		_weight_seen = now
		return
	if is_equal_approx(float(now["g"]), float(_weight_seen["g"])) and bool(now["cam"]) == bool(_weight_seen["cam"]):
		return
	weight_last_edit = {"before_g": _weight_seen["g"], "after_g": now["g"], "cam_before": _weight_seen["cam"], "cam_after": now["cam"]}
	_weight_seen = now
	weight_note = WeightRules.crossing(WeightRules.saved_jurisdiction(), float(weight_last_edit["before_g"]), float(weight_last_edit["after_g"]),
		bool(weight_last_edit["cam_before"]), bool(weight_last_edit["cam_after"]))
	if weight_note != "" and file_bar != null and file_bar.toast != null and FrameRulesTab.plant != "toast_not_shown":
		file_bar.toast.say(WeightRules.short_note(WeightRules.saved_jurisdiction(), float(weight_last_edit["after_g"]), bool(weight_last_edit["cam_after"])), true, 8.0)


func _sync() -> void:
	if session.revision != _synced_revision:
		_after_change()


var _synced_revision := -1


## A target margin moved: the design is as drawn, so only the saved-or-not chip is read again.
func _on_rejudged() -> void:
	_synced_revision = session.revision
	refresh_identity()


## The title beside the file buttons: the saved design's name, else the open project's own name, else "" (the bar then says Untitled).
func shown_title() -> String:
	return design_name if design_name != "" else project_name


func _after_change() -> void:
	_synced_revision = session.revision
	refresh_identity()
	_refusal = {}
	_clicked_battery = ""
	clear_preview()
	refresh()
	_sync_frame_baseline()
	# THE 3D FRAME IS HIDDEN BEHIND THE SHAPE TAB, so a bolt nudge or a corner drag does not redraw it (about 170 ms of every edit): the
	# drawing is brought up to date, whole, the moment the sheet shows another tab or closes. Nothing it shows is different, only when.
	if part_sheet != null and part_sheet.visible and part_sheet.current_tab == "shape":
		_frame_stale = true
	else:
		_frame_stale = false
		regenerate_frame()
		apply_look()
	refresh_payload_model()
	if selected != "" and not picks.addresses().has(selected):
		selected = _plate_address_of(selected)
	_update_tool_row()
	if selected != "" or suggestion_note != "":
		_fill_inspector()
	refresh_shelf()


## Whether the 3D frame still shows an earlier edit (see `_after_change`).
var _frame_stale := false


## Draws the 3D frame as the design now holds it, if an edit while the Shape tab was in front left it behind.
func draw_pending_frame() -> void:
	if not _frame_stale:
		return
	_frame_stale = false
	regenerate_frame()
	apply_look()


## The identity of what is on the stage (DsIdentity.describe with this design's name and source).
func identity() -> Dictionary:
	return DsIdentity.describe(session, _catalog, design_name if design_name != "" else project_name, design_source)


## Rewrites the chip and the sheet from `identity()`.
func refresh_identity() -> void:
	if file_bar == null or identity_sheet == null:
		return
	var info := identity()
	file_bar.show_identity(String(info["chip"]))
	file_bar.identity_button.tooltip_text = String(info.get("text", ""))
	DsIdentity.fill(identity_sheet, info, toggle_goal)


## One goal chip toggled: the goal set changes as one undo step (MissionGoals order); the sheet and chip redraw from the session.
func toggle_goal(goal_id: String, on: bool) -> bool:
	var next := session.goals()
	if on and not next.has(goal_id):
		next.append(goal_id)
	elif not on:
		next.erase(goal_id)
	if not session.set_goals(next):
		return false
	refresh_identity()
	return true


## The chip: opens the sheet (closing the Parts list and any other left drawer), or closes it.
func toggle_identity() -> void:
	if identity_sheet.visible:
		identity_sheet.hide()
		return
	shelf.set_open(false)
	if side_drawer != null and is_instance_valid(side_drawer) and side_drawer != identity_sheet:
		side_drawer.hide()
	side_drawer = identity_sheet
	refresh_identity()
	identity_sheet.show()


## Re-reads the session's build into the panel.
func refresh() -> void:
	# One build for the readouts and the warnings, so its flight legs are solved once.
	var b := session.build(_catalog)
	var r := DesignSession.readouts_of(b)
	var entry := DroneClass.by_id(session.drone_class)
	title_label.text = String(entry.get("name", "Drone"))
	_watch_weight(b)
	# Whether peak thrust beats the weight. hover_throttle() is the peak-thrust throttle when it does not, and a
	# bare number cannot say which it is; kept out of `readouts()`, whose five keys other callers count.
	if b != null:
		r["can_hover"] = b.can_hover()
	var keys := ["auw_g", "thrust_to_weight", "hover_throttle", "flight_time_min", "top_speed_kmh"]
	for key in keys:
		(value_labels[key] as Label).text = format_readout(key, r)
		(gauges[key] as ReadoutGauge).set_value(r.get(key, null))
	(gauges["top_speed_kmh"] as ReadoutGauge).tooltip_text = b.top_speed_basis() if b != null else ""
	var fs := session.flight_state(_catalog)
	if payload_panel != null:
		payload_panel.refresh()
	_refresh_warnings(b, fs)
	_refresh_callout_numbers(b)


## The warning pins of what is on screen: a missing required part, the build's IMPOSSIBLE and
## LIMITING warnings (most severe first), and the last refused drop. The panel shows only their
## count and a mark beside each readout they affect; the sentences open in the inspector.
func _refresh_warnings(b: Build, fs: Dictionary) -> void:
	var pins: Array = []
	for cat in fs["missing"]:
		pins.append(WarningPins.of_missing(String(cat)))
	pins.append_array(WarningPins.of_build(b))
	pins.append_array(WarningPins.of_pack_fit(b))
	if session.frame_has_no_drawing():
		pins.append(WarningPins.of_no_drawing())
	if not _refusal.is_empty():
		pins.append(_refusal)
	warning_pins = pins
	_callout_version += 1
	_apply_tint()
	issues_label.text = WarningPins.count_text(pins.size())
	refresh_charge_chip()
	var m := WarningPins.marks(pins)
	for key in mark_buttons:
		(mark_buttons[key] as Button).text = String(m[key]["text"]) if m.has(key) else ""
		(gauges[key] as ReadoutGauge).set_warn(m.has(key))
	_show_warning_panel(previewing.is_empty())
	if not warning_open.is_empty():
		var ids: Array = pins.map(func(p): return String(p["id"]))
		warning_open = warning_open.filter(func(id): return ids.has(id))
		_fill_inspector()


## The count and the marks, shown (or hidden while a picker row previews another part).
func _show_warning_panel(on: bool) -> void:
	# "1 issue" is the one statement of a missing part too (the old "cannot fly" line is gone).
	issues_label.visible = on and issues_label.text != ""
	for key in mark_buttons:
		var btn := mark_buttons[key] as Button
		btn.visible = on and btn.text != ""


## The pin dicts (WarningPins) with these ids, in pin order.
func warning_pin(id: String) -> Dictionary:
	for p in warning_pins:
		if String(p["id"]) == id:
			return p
	return {}


## Shows these pins' full sentences in the inspector (the selection is cleared: one thing at a time).
func open_warning(ids: Array) -> void:
	var known: Array = ids.filter(func(id): return not warning_pin(String(id)).is_empty())
	if known.is_empty():
		return
	if selected != "":
		select("")
	warning_open = known
	_fill_inspector()


## A click on a warning pin or its label (px): opens it. False when there is none there.
func open_warning_at(px: Vector2) -> bool:
	if callouts == null or not callouts.visible:
		return false
	var id := callouts.warning_at(px)
	if id == "":
		return false
	open_warning([id])
	return true


## A readout's mark pressed: opens every pin that marks that readout.
func open_readout_warning(key: String) -> void:
	var m := WarningPins.marks(warning_pins)
	if m.has(key):
		open_warning(m[key]["ids"])


## The address a pin is drawn on: its anchor, or the fallback when that is not drawn; "" if neither.
func _pin_anchor(w: Dictionary, have: Array) -> String:
	return WarningPins.resolve_anchor(String(w["anchor"]), have)


## The parts a blocking pin tints (their addresses), for the look to colour.
func tinted_parts() -> Array:
	var have := picks.addresses()
	var out: Array = []
	for w in warning_pins:
		var a := _pin_anchor(w, have)
		if bool(w["tint"]) and a != "" and not out.has(a):
			out.append(a)
	return out


## Signed readout change as shown beside a readout while a picker row is hovered.
static func format_delta(key: String, d: float) -> String:
	match key:
		"auw_g": return "%+.1f g" % d
		"thrust_to_weight": return "%+.2f" % d
		"hover_throttle": return "%+.1f pts" % (d * 100.0)
		"flight_time_min": return "%+.1f min" % d
		"top_speed_kmh": return "%+.0f km/h" % d
	return "%+f" % d


## Shows what choosing `part_id` would do to each readout (signed number and bar). Nothing for a
## refused part. Returns the deltas shown.
func preview(category: String, part_id: String) -> Dictionary:
	clear_preview()
	var v := PartSwap.judge(session, _catalog, category, part_id)
	var now := session.readouts(_catalog)
	if not v["ok"] or now.is_empty() or (v["readouts"] as Dictionary).is_empty():
		return {}
	for key in PartSwap.READOUT_KEYS:
		var d := float(v["readouts"][key]) - float(now[key])
		previewing[key] = d
		var l := delta_labels[key] as Label
		l.text = format_delta(key, d)
		l.visible = true
		var bar := delta_bars[key] as ColorRect
		var frac := clampf(absf(d) / float(DELTA_SCALE[key]), 0.0, 1.0) * 0.5
		var w := maxf(frac * DELTA_TRACK_W, 1.0 if absf(d) > 1e-9 else 0.0)
		bar.size = Vector2(w, 3)
		bar.position = Vector2(DELTA_TRACK_W * 0.5 - (w if d < 0.0 else 0.0), 0)
		(bar.get_parent() as Control).visible = true
	# The warnings describe the fitted drone, not the hovered one, and with the deltas showing the
	# panel grows into the inspector at 720 tall: hidden while previewing, back on clear_preview.
	_show_warning_panel(false)
	return previewing.duplicate()


func clear_preview() -> void:
	previewing = {}
	if issues_label != null:
		_show_warning_panel(true)
	for key in delta_labels:
		(delta_labels[key] as Label).visible = false
		(delta_bars[key].get_parent() as Control).visible = false


## One readout as shown. Static so the tests can name the exact string.
static func format_readout(key: String, r: Dictionary) -> String:
	# Absent, not zero: a drone that cannot fly (Section 5, a required part removed) has no figures.
	if not r.has(key) or r[key] == null:
		return "—"
	var v := float(r[key])
	match key:
		# The weight ring is 58 px wide: "50465.7 g" ran out of it on the X8. From 10 kg up the figure is in kg.
		"auw_g": return "%.1f g" % v if v < WEIGHT_KG_FROM_G else "%.1f kg" % (v / 1000.0)
		"thrust_to_weight": return "%.2f : 1" % v
		# Flat out and still sinking is not a hover throttle: the figure would be the peak-thrust throttle, a number
		# the aircraft never hovers at. Say so instead of printing it as if it did.
		"hover_throttle": return "no hover" if r.get("can_hover", true) == false else "%.1f %%" % (v * 100.0)
		"flight_time_min": return "%.1f min" % v
		"top_speed_kmh": return "%.0f km/h" % v
	return str(v)


func model_path() -> String:
	return _model_path


## Home: the isometric view, with the drone clear of whatever is open beside it (the shelf on the
## left, the picker on the right). With neither open it is the plain home view.
func go_home() -> void:
	if _sv != null:
		# The 3D strength view has its own home: the drone framed in the free area beside the panel, not behind it.
		_frame_strength_view()
		return
	rig.go_home()
	_room_before = {}
	_room_goal = {}
	_update_room()


## The world-space bounds of every mesh the user sees, by mesh (pick proxies excluded).
func mesh_boxes() -> Array:
	var out: Array = []
	for entry in picks.entries:
		if not entry["proxy"]:
			out.append({"name": String((entry["node"] as Node).name), "box": entry["box"]})
	return out


## The thing under the screen point `ndc`: {address, name, position, box} or {} for nothing.
func pick(ndc: Vector2) -> Dictionary:
	var ray := rig.ray(ndc)
	var h := picks.hit(ray["origin"], ray["dir"])
	if h.is_empty():
		return {}
	var address := String(h["address"])
	return {"address": address, "name": PickRegistry.display_name(address),
		"position": h["position"], "box": picks.close_up_box(address, h["position"])}


## Double-click: frames what is under `ndc`. False if the click hit nothing.
func frame_at(ndc: Vector2) -> bool:
	var hit := pick(ndc)
	if hit.is_empty():
		return false
	rig.frame(hit["box"])
	return true


## A click: selects what is under `ndc`, or clears the selection on empty space. Clicking again in
## the same place selects the next thing behind it along the same ray (a hole inside the frame
## sandwich, the plate under the pack), wrapping back to the front. Returns the address.
func click_at(ndc: Vector2) -> String:
	var ray := rig.ray(ndc)
	var all := picks.hits(ray["origin"], ray["dir"])
	if _sv != null:
		# While the strength colours are on, only a coloured arm can be clicked: it is picked and its figures shown, the colours stay,
		# and nothing hidden (props, motors, battery) or empty space changes the selection or brings the parts shelf back.
		_strength_click(all)
		return selected
	var order: Array = all.map(func(h): return String(h["address"]))
	var again := ndc.distance_to(_last_click_ndc) < CLICK_AGAIN_NDC and order == _last_click_order
	_last_click_ndc = ndc
	_last_click_order = order
	if order.is_empty():
		select("")
	elif again and order.has(selected):
		select(order[(order.find(selected) + 1) % order.size()])
	else:
		select(order[0])
	return selected


## Hover: outlines and names what is under `ndc` (or nothing).
func hover_at(ndc: Vector2, screen_pos: Vector2 = Vector2.ZERO) -> String:
	var hit := pick(ndc)
	hovered = String(hit.get("address", ""))
	hover_label.text = String(hit.get("name", ""))
	hover_label.visible = hovered != "" and not labels_hidden and _sv == null
	hover_label.position = screen_pos + Vector2(16, 14)
	callout_focus = callouts.at(screen_pos) if callouts != null and callouts.visible else ""
	_apply_marks()
	return hovered


## Selects `address` ("" clears) and shows its numbers in the inspector.
func select(address: String) -> void:
	if address != "" and _sv != null:
		leave_strength_view()
	selected = address
	warning_open = []
	_fill_inspector()
	_apply_marks()
	_update_tool_row()
	var slot := PartSwap.slot_of(address)
	if slot != "":
		open_slot(slot)
	else:
		close_slot()


func clear_selection() -> void:
	select("")


## The inspector's rows as text, for tests: ["Mass: 185.0 g", ...]; empty when nothing is selected.
func inspector_lines() -> Array:
	var out: Array = []
	if not inspector.visible:
		return out
	for row in inspector.get_children():
		if row is Label:
			out.append((row as Label).text)
	return out


func _fill_inspector() -> void:
	for c in inspector.get_children():
		inspector.remove_child(c)
		c.queue_free()
	if not warning_open.is_empty():
		_fill_warning_inspector()
		_add_suggestions({"warning": String(warning_pin(String(warning_open[0])).get("warning", ""))}, true)
		return
	inspector.visible = selected != ""
	if selected == "":
		if suggestion_note != "":
			# Make it work closed the warning that was open: say what was done, with Undo, until the next click.
			inspector.visible = true
			_add_suggestions({"note_only": true}, false)
		return
	var rows := PartFacts.rows(selected, session, _catalog, picks.measure_box(selected))
	for i in rows.size():
		var row: Array = rows[i]
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 0:
			l.text = String(row[1])
			l.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_TITLE)
			l.add_theme_color_override("font_color", INK)
		elif String(row[0]) == "":
			l.text = String(row[1])
			l.custom_minimum_size = Vector2(0, 4)
		else:
			l.text = "%s: %s" % [row[0], row[1]]
			l.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
			l.add_theme_color_override("font_color", INK if String(row[0]) in ["Mass", "Part"] else INK_MUTED)
		inspector.add_child(l)
	if selected.begins_with("frame/") and frame_change_text() != "":
		var ch := Label.new()
		ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ch.text = frame_change_text()
		ch.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		ch.add_theme_color_override("font_color", INK)
		inspector.add_child(ch)
	var sheet_category := PartSheetTabs.category_of_address(selected)
	if sheet_category != "":
		var open_sheet := DsUi.button("Open sheet")
		open_sheet.name = "OpenSheet"
		open_sheet.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		open_sheet.pressed.connect(func(): open_part_sheet(sheet_category))
		inspector.add_child(open_sheet)
	var slot_key := PartSnap.category_at(selected)
	if slot_key != "" and session.selection.has(slot_key) and not ProjectSchema.is_visual(slot_key):
		_add_suggestions({"slot": slot_key}, false)


## The ranked suggestions for `opts` (Suggestions.suggest on this session and catalog). Cached per session revision and
## focus, so reopening the same inspector is instant; any edit moves the revision and the answer is made again.
func suggestions(opts: Dictionary) -> Dictionary:
	var key := "%d|%s" % [session.revision, JSON.stringify(opts)]
	if key != _suggest_key:
		_suggest_key = key
		_suggest_cache = Suggestions.suggest(session, _catalog, opts)
	return _suggest_cache


var _suggest_key := ""
var _suggest_cache: Dictionary = {}
## The line the next card opens with ("Done: Battery: ..." with Undo), set by Make it work and shown once.
var suggestion_note := ""
## The card in the inspector now (null when none is shown).
var suggestion_card: SuggestionCard


func _add_suggestions(opts: Dictionary, auto: bool) -> void:
	var note := suggestion_note
	suggestion_note = ""
	suggestion_card = SuggestionCard.new(self, opts, auto, note)
	inspector.add_child(suggestion_card)


## The open warning pins: each one's tag, then its full sentence (the existing long text).
func _fill_warning_inspector() -> void:
	inspector.visible = true
	for id in warning_open:
		var w := warning_pin(String(id))
		var tag := Label.new()
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.text = String(w["tag"])
		tag.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
		tag.add_theme_color_override("font_color", WARN_INK)
		inspector.add_child(tag)
		var long := Label.new()
		long.mouse_filter = Control.MOUSE_FILTER_IGNORE
		long.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		long.text = String(w["long"])
		long.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		long.add_theme_color_override("font_color", INK)
		inspector.add_child(long)


## Outlines the hovered and selected pieces: drawn meshes get an ink hull, holes and pockets (hidden
## proxies) are filled, a pad gets a filled disc on its arm. Monochrome; hover grey, selection white.
func _apply_marks() -> void:
	_clear_tint()
	for node in _marked:
		if not is_instance_valid(node):
			continue
		var mi := node as MeshInstance3D
		mi.material_overlay = null
		if String(mi.name).begins_with(PickRegistry.PROXY_PREFIX):
			mi.material_override = null
			mi.visible = false
	_marked.clear()
	_pad_marker.visible = false
	for k in _motor_hulls:
		(_motor_hulls[k] as MeshInstance3D).visible = false
	for pair in [[hovered, false], [selected, true]]:
		var address := String(pair[0])
		if address == "" or (pair[1] == false and address == selected):
			continue
		var sel: bool = pair[1]
		var entry := picks.entry_for(address)
		if entry.is_empty():
			continue
		if address.begins_with("frame/pad/"):
			var box := picks.box_of(address)
			(_pad_marker.mesh as CylinderMesh).top_radius = box.size.x * 0.5
			(_pad_marker.mesh as CylinderMesh).bottom_radius = box.size.x * 0.5
			(_pad_marker.mesh as CylinderMesh).height = box.size.y * 1.02
			_pad_marker.position = box.get_center()
			_pad_marker.material_override = _fill_mat(sel)
			_pad_marker.visible = true
			continue
		if address.begins_with("part/motor/"):
			# A motor is outlined by a hull round its bell, not by its own mesh: the bell's vents
			# and cooling slots would each get an outline of their own and the motor read as noise.
			var mbox := picks.box_of(address)
			var hull := _motor_hulls[sel] as MeshInstance3D
			var cyl := hull.mesh as CylinderMesh
			var rad := maxf(mbox.size.x, mbox.size.z) * 0.5
			cyl.top_radius = rad
			cyl.bottom_radius = rad
			cyl.height = mbox.size.y
			hull.position = mbox.get_center()
			hull.material_override = _select_mat if sel else _hover_mat
			hull.visible = true
			continue
		var mi := entry["node"] as MeshInstance3D
		if entry["proxy"]:
			mi.material_override = _fill_mat(sel)
			mi.visible = true
		else:
			mi.material_overlay = _select_mat if sel else _hover_mat
		_marked.append(mi)
	_apply_tint()


## The blocking tint: a part a blocking pin names (`tinted_parts()`) wears a translucent amber
## overlay. A hovered or selected part keeps its outline, chained as the tint's next pass, so the
## tint never fights the selection overlay. Holes and pockets (proxies) are never tinted.
func _apply_tint() -> void:
	_clear_tint()
	for a in tinted_parts():
		var entry := picks.entry_for(String(a))
		if entry.is_empty() or entry["proxy"] or not is_instance_valid(entry["node"]):
			continue
		var mi := entry["node"] as MeshInstance3D
		if mi == null or _tinted.has(mi):
			continue
		mi.material_overlay = tint_material(mi.material_overlay)
		_tinted.append(mi)


## Takes the tint off, leaving whatever outline it carried.
func _clear_tint() -> void:
	for mi in _tinted:
		if is_instance_valid(mi) and _tint_mats.values().has(mi.material_overlay):
			mi.material_overlay = (mi.material_overlay as Material).next_pass
	_tinted.clear()


## The tint material over `outline` (null, the hover or the selection outline).
func tint_material(outline: Material) -> StandardMaterial3D:
	var key := 0 if outline == null else outline.get_instance_id()
	if not _tint_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(WARN_INK, TINT_ALPHA)
		m.next_pass = outline
		_tint_mats[key] = m
	return _tint_mats[key]


func _fill_mat(sel: bool) -> StandardMaterial3D:
	if not _fill_mats.has(sel):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := SELECT_INK if sel else HOVER_INK
		m.albedo_color = Color(c.r, c.g, c.b, 0.75 if sel else 0.5)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fill_mats[sel] = m
	return _fill_mats[sel]


func _ndc_of(pos: Vector2) -> Vector2:
	return Vector2(pos.x / maxf(size.x, 1.0) * 2.0 - 1.0, 1.0 - pos.y / maxf(size.y, 1.0) * 2.0)


## Whether `pos` (this control's own pixels) is over a visible control that takes the mouse: a sheet, the shelf, the HUD, a
## dialog. The 3D picture and anything ignoring the mouse are not overlays.
func over_overlay(pos: Vector2) -> bool:
	return _overlay_at(self, Vector2.ZERO, pos)


static func _overlay_at(node: Node, origin: Vector2, pos: Vector2) -> bool:
	for child in node.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var at := origin + c.position
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE and Rect2(at, c.size).has_point(pos):
			return true
		if _overlay_at(c, at, pos):
			return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			# A wheel turn over a sheet, the Parts list or any other panel belongs to that panel: a scroll list at its end hands
			# the event up, and it must not then zoom the picture behind it.
			if (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN
					or mb.button_index == MOUSE_BUTTON_WHEEL_LEFT or mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT) \
					and over_overlay(mb.position):
				return
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					rig.zoom_toward(WHEEL_ZOOM, _ndc_of(mb.position))
				MOUSE_BUTTON_WHEEL_DOWN:
					rig.zoom_toward(1.0 / WHEEL_ZOOM, _ndc_of(mb.position))
				MOUSE_BUTTON_LEFT:
					if mb.double_click and frame_tool == "":
						frame_at(_ndc_of(mb.position))
					_drag = "pan" if mb.shift_pressed else "orbit"
					if frame_tool == "pocket" and not mb.shift_pressed and plate_hit(_ndc_of(mb.position)).has("plate"):
						_drag = "pocket"
						_pocket_from = mb.position
					elif frame_tool == "" and not mb.shift_pressed and not mb.double_click \
							and PartSnap.category_at(selected) != "" \
							and _ray_meets(_ndc_of(mb.position), selected):
						# Pressed on the selected part: a drag carries it (off the drone removes it).
						_drag = "part"
					_press_pos = mb.position
					_press_moved = mb.double_click
				MOUSE_BUTTON_RIGHT:
					_drag = "pan"
				MOUSE_BUTTON_MIDDLE:
					_drag = "pan" if mb.shift_pressed else "orbit"
			if is_inside_tree():
				grab_focus()
		else:
			if mb.button_index == MOUSE_BUTTON_LEFT and _drag == "pocket":
				pocket_between(_ndc_of(_pocket_from), _ndc_of(mb.position))
			elif mb.button_index == MOUSE_BUTTON_LEFT and _drag != "" and not _press_moved \
					and mb.position.distance_to(_press_pos) <= CLICK_SLOP_PX:
				if open_warning_at(mb.position):
					pass
				elif frame_tool == "drill":
					drill_at(_ndc_of(mb.position))
				elif frame_tool == "fill":
					fill_at(_ndc_of(mb.position))
				else:
					click_at(_ndc_of(mb.position))
			_drag = ""
		accept_event()
	elif event is InputEventMouseMotion and _drag == "":
		var mm := event as InputEventMouseMotion
		hover_at(_ndc_of(mm.position), mm.position)
	elif event is InputEventMouseMotion and _drag != "":
		var rel := (event as InputEventMouseMotion).relative
		if (event as InputEventMouseMotion).position.distance_to(_press_pos) > CLICK_SLOP_PX:
			_press_moved = true
		if _drag == "pocket":
			pass
		elif _drag == "part":
			if _press_moved and drag_kind == "":
				begin_off_drag(selected)
				drag_over((event as InputEventMouseMotion).position)
		elif _drag == "orbit":
			rig.orbit(rel.x * ORBIT_RAD_PER_PX, rel.y * ORBIT_RAD_PER_PX)
		else:
			rig.pan(rel.x / maxf(size.y, 1.0), rel.y / maxf(size.y, 1.0))
		accept_event()
	elif event is InputEventMagnifyGesture:
		var g := event as InputEventMagnifyGesture
		rig.zoom_toward(1.0 / maxf(g.factor * PINCH_GAIN, 0.05), _ndc_of(g.position))
		accept_event()
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		if Input.is_key_pressed(KEY_SHIFT):
			rig.pan(-pg.delta.x * 0.01, -pg.delta.y * 0.01)
		else:
			rig.orbit(pg.delta.x * 0.02, pg.delta.y * 0.02)
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	var key := ke.keycode
	var command := ke.ctrl_pressed or ke.meta_pressed
	if command and key == KEY_Z:
		if ke.shift_pressed:
			redo()
		else:
			undo()
	elif command and key == KEY_Y:
		redo()
	elif command and key == KEY_S:
		save_shortcut(ke.shift_pressed)
	elif command and key == KEY_O:
		open_open_dialog()
	elif key == KEY_F and not command and not ke.shift_pressed and not ke.alt_pressed:
		fly_requested.emit()
	elif key == KEY_H or key == KEY_HOME:
		go_home()
	elif key == KEY_L and not command:
		toggle_labels()
	elif key == KEY_DELETE:
		remove_selected()
	elif key == KEY_BACKSPACE:
		back_requested.emit()
	elif key == KEY_ESCAPE:
		if _sv != null:
			end_strength_view(true)
		elif file_bar.dialog_open():
			file_bar.close_dialog()
		elif drag_kind != "":
			cancel_drag()
		elif frame_tool != "":
			set_frame_tool("")
		elif selected != "":
			clear_selection()
		else:
			dismissed.emit()
	else:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if viewport != null and is_inside_tree():
		var sc := get_viewport().get_final_transform().get_scale()
		var px := Vector2i(maxi(int(size.x * sc.x), 16), maxi(int(size.y * sc.y), 16))
		if viewport.size != px:
			viewport.size = px
		rig.aspect = float(px.x) / float(px.y)
	rig.step(delta)
	apply_camera()
	step_panel(delta)
	step_labels(delta)
	_update_callouts_if_moved()


## Eases the readouts panel out while zoomed in or framing a part, and back at normal distance.
func step_panel(delta: float) -> void:
	var want := 0.0 if rig.is_zoomed_in() else 1.0
	panel_alpha = move_toward(panel_alpha, want, delta / PANEL_FADE_S)
	# smoothstep gives the ease; the panel never takes clicks, so nothing else changes.
	panel.modulate.a = smoothstep(0.0, 1.0, panel_alpha)


## The eye (or L): hides every label, callout and warning pin over the drone, or shows them. Hiding
## is immediate; showing fades in. It beats the idle fade: input never brings back what it hid.
func toggle_labels() -> void:
	set_labels_hidden(not labels_hidden)


func set_labels_hidden(on: bool) -> void:
	labels_hidden = on
	if on:
		label_alpha = 0.0
	# The name tag by the cursor is a label too: hidden with the rest, back as the pointer moves.
	if hover_label != null:
		hover_label.visible = hovered != "" and not on
	_idle_s = 0.0
	_apply_label_alpha()


## Any mouse or key input: the idle clock restarts and the labels fade back in.
func note_input() -> void:
	_idle_s = 0.0


## True once the user has been inactive for IDLE_HIDE_S.
func labels_idle() -> bool:
	return _idle_s >= IDLE_HIDE_S


## Advances the idle clock and the fade by `delta` seconds (the frame loop's call; tests pass time).
func step_labels(delta: float) -> void:
	_idle_s += delta
	var want := 0.0 if labels_hidden or labels_idle() else 1.0
	label_alpha = move_toward(label_alpha, want, delta / LABEL_FADE_S)
	_apply_label_alpha()


func _apply_label_alpha() -> void:
	if callouts == null:
		return
	callouts.modulate.a = label_alpha
	callouts.visible = label_alpha > 0.0 and _sv == null
	if labels_button != null and not is_equal_approx(label_alpha, _drawn_label_alpha):
		_drawn_label_alpha = label_alpha
		redraw_requests += 1
		labels_button.queue_redraw()


func apply_camera() -> void:
	camera.fov = CameraRig.FOV_DEG
	camera.near = rig.near()
	camera.far = rig.far()
	camera.global_transform = Transform3D(rig.basis(), rig.position())
	camera.h_offset = protection_view_shift_m()


## With the protection checklist docked at the right the picture slides left by half the panel's width (the camera moves right, in metres
## at the target's distance), so the frame centres in the strip the panel leaves and no ring sits under it. Zero with the panel shut.
func protection_view_shift_m() -> float:
	if _prot_ui == null or not is_instance_valid(_prot_ui) or size.y <= 0.0 or prot_plant == "no_shift":
		return 0.0
	var shift_px := (ProtectionView.WIDTH + 2.0 * SV_MARGIN) * 0.5
	return shift_px * 2.0 * rig.distance * tan(deg_to_rad(CameraRig.FOV_DEG) * 0.5) / size.y


# ---------------------------------------------------------------------------
# The stage (the picker's look)
# ---------------------------------------------------------------------------

## The Design Space is only hidden while the sim/Field/picker is up, never freed: stop its 3D
## world rendering and its frame loop while hidden, restore both on return.
func set_active(on: bool) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if viewport != null:
		viewport.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _build_stage() -> void:
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(1280, 720)
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	_tex = TextureRect.new()
	_tex.name = "Stage"
	_tex.texture = viewport.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)
	# Over the stage, under every panel.
	callouts = CalloutLayer.new()
	add_child(callouts)

	_stage = Node3D.new()
	_stage.name = "StageRoot"
	viewport.add_child(_stage)

	# Section 6 studio (FrameLook): the sky is a dark room with a key softbox and a rim strip, only ever
	# reflected; no glow, no motion blur, gentle SSAO.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = STAGE_BG
	env.sky = FrameLook.studio_sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.40
	env.glow_enabled = false
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = ClassPicker.EXPOSURE
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_intensity = FrameLook.SSAO_INTENSITY
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_radius = 0.01
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.light_energy = ClassPicker.KEY_ENERGY
	key.shadow_enabled = true
	key.light_angular_distance = FrameLook.KEY_ANGULAR_DEG
	key.shadow_blur = 2.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 3.0
	key.shadow_normal_bias = 1.0
	key.shadow_bias = 0.02
	key.rotation = FrameLook.KEY_ROTATION_DEG * (PI / 180.0)
	_stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_energy = 0.45
	fill.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(65.0), 0.0)
	_stage.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.name = "Rim"
	rim.light_energy = 1.6
	rim.rotation = FrameLook.RIM_ROTATION_DEG * (PI / 180.0)
	_stage.add_child(rim)

	_load_model()
	var r := float(rig.radius)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8.0, 8.0)
	var floor_shader := Shader.new()
	floor_shader.code = ClassPicker.FLOOR_SHADER
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = floor_shader
	floor_mat.set_shader_parameter("fade_radius", r * 3.2)
	var floor_node := MeshInstance3D.new()
	floor_node.name = "Floor"
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	_stage.add_child(floor_node)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array()
	grad.colors = PackedColorArray()
	for i in 17:
		var t := float(i) / 16.0
		grad.add_point(t, Color(0, 0, 0, 0.8 * exp(-t * t * 5.0) * (1.0 - smoothstep(0.7, 1.0, t))))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 256
	gtex.height = 256
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.albedo_texture = gtex
	blob_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blob_mesh := PlaneMesh.new()
	blob_mesh.size = Vector2.ONE
	var blob := MeshInstance3D.new()
	blob.name = "ContactShadow"
	blob.mesh = blob_mesh
	blob.material_override = blob_mat
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.position.y = 0.0004
	blob.scale = Vector3(r * 3.2, 1.0, r * 3.2)
	_stage.add_child(blob)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	_stage.add_child(camera)
	apply_camera()


## Draws the payload under the drone and raises the drone so it stands on it. The box hangs from the lowest
## point of the drawn model, on the mean of the four motors in plan (the thrust centroid), which is the
## same rule Build.payload_centre_m weighs it by, slid fore or aft by Build.payload_fore_m. No payload: the drone is put back and the node removed.
func refresh_payload_model() -> void:
	if _doc_root == null:
		return
	if _payload_node != null and is_instance_valid(_payload_node):
		_stage.remove_child(_payload_node)
		_payload_node.free()
	_payload_node = null
	var spec := PayloadPart.resolve(session.payload())
	var drop := 0.0
	if not spec.is_empty():
		drop = PayloadPart.mount_gap_m(spec) + PayloadPart.size_m(spec).y
	# A model on landing gear carries the box at the belly, at the point Build weighs it and the sim draws it, between the legs;
	# it is raised only by what the box reaches past the feet. With no gear the drone stands on the box.
	var b := session.build(_catalog)
	var gear := _look_nodes.get("gear") as MeshInstance3D
	for nm in DroneLook.PAYLOAD_HIDES:
		var dummy := _look_nodes.get(nm) as MeshInstance3D
		var slot: String = DroneLook.PAYLOAD_HIDES[nm]
		if dummy != null:
			dummy.visible = spec.is_empty() and (not session.selection.has(slot) or String(session.selection[slot]) != "")
	var on_gear := not spec.is_empty() and b != null and gear != null and gear.visible
	var hang := drop
	if on_gear:
		hang = _payload_rest_y + b.payload_attach_m().y
		drop = maxf(0.0, drop - hang)
		hang += drop
	var moved := not is_equal_approx(drop, _payload_drop_m)
	_payload_drop_m = drop
	_doc_root.position.y = _payload_rest_y + drop
	if moved:
		rebuild_picks()
	if spec.is_empty():
		return
	var sum := Vector2.ZERO
	var n := 0
	for corner in ["FL", "FR", "BL", "BR"]:
		var box := picks.box_of("part/motor/%s" % corner)
		if box.size != Vector3.ZERO:
			var c := box.get_center()
			sum += Vector2(c.x, c.z)
			n += 1
	var centre := sum / float(n) if n > 0 else Vector2.ZERO
	_payload_node = PayloadMesh.build(spec)
	# Slid along the centreline by the builder's fore-aft figure, as Build holds it to the frame (nose is -Z).
	var fore_m := b.payload_fore_m() if b != null else 0.0
	_payload_node.position = Vector3(centre.x, hang, centre.y - fore_m)
	if on_gear:
		_payload_node.position = Vector3(0.0, hang, 0.0) + (_doc_root.position + b.payload_attach_m()) * Vector3(1, 0, 1)
	_stage.add_child(_payload_node)


## Loads the class's GLB, standing on y=0 and centred on its bounds; sizes the rig from it.
func _load_model() -> void:
	_model_path = DroneClass.model_path(session.drone_class)
	model = Node3D.new()
	model.name = "Model"
	var root: Node = null
	if ResourceLoader.exists(_model_path):
		var scene := load(_model_path) as PackedScene
		if scene != null:
			root = scene.instantiate()
	if root == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(_model_path, state) == OK:
			root = doc.generate_scene(state)
	rig = CameraRig.new()
	if root != null:
		model.add_child(root)
		# A custom frame draws its OWN layout: the class's arms, motors and props, not the base GLB's four.
		var fid := String(session.selection.get("frame", ""))
		var frame_rec := _catalog.get_part(fid)
		_drawn_frame = _own_layout_frame()
		class_drawn = _drawn_frame != "" and ClassModel.adapt(root as Node3D, frame_rec)
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			if inst.mesh == null:
				continue
			for i in inst.mesh.get_surface_count():
				var mat := inst.mesh.surface_get_material(i) as BaseMaterial3D
				if mat != null:
					mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			if String(inst.name).begins_with(PickRegistry.PROXY_PREFIX):
				continue
			var xf := Transform3D.IDENTITY
			var n: Node = inst
			while n != null and n != root.get_parent():
				if n is Node3D:
					xf = (n as Node3D).transform * xf
				n = n.get_parent()
			var box := xf * inst.get_aabb()
			lo = lo.min(box.position)
			hi = hi.max(box.end)
		if lo.x < INF:
			var centre := (lo + hi) * 0.5
			(root as Node3D).position = Vector3(-centre.x, -lo.y, -centre.z)
			rig = CameraRig.new(0.5 * Vector2(hi.x - lo.x, hi.z - lo.z).length(), hi.y - lo.y)
		_doc_root = root as Node3D
		_payload_rest_y = _doc_root.position.y
		_mount_map = PartSnap.mount_map(root)
		_stash_frame(root)
		_capture_look(root)
	_stage.add_child(model)
	rebuild_picks()
	# A design opened with a payload (a reopened project) draws it now; it used to appear only after the next edit.
	refresh_payload_model()


## The fitted frame's id when ClassModel draws it (a custom layout, tube arms), "" when the class GLB does.
func _own_layout_frame() -> String:
	var fid := String(session.selection.get("frame", ""))
	return fid if ClassModel.wanted(_catalog.get_part(fid), fid) else ""


## A frame swap that changes what draws the frame (tube arms to plate arms, F5): the model is loaded again for the frame now
## fitted, the camera left where it is. A drone with an editable frame document redraws its own plates and never comes here.
func _redraw_swapped_frame() -> void:
	if model == null or _frame_orig != null or _own_layout_frame() == _drawn_frame:
		return
	var kept := rig
	_clear_drawn_extras()
	if _pack_label != null:
		_pack_label.get_parent().remove_child(_pack_label)
		_pack_label.queue_free()
		_pack_label = null
	_stage.remove_child(model)
	model.queue_free()
	_load_model()
	rig = kept
	_reapply_strength.call_deferred()


## Records each swappable node as drawn, with the local point it is scaled about (SwapLook).
func _capture_look(root: Node) -> void:
	var drawn := DesignSession.default_for_class(session.drone_class)
	_drawn_selection = drawn.selection.duplicate() if drawn != null else session.selection.duplicate()
	_look = DroneLook.capture(root)
	_look_base = _look["base"]
	_look_nodes = _look["nodes"]


## The pack's cells (wrap and end shrink), bottom and top (local y): the strap and pad excluded.
static func _wrap_extent_y(mesh: Mesh) -> Vector2:
	return DroneLook.wrap_extent_y(mesh)


## Redraws every swappable part at its fitted part's catalog size (SwapLook), relabels a swapped
## pack, and regenerates the pick shapes from the moved meshes.
func apply_look() -> void:
	_redraw_swapped_frame()
	if _look_base.is_empty():
		return
	var t := SwapLook.transforms(_look_base, _drawn_selection, session.selection, _catalog)
	for node_name in t:
		var node := _look_nodes[node_name] as MeshInstance3D
		node.transform = t[node_name]["xf"]
		node.visible = t[node_name]["visible"]
	DroneLook.payload_replaces_pod(_look_nodes, not PayloadPart.resolve(session.payload()).is_empty())
	_update_pack_label()
	_draw_extra_instances()
	rebuild_picks()
	_apply_marks()


## The extra instances ("battery#2" ...) and the packs' mounts: DroneLook, the same drawing the sim flies.
func _draw_extra_instances() -> void:
	_clear_drawn_extras()
	_extra_nodes = DroneLook.draw_extras(_look, _drawn_selection, session.selection, _catalog)
	_extra_nodes.append_array(HardwareLook.draw(_look, session.build(_catalog)))
	_extra_nodes.append_array(GuardLook.draw(_look, session.build(_catalog)))


func _clear_drawn_extras() -> void:
	for old in _extra_nodes:
		if is_instance_valid(old):
			(old as Node).get_parent().remove_child(old)
			(old as Node).free()
	_extra_nodes.clear()


## The model is printed with its seed pack's label; a swapped pack loses that print (it would lie)
## and wears its own figures on top instead.
func _update_pack_label() -> void:
	var node := _look_nodes.get("battery") as MeshInstance3D
	if node == null:
		return
	var id := String(session.selection.get("battery", ""))
	var swapped := id != String(_drawn_selection.get("battery", ""))
	if _plain_wrap == null:
		_plain_wrap = StandardMaterial3D.new()
		_plain_wrap.albedo_color = Color(0.11, 0.11, 0.12)
		_plain_wrap.roughness = 0.55
	for i in node.mesh.get_surface_count():
		var mat := node.mesh.surface_get_material(i)
		if mat != null and String(mat.resource_name).begins_with("lipo_wrap"):
			node.set_surface_override_material(i, _plain_wrap if swapped else null)
	if _pack_label == null:
		_pack_label = Label3D.new()
		_pack_label.name = "PackLabel"
		_pack_label.font_size = 48
		_pack_label.pixel_size = 0.0001
		_pack_label.outline_size = 0
		_pack_label.modulate = Color(0.85, 0.85, 0.85)
		_pack_label.shaded = false
		_pack_label.double_sided = false
		_pack_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.get_parent().add_child(_pack_label)
	_pack_label.visible = swapped and node.visible
	if not _pack_label.visible:
		return
	_pack_label.text = SwapLook.pack_label(_catalog.get_part(id))
	var top := _wrap_extent_y(node.mesh).y
	var at := node.transform * Vector3(0, top, 0)
	# Flat on the top face, reading along the pack (the way the drawn labels read).
	_pack_label.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5),
		at + Vector3(0, 0.0004, 0))


## The text a swapped pack wears, or "" when it wears the drawn print.
func pack_label_text() -> String:
	return _pack_label.text if _pack_label != null and _pack_label.visible else ""


## Regenerates every pick shape from the model's current meshes. The one call any mesh change makes.
func rebuild_picks() -> void:
	picks.rebuild(model, _stage)
	_rebuild_callout_hulls()


# ---------------------------------------------------------------------------
# The panel: five numbers, nothing else
# ---------------------------------------------------------------------------

## The eye button: an open eye while labels show, struck through while hidden.
class LabelsEye extends Button:
	var _ds: DesignSpace

	func _init(ds: DesignSpace) -> void:
		_ds = ds
		flat = true
		focus_mode = Control.FOCUS_NONE
		anchor_top = 1.0
		anchor_bottom = 1.0

	func _draw() -> void:
		var c := Color(0.93, 0.93, 0.93) if is_hovered() else Color(0.58, 0.58, 0.58)
		var o := size * 0.5
		var pts := PackedVector2Array()
		for i in 21:
			var t := float(i) / 20.0
			var x := lerpf(-9.0, 9.0, t)
			pts.append(o + Vector2(x, -5.0 * sin(PI * t)))
		for i in range(20, -1, -1):
			var t := float(i) / 20.0
			var x := lerpf(-9.0, 9.0, t)
			pts.append(o + Vector2(x, 5.0 * sin(PI * t)))
		draw_polyline(pts, c, 1.5, true)
		draw_circle(o, 2.5, c)
		if _ds != null and _ds.labels_hidden:
			draw_line(o + Vector2(-8, 8), o + Vector2(8, -8), c, 1.5, true)


## Sizes the scroll to its content, no taller than the window leaves under the title.
func _fit_panel() -> void:
	if panel_scroll == null:
		return
	var head := 0.0
	for c in panel.get_children():
		if c != panel_scroll and (c as Control).visible:
			head += (c as Control).get_combined_minimum_size().y + 10.0
	var room := maxf(80.0, size.y - panel.offset_top - PANEL_EDGE - head)
	panel_scroll.custom_minimum_size.y = minf(panel_body.get_combined_minimum_size().y, room)


func _build_panel() -> void:
	panel = VBoxContainer.new()
	panel.name = "Readouts"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -PANEL_W - PANEL_EDGE
	panel.offset_right = -PANEL_EDGE
	panel.offset_top = 48
	panel.offset_bottom = 400
	panel.add_theme_constant_override("separation", 10)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_TITLE)
	title_label.add_theme_color_override("font_color", INK)
	panel.add_child(title_label)
	var rule := ColorRect.new()
	rule.color = INK_FAINT
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)
	# Everything under the title scrolls (wheel or trackpad; the theme draws no scrollbar), so the payload's controls are
	# reachable at any window height. The scroll is as tall as its content, up to what the window has left (_fit_panel).
	panel_scroll = ScrollContainer.new()
	panel_scroll.name = "ReadoutsScroll"
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(panel_scroll)
	panel_body = VBoxContainer.new()
	panel_body.name = "ReadoutsBody"
	panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_theme_constant_override("separation", 10)
	panel_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_scroll.add_child(panel_body)
	panel_body.minimum_size_changed.connect(_fit_panel)
	resized.connect(_fit_panel)
	# The selected battery's charge: "4S 1500mAh · 62%" and a plug that charges it.
	charge_chip = ChargeChip.new()
	charge_chip.charged.connect(_on_chip_charged)
	panel_body.add_child(charge_chip)
	# "2 issues": the count of warning pins; the sentences are on the pins (Section 8).
	issues_label = Label.new()
	issues_label.name = "Issues"
	issues_label.visible = false
	issues_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	issues_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	issues_label.add_theme_color_override("font_color", WARN_INK)
	panel_body.add_child(issues_label)

	# Five stacked units in a two-column grid: the ring with its number inside, the icon beneath,
	# a short label below that, and the amber mark of any warning that moves it.
	var rows := [["auw_g", "Mass"], ["thrust_to_weight", "Thrust : weight"],
		["hover_throttle", "Hover"], ["flight_time_min", "Flight (est.)"],
		["top_speed_kmh", "Top speed (est.)"]]
	var grid := GridContainer.new()
	grid.name = "ReadoutGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_body.add_child(grid)
	for row in rows:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gauge := ReadoutGauge.new(String(row[0]))
		if row[0] == "top_speed_kmh":
			gauge.mouse_filter = Control.MOUSE_FILTER_PASS   # so its tooltip (what the figure assumes) can show
		var val := Label.new()
		val.name = String(row[0])
		val.set_anchors_preset(Control.PRESET_FULL_RECT)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		val.add_theme_color_override("font_color", INK)
		gauge.add_child(val)
		box.add_child(gauge)
		box.add_child(ReadoutGauge.Icon.new(String(row[0])))
		var cap := Label.new()
		cap.text = String(row[1])
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		cap.add_theme_color_override("font_color", INK_MUTED)
		box.add_child(cap)
		var mark := Button.new()
		mark.name = "mark_" + String(row[0])
		mark.flat = true
		mark.visible = false
		mark.focus_mode = Control.FOCUS_NONE
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mark.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			mark.add_theme_color_override(st, WARN_INK)
		mark.pressed.connect(open_readout_warning.bind(String(row[0])))
		box.add_child(mark)
		gauges[row[0]] = gauge
		mark_buttons[row[0]] = mark
		var dl := Label.new()
		dl.name = "delta_" + String(row[0])
		dl.visible = false
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		dl.add_theme_color_override("font_color", INK_MUTED)
		box.add_child(dl)
		var track := Control.new()
		track.custom_minimum_size = Vector2(DELTA_TRACK_W, 3)
		track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.visible = false
		var tick := ColorRect.new()
		tick.color = INK_FAINT
		tick.position = Vector2(DELTA_TRACK_W * 0.5, -1)
		tick.size = Vector2(1, 5)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(tick)
		var bar := ColorRect.new()
		bar.color = INK
		bar.size = Vector2(0, 3)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(bar)
		box.add_child(track)
		grid.add_child(box)
		value_labels[row[0]] = val
		delta_labels[row[0]] = dl
		delta_bars[row[0]] = bar

	# The payload: its kind, mass and box, and under them the lift line beside the numbers it is about.
	payload_panel = PayloadPanel.new(self)
	panel_body.add_child(payload_panel)
	_fit_panel()

	home_button = Button.new()
	home_button.name = "Home"
	home_button.text = "Home  (H)"
	home_button.flat = true
	home_button.focus_mode = Control.FOCUS_NONE
	home_button.anchor_top = 1.0
	home_button.anchor_bottom = 1.0
	home_button.offset_left = 32
	home_button.offset_right = 140
	home_button.offset_top = -56
	home_button.offset_bottom = -24
	home_button.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	home_button.add_theme_color_override("font_color", INK_MUTED)
	home_button.add_theme_color_override("font_hover_color", INK)
	home_button.add_theme_color_override("font_pressed_color", INK)
	home_button.pressed.connect(go_home)
	add_child(home_button)

	labels_button = LabelsEye.new(self)
	labels_button.name = "LabelsToggle"
	labels_button.tooltip_text = "Show or hide labels  (L)"
	labels_button.offset_left = 32
	labels_button.offset_right = 60
	labels_button.offset_top = -96
	labels_button.offset_bottom = -64
	labels_button.pressed.connect(toggle_labels)
	add_child(labels_button)

	projects_button = Button.new()
	projects_button.name = "Projects"
	projects_button.text = "\u2039 Projects"
	projects_button.tooltip_text = "Save, and go to the list of all your drones"
	projects_button.flat = true
	projects_button.focus_mode = Control.FOCUS_NONE
	projects_button.offset_left = 32
	projects_button.offset_right = 140
	projects_button.offset_top = 20
	projects_button.offset_bottom = 52
	projects_button.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	projects_button.add_theme_color_override("font_color", INK_MUTED)
	projects_button.add_theme_color_override("font_hover_color", INK)
	projects_button.add_theme_color_override("font_pressed_color", INK)
	projects_button.pressed.connect(func(): projects_requested.emit())
	add_child(projects_button)

	back_button = Button.new()
	back_button.name = "Back"
	back_button.text = "\u2039 Classes"
	back_button.tooltip_text = "Change this drone's class"
	back_button.flat = true
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.offset_left = 148
	back_button.offset_right = 256
	back_button.offset_top = 20
	back_button.offset_bottom = 52
	back_button.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	back_button.add_theme_color_override("font_color", INK_MUTED)
	back_button.add_theme_color_override("font_hover_color", INK)
	back_button.add_theme_color_override("font_pressed_color", INK)
	back_button.pressed.connect(func(): back_requested.emit())
	add_child(back_button)


# ---------------------------------------------------------------------------
# Save and open (PLAN Section 9; the file format is DesignFile)
# ---------------------------------------------------------------------------

func _build_file_bar() -> void:
	file_bar = DesignFileBar.new()
	add_child(file_bar)
	file_bar.save_pressed.connect(save_design)
	file_bar.save_as_pressed.connect(open_save_as)
	file_bar.open_pressed.connect(open_open_dialog)
	file_bar.fly_pressed.connect(func(): fly_requested.emit())
	file_bar.identity_pressed.connect(toggle_identity)
	identity_sheet = DsIdentity.sheet()
	add_child(identity_sheet)
	refresh_identity()
	file_bar.field_pressed.connect(func(): field_requested.emit())
	file_bar.mission_pressed.connect(func(): mission_requested.emit())
	file_bar.flights_pressed.connect(func(): open_flights())
	file_bar.save_as_confirmed.connect(func(n: String): save_design(n))
	file_bar.project_chosen.connect(func(path: String): project_open_requested.emit(path))
	file_bar.project_delete_confirmed.connect(delete_project)
	file_bar.open_chosen.connect(func(f: String): open_design(f))
	file_bar.show_name(shown_title())


## Save under `p_name` (or the design's own name). With no name at all the Save-as dialog opens.
## {ok, reason}; a refusal shows its one line in amber in the dialog.
func save_design(p_name: String = "") -> Dictionary:
	var n := p_name.strip_edges() if p_name != "" else design_name
	if n == "":
		open_save_as()
		return {"ok": false, "reason": "Give the design a name."}
	var saved := Ops.run("save_design", op_ctx(), {"name": n})
	var r := {"ok": bool(saved["ok"]), "reason": String(saved.get("error", "")), "path": saved.get("path", "")}
	if not r["ok"]:
		if not file_bar.dialog_open():
			open_save_as()
		file_bar.show_reason(String(r["reason"]))
		return r
	design_name = n
	design_source = "design file"
	project_name = n
	project_name_given.emit(n, p_name != "")
	file_bar.show_name(n)
	refresh_identity()   # the middle pill carries the name too
	file_bar.show_status("Saved")
	file_bar.close_dialog()
	return r


## Cmd+S (Cmd+Shift+S with `as_new`). A drone the shell already keeps in a file is saved IN PLACE: it was opening Save as for a
## project that was saved and reopened (such a design has a project but no design-file name), so Cmd+S asked for a name it already
## had. Save as opens only for Cmd+Shift+S, or when there is nothing to save in place. A design with a design-file name writes that
## file too. Returns which it did: "saved", "save as".
func save_shortcut(as_new := false) -> String:
	if as_new:
		open_save_as()
		return "save as"
	var in_place := save_in_place.is_valid() and bool(save_in_place.call())
	if design_name != "":
		save_design()
		return "saved"
	if in_place:
		file_bar.show_status("Saved")
		return "saved"
	open_save_as()
	return "save as"


## Set by the shell: writes the open drone to its own file now; false when it has none (`save_shortcut`).
var save_in_place: Callable


func open_save_as() -> void:
	file_bar.open_save_as(design_name)


func open_open_dialog() -> void:
	file_bar.open_open(recent_designs(), ProjectRows.list(null), _current_project_path())


## Set by the shell: keeps the open build as its own project before a saved design replaces it. Returns {ok, reason}.
var keep_before_open: Callable


## The path of the drone open in the shell ("" when the shell has none to name); the shell sets `current_project`.
var current_project: Callable


func _current_project_path() -> String:
	return String(current_project.call()) if current_project.is_valid() else ""


## Deletes a drone from the Open dialog's Projects section: a move to the trash folder (ProjectLibrary.delete), never an
## unlink. The drone open now is refused. Tells the shell (`project_deleted`) and redraws the section.
func delete_project(path: String) -> bool:
	if path == "" or path == _current_project_path():
		return false
	Ops.run_on_file("delete_project", OpCtx.for_file(path, ProjectLibrary.root, custom_parts_path, _catalog, false))
	project_deleted.emit(path)
	file_bar.refresh_projects(ProjectRows.list(null))
	return true


## Saved design file names, most recently written first.
func recent_designs() -> Array:
	var files := Array(DesignFile.list())
	var stamp := func(f: String) -> int: return FileAccess.get_modified_time(DesignFile.dir + "/" + f)
	files.sort_custom(func(a, b): return stamp.call(a) > stamp.call(b) or (stamp.call(a) == stamp.call(b) and a < b))
	return files


## Opens `file_name` from the designs folder. A refusal changes nothing and shows its one line
## in amber in the dialog; a load replaces the session (undo history starts empty). {ok, reason}.
func open_design(file_name: String) -> Dictionary:
	var r := DesignFile.load_file(DesignFile.dir + "/" + file_name, _catalog)
	if r["ok"] and (r["session"] as DesignSession).drone_class != session.drone_class:
		r = {"ok": false, "reason": "That design is a %s; open it from the class picker." % String(
			DroneClass.by_id((r["session"] as DesignSession).drone_class).get("name", "different drone")), "session": null, "name": ""}
	if not r["ok"]:
		if not file_bar.dialog_open():
			open_open_dialog()
		file_bar.show_reason(String(r["reason"]))
		file_bar.show_status("")
		return r
	# The shell keeps the build being replaced as its own project first; a copy that cannot be written stops the open.
	if keep_before_open.is_valid():
		var kept: Dictionary = keep_before_open.call()
		if not bool(kept.get("ok", true)):
			if not file_bar.dialog_open():
				open_open_dialog()
			file_bar.show_reason(String(kept.get("reason", "Could not keep your current build.")))
			file_bar.show_status("")
			return {"ok": false, "reason": String(kept.get("reason", ""))}
	session.changed.disconnect(_sync)
	session.rejudged.disconnect(_on_rejudged)
	session = r["session"]
	session.changed.connect(_sync)
	session.rejudged.connect(_on_rejudged)
	design_source = "design file"
	design_name = String(r["name"]) if String(r["name"]) != "" else file_name.get_basename()
	close_slot()
	set_frame_tool("")
	select("")
	_after_change()
	file_bar.show_name(shown_title())
	file_bar.show_status("Opened")
	file_bar.close_dialog()
	return {"ok": true, "reason": ""}


# ---------------------------------------------------------------------------
# Hover name and the inspector
# ---------------------------------------------------------------------------

func _build_inspector() -> void:
	_hover_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = OUTLINE_SHADER
	_hover_mat.shader = sh
	_hover_mat.set_shader_parameter("ink", HOVER_INK)
	_hover_mat.set_shader_parameter("width_px", HOVER_WIDTH_PX)
	_select_mat = ShaderMaterial.new()
	_select_mat.shader = sh
	_select_mat.set_shader_parameter("ink", SELECT_INK)
	_select_mat.set_shader_parameter("width_px", SELECT_WIDTH_PX)

	_pad_marker = MeshInstance3D.new()
	_pad_marker.name = "PadMarker"
	_pad_marker.mesh = CylinderMesh.new()
	_pad_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pad_marker.visible = false
	_stage.add_child(_pad_marker)
	for sel in [false, true]:
		var hull := MeshInstance3D.new()
		hull.name = "MotorHull" + ("Selected" if sel else "Hover")
		var cyl := CylinderMesh.new()
		cyl.radial_segments = 48
		cyl.rings = 1
		hull.mesh = cyl
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hull.visible = false
		_stage.add_child(hull)
		_motor_hulls[sel] = hull

	hover_label = Label.new()
	hover_label.name = "HoverName"
	hover_label.visible = false
	hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	hover_label.add_theme_color_override("font_color", INK)
	hover_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	hover_label.add_theme_constant_override("shadow_offset_x", 1)
	hover_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(hover_label)

	inspector = VBoxContainer.new()
	inspector.name = "Inspector"
	inspector.visible = false
	inspector.anchor_left = 1.0
	inspector.anchor_right = 1.0
	inspector.anchor_top = 1.0
	inspector.anchor_bottom = 1.0
	# Ends before the readouts column (never over it), however tall a warning's sentence and the suggestions make it.
	inspector.offset_right = -(PANEL_W + PANEL_EDGE) - 16.0
	inspector.offset_left = inspector.offset_right - 300.0
	inspector.offset_top = -24
	inspector.offset_bottom = -24
	inspector.grow_vertical = Control.GROW_DIRECTION_BEGIN
	inspector.add_theme_constant_override("separation", 2)
	inspector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(inspector)


# ---------------------------------------------------------------------------
# Frame edits (Section 4): the tools, the click on a plate, the regenerated plates
# ---------------------------------------------------------------------------

func _build_frame_tools() -> void:
	tool_row = FrameToolRow.new()
	tool_row.offset_left = 32
	tool_row.offset_top = 64
	tool_row.offset_right = 32 + 300
	tool_row.visible = false
	add_child(tool_row)
	tool_row.tool_chosen.connect(set_frame_tool)
	tool_row.drill_size_chosen.connect(func(d: float):
		drill_d_mm = d
		_update_tool_row())
	tool_row.pocket_shape_chosen.connect(func(shape: String):
		pocket_shape = shape
		_update_tool_row())
	tool_row.fill_pressed.connect(fill_selected)
	tool_row.thickness_committed.connect(set_plate_thickness)
	tool_row.width_committed.connect(set_arm_width)
	tool_row.undo_pressed.connect(undo)
	tool_row.redo_pressed.connect(redo)
	tool_row.plan_editor_pressed.connect(func(): open_part_sheet("frame", "shape"))


## Whether the tool row shows: a frame region of an editable frame (the 5") is the selection.
func frame_tools_shown() -> bool:
	return tool_row != null and tool_row.visible


func _update_tool_row() -> void:
	if tool_row == null:
		return
	var want := selected.begins_with("frame/") and session.frame_editable()
	tool_row.visible = want
	if shelf != null and _sv == null:
		# (While the 3D strength view is up the shelf stays out of the way: it would come back half under the panel.)
		# The tool row and the shelf share the left column; frame editing has it while a plate is
		# selected.
		shelf.visible = not want
	if not want:
		frame_tool = ""
		return
	var plate := selected_plate()
	var doc := session.frame_document()
	var pd: Dictionary = doc.plates[plate] if plate >= 0 else {}
	var width := FrameTools.arm_width(doc, plate) if plate >= 0 and String(pd.get("role", "")) == AirframeDocument.ROLE_ARM else 1.0
	tool_row.show_state(frame_tool, drill_d_mm, pocket_shape, pd, width, session.can_undo(), session.can_redo())
	tool_row.show_change(frame_change_text())


## Arms one tool ("" for none). A click on the stage then drills or fills instead of selecting;
## with Pocket, a drag on a plate cuts instead of orbiting.
func set_frame_tool(tool: String) -> void:
	frame_tool = tool if tool in ["drill", "pocket", "fill"] else ""
	tool_row.show_reason("")
	_update_tool_row()


## The GLB scene's transform on the stage: what `FrameView` maps plan mm through.
func doc_xf() -> Transform3D:
	return PickRegistry._xform_to(_doc_root, _stage) if _doc_root != null else Transform3D.IDENTITY


## The document plate the selection is on (an arm, its pad, a plate, or a cut in one); -1 if none.
func selected_plate() -> int:
	var doc := session.frame_document()
	if doc == null:
		return -1
	var p := selected.split("/")
	if p.size() < 3 or p[0] != "frame":
		return -1
	match p[1]:
		"arm", "pad": return session.plate_of_mesh("frame_arm_" + p[2])
		"plate": return session.plate_of_mesh("frame_plate_" + p[2])
		"hole", "pocket":
			for i in doc.plates.size():
				if String((doc.plates[i] as Dictionary).get("owner", "")) == p[2]:
					return i
	return -1


## The plate address a cut address belongs to (a filled hole's selection falls back to its plate).
func _plate_address_of(address: String) -> String:
	var p := address.split("/")
	if p.size() >= 3 and p[0] == "frame" and p[1] in ["hole", "pocket"]:
		var plate_owner := p[2]
		if plate_owner.begins_with("arm_"):
			return "frame/arm/" + plate_owner.substr(4)
		if plate_owner.begins_with("plate_"):
			return "frame/plate/" + plate_owner.substr(6)
	return ""


## What is under `ndc` as a frame plate: {plate, hole (-1 unless a cut's proxy), point_mm (plan),
## address, position (stage)}; {address} for something that is not a plate; {} for nothing.
func plate_hit(ndc: Vector2) -> Dictionary:
	var ray := rig.ray(ndc)
	var all := picks.hits(ray["origin"], ray["dir"])
	if all.is_empty() or session.frame_document() == null:
		return {}
	# The first FRAME hit: with a frame tool in hand, a prop blade or a wire over the arm is not what
	# the click is about. Anything frame that is not a plate (a standoff, a screw) still refuses.
	var h: Dictionary = all[0]
	for x in all:
		if String(x["address"]).begins_with("frame/"):
			h = x
			break
	var node_name := String((h["entry"]["node"] as Node).name)
	var plate := session.plate_of_mesh(node_name)
	var hole := -1
	if plate < 0:
		var ph := session.hole_of_proxy(node_name)
		plate = ph.x
		hole = ph.y
	if plate < 0:
		return {"address": String(h["address"])}
	return {"plate": plate, "hole": hole, "point_mm": FrameView.plan_point(h["position"], doc_xf()),
		"address": String(h["address"]), "position": h["position"]}


## Drill: a `drill_d_mm` hole where `ndc` meets a plate. Returns the verdict.
func drill_at(ndc: Vector2) -> Dictionary:
	var hit := plate_hit(ndc)
	if not hit.has("plate"):
		return _frame_result(FrameTools.refuse("Drill on a plate or an arm."))
	return _frame_result(_frame_op("frame_drill", {"plate": int(hit["plate"]), "x_mm": hit["point_mm"].x, "y_mm": hit["point_mm"].y, "d_mm": drill_d_mm}))


## Fill: the hole or pocket under `ndc` back in.
func fill_at(ndc: Vector2) -> Dictionary:
	var hit := plate_hit(ndc)
	if int(hit.get("hole", -1)) < 0:
		return _frame_result(FrameTools.refuse("Click a hole or a pocket to fill it."))
	return _frame_result(_frame_op("frame_fill", {"plate": int(hit["plate"]), "hole": int(hit["hole"])}))


## The Fill button: fills the selected hole or pocket at once; with anything else selected, arms the
## Fill tool so the next click picks the cut.
func fill_selected() -> Dictionary:
	var p := selected.split("/")
	if p.size() >= 4 and p[0] == "frame" and p[1] in ["hole", "pocket"]:
		var at := session.hole_of_proxy("pick_%s_%s_%s" % [p[1], p[2], p[3]])
		if at.x >= 0:
			return _frame_result(_frame_op("frame_fill", {"plate": at.x, "hole": at.y}))
	set_frame_tool("fill")
	return {}


## Pocket: dragged from `ndc_a` (on a plate) to `ndc_b`, as a rectangle (along an arm's axis on an
## arm) or a slot, on the plate the drag started on.
func pocket_between(ndc_a: Vector2, ndc_b: Vector2) -> Dictionary:
	var hit := plate_hit(ndc_a)
	if not hit.has("plate"):
		return _frame_result(FrameTools.refuse("Start the pocket on a plate or an arm."))
	var doc := session.frame_document()
	var plate: Dictionary = doc.plates[int(hit["plate"])]
	var top := AirframeDocument.plate_z_mm(plate) + AirframeDocument.plate_thickness_mm(plate)
	var ray := rig.ray(ndc_b)
	var end := FrameView.ray_on_plane(ray["origin"], ray["dir"], top, doc_xf())
	if end.is_empty():
		return _frame_result(FrameTools.refuse("Drag across the plate to size the pocket."))
	var a := FrameView.ray_on_plane(rig.ray(ndc_a)["origin"], rig.ray(ndc_a)["dir"], top, doc_xf())
	var pa: Vector2 = a["point"] if not a.is_empty() else hit["point_mm"]
	var pb: Vector2 = end["point"]
	return pocket_from_to(int(hit["plate"]), pa, pb)


## The pocket a drag from `a` to `b` (plan mm) on plate `plate_index` cuts. The seam both the drag
## and the tests call.
func pocket_from_to(plate_index: int, a: Vector2, b: Vector2) -> Dictionary:
	return _frame_result(_frame_op("frame_pocket", {"plate": plate_index, "shape": pocket_shape, "a": [a.x, a.y], "b": [b.x, b.y],
		"slot_width_mm": POCKET_SLOT_WIDTH_MM}))


func set_plate_thickness(mm: float) -> Dictionary:
	return _frame_result(_frame_op("frame_set_plate_thickness", {"plate": selected_plate(), "thickness_mm": mm}))


func set_arm_width(width_scale: float) -> Dictionary:
	return _frame_result(_frame_op("frame_set_arm_width", {"plate": selected_plate(), "scale": width_scale}))


## One frame edit through the command layer (the same op MCP runs); its FrameTools verdict, as the tool row shows it.
func _frame_op(op_name: String, args: Dictionary) -> Dictionary:
	var out := Ops.run(op_name, op_ctx(), args)
	return out["_verdict"] if out.has("_verdict") else {"ok": false, "reason": String(out.get("error", "refused"))}


## After a frame op: an applied edit moves everything (`_after_change`, which redraws the edited
## plates); a refused one shows its reason in the warning accent and touches nothing else.
func _frame_result(verdict: Dictionary) -> Dictionary:
	last_frame_verdict = verdict
	if verdict.get("ok", false):
		_sync()
		tool_row.show_reason("")
	else:
		tool_row.show_reason(String(verdict.get("reason", "")))
		_update_tool_row()
	return verdict


## The refusal line as shown ("" when hidden).
func frame_reason_text() -> String:
	return tool_row.reason_label.text if tool_row.reason_label.visible else ""


## What the edits so far did, in words: "Frame: 1 hole drilled, -0.05 g". "" when unedited.
func frame_change_text() -> String:
	var doc := session.frame_document()
	if doc == null or _frame_orig == null or doc.plates.size() != _frame_orig.plates.size():
		return ""
	var drilled := 0
	var pocketed := 0
	var filled := 0
	var thick := 0
	var wide := 0
	for i in doc.plates.size():
		var now := FrameTools.hole_names(doc.plates[i])
		var was := FrameTools.hole_names(_frame_orig.plates[i])
		for n in now:
			if not was.has(n):
				if String(n).begins_with("pick_pocket_"):
					pocketed += 1
				else:
					drilled += 1
		for n in was:
			if not now.has(n):
				filled += 1
		if absf(AirframeDocument.plate_thickness_mm(doc.plates[i]) - AirframeDocument.plate_thickness_mm(_frame_orig.plates[i])) > 1.0e-9:
			thick += 1
		if String((doc.plates[i] as Dictionary).get("role", "")) == AirframeDocument.ROLE_ARM \
				and absf(FrameTools.arm_width(doc, i) - FrameTools.arm_width(_frame_orig, i)) > 1.0e-9:
			wide += 1
	var parts: Array = []
	for pair in [[drilled, "hole drilled", "holes drilled"], [pocketed, "pocket cut", "pockets cut"],
			[filled, "cut filled", "cuts filled"], [thick, "plate thickness changed", "plate thicknesses changed"],
			[wide, "arm width changed", "arm widths changed"]]:
		if int(pair[0]) > 0:
			parts.append("%d %s" % [pair[0], pair[1] if int(pair[0]) == 1 else pair[2]])
	if parts.is_empty():
		return ""
	var dg := float(FittedFrame.drawn(doc)["mass_g"]) - float(FittedFrame.drawn(_frame_orig)["mass_g"])
	return "Frame: %s, %+.2f g" % [", ".join(PackedStringArray(parts)), dg]


## Keeps what each plate looked like in the GLB (its mesh and its cut proxies), so an unedited plate
## (or one undone back to as drawn) shows the GLB's own mesh again.
func _stash_frame(root: Node) -> void:
	var doc := session.frame_document()
	if doc == null:
		return
	_frame_orig = AirframeDocument.from_dictionary(doc.to_dictionary())
	for plate in doc.plates:
		var mesh_name := FrameTools.plate_mesh(plate)
		if mesh_name == "":
			continue
		var node := root.find_child(mesh_name, true, false) as MeshInstance3D
		if node == null:
			continue
		_glb_meshes[mesh_name] = node.mesh
		var plate_owner := String((plate as Dictionary).get("owner", ""))
		var mine: Array = []
		for kind in ["hole", "pocket"]:
			for proxy in root.find_children("%s%s_%s_*" % [PickRegistry.PROXY_PREFIX, kind, plate_owner], "MeshInstance3D", true, false):
				mine.append(proxy)
		_glb_proxies[plate_owner] = mine
	_generate_frame(root, doc)


## Section 6: the 5" frame drawn by FrameGen, never by the GLB. Every plate node keeps its name (so
## picking and the frame tools find it) but gets the generated two-surface mesh; the GLB's standoff and
## screw nodes are hidden (PickRegistry skips hidden meshes) and replaced by one instance per document
## hardware item, under `frame_hardware_gen`, carrying the same node names.
func _generate_frame(root: Node, doc: AirframeDocument) -> void:
	if face_material == null:
		face_material = FrameLook.face_material()
	if edge_material == null:
		edge_material = FrameLook.edge_material()
	for plate in doc.plates:
		var mesh_name := FrameTools.plate_mesh(plate)
		if mesh_name == "":
			continue
		var node := root.find_child(mesh_name, true, false) as MeshInstance3D
		if node == null or not _glb_meshes.has(mesh_name):
			continue
		_gen_meshes[mesh_name] = _plate_gen_mesh(node, plate)
		_plate_edited[mesh_name] = false
		node.mesh = _gen_meshes[mesh_name]
	if doc.hardware.is_empty():
		return
	var mats := {"standoff": FrameLook.standoff_material(), "screw": FrameLook.screw_material()}
	for glb in root.find_children("frame_s*", "MeshInstance3D", true, false):
		if String(glb.name).begins_with("frame_standoff_") or String(glb.name).begins_with("frame_screw_"):
			(glb as MeshInstance3D).visible = false
	hardware_root = FrameGen.hardware_node(doc, mats)
	root.add_child(hardware_root)


func _plate_gen_mesh(node: MeshInstance3D, plate: Dictionary) -> ArrayMesh:
	var mat := face_material
	var turn := String(plate.get("role", "")) != AirframeDocument.ROLE_ARM
	return FrameGen.plate_mesh(plate, PickRegistry._xform_to(node, _doc_root_of(node)).affine_inverse(),
		mat, edge_material, turn)


func _doc_root_of(node: Node) -> Node:
	return _doc_root if _doc_root != null else node.owner


static func _same_plate(a: Dictionary, b: Dictionary) -> bool:
	return a.get("outline") == b.get("outline") and a.get("holes") == b.get("holes") \
		and is_equal_approx(float(a.get("thickness_mm", 0.0)), float(b.get("thickness_mm", 0.0))) \
		and is_equal_approx(float(a.get("z_mm", 0.0)), float(b.get("z_mm", 0.0)))


## Whether plate `index` is drawn from the document (edited) rather than by the GLB.
func plate_regenerated(index: int) -> bool:
	var doc := session.frame_document()
	if doc == null or _doc_root == null:
		return false
	var mesh_name := FrameTools.plate_mesh(doc.plates[index])
	if mesh_name == "":
		return false
	var node := _doc_root.find_child(mesh_name, true, false) as MeshInstance3D
	return node != null and bool(_plate_edited.get(String(node.name), false))


## Redraws every EDITED plate from the document (FrameView: split, clip, extrude, same material) with
## fresh pick proxies for its cuts; an unedited plate gets the GLB's mesh and proxies back. The pick
## shapes follow in `rebuild_picks` (apply_look), so a drilled hole is pickable at once.
## A frame swap (or its undo) puts another frame's document on the session: that frame's own drawing becomes
## the "as drawn" baseline, so it is shown whole and is not read as edits to the frame that was fitted.
func _sync_frame_baseline() -> void:
	var doc := session.frame_document()
	if doc == null or _frame_orig == null or _doc_root == null or _frame_orig.id == doc.id:
		return
	var path := DesignSession.frame_document_path(doc.id)
	if path == "":
		return
	_frame_orig = AirframeDocument.load_from(path)
	if hardware_root != null and is_instance_valid(hardware_root):
		if hardware_root.get_parent() != null:
			hardware_root.get_parent().remove_child(hardware_root)
		hardware_root.free()
	hardware_root = null
	_generate_frame(_doc_root, _frame_orig)
	_reapply_strength.call_deferred()


func regenerate_frame() -> void:
	var doc := session.frame_document()
	if doc == null or _frame_orig == null or _doc_root == null:
		return
	_draw_added_plates(doc)
	for i in doc.plates.size():
		var plate: Dictionary = doc.plates[i]
		var mesh_name := FrameTools.plate_mesh(plate)
		if mesh_name == "":
			continue
		var node := _doc_root.find_child(mesh_name, true, false) as MeshInstance3D
		if node == null or not _glb_meshes.has(mesh_name):
			continue
		var edited := i >= _frame_orig.plates.size() or not _same_plate(plate, _frame_orig.plates[i])
		_draw_plate(node, plate, edited)
	_reapply_strength()


# ---------------------------------------------------------------------------
# The strength map on the 3D frame (frame work item 4): material overrides on the arm meshes, nothing else touched
# ---------------------------------------------------------------------------

## The spec being shown (`StrengthColours3D.of_block`), {} when the frame has its normal look; the meshes wearing a colour (mesh -> the
## override it had before), the marker at the first place to break and the small legend.
var _strength_spec := {}
var _strength_worn := {}
var _strength_marker: MeshInstance3D
var _strength_rings: Array = []   ## the bolted joints' rings on the 3D frame (frame work item 6), one MeshInstance3D each, named strength_joint_<id>
var _strength_others := {}   ## mesh -> {visible, override}: what was hidden or greyed for the colours, to be given back exactly
var _sv: StrengthView        ## the panel over the 3D view while the colours are on
var _sv_hidden: Array = []   ## the controls the 3D view moved out of the way (the page, the readouts, the shelf ...)
var _sv_camera := {}         ## the camera before the 3D view took it
var _sv_scroll: ScrollContainer
var _sv_scroll_y := 0
var _sv_adding := false
var _sv_grey: StandardMaterial3D
var _sv_glass: StandardMaterial3D   ## the grey of the plates over the arms, about a quarter opaque
const STRENGTH_GLASS_ALPHA := 0.25
## A plate whose underside is within this of the arms' top surface (metres) rests on them, so it is over them.
const STRENGTH_TOUCH_M := 0.0005

## Paints the frame's arms from `spec` ({} puts the normal look back). Answers `{ok, reason}`: a frame this view cannot colour says why.
func set_strength_colours(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		_clear_strength()
		return {"ok": true, "reason": ""}
	var root := _colour_root()
	if root == null or _arm_nodes().is_empty():
		_clear_strength()
		return {"ok": false, "reason": "This aircraft's 3D picture is one single model with no separate arms, so there is nothing to colour. Its arms are still worked out: see the Arms tab and the flat map."}
	_strength_spec = spec
	var res := _paint_strength()
	if bool(res["ok"]):
		if _sv == null:
			_begin_strength_view()
		else:
			_sv.update(spec)
	return res


func strength_colours_on() -> bool:
	return not _strength_spec.is_empty()


func strength_nodes() -> Array:
	return _strength_worn.keys()


func strength_marker() -> MeshInstance3D:
	return _strength_marker


func strength_legend_text() -> String:
	if _sv == null:
		return ""
	return "\n".join(_sv.texts())


func _colour_root() -> Node3D:
	return _doc_root if _doc_root != null else model


func _arm_nodes() -> Array:
	var root := _colour_root()
	var out: Array = []
	if root == null:
		return out
	for pattern in ["frame_arm_*", "frame_extra_*"]:
		for n in root.find_children(pattern, "MeshInstance3D", true, false):
			if (n as MeshInstance3D).mesh != null:
				out.append(n)
	return out


func _paint_strength() -> Dictionary:
	_release_strength()
	var root := _colour_root()
	var nodes := _arm_nodes()
	var used := {}
	var painted := 0
	for a in _strength_spec["arms"]:
		var mid: Vector2 = (a["origin"] as Vector2) + (a["dir"] as Vector2) * float(a["free_mm"]) * 0.5
		var best: MeshInstance3D = null
		var best_d := INF
		for n in nodes:
			var mi := n as MeshInstance3D
			if used.has(mi):
				continue
			var c := PickRegistry._xform_to(mi, root) * mi.mesh.get_aabb().get_center()
			var d := Vector2(c.x, c.z).distance_to(mid * 0.001)
			if d < best_d:
				best_d = d
				best = mi
		if best == null or best_d > maxf(float(a["free_mm"]) * 0.6, 30.0) * 0.001:
			continue
		used[best] = true
		_strength_worn[best] = best.material_override
		best.material_override = StrengthColours3D.material(a, PickRegistry._xform_to(best, root).affine_inverse())
		painted += 1
	if painted == 0:
		_clear_strength()
		return {"ok": false, "reason": "None of this frame's 3D arms line up with the map's arms."}
	_dim_others(root)
	_place_strength_marker(root)
	_place_joint_rings(root)
	_place_spot_rings(root)
	_place_standoff_marks(root)
	return {"ok": true, "reason": ""}


func strength_rings() -> Array:
	return _strength_rings


## Radius of a joint's 3D ring in metres: just outside its bolt pattern (the farthest bolt from the joint's middle, plus the screw's hole radius and 1.5 mm).
static func joint_ring_radius_m(j: Dictionary) -> float:
	var extent := 0.0
	for b in j["bolts"]:
		extent = maxf(extent, (b as Vector2).distance_to(j["at"]))
	return (extent + float(j.get("hole_r_mm", 1.6)) + 1.5) * 0.001


const JOINT_RING_WIDTH_M := 0.0011


## A slim ring round each bolted joint, in the colour the flat map's ring has (`spec.joints`, the stored rows: no second calculation), sized to its bolt
## pattern and drawn over the plates (no depth test), the same way the first-break marker is. Only a thin band is drawn, so what lies inside it (the motor's
## hole, the bolts' own holes) stays visible; there is no white halo, a thin dark edge keeps the colour readable over a light plate.
func _place_joint_rings(root: Node3D) -> void:
	var top := 0.0
	for n in _strength_worn:
		top = maxf(top, (PickRegistry._xform_to(n as Node3D, root) * (n as MeshInstance3D).mesh.get_aabb().end).y)
	for j in _strength_spec.get("joints", []):
		var at: Vector2 = j["at"]
		var r_out := joint_ring_radius_m(j)
		var ring := MeshInstance3D.new()
		ring.name = "strength_joint_%s" % str(j["id"])
		var torus := TorusMesh.new()
		torus.outer_radius = r_out
		torus.inner_radius = maxf(r_out - JOINT_RING_WIDTH_M, r_out * 0.5)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = j["col"]
		mat.no_depth_test = true
		mat.render_priority = 9
		torus.material = mat
		ring.mesh = torus
		ring.set_meta("colour", j["col"])
		var edge := MeshInstance3D.new()
		edge.name = "edge"
		var et := TorusMesh.new()
		et.outer_radius = r_out + 0.0004
		et.inner_radius = maxf(r_out - JOINT_RING_WIDTH_M - 0.0004, r_out * 0.45)
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.albedo_color = Color(0.06, 0.07, 0.09, 0.8)
		emat.no_depth_test = true
		emat.render_priority = 8
		et.material = emat
		edge.mesh = et
		ring.add_child(edge)
		root.add_child(ring)
		ring.position = AirframeDocument.world_m(at, 0.0) + Vector3(0.0, top + 0.001, 0.0)
		_strength_rings.append(ring)


const SPOT_RING_R_M := 0.004

# Frame work item 12: the blocked / close / not-calculable spots of FitSpace marked on the 3D frame, with a list that takes the camera to each.
var _fit_markers: Array = []
var _fit_spots_ui: FitSpotsView
var _fit_spots: Array = []
var _fit_selected := -1
var _fit_rebuilding := false
const FIT_RING_R_M := 0.004
const FIT_FOCUS_DISTANCE_M := 0.18
const FIT_RING_SHARE := 0.015


func fit_spot_markers() -> Array:
	return _fit_markers


func fit_spots_panel() -> FitSpotsView:
	return _fit_spots_ui


## Marks every spot that is not clear on the 3D frame and lists them. Answers `{ok, reason, shown}`.
func show_fit_spots() -> Dictionary:
	var root := _colour_root()
	var rep := FitSpace.report(session, _catalog)
	if root == null or not bool(rep.get("ok", false)):
		clear_fit_spots()
		return {"ok": false, "reason": str(rep.get("reason", "")) if root != null else "There is no 3D picture to mark.", "shown": 0}
	_free_fit_markers()
	_fit_spots = FitSpotsView.spots_of(rep)
	var ring_r := fit_ring_radius()
	for i in _fit_spots.size():
		var it: Dictionary = _fit_spots[i]
		var col := FitSpotsView.colour_of(str(it["state"]))
		var ats: Array = [it["at_mm"]]
		for extra in (it.get("values", {}) as Dictionary).get("more_at", []):
			ats.append(extra)
		for k in ats.size():
			var ring := MeshInstance3D.new()
			ring.name = "fit_spot_%d" % i if k == 0 else "fit_spot_%d_more_%d" % [i, k]
			var torus := TorusMesh.new()
			torus.outer_radius = ring_r
			torus.inner_radius = ring_r * 0.7
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = col
			mat.no_depth_test = true
			mat.render_priority = 9
			torus.material = mat
			ring.mesh = torus
			ring.set_meta("colour", col)
			ring.set_meta("spot", i)
			root.add_child(ring)
			var mz: Array = (it.get("values", {}) as Dictionary).get("more_z", [])
			ring.position = AirframeDocument.world_m(ats[k], float(mz[k - 1]) if k > 0 and k - 1 < mz.size() else float(it.get("z_mm", 0.0)))
			_fit_markers.append(ring)
	if _fit_spots_ui == null or not is_instance_valid(_fit_spots_ui):
		_fit_spots_ui = FitSpotsView.new()
		_fit_spots_ui.spot_picked.connect(focus_fit_spot)
		_fit_spots_ui.closed.connect(clear_fit_spots)
		_fit_spots_ui.back_pressed.connect(back_to_fit_sheet)
		add_child(_fit_spots_ui)
		if not resized.is_connected(_dock_fit_panel):
			resized.connect(_dock_fit_panel)
	_fit_spots_ui.show_report(rep)
	_dock_fit_panel()
	_fit_selected = -1
	if not _fit_rebuilding:
		_fit_whole_frame()
	if not session.changed.is_connected(_on_fit_session_changed):
		session.changed.connect(_on_fit_session_changed)
	return {"ok": true, "reason": "", "shown": _fit_spots.size()}


## The Fit tab's button: the sheet covers the whole window, so it closes and the panel docks at the right with the 3D frame and its rings beside it.
func show_fit_spots_from_sheet() -> Dictionary:
	if FitSpotsView.plant != "keep_sheet" and part_sheet != null and is_instance_valid(part_sheet):
		part_sheet.close()
	return show_fit_spots()


## The panel's own Back: the marks go and the frame sheet opens again on its Fit tab.
func back_to_fit_sheet() -> void:
	clear_fit_spots()
	open_part_sheet("frame", "fit")


## The panel sits in the window's top right corner, its height cut to the window; the 3D frame stays in the rest.
func _dock_fit_panel() -> void:
	if _fit_spots_ui == null or not is_instance_valid(_fit_spots_ui):
		return
	var w := size.x - 2.0 * SV_MARGIN if FitSpotsView.plant == "panel_full_width" else FitSpotsView.WIDTH
	var h := minf(_fit_spots_ui.get_combined_minimum_size().y, size.y - 2.0 * SV_MARGIN)
	_fit_spots_ui.size = Vector2(w, h)
	_fit_spots_ui.position = Vector2(size.x - w - SV_MARGIN, SV_MARGIN)


func _on_fit_session_changed() -> void:
	if _fit_spots_ui != null and not _fit_rebuilding:
		_fit_rebuilding = true
		show_fit_spots()
		_fit_rebuilding = false


## The ring's radius, sized on the frame: 4 mm on a 5" (where it sits beside the parts it names), but a fixed 4 mm ring on a 1.5 m X8 seen from
## 3.5 m was under a pixel. Taken as a share of the frame's diagonal, so the ring is about the same size on screen whatever the build.
func fit_ring_radius() -> float:
	if FitSpotsView.plant == "ring_fixed":
		return FIT_RING_R_M
	var box := fit_frame_bounds()
	return maxf(FIT_RING_R_M, box.size.length() * FIT_RING_SHARE)


## The camera looks at spot `i` and its ring grows.
func focus_fit_spot(i: int) -> void:
	var first: Array = []
	for m in _fit_markers:
		if int(m.get_meta("spot")) == i:
			first.append(m)
	if first.is_empty():
		return
	for m in _fit_markers:
		(m as Node3D).scale = Vector3.ONE * (1.6 if int(m.get_meta("spot")) == i else 1.0)
	_fit_selected = i
	var spot := PickRegistry._xform_to(first[0] as Node3D, _stage) * Vector3.ZERO
	rig.goal_target = spot
	rig.goal_distance = FIT_FOCUS_DISTANCE_M
	if FitSpotsView.plant == "x8_spot_only":
		return
	# The spot alone is not enough where the ring floats away from the frame (a tube frame, a coaxial one): keep the frame in view too.
	var box := fit_frame_bounds()
	if box.size == Vector3.ZERO or fit_view_holds(rig.goal_target, rig.goal_distance, spot, box):
		return
	# Framed on the build's size: the search starts where the frame's own half-diagonal fills the view, not at the 5"-sized 0.18 m, and the aim
	# slides from the spot toward the frame's centre (then a little left of it, away from the panel) until the spot and every corner show.
	var limit := rig.max_distance()
	var start := maxf(FIT_FOCUS_DISTANCE_M, box.size.length() * 0.5)
	var c := box.get_center()
	var aims: Array = [(spot + c) * 0.5, c, c + _fit_screen_right() * box.size.length() * 0.15]
	var best_t: Vector3 = aims[0]
	var best_d := limit
	for t in aims:
		var d := start
		while d < limit and not fit_view_holds(t, d, spot, box):
			d *= 1.08
		if d < best_d and fit_view_holds(t, d, spot, box):
			best_d = d
			best_t = t
	rig.goal_target = best_t
	rig.goal_distance = minf(best_d, limit)


## The default view with the panel open: every frame corner on screen beside the panel (the X8 left one corner under it). Only ever pulls back
## or re-aims when a corner is out; a frame that already shows whole is left as it is.
func _fit_whole_frame() -> void:
	if FitSpotsView.plant == "default_unframed":
		return
	var box := fit_frame_bounds()
	if box.size == Vector3.ZERO:
		return
	var c := box.get_center()
	if fit_view_holds(rig.goal_target, rig.goal_distance, c, box):
		return
	var limit := rig.max_distance()
	var aims: Array = [rig.goal_target, c, c + _fit_screen_right() * box.size.length() * 0.15]
	var best_t: Vector3 = rig.goal_target
	var best_d := limit
	for t in aims:
		var d := maxf(rig.goal_distance, FIT_FOCUS_DISTANCE_M)
		while d < limit and not fit_view_holds(t, d, c, box):
			d *= 1.05
		if d < best_d and fit_view_holds(t, d, c, box):
			best_d = d
			best_t = t
	rig.goal_target = best_t
	rig.goal_distance = minf(best_d, limit)


## The camera's right in the stage's space at the goal angles (the panel docks on that side).
func _fit_screen_right() -> Vector3:
	return rig.right_of(rig.goal_yaw)


## The frame's bounds in the stage's space, without the spot rings.
func fit_frame_bounds() -> AABB:
	var root := _colour_root()
	var box := AABB()
	var first := true
	if root == null:
		return box
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or str(mi.name).begins_with("fit_spot"):
			continue
		var x := PickRegistry._xform_to(mi, _stage)
		var a := mi.mesh.get_aabb()
		for k in 8:
			var p := x * a.get_endpoint(k)
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


## Does a camera aimed at `target` from `dist` (the goal angles) show the spot and every corner of `box`, clear of the panel docked at the right?
func fit_view_holds(target: Vector3, dist: float, spot: Vector3, box: AABB) -> bool:
	var cam := CameraRig.new()
	cam.yaw = rig.goal_yaw
	cam.pitch = rig.goal_pitch
	cam.target = target
	cam.distance = dist
	cam.aspect = rig.aspect
	var right := size.x - 8.0
	if _fit_spots_ui != null and is_instance_valid(_fit_spots_ui):
		right = _fit_spots_ui.position.x - 8.0
	var pts: Array = [spot]
	for k in 8:
		pts.append(box.get_endpoint(k))
	for p in pts:
		var ndc := cam.project(p)
		var px := Vector2((ndc.x + 1.0) * 0.5 * size.x, (1.0 - ndc.y) * 0.5 * size.y)
		if px.x < 8.0 or px.x > right or px.y < 8.0 or px.y > size.y - 8.0:
			return false
	return true


func _free_fit_markers() -> void:
	for m in _fit_markers:
		if is_instance_valid(m):
			if m.get_parent() != null:
				m.get_parent().remove_child(m)
			m.free()
	_fit_markers = []


func clear_fit_spots() -> void:
	if session.changed.is_connected(_on_fit_session_changed):
		session.changed.disconnect(_on_fit_session_changed)
	_free_fit_markers()
	if _fit_spots_ui != null and is_instance_valid(_fit_spots_ui):
		if _fit_spots_ui.get_parent() != null:
			_fit_spots_ui.get_parent().remove_child(_fit_spots_ui)
		_fit_spots_ui.queue_free()   # not free(): this runs from the panel's own button signal
	_fit_spots_ui = null
	_fit_spots = []
	_fit_selected = -1


## A small ring on each weak spot of the body plates (item 7): the stored spot rows' colours (`BodyRings`), over the plates like the joint rings. A sharp corner's
## ring is the violet that is no scale colour, and a little larger.
func _place_spot_rings(root: Node3D) -> void:
	var top := 0.0
	for n in _strength_worn:
		top = maxf(top, (PickRegistry._xform_to(n as Node3D, root) * (n as MeshInstance3D).mesh.get_aabb().end).y)
	for sp in _strength_spec.get("spots", []):
		var r_out := SPOT_RING_R_M * (1.35 if bool(sp["flagged"]) else 1.0)
		var ring := MeshInstance3D.new()
		ring.name = "strength_spot_%s" % str(sp["id"])
		var torus := TorusMesh.new()
		torus.outer_radius = r_out
		torus.inner_radius = r_out - JOINT_RING_WIDTH_M
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = sp["col"]
		mat.no_depth_test = true
		mat.render_priority = 9
		torus.material = mat
		ring.mesh = torus
		ring.set_meta("colour", sp["col"])
		var edge := MeshInstance3D.new()
		edge.name = "edge"
		var et := TorusMesh.new()
		et.outer_radius = r_out + 0.0004
		et.inner_radius = r_out - JOINT_RING_WIDTH_M - 0.0004
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.albedo_color = Color(0.06, 0.07, 0.09, 0.8)
		emat.no_depth_test = true
		emat.render_priority = 8
		et.material = emat
		edge.mesh = et
		ring.add_child(edge)
		root.add_child(ring)
		ring.position = AirframeDocument.world_m(sp["at"], 0.0) + Vector3(0.0, top + 0.0015, 0.0)
		_strength_rings.append(ring)


const STANDOFF_MARK_M := 0.005


## A small square on each standoff (item 8 fix), over the plates like the joint rings, in the colour of its margin from the ONE standoff tie
## record (`StrengthColours3D.of_block`'s "standoffs", the flat map's own colours); grey where no tie loads it.
func _place_standoff_marks(root: Node3D) -> void:
	var top := 0.0
	for n in _strength_worn:
		top = maxf(top, (PickRegistry._xform_to(n as Node3D, root) * (n as MeshInstance3D).mesh.get_aabb().end).y)
	var i := 0
	for so in _strength_spec.get("standoffs", []):
		var mark := MeshInstance3D.new()
		mark.name = "strength_standoff_%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(STANDOFF_MARK_M, 0.0005, STANDOFF_MARK_M)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = so["col"]
		mat.no_depth_test = true
		mat.render_priority = 9
		box.material = mat
		mark.mesh = box
		mark.set_meta("colour", so["col"])
		mark.set_meta("times", so["times"])
		root.add_child(mark)
		mark.position = AirframeDocument.world_m(so["at"], 0.0) + Vector3(0.0, top + 0.0015, 0.0)
		_strength_rings.append(mark)
		i += 1


## The colour a body plate's 3D mesh `nm` wears in `_strength_spec` ({} when it is none of the body plates): matched by the plate's mesh name, or `frame_extra_<index>`.
func _body_plate_of(nm: String) -> Dictionary:
	for bp in _strength_spec.get("plates", []):
		if (str(bp["mesh"]) != "" and str(bp["mesh"]) == nm) or (str(bp["mesh"]) == "" and nm == "frame_extra_%d" % int(bp["index"])):
			return bp
	return {}


func _place_strength_marker(root: Node3D) -> void:
	var first: Dictionary = _strength_spec.get("first", {})
	if first.is_empty():
		return
	var at: Vector2 = Vector2.ZERO
	var free_mm := 80.0
	if str(first.get("which", "arm")) in ["joint", "body", "hardware"]:
		# A joint, a body plate place or a standoff (item 8) breaks first: the marker stands on it (the middle of the joint's bolts, the weak spot or the cut), not on an arm.
		at = first["at"]
	else:
		var a: Dictionary = _strength_spec["arms"][_arm_index_of(int(first["inst"]))]
		at = (a["origin"] as Vector2) + (a["dir"] as Vector2) * float(first["s_mm"])
		free_mm = float(a["free_mm"])
	var top := 0.0
	for n in _strength_worn:
		top = maxf(top, (PickRegistry._xform_to(n as Node3D, root) * (n as MeshInstance3D).mesh.get_aabb().end).y)
	# A white ball on a short stalk, standing on the place: big enough to see from the default camera and part of the model, so it turns with it.
	var r := clampf(free_mm * 0.001 * 0.07, 0.005, 0.014)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	mat.no_depth_test = true
	mat.render_priority = 10
	_strength_marker = MeshInstance3D.new()
	_strength_marker.name = "strength_marker"
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	sphere.material = mat
	_strength_marker.mesh = sphere
	var stalk := MeshInstance3D.new()
	stalk.name = "strength_stalk"
	var cyl := CylinderMesh.new()
	cyl.top_radius = r * 0.18
	cyl.bottom_radius = r * 0.18
	cyl.height = r * 3.0
	cyl.material = mat
	stalk.mesh = cyl
	stalk.position = Vector3(0.0, -r * 1.5, 0.0)
	_strength_marker.add_child(stalk)
	root.add_child(_strength_marker)
	_strength_marker.position = AirframeDocument.world_m(at, 0.0) + Vector3(0.0, top + r * 3.0, 0.0)


## The arm of the spec a click's ray hit (an arm pick shape), by how near the hit stands to each arm's centre line; -1 when none.
func _strength_click(hits: Array) -> void:
	var picked := -1
	for h in hits:
		var addr := String(h["address"])
		# A slot or hole drawn on an arm is part of that arm: a click on it picks the arm.
		if not (addr.begins_with("frame/arm") or addr.begins_with("frame/extra") or addr.begins_with("frame/pocket/arm") or addr.begins_with("frame/hole/arm")):
			if _strength_worn.has((h["entry"] as Dictionary).get("node")):
				pass
			else:
				continue
		var wp: Vector3 = h["position"]
		var at := Vector2(wp.x, wp.z) * 1000.0
		var best := INF
		for a in _strength_spec["arms"]:
			var o: Vector2 = a["origin"]
			var d: Vector2 = a["dir"]
			var t := clampf((at - o).dot(d), 0.0, float(a["free_mm"]) + 40.0)
			var dist := at.distance_to(o + d * t)
			if dist < best:
				best = dist
				picked = int(a["inst"])
		break
	if picked < 0:
		return   # empty space, or something hidden: nothing happens (the earlier pick and the colours stay)
	_strength_picked = picked
	if _sv != null:
		_sv.update(_strength_spec)
		_sv.show_arm(_strength_spec, picked)


var _strength_picked := -1


func strength_picked() -> int:
	return _strength_picked


func _arm_index_of(inst: int) -> int:
	for i in (_strength_spec["arms"] as Array).size():
		if int(_strength_spec["arms"][i]["inst"]) == inst:
			return i
	return 0


## Everything that is not an arm: the frame's own plates and hardware go flat grey (so "not checked" reads as grey, never as the carbon
## look), and the parts that would hide the arms (props, motors, battery, electronics, payload) are hidden. `_release_strength` gives it back.
func _dim_others(_root: Node3D) -> void:
	if _sv_grey == null:
		_sv_grey = StandardMaterial3D.new()
		_sv_grey.albedo_color = StrengthMapCanvas.UNCHECKED_FILL
		_sv_grey.roughness = 0.9
	if _sv_glass == null:
		# The same grey, a quarter opaque: the plates over the arms must not hide the roots, which is where arms break.
		_sv_glass = StandardMaterial3D.new()
		_sv_glass.albedo_color = Color(StrengthMapCanvas.UNCHECKED_FILL, STRENGTH_GLASS_ALPHA)
		_sv_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sv_glass.roughness = 0.9
		_sv_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The top of the arms, in the root the arms are measured in: a plate that starts there or higher is over them.
	var arm_top := -INF
	for w in _strength_worn:
		arm_top = maxf(arm_top, (PickRegistry._xform_to(w as Node3D, _colour_root()) * (w as MeshInstance3D).mesh.get_aabb()).end.y)
	var scope: Array = [model]
	if _payload_node != null:
		scope.append(_payload_node)
	for top in scope:
		if top == null:
			continue
		for mi in (top as Node).find_children("*", "MeshInstance3D", true, false):
			var n := mi as MeshInstance3D
			if _strength_worn.has(n) or n == _strength_marker or n.get_parent() == _strength_marker or String(n.name).begins_with(PickRegistry.PROXY_PREFIX) or not n.visible:
				continue
			_strength_others[n] = {"visible": n.visible, "override": n.material_override}
			var nm := String(n.name)
			if top == model and (nm.begins_with("frame") or nm.begins_with("Pad_")) and n.mesh != null:
				var bottom := (PickRegistry._xform_to(n, _colour_root()) * n.mesh.get_aabb()).position.y
				var over_arms := nm.begins_with("frame") and not nm.begins_with("frame_arm") and not nm.begins_with("frame_extra") and bottom >= arm_top - STRENGTH_TOUCH_M
				# A clamp, joint or pad that grips an arm is see-through too: the root under it is where an arm breaks first.
				var grips := nm.begins_with("frame_joint") or nm.begins_with("frame_hub_standoffs") or nm.begins_with("frame_clamp") or nm.begins_with("Pad_")
				n.material_override = _sv_glass if over_arms or grips else _sv_grey
				# A body plate wears its own margin's colour (item 7), unshaded so it reaches the screen as the legend shows it; over the arms it stays see-through.
				var bp := _body_plate_of(nm)
				if not bp.is_empty():
					var bm := StandardMaterial3D.new()
					bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.albedo_color = Color(bp["col"], 0.55) if over_arms else bp["col"]
					if over_arms:
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					bm.set_meta("body_plate", int(bp["index"]))
					n.material_override = bm
			else:
				n.visible = false


## The page gets out of the way: the open Part sheet and the panels are hidden, the camera looks at all the arms from above at an angle, and
## a small panel (the push, the scales, the legend, the first break, the two ways out) takes the left edge.
func _begin_strength_view() -> void:
	_sv_hidden = []
	var block: StrengthMapBlock = _strength_spec.get("block")
	_sv_scroll = null
	if block != null:
		block.hold_3d = true
		var n: Node = block.get_parent()
		while n != null:
			if n is ScrollContainer:
				_sv_scroll = n
				_sv_scroll_y = (n as ScrollContainer).scroll_vertical
				break
			n = n.get_parent()
	for c in get_children():
		if c is Control and (c as Control).visible and c != _tex:
			_sv_hidden.append(c)
			(c as Control).visible = false
	_sv_adding = true
	_sv = StrengthView.new()
	_sv.back_pressed.connect(func() -> void: end_strength_view(true))
	_sv.normal_pressed.connect(func() -> void: end_strength_view(false))
	_sv.position = Vector2(SV_MARGIN, SV_MARGIN)
	add_child(_sv)
	_sv_adding = false
	_sv.update(_strength_spec)
	_sv_camera = {"target": rig.goal_target, "yaw": rig.goal_yaw, "pitch": rig.goal_pitch, "distance": rig.goal_distance}
	_sv_tone = _tone_env()
	if _sv_tone != null:
		_sv_tone_old = [_sv_tone.tonemap_mode, _sv_tone.tonemap_exposure]
		# The studio's film curve bends every colour; the legend's colours must reach the screen as they are drawn in the legend.
		_sv_tone.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_sv_tone.tonemap_exposure = 1.0
	_frame_strength_view()


var _sv_tone: Environment
var _sv_tone_old: Array = []


func _tone_env() -> Environment:
	for w in _stage.find_children("*", "WorldEnvironment", false, false):
		return (w as WorldEnvironment).environment
	return null


const SV_MARGIN := 16.0
const SV_PITCH := deg_to_rad(52.0)


## The panel's rectangle in this control's pixels (from its offsets and minimum size, so it holds before the first layout).
func strength_panel_rect() -> Rect2:
	if _sv == null:
		return Rect2()
	return Rect2(_sv.position, _sv.get_combined_minimum_size().max(_sv.size))


## The free part of the view: right of the panel, inside the margins.
func strength_free_rect() -> Rect2:
	var p := strength_panel_rect()
	var left := p.end.x + PickerPlace.GAP
	return Rect2(Vector2(left, PickerPlace.TOP), Vector2(size.x - PickerPlace.GAP - PickerPlace.MARGIN - left, size.y - PickerPlace.TOP - PickerPlace.MARGIN))


func _strength_boxes() -> Array:
	var out: Array = []
	for e in picks.entries:
		if not e["proxy"] and (_strength_worn.has(e["node"]) or (_strength_others.has(e["node"]) and ((e["node"] as MeshInstance3D).material_override == _sv_grey or ((e["node"] as MeshInstance3D).material_override != null and (e["node"] as MeshInstance3D).material_override.has_meta("body_plate"))))):
			out.append(e["box"])
	return out


func _frame_strength_view() -> void:
	if _sv == null or size.x <= 0.0:
		return
	rig.framing = false
	rig.goal_yaw = CameraRig.HOME_YAW
	rig.goal_pitch = SV_PITCH
	var boxes := _strength_boxes()
	if boxes.is_empty():
		return
	var g := PickerPlace.room_goal(rig, boxes, size, 0.0, strength_panel_rect().end.x + PickerPlace.GAP, 0.0, true)
	rig.goal_target = g["target"]
	rig.goal_distance = g["distance"]


## The 3D view over: the page comes back (`back`, at the same scroll), or the colours go and the 3D view stays as it is (`not back`).
func end_strength_view(back: bool) -> void:
	if _sv == null:
		return
	var sheet := part_sheet
	var scroll := _sv_scroll
	var y := _sv_scroll_y
	_clear_strength()
	if back:
		if scroll != null and is_instance_valid(scroll):
			scroll.scroll_vertical = y
			scroll.set_deferred("scroll_vertical", y)
	elif sheet != null and is_instance_valid(sheet):
		sheet.close()


## Everything off and the sheet closed (another part chosen, another page, the sim): no way back to the page.
func leave_strength_view() -> void:
	if _sv == null:
		return
	var sheet := part_sheet
	_clear_strength()
	if sheet != null and is_instance_valid(sheet):
		sheet.close()


func _end_strength_view(keep_camera := false) -> void:
	if _sv == null:
		return
	_sv.get_parent().remove_child(_sv)
	_sv.call_deferred("free")   # its own button may be what asked
	if _sv_tone != null and not _sv_tone_old.is_empty():
		_sv_tone.tonemap_mode = _sv_tone_old[0]
		_sv_tone.tonemap_exposure = _sv_tone_old[1]
	_sv_tone = null
	_sv_tone_old = []
	_sv = null
	_strength_picked = -1
	for c in _sv_hidden:
		if is_instance_valid(c):
			(c as Control).visible = true
	_sv_hidden = []
	if not keep_camera and not _sv_camera.is_empty():
		rig.goal_target = _sv_camera["target"]
		rig.goal_yaw = _sv_camera["yaw"]
		rig.goal_pitch = _sv_camera["pitch"]
		rig.goal_distance = _sv_camera["distance"]
	_sv_camera = {}
	_sv_scroll = null


## Gives every painted mesh the override it had before, and removes the marker.
func _release_strength() -> void:
	for n in _strength_worn:
		if is_instance_valid(n):
			(n as MeshInstance3D).material_override = _strength_worn[n]
	_strength_worn = {}
	for n in _strength_others:
		if is_instance_valid(n):
			(n as MeshInstance3D).visible = _strength_others[n]["visible"]
			(n as MeshInstance3D).material_override = _strength_others[n]["override"]
	_strength_others = {}
	if _strength_marker != null and is_instance_valid(_strength_marker):
		if _strength_marker.get_parent() != null:
			_strength_marker.get_parent().remove_child(_strength_marker)
		_strength_marker.free()
	_strength_marker = null
	for ring in _strength_rings:
		if is_instance_valid(ring):
			if (ring as Node).get_parent() != null:
				(ring as Node).get_parent().remove_child(ring)
			(ring as Node).free()
	_strength_rings = []


## The normal look: overrides back, marker and legend gone, the spec forgotten.
func _clear_strength(keep_camera := false) -> void:
	_release_strength()
	var block: StrengthMapBlock = _strength_spec.get("block")
	if block != null:
		block.hold_3d = false
	var off: Callable = _strength_spec.get("off", Callable())
	_strength_spec = {}
	_end_strength_view(keep_camera)
	if off.is_valid():
		off.call()


## After the meshes were drawn again (an edit, an undo, a frame swap): the same colours on the new meshes.
func _reapply_strength() -> void:
	if not _strength_spec.is_empty():
		_paint_strength()


## A plate or arm the builder ADDED has no mesh in the GLB (its `mesh` is ""), so it is drawn here from the document, the
## same way an edited plate is (FrameGen: split, clip, extrude, same material), as its own node named `frame_extra_<n>`
## under the model's root. Redrawn whole each time: there are few, and an undo must take them away.
func _draw_added_plates(doc: AirframeDocument) -> void:
	for old in _added_nodes:
		if is_instance_valid(old):
			if (old as Node).get_parent() != null:
				(old as Node).get_parent().remove_child(old)
			(old as Node).free()
	_added_nodes.clear()
	if face_material == null:
		face_material = FrameLook.face_material()
	if edge_material == null:
		edge_material = FrameLook.edge_material()
	for i in doc.plates.size():
		var plate: Dictionary = doc.plates[i]
		if FrameTools.plate_mesh(plate) != "":
			continue
		var mi := MeshInstance3D.new()
		mi.name = "frame_extra_%d" % i
		_doc_root.add_child(mi)
		mi.mesh = _plate_gen_mesh(mi, plate)
		_added_nodes.append(mi)


func _draw_plate(node: MeshInstance3D, plate: Dictionary, edited: bool) -> void:
	var plate_owner := String(plate.get("owner", ""))
	var parent := node.get_parent()
	for made in _made_proxies.get(plate_owner, []):
		if is_instance_valid(made):
			(made as Node).get_parent().remove_child(made)
			(made as Node).free()
	_made_proxies[plate_owner] = []
	var glb: Array = _glb_proxies.get(plate_owner, [])
	var mesh_name := String(node.name)
	_plate_edited[mesh_name] = edited
	if not edited:
		node.mesh = _gen_meshes.get(mesh_name, _glb_meshes[mesh_name])
		for proxy in glb:
			if (proxy as Node).get_parent() == null:
				parent.add_child(proxy)
		return
	for proxy in glb:
		if (proxy as Node).get_parent() != null:
			(proxy as Node).get_parent().remove_child(proxy)
	node.mesh = _plate_gen_mesh(node, plate)
	var to_parent := PickRegistry._xform_to(parent, _doc_root).affine_inverse()
	var names := FrameTools.hole_names(plate)
	var holes := AirframeDocument.plate_holes(plate)
	var made: Array = []
	for k in holes.size():
		var n := String(names[k])
		if not n.begins_with(PickRegistry.PROXY_PREFIX):
			continue
		var mi := MeshInstance3D.new()
		mi.name = n
		mi.mesh = FrameView.cut_proxy_mesh(holes[k], plate, to_parent)
		mi.visible = false
		parent.add_child(mi)
		made.append(mi)
	_made_proxies[plate_owner] = made


## Test seam for the frame-fix-18d plant: "keep_doubled" skips the fix below.
static var size_plant := ""


## A `size` set before the DesignSpace is in the tree (every caller that sizes it to a window first) is stored, under
## the full-rect anchors, as right/bottom offsets against a zero parent rect; once parented they ADD to the parent's
## size, so a 1280 window got a 2560 px DesignSpace and its first sheet laid out at 2460 (frame item 18d). Turn those
## offsets back into the size that was asked for, clamped to the parent so it can never be wider than its window.
func _keep_pre_tree_size() -> void:
	if size_plant == "keep_doubled" or anchor_right != 1.0 or anchor_bottom != 1.0:
		return
	if offset_left != 0.0 or offset_top != 0.0 or (offset_right <= 0.0 and offset_bottom <= 0.0):
		return
	var parent := get_parent_area_size()
	offset_right = minf(offset_right, parent.x) - parent.x if offset_right > 0.0 else offset_right
	offset_bottom = minf(offset_bottom, parent.y) - parent.y if offset_bottom > 0.0 else offset_bottom


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_keep_pre_tree_size()
	if what == NOTIFICATION_EXIT_TREE:
		_clear_strength()
	if what == NOTIFICATION_PREDELETE:
		for plate_owner in _glb_proxies:
			for proxy in _glb_proxies[plate_owner]:
				if is_instance_valid(proxy) and (proxy as Node).get_parent() == null:
					(proxy as Node).free()

# ---------------------------------------------------------------------------
# Swapping from the side panel (Section 3): a click on a part opens its category in the shelf
# ---------------------------------------------------------------------------

## Opens the shelf on a pick slot ("battery", "motor", "stack", ...): the Parts panel opens if it
## was closed, only that slot's categories are expanded, the fitted part is marked and scrolled to.
## A click on a card then swaps it in (`click_card`); a hover previews it (`hover_card`).
func open_slot(slot: String) -> void:
	if not PartSwap.SLOTS.has(slot):
		close_slot()
		return
	swap_slot = slot
	if shelf != null:
		shelf.focus_slot(PartSwap.SLOTS[slot], _fitted_now(), _shelf_groups())
		_update_room()


## No part is selected: the shelf stops swapping (what it had open stays open).
func close_slot() -> void:
	swap_slot = ""
	clear_preview()
	if shelf != null:
		shelf.clear_focus(_shelf_groups())


## The selected slot's fitted part per category ({} for no slot).
func _fitted_now() -> Dictionary:
	var out := {}
	if swap_slot == "":
		return out
	for cat in PartSwap.SLOTS[swap_slot]:
		out[String(cat)] = String(session.selection.get(cat, ""))
	return out


## A card in the shelf was clicked: swap it in place when a part is selected (the same session
## swap as ever, so undo and redo work); {} when no part is selected or the card is another slot's.
func click_card(category: String, part_id: String) -> Dictionary:
	if category == "battery":
		_clicked_battery = part_id
		refresh_charge_chip()
	if swap_slot == "" or not (PartSwap.SLOTS[swap_slot] as Array).has(category):
		# Nothing (or another slot) is selected: the tile opens ITS slot, then does what a tile does there.
		var slot := PartSwap.slot_of_category(category)
		if slot == "" or drag_kind != "":
			return {}
		select(PartSwap.anchor_of_slot(slot))
		if swap_slot != slot:
			open_slot(slot)
	return choose(category, part_id)


## The pointer is over a card: preview its readout deltas (nothing for a misfit or another slot).
func hover_card(category: String, part_id: String) -> Dictionary:
	if swap_slot == "" or not (PartSwap.SLOTS[swap_slot] as Array).has(category) or drag_kind != "":
		return {}
	return preview(category, part_id)


## The drone on screen now: the union of every drawn mesh's box, its 8 corners projected (px).
func drone_screen_rect() -> Rect2:
	return PickerPlace.screen_rect(rig, _mesh_aabbs(), size)


func _mesh_aabbs() -> Array:
	return mesh_boxes().map(func(e): return e["box"])


var _room_before := {}         ## the camera goal before the shelf made room; {} when it made none
var _room_goal := {}           ## the goal it set, to tell whether the user has moved since


## Makes room for the open shelf (on the left): backs the camera off and slides the drone into the
## space left free, when it does not already fit; with the shelf shut, gives the room back. Not
## while zoomed in or framing a part.
func _update_room() -> void:
	if rig.is_zoomed_in() or size.x <= 0.0:
		return
	if not shelf_open():
		_give_back_room()
		return
	var view := PickerPlace.settled(rig)
	var r := PickerPlace.screen_rect(view, _mesh_aabbs(), size)
	var left := _left_edge()
	if r.position.x >= left and r.end.x <= size.x - PickerPlace.COLUMN_W:
		return
	if _room_before.is_empty():
		_room_before = {"target": rig.goal_target, "distance": rig.goal_distance}
	var g := PickerPlace.room_goal(rig, _mesh_aabbs(), size, 0.0, left)
	rig.goal_target = g["target"]
	rig.goal_distance = g["distance"]
	_room_goal = g


func shelf_open() -> bool:
	return shelf != null and shelf.visible and shelf.open


## Where the free space beside the drone starts on the left: past the open shelf, else the margin.
func _left_edge() -> float:
	if shelf_open():
		return shelf.offset_left + PartsShelf.WIDTH + PickerPlace.GAP
	return PickerPlace.MARGIN


## The shelf closed: the camera goes back, unless the user moved it since it made room.
func _give_back_room() -> void:
	if _room_before.is_empty():
		return
	if rig.goal_target.is_equal_approx(_room_goal["target"]) and is_equal_approx(rig.goal_distance, _room_goal["distance"]):
		rig.goal_target = _room_before["target"]
		rig.goal_distance = _room_before["distance"]
	_room_before = {}
	_room_goal = {}



# ---------------------------------------------------------------------------
# The shelf, the drag and the drop (Section 5)
# ---------------------------------------------------------------------------

const GHOST_INK := Color(0.96, 0.96, 0.96, 0.32)
const DROP_LABEL_OFFSET := Vector2(18, 16)


func _build_shelf() -> void:
	shelf = PartsShelf.new()
	shelf.offset_left = 32
	shelf.offset_top = 64
	shelf.offset_right = 32 + PartsShelf.WIDTH
	shelf.judge = _shelf_judge
	shelf.drag_started.connect(begin_shelf_drag)
	shelf.toggled.connect(func(_open: bool): _update_room())
	shelf.card_hovered.connect(hover_card)
	shelf.card_clicked.connect(click_card)
	shelf.card_unhovered.connect(func(): if drag_kind == "": clear_preview())
	shelf.pack_designer_requested.connect(open_pack_designer)
	shelf.motor_designer_requested.connect(open_motor_designer)
	shelf.prop_designer_requested.connect(open_prop_designer)
	shelf.custom_part_requested.connect(open_custom_part_form)
	shelf.card_menu_requested.connect(open_card_menu)
	shelf.frame_chosen.connect(choose_frame)
	add_child(shelf)

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = GHOST_INK
	_ghost_mat.no_depth_test = true
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_ghost_mat.render_priority = 2

	drop_label = Label.new()
	drop_label.name = "DropHint"
	drop_label.visible = false
	drop_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	drop_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	drop_label.add_theme_constant_override("shadow_offset_x", 1)
	drop_label.add_theme_constant_override("shadow_offset_y", 1)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.04, 0.04, 0.045, 0.88)
	pill.set_corner_radius_all(4)
	pill.content_margin_left = 7
	pill.content_margin_right = 7
	pill.content_margin_top = 3
	pill.content_margin_bottom = 3
	drop_label.add_theme_stylebox_override("normal", pill)
	add_child(drop_label)


## The drone the part designers bench against: this selection, built. With a required part taken
## off (it does not build) the class's own parts stand in for the missing ones, as a drop is judged,
## so a designer never opens on another class's aircraft.
func bench_build() -> Build:
	return PartSnap.judging_session(session, _catalog).build(_catalog)


## The shelf's verdicts for one category: part id -> {ok, reason}, judged as a drop would be (an
## empty required slot filled with the class default for judging, PartSnap.judging_session).
func _shelf_judge(category: String) -> Dictionary:
	var out := {}
	var js := PartSnap.judging_session(session, _catalog)
	# Rank: how far the part's mass is from the class's own part (log ratio), so the parts made for
	# a drone this size come first and a 1S whoop pack, which mounts on the 5" pad, sinks.
	var ref := float(_catalog.get_part(String(DroneClass.parts_for(session.drone_class).get(category, ""))).get("mass_g", 0.0))
	for opt in PartSwap.options(js, _catalog, category, _shelf_verdicts):
		var m := float(_catalog.get_part(String(opt["id"])).get("mass_g", 0.0))
		var rank := absf(log(m / ref)) if m > 0.0 and ref > 0.0 else INF
		var ok: bool = opt["ok"]
		var reason: String = opt["reason"]
		# Mounts, but made for another class: held back with the class reason (a click still swaps).
		if ok and opt["id"] != "":
			var fit := ClassFit.verdict(session.drone_class, category, String(opt["id"]), _catalog)
			if not fit["fits"]:
				ok = false
				reason = String(fit["reason"])
		out[String(opt["id"])] = {"ok": ok, "reason": reason, "rank": rank}
	return out


## The Part sheet, while it is open (null otherwise): one part's tabs over the Design Space.
var part_sheet: PartSheet


## Opens `category`'s sheet (on `tab`, else its first tab). A second call replaces the open sheet.
## False for a category without a sheet or a tab it does not have.
func open_part_sheet(category: String, tab := "") -> bool:
	var tabs := PartSheetTabs.for_category(category)
	if tabs.is_empty():
		return false
	if tab == "":
		tab = String(tabs[0]["id"])
	if part_sheet != null and is_instance_valid(part_sheet):
		part_sheet.queue_free()
	var sheet := PartSheet.new(self, category)
	part_sheet = sheet
	sheet.closed.connect(func():
		draw_pending_frame()
		if part_sheet == sheet:
			part_sheet = null
		sheet.queue_free())
	add_child(sheet)
	if not sheet.show_tab(tab):
		sheet.queue_free()
		part_sheet = null
		return false
	if sheet.is_inside_tree():
		sheet.grab_focus()
	return true


## The goals form over the Design Space (frame work item 16), while it is open: shown when a new drone starts, skippable.
var goals_form: GoalsForm


func open_goals_form() -> GoalsForm:
	if goals_form != null and is_instance_valid(goals_form):
		goals_form.queue_free()
	var form := GoalsForm.new(session.frame_targets())
	goals_form = form
	form.theme = LothalTheme.get_theme()
	var done := func() -> void:
		if goals_form == form:
			goals_form = null
		form.queue_free()
	form.saved.connect(func(record: Dictionary) -> void:
		session.set_frame_targets(record)
		done.call())
	form.skipped.connect(done)
	add_child(form)
	return form


## The Flights drawer, while it is open (null otherwise): Studio over the Design Space.
var flights_sheet: FlightsSheet


## Opens the Flights drawer (Studio). `library` is a test seam; null reads the builder's real flights.
## A second call replaces the open one, so the list is always as the last flight left it.
func open_flights(library: FlightLogLibrary = null) -> FlightsSheet:
	if flights_sheet != null and is_instance_valid(flights_sheet):
		flights_sheet.queue_free()
	var sheet := FlightsSheet.new(library)
	flights_sheet = sheet
	sheet.closed.connect(func():
		if flights_sheet == sheet:
			flights_sheet = null
		sheet.queue_free())
	add_child(sheet)
	if sheet.is_inside_tree():
		sheet.grab_focus()
	flights_opened.emit()
	return sheet


## The form that enters a part the catalog does not stock (ESC, flight controller, camera, VTX, receiver,
## antenna), while it is open. The forms are the old Lab dialogs, unchanged; what they save lands in the
## custom stores the catalog merges, so the new part is on the shelf the moment the form saves.
var custom_form: AcceptDialog


## Opens the form for `category`; false for a category that has none. The saved part appears on the shelf.
func open_custom_part_form(category: String) -> bool:
	if custom_form != null and is_instance_valid(custom_form):
		custom_form.queue_free()
		custom_form = null
	var form: AcceptDialog
	match category:
		"esc":
			var e := CustomEscDialog.new()
			e.esc_saved.connect(func(_id: String): _custom_saved())
			form = e
		"flight_controller":
			var f := CustomFcDialog.new()
			f.fc_saved.connect(func(_id: String): _custom_saved())
			form = f
		"guard":
			# Validated against the prop on THIS drone's bench, by PropGuard's own clearance check.
			var g := CustomGuardDialog.new(bench_build())
			g.guard_saved.connect(func(_id: String): _custom_saved())
			form = g
		"capacitor", "mount", "strap", "connector":
			# Batch 5: the harness-side parts. These forms write to this Design Space's own parts file.
			var h: CustomFormBase
			match category:
				"capacitor": h = CustomCapacitorDialog.new()
				"mount": h = CustomMountDialog.new()
				"strap": h = CustomStrapDialog.new()
				_: h = CustomConnectorDialog.new()
			h.path = custom_parts_path
			h.part_saved.connect(func(_id: String): _custom_saved())
			form = h
		"camera", "vtx", "receiver", "antenna", "buzzer", "gps":
			var c := CustomComponentDialog.new(category)
			c.component_saved.connect(func(_id: String): _custom_saved())
			form = c
		_:
			return false
	custom_form = form
	add_child(form)
	if form.is_inside_tree() and DisplayServer.get_name() != "headless":
		form.popup_centered()
	return true


func _custom_saved() -> void:
	refresh_catalog()
	if custom_form != null and is_instance_valid(custom_form):
		custom_form.queue_free()
		custom_form = null


## The pack designer pop-up, while it is open (null otherwise). Opened by the shelf's "+" tile.
var pack_designer: PackDesigner
## Where saved packs live; the pop-up writes here and the shelf reloads from here.
var custom_parts_path: String = CustomParts.SAVE_PATH
var pack_charge_path: String = PackCharge.SAVE_PATH


## Opens the pack designer over the Design Space: a new default pack, with this drone as the "this
## drone" load. A second call while it is open does nothing.
func open_pack_designer() -> void:
	if pack_designer != null:
		return
	cancel_drag()
	var store := DesignedPacks.load_from(custom_parts_path)
	var charge := PackCharge.load_from(pack_charge_path)
	var designer := PackDesigner.new(_catalog, CellLibrary.load_default(), store, charge, bench_build())
	designer.store_path = custom_parts_path
	designer.charge_path = pack_charge_path
	designer.saved.connect(func(_id: String): refresh_catalog())
	designer.closed.connect(func():
		pack_designer = null
		refresh_charge_chip())
	pack_designer = designer
	add_child(designer)
	designer.open_new()
	if designer.is_inside_tree():
		designer.grab_focus()


## The motor designer pop-up, while it is open (null otherwise). Opened by the motor shelf's
## "Design your own" tile.
var motor_designer: MotorDesigner


## Opens the motor designer over the Design Space on its default motor. A second call while it is
## open does nothing.
func open_motor_designer(saved_id: String = "") -> void:
	if motor_designer != null:
		return
	cancel_drag()
	# The store reads against the shipped catalog (its default), never _catalog: that one already
	# holds these very motors, and every record would be refused as colliding with itself.
	var designer := MotorDesigner.new(MotorConfigs.load_default(), _catalog,
		CustomMotors.load_from(custom_parts_path))
	designer.store_path = custom_parts_path
	# The bench runs on this drone's frame, prop and pack (the reference build's when there is none).
	var drone := bench_build()
	designer.set_bench_build(drone)
	if saved_id == "" and drone != null:
		designer.start_like(drone.motor)
	designer.saved.connect(func(_id: String): refresh_catalog())
	designer.closed.connect(func(): motor_designer = null)
	designer.design_pack_requested.connect(_design_pack_for_motor)
	motor_designer = designer
	add_child(designer)
	if saved_id != "":
		designer.open_motor(saved_id)
	if designer.is_inside_tree():
		designer.grab_focus()


## The prop designer pop-up, while it is open (null otherwise). Opened by the prop shelf's "+" tile.
var prop_designer: PropDesigner


## Opens the prop designer over the Design Space, starting from this drone's prop. A second call
## while it is open does nothing.
func open_prop_designer(saved_id: String = "", blade_path: String = "") -> void:
	if prop_designer != null:
		return
	cancel_drag()
	var designer := PropDesigner.new(_catalog, FrameMaterials.load_default(), bench_build(), session.drone_class)
	designer.store_path = custom_parts_path
	# A saved prop may be on this drone: the catalog is re-read, and session.build resolves from it.
	designer.saved.connect(func(_id: String):
		refresh_catalog()
		designer.set_catalog(_catalog))
	designer.fitted.connect(func(_id: String): _after_change())
	designer.set_session(session)
	designer.closed.connect(func(): prop_designer = null)
	prop_designer = designer
	add_child(designer)
	if saved_id != "":
		designer.open_prop(saved_id)
	elif blade_path != "":
		designer.open_blade_file(blade_path)
	var draft_problem := CustomPropellers.migration_problem(draft_migration)
	if draft_problem != "":
		designer.show_warning(draft_problem)
	if designer.is_inside_tree():
		designer.grab_focus()


## Where old drafts are read from, and what the last migration reported.
var blade_drafts_dir: String = BladeLibrary.DIRECTORY
var draft_migration: Dictionary = {}


## Brings old `user://blades` drafts onto the prop shelf. Called by the shell each time it opens the
## Design Space (a draft already brought over is remembered), not by _ready, so a test's Design Space
## never reads a drafts folder it did not ask for. Anything that failed shows on the designer's bar.
func migrate_old_drafts() -> void:
	draft_migration = CustomPropellers.migrate_drafts(custom_parts_path, blade_drafts_dir, FrameMaterials.load_default())
	if not (draft_migration["added"] as Array).is_empty():
		refresh_catalog()


## "Design a pack…" in the motor designer: the pack designer opens over it, and the pack it saves
## comes back selected on the motor bench (the designer gets the fresh catalog with it).
func _design_pack_for_motor() -> void:
	if motor_designer == null:
		return
	open_pack_designer()
	if pack_designer == null:
		return
	pack_designer.saved.connect(func(id: String):
		if motor_designer != null:
			motor_designer.select_pack(id, _catalog))


## The context menu of a saved motor's card (right-click): "Edit in designer" and "Delete". Delete
## asks twice, in the menu itself: the first press relabels it, the second deletes.
var card_menu: PopupMenu
var _card_menu_id := ""
var _card_menu_category := "motor"

func open_card_menu(category: String, part_id: String) -> void:
	if (category != "motor" and category != "propeller") or not PartsCatalog.is_custom(part_id):
		return
	_card_menu_category = category
	if card_menu == null:
		card_menu = PopupMenu.new()
		card_menu.name = "CardMenu"
		card_menu.hide_on_item_selection = false
		card_menu.id_pressed.connect(_on_card_menu)
		add_child(card_menu)
	_card_menu_id = part_id
	card_menu.clear()
	card_menu.add_item("Edit in designer", 0)
	card_menu.add_item("Delete", 1)
	if card_menu.is_inside_tree():
		card_menu.popup(Rect2i(Vector2i(get_global_mouse_position()) + get_window().position, Vector2i.ZERO))


func _on_card_menu(item: int) -> void:
	var id := _card_menu_id
	var is_prop := _card_menu_category == "propeller"
	if item == 0:
		card_menu.hide()
		if is_prop:
			open_prop_designer(id)
		else:
			open_motor_designer(id)
	elif delete_saved_prop(id) if is_prop else delete_saved_motor(id):
		card_menu.hide()
	elif is_prop and prop_delete_problem != "":
		card_menu.set_item_text(1, prop_delete_problem)
	else:
		card_menu.set_item_text(1, "Press again to delete")


## Deletes a saved motor, arm-then-confirm like the pack designer: false on the first call for an
## id, true when the second call deleted it. A motor fitted on this drone goes back to the class's
## own motor first, so the drone never names a part that is gone.
var _pending_motor_delete := ""

func delete_saved_motor(part_id: String) -> bool:
	if not PartsCatalog.is_custom(part_id):
		return false
	if _pending_motor_delete != part_id:
		_pending_motor_delete = part_id
		return false
	_pending_motor_delete = ""
	if not Ops.run("delete_motor", OpCtx.for_session(session, _catalog, custom_parts_path), {"part_id": part_id})["ok"]:
		return false
	if String(session.selection.get("motor", "")) == part_id:
		session.set_part("motor", String(DroneClass.parts_for(session.drone_class).get("motor", "")))
	refresh_catalog()
	return true


## Deletes a saved prop, arm-then-confirm. Refused, with prop_delete_problem set, when a saved motor
## names it as its thrust-test prop or the file cannot be written. A prop fitted on this drone goes
## back to the class's own first.
var _pending_prop_delete := ""
var prop_delete_problem := ""

func delete_saved_prop(p_part_id: String) -> bool:
	prop_delete_problem = ""
	if not PartsCatalog.is_custom(p_part_id):
		return false
	if _pending_prop_delete != p_part_id:
		_pending_prop_delete = p_part_id
		return false
	_pending_prop_delete = ""
	var done := Ops.run("delete_prop", OpCtx.for_session(session, _catalog, custom_parts_path), {"part_id": p_part_id})
	if not done["ok"]:
		prop_delete_problem = "A saved motor was tested with this prop" if done.get("blocked", false) else "Could not write your parts file"
		return false
	if String(session.selection.get("propeller", "")) == p_part_id:
		session.set_part("propeller", String(DroneClass.parts_for(session.drone_class).get("propeller", "")))
	refresh_catalog()
	return true


## A pack was saved: read the catalog again with the builder's custom parts, so the new pack is on
## the shelf, and re-fill everything that reads it.
func refresh_catalog() -> void:
	_catalog = PartsCatalog.load_with_custom(custom_parts_path)
	_ranges_cache = {}
	_shelf_verdicts = {}
	_after_change()


func refresh_shelf() -> void:
	if shelf != null:
		shelf.fitted = _fitted_now()
		shelf.value_ranges = _value_ranges()
		shelf.fill(_shelf_groups())


var _ranges_cache := {}


## Each category's range of the value its icons show, over the whole catalogue (PartColour).
func _value_ranges() -> Dictionary:
	if _ranges_cache.is_empty():
		for cat in PartSnap.SHELF_CATEGORIES:
			_ranges_cache[cat] = PartColour.range_of(_catalog.list_category(cat), cat)
	return _ranges_cache


## The shelf's groups (PartSnap.shelf: catalog parts that are not fitted). While a part is selected,
## its categories also list the fitted part, so a swap can be seen against it and put back.
func _shelf_groups() -> Array:
	var groups := session.shelf(_catalog)
	groups.push_front(_frame_group())
	var fitted := _fitted_now()
	for g in groups:
		var cat := String(g["category"])
		var id := String(fitted.get(cat, ""))
		if id == "":
			continue
		var part := _catalog.get_part(id)
		if part.is_empty():
			continue
		(g["parts"] as Array).append({"id": id, "name": String(part.get("name", id)),
			"numbers": PartSwap.deciding_numbers(part, cat),
			"caption": PartCaption.for_card(part, cat, String(part.get("name", id))), "part": part})
	return groups


## The shelf's Frame group: the fitted frame (marked), then the frames FrameSwap offers for this class, or its
## why_not line when there are none. Nothing unofferable is ever a card.
func _frame_group() -> Dictionary:
	var parts: Array = []
	var fitted_id := String(session.selection.get("frame", ""))
	var cur := _catalog.get_part(fitted_id)
	if not cur.is_empty():
		parts.append(_frame_card(cur, fitted_id, true))
	for o in FrameSwap.offerings(session, _catalog):
		parts.append(_frame_card(_catalog.get_part(String(o["id"])), String(o["id"]), false))
	return {"category": "frame", "name": "Frame", "parts": parts, "note": FrameSwap.why_not(session, _catalog)}


func _frame_card(part: Dictionary, id: String, is_fitted: bool) -> Dictionary:
	return {"id": id, "name": String(part.get("name", id)), "numbers": PartSwap.deciding_numbers(part, "frame"),
		"caption": PartCaption.for_card(part, "frame", String(part.get("name", id))), "part": part, "fitted": is_fitted}


var frame_confirm: ConfirmationDialog
var _pending_frame := ""


## A frame card was chosen. A frame not on offer is refused (nothing changes). With edits on the fitted frame
## a confirm dialog asks first (Cancel changes nothing); otherwise it swaps at once. {} while asking.
func choose_frame(frame_id: String) -> Dictionary:
	if _catalog.get_part(frame_id).is_empty():
		return FrameTools.refuse("%s is not in the catalog." % frame_id)
	if not FrameSwap.drops_edits(session, _catalog):
		return _swap_frame_now(frame_id)
	_pending_frame = frame_id
	if frame_confirm == null or not is_instance_valid(frame_confirm):
		frame_confirm = ConfirmationDialog.new()
		frame_confirm.name = "FrameSwapConfirm"
		frame_confirm.ok_button_text = "Swap frame"
		frame_confirm.cancel_button_text = "Cancel"
		frame_confirm.confirmed.connect(func(): _swap_frame_now(_pending_frame))
		frame_confirm.canceled.connect(func(): _pending_frame = "")
		add_child(frame_confirm)
	var name_now := String(_catalog.get_part(String(session.selection.get("frame", ""))).get("name", "the frame"))
	frame_confirm.dialog_text = "Swapping the frame drops your edits to %s. Undo brings them back." % name_now
	if frame_confirm.is_inside_tree():
		frame_confirm.popup_centered()
	return {}


func _swap_frame_now(frame_id: String) -> Dictionary:
	var v := _edit_result(Ops.run("swap_frame", op_ctx(), {"frame_id": frame_id}))
	_pending_frame = ""
	if v["ok"]:
		_after_change()
	return v


## A part picked up off the shelf; the drag follows the pointer until it is released.
func begin_shelf_drag(part_id: String) -> void:
	cancel_drag()
	_drop_refusal()
	drag_kind = "shelf"
	drag_part = part_id
	clear_preview()


## A mounted part (its address) carried off the drone; released out of reach, it is removed.
func begin_off_drag(address: String) -> void:
	cancel_drag()
	_drop_refusal()
	if PartSnap.category_at(address) == "":
		return
	drag_kind = "off"
	drag_address = address


## The drop point under `screen_pos` (px), in the class GLB's root frame (PartSnap's space): where
## the ray first meets the drone, or else its closest approach to the drone's middle, so a release
## between the arms still counts and one well off the drone does not.
func drop_point(screen_pos: Vector2) -> Vector3:
	var ray := rig.ray(_ndc_of(screen_pos))
	var hits := picks.hits(ray["origin"], ray["dir"])
	var xf := doc_xf()
	if not hits.is_empty():
		return xf.affine_inverse() * (hits[0]["position"] as Vector3)
	var b: AABB = _mount_map.get("bounds", AABB())
	var c := xf * b.get_center()
	var o: Vector3 = ray["origin"]
	var d: Vector3 = (ray["dir"] as Vector3).normalized()
	var t := maxf((c - o).dot(d), 0.0)
	return xf.affine_inverse() * (o + d * t)


## The pointer moved while dragging: the drop it would make, shown (ghost and lit mount for a snap,
## the reason beside the cursor for a refusal, nothing out of reach). Returns the verdict.
func drag_over(screen_pos: Vector2) -> Dictionary:
	_clear_ghosts()
	drop_label.visible = false
	if drag_kind == "":
		drag_verdict = {}
		return {}
	var point := drop_point(screen_pos)
	if drag_kind == "off":
		var away := not PartSnap.in_reach(_mount_map, point)
		drag_verdict = {"kind": "remove" if away else "nothing", "mount": drag_address}
		_show_drop_label("Remove %s" % PickRegistry.display_name(drag_address) if away
			else "Drag off the drone to remove", INK, screen_pos)
		return drag_verdict
	drag_verdict = PartSnap.resolve(session, _catalog, drag_part, point, _mount_map)
	match String(drag_verdict["kind"]):
		"snap":
			_show_ghosts(drag_verdict)
			var to := PickRegistry.display_name(String(drag_verdict["mount"]))
			if (drag_verdict["mounts"] as Array).size() > 1:
				to = PickRegistry.PART_NAMES.get(String(drag_verdict["mount"]).split("/")[1], to) + " (all four)"
			_show_drop_label("On %s" % to, INK, screen_pos)
		"refused":
			_show_drop_label(String(drag_verdict["reason"]), WARN_INK, screen_pos)
	return drag_verdict


## Released: a snap attaches through the session (one undo step; the old part goes back on the
## shelf), a carried part released off the drone is removed, anything else changes nothing.
func end_drag(screen_pos: Vector2) -> Dictionary:
	var v := drag_over(screen_pos)
	var kind := drag_kind
	var part := drag_part
	var address := drag_address
	cancel_drag()
	_drag = ""
	# Pressed and released on the same card: a click, which swaps it in. Also with nothing selected (item 8e): this release is
	# marked handled in `_input`, so the card's own `pressed` never fires, and a single click used to do nothing; `click_card`
	# then selects the card's slot first, the documented tile behaviour (PartsShelf._add_row).
	if kind == "shelf" and pointer_on_card(part, screen_pos):
		return click_card(String(shelf.row_of(part)["category"]), part)
	if kind == "shelf" and String(v.get("kind", "")) == "snap":
		var done := PartSnap.resolve(session, _catalog, part, drop_point(screen_pos), _mount_map)
		done["replaced"] = ""
		var snap_category := String(done["category"])
		if String(done["kind"]) == "snap" and String(session.selection.get(snap_category, "")) != part:   # dropping the part already fitted is a snap that changes nothing
			done["replaced"] = String(session.selection.get(snap_category, ""))
			Ops.run("swap_part", op_ctx(), {"category": snap_category, "part_id": part})   # one undo step, the same path as a click
		_sync()
		return done
	if kind == "off" and String(v.get("kind", "")) == "remove":
		return _remove(address)
	if kind == "shelf" and String(v.get("kind", "")) == "refused":
		# A refused drop stays on the drone as a blocking pin on the mount it was refused at,
		# until the next change or drag.
		_refusal = WarningPins.of_refusal(v, _refusal_mount(String(v["category"]), drop_point(screen_pos)))
		refresh()
	return v


## Whether `screen_pos` (px, this control's own) is over the shelf card of `part_id`.
func pointer_on_card(part_id: String, screen_pos: Vector2) -> bool:
	var row := shelf.row_of(part_id)
	if row.is_empty():
		return false
	var b := row["button"] as Button
	return Rect2(_local_px(b.get_global_rect().position), b.size).has_point(screen_pos)


## The category's mount nearest the drop point (PartSnap's space); "" when it has none.
func _refusal_mount(category: String, point: Vector3) -> String:
	var best := ""
	var best_d := INF
	var mounts: Dictionary = _mount_map.get("mounts", {})
	for address in PartSnap.mounts_for(_mount_map, category):
		var d := point.distance_to(mounts[address]["centre"])
		if d < best_d:
			best_d = d
			best = address
	return best


func _drop_refusal() -> void:
	if not _refusal.is_empty():
		_refusal = {}
		refresh()


## Whether the ray through `ndc` meets `address` anywhere along it (in front or behind).
func _ray_meets(ndc: Vector2, address: String) -> bool:
	var ray := rig.ray(ndc)
	return picks.hits(ray["origin"], ray["dir"]).any(func(h): return String(h["address"]) == address)


func cancel_drag() -> void:
	drag_kind = ""
	drag_part = ""
	drag_address = ""
	drag_verdict = {}
	_clear_ghosts()
	if drop_label != null:
		drop_label.visible = false


## Adds `part_id` as one more of `category` (a second battery goes in slot "battery#2"), or back into an emptied
## slot, through PartEdit. Returns PartEdit's result ({ok, reason, slot, warnings, ...}).
func add_part(category: String, part_id: String) -> Dictionary:
	var r := _edit_result(Ops.run("add_part", op_ctx(), {"category": category, "part_id": part_id}))
	if r["ok"]:
		_sync()
	return r


## The operation context for this design: the live session + catalog + custom-parts file (see OpCtx, Ops).
func op_ctx() -> OpCtx:
	return OpCtx.for_session(session, _catalog, custom_parts_path)


## An op's reply as PartEdit's own result ({ok, reason, slot, warnings, ...}), which the callers here read.
func _edit_result(done: Dictionary) -> Dictionary:
	return done.get("_raw", {"ok": false, "reason": String(done.get("error", "refused"))})


## Takes the part in `slot` ("battery", "battery#2") off, through PartEdit.
func remove_slot(slot: String) -> Dictionary:
	var r := _edit_result(Ops.run("remove_part", op_ctx(), {"slot": slot}))
	if r["ok"]:
		_sync()
		if not picks.addresses().has(selected):
			select("")
	return r


## Delete: takes the selected part off the drone ({ok, reason}; the frame and non-parts refuse).
func remove_selected() -> Dictionary:
	if selected == "":
		return {"ok": false, "reason": "Nothing is selected."}
	return _remove(selected)


func _remove(address: String) -> Dictionary:
	var category := PartSnap.category_at(address)
	if category == "":
		return FrameTools.refuse("Nothing removable is there.")
	var r := _edit_result(Ops.run("remove_part", op_ctx(), {"slot": category}))   # THE edit path: the MCP server runs the same op
	if r["ok"]:
		_sync()
		if not picks.addresses().has(selected):
			select("")
	return r


## The ghost meshes now showing (for tests and captures).
func ghost_nodes() -> Array:
	return _ghosts.duplicate()


## The mount addresses lit for the current drag.
func lit_mounts() -> Array:
	return (drag_verdict.get("mounts", []) as Array).duplicate() if String(drag_verdict.get("kind", "")) == "snap" else []


func drop_hint_text() -> String:
	return drop_label.text if drop_label.visible else ""


func _show_drop_label(text: String, ink: Color, screen_pos: Vector2) -> void:
	drop_label.text = text
	drop_label.add_theme_color_override("font_color", ink)
	drop_label.reset_size()
	var at := screen_pos + DROP_LABEL_OFFSET
	var w := drop_label.get_combined_minimum_size().x
	# Beside the cursor, never over the readouts column: flip to the cursor's left when it would.
	if at.x + w > size.x - PickerPlace.COLUMN_W:
		at.x = maxf(screen_pos.x - DROP_LABEL_OFFSET.x - w, 16.0)
	drop_label.position = at
	drop_label.visible = text != ""


## A translucent copy of the part at each mount it would fill, drawn at the new part's catalog size
## (SwapLook on the trial selection), and the mount's own part outlined.
func _show_ghosts(v: Dictionary) -> void:
	var trial: Dictionary = session.selection.duplicate()
	trial[String(v["category"])] = String(v["part_id"])
	var t := SwapLook.transforms(_look_base, _drawn_selection, trial, _catalog)
	for address in v["mounts"]:
		var node_name := String(_mount_map["mounts"][address]["node"])
		var src := _doc_root.find_child(node_name, true, false) as MeshInstance3D
		if src == null:
			continue
		var g := MeshInstance3D.new()
		g.name = "Ghost_" + node_name
		g.mesh = src.mesh
		g.material_override = _ghost_mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.transform = t[node_name]["xf"] if t.has(node_name) else src.transform
		src.get_parent().add_child(g)
		_ghosts.append(g)
		if src.visible:
			src.material_overlay = _select_mat
			_lit.append(src)


func _clear_ghosts() -> void:
	for g in _ghosts:
		if is_instance_valid(g):
			(g as Node).get_parent().remove_child(g)
			(g as Node).free()
	_ghosts.clear()
	for n in _lit:
		if is_instance_valid(n) and not _marked.has(n):
			(n as MeshInstance3D).material_overlay = null
	_lit.clear()


func _input(event: InputEvent) -> void:
	if visible and (event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventKey
			or event is InputEventPanGesture or event is InputEventMagnifyGesture):
		note_input()
	if drag_kind == "" or not visible:
		return
	if event is InputEventMouseMotion:
		drag_over(_local_px((event as InputEventMouseMotion).position))
		if is_inside_tree():
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (event as InputEventMouseButton).pressed:
		end_drag(_local_px((event as InputEventMouseButton).position))
		if is_inside_tree():
			get_viewport().set_input_as_handled()


func _local_px(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos if is_inside_tree() else viewport_pos


# ---------------------------------------------------------------------------
# Callouts that explain why (Section 8)
# ---------------------------------------------------------------------------

## Re-reads every callout's number off `b` (the build the panel just showed); {} without one.
func _refresh_callout_numbers(b: Build) -> void:
	_callout_numbers = {}
	_callout_version += 1
	if b == null:
		return
	for e in Callouts.TABLE:
		var t := Callouts.number_text(e, b)
		if t != "":
			_callout_numbers[String(e["id"])] = {"number": t,
				"confidence": Callouts.confidence_of(e, session, _catalog)}


func _rebuild_callout_hulls() -> void:
	_callout_hulls = []
	_callout_version += 1
	for entry in picks.entries:
		if entry["proxy"]:
			continue
		var mi := entry["node"] as MeshInstance3D
		var key := mi.mesh.get_rid()
		if not _hull_cache.has(key):
			_hull_cache[key] = Callouts.hull_points(mi.mesh)
		_callout_hulls.append((entry["xform"] as Transform3D) * (_hull_cache[key] as PackedVector3Array))


## The drone's silhouette now: one convex polygon (px) per drawn mesh.
func silhouette_polys() -> Array:
	return Callouts.silhouette(rig, _callout_hulls, size)


## Every on-screen rect a callout label must stay clear of (px): the back and home links, the
## readouts, and whichever of inspector, tool row, shelf and picker is showing. From offsets and
## minimum sizes, so it holds headless (where containers never lay out) as well as in the window.
func callout_avoid_rects() -> Array:
	var out: Array = []
	for b in [projects_button, back_button, home_button, labels_button]:
		var c := b as Control
		var y0 := c.offset_top + (size.y if c.anchor_top == 1.0 else 0.0)
		out.append(Rect2(c.offset_left, y0, c.offset_right - c.offset_left, c.offset_bottom - c.offset_top))
	var ph := maxf(panel.offset_bottom - panel.offset_top, panel.get_combined_minimum_size().y)
	out.append(Rect2(size.x + panel.offset_left, panel.offset_top, panel.offset_right - panel.offset_left, ph))
	if inspector.visible:
		var ih := maxf(inspector.size.y, inspector.get_combined_minimum_size().y)
		out.append(Rect2(size.x + inspector.offset_left, size.y + inspector.offset_bottom - ih,
			inspector.offset_right - inspector.offset_left, ih))
	out.append_array(file_bar.rects(size))
	if side_drawer != null and is_instance_valid(side_drawer) and side_drawer.visible:
		out.append(side_drawer.avoid_rect())
	# The Fit and space panel docks over the top right: no callout may sit under it (the X8's "FC / ESC stack" was cut at 1024x600).
	if FitSpotsView.plant != "callout_under_panel" and _fit_spots_ui != null and is_instance_valid(_fit_spots_ui) and _fit_spots_ui.visible:
		out.append(Rect2(_fit_spots_ui.position, _fit_spots_ui.size))
	if tool_row.visible:
		var tm := tool_row.get_combined_minimum_size()
		out.append(Rect2(tool_row.offset_left, tool_row.offset_top, maxf(tool_row.offset_right - tool_row.offset_left, tm.x),
			maxf(tool_row.size.y, tm.y)))
	if shelf.visible:
		var sm := shelf.get_combined_minimum_size()
		out.append(Rect2(shelf.offset_left, shelf.offset_top, maxf(PartsShelf.WIDTH, sm.x), maxf(shelf.size.y, sm.y)))
	return out


## The frame loop's call: lays out again only when something the layout reads has changed (the
## shown camera, the size, hover, selection, the panels, the numbers or the meshes). A layout costs
## 3 to 5 ms; a still frame costs a comparison.
func _update_callouts_if_moved() -> void:
	var inputs := [rig.yaw, rig.pitch, rig.distance, rig.target, size, hovered, selected, callout_focus,
		drag_kind, _callout_version, shelf.visible, side_drawer != null and is_instance_valid(side_drawer) and side_drawer.visible,
		file_bar.menu.visible,
		shelf.open, shelf.size, file_bar.dialog_open(), tool_row.visible, tool_row.size, inspector.visible, inspector.size,
		panel.size, _fit_spots_ui != null and is_instance_valid(_fit_spots_ui) and _fit_spots_ui.visible]
	if inputs == _callout_inputs:
		return
	_callout_inputs = inputs
	update_callouts()


## Where the k-th warning pin on `anchor` sits (px): the top of the part's box, then a step right
## for each further warning on the same part, so two pins on the battery are two dots.
func warning_pin_px(anchor: String, k: int) -> Vector2:
	var box := picks.box_of(anchor)
	var top := box.get_center() + Vector3(0.0, box.size.y * 0.5, 0.0)
	return PickerPlace.to_px(rig.project(top), size) + Vector2(WARN_PIN_STEP * k, 0.0)


## Lays the callouts out for the camera as it is now and hands them to the layer. Called every
## frame (pins track their parts while the camera eases or orbits), and by tests directly.
## Hidden with no build, while zoomed in, and during a drag.
func update_callouts() -> void:
	if callouts == null:
		return
	if (_callout_numbers.is_empty() and warning_pins.is_empty()) or rig.is_zoomed_in() \
			or drag_kind != "" or size.x <= 0.0:
		callouts.clear()
		return
	var have := picks.addresses()
	var items: Array = []
	var info := {}
	for i in Callouts.TABLE.size():
		var e: Dictionary = Callouts.TABLE[i]
		var id := String(e["id"])
		var anchor := Callouts.anchor_for(e, have)
		if not _callout_numbers.has(id) or anchor == "":
			continue
		var expanded := callout_focus == id or Callouts.matches(e, hovered) or Callouts.matches(e, selected)
		var n: Dictionary = _callout_numbers[id]
		var lines := [String(e["why"]), "%s  \u00b7  %s" % [n["number"], n["confidence"]]]
		# One mesh for all the arms: pin one arm, not the middle of the drone.
		var box := picks.close_up_box(anchor, picks.box_of("part/motor/BL").get_center())
		var pin := PickerPlace.to_px(rig.project(box.get_center()), size)
		# The one being looked at is placed first, so a crowded view never drops it.
		items.append({"id": id, "kind": "callout", "pin": pin, "priority": -1 if expanded else i,
			"size": CalloutLayer.label_size(String(e["name"]), lines, expanded)})
		info[id] = {"number": 0, "name": String(e["name"]), "lines": lines, "expanded": expanded}
	# The warning pins, in the same layout so every no-overlap rule holds between the kinds. Placed
	# before any callout (blocking first), so a crowded view drops callouts, never a warning; the
	# cap is the callouts' six plus the warnings.
	var per_anchor := {}
	var n_warn := 0
	for i in warning_pins.size():
		var w: Dictionary = warning_pins[i]
		var anchor := _pin_anchor(w, have)
		if anchor == "":
			continue
		var k := int(per_anchor.get(anchor, 0))
		per_anchor[anchor] = k + 1
		var blocking := String(w["severity"]) == WarningPins.BLOCKING
		var wid := String(w["id"])
		items.append({"id": wid, "kind": "warning", "pin": warning_pin_px(anchor, k),
			"priority": (-200 if blocking else -100) + i,
			"size": CalloutLayer.label_size(String(w["tag"]), [], false)})
		info[wid] = {"number": 0, "name": String(w["tag"]), "lines": [], "expanded": false,
			"severity": String(w["severity"]), "solid": blocking, "tint": bool(w["tint"]), "anchor": anchor}
		n_warn += 1
	var placed: Array = Callouts.layout(items, silhouette_polys(), callout_avoid_rects(), size,
		Callouts.MAX_SHOWN + n_warn)
	for p in placed:
		p.merge(info[String(p["id"])])
	Callouts.number_shown(placed)
	callouts.show_items(placed)


## The battery the chip speaks of: the last one clicked on the shelf, else the one fitted. "" if none.
func selected_battery() -> String:
	if _clicked_battery != "":
		return _clicked_battery
	return String(session.selection.get("battery", ""))


## Points the chip at the selected battery with its stored charge; hides it with none.
func refresh_charge_chip() -> void:
	if charge_chip == null:
		return
	var id := selected_battery()
	var part := _catalog.get_part(id) if id != "" else {}
	var specs: Dictionary = part.get("specs", {})
	var mah := float(specs.get("mah", 0.0))
	if part.is_empty() or mah <= 0.0:
		charge_chip.clear_pack()
		return
	# The pack the drone flies: with several fitted, all of them, which is what the sim drains under this id.
	var fitted := part
	if id == String(session.selection.get("battery", "")):
		var b := session.build(_catalog)
		if b != null and int(b.battery["specs"].get("pack_instances", 1)) > 1:
			fitted = b.battery
			mah = float(fitted["specs"]["mah"])
	var text := DroneLook.pack_text(fitted)
	charge_chip.set_pack(id, text, mah, PackCharge.load_from(pack_charge_path).used_mah(id))


func _on_chip_charged(id: String) -> void:
	var ctx := OpCtx.for_session(session, _catalog, custom_parts_path)
	ctx.charge_path = pack_charge_path
	Ops.run("set_pack_charge", ctx, {"part_id": id, "used_mah": 0.0})


# ---- Protecting electronics (frame work item 13): the checklist docked beside the 3D layout --------------------------------------

var _prot_ui: ProtectionView
var _prot_markers: Array = []
var _prot_checks: Array = []
var _prot_rebuilding := false
var _prot_vtx: MeshInstance3D
## A test seam (tests/test_electronics_protection.gd): "meshes_stay" leaves the drawn antenna and VTX where the class model put them;
## "no_shift" drops the docked panel's picture shift. Always "" in the app.
static var prot_plant := ""


func protection_panel() -> ProtectionView:
	return _prot_ui


func protection_markers() -> Array:
	return _prot_markers


## The report the panel shows, the layout read off the 3D model on screen.
func protection_report() -> Dictionary:
	return ElectronicsProtection.report(session, _catalog, _colour_root())


## Closes the part sheet (it covers the window), docks the checklist at the right and marks every modelled spot on the 3D layout.
## Answers `{ok, reason, shown}`.
func show_protection() -> Dictionary:
	if part_sheet != null and is_instance_valid(part_sheet):
		part_sheet.close()
	var root := _colour_root()
	_mark_antenna_base(root)
	var rep := protection_report()
	if root == null or not bool(rep.get("ok", false)):
		clear_protection()
		return {"ok": false, "reason": str(rep.get("reason", "")) if root != null else "There is no 3D picture to mark.", "shown": 0}
	_free_prot_markers()
	_prot_checks = []
	for r in rep["rows"]:
		if str(r["kind"]) == ElectronicsProtection.KIND_CHECK:
			_prot_checks.append(r)
	var ring_r := fit_ring_radius()
	for i in _prot_checks.size():
		var it: Dictionary = _prot_checks[i]
		if (it["at_mm"] as Vector2) == Vector2.ZERO and float(it.get("z_mm", 0.0)) == 0.0:
			continue   # a row with no place on the frame (bare pads, the VTX's heat): no ring
		var ats: Array = [it["at_mm"]]
		for extra in (it.get("values", {}) as Dictionary).get("more_at", []):
			ats.append(extra)
		for k in ats.size():
			var ring := MeshInstance3D.new()
			ring.name = "prot_spot_%d" % i if k == 0 else "prot_spot_%d_more_%d" % [i, k]
			var torus := TorusMesh.new()
			torus.outer_radius = ring_r
			torus.inner_radius = ring_r * 0.7
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = ProtectionView.colour_of(str(it["state"]))
			mat.no_depth_test = true
			mat.render_priority = 9
			torus.material = mat
			ring.mesh = torus
			ring.set_meta("colour", mat.albedo_color)
			ring.set_meta("check", i)
			root.add_child(ring)
			ring.position = AirframeDocument.world_m(ats[k], float(it.get("z_mm", 0.0)))
			_prot_markers.append(ring)
	_move_protection_meshes(root, rep)
	if _prot_ui == null or not is_instance_valid(_prot_ui):
		# The strip left of the panel is narrower than the view: back the camera off by the same ratio so the frame still fits in it.
		var free_w := size.x - ProtectionView.WIDTH - 2.0 * SV_MARGIN
		if size.x > 0.0 and free_w > 0.0:
			rig.goal_distance = minf(rig.goal_distance * size.x / free_w, rig.max_distance())
		_prot_ui = ProtectionView.new()
		_prot_ui.check_picked.connect(focus_protection)
		_prot_ui.tick_changed.connect(_on_protection_tick)
		_prot_ui.offset_changed.connect(_on_protection_offset)
		_prot_ui.closed.connect(clear_protection)
		add_child(_prot_ui)
		if not resized.is_connected(_dock_protection):
			resized.connect(_dock_protection)
	_prot_ui.max_height = size.y - 2.0 * SV_MARGIN if size.y > 0.0 else 600.0
	_prot_ui.show_report(rep)
	_dock_protection()
	if not session.changed.is_connected(_on_protection_session_changed):
		session.changed.connect(_on_protection_session_changed)
	return {"ok": true, "reason": "", "shown": _prot_checks.size()}


## The modelled row `i`'s spot: its ring grows and the camera looks at it. False when the row has no place on the frame.
func focus_protection(i: int) -> bool:
	var first: Array = []
	for m in _prot_markers:
		if int(m.get_meta("check")) == i:
			first.append(m)
	if first.is_empty():
		return false
	for m in _prot_markers:
		(m as Node3D).scale = Vector3.ONE * (1.6 if int(m.get_meta("check")) == i else 1.0)
	rig.goal_target = PickRegistry._xform_to(first[0] as Node3D, _stage) * Vector3.ZERO
	# apply_camera's protection_view_shift_m puts the spot mid-strip left of the panel, at this distance too.
	rig.goal_distance = maxf(FIT_FOCUS_DISTANCE_M, fit_frame_bounds().size.length() * 0.5)
	return true


## Remembers where the class model draws the antenna, once, so the offset slides it from there (layout_of measures from it too).
func _mark_antenna_base(root: Node3D) -> void:
	if root == null:
		return
	var ant := root.find_child("antennas", true, false) as Node3D
	if ant != null and not ant.has_meta(ElectronicsProtection.BASE_META):
		ant.set_meta(ElectronicsProtection.BASE_META, ant.transform)


## The drawn antenna slides by the builder's offset (aft along +z, up along +y, mm), and the VTX's box (where the checks place it) is drawn
## at its moved place, so the picture agrees with the rows.
func _move_protection_meshes(root: Node3D, rep: Dictionary) -> void:
	var offsets: Dictionary = rep.get("offsets", {})
	var ant := root.find_child("antennas", true, false) as Node3D
	if ant != null and ant.has_meta(ElectronicsProtection.BASE_META):
		var a: Vector2 = offsets.get("antenna", Vector2.ZERO)
		if prot_plant == "meshes_stay":
			a = Vector2.ZERO
		var base: Transform3D = ant.get_meta(ElectronicsProtection.BASE_META)
		var to_parent := PickRegistry._xform_to(ant.get_parent(), root).basis.inverse()
		ant.transform = Transform3D(base.basis, base.origin + to_parent * (Vector3(0.0, a.y, a.x) / 1000.0))
	var box: Dictionary = {}
	for r in rep.get("rows", []):
		if str(r["id"]) == "o4_props" and (r.get("values", {}) as Dictionary).has("box_size_mm"):
			box = r["values"]
	if box.is_empty():
		_free_prot_vtx()
		return
	if _prot_vtx == null or not is_instance_valid(_prot_vtx):
		_prot_vtx = MeshInstance3D.new()
		_prot_vtx.name = "prot_vtx"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.27, 0.3)
		_prot_vtx.material_override = mat
		root.add_child(_prot_vtx)
	var sz: Vector3 = box["box_size_mm"]
	var bm := BoxMesh.new()
	bm.size = Vector3(sz.x, sz.z, sz.y) / 1000.0
	_prot_vtx.mesh = bm
	var c: Vector2 = box["box_centre_mm"]
	if prot_plant == "meshes_stay":
		c -= Vector2(0.0, (offsets.get("vtx", Vector2.ZERO) as Vector2).x)
	var fl := float(box["box_floor_mm"]) - (float((offsets.get("vtx", Vector2.ZERO) as Vector2).y) if prot_plant == "meshes_stay" else 0.0)
	_prot_vtx.position = AirframeDocument.world_m(c, fl + sz.z * 0.5)


## The drawn VTX box, or null when the build has none to place.
func protection_vtx_mesh() -> MeshInstance3D:
	return _prot_vtx if _prot_vtx != null and is_instance_valid(_prot_vtx) else null


func _free_prot_vtx() -> void:
	if _prot_vtx != null and is_instance_valid(_prot_vtx):
		if _prot_vtx.get_parent() != null:
			_prot_vtx.get_parent().remove_child(_prot_vtx)
		_prot_vtx.free()
	_prot_vtx = null


## A tick is saved in the session (and so the design file); the counts line follows. The boxes are not rebuilt: this runs in a box's own signal.
func _on_protection_tick(id: String, ticked: bool) -> void:
	session.set_protection_tick(id, ticked)
	if _prot_ui != null and is_instance_valid(_prot_ui) and _prot_ui.counts_label != null:
		_prot_ui.counts_label.text = ProtectionView.counts_text(protection_report().get("counts", {}))


## A part moved in the panel: saved in the session (and so the design file), then the rows and rings follow. Deferred: this runs in a
## stepper's own signal, and showing the report again rebuilds the panel that holds it.
func _on_protection_offset(part: String, offset: Vector2) -> void:
	session.set_protection_offset(part, offset)
	call_deferred("_reshow_protection")


func _reshow_protection() -> void:
	if _prot_ui != null and is_instance_valid(_prot_ui):
		show_protection()


func _dock_protection() -> void:
	if _prot_ui == null or not is_instance_valid(_prot_ui):
		return
	_prot_ui.fit_to(size.y - 2.0 * SV_MARGIN)
	var h := minf(_prot_ui.get_combined_minimum_size().y, size.y - 2.0 * SV_MARGIN)
	_prot_ui.size = Vector2(ProtectionView.WIDTH, h)
	_prot_ui.position = Vector2(size.x - ProtectionView.WIDTH - SV_MARGIN, SV_MARGIN)


func _on_protection_session_changed() -> void:
	if _prot_ui != null and is_instance_valid(_prot_ui) and not _prot_rebuilding:
		_prot_rebuilding = true
		show_protection()
		_prot_rebuilding = false


func clear_protection() -> void:
	_free_prot_markers()
	_free_prot_vtx()
	var root := _colour_root()
	var ant := root.find_child("antennas", true, false) as Node3D if root != null else null
	if ant != null and ant.has_meta(ElectronicsProtection.BASE_META):
		ant.transform = ant.get_meta(ElectronicsProtection.BASE_META)
		ant.remove_meta(ElectronicsProtection.BASE_META)
	if _prot_ui != null and is_instance_valid(_prot_ui):
		if _prot_ui.get_parent() != null:
			_prot_ui.get_parent().remove_child(_prot_ui)
		_prot_ui.queue_free()   # not free(): this runs from the panel's own button signal
	_prot_ui = null
	_prot_checks = []
	if session != null and session.changed.is_connected(_on_protection_session_changed):
		session.changed.disconnect(_on_protection_session_changed)


func _free_prot_markers() -> void:
	for m in _prot_markers:
		if is_instance_valid(m):
			if m.get_parent() != null:
				m.get_parent().remove_child(m)
			m.free()
	_prot_markers = []
