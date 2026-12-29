class_name TestArmStrength
extends RefCounted
## The crash-strength rating — airframe gaps build plan, slice G4. `ArmStrength` (capacity, the
## catalog reference table, the rating and the size-class note), reached through `FrameWarnings.of`,
## `WarningRows` and the Arms page (`ArmsDetails`).
##
## Where each check could pass while proving nothing, and what stops it:
##   - the thickness, width and material checks assert the EXACT ratio the closed form demands
##     ((t1/t0)^2, b1/b0, sigma1/sigma0), written here and not read back from the code under test,
##     and also that the RANK moves — a capacity that moved while the rank stayed put would be a
##     rating nobody sees.
##   - the absolute capacity is asserted against sigma*b*t^2/(6L) computed in this file, so a units
##     slip (MPa as Pa, mm as m) cannot pass as "it got bigger".
##   - the necked arm is the shape a root-only capacity gets wrong: same root as the plain arm, much
##     lower capacity. A root-only implementation passes every uniform-arm check above.
##   - ranking stability is checked against a TIE handed in both orders: with no tie, a missing
##     tie-break is invisible.
##   - the note has a firing fixture AND a quiet one (feedback: plans whose tests cannot fail,
##     case 8), and both go through FrameWarnings.of, so the wiring is under test.
##   - one result per case, never a loop that fails once (feedback: loop tests hide coverage). The
##     parity check over the catalog is ONE assertion that names every frame that broke it.

const T3K := "carbon_3k_twill_0_90"
const ARM_MM := 110.0
## The fixture's centre plate is a 40 mm square, so an arm on the diagonal is held where the line leaves it, 20*sqrt(2) from the
## centre: the beam is the FREE part beyond that (ArmClamp), and every hand-derived figure below uses this length.
const HOLD_MM := 28.284271247461902
const FREE_MM := ARM_MM - HOLD_MM
## The drawn arms lie at 45 degrees to the sheet's 0/90 weave: the 45-degree ultimate, 137.758 MPa (NCAMP NCP-RP-2008-003 Rev D p. 35),
## not the 600 along the weave. Re-pinned 2026-12-29 for 4239d06 / 84a711c.
const STRENGTH_3K_PA := 137.758e6


static func run() -> Array:
	var sections := {}
	sections["capacity"] = _capacity()
	sections["references"] = _references()
	sections["size class"] = _size_class()
	sections["note"] = _note()
	sections["page"] = _page()
	var out: Array = []
	for name in sections:
		var list: Array = sections[name]
		if list.is_empty():
			out.append(TestResult.new("arm strength: section '%s' produced results" % name, false,
				"empty — it aborted"))
		out.append_array(list)
	return out


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

static func _materials() -> FrameMaterials:
	return FrameMaterials.load_default()


static func _refs() -> Array:
	return ArmStrength.default_references(_materials())


## A drawn quad X: a 40 mm centre plate and four parallel arms of `width` × `thickness`, `ARM_MM`
## long, in `material`. Optionally necked: the arm narrows to `neck` mm across the middle of its free part.
static func _drawn(width: float, thickness: float, material: String = T3K,
		neck: float = 0.0) -> AirframeDocument:
	var document := AirframeDocument.new()
	document.id = "test_drawn_strength"
	document.name = "Drawn"
	document.material_id = material
	document.plates.append(AirframeDocument.make_plate(PackedVector2Array([
		Vector2(-20, -20), Vector2(20, -20), Vector2(20, 20), Vector2(-20, 20)]),
		[], 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))
	for index in 4:
		var angle := deg_to_rad(45.0 + 90.0 * float(index))
		var along := Vector2(cos(angle), sin(angle))
		var across := Vector2(-along.y, along.x)
		var half := width * 0.5
		var outline := PackedVector2Array()
		if neck <= 0.0:
			outline = PackedVector2Array([-across * half, along * ARM_MM - across * half,
				along * ARM_MM + across * half, across * half])
		else:
			var n := neck * 0.5
			# The neck sits across the middle station (8 of 16) of the FREE beam, wide enough to hold only that station.
			var lo := HOLD_MM + FREE_MM * 0.46
			var hi := HOLD_MM + FREE_MM * 0.54
			outline = PackedVector2Array([
				-across * half, along * lo - across * half, along * lo - across * n,
				along * hi - across * n, along * hi - across * half,
				along * ARM_MM - across * half, along * ARM_MM + across * half,
				along * hi + across * half, along * hi + across * n,
				along * lo + across * n, along * lo + across * half, across * half])
		document.plates.append(AirframeDocument.make_arm_plate(
			outline, [], thickness, 0.0, Vector2.ZERO, along * ARM_MM))
	return document


static func _rating(document: AirframeDocument) -> Dictionary:
	var beam := ArmStrength.beam_of(document, _materials())
	return ArmStrength.rate(beam, _materials(), _refs())


## sigma * b * t^2 / (6 L), in newtons, from millimetres — the closed form, written here.
static func _expected_break_n(strength_pa: float, width_mm: float, thickness_mm: float) -> float:
	var b := width_mm / 1000.0
	var t := thickness_mm / 1000.0
	return strength_pa * b * t * t / (6.0 * FREE_MM / 1000.0)


static func _close(a: float, b: float, rel: float = 1.0e-6) -> bool:
	return absf(a - b) <= rel * absf(b)


static func _show(r: Dictionary) -> String:
	return "F %.2f N, stronger than %d of %d, '%s'" % [float(r.get("break_load_n", 0.0)),
		int(r.get("stronger_than", 0)), int(r.get("total", 0)), str(r.get("phrase", ""))]


# ---------------------------------------------------------------------------
# Capacity
# ---------------------------------------------------------------------------

static func _capacity() -> Array:
	var out: Array = []

	var thin := _rating(_drawn(14.0, 4.0))
	var thick := _rating(_drawn(14.0, 6.0))
	out.append(TestResult.new(
		"arm strength: a uniform arm breaks at sigma*b*t^2/(6L), from the material's own strength",
		_close(float(thin["break_load_n"]), _expected_break_n(STRENGTH_3K_PA, 14.0, 4.0)),
		"%s, want %.2f N" % [_show(thin), _expected_break_n(STRENGTH_3K_PA, 14.0, 4.0)]))
	# MUTATION: hard-code the thickness in ArmStrength.capacity (or take it from the plate stock
	# rather than the beam) and the ratio stops being (6/4)^2.
	out.append(TestResult.new(
		"arm strength: a thicker arm rates above a thinner one, by (t1/t0)^2 and in rank",
		_close(float(thick["break_load_n"]) / float(thin["break_load_n"]), pow(6.0 / 4.0, 2.0))
			and int(thick["stronger_than"]) > int(thin["stronger_than"]),
		"thin %s / thick %s" % [_show(thin), _show(thick)]))

	var narrow := _rating(_drawn(12.0, 5.0))
	var wide := _rating(_drawn(20.0, 5.0))
	# MUTATION: hard-code the width (or read the tip width instead of the section) and this fails.
	out.append(TestResult.new(
		"arm strength: a wider arm rates above a narrower one, linearly in b and in rank",
		_close(float(wide["break_load_n"]) / float(narrow["break_load_n"]), 20.0 / 12.0)
			and int(wide["stronger_than"]) > int(narrow["stronger_than"]),
		"narrow %s / wide %s" % [_show(narrow), _show(wide)]))

	var carbon := _rating(_drawn(14.0, 5.0, T3K))
	# A printed arm (item 19): PLA printed flat bends at its X-Y flexural record, 76 MPa (ISO 178, Bambu PLA Basic data sheet p. 2):
	# 2abbb39 moved bending off the 39 MPa tensile bar. The carbon beside it is at 45 degrees, 137.758 MPa (4239d06), and the catalogue's
	# 45-degree frames fell with it, so the PLA arm no longer ranks below all of them. Re-pinned 2026-12-29.
	var nylon := _rating(_drawn(14.0, 5.0, "pla_bambu_basic"))
	# MUTATION: use a fixed 600 MPa instead of the beam material's strength and this fails.
	out.append(TestResult.new(
		"arm strength: a weaker material lowers the rating, by the strength ratio and in rank",
		_close(float(nylon["break_load_n"]) / float(carbon["break_load_n"]), 76.0 / 137.758)
			and int(nylon["stronger_than"]) < int(carbon["stronger_than"])
			and str(nylon["phrase"]) == "between the 5\" Freestyle and the 7\" Long Range",
		"carbon %s / nylon %s" % [_show(carbon), _show(nylon)]))

	# The neck: same 20 mm root as the plain arm, 6 mm across the middle of the free part (from 46% to 54% of it). The weakest
	# section is the neck's NEAR edge, 46% along, with 54% of the free length beyond it: sigma*6*t^2/(6*FREE*0.54). (Before the
	# hole-less arm was measured at its corners this read the even station at 50%, which sits inside the neck and is 8% too strong.)
	# MUTATION: evaluate only the root station (s = 0) and this reports the un-necked capacity.
	var plain := _rating(_drawn(20.0, 5.0))
	var necked := _rating(_drawn(20.0, 5.0, T3K, 6.0))
	var neck_cap := STRENGTH_3K_PA * 0.006 * 0.005 * 0.005 / (6.0 * FREE_MM * 0.54 / 1000.0)
	out.append(TestResult.new(
		"arm strength: a necked arm breaks at its neck, not its root",
		_close(float(necked["break_load_n"]), neck_cap, 1.0e-6)
			and absf(float(necked["weakest_s_m"]) - FREE_MM * 0.46 / 1000.0) < 1.0e-6
			and float(necked["break_load_n"]) < float(plain["break_load_n"]),
		"plain %s / necked %s at s=%.4f, want %.2f N" % [_show(plain), _show(necked),
			float(necked["weakest_s_m"]), neck_cap]))

	# The label: the strength figure's tier is read from materials.json, not asserted by the code.
	# MUTATION: return a fixed "engineering" from strength_tier_of and the carbon side fails; return
	# a fixed "characteristic" and the printed side does (item 19: a printed arm carries its direction record's tier, handbook).
	out.append(TestResult.new(
		"arm strength: the strength figure's tier comes from materials.json (carbon characteristic, printed PLA handbook)",
		str(carbon["strength_tier"]) == "characteristic" and str(nylon["strength_tier"]) == "handbook",
		"carbon %s / nylon %s" % [carbon["strength_tier"], nylon["strength_tier"]]))
	return out


# ---------------------------------------------------------------------------
# The reference table and ranking
# ---------------------------------------------------------------------------

static func _references() -> Array:
	var out: Array = []
	var refs := _refs()
	var catalog := PartsCatalog.load_default()
	var materials := _materials()

	# Weakest first. MUTATION: delete the sort and the catalog's own (size) order shows through —
	# the Evoque F5 V2 sits after the V3 there and is stronger, so this fails.
	var sorted := true
	for i in range(1, refs.size()):
		if float(refs[i]["break_load_n"]) < float(refs[i - 1]["break_load_n"]):
			sorted = false
	out.append(TestResult.new("arm strength: the reference table is ordered weakest first",
		sorted and refs.size() >= 2, "%d references" % refs.size()))

	# Every plate frame with an arm, and the moulded one left out — counted, so the "of N" is honest.
	var plate_frames := 0
	for frame in catalog.list_category("frame"):
		if str((frame.get("specs", {}) as Dictionary).get("construction", "plate")) != "moulded" and not TubeBeam.applies(frame):
			plate_frames += 1
	out.append(TestResult.new(
		"arm strength: every plate frame in the catalog is a reference, and the moulded whoop is not",
		refs.size() == plate_frames and plate_frames > 0
			and not refs.any(func(r: Dictionary) -> bool: return r["part_id"] == "frame_65mm_whoop"),
		"%d references, %d plate frames" % [refs.size(), plate_frames]))

	# A TIE, handed in both orders, must come out the same way. MUTATION: drop the part_id tie-break
	# and the order follows the input.
	# An UNDRAWN frame, so its twin (another part id) is the same generated arm and plate: a drawn frame's twin would lose
	# the shipped drawing it is looked up by id, and stop being a twin.
	var base: Dictionary = catalog.get_part("frame_5in_deadcat").duplicate(true)
	var twin: Dictionary = base.duplicate(true)
	twin["part_id"] = "frame_5in_deadcat_twin"
	twin["name"] = "Twin"
	var forward := ArmStrength.references_of_frames([twin, base], materials)
	var backward := ArmStrength.references_of_frames([base, twin], materials)
	var ids_f := forward.map(func(r: Dictionary) -> String: return str(r["part_id"]))
	var ids_b := backward.map(func(r: Dictionary) -> String: return str(r["part_id"]))
	out.append(TestResult.new("arm strength: a tie ranks the same whichever order it arrives in",
		ids_f == ids_b and ids_f == ["frame_5in_deadcat", "frame_5in_deadcat_twin"],
		"%s / %s" % [ids_f, ids_b]))

	# PARITY: every catalog frame, rated against the table, is "about as strong as" itself and
	# stronger than exactly the frames below it in the table. ONE assertion naming every frame that
	# breaks it. MUTATION: count `<=` instead of `<` in rate() and every frame counts itself.
	var broken: Array[String] = []
	for i in range(refs.size()):
		var ref: Dictionary = refs[i]
		var document := FittedFrame.arm_document(catalog.get_part(str(ref["part_id"])))
		var rating := ArmStrength.rate(ArmStrength.beam_of(document, materials), materials, refs)
		# Two frames with the SAME published arm (the 7" and 8" cinelifters are both the Taurus X8
		# V3's 8 mm tube-clamp arm) tie: each is stronger than the frames strictly below the pair.
		var below := 0
		for other in refs:
			if float(other["break_load_n"]) < float(ref["break_load_n"]) * (1.0 - ArmStrength.TIE_FRACTION):
				below += 1
		if int(rating["stronger_than"]) != below or not (rating["nearest"] as Array).has(ref["name"]) \
				or not str(rating["phrase"]).begins_with("about as strong as"):
			broken.append("%s: %s (index %d)" % [ref["name"], _show(rating), i])
	out.append(TestResult.new(
		"arm strength: each catalog frame rates as itself, stronger than exactly the frames below it",
		broken.is_empty(), "none" if broken.is_empty() else "; ".join(broken)))

	# Between two references, the phrase names both rather than snapping to one. The 4 mm × 16.8 mm arm
	# sits at about 331 N — between the 3" Toothpick (282 N) and the 5" Race (378 N), >10% from each.
	# MUTATION: always use the "about as strong as" wording and this fails.
	var between := _rating(_drawn(16.8, 4.0))
	out.append(TestResult.new(
		"arm strength: an arm far from every reference says which two it falls between",
		str(between["phrase"]).begins_with("between the "), _show(between)))
	return out


# ---------------------------------------------------------------------------
# Size class
# ---------------------------------------------------------------------------

static func _size_class() -> Array:
	var out: Array = []
	var refs := _refs()
	var five := ArmStrength.size_class_of(110.0, refs)
	var five_count := refs.filter(func(r: Dictionary) -> bool: return r["size_class"] == "5\"").size()
	out.append(TestResult.new("arm strength: a 110 mm arm is cleanly a 5\" and compares against the 5\" frames",
		bool(five["clean"]) and str(five["size_class"]) == "5\""
			and (five["members"] as Array).size() == five_count and five_count >= 2,
		"%s, %d members of %d" % [five["size_class"], (five["members"] as Array).size(), five_count]))
	# 81.5 mm sits between the 3" Toothpick (75) and the 3.5" Freestyle (88), within 10% of both.
	# MUTATION: delete the two-classes-in-the-window check and this becomes a clean 3".
	var between := ArmStrength.size_class_of(81.5, refs)
	out.append(TestResult.new(
		"arm strength: an arm between two classes is not forced into one — it compares against all frames",
		not bool(between["clean"]) and (between["members"] as Array).size() == refs.size(),
		"clean=%s class='%s' members=%d" % [between["clean"], between["size_class"],
			(between["members"] as Array).size()]))
	return out


# ---------------------------------------------------------------------------
# The note
# ---------------------------------------------------------------------------

static func _arm_note(document: AirframeDocument) -> BuildWarning:
	for warning in FrameWarnings.of(document, AirframeProperties.compute(document, _materials())):
		if warning.id == &"arm_weaker_than_class":
			return warning
	return null


static func _note() -> Array:
	var out: Array = []
	# 1.5 mm × 12 mm at 110 mm: 49 N against the weakest 5" frame's 233 N.
	# MUTATION: make `weaker_than_class` always false (or compare against the class's STRONGEST from
	# above) and this goes quiet.
	var weak := _arm_note(_drawn(12.0, 1.5))
	out.append(TestResult.new(
		"arm strength: an arm much weaker than every 5\" frame raises the CHARACTERISTIC note, on the Arms row",
		weak != null and weak.severity == BuildWarning.Severity.CHARACTERISTIC
			and weak.item == WarningRows.ARMS and weak.short == "arm weaker than every 5\" frame"
			and weak.message.contains("not a crash prediction"),
		"none" if weak == null else "%s / %s / %s" % [weak.item, weak.short, weak.message]))
	# The typical 5": the catalog's own 5" Freestyle preset. MUTATION: compare against the class's
	# STRONGEST instead of its weakest and this fires on a stock frame.
	var typical := _arm_note(FittedFrame.arm_document(
		PartsCatalog.load_default().get_part("frame_5in_freestyle")))
	out.append(TestResult.new("arm strength: a typical 5\" arm raises no strength note",
		typical == null, "fired: %s" % (typical.message if typical != null else "")))
	# The weakest frame OF the class must not be flagged against itself (the tie band).
	# MUTATION: compare with `<=` and the 5" Race fires against its own figure.
	var race := _arm_note(FittedFrame.arm_document(
		PartsCatalog.load_default().get_part("frame_5in_race")))
	out.append(TestResult.new("arm strength: the weakest 5\" frame is not flagged as weaker than itself",
		race == null, "fired: %s" % (race.message if race != null else "")))
	return out


# ---------------------------------------------------------------------------
# The Arms page
# ---------------------------------------------------------------------------

static func _page() -> Array:
	var out: Array = []
	var panel := ArmsDetails.new()
	panel.render(FittedFrame.arm_document(
		PartsCatalog.load_default().get_part("frame_5in_freestyle")))
	var like_fact := panel.fact("strength_like")
	var rank_fact := panel.fact("strength_rank")
	var breaks_fact := panel.fact("break_load")
	var like := str(like_fact["value"])
	var rank := str(rank_fact["value"])
	var breaks := panel.row_text("break_load")
	var note := panel.strength_note_text()
	panel.set_footer_visible(false)
	var note_on_dock := panel.strength_note_text()
	panel.free()
	var refs := _refs()
	var index := -1
	for i in range(refs.size()):
		if refs[i]["part_id"] == "frame_5in_freestyle":
			index = i
	out.append(TestResult.new(
		"arm strength: the Arms page names the nearest frame and the rank, with the strength's tier",
		like == "about as strong as the 5\" Freestyle"
			and rank == "stronger than %d of %d frames" % [index, refs.size()] and rank_fact["tag"] == SourceTag.ESTIMATE,
		"%s / %s" % [like, rank]))
	out.append(TestResult.new(
		"arm strength: the break load is quoted in newtons only (never a force as kg), with the strength's tier",
		breaks_fact["value"] == "%.0f" % float(refs[index]["break_load_n"]) and breaks_fact["unit"] == "N"
			and breaks_fact["tag"] == SourceTag.ESTIMATE and not breaks.contains("kg"),
		breaks))
	# MUTATION: tie the footnote to the shared footer (hidden on the Lab dock) and the second half
	# fails; drop the sentence and the first half does.
	out.append(TestResult.new(
		"arm strength: the page footnote says the crash speed is a bracket that does not say a crash is survived, and stays on the dock (FRAME-100 C1 replaced 'impact is not modelled')",
		note.contains("bracket") and note.contains("not that a crash is survived")
			and note.contains("not computed") and note_on_dock == note,
		"'%s' / dock '%s'" % [note, note_on_dock]))
	return out
