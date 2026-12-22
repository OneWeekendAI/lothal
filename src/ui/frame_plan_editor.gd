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
var _nudge_depth := -1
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
		history.record(document)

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
	match event.keycode:
		KEY_Z:
			if event.ctrl_pressed or event.meta_pressed:
				# Nothing left on the canvas's own stack: the shortcut is not ours, so the design's Ctrl-Z gets it.
				if event.shift_pressed:
					if history.can_redo():
						redo()
						_consume()
				elif history.can_undo():
					undo()
					_consume()
		KEY_Y:
			if event.ctrl_pressed or event.meta_pressed:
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
			fit_to_document()
		KEY_S:
			symmetric_arms = not symmetric_arms
			queue_redraw()


## Marks a shortcut handled so the Design Space's own Ctrl-Z (the whole design's history) does not
## ALSO run. A no-op out of the tree, where there is no viewport to tell.
func _consume() -> void:
	if is_inside_tree():
		accept_event()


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


## Moves the picked bolt (both its holes) to `target_mm`; false when refused (outside its plates) or it did not move.
func _move_selected_bolt_to(target_mm: Vector2) -> bool:
	if selected_bolt.is_empty() or document == null:
		return false
	if target_mm.distance_to(selected_bolt["centre"]) < 1.0e-9:
		return false
	var res := JointStrength.move_arm_bolt(document, selected_bolt, target_mm)
	if not bool(res["ok"]):
		return false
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
	if not JointStrength.bolt_can_go(document, selected_bolt, want_mm):
		return
	_bolt_dragging = true
	_bolt_drag_to_mm = want_mm


## The release of a bolt drag: ONE edit (one undo step, one set of sums) for the whole drag, or nothing when it never moved.
func _end_bolt_drag() -> void:
	var moved := _bolt_dragging
	var to_mm := _bolt_drag_to_mm
	_bolt_dragging = false
	if not moved or selected_bolt.is_empty() or document == null:
		queue_redraw()
		return
	history.record(document)
	_move_selected_bolt_to(to_mm)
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
	if not JointStrength.bolt_can_go(document, selected_bolt, target):
		return false
	# A run of nudges (the keys repeating, or pressed again within a moment) is one step; the first of a run records it.
	var now := Time.get_ticks_msec()
	var joins := _nudge_open and history.depth() == _nudge_depth and not history.can_redo() and now - _nudge_at_ms <= NUDGE_RUN_GAP_MS
	if not joins:
		history.record(document)
		_nudge_depth = history.depth()
	_nudge_at_ms = now
	var done := _move_selected_bolt_to(target)
	_nudge_open = done
	return done


## Deletes the picked bolt: both holes, and its screw with them. One undo step. False with no bolt picked.
func delete_selected_bolt() -> bool:
	if selected_bolt.is_empty() or document == null:
		return false
	var trial := JointStrength.delete_arm_bolt(AirframeDocument.from_dictionary(document.to_dictionary()), selected_bolt)
	if not bool(trial["ok"]):
		return false
	_nudge_open = false
	history.record(document)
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
	_draw_motors()
	_draw_bolts()
	_draw_scale_bar()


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

	var drag_shift := bolt_drag_offset_mm()
	for hole in ([] if upright else AirframeDocument.plate_holes(plate)):
		var hole_screen := PackedVector2Array()
		var moving: bool = drag_shift != Vector2.ZERO and index in selected_bolt.get("plates", []) \
			and PolygonProps.centroid(hole).distance_to(selected_bolt["centre"]) < 0.05
		for point in hole:
			hole_screen.append(transform.to_pixels(point + drag_shift if moving else point))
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
			var c := transform.to_pixels((b["centre"] as Vector2) + (bolt_drag_offset_mm() if picked else Vector2.ZERO))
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
