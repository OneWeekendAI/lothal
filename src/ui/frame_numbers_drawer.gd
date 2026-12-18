class_name FrameNumbersDrawer
extends VBoxContainer
## The strip under the canvas: what the frame currently weighs and how hard it is to turn, with the
## four detail tabs one click behind it.
##
## ## Why the readouts moved here
##
## They used to be the whole right-hand column, which put the room's only fixed real-estate under
## numbers a builder cannot change, and left the controls that shape a frame with nowhere to live.
## But the numbers are not optional either — they are the reason this room computes anything at
## all, and §0's claim ("widen an arm and the resonance moves") is only visible if something on
## screen moves while you drag. So they became a strip: always showing the four figures that answer
## "is this frame any good" — mass, balance, roll and yaw inertia — with the full tabs available
## but folded away.
##
## ## Why the summary row is four numbers and not five
##
## Each one has to be readable in the half-second between two drags, which is the whole point of
## putting them where the drawing is. Mass is the headline; roll and yaw inertia are what the frame
## does to the tune; and the CG offset is the one that says the frame is WRONG rather than merely
## heavy — a frame whose centre of gravity is off-axis trims itself sideways forever. Everything
## else, including every beam and fastener figure, is behind the toggle.

## The four detail tabs, built here rather than borrowed from Lab's inspector: those belong to the
## fitted aircraft's panel stack, and this drawer describes the frame OPEN IN THE EDITOR. They are
## usually the same frame and they stop being the same the moment anything is drawn.
var structure := StructureDetails.new()
var arms := ArmsDetails.new()
var fasteners := FastenersDetails.new()
var layout := LayoutDetails.new()
## The FITTED frame's published sheet (FrameDetails' rows) — what the vendor claims, beside the
## computed tabs so they have something to disagree with. It moved here from the Layout & fit page,
## where it was parked with nothing to do with layout.
var catalogue := GridContainer.new()
var _catalogue_values: Dictionary = {}

## Height of the scrolling Details window, px.
const DETAILS_HEIGHT := 180

var materials := FrameMaterials.load_default()

var _summary: HBoxContainer
var _values: Dictionary = {}
var _toggle: Button
var _tabs: TabContainer
## The tabs scroll inside a short window, so opening Details never takes the canvas's height: it is the room's
## working surface, and the tab pages (hole lists, beam tables) are the part that can be long.
var _details_scroll: ScrollContainer
## Rendering four tab-fulls of rows costs real time, and during a drag it is time spent on text
## nobody is reading. The tabs are therefore rendered only while they are open, and marked stale
## while they are not.
var _stale := true
var _document: AirframeDocument
var _flies: Label
## The Making tab: the tolerance lines the cut sheet carries (`MakingTolerances.sheet_lines`), one label each.
var making := VBoxContainer.new()
## The design's printing block (fit clearance), for the printed-hole line; empty means the app's defaults.
var printing: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 4)

	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(_summary)

	for spec in [
		# DRAWN mass, with what FLIES on the line under the row (`_flies`): the document is plates
		# times density (108 g for the 5"), the aircraft flies the vendor's weighed figure (110 g)
		# moved by your edits — two numbers that may honestly differ, so both are named on screen.
		{"key": "mass", "label": "Drawn mass"},
		{"key": "cg", "label": "CG offset"},
		{"key": "roll", "label": "Roll inertia"},
		{"key": "yaw", "label": "Yaw inertia"},
		{"key": "warnings", "label": "Checks"},
	]:
		_summary.add_child(_stat(str(spec["key"]), str(spec["label"])))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.add_child(spacer)

	_toggle = Button.new()
	_toggle.text = "Details ▾"
	_toggle.toggle_mode = true
	_toggle.tooltip_text = "Structure, arms, fasteners, layout and making tolerances in full"
	_toggle.toggled.connect(_on_toggled)
	_toggle.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	_summary.add_child(_toggle)

	# A line of its own rather than a sixth column: a column widened the room past what stands
	# beside the section list at 1440 (1125 px against 1057), and the list folded away.
	_flies = Label.new()
	DsUi.quiet(_flies)
	_flies.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	_values["flies"] = _flies
	add_child(_flies)

	# G6: what cutting this frame might cost — a range at placeholder rates, labelled as such. Its own
	# clipped line for the same width reason as `_flies`: a long label must not widen the room.
	var cost := Label.new()
	DsUi.quiet(cost)
	cost.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	cost.clip_text = true
	cost.mouse_filter = Control.MOUSE_FILTER_PASS
	cost.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cost.tooltip_text = "From the nested sheet area per thickness plus every cut's length, at the " + \
		"rates in data/cut_rates.json — none is sourced, so it says so; put your shop's quote there to price a frame."
	_values["cost"] = cost
	add_child(cost)

	_tabs = TabContainer.new()
	_details_scroll = ScrollContainer.new()
	_details_scroll.visible = false
	_details_scroll.custom_minimum_size = Vector2(0, DETAILS_HEIGHT)
	_details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for panel in [structure, arms, fasteners, layout]:
		_tabs.add_child(panel)
	making.name = "Making"
	making.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_tabs.add_child(making)
	structure.name = "Structure"
	arms.name = "Arms"
	fasteners.name = "Fasteners"
	layout.name = "Layout"
	catalogue.name = "Catalogue"
	catalogue.columns = 2
	catalogue.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	for row in FrameDetails.SPEC_ROWS:
		var caption := Label.new()
		caption.text = str(row["label"])
		DsUi.quiet(caption, LothalTheme.FONT_SIZE_BODY)
		catalogue.add_child(caption)
		var value := Label.new()
		value.text = "—"
		catalogue.add_child(value)
		_catalogue_values[str(row["key"])] = value
	_tabs.add_child(catalogue)
	_details_scroll.add_child(_tabs)
	add_child(_details_scroll)


## Points the drawer at a frame. Cheap by design: the summary is one properties computation, and
## the tabs are only rendered if somebody has them open.
func show_document(document: AirframeDocument) -> void:
	_document = document
	if document == null:
		return
	var props := AirframeProperties.compute(document, materials)
	var cg_offset := Vector2(props.cg_m.x, props.cg_m.z).length() * 1000.0

	_set_stat("mass", "%.0f g" % props.total_mass_g())
	# Millimetres off the axis rather than a coordinate triple: the question a builder is asking is
	# "is it centred", and a number that is 0.0 when the answer is yes answers it at a glance.
	_set_stat("cg", "centred" if cg_offset < 0.5 else "%.1f mm off" % cg_offset)
	# Gram·square-metre, because kg·m² of a 5" frame is 0.0003 and a screenful of leading zeros is
	# not a readout. The tab behind this prints both.
	_set_stat("roll", "%.2f g·m²" % (props.roll_inertia_kg_m2() * 1000.0))
	_set_stat("yaw", "%.2f g·m²" % (props.yaw_inertia_kg_m2() * 1000.0))

	var warnings := FrameWarnings.of(document, props)
	_set_stat("warnings", "all clear" if warnings.is_empty()
		else "%d to look at" % warnings.size())
	var checks := _values["warnings"] as Label
	checks.add_theme_color_override("font_color",
		LothalTheme.TEXT_MAIN if warnings.is_empty() else LothalTheme.WARNING)

	var estimate := CutCost.estimate(document)
	_set_stat("cost", ("Cutting ~%s" % CutCost.labelled_text(estimate)) if bool(estimate["ok"])
		else ("Cutting cost: not sourced" if bool(estimate.get("not_sourced", false)) else ""))

	_stale = true
	if _details_scroll.visible:
		_render_tabs()


## The cutting-cost line (G6), for tests: "Cutting ~$41–$83 (placeholder rates — …)".
func cost_text() -> String:
	return (_values["cost"] as Label).text


## What the aircraft flies for this frame (`FittedFrame.flown_text`): the weighed mass, or the
## estimate with the designer's edit on it. A frame DICTIONARY, never a Build — the Build-free rule.
func show_flown(frame: Dictionary) -> void:
	_set_stat("flies", "Flies as %s" % FittedFrame.flown_text(frame))


## The fitted frame's published rows, for the Catalogue tab. `{}` dashes them.
func show_catalogue(frame: Dictionary) -> void:
	for key in _catalogue_values:
		(_catalogue_values[key] as Label).text = FrameDetails.published(frame, str(key)) \
			if not frame.is_empty() else "—"


func catalogue_text(key: String) -> String:
	return (_catalogue_values[key] as Label).text if _catalogue_values.has(key) else "(missing)"


func _on_toggled(open: bool) -> void:
	_details_scroll.visible = open
	_toggle.text = "Details ▴" if open else "Details ▾"
	if open:
		_render_tabs()


func _render_tabs() -> void:
	if not _stale or _document == null:
		return
	structure.render(_document)
	arms.render(_document)
	fasteners.render(_document)
	layout.render(_document)
	_render_making()
	_stale = false


## The tolerance lines for the open drawing: what a hole of each drawn size must allow for, cut or printed. These are the
## same lines the exported cut sheet prints, so the screen and the sheet cannot say different things.
func _render_making() -> void:
	for child in making.get_children():
		making.remove_child(child)
		child.queue_free()
	for line in making_lines():
		var label := Label.new()
		label.text = line
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size = Vector2(320, 0)
		DsUi.quiet(label, LothalTheme.FONT_SIZE_BODY)
		making.add_child(label)


## The lines the Making tab shows (empty with no drawing).
func making_lines() -> PackedStringArray:
	return MakingTolerances.sheet_lines(_document, printing)


func _stat(key: String, label_text: String) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	var caption := Label.new()
	caption.text = label_text
	DsUi.quiet(caption)
	caption.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	column.add_child(caption)
	var value := Label.new()
	value.text = "—"
	column.add_child(value)
	_values[key] = value
	return column


func _set_stat(key: String, text: String) -> void:
	if _values.has(key):
		(_values[key] as Label).text = text


## The summary as text, for the capture tooling and the tests — a drawer that renders is not the
## same claim as a drawer that renders the right numbers, and only this can be asserted headless.
func summary_text() -> String:
	var out := PackedStringArray()
	for key in ["mass", "flies", "cg", "roll", "yaw", "warnings"]:
		out.append((_values[key] as Label).text)
	return " · ".join(out)
