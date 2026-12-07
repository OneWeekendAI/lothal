class_name TestGroundContact
extends RefCounted
## F11: what meets the ground is the lowest thing DRAWN. Every check flies Main's own physics step and measures the drawn
## meshes' own vertices (all of them, not GroundContact's reduced points) against the ground. Positive gap: clear of it.
## Fail-without-fix: delete `core.ground_contact = ...` in main.gd.

const DIR := "user://test_ground_contact"
const DT := 1.0 / 120.0
## A foot may dent the ground by this much, m: reduced points against every vertex, plus one substep of fall.
const SINK_M := 0.002
const FLOAT_M := 0.003


static func run(tree: SceneTree) -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved := DroneClass.custom_file()
	var path := DIR + "/parts.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var x6 := String(Ops.run("create_class", OpCtx.for_file("", DIR, path, null, false), TestSimParts.X6)["class_id"])
	var out: Array = []
	for id in [x6, "heavy_lift_x4", "five_inch"]:
		for check in [_level, _tilted, _slope, _payload, _low_hover, _slope_key, _takeoff, _takeoff_slope, _spawn, _hard_landing]:
			out.append(await check.call(tree, id))
	for id in DroneClass.ids():
		if id != x6 and id != "heavy_lift_x4" and id != "five_inch" and DroneClass.CLASSES.any(func(c): return c["id"] == id):
			out.append(await _level(tree, id))
	out.append(await _crash_still_crashes(tree))
	out.append(await _one_g(tree))
	out.append(await _standing_is_cheap(tree))
	out.append(await _hold_lets_go(tree))
	out.append(await _far_flight_unchanged(tree))
	out.append(await _broad_phase(tree))
	out.append(_drawn_height())
	DroneClass.use_file(saved)
	return out


static func _boot(tree: SceneTree, id: String, payload := false, terrain: Terrain = null) -> Node:
	var s := DesignSession.default_for_class(id)
	if payload:
		s.set_payload({"kind": "payload_custom", "mass_g": 200.0 if id == "five_inch" else 4000.0})
	var sim: Node = load("res://src/scenes/main.tscn").instantiate()
	sim.initial_build = s.build(PartsCatalog.load_with_custom(DroneClass.custom_file()))
	sim.initial_drone_class = id
	sim.pack_charge = PackCharge.new()
	tree.root.add_child(sim)
	await tree.process_frame
	sim.set_physics_process(false)
	sim.obstacles = [] as Array[Obstacle]
	sim.course.gates.assign([GateCourse.make_gate(Vector3(0.0, 3.0, -50.0), 0.0, 1.5)])
	sim.core.wind = null
	sim.terrain = terrain if terrain != null else Terrain.flat(400.0, 400.0)
	sim.set_meta("verts", _vertices(sim.airframe))
	return sim


## Every drawn vertex in the body frame.
static func _vertices(model: SimDroneModel) -> PackedVector3Array:
	var out := PackedVector3Array()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree() and mi.name != "BlurDisc" and mi.name != "TipDisc":
			out.append_array((model.global_transform.affine_inverse() * mi.global_transform) * mi.mesh.get_faces())
	return out


## The lowest drawn vertex above the ground (a plane: every case here is flat or a slope), m.
static func _gap(sim: Node) -> float:
	var rb: RigidBodyState = sim.core.rigid_body
	var at := rb.position_m
	var h: float = sim.terrain.height_at(at.x, at.z)
	var g := Vector3(h - sim.terrain.height_at(at.x + 1.0, at.z), 1.0, h - sim.terrain.height_at(at.x, at.z + 1.0))
	var d := Basis(rb.orientation).transposed() * g
	var low := INF
	for v: Vector3 in sim.get_meta("verts"):
		low = minf(low, d.dot(v))
	return at.y - h + low


## Stood over the ground with `gap` of daylight under its lowest vertex, at rest, leaned `lean_deg`.
static func _place(sim: Node, gap: float, lean_deg := 0.0) -> void:
	sim._reset_to(Vector3(0.0, 50.0, 0.0), Vector3.FORWARD)
	var rb: RigidBodyState = sim.core.rigid_body
	rb.orientation = Quaternion(Vector3(1.0, 0.0, 1.0).normalized(), deg_to_rad(lean_deg))
	rb.position_m.y -= _gap(sim) - gap
	sim.set_meta("drop", rb.position_m)


## Holds the stick at `throttle` (the keyboard's centre IS the hover throttle).
static func _fly(sim: Node, seconds: float, throttle: float) -> void:
	sim._hover_throttle = throttle
	for i in int(seconds / DT):
		sim._physics_process(DT)


static func _up(sim: Node) -> float:
	return (sim.core.rigid_body.orientation * Vector3.UP).y


static func _damaged(sim: Node) -> bool:
	for d in sim.core.prop_damage:
		if d > 0.0:
			return true
	return false


## Settles, then 5 s: on its lowest point, level with the ground, and not one tenth of a millimetre of movement.
static func _rests(sim: Node, label: String, min_up := 0.99) -> TestResult:
	_fly(sim, 3.0, 0.0)
	var rb: RigidBodyState = sim.core.rigid_body
	var p0 := rb.position_m
	var q0 := rb.orientation
	var moved := 0.0
	for i in int(5.0 / DT):
		sim._physics_process(DT)
		moved = maxf(moved, rb.position_m.distance_to(p0) + 2.0 * (rb.orientation - q0).length())
	var gap := _gap(sim)
	var strayed := rb.position_m.distance_to(sim.get_meta("drop"))
	var ok: bool = gap > -SINK_M and gap < FLOAT_M and moved < 1.0e-4 and _up(sim) > min_up and strayed < 1.5 \
		and not sim.core.crashed and not _damaged(sim)
	var r := TestResult.new("ground contact: " + label, ok, "gap %.2f mm, moved %.4f mm, up %.3f, strayed %.2f m, damaged %s" % [
		gap * 1000.0, moved * 1000.0, _up(sim), strayed, _damaged(sim)])
	sim.free()
	return r


static func _level(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id)
	_place(sim, 0.1)
	return _rests(sim, "%s lands level and rests 5 s on its lowest drawn part" % id)


static func _tilted(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id)
	_place(sim, 0.02, 15.0)
	sim._hover_throttle = 0.0
	var low := INF
	for i in 48:
		sim._physics_process(DT)
		if i % 4 == 0:
			low = minf(low, _gap(sim))
	var r := _rests(sim, "%s touching down leaned 15 degrees settles upright, nothing under the ground on the way" % id)
	if low < -0.01:
		r.passed = false
	r.detail += ", lowest on the way %.2f mm" % (low * 1000.0)
	return r


static func _hill() -> Terrain:
	return Terrain.shaped(Terrain.SLOPE, 400.0, 400.0, {"rise_m": 400.0 * tan(deg_to_rad(8.0)), "direction_deg": 30.0})


static func _slope(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id, false, _hill())
	_place(sim, 0.02)
	return _rests(sim, "%s lands on an 8 degree slope and stays put" % id, 0.97)


static func _payload(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id, true)
	_place(sim, 0.05)
	return _rests(sim, "%s with a belly payload rests on whichever is lower" % id)


## The report itself: hovering low and letting it settle.
static func _low_hover(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id)
	_place(sim, 0.15)
	var hover: float = sim.build.hover_throttle_for(sim.core.powertrain.battery)
	var low := INF
	for i in 20:
		_fly(sim, 0.2, hover * 0.95)
		low = minf(low, _gap(sim))
	var r := TestResult.new("ground contact: %s sinking out of a low hover stops at the ground" % id,
		low > -SINK_M and low < 0.05 and _up(sim) > 0.95 and not sim.core.crashed, "lowest %.2f mm, up %.3f" % [low * 1000.0, _up(sim)])
	sim.free()
	return r


## A keyboard pilot cannot cut the throttle: S held is 87% of hover, and angle mode is trying to stand level on a slope.
static func _slope_key(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id, false, _hill())
	_place(sim, 0.05)
	var hover: float = sim.build.hover_throttle_for(sim.core.powertrain.battery)
	_fly(sim, 5.0, sim.keyboard_throttle(hover, -1.0))
	var gap := _gap(sim)
	var r := TestResult.new("ground contact: %s let down on a slope with S held stands on it, upright and unhurt" % id,
		gap > -SINK_M and gap < 0.05 and _up(sim) > 0.95 and not _damaged(sim), "gap %.2f mm, up %.3f" % [gap * 1000.0, _up(sim)])
	sim.free()
	return r


static func _takeoff(tree: SceneTree, id: String) -> TestResult:
	return _leaves(await _boot(tree, id), "%s takes off again after landing" % id)


static func _takeoff_slope(tree: SceneTree, id: String) -> TestResult:
	return _leaves(await _boot(tree, id, false, _hill()), "%s takes off from a slope" % id)


static func _leaves(sim: Node, label: String) -> TestResult:
	_place(sim, 0.03)
	var hover: float = sim.build.hover_throttle_for(sim.core.powertrain.battery)
	_fly(sim, 3.0, 0.0)
	var landed := _gap(sim)
	_fly(sim, 0.5, hover * 0.45)
	var idle := _gap(sim)
	_fly(sim, 2.0, minf(1.0, hover * 1.25))
	var up := _gap(sim)
	var r := TestResult.new("ground contact: " + label,
		absf(landed) < FLOAT_M and absf(idle - landed) < 1.0e-3 and up > 0.5 and up < 60.0 and _up(sim) > 0.9 and not _damaged(sim),
		"on the ground %.2f mm, at 45%% of hover %.2f mm, then %.2f m up, level %.3f" % [landed * 1000.0, idle * 1000.0, up, _up(sim)])
	sim.free()
	return r


## Placed at the course's own minimum clearance: a legged aircraft must be raised clear.
static func _spawn(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id)
	sim._reset_to(Vector3(0.0, 0.02 if id != "five_inch" else 0.005, 0.0), Vector3.FORWARD)
	var gap := _gap(sim)
	var y: float = sim.core.rigid_body.position_m.y
	_fly(sim, 0.5, 0.0)
	var r := TestResult.new("ground contact: %s spawned low starts clear of the ground and is not a crash" % id,
		gap > -2.0e-4 and gap < FLOAT_M and absf(sim.core.rigid_body.position_m.y - y) < 0.005, "gap %.2f mm, then moved %.2f mm" % [
			gap * 1000.0, (sim.core.rigid_body.position_m.y - y) * 1000.0])
	sim.free()
	return r


## 4 m/s: over the bounce threshold, under the crash one. Damage as a body hit's share, once, and no launch.
static func _hard_landing(tree: SceneTree, id: String) -> TestResult:
	var sim: Node = await _boot(tree, id)
	_place(sim, 0.05)
	sim.core.prime_motors(0.0)
	sim.core.rigid_body.velocity_mps = Vector3(0.0, -4.0, 0.0)
	sim._hover_throttle = 0.0
	var top := -INF
	for i in 120:
		sim._physics_process(DT)
		if i > 12:
			top = maxf(top, sim.core.rigid_body.velocity_mps.y)
	var band := CollisionConstants.CRASH_SPEED_MPS - CollisionConstants.BOUNCE_SPEED_MPS
	var want := 2.1 / band * CollisionConstants.MAX_DAMAGE_PER_HIT * CollisionConstants.BODY_HIT_DAMAGE_SHARE
	var got: float = sim.core.prop_damage[0]
	var r := TestResult.new("ground contact: %s coming down at 4 m/s is damaged once and not thrown up" % id,
		got > want * 0.7 and got < want * 1.4 and top < 1.0 and not sim.core.crashed and absf(_gap(sim)) < FLOAT_M,
		"damage %.4f (one body hit %.4f), fastest up %.2f m/s, gap %.2f mm" % [got, want, top, _gap(sim) * 1000.0])
	sim.free()
	return r


static func _crash_still_crashes(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	_place(sim, 0.05)
	sim.core.rigid_body.velocity_mps = Vector3(0.0, -9.0, 0.0)
	sim.core.collision_world = CollisionWorld.new(sim.terrain)
	for i in 20:
		sim.core.step({}, 0.001)
	var r := TestResult.new("ground contact: a legged aircraft hitting at 9 m/s is a crash, at its legs",
		sim.core.crashed and _gap(sim) > -0.01, "crashed %s, gap %.2f mm" % [sim.core.crashed, _gap(sim) * 1000.0])
	sim.free()
	return r


## The ground pushes back: the accelerometer (which the flight controller levels itself by) reads 1 g, not free fall.
static func _one_g(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	_place(sim, 0.05)
	_fly(sim, 3.0, 0.0)
	var g: float = sim.core.observables.g_force
	var r := TestResult.new("ground contact: standing on its gear reads 1 g", absf(g - 1.0) < 0.01, "%.3f g" % g)
	sim.free()
	return r


## Standing still, the hold answers each substep: nothing is integrated and no contact point is queried.
## Fail-without-fix: make GroundContact.holds return false.
static func _standing_is_cheap(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	_place(sim, 0.05)
	_fly(sim, 3.0, 0.0)
	var world: CollisionWorld = sim.core.collision_world
	var before := world.point_queries
	var t0 := Time.get_ticks_usec()
	_fly(sim, 1.0, 0.0)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 120.0
	var asked := world.point_queries - before
	var r := TestResult.new("ground contact: standing still runs no contact queries",
		world == sim.core.collision_world and before > 0 and asked == 0 and sim.core.ground_contact.held,
		"%d queries in 1 s (%d landing), %.3f ms a tick" % [asked, before, ms])
	sim.free()
	return r


## The hold is of one place: an aircraft lifted off its feet, or knocked, is free again.
## Fail-without-fix: drop the _held_pos or the velocity comparison in GroundContact.holds.
static func _hold_lets_go(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	_place(sim, 0.05)
	_fly(sim, 3.0, 0.0)
	var rb: RigidBodyState = sim.core.rigid_body
	var stood: bool = sim.core.ground_contact.held
	rb.velocity_mps = Vector3(0.0, 1.0, 0.0)
	_fly(sim, 0.05, 0.0)
	var knocked := _gap(sim)
	_fly(sim, 3.0, 0.0)
	stood = stood and sim.core.ground_contact.held
	rb.position_m.y += 0.3
	_fly(sim, 0.1, 0.0)
	var fell := 0.3 - _gap(sim)
	var r := TestResult.new("ground contact: lifted or knocked while standing, it is let go",
		stood and knocked > 0.02 and fell > 0.02, "stood %s, knocked up %.1f mm, fell %.1f mm" % [stood, knocked * 1000.0, fell * 1000.0])
	sim.free()
	return r


static func _far_flight_unchanged(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	var ends: Array = []
	for with_model in [true, false]:
		var core: DroneCore = sim.build.build_drone_core(sim.FREE_FLIGHT_PHYSICS)
		core.collision_world = CollisionWorld.new(sim.terrain)
		core.ground_contact = sim.core.ground_contact if with_model else null
		core.gyro.reset()
		core.rigid_body.position_m = Vector3(0.0, 20.0, 0.0)
		for i in 1000:
			core.step({"M1": 0.6, "M2": 0.58, "M3": 0.61, "M4": 0.6}, 0.001)
		ends.append([core.rigid_body.position_m, core.rigid_body.orientation, core.rigid_body.velocity_mps])
	var r := TestResult.new("ground contact: flight clear of the ground is bit-identical with and without it",
		sim.core.ground_contact != null and ends[0] == ends[1], str(ends))
	sim.free()
	return r


static func _broad_phase(tree: SceneTree) -> TestResult:
	var sim: Node = await _boot(tree, "heavy_lift_x4")
	var gc: GroundContact = sim.core.ground_contact
	var r := TestResult.new("ground contact: few enough points to test at 1 kHz",
		gc != null and gc.points.size() >= 8 and gc.points.size() <= 144, "%d points" % (gc.points.size() if gc != null else 0))
	sim.free()
	return r


## The ground the feet stand on is the facet drawn, at the middle of every triangle of a curved bank (where they differ most).
static func _drawn_height() -> TestResult:
	var t := Terrain.shaped(Terrain.BANKED, 40.0, 40.0, {"bank_height_m": 4.0, "bank_width_m": 12.0})
	var world := CollisionWorld.new(t)
	var tris := TerrainMesh._floor_triangles(t)
	var worst := 0.0
	var differs := 0.0
	for i in range(0, tris.size(), 3):
		var c := (tris[i] + tris[i + 1] + tris[i + 2]) / 3.0
		worst = maxf(worst, absf(world.ground_at(c.x, c.z) - c.y))
		differs = maxf(differs, absf(t.height_at(c.x, c.z) - c.y))
	return TestResult.new("ground contact: the ground underfoot is the ground drawn, on a curved bank",
		worst < 1.0e-4 and differs > 0.01, "off by %.3f mm (height_at would be %.1f mm)" % [worst * 1000.0, differs * 1000.0])
