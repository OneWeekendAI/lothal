class_name TestHeavyTubeDefault
extends RefCounted
## F5: the built-in heavy-lift classes start on tube arms (round carbon 30 x 1.5 mm, 86 g hinge), all ESTIMATED, and nothing saved
## before that changes. fixtures/heavy_lift_before_tube.json was written by main at 28726d8, before the tube frames existed.

## RE-PINNED at battery item 2a (2026-12-30): flight_min in the fixture only (x4 25.90 -> 26.05, x8 17.54 -> 17.82, custom
## 36.16 -> 36.42 min): the 12S pack is 2.7 mOhm, not 7.5, so it loses less to sag.
## RE-PINNED at F10 (2026-12-10): flight_min of all three (x4 22.95 -> 25.90, x8 16.88 -> 17.54, custom 28.32 -> 36.16 min): body drag from projected areas and
## unloaded props. The saved project's figures otherwise stand (a saved harness is the user's, mass unchanged). A NEW build of the custom class gets
## its own pin, `fresh_figures`: it is fitted a fresh harness from the current, and the sustained draw (42.38 A, a quarter 10.6 A) now sits under 20 AWG's
## 11 A, so the motor lead is fitted 20 AWG (15.5 g each) where the saved project keeps its 18 AWG (22.6 g each): auw_g 15745.49 -> 15717.01 g (4 x 7.1 g),
## inertia follows. Only the four motor leads differ; frame, motors, pack, ESC, FC and main lead are the same.
## RE-PINNED 2026-12-20: every list of warnings gains carbon_contact (bare electronics on carbon, added 2026-12-18 in fb8d39c). No figure moved.
const FIXTURE := "res://tests/fixtures/heavy_lift_before_tube.json"
const PARTS := "user://test_heavy_tube_parts.json"


static func _ok(title: String, passed: bool, detail: String = "") -> TestResult:
	return TestResult.new("heavy tube default: " + title, passed, detail)


static func _frame(id: String) -> Dictionary:
	return PartsCatalog.load_default().get_part(String(DroneClass.parts_for(id)["frame"]))


static func _session(id: String) -> DesignSession:
	return DesignSession.default_for_class(id)


static func _new_build(id: String) -> Array:
	var model: Dictionary = _frame(id).get("arm_model", {})
	var segs := ArmSection.segments_of(model)
	var sec: Dictionary = segs[0]["section"] if not segs.is_empty() else {}
	var joints := ArmJoint.joints_of(model)
	var b := _session(id).build(PartsCatalog.load_default())
	return [
		_ok("%s: a new build has one 30 x 1.5 mm round tube to the motor" % id, segs.size() == 1 and sec == {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5}
			and is_equal_approx(ArmSection.length_mm(model), b.arm_m * 1000.0), str(model)),
		_ok("%s: and an 86 g fold hinge on each arm" % id, joints.size() == 1 and String(joints[0]["kind"]) == "fold_hinge" and float(joints[0]["mass_g"]) == 86.0, str(joints)),
	]


static func _estimated(id: String) -> Array:
	var b := _session(id).build(PartsCatalog.load_default())
	var text := str(PartFacts.tube_panel_rows(b.frame, b)) + str(PartFacts.arm_rows(b.frame)) + str(PartFacts.tube_rows(b.frame, b))
	var api := Ops.run("get_arm_model", OpCtx.for_file("", "user://heavy_tube", PARTS, null, false), {"class_id": id})
	var api_text := JSON.stringify(api)
	return [
		_ok("%s: every arm row says estimated, never published or yours" % id, text.contains("(estimated)") and not text.contains("published") and not text.contains("yours"), text),
		_ok("%s: the agent's read says the same" % id, not api.has("error") and api.has("segments") and String(api["joints"][0]["mass_g"]["tier"]) == "estimated"
			and String(api["material"]["tier"]) == "estimated" and not api_text.contains("\"yours\""), api_text.left(400)),
	]


## The frame's budgeted mass already has its arms in it, so tube arms move none of the total; the hinge weight leaves the lump.
static func _mass(id: String) -> Array:
	var catalog := PartsCatalog.load_default()
	var s := _session(id)
	var b := s.build(catalog)
	var tube_g := b.all_up_weight_g()
	var frame_parts := 0.0
	var hinges := 0.0
	for pm in b.mass_parts():
		if String(pm.label).begins_with("Arm joint"):
			hinges += pm.mass_kg * 1000.0
			frame_parts += pm.mass_kg * 1000.0
		elif String(pm.label) == "Frame":
			frame_parts += pm.mass_kg * 1000.0
	s.set_part("frame", String(DroneClass.by_id(id).get("plate_frame", "")))
	var plate := s.build(catalog)
	var plate_g := plate.all_up_weight_g() if plate != null else 0.0
	return [
		_ok("%s: four hinges weigh 344 g at their stations, inside the frame's mass" % id, is_equal_approx(hinges, 344.0) and absf(frame_parts - float(b.frame["mass_g"])) < 0.01,
			"hinges %.1f, frame and hinges %.1f of %.1f" % [hinges, frame_parts, float(b.frame["mass_g"])]),
		_ok("%s: the arms are not counted twice (same weight as the plate build)" % id, absf(tube_g - plate_g) < 0.01, "%.2f vs %.2f" % [tube_g, plate_g]),
	]


## A coaxial arm's mode carries both motors. Hand: k = fixity x 3 E I / L^3, m = tip + 33/140 arm + hinge share. The tube bends from the hub
## edge (132 mm plates): L = 0.6 - 0.132 = 0.468 m, so the free arm is 468 mm of tube and the 175 mm hinge stands 43 mm along it (was L = 0.6, hinge at 175).
static func _mode(id: String, motors: float) -> Array:
	var b := _session(id).build(PartsCatalog.load_default())
	var i_m4 := PI / 64.0 * (pow(0.030, 4) - pow(0.027, 4))
	var k := 1.0 * 3.0 * 117.2e9 * i_m4 / pow(0.468, 3)
	var tip := motors * (float(b.motor["mass_g"]) + float(b.propeller["mass_g"])) / 1000.0
	var arm := PI / 4.0 * (0.030 * 0.030 - 0.027 * 0.027) * 0.468 * 1520.0
	var u := 0.043 / 0.468
	var phi := (3.0 * u * u - u * u * u) / 2.0
	var hand := sqrt(k / (tip + 33.0 / 140.0 * arm + 0.086 * phi * phi)) / TAU
	var v := VibrationModel.for_build(b)
	var ids := b.warnings().map(func(w): return String(w.id))
	return [_ok("%s: the first mode is in model range and is the hand-worked one" % id, v.in_model_range and absf(v.resonance_hz / hand - 1.0) < 0.01, "%.2f Hz, hand %.2f" % [v.resonance_hz, hand]),
		_ok("%s: no 'outside model range' note, a strength note instead, no overstress" % id, not "frame_resonance_range" in ids and "tube_arm_strength" in ids and not "tube_arm_overstress" in ids, str(ids))]


static func _seated(id: String) -> Array:
	var b := _session(id).build(PartsCatalog.load_default())
	var out: Array = []
	var root := (load(DroneClass.model_path(id)) as PackedScene).instantiate() as Node3D
	var drew := ClassModel.wanted(b.frame, String(b.frame["part_id"])) and ClassModel.adapt(root, b.frame)
	var gen := root.find_child(ClassModel.GEN_NAME, true, false)
	out.append(_ok("%s: the workbench draws the tube frame" % id, drew, ""))
	out.append(TestArmSeat._check("%s, workbench, motors on the tubes" % id, gen if gen != null else root, ClassModel.motor_nodes(root).values(), root, 4))
	root.free()
	var m := SimDroneModel.new()
	m.rebuild(b, id, PartsCatalog.load_default())
	gen = m.find_child(ClassModel.GEN_NAME, true, false)
	out.append(TestArmSeat._check("%s, sim, motors on the tubes" % id, gen if gen != null else m, ClassModel.motor_nodes(m).values(), m, 4))
	m.free()
	return out


static func _y(mi: MeshInstance3D) -> Vector2:
	var b := mi.transform * mi.get_aabb()
	return Vector2(b.position.y, b.end.y)


## Off the built meshes: every arm lies between the plates, the stack stands on the top one, the pack above it on four posts.
static func _hub_case(od: float, joint_mm: float, hub := true) -> TestResult:
	var frame := _frame("heavy_lift_x4").duplicate(true)
	var m: Dictionary = frame["arm_model"]
	m["segments"][0]["section"] = ArmSection.round_section(od, 1.5)
	m["joints"][0]["station_mm"] = joint_mm
	if joint_mm == 0.0:
		m["joints"][0]["kind"] = ArmJoint.KIND_CLAMP
	if not hub:
		m.erase("hub")
	var root := (load(DroneClass.model_path("heavy_lift_x4")) as PackedScene).instantiate() as Node3D
	var ok := ClassModel.adapt(root, frame)
	var gen := root.find_child(ClassModel.GEN_NAME, true, false) as Node3D
	var top := _y(gen.get_node("frame_hub_top"))
	var bottom := _y(gen.get_node("frame_hub_bottom"))
	var why := ""
	for c in gen.get_children():
		var inner := String(c.name).begins_with("frame_arm_") or joint_mm == 0.0 and String(c.name).begins_with("frame_joint_")
		if inner and (_y(c).y > top.x + 1.0e-5 or _y(c).x < bottom.y - 1.0e-5):
			why += " %s %s" % [c.name, _y(c)]
	if hub and _y(gen.get_node("frame_hub_standoffs")).y < top.x - 1.0e-5:
		why += " standoffs short"
	var stack := root.find_child("stack", true, false) as MeshInstance3D
	var pack := root.find_child("battery", true, false) as MeshInstance3D
	if absf(_y(stack).x - top.y) > 1.0e-4:
		why += " stack at %.4f, hub top %.4f" % [_y(stack).x, top.y]
	var look := DroneLook.capture(root)
	var made := DroneLook.draw_extras(look, {}, {}, PartsCatalog.load_default())
	var cells := pack.transform * DroneLook.cells_box(pack.mesh)
	if cells.position.y < _y(stack).x + 0.03:
		why += " pack sunk into the stack"
	var feet := 0
	for post in (made[0] as Node3D).get_children() if not made.is_empty() else []:
		var box: AABB = (made[0] as Node3D).transform * (post as Node3D).transform * (post as MeshInstance3D).get_aabb()
		var at := box.get_center()
		if absf(box.position.y - top.y) < 1.0e-4 and Vector2(at.x, at.z).length() < (gen.get_node("frame_hub_top") as MeshInstance3D).get_aabb().size.x * 0.5:
			feet += 1
	if feet != 4:
		why += " %d of 4 pack posts on the hub" % feet
	root.free()
	return _ok("%.0f mm tubes, joint at %.0f mm%s: arms inside the hub, stack and pack on it" % [od, joint_mm, "" if hub else ", plain plates"], ok and why == "", "top %s bottom %s:%s" % [top, bottom, why])


static func _hub() -> Array:
	return [_hub_case(16.0, 175.0), _hub_case(30.0, 175.0), _hub_case(40.0, 175.0), _hub_case(80.0, 400.0), _hub_case(30.0, 0.0), _hub_case(30.0, 175.0, false)]


static func _figures(b: Build) -> Dictionary:
	var ids: Array = []
	for w in b.warnings():
		ids.append(String(w.id))
	ids.sort()
	var i: Basis = b.mass_properties.inertia
	return {"auw_g": b.all_up_weight_g(), "flight_min": b.flight_time_min(), "ixx": i.x.x, "iyy": i.y.y, "izz": i.z.z,
		"mode_hz": VibrationModel.for_build(b).resonance_hz, "warnings": ids}


static func _differs(b: Build, want: Dictionary) -> String:
	if b == null:
		return "does not build"
	var now := _figures(b)
	for k in want:
		if want[k] is Array:
			if str(want[k]) != str(now[k]):
				return "%s: %s, saved as %s" % [k, now[k], want[k]]
		elif absf(float(now[k]) - float(want[k])) > 1.0e-6 * absf(float(want[k])):
			return "%s: %s, saved as %s" % [k, now[k], want[k]]
	return ""


static func _fixture(key: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))[key]


static func _saved(id: String) -> Array:
	var fx := _fixture(id)
	var catalog := PartsCatalog.load_default()
	var s := DesignSession.from_project(Project.from_dict(fx["project"]))
	var b := s.build(catalog)
	var out: Array = []
	var why := _differs(b, fx["figures"])
	out.append(_ok("%s: a project saved before opens on plate arms with every figure unchanged" % id, why == "" and not b.frame.has("arm_model"), why))
	var d := DesignFile.from_dict(fx["design"], catalog)
	why = _differs((d["session"] as DesignSession).build(catalog), fx["figures"]) if d["ok"] else String(d["reason"])
	out.append(_ok("%s: so does a design file" % id, why == "", why))
	out.append(_ok("%s: and it still reads as its class, unedited, with no missing-drawing note" % id,
		not s.frame_has_no_drawing() and not DsIdentity.is_edited(s, catalog), ""))
	var m := SimDroneModel.new()
	m.rebuild(b, SimDroneModel.class_for(b), catalog)
	out.append(_ok("%s: and is still drawn by its class model in the sim" % id, m.uses_glb and m.class_id == id, m.class_id))
	m.free()
	var again := Project.from_dict(s._project.to_dict())
	out.append(_ok("%s: saving it again keeps the plate frame" % id, String(again.parts["frame"]) == "heavy_lift_frame_%s_1200" % id.right(2), String(again.parts["frame"])))
	return out


static func _saved_custom() -> Array:
	var fx := _fixture("custom")
	var f := FileAccess.open(PARTS, FileAccess.WRITE)
	f.store_string(String(fx["parts_file"]))
	f.close()
	var was := DroneClass.custom_file()
	DroneClass.use_file(PARTS)
	var b := DesignSession.from_project(Project.from_dict(fx["project"])).build(PartsCatalog.load_with_custom(PARTS))
	var why := _differs(b, fx["figures"])
	var fresh := DroneClass.starting_project(String(fx["class_id"]), "t")
	var why_new := _differs(DesignSession.from_project(fresh).build(PartsCatalog.load_with_custom(PARTS)), fx.get("fresh_figures", fx["figures"]))
	DroneClass.use_file(was)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PARTS))
	return [_ok("a saved custom class on a heavy base opens unchanged", why == "", why),
		_ok("and a new build of that custom class is unchanged too", why_new == "", why_new)]


## In the Design Space: to the plate frame and back by undo, the model redrawn each way.
static func _back_to_plate(id: String) -> Array:
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(_session(id), catalog)
	ds.size = Vector2(1280, 800)
	var tube_drawn := ds.model.find_child(ClassModel.GEN_NAME, true, false) != null
	var v := ds.session.swap_frame(catalog, String(DroneClass.by_id(id).get("plate_frame", "")))
	ds._after_change()
	var b := ds.session.build(catalog)
	var plate_drawn := ds.model.find_child(ClassModel.GEN_NAME, true, false) == null
	ds.session.undo()
	ds._after_change()
	var redrawn := ds.model.find_child(ClassModel.GEN_NAME, true, false) != null
	ds.free()
	return [_ok("%s: the plate frame fits and gives plate arms" % id, v["ok"] and b != null and not TubeBeam.applies(b.frame) and b.frame["part_id"] == DroneClass.by_id(id).get("plate_frame"), str(v)),
		_ok("%s: the workbench redraws: tubes, the class model, tubes again on undo" % id, tube_drawn and plate_drawn and redrawn, "%s %s %s" % [tube_drawn, plate_drawn, redrawn])]


static func new_build_x4() -> Array: return _new_build("heavy_lift_x4")
static func new_build_x8() -> Array: return _new_build("heavy_lift_x8")
static func estimated_x4() -> Array: return _estimated("heavy_lift_x4")
static func estimated_x8() -> Array: return _estimated("heavy_lift_x8")
static func mass_x4() -> Array: return _mass("heavy_lift_x4")
static func mass_x8() -> Array: return _mass("heavy_lift_x8")
static func mode_x4() -> Array: return _mode("heavy_lift_x4", 1.0)
static func mode_x8() -> Array: return _mode("heavy_lift_x8", 2.0)
static func seated_x4() -> Array: return _seated("heavy_lift_x4")
static func seated_x8() -> Array: return _seated("heavy_lift_x8")
static func saved_x4() -> Array: return _saved("heavy_lift_x4")
static func saved_x8() -> Array: return _saved("heavy_lift_x8")
static func back_x4() -> Array: return _back_to_plate("heavy_lift_x4")
static func back_x8() -> Array: return _back_to_plate("heavy_lift_x8")


static func run() -> Array:
	var out: Array = []
	for part in [new_build_x4(), new_build_x8(), estimated_x4(), estimated_x8(), mass_x4(), mass_x8(), mode_x4(), mode_x8(),
			seated_x4(), seated_x8(), _hub(), saved_x4(), saved_x8(), _saved_custom(), back_x4(), back_x8()]:
		out.append_array(part)
	return out
