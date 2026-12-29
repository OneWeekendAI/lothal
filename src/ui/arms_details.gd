class_name ArmsDetails
extends AirframePanel
## The Arms tab — airframe.md §4.2-§4.5, read out for the arm this frame actually has.
##
## ## Why arms are a tab and not a rail
##
## Every other entry in the Glass Bench dropdown is a rail: a list of catalog parts you pick from.
## An arm is not a part. You do not buy four arms and fit them; they are cut from the same sheet as
## the frame, and §2 settled that an arm is a plate with a declared centreline rather than a
## different kind of object. So there is nothing to pick, and a picker with nothing in it would be
## a worse lie than no picker. What there IS is a beam with numbers, which is an inspector.
##
## ## Every figure here is LOAD-INDEPENDENT, and that is the design, not a limitation
##
## This tab used to show tip droop at hover, tip droop at full thrust, and the first mode with the
## motor fitted. All three are real numbers and none of them is a property of a FRAME: they need a
## motor's mass and a propeller's thrust, which is to say they need an aircraft nobody has designed
## while they are drawing an arm. The old tab took them from whatever build happened to be loaded,
## so the arm you were looking at was described in terms of a freestyle quad you had not chosen.
##
## What is here instead is the same physics asked a question the geometry can answer:
##
##   - **Tip stiffness, N/m** replaces droop. Droop IS this number divided into a force; a reader
##     with a thrust figure gets their droop with one division, and a reader without one is not
##     shown a number about somebody else's motor.
##   - **Bending stiffness EI** is the quantity underneath it, quoted because it is what changes
##     when you edit the outline and it is comparable between frames of different lengths.
##   - **The BARE first mode** stays, because a bare arm is a frame's own property. The loaded mode
##     — the one the gyro actually sees, and lower by a factor of four on a 5" — belongs to the room
##     that knows which motor is fitted. That the two differ by that much is the reason this tab
##     says "bare" in the row label rather than quietly implying it is the whole answer.
##   - **Stress per newton** replaces stress at full thrust, and **twist per newton-metre** replaces
##     twist under a reference couple, for the same reason and with the same arithmetic left to a
##     reader who has a load.
##
## ## Where the numbers come from
##
## `ArmProfile` measures `b(s)` off the arm plate's own outline (§10 q1), so this tab works on a
## frame you drew a minute ago. It no longer reads `arm_width_mm` from the catalog — a field one
## frame in fifteen carries, which is why fourteen of these rows used to be dashes.
##
## Everything is quoted against `ArmBeam`'s root-fixity factor, which is a declared guess (§5.4).
## The row says so rather than a footnote saying so.

const SPEC_ROWS := [
	{"key": "arm_length", "label": "Arm (centre→motor)"},
	{"key": "held_length", "label": "Held by the centre plate"},
	{"key": "free_length", "label": "Free length used for bending"},
	{"key": "section", "label": "Section where held (b × t)"},
	{"key": "taper", "label": "Taper (grip → tip)"},
	{"key": "material", "label": "Cut from"},
	{"key": "arm_mass", "label": "Mass, one arm"},
	{"key": "arms_mass", "label": "Mass, all arms"},
	# ---- STIFFNESS AND THE MODE (§4.2, §4.3) ----
	{"key": "k_tip", "label": "Tip stiffness, as drawn (tapered)"},
	{"key": "bending_stiffness", "label": "Bending stiffness EI (root)"},
	{"key": "mode_bare", "label": "1st mode, bare arm (no motor)"},
	{"key": "root_fixity", "label": "Root fixity assumed"},
	# ---- STRENGTH AND SLOP (§4.4, §4.5) ----
	{"key": "stress_root", "label": "Root stress per newton"},
	{"key": "torsion", "label": "Twist per N·m"},
	# ---- CRASH STRENGTH, AS A RANKING (airframe gaps G4, ArmStrength) ----
	{"key": "break_load", "label": "Breaking load at motor"},
	{"key": "strength_like", "label": "Strength vs catalog"},
	{"key": "strength_rank", "label": "Rank among catalog"},
	# ---- CRASH (FRAME-100 C1/C2, CrashImpact) ----
	{"key": "crash_speed", "label": "Breaks at (crash speed)"},
	{"key": "breaks_first", "label": "Breaks first (a crash on one arm)"},
	{"key": "arm_replaceable", "label": "Arm replaceable"},
]

## Rows that exist only when they have something to say (not part of the always-present sheet): the catalogue's own arm length,
## when it differs from the drawing's.
const CONDITIONAL_ROWS := [
	{"key": "catalogue_arm", "label": "Catalogue arm length"},
]

## What the strength rows may and may not claim, said under them on every page — the Lab dock hides
## the shared footer (`set_footer_visible`), and this sentence must not go with it.
const STRENGTH_NOTE := "Strength ranks arms under one steady load at the motor. The crash speed is a bracket from " \
	+ "energy conservation (the whole aircraft on one arm, to the motor and prop alone), with a carbon strength that is " \
	+ "itself characteristic: it says roughly when an arm breaks, not that a crash is survived. The bolted joints are " \
	+ "not part of this arm figure: the motor screws and (once drawn) the arm bolts are checked under a push on the Tests tab, " \
	+ "and the standoffs are not computed anywhere. Slots, pockets and holes are taken out of the arm's width at every section; no " \
	+ "stress-concentration factor is included at their edges. Catalog arms are Lothal's generated presets of the plate frames (widths assumed where " \
	+ "unpublished); a moulded frame has no plate arm to rank."

var _strength_note: Label
## Answers that several rows of one refresh share, dropped when the tab is rendered again (`render`).
var _facts_memo: Dictionary = {}
## The tube-arm block (tube-arm spec section 8): shown, with the plate rows hidden, when the fitted frame has a tube arm model.
var _tube_grid: VBoxContainer
var _tube_table: FactTable
var _tube_values := {}
var _tube_rows: Array = []
## The fitted frame's specs, for its arm count: a generated document draws four arms whatever the class has.
var _frame_specs: Dictionary = {}
## "Push the arms" (PushCases): how the frame is pushed and what each distinct arm goes through. Below every other row, for plate,
## tube and moulded frames alike.
var _push: PushCasesView
var _push_build: Build = null
var _crash: CrashView
var _push_tip_kg := 0.0
## The fitted frame's catalogue record (its published arm length and its source), kept for the "Catalogue arm length" row.
var _frame_record: Dictionary = {}
## The fitted build's masses for the crash rows (whole aircraft, motor + prop), kg; zero until render_tube is given a build.
var _mass_whole_kg := 0.0
var _mass_tip_kg := 0.0

## The presentation (templates T2-T5): a FigureStrip of three headline figures, then the facts in three FactTables, with every
## long caveat as a numbered footnote in a DocSection under them. The old label grid (`_specs_grid`, `_detail_values`) is kept
## hidden and filled, because it is the panel's text seam (`rendered_text`) and every reader of it is a test.
var _plate_box: VBoxContainer
var _strip: FigureStrip
var _tables := {}   # group id -> FactTable
var _notes: Array = []
var _notes_box: VBoxContainer
var _about: DocSection
## Two columns when the panel is wide (facts left; notes, warnings and the about text right), one when narrow. A BoxContainer, so
## the switch is its `vertical` flag and nothing is re-parented.
var _cols: BoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _wide := false

## The panel width from which the right half of the page is used instead of left empty.
## In logical pixels: the window scales its canvas, so the 1600x900 screen's sheet is 1180 wide here and 1280x800's is narrower.
const TWO_COLUMN_AT := 1140.0

const GROUPS := [
	{"id": "geometry", "title": "Arm geometry", "keys": ["arm_length", "catalogue_arm", "held_length", "free_length", "section", "taper", "material", "arm_mass", "arms_mass"]},
	{"id": "stiffness", "title": "Stiffness and first mode",
		"keys": ["k_tip", "bending_stiffness", "mode_bare", "root_fixity", "stress_root", "torsion"]},
	{"id": "strength", "title": "Strength and crash",
		"keys": ["break_load", "strength_like", "strength_rank", "crash_speed", "breaks_first", "arm_replaceable"]},
]
## Facts whose value is a sentence: a left-aligned line of their own, never a right-aligned cell.
const WIDE_KEYS := ["strength_like", "strength_rank", "crash_speed", "breaks_first", "arm_replaceable"]
const HEADLINE := [
	{"key": "arm_length", "label": "Arm length"},
	{"key": "mode_bare", "label": "First mode, bare"},
	{"key": "break_load", "label": "Breaking load"},
]
## Said under every figure that rests on where the arm is held, when the centre plate that holds it is a generator's fraction of arm
## length and not a drawing (`ArmClamp.NOT_PUBLISHED`).
const GRIP_NOTE := "Not sourced: the centre plate size not published, so where the arm is held is the app's own guess, and every figure resting on it is an estimate."
## Said under the free length only while a centre plate that does not touch the arm is holding it part-way (`ArmClamp`).
const PARTIAL_HOLD_NOTE := "A centre plate that does not touch the arm holds it in proportion: fully at contact, not at all one arm thickness away. That is our assumption, not a measurement."
## The assumption a tube arm carries in place of a width: its size and stiffness stand in for a tube nobody named.
const TUBE_NOTE := "The tube's outer diameter, wall and stiffness figures are assumed: no source names this tube, so every figure computed from them is an estimate."
const WIDTH_NOTE := "The arm width is assumed: no vendor publishes one, so every figure computed from it is an estimate."


func _init() -> void:
	super(SPEC_ROWS)


## As wide as the tables and prose want. The hidden label grid is a text seam only, so its (long) values must not size the panel.
func content_width() -> float:
	return _content.get_combined_minimum_size().x + LothalTheme.SPACE_2 * 2


func _make_warning_list() -> WarningList:
	return NoticeList.new(280)


func _build_footer(root: VBoxContainer) -> void:
	_specs_grid.visible = false
	_title.visible = false
	var old_rule := root.get_child(1)
	if old_rule is HSeparator:
		old_rule.visible = false
	_cols = BoxContainer.new()
	_cols.vertical = true
	_cols.add_theme_constant_override("separation", LothalTheme.SPACE_6)
	root.add_child(_cols)
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cols.add_child(_left)
	_right = VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_cols.add_child(_right)
	_plate_box = VBoxContainer.new()
	_left.add_child(_plate_box)
	_strip = FigureStrip.new()
	_plate_box.add_child(_strip)
	for g in GROUPS:
		_plate_box.add_child(SectionHeading.new(str(g["title"])))
		var table := FactTable.new(_notes)
		_tables[g["id"]] = table
		_plate_box.add_child(table)
	_tube_grid = VBoxContainer.new()
	_tube_grid.visible = false
	_tube_table = FactTable.new([])
	_tube_grid.add_child(_tube_table)
	_left.add_child(_tube_grid)
	_push = PushCasesView.new()
	_left.add_child(_push)
	_left.move_child(_push, 0)
	_crash = CrashView.new()
	_crash.map_block = _push.map_block
	_left.add_child(_crash)
	_left.move_child(_crash, 1)
	_notes_box = VBoxContainer.new()
	_right.add_child(_notes_box)
	super(_right)
	# The footer prose is one DocSection under everything: the strength note, then the frame's one-line summary.
	_about = DocSection.new("About these figures")
	_strength_note = _about.add_paragraph(STRENGTH_NOTE)
	_footer_note.get_parent().remove_child(_footer_note)
	_footer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_footer_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_footer_note.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	_footer_note.add_theme_color_override("font_color", LothalTheme.TEXT_FAINT)
	_about.add_child(_footer_note)
	_right.add_child(_about)


## True when a panel this wide has room for two columns.
static func two_columns_for(width: float) -> bool:
	return width >= TWO_COLUMN_AT


## Lays the page out for a panel of this width: two columns from `TWO_COLUMN_AT`, one below it. Called by the host on every
## fit (a Control's `resized` does not fire outside the tree, so the decision is a plain predicate a suite can ask).
func apply_width(width: float) -> void:
	_wide = two_columns_for(width)
	if _cols != null:
		_cols.vertical = not _wide
		_right.custom_minimum_size.x = float(Tpl.TEXT_MAX_W) if _wide else 0.0
		_place_push()


## "Push the arms" sits at the top of the right column when the page has two (that half is otherwise empty), with the notes below
## it; on a narrow page it is the first thing in the single column, before the arm geometry.
func _place_push() -> void:
	if _push == null or _left == null or _right == null:
		return
	var home: Node = _right if _wide else _left
	if _push.get_parent() != home:
		_push.get_parent().remove_child(_push)
		home.add_child(_push)
	home.move_child(_push, 0)
	if _crash != null:
		if _crash.get_parent() != home:
			_crash.get_parent().remove_child(_crash)
			home.add_child(_crash)
		home.move_child(_crash, 1)


## Which column "Push the arms" is in: "right" on a wide page, "left" (stacked at the top) on a narrow one.
func push_column() -> String:
	return "right" if _push != null and _push.get_parent() == _right else "left"


func is_two_column() -> bool:
	return _wide


func render_rows(title_text: String) -> void:
	_facts_memo.clear()
	super(title_text)
	_rebuild_facts()
	_update_push()


## Repaints the strip, the three tables and the footnotes from `fact()`.
func _rebuild_facts() -> void:
	if _strip == null:
		return
	_notes.clear()
	var figures: Array = []
	for h in HEADLINE:
		var f := fact(str(h["key"]))
		figures.append({"label": h["label"], "value": f["value"], "unit": f["unit"], "tag": f["tag"], "unknown": f["value"] == "—"})
	_strip.set_figures(figures)
	# What is assumed about the arm's width, tube or grip is said ONCE, above the notes, not again inside every note that rests on it.
	var shared := _width_note()
	var used_shared := false
	for g in GROUPS:
		var table: FactTable = _tables[g["id"]]
		table.clear()
		for key in g["keys"]:
			if key == "catalogue_arm" and not catalogue_arm_shown():
				continue
			var f := fact(str(key))
			var note := str(f["note"])
			if shared != "" and note.contains(shared):
				note = note.replace(" " + shared, "").replace(shared, "").strip_edges()
				used_shared = true
			table.add_fact(str(f["label"]), str(f["value"]), str(f["unit"]), str(f["tag"]), note, key in WIDE_KEYS, "", str(f.get("arm", "")))
	for c in _notes_box.get_children():
		_notes_box.remove_child(c)
		c.queue_free()
	# A tube frame hides the plate rows, and their footnotes (arm width assumed, 0/90 layup cut from the sheet, slots) say
	# nothing true of a tube: no row on the page carries their markers, so none are shown.
	if tube_shown():
		# A tube arm: the plate notes say nothing true of it. What IS assumed about the tube is said once, here.
		if _width_is_assumed():
			var tube_doc := DocSection.new("Notes")
			tube_doc.add_paragraph(TUBE_NOTE)
			_notes_box.add_child(tube_doc)
	elif not _notes.is_empty() or used_shared:
		var doc := DocSection.new("Notes")
		if used_shared:
			doc.add_paragraph("Assumed throughout: " + shared)
		for line in FactTable.footnote_paragraphs(_notes):
			doc.add_paragraph(line)
		_notes_box.add_child(doc)


## The footnote under the strength rows, as shown. A test seam beside `rendered_text()`.
func strength_note_text() -> String:
	return _strength_note.text if _strength_note != null and _strength_note.visible else ""


## The arm's strength rating against the shipped catalog (ArmStrength.rate), or {} with no arm.
func strength_rating() -> Dictionary:
	# Asked for by four rows of one refresh: rated once (the memo is dropped by `render`).
	if not _facts_memo.has("rating"):
		var beam := arm_beam()
		_facts_memo["rating"] = {} if beam == null else ArmStrength.rate(beam, materials(),
			ArmStrength.default_references(materials()), _drawn_arm_mm())
	return _facts_memo["rating"]


## Centre to motor off the drawn motors, measured once per refresh.
func _drawn_arm_mm() -> float:
	if not _facts_memo.has("arm_mm"):
		_facts_memo["arm_mm"] = float(FittedFrame.drawn(_document)["arm_mm"])
	return float(_facts_memo["arm_mm"])


## Gives the page the catalogue frame it describes (for the "Catalogue arm length" row) when it is not rendered through
## `render_tube`. True when that changed what is shown, so the caller knows to render again.
func set_catalogue_frame(frame: Dictionary) -> bool:
	var changed := frame != _frame_record
	_frame_record = frame
	return changed


## Every arm's centre-to-motor distance off the drawn motors, mm (empty when no motor is drawn).
func _motor_distances_mm() -> Array:
	var out: Array = []
	if _document != null:
		for motor in _document.motors:
			out.append(AirframeDocument.point_of((motor as Dictionary).get("position_mm", [0.0, 0.0])).length())
	return out


## Whether two lengths read differently once shown to the whole millimetre.
static func _differs_shown(a: float, b: float) -> bool:
	return absf(a - b) >= 0.5


## The maker's published arm length, mm, when it differs from the drawing the aircraft flies (`specs.arm_published_mm`, written by
## PartsCatalog from the drawing). 0 when this page is not showing a catalogue frame, or the two agree (a frame the builder edited
## in the Lab arrives already carrying its flown length, not the catalogue's).
func _catalogue_arm_mm() -> float:
	if _frame_record.is_empty() or _frame_record.has("drawn_edit"):
		return 0.0
	if _document == null or str(_frame_record.get("part_id", "")) != _document.id:
		return 0.0
	return float((_frame_record.get("specs", {}) as Dictionary).get("arm_published_mm", 0.0))


## True when the maker's published arm length is kept as a note: it differs from the drawing, which is what flies.
func catalogue_arm_shown() -> bool:
	return _catalogue_arm_mm() > 0.0


## True when the drawn arms are not all the same length (to the shown millimetre), so no single figure stands for them.
func _arms_differ_in_length() -> bool:
	var d := _motor_distances_mm()
	if d.size() < 2:
		return false
	return _differs_shown(float(d.min()), float(d.max()))


## True when a centre plate holds some arm only part-way (`ArmClamp`): that fraction is this program's assumption.
func partial_hold_acting() -> bool:
	if _document == null:
		return false
	for plate in arm_plates():
		if bool(ArmClamp.hold(_document, plate)["partial"]):
			return true
	return false


## The arm a figure comes from, in plain words, when the arms are not all alike; "" when they are (nothing extra is shown).
func _arm_name(modal: bool) -> String:
	var arms := arm_set()
	if not bool(arms.get("differs", false)):
		return ""
	return str(arms["modal_label"] if modal else arms["weakest_label"])


## The sentence that says some arm could not be measured and that the figures cover the others only; "" when every arm was.
func _unmeasured_note() -> String:
	var names: Array = arm_set().get("unmeasured", [])
	if names.is_empty():
		return ""
	return "The %s arm could not be measured (its centreline leaves its plate, or it lies wholly inside the plate that holds it), so these figures cover the other arms only." % " and ".join(names)


## The arm's name as the line under a figure ("back left arm"), "" when the arms are alike. Never part of the unit.
func _arm_line(modal: bool) -> String:
	var name_text := _arm_name(modal)
	return "" if name_text == "" else "%s arm" % name_text


## True when this frame's arm width is a generated assumption rather than something authored or
## published — see `AirframeDocument.PLATE_WIDTH_ASSUMED`. Every beam figure below is linear or
## worse in the width, so when it is assumed, so are they, and §8 requires that to travel with the
## number rather than sit in a legend.
func _width_is_assumed() -> bool:
	var plates := arm_plates()
	if plates.is_empty():
		return false
	return bool((plates[0] as Dictionary).get(AirframeDocument.PLATE_WIDTH_ASSUMED, false))


## A tier word from the physics (any old spelling) as one of the five tags. An unstated tier is an estimate, not a claim.
static func _tag_of(raw: String) -> String:
	return SourceTag.truth(raw)


## The tag of a figure computed from the arm's width: an estimate while that width is a guess, else the physics' own tier.
func _beam_tag(base: String) -> String:
	return SourceTag.truth(base, {}, [geometry_tag(), SourceTag.ESTIMATE if _grip_assumed() else SourceTag.DERIVED])


## True when where this arm is held rests on a centre plate nobody published or drew (`ArmClamp`), and the design is not the
## builder's own drawing.
func _grip_assumed() -> bool:
	return _document != null and not user_drawn and bool(ArmClamp.hold_of(_document)["assumed"])


## How many of the catalogue frames this arm is ranked against rest on an unpublished centre plate size.
func _assumed_references() -> int:
	var n := 0
	for ref in ArmStrength.default_references(materials()):
		if bool(ref["clamp_assumed"]):
			n += 1
	return n


## The tag of a stiffness figure. It multiplies the modulus, and a carbon sheet's modulus depends on the layup and the way the arm
## was cut (the Cut-from row says so), so it is an estimate for any anisotropic stock; `fixity` marks the figures that also
## rest on the assumed root clamp (tip stiffness, the first mode), which are estimates whatever the stock.
func _stiffness_tag(fixity: bool) -> String:
	if fixity or _grip_assumed() or (_document != null and materials().is_anisotropic(_document.material_id)):
		return SourceTag.ESTIMATE
	return _beam_tag("engineering-grade")


## The caveat that travels with a figure computed from the arm's width, when that width is assumed.
func _width_note() -> String:
	var notes: Array = []
	if _width_is_assumed():
		notes.append(TUBE_NOTE if tube_shown() else WIDTH_NOTE)
	if _grip_assumed():
		notes.append(GRIP_NOTE)
	return " ".join(notes)


## A footnote sentence with the assumed-width caveat after it, when that applies.
func _with_width(note: String) -> String:
	var extra := _width_note()
	return note if extra == "" else "%s %s" % [note, extra]


## The ranking is against the catalogue's own frames, and most of those are held by a centre plate nobody published: an estimate
## for as long as any of them is, whatever this arm is.
func _ranking_tag(base: String) -> String:
	return SourceTag.ESTIMATE if _assumed_references() > 0 else _beam_tag(base)


func _ranking_note() -> String:
	var n := _assumed_references()
	var note := _width_note()
	if n > 0:
		note = ("%d of the %d frames ranked against rest on a centre plate size not published (an estimate). %s" % [
			n, ArmStrength.default_references(materials()).size(), note]).strip_edges()
	return note


func _f(value: String, unit := "", tag := "derived", note := "") -> Dictionary:
	return {"value": value, "unit": unit, "tag": tag, "note": note}


## A figure nobody can give: "—", not sourced, and the reason as the footnote.
func _unknown(reason := "") -> Dictionary:
	return _f("—", "", SourceTag.NOT_SOURCED, reason)


func _no_beam_fact() -> Dictionary:
	return _unknown("No plate arm on this frame." if arm_plates().is_empty() else "The arm's centreline leaves its plate.")


## One row as structured parts: label, value, unit, tag (one of the five words) and an optional footnote sentence.
## The label is the row's own unless the row needs a count in it.
func fact(key: String) -> Dictionary:
	var out := _fact_parts(key)
	var label := str(key)
	for row in SPEC_ROWS + CONDITIONAL_ROWS:
		if row["key"] == key:
			label = str(row["label"])
	if key == "arms_mass" and out["value"] != "—":
		label = "Mass, all %d arms" % arm_count()
	out["label"] = label
	return out


## The row as one line of text, composed from `fact`: value and unit, then the tag, and the reason when the value is unknown.
func row_text(key: String) -> String:
	if not _is_fact_key(key):
		return super(key)
	var f := fact(key)
	var text := str(f["value"])
	if str(f["unit"]) != "":
		text += " " + str(f["unit"])
	if str(f["tag"]) != "":
		text += " · " + str(f["tag"])
	if str(f["value"]) == "—" and str(f["note"]) != "":
		text += " (" + str(f["note"]).trim_suffix(".").to_lower() + ")"
	return text


func _is_fact_key(key: String) -> bool:
	for row in SPEC_ROWS + CONDITIONAL_ROWS:
		if row["key"] == key:
			return true
	return false


func _fact_parts(key: String) -> Dictionary:
	if key == "crash_speed" or key == "breaks_first" or key == "arm_replaceable":
		return _crash_fact(key)
	var beam := arm_beam()
	if key == "material":
		if _document == null:
			return _unknown()
		var record := materials().get_material(_document.material_id)
		if record.is_empty():
			return _unknown()
		var label := str(record.get("name", _document.material_id))
		# A tube arm is not cut from this sheet (roll-wrapped unidirectional tube: its fibres run along the arm), so the 0/90 layup note is
		# about a plate and is never said for a tube.
		if materials().is_anisotropic(_document.material_id) and not tube_shown():
			# The modulus this whole tab multiplies by depends on which way the arm was cut out of the sheet, and §8 puts that
			# in the characteristic tier. A builder reading a resonance is entitled to know the number moves with the layup.
			return _f(label, "", SourceTag.ESTIMATE, "The stiffness assumes a 0/90 layup and moves with the way the arm was cut from the sheet.")
		return _f(label, "", SourceTag.truth(SourceTag.SOURCED, record))
	if beam == null:
		return _no_beam_fact()
	match key:
		"arm_length":
			# Centre to motor, off the drawn motors: the same figure the catalogue, the Sheet and the Bench quote. The BEAM is
			# shorter when the drawing says where the centre plate clamps it, and that length is the next row, not this one.
			var arm_mm := _drawn_arm_mm()
			if arm_mm <= 0.0:
				return _unknown("No motor is drawn.")
			var arm_tag := SourceTag.field("Arm length", SourceTag.DERIVED, _record())
			if _arms_differ_in_length():
				# Not averaged away: the shortest and the longest drawn arm, and a sentence saying they differ.
				var lengths := _motor_distances_mm()
				return _f("%.0f to %.0f" % [float(lengths.min()), float(lengths.max())], "mm", arm_tag,
					"The arms are not all the same length; this is the shortest and the longest drawn, not an average.")
			return _f(FittedFrame.round_mm(arm_mm), "mm", arm_tag)
		"catalogue_arm":
			if not catalogue_arm_shown():
				return _unknown("The catalogue's arm length matches the drawing.")
			var catalogue := _catalogue_arm_mm()
			var sentence := FittedFrame.published_arm_note(_frame_record)
			if user_drawn:
				sentence += " What you changed in the drawing moves it from there."
			return _f("%.0f" % catalogue, "mm", SourceTag.field("Catalogue arm length", SourceTag.SOURCED, _frame_record), sentence)
		"held_length":
			# The part of the arm inside the centre plate's grip, so that held + free is the arm length the page headlines.
			var held := ArmClamp.hold_of(_document)
			if not bool(held["ok"]):
				return _unknown()
			if bool(held["assumed"]) and not user_drawn:
				return _f(FittedFrame.round_mm(float(held["from_centre_mm"])), "mm", SourceTag.NOT_SOURCED,
					"Not sourced: the app uses %s mm, its own guess. Arm length is this plus the free length below." % FittedFrame.round_mm(float(held["from_centre_mm"])))
			return _f(FittedFrame.round_mm(float(held["from_centre_mm"])), "mm", geometry_tag(),
				"Arm length is this plus the free length below.")
		"free_length":
			# Found from the geometry (ArmClamp), the same way for a preset, a shipped drawing and a frame somebody drew. Where the
			# centre plate that holds the arm is a generator's fraction of arm length, the number is an estimate and says why.
			var hold := ArmClamp.hold_of(_document)
			var assumed := bool(hold["assumed"]) and not user_drawn
			var note := "From where the centre plate holds the arm to the motor. The bending figures use this length."
			if partial_hold_acting():
				note += " " + PARTIAL_HOLD_NOTE
			if assumed:
				return _f(FittedFrame.round_mm(beam.length_m * 1000.0), "mm", SourceTag.NOT_SOURCED, "%s Not sourced: the app uses its own guess for the centre plate." % note)
			return _f(FittedFrame.round_mm(beam.length_m * 1000.0), "mm", _beam_tag("engineering-grade"), note)
		"section":
			# Width MEASURED off the outline at the root, where the bending moment is largest, and an estimate when that
			# outline is a preset's guess rather than a drawing.
			return _f("%.1f × %.1f" % [beam.width_at(0.0) * 1000.0, beam.thickness_m * 1000.0], "mm",
				geometry_tag(), _width_note())
		"taper":
			var root := beam.width_at(0.0) * 1000.0
			var tip := beam.width_at(beam.length_m) * 1000.0
			if root <= 0.0:
				return _unknown()
			var ratio := tip / root
			# A taper is the cheapest stiffness-per-gram decision on the whole frame, and it is invisible in every catalog.
			var reading := "Parallel."
			if ratio < 0.95:
				reading = "Narrows toward the motor."
			elif ratio > 1.05:
				reading = "Widens toward the motor."
			return _f("%.1f → %.1f" % [root, tip], "mm", geometry_tag(), reading)
		"arm_mass":
			return _f("%.0f" % (beam.arm_mass_kg() * 1000.0), "g", geometry_tag())
		"arms_mass":
			# Counted off the document rather than assumed to be four: a tricopter and a hex are both drawable here.
			return _f("%.0f" % (_all_arms_mass_kg(beam) * 1000.0), "g", geometry_tag())
		"k_tip":
			# Divide a thrust by this to get droop. That division is left to whoever has a thrust.
			return _f("%.0f" % beam.k_tip_n_per_m(), "N/m", _stiffness_tag(true), _width_note())
		"bending_stiffness":
			var ei := beam.youngs_modulus_pa() * beam.second_moment_at(0.0)
			if ei <= 0.0:
				return _unknown()
			# THE LESSON OF §4.2 LIVES IN THIS ROW. I = b·t³/12, so the thickness beside it is cubed and the width is not.
			return _f("%.2f" % ei, "N·m²", _stiffness_tag(false), _width_note())
		"mode_bare":
			# BARE, and the label says so: a motor and prop on the tip drop this by roughly a factor of four on a 5" arm (§4.3).
			var modal_beam: ArmBeam = arm_set()["modal_beam"]
			var mode_fact := _f("%.0f" % modal_beam.resonance_hz(), "Hz", _stiffness_tag(true), (_width_note() + " " + _unmeasured_note()).strip_edges())
			mode_fact["arm"] = _arm_line(true)
			return mode_fact
		"root_fixity":
			# §5.4 declares this the one free constant in ArmBeam and declares it a guess. 1.0 is the textbook ideal clamp;
			# a real bolted root is softer, so the mode is an upper bound.
			return _f("%.2f" % beam.root_fixity(), "", SourceTag.ESTIMATE,
				"The root is treated as an ideal clamp. Real bolted roots are softer, so the first mode is an upper bound.")
		"stress_root":
			# PER NEWTON. Bending stress is linear in the applied force, exactly, so one newton is the constant of proportionality.
			var report := beam.strength_report(1.0)
			var stress := float(report["bending_stress_pa"]) / 1.0e6
			if not bool(report["strength_known"]):
				# A material with no published strength yields "not answerable", never "fine".
				return _f("%.1f" % stress, "MPa/N", _beam_tag("estimate"), _with_width("No strength figure for this material, so there is no allowable stress."))
			var allowable := stress / maxf(float(report["bending_fraction"]), 1.0e-12)
			return _f("%.1f" % stress, "MPa/N", _beam_tag(str(report["tier"])), _with_width("Allowable stress for this material: %.0f MPa." % allowable))
		"torsion":
			# Also exactly linear in the applied torque; §4.4 claims ranking only, and the tag says so.
			var twist: Dictionary = beam.torsion_deg(1.0)
			return _f("%.2f" % float(twist["twist_deg"]), "°/N·m", _beam_tag(str(twist["tier"])), _width_note())
		"break_load":
			var rating := strength_rating()
			if not bool(rating["known"]):
				return _unknown("No strength figure for this material.")
			# The steady load AT THE MOTOR that brings the arm's weakest section to the material's strength, in newtons only:
			# a force is never shown as kg. A static load, not an impact.
			var out_mm := float(rating["weakest_s_m"]) * 1000.0
			var where := "the grip" if out_mm < 0.5 else "%.0f mm beyond the grip" % out_mm
			var what := "A steady load at the motor; the weakest section is at %s" % where
			if bool(rating["weakest_in_cut"]):
				what += ", where a slot or hole leaves %.1f of %.1f mm of arm" % [float(rating["weakest_net_mm"]), float(rating["weakest_gross_mm"])]
			var dir_line := PrintedFrame.direction_line([arm_beam()])
			if dir_line != "":
				what += ". " + dir_line.trim_suffix(".")
			var break_fact := _f("%.0f" % float(rating["break_load_n"]), "N", _beam_tag(str(rating["strength_tier"])),
				(_with_width("%s. No stress-concentration factor is included at slot ends or holes." % what) + " " + _unmeasured_note()).strip_edges())
			break_fact["arm"] = _arm_line(false)
			return break_fact
		"strength_like":
			var rating := strength_rating()
			if not bool(rating["known"]) or int(rating["total"]) == 0:
				return _unknown()
			# The comparison a builder can use: against frames they know, computed the same way.
			return _f(str(rating["phrase"]), "", _ranking_tag(str(rating["strength_tier"])), _ranking_note())
		"strength_rank":
			var rating := strength_rating()
			if not bool(rating["known"]) or int(rating["total"]) == 0:
				return _unknown()
			# §8: a ranking may carry no error bar, and the strength figure under it is characteristic for carbon.
			return _f("stronger than %d of %d frames" % [int(rating["stronger_than"]), int(rating["total"])], "",
				_ranking_tag(str(rating["strength_tier"])), _ranking_note())
	return _unknown()


## The crash rows (CrashImpact). They need the fitted build's mass, so they say so until render_tube has been given one.
func _crash_fact(key: String) -> Dictionary:
	if _document == null:
		return _unknown()
	if key == "arm_replaceable":
		return _f(CrashImpact.replaceable_text(CrashImpact.replaceability(_document)), "", SourceTag.DERIVED)
	if _mass_whole_kg <= 0.0:
		return _unknown("Needs a fitted build.")
	# One answer per refresh and mass: the crash speed and the breaks-first rows both read it.
	var memo_key := "crash %f %f" % [_mass_whole_kg, _mass_tip_kg]
	if not _facts_memo.has(memo_key):
		_facts_memo[memo_key] = CrashImpact.for_document(_document, materials(), _mass_whole_kg, _mass_tip_kg, arm_beam(), arm_set())
	var result: Dictionary = _facts_memo[memo_key]
	if key == "breaks_first":
		var first := str(result["breaks_first"])
		if first == "not computed":
			return _unknown("Not computed.")
		return _f(first, "", _beam_tag("characteristic"), "This crash figure counts the arm only. The motor screws and arm bolts are checked under a push on the Tests tab (arm bolts once they are drawn); the standoffs are not computed.")
	if not bool(result["known"]):
		return _unknown(CrashImpact.phrase(result))
	# The arm with the lowest crash SPEED, not the lowest breaking load: they differ when one arm is softer.
	var arm_name := str(result.get("speed_arm", ""))
	var said := CrashImpact.phrase(result)
	return _f(said if arm_name == "" else "%s (%s arm)" % [said, arm_name], "", _beam_tag("characteristic"), _width_note())


## Shows the tube-arm block for a frame with a tube arm model (and hides the plate rows, which describe a plate the frame does
## not have); a plate frame shows its plate rows as before. `build` gives the tip mass and load; null says "not computed".
func render_tube(frame: Dictionary, build: Build) -> void:
	_frame_specs = frame.get("specs", {})
	_frame_record = frame
	_mass_whole_kg = build.mass_properties.total_mass_kg if build != null and build.mass_properties != null else 0.0
	_mass_tip_kg = VibrationModel.tip_mass_kg_for(build) if build != null else 0.0
	_push_build = build
	_push_tip_kg = VibrationModel.tube_tip_mass_kg(build) if build != null else 0.0
	_detail_values["arms_mass"].text = row_text("arms_mass")
	for crash_key in ["crash_speed", "breaks_first", "arm_replaceable"]:
		_detail_values[crash_key].text = row_text(crash_key)
	_tube_rows = PartFacts.tube_panel_rows(frame, build)
	var shown := not _tube_rows.is_empty()
	_tube_grid.visible = shown
	_plate_box.visible = not shown
	# The plate strength ranking footnote is about plate arms; a tube arm's strength is the row above.
	_strength_note.visible = not shown
	if shown and _document != null:
		_apply_tube_footer()
	_tube_table.clear()
	_tube_values.clear()
	if shown:
		for row in _tube_rows:
			# The tube rows carry their own tier wording inside the sentence, so they are lines of their own, untagged.
			_tube_values[String(row[0])] = _tube_table.add_fact(String(row[0]), String(row[1]), "", "", "", true)
	_rebuild_facts()
	_update_push()


## Every arm's own mass, summed: an arm narrowed at its root is lighter than the others, and "the weakest arm times four"
## counted all four as the thin one (32 g where 38 is right). Arms of one shape are measured once and share a beam, so this
## adds each measured arm's beam. An arm that could not be measured (and any the fitted frame's count states beyond the
## drawing) is taken at the mean of the measured ones, because there is nothing better to say of it.
func _all_arms_mass_kg(fallback: ArmBeam) -> float:
	var measured: Array = arm_set()["arms"]
	if measured.is_empty():
		return fallback.arm_mass_kg() * float(arm_count())
	var total := 0.0
	for arm in measured:
		total += (arm["beam"] as ArmBeam).arm_mass_kg()
	return total + total / float(measured.size()) * float(maxi(arm_count() - measured.size(), 0))


## How many arms: the fitted frame's own count when it states one, else the document's.
func arm_count() -> int:
	if _frame_specs.has("arm_count") or _frame_specs.has("arm_angles_deg"):
		return MotorLayout.geometry_from_specs(_frame_specs).count
	return arm_plates().size()


## Hands the push block the build's numbers and the arms of this frame: the tube arm, the measured plate arms, or none for a
## moulded frame (it still gets the forces, and says the arm figures are not computed).
func _update_push() -> void:
	if _push != null:
		_push.show_for(_push_context, _push_arms, _push_geometry)
	if _crash != null:
		_crash.show_for(_push_context, _push_arms, _push_geometry)


## The build's numbers for the block, worked out when it is drawn (the peak thrust is a sweep of throttles: not a refresh's cost).
func _push_context() -> Dictionary:
	return PushCases.context_of_build(_push_build)


## The arm models for the block, measured when it is drawn.
func _push_arms() -> Array:
	if TubeBeam.applies(_frame_record):
		return PushCases.tube_arm(_frame_record, materials(), _push_tip_kg, arm_count())
	if _document != null and str(_frame_specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) != AirframeDocument.CONSTRUCTION_MOULDED:
		return PushCases.plate_arms(_document, materials(), arm_set())
	return []


## The frame's drawing and catalogue specs, for the strength map's picture.
func _push_geometry() -> Dictionary:
	var why := ""
	if TubeBeam.applies(_frame_record):
		why = JointsBlock.TUBE_NOTE
	elif str(_frame_specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED:
		why = "Not calculated: this frame is moulded, with no plates, bolt holes or screws drawn."
	return {"document": _document, "specs": _frame_specs, "materials": materials(), "build": _push_build, "joints_unavailable": why}


func push_view() -> PushCasesView:
	return _push


func crash_view() -> CrashView:
	return _crash


## The footer summary line and the warnings listed, as shown. Test seams.
func footer_note_text() -> String:
	return _footer_note.text


func warnings_shown() -> Array[BuildWarning]:
	return _warnings.shown


## Plate-derived warnings that say nothing true of a tube arm: the catalog ranking (tube-arm spec section 6 has no catalog
## comparison for tubes; the safety factor row is the strength) and the plate-centreline checks.
const _PLATE_ONLY_WARNINGS := [&"arm_weaker_than_class", &"arm_has_no_centreline", &"arm_centreline_leaves_plate", &"frame_has_no_arms"]


## The footer for a tube frame: the tube section and material, then the hub, in place of the plate count and plate sheet.
func _apply_tube_footer() -> void:
	var kept: Array[BuildWarning] = []
	for w in _warnings.shown:
		if not (w.id in _PLATE_ONLY_WARNINGS):
			kept.append(w)
	_warnings.show_warnings(kept)
	var hub := ""
	for row in _tube_rows:
		if String(row[0]) == "Hub":
			hub = String(row[1])
	_footer_note.text = "%s · %d tube arms · %s · hub %s%s" % [
		_document.name if _document.name != "" else "Untitled frame",
		MotorLayout.geometry_from_specs(_frame_specs).count, String(_tube_rows[0][1]), hub,
		"" if _document.author == "" else " · %s" % _document.author]


func tube_shown() -> bool:
	return _tube_grid != null and _tube_grid.visible


## The tube block, label and value per line, for tests.
func tube_rendered_text() -> String:
	var lines: Array[String] = []
	for row in _tube_rows:
		lines.append("%s: %s" % [row[0], row[1]])
	return "\n".join(lines)
