class_name PartSheet
extends Control
## The Part sheet: one part's sheet over the Design Space, with a tab strip. The Parts drawer is the
## one place a build is edited; what used to be a room of its own (the Airframe plan editor, the
## blade designer, ...) is a tab here, built by `PartSheetTabs.build` the first time it is shown.
##
## A dimmed backdrop, one window, a bar (Back, the part's name, the tabs) and the tab's control
## filling the rest. Esc and Back close it. It edits through the DesignSpace it was opened over, so
## the undo history is the session's and survives the sheet closing.

signal closed

const MARGIN_X := 36
const MARGIN_Y := 24
## Below these sizes (points) the window keeps only MARGIN_NARROW round it (`_fit_margins`).
const NARROW_W := 1100.0
const NARROW_H := 640.0
const MARGIN_NARROW := 8

var category := ""
var ds: DesignSpace
var window: PanelContainer
## A flow, not a box: on a row of its own the tabs wrap onto a second line when even that row is narrower than them (item 22's Rules tab
## made the frame's 14 tabs wider than a 1.5x 1024x600 window).
var tab_bar: HFlowContainer
var header: PageHeader
var title_label: Label
var status_label: Label
var body: Control
var body_scroll: ScrollContainer
var tab_row: HBoxContainer
var tab_buttons := {}
var current_tab := ""
var _built := {}
## The frame's goal strip under the header (frame work item 16; null on other sheets), its Goals button, and the form while open.
var goal_strip: GoalStrip
var goals_button: Button
var goals_form: GoalsForm
var _goals_queued := false
## The part id the title and the tabs were last drawn for.
var _drawn_id := ""


func _init(p_ds: DesignSpace, p_category: String) -> void:
	ds = p_ds
	category = p_category
	name = "PartSheet"
	theme = LothalTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0.0, 0.0, 0.0, 0.96)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	window = PanelContainer.new()
	window.name = "Window"
	window.set_anchors_preset(Control.PRESET_FULL_RECT)
	window.offset_left = MARGIN_X
	window.offset_right = -MARGIN_X
	window.offset_top = MARGIN_Y
	window.offset_bottom = -MARGIN_Y
	window.add_theme_stylebox_override("panel", DsUi.panel_style())
	add_child(window)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	window.add_child(root)
	# T1: Back, one title, the tab strip, a right-aligned one-line status.
	tab_bar = HFlowContainer.new()
	tab_bar.name = "Tabs"
	tab_bar.add_theme_constant_override("h_separation", 4)
	tab_bar.add_theme_constant_override("v_separation", 4)
	header = PageHeader.new(_title(), true, tab_bar)
	header.back_pressed.connect(close)
	root.add_child(header)
	header.back_button.name = "Back"
	title_label = header.title_label
	title_label.name = "Title"
	status_label = header.status_label
	status_label.name = "Status"
	# The tab strip's own row, used when the bar is too narrow to hold Back, the title, the tabs and the status on one line (`_reflow`).
	tab_row = HBoxContainer.new()
	tab_row.name = "TabRow"
	tab_row.visible = false
	root.add_child(tab_row)
	# Item 16: every sheet carries the goal strip (the goals each tab moves) and the Goals button.
	goal_strip = GoalStrip.new()
	goal_strip.edit_button.pressed.connect(open_goals)
	root.add_child(goal_strip)
	goals_button = DsUi.button("Goals")
	goals_button.name = "Goals"
	goals_button.pressed.connect(open_goals)
	header.add_child(goals_button)
	if ds != null and ds.session != null:
		ds.session.changed.connect(_queue_goals)
		_drawn_id = _fitted_id()
		ds.session.changed.connect(_follow_part)
	# FIT AT ANY ZOOM. At 1.5x UI zoom a 1280x800 window is 853x533 points, and the sheet used to be as wide as its widest row (the bar
	# with ten tabs, 1013) and its body a bare Control that ignored its tab's size, so the tabs, the canvas and the Arms columns ran off
	# the window. The body is now a scroll (up and down) around a stack that takes the shown tab's minimum size: a tab taller than the
	# window scrolls; one that fills (the Shape canvas) fills. Nothing is meant to need sideways scrolling (the tabs reflow to the width);
	# the sideways bar is only the last resort, and it keeps a too-wide tab from pushing the whole sheet off the window.
	body_scroll = ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(body_scroll)
	body = MarginContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	body_scroll.add_child(body)
	for t in PartSheetTabs.for_category(category):
		var b := DsUi.button(String(t["label"]), true)
		b.name = "Tab_" + String(t["id"])
		var id := String(t["id"])
		b.pressed.connect(func(): show_tab(id))
		tab_bar.add_child(b)
		tab_buttons[id] = b
	resized.connect(_fit_margins)
	# The bar's widths are only right once the theme's fonts apply (in the tree), and a new title or status changes them: look again.
	header.minimum_size_changed.connect(func() -> void: _reflow.call_deferred())
	tab_bar.minimum_size_changed.connect(func() -> void: _reflow.call_deferred())


## A small window (1.5x zoom leaves 853 points of a 1280 one) gives the sheet its margins back: the Shape room's shelf, canvas and
## controls need about 780 across, and 36 a side left 753.
func _fit_margins() -> void:
	var mx := float(MARGIN_X) if size.x >= NARROW_W else float(MARGIN_NARROW)
	var my := float(MARGIN_Y) if size.y >= NARROW_H else float(MARGIN_NARROW)
	window.offset_left = mx
	window.offset_right = -mx
	window.offset_top = my
	window.offset_bottom = -my
	_reflow()


## The tabs sit on the bar while Back, the title, the tabs and the status (at its least width) fit across the window; past that they
## move to a row of their own under the bar, so the bar is never wider than the window.
func _reflow() -> void:
	# The room the window is GIVEN (the sheet less its margins), not the window's own width: that is never less than the bar's minimum,
	# so it would always say the tabs fit.
	var room := size.x - window.offset_left + window.offset_right
	var style := window.get_theme_stylebox("panel")
	if style != null:
		room -= style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	var on_bar := tab_bar.get_parent() == header
	# The flow's own minimum is its widest tab; the width the tabs need on one line is all of them plus the gaps.
	var tabs_w := 0.0
	var shown := 0
	for c in tab_bar.get_children():
		if c is Control and (c as Control).visible:
			tabs_w += (c as Control).get_combined_minimum_size().x
			shown += 1
	tabs_w += maxf(0.0, shown - 1) * tab_bar.get_theme_constant("h_separation")
	# The bar without the tabs, summed from its other children: the header's cached minimum lags the flow's changing one.
	var bar_without := 0.0
	var others := 0
	for c in header.get_children():
		if c != tab_bar and c is Control and (c as Control).visible:
			bar_without += (c as Control).get_combined_minimum_size().x
			others += 1
	bar_without += maxf(0.0, others - 1) * header.get_theme_constant("separation")
	var fits := bar_without + header.get_theme_constant("separation") + tabs_w <= room
	if fits and not on_bar:
		tab_row.remove_child(tab_bar)
		header.add_child(tab_bar)
		header.move_child(tab_bar, header.title_label.get_index() + 1)
	elif not fits and on_bar:
		header.remove_child(tab_bar)
		tab_row.add_child(tab_bar)
	# On the bar the flow keeps one line (its minimum is every tab, as the old box's was); on its own row it may wrap.
	var own := tab_bar.get_parent() == tab_row
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL if own else Control.SIZE_FILL
	tab_bar.custom_minimum_size.x = 0.0 if own else tabs_w
	tab_row.visible = tab_bar.get_parent() == tab_row


## True while the tabs have a row of their own (the bar is too narrow for them).
func tabs_on_own_row() -> bool:
	return tab_bar.get_parent() == tab_row


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY or what == NOTIFICATION_THEME_CHANGED:
		_fit_margins.call_deferred()


func _fitted_id() -> String:
	return String(ds.session.selection.get(category, ""))


## The part can change under the open sheet (undo, a swap): the title and the tabs that do not listen to the design themselves
## then show the one fitted now. Sheet and Bench are built again (a bench saves its pack's charge as it goes); Build and Cut
## refresh in place, which keeps the cutter picked on the tab; Shape opens the new frame unless its canvas holds a drawing of its
## own. Hidden Sheet, Bench and Shape tabs catch up when next shown.
func _follow_part() -> void:
	if _drawn_id == _fitted_id():
		return
	_drawn_id = _fitted_id()
	title_label.text = _title()
	if current_tab in ["sheet", "bench"] and _built.has(current_tab):
		var stale: Control = _built[current_tab]
		body.remove_child(stale)
		stale.queue_free()
		_place(current_tab, PartSheetTabs.build(category, current_tab, ds, self))
	for id in ["build", "cut"]:
		if _built.has(id):
			_built[id].refresh()
	if current_tab == "shape" and _built.has("shape"):
		_built["shape"].follow_fitted()
	if is_inside_tree():
		_reflow.call_deferred()


func _place(tab_id: String, c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.add_child(c)
	_built[tab_id] = c


func _title() -> String:
	var id := _fitted_id()
	var part: Dictionary = ds._catalog.get_part(id)
	var label := String(part.get("name", id))
	return label if label != "" else category.capitalize()


## The tab ids this sheet has, in order.
func tab_ids() -> Array:
	return tab_buttons.keys()


## Shows one tab (building it the first time). False for an id the sheet does not have.
func show_tab(tab_id: String) -> bool:
	if not tab_buttons.has(tab_id):
		return false
	# The Sheet reads the design (mass, arm, facts) when it is built, and nothing redraws it as the design changes: it is built
	# again each time it is shown, so it never shows a figure the other tabs have moved on from.
	if tab_id in ["sheet", "power"] and _built.has(tab_id):
		var stale: Control = _built[tab_id]
		_built.erase(tab_id)
		body.remove_child(stale)
		stale.queue_free()
	if tab_id != "shape":
		ds.draw_pending_frame()
	if not _built.has(tab_id):
		var c := PartSheetTabs.build(category, tab_id, ds, self)
		if c == null:
			return false
		_place(tab_id, c)
	for id in _built:
		(_built[id] as Control).visible = id == tab_id
	for id in tab_buttons:
		(tab_buttons[id] as Button).set_pressed_no_signal(id == tab_id)
	if current_tab != tab_id and ds != null and ds.has_method("clear_step_said"):
		ds.clear_step_said()   # a tab change ends what the last Undo said
	current_tab = tab_id
	# A tab that works its figures out only while it is on screen is told when it is brought to the front.
	if _built[tab_id].has_method("on_shown"):
		_built[tab_id].on_shown()
	refresh_goals()
	return true


## The goal strip worked out again for the tab on show (the app's own figures; nothing here changes the design).
func refresh_goals() -> void:
	_goals_queued = false
	if goal_strip == null or ds == null or ds.session == null:
		return
	goal_strip.refresh(ds.session, ds._catalog, ds.session.frame_targets(), current_tab)
	# The strips inside the tab's own blocks (weight saver, air block, crash view) are filled from the same session.
	if GoalStrip.plant != "blocks_unfilled":
		for s in GoalStrip.blocks_under(_built.get(current_tab)):
			(s as GoalStrip).refresh(ds.session, ds._catalog, ds.session.frame_targets(), current_tab)


func _queue_goals() -> void:
	if _goals_queued or goal_strip == null or GoalStrip.plant == "strip_stale":
		return
	_goals_queued = true
	refresh_goals.call_deferred()


## The goals form over the sheet, filled with the goals set now. Save stores them (no undo step: they are your numbers, not the
## design) and redraws the strip; Skip closes it unchanged.
func open_goals() -> GoalsForm:
	close_goals()
	goals_form = GoalsForm.new(ds.session.frame_targets())
	goals_form.saved.connect(func(record: Dictionary) -> void:
		ds.session.set_frame_targets(record)
		close_goals()
		refresh_goals())
	goals_form.skipped.connect(close_goals)
	add_child(goals_form)
	return goals_form


func close_goals() -> void:
	if goals_form != null and is_instance_valid(goals_form):
		goals_form.queue_free()
		remove_child(goals_form)
	goals_form = null


## The control of a tab already built (null if it has not been shown).
func tab(tab_id: String) -> Control:
	return _built.get(tab_id)


func set_status(text: String) -> void:
	header.set_status(text)


func close() -> void:
	hide()
	closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and (event as InputEventKey).pressed \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		if goals_form != null:
			close_goals()   # Esc on the goals form is Skip, the sheet stays
			return
		close()
