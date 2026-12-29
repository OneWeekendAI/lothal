class_name PropDesigner
extends DesignerShell
## The prop designer: a pop-up over the Design Space, opened from the "+" tile at the end of the
## Prop shelf, on the shell the pack and motor designers share. Left: the numbered choices. Middle:
## the blade in 3D with its section below. Right: one number per figure.
##
## DERIVED, NOT TYPED. Each figure comes from the code the rest of the app already flies or tests
## with (PropTunnel, BladeGeometry, PropStructure, SoftMount); every setter ends in _rederive().
##
## The root safety factor stays off this column: it reads pessimistic on real props, so the Structure
## tab shows it neutrally, for comparing designs, with no warning.

## Where the design RPM starts, as a fraction of the motor's rated (unloaded) speed: a hover-ish point a
## quad that lifts itself twice over would hold. A propeller has no throttle or pack, so the builder owns this answer.
const DESIGN_RPM_FRACTION := 0.65
const LEFT_W := 300.0
const RIGHT_W := 440.0
const FIGURE_ROWS := ["thrust", "power", "mass", "cg", "inertia", "tip_speed", "tip_mach", "blade_pass", "mount"]
const FIGURE_NAMES := {
	"thrust": "Thrust", "power": "Power", "mass": "Mass", "cg": "Blade CG", "inertia": "Inertia",
	"tip_speed": "Tip speed", "tip_mach": "Tip Mach", "blade_pass": "Blade pass", "mount": "Mount",
}
const MATERIALS := ["polycarbonate", "glass_filled_nylon", "carbon_filled_nylon", "pa12_sls"]
const MATERIAL_LABELS := ["PC", "PA6+GF", "PA6+CF", "PA12"]
const VIEW_LABELS := {"iso": "3D", "front": "Front", "top": "Top", "side": "Side"}
const FALLBACK_CLASS := "five_inch"
const SECTION_R_FRAC := 0.7
## LIMITS POLICY: the ranges below are the USUAL ones (what the shelf's props span). A typed or stepped value past
## the top is kept and the field turns amber; the .x of each is where the number stops making sense and is the
## only thing refused (MIN_* below). Physics at an unusual size stays finite or the figure says why it cannot be given.
const DIAMETER_RANGE_IN := Vector2(1.0, 13.0)
const PITCH_RANGE_IN := Vector2(0.5, 12.0)
const BLADES_RANGE := Vector2i(2, 6)
const HUB_RANGE_G := Vector2(0.0, 20.0)
const MIN_DIAMETER_IN := 0.1
const MIN_PITCH_IN := 0.1
const MIN_BLADES := 1
const MIN_THICKNESS := 0.005
const MAX_THICKNESS := 1.0
const MIN_RPM := 10.0
const MIN_SHAFT_MM := 0.1
const STEP_IN := 0.1
const STEP_HUB_G := 0.1
const STEP_PAD_MM := 0.5
const THICKNESS_RANGE := Vector2(0.04, 0.20)
const STEP_THICKNESS := 0.01
const THICKNESS_NOTE := "Thickness moves mass and strength. Thrust and power here ignore it."
const TWIST_HELIX_NOTE := "Twist follows the pitch."
const TWIST_DRAWN_NOTE := "Twist is drawn. Pitch does not set the angles."
const TWIST_CAP_NOTE := "Hover sits on the lift cap, so pitch and twist show mostly at forward speed."
const FALLBACK_SHAFT_MM := 5.0
const STEP_SHAFT_MM := 0.5
const SHAFT_RANGE_MM := Vector2(1.0, 8.0)
const TABS := ["figures", "tunnel", "stand", "structure", "make"]
const TAB_LABELS := ["Figures", "Wind tunnel", "Thrust stand", "Structure", "Make it"]
const RPM_RANGE := Vector2(500.0, 60000.0)
const STEP_RPM := 500.0
const SOURCE_DRAWN := "drawn in the prop designer"
const SOURCE_DRAWN_HUB_EST := "drawn in the prop designer; hub estimated"
const NOTE_TYPED := "Typed prop: saving makes a new one."
const NOTE_UNREADABLE := "Blade unreadable: saving makes a new one."
const PITCH_OFFER_NOTE := "Pitch changed, angles did not: the twist is drawn."

signal saved(part_id: String)
signal fitted(part_id: String)

const EFFECT_ROWS := ["thrust_to_weight", "hover_throttle", "flight_time_min", "top_speed_kmh", "roll_inertia"]
const EFFECT_NAMES := {"thrust_to_weight": "Thrust : weight", "hover_throttle": "Hover throttle", "flight_time_min": "Flight time",
	"top_speed_kmh": "Top speed", "roll_inertia": "Roll inertia"}
const EFFECT_FORMATS := {"thrust_to_weight": "%.2f", "hover_throttle": "%.0f", "flight_time_min": "%.1f",
	"top_speed_kmh": "%.0f", "roll_inertia": "%.0f"}
const EFFECT_UNITS := {"thrust_to_weight": "", "hover_throttle": "%", "flight_time_min": "min",
	"top_speed_kmh": "km/h", "roll_inertia": "g·cm²"}

var catalog: PartsCatalog
## Where saves go, and the id being edited ("" until the first save, and for a typed prop).
var store_path: String = CustomParts.SAVE_PATH
var part_id := ""
var save_as_button: Button
var left_scroll: ScrollContainer
var left_cue: Label
var status_label: Label
## True while the hub is still default_hub_g's estimate rather than a value somebody set.
var hub_assumed := true
var materials: FrameMaterials
var doc: PropellerDocument
## Not on the document: a blade document holds the blades, and a hub's grams are the prop's.
var hub_g := 0.0
var pad_mm := 0.0
var rpm := 0.0
var motor: Dictionary = {}
var mount_spec: Dictionary = {}
var source_name := ""
var derive_count := 0
var pitch_offer_open := false

var save_button: Button
var copy_button: Button
var diameter_box: SpinBox
var pitch_box: SpinBox
var blades_box: SpinBox
var hub_box: SpinBox
var diameter_value: Label
var pitch_value: Label
var blades_value: Label
var hub_value: Label
var pad_value: Label
var material_row: HFlowContainer
var blade_view: BladeView3D
var section_view: PropellerSectionView
var chord_editor: PropellerPlanformEditor
var twist_editor: PropTwistEditor
var measured_toggle: CheckButton
var twist_note: Label
var thickness_value: Label
var pitch_offer: Control
var section_caption: Label
var undo_button: Button
var redo_button: Button
var caret_r_frac := SECTION_R_FRAC
var _undo: Array = []
var _redo: Array = []
var summary_label: Label
var tab_row: HFlowContainer
var active_tab := "figures"
## The second prop on the tunnel and stand, a part id from the shelf; "" for none.
var compare_id := ""
var compare_option: OptionButton
var compare_row: HBoxContainer
var compare_tip_label: Label
## The drone being designed for, when opened from one: what the before-and-after strip measures.
var session: DesignSession
var effect_box: VBoxContainer
var effect_grid: Control
var fit_button: Button
var tunnel: PropTunnelPanel
var stand: PropStandPanel
var structure: PropStructurePanel
var make: PropMakePanel
## The shaft typed on the Make it tab, mm. 0 means none. Not saved with the prop.
var shaft_set_mm := 0.0
## The drone's parts, for the stand: {frame, propeller, battery, motor} ids.
var drone_parts: Dictionary = {}
var figures_box: GridContainer
var _figs: Dictionary = {}


## `build` is the drone on the bench: its prop is the starting blade and its motor sets the rpm and
## the pad's limit. With none, `fallback_class`'s parts stand in (the five-inch by default).
func _init(p_catalog: PartsCatalog = null, p_materials: FrameMaterials = null, build: Build = null,
		fallback_class: String = FALLBACK_CLASS) -> void:
	catalog = p_catalog if p_catalog != null else PartsCatalog.load_default()
	materials = p_materials if p_materials != null else FrameMaterials.load_default()
	_init_shell("PropDesigner")
	theme = MotorDesigner.mono_theme()
	_start_from(build, fallback_class)
	_build_shell(_build_top_bar(), _build_left(), _build_middle(), _build_right())
	_rederive()


func _start_from(build: Build, fallback_class: String = FALLBACK_CLASS) -> void:
	var prop: Dictionary
	if build != null:
		prop = build.propeller
		motor = build.motor
		mount_spec = VibrationModel.soft_mount_spec_for(build)
		pad_mm = float(build.assembly_value("soft_mount_m")) * 1000.0
		drone_parts = {"frame": String(build.frame.get("part_id", "")), "battery": String(build.battery.get("part_id", ""))}
	else:
		var parts := DroneClass.parts_for(fallback_class if DroneClass.is_available(fallback_class) else FALLBACK_CLASS)
		prop = catalog.get_part(String(parts["propeller"]))
		motor = catalog.get_part(String(parts["motor"]))
		drone_parts = {"frame": String(parts["frame"]), "battery": String(parts["battery"])}
	_take_prop(prop)
	rpm = Fitting.rated_rpm(float(motor["specs"]["kv"]), float(motor["thrust_test"]["voltage_v"])) \
		* DESIGN_RPM_FRACTION


## Starts a NEW prop from this record: no id to overwrite, and no vendor's weight to claim.
func _take_prop(prop: Dictionary) -> void:
	var authored := PropellerDocument.authored_blade_of(prop)
	doc = authored if authored != null else PropellerDocument.from_catalog_prop(prop)
	source_name = String(prop.get("name", ""))
	doc.id = ""
	doc.name = "New prop"
	doc.published_mass_g = 0.0
	var held: Dictionary = prop.get(CustomPropellers.DESIGN_KEY, {})
	hub_assumed = bool(held.get("hub_assumed", not held.has("hub_g")))
	hub_g = float(held["hub_g"]) if held.has("hub_g") else default_hub_g(doc, materials)


## The boss the mesh draws, as a solid cylinder of the blade's material, to 0.1 g (0.01 g when that would be zero). A starting value
## the builder can change, not a measurement.
static func default_hub_g(p_doc: PropellerDocument, p_materials: FrameMaterials) -> float:
	var r := p_doc.radius_mm() * PropellerDocument.HUB_RADIUS_TO_RADIUS
	var h := p_doc.radius_mm() * PropellerMesh.HUB_HEIGHT_TO_RADIUS
	var grams := PI * r * r * h * p_materials.density(p_doc.material_id) * 1e-6
	var snapped_g := snappedf(grams, STEP_HUB_G)
	# A whoop's boss weighs under 0.05 g: snapped to 0.1 it would read as no hub at all.
	return snapped_g if snapped_g > 0.0 else snappedf(grams, 0.01)


func pad_limit_mm() -> float:
	return MotorMesh.max_soft_mount_m(motor) * 1000.0


# ---------------------------------------------------------------------------
# Columns
# ---------------------------------------------------------------------------

func _build_top_bar() -> Control:
	var bar := _top_bar_start("Name this prop", set_prop_name)
	DsUi.set_line_text(name_field, doc.name)
	undo_button = _bar_button("Undo", "Undo", undo, "Step back one edit (Ctrl-Z)")
	bar.add_child(undo_button)
	redo_button = _bar_button("Redo", "Redo", redo, "Step forward again (Ctrl-Shift-Z)")
	bar.add_child(redo_button)
	# One line that fills the gap: it must never wrap, or it stretches the whole bar downward.
	status_label = _faint("")
	status_label.name = "SaveStatus"
	status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	status_label.clip_text = true
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(status_label)
	copy_button = _bar_button("CopySpecs", "Copy specs", func(): copy_specs(), "Copy the making sheet for this prop")
	bar.add_child(copy_button)
	var typed := _bar_button("Typed", "Typed", open_typed_dialog, "Enter a prop's published figures by hand; no blade to draw")
	bar.add_child(typed)
	save_as_button = _bar_button("SaveAs", "Save as new", func(): save_as(), "A new prop; the one you opened stays as it was")
	bar.add_child(save_as_button)
	save_button = _bar_button("Save", "Save", func(): save(), "Save this prop to the shelf")
	bar.add_child(save_button)
	return bar


func _build_left() -> Control:
	var out: Array = []
	var scroll := _left_column(LEFT_W, out)
	left_scroll = scroll
	var col: VBoxContainer = out[0]
	col.add_child(_section("1 · Size"))
	diameter_value = _add_stepper(col, "Diameter", "Diameter", "Tip to tip",
		func(): step_diameter(-STEP_IN), func(): step_diameter(STEP_IN), 56.0)
	diameter_box = _add_typed(col, "DiameterTyped", "Diameter", MIN_DIAMETER_IN, DIAMETER_RANGE_IN.y, 0.1, " in", set_diameter_in)
	pitch_value = _add_stepper(col, "Pitch", "Pitch", "Advance per turn, at the helix",
		func(): step_pitch(-STEP_IN), func(): step_pitch(STEP_IN), 56.0)
	pitch_box = _add_typed(col, "PitchTyped", "Pitch", MIN_PITCH_IN, PITCH_RANGE_IN.y, 0.1, " in", set_pitch_in)
	pitch_offer = _build_pitch_offer()
	col.add_child(pitch_offer)
	blades_value = _add_stepper(col, "Blades", "Blades", "Identical blades on the hub",
		func(): set_blades(doc.blades - 1), func(): set_blades(doc.blades + 1), 56.0)
	blades_box = _add_typed(col, "BladesTyped", "Blades", float(MIN_BLADES), float(BLADES_RANGE.y), 1.0, "", func(v: float): set_blades(roundi(v)))
	col.add_child(_spacer(LothalTheme.SPACE_2))
	col.add_child(_section("2 · Blade"))
	_build_blade_section(col)
	col.add_child(_spacer(LothalTheme.SPACE_2))
	col.add_child(_section("3 · Hub & material"))
	hub_value = _add_stepper(col, "Hub", "Hub", "Grams of hub, added to the blades",
		func(): set_hub_g(hub_g - STEP_HUB_G), func(): set_hub_g(hub_g + STEP_HUB_G), 56.0)
	hub_box = _add_typed(col, "HubTyped", "Hub", HUB_RANGE_G.x, HUB_RANGE_G.y, 0.1, " g", set_hub_g)
	pad_value = _add_stepper(col, "Pad", "Pad", "Soft mount under the motor; limited by its boss height",
		func(): set_pad_mm(pad_mm - STEP_PAD_MM), func(): set_pad_mm(pad_mm + STEP_PAD_MM), 56.0)
	material_row = _chip_row("MaterialRow", "Material_")
	_set_chips(material_row, MATERIALS, MATERIAL_LABELS, set_blade_material)
	col.add_child(material_row)
	# Hub and material sit below this column's fold at every window size, and the scroll bar is 0 px.
	# The cue keeps its line when faded, so showing it never changes the scroller's height.
	var holder := VBoxContainer.new()
	holder.name = "LeftHolder"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(scroll)
	left_cue = _faint("⌄  more below")
	left_cue.name = "LeftCue"
	left_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(left_cue)
	var bar := scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float) -> void: update_left_cue())
	bar.changed.connect(update_left_cue)
	update_left_cue()
	return holder


## The cue is up only while the left column runs on below what shows.
func update_left_cue() -> void:
	var bar := left_scroll.get_v_scroll_bar()
	left_cue.modulate.a = 1.0 if bar.value + bar.page < bar.max_value - 1.0 else 0.0


func _build_pitch_offer() -> Control:
	var box := VBoxContainer.new()
	box.name = "PitchOffer"
	box.visible = false
	box.add_child(_faint(PITCH_OFFER_NOTE))
	var row := HBoxContainer.new()
	row.add_child(_bar_button("PitchUseHelix", "Use helix", use_helix, "Set the angles from the pitch; undo brings the drawing back"))
	row.add_child(_bar_button("PitchKeepDrawn", "Keep drawn", keep_drawn))
	box.add_child(row)
	return box


func _build_blade_section(col: VBoxContainer) -> void:
	col.add_child(_faint("Chord"))
	chord_editor = PropellerPlanformEditor.new(doc)
	chord_editor.name = "ChordEditor"
	chord_editor.custom_minimum_size = Vector2(260, 104)
	chord_editor.ink = DesignSpace.INK
	chord_editor.caret_ink = DesignSpace.INK_MUTED
	chord_editor.hover_ink = DesignSpace.INK_MUTED
	chord_editor.station_radius_px = 1.5
	chord_editor.caret_r_frac = caret_r_frac
	chord_editor.edit_began.connect(_record)
	chord_editor.document_changed.connect(func(_d): _rederive())
	chord_editor.caret_moved.connect(set_caret)
	col.add_child(chord_editor)
	var chord_row := HBoxContainer.new()
	chord_row.add_child(_bar_button("ChordAdd", "+ Station", add_chord_station, "Add a station at the caret"))
	chord_row.add_child(_bar_button("ChordRemove", "− Station", remove_chord_station, "Remove the station nearest the caret"))
	measured_toggle = CheckButton.new()
	measured_toggle.name = "ChordMeasured"
	measured_toggle.text = "Measured"
	measured_toggle.tooltip_text = "On: this chord was drawn or measured. Off: it is assumed."
	measured_toggle.toggled.connect(set_chord_measured)
	chord_row.add_child(measured_toggle)
	col.add_child(chord_row)

	col.add_child(_faint("Twist"))
	twist_editor = PropTwistEditor.new(doc)
	twist_editor.name = "TwistEditor"
	twist_editor.caret_r_frac = caret_r_frac
	twist_editor.edit_began.connect(_record)
	twist_editor.document_changed.connect(func(_d): _rederive())
	twist_editor.caret_moved.connect(set_caret)
	col.add_child(twist_editor)
	var twist_row := HBoxContainer.new()
	twist_row.add_child(_bar_button("TwistAdd", "+ Station", add_twist_station, "Add a station at the caret"))
	twist_row.add_child(_bar_button("TwistRemove", "− Station", remove_twist_station, "Remove the station nearest the caret"))
	twist_row.add_child(_bar_button("TwistHelix", "Use helix", use_helix, "Set the angles from the pitch"))
	col.add_child(twist_row)
	twist_note = _faint("")
	twist_note.name = "TwistNote"
	col.add_child(twist_note)
	var cap := _faint(TWIST_CAP_NOTE)
	cap.name = "TwistCapNote"
	col.add_child(cap)

	thickness_value = _add_stepper(col, "Thickness", "Thickness", "Section thickness as a share of chord",
		func(): set_thickness(doc.thickness_ratio - STEP_THICKNESS),
		func(): set_thickness(doc.thickness_ratio + STEP_THICKNESS), 56.0)
	var note := _faint(THICKNESS_NOTE)
	note.name = "ThicknessNote"
	col.add_child(note)


func _build_middle() -> Control:
	var col := _middle_column()
	blade_view = BladeView3D.new()
	blade_view.name = "BladeView"
	blade_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	blade_view.size_flags_stretch_ratio = 2.4
	blade_view.caret_ink = DesignSpace.INK
	col.add_child(blade_view)
	var snaps := HBoxContainer.new()
	snaps.name = "SnapViews"
	snaps.add_theme_constant_override("separation", 4)
	for view_id: String in VIEW_LABELS:
		var b := _bar_button("View_" + view_id, String(VIEW_LABELS[view_id]), func(): blade_view.snap_to(view_id))
		b.focus_mode = Control.FOCUS_NONE
		snaps.add_child(b)
	col.add_child(snaps)
	section_caption = _faint("")
	section_caption.name = "SectionCaption"
	col.add_child(section_caption)
	section_view = PropellerSectionView.new()
	section_view.ink = DesignSpace.INK
	section_view.chord_ink = DesignSpace.INK_MUTED
	section_view.name = "SectionView"
	section_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(section_view)
	blade_view.set_caret(SECTION_R_FRAC)
	section_view.set_r_frac(SECTION_R_FRAC)
	return col


func _build_right() -> Control:
	var col := _right_column(RIGHT_W)
	summary_label = _faint("")
	summary_label.name = "Summary"
	col.add_child(summary_label)
	figures_box = _figure_grid(FIGURE_ROWS, func(k: String) -> String: return FIGURE_NAMES[k], _figs, 110.0)
	col.add_child(figures_box)
	compare_tip_label = _faint("")
	compare_tip_label.name = "CompareTip"
	compare_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(compare_tip_label)
	col.add_child(_build_effect())
	col.add_child(_build_compare_row())
	tab_row = _chip_row("Tabs", "Tab_")
	_set_chips(tab_row, TABS, TAB_LABELS, show_tab)
	col.add_child(tab_row)
	col.move_child(tab_row, 0)
	tunnel = PropTunnelPanel.new(self)
	tunnel.name = "TunnelPanel"
	tunnel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(tunnel)
	stand = PropStandPanel.new(self)
	stand.name = "StandPanel"
	stand.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(stand)
	structure = PropStructurePanel.new(self)
	structure.name = "StructurePanel"
	structure.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(structure)
	make = PropMakePanel.new(self)
	make.name = "MakePanel"
	make.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(make)
	# A warning or a measured-dots line can add a row to the tunnel; the page must still end inside the
	# window, so the column scrolls rather than pushing the whole designer past the bottom edge.
	var scroller := ScrollContainer.new()
	scroller.name = "RightScroll"
	scroller.custom_minimum_size = Vector2(RIGHT_W, 0)
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.add_child(col)
	return scroller


# ---------------------------------------------------------------------------
# Choices
# ---------------------------------------------------------------------------

func _build_compare_row() -> Control:
	compare_row = HBoxContainer.new()
	compare_row.name = "CompareRow"
	compare_row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var l := _faint("Compare")
	l.custom_minimum_size = Vector2(56, 0)
	compare_row.add_child(l)
	compare_option = OptionButton.new()
	compare_option.name = "CompareProp"
	compare_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	compare_option.clip_text = true
	compare_option.item_selected.connect(func(i: int): set_compare(String(compare_option.get_item_metadata(i))))
	compare_row.add_child(compare_option)
	_fill_compare_list()
	return compare_row


func _fill_compare_list() -> void:
	compare_option.clear()
	compare_option.add_item("None")
	compare_option.set_item_metadata(0, "")
	for rec in catalog.list_category("propeller"):
		compare_option.add_item(String(rec.get("name", rec.get("part_id", ""))))
		compare_option.set_item_metadata(compare_option.item_count - 1, String(rec.get("part_id", "")))
	for i in compare_option.item_count:
		if String(compare_option.get_item_metadata(i)) == compare_id:
			compare_option.select(i)


func _build_effect() -> Control:
	effect_box = VBoxContainer.new()
	effect_box.name = "EffectBox"
	effect_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	effect_box.add_child(_faint("This drone: fitted prop → this prop"))
	effect_grid = _figure_grid(EFFECT_ROWS, func(k: String) -> String: return EFFECT_NAMES[k], _figs, 110.0)
	effect_box.add_child(effect_grid)
	fit_button = Button.new()
	fit_button.name = "FitToDrone"
	fit_button.text = "Fit to this drone"
	fit_button.focus_mode = Control.FOCUS_NONE
	fit_button.pressed.connect(fit_to_drone)
	effect_box.add_child(fit_button)
	return effect_box


## The shelf changed (a save): the compare list reads the new one, and drops a prop no longer on it.
func set_catalog(p_catalog: PartsCatalog) -> void:
	catalog = p_catalog
	if compare_id != "" and catalog.get_part(compare_id).is_empty():
		compare_id = ""
	_fill_compare_list()
	stand.refill()
	_rederive()


## The drone this designer works for. Without one there is no strip and nothing to fit to.
func set_session(p_session: DesignSession) -> void:
	session = p_session
	_rederive()


func set_compare(id: String) -> void:
	var rec := catalog.get_part(id) if id != "" else {}
	compare_id = id if String(rec.get("category", "")) == "propeller" else ""
	_fill_compare_list()
	_rederive()


func compare_name() -> String:
	return String(catalog.get_part(compare_id).get("name", compare_id)) if compare_id != "" else ""


## The second prop as a document, by the path a fitted prop takes; null when none is chosen.
func compare_doc() -> PropellerDocument:
	if compare_id == "":
		return null
	var rec := catalog.get_part(compare_id)
	var authored := PropellerDocument.authored_blade_of(rec)
	return authored if authored != null else PropellerDocument.from_catalog_prop(rec)


## Tip speed against the second prop at this rpm. Relative on purpose: no calibrated noise figure
## exists, so this is the only loudness hint that is honest.
func compare_tip_text() -> String:
	var other := compare_doc()
	if other == null:
		return ""
	var mine := PropStructure.tip_speed_mps(doc, rpm)
	var theirs := PropStructure.tip_speed_mps(other, rpm)
	var percent := roundi((mine / theirs - 1.0) * 100.0)
	if percent == 0:
		return "Tip speed at this rpm: same as %s." % compare_name()
	return "Tip speed at this rpm: %d %% %s than %s." % [absi(percent), "higher" if percent > 0 else "lower", compare_name()]


## Two real Builds of this drone: as fitted, and with this prop. {} without a drone or if either
## cannot be built. The designed prop lives only in the bench catalog copy.
func drone_effect() -> Dictionary:
	if session == null:
		return {}
	var trial := DesignSession.from_selection(session, "propeller", PropStandPanel.BENCH_PROP_ID)
	var with_this := trial.build(stand.bench_catalog())
	# Second: from_selection shares the project and build() stamps it, so this puts the drone's parts back.
	var now := session.build(catalog)
	if now == null or with_this == null:
		return {}
	return {"before": _effect_of(now), "after": _effect_of(with_this)}


static func _effect_of(b: Build) -> Dictionary:
	var r := DesignSession.readouts_of(b)
	r["roll_inertia"] = b.mass_properties.inertia.z.z * 1e7
	return r


func _show_effect() -> void:
	var e := drone_effect()
	effect_box.visible = not e.is_empty() and active_tab == "figures"
	if e.is_empty():
		return
	for k: String in EFFECT_ROWS:
		var fmt: String = EFFECT_FORMATS[k]
		var times: float = 100.0 if k == "hover_throttle" else 1.0
		_set_fig(k, "%s → %s" % [fmt % (float(e.before[k]) * times), fmt % (float(e.after[k]) * times)], EFFECT_UNITS[k])


## One action: saved if it needs to be, then fitted through the same judge as a shelf click. A refusal
## leaves the prop saved, the drone as it was, and says why.
func fit_to_drone() -> bool:
	if session == null:
		return false
	var id := save()
	if id == "":
		return false
	var done := Ops.run("swap_part", OpCtx.for_session(session, catalog, store_path), {"category": "propeller", "part_id": id})
	if not done["ok"]:
		_set_status("Saved, not fitted: %s" % String(done.get("error", "")), true)
		return false
	_set_status("Fitted to this drone", false)
	fitted.emit(id)
	_rederive()
	return true


func show_tab(tab: Variant) -> void:
	active_tab = String(tab)
	_rederive()


func step_rpm(delta_rpm: float) -> void:
	set_rpm(rpm + delta_rpm)


## Any rpm from MIN_RPM up; past RPM_RANGE.y the figures say the blade would not survive it.
func set_rpm(value: float) -> void:
	if not is_finite(value) or value < MIN_RPM:
		return
	rpm = value
	_rederive()


func set_prop_name(text: String) -> void:
	doc.name = text
	_clear_save_verdict()
	_rederive()


func step_diameter(delta_in: float) -> void:
	set_diameter_in(doc.diameter_mm / PropellerDocument.INCH_TO_MM + delta_in)


## Any diameter from MIN_DIAMETER_IN up (a 0.5 in micro prop to a 60 in lifter). False for a number that is not one.
func set_diameter_in(value_in: float) -> bool:
	if not is_finite(value_in) or snappedf(value_in, 0.01) < MIN_DIAMETER_IN:
		return false
	var before := _snapshot()
	var inches := snappedf(value_in, 0.01)
	var new_mm := inches * PropellerDocument.INCH_TO_MM
	if doc.chord_is_assumed:
		doc.chord = PropellerDocument.generate_chord(new_mm, doc.blades)
	else:
		# A drawn planform keeps its shape: same chord-to-diameter at every station.
		var k := new_mm / doc.diameter_mm
		for i in range(1, doc.chord.size(), 2):
			doc.chord[i] *= k
	doc.diameter_mm = new_mm
	# An assumed hub follows the size (a 40 in prop must not carry a whoop's 1.4 g boss); a typed one is the builder's.
	if hub_assumed:
		hub_g = default_hub_g(doc, materials)
	_commit(before)
	return true


## On a drawn twist the pitch moves no angle, so the page says that and offers the helix.
func step_pitch(delta_in: float) -> void:
	set_pitch_in(doc.pitch_mm / PropellerDocument.INCH_TO_MM + delta_in)


## Any pitch from MIN_PITCH_IN up.
func set_pitch_in(value_in: float) -> bool:
	if not is_finite(value_in) or snappedf(value_in, 0.01) < MIN_PITCH_IN:
		return false
	var before := _snapshot()
	var inches := snappedf(value_in, 0.01)
	doc.pitch_mm = inches * PropellerDocument.INCH_TO_MM
	pitch_offer_open = not doc.flown_twist().is_empty() and _snapshot() != before
	_commit(before)
	return true


## Any blade count from 1 up; 0 or fewer is not a propeller and changes nothing.
func set_blades(count: int) -> void:
	if count < MIN_BLADES:
		return
	var before := _snapshot()
	doc.blades = count
	if doc.chord_is_assumed:
		doc.chord = PropellerDocument.generate_chord(doc.diameter_mm, doc.blades)
	_commit(before)


func set_hub_g(grams: float) -> void:
	if not is_finite(grams) or grams < HUB_RANGE_G.x:
		return
	var before := _snapshot()
	var next := snappedf(grams, STEP_HUB_G)
	hub_assumed = hub_assumed and next == hub_g
	hub_g = next
	_commit(before)


func set_pad_mm(millimetres: float) -> void:
	var before := _snapshot()
	pad_mm = clampf(snappedf(millimetres, STEP_PAD_MM), 0.0, pad_limit_mm())
	_commit(before)


func set_blade_material(material_id: Variant) -> void:
	var before := _snapshot()
	doc.material_id = String(material_id)
	_commit(before)


func set_thickness(ratio: float) -> void:
	var snapped_ratio := snappedf(ratio, STEP_THICKNESS)
	if not is_finite(ratio) or snapped_ratio < MIN_THICKNESS or snapped_ratio > MAX_THICKNESS:
		return
	var before := _snapshot()
	doc.thickness_ratio = snapped_ratio
	_commit(before)


func set_chord_measured(measured: bool) -> void:
	var before := _snapshot()
	doc.chord_is_assumed = not measured
	_commit(before)


func add_chord_station() -> void:
	var before := _snapshot()
	doc.chord = PlanformEdits.insert_station(doc.chord, caret_r_frac, doc)
	_commit(before)


func remove_chord_station() -> void:
	var before := _snapshot()
	doc.chord = PlanformEdits.remove_station(doc.chord, PlanformEdits.nearest_station(doc.chord, caret_r_frac))
	_commit(before)


func add_twist_station() -> void:
	var before := _snapshot()
	_write_twist(PlanformEdits.insert_twist_station(twist_editor.table(), caret_r_frac, doc))
	_commit(before)


func remove_twist_station() -> void:
	var before := _snapshot()
	var table := twist_editor.table()
	_write_twist(PlanformEdits.remove_station(table, PlanformEdits.nearest_station(table, caret_r_frac)))
	_commit(before)


func _write_twist(table: PackedFloat64Array) -> void:
	doc.twist = table
	doc.twist_mode = PropellerDocument.TWIST_MODE_AUTHORED


func use_helix() -> void:
	var before := _snapshot()
	doc.twist_mode = PropellerDocument.TWIST_MODE_GEOMETRIC
	doc.twist = PackedFloat64Array()
	pitch_offer_open = false
	_commit(before)


func keep_drawn() -> void:
	pitch_offer_open = false
	_rederive()


## Where chord, twist, section and ring all look. Moves no figure.
func set_caret(r_frac: float) -> void:
	caret_r_frac = clampf(r_frac, 0.0, 1.0)
	chord_editor.set_caret(caret_r_frac)
	twist_editor.set_caret(caret_r_frac)
	section_view.set_r_frac(caret_r_frac)
	blade_view.set_caret(caret_r_frac)
	_show_caret()


func _show_caret() -> void:
	section_caption.text = "Section at %d%% of radius" % roundi(caret_r_frac * 100.0)


# ---------------------------------------------------------------------------
# History: the blade plus the hub and pad, which are edits here but not yet in the document. The name
# is not a step, so an undo never retypes it.
# ---------------------------------------------------------------------------

func _snapshot() -> Dictionary:
	var blade := doc.to_dictionary()
	blade.erase("name")
	return {"doc": blade, "hub_g": hub_g, "hub_assumed": hub_assumed, "pad_mm": pad_mm}


func _push(snapshot: Dictionary) -> void:
	_undo.append(snapshot)
	if _undo.size() > BladeHistory.MAX_DEPTH:
		_undo.remove_at(0)
	_redo.clear()


## Called by a canvas just before its gesture's first change.
func _record() -> void:
	_push(_snapshot())


## A press that changed nothing leaves no step.
func _commit(before: Dictionary) -> void:
	if _snapshot() != before:
		_push(before)
		_clear_save_verdict()
	_rederive()


func _restore(snapshot: Dictionary) -> void:
	var kept_name := doc.name
	doc = PropellerDocument.from_dictionary(snapshot["doc"])
	doc.name = kept_name
	hub_g = float(snapshot["hub_g"])
	hub_assumed = bool(snapshot["hub_assumed"])
	pad_mm = float(snapshot["pad_mm"])
	chord_editor.set_document(doc)
	twist_editor.set_document(doc)
	pitch_offer_open = false
	_rederive()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snapshot())
	_restore(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snapshot())
	_restore(_redo.pop_back())


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_Z and (key.ctrl_pressed or key.meta_pressed):
		if key.shift_pressed:
			redo()
		else:
			undo()
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	super(event)


# ---------------------------------------------------------------------------
# Figures
# ---------------------------------------------------------------------------

## Every figure as a number, in the units it is shown in. `thrust_g` and `power_w` are 0 when the
## solve refuses, and `refusal` says why.
func figures() -> Dictionary:
	var at := PropTunnel.point(PropTunnel.geometry_of(doc), rpm, 0.0)
	var mass := BladeGeometry.prop_mass_g(doc, materials, hub_g)
	return {
		"thrust_g": float(at.get("thrust_n", 0.0)) * 1000.0 / 9.80665,
		"power_w": float(at.get("power_w", 0.0)),
		"refusal": String(at.get("reason", "")),
		"mass_g": mass,
		"cg_mm": BladeGeometry.blade_cg_mm(doc),
		"inertia_gcm2": BladeGeometry.blade_inertia_kg_m2(doc, materials) * 1e7,
		"tip_speed_mps": PropStructure.tip_speed_mps(doc, rpm),
		"tip_mach": PropTunnel.tip_mach(doc.diameter_mm * 0.001, rpm),
		"blade_pass_hz": PropStructure.blade_pass_hz(doc, rpm),
		"mount_hz": SoftMount.f_n_hz(pad_mm * 0.001, VibrationModel.tip_mass_kg(motor, mass), mount_spec),
	}


## The shaft the bore fits, mm: one the builder set, else the motor record's, else assumed from the size table.
func shaft_mm() -> float:
	if shaft_set_mm > 0.0:
		return shaft_set_mm
	var held := float(motor.get("specs", {}).get("shaft_mm", 0.0))
	return held if held > 0.0 else assumed_shaft_mm(motor)


## True when nobody stated this shaft: no record names one, so the sheet and the tab say assumed.
func shaft_is_assumed() -> bool:
	return shaft_set_mm <= 0.0 and float(motor.get("specs", {}).get("shaft_mm", 0.0)) <= 0.0


## No shelf motor names a shaft, and the picture's stator/9 guess gives 2.4 mm on a 22 mm stator, whose
## props fit 5 mm. So: the nearest stator in the size table, its largest shaft. Too small can be drilled.
static func assumed_shaft_mm(p_motor: Dictionary) -> float:
	var stator := float(p_motor.get("specs", {}).get("stator_diameter_mm", 0.0))
	var cfg := MotorConfigs.load_default()
	var best := FALLBACK_SHAFT_MM
	var gap := INF
	for s: Dictionary in cfg.sizes():
		var d := absf(float(s.get("stator_diameter_mm", 0.0)) - stator)
		var options: Array = s.get("shaft_mm_options", [])
		if d < gap and not options.is_empty():
			gap = d
			best = float(options.max())
	return best


func step_shaft(delta_mm: float) -> void:
	set_shaft_mm(shaft_mm() + delta_mm)


## Any shaft from MIN_SHAFT_MM up (a 1 mm micro motor to a 20 mm heavy one).
func set_shaft_mm(value: float) -> void:
	if not is_finite(value) or snappedf(value, 0.01) < MIN_SHAFT_MM:
		return
	shaft_set_mm = snappedf(value, 0.01)
	_rederive()


## The bore in the file: the shaft plus the app's default printed fit on every side.
func bore_mm() -> float:
	return shaft_mm() + 2.0 * PrintSettings.DEFAULT_CLEARANCE_MM


## The making sheet (PropSheet), put on the clipboard. Returns the text.
func copy_specs() -> String:
	var text := PropSheet.to_text(self)
	DisplayServer.clipboard_set(text)
	return text


## Writes the same sheet to `path`. True when the file was written, and a failure is on the bar.
func save_specs(path: String) -> bool:
	var ctx := OpCtx.for_file("", ProjectLibrary.root, CustomParts.SAVE_PATH, catalog, false)
	ctx.prop_shell = self   # the sheet of exactly this designer, motor and all
	# The dialog only offers folders that exist; the op would make a missing one for an agent, so the room says no first.
	if not DirAccess.dir_exists_absolute(path.get_base_dir()) or not Ops.run("export_prop_specs", ctx, {"document": doc.to_dictionary(), "path": path})["ok"]:
		_set_status("Not saved: could not write that file.", true)
		return false
	return true


## This prop as a part the rest of the app can fly, from a copy: publishing stamps its document.
func flyable_record(p_part_id: String) -> Dictionary:
	var copy := PropellerDocument.from_dictionary(doc.to_dictionary())
	var rec := CustomPropellers.record_from_document(copy, materials, "on the prop designer's stand")
	rec["part_id"] = p_part_id
	rec["mass_g"] = float(rec.get("mass_g", 0.0)) + hub_g
	return rec


# ---------------------------------------------------------------------------
# Opening and saving (CustomParts.put_record, as the pack and motor designers do)
# ---------------------------------------------------------------------------

## A saved prop, to edit. A drawn one reopens under its id. A typed one, or one whose blade cannot be
## read, opens as a NEW prop with its size, so a save never overwrites what is held.
func open_prop(p_part_id: String) -> void:
	var rec := CustomPropellers.load_from(store_path).get_record(p_part_id)
	if rec.is_empty():
		return
	var authored := PropellerDocument.authored_blade_of(rec)
	doc = authored if authored != null else PropellerDocument.from_catalog_prop(rec)
	var held: Dictionary = rec.get(CustomPropellers.DESIGN_KEY, {})
	part_id = p_part_id if authored != null else ""
	source_name = String(rec.get("name", ""))
	hub_assumed = bool(held.get("hub_assumed", not held.has("hub_g")))
	hub_g = float(held["hub_g"]) if held.has("hub_g") else default_hub_g(doc, materials)
	structure.heavy_mg = float(held.get("heavy_mg", CustomPropellers.DEFAULT_HEAVY_MG))
	_undo.clear()
	_redo.clear()
	DsUi.set_line_text(name_field, doc.name)
	chord_editor.set_document(doc)
	twist_editor.set_document(doc)
	pitch_offer_open = false
	_set_status(_open_note(rec, authored != null), false)
	_rederive()


## Opens a blade drawn in the old Propulsion room (a `BladeLibrary` file) as a NEW prop: its planform,
## twist, material and thickness come with it; saving makes a part of its own. False when the file
## cannot be read.
func open_blade_file(path: String) -> bool:
	var loaded := BladeLibrary.load_blade(path)
	if loaded == null:
		_set_status("Could not open %s" % path.get_file(), true)
		return false
	doc = loaded
	source_name = doc.name
	part_id = ""
	doc.id = ""
	doc.published_mass_g = 0.0
	hub_assumed = true
	hub_g = default_hub_g(doc, materials)
	_undo.clear()
	_redo.clear()
	DsUi.set_line_text(name_field, doc.name)
	chord_editor.set_document(doc)
	twist_editor.set_document(doc)
	pitch_offer_open = false
	_set_status("Opened the drawn blade %s. Saving makes a new prop." % doc.name, false)
	_rederive()
	return true


## The Lab's way in: the part its rail and inspector are looking at. A saved prop opens as `open_prop`
## does; a shelf prop starts a new one from its figures, so a save never claims to be the vendor's.
func open_part(prop: Dictionary) -> void:
	var id := String(prop.get("part_id", ""))
	if PartsCatalog.is_custom(id) and not CustomPropellers.load_from(store_path).get_record(id).is_empty():
		open_prop(id)
		return
	if prop.is_empty():
		return
	_take_prop(prop)
	part_id = ""
	_undo.clear()
	_redo.clear()
	DsUi.set_line_text(name_field, doc.name)
	chord_editor.set_document(doc)
	twist_editor.set_document(doc)
	pitch_offer_open = false
	_rederive()


func _open_note(rec: Dictionary, readable: bool) -> String:
	if readable:
		return ""
	return NOTE_UNREADABLE if PropellerDocument.has_unreadable_blade(rec) else NOTE_TYPED


## Saves under the current id (a new prop gets one). "" when refused or not written; the bar says so.
func save() -> String:
	return _write(part_id)


## A new prop from this one, never touching the one opened. With the name unchanged it is "<name> copy".
func save_as() -> String:
	return _write(part_id, true)


func _write(previous_id: String, as_copy := false) -> String:
	var ctx := OpCtx.for_file("", ProjectLibrary.root, store_path, null, false)
	ctx.materials = materials
	var done := Ops.run("save_prop", ctx, {"document": doc.to_dictionary(), "hub_g": hub_g, "hub_assumed": hub_assumed,
		"heavy_mg": structure.heavy_mg, "part_id": previous_id, "as_copy": as_copy})
	if not done["ok"]:
		_set_status(String(done["error"]), true)
		return ""
	var id := String(done["part_id"])
	doc.name = String(done["name"])
	DsUi.set_line_text(name_field, doc.name)
	part_id = id
	doc.id = id
	_set_status("Saved", false)
	saved.emit(id)
	return id


## "Saved" and "Not saved" describe the last press, so an edit ends them. Notes about the prop stay.
func _clear_save_verdict() -> void:
	if status_label.text == "Saved" or status_label.text.begins_with("Not saved"):
		_set_status("", false)


## A problem from outside this prop (old drafts that did not come across), in amber on the bar.
func show_warning(text: String) -> void:
	_set_status(text, true)


func _set_status(text: String, warn: bool) -> void:
	status_label.text = text
	if warn:
		status_label.add_theme_color_override("font_color", DesignSpace.WARN_INK)
	else:
		status_label.remove_theme_color_override("font_color")


## The typed path, kept: six fields and a source, for a prop nobody draws.
func open_typed_dialog() -> CustomPropellerDialog:
	var dialog := CustomPropellerDialog.new()
	dialog.store_path = store_path
	dialog.propeller_saved.connect(func(id: String): saved.emit(id))
	add_child(dialog)
	if dialog.is_inside_tree():
		dialog.popup_centered()
	return dialog


func _set_fig(key: String, text: String, tag: String) -> void:
	(_figs[key] as Label).text = text
	(_figs[key + "_tag"] as Label).text = tag


func _rederive() -> void:
	derive_count += 1
	_syncing = true
	var inches := doc.diameter_mm / PropellerDocument.INCH_TO_MM
	diameter_value.text = "%.1f in" % inches
	pitch_value.text = "%.1f in" % (doc.pitch_mm / PropellerDocument.INCH_TO_MM)
	blades_value.text = str(doc.blades)
	hub_value.text = ("~%.1f g" if hub_assumed else "%.1f g") % hub_g
	pad_value.text = "%.1f mm" % pad_mm
	sync_typed(diameter_box, inches)
	sync_typed(pitch_box, doc.pitch_mm / PropellerDocument.INCH_TO_MM)
	sync_typed(blades_box, float(doc.blades))
	sync_typed(hub_box, hub_g)
	_mark_chips(material_row, MATERIALS, doc.material_id)
	var material_name := String(materials.get_material(doc.material_id).get("name", doc.material_id))
	summary_label.text = "%s, from %s. %s%s" % [doc.name if doc.name != "" else "Unnamed prop", source_name,
		material_name, ". Chord assumed." if doc.chord_is_assumed else "."]

	var f := figures()
	var model := "at %d rpm, model" % int(rpm)
	if String(f["refusal"]) != "":
		_set_fig("thrust", "–", String(f["refusal"]))
		_set_fig("power", "–", "")
	else:
		_set_fig("thrust", ForceText.newtons(float(f["thrust_g"]), 2), model)
		_set_fig("power", "%.0f W" % float(f["power_w"]), model)
	_set_fig("mass", "%.2f g" % float(f["mass_g"]), "solid section, with hub")
	_set_fig("cg", "%.1f mm" % float(f["cg_mm"]), "from the shaft")
	_set_fig("inertia", "%.1f g·cm²" % float(f["inertia_gcm2"]), "blades only")
	_set_fig("tip_speed", "%.0f m/s" % float(f["tip_speed_mps"]), model)
	_set_fig("tip_mach", "%.2f" % float(f["tip_mach"]), model)
	_set_fig("blade_pass", "%.0f Hz" % float(f["blade_pass_hz"]), model)
	if is_inf(float(f["mount_hz"])):
		_set_fig("mount", "No pad", "motor bolted hard")
	else:
		_set_fig("mount", "%.0f Hz" % float(f["mount_hz"]), "pad natural frequency (est.)")

	thickness_value.text = "%d %%" % roundi(doc.thickness_ratio * 100.0)
	var drawn := not doc.flown_twist().is_empty()
	twist_note.text = TWIST_DRAWN_NOTE if drawn else TWIST_HELIX_NOTE
	(find_child("TwistHelix", true, false) as Button).disabled = not drawn
	measured_toggle.set_pressed_no_signal(not doc.chord_is_assumed)
	pitch_offer.visible = pitch_offer_open and drawn
	undo_button.disabled = _undo.is_empty()
	redo_button.disabled = _redo.is_empty()
	chord_editor.queue_redraw()
	twist_editor.queue_redraw()
	_show_caret()

	_mark_chips(tab_row, TABS, active_tab)
	var in_tunnel := active_tab == "tunnel"
	var in_figures := active_tab == "figures"
	summary_label.visible = in_figures
	figures_box.visible = in_figures
	tunnel.visible = in_tunnel
	stand.visible = active_tab == "stand"
	structure.visible = active_tab == "structure"
	make.visible = active_tab == "make"
	compare_row.visible = in_tunnel or stand.visible or in_figures
	compare_tip_label.visible = in_figures and compare_id != ""
	compare_tip_label.text = compare_tip_text()
	_show_effect()
	if in_tunnel:
		tunnel.refresh(doc, rpm)
	elif stand.visible:
		stand.refresh()
	elif structure.visible:
		structure.refresh()
	elif make.visible:
		make.refresh()
	blade_view.set_station_shade(tunnel.shade_table if in_tunnel else PackedFloat64Array())
	blade_view.set_inflow(tunnel.inflow_table if in_tunnel else PackedFloat64Array())
	blade_view.show_propeller({"specs": {"diameter_inches": inches, "blades": doc.blades}}, doc)
	section_view.set_document(doc)
	_syncing = false
