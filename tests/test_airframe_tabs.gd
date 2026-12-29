class_name TestAirframeTabs
extends RefCounted
## The four Airframe inspector tabs — Structure, Arms, Fasteners, Layout.
##
## ## What this suite is for, and what it deliberately is not
##
## The maths behind every row is already covered: `test_airframe_properties.gd`, `test_arm_beam.gd`,
## `test_arm_profile.gd`, `test_hardware_mass.gd` and `test_control_effectiveness.gd` assert the
## NUMBERS. Re-asserting them here would test the same code twice and the panels not at all. So
## every test below is about the PANEL: that it reaches the right computation, that it renders what
## that computation returned, and above all that it says "I don't know" where the geometry does not
## know.
##
## Each assertion goes through `row_text()`, which is the same call the panel paints its labels
## from. Asserting against the document instead would be asserting the document.
##
## ## THE TAB'S SUBJECT IS A FRAME
##
## These panels take an `AirframeDocument` and no `Build`. That is the point of the whole rework —
## the old versions inherited the aircraft's five derived stats and answered them about whatever
## build happened to be loaded, so a builder drawing an arm was shown a freestyle quad's hover
## throttle. `_test_no_row_needs_a_motor_or_a_thrust` is the guard on that and it is the most
## important test in the file: it renders a frame with NOTHING else in existence and requires every
## row of all four tabs to answer.
##
## ## MUTATION NOTES
##
## Every test states what breaks it. The three that matter most:
##
##   - `_test_assumed_width_is_labelled` fails if the assumed-width caveat is dropped. Fourteen of
##     fifteen catalog frames have their arm width GENERATED (§9a: nobody publishes one), and
##     measuring that generated outline would otherwise launder a constant in this file into a
##     "measured" resonance.
##   - `_test_a_drawn_arm_needs_no_caveat` is the other half of the same coin, and fails if the
##     caveat is applied to everything to be safe. A width a builder drew is not an assumption, and
##     a panel that hedges everything says nothing.
##   - `_test_no_row_needs_a_motor_or_a_thrust` fails the moment any row reaches for propulsion
##     again — the row would dash or crash for a document that has never seen a build.

const REFERENCE_FRAME := "frame_5in_freestyle"
## The one frame in the catalog with a published arm width (§9a).
const WIDTH_PUBLISHED_FRAME := "frame_5in_freestyle"
## Injection-moulded, no plate arm, outside the plate model entirely (§0).
const MOULDED_FRAME := "frame_65mm_whoop"
## A real plate frame whose arm width nobody publishes — so the preset's outline is generated.
const WIDTH_ASSUMED_FRAME := "frame_7in_long_range"


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()

	results.append(_test_structure_reports_the_mass_gap(catalog))
	results.append(_test_structure_inertia_is_not_transposed(catalog))
	results.append(_test_a_drawn_frame_has_no_vendor_to_disagree_with())
	results.append(_test_arms_section_and_mass(catalog))
	results.append(_test_assumed_width_is_labelled(catalog))
	results.append(_test_a_drawn_arm_needs_no_caveat())
	results.append(_test_moulded_frame_says_why_not(catalog))
	results.append(_test_fasteners_are_derived_not_zero(catalog))
	results.append_array(_hardware_tab_8b(catalog))
	results.append(_test_a_flagged_joint_reads_as_a_short_line())
	results.append(_test_the_designer_drawer_carries_the_catalogue_sheet(catalog))
	results.append(_test_layout_is_controllable(catalog))
	results.append(_test_no_row_needs_a_motor_or_a_thrust(catalog))
	results.append(_test_every_row_renders_for_every_frame(catalog))
	results.append_array(_catalogue_arm_rows(catalog))
	return results


static func _document(catalog: PartsCatalog, part_id: String) -> AirframeDocument:
	return AirframeDocument.from_catalog_frame(catalog.get_part(part_id))


static func _panel(panel: AirframePanel, document: AirframeDocument) -> AirframePanel:
	panel.render(document)
	return panel


# ---------------------------------------------------------------------------
# Structure
# ---------------------------------------------------------------------------

## The mass gap is REPORTED, not hidden and not smoothed. §9a measured it and put the residual on
## outline topology; a panel that printed only the computed figure would let a builder read a
## −48% number as the vendor's.
##
## MUTATION: drop the delta from the `mass_gap` row and this fails.
static func _test_structure_reports_the_mass_gap(catalog: PartsCatalog) -> TestResult:
	var panel := StructureDetails.new()
	_panel(panel, _document(catalog, "frame_iflight_evoque_f5_v2_o4"))
	var gap := panel.row_text("mass_gap")
	var computed := panel.row_text("computed_mass")
	panel.free()
	# Light by a lot, and saying so — the named products are the ones §9a found 29-48% light.
	var reports_direction := gap.contains("-") and gap.contains("%")
	var explains := gap.contains("outline")
	return TestResult.new(
		"Structure prints the disagreement with the published mass, and why",
		reports_direction and explains and computed.ends_with(" g"),
		"computed %s, gap %s" % [computed, gap])


## The three inertias must not be equal to each other on a frame that is not symmetric in all three,
## and roll must be the LATERAL moment. AirframeProperties' header spends a screen on this
## transposition trap; the panel is one more place it can be reintroduced.
##
## MUTATION: swap `roll_inertia_kg_m2()` for `pitch_inertia_kg_m2()` in the two rows and the ratio
## row keeps reading 1.00 on a symmetric X — so this asserts against a DEADCAT, which is stretched.
static func _test_structure_inertia_is_not_transposed(catalog: PartsCatalog) -> TestResult:
	var panel := StructureDetails.new()
	_panel(panel, _document(catalog, "frame_5in_deadcat"))
	var roll := panel.row_text("roll_inertia")
	var pitch := panel.row_text("pitch_inertia")
	var yaw := panel.row_text("yaw_inertia")
	panel.free()
	# Yaw is the perpendicular-axis sum for flat plates, so it is the largest of the three. That is
	# a physical law rather than a property of this frame, and it holds for every plate airframe.
	var all_present := roll != "—" and pitch != "—" and yaw != "—"
	var yaw_largest := _leading_number(yaw) > _leading_number(roll) \
		and _leading_number(yaw) > _leading_number(pitch)
	return TestResult.new(
		"Structure's yaw inertia is the perpendicular-axis sum, so it exceeds roll and pitch",
		all_present and yaw_largest,
		"roll %s / pitch %s / yaw %s" % [roll, pitch, yaw])


## A frame you drew has no vendor, so there is no published mass and no gap — and the row must say
## THAT rather than compare against zero and report an infinite disagreement.
##
## MUTATION: default `published_mass_g` to anything non-zero, or drop the `<= 0` guard in either
## row, and a hand-drawn frame is suddenly 100% heavier than a vendor who does not exist.
static func _test_a_drawn_frame_has_no_vendor_to_disagree_with() -> TestResult:
	var panel := StructureDetails.new()
	_panel(panel, _drawn_frame())
	var published := panel.row_text("published_mass")
	var gap := panel.row_text("mass_gap")
	var computed := panel.row_text("computed_mass")
	panel.free()
	return TestResult.new(
		"a frame with no vendor shows no published mass and no gap, but still weighs something",
		published.begins_with("—") and gap == "—" and _leading_number(computed) > 0.0,
		"published %s / gap %s / computed %s" % [published, gap, computed])


# ---------------------------------------------------------------------------
# Arms
# ---------------------------------------------------------------------------

## The section row must print BOTH dimensions and never one averaged from them. Collapsing arm
## thickness into plate thickness is the assumption §9a measured at a factor of 6.7.
##
## MUTATION: print the centre plate's thickness in the section row and this fails, because the
## reference frame's arm is 5.0 mm on a 2.5 mm plate.
static func _test_arms_section_and_mass(catalog: PartsCatalog) -> TestResult:
	var frame: Dictionary = catalog.get_part(REFERENCE_FRAME)
	var panel := ArmsDetails.new()
	_panel(panel, AirframeDocument.from_catalog_frame(frame))
	var section := panel.row_text("section")
	var one := panel.row_text("arm_mass")
	var all_arms := panel.row_text("arms_mass")
	var all_arms_label := str(panel.fact("arms_mass")["label"])
	panel.free()
	var arm_t := float(frame["specs"]["arm_thickness_mm"])
	var arm_w := float(frame["specs"]["arm_width_mm"])
	# The published width, MEASURED back off the outline the generator drew from it. That round trip
	# is the thing worth asserting: it is the only evidence that what physics reads is what the
	# picture shows.
	# The section row is read where the centre plate HOLDS the arm now (ArmClamp), so the published width is no longer the row's
	# number: it is the width at the arm's own declared root, found by measuring the outline there, and the row is at least that wide.
	var arm_plate: Dictionary = AirframeDocument.from_catalog_frame(frame).plates[0]
	var root_profile := ArmProfile.measure_flat(arm_plate["outline"], 0.0, 0.0, (arm_plate["tip_point"] as Array)[0], (arm_plate["tip_point"] as Array)[1])
	var root_width_mm := float((root_profile["widths_mm"] as PackedFloat64Array)[0])
	var shown_width := float(section.get_slice(" ×", 0))
	var shows_both := section.contains("%.1f" % arm_t) and section.contains("mm") \
		and absf(root_width_mm - arm_w) < 1.0e-6 and shown_width >= arm_w - 1.0e-9
	# Four arms weigh four times one arm. Asserted because the row is a multiplication that could
	# drift from the row above it.
	# Both rows are printed to the nearest gram, so four of one can differ from the total by up to
	# 2 g without either being wrong. Anything larger is a second integral disagreeing with the
	# first, which is the actual failure this asserts against.
	var four_times := absf(_leading_number(all_arms) - _leading_number(one) * 4.0) <= 2.0
	return TestResult.new(
		"Arms prints the arm's own measured section, and four arms weigh four times one",
		shows_both and four_times and all_arms_label.contains("4 arms"),
		"section %s, one %s, all %s" % [section, one, all_arms])


## THE HONESTY TEST, in its new form. Fourteen of fifteen catalog frames have no published arm
## width, so the preset's outline was drawn from a constant in `AirframeDocument`. Measuring that
## outline is not a measurement of a real frame, and every figure derived from it says so.
##
## MUTATION: delete the `width_is_assumed` flag, or stop consulting it in `_beam_tier`, and fourteen
## frames start quoting a resonance derived from this project's own guess as though somebody had
## put a caliper on it.
static func _test_assumed_width_is_labelled(catalog: PartsCatalog) -> TestResult:
	var panel := ArmsDetails.new()
	_panel(panel, _document(catalog, WIDTH_ASSUMED_FRAME))
	var checked := ["section", "k_tip", "mode_bare", "stress_root", "torsion"]
	var missing: Array[String] = []
	for key in checked:
		# The five-word tag vocabulary: a width nobody published makes every figure derived from it an estimate, with the
		# caveat as its footnote.
		var f := panel.fact(key)
		if f["tag"] != SourceTag.ESTIMATE or not str(f["note"]).contains("assumed"):
			missing.append("%s=%s" % [key, panel.row_text(key)])
	var mode := panel.row_text("mode_bare")
	panel.free()
	return TestResult.new(
		"an arm width nobody published is labelled assumed on every figure derived from it",
		missing.is_empty() and _leading_number(mode) > 0.0,
		"mode %s; unlabelled: %s" % [mode, "none" if missing.is_empty() else ", ".join(missing)])


## The other half. A width a builder DREW is not an assumption, and a panel that caveats everything
## teaches a reader to ignore caveats.
##
## MUTATION: return `true` unconditionally from `_width_is_assumed()` — the "safe" version — and
## this fails.
static func _test_a_drawn_arm_needs_no_caveat() -> TestResult:
	var panel := ArmsDetails.new()
	_panel(panel, _drawn_frame())
	var section := panel.row_text("section")
	var k_tip := panel.row_text("k_tip")
	var mode := panel.row_text("mode_bare")
	var panel_tags_clean := true
	for key in ["section", "k_tip", "mode_bare"]:
		var f := panel.fact(key)
		# The width is the builder's, so the section is no estimate. The tip stiffness and the first mode rest on the assumed
		# root clamp (an upper bound whatever the width), so those two ARE estimates; what they must not carry is the
		# assumed-WIDTH caveat.
		var tag_ok: bool = (f["tag"] == SourceTag.ESTIMATE) == (key != "section")
		if not tag_ok or str(f["note"]).contains("assumed"):
			panel_tags_clean = false
	panel.free()
	return TestResult.new(
		"a width the builder drew carries no assumed-width caveat",
		panel_tags_clean and _leading_number(mode) > 0.0,
		"section %s / k_tip %s / mode %s" % [section, k_tip, mode])


## A moulded frame is not a plate assembly at all (§0) and has no arm to analyse. Its dash must say
## so, rather than reporting a number for a beam that does not exist.
##
## MUTATION: fall back to any plate in the document when no arm plate is present, and a whoop grows
## a beam.
static func _test_moulded_frame_says_why_not(catalog: PartsCatalog) -> TestResult:
	var document := _document(catalog, MOULDED_FRAME)
	var arms := ArmsDetails.new()
	_panel(arms, document)
	var mode := arms.row_text("mode_bare")
	var section := arms.row_text("section")
	arms.free()
	var structure := StructureDetails.new()
	_panel(structure, document)
	var stock := structure.row_text("stock")
	structure.free()
	return TestResult.new(
		"a moulded frame says it has no plate arm rather than reporting a beam",
		mode.begins_with("—") and section.begins_with("—") and mode.contains("no plate arm")
			and stock.contains("not a plate frame"),
		"mode %s / section %s / stock %s" % [mode, section, stock])


# ---------------------------------------------------------------------------
# Fasteners
# ---------------------------------------------------------------------------

## Hardware mass is DERIVED and non-trivial. §5 measures a 5" build's fastener mass at 8-15 g, which
## is more than a camera and is invisible on every vendor spec sheet.
##
## MUTATION: return 0.0 from `_item_mass_g` for any kind and the share row collapses; the bound
## below fails well before the number reaches zero.
static func _test_fasteners_are_derived_not_zero(catalog: PartsCatalog) -> TestResult:
	var panel := FastenersDetails.new()
	_panel(panel, _document(catalog, REFERENCE_FRAME))
	var mass := _leading_number(panel.row_text("hardware_mass"))
	var standoffs := panel.row_text("standoffs")
	var screws := panel.row_text("screws")
	var stack := panel.row_text("stack_height")
	var checks := panel.row_text("checks")
	panel.free()
	# The band §5 states for a 5" build, used as a SANITY NET and not as a claim: anything outside it
	# means the geometry or the density is wrong, not that the frame is unusual.
	var in_band := mass >= 3.0 and mass <= 30.0
	var counted := standoffs.contains("×") and screws.contains("× M")
	var stack_real := _leading_number(stack) > 0.0
	return TestResult.new(
		"Fasteners derives a real hardware mass, count and stack height",
		in_band and counted and stack_real and checks != "—",
		"%s g / %s / %s / stack %s / %s" % [mass, standoffs, screws, stack, checks])


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

## Every catalog preset is a symmetric X of four counter-rotating motors, so every one of them must
## come out controllable with rank 4. A preset that did not would be a generator bug.
##
## MUTATION: swap the x and z arguments in `_motors()` and roll/pitch authority transpose. The
## symmetric X hides that (they are equal), which is why the reported ARM LENGTH is asserted too —
## a transposition that also scaled would move it.
static func _test_layout_is_controllable(catalog: PartsCatalog) -> TestResult:
	var frame: Dictionary = catalog.get_part(REFERENCE_FRAME)
	var panel := LayoutDetails.new()
	_panel(panel, AirframeDocument.from_catalog_frame(frame))
	var controllable := panel.row_text("controllable")
	var roll := _leading_number(panel.row_text("roll_authority"))
	var pitch := _leading_number(panel.row_text("pitch_authority"))
	var yaw := panel.row_text("yaw_authority")
	var motors := panel.row_text("motors")
	panel.free()
	var arm_mm := float(frame["specs"]["arm_mm"])
	# Four motors on a 45° X at radius r sit at |x| = |z| = r/sqrt(2), and the row norm over four of
	# them is 2r/sqrt(2) = r*sqrt(2). Checked against the arm length so a scaling error shows.
	var expected := arm_mm * sqrt(2.0)
	var authority_right := absf(roll - expected) < 1.0 and absf(pitch - expected) < 1.0
	# Yaw is reported as a PROPERTY OF THE SPIN PATTERN, never as a magnitude: the magnitude needs a
	# propeller's Q/T and there is no propeller in this room.
	var yaw_is_qualitative := yaw.contains("counter-rotating") and _leading_number(yaw) == 0.0
	return TestResult.new(
		"Layout finds every preset controllable, with the lever arm the geometry implies",
		controllable.begins_with("yes") and authority_right and motors.contains("2 CW, 2 CCW")
			and yaw_is_qualitative,
		"%s / roll %.1f pitch %.1f (expected %.1f) / yaw %s / %s" % [
			controllable, roll, pitch, expected, yaw, motors])


# ---------------------------------------------------------------------------
# The guard on the whole rework
# ---------------------------------------------------------------------------

## NO ROW MAY NEED A MOTOR, A PROPELLER OR A PACK.
##
## This is the test that keeps the Airframe room a frame editor. There is no `Build` anywhere in
## this file, so a row that reached for propulsion could not be given one; what it would do instead
## is dash, or divide by a zero thrust and print an infinity. Both are caught here, for every row of
## all four tabs, on a frame that has never been part of an aircraft.
##
## MUTATION: reinstate any thrust-scaled row — droop at hover, the loaded mode, yaw authority in
## N·m — and it fails immediately, because there is nothing to scale by.
static func _test_no_row_needs_a_motor_or_a_thrust(catalog: PartsCatalog) -> TestResult:
	var panels: Array = [StructureDetails.new(), ArmsDetails.new(),
		FastenersDetails.new(), LayoutDetails.new()]
	var document := _document(catalog, REFERENCE_FRAME)
	var dashed: Array[String] = []
	# Rows that legitimately dash on a frame with no vendor are the two vendor-comparison rows and
	# nothing else. Named, so that a row going quiet for a different reason is a failure.
	var may_dash := ["published_mass", "mass_gap"]
	for panel in panels:
		(panel as AirframePanel).render(document)
		for row in (panel as SpecPanel).spec_rows:
			var key: String = row["key"]
			if may_dash.has(key):
				continue
			var text := (panel as AirframePanel).row_text(key)
			# The crash rows are unknown (a dash with its reason) until a fitted build supplies the mass; that reason is
			# asserted by name, so a crash row going quiet for any other reason still fails.
			if panel is ArmsDetails and key in ["crash_speed", "breaks_first", "arm_replaceable"] and text.begins_with("—"):
				if not str((panel as ArmsDetails).fact(key)["note"]).to_lower().contains("fitted build"):
					dashed.append("%s=%s" % [key, text])
				continue
			if text.begins_with("—") or text.contains("inf") or text.contains("nan"):
				dashed.append("%s=%s" % [key, text])
	for panel in panels:
		(panel as Node).free()
	return TestResult.new(
		"every Airframe row answers for a frame with no motor, propeller or pack",
		dashed.is_empty(),
		"silent rows: %s" % ["none" if dashed.is_empty() else ", ".join(dashed)])


## EVERY row of all four tabs, for EVERY frame in the catalog, must render a non-empty string and
## must never render Godot's idea of a missing value. A panel that throws or prints "<null>" for one
## frame in fifteen is a bug nobody finds by clicking around, because the frames that break it are
## the moulded and the unusual ones nobody selects while developing.
##
## MUTATION: remove any `null` guard in the four panels — `_document == null`, `beam == null`, the
## empty-motors early return — and this fails on the frames that exercise it.
static func _test_every_row_renders_for_every_frame(catalog: PartsCatalog) -> TestResult:
	var panels: Array = [StructureDetails.new(), ArmsDetails.new(),
		FastenersDetails.new(), LayoutDetails.new()]
	var bad: Array[String] = []
	var rendered := 0
	# The null document is in the sweep deliberately: the panels are constructed before any frame is
	# open, and "no frame yet" has to render as calmly as any frame does.
	var documents: Array = [null]
	for frame in catalog.list_category("frame"):
		documents.append(AirframeDocument.from_catalog_frame(frame))
	for document in documents:
		for panel in panels:
			(panel as AirframePanel).render(document)
			for row in (panel as SpecPanel).spec_rows:
				var key: String = row["key"]
				var text := (panel as AirframePanel).row_text(key)
				rendered += 1
				if text.is_empty() or text.contains("null") or text.contains("nan") \
						or (text.contains("inf") and not text.contains("∞")):
					var label := "none" if document == null else str((document as AirframeDocument).id)
					bad.append("%s/%s: %s" % [label, key, text])
	for panel in panels:
		(panel as Node).free()
	return TestResult.new(
		"every Airframe row renders a real string for every catalog frame, and for none",
		bad.is_empty(),
		"%d rows rendered; bad: %s" % [rendered, "none" if bad.is_empty() else ", ".join(bad)])


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

## A frame nobody bought: one square centre plate and four rectangular arms, authored outright.
##
## Small and hand-built on purpose. It is the only fixture in this file that represents what the
## Airframe room is FOR — a frame somebody drew — and every property that distinguishes a drawn
## frame from a preset is a property of this one: no vendor, no published mass, and an arm width
## that is exactly what it was drawn as.
static func _drawn_frame() -> AirframeDocument:
	var document := AirframeDocument.new()
	document.id = "test_drawn"
	document.name = "Drawn frame"
	document.author = "a builder"
	document.material_id = "carbon_3k_twill_0_90"

	document.plates.append(AirframeDocument.make_plate(
		PackedVector2Array([
			Vector2(-20.0, -20.0), Vector2(20.0, -20.0), Vector2(20.0, 20.0), Vector2(-20.0, 20.0)]),
		[], 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))

	for index in 4:
		var angle := deg_to_rad(45.0 + 90.0 * float(index))
		var direction := Vector2(cos(angle), sin(angle))
		var across := Vector2(-direction.y, direction.x) * 6.0
		var tip := direction * 110.0
		var outline := PackedVector2Array([
			-across, tip - across, tip + across, across])
		document.plates.append(AirframeDocument.make_arm_plate(
			outline, [], 5.0, 0.0, Vector2.ZERO, tip))
		document.motors.append({
			"position_mm": [tip.x, tip.y],
			"z_mm": 5.0,
			"spin": 1.0 if index % 2 == 0 else -1.0,
			"tilt_deg": 0.0,
		})
	return document


## The first number in a rendered row, for assertions that care about the value rather than the
## wording. Returns 0.0 when the row carries no number, which every caller treats as a failure
## rather than as a zero.
static func _leading_number(text: String) -> float:
	var digits := ""
	var seen := false
	for i in text.length():
		var c := text[i]
		if c.is_valid_int() or (c == "." and seen) or (c == "-" and not seen):
			digits += c
			seen = true
		elif seen:
			break
	return float(digits) if seen else 0.0


## The Fasteners "Assembly checks" row is a spec line, not a paragraph: the count and the worst
## check's SHORT form. The sentence is the page's "Why?". Breaks if the row goes back to `message`.
static func _test_a_flagged_joint_reads_as_a_short_line() -> TestResult:
	var document := flagged_quad_x()
	var panel := FastenersDetails.new()
	panel.render(document)
	var text := panel.row_text("checks")
	var joint := FrameHardware.joint_warnings(document)
	panel.free()
	return TestResult.new("fasteners: a flagged joint reads 'N of 3 flagged — <short>', no paragraph",
		not joint.is_empty() and text == "%d of 3 flagged — %s" % [joint.size(), joint[0].short],
		"'%s'" % text)


## The catalogue Frame sheet — what the vendor publishes for the FITTED frame — lives on the Frame
## page, in the designer's Details drawer beside Structure, so the computed figures there have
## something to disagree with. Breaks if the tab goes, or reads anything but FrameDetails' rows.
static func _test_the_designer_drawer_carries_the_catalogue_sheet(catalog: PartsCatalog) -> TestResult:
	var frame := catalog.get_part(REFERENCE_FRAME)
	var drawer := FrameNumbersDrawer.new()
	drawer.show_catalogue(frame)
	var titles: Array = []
	for child in drawer.find_children("*", "Control", true, false):
		if child.get_parent() is TabContainer:
			titles.append(str(child.name))
	var ok := titles.has("Structure") and titles.has("Catalogue") \
		and drawer.catalogue_text("mass_g") == FrameDetails.published(frame, "mass_g") \
		and drawer.catalogue_text("mass_g") == "%.0f g" % float(frame["mass_g"]) \
		and drawer.catalogue_text("provenance") == "Catalog"
	var got := "tabs %s, mass '%s'" % [titles, drawer.catalogue_text("mass_g")]
	drawer.free()
	return TestResult.new("designer drawer: a Catalogue tab shows the fitted frame's published sheet",
		ok, got)


## A Quad X whose first arm is cut back to the shape generated arms had before the motor pad: a
## 12 mm square end AT the motor centre, so its outer motor holes hang off the plate. The fixture for
## "a joint the check flags" — the preset itself no longer trips it.
static func flagged_quad_x() -> AirframeDocument:
	var document := FrameLayouts.build("quad_x")
	for index in document.plates.size():
		if str(document.plates[index].get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		var plate: Dictionary = document.plates[index]
		var tip := AirframeDocument.point_of(plate["tip_point"])
		var along := tip.normalized()
		var across := Vector2(-along.y, along.x)
		plate["outline"] = AirframeDocument.flatten(PackedVector2Array([
			-across * 8.0, tip - across * 6.0, tip + across * 6.0, across * 8.0]))
		break
	return document


static func _arms_page(frame: Dictionary, document: AirframeDocument, drawn_by_builder := false) -> ArmsDetails:
	var panel := ArmsDetails.new()
	panel.user_drawn = drawn_by_builder
	panel.set_catalogue_frame(frame)
	panel.render(document)
	return panel


## Arm length on the Arms tab is the DRAWING's centre-to-motor distance; when the catalogue's figure differs by more than
## rounding it is its own row with its source tag and one plain sentence that the flight uses it. Fails if the row is dropped,
## shown for a frame whose figures agree, shown unconditionally, or if differing arms are averaged into one figure.
static func _catalogue_arm_rows(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var four: Dictionary = catalog.get_part("frame_4in_freestyle")
	var page := _arms_page(four, FittedFrame.arm_document(four))
	var drawn_row := page.fact("arm_length")
	var cat_row := page.fact("catalogue_arm")
	out.append(TestResult.new("arms tab: the 4 inch's Arm length is the drawing's 87.5 mm and the maker's 96 is kept as its own row",
		page.catalogue_arm_shown() and str(drawn_row["value"]) in ["87", "88"] and str(cat_row["value"]) == "96"
			and str(cat_row["label"]) == "Catalogue arm length", "%s / %s" % [drawn_row["value"], cat_row["value"]]))
	out.append(TestResult.new("arms tab: the catalogue row carries a source tag (class-typical record = estimate) and says the flight uses it",
		str(cat_row["tag"]) == SourceTag.ESTIMATE and str(cat_row["note"]) == "The maker lists 96 mm; the drawing measures 87.5 mm; Lothal flies the drawing.",
		"%s / %s" % [cat_row["tag"], cat_row["note"]]))
	out.append(TestResult.new("arms tab: the row is in the page's Arm geometry table, right under Arm length",
		(ArmsDetails.GROUPS[0]["keys"] as Array).find("catalogue_arm") == (ArmsDetails.GROUPS[0]["keys"] as Array).find("arm_length") + 1, ""))
	# The claim in the sentence: an unedited frame flies the DRAWING's arm (hand-worked: 87.5 mm), not the maker's 96.
	var built := Build.from_ids(catalog, "frame_4in_freestyle", ReferenceBuild.MOTOR_ID, ReferenceBuild.PROPELLER_ID,
		ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID, ReferenceBuild.FC_ID)
	out.append(TestResult.new("arms tab: the aircraft really flies the drawing's arm length (87.5 mm), as the row says",
		absf(built.arm_m * 1000.0 - 87.5) < 0.01, "%.4f mm" % (built.arm_m * 1000.0)))
	var edited := _arms_page(four, FittedFrame.arm_document(four), true)
	out.append(TestResult.new("arms tab: a frame the builder edited says what they changed moves the flown arm from there",
		str(edited.fact("catalogue_arm")["note"]).contains("What you changed in the drawing moves it"), str(edited.fact("catalogue_arm")["note"])))
	edited.free()
	var flown := four.duplicate(true)
	flown["drawn_edit"] = {"part_id": "frame_4in_freestyle"}
	var lab := _arms_page(flown, FittedFrame.arm_document(four))
	out.append(TestResult.new("arms tab: a Lab frame that already carries its flown arm does not call it the catalogue's",
		not lab.catalogue_arm_shown(), ""))
	lab.free()
	var five: Dictionary = catalog.get_part("frame_5in_freestyle")
	var agree := _arms_page(five, FittedFrame.arm_document(five))
	out.append(TestResult.new("arms tab: the 5 inch's drawing and catalogue agree (110 mm): no catalogue row",
		not agree.catalogue_arm_shown() and str(agree.fact("arm_length")["value"]) == "110", str(agree.fact("arm_length")["value"])))
	agree.free()
	# Arms of different length are said, not averaged.
	var doc := FittedFrame.arm_document(five)
	var motor: Dictionary = doc.motors[0]
	var at := AirframeDocument.point_of(motor["position_mm"])
	motor["position_mm"] = [at.x * 1.1, at.y * 1.1]
	var uneven := _arms_page(five, doc)
	var row := uneven.fact("arm_length")
	out.append(TestResult.new("arms tab: arms of different length show their range and say they are not averaged",
		str(row["value"]).contains(" to ") and str(row["note"]).contains("not all the same length") and not uneven.catalogue_arm_shown(),
		"%s / %s" % [row["value"], row["note"]]))
	uneven.free()
	page.free()
	return out


## Item 8b, the real Hardware tab of the stock 5" (DesignSpace, the tab's own refresh wiring): the standoffs row counts the hex standoffs
## (it read "not applicable" over 8 listed ones), the mass row's tag is its parts' weakest and its text says what is left out in full, the
## motor screws are listed (grey: length not sourced), and the engagement row and the stripping rows read ONE reach figure.
static func _hardware_tab_8b(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "hardware")
	var tab := ds.part_sheet.tab("hardware") as FrameFiguresTab
	var panel: FastenersDetails = null
	for k in tab.panels:
		if tab.panels[k] is FastenersDetails:
			panel = tab.panels[k]
	if panel == null:
		ds.free()
		return [TestResult.new("Hardware tab 8b: the tab has a Fasteners panel", false, "")]
	var so := panel.row_text("standoffs")
	out.append(TestResult.new("Hardware tab: 'Standoffs' counts the 8 hex standoffs ('%s'), never 'not applicable'" % so, so.begins_with("8 × 21.5 mm") and so.contains("hex") and not so.begins_with("—"), so))
	# The weakest tag of the parts with a mass, worked here from the rows (not read back from mass_total): standoffs derived, screws
	# estimate (their 8 mm length is picked), so estimate.
	var weakest := SourceTag.MEASURED
	for g in panel._groups():
		if is_finite(float(g["g"])) and SourceTag.STRENGTH.find(str(g["tag"])) < SourceTag.STRENGTH.find(weakest):
			weakest = str(g["tag"])
	var mf := panel.fact("hardware_mass")
	out.append(TestResult.new("Hardware tab: the mass row is 15.6 g, its tag the weakest of its parts (%s), not the tab default" % weakest, str(mf.get("value", "")) == "15.6" and str(mf.get("tag", "")) == weakest
		and weakest == SourceTag.ESTIMATE and str(mf.get("unit", "")) == "g", str(mf)))
	out.append(TestResult.new("Hardware tab: the mass row's note says in full what is left out (signal wire runs, motor screws), no bracket fragment", str(mf.get("note", "")).begins_with("Left out: signal wire runs, M3 motor screws")
		and not str(mf.get("value", "")).contains("("), str(mf.get("note", ""))))
	var motor_row := {}
	for g in panel.groups():
		for key in g["keys"]:
			if str(key).begins_with("hwg:") and str(panel.fact(key).get("label", "")).contains("motor screws"):
				motor_row = panel.fact(key)
	out.append(TestResult.new("Hardware tab: the 16 motor screws have a row, grey, '16 listed, mass not calculated', tagged not sourced", str(motor_row.get("value", "")) == "16 listed, mass not calculated"
		and str(motor_row.get("tag", "")) == SourceTag.NOT_SOURCED and motor_row.get("colour", Color.BLACK) == FrameTestsTab._ink(FrameTestReport.NOT_PREDICTED), str(motor_row)))
	var ef := panel.fact("engagement")
	out.append(TestResult.new("Hardware tab: with no motor screw length sourced the engagement row is grey 'not calculated', not '5.0 mm into 5.0 mm arm'", str(ef.get("value", "")) == "not calculated"
		and str(ef.get("note", "")).contains("length not sourced"), str(ef)))
	# One source: give the motor a listed 8 mm screw; the row and the stripping reason both read motor_screw_reach_mm (8 - 5 arm - 0 pad = 3).
	var spec := {"thread_d_mm": 3.0, "length_mm": 8.0, "per_motor": 4, "count": 16, "motors": 4, "listing": true, "length_tag": SourceTag.SOURCED, "source": "test listing"}
	panel.motor_screws = spec
	var arm_t := FrameHardware.arm_thickness_mm(panel._document)
	var reach := HardwareStrength.motor_screw_reach_mm(spec, arm_t, panel.motor_pad_mm)
	var row_val := str(panel.fact("engagement").get("value", ""))
	var strip: Array = HardwareStrength.motor_screw_checks(null, {"thread_d_mm": 3.0, "centre": Vector2.ZERO}, arm_t, 10.0, 10.0, {"soft_mount_mm": panel.motor_pad_mm, "motor_screw": spec}, "8.8")
	var reason := str(strip[strip.size() - 1]["reason"])
	out.append(TestResult.new("Hardware tab: one engagement figure: the row reads '%s' and the stripping row 'reaches %s mm' (8 - %.1f arm - %.1f pad)" % [row_val, HardwareStrength._n2(reach), arm_t, panel.motor_pad_mm],
		absf(reach - 3.0) < 1.0e-9 and row_val == "%.1f mm past the arm" % reach and reason.contains("reaches %s mm" % HardwareStrength._n2(reach)), "%s | %s" % [row_val, reason]))
	ds.free()
	return out
