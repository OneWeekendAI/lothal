class_name FrameWorkbench
extends Control
## The Airframe room: a shelf of layouts to start from, a canvas to shape them on, a column of
## controls to dimension them with, and a strip of numbers that moves while you do it.
##
## ## What this room is FOR, stated so the furniture follows from it
##
## A builder in here has no aircraft. They have a topology in mind — six arms, flat, motors
## alternating — and a size they are guessing at, and what they want out of the room is a set of
## plates a cutter can make. Everything in the layout follows from that one sentence:
##
##   - **Left: the shelf.** Nine layouts as diagrams, because "Hex V" and "Hex I" are the same
##     three words to anybody who has not built one and completely different aircraft.
##   - **Centre: the canvas.** 2D to draw in, 3D to check the stack in, one rectangle, one toggle.
##   - **Right: the controls.** Every dimension as a slider you can drag and a box you can type in.
##     This is where the frame actually gets its size; the canvas is where you find out what that
##     size looks like.
##   - **Below: the numbers.** Mass, CG and inertia always visible, the four detail tabs one click
##     behind them.
##
## The one thing the room deliberately does NOT show is anything about an aircraft: no hover
## throttle, no thrust-to-weight, no prop size, no vendor's published mass. Those are questions
## about a build, they belong to Lab, and a frame you are drawing has no answer to any of them.
##
## ## The rule this file exists to keep
##
## Every button does one thing to the document and then says so, once, through `document_changed`.
## The canvas, the 3D view, the controls column and the numbers strip all listen to that signal, so
## widening an arm moves the mass, the inertia and the arm's first mode at the same instant — which
## is §0's claim made literal: they are the same polygon.

signal document_changed(document: AirframeDocument)

## New plates arrive at this size, in mm — big enough to see and grab at the default zoom, small
## enough that it is obviously a starting point rather than a suggestion about your frame.
const NEW_PLATE_MM := 40.0
const NEW_ARM_LENGTH_MM := 110.0
const NEW_ARM_ROOT_MM := 14.0
const NEW_ARM_TIP_MM := 10.0

## Where an exported sheet lands. Beside the frames rather than in a dialog: a builder who has just
## drawn something wants the file, and the shell opens the folder so they can see it arrive.
const EXPORT_DIRECTORY := "user://exports"

const SNAP_CHOICES := [
	{"label": "0.5 mm", "value": 0.5},
	{"label": "1 mm", "value": 1.0},
	{"label": "5 mm", "value": 5.0},
	{"label": "off", "value": 0.0},
]

## What the Export menu offers, in the order a builder needs them: the sheet you print, the sheet
## you cut, the file a machine reads, and the solid another program opens.
const EXPORTS := [
	{"label": "Print sheet (SVG, 1:1)", "extension": "svg", "layout": FrameExport.LAYOUT_ASSEMBLY},
	{"label": "Cut sheet (SVG, nested)", "extension": "svg", "layout": FrameExport.LAYOUT_NEST},
	{"label": "Cut file (DXF)", "extension": "dxf", "layout": FrameExport.LAYOUT_NEST},
	{"label": "Assembly (STL)", "extension": "stl", "layout": FrameExport.LAYOUT_ASSEMBLY},
	# What a printer takes: one closed STL per part, each on the bed, a one-layer unibody merged.
	{"label": "Printable parts (STL, one file per part)", "extension": "stl",
		"layout": FrameExport.LAYOUT_PARTS},
	# G6: the parts list, hardware counts, assembly order and a rough cutting cost, as one page.
	{"label": "Build sheet (HTML: parts, hardware, cost)", "extension": "html",
		"layout": FrameExport.LAYOUT_NEST},
]

## The cutting bits the Export menu offers (G3), as menu ids from `BIT_MENU_ID`. 1/16" first and
## marked as what it is: the typical shop value, not something measured off this builder's cutter.
const BITS := [
	{"label": "Cutting bit 1/16\" (1.59 mm, typical shop value)", "mm": 1.5875},
	{"label": "Cutting bit 1/8\" (3.18 mm)", "mm": 3.175},
	{"label": "Cutting bit 1/32\" (0.79 mm)", "mm": 0.79375},
]
const BIT_MENU_ID := 100
const ROUND_CORNERS_MENU_ID := 110
const COUNTERSINK_MENU_ID := 111

## A new frame was made from New (frame work item 16: the room hosting it puts the goals form up).
signal new_frame_made()
## A layout picked on the shelf (Quad X, Quad I, ...): the id, emitted after the canvas holds it. The Shape tab makes it the
## frame that flies (`FrameShapeTab._on_layout_picked`), so one pick reaches the sim and the design's own save.
signal layout_picked(layout_id: String)

var editor: FramePlanEditor
## The same document, extruded. Airframe is a STACK, and a top view cannot show a stack — plate
## roles, standoff height and which plate an arm is sandwiched between are numbers in the plan view
## and are the whole shape here.
var view_3d: Frame3DView
var shelf: FrameLayoutShelf
var controls: FrameControls
## Item 15: the weight saver block under the controls, and the scroll that holds it.
var weight_saver: WeightSaverBlock
var weight_saver_scroll: ScrollContainer
var numbers: FrameNumbersDrawer
var catalog: PartsCatalog

var _canvas_host: Control
var _view_2d_button: Button
var _view_3d_button: Button
var _zoom_label: Label
## The catalog entry the open document was started from, when it was. Kept for one reason only:
## `FrameModel` needs the surface material and the mount table, and neither is in the document.
var _source_frame: Dictionary = {}
var _open_button: MenuButton
var _export_button: MenuButton
var _import_dialog: FileDialog
var _symmetry_button: CheckButton
## The pattern "+ Stack mount" cuts: one entry per `AirframeDocument.STACK_MOUNT_PATTERNS`.
var stack_picker: OptionButton
## The camera class "+ Camera cage" spaces its side plates for: one entry per `CameraCage.SIZES` (G5).
var cage_picker: OptionButton
var _status: Label
## Whether the status line shows a crossing or a refusal that the next edit that is fine should take down.
var _status_special := false
var _selected_plate := -1
## True while a document is being opened. `FramePlanEditor.open` emits `document_changed` like any
## other edit, and without this flag every open would immediately mark the frame it just opened as
## hand-drawn — which would hide the layout sliders on a layout the builder had only just chosen.
var _opening := false
## True while Undo or Redo puts a recorded document back: that document carries its own revision (a generated layout stays generated),
## so the step is not a hand edit of the canvas.
var _stepping := false
## What Undo / Redo do when the canvas itself has nothing to step: the design's own history (an edit made on another tab, such as
## "Add arm bolts" on Arms). Each returns whether it did anything. Unset where the room stands alone.
var outside_undo := Callable()
var outside_redo := Callable()
## Called with "undo" / "redo" when the design owns the history and neither it nor the canvas had a step: the owner says "Nothing to ..."
## on its own lines (the sheet header, the file bar) as well as this one.
var outside_nothing := Callable()
## Whether the design has a step to take back / forward (what greys the toolbar buttons out); unset where the room stands alone.
var outside_can_undo := Callable()
## True while the design's history IS this room's (the Shape tab on the frame that flies): Undo and Redo then step the design, which the
## canvas follows. False: the canvas's own steps first, as ever.
var outside_owns := Callable()
var outside_can_redo := Callable()
var _undo_button: Button
var _redo_button: Button
## Whether an export or print hands its file or folder to the desktop. A test turns it off: opening a
## Finder window from a headless run can block it.
var open_in_desktop := true
## The build the room's frame flies (`func() -> Build`, empty when none): the HTML build sheet prices its motor's screws
## from it, as the Hardware tab does. The Shape tab sets it; a bare workbench has no build.
var build_source := Callable()


func _init(p_catalog: PartsCatalog = null) -> void:
	catalog = p_catalog if p_catalog != null else PartsCatalog.load_default()

	# AN OPAQUE BACKDROP, UNDER EVERYTHING ELSE IN THE ROOM. This room covers the 3D view rather
	# than sitting beside it, and a transparent Control let Lab's turntable show through every gap
	# around the canvas — so a builder drawing a frame watched a different drone's props turning
	# behind their own toolbar.
	var backdrop := Panel.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_theme_stylebox_override("panel", _backdrop_stylebox())
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = LothalTheme.SPACE_2
	column.offset_right = -LothalTheme.SPACE_2
	column.offset_top = LothalTheme.SPACE_2
	column.offset_bottom = -LothalTheme.SPACE_2
	column.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(column)
	_column = column
	# The room is as tall as its column needs (the wrapped toolbar, the canvas's 320, the Details drawer), so a part sheet too short
	# for it scrolls instead of cutting the drawer off below the window (re-test 4, 1.5x zoom).
	column.minimum_size_changed.connect(update_minimum_size)

	column.add_child(_build_toolbar())

	# The three columns of the room. An HBox rather than anchors so the canvas takes whatever the
	# shelf and the controls do not — the two side columns have fixed widths because they are
	# control surfaces and a control that moves as the window resizes is a control you re-find
	# every time.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	column.add_child(body)

	shelf = FrameLayoutShelf.new()
	shelf.layout_chosen.connect(_on_layout_chosen)
	shelf.frame_chosen.connect(_on_saved_frame_chosen)
	body.add_child(shelf)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	body.add_child(middle)

	# The plan view and the 3D view share one rectangle and one visibility switch, rather than
	# splitting it. Half a canvas to draw in and half a model too small to read is worse than
	# either whole, and the toggle is one click — see `set_view_3d`.
	_canvas_host = Control.new()
	_canvas_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_host.clip_contents = true
	# Whatever opens under it (the Details drawer), the drawing keeps a usable height.
	_canvas_host.custom_minimum_size = Vector2(0, 320)
	middle.add_child(_canvas_host)

	editor = FramePlanEditor.new()
	editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	editor.document_changed.connect(_on_canvas_edited)
	editor.selection_changed.connect(_on_selection_changed)
	editor.bolt_selected.connect(_on_bolt_selected)
	editor.view_changed.connect(_refresh_zoom_label)
	_canvas_host.add_child(editor)

	view_3d = Frame3DView.new()
	view_3d.set_anchors_preset(Control.PRESET_FULL_RECT)
	view_3d.visible = false
	view_3d.plate_picked.connect(_on_selection_changed)
	view_3d.plate_dragged.connect(_on_3d_drag)
	_canvas_host.add_child(view_3d)

	numbers = FrameNumbersDrawer.new()
	middle.add_child(numbers)

	controls = FrameControls.new()
	# Item 14: the air block costs the drawing on the aircraft the room flies (build_source is set after construction).
	controls.air_build_source = func() -> Build: return build_source.call() if build_source.is_valid() else null
	controls.air_hold_ms = func() -> int: return editor.nudge_run_left_ms() if editor != null else 0
	controls.document_changed.connect(_on_document_edited)
	controls.edit_began.connect(func() -> void: editor.history.record(editor.document, "change a dimension"))
	editor.notice.connect(func(text: String) -> void:
		_set_status(text.substr(0, 1).to_upper() + text.substr(1) + ".")
		_status_special = true)
	editor.undo_hook = undo_edit
	editor.redo_hook = redo_edit
	# Item 15: the weight saver sits under the controls, in its own scroll, so neither column squeezes the other out of reach.
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	controls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls.custom_minimum_size.y = 120
	side.add_child(controls)
	weight_saver = WeightSaverBlock.new()
	weight_saver.document_source = func() -> AirframeDocument: return editor.document
	weight_saver.build_source = func() -> Build: return build_source.call() if build_source.is_valid() else null
	weight_saver.preview_changed.connect(editor.set_preview_cuts)
	weight_saver.apply_requested.connect(apply_weight_saver)
	weight_saver_scroll = ScrollContainer.new()
	weight_saver_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	weight_saver_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	weight_saver_scroll.custom_minimum_size = Vector2(FrameControls.COLUMN_WIDTH, 150)
	weight_saver_scroll.size_flags_stretch_ratio = 2.0
	weight_saver_scroll.add_child(weight_saver)
	side.add_child(weight_saver_scroll)
	body.add_child(side)


# ---------------------------------------------------------------------------
# Chrome
# ---------------------------------------------------------------------------

## The tools, in a FLOW container rather than a row: a toolbar whose length is fixed and whose
## window is not has to wrap, or its last controls draw underneath the column beside it.
func _build_toolbar() -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", LothalTheme.SPACE_2)
	row.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)

	row.add_child(_button("New", _on_new))

	_open_button = MenuButton.new()
	_open_button.text = "Open"
	_open_button.about_to_popup.connect(_refresh_open_menu)
	_open_button.get_popup().id_pressed.connect(_on_open_chosen)
	row.add_child(_open_button)

	row.add_child(_button("Save", _on_save))
	row.add_child(_button("Duplicate", _on_duplicate))

	_export_button = MenuButton.new()
	_export_button.text = "Export"
	for spec in EXPORTS:
		_export_button.get_popup().add_item(str(spec["label"]))
	# G3, ready to cut: the bit the check and the notes assume, and the two optional fixes.
	_export_button.get_popup().add_separator()
	for index in BITS.size():
		_export_button.get_popup().add_radio_check_item(str(BITS[index]["label"]),
			BIT_MENU_ID + index)
	_export_button.get_popup().add_separator()
	_export_button.get_popup().add_item("Round inside corners to the bit", ROUND_CORNERS_MENU_ID)
	_export_button.get_popup().add_item("Countersink selected plate's screw holes (toggle)",
		COUNTERSINK_MENU_ID)
	_export_button.about_to_popup.connect(_refresh_bit_checks)
	_export_button.get_popup().id_pressed.connect(_on_export_chosen)
	row.add_child(_export_button)
	row.add_child(_button("Import", _on_import,
		"Bring an outline in from an SVG or DXF — it arrives as plates you can edit"))
	# Print is a BUTTON and Export is a menu, because they are different acts. Export is a choice
	# between four files; printing is the one thing a builder does over and over while drawing, and
	# burying it two clicks down a menu made the 1:1 check — the only check that catches a scale
	# error — the most expensive thing in the room to reach.
	row.add_child(_button("Print", _on_print,
		"Open the 1:1 sheet in your viewer, ready to print at 100%"))
	row.add_child(VSeparator.new())

	row.add_child(_button("+ Plate", _on_add_plate))
	row.add_child(_button("+ Arm", _on_add_arm))
	row.add_child(_button("+ Hardware", _on_add_hardware,
		"An M3 standoff and its two screws, on the selected plate"))
	row.add_child(_button("Add arm bolts", add_arm_bolts,
		"Draw the bolts that hold each arm to the centre plate: a matching hole in both plates and a screw each. Nothing is added until you press this."))
	row.add_child(_button("+ Motor mount", _on_add_motor_mount,
		"A motor and its four bolt holes, cut into the selected plate"))
	# "+ Stack mount" and the pattern it cuts, side by side: the picker is the button's argument, so
	# it sits where the builder's eye already is rather than in the controls column (G2).
	row.add_child(_button("+ Stack mount", func() -> void: add_stack_mount(stack_pattern()),
		"The flight stack's four bolt holes, on the pattern beside this, cut into the selected plate"))
	stack_picker = OptionButton.new()
	for pattern in AirframeDocument.STACK_MOUNT_PATTERNS:
		stack_picker.add_item(stack_pattern_label(str(pattern)))
	stack_picker.select(AirframeDocument.STACK_MOUNT_PATTERNS.find("30.5x30.5"))
	stack_picker.tooltip_text = "Stack pattern for \"+ Stack mount\""
	_compact(stack_picker)
	row.add_child(stack_picker)
	# "+ Camera cage" and the camera class it is spaced for (G5), the same button-and-picker pair.
	row.add_child(_button("+ Camera cage", func() -> void: add_camera_cage(cage_size()),
		"Two upright side plates spaced for the camera beside this, with a pivot hole and a 0–50° tilt slot"))
	cage_picker = OptionButton.new()
	for cage in CameraCage.SIZES:
		cage_picker.add_item("%s %s mm" % [cage["label"],
			_trim_mm(CameraCage.size_width_mm(str(cage["id"]), catalog))])
	cage_picker.select(1)
	cage_picker.tooltip_text = "Camera width for \"+ Camera cage\""
	_compact(cage_picker)
	row.add_child(cage_picker)
	row.add_child(_button("Copy", _on_duplicate_plate, "Copy the selected plate"))
	row.add_child(_button("Mirror", _on_replicate,
		"Repeat the selected arm around the origin, once per arm the layout has"))
	row.add_child(_button("Delete", _on_delete))
	row.add_child(VSeparator.new())

	_undo_button = _button("Undo", undo_edit, "Step back one edit  (Ctrl/Cmd-Z)")
	_redo_button = _button("Redo", redo_edit, "Step forward again  (Ctrl/Cmd-Shift-Z)")
	row.add_child(_undo_button)
	row.add_child(_redo_button)
	row.add_child(VSeparator.new())

	row.add_child(_button("−", func() -> void: _zoom(1.0 / FramePlanEditor.ZOOM_STEP), "Zoom out"))
	row.add_child(_button("+", func() -> void: _zoom(FramePlanEditor.ZOOM_STEP), "Zoom in"))
	row.add_child(_button("Fit", _on_fit, "Frame the whole drawing  (F)"))

	_view_2d_button = _button("2D", func() -> void: set_view_3d(false), "The plan you draw in")
	_view_2d_button.toggle_mode = true
	_view_2d_button.button_pressed = true
	row.add_child(_view_2d_button)

	_view_3d_button = _button("3D", func() -> void: set_view_3d(true),
		"The same frame, extruded — click a plate to select it, drag it to move it, orbit on empty space")
	_view_3d_button.toggle_mode = true
	row.add_child(_view_3d_button)

	_zoom_label = Label.new()
	DsUi.quiet(_zoom_label)
	_zoom_label.custom_minimum_size = Vector2(46, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_zoom_label)
	row.add_child(VSeparator.new())

	var snap := OptionButton.new()
	for choice in SNAP_CHOICES:
		snap.add_item("snap %s" % choice["label"])
	snap.item_selected.connect(func(index: int) -> void:
		editor.snap_mm = float(SNAP_CHOICES[index]["value"]))
	_compact(snap)
	row.add_child(snap)

	_symmetry_button = CheckButton.new()
	_symmetry_button.text = "Symmetry"
	_symmetry_button.button_pressed = true
	_symmetry_button.toggled.connect(func(on: bool) -> void: editor.symmetric_arms = on)
	_compact(_symmetry_button)
	row.add_child(_symmetry_button)

	_status = Label.new()
	DsUi.quiet(_status)
	# The only thing here whose length is unbounded — it carries sentences about what just happened. It sits on its OWN line
	# under the tools and wraps: as the last item of the flowing row it was left a few pixels of width and clipped to a
	# fragment ("A 30.5x30.5 stack pattern does not fi"), so a refusal could not be read.
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# THE MAP MUST NOT MOVE WHEN A MESSAGE ARRIVES: the line always holds room for STATUS_LINES lines, shows no more than that (the whole text is
	# on hover), so a click aimed at a bolt a moment after "Add arm bolts" still lands on the bolt.
	_status.max_lines_visible = STATUS_LINES
	_status.custom_minimum_size.y = STATUS_LINES * (LothalTheme.FONT_SIZE_SMALL + 8)
	_status.mouse_filter = Control.MOUSE_FILTER_PASS

	_compact(_open_button)
	_compact(_export_button)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	column.add_child(row)
	column.add_child(_status)
	return column


static func _button(text: String, action: Callable, tooltip: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.pressed.connect(action)
	_compact(button)
	return button


## Shrinks a control to workbench scale. Applied per control rather than by editing the theme,
## because everywhere else in the app these sizes are right; it is the DENSITY here that is wrong.
static func _compact(control: Control) -> void:
	control.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	if control is Button:
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var box := control.get_theme_stylebox(state, "Button")
			if box == null:
				continue
			var tight := box.duplicate() as StyleBox
			tight.content_margin_left = LothalTheme.SPACE_2
			tight.content_margin_right = LothalTheme.SPACE_2
			tight.content_margin_top = 2
			tight.content_margin_bottom = 2
			control.add_theme_stylebox_override(state, tight)


## The room's own ground. Opaque, and a shade off the canvas so the drawing still reads as a surface
## sitting on a bench rather than as the bench itself.
##
## A FLOOR, NOT A PANEL — fill only. This used to carry a 1 px border and a radius-6 corner, which
## put a rounded outline immediately inside the rounded outline of every cluster floating over it:
## two concentric boxes a few pixels apart, which the eye reads as a rendering fault rather than as
## depth. Every themed panel now draws zero border for exactly that reason, and the room floor is
## the same argument one level out. The radius went with it: 6 was off the 10/7/5 scale, and a
## full-rect backdrop has no visible corner to round anyway.
##
## Deliberately identical to `propulsion_workbench.gd`'s `_backdrop_stylebox` — two rooms standing
## on two different floors is a difference a builder notices and cannot explain.
static func _backdrop_stylebox() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = LothalTheme.SURFACE_BASE
	return box


# ---------------------------------------------------------------------------
# Files
# ---------------------------------------------------------------------------

## What the room opens on: a quad X at a sensible size.
##
## A GENERATED LAYOUT, NOT A CATALOG PRODUCT, and that is the change this version of the room is
## built around. Opening on somebody's 5" freestyle frame put a vendor, a published mass and an
## inch size on screen in front of a builder who has not chosen any of those, and invited them to
## edit a product rather than design a part. A Quad X at 110 mm is the same amount of geometry to
## look at and makes no claim about anything: it is a starting point, and every number on it is a
## number they can move.
##
## `frame` is still accepted, and still used when it is non-empty, because Lab hands the room the
## frame currently fitted to the build and starting from what you were just looking at is worth
## keeping. It opens as a copy: the moment you move an outline it is no longer the product the
## vendor published.
func start_from(frame: Dictionary) -> void:
	_source_frame = frame
	if frame.is_empty():
		_open(FrameLayouts.build("quad_x"), "Quad X, 110 mm arms. Everything on the right is yours to move.")
		return
	var preset := AirframeDocument.from_catalog_frame(frame)
	_open(FrameLibrary.duplicate_of(preset, "%s (copy)" % preset.name),
		"Started from %s — a copy, so the catalogue's mass figure is not carried over." % preset.name)


## Opens on THE FITTED FRAME'S OWN DOCUMENT — the object Lab holds, not a copy — so an edit here
## is an edit to the frame the Airframe rows read and the aircraft flies (FittedFrame). This is the
## Lab dock's route in; `start_from` above remains for the room on its own (and its tests).
##
## Why not a copy, when `start_from` insists on one: `start_from` guards the CATALOGUE against a
## builder's edits living in the app's own data. Lab's document is already generated per session
## from the catalogue entry, so editing it in place touches nothing shipped, and it is the only way
## the rows and the designer can be describing one frame rather than two.
func open_fitted(frame: Dictionary, document: AirframeDocument) -> void:
	if document == null:
		return
	_source_frame = frame
	_open(document, "The fitted %s." % RowFacts.display_name(document.name))


## The design's history is the room's while the Shape tab edits the frame that flies.
func _design_owns() -> bool:
	return outside_owns.is_valid() and bool(outside_owns.call())


## Greys Undo and Redo out when there is nothing to step: no edit on the canvas and nothing the design holds either.
func refresh_history_buttons() -> void:
	if _undo_button == null or editor == null:
		return
	var out_undo: bool = outside_can_undo.is_valid() and bool(outside_can_undo.call())
	var out_redo: bool = outside_can_redo.is_valid() and bool(outside_can_redo.call())
	_undo_button.disabled = not (editor.history.can_undo() or out_undo)
	_redo_button.disabled = not (editor.history.can_redo() or out_redo)


## THE ONE UNDO. The toolbar's Undo, Ctrl/Cmd-Z on the canvas and the Design Space's own Ctrl/Cmd-Z (while this tab is in front) all
## land here, so they cannot disagree. On the frame that flies the design's history is the room's history (every canvas step was
## handed over as one step of it, `FrameShapeTab.flush`) and the canvas follows it; on any other frame the canvas's own steps.
## True when a step was taken.
func undo_edit() -> bool:
	editor.end_nudge_run()   # pressing Undo or Redo (even with nothing to step) ends a run of nudges, as any other key does
	if _design_owns() and outside_undo.is_valid() and bool(outside_undo.call()):
		return true
	if editor.history.can_undo():
		_stepping = true
		editor.undo()
		_stepping = false
		say("Undid: %s" % editor.history.last_step_name)
		return true
	_say_nothing("undo")
	return false


func redo_edit() -> bool:
	editor.end_nudge_run()
	if _design_owns() and outside_redo.is_valid() and bool(outside_redo.call()):
		return true
	if editor.history.can_redo():
		_stepping = true
		editor.redo()
		_stepping = false
		say("Redid: %s" % editor.history.last_step_name)
		return true
	_say_nothing("redo")
	return false


## Replaces the canvas with a document the design changed from outside (history cleared: the design's history is the one that
## holds that edit). Same frame, so the zoom stays.
func reopen_from_design(document: AirframeDocument, status: String) -> void:
	_open(document, status)


## One frame edit through the command layer (the same ops MCP runs) on the OPEN document, in place; the room keeps its
## own undo (`editor.history`) and its own Save.
func _run_op(op_name: String, args: Dictionary = {}) -> Dictionary:
	var ctx := OpCtx.for_session(null, catalog)
	ctx.frame_doc = editor.document
	ctx.frame_persist = false
	if build_source.is_valid() and op_name.begins_with("export"):
		ctx.build = build_source.call()
	return Ops.run(op_name, ctx, args)


## A new document from the command layer (not saved: the room holds it until Save).
func _new_document(args: Dictionary) -> AirframeDocument:
	var ctx := OpCtx.for_session(null, catalog)
	ctx.frame_persist = false
	var made := Ops.run("frame_new", ctx, args)
	return made["_document"] if made["ok"] else null


func _on_new() -> void:
	_replace_frame(_new_document({}),
		"New frame. Pick a layout on the left, or add a plate. Undo brings the previous one back.")
	new_frame_made.emit()


func _on_layout_chosen(layout_id: String) -> void:
	var entry := FrameLayouts.template(layout_id)
	_replace_frame(_new_document({"layout": layout_id}),
		"%s — %d arms, %d motors. A new drawing: your frame on the drone is not changed. Undo brings the previous one back." % [
			str(entry.get("name", layout_id)), (entry.get("arms", []) as Array).size(),
			(entry.get("arms", []) as Array).size() * int(entry.get("motors_per_arm", 1))])
	layout_picked.emit(layout_id)


func _on_saved_frame_chosen(path: String) -> void:
	var document := FrameLibrary.load_frame(path)
	_replace_frame(document, "Opened %s. Undo brings the previous frame back." % RowFacts.display_name(document.name))


## Puts another frame on the canvas as ONE Undo step: the frame being left is recorded first (whole, as a snapshot), so
## Undo restores it exactly. A layout picture, New and an opened file all land here; they used to clear the history and the
## old frame was only reachable by leaving the sheet and coming back.
func _replace_frame(document: AirframeDocument, status: String) -> void:
	if document == null:
		return
	if editor.document != null:
		editor.history.record(editor.document, "replace the frame")
	_open(document, status, true)


## Opens a document into every part of the room at once. One function, because a room where the
## canvas, the controls and the numbers are pointed at a new frame by three separate call sites is
## a room where one of them eventually is not.
func _open(document: AirframeDocument, status: String, keep_history := false) -> void:
	_opening = true
	editor.open(document, keep_history)
	_opening = false
	_selected_plate = -1
	controls.show_document(document)
	numbers.show_document(document)
	numbers.show_catalogue(_source_frame)   # the vendor sheet beside the computed tabs; {} says why there is none
	if view_3d.visible:
		view_3d.show_document(document, _source_frame)
	_set_status(status)
	refresh_history_buttons()


## The Open menu, rebuilt each time it is shown: the builder's own frames first, then the catalog
## presets as starting points. Rebuilt rather than cached because the library is a directory of
## files, and a menu built at startup would not know about a frame saved five minutes ago.
func _refresh_open_menu() -> void:
	var popup := _open_button.get_popup()
	popup.clear()
	var index := 0
	var mine := FrameLibrary.entries()
	if not mine.is_empty():
		popup.add_separator("Your frames")
		for entry in mine:
			popup.add_item("%s  (%d plates)" % [entry["name"], entry["plates"]], index)
			popup.set_item_metadata(popup.get_item_index(index), entry["path"])
			index += 1
	popup.add_separator("Start from a catalog frame")
	for frame in catalog.list_category("frame"):
		popup.add_item(str(frame.get("name", "?")), index)
		popup.set_item_metadata(popup.get_item_index(index), frame)
		index += 1


func _on_open_chosen(id: int) -> void:
	var popup := _open_button.get_popup()
	var metadata: Variant = popup.get_item_metadata(popup.get_item_index(id))
	if metadata is String:
		_on_saved_frame_chosen(metadata as String)
		return
	if metadata is Dictionary:
		# A PRESET OPENS AS A COPY. Editing one in place would mean a builder's changes lived in the
		# app's own catalog and vanished on update.
		var preset := AirframeDocument.from_catalog_frame(metadata as Dictionary)
		_open(FrameLibrary.duplicate_of(preset, "%s (copy)" % preset.name),
			"Started from %s. It is a copy — the catalogue's mass figure is not carried over." % preset.name)


func _on_save() -> void:
	if editor.document == null:
		return
	if bool(_run_op("frame_save")["ok"]):
		shelf.refresh_saved()
		_set_status("Saved %s on this computer. To open it again: Shape, Open, then Your frames. It is not in the 3D view's Parts list." % RowFacts.display_name(editor.document.name))
	else:
		# Said out loud. A save that failed silently would let somebody close the app believing an
		# evening's drawing was on disk.
		_set_status("Could not save %s: check disk permissions." % RowFacts.display_name(editor.document.name))


func _on_duplicate() -> void:
	if editor.document == null:
		return
	_open(FrameLibrary.duplicate_of(editor.document, "%s (copy)" % editor.document.name),
		"Duplicated. This copy has no vendor figures.")


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------

## Writes one of the five exports and shows the builder where it went.
##
## The folder is opened rather than a path being printed, because a file you cannot find has not
## been exported. On a headless run `OS.shell_open` does nothing and the status line still names
## the path, which is why the path is in the message as well.
func _on_export_chosen(id: int) -> void:
	if id >= BIT_MENU_ID and id < BIT_MENU_ID + BITS.size():
		set_cutting_bit(float(BITS[id - BIT_MENU_ID]["mm"]))
		return
	if id == ROUND_CORNERS_MENU_ID:
		round_tight_corners()
		return
	if id == COUNTERSINK_MENU_ID:
		toggle_countersinks()
		return
	if editor.document == null or id < 0 or id >= EXPORTS.size():
		return
	var spec: Dictionary = EXPORTS[id]
	DirAccess.make_dir_recursive_absolute(EXPORT_DIRECTORY)
	if str(spec["layout"]) == FrameExport.LAYOUT_PARTS:
		_export_parts()
		return
	var path := "%s/%s.%s" % [EXPORT_DIRECTORY,
		_safe_file_name(editor.document.name), str(spec["extension"])]
	if str(spec["layout"]) == FrameExport.LAYOUT_NEST and str(spec["extension"]) == "svg":
		path = "%s/%s-cut.svg" % [EXPORT_DIRECTORY, _safe_file_name(editor.document.name)]
	if str(spec["extension"]) == "html":
		path = "%s/%s-build-sheet.html" % [EXPORT_DIRECTORY, _safe_file_name(editor.document.name)]
	var done := _run_op("export_frame", {"path": path, "layout": str(spec["layout"])})
	if not done["ok"]:
		_set_status("COULD NOT WRITE %s." % path)
		return
	_set_status("Wrote %s — %s" % [ProjectSettings.globalize_path(path), str(spec["label"])])
	if open_in_desktop:
		OS.shell_open(ProjectSettings.globalize_path(EXPORT_DIRECTORY))


## "Printable parts": one STL per part into its own folder. A part that is not a closed solid is
## refused by `StlWriter` and NAMED in the status line rather than written.
func _export_parts() -> void:
	var base := _safe_file_name(editor.document.name)
	var directory := "%s/%s-parts" % [EXPORT_DIRECTORY, base]
	var done := _run_op("export_frame_parts", {"dir": directory, "base_name": base})
	if not done["ok"]:
		_set_status(String(done["error"]))
	elif not (done["refused"] as Array).is_empty():
		_set_status("REFUSED %d of %d parts: %s" % [(done["refused"] as Array).size(), int(done["parts"]),
			"; ".join(PackedStringArray(done["refused"]))])
	else:
		_set_status("Wrote %d printable parts to %s" % [int(done["parts"]),
			ProjectSettings.globalize_path(directory)])
	if open_in_desktop:
		OS.shell_open(ProjectSettings.globalize_path(directory))


## Sets the cutting bit the ready-to-cut check and the export notes assume (G3). One undo step.
func set_cutting_bit(diameter_mm: float) -> bool:
	if editor.document == null or diameter_mm <= 0.0:
		return false
	editor.history.record(editor.document, "set the cutting bit")
	_run_op("frame_set_cutting_bit", {"diameter_mm": diameter_mm})
	_on_document_edited(editor.document)
	_set_status("Cutting bit set to %.2f mm — the corner and gap checks now assume it." % diameter_mm)
	return true


## Rounds every inside corner the bit cannot follow, on every plate, to the bit's radius — the fillet
## the router leaves anyway, drawn so the mass and the export describe the part that comes back. One
## undo step, and none if there was nothing to round. Returns how many corners were rounded.
func round_tight_corners() -> int:
	if editor.document == null:
		return 0
	var before := editor.document.to_dictionary()
	var done := _run_op("frame_round_corners")
	if not done["ok"]:
		_set_status(String(done["error"]))
		return 0
	var rounded := int(done["rounded"])
	editor.history.record(AirframeDocument.from_dictionary(before), "round tight corners")
	_on_document_edited(editor.document)
	_set_status("Rounded %d inside corner%s to %.2f mm." % [rounded, "" if rounded == 1 else "s",
		editor.document.cutting_bit_mm * 0.5])
	return rounded


## Writes one weight-saver suggestion into the document, as the editor's own pockets, after the user pressed Apply. One undo step,
## recorded exactly as `round_tight_corners` records its own. False (and nothing changed) when any plate refused it.
## The status after Apply: the plates the slot went into, by the arm group's own name (never "every front left arm").
static func weight_saver_applied_text(sg: Dictionary) -> String:
	var n := int(sg["count"])
	return "Cut the same slot into %d arm plate%s (the %s arm and the arms like it), saving %.2f g. Undo takes it back." % [n, "" if n == 1 else "s", str(sg["arm"]), float(sg["grams"])]


func apply_weight_saver(sg: Dictionary) -> bool:
	if editor.document == null:
		return false
	var before := editor.document.to_dictionary()
	if not WeightSaver.apply(editor.document, sg):
		_set_status("The cutout could not be added; the frame is as it was.")
		return false
	if WeightSaverBlock.plant != "apply_no_history":
		editor.history.record(AirframeDocument.from_dictionary(before), "add a weight-saver cutout")
	if weight_saver != null:
		weight_saver.set_preview(0)
	_on_document_edited(editor.document)
	_set_status(weight_saver_applied_text(sg))
	return true


## Countersinks the selected plate's round screw holes, or clears them if any already are. Returns how
## many holes changed.
func toggle_countersinks() -> int:
	if editor.document == null or _selected_plate < 0 \
			or _selected_plate >= editor.document.plates.size():
		_set_status("Select the plate whose screw holes are countersunk first.")
		return 0
	var plate: Dictionary = editor.document.plates[_selected_plate]
	var any := not (plate.get(AirframeDocument.PLATE_COUNTERSUNK_HOLES, []) as Array).is_empty()
	editor.history.record(editor.document, "countersink holes")
	var changed := int(_run_op("frame_toggle_countersinks", {"plate": _selected_plate})["changed"])
	_on_document_edited(editor.document)
	_set_status("%s %d screw hole%s on this plate — marked on the DXF's _COUNTERSINK layer." % [
		"Cleared the countersink on" if any else "Countersunk", changed, "" if changed == 1 else "s"])
	return changed


func _refresh_bit_checks() -> void:
	var popup := _export_button.get_popup()
	var bit := editor.document.cutting_bit_mm if editor.document != null \
		else AirframeDocument.DEFAULT_CUTTING_BIT_MM
	for index in BITS.size():
		var item := popup.get_item_index(BIT_MENU_ID + index)
		if item >= 0:
			popup.set_item_checked(item, absf(float(BITS[index]["mm"]) - bit) < 1e-4)


## A frame name as a file name. Same rule as `FrameLibrary._safe`: anything that is not a letter, a
## digit or a dash becomes an underscore, so a frame called `5" X / v2` still lands on disk.
static func _safe_file_name(text: String) -> String:
	var out := ""
	for index in text.length():
		var character := text[index]
		out += character if character.is_valid_identifier() or character.is_valid_int() \
			or character == "-" else "_"
	return "frame" if out.is_empty() else out


# ---------------------------------------------------------------------------
# Import
# ---------------------------------------------------------------------------

## The picker. Built on first use rather than in `_init`, because a `FileDialog` is a window and a
## room that constructs one at startup pays for it in every headless test that never opens a file.
func _on_import() -> void:
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		# ACCESS_FILESYSTEM, not ACCESS_RESOURCES: the file a builder wants is on their disk, in
		# whatever folder their drawing program saves to, and a dialog rooted at res:// can never
		# reach it.
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.use_native_dialog = true
		_import_dialog.add_filter("*.svg,*.dxf", "Outlines (SVG, DXF)")
		_import_dialog.add_filter("*.svg", "SVG")
		_import_dialog.add_filter("*.dxf", "DXF")
		_import_dialog.file_selected.connect(import_file)
		add_child(_import_dialog)
	_import_dialog.popup_centered_ratio(0.7)


## Reads a file into the open frame. Public and path-taking so the whole import path is testable
## without a dialog — the dialog's only job is to choose the string this takes.
##
## ATOMIC. A file that cannot be read leaves the document untouched and says why on the status
## line: `FrameImport` returns either every loop or none, and the history entry below is recorded
## only once the read has already succeeded, so a refused import cannot leave an undo step that
## undoes nothing.
func import_file(path: String) -> bool:
	if editor.document == null:
		_open(_new_document({"name": path.get_file().get_basename()}), "")
	var before := editor.document.to_dictionary()
	var added := _run_op("frame_import", {"path": path})
	if not added["ok"]:
		_set_status(String(added["error"]))
		return false
	editor.history.record(AirframeDocument.from_dictionary(before), "import a drawing")

	_select(int(added["first_plate"]))
	# An imported outline is a drawing, whatever the frame was before it: the layout sliders cannot
	# regenerate a shape somebody drew elsewhere, and leaving them live would let one drag throw the
	# imported geometry away (the op clears the generated tag).
	_on_document_edited(editor.document)
	editor.fit_to_document()
	var result := {"note": added["note"]}
	added["count"] = added["imported"]
	var span := Vector2(added["span_mm"][0], added["span_mm"][1])
	# The SPAN IS IN THE MESSAGE, always. It is the one number that catches a unit mistake, and a
	# builder who sees 118 mm where they drew 90 knows in a second — which is the whole reason
	# `FrameImport` reports what it assumed rather than assuming quietly.
	_set_status("Imported %d plate%s from %s — %.1f × %.1f mm. %s" % [
		int(added["count"]), "" if int(added["count"]) == 1 else "s", path.get_file(),
		span.x, span.y, str(result["note"])])
	return true


# ---------------------------------------------------------------------------
# Print
# ---------------------------------------------------------------------------

## Writes the 1:1 sheet and hands it to whatever opens SVGs on this machine.
##
## THE FILE, not the folder Export opens. Godot has no print dialog of its own and cannot get one,
## so the honest maximum is to open the sheet in the viewer that does have one — the builder is
## then one Cmd-P away, rather than in a folder hunting for a file whose name they must recognise.
##
## The message names the two things that ruin a 1:1 print, because both are one click away in every
## print dialog there is: a scale other than 100%, and "fit to page", which silently rescales the
## sheet by a few percent and produces a plate that is wrong by a millimetre across a 5" frame.
func _on_print() -> void:
	if editor.document == null:
		return
	DirAccess.make_dir_recursive_absolute(EXPORT_DIRECTORY)
	var path := "%s/%s.svg" % [EXPORT_DIRECTORY, _safe_file_name(editor.document.name)]
	if not _run_op("export_frame", {"path": path, "layout": FrameExport.LAYOUT_ASSEMBLY})["ok"]:
		_set_status("COULD NOT WRITE %s." % path)
		return
	var absolute := ProjectSettings.globalize_path(path)
	if open_in_desktop:
		OS.shell_open(absolute)
	_set_status("Opened %s — print at 100%%, not \"fit to page\", then check the 50 mm bar." %
		absolute)


# ---------------------------------------------------------------------------
# Edits
# ---------------------------------------------------------------------------

func _on_add_plate() -> void:
	editor.history.record(editor.document, "add a plate")
	var index := int(_run_op("frame_add_plate")["plate"])
	_select(index)
	_on_document_edited(editor.document)
	_set_status("Added a %.0f mm plate. Size it on the right, or drag its corners." % NEW_PLATE_MM)


func _on_add_arm() -> void:
	editor.history.record(editor.document, "add an arm")
	# Added on the 45 degree diagonal, which is where the first arm of an X goes, and then mirrored.
	# Starting anywhere else would make the common case two steps.
	var done := _run_op("frame_add_arm")
	var index := int(done["plate"])
	_select(index)
	_on_document_edited(editor.document)
	var angle := roundi(float(done.get("angle_deg", 45.0)))
	if bool(done.get("overlaps", false)):
		# Warned, not blocked: a second arm on the same bearing is a thing somebody might want to move next.
		_set_status("Added an arm, but it lies right on top of one that is already at %d°. Drag it aside, or undo." % angle)
	elif angle != 45:
		_set_status("Added an arm with a motor at its tip, at %d° where there was room." % angle)
	else:
		_set_status("Added an arm with a motor at its tip. Mirror it to make a ring.")


## "Add arm bolts": the bolts `JointStrength.propose_arm_bolts` places, drawn as matching holes in each arm and the plate that holds it, and a screw
## each. Only when pressed. One undo step; the status line says the count and what the mass did. True when it added any.
func add_arm_bolts() -> bool:
	if editor.document == null:
		return false
	var trial := AirframeDocument.from_dictionary(editor.document.to_dictionary())
	var probe := JointStrength.add_arm_bolts(trial)
	if not bool(probe["ok"]):
		_set_status(str(probe["reason"]))
		return false
	var before := AirframeProperties.compute(editor.document, AirframePanel.materials()).total_mass_g()
	editor.history.record(editor.document, "add arm bolts")
	var done := JointStrength.add_arm_bolts(editor.document)
	mark_hand_edited()
	_on_document_edited(editor.document)
	var after := AirframeProperties.compute(editor.document, AirframePanel.materials()).total_mass_g()
	_set_status(mass_words(int(done["bolts"]), before, after, _flown_mass_after()))
	return true


## What the frame that FLIES weighs after the edit (the weighed catalogue mass moved by what was drawn), or -1 where this drawing is not the frame that flies.
func _flown_mass_after() -> float:
	if not numbers.flown_frame.is_valid() or editor.document == null:
		return -1.0
	var flown: Dictionary = numbers.flown_frame.call(editor.document)
	return float(flown.get("mass_g", -1.0)) if not flown.is_empty() else -1.0


## The status after "Add arm bolts": each mass says what it counts. The drawn figure is the plates as drawn, holes and screws; the flown
## one is the catalogue's weighed mass moved by the same change.
static func mass_words(bolts: int, before_g: float, after_g: float, flown_g: float) -> String:
	var text := "Added %d arm bolts: a matching hole in each arm and the plate that holds it, and a screw each. The drawn plates, holes and screws weigh %.2f g, up %+.2f g from %.2f g: the holes' material taken out, the screws added (derived from steel density and the screw's size: no weighed screw is on file; the nut is not counted)." % [
		bolts, after_g, after_g - before_g, before_g]
	if flown_g > 0.0:
		text += " The frame that flies weighs %.1f g: the weighed catalogue mass plus that change." % flown_g
	return text


## An M3 standoff and its two screws, on the selected plate.
##
## ON THE SELECTED PLATE, at its centroid, and at that plate's own height in the stack. A standoff
## dropped at the origin at z=0 regardless of what is selected would be right for the one frame
## whose centre plate is at the origin and wrong for every arm, every side plate, and every frame
## drawn off-centre — and wrong in a way that reads as correct, because the Fasteners tab would show
## a perfectly plausible joint through nothing.
func _on_add_hardware() -> void:
	if editor.document == null:
		return
	editor.history.record(editor.document, "add hardware")
	var length := float(FrameLayouts.DEFAULTS["standoff_len_mm"])
	var args := {}
	if _selected_plate >= 0:
		args["plate"] = _selected_plate
	if not _run_op("frame_add_hardware", args)["ok"]:
		_set_status("Could not add hardware to this frame.")
		return
	_on_document_edited(editor.document)
	_set_status("Added an M3 standoff, %.0f mm, and its two screws. " % length +
		"Length and thread are on the Hardware tab.")


## A motor and the four holes it bolts through, cut into the selected plate.
##
## Placed at the arm's TIP when the selected plate is an arm and at the plate's centroid otherwise,
## and rotated to the arm's own bearing: a motor is bolted square to the arm it sits on, and a
## pattern left axis-aligned on a 45 degree arm puts two of its four holes nearer the edge than the
## other two for no reason the builder chose.
func _on_add_motor_mount() -> void:
	if editor.document == null:
		return
	if _selected_plate < 0:
		# Named rather than silently ignored: the button did nothing, and a builder who is not told
		# why presses it three more times.
		_set_status("Select the plate the motor bolts to first.")
		return
	editor.history.record(editor.document, "add a motor mount")
	var pitch := float(FrameLayouts.DEFAULTS["motor_pitch_mm"])
	var done := _run_op("frame_add_motor_mount", {"plate": _selected_plate})
	if not done["ok"]:
		_set_status(String(done["error"]))
		return
	_on_document_edited(editor.document)
	var balance := FrameEdits.spin_balance(editor.document)
	var text := "Added a motor on a %.0f×%.0f pattern. %s" % [pitch, pitch,
		"Spins balance." if is_zero_approx(balance) else
		"Spins are off by %.0f — the count cannot balance until it is even." % absf(balance)]
	if bool(done.get("stacked", false)):
		# Warned, not blocked: the motor is added, and the builder is told it is not where it looks.
		text = "Added a motor, but there was already one in exactly this spot, so the two sit on top of each other. Drag one away, or undo."
	_set_status(text)


## The stack pattern the picker beside "+ Stack mount" has chosen, by name.
func stack_pattern() -> String:
	var index := stack_picker.selected if stack_picker != null else -1
	if index < 0 or index >= AirframeDocument.STACK_MOUNT_PATTERNS.size():
		return "30.5x30.5"
	return str(AirframeDocument.STACK_MOUNT_PATTERNS[index])


## "30.5×30.5 M3": a pattern as the picker shows it, the thread spelled out — the bare "25.5x25.5"
## is an M2 stack, and a builder holding M3 screws needs to see that before they cut.
static func stack_pattern_label(pattern: String) -> String:
	var spec := AirframeDocument.stack_mount_spec(pattern)
	if spec.is_empty():
		return pattern
	var pitch := "%s" % _trim_mm(float(spec["pitch_mm"]))
	return "%s×%s M%s" % [pitch, pitch, _trim_mm(float(spec["thread_d_mm"]))]


static func _trim_mm(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")


## Cuts a stack mount by name into the selected plate, centred on it — one undo step, or nothing.
##
## THE FIT IS ASKED BEFORE THE HISTORY IS RECORDED. `_on_add_motor_mount` records first and then
## finds the pattern does not fit, which leaves an undo step that undoes nothing; here a refused add
## changes neither the frame nor the undo stack. Returns whether the holes were cut.
func add_stack_mount(pattern: String) -> bool:
	if editor.document == null:
		return false
	var label := stack_pattern_label(pattern)
	if _selected_plate < 0 or _selected_plate >= editor.document.plates.size():
		_set_status("Select the plate the stack bolts to first.")
		return false
	var plate: Dictionary = editor.document.plates[_selected_plate]
	if AirframeDocument.is_upright(plate):
		_set_status("A stack bolts to a flat plate, not to an upright side plate.")
		return false
	var centre := PolygonProps.centroid(AirframeDocument.plate_outline(plate))
	if not FrameEdits.stack_mount_fits(editor.document, _selected_plate, centre, pattern):
		_set_status("A %s stack pattern does not fit inside that plate." % label)
		return false
	if FrameEdits.stack_mount_collides(editor.document, _selected_plate, centre, pattern):
		_set_status("That plate already has holes where a %s stack goes (the standoffs). Nothing was cut." % label)
		return false
	editor.history.record(editor.document, "add a stack mount")
	_run_op("frame_add_stack_mount", {"plate": _selected_plate, "pattern": pattern})
	_on_document_edited(editor.document)
	var spec := AirframeDocument.stack_mount_spec(pattern)
	_set_status("Cut a %s stack mount: four %s mm holes, checked for edge distance." % [
		label, _trim_mm(float(spec["hole_d_mm"]))])
	return true


## The camera class the picker beside "+ Camera cage" has chosen, by `CameraCage.SIZES` id.
func cage_size() -> String:
	var index := cage_picker.selected if cage_picker != null else -1
	if index < 0 or index >= CameraCage.SIZES.size():
		return "micro"
	return str(CameraCage.SIZES[index]["id"])


## Cuts a camera cage for one camera class — two upright side plates on the camera bay — as ONE undo
## step. Needs no selection: the cage seats itself on the bottom plate's front edge. Returns whether
## the plates were added.
func add_camera_cage(size_id: String) -> bool:
	if editor.document == null:
		return false
	var width := CameraCage.size_width_mm(size_id, catalog)
	if width <= 0.0:
		_set_status("No camera class called %s." % size_id)
		return false
	editor.history.record(editor.document, "add a camera cage")
	var done := _run_op("frame_add_camera_cage", {"size": size_id})
	if not done["ok"]:
		return false
	var added: Array = done["plates_added"]
	_select(int(added[0]))
	_on_document_edited(editor.document)
	_set_status("Added a camera cage for a %s mm camera: two upright side plates %s mm apart, M2 pivot and a %d–%d° tilt slot." % [
		_trim_mm(width), _trim_mm(width), int(CameraCage.TILT_MIN_DEG), int(CameraCage.TILT_MAX_DEG)])
	return true


## Copies the selected plate on top of itself, offset enough to grab.
##
## OFFSET, not in place. A duplicate that lands exactly on its original is invisible, un-selectable
## and indistinguishable from nothing having happened — and the builder's next click picks the copy
## while they believe they have the original.
func _on_duplicate_plate() -> void:
	if _selected_plate < 0 or editor.document == null:
		return
	editor.history.record(editor.document, "duplicate a plate")
	var index := int(_run_op("frame_duplicate_plate", {"plate": _selected_plate})["plate"])
	_select(index)
	_on_document_edited(editor.document)
	_set_status("Copied the plate. Drag it, or set its height on the right.")


## Repeats the selected arm around the origin, once per arm the frame's layout calls for.
##
## The count comes from the layout when there is one and defaults to four when there is not, rather
## than always being four: a builder drawing a hexacopter pressed "Mirror ×4" and got a six-arm
## frame with four arms in it, which is a shape nothing warns about because every individual part
## of it is fine.
func _on_replicate() -> void:
	if _selected_plate < 0:
		_set_status("Select an arm first, then mirror it.")
		return
	editor.history.record(editor.document, "replicate a plate")
	var count := int(_run_op("frame_replicate_arm", {"plate": _selected_plate})["count"])
	_on_document_edited(editor.document)
	_set_status("Repeated %d ways around the origin." % count)


## Deletes whatever is selected — a plate, and the motor standing on its tip.
##
## THE MOTOR GOES WITH THE ARM. Leaving it behind gives a frame with a motor hanging in mid-air at
## the end of an arm that no longer exists: `ControlEffectiveness` still counts it, the mixer still
## drives it, and the aircraft flies on thrust applied to nothing.
## A bolt picked on the canvas: said once, with what it can do.
func _on_bolt_selected(bolt: Dictionary) -> void:
	if bolt.is_empty() or editor.document == null:
		return
	var plate: Dictionary = editor.document.plates[int(bolt["arm"])]
	_set_status("Bolt M%s on %s picked, with the plate that holds it. Drag it or use the arrow keys (Shift for bigger steps) to move both holes together; Delete removes it." % [
		FrameHardware._trim(float(bolt["thread_d_mm"])), FrameHardware.arm_name(editor.document, plate)])


func _on_delete() -> void:
	if not editor.selected_bolt.is_empty():
		var thread := FrameHardware._trim(float(editor.selected_bolt["thread_d_mm"]))
		if editor.delete_selected_bolt():
			_set_status("Deleted the M%s bolt: both its holes and its screw. Undo brings it back." % thread)
		return
	if _selected_plate < 0 or editor.document == null:
		return
	editor.history.record(editor.document, "delete a plate")
	_run_op("frame_delete_plate", {"plate": _selected_plate})
	_select(-1)
	_on_document_edited(editor.document)
	_set_status("Deleted a plate.")


# ---------------------------------------------------------------------------
# Keeping the room in step
# ---------------------------------------------------------------------------

## The one place an edit is published. Everything in the room hangs off this, and every edit —
## a dragged vertex, a typed number, a 3D move — arrives here.
##
## A HAND EDIT CLEARS THE GENERATED TAG. The layout sliders regenerate arms from parameters, which
## is exactly right until somebody has drawn a swept front end onto one of them: from then on there
## is no single "arm length" to set, and a slider that regenerated would silently throw the drawing
## away. Clearing the tag hides those sliders, which is the honest outcome — the frame stopped
## being a layout the moment it became a drawing.
func _on_document_edited(document: AirframeDocument) -> void:
	editor.refresh_crossings()
	var problem := editor.problem_text()
	if problem != "":
		_set_status(problem)
		_status_special = true
	elif _status_special:
		_status_special = false
		_set_status("")
	# A bolt hole deleted or dragged takes its screw (and its mass) with it.
	JointStrength.sync_arm_bolt_screws(document)
	editor.queue_redraw()
	numbers.show_document(document)
	controls.show_document(document, _selected_plate, controls.selected_motor)
	_refresh_zoom_label()
	# The 3D view is rebuilt only while it is the view you are looking at: extruding every plate on
	# every mouse motion of a drag is a full mesh rebuild per frame for a picture nobody is at.
	if view_3d.visible:
		view_3d.show_document(document, _source_frame)
	refresh_history_buttons()
	if weight_saver != null:
		weight_saver.note_document_changed()
	document_changed.emit(document)


## Marks the open document as hand-drawn rather than generated. Called by the canvas, not by the
## controls column, which is what keeps the layout sliders working while they are the thing being
## dragged.
func mark_hand_edited() -> void:
	if editor.document != null and FrameLayouts.layout_id_of(editor.document) != "":
		editor.document.revision = "drawn"


## An edit that arrived from the canvas: the same publication as any other, plus the note that this
## frame is now a drawing rather than a set of layout parameters.
func _on_canvas_edited(document: AirframeDocument) -> void:
	if not _opening and not _stepping:
		mark_hand_edited()
	_on_document_edited(document)


func _on_selection_changed(plate_index: int) -> void:
	_select(plate_index)
	controls.show_document(editor.document, _selected_plate, -1)


## A plate moved in the 3D view: the same edit the plan canvas makes, arriving from the other view.
func _on_3d_drag(plate_index: int, delta_mm: Vector2, delta_z_mm: float) -> void:
	if editor.document == null:
		return
	if not is_zero_approx(delta_z_mm):
		var plate: Dictionary = editor.document.plates[plate_index]
		OpsFrame.run_live("frame_set_plate_height", editor.document, {"plate": plate_index,
			"z_mm": AirframeDocument.plate_z_mm(plate) + delta_z_mm})
	if delta_mm != Vector2.ZERO:
		OpsFrame.run_live("frame_move_plate", editor.document, {"plate": plate_index, "dx_mm": delta_mm.x, "dy_mm": delta_mm.y})
	mark_hand_edited()
	_on_document_edited(editor.document)


func _select(plate_index: int) -> void:
	_selected_plate = plate_index
	editor.selected_plate = plate_index
	view_3d.selected_plate = plate_index
	editor.queue_redraw()


# ---------------------------------------------------------------------------
# The two views
# ---------------------------------------------------------------------------

## Switches between the plan you draw in and the frame you drew.
##
## BOTH VIEWS NOW HAVE HANDS, which is the change from the first version of this room. 3D used to
## be look-only, and that made the one property a plan view cannot show — height in the stack —
## the one property you could not edit where you could see it. Clicking a plate in 3D selects it,
## dragging moves it in plan, and dragging with Shift raises or lowers it.
func set_view_3d(on: bool) -> void:
	view_3d.visible = on
	editor.visible = not on
	_view_2d_button.button_pressed = not on
	_view_3d_button.button_pressed = on
	if on:
		view_3d.show_document(editor.document, _source_frame)
		view_3d.selected_plate = _selected_plate
	_refresh_zoom_label()


func showing_3d() -> bool:
	return view_3d.visible


## Fit, meaning whichever view is in front. One button rather than two, because a builder who has
## lost the drawing does not first want to work out which of two Fits they need.
func _on_fit() -> void:
	if view_3d.visible:
		view_3d.reset_view()
	else:
		editor.fit_to_document()
	_refresh_zoom_label()


func _zoom(factor: float) -> void:
	if view_3d.visible:
		view_3d.zoom_by(factor)
	else:
		editor.zoom_by(factor)
	_refresh_zoom_label()


func _refresh_zoom_label() -> void:
	if _zoom_label == null:
		return
	# Blank in 3D. The number means "times the scale Fit chose", which is a statement about a flat
	# drawing; the orbit has a camera distance instead.
	_zoom_label.text = "" if view_3d.visible else "%.1f×" % editor.zoom_ratio()


## Lines of status text the toolbar always has room for (the longest message, Add arm bolts, runs to about four at the narrowest window).
const STATUS_LINES := 4


## An Undo or Redo with no step: "Nothing to undo" / "Nothing to redo", through the design when it owns the history.
func _say_nothing(which: String) -> void:
	if _design_owns() and outside_nothing.is_valid():
		outside_nothing.call(which)
	else:
		say("Nothing to %s" % which)


var _column: VBoxContainer


func _get_minimum_size() -> Vector2:
	if _column == null:
		return Vector2.ZERO
	return _column.get_combined_minimum_size() + Vector2(2.0 * LothalTheme.SPACE_2, 2.0 * LothalTheme.SPACE_2)


## The room's status line, from outside (the Design Space names the step an Undo took there).
func say(text: String) -> void:
	_set_status(text)


func status_text() -> String:
	return _status.text


func _set_status(text: String) -> void:
	_status.text = text
	_status.tooltip_text = text
