class_name FramePlanEditor
extends Control
## The plan view you draw a frame in — airframe.md §7.1, slice A7.
##
## ## What this file is and is not
##
## It is the top view of the open `AirframeDocument`, drawn to scale, with the plates, their holes,
## the arm centrelines and the motors on it; and it is the hands that move those points. It is NOT
## where any of the editing arithmetic lives. Every change goes through `FrameEdits`, which is pure
## and fully tested headless (`test_frame_edits.gd`), and every mm-to-pixel conversion goes through
## `PlanTransform`, which is also pure and also tested. What is left here — and it is deliberately
## all that is left — is: which thing is under the cursor, what a drag means, and what the result
## looks like.
##
## That split is what makes the risky half provable. "Dragging a vertex doubles the plate's mass" is
## an assertion about arithmetic; "the vertex highlights when you hover it" is not, and only the
## second needs a human to look at it.
##
## ## Why it draws the same polygons the physics reads
##
## §0's rule, applied literally: this canvas paints `AirframeDocument.plate_outline()` and nothing
## else. There is no simplified display polygon, no cached silhouette, no "close enough for the
## picture" shape. If a plate looks wrong here, the mass is wrong too, and that is the intended
## coupling — the drawing is the model, so a drawing that lies is a bug you can see.
##
## ## Nose up
##
## `PlanTransform` puts +v (aft) DOWN, so the frame is drawn nose-up like every product photo. The
## conventions are stated there rather than here, because getting them from one place is what stops
## the picture and the inertia tensor disagreeing about which way is forward.

## Emitted after any edit, so the four inspector tabs repaint against the changed frame. The
## document is passed rather than being read back off this node: the panels should never have to
## know where the editor keeps its state.
signal document_changed(document: AirframeDocument)
## Emitted when the selection changes, so a properties strip can follow it.
signal selection_changed(plate_index: int)
## Emitted when the CAMERA moves — zoom or pan — and nothing about the document has changed. Its
## own signal rather than a second use of `document_changed`, because the four inspector tabs listen
## to that one and re-integrating the mass of every plate because somebody scrolled a wheel is work
## for an answer that cannot have moved.
signal view_changed
## An arm bolt was picked (or let go of: `{}`). `bolt` is `JointStrength.arm_bolt_at`'s answer.
signal bolt_selected(bolt: Dictionary)
## A plain sentence for the status line: why an action did nothing (a bolt refused a place), or what symmetry did not do.
signal notice(text: String)

## How close, in PIXELS, the cursor has to be to grab a vertex. In pixels rather than millimetres
## because it describes a hand rather than a frame: at 8 px it is the same physical distance whether
## you are looking at a whole 10" frame or one bolt hole.
const GRAB_RADIUS_PX := 9.0
const VERTEX_RADIUS_PX := 4.0

const ZOOM_STEP := 1.15

## What is being dragged, if anything.
enum Drag { NONE, VERTEX, PLATE, PAN, BOLT }

var document: AirframeDocument
var history := FrameHistory.new()
## The room's one Undo / Redo (toolbar and keys alike), set by the workbench: each returns whether it took a step. Unset: the canvas's own.
var undo_hook := Callable()
var redo_hook := Callable()
var transform := PlanTransform.new()

## Which plate is selected, and which of its vertices is hovered. −1 for none, in both cases.
var selected_plate := -1
## The arm bolt picked on the canvas: `{arm, centre, thread_d_mm, hole_d_mm, plates}` (JointStrength.arm_bolt_at), or {}.
var selected_bolt := {}
var hovered_bolt := {}
## Where the bolt's centre is from the mouse at the press, so a grabbed bolt does not jump to the cursor.
var _bolt_grab_mm := Vector2.ZERO
## While a bolt is dragged only its drawing moves: where it would land (`_bolt_drag_to_mm`, always a place `move_arm_bolt` accepts) and how far
## that is from where it sits. The document, its strength sums and the other tabs are touched once, on release. See `_end_bolt_drag`.
var _bolt_dragging := false
var _bolt_drag_to_mm := Vector2.ZERO
## Whether the last arrow-key nudge is still the open step of a run: more nudges while the keys repeat join it (one Undo takes the run back).
var _nudge_open := false
## `history.records` as of the run's first step, and the key (with Shift) that made it: a run is ONE key held or tapped on.
var _nudge_records := -1
var _nudge_key := -1
## The clock the nudge run reads, milliseconds; unset: the engine's. A test sets it to put a pause between two presses.
var clock_ms := Callable()
var _nudge_at_ms := 0
## How long a pause ends a run of nudges, in milliseconds.
const NUDGE_RUN_GAP_MS := 800
var hovered_plate := -1
var hovered_vertex := -1

## The grid, in mm, that a drag lands on. Zero disables snapping — see `FrameEdits.snap`.
var snap_mm := FrameEdits.DEFAULT_SNAP_MM

## When true, dragging one arm's vertex applies to every arm, so a quad stays a quad. §7.1's
## "symmetry on by default, breakable" (§10 q2): it is on, and one click turns it off.
var symmetric_arms := true

var _drag := Drag.NONE
var _drag_vertex := -1
var _snapshot_pending := false
var _last_mouse_px := Vector2.ZERO
var _fitted := false
## Whether the builder has moved the view themselves. Until they have, a resize re-frames the
## drawing; after it, a resize leaves the camera exactly where they put it. Without the flag the
## canvas either abandons a frame on the first window resize or overrides a deliberate zoom on
## every one, and both are wrong for the same reason: the view belongs to whoever last aimed it.
var _view_moved := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	# THE CANVAS MUST CLIP. A Control does not clip its own drawing, and every line here is placed
	# by a pan-and-zoom transform with no bound on it — so a zoomed-in frame painted its arms
	# straight over the toolbar, the inspector and the window edge, on top of chrome it is
	# supposed to sit under. One property, and it is the difference between a viewport and a
	# stencil-free plotter.
	clip_contents = true
	resized.connect(_on_resized)


## Opens a frame. Clears the history, because the previous frame's undo stack is not this one's —
## an undo that reached across an open would silently replace the frame you just opened with the one
## you just left.
##
## `keep_history` is for a replacement the builder must be able to take back (a layout picture, New, an opened file): the
## caller has recorded the frame being left, so one Undo restores it exactly.
func open(p_document: AirframeDocument, keep_history := false) -> void:
	document = p_document
	if not keep_history:
		history.clear()
	selected_plate = -1
	selected_bolt = {}
	hovered_bolt = {}
	_bolt_dragging = false
	_nudge_open = false
	hovered_plate = -1
	hovered_vertex = -1
	_fitted = false
	queue_redraw()
	document_changed.emit(document)


## Frames the whole document in the view. Called once on the first draw after an open, and by the
## "fit" control; not on every redraw, or the view would fight the builder for the camera every time
## they dragged a vertex outward.
func fit_to_document() -> void:
	var bounds := _bounds_mm()
	transform.fit(bounds[0], bounds[1], size)
	_fitted = true
	_view_moved = false
	queue_redraw()
	view_changed.emit()


## Zooms about the middle of the view. The toolbar's ± buttons and the keyboard drive this; the
## wheel does NOT, because a wheel has a cursor to zoom about and a button does not, and zooming a
## button press about the last place the mouse happened to be is how a canvas jumps sideways when
## you press "+".
func zoom_by(factor: float) -> void:
	transform.zoom_at(size * 0.5, factor)
	_view_moved = true
	queue_redraw()
	view_changed.emit()


## How far in the view is, as a multiple of what `fit` would choose. Shown in the toolbar so the
## scale bar has a number beside it and "I am lost" has an obvious way back.
func zoom_ratio() -> float:
	var bounds := _bounds_mm()
	var fitted := PlanTransform.new()
	fitted.fit(bounds[0], bounds[1], size)
	if fitted.scale_px_per_mm <= 0.0:
		return 1.0
	return transform.scale_px_per_mm / fitted.scale_px_per_mm


## Whether a change of size should re-frame the drawing.
##
## Its own predicate rather than two clauses inside the signal handler, because it is the whole of
## the policy and the signal is untestable here: `resized` does not fire on a Control outside the
## tree, so a suite that drove it through `size =` would assert nothing in either direction. This
## can be asked directly, and it is the part that can be wrong.
func should_refit_on_resize() -> bool:
	return _fitted and not _view_moved


func _on_resized() -> void:
	if should_refit_on_resize():
		fit_to_document()


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_motion(event as InputEventMouseMotion)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		_handle_key(event as InputEventKey)


func _handle_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		transform.zoom_at(event.position, ZOOM_STEP)
		_view_moved = true
		queue_redraw()
		view_changed.emit()
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		transform.zoom_at(event.position, 1.0 / ZOOM_STEP)
		_view_moved = true
		queue_redraw()
		view_changed.emit()
		return

	# Middle button pans, always, whatever is under it. A canvas where panning depends on hitting
	# empty space is a canvas you cannot pan once you have drawn something.
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		_drag = Drag.PAN if event.pressed else Drag.NONE
		_last_mouse_px = event.position
		return

	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if not event.pressed:
		if _drag == Drag.BOLT:
			_end_bolt_drag()
		_snapshot_pending = false
		_drag = Drag.NONE
		_drag_vertex = -1
		return

	_last_mouse_px = event.position
	# A bolt is picked before the plate under it: it sits ON a plate, and a click on it means the bolt.
	var bolt := bolt_at(event.position)
	_nudge_open = false
	if not bolt.is_empty():
		selected_plate = -1
		selected_bolt = bolt
		_bolt_grab_mm = (bolt["centre"] as Vector2) - transform.to_mm(event.position)
		_bolt_dragging = false
		_drag = Drag.BOLT
		selection_changed.emit(-1)
		bolt_selected.emit(bolt)
		grab_focus()
		queue_redraw()
		return
	if not selected_bolt.is_empty():
		selected_bolt = {}
		bolt_selected.emit({})
	var hit := _vertex_at(event.position)
	if hit[0] >= 0:
		# THE SNAPSHOT IS TAKEN ON PRESS, ONCE — not per motion event. A drag is one edit as far as
		# a builder is concerned, and recording every intermediate position would make undo step
		# back through the path the mouse took rather than to where the vertex started.
		_snapshot_pending = true
		selected_plate = hit[0]
		_drag_vertex = hit[1]
		_drag = Drag.VERTEX
		selection_changed.emit(selected_plate)
		queue_redraw()
		return

	var plate := _plate_at(event.position)
	if plate >= 0:
		_snapshot_pending = true
		selected_plate = plate
		_drag = Drag.PLATE
		selection_changed.emit(selected_plate)
	else:
		selected_plate = -1
		_drag = Drag.PAN
		selection_changed.emit(selected_plate)
	queue_redraw()


func _handle_motion(event: InputEventMouseMotion) -> void:
	var delta := event.position - _last_mouse_px
	_last_mouse_px = event.position

	# THE SNAPSHOT IS TAKEN AT THE FIRST MOVE OF A DRAG, not at the press: a plain click selects and
	# changes nothing, and a history entry for it made the first Undo after a click appear to do
	# nothing at all.
	if _snapshot_pending and (_drag == Drag.VERTEX or _drag == Drag.PLATE):
		_snapshot_pending = false
		history.record(document, "drag corner" if _drag == Drag.VERTEX else "move plate")

	match _drag:
		Drag.PAN:
			transform.pan(delta)
			_view_moved = true
		Drag.VERTEX:
			_drag_vertex_to(event.position, event.ctrl_pressed)
		Drag.BOLT:
			var want := FrameEdits.snap(transform.to_mm(event.position) + _bolt_grab_mm, _active_snap(event.ctrl_pressed))
			_drag_bolt_to(want)
		Drag.PLATE:
			# Plate drags are snapped by their DELTA rather than by their position, so a plate whose
			# corners are off-grid keeps its shape instead of being quantised corner by corner.
			var moved := FrameEdits.snap(delta * transform.mm_per_pixel(), _active_snap(event.ctrl_pressed))
			OpsFrame.run_live("frame_move_plate", document, {"plate": selected_plate, "dx_mm": moved.x, "dy_mm": moved.y})
			document_changed.emit(document)
		Drag.NONE:
			hovered_bolt = bolt_at(event.position)
			var hit := _vertex_at(event.position)
			var plate := _plate_at(event.position)
			if hit[0] != hovered_plate or hit[1] != hovered_vertex or plate != hovered_plate:
				hovered_plate = hit[0] if hit[0] >= 0 else plate
				hovered_vertex = hit[1]
	queue_redraw()


func _handle_key(event: InputEventKey) -> void:
	# Any key but an arrow ends a nudge run: whatever it does next is a step of its own.
	if not event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		_nudge_open = false
	match event.keycode:
		KEY_Z:
			if event.ctrl_pressed or event.meta_pressed:
				# Nothing left on the canvas's own stack: the shortcut is not ours, so the design's Ctrl-Z gets it.
				if event.shift_pressed:
					if redo_hook.is_valid():
						if bool(redo_hook.call()):
							_consume()
					elif history.can_redo():
						redo()
						_consume()
				elif undo_hook.is_valid():
					if bool(undo_hook.call()):
						_consume()
				elif history.can_undo():
					undo()
					_consume()
		KEY_Y:
			if event.ctrl_pressed or event.meta_pressed:
				if redo_hook.is_valid():
					if bool(redo_hook.call()):
						_consume()
				else:
					redo()
					_consume()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if not selected_bolt.is_empty():
				nudge_selected_bolt(event.keycode, event.shift_pressed)
				_consume()
		KEY_DELETE, KEY_BACKSPACE:
			if not selected_bolt.is_empty():
				delete_selected_bolt()
				_consume()
		KEY_F:
			if not (event.ctrl_pressed or event.meta_pressed):
				fit_to_document()
		KEY_S:
			# Cmd+S is Save (the Design Space's): it must not also flip symmetry on its way past the canvas.
			if not (event.ctrl_pressed or event.meta_pressed):
				symmetric_arms = not symmetric_arms
				queue_redraw()


## Marks a shortcut handled so the Design Space's own Ctrl-Z (the whole design's history) does not
## ALSO run. A no-op out of the tree, where there is no viewport to tell.
func _consume() -> void:
	if is_inside_tree():
		accept_event()


## The next nudge starts a step of its own.
func end_nudge_run() -> void:
	_nudge_open = false


## Steps back one edit. Public because the toolbar drives it too, and both paths must be the same
## one — an undo button that did its own thing would diverge from Ctrl-Z the first time either
## changed.
func undo() -> void:
	if not history.can_undo():
		return
	document = history.undo(document)
	_bolt_dragging = false
	_nudge_open = false
	selected_plate = mini(selected_plate, document.plates.size() - 1)
	if not selected_bolt.is_empty():
		selected_bolt = {}
		bolt_selected.emit({})
	queue_redraw()
	document_changed.emit(document)


## Steps forward again after an Undo. The same single path as `undo`, for the same reason.
func redo() -> void:
	if not history.can_redo():
		return
	document = history.redo(document)
	_bolt_dragging = false
	_nudge_open = false
	selected_plate = mini(selected_plate, document.plates.size() - 1)
	if not selected_bolt.is_empty():
		selected_bolt = {}
		bolt_selected.emit({})
	queue_redraw()
	document_changed.emit(document)


## The arm bolt under a screen position (`JointStrength.arm_bolt_at` form), or {}. Its grab circle is the drawn ring, at least `BOLT_GRAB_MIN_PX`
## across, so a bolt stays pickable however far the view is zoomed out.
func bolt_at(position_px: Vector2) -> Dictionary:
	if document == null or not show_bolts:
		return {}
	var best := {}
	var best_d := INF
	for j in bolt_picture()["found"]["joints"]:
		if str(j["kind"]) != JointStrength.KIND_ARM:
			continue
		for b in j["bolts"]:
			var r := maxf(float(b["hole_d_mm"]) * 0.5 * transform.scale_px_per_mm + 3.0, BOLT_GRAB_MIN_PX)
			var d := transform.to_pixels(b["centre"]).distance_to(position_px)
			if d <= r and d < best_d:
				best_d = d
				best = {"arm": int(j["plate_index"]), "centre": b["centre"], "thread_d_mm": b["thread_d_mm"], "hole_d_mm": b["hole_d_mm"], "plates": (b["plates"] as Array).duplicate()}
	return best


const BOLT_GRAB_MIN_PX := 9.0
const BOLT_NUDGE_MM := 0.5


const BOLT_OFF_PLATE_TEXT := "a bolt must sit on both the arm and the plate it holds"
const BOLT_NO_MIRROR_TEXT := "Symmetry is on, but this bolt has no matching bolt on the other arms, so only this one moved."


## With symmetry on, the matching bolts of the OTHER arms: each `{bolt, angle}`, the bolt being the one of that arm nearest the picked bolt turned about the origin
## by `angle` (each whole-circle share of the arm count). `missing` counts turns that land on no bolt.
func mirror_bolts(bolt: Dictionary) -> Dictionary:
	var out := {"list": [], "missing": 0}
	if not symmetric_arms or document == null or bolt.is_empty():
		return out
	var arms := _arm_indices()
	if arms.size() < 2 or not arms.has(int(bolt["arm"])):
		return out
	var joints: Array = JointStrength.find(document)["joints"]   # ONE search for every arm (each `arm_bolt_at` would run it again)
	# By turning, not by index: arm k of the list is not always the k-th quarter turn from arm j (the quad's list runs left, right, left, right), so each
	# turn of a whole circle over the arm count is looked up across the OTHER arms for the bolt it lands on.
	for k in range(1, arms.size()):
		var angle := TAU * float(k) / float(arms.size())
		var found := {}
		var best := 0.75
		for other in arms:
			if int(other) == int(bolt["arm"]):
				continue
			var cand := _bolt_in(joints, int(other), (bolt["centre"] as Vector2).rotated(angle), best)
			if not cand.is_empty():
				found = cand
				best = (cand["centre"] as Vector2).distance_to((bolt["centre"] as Vector2).rotated(angle))
		if found.is_empty():
			out["missing"] += 1
		else:
			(out["list"] as Array).append({"bolt": found, "angle": angle})
	return out


## `JointStrength.arm_bolt_at` over joints already found.
static func _bolt_in(joints: Array, arm_index: int, at: Vector2, tol_mm: float) -> Dictionary:
	var best := {}
	var best_d := tol_mm
	for j in joints:
		if str(j["kind"]) != JointStrength.KIND_ARM or int(j["plate_index"]) != arm_index:
			continue
		for b in j["bolts"]:
			var d := (b["centre"] as Vector2).distance_to(at)
			if d <= best_d:
				best_d = d
				best = {"arm": arm_index, "centre": b["centre"], "thread_d_mm": b["thread_d_mm"], "hole_d_mm": b["hole_d_mm"], "plates": (b["plates"] as Array).duplicate()}
	return best


## Whether the picked bolt, and with symmetry on its mirrors, may all go where `target_mm` (and their turned copies of the same step) says.
func _bolts_can_go(target_mm: Vector2, mirrors: Array) -> bool:
	if not JointStrength.bolt_can_go(document, selected_bolt, target_mm):
		return false
	var delta := target_mm - (selected_bolt["centre"] as Vector2)
	for m in mirrors:
		var mb: Dictionary = m["bolt"]
		if not JointStrength.bolt_can_go(document, mb, (mb["centre"] as Vector2) + delta.rotated(float(m["angle"]))):
			return false
	return true


## How far a bolt's drawing is from its hole while the picked bolt (or a mirror of it) is dragged.
func _drag_shift_of(arm: int, centre: Vector2) -> Vector2:
	if not _bolt_dragging or selected_bolt.is_empty():
		return Vector2.ZERO
	var offset := bolt_drag_offset_mm()
	if int(selected_bolt["arm"]) == arm and (selected_bolt["centre"] as Vector2).distance_to(centre) < 0.05:
		return offset
	for m in _drag_mirrors:
		var mb: Dictionary = m["bolt"]
		if int(mb["arm"]) == arm and (mb["centre"] as Vector2).distance_to(centre) < 0.05:
			return offset.rotated(float(m["angle"]))
	return Vector2.ZERO


var _drag_mirrors: Array = []


## Moves the picked bolt (both its holes) to `target_mm`, and with symmetry on the matching bolts of the other arms by the same step turned to
## their arm; false when refused (outside its plates) or it did not move. One document edit, so the caller's one history step covers them all.
func _move_selected_bolt_to(target_mm: Vector2, found_mirrors := {}) -> bool:
	if selected_bolt.is_empty() or document == null:
		return false
	if target_mm.distance_to(selected_bolt["centre"]) < 1.0e-9:
		return false
	var mirrors: Dictionary = found_mirrors if not found_mirrors.is_empty() else mirror_bolts(selected_bolt)
	if not _bolts_can_go(target_mm, mirrors["list"]):
		notice.emit(BOLT_OFF_PLATE_TEXT)
		return false
	var delta := target_mm - (selected_bolt["centre"] as Vector2)
	var res := JointStrength.move_arm_bolt(document, selected_bolt, target_mm)
	if not bool(res["ok"]):
		notice.emit(BOLT_OFF_PLATE_TEXT)
		return false
	for m in mirrors["list"]:
		var mb: Dictionary = m["bolt"]
		JointStrength.move_arm_bolt(document, mb, (mb["centre"] as Vector2) + delta.rotated(float(m["angle"])))
	if int(mirrors["missing"]) > 0:
		notice.emit(BOLT_NO_MIRROR_TEXT)
	selected_bolt = JointStrength.arm_bolt_at(document, int(selected_bolt["arm"]), res["centre"], 0.05)
	JointStrength.sync_arm_bolt_screws(document)
	document_changed.emit(document)
	queue_redraw()
	return not selected_bolt.is_empty()


## A drag's move of the picked bolt: only the picture follows (a cheap point-in-plate test, no document edit, no strength sums), and only
## to places the bolt may go; a mouse move onto a place it may not leaves it where it was.
func _drag_bolt_to(want_mm: Vector2) -> void:
	if selected_bolt.is_empty() or document == null:
		return
	var from_mm: Vector2 = _bolt_drag_to_mm if _bolt_dragging else (selected_bolt["centre"] as Vector2)
	if want_mm.distance_to(from_mm) < 1.0e-9:
		return
	var mirrors: Dictionary = {"list": _drag_mirrors, "missing": 0} if _bolt_dragging else mirror_bolts(selected_bolt)
	if not _bolts_can_go(want_mm, mirrors["list"]):
		notice.emit(BOLT_OFF_PLATE_TEXT)
		return
	if not _bolt_dragging:
		_drag_mirrors = mirrors["list"]
	_bolt_dragging = true
	_bolt_drag_to_mm = want_mm


## The release of a bolt drag: ONE edit (one undo step, one set of sums) for the whole drag, or nothing when it never moved.
func _end_bolt_drag() -> void:
	var moved := _bolt_dragging
	var to_mm := _bolt_drag_to_mm
	_bolt_dragging = false
	var _drag_mirrors_at_release := _drag_mirrors
	_drag_mirrors = []
	if not moved or selected_bolt.is_empty() or document == null:
		queue_redraw()
		return
	history.record(document, "drag bolt")
	_move_selected_bolt_to(to_mm, {"list": _drag_mirrors_at_release, "missing": 0})
	queue_redraw()


## How far the picked bolt's drawing is from its hole while it is dragged (zero when it is not).
func bolt_drag_offset_mm() -> Vector2:
	if not _bolt_dragging or selected_bolt.is_empty():
		return Vector2.ZERO
	return _bolt_drag_to_mm - (selected_bolt["centre"] as Vector2)


## One arrow-key step of the picked bolt: the snap step (0.5 mm with snap off), five times that with Shift. One undo step each.
func nudge_selected_bolt(keycode: Key, big := false) -> bool:
	if selected_bolt.is_empty() or document == null:
		return false
	var step := (snap_mm if snap_mm > 0.0 else BOLT_NUDGE_MM) * (5.0 if big else 1.0)
	var dir := Vector2.ZERO
	match keycode:
		KEY_LEFT: dir = Vector2(-1, 0)
		KEY_RIGHT: dir = Vector2(1, 0)
		KEY_UP: dir = Vector2(0, -1)
		KEY_DOWN: dir = Vector2(0, 1)
	var target: Vector2 = (selected_bolt["centre"] as Vector2) + dir * step
	var mirrors := mirror_bolts(selected_bolt)
	if not _bolts_can_go(target, mirrors["list"]):
		notice.emit(BOLT_OFF_PLATE_TEXT)
		return false
	# A run of nudges (the keys repeating, or pressed again within a moment) is one step; the first of a run records it.
	var now := _now_ms()
	var key := int(keycode) + (1000000 if big else 0)
	var joins := _nudge_open and history.records == _nudge_records and key == _nudge_key and not history.can_redo() and now - _nudge_at_ms <= NUDGE_RUN_GAP_MS
	if not joins:
		history.record(document, "nudge bolt")
		_nudge_records = history.records
		_nudge_key = key
	var done := _move_selected_bolt_to(target, mirrors)
	# The pause is counted from when this nudge's work is DONE, not from when its key arrived: the move redraws the sums and the 3D, and
	# a key pressed meanwhile waits in the queue, so measuring from the arrival charged the builder's pause with the app's own time.
	_nudge_at_ms = _now_ms()
	_nudge_open = done
	return done


func _now_ms() -> int:
	return int(clock_ms.call()) if clock_ms.is_valid() else Time.get_ticks_msec()


## How long the open nudge run stays open, ms: 0 when no run is open or its pause has passed. The Shape tab waits this long before it
## hands the run to the design, because that hand-off redraws the drone and takes long enough (most of a second) to push the next key
## of the run past the pause: two quick taps became two undo steps.
func nudge_run_left_ms() -> int:
	if not _nudge_open:
		return 0
	return maxi(0, NUDGE_RUN_GAP_MS - (_now_ms() - _nudge_at_ms) + 1)


## Deletes the picked bolt: both holes, and its screw with them. One undo step. False with no bolt picked.
func delete_selected_bolt() -> bool:
	if selected_bolt.is_empty() or document == null:
		return false
	var trial := JointStrength.delete_arm_bolt(AirframeDocument.from_dictionary(document.to_dictionary()), selected_bolt)
	if not bool(trial["ok"]):
		return false
	_nudge_open = false
	history.record(document, "delete bolt")
	JointStrength.delete_arm_bolt(document, selected_bolt)
	selected_bolt = {}
	hovered_bolt = {}
	JointStrength.sync_arm_bolt_screws(document)
	bolt_selected.emit({})
	document_changed.emit(document)
	queue_redraw()
	return true


## Moves the dragged vertex, and its counterparts on the other arms when symmetry is on.
##
## The counterpart is found by ROTATION, not by index: arm 2's matching vertex is arm 1's vertex
## turned by 90 degrees about the origin, which is the same relationship `FrameEdits.replicate_
## radially` created them with. Matching by index alone would work for arms made by replication and
## silently mangle any arm a builder had since edited.
func _drag_vertex_to(position_px: Vector2, no_snap: bool) -> void:
	var target := FrameEdits.snap(
		transform.to_mm(position_px), _active_snap(no_snap))
	OpsFrame.run_live("frame_move_vertex", document, {"plate": selected_plate, "vertex": _drag_vertex,
		"x_mm": target.x, "y_mm": target.y, "symmetric": symmetric_arms and _is_arm(selected_plate)})
	document_changed.emit(document)


## The snap step in force for this event. Holding Ctrl suspends snapping, which is the standard
## gesture and the one escape hatch a builder needs when a real part lands between grid steps.
func _active_snap(no_snap: bool) -> float:
	return 0.0 if no_snap else snap_mm


# ---------------------------------------------------------------------------
# Hit testing
# ---------------------------------------------------------------------------

## `[plate_index, vertex_index]` of the vertex under a screen position, or `[-1, -1]`.
##
## Searched in REVERSE document order so the plate drawn on top is the one you grab. Drawing order
## and hit order have to be opposites or the thing you can see is not the thing you can click.
func _vertex_at(position_px: Vector2) -> Array:
	if document == null:
		return [-1, -1]
	for index in range(document.plates.size() - 1, -1, -1):
		# An upright plate's corners are in its own standing plane, not in plan: it has no handles
		# here, and is moved as a whole (G5).
		if AirframeDocument.is_upright(document.plates[index]):
			continue
		var points := AirframeDocument.plate_outline(document.plates[index])
		for vertex in points.size():
			if transform.to_pixels(points[vertex]).distance_to(position_px) <= GRAB_RADIUS_PX:
				return [index, vertex]
	return [-1, -1]


## The topmost plate whose outline contains a screen position, or −1.
func _plate_at(position_px: Vector2) -> int:
	if document == null:
		return -1
	var point_mm := transform.to_mm(position_px)
	for index in range(document.plates.size() - 1, -1, -1):
		var points := AirframeDocument.plate_plan_outline(document.plates[index])
		if points.size() >= 3 and Geometry2D.is_point_in_polygon(point_mm, points):
			return index
	return -1


func _is_arm(plate_index: int) -> bool:
	if document == null or plate_index < 0 or plate_index >= document.plates.size():
		return false
	return str((document.plates[plate_index] as Dictionary).get("role", "")) \
		== AirframeDocument.ROLE_ARM


func _arm_indices() -> Array:
	var out: Array = []
	if document == null:
		return out
	for index in document.plates.size():
		if _is_arm(index):
			out.append(index)
	return out


## The document's extent in mm, with a sane box for an empty frame so `fit` has something to frame.
func _bounds_mm() -> Array:
	var min_mm := Vector2(INF, INF)
	var max_mm := Vector2(-INF, -INF)
	if document != null:
		for plate in document.plates:
			for point in AirframeDocument.plate_plan_outline(plate):
				min_mm = min_mm.min(point)
				max_mm = max_mm.max(point)
	if not is_finite(min_mm.x) or not is_finite(max_mm.x):
		# An empty frame is framed on a 200 mm square centred on the origin: about a 5" frame, so
		# the first plate somebody draws is a sensible size on screen rather than a speck or a wall.
		return [Vector2(-100.0, -100.0), Vector2(100.0, 100.0)]
	return [min_mm, max_mm]


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if not _fitted and size.x > 0.0 and size.y > 0.0:
		fit_to_document()

	draw_rect(Rect2(Vector2.ZERO, size), LothalTheme.SURFACE_BASE)
	_draw_grid()
	_draw_axes()

	if document == null:
		return

	for index in document.plates.size():
		_draw_plate(index)
	_draw_preview_cuts()
	_draw_crossings()
	_draw_motors()
	_draw_bolts()
	_draw_scale_bar()


## A cutout the weight saver proposes, drawn over the plates and nowhere else: `{plate, points}` (plan mm). Never part of the document.
var preview_cuts: Array = []


func set_preview_cuts(cuts: Array) -> void:
	preview_cuts = cuts
	queue_redraw()


func _draw_preview_cuts() -> void:
	for c in preview_cuts:
		var pts: PackedVector2Array = c["points"]
		if pts.size() < 3:
			continue
		var screen := PackedVector2Array()
		for p in pts:
			screen.append(transform.to_pixels(p))
		if is_drawable_polygon(screen):
			draw_colored_polygon(screen, Color(LothalTheme.SUCCESS, 0.28))
		var closed := _closed(screen)
		for i in closed.size() - 1:
			draw_dashed_line(closed[i], closed[i + 1], LothalTheme.SUCCESS, 1.5, 4.0)


## Where a plate's outline or holes cross, as `refresh_crossings` found them: `{plate, kind, at}` (plan mm), `kind` from `FrameGen.crossing_points`.
var crossing_marks: Array = []


## The words for one kind of crossing: what is wrong and what to do, in the one voice the status line and the plate both use.
static func crossing_text(kind: String) -> String:
	match kind:
		"hole_edge": return "this hole crosses the edge of its plate here; it cannot be cut: undo or move the hole back"
		"holes": return "two holes overlap here; it cannot be cut: undo or move one back"
		"hole_out": return "this hole is outside its plate; it cannot be cut: undo or move it back"
	return "this outline crosses itself here; it cannot be cut: undo or move the corner back"


## Looks for plates that cannot be cut (an outline crossing itself, a hole over an edge or another hole). After every edit, not every redraw.
func refresh_crossings() -> void:
	crossing_marks = []
	if document == null:
		return
	for i in document.plates.size():
		var plate: Dictionary = document.plates[i]
		if AirframeDocument.is_upright(plate):
			continue
		for m in FrameGen.crossing_points(AirframeDocument.plate_outline(plate), AirframeDocument.plate_holes(plate)):
			crossing_marks.append({"plate": i, "kind": m["kind"], "at": m["at"]})
	queue_redraw()


## The status line's sentence for the first crossing, or "" when every plate can be cut.
func problem_text() -> String:
	if crossing_marks.is_empty():
		return ""
	var m: Dictionary = crossing_marks[0]
	var text := "Plate %d: %s." % [int(m["plate"]) + 1, crossing_text(str(m["kind"]))]
	return text


func _draw_crossings() -> void:
	var labelled := {}
	var font := LothalTheme.draw_font()
	var fs := LothalTheme.FONT_SIZE_SMALL
	for m in crossing_marks:
		var at := transform.to_pixels(m["at"])
		draw_circle(at, 9.0, Color(LothalTheme.WARNING, 0.25))
		draw_arc(at, 9.0, 0.0, TAU, 24, LothalTheme.WARNING, 2.0)
		draw_line(at + Vector2(-5.0, -5.0), at + Vector2(5.0, 5.0), LothalTheme.WARNING, 2.0)
		draw_line(at + Vector2(-5.0, 5.0), at + Vector2(5.0, -5.0), LothalTheme.WARNING, 2.0)
		if labelled.has(int(m["plate"])):
			continue
		labelled[int(m["plate"])] = true
		var text := crossing_text(str(m["kind"]))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		var anchor := at + Vector2(14.0, -14.0)
		anchor.x = clampf(anchor.x, 6.0, maxf(6.0, size.x - width - 6.0))
		anchor.y = clampf(anchor.y, float(fs) + 6.0, maxf(float(fs) + 6.0, size.y - 8.0))
		draw_rect(Rect2(anchor + Vector2(-4.0, -float(fs) - 1.0), Vector2(width + 8.0, float(fs) + 6.0)), Color(LothalTheme.SURFACE_BASE, 0.92))
		draw_string(font, anchor, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, LothalTheme.WARNING)


func _draw_grid() -> void:
	var step := transform.grid_step_mm()
	var colour := Color(LothalTheme.BORDER, 0.35)
	var top_left := transform.to_mm(Vector2.ZERO)
	var bottom_right := transform.to_mm(size)

	var x: float = floor(top_left.x / step) * step
	while x <= bottom_right.x:
		var px := transform.to_pixels(Vector2(x, 0.0)).x
		draw_line(Vector2(px, 0.0), Vector2(px, size.y), colour, 1.0)
		x += step
	var y: float = floor(top_left.y / step) * step
	while y <= bottom_right.y:
		var py := transform.to_pixels(Vector2(0.0, y)).y
		draw_line(Vector2(0.0, py), Vector2(size.x, py), colour, 1.0)
		y += step


## The origin, which is the point every motor position, every inertia and the whole mixer is
## measured from. Drawn because a frame drifting off its own origin is invisible otherwise, and it
## is the difference between a balanced quad and one that trims itself sideways forever.
func _draw_axes() -> void:
	var origin := transform.to_pixels(Vector2.ZERO)
	var colour := Color(LothalTheme.TEXT_MUTED, 0.7)
	draw_line(Vector2(0.0, origin.y), Vector2(size.x, origin.y), colour, 1.0)
	draw_line(Vector2(origin.x, 0.0), Vector2(origin.x, size.y), colour, 1.0)


func _draw_plate(index: int) -> void:
	var plate: Dictionary = document.plates[index]
	# An upright plate is drawn as what it covers from above — its thickness along its length.
	var upright := AirframeDocument.is_upright(plate)
	var points := AirframeDocument.plate_plan_outline(plate)
	if points.size() < 3:
		return

	var screen := PackedVector2Array()
	for point in points:
		screen.append(transform.to_pixels(point))

	var is_arm := str(plate.get("role", "")) == AirframeDocument.ROLE_ARM
	var selected := index == selected_plate
	# Arms and plates are told apart by fill, not by outline colour: an arm is the thing whose
	# stiffness and resonance are computed, and which plates those are is the single most
	# consequential piece of state on this canvas.
	var fill := LothalTheme.ACCENT if is_arm else LothalTheme.TEXT_MAIN
	# NEVER HAND THE ENGINE A POLYGON IT CANNOT TRIANGULATE: it logs an error per call and per repaint, and a drag fires a repaint per mouse move.
	# A plate whose outline crosses itself (a corner dragged over its own arm) is drawn as an outline only, in the warning colour.
	var outline_ok := is_drawable_polygon(screen)
	if outline_ok:
		draw_colored_polygon(screen, Color(fill, 0.16 if not selected else 0.28))
		draw_polyline(_closed(screen), Color(fill, 0.9 if selected else 0.6), 2.0 if selected else 1.0)
	else:
		draw_polyline(_closed(screen), Color(LothalTheme.WARNING, 0.95), 2.0)

	for hole in ([] if upright else AirframeDocument.plate_holes(plate)):
		var hole_screen := PackedVector2Array()
		var drag_shift := _hole_drag_shift(index, hole)
		for point in hole:
			hole_screen.append(transform.to_pixels(point + drag_shift))
		if hole_screen.size() >= 3:
			# Holes are drawn as the SURFACE colour rather than as an outline, so a hole that
			# overlaps an edge reads as material missing rather than as a circle drawn on top.
			if is_drawable_polygon(hole_screen):
				draw_colored_polygon(hole_screen, LothalTheme.SURFACE_BASE)
				draw_polyline(_closed(hole_screen), Color(fill, 0.5), 1.0)
			else:
				draw_polyline(_closed(hole_screen), Color(LothalTheme.WARNING, 0.95), 1.5)

	if is_arm and plate.has("root_point") and plate.has("tip_point"):
		var root := transform.to_pixels(AirframeDocument.point_of(plate["root_point"]))
		var tip := transform.to_pixels(AirframeDocument.point_of(plate["tip_point"]))
		# The authored centreline (§10 q1). Dashed, because it is not an edge of anything — it is
		# the line the width is measured perpendicular to, and drawing it solid would read as a cut.
		draw_dashed_line(root, tip, Color(LothalTheme.WARNING, 0.8), 1.5, 6.0)
		_draw_grip_mark(plate, selected or index == hovered_plate)

	if (selected or index == hovered_plate) and not upright:
		for vertex in screen.size():
			var hot := index == hovered_plate and vertex == hovered_vertex
			draw_circle(screen[vertex], VERTEX_RADIUS_PX + (2.0 if hot else 0.0),
				LothalTheme.BORDER_FOCUS if hot else Color(fill, 0.9))


## Whether the engine can fill this polygon: three points or more, no crossing edges (`Geometry2D.triangulate_polygon` finds triangles).
static func is_drawable_polygon(points: PackedVector2Array) -> bool:
	return points.size() >= 3 and not Geometry2D.triangulate_polygon(points).is_empty()


## Every bolt the app finds on this drawing (`JointStrength.find`), as a circle with its size: the motor screws (white) and the arm bolts (accent).
## Where the frame has no arm bolt, a faint dashed ring marks each place "Add arm bolts" would put one. Worked out when the drawing changes, not on
## every repaint.
var show_bolts := true
var _bolt_sig := 0
var _bolt_pic := {}


## `{found: JointStrength.find, plan: [..propose_arm_bolts, only while no arm bolt is drawn]}` for the open drawing; read by `_draw_bolts` and by tests.
func bolt_picture() -> Dictionary:
	if document == null:
		return {"found": {"joints": [], "arm_bolts_drawn": false, "note": ""}, "plan": []}
	var sig := hash([document.plates, document.hardware])
	if sig != _bolt_sig or _bolt_pic.is_empty():
		_bolt_sig = sig
		var found := JointStrength.find(document)
		_bolt_pic = {"found": found, "plan": [] if bool(found["arm_bolts_drawn"]) else JointStrength.propose_arm_bolts(document)}
	return _bolt_pic


func _same_bolt(pick: Dictionary, joint: Dictionary, b: Dictionary) -> bool:
	return not pick.is_empty() and int(pick["arm"]) == int(joint["plate_index"]) and (pick["centre"] as Vector2).distance_to(b["centre"]) < 0.05


## How far the drag moves this hole's drawing: the picked bolt's holes by the drag, a mirror bolt's by the drag turned to its arm.
func _hole_drag_shift(plate_index: int, hole: PackedVector2Array) -> Vector2:
	if not _bolt_dragging:
		return Vector2.ZERO
	var c := PolygonProps.centroid(hole)
	if plate_index in selected_bolt.get("plates", []) and c.distance_to(selected_bolt["centre"]) < 0.05:
		return bolt_drag_offset_mm()
	for m in _drag_mirrors:
		var mb: Dictionary = m["bolt"]
		if plate_index in mb["plates"] and c.distance_to(mb["centre"]) < 0.05:
			return bolt_drag_offset_mm().rotated(float(m["angle"]))
	return Vector2.ZERO


func _draw_bolts() -> void:
	if not show_bolts or document == null:
		return
	var pic := bolt_picture()
	var font := LothalTheme.draw_font()
	var fs := LothalTheme.FONT_SIZE_SMALL
	for p in pic["plan"]:
		var gc := transform.to_pixels(p["centre_mm"])
		var gr := maxf((float(p["thread_d_mm"]) + AirframeDocument.BOLT_CLEARANCE_MM) * 0.5 * transform.scale_px_per_mm + 3.0, 6.0)
		var a := 0.0
		while a < TAU:
			draw_arc(gc, gr, a, a + 0.35, 4, Color(LothalTheme.ACCENT, 0.55), 1.5)
			a += 0.7
	for j in pic["found"]["joints"]:
		var is_arm := str(j["kind"]) == JointStrength.KIND_ARM
		var colour := LothalTheme.ACCENT if is_arm else Color(LothalTheme.TEXT_MAIN, 0.9)
		for b in j["bolts"]:
			var picked := is_arm and _same_bolt(selected_bolt, j, b)
			var c := transform.to_pixels((b["centre"] as Vector2) + _drag_shift_of(int(j["plate_index"]), b["centre"]))
			var r := maxf(float(b["hole_d_mm"]) * 0.5 * transform.scale_px_per_mm + 3.0, 6.0)
			var hot := is_arm and _same_bolt(hovered_bolt, j, b)
			if picked or hot:
				draw_circle(c, r + 2.0, Color(LothalTheme.ACCENT, 0.28 if picked else 0.14))
				draw_arc(c, r + 2.0, 0.0, TAU, 24, LothalTheme.ACCENT if picked else Color(LothalTheme.ACCENT, 0.7), 3.0 if picked else 2.0)
			draw_arc(c, r, 0.0, TAU, 20, colour, 1.5)
		var at := transform.to_pixels(j["centre"]) + Vector2(10.0, -10.0)
		draw_string(font, at, "%d x M%s" % [(j["bolts"] as Array).size(), FrameHardware._trim(float(j["thread_d_mm"]))], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, colour)


## Where the centre plate holds this arm (`ArmClamp`): a short bar across the arm at the hold, always there, with a dark edge so it reads on a
## plate, on carbon and on the grid. It spans the arm's own width and a little past it at every zoom (never under `GRIP_BAR_MIN_HALF_PX` each
## side), and its label shows while the arm is hovered or selected. The arm bends from this point, so it is the length the Arms tab's bending
## figures use, and a plate edge dragged past it moves it.
const GRIP_BAR_MIN_HALF_PX := 14.0
const GRIP_BAR_PAST_PX := 7.0
const GRIP_BAR_LINE_PX := 4.0


## How far each side of the arm's centreline the hold bar reaches, and how thick it is, in pixels, for an arm `arm_half_width_px` wide each side.
static func grip_bar(arm_half_width_px: float) -> Dictionary:
	return {"half_px": maxf(arm_half_width_px + GRIP_BAR_PAST_PX, GRIP_BAR_MIN_HALF_PX), "line_px": GRIP_BAR_LINE_PX}


func _draw_grip_mark(plate: Dictionary, show_label: bool) -> void:
	var hold := ArmClamp.hold(document, plate)
	if not bool(hold["ok"]):
		return
	var at := transform.to_pixels(hold["clamp"])
	var along: Vector2 = (transform.to_pixels(hold["tip"]) - transform.to_pixels(hold["root"])).normalized()
	var across := Vector2(-along.y, along.x)
	var across_mm := Vector2(-(hold["tip"] - hold["root"]).normalized().y, (hold["tip"] - hold["root"]).normalized().x)
	var half_mm := 0.0
	for d in [across_mm, -across_mm]:
		var r := JointStrength.ray_to_edge(plate, hold["clamp"], d)
		half_mm = maxf(half_mm, r if is_finite(r) else 0.0)
	var bar := grip_bar(half_mm * transform.scale_px_per_mm)
	var half := float(bar["half_px"])
	var colour := Color(LothalTheme.ACCENT, 1.0 if show_label else 0.9)
	draw_line(at - across * half, at + across * half, Color(LothalTheme.SURFACE_BASE, 0.95), float(bar["line_px"]) + 3.0)
	draw_line(at - across * half, at + across * half, colour, float(bar["line_px"]))
	if show_label:
		var text := grip_label(hold)
		var font := LothalTheme.draw_font()
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LothalTheme.FONT_SIZE_SMALL).x
		var anchor := at + across * (half + 4.0)
		anchor.x = clampf(anchor.x, 6.0, maxf(6.0, size.x - width - 6.0))
		# On a quiet backing so it reads over the plate and the dashed line behind it.
		draw_rect(Rect2(anchor + Vector2(-4.0, -float(LothalTheme.FONT_SIZE_SMALL) - 1.0), Vector2(width + 8.0, float(LothalTheme.FONT_SIZE_SMALL) + 6.0)),
			Color(LothalTheme.SURFACE_BASE, 0.88))
		draw_string(font, anchor, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)


## The words on the grip mark. A plate nobody published or drew makes the grip, and so the free length, an estimate, and the label says why.
static func grip_label(hold: Dictionary) -> String:
	var text := "held here · %d mm free" % roundi(float(hold["free_mm"]))
	if bool(hold["assumed"]):
		text += " · not sourced: the app uses %d mm, its own guess" % roundi(float(hold["from_centre_mm"]))
	return text


func _draw_motors() -> void:
	for motor in document.motors:
		var centre := transform.to_pixels(
			AirframeDocument.point_of(motor.get("position_mm", [0.0, 0.0])))
		var clockwise := float(motor.get("spin", 1.0)) > 0.0
		# Spin direction is drawn as a filled vs hollow ring rather than as a letter: it is readable
		# at any zoom, and it is the property that decides whether the layout can yaw at all.
		var colour := LothalTheme.SUCCESS if clockwise else LothalTheme.WARNING
		draw_arc(centre, 9.0, 0.0, TAU, 24, colour, 2.0)
		if clockwise:
			draw_circle(centre, 3.0, colour)


## A bar of known length, so the drawing has a scale even in a screenshot. Cheap, and it is the
## difference between "a frame" and "a 5-inch frame" for anybody looking at the picture later.
func _draw_scale_bar() -> void:
	var step := transform.grid_step_mm() * 5.0
	var length_px := step * transform.scale_px_per_mm
	var y := size.y - 24.0
	var start := Vector2(20.0, y)
	var end := start + Vector2(length_px, 0.0)
	draw_line(start, end, LothalTheme.TEXT_MUTED, 2.0)
	draw_line(start + Vector2(0.0, -4.0), start + Vector2(0.0, 4.0), LothalTheme.TEXT_MUTED, 2.0)
	draw_line(end + Vector2(0.0, -4.0), end + Vector2(0.0, 4.0), LothalTheme.TEXT_MUTED, 2.0)
	var font := LothalTheme.draw_font()
	draw_string(font, start + Vector2(0.0, -8.0), "%.0f mm" % step,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	if out.size() > 0:
		out.append(out[0])
	return out
