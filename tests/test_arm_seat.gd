class_name TestArmSeat
extends RefCounted
## F6: on every arm the motor stands ON the arm and the arm reaches it, for plate / round / rect sections x 4 / 6 / 8 arms, in
## each place an aircraft is drawn: the Design Space (ClassModel), the sim (AirframeModel) and the class preview (ClassPreview).
##
## MEASURED OFF THE BUILT MESHES, never off ArmSection or FrameModel's seat functions: a vertical ray at the motor's axis is cast
## into the arm's own triangles (that hit is both "the arm reaches" and the height of its top), and the motor's base is its
## lowest drawn vertex. Between them lies one motor pad, 3 mm.

const PAD_MM := 3.0
const TOL_MM := 0.6
## The ray is cast this far inboard of the motor's axis: a tube's end cap is exactly on it.
const INBOARD_M := 0.001


static func _frame(kind: String, n: int, extra: Dictionary = {}) -> Dictionary:
	var args := {"name": "Seat", "arm_count": n, "arm_mm": 800.0, "base_class": "heavy_lift_x4"}
	if kind == "round":
		args["arm_section"] = ArmSection.uniform(800.0, ArmSection.round_section(40.0, 2.0))
	elif kind == "rect":
		args["arm_section"] = ArmSection.uniform(800.0, ArmSection.rect_section(30.0, 50.0, 2.0))
	args.merge(extra, true)
	if args.has("arm_section"):
		args["arm_section"]["material_custom"] = ArmSection.custom_material("t", 1500.0, 100.0, 800.0)
	return CustomClasses.frame_record(CustomClasses.spec_from(args), "custom_seat_frame")


static func _xf(node: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while node != null and node != top:
		if node is Node3D:
			xf = (node as Node3D).transform * xf
		node = node.get_parent()
	return xf


## Vector2(lowest, highest) drawn y of a node and everything under it, propellers and guards excluded.
static func _y_range(node: Node, top: Node) -> Vector2:
	var out := Vector2(INF, -INF)
	if node is PropellerMesh:
		return out
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var xf := _xf(node, top)
		for v in (node as MeshInstance3D).mesh.get_faces():
			var y := (xf * v).y
			out = Vector2(minf(out.x, y), maxf(out.y, y))
	for c in node.get_children():
		var r := _y_range(c, top)
		out = Vector2(minf(out.x, r.x), maxf(out.y, r.y))
	return out


## Vector2(bottom, top) of the arm / plate triangles on the vertical line at (x, z); INF, -INF when nothing reaches there.
static func _arm_at(frame_model: Node, top: Node, at: Vector3) -> Vector2:
	var inboard := at - Vector3(at.x, 0, at.z).normalized() * INBOARD_M
	var out := Vector2(INF, -INF)
	for c in frame_model.get_children():
		var nm := String(c.name).to_lower()
		if not (c is MeshInstance3D) or not (nm.contains("arm_") or nm.contains("plate")):
			continue
		var f := (c as MeshInstance3D).mesh.get_faces()
		var xf := _xf(c, top)
		for i in range(0, f.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(inboard.x, 10.0, inboard.z), Vector3.DOWN, xf * f[i], xf * f[i + 1], xf * f[i + 2])
			if hit != null:
				out = Vector2(minf(out.x, hit.y), maxf(out.y, hit.y))
	return out


## One path's verdict. `motors`: one node per arm.
static func _check(label: String, frame_model: Node, motors: Array, top: Node, n: int) -> TestResult:
	var bad: Array[String] = []
	if motors.size() != n:
		bad.append("%d motors for %d arms" % [motors.size(), n])
	for m in motors:
		var at := _xf(m, top).origin
		# Measured about the frame's own centre (ClassPreview moves everything to stand it on the floor).
		var arm := _arm_at(frame_model, top, at)
		if arm.y == -INF:
			bad.append("%s: the arm does not reach it" % m.name)
			continue
		var gap_mm := (_y_range(m, top).x - arm.y) * 1000.0
		if gap_mm < PAD_MM - TOL_MM or gap_mm > PAD_MM + TOL_MM:
			bad.append("%s: base %.2f mm over the arm top, not one %.0f mm pad" % [m.name, gap_mm, PAD_MM])
	return TestResult.new("arm seat: " + label, bad.is_empty(), "; ".join(PackedStringArray(bad)))


static func _build_of(frame: Dictionary) -> Build:
	var build := ReferenceBuild.build()
	build.frame = frame
	build._recompute()
	return build


static func _case(kind: String, n: int) -> Array:
	var frame := _frame(kind, n)
	var out: Array = []
	var title := "%s arms x %d, " % [kind, n]
	var root := (load(DroneClass.model_path("heavy_lift_x4")) as PackedScene).instantiate() as Node3D
	ClassModel.adapt(root, frame)
	var gen := root.find_child(ClassModel.GEN_NAME, true, false)
	out.append(_check(title + "Design Space", gen if gen != null else root, ClassModel.motor_nodes(root).values(), root, n))
	root.free()
	var air := AirframeModel.new()
	air.rebuild(_build_of(frame))
	out.append(_check(title + "sim", air.frame_model, air.motor_meshes.values(), air, n))
	air.free()
	var prev := ClassPreview.node_for_frame(frame, 30.0)
	var stubs: Array = []
	for c in prev.get_children():
		if c is MeshInstance3D and c.mesh is CylinderMesh and is_equal_approx(c.mesh.height, 0.02):
			stubs.append(c)
	out.append(_check(title + "class preview", prev.get_node("Frame"), stubs, prev, n))
	prev.free()
	return out


static func _plate_4() -> Array: return _case("plate", 4)
static func _plate_6() -> Array: return _case("plate", 6)
static func _plate_8() -> Array: return _case("plate", 8)
static func _round_4() -> Array: return _case("round", 4)
static func _round_6() -> Array: return _case("round", 6)
static func _round_8() -> Array: return _case("round", 8)
static func _rect_4() -> Array: return _case("rect", 4)
static func _rect_6() -> Array: return _case("rect", 6)
static func _rect_8() -> Array: return _case("rect", 8)


## A tube shorter than the arm still ends at its motor, and one that then misses the hub is warned on (never changed).
static func _short_tube() -> Array:
	var frame := _frame("round", 6, {"arm_section": ArmSection.uniform(500.0, ArmSection.round_section(40.0, 2.0))})
	var build := _build_of(frame)
	var air := AirframeModel.new()
	air.rebuild(build)
	var out: Array = [_check("500 mm tube on an 800 mm arm reaches the motor", air.frame_model, air.motor_meshes.values(), air, 6)]
	air.free()
	out.append(TestResult.new("arm seat: that tube misses the hub and is warned on", build.warnings().any(func(w): return w.id == &"tube_arm_short"), ""))
	var whole := _build_of(_frame("round", 6))
	out.append(TestResult.new("arm seat: a full-length tube is not warned on", not whole.warnings().any(func(w): return w.id == &"tube_arm_short"), ""))
	return out


static func _tapered_rect() -> Array:
	var model := {"segments": [ArmSection.segment(800.0, ArmSection.rect_section(40.0, 60.0, 2.0), ArmSection.rect_section(20.0, 20.0, 2.0))]}
	var air := AirframeModel.new()
	air.rebuild(_build_of(_frame("rect", 6, {"arm_section": model})))
	var out: Array = [_check("a tapered rect arm seats the motor at its TIP depth", air.frame_model, air.motor_meshes.values(), air, 6)]
	air.free()
	return out


## The lower motor of a coaxial arm hangs from the arm's underside: its highest point touches the arm's bottom.
static func _coax(where: String) -> TestResult:
	var frame := _frame("round", 6, {"coaxial": true})
	var top: Node3D
	var fm: Node
	var lowers: Array
	if where == "Design Space":
		top = (load(DroneClass.model_path("heavy_lift_x4")) as PackedScene).instantiate() as Node3D
		ClassModel.adapt(top, frame)
		fm = top.find_child(ClassModel.GEN_NAME, true, false)
		lowers = top.find_children("motor_*_lo", "MeshInstance3D", true, false)
	else:
		var air := AirframeModel.new()
		air.rebuild(_build_of(frame))
		top = air
		fm = air.frame_model
		lowers = air.find_children("MotorLower_*", "", true, false)
	var bad: Array[String] = []
	for m in lowers:
		var gap := (_arm_at(fm, top, _xf(m, top).origin).x - _y_range(m, top).y) * 1000.0
		if absf(gap) > TOL_MM:
			bad.append("%s %.2f mm" % [m.name, gap])
	if lowers.size() != 6:
		bad.append("%d lower motors" % lowers.size())
	top.free()
	return TestResult.new("arm seat: coaxial lower motors hang from the arm, " + where, bad.is_empty(), "; ".join(PackedStringArray(bad)))


static func run() -> Array:
	var r: Array = []
	for rows in [_plate_4(), _plate_6(), _plate_8(), _round_4(), _round_6(), _round_8(), _rect_4(), _rect_6(), _rect_8(),
			_short_tube(), _tapered_rect(), [_coax("Design Space"), _coax("sim")]]:
		r.append_array(rows)
	return r
