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

var ds: DesignSpace
var sheet: PartSheet
var workbench: FrameWorkbench
var seam_live := false
var adopted := 0
var _opening := false
## Whether the sheet opened on the frame that flies, so an Undo back to it can put the seam live again.
var _fitted_at_open := false
var _dirty := false
var _undo_pushed := false
var _timer: Timer
## The design's revision as of the last time the canvas and the design were known to agree.
var _seen_revision := -1
## The canvas's undone steps, by the state it showed when the design's history took it back (see `refresh_from_design`).
var _ahead := {}


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameShapeTab"
	workbench = FrameWorkbench.new(ds._catalog)
	workbench.set_anchors_preset(Control.PRESET_FULL_RECT)
	workbench.numbers.printing = ds.session.printing()
	add_child(workbench)
	workbench.numbers.arms_document = _arms_document
	workbench.numbers.flown_frame = _flown_frame
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SETTLE_S
	_timer.timeout.connect(flush)
	add_child(_timer)
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
	var doc := ds.session.frame_document()
	_opening = true
	if ds.session.frame_editable():
		seam_live = true
		workbench.open_fitted(frame, AirframeDocument.from_dictionary(doc.to_dictionary()))
		_status(fly_status(doc))
	else:
		workbench.start_from(frame)
		_status("A copy to draw and export. It does not replace this class's fitted frame.")
	_opening = false
	_fitted_at_open = seam_live
	workbench.document_changed.connect(_on_changed)
	workbench.outside_undo = _undo_design
	workbench.outside_redo = _redo_design
	workbench.outside_can_undo = func() -> bool: return seam_live and ds.session.can_undo()
	workbench.outside_can_redo = func() -> bool: return seam_live and ds.session.can_redo()
	ds.session.changed.connect(workbench.refresh_history_buttons)
	workbench.refresh_history_buttons()
	_seen_revision = ds.session.revision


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


func _status(text: String) -> void:
	if sheet != null:
		sheet.set_status(text)


func _on_changed(document: AirframeDocument) -> void:
	if _opening:
		return
	# A layout, New or Open inside the room is another frame, not an edit of the fitted one.
	var fitted := ds.session.frame_document()
	if seam_live and (fitted == null or document.id != fitted.id):
		seam_live = false
		_dirty = false
		_status("A different frame from the fitted one: export or save it; it does not fly.")
	if not seam_live and _fitted_at_open and fitted != null and document.id == fitted.id and ds.session.frame_editable():
		# Undo took the canvas back to the fitted frame (after a layout, New or Open replaced it): the design already holds
		# exactly that frame, so there is nothing to hand over, and the next edit flies again.
		seam_live = true
		_dirty = false
		_status(fly_status(document))
		return
	if not seam_live:
		return
	_dirty = true
	_status(fly_status(document))
	_timer.start()


## Hands the room's document to the design now. True when the design took it.
func flush() -> bool:
	if not _dirty or not seam_live or workbench.editor.document == null:
		return false
	_dirty = false
	var ok := bool(Ops.run("adopt_frame_document", ds.op_ctx(), {"frame": workbench.editor.document.to_dictionary(), "push_undo": not _undo_pushed})["ok"])
	if ok:
		_undo_pushed = true
		adopted += 1
		_seen_revision = ds.session.revision
	return ok


## The sheet brought this tab to the front.
func on_shown() -> void:
	refresh_from_design()
	workbench.refresh_history_buttons()


## Takes the design's frame onto the canvas when something other than this canvas changed it (Add arm bolts on the Arms tab, an
## undo from the keyboard). A no-op while the canvas holds edits not yet handed over, and when the two already agree.
func refresh_from_design() -> bool:
	if not seam_live or _dirty or ds.session.revision == _seen_revision:
		return false
	_seen_revision = ds.session.revision
	var fitted := ds.session.frame_document()
	if fitted == null or workbench.editor.document == null:
		return false
	if JSON.stringify(fitted.to_dictionary()) == JSON.stringify(workbench.editor.document.to_dictionary()):
		return false
	# What the canvas had undone is still ahead of the state it showed: kept under that state, and put back when the design's history comes
	# back to it (a Redo of the design's step, then the canvas's own steps in order). A new edit ends it.
	var leaving := JSON.stringify(workbench.editor.document.to_dictionary())
	if ds.session.last_move == "edit":
		_ahead.clear()
	elif ds.session.last_move == "undo" and workbench.editor.history.can_redo():
		_ahead[leaving] = workbench.editor.history.redo_snapshots()
	_opening = true
	workbench.reopen_from_design(AirframeDocument.from_dictionary(fitted.to_dictionary()), fly_status(fitted))
	_opening = false
	_undo_pushed = false
	var now := JSON.stringify(workbench.editor.document.to_dictionary())
	if _ahead.has(now):
		workbench.editor.history.set_redo(_ahead[now])
		_ahead.erase(now)
	workbench.refresh_history_buttons()
	return true


## The toolbar's Undo with nothing on the canvas's own stack: one step of the design's history, then the canvas follows it.
func _undo_design() -> bool:
	flush()
	if not seam_live or not ds.session.can_undo():
		return false
	var ok := ds.undo()
	_undo_pushed = false
	refresh_from_design()
	return ok


func _redo_design() -> bool:
	flush()
	if not seam_live or not ds.session.can_redo():
		return false
	var ok := ds.redo()
	refresh_from_design()
	return ok


func _exit_tree() -> void:
	flush()
