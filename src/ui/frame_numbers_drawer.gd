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
## The visible Catalogue tab: a FactTable (or the one-line reason it is empty) over the hidden label grid above, which stays the
## text seam `catalogue_text` reads.
var catalogue_page := VBoxContainer.new()
var _catalogue_values: Dictionary = {}

## Height of the scrolling Details window, px.
const DETAILS_HEIGHT := 180

var materials := FrameMaterials.load_default()

var _summary: HFlowContainer
var _values: Dictionary = {}
var _captions: Dictionary = {}
var _toggle: Button
var _tabs: TabContainer
## The tabs scroll inside a short window, so opening Details never takes the canvas's height: it is the room's
## working surface, and the tab pages (hole lists, beam tables) are the part that can be long.
var _details_scroll: ScrollContainer
## Rendering four tab-fulls of rows costs real time, and during a drag it is time spent on text
## nobody is reading. The tabs are therefore rendered only while they are open, and marked stale
## while they are not.
var _stale := true
## Which document the Arms tab describes, given the one on the canvas. The design supplies it, so an UNEDITED fitted frame
## shows the arm the aircraft flies here as it does on the Arms page; unset, the tab reads the canvas.
var arms_document := Callable()
## canvas document -> the frame dictionary as the aircraft flies it (`FittedFrame.apply`), `{}` when the canvas is not the
## fitted frame. Set by the Design Space's Shape tab; without it the drawer has only the drawing and says "Drawn mass".
var flown_frame := Callable()
var _document: AirframeDocument
var _flies: Label
## The Making tab: the tolerance lines the cut sheet carries (`MakingTolerances.sheet_lines`), one label each.
var making := VBoxContainer.new()
var _making_facts: Array = []
var _catalogue_box: VBoxContainer
## The design's printing block (fit clearance), for the printed-hole line; empty means the app's defaults.
var printing: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 4)

	# A FLOW, not a row: a row's least width is the sum of its figures (a longer "CG offset" value pushed the whole room past the
	# window and cut the controls column at the right edge); a flow's is its widest figure, and the Details button drops to a
	# second line when the room is narrow.
	_summary = HFlowContainer.new()
	_summary.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	add_child(_summary)

	for spec in [
		# The mass that FLIES (the vendor's weighed figure moved by your edits: the number the drone view and the
		# part card read), with the plates-times-density figure named on the line under the row (`_flies`).
		{"key": "mass", "label": "Frame mass"},
		{"key": "cg", "label": "CG offset"},
		{"key": "roll", "label": "Roll inertia"},
		{"key": "yaw", "label": "Yaw inertia"},
		{"key": "warnings", "label": "Shape warnings"},
	]:
		_summary.add_child(_stat(str(spec["key"]), str(spec["label"])))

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
	_flies.clip_text = true
	_flies.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_flies.mouse_filter = Control.MOUSE_FILTER_PASS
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
		"rates in the cut rates file — none is sourced, so it says so; put your shop's quote there to price a frame."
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
		# Each tab is as tall as its own facts and the Details window scrolls them. Left to its own scroll the panel reported
		# no height, and the tab drew as an empty rounded pill under the tab names.
		panel.fit_to_content()
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	making.name = "Making"
	making.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_tabs.add_child(making)
	structure.name = "Structure"
	arms.name = "Arms"
	fasteners.name = "Fasteners"
	layout.name = "Layout"
	catalogue_page.name = "Catalogue"
	catalogue.visible = false
	catalogue_page.add_child(catalogue)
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
	_tabs.add_child(catalogue_page)
	show_catalogue({})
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

	var flown: Dictionary = flown_frame.call(document) if flown_frame.is_valid() else {}
	if flown.is_empty():
		_set_stat("mass", "%.0f g" % props.total_mass_g())
		_set_stat("flies", "")
		_set_stat_label("mass", "Drawn mass")
	else:
		_set_stat("mass", "%.0f g" % float(flown["mass_g"]))
		_set_stat_label("mass", "Frame mass")
		show_flown(flown, props.total_mass_g())
	# Millimetres off the axis rather than a coordinate triple: the question a builder is asking is
	# "is it centred", and a number that is 0.0 when the answer is yes answers it at a glance.
	_set_stat("cg", "centred" if cg_offset < 0.5 else "%.1f mm off" % cg_offset)
	# Gram·square-metre, because kg·m² of a 5" frame is 0.0003 and a screenful of leading zeros is
	# not a readout. The tab behind this prints both.
	_set_stat("roll", "%.2f g·m²" % (props.roll_inertia_kg_m2() * 1000.0))
	_set_stat("yaw", "%.2f g·m²" % (props.yaw_inertia_kg_m2() * 1000.0))

	var warnings := FrameWarnings.of(document, props)
	_set_stat("warnings", "all clear" if warnings.is_empty()
		else "%d about the shape" % warnings.size())
	(_values["warnings"] as Label).text = "all clear" if warnings.is_empty() else "▲ %d about the drawn shape" % warnings.size()
	(_values["warnings"] as Label).tooltip_text = "Counts only the warnings about the drawn shape. The Tests tab counts every check on the whole aircraft, so its list is longer."
	(_values["warnings"] as Label).mouse_filter = Control.MOUSE_FILTER_PASS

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
func show_flown(frame: Dictionary, drawn_g: float = -1.0) -> void:
	var line := "Flies as %s" % FittedFrame.flown_text(frame)
	var tube := FittedFrame.tube_arm_text(frame)
	if tube != "":
		# The plan below draws and weighs every arm as a flat plate; this frame's arms are tubes, so its plate figures are not theirs.
		line += ". Its arms are %s; this plan draws them as flat plates, so its plate figures do not apply to them" % tube
	elif drawn_g >= 0.0:
		line += "; the plates as drawn weigh %.0f g" % drawn_g
	_set_stat("flies", line)


## The fitted frame's published rows, for the Catalogue tab. `{}` dashes them.
func show_catalogue(frame: Dictionary) -> void:
	# The Arms tab shows the catalogue's arm length beside the drawing's when they differ.
	if arms.set_catalogue_frame(frame):
		_stale = true
		if _details_scroll != null and _details_scroll.visible:
			_render_tabs()
	for key in _catalogue_values:
		(_catalogue_values[key] as Label).text = FrameDetails.published(frame, str(key)) \
			if not frame.is_empty() else "—"
	if _catalogue_box != null:
		catalogue_page.remove_child(_catalogue_box)
		_catalogue_box.queue_free()
	_catalogue_box = VBoxContainer.new()
	catalogue_page.add_child(_catalogue_box)
	if frame.is_empty():
		var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
		doc.add_paragraph("Nothing here yet: this frame is not from the catalogue, so there is no vendor sheet to show. The computed figures are on the Numbers tab.")
		_catalogue_box.add_child(doc)
		return
	var table := FactTable.new()
	var tag := SourceTag.truth(SourceTag.SOURCED, frame)
	for row in FrameDetails.SPEC_ROWS:
		var key := str(row["key"])
		var f := RowFacts.split(FrameDetails.published(frame, key), "")
		var is_figure := key in ["mass_g", "arm_mm", "max_prop_inches"]
		table.add_fact(str(row["label"]), str(f["value"]).trim_suffix("\""), str(f["unit"]) if f["unit"] != "" else ("in" if key == "max_prop_inches" else ""),
			tag if is_figure and f["value"] != "—" else str(f["tag"] if f["value"] == "—" else ""))
	_catalogue_box.add_child(table)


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
	arms.render(arms_document.call(_document) if arms_document.is_valid() else _document)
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
	_making_facts.clear()
	if _document == null:
		return
	# T4: the hole sizes are a table, not a sentence. Each drawn hole size is a fact (diameter, with how many sit on a plate in the
	# label); the cut and print tolerances follow as facts of their own, "not sourced" until a figure is. Prose is one DocSection.
	var groups := MakingTolerances.drawn_hole_groups(_document)
	var notes: Array = []
	var any := false
	for kind in ["motor", "stack"]:
		if (groups[kind] as Array).is_empty():
			continue
		any = true
		making.add_child(SectionHeading.new("%s holes, per plate" % kind.capitalize(), "", kind != "motor" or making.get_child_count() > 0))
		var table := FactTable.new(notes)
		for g in groups[kind]:
			table.add_fact("%s ×%d" % [str(g["role"]).substr(0, 1).to_upper() + str(g["role"]).substr(1), int(g["count"])], "%.1f" % float(g["d"]), "mm", SourceTag.DERIVED)
		_making_facts.append_array(table.facts())
		making.add_child(table)
	making.add_child(SectionHeading.new("Tolerances", "Cut or printed, what each hole must allow for.", any))
	var tol := FactTable.new(notes)
	var kerf := MakingTolerances.cnc_kerf_mm()
	var hole_tol := MakingTolerances.cnc_hole_tolerance_mm()
	tol.add_fact("CNC cut width", "—" if is_nan(kerf) else "%.2f" % kerf, "mm", SourceTag.SOURCED if not is_nan(kerf) else "")
	tol.add_fact("CNC hole tolerance", "—" if is_nan(hole_tol) else "±%.2f" % hole_tol, "mm", SourceTag.SOURCED if not is_nan(hole_tol) else "")
	var holes := MakingTolerances.drawn_hole_diameters(_document)
	var largest: Array = (holes["motor"] as Array) + (holes["stack"] as Array)
	var print_band := MakingTolerances.print_band_mm(float(largest.max()) if not largest.is_empty() else 3.0)
	tol.add_fact("Printed hole tolerance", "—" if is_nan(print_band) else "±%.2f" % print_band, "mm",
		SourceTag.SOURCED if not is_nan(print_band) else "")
	_making_facts.append_array(tol.facts())
	making.add_child(tol)
	var doc := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	var print_text := str(MakingTolerances.print_hole(float(largest.max()) if not largest.is_empty() else 3.0, printing)["text"]).replace("+/-", "±")
	doc.add_paragraph(print_text.substr(0, 1).to_upper() + print_text.substr(1) + ".")
	making.add_child(doc)


## The Making tab's facts as shown, for tests: [{label, value, unit, tag, ...}].
func making_facts() -> Array:
	return _making_facts.duplicate()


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
	caption.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	column.add_child(caption)
	_captions[key] = caption
	# T3 compact: the figure at SUBTITLE in the main ink. A warned figure is never recoloured; the Checks count is a link to the list.
	var value := Label.new()
	value.text = "—"
	value.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SUBTITLE)
	value.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	column.add_child(value)
	_values[key] = value
	return column


func _set_stat_label(key: String, text: String) -> void:
	if _captions.has(key):
		(_captions[key] as Label).text = text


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
