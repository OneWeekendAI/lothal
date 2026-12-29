class_name FrameHistory
extends RefCounted
## Undo for the plan editor: a stack of whole-document snapshots.
##
## ## Why whole snapshots and not a command log
##
## The textbook answer is an undoable-command pattern — each edit knows how to invert itself. It is
## the right shape for a large document and the wrong one here, for a measurable reason: a frame is
## a handful of polygons, a few hundred doubles, and a full snapshot costs microseconds to take and
## kilobytes to hold. Against that, an inverse-operation table is a second implementation of every
## edit in `FrameEdits`, each of which can disagree with its forward version — and a wrong inverse
## does not crash, it silently leaves the geometry slightly different from where it was, which is
## the one failure this feature exists to prevent.
##
## So: snapshot in, snapshot out, and `FrameEdits` stays a set of one-way functions with nothing to
## keep in sync.
##
## ## The snapshot is a SERIALISED copy, and that is the whole correctness argument
##
## `record()` stores `to_dictionary()`, not the document. Storing the object would put the live
## frame on the stack: every later edit would mutate the thing that was supposed to be the memory of
## how it used to be, and undo would restore the present. That bug looks like it works — the first
## undo appears to do nothing, which reads as "there was nothing to undo" — and
## `test_frame_edits.gd` catches it by undoing twice.
##
## Going through the same dictionary a SAVE goes through also means an undone frame is one that
## could have been written to disk and read back: outlines stay float64, unknown fields survive, and
## there is no second copying path that could quietly drop something `save_to` keeps.

## How many steps back the editor can go. Bounded because a long drag can record many edits and an
## unbounded stack is a slow leak; sixty-four is far past what anybody undoes by hand and still a
## trivial amount of memory for documents this size.
const MAX_DEPTH := 64

## Said just BEFORE a snapshot is taken (the document still shows the state the edit starts from). The Shape tab hands the design the
## previous step's result on it, so every canvas step is one step of the design's history too.
signal about_to_record

## How many steps were ever recorded: a count that, unlike `depth`, does not stop at MAX_DEPTH, so "was a step recorded since" is always answerable.
var records := 0

var _snapshots: Array = []
## Snapshots of states that were undone, newest last. A new edit empties it: once the builder has
## done something else, the undone future is no longer a place they can return to.
var _redo: Array = []
## The name of each step, parallel to `_snapshots` and `_redo` ("nudge bolt", "drag corner"): Undo and Redo report the step they took
## (`last_step_name`), and the Shape tab hands the name on with the step (`top_name`).
var _names: Array = []
var _redo_names: Array = []
## The name of the step the last `undo` or `redo` took.
var last_step_name := ""


## Remembers the document as it is NOW, before the edit that is about to happen.
##
## Called before the change rather than after it, which is what makes `undo()` return the state a
## builder remembers. A caller that records afterwards gets an undo stack that is always one edit
## behind, and every entry in it is a state the builder never saw.
func record(document: AirframeDocument, step_name := "frame edit") -> void:
	if document == null:
		return
	about_to_record.emit()
	records += 1
	_snapshots.append(document.to_dictionary())
	_names.append(step_name)
	_redo.clear()
	_redo_names.clear()
	if _snapshots.size() > MAX_DEPTH:
		_snapshots.remove_at(0)
		_names.remove_at(0)


## The name of the newest step ("" with none).
func top_name() -> String:
	return String(_names.back()) if not _names.is_empty() else ""


func can_undo() -> bool:
	return not _snapshots.is_empty()


## The document as it was before the most recent recorded edit.
##
## Returns a NEW document and leaves the one passed in untouched, so a caller that keeps a reference
## to the old object does not find it mutating underneath them. `current` is returned unchanged when
## there is nothing to undo, so a caller can always assign the result.
func undo(current: AirframeDocument) -> AirframeDocument:
	if _snapshots.is_empty():
		return current
	_redo.append(current.to_dictionary())
	last_step_name = String(_names.pop_back()) if not _names.is_empty() else "frame edit"
	_redo_names.append(last_step_name)
	return AirframeDocument.from_dictionary(_snapshots.pop_back())


func can_redo() -> bool:
	return not _redo.is_empty()


## The document as it was before the most recent undo. Like `undo`, a new object, and `current` comes
## back unchanged when there is nothing to redo.
## A planted error for the weight saver UI suite ("redo_broken": redo hands back the current frame). Never set outside a test.
static var plant := ""


func redo(current: AirframeDocument) -> AirframeDocument:
	if _redo.is_empty() or plant == "redo_broken":
		return current
	_snapshots.append(current.to_dictionary())
	last_step_name = String(_redo_names.pop_back()) if not _redo_names.is_empty() else "frame edit"
	_names.append(last_step_name)
	return AirframeDocument.from_dictionary(_redo.pop_back())


## Forgets everything. For opening a different frame: the previous frame's history is not this
## frame's, and an undo that reached across a file open would replace the document with an unrelated
## one.
func clear() -> void:
	_snapshots.clear()
	_redo.clear()
	_names.clear()
	_redo_names.clear()


## The undone states (newest last) and a way to put them back: the canvas is re-opened on the design's frame after a step of the DESIGN's
## own history, and what it had undone must survive that, or a Redo replays only the design's step and loses the canvas's later ones.
func redo_snapshots() -> Array:
	return _redo.duplicate()


func set_redo(snapshots: Array, names: Array = []) -> void:
	_redo = snapshots.duplicate()
	_redo_names = names.duplicate()
	while _redo_names.size() < _redo.size():
		_redo_names.push_front("frame edit")


func redo_names() -> Array:
	return _redo_names.duplicate()


func depth() -> int:
	return _snapshots.size()
