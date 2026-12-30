class_name TestJointStrength
extends RefCounted
## Frame work item 6: bolts and holes (JointStrength). One test per case, each against a number worked out by hand in the comment above it.
## MUTATIONS (run by hand, each fails a named test below): crushing area d*t -> d; tear-out 2*e*t -> e*t; splitting using d instead of w - d;
## shear factor 0.6 -> 1.0; torque in N.m not N.mm; V/n -> V; sum r^2 dropped; lever from the tip not the centre; coincidence tolerance
## removed; arm bolts proposed over existing ones; e taken as the far edge; carbon strength borrowed without the estimate mark.


static func _mats() -> FrameMaterials:
	return ArmStrength.shared_materials()


static func _near(a: float, b: float, rel := 0.001) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-9)


## One arm along +x (0..60 mm, 20 wide, 2 thick) with one M3 hole at x = `hole_x`, in `material`.
static func _plain(hole_x: float, material: String, t := 2.0) -> AirframeDocument:
	var doc := AirframeDocument.new()
	doc.material_id = material
	var outline := PackedVector2Array([Vector2(0, -10), Vector2(60, -10), Vector2(60, 10), Vector2(0, 10)])
	var hole := PolygonProps.tessellate_circle(Vector2(hole_x, 0), 1.6, PolygonProps.DEFAULT_CHORD_TOLERANCE_MM, true)
	doc.plates.append(AirframeDocument.make_arm_plate(outline, [hole], t, 0.0, Vector2(0, 0), Vector2(60, 0)))
	return doc


static func _bolt(x: float, y := 0.0, thread := 3.0) -> Dictionary:
	return {"centre": Vector2(x, y), "thread_d_mm": thread, "hole_d_mm": thread + 0.2, "plates": [0]}


static func _id(checks: Array, id: String) -> Dictionary:
	for c in checks:
		if str(c["id"]) == id:
			return c
	return {}


static func _joint(kind: String, bolts: Array, tip: Vector2) -> Dictionary:
	var c := Vector2.ZERO
	for b in bolts:
		c += b["centre"]
	return {"id": "x", "kind": kind, "plate_index": 0, "arm_name": "arm 1 of 1", "thread_d_mm": float((bolts[0] as Dictionary)["thread_d_mm"]), "bolts": bolts, "centre": c / float(bolts.size()), "axis": Vector2.RIGHT, "tip": tip, "root": Vector2.ZERO}


static func _session_rows(frame_id := "") -> Array:
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	if frame_id != "":
		s.set_part("frame", frame_id)
	return FrameTestReport.collect(s, cat)


static func _row(rows: Array, id: String) -> Dictionary:
	for r in rows:
		if str(r["id"]) == id:
			return r
	return {}


static func run() -> Array:
	var out: Array = []
	out.append_array(_holes_vs_list())
	out.append_array(_screws())
	out.append_array(_single_bolt())
	out.append_array(_motor_pattern())
	out.append_array(_arm_root())
	out.append_array(_near_edge())
	out.append_array(_missing_strength())
	out.append_array(_missing_bolts())
	out.append_array(_shape_change())
	out.append_array(_limits())
	out.append_array(_cases_and_report())
	out.append_array(_landing_screws())
	out.append_array(_pivot_model())
	out.append_array(_bolt_positions())
	return out


# Stress areas: the formula must land on the printed values (M3 5.03, M4 8.78, ISO 724 via Bossard / Engineering ToolBox) before M2 and M2.5 are trusted.
static func _screws() -> Array:
	var out: Array = []
	out.append(TestResult.new("stress area M3 5.03 and M4 8.78 mm2 as printed; M2 2.07, M2.5 3.39", _near(JointStrength.stress_area_mm2(3.0), 5.03, 0.004) and _near(JointStrength.stress_area_mm2(4.0), 8.78, 0.004) \
		and _near(JointStrength.stress_area_mm2(2.0), 2.07, 0.01) and _near(JointStrength.stress_area_mm2(2.5), 3.39, 0.01), str(JointStrength.stress_area_mm2(2.0))))
	# M3 8.8: breaking 4020 N printed (tension, sourced); shear 0.6 x 4020 = 2412 N (estimate).
	var te := JointStrength.tension_limit(3.0, "8.8")
	var sh := JointStrength.shear_limit(3.0, "8.8")
	out.append(TestResult.new("M3 8.8 tension 4020 N sourced, shear 2412 N estimate", float(te["n"]) == 4020.0 and te["tag"] == SourceTag.SOURCED and _near(float(sh["n"]), 2412.0) and sh["tag"] == SourceTag.ESTIMATE, str(sh)))
	# M2 has no printed load: A_s x Rm = 2.073 x 800 = 1658 N, derived.
	var m2 := JointStrength.tension_limit(2.0, "8.8")
	out.append(TestResult.new("M2 8.8 tension is stress area x 800 MPa, derived, not borrowed", _near(float(m2["n"]), 1658.6, 0.01) and m2["tag"] == SourceTag.DERIVED, str(m2["n"])))
	out.append(TestResult.new("the screw class is an input: 10.9 shear 0.5 x 5230 = 2615 N; an unknown class is not calculated", _near(float(JointStrength.shear_limit(3.0, "10.9")["n"]), 2615.0) and not is_finite(float(JointStrength.shear_limit(3.0, "99.9")["n"])), ""))
	return out


# One M3 bolt at x = 15 in 2 mm 7075, 30 N along +x. d t = 3 x 2 = 6 mm2, crushing 30/6 = 5 MPa. e = 15 (the root side is nearer than the 45 to the tip),
# tear-out 30 / (2 x 15 x 2) = 0.5 MPa against the lowest sourced shear 317.2 -> 634.4 times. Material either side 8.5 + 8.5 = 17 mm, splitting 30 / (17 x 2)
# = 0.88235 MPa against 570 -> 646.0 times. Bearing: the 7075 record nearest below e/D 5, w/D 6.67 is e/D 2.0 at 992.8 (ultimate; no offset record) -> 198.56 times.
static func _single_bolt() -> Array:
	var out: Array = []
	var doc := _plain(15.0, "aluminium_7075")
	var cs := JointStrength.plate_checks(doc, _mats(), 0, _bolt(15.0), Vector2(30, 0))
	var cr := _id(cs, "crushing")
	var to := _id(cs, "tear_out")
	var sp := _id(cs, "splitting")
	out.append(TestResult.new("single bolt: crushing 5 MPa against 992.8 MPa (the ultimate figure nearest below e/D 5), 198.6 times", _near(float(cr["force"]), 5.0, 0.002) and _near(float(cr["times"]), 198.56, 0.003), str(cr)))
	out.append(TestResult.new("single bolt: tear-out 0.5 MPa against 317.2 MPa, 634.4 times", _near(float(to["force"]), 0.5, 0.01) and _near(float(to["times"]), 634.4, 0.015), str(to)))
	out.append(TestResult.new("single bolt: splitting 0.882 MPa against 570 MPa, 646 times", _near(float(sp["force"]), 0.88235, 0.01) and _near(float(sp["times"]), 646.0, 0.015), str(sp)))
	out.append(TestResult.new("every check carries its source and a tag from the vocabulary", cs.all(func(c): return str(c["source"]) != "" and SourceTag.VOCAB.has(str(c["tag"]))), ""))
	# The screw: 30 N shear against 2412 N is 80.4 times; tension 30 N against 4020 N is 134 times.
	var sc := JointStrength.screw_checks(_bolt(15.0), 30.0, 30.0, "8.8")
	out.append(TestResult.new("single bolt: screw shear 80.4 times, tension 134 times, pull-through not calculated", _near(float(_id(sc, "screw_shear")["times"]), 80.4) and _near(float(_id(sc, "screw_tension")["times"]), 134.0) and str(_id(sc, "pull_through")["state"]) == "not_calculated", ""))
	return out


# Four M3 at (+-8, +-8) from the motor, 16 mm pattern. r = 11.314, sum r^2 = 4 x 128 = 512 mm2. Torque 0.5 N.m = 500 N.mm: tangential 500 x r / 512 = 11.048 N each,
# as the vector (-+7.8125, +-7.8125). Side force 20 N: 5 N each across the arm (+y). Worst sign: (7.8125, 12.8125), length 15.0065. Lift 40 N: 10 N each.
static func _motor_pattern() -> Array:
	var out: Array = []
	var bolts := [_bolt(142, 8), _bolt(158, 8), _bolt(142, -8), _bolt(158, -8)]
	var j := _joint(JointStrength.KIND_MOTOR, bolts, Vector2(150, 0))
	var l := JointStrength.bolt_loads(j, 40.0, 20.0, 0.5)
	var worst := 0.0
	for b in l["bolts"]:
		worst = maxf(worst, (b["shear"] as Vector2).length())
	out.append(TestResult.new("motor pattern: 15.0065 N on every screw from 20 N sideways plus 0.5 N.m", _near(worst, 15.0065, 0.001) and l["bolts"].all(func(b): return _near((b["shear"] as Vector2).length(), 15.0065, 0.001)), str(worst)))
	out.append(TestResult.new("motor pattern: lift 40 N is 10 N in tension on each, and the overturning is named as not included", _near(float(l["bolts"][0]["axial_n"]), 10.0) and str(l["not_included"]).contains("overturning"), str(l["not_included"])))
	var torque_only := JointStrength.bolt_loads(j, 0.0, 0.0, 0.5)
	out.append(TestResult.new("motor pattern: torque alone is 11.048 N on each screw", _near((torque_only["bolts"][0]["shear"] as Vector2).length(), 11.048, 0.001), str(torque_only["bolts"][0])))
	return out


# Two bolts on the arm at x = 10 and 30 (centre 20), the tip at 150, NO plate edge known, so the pivot is the outermost bolt (x = 30): the inner bolt is a = 20 mm
# inboard, the outer 0. Lever from the pivot 150 - 30 = 120 mm, 40 N lift is M = 4800 N.mm; sum a^2 = 400 mm2: the inner bolt pulls 4800 x 20 / 400 = 240 N, the outer
# none (it is the fulcrum). (This replaced the old "couple about the group's centre" figure of 280 N on each bolt, which counted both bolts pulling.)
# 30 N sideways: M = 30 x 130 mm = 3.9 N.m turning, r = 10 mm each, sum r^2 = 200 mm2: 3900 x 10/200 = 195 N
# (the bolts lie on the arm's line, so it acts across the arm) + 15 N direct, also across: 210 N.
static func _arm_root() -> Array:
	var out: Array = []
	var j := _joint(JointStrength.KIND_ARM, [_bolt(10, 0, 2.0), _bolt(30, 0, 2.0)], Vector2(150, 0))
	var up := JointStrength.bolt_loads(j, 40.0, 0.0, 0.0)
	out.append(TestResult.new("two-bolt arm root, no plate edge known (pivot at the outer bolt): 40 N lift gives 240 N on the inner bolt and none on the outer", _near(float(up["bolts"][0]["axial_n"]), 240.0, 0.002) and float(up["bolts"][1]["axial_n"]) == 0.0, str(up["bolts"])))
	var side := JointStrength.bolt_loads(j, 0.0, 30.0, 0.0)
	out.append(TestResult.new("two-bolt arm root: 30 N sideways gives 210 N shear on each bolt (195 turning + 15 direct, both across the arm)", _near((side["bolts"][0]["shear"] as Vector2).length(), 210.0, 0.002), str(side["bolts"][0])))
	var one := _joint(JointStrength.KIND_ARM, [_bolt(10, 0, 2.0)], Vector2(150, 0))
	var l1 := JointStrength.bolt_loads(one, 40.0, 30.0, 0.0)
	out.append(TestResult.new("one arm bolt cannot carry a moment: named, only the direct force counted", _near(float(l1["bolts"][0]["axial_n"]), 40.0) and str(l1["not_included"]).contains("bending moment") and str(l1["not_included"]).contains("turning moment"), str(l1["not_included"])))
	var across := _joint(JointStrength.KIND_ARM, [_bolt(20, 6, 2.0), _bolt(20, -6, 2.0)], Vector2(150, 0))
	out.append(TestResult.new("two bolts side by side across the arm carry no bending couple (named, not a rounding-noise answer)", str(JointStrength.bolt_loads(across, 40.0, 0.0, 0.0)["not_included"]).contains("bending moment") and _near(float(JointStrength.bolt_loads(across, 40.0, 0.0, 0.0)["bolts"][0]["axial_n"]), 20.0), ""))
	return out


# The same bolt 2 mm from the end: e = 2 (the shorter way), tear-out 30 / (2 x 2 x 2) = 3.75 MPa against 317.2 -> 84.59 times, from 634 at e = 15. e/D = 0.67 is below
# every tested bearing condition (1.5): crushing is not calculated and says so, not an extrapolation.
static func _near_edge() -> Array:
	var out: Array = []
	var doc := _plain(2.0, "aluminium_7075")
	var cs := JointStrength.plate_checks(doc, _mats(), 0, _bolt(2.0), Vector2(30, 0))
	out.append(TestResult.new("hole near an edge: tear-out 3.75 MPa, 84.6 times", _near(float(_id(cs, "tear_out")["force"]), 3.75, 0.01) and _near(float(_id(cs, "tear_out")["times"]), 84.59, 0.015), str(_id(cs, "tear_out"))))
	out.append(TestResult.new("hole near an edge: crushing is not calculated below the tested range", str(_id(cs, "crushing")["state"]) == "not_calculated" and str(_id(cs, "crushing")["reason"]).contains("below the tested range"), str(_id(cs, "crushing")["reason"])))
	out.append(TestResult.new("a hole at 1.5 d is not red by itself: the edge row is Look at this, never Fail", _hole_edge_row_result() == FrameTestReport.LOOK, _hole_edge_row_result()))
	var rule := JointStrength.edge_rule()
	out.append(TestResult.new("the edge rule is reported with its numbers and sources", rule["flag_ratio"] == 1.5 and rule["carbon"] == 3.0 and rule["metals"] == [1.5, 2.0] and str(rule["text"]).contains("ntrs.nasa.gov") and str(rule["text"]).contains("PMC10975377"), ""))
	return out


static func _hole_edge_row_result() -> String:
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	var rows := FrameTestReport.collect(s, cat, 2.0, [HardwareMass.hole_to_edge_warning(2.0, 3.0)])
	return str(_row(rows, "hole_edge").get("result", ""))


# 3K twill has no bearing, shear or own-tolerance figure: bearing borrows the aerospace prepreg's and says so (estimate); tear-out stays not calculated and visible.
static func _missing_strength() -> Array:
	var out: Array = []
	var doc := _plain(15.0, "carbon_3k_twill_0_90")
	var cs := JointStrength.plate_checks(doc, _mats(), 0, _bolt(15.0), Vector2(30, 0))
	var cr := _id(cs, "crushing")
	out.append(TestResult.new("carbon: crushing uses another material's figure, marked as such and as an estimate", str(cr["state"]) == "ok" and cr["tag"] == SourceTag.ESTIMATE and str(cr["source"]).begins_with("from another material"), str(cr["source"])))
	var to := _id(cs, "tear_out")
	# Hole at x = 15 in a 20 wide, 2 thick plate, 30 N along x: e = 15 mm, 30 / (2 x 15 x 2) = 0.5 MPa against the room-temperature, dry (RTD) minimum in-plane shear at the 0.2 % offset, 5.65 ksi x 6.894757 = 38.955 MPa (NCAMP 3K plain weave, lowest of 26 specimens), 38.955 / 0.5 = 77.91 times (was 22.4 MPa, the hot-wet mean, 44.8 times; the 5 % strain figures are another property and are not used).
	out.append(TestResult.new("carbon: tear-out is calculated from another woven carbon's in-plane shear (RTD minimum 38.955 MPa, 0.2 % offset), tagged estimate, from another material", str(to["state"]) == "ok" and to["tag"] == SourceTag.ESTIMATE and str(to["source"]).begins_with("estimate, from another material (") and _near(float(to["force"]), 0.5, 0.01) and _near(float(to["limit"]), 38.955, 0.002) and _near(float(to["times"]), 77.91, 0.01), str(to)))
	var qd := _plain(15.0, "carbon_quasi_isotropic")
	var qto := _id(JointStrength.plate_checks(qd, _mats(), 0, _bolt(15.0), Vector2(30, 0)), "tear_out")
	out.append(TestResult.new("quasi-isotropic carbon has no in-plane shear figure, so tear-out stays not calculated", str(qto["state"]) == "not_calculated" and str(qto["reason"]).contains("shear strength"), str(qto)))
	var ad := _plain(15.0, "aluminium_6061")
	var ac := JointStrength.plate_checks(ad, _mats(), 0, _bolt(15.0), Vector2(30, 0))
	out.append(TestResult.new("6061: no bearing strength sourced, so crushing is not calculated, never borrowed from carbon", str(_id(ac, "crushing")["state"]) == "not_calculated", str(_id(ac, "crushing"))))
	var joint := _joint(JointStrength.KIND_MOTOR, [_bolt(15.0)], Vector2(60, 0))
	var ans := JointStrength._joint_answer(doc, _mats(), joint, JointStrength.bolt_loads(joint, 30.0, 0.0, 0.0), "8.8", "full", 30.0)
	out.append(TestResult.new("the joint's answer is its weakest known check, and the missing ones stay listed", ans["state"] == "ok" and not (ans["missing"] as Array).is_empty() and float(ans["worst"]["times"]) == float(ans["times"]), str(ans["missing"].size())))
	return out


static func _missing_bolts() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	var race := AirframeDocument.from_catalog_frame(cat.get_part("frame_5in_race"))
	var f := JointStrength.find(race)
	out.append(TestResult.new("a stock catalogue frame (5in race) has motor screws and no arm bolts: 'not calculated: no arm bolts drawn'", not bool(f["arm_bolts_drawn"]) and bool(f["motor_screws_drawn"]) and str(f["note"]) == JointStrength.NO_ARM_BOLTS, str(f["note"])))
	var holes_before := 0
	for p in race.plates:
		holes_before += AirframeDocument.plate_holes(p).size()
	var hardware_before := race.hardware.size()
	var plan := JointStrength.propose_arm_bolts(race)
	var holes_after := 0
	for p in race.plates:
		holes_after += AirframeDocument.plate_holes(p).size()
	out.append(TestResult.new("proposals: two per arm (8), none applied by themselves: holes and hardware unchanged", plan.size() == 8 and holes_before == holes_after and hardware_before == race.hardware.size(), str(plan.size())))
	var inside := true
	for p in plan:
		var plate: Dictionary = race.plates[int(p["plate_index"])]
		inside = inside and Geometry2D.is_point_in_polygon(p["centre_mm"], AirframeDocument.plate_outline(plate))
	out.append(TestResult.new("proposed bolts lie inside their arm", inside, ""))
	var cl := {}
	for id in ["sub250_35", "six_inch", "toothpick", "four_inch", "five_inch", "seven_lr"]:
		var d := AirframeDocument.load_from("res://assets/models/classes/%s_frame.json" % id)
		cl[id] = bool(JointStrength.find(d)["arm_bolts_drawn"])
	out.append(TestResult.new("no shipped class drawing has an arm bolt (an arm hole and a plate hole that coincide)", not cl.values().has(true), str(cl)))
	var five := JointStrength.find(AirframeDocument.load_from("res://assets/models/classes/five_inch_frame.json"))
	out.append(TestResult.new("the shipped 5in: 4 motor screw joints, and the 16 root holes with no partner are said, not called bolts", five["joints"].size() == 4 and int(five["unpaired_near_root"]) == 16 and str(five["note"]).contains("no matching hole"), str(five["note"])))
	var none := 0
	for p in cat.list_category("frame"):
		if bool(JointStrength.find(AirframeDocument.from_catalog_frame(p))["arm_bolts_drawn"]):
			none += 1
	out.append(TestResult.new("no catalogue preset draws arm bolts", none == 0, str(none)))
	return out


# A frame changed in the Shape tab: removing the bottom plate's holes unfinds the arm bolts; thickening the bottom plate to 4 mm moves its crushing stress.
static func _shape_change() -> Array:
	var out: Array = []
	var doc := _with_bolts(AirframeDocument.load_from("res://assets/models/classes/five_inch_frame.json"))
	var f := JointStrength.find(doc)
	var armj := 0
	for j in f["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			armj += 1
	out.append(TestResult.new("a drawing with M3 holes in the arm and the bottom plate at the same place has 4 arm-bolt joints of 2 bolts, through arm and plate", armj == 4 and bool(f["arm_bolts_drawn"]) and f["joints"].any(func(j): return j["kind"] == "arm" and (j["bolts"][0]["plates"] as Array).size() == 2), str(armj)))
	var base := AirframeDocument.load_from("res://assets/models/classes/five_inch_frame.json")
	var edited := AirframeDocument.from_dictionary(doc.to_dictionary())
	for i in edited.plates.size():
		if str(edited.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
			edited.plates[i]["holes"] = base.plates[i]["holes"].duplicate()
	out.append(TestResult.new("Shape tab: take the bottom plate's bolt holes out and the arm bolts are no longer found", not bool(JointStrength.find(edited)["arm_bolts_drawn"]), ""))
	# Dragging one partner 1 mm (more than the 0.2 mm clearance of a 3.2 mm hole for an M3) leaves one bolt on that arm.
	var moved := AirframeDocument.from_dictionary(doc.to_dictionary())
	var holes: Array = moved.plates[0]["holes"]
	var h := AirframeDocument.points_of(holes[holes.size() - 1])
	for q in h.size():
		h[q] += Vector2(1.0, 0.0)
	holes[holes.size() - 1] = AirframeDocument.flatten(h)
	var count := 0
	for j in JointStrength.find(moved)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM and str(j["arm_name"]) == "arm 1 of 4":
			count = (j["bolts"] as Array).size()
	out.append(TestResult.new("Shape tab: a hole dragged 1 mm off its partner stops being a bolt (1 of 2 left on that arm)", count == 1, str(count)))
	return out


## The drawing with two M3 holes added to every arm near its root and the same two in the bottom plate (side by side across the arm, inside the plate).
static func _with_bolts(doc: AirframeDocument) -> AirframeDocument:
	var bottom := -1
	for i in doc.plates.size():
		if str(doc.plates[i]["role"]) == AirframeDocument.ROLE_BOTTOM:
			bottom = i
	for plate in doc.plates:
		if str(plate["role"]) != AirframeDocument.ROLE_ARM:
			continue
		var hold := ArmClamp.hold(doc, plate)
		var axis: Vector2 = ((hold["tip"] as Vector2) - (hold["root"] as Vector2)).normalized()
		var perp := Vector2(-axis.y, axis.x)
		for sgn in [-1.0, 1.0]:
			var c: Vector2 = (hold["root"] as Vector2) + axis * 4.0 + perp * 6.0 * sgn
			(plate["holes"] as Array).append(AirframeDocument.flatten(PolygonProps.tessellate_circle(c, 1.6, PolygonProps.DEFAULT_CHORD_TOLERANCE_MM, true)))
			(doc.plates[bottom]["holes"] as Array).append(AirframeDocument.flatten(PolygonProps.tessellate_circle(c, 1.6, PolygonProps.DEFAULT_CHORD_TOLERANCE_MM, true)))
	return doc


# Zero load: every check is "no load" (infinite times), never a failure. Double the thickness: the bearing stress halves exactly (30 N / (3 x 4) = 2.5 MPa).
static func _limits() -> Array:
	var out: Array = []
	var d2 := _plain(15.0, "aluminium_7075", 2.0)
	var d4 := _plain(15.0, "aluminium_7075", 4.0)
	var c2 := _id(JointStrength.plate_checks(d2, _mats(), 0, _bolt(15.0), Vector2(30, 0)), "crushing")
	var c4 := _id(JointStrength.plate_checks(d4, _mats(), 0, _bolt(15.0), Vector2(30, 0)), "crushing")
	out.append(TestResult.new("double the thickness halves the crushing stress (5 -> 2.5 MPa)", _near(float(c4["force"]), 2.5, 0.002) and _near(float(c2["force"]) / float(c4["force"]), 2.0, 0.002), str(c4["force"])))
	var zero := JointStrength.plate_checks(d2, _mats(), 0, _bolt(15.0), Vector2.ZERO)
	var sc := JointStrength.screw_checks(_bolt(15.0), 0.0, 0.0, "8.8")
	out.append(TestResult.new("zero load: every plate and screw check is infinite times over, none fails", zero.all(func(c): return is_inf(float(c["times"]))) and is_inf(float(_id(sc, "screw_shear")["times"])), ""))
	var thick := _plain(15.0, "aluminium_7075", 0.0)
	out.append(TestResult.new("a plate with no thickness is not calculated, not a division by zero", str(JointStrength.plate_checks(thick, _mats(), 0, _bolt(15.0), Vector2(30, 0))[0]["state"]) == "not_calculated", ""))
	return out


static func _cases_and_report() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	var s := DesignSession.default_for_class("five_inch")
	var inp := FrameTestReport.inputs_of(s, cat)
	var doc: AirframeDocument = _with_bolts(AirframeDocument.from_dictionary((inp["shape_doc"] as AirframeDocument).to_dictionary()))
	var arm_set := ArmStrength.arm_set(inp["arms_doc"], inp["materials"])
	var arms := FrameTestReport.push_arms(inp, arm_set)
	var ctx := PushCases.context_of_build(inp["build"])
	var res := JointStrength.over_cases(doc, inp["materials"], ctx, arms, PushCases.remembered())
	out.append(TestResult.new("the 5in with bolts added: 4 motor joints and 4 arm-bolt joints, each with a weakest check", res["joints"].size() == 8 and res["joints"].all(func(j): return str(j["state"]) == "ok" and not (j["worst"] as Dictionary).is_empty()), str(res["joints"].size())))
	# Flat landing on the real 5 inch: the arm's push is NOT the screws' tension. A motor on top (the assumed way) is pressed onto the arm: no tension.
	var land := PushCases.evaluate(PushCases.LANDING, ctx, arms, PushCases.remembered())
	var ctx_m := JointStrength.with_motor(ctx, inp["build"])
	var rows := JointStrength.for_case(doc, inp["materials"], JointStrength.find(doc), land, ctx_m)
	var motor0: Dictionary = {}
	for r in rows:
		if str(r["kind"]) == "motor":
			motor0 = r
			break
	var ten := _id(motor0["checks"], "screw_tension")
	var f_arm := float(land["arms"][0]["force_n"])
	out.append(TestResult.new("flat landing, motor on top: the screws carry no tension (the arm's push %.1f N is not theirs)" % f_arm, float(ten["force"]) == 0.0 and float(ctx_m["motor_prop_mass_kg"]) > 0.0 and str(motor0["not_included"]).contains("motor or the prop itself"), str(ten)))
	var full := JointStrength.for_case(doc, inp["materials"], JointStrength.find(doc), PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.remembered()), ctx)
	var shear_n := 0.0
	for r in full:
		if str(r["kind"]) == "motor":
			shear_n = float(_id(r["checks"], "screw_shear")["force"])
	# Full throttle: 0.0993 N.m over 4 screws at r = 9.8 mm (the 3 mm screws at 19 mm pitch/sqrt2... measured off the drawing): T x 1000 / (4 r) = 2.53 N.
	# Battery item 2a (2026-12-30): the 5" reference 4S 1500 is 23.5 mOhm, not 15, so full-throttle torque is 0.0937 N.m, not 0.0993 (x 0.922); shear 2.53 -> 2.39 N.
	out.append(TestResult.new("full throttle: motor torque 0.0937 N.m becomes 2.39 N of shear on each screw", _near(shear_n, 2.390, 0.01), str(shear_n)))
	var map := JointStrength.map_data(res)
	out.append(TestResult.new("map data: position, kind, worst check, times and case for every joint; nothing grey", map.size() == 8 and map.all(func(m): return m.has("position_mm") and m.has("worst_check") and str(m["state"]) == "ok"), ""))
	var own := DesignSession.default_for_class("five_inch")
	_with_bolts(own.frame_document())
	var rws := FrameTestReport.collect(own, cat)
	var arm_row := _row(rws, "joint_arm_bolts")
	var mot_row := _row(rws, "joint_motor_screws")
	out.append(TestResult.new("the report has real rows for motor screws and arm bolts, and the old 'not predicted' ones are gone", not arm_row.is_empty() and not mot_row.is_empty() and mot_row["result"] != FrameTestReport.NOT_PREDICTED and _row(rws, "np_motor_screws").is_empty() and _row(rws, "np_arm_bolts_crush").is_empty(), str(arm_row.get("result", ""))))
	out.append(TestResult.new("the arm bolt row names what is not calculated", str(arm_row.get("why", "")).contains("Not calculated") and str(arm_row.get("why", "")).contains("assumed"), str(arm_row.get("why", ""))))
	var stock := _session_rows()
	out.append(TestResult.new("the stock 5in: the arm bolt row is not predicted and says no arm bolts are drawn; the motor screw row is real", str(_row(stock, "joint_arm_bolts").get("result", "")) == FrameTestReport.NOT_PREDICTED and str(_row(stock, "joint_arm_bolts").get("reason", "")).contains("no arm bolts drawn") and str(_row(stock, "joint_motor_screws").get("result", "")) != FrameTestReport.NOT_PREDICTED, str(_row(stock, "joint_arm_bolts").get("reason", ""))))
	var no_bolts := _session_rows("frame_5in_race")
	out.append(TestResult.new("a catalogue frame: the arm bolt row is not predicted and says no arm bolts are drawn", str(_row(no_bolts, "joint_arm_bolts").get("result", "")) == FrameTestReport.NOT_PREDICTED and str(_row(no_bolts, "joint_arm_bolts").get("reason", "")).contains("no arm bolts drawn"), str(_row(no_bolts, "joint_arm_bolts").get("reason", ""))))
	return out


# Hand-worked landing on the motor screws. 0.6 kg aircraft, four arms each pushed 15 N by the ground: 60 N over 0.6 kg slows the whole aircraft at 100 m/s2.
# Motor and prop together 0.040 kg: 0.040 x 100 = 4 N to slow them, shared by 4 screws = 1.0 N each (not 15/4 = 3.75 N, the arm's push).
# On top: 0 N (it is pressed onto the arm). Under the arm: 1.0 N each. Coaxial pair: the upper motor presses, the lower hangs: 1.0 N each.
static func _landing_screws() -> Array:
	var out: Array = []
	var doc := _plain(15.0, "aluminium_7075")
	var j := _joint(JointStrength.KIND_MOTOR, [_bolt(52, 4), _bolt(58, 4), _bolt(52, -4), _bolt(58, -4)], Vector2(60, 0))
	var found := {"joints": [j]}
	var arms: Array = []
	for _i in 4:
		arms.append({"arm": {"tips": [Vector2(60, 0)]}, "force_n": 15.0})
	var answer := {"case": {"known": true, "id": PushCases.LANDING, "direction": PushCases.UP, "from_tip_mm": 0.0}, "arms": arms}
	var tension := func(ctx: Dictionary) -> float:
		var rows := JointStrength.for_case(doc, _mats(), found, answer, ctx)
		return float(_id(rows[0]["checks"], "screw_tension")["force"]) if not rows.is_empty() else -1.0
	var base := PushCases.context_of(0.6, 4, 40.0, 0.05)
	base["motor_prop_mass_kg"] = 0.040
	var under := base.duplicate()
	under["motor_mount"] = JointStrength.MOUNT_UNDER
	var coax := PushCases.context_of(0.6, 4, 40.0, 0.05, 2)
	coax["motor_prop_mass_kg"] = 0.040
	out.append(TestResult.new("landing, motor on top: 0 N tension on each screw", is_equal_approx(tension.call(base), 0.0), str(tension.call(base))))
	out.append(TestResult.new("landing, motor under the arm: 1.0 N on each screw (0.040 kg x 100 m/s2 / 4), not 3.75", _near(tension.call(under), 1.0, 0.005), str(tension.call(under))))
	out.append(TestResult.new("landing, coaxial pair: the lower motor hangs, 1.0 N on each screw", _near(tension.call(coax), 1.0, 0.005), str(tension.call(coax))))
	var one_arm := {"case": {"known": true, "id": PushCases.ONE_ARM, "direction": PushCases.UP, "from_tip_mm": 0.0}, "arms": [{"arm": {"tips": [Vector2(60, 0)]}, "force_n": 30.0}]}
	var rows1 := JointStrength.for_case(doc, _mats(), found, one_arm, under)
	out.append(TestResult.new("one-arm hit, motor under: 30 N over 0.6 kg is 50 m/s2, 2 N, 0.5 N on each screw", _near(float(_id(rows1[0]["checks"], "screw_tension")["force"]), 0.5, 0.005), ""))
	var no_mass := PushCases.context_of(0.6, 4, 40.0, 0.05)
	var rows0 := JointStrength.for_case(doc, _mats(), found, answer, no_mass)
	out.append(TestResult.new("no motor mass known: no tension is invented, and it is named as not counted", str(rows0[0]["not_included"]).contains("not known"), str(rows0[0]["not_included"])))
	out.append(TestResult.new("a strike on the motor or prop itself is named as not included", str(JointStrength.for_case(doc, _mats(), found, answer, under)[0]["not_included"]).contains("motor or the prop itself"), ""))
	# A thrust case is unchanged: lift in tension, F/n.
	var full := {"case": {"known": true, "id": PushCases.FULL, "direction": PushCases.UP, "from_tip_mm": 0.0}, "arms": [{"arm": {"tips": [Vector2(60, 0)]}, "force_n": 12.0}]}
	var rf := JointStrength.for_case(doc, _mats(), found, full, base)
	out.append(TestResult.new("full throttle: lift 12 N is still 3.0 N on each screw", _near(float(_id(rf[0]["checks"], "screw_tension")["force"]), 3.0, 0.005), ""))
	return out


# The arm is levered about the plate's edge. Bolts at x = 10 and 30, the plate edge (pivot) at x = 40, the tip at 150, centre 20: the bolts lie 30 and 10 mm inboard
# of the edge, the lever from the edge is 150 - 40 = 110 mm; 40 N lift is M = 4400 N.mm, sum a^2 = 900 + 100 = 1000 mm2: bolt 1 pulls 4400 x 30 / 1000 = 132 N, bolt 2 44 N.
static func _pivot_model() -> Array:
	var out: Array = []
	var j := _joint(JointStrength.KIND_ARM, [_bolt(10, 0, 2.0), _bolt(30, 0, 2.0)], Vector2(150, 0))
	j["pivot"] = Vector2(40, 0)
	var l := JointStrength.bolt_loads(j, 40.0, 0.0, 0.0)
	out.append(TestResult.new("pivot at the plate edge (x = 40): 40 N lift pulls 132 N on the bolt 30 mm inboard and 44 N on the one 10 mm inboard", _near(float(l["bolts"][0]["axial_n"]), 132.0, 0.001) and _near(float(l["bolts"][1]["axial_n"]), 44.0, 0.001), str(l["bolts"])))
	# Push point 5 mm past the edge: lever 5, M = 200 N.mm, the bolts would pull 6 and 2 N, less than the 40 N lift: they are scaled up to hold all of it (30 and 10 N).
	var short := JointStrength.bolt_loads(j, 40.0, 0.0, 0.0, 105.0)
	out.append(TestResult.new("a push close to the plate's edge: the bolts still hold the whole 40 N between them (30 and 10 N, in the same ratio as 6 and 2)", _near(float(short["bolts"][0]["axial_n"]), 30.0, 0.001) and _near(float(short["bolts"][1]["axial_n"]), 10.0, 0.001), str(short["bolts"])))
	# Two bolts side by side across the arm, both 20 mm inboard of the edge (centre x = 20): sum a^2 = 800, M = 4400: 4400 x 20 / 800 = 110 N each, no couple along the arm needed.
	var across := _joint(JointStrength.KIND_ARM, [_bolt(20, 6, 2.0), _bolt(20, -6, 2.0)], Vector2(150, 0))
	across["pivot"] = Vector2(40, 0)
	var la := JointStrength.bolt_loads(across, 40.0, 0.0, 0.0)
	out.append(TestResult.new("two bolts side by side 20 mm inboard of the edge carry 110 N each", _near(float(la["bolts"][0]["axial_n"]), 110.0, 0.001) and _near(float(la["bolts"][1]["axial_n"]), 110.0, 0.001), str(la["bolts"])))
	# A bolt AT the plate's edge carries none of the bending and the other all of it.
	var edge := _joint(JointStrength.KIND_ARM, [_bolt(10, 0, 2.0), _bolt(40, 0, 2.0)], Vector2(150, 0))
	edge["pivot"] = Vector2(40, 0)
	var le := JointStrength.bolt_loads(edge, 40.0, 0.0, 0.0)
	out.append(TestResult.new("a bolt standing at the plate's edge is the fulcrum: none on it, 4400/30 = 146.7 N on the other", float(le["bolts"][1]["axial_n"]) == 0.0 and _near(float(le["bolts"][0]["axial_n"]), 146.667, 0.001), str(le["bolts"])))
	var seen := JointStrength.LOAD_MODEL_TEXT
	out.append(TestResult.new("the model says which pivot and why", seen.contains("edge of the plate") and seen.contains("outer bolt") and seen.contains("because"), seen.substr(0, 60)))
	return out


## A synthetic arm (flat root end at x = 0, 12 mm wide, along +x to 100) held by a bottom plate whose edge is at x = 40: the centreline's distance to the arm's own end is
## s and to the plate edge is 40 - s, so a 3.2 mm hole (M3) gets the 1.5-widths rule (4.8 mm) at s from 4.8 to 35.2: the bolts stand there, 30.4 apart, not relaxed.
static func _synthetic_held(plate_edge_x: float) -> AirframeDocument:
	var doc := AirframeDocument.new()
	doc.material_id = "carbon_3k_twill_0_90"
	var arm := PackedVector2Array([Vector2(0, -6), Vector2(100, -6), Vector2(100, 6), Vector2(0, 6)])
	doc.plates.append(AirframeDocument.make_arm_plate(arm, [], 2.0, 0.0, Vector2(0, 0), Vector2(100, 0)))
	var bottom := PackedVector2Array([Vector2(-30, -30), Vector2(plate_edge_x, -30), Vector2(plate_edge_x, 30), Vector2(-30, 30)])
	doc.plates.append(AirframeDocument.make_plate(bottom, [], 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))
	return doc


## The stock 5in frame as the session draws it (arm roots at 45 degrees to the bottom plate's edge).
static func _stock_5in() -> AirframeDocument:
	return AirframeDocument.from_dictionary(DesignSession.default_for_class("five_inch").frame_document().to_dictionary())


static func _bolt_positions() -> Array:
	var out: Array = []
	var roomy := _synthetic_held(40.0)
	var plan := JointStrength.propose_arm_bolts(roomy)
	var ok := plan.size() == 2 and not bool(plan[0]["relaxed"])
	if ok:
		ok = absf((plan[0]["centre_mm"] as Vector2).x - 4.8) <= 0.11 and absf((plan[1]["centre_mm"] as Vector2).x - 35.2) <= 0.11 and absf(float(plan[0]["spacing_mm"]) - 30.4) <= 0.2 and absf(float(plan[0]["edge_mm"]) - 4.8) <= 0.11
	out.append(TestResult.new("roomy overlap (40 mm): bolts at 4.8 and 35.2 mm, 30.4 apart, 4.8 mm (1.5 hole widths) from the edges, rule kept", ok, str(plan)))
	# The same arm held over only 11.4 mm of its length: the rule cannot be kept at a 2-width spacing; the bolts stand where the web is least bad and the proposal says it gave the rule up.
	var tight := _synthetic_held(11.4)
	var tp := JointStrength.propose_arm_bolts(tight)
	# Hand: dist to the end = s, to the plate edge = 11.4 - s; at a spacing of 6.4: s = m and 11.4 - m' ... m + (11.4 - m) - m = 6.4 -> m = 2.5 (ends at 2.5 and 8.9).
	var tight_ok := tp.size() == 2 and bool(tp[0]["relaxed"]) and absf((tp[0]["centre_mm"] as Vector2).x - 2.5) <= 0.11 and absf((tp[1]["centre_mm"] as Vector2).x - 8.9) <= 0.11 and absf(float(tp[0]["edge_mm"]) - 2.5) <= 0.11
	out.append(TestResult.new("short overlap (11.4 mm): bolts at 2.5 and 8.9, 6.4 apart (2 hole widths), edge 2.5 mm, and the proposal is marked as having given the edge rule up", tight_ok, str(tp)))
	# Both inside the arm and inside the plate, the hole itself too (web left beside the hole, edge minus the hole's radius, not negative).
	var all_in := true
	for doc in [roomy, tight, _stock_5in()]:
		for p in JointStrength.propose_arm_bolts(doc):
			var at: Vector2 = p["centre_mm"]
			var partner := JointStrength._partner_of(doc, int(p["plate_index"]), at)
			all_in = all_in and partner >= 0 and JointStrength.edge_gap(doc, [int(p["plate_index"]), partner], at, false) - (float(p["thread_d_mm"]) + AirframeDocument.BOLT_CLEARANCE_MM) * 0.5 >= JointStrength.WEB_MIN_MM - 1.0e-6 and Geometry2D.is_point_in_polygon(at, AirframeDocument.plate_outline(doc.plates[int(p["plate_index"])])) and Geometry2D.is_point_in_polygon(at, AirframeDocument.plate_outline(doc.plates[partner]))
	out.append(TestResult.new("every proposed bolt, on the synthetic arms and the stock 5in, lies inside its arm and its plate with its whole hole and 0.5 mm of web clear of both outlines and of every other hole", all_in, ""))
	# The stock 5in: the arm reaches only 11.36 mm into the bottom plate (45 degrees to its edge), and its own 22 mm lightening hole starts 9.0 mm from the root end
	# (centre 20.0 along, radius 11), so on the centreline the nearest edges are s (the arm's end) and 9.0 - s (that hole). Two M3 (hole 3.2, web 0.5 so edge >= 2.1)
	# cannot stand 6.4 apart (2.1 + 6.4 + 2.1 > 9.0), nor can M2.5 (hole 2.7: 1.85 + 5.4 + 1.85 > 9.0); M2 (hole 2.2, edge >= 1.6, spacing 4.4) can: the largest equal
	# edge distance is (9.0 - 4.4) / 2 = 2.3 mm, so the bolts stand 2.3 and 6.7 mm from the root end, 4.4 apart, 2.3 mm (1.05 hole widths) from the nearest edge.
	var five := _stock_5in()
	var fp := JointStrength.propose_arm_bolts(five)
	var five_ok := fp.size() == 8
	for k in range(0, fp.size(), 2):
		var root: Vector2 = ArmClamp.hold(five, five.plates[int(fp[k]["plate_index"])])["root"]
		five_ok = five_ok and absf((fp[k]["centre_mm"] as Vector2).distance_to(root) - 2.3) <= 0.12 and absf((fp[k + 1]["centre_mm"] as Vector2).distance_to(root) - 6.7) <= 0.12 \
			and absf(float(fp[k]["spacing_mm"]) - 4.4) <= 0.15 and absf(float(fp[k]["edge_mm"]) - 2.3) <= 0.12 and bool(fp[k]["relaxed"]) and float(fp[k]["thread_d_mm"]) == 2.0 and float(fp[k]["smaller_than"]) == 3.0
	out.append(TestResult.new("stock 5in: each arm's two bolts are M2 (M3 does not fit), 2.3 and 6.7 mm from its root end, 4.4 apart, 2.3 mm from the nearest edge, rule given up", five_ok, str(fp.slice(0, 2))))
	# The row says it in words: the overlap is short, so the pair is close together and close to the edge.
	var done := _stock_5in()
	JointStrength.add_arm_bolts(done)
	var armj := {}
	for j in JointStrength.find(done)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			armj = j
			break
	var geo := JointStrength.geometry_of(done, armj)
	out.append(TestResult.new("the 5in's arm-bolt row states the spacing and the short overlap in plain words (11.4 mm held)", bool(geo["short_overlap"]) and str(geo["text"]).contains("apart") and str(geo["text"]).contains("reaches only 11.4 mm into the plate"), str(geo["text"])))
	var roomy_done := _synthetic_held(40.0)
	JointStrength.add_arm_bolts(roomy_done)
	var rj := {}
	for j in JointStrength.find(roomy_done)["joints"]:
		if str(j["kind"]) == JointStrength.KIND_ARM:
			rj = j
	var rg := JointStrength.geometry_of(roomy_done, rj)
	out.append(TestResult.new("a roomy overlap says nothing about a short one: 30.4 apart, edge 4.8 mm = 1.5 hole widths", not bool(rg["short_overlap"]) and absf(float(rg["spacing_mm"]) - 30.4) <= 0.2 and absf(float(rg["edge_over_d"]) - 1.5) <= 0.04 and not str(rg["text"]).contains("reaches only"), str(rg["text"])))
	return out


## The two screw-size findings of the 5-6 re-test: the 3.5" parts list says M3 while its drawn holes are 2.11 mm (M2), and the 7" motor holes are
## 3.83 mm, looser than an M3 coarse clearance (3.6). Each is said in words, and the loose hole's real width goes into the plate sums.
static func _holes_vs_list() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	var small := _class_doc("sub250_35", cat)
	var found := JointStrength.find(small)
	var mm: Dictionary = found.get("stated_mismatch", {})
	var text := str(mm.get("text", ""))
	out.append(TestResult.new("the 3.5\" frame: the parts list's M3 and the drawn 2.11 mm holes (M2) disagree, said in plain words",
		text.begins_with("the parts list says M3 but the drawn holes fit M2"), text))
	var read_m2 := false
	for j in found["joints"]:
		for b in j["bolts"]:
			read_m2 = read_m2 or (absf(float(b["thread_d_mm"]) - 2.0) < 1.0e-6 and absf(float(b["hole_d_mm"]) - 2.11) < 0.02)
	out.append(TestResult.new("the hole checks use the drawing: the 2.11 mm holes are read as M2, not as the listed M3", read_m2, ""))
	out.append(TestResult.new("a frame whose list and holes agree (the 5\") says nothing of the kind", not JointStrength.find(_class_doc("five_inch", cat)).has("stated_mismatch"), ""))
	var big := _class_doc("seven_lr", cat)
	var loose := ""
	var bolt := {}
	for j in JointStrength.find(big)["joints"]:
		for b in j["bolts"]:
			if JointStrength.looser_than_coarse(float(b["thread_d_mm"]), float(b["hole_d_mm"])):
				loose = JointStrength.looseness_note(float(b["thread_d_mm"]), float(b["hole_d_mm"]))
				bolt = b
	out.append(TestResult.new("the 7\" motor holes (3.83 mm) are named 'looser than an M3 clearance hole (coarse 3.6 mm, ISO 273)'",
		loose == "3.83 mm: looser than an M3 clearance hole (coarse 3.6 mm, ISO 273)", loose))
	out.append(TestResult.new("clearance classes: M3 3.2 / 3.4 / 3.6 is within; 3.6 itself is not 'looser'; 3.61 is",
		not JointStrength.looser_than_coarse(3.0, 3.6) and JointStrength.looser_than_coarse(3.0, 3.61) and JointStrength.looseness_note(3.0, 3.4) == "", ""))
	if not bolt.is_empty():
		var d_used := JointStrength.plate_sum_d(bolt)
		var normal := JointStrength.plate_sum_d({"thread_d_mm": 3.0, "hole_d_mm": 3.2})
		out.append(TestResult.new("the plate sums use the real 3.83 mm hole where it is looser than coarse, and the screw for a normal clearance hole", absf(d_used - 3.83) < 0.02 and normal == 3.0, "%s / %s" % [d_used, normal]))
		var mats := ArmStrength.shared_materials()
		var doc := big
		var f := Vector2(20.0, 0.0)
		var real := JointStrength.plate_checks(doc, mats, int(bolt["plates"][0]), bolt, f)
		var as_screw := JointStrength.plate_checks(doc, mats, int(bolt["plates"][0]), bolt.merged({"hole_d_mm": 3.2}, true), f)
		var differs := JSON.stringify(real) != JSON.stringify(as_screw)
		out.append(TestResult.new("a loose hole changes the crushing/tear-out numbers (a 3.2 mm hole at the same place gives different ones)", differs, ""))
	return out


static func _class_doc(class_id: String, _cat: PartsCatalog) -> AirframeDocument:
	var s := DesignSession.default_for_class(class_id)
	return s.frame_document()
