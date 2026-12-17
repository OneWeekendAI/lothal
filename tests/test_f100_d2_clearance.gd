class_name TestF100D2Clearance
extends RefCounted
## FRAME-100 D2: a catalogue frame's declared max prop is checked against the spacing of its own motors, with the fitted prop's tip gap
## quoted. Fails without the fix when:
##   - the check is still custom-frames-only (the inflated catalogue frame would not warn);
##   - the spacing is not the motors' (the hand figures below: 5" freestyle 155.56 mm apart, 8" cinelifter 282.84 mm);
##   - the tip gap is wrong or has the wrong sign (28.56 mm clear on a 5" prop, 22.2 mm into each other on a 7");
##   - the check fires on a declaration at or under the spacing (all 24 shipped frames: none may warn).

static func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


static func _overlap(b: Build) -> BuildWarning:
	for w in FramePlausibility.warnings_for(b):
		if w.id == &"prop_overlap":
			return w
	return null


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()

	# --- Hand figures. Quad X, arm 110 mm: neighbours 2 r sin(45 deg) = r sqrt 2 = 155.563 mm apart = 6.1243 in.
	#   5.0 in prop = 127.0 mm -> tips 28.563 mm apart.   7.0 in = 177.8 mm -> -22.237 mm (overlap).
	var freestyle: Dictionary = catalog.get_part("frame_5in_freestyle")
	r.append(TestResult.new("f100 d2 hand: 110 mm arms put neighbouring motors 6.1243 in (155.56 mm) apart",
		_near(FrameClearance.spacing_inches(freestyle) * 25.4, 155.563, 1.0e-3), str(FrameClearance.spacing_inches(freestyle) * 25.4)))
	r.append(TestResult.new("f100 d2 hand: tip gap 28.563 mm for a 5 in prop, -22.237 mm for a 7 in prop",
		_near(FrameClearance.neighbour_tip_gap_mm(freestyle, 5.0), 28.563, 1.0e-3) and _near(FrameClearance.neighbour_tip_gap_mm(freestyle, 7.0), -22.237, 1.0e-3),
		"%f %f" % [FrameClearance.neighbour_tip_gap_mm(freestyle, 5.0), FrameClearance.neighbour_tip_gap_mm(freestyle, 7.0)]))
	var cine: Dictionary = catalog.get_part("frame_8in_cinelifter")
	r.append(TestResult.new("f100 d2 hand: the 8 in cinelifter (own layout, 200 mm arms) is 282.84 mm between neighbours, from its motor positions",
		_near(FrameClearance.spacing_inches(cine) * 25.4, 282.843, 1.0e-2), str(FrameClearance.spacing_inches(cine) * 25.4)))
	r.append(TestResult.new("f100 d2: no prop diameter or no arm length is NAN, never a gap",
		is_nan(FrameClearance.neighbour_tip_gap_mm(freestyle, 0.0)) and is_nan(FrameClearance.neighbour_tip_gap_mm({"specs": {}}, 5.0)), ""))

	# --- Every shipped frame declares at or under its spacing: none warns.
	var warned: Array = []
	var frames := 0
	for frame in catalog.list_category("frame"):
		frames += 1
		var specs: Dictionary = (frame as Dictionary).get("specs", {})
		if float(specs.get("max_prop_inches", 0.0)) > FrameClearance.spacing_inches(frame):
			warned.append(String(frame["part_id"]))
	var ref_build := ReferenceBuild.build()
	r.append(TestResult.new("f100 d2: none of the %d shipped frames declares more than its motors allow; the reference build has no prop_overlap" % frames,
		frames >= 20 and warned.is_empty() and _overlap(ref_build) == null, str(warned)))

	# --- A catalogue frame whose declaration is inflated.
	var inflated := freestyle.duplicate(true)
	inflated["specs"]["max_prop_inches"] = 7.0
	var b := Build.from_ids(catalog, "frame_5in_freestyle", "motor_2207_1960kv", "prop_5x43x3", ReferenceBuild.BATTERY_ID)
	b.frame = inflated
	var w := _overlap(b)
	var in_build := b.warnings().any(func(x): return x.id == &"prop_overlap")
	r.append(TestResult.new("f100 d2: a catalogue frame declaring 7.0 in on 110 mm arms warns, quotes the spacing and the 5 in prop's 28.6 mm gap",
		w != null and in_build and w.message.contains("6.1\" apart") and w.message.contains("7.0\" props") and w.message.contains("29 mm apart") \
		and _near(float(w.values["tip_gap_mm"]), 28.563, 0.05), "" if w == null else w.message))
	var seven := Build.from_ids(catalog, "frame_5in_freestyle", "motor_2207_1960kv", "prop_7x4x3", ReferenceBuild.BATTERY_ID)
	seven.frame = inflated
	var w7 := _overlap(seven)
	r.append(TestResult.new("f100 d2: with a 7 in prop fitted the tips are 22 mm into each other",
		w7 != null and w7.message.contains("22 mm into each other") and float(w7.values["tip_gap_mm"]) < 0.0, "" if w7 == null else w7.message))
	# The boundary: declared exactly at the spacing is not a mismatch.
	var exact := freestyle.duplicate(true)
	exact["specs"]["max_prop_inches"] = FrameClearance.spacing_inches(freestyle)
	var e := Build.from_ids(catalog, "frame_5in_freestyle", "motor_2207_1960kv", "prop_5x43x3", ReferenceBuild.BATTERY_ID)
	e.frame = exact
	r.append(TestResult.new("f100 d2: a declaration exactly at the spacing is no mismatch", _overlap(e) == null, ""))
	return r
