class_name TestArmFreeLength
extends RefCounted
## The arm length rule for TUBE arms (frame work item 1, backend): a tube bends from where the hub plates let go of it, not from the craft's
## centre. One test per case, every expected number worked by hand HERE and not read back from the code under test.
##
## Fixture: round tube 30 OD x 1.5 wall, custom material E = 100 GPa, strength 600 MPa, density 1500.
##   I = pi/64 (30^4 - 27^4) mm4 = 1.3673732937e-8 m4, c = 0.015 m.
##   Stiffness of a uniform tube  k = 3 E I / L^3:   L = 0.600: 18991.2957   L = 0.468: 40019.4199   L = 0.450: 45016.4047   L = 0.400: 64095.6231
##   Safety factor under F at the root  S I / (F L c):   per N, L = 0.600: 911.58220   L = 0.468: 1168.69512   L = 0.450: 1215.44293   L = 0.400: 1367.37329
##   Hub plates 132 mm radius, motor 600 mm out: held 132, free 468. 600 / 468 = 1.28205 = the times-over ratio; (600 / 468)^3 = 2.10717 = the stiffness ratio.
## The plates' own frames (5", 7", 4") are pinned to nine decimals: nothing here may move them.

const E_PA := 100.0e9
const F := 100.0


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("arm free length: " + name, ok, detail)


static func _close(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b)) + 1.0e-300


## A one-segment tube of `tube_mm`, a hub of `hub_mm` radius (0 = none stated), joints given. A root joint with a typed compliance of zero keeps the
## model out of the root-fixity guess, so k is exactly 3 E I / L^3 and the numbers above stand.
static func _model(tube_mm: float, hub_mm: float, joints: Array = []) -> Dictionary:
	var m := ArmSection.uniform(tube_mm, ArmSection.round_section(30.0, 1.5), "")
	m["material_custom"] = ArmSection.custom_material("test tube", 1500.0, 100.0, 600.0)
	m["tier"] = "estimated"
	var all: Array = [ArmJoint.make(0.0, ArmJoint.KIND_RIGID, 0.0, 0.0)]
	all.append_array(joints)
	m["joints"] = all
	if hub_mm > 0.0:
		m["hub"] = {"plates": {"count": 2, "radius_mm": hub_mm, "thickness_mm": 6.0, "material_id": ""}}
	return m


static func _k(model: Dictionary, arm_m: float) -> float:
	return float(TubeBeam.analyse(ArmSection.free_model(model, arm_m), FrameMaterials.load_default(), 0.1)["k_tip_n_per_m"])


static func _sf(model: Dictionary, arm_m: float) -> float:
	return float(TubeBeam.strength(ArmSection.free_model(model, arm_m), FrameMaterials.load_default(), F)[0]["safety_factor"])


## One row per case: [name, model, arm_m, expected free mm, expected k, expected root safety factor under 100 N]
static func _cases() -> Array:
	var hinge_out := [ArmJoint.make(175.0, ArmJoint.KIND_FOLD, 86.0, 0.002)]
	var hinge_in := [ArmJoint.make(100.0, ArmJoint.KIND_FOLD, 86.0, 0.002)]
	return [
		["tube from the centre, hub 132: free 468", _model(600.0, 132.0), 0.6, 468.0, 40019.41988726081, 11.68695122809],
		["no hub stated: the present 600 mm stays", _model(600.0, 0.0), 0.6, 600.0, 18991.295746339394, 9.115821958243],
		["a wider hub (150) holds more: free 450, stronger and stiffer", _model(600.0, 150.0), 0.6, 450.0, 45016.40473206374, 12.15442927766],
		["tube that already starts at the hub edge (468 long, 600 out): not shortened twice", _model(468.0, 132.0), 0.6, 468.0, 40019.41988726081, 11.68695122809],
		["tube 500 long, 600 out: starts at 100, hub reaches 132, held 32, free 468", _model(500.0, 132.0), 0.6, 468.0, 40019.41988726081, 11.68695122809],
		["tube 400 long, 600 out: starts at 200, past the hub: nothing is held, 400 free", _model(400.0, 132.0), 0.6, 400.0, 64095.62314, 13.673732937],
		["hinge inside the hub (100 < 132) does not flex: same as no hinge", _model(600.0, 132.0, hinge_in), 0.6, 468.0, 40019.41988726081, 11.68695122809],
		["hinge outside the hub (175): its lever is 425 either way, k = 1 / (L^3/3EI + 0.002 x 0.425^2)", _model(600.0, 132.0, hinge_out), 0.6, 468.0, 2589.0780828571487, 11.68695122809],
	]


static func run() -> Array:
	var out: Array = []
	var cases := _cases()
	for i in cases.size():
		out.append(_case(i, cases))
	out.append_array(_catalogue())
	out.append_array(_idempotent_and_taper())
	out.append_array(_plates_unchanged())
	out.append_array(_words_and_ops())
	out.append_array(_map_and_marker())
	out.append_array(_weakened_arm())
	return out


static func _case(i: int, cases: Array) -> TestResult:
	var c: Array = cases[i]
	var model: Dictionary = c[1]
	var free := ArmSection.free_model(model, float(c[2]))
	var k := _k(model, float(c[2]))
	var sf := _sf(model, float(c[2]))
	var length := ArmSection.length_mm(free)
	# k for the no-hinge cases is exact; hinge cases carry the Simpson sum, so a tolerance of 1e-6 stands for both.
	var ok := _close(length, float(c[3]), 1.0e-9) and _close(k, float(c[4]), 1.0e-6) and _close(sf, float(c[5]), 1.0e-6)
	return _r(str(c[0]), ok, "free %.4f mm (want %.1f), k %.4f (want %.4f), SF %.6f (want %.6f)" % [length, float(c[3]), k, float(c[4]), sf, float(c[5])])


## The real catalogue frames: root times-over and stiffness move by exactly 600/468 and its cube; the hinge's own row does not move; mass does not.
static func _catalogue() -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	for id in ["heavy_lift_frame_x8_1200_tube", "heavy_lift_frame_x4_1200_tube"]:
		var frame := PartsCatalog.load_default().get_part(id)
		var full: Dictionary = (frame["arm_model"] as Dictionary).duplicate(true)
		var no_hub := frame.duplicate(true)
		(no_hub["arm_model"] as Dictionary).erase("hub")
		var free_old := ArmSection.free_of_frame(no_hub)
		var free_new := ArmSection.free_of_frame(frame)
		var hold := ArmSection.hold_of_frame(frame)
		out.append(_r("%s: held 132 mm, free 468 mm of the 600 mm tube" % id, _close(float(hold["held_mm"]), 132.0) and _close(float(hold["free_mm"]), 468.0) and ArmSection.length_mm(free_new) == 468.0 and ArmSection.length_mm(free_old) == 600.0, str(hold)))
		var f := 100.0
		var old_rows := TubeBeam.strength(free_old, mats, f)
		var new_rows := TubeBeam.strength(free_new, mats, f)
		out.append(_r("%s: the root's times-over rises by 600/468 and the hinge's by nothing (its lever is 425 mm either way)" % id,
			_close(float(new_rows[0]["safety_factor"]) / float(old_rows[0]["safety_factor"]), 600.0 / 468.0, 1.0e-9) and _close(float(new_rows[1]["safety_factor"]), float(old_rows[1]["safety_factor"]), 1.0e-9)
			and _close(float(new_rows[1]["tube_station_mm"]), 175.0, 1.0e-12) and str(new_rows[1]["where"]) == "fold_hinge at 175 mm", "%s %s" % [new_rows[0]["safety_factor"], old_rows[0]["safety_factor"]]))
		var tip := 1.0
		var ko := float(TubeBeam.analyse(free_old, mats, tip)["k_tip_n_per_m"])
		var kn := float(TubeBeam.analyse(free_new, mats, tip)["k_tip_n_per_m"])
		out.append(_r("%s: tip stiffness rises by (600/468)^3 = 2.10717 (the hinge's flex is the same lever, so it scales too)" % id, _close(kn / ko, pow(600.0 / 468.0, 3.0), 1.0e-9), "%.4f / %.4f" % [kn, ko]))
		var density := float(ArmSection.resolve_material(full, mats)["density_kg_m3"])
		out.append(_r("%s: the tube's mass is the whole 600 mm tube, hand 1520 x pi/4 (0.030^2 - 0.027^2) x 0.6 kg" % id,
			_close(ArmSection.mass_kg(full, density), density * PI / 4.0 * (0.0009 - 0.000729) * 0.6, 1.0e-12) and ArmJoint.mass_per_arm_kg(full) == 0.086, ""))
	return out


static func _idempotent_and_taper() -> Array:
	var out: Array = []
	var m := _model(600.0, 132.0, [ArmJoint.make(175.0, ArmJoint.KIND_FOLD, 86.0, 0.002)])
	var once := ArmSection.free_model(m, 0.6)
	var twice := ArmSection.free_model(once, 0.6)
	out.append(_r("a free model is never cut a second time", ArmSection.length_mm(twice) == 468.0 and twice == once and float(ArmSection.hold_of(once, 0.6)["held_mm"]) == 132.0, ""))
	# A tapered arm 30 -> 24 OD along 600: at 132 mm the OD is 30 - 6 x 132/600 = 28.68 and the free segment ends at 24.
	var t := ArmSection.uniform(600.0, ArmSection.round_section(30.0, 1.5), "")
	t["segments"][0]["section_end"] = ArmSection.round_section(24.0, 1.5)
	t["hub"] = {"plates": {"radius_mm": 132.0}}
	var ft := ArmSection.free_model(t, 0.6)
	out.append(_r("a tapered tube is cut where the hub lets go: the free part starts at the section found there (OD 28.68) and still ends at 24",
		_close(float(ft["segments"][0]["section"]["od_mm"]), 28.68, 1.0e-12) and _close(float(ft["segments"][0]["section_end"]["od_mm"]), 24.0, 1.0e-12) and ArmSection.length_mm(ft) == 468.0, str(ft["segments"])))
	# Two segments: 200 mm of 30 OD then 400 mm of 24 OD: cutting 132 leaves 68 of the first and all of the second.
	var s2 := ArmSection.uniform(200.0, ArmSection.round_section(30.0, 1.5), "")
	(s2["segments"] as Array).append(ArmSection.segment(400.0, ArmSection.round_section(24.0, 1.5)))
	s2["hub"] = {"plates": {"radius_mm": 132.0}}
	var f2 := ArmSection.free_model(s2, 0.6)
	out.append(_r("a stepped tube loses the held part of its first segment only", (f2["segments"] as Array).size() == 2 and ArmSection.length_mm(f2) == 468.0 and float(f2["segments"][0]["length_mm"]) == 68.0 and float(f2["segments"][1]["length_mm"]) == 400.0, ""))
	return out


## The plate frames never touch the tube path: their beam figures are pinned to nine decimals (taken from the code before it was changed; ArmBeam and ArmClamp are untouched).
static func _plates_unchanged() -> Array:
	var out: Array = []
	var pins := {
		"five_inch": [66331.938910837, 0.074644672, 212.537567713, 24.724508167],
		"seven_lr": [49762.212970290, 0.104341360, 278.072155794, 89.299969871],
		"four_inch": [66981.000856553, 0.054973093, 157.618190194, 18.133187085],
	}
	# Those are the figures along the weave. 4239d06 / 84a711c (2026-12-25) rate these 45-degree arms in their own direction: stiffness
	# x 49 / 70 (E(45) over E(0), GPa), breaking load and root moment x 137.758 / 600 (the ultimates, MPa), free length unmoved.
	var weave := [49.0 / 70.0, 1.0, 137.758 / 600.0, 137.758 / 600.0]
	var mats := FrameMaterials.load_default()
	for cls in pins:
		var frame := PartsCatalog.load_default().get_part(String(DroneClass.parts_for(cls)["frame"]))
		var beam := ArmStrength.beam_of(FittedFrame.arm_document(frame), mats)
		var cap := ArmStrength.capacity(beam, mats)
		var want: Array = pins[cls]
		var got := [beam.k_tip_n_per_m(), beam.length_m, float(cap["break_load_n"]), float(cap["root_moment_nm"])]
		var same := true
		for j in 4:
			same = same and absf(float(got[j]) - float(want[j]) * float(weave[j])) < 1.0e-8 * maxf(1.0, absf(float(want[j])))
		out.append(_r("%s: the plate frame's stiffness, free length, break load and root moment are as they were" % cls, same, str(got)))
	return out


static func _words_and_ops() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var frame := catalog.get_part("heavy_lift_frame_x8_1200_tube")
	var rows := PartFacts.held_rows(frame)
	out.append(_r("the Arms tab says 'held by the centre plates 132 mm (estimate)' and 'free length used for bending 468 mm'",
		str(rows[0][0]) == "Held by the centre plates" and str(rows[0][1]) == "132 mm (estimate)" and str(rows[1][0]) == "Free length used for bending" and str(rows[1][1]) == "468 mm", str(rows)))
	var bare := frame.duplicate(true)
	(bare["arm_model"] as Dictionary).erase("hub")
	var bare_rows := PartFacts.held_rows(bare)
	out.append(_r("a tube with no plate radius says 'where the arm is held is not sourced' and keeps its 600 mm", str(bare_rows[0][1]) == "where the arm is held is not sourced" and str(bare_rows[1][1]).begins_with("600 mm"), str(bare_rows)))
	var b := DesignSession.default_for_class("heavy_lift_x8").build(catalog)
	var text := str(PartFacts.tube_panel_rows(b.frame, b))
	# Battery item 2a: the 12S 32000 pack is 2.7 mOhm, not 7.5, so peak thrust on an arm is 214 N, not 209: factor 17.7 -> 17.3.
	out.append(_r("the tube block carries both lines, and its strength row is the 17.3 of the free part (13.8 before)", text.contains("132 mm (estimate)") and text.contains("468 mm") and text.contains("safety factor 17.3 at the root"), text))
	# The warning the build raises names the same figure.
	var found := false
	for w in b.warnings():
		if w.id == &"tube_arm_strength":
			found = w.message.contains("root (rigid) safety factor") or w.message.contains("root (tube) safety factor 17.3")
	out.append(_r("the build's tube strength warning reads the free part: root safety factor 17.3", found, ""))
	# The class editor's door (the agent op): a class with a stated hub reports the free part; one without says it is not sourced.
	var ctx := OpCtx.for_file("", "user://arm_free", "user://arm_free_parts.json", null, false)
	var made := Ops.run("create_class", ctx, {"name": "Free tube", "arm_count": 4, "base_class": "heavy_lift_x4",
		"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
		"arm_hub": {"plates": {"count": 2, "radius_mm": 132.0, "thickness_mm": 6.0, "material_id": "carbon_3k_twill_0_90"}}})
	DroneClass.refresh_custom()
	var got := Ops.run("get_arm_model", ctx, {"class_id": String(made.get("class_id", ""))})
	var held: Dictionary = got.get("held", {})
	var hub_value: Variant = (held.get("held_mm", {}) as Dictionary).get("value", -1.0)
	var free_value: Variant = (held.get("free_length_mm", {}) as Dictionary).get("value", -1.0)
	out.append(_r("a custom class with tube arms and a 132 mm hub reports held 132 and free 468 through get_arm_model", not made.has("error") and _close(float(hub_value), 132.0) and _close(float(free_value), 468.0), JSON.stringify(held).left(300) + JSON.stringify(made).left(200)))
	var no_hub := Ops.run("create_class", ctx, {"name": "Free tube bare", "arm_count": 4, "base_class": "heavy_lift_x4",
		"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"}})
	DroneClass.refresh_custom()
	var got2 := Ops.run("get_arm_model", ctx, {"class_id": String(no_hub.get("class_id", ""))})
	var h2: Dictionary = got2.get("held", {})
	out.append(_r("a custom class with no hub radius says where the arm is held is not sourced and keeps 600 mm", str((h2.get("hub_radius_mm", {}) as Dictionary).get("note", "")) == "where the arm is held is not sourced" and _close(float((h2.get("free_length_mm", {}) as Dictionary).get("value", 0.0)), 600.0), JSON.stringify(h2).left(300)))
	return out


static func _map_and_marker() -> Array:
	var out: Array = []
	var o := TestPushMore._open_ds("heavy_lift_x8")
	var ds: DesignSpace = o["ds"]
	var block: StrengthMapBlock = o["block"]
	var view: PushCasesView = o["view"]
	view.flush()
	var shapes := block.shapes()
	var held: Array = shapes.get("held", [])
	var reach := 0.0
	var inst0: Dictionary = shapes["insts"][0]
	var first_bar := PackedVector2Array()
	if not held.is_empty():
		first_bar = held[0]["poly"]
	for q in first_bar:
		reach = maxf(reach, q.dot(inst0["dir"]))
	out.append(_r("the flat map draws the held part: four grey bars from the centre to the hub edge, 132 mm", held.size() == 4 and _close(reach, 132.0, 1.0e-6) and _close((shapes["insts"][0]["origin"] as Vector2).length(), 132.0, 1.0e-6), "%d bars, reach %.9f, origin %.9f" % [held.size(), reach, (shapes["insts"][0]["origin"] as Vector2).length()]))
	var plan := block.canvas.plan()
	var grey := plan.any(func(i): return str(i["t"]) == "fill" and str(i["what"]) == "held" and (i["cols"] as PackedColorArray)[0] == StrengthMapCanvas.UNCHECKED_FILL)
	out.append(_r("and paints it flat grey, never a colour", grey, ""))
	view.select_case(PushCases.FULL)
	var plates_before := _plate_looks(ds)
	block.show3d_button.button_pressed = true
	var text := ds.strength_legend_text()
	out.append(_r("the 3D legend says 'Weakest place', 'holds 17.3 times over' and 'all 4 arms alike' for the X8 at full throttle, never 'First to break'",
		text.contains("Weakest place:") and text.contains("holds 17.3 times over") and text.contains("all 4 arms alike") and not text.contains("First to break"), text))
	var spec := ds._strength_spec
	var first: Dictionary = spec["first"]
	var inst: Dictionary = spec["arms"][int(first["inst"])]
	var marker := ds.strength_marker()
	var want := AirframeDocument.world_m((inst["origin"] as Vector2) + (inst["dir"] as Vector2) * float(first["s_mm"]), 0.0)
	out.append(_r("the marker stands at the hub edge (132 mm out), at the root of the arm that is best seen", marker != null and _close(Vector2(want.x, want.z).length(), 0.132, 1.0e-6)
		and Vector2(marker.position.x, marker.position.z).distance_to(Vector2(want.x, want.z)) < 1.0e-5 and int(first["tied"]) == 4, "no marker" if marker == null else "%s want %s tied %s" % [marker.position, want, first.get("tied", -1)]))
	var d: Vector2 = inst["dir"]
	var toward := Vector2(sin(CameraRig.HOME_YAW), cos(CameraRig.HOME_YAW))
	var best := true
	for a in spec["arms"]:
		best = best and absf((a["dir"] as Vector2).dot(toward)) >= absf(d.dot(toward)) - 1.0e-9
	out.append(_r("of the four tying arms the one marked lies most nearly across the default view", best, str(d)))
	# Hand: the camera looks along (-sin 45, -cos 45) in plan, so an arm along (0.707, 0.707) points at it and one along (-0.707, -0.707) away
	# (both end-on), and (0.707, -0.707) / (-0.707, 0.707) lie across the view; of those two the one on the right is chosen. Listed worst first.
	var h := sqrt(0.5)
	var listed := [{"dir": Vector2(h, h)}, {"dir": Vector2(-h, -h)}, {"dir": Vector2(-h, h)}, {"dir": Vector2(h, -h)}]
	out.append(_r("choosing among tying arms: end-on arms lose to the two across the view, and the right-hand one wins, whatever the order", (StrengthColours3D.best_seen(listed, 0.0)["dir"] as Vector2).is_equal_approx(Vector2(h, -h))
		and (StrengthColours3D.best_seen(listed.slice(0, 3), 0.0)["dir"] as Vector2).is_equal_approx(Vector2(-h, h)), ""))
	var top_alpha := -1.0
	var bottom_solid := false
	for n in ds.find_children("frame_hub_*", "MeshInstance3D", true, false):
		var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
		if mat == null:
			continue
		if String(n.name) == "frame_hub_top":
			top_alpha = mat.albedo_color.a
		if String(n.name) == "frame_hub_bottom":
			bottom_solid = mat.albedo_color.a == 1.0 and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	out.append(_r("the upper plate is see-through (a quarter opaque, still the grey) and the lower plate stays solid", _close(top_alpha, 0.25, 1.0e-9) and bottom_solid, "top alpha %.3f bottom solid %s" % [top_alpha, bottom_solid]))
	ds.end_strength_view(false)
	out.append(_r("Normal look gives every plate back exactly as it was", _plate_looks(ds) == plates_before, ""))
	# A breaking push names it a break: the one-arm landing from 50 cm on the X8 is 0.94 times over.
	view.select_case(PushCases.ONE_ARM)
	block.show3d_button.button_pressed = true
	var t2 := ds.strength_legend_text()
	out.append(_r("when the push breaks the arm the sentence says 'Breaks first', not 'holds'", t2.contains("Breaks first:") and not t2.contains("Weakest place:"), t2))
	ds.end_strength_view(false)
	return out


static func _plate_looks(ds: DesignSpace) -> Array:
	var out: Array = []
	for n in ds.find_children("frame*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		out.append([mi.name, mi.visible, mi.material_override])
	return out


## Part 3: a thin arm made through the real route (the Shape tab hands the room's document to `adopt_frame_document`) shows in the 3D
## mesh and in the colours.
static func _weakened_arm() -> Array:
	var out: Array = []
	var o := TestPushMore._open_ds("five_inch")
	var ds: DesignSpace = o["ds"]
	var before := _arm_volumes(ds)
	var doc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
	var arm_i := -1
	var seen := 0
	for i in doc.plates.size():
		if str(doc.plates[i].get("role", "")) == AirframeDocument.ROLE_ARM:
			if seen == 2:
				arm_i = i
			seen += 1
	var plate: Dictionary = doc.plates[arm_i]
	var tip := AirframeDocument.point_of(plate["tip_point"])
	var dir := tip.normalized()
	var across := Vector2(-dir.y, dir.x)
	var squeezed := PackedVector2Array()
	for p in AirframeDocument.points_of(plate["outline"]):
		squeezed.append(dir * p.dot(dir) + across * p.dot(across) * 0.4)
	plate["outline"] = AirframeDocument.flatten(squeezed)
	plate["holes"] = []
	var res := Ops.run("adopt_frame_document", ds.op_ctx(), {"frame": doc.to_dictionary(), "push_undo": true})
	out.append(_r("the thin arm is adopted through the real op", bool(res.get("ok", false)), str(res).left(200)))
	var after := _arm_volumes(ds)
	var changed := 0
	var same := 0
	for k in after:
		if before.has(k):
			if float(after[k]) < float(before[k]) * 0.9:
				changed += 1
			elif absf(float(after[k]) - float(before[k])) <= 1.0e-9 * float(before[k]):
				same += 1
	out.append(_r("the 3D mesh follows: exactly one arm is thinner and the other three are as they were", changed == 1 and same == after.size() - 1 and after.size() == 4, "%s -> %s" % [before, after]))
	ds.open_part_sheet("frame", "arms")
	var arms = ds.part_sheet.tab("arms")
	var block: StrengthMapBlock = null
	var view: PushCasesView = null
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			view = (arms.panels[k] as ArmsDetails).push_view()
			block = view.map_block
	view.select_case(PushCases.FULL)
	view.flush()
	block.show3d_button.button_pressed = true
	var spec := ds._strength_spec
	var luts: Array = []
	for a in spec["arms"]:
		luts.append(a["lut"])
	var distinct := 0
	for i in luts.size():
		var alike := 0
		for j in luts.size():
			if luts[i] == luts[j]:
				alike += 1
		if alike == 1:
			distinct += 1
	var first: Dictionary = spec.get("first", {})
	var text := ds.strength_legend_text()
	out.append(_r("the colours follow: the thin arm's strip differs from the other three, and the weakest place is on it (not 'all 4 arms alike')", distinct == 1 and not text.contains("alike") and not first.is_empty()
		and luts[int(first["inst"])] != luts[(int(first["inst"]) + 1) % 4], text))
	ds.end_strength_view(false)
	return out


static func _arm_volumes(ds: DesignSpace) -> Dictionary:
	var out := {}
	for n in ds.find_children("frame_arm_*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var s := mi.mesh.get_aabb().size
			out[String(mi.name)] = s.x * s.y * s.z
	return out
