class_name FrameShapeTab
extends Control
## The frame sheet's Shape tab: the old Airframe room (layout shelf, 2D plan editor, dimension
## sliders, numbers strip, SVG/DXF import, the print/cut/STL/build-sheet exports) hosted inside the
## Part sheet.
##
## ## The seam to the design
##
## The room edits a COPY of the session's frame document; the edit reaches the design through
## `DesignSession.adopt_frame_document`, a moment after each change (a drag fires dozens a second
## and every adoption redraws the 3D frame), and once more on `flush`. The first adoption pushes
## one undo step, so Undo on the Design Space takes the whole sheet visit back.
##
## ## What flies, per class (the editability decision)
##
## The seam is live when the session holds an editable document (a frame the class's GLB was drawn
## from, today the 5") and the room is editing THAT frame. Anything else (a class with no document,
## a different frame fitted, or a layout/new frame/open chosen inside the room, which is a different
## frame) is a design workbench: you can draw, import and export it, and the status line says it
## does not replace the fitted frame.

## How long after the last change the design is told, seconds.
const SETTLE_S := 0.25
const COPY_STATUS := "A copy to draw and export. It does not replace this class's fitted frame."

var ds: DesignSpace
var sheet: PartSheet
var workbench: FrameWorkbench
var seam_live := false
var adopted := 0
var _opening := false
var _dirty := false
## Whether the canvas step in progress already has its own step in the design's history (its first adoption pushes it).
var _undo_pushed := false
var _timer: Timer
## The design's revision as of the last time the canvas and the design were known to agree.
var _seen_revision := -1
## The fitted frame the canvas last answered to.
var _frame_id := ""


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameShapeTab"
	workbench = FrameWorkbench.new(ds._catalog)
	workbench.set_anchors_preset(Control.PRESET_FULL_RECT)
	workbench.numbers.printing = ds.session.printing()
	add_child(workbench)
	workbench.minimum_size_changed.connect(update_minimum_size)
	workbench.numbers.arms_document = _arms_document
	workbench.numbers.flown_frame = _flown_frame
	workbench.build_source = func() -> Build: return ds.session.build(ds._catalog)
	# The weight saver works on the frame being edited: a tube-armed fitted frame drawn here as a plate copy gets the tube line.
	workbench.weight_saver.copy_source = func() -> String:
		var fitted: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
		var canvas := workbench.editor.document
		if seam_live or fitted.is_empty() or canvas == null or not canvas.name.begins_with(str(fitted.get("name", ""))):
			return ""
		return "tube" if FittedFrame.tube_arm_text(fitted) != "" else "copy"
	# Item 15: the weight saver judges Look against Pass by the Tests tab's own target margin.
	workbench.weight_saver.target_source = func() -> float: return ds.session.target_margin()
	# Item 16: each suggestion against the mass goal; and a frame made new here gets the goals form, as a new drone does.
	workbench.weight_saver.mass_goal_source = func() -> Dictionary:
		var t := ds.session.frame_targets()
		if not t.has(FrameGoals.AUW):
			return {}
		return FrameGoals.compare(ds.session, ds._catalog, t, [FrameGoals.AUW])[0]
	workbench.new_frame_made.connect(func() -> void:
		if sheet != null and GoalStrip.plant != "no_new_frame_form":
			sheet.open_goals())
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SETTLE_S
	_timer.timeout.connect(_on_settled)
	add_child(_timer)
	_open_fitted()
	workbench.document_changed.connect(_on_changed)
	workbench.editor.history.about_to_record.connect(_on_step_begins)
	workbench.outside_owns = func() -> bool: return seam_live
	workbench.outside_undo = _undo_design
	workbench.outside_redo = _redo_design
	workbench.outside_nothing = func(which: String) -> void: ds.say_nothing(which)
	workbench.outside_can_undo = func() -> bool: return seam_live and ds.session.can_undo()
	workbench.outside_can_redo = func() -> bool: return seam_live and ds.session.can_redo()
	ds.session.changed.connect(workbench.refresh_history_buttons)
	workbench.refresh_history_buttons()


## Puts the design's fitted frame on the canvas: the frame itself where edits can fly, else a copy to draw on.
func _open_fitted() -> void:
	_frame_id = String(ds.session.selection.get("frame", ""))
	var frame: Dictionary = ds._catalog.get_part(_frame_id)
	var doc := ds.session.frame_document()
	_opening = true
	seam_live = ds.session.frame_editable()
	if seam_live:
		workbench.open_fitted(frame, AirframeDocument.from_dictionary(doc.to_dictionary()))
		_status(fly_status(doc))
	else:
		workbench.start_from(frame)
		_status(COPY_STATUS)
	_opening = false
	_seen_revision = ds.session.revision


## Whether the canvas reads exactly as the frame that flies.
func _canvas_is_fitted() -> bool:
	var fitted := ds.session.frame_document()
	var canvas := workbench.editor.document
	return ds.session.frame_editable() and fitted != null and canvas != null \
		and JSON.stringify(fitted.to_dictionary()) == JSON.stringify(canvas.to_dictionary())


## Another frame was fitted (an undo, a swap). The canvas opens on it only when that loses nothing: steps that live on the canvas
## alone (a layout, an edited copy, and what was undone and can still be redone) keep the canvas as it is, and the header says it is
## not the frame that flies. The steps of a frame that flies are in the design's own history, so only its redo counts.
func follow_fitted() -> void:
	var id := String(ds.session.selection.get("frame", ""))
	if _frame_id == id:
		return
	_frame_id = id
	# An edit of the old frame still waiting to be handed over must never land on the new one.
	_timer.stop()
	_dirty = false
	_undo_pushed = false
	var history := workbench.editor.history
	if history.can_redo() or (not seam_live and history.can_undo()):
		seam_live = _canvas_is_fitted()   # back on the frame it was drawn from: its edits fly again
		_seen_revision = ds.session.revision
		_status(fly_status(workbench.editor.document) if seam_live else not_flown_note())
	else:
		_open_fitted()
	workbench.refresh_history_buttons()


## What the header says while the canvas is not the frame that flies ("" when it is).
func not_flown_note() -> String:
	var canvas := workbench.editor.document
	if seam_live or canvas == null:
		return ""
	var flown := str(ds._catalog.get_part(String(ds.session.selection.get("frame", ""))).get("name", "its fitted frame"))
	return COPY_STATUS if canvas.name.begins_with(flown) else draft_status(canvas.name, flown)


## The arm the drawer describes: the catalogue frame's while the canvas still holds the fitted frame as it was loaded (that is
## the arm that flies, `FrameFiguresTab.document`), and the canvas's own from the first edit on.
func _arms_document(canvas: AirframeDocument) -> AirframeDocument:
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
	if not seam_live or canvas == null or frame.is_empty() or canvas.id != str(frame.get("part_id", "")):
		return canvas
	return FittedFrame.arm_document(frame) if ds.session.frame_edit_of(frame, canvas).is_empty() else canvas


## The fitted frame as it flies with the canvas's edits on it (the number the drone view and the part card read). `{}` while
## the canvas is not the fitted frame (a layout, New or Open: that frame does not fly).
func _flown_frame(canvas: AirframeDocument) -> Dictionary:
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
	if not seam_live or canvas == null or frame.is_empty() or canvas.id != str(frame.get("part_id", "")):
		# A frame the sim cannot take edits on (the X8's eight motors) is drawn as a COPY of the fitted one; it flies as
		# catalogued whatever the copy shows. That is the fitted frame's own figure to quote, but only where the plan's plate
		# figures do not stand for it (tube arms): everywhere else the drawer keeps reading the drawing.
		var is_copy := canvas != null and canvas.name.begins_with(str(frame.get("name", "")))
		return frame if (is_copy and not seam_live and FittedFrame.tube_arm_text(frame) != "") else {}
	return FittedFrame.apply(frame, ds.session.frame_edit_of(frame, canvas))


## What the header may say about the fitted frame's edits: they fly, and, when the drawing has a different number of motors
## than the four the sim flies, which part of them does not.
static func fly_status(document: AirframeDocument) -> String:
	var note := FittedFrame.motor_note(document.motors.size() if document != null else QUAD)
	return "Your edits fly: this is the fitted frame." if note == "" else "Your edits fly, except one thing. " + note


const QUAD := FittedFrame.QUAD_MOTORS


## What the header says once a layout, New or Open put another frame on the canvas (the A11 editability decision: that frame is a
## draft, not the frame that flies). Said plainly, because a tester picked Quad I, flew, and found the old frame: what does not
## fly, what does, and which Save keeps the draft.
static func draft_status(draft_name: String, flown_name: String) -> String:
	return "Not flown: %s is a draft drawing. The drone still flies %s. The design's Save does not keep it; Save here keeps it in Your frames." % [
		RowFacts.display_name(draft_name) if draft_name != "" else "this frame", RowFacts.display_name(flown_name)]


func _status(text: String) -> void:
	if sheet != null:
		sheet.set_status(text)


## A canvas step is about to be recorded (the canvas still shows the state it starts from): what the last step left is handed to the
## design NOW, not on the settle timer, so two quick steps are two steps of the design's history, and the next adoption pushes its own.
func _on_step_begins() -> void:
	if _opening:
		return
	flush()
	_undo_pushed = false


func _on_changed(document: AirframeDocument) -> void:
	if _opening:
		return
	# A layout, New or Open inside the room is another frame, not an edit of the fitted one.
	var fitted := ds.session.frame_document()
	if seam_live and (fitted == null or document.id != fitted.id):
		seam_live = false
		_dirty = false
		_status(draft_status(document.name, str(ds._catalog.get_part(String(ds.session.selection.get("frame", ""))).get("name", "its fitted frame"))))
	if not seam_live and _canvas_is_fitted():
		# Undo took the canvas back to the fitted frame (after a layout, New or Open replaced it): the design holds exactly that
		# frame, so there is nothing to hand over, and the next edit flies again.
		seam_live = true
		_dirty = false
		_status(fly_status(document))
		return
	if seam_live and workbench.is_stepping() and not _canvas_is_fitted():
		# The canvas's own Undo or Redo reached a drawing the design never held: stepping through it must not make it fly.
		seam_live = false
		_dirty = false
		_status(not_flown_note())
	if not seam_live:
		return
	_dirty = true
	var problem := workbench.editor.problem_text()
	_status(problem if problem != "" else fly_status(document))
	_timer.start(SETTLE_S)


## The settle timer ran out. A nudge run still open waits out its pause first (`FramePlanEditor.nudge_run_left_ms`): handing it over
## in the middle stalls the app long enough that the next tap of the run lands after the pause and starts a step of its own.
func _on_settled() -> void:
	var left := workbench.editor.nudge_run_left_ms()
	if left > 0 and _timer.is_inside_tree():
		_timer.start(left / 1000.0)
		return
	flush()


## Hands the room's document to the design now. True when the design took it.
func flush() -> bool:
	if not _dirty or not seam_live or workbench.editor.document == null:
		return false
	_dirty = false
	# A "change" that left the drawing as the design already holds it (a field typed to the value it had) is no step of the design's history.
	var held := ds.session.frame_document()
	if held != null and JSON.stringify(held.to_dictionary()) == JSON.stringify(workbench.editor.document.to_dictionary()):
		return false
	var ok := bool(Ops.run("adopt_frame_document", ds.op_ctx(), {"frame": workbench.editor.document.to_dictionary(), "push_undo": not _undo_pushed,
		"step": _step_name()})["ok"])
	if ok:
		_undo_pushed = true
		adopted += 1
		_seen_revision = ds.session.revision
	return ok


## The name the design's history gives the canvas step being handed over: the canvas's own name for it, and the tab it was made on.
func _step_name() -> String:
	var n := workbench.editor.history.top_name()
	return "%s (Shape)" % (n if n != "" else "frame edit")


## The room's one Undo / Redo (the Design Space's Cmd+Z reaches them while this tab is in front).
## As tall and wide as the room it holds needs: the part sheet scrolls a window too small for it (`FrameWorkbench._get_minimum_size`).
func _get_minimum_size() -> Vector2:
	return workbench.get_combined_minimum_size() if workbench != null else Vector2.ZERO


func undo_edit() -> bool:
	return workbench.undo_edit()


func redo_edit() -> bool:
	return workbench.redo_edit()


## The sheet brought this tab to the front.
func on_shown() -> void:
	follow_fitted()
	refresh_from_design()
	workbench.refresh_history_buttons()


## Takes the design's frame onto the canvas when something other than this canvas changed it (Add arm bolts on the Arms tab, an
## undo from the keyboard). A no-op while the canvas holds edits not yet handed over, and when the two already agree.
func refresh_from_design() -> bool:
	if not seam_live and _canvas_is_fitted():
		seam_live = true   # the design stepped back to exactly this drawing
		_seen_revision = ds.session.revision
		_status(fly_status(workbench.editor.document))
		return false
	if not seam_live or _dirty or ds.session.revision == _seen_revision:
		return false
	_seen_revision = ds.session.revision
	var fitted := ds.session.frame_document()
	if fitted == null or workbench.editor.document == null:
		return false
	if JSON.stringify(fitted.to_dictionary()) == JSON.stringify(workbench.editor.document.to_dictionary()):
		return false
	_opening = true
	# What was undone on the canvas before the design's own step (a layout) comes after it again in Redo; a new edit ends it.
	var history := workbench.editor.history
	var steps := history.redo_snapshots() if ds.session.last_move != "edit" else []
	var names := history.redo_names() if ds.session.last_move != "edit" else []
	workbench.reopen_from_design(AirframeDocument.from_dictionary(fitted.to_dictionary()), fly_status(fitted))
	history.set_redo(steps, names)
	_opening = false
	_undo_pushed = false
	workbench.refresh_history_buttons()
	return true


## The toolbar's Undo with nothing on the canvas's own stack: one step of the design's history, then the canvas follows it.
func _undo_design() -> bool:
	flush()
	if not seam_live or not ds.session.can_undo():
		return false
	var ok := ds.undo_design()
	_undo_pushed = false
	refresh_from_design()
	return ok


func _redo_design() -> bool:
	flush()
	if not seam_live or not ds.session.can_redo():
		return false
	var ok := ds.redo_design()
	refresh_from_design()
	return ok


func _exit_tree() -> void:
	flush()
