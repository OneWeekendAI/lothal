class_name FrameFiguresTab
extends BoxContainer  # not HBoxContainer: that one cannot be turned vertical, and Hardware stacks its panels when narrow
## One of the frame sheet's reading tabs: Numbers (mass from geometry, centre of gravity, inertia),
## Arms (beam, first mode, strength), Hardware (screws, standoffs, straps and the battery pad) and
## Layout (motor positions and control effectiveness). The panels are the old Setup pages' own
## classes (StructureDetails, ArmsDetails, FastenersDetails + StrapsDetails, LayoutDetails), so the
## text is the same text; what is new is that they are read off the DESIGN's frame document and
## re-render whenever the design changes, so a plate drawn on the Shape tab moves them at once.

const KINDS := {
	"numbers": ["structure"],
	"arms": ["arms"],
	"hardware": ["fasteners", "straps"],
	"layout": ["layout"],
}

var ds: DesignSpace
var kind := ""
## panel kind -> the panel node.
var panels := {}
var renders := 0
## Item 19: the grey "not calculated" block of a printed, moulded or unknown-material frame, on the first panel of this tab.
var printed_block: PrintedFrameBlock
const MIN_W := 380.0
const MAX_W := 820.0
## The widest a two-column Arms page is drawn.
const WIDE_MAX_W := 1240.0


func _init(p_ds: DesignSpace, p_kind: String) -> void:
	ds = p_ds
	kind = p_kind
	name = "FiguresTab_" + kind
	add_theme_constant_override("separation", LothalTheme.SPACE_4)
	for k in KINDS[kind]:
		var panel: Control
		match k:
			"structure": panel = StructureDetails.new()
			"arms":
				panel = ArmsDetails.new()
				# The strength map's "Show on the 3D frame" paints this Design Space.
				(panel as ArmsDetails).push_view().map_block.overlay_sink = ds.set_strength_colours
				(panel as ArmsDetails).push_view().add_arm_bolts_handler = _add_arm_bolts
				(panel as ArmsDetails).push_view().round_corners_handler = _round_corners
			"fasteners": panel = FastenersDetails.new()
			"straps": panel = StrapsDetails.new()
			"layout": panel = LayoutDetails.new()
		panel.custom_minimum_size = Vector2(380, 0)
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		# One footer and one warning list per page: the second panel of a tab (Hardware has two) leaves them to the first.
		if not panels.is_empty() and panel is AirframePanel:
			(panel as AirframePanel).set_footer_visible(false)
		panels[k] = panel
		add_child(panel)
		# A panel taller than the sheet scrolls, and the theme draws no bar, so the last rows were simply cut off with
		# nothing to say there was more: give THIS scroll a thin visible bar.
		panel.show_scroll_bar()
	printed_block = PrintedFrameBlock.new(ds, kind == "arms")
	printed_block.tab_id = kind
	(panels[panels.keys()[0]] as SpecPanel).insert_block(printed_block)
	ds.session.changed.connect(refresh)
	# The sheet's width changes with the window and the UI zoom: side by side or stacked is decided again each time.
	resized.connect(func() -> void: _fit_widths.call_deferred())
	refresh()


## The frame document these figures read: the design's own, else the fitted catalogue frame's.
##
## THE ARMS TAB IS THE EXCEPTION: while the design is unedited it reads the catalogue frame the aircraft flies (generated arms at
## the published section), with the centre plates of the shipped drawing when one ships (`FittedFrame.arm_document`), so the
## bending figures use the same free length the sim and the Shape canvas's grip mark do (`ArmClamp`). Once the design is edited
## the figures are the drawing's, and the panel's heading says so by naming the drawing.
func document() -> AirframeDocument:
	var doc := ds.session.frame_document()
	if doc != null and ds.session.frame_editable() \
			and not (kind == "arms" and ds.session.frame_edit(ds._catalog).is_empty()):
		return doc
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
	if frame.is_empty():
		return null
	return FittedFrame.arm_document(frame) if kind == "arms" else AirframeDocument.from_catalog_frame(frame)


## "Add arm bolts" on the Arms tab: through the design's own edit path (one undo step), with the mass before and after.
func _add_arm_bolts() -> Dictionary:
	var doc := ds.session.frame_document()
	var before := AirframeProperties.compute(doc, AirframePanel.materials()).total_mass_g() if doc != null else 0.0
	var res := ds.session.add_arm_bolts()
	if bool(res.get("ok", false)):
		var after := AirframeProperties.compute(ds.session.frame_document(), AirframePanel.materials()).total_mass_g()
		res["bolts"] = int(res.get("bolts", 0))
		res["mass_before_g"] = before
		res["mass_after_g"] = after
		var flown: Dictionary = ds.session.build(ds._catalog).frame
		res["mass_flown_g"] = float(flown.get("mass_g", -1.0)) if flown != null else -1.0
	return res


## "Round sharp corners" on the Arms tab (frame work item 7): rounds the sharp inside corners of the chosen body plates (all when `plates` is empty) on a COPY of the
## design's drawing and adopts the copy as ONE undo step named "Round sharp corners". Answers `{ok, rounded, reason}`; a refusal changes nothing.
func _round_corners(plates: Array) -> Dictionary:
	return BodyBlock.round_on(ds.session, plates)


## The Tests tab's "Go to" for a push row: the Arms page showing that push.
func choose_push(id: String) -> void:
	var arms := panels.get("arms") as ArmsDetails
	if arms != null:
		arms.push_view().select_case(id)


## The Tests tab's "Go to" for a joint row: the Arms page scrolled to "Bolts and holes", after the page has been laid out.
func reveal_joints() -> void:
	var arms := panels.get("arms") as ArmsDetails
	if arms == null:
		return
	arms.push_view().flush()
	_reveal_later.call_deferred(arms, 0)


func _reveal_later(arms: ArmsDetails, tries: int) -> void:
	if not is_instance_valid(arms) or not arms.is_inside_tree():
		return
	var block := arms.push_view().joints_block
	if block.size.y <= 0.0 and tries < 6:
		_reveal_later.call_deferred(arms, tries + 1)
		return
	arms.scroll_to_control(block)


## "30.0 × 1.5 mm" when the selected catalogue frame's arms are round tubes, else "".
func _tube_arm_text() -> String:
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
	var t := PartSheetTabs.tube_figure(frame.get("arm_model", {}))
	return "" if t.is_empty() else "%s mm" % t["value"]


func refresh() -> void:
	var doc := document()
	var drawn := not ds.session.frame_edit(ds._catalog).is_empty()
	var drawn_frame := not ds.session.frame_edit(ds._catalog).is_empty()
	var flown_build := ds.session.build(ds._catalog)
	var flown_g := float(flown_build.frame.get("mass_g", 0.0)) if flown_build != null else 0.0
	for k in panels:
		(panels[k] as AirframePanel).user_drawn = drawn
		if panels[k] is StructureDetails:
			(panels[k] as StructureDetails).flown_mass_g = flown_g
			var fitted_frame: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
			(panels[k] as StructureDetails).tube_arm_note = "" if drawn_frame else FittedFrame.tube_arm_text(fitted_frame)
			(panels[k] as StructureDetails).tube_arms = {} if drawn_frame else FittedFrame.tube_arm_figures(fitted_frame)
		elif panels[k] is FastenersDetails:
			(panels[k] as FastenersDetails).flown_mass_g = flown_g
			# Item 8: the Tests tab's own screw and standoff rows (one computation).
			(panels[k] as FastenersDetails).hardware_rows = FrameTestReport.hardware_rows(ds.session, ds._catalog)
			# Item 8: the motor's own screws and pad, from the build (null without one).
			if flown_build != null:
				(panels[k] as FastenersDetails).motor_screws = HardwareStrength.motor_screw_spec(flown_build)
			else:
				(panels[k] as FastenersDetails).motor_screws = null
			(panels[k] as FastenersDetails).motor_pad_mm = float(JointStrength.with_motor({}, flown_build).get("soft_mount_mm", 0.0)) if flown_build != null else 0.0
		if k == "straps":
			var build := ds.session.build(ds._catalog)
			(panels[k] as StrapsDetails).render_straps(doc, StrapsPads.figures(build, doc) if build != null else {})
		else:
			var tube := "" if drawn else _tube_arm_text()
			if panels[k] is LayoutDetails:
				# A coaxial frame has a motor above and below each arm tip: the document draws the tips, the frame says how many
				# motors stand on each. A drawn frame is its own count of motors.
				var specs: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", ""))).get("specs", {})
				(panels[k] as LayoutDetails).motors_per_arm = 1 if drawn else maxi(int(specs.get("motors_per_arm", 1)), 1)
			if panels[k] is StructureDetails:
				(panels[k] as StructureDetails).tube_arm = tube
			elif panels[k] is FastenersDetails:
				(panels[k] as FastenersDetails).tube_arm = tube
			panels[k].render(doc)
			if k == "arms":
				var fitted: Dictionary = ds._catalog.get_part(String(ds.session.selection.get("frame", "")))
				(panels[k] as ArmsDetails).render_tube(fitted, ds.session.build(ds._catalog))
	printed_block.render(doc)
	renders += 1
	# The rows are measured after they are drawn: ask again next frame, so a long value is not clipped.
	_fit_widths.call_deferred()
	if is_inside_tree():
		get_tree().create_timer(0.1).timeout.connect(_fit_widths)


## The width this tab has to fill: the part sheet's body scroll when it sits in one, else its own.
func available_width() -> float:
	var p := get_parent()
	while p != null:
		if p is ScrollContainer:
			return (p as Control).size.x
		p = p.get_parent()
	return size.x


## Each panel as wide as its rows want (the panel scrolls sideways only past the cap).
func _fit_widths() -> void:
	if not is_inside_tree():
		return
	# Side by side while each panel gets at least MIN_W of the room the sheet has; stacked (one under the other, each the full width)
	# below that, which is how Hardware's two panels fit a window zoomed to 1.5x. The room is the sheet's scroll, not this tab's own
	# width, which is never less than the panels' minimum widths and so could never say "too narrow".
	var room := available_width()
	var n := maxf(1.0, float(panels.size()))
	# What the panels need at the least: a panel's rows do not scroll sideways, so its least width is its widest row's, not MIN_W.
	var need := 12.0 * n
	for k in panels:
		(panels[k] as Control).custom_minimum_size.x = MIN_W
		need += maxf(MIN_W, (panels[k] as Control).get_combined_minimum_size().x)
	vertical = panels.size() > 1 and ((room - 12.0 * n) / n < MIN_W or need > room)
	var share := room - 12.0 if vertical else (room - 12.0 * n) / n
	for k in panels:
		var panel: SpecPanel = panels[k]
		# A value too long for its panel wraps onto a second line (sideways scrolling is off: the theme draws no bar).
		panel._scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		panel.custom_minimum_size.x = clampf(panel.content_width(), MIN_W, maxf(MIN_W, minf(MAX_W, share)))
		if panel is AirframePanel:
			# A wide sheet flows the page into two columns (facts left; notes right) instead of leaving its right half empty.
			var page := panel as AirframePanel
			page.apply_width(share)
			if page.is_two_column():
				panel.custom_minimum_size.x = minf(share, WIDE_MAX_W)


func _exit_tree() -> void:
	if ds != null and ds.session.changed.is_connected(refresh):
		ds.session.changed.disconnect(refresh)
