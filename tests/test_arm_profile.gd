class_name TestArmProfile
extends RefCounted
## Measuring an arm's width profile off its own outline — airframe.md §10 question 1.
##
## ## Why this suite exists at all
##
## Up to now every beam number in the app came from `frames.json`'s `arm_width_mm`, which exists on
## exactly ONE of fifteen frames because no vendor publishes it (§9a). That is fine for a catalog
## and useless for an editor: a frame you draw yourself has no catalog entry, and the whole point of
## drawing one is that its arms are whatever you made them. So the width has to come from the
## polygon, and `ArmProfile` is the one place it does.
##
## §10 q1 settled that the CENTRELINE is authored and the WIDTH is measured. This suite is the
## measurement half. It asserts against shapes whose answer is known by construction — a rectangle
## is its own width everywhere, a trapezoid is linear between its ends — so a failure is a bug in
## the measurement and never a disagreement about what the right answer was.
##
## ## MUTATION NOTES
##
## The two that matter:
##
##   - `_test_rotation_does_not_move_the_widths` fails the moment anyone measures width along the
##     global Y axis instead of perpendicular to the authored centreline. Every arm in a generated
##     preset lies on a 45 degree diagonal, so that bug would be invisible on the shapes a lazier
##     suite would use and wrong on every real frame.
##   - `_test_a_notch_narrows_the_arm_where_it_bites` fails if the measurement takes the outer
##     extent of all crossings rather than the span containing the centreline. That version passes
##     on every convex shape and silently reports a notched arm as full width at its weakest
##     station.

const EPS := 1.0e-9


static func run() -> Array:
	var results: Array = []
	results.append(_test_a_rectangle_is_its_own_width_everywhere())
	results.append(_test_a_trapezoid_is_linear_between_its_ends())
	results.append(_test_rotation_does_not_move_the_widths())
	results.append(_test_the_ends_are_measured_not_dropped())
	results.append(_test_a_notch_narrows_the_arm_where_it_bites())
	results.append_array(_net_section_tests())
	results.append_array(_hole_less_tests())
	results.append(_test_a_centreline_outside_the_outline_is_refused())
	results.append(_test_a_zero_length_centreline_is_refused())
	results.append(_test_a_measured_rectangle_beam_equals_the_uniform_one())
	return results


# ---------------------------------------------------------------------------
# Shapes whose answer is known by construction
# ---------------------------------------------------------------------------

## A rectangle spanning x = 0..L at half-width h. Its width is 2h at every station, exactly.
static func _rectangle(length: float, half_width: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0.0, -half_width),
		Vector2(length, -half_width),
		Vector2(length, half_width),
		Vector2(0.0, half_width),
	])


## A symmetric taper: half-width h0 at the root, h1 at the tip, straight between.
static func _trapezoid(length: float, h0: float, h1: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0.0, -h0),
		Vector2(length, -h1),
		Vector2(length, h1),
		Vector2(0.0, h0),
	])


## Rotation done in DOUBLES, on the flat representation a document actually stores.
##
## Rotating a `PackedVector2Array` instead would be the obvious way to write this and would make the
## test lie: `Vector2` is 32-bit, so the fixture itself would arrive carrying ~1e-5 mm of noise, and
## the assertion below would have to be loosened to about 1e-4 mm to accommodate a defect in the
## TEST. At that tolerance a genuinely wrong perpendicular on a nearly-square arm would pass. The
## measurement under test reads doubles, so the fixture hands it doubles.
static func _rotated_flat(points: PackedVector2Array, degrees: float) -> PackedFloat64Array:
	var angle := deg_to_rad(degrees)
	var c := cos(angle)
	var sn := sin(angle)
	var out := PackedFloat64Array()
	for p in points:
		out.append(float(p.x) * c - float(p.y) * sn)
		out.append(float(p.x) * sn + float(p.y) * c)
	return out


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

## MUTATION: return the polygon's bounding-box height instead of the perpendicular span and this
## still passes — which is why the trapezoid and the notch tests below exist. This one only pins
## the easy case, so that a failure here means the machinery is broken rather than subtle.
static func _test_a_rectangle_is_its_own_width_everywhere() -> TestResult:
	var profile := ArmProfile.measure(_rectangle(100.0, 6.0), Vector2.ZERO, Vector2(100.0, 0.0))
	var ok: bool = profile["errors"].is_empty()
	var worst := 0.0
	for w in profile["widths_mm"]:
		worst = maxf(worst, absf(w - 12.0))
	return TestResult.new(
		"A rectangular arm measures 12 mm wide at every station",
		ok and worst < EPS,
		"worst deviation %.10f mm over %d stations" % [worst, profile["widths_mm"].size()])


## The taper is the number §4.2's compliance integral is most sensitive to, and a linear taper has
## an exact midpoint. MUTATION: sample the outline at the root only (the "arms are uniform" shortcut
## the catalog forced on us) and the midpoint reads 20 instead of 15.
static func _test_a_trapezoid_is_linear_between_its_ends() -> TestResult:
	var profile := ArmProfile.measure(_trapezoid(100.0, 10.0, 5.0), Vector2.ZERO, Vector2(100.0, 0.0))
	var stations: PackedFloat64Array = profile["stations_mm"]
	var widths: PackedFloat64Array = profile["widths_mm"]
	var worst := 0.0
	for i in range(stations.size()):
		# Half-widths 10 -> 5 means widths 20 -> 10, straight: w(s) = 20 - 0.1*s.
		worst = maxf(worst, absf(widths[i] - (20.0 - 0.1 * stations[i])))
	return TestResult.new(
		"A tapered arm measures its taper, not its root",
		profile["errors"].is_empty() and worst < 1.0e-6,
		"worst deviation %.10f mm from the exact taper" % worst)


## Every arm in a generated preset lies on a diagonal, so measuring along a global axis is a bug
## that hides on textbook shapes and corrupts every real frame.
##
## MUTATION: replace the perpendicular with Vector2.UP and this fails by a factor of ~1.41 on the
## 45 degree case.
static func _test_rotation_does_not_move_the_widths() -> TestResult:
	var flat := ArmProfile.measure(_trapezoid(100.0, 10.0, 5.0), Vector2.ZERO, Vector2(100.0, 0.0))
	var worst := 0.0
	for degrees in [30.0, 45.0, 135.0, -60.0]:
		var angle := deg_to_rad(degrees)
		var turned := ArmProfile.measure_flat(
			_rotated_flat(_trapezoid(100.0, 10.0, 5.0), degrees),
			0.0, 0.0,
			100.0 * cos(angle), 100.0 * sin(angle))
		if not turned["errors"].is_empty():
			return TestResult.new(
				"An arm's width is measured perpendicular to its own centreline",
				false, "rotation by %.0f deg produced %s" % [degrees, turned["errors"]])
		for i in range(flat["widths_mm"].size()):
			worst = maxf(worst, absf(turned["widths_mm"][i] - flat["widths_mm"][i]))
	return TestResult.new(
		"An arm's width is measured perpendicular to its own centreline",
		worst < 1.0e-9,
		"worst deviation %.10f mm across four rotations" % worst)


## The root station is where the bending moment is largest (§4.5) and the tip station is where the
## motor bolts on. Both sit exactly on a polygon edge, which is precisely where a naive
## straddle test drops the crossing and reports zero width.
##
## MUTATION: use a strict `da < 0 < db` straddle test and the tip station reads 0, which then makes
## ArmBeam refuse the arm entirely — an arm you drew correctly, refused for a rounding reason.
static func _test_the_ends_are_measured_not_dropped() -> TestResult:
	var profile := ArmProfile.measure(_rectangle(100.0, 6.0), Vector2.ZERO, Vector2(100.0, 0.0))
	var widths: PackedFloat64Array = profile["widths_mm"]
	var first := widths[0]
	var last := widths[widths.size() - 1]
	return TestResult.new(
		"The root and tip stations are measured, not dropped off the ends",
		absf(first - 12.0) < EPS and absf(last - 12.0) < EPS,
		"root %.6f mm, tip %.6f mm" % [first, last])


## A lightening cutout is a real thing a builder can draw, and an arm with one is not the same arm
## as one with the same outer extent. The measurement must span the MATERIAL the centreline actually
## runs through.
##
## MUTATION: take min/max of all crossings instead of the interval containing zero, and the notched
## station reports the full 12 mm — a notched arm reported as solid, at the exact station where it
## is weakest.
static func _test_a_notch_narrows_the_arm_where_it_bites() -> TestResult:
	# A rectangle with a slot cut in from the +y side at midspan, stopping 2 mm short of the
	# centreline. The material the centreline runs through is then y = -6..+2, i.e. 8 mm.
	var outline := PackedVector2Array([
		Vector2(0.0, -6.0), Vector2(100.0, -6.0), Vector2(100.0, 6.0),
		Vector2(55.0, 6.0), Vector2(55.0, 2.0), Vector2(45.0, 2.0), Vector2(45.0, 6.0),
		Vector2(0.0, 6.0),
	])
	var profile := ArmProfile.measure(outline, Vector2.ZERO, Vector2(100.0, 0.0), 21)
	var stations: PackedFloat64Array = profile["stations_mm"]
	var widths: PackedFloat64Array = profile["widths_mm"]
	var notched := -1.0
	var clear := -1.0
	for i in range(stations.size()):
		if absf(stations[i] - 50.0) < EPS:
			notched = widths[i]
		if absf(stations[i] - 10.0) < EPS:
			clear = widths[i]
	return TestResult.new(
		"A notch narrows the arm at the station it bites",
		absf(notched - 8.0) < 1.0e-6 and absf(clear - 12.0) < 1.0e-6,
		"notched station %.3f mm, clear station %.3f mm" % [notched, clear])


## An arm whose centreline misses its own plate is an authoring mistake, and the honest answer is
## "I cannot measure this", never a plausible width. §0's rule: nothing on screen may come from a
## number the physics did not read.
static func _test_a_centreline_outside_the_outline_is_refused() -> TestResult:
	var profile := ArmProfile.measure(
		_rectangle(100.0, 6.0), Vector2(0.0, 40.0), Vector2(100.0, 40.0))
	return TestResult.new(
		"A centreline that misses the plate is refused, not guessed",
		not profile["errors"].is_empty() and profile["widths_mm"].is_empty(),
		"errors: %s" % [profile["errors"]])


static func _test_a_zero_length_centreline_is_refused() -> TestResult:
	var profile := ArmProfile.measure(_rectangle(100.0, 6.0), Vector2.ZERO, Vector2.ZERO)
	return TestResult.new(
		"A zero-length centreline is refused",
		not profile["errors"].is_empty(),
		"errors: %s" % [profile["errors"]])


## The bridge to the physics: a measured rectangle must produce the SAME beam as the hand-built
## uniform one it is a picture of. If these two ever disagree, the app has two arm models again,
## which is the exact divergence airframe_model.gd was created to end.
##
## MUTATION: emit stations in millimetres rather than metres into ArmBeam and the stiffness is out
## by 10^3 — a number that still looks like a number.
static func _test_a_measured_rectangle_beam_equals_the_uniform_one() -> TestResult:
	var materials := FrameMaterials.load_default()
	var measured := ArmProfile.beam(
		_rectangle(100.0, 6.0), Vector2.ZERO, Vector2(100.0, 0.0),
		5.0, "carbon_3k_twill_0_90", materials)
	var uniform := ArmBeam.uniform(
		0.100, 0.012, 0.005, "carbon_3k_twill_0_90", materials)
	if measured == null:
		return TestResult.new(
			"A measured rectangle produces the same beam as the uniform one",
			false, "measurement returned null")
	var k_measured := measured.k_tip_n_per_m()
	var k_uniform := uniform.k_tip_n_per_m()
	var relative := absf(k_measured - k_uniform) / k_uniform
	return TestResult.new(
		"A measured rectangle produces the same beam as the uniform one",
		relative < 1.0e-9,
		"measured %.4f N/m, uniform %.4f N/m, relative %.10f" % [k_measured, k_uniform, relative])


# ---------------------------------------------------------------------------
# Slots, pockets and holes take their width out of the section (`measure_net_flat`).
# ---------------------------------------------------------------------------

## A 100 x 12 mm arm on +x with a 20 mm x 4 mm slot on the centreline from x=30 to x=50.
static func _slotted(slot_half: float = 2.0, slot_from: float = 30.0, slot_to: float = 50.0) -> Dictionary:
	var slot := PackedVector2Array([Vector2(slot_from, -slot_half), Vector2(slot_to, -slot_half), Vector2(slot_to, slot_half), Vector2(slot_from, slot_half)])
	return {"outline": AirframeDocument.flatten(_rectangle(100.0, 6.0)), "holes": [AirframeDocument.flatten(slot)]}


static func _net_section_tests() -> Array:
	var out: Array = []
	var m := FrameMaterials.load_default()
	var mat := "carbon_3k_twill_0_90"
	var arm := _slotted()
	var profile := ArmProfile.measure_net_flat(arm["outline"], arm["holes"], 0.0, 0.0, 100.0, 0.0)
	var widths: PackedFloat64Array = profile["widths_mm"]
	var stations: PackedFloat64Array = profile["stations_mm"]
	var at_slot := -1.0
	var before := -1.0
	for i in stations.size():
		if absf(stations[i] - 43.75) < 1.0e-6:
			at_slot = widths[i]
		if stations[i] < 30.0 and stations[i] > 29.99:
			before = widths[i]
	var below := 99.0
	for w in widths:
		below = minf(below, w)
	# MUTATION: measure_net_flat ignoring `holes` (the old measurement) reports 12 mm at x = 43.75.
	out.append(TestResult.new("net section: a 4 mm slot on the centreline leaves 8 mm of arm where it runs, 12 mm either side",
		absf(at_slot - 8.0) < 1.0e-6 and absf(below - 8.0) < 1.0e-6 and absf(before - 12.0) < 1.0e-6,
		"at x=43.75 %.4f, narrowest %.4f, just before the slot %.4f" % [at_slot, below, before]))
	# Sampled at the slot's own edges: stations a hair either side of x=30 and x=50 (the 17 even ones do not land there).
	var near_start := false
	var near_end := false
	for s in stations:
		if absf(s - 30.0) < 0.01 and absf(s - 30.0) > 1.0e-9:
			near_start = true
		if absf(s - 50.0) < 0.01 and absf(s - 50.0) > 1.0e-9:
			near_end = true
	out.append(TestResult.new("net section: a station is sampled at each slot edge, not only at the even ones", near_start and near_end,
		"stations %d" % stations.size()))
	# The weakest section is the slot's first edge: sigma b t^2 / (6 (L - 30)) with b = 8 mm, found by the capacity scan.
	var beam := ArmProfile.beam_flat(arm["outline"], 0.0, 0.0, 100.0, 0.0, 5.0, mat, m, 0.0, arm["holes"])
	var cap := ArmStrength.capacity(beam, m)
	var expected := 600.0e6 * 0.008 * 0.005 * 0.005 / (6.0 * 0.070)
	out.append(TestResult.new("net section: break load is the slotted section's, and it breaks at the slot's edge",
		absf(float(cap["break_load_n"]) - expected) < expected * 1.0e-3 and bool(cap["weakest_in_cut"]) and absf(float(cap["weakest_s_m"]) - 0.030) < 1.0e-4,
		"%.2f N against hand %.2f N, at %.4f m, in the cut %s" % [float(cap["break_load_n"]), expected, float(cap["weakest_s_m"]), bool(cap["weakest_in_cut"])]))
	# Mass is the net plan area: 12*100 - 4*20 = 1120 mm^2.
	var area_mm2 := beam.plan_area_m2() * 1.0e6
	out.append(TestResult.new("net section: the arm's plan area (and so its mass) is the outline less the slot",
		absf(area_mm2 - 1120.0) < 0.05, "%.3f mm^2 against 1120" % area_mm2))
	# Stiffness follows the narrowed section: slower to bend than the solid arm, faster than a uniform 8 mm arm.
	var solid := ArmBeam.uniform(0.1, 0.012, 0.005, mat, m)
	var narrow := ArmBeam.uniform(0.1, 0.008, 0.005, mat, m)
	var k := beam.k_tip_n_per_m()
	out.append(TestResult.new("net section: stiffness sits between the solid arm's and a uniform arm as narrow as the slot",
		k < solid.k_tip_n_per_m() * 0.999 and k > narrow.k_tip_n_per_m() * 1.001,
		"k %.0f, solid %.0f, narrow %.0f" % [k, solid.k_tip_n_per_m(), narrow.k_tip_n_per_m()]))
	# A hole OFF the centreline counts as much as a slot on it, and two holes at one station add.
	var sq_a := AirframeDocument.flatten(PackedVector2Array([Vector2(60, 3), Vector2(64, 3), Vector2(64, 5), Vector2(60, 5)]))
	var sq_b := AirframeDocument.flatten(PackedVector2Array([Vector2(60, -5), Vector2(64, -5), Vector2(64, -3), Vector2(60, -3)]))
	var two := ArmProfile.measure_net_flat(AirframeDocument.flatten(_rectangle(100.0, 6.0)), [sq_a, sq_b], 0.0, 0.0, 100.0, 0.0)
	var w62 := 0.0
	for i in two["stations_mm"].size():
		if absf(float(two["stations_mm"][i]) - 62.5) < 1.0e-6:
			w62 = float(two["widths_mm"][i])
	# MUTATION: counting only the hole the centreline touches (or only the first hole) gives 10 or 12.
	out.append(TestResult.new("net section: holes either side of the centreline each take their width (12 - 2 - 2 = 8 mm)",
		absf(w62 - 8.0) < 1.0e-6, "%.4f mm" % w62))
	# A slot wider than the arm cuts it in two: refused rather than clamped.
	var cut := _slotted(7.0)
	var refused := ArmProfile.measure_net_flat(cut["outline"], cut["holes"], 0.0, 0.0, 100.0, 0.0)
	out.append(TestResult.new("net section: a slot that cuts the arm through is refused", not (refused["errors"] as Array).is_empty(),
		"errors %s" % [refused["errors"]]))
	# A slot whose edge lies exactly on the grip (station 0) is read inside the arm, not skipped.
	var at_grip := _slotted(2.0, 0.0, 20.0)
	var grip := ArmProfile.measure_net_flat(at_grip["outline"], at_grip["holes"], 0.0, 0.0, 100.0, 0.0)
	out.append(TestResult.new("net section: a slot that starts exactly at the grip narrows the very first station",
		absf(float(grip["widths_mm"][0]) - 8.0) < 1.0e-6, "first station %.4f mm" % float(grip["widths_mm"][0])))
	return out


# ---------------------------------------------------------------------------
# An arm with NO holes is measured at its own corners too (a narrow notch must not fall between the even stations).
# ---------------------------------------------------------------------------

## A 100 x 12 mm arm on +x with a square notch from x = n0 to x = n1 taken from BOTH edges, leaving `left` mm of width there.
static func _notched(n0: float, n1: float, left: float) -> PackedVector2Array:
	var h := 6.0
	var k := left / 2.0
	return PackedVector2Array([Vector2(0, -h), Vector2(n0, -h), Vector2(n0, -k), Vector2(n1, -k), Vector2(n1, -h), Vector2(100, -h),
		Vector2(100, h), Vector2(n1, h), Vector2(n1, k), Vector2(n0, k), Vector2(n0, h), Vector2(0, h)])


static func _hole_less_tests() -> Array:
	var out: Array = []
	var m := FrameMaterials.load_default()
	var mat := "carbon_3k_twill_0_90"
	# A 2 mm notch, 5 mm of width left, 20..22 mm from the grip: the nearest even stations are 18.75 and 25.
	var flat := AirframeDocument.flatten(_notched(20.0, 22.0, 5.0))
	var beam := ArmProfile.beam_flat(flat, 0.0, 0.0, 100.0, 0.0, 5.0, mat, m)
	var cap := ArmStrength.capacity(beam, m)
	# sigma b t^2 / (6 (L - s)) at the notch's first edge: b = 5 mm, L - s = 80 mm (the grip, at 12 mm and 100 mm, is stronger: 300 N)
	var expected := 600.0e6 * 0.005 * 0.005 * 0.005 / (6.0 * 0.080)
	# MUTATION: measuring a hole-less arm at the 17 even stations only reports the grip's 300 N (1.9 times too strong).
	out.append(TestResult.new("hole-less arm: a 2 mm notch between two even stations is found (breaking load from its narrow part)",
		absf(float(cap["break_load_n"]) - expected) < expected * 1.0e-3,
		"%.2f N against hand %.2f N" % [float(cap["break_load_n"]), expected]))
	var widths: PackedFloat64Array = ArmProfile.measure_net_flat(flat, [], 0.0, 0.0, 100.0, 0.0)["widths_mm"]
	var narrowest := 99.0
	for w in widths:
		narrowest = minf(narrowest, w)
	out.append(TestResult.new("hole-less arm: the narrowest measured width is the notch's 5 mm", absf(narrowest - 5.0) < 1.0e-6, "%.6f mm" % narrowest))
	# Settling: a curved edge (a sine, 48 pieces a side) measured at 17, 33, 65 and 129 even places gives one breaking load to 0.1%,
	# and it matches the polygon's own worst section found by brute force.
	var pts := PackedVector2Array()
	var top: Array = []
	for i in 49:
		var x := 100.0 * i / 48.0
		top.append(Vector2(x, 6.0 - 2.5 * sin(PI * x / 100.0 * 3.0) * sin(PI * x / 100.0 * 3.0)))
	for v in top:
		pts.append(Vector2(v.x, -v.y))
	for i in range(48, -1, -1):
		pts.append(top[i])
	var curved := AirframeDocument.flatten(pts)
	var loads: Array = []
	for n in [17, 33, 65, 129]:
		var b := ArmProfile.beam_flat(curved, 0.0, 0.0, 100.0, 0.0, 5.0, mat, m, 0.0, [], n)
		loads.append(float(ArmStrength.capacity(b, m)["break_load_n"]))
	var worst := 0.0
	for i in range(1, loads.size()):
		worst = maxf(worst, absf(loads[i] - loads[i - 1]) / loads[i - 1])
	var brute := INF
	for i in 4001:
		var x := 100.0 * i / 4000.0
		if x >= 100.0:
			continue
		var piece := mini(int(x / (100.0 / 48.0)), 47)
		var f := (x - (top[piece] as Vector2).x) / ((top[piece + 1] as Vector2).x - (top[piece] as Vector2).x)
		var w := 2.0 * lerpf((top[piece] as Vector2).y, (top[piece + 1] as Vector2).y, f)
		brute = minf(brute, 600.0e6 * w * 1.0e-3 * 2.5e-5 / (6.0 * (100.0 - x) * 1.0e-3))
	out.append(TestResult.new("hole-less arm: on a curved edge halving the spacing (17, 33, 65, 129 places) moves the breaking load by under 0.1%",
		worst < 1.0e-3, "loads %s, worst step %.5f%%" % [loads, worst * 100.0]))
	out.append(TestResult.new("hole-less arm: the curved arm's breaking load matches a brute-force scan of the polygon within 0.1%",
		absf(loads[0] - brute) < brute * 1.0e-3, "%.2f N against %.2f N" % [loads[0], brute]))
	return out
