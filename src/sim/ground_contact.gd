class_name GroundContact
extends RefCounted
## F11: how the aircraft meets the GROUND, from the model that is actually drawn.
##
## The contact spheres in DroneCore (a 3 cm body ball, the hubs and the prop tips) know nothing about landing gear or a
## belly payload, so a heavy lifter settled until its body ball touched and its 0.48 m legs were under the grass. Here the
## contact points ARE drawn vertices: the extreme points of every visible mesh under SimDroneModel, in the body frame (its
## origin is the centre of mass). There is no list of gear to keep in step: fit a payload or change class and the points follow.
##
## The response keeps CollisionConstants' thresholds. Two things differ from the one-point-at-a-time spheres, both because
## several feet touch at once: the impulses are solved together (a foot must not kick the others), and an aircraft whose
## weight and thrust the touching points can carry IS HELD, exactly still. That hold is a static-equilibrium test, not a
## throttle gate: the moment thrust, torque or slope asks for more than the feet and friction give, it moves.

## Points in the body frame, metres from the centre of mass, and the motor each belongs to (-1: the body, gear, payload).
var points := PackedVector3Array()
var motors := PackedInt32Array()
## Radius about the centre of mass holding every point.
var bound_r := 0.0
## The smallest reach of the aircraft in any direction: how near the ground its centre can honestly get.
var min_reach_m := 0.0

var held := false
## Seconds since its underside (not a prop) last touched. Large in flight.
var since_touch_s := 1.0e6
## Over `clear_world`, an aircraft whose centre is above this cannot touch the ground (INF: it has to be asked).
var clear_above_y := INF
var clear_world: CollisionWorld = null
var _held_pos := Vector3.ZERO
var _held_q := Quaternion.IDENTITY
var _held_world: CollisionWorld = null
var _n := Vector3.UP
var _t := Vector3.RIGHT
var _b := Vector3.BACK
var _foot_h := 0.0
var _foot_reach := 0.0
var _polygon := PackedVector2Array()

## Support directions: angle from straight down, degrees, by azimuth. 2 degrees rather than 0, so a flat skid gives its ends.
const POLAR_DEG := [2.0, 8.0, 20.0, 40.0, 65.0, 90.0, 120.0, 150.0, 178.0]
const AZIMUTHS := 16
const PROP_RIM_POINTS := 12


## The contact points of a drawn model (in or out of the tree). Null when it draws nothing.
static func from_model(model: SimDroneModel) -> GroundContact:
	if model == null or model.content == null:
		return null
	var cloud := PackedVector3Array()
	var props := {}
	for pair in [[model.prop_nodes, 0], [model._lower_props, 0]]:
		for motor_name in pair[0]:
			props[pair[0][motor_name]] = model._names.find(motor_name)
	var rim := {}
	for node in model.content.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var shown := true
		var under_prop := false
		var at: Node = mi
		while at != model:
			if at is Node3D:
				shown = shown and (at as Node3D).visible
				xf = (at as Node3D).transform * xf
			under_prop = under_prop or (at != mi and props.has(at))
			at = at.get_parent()
		if not shown or under_prop:   # under a prop: its blur and tip discs, which are the rim below
			continue
		if props.has(mi):
			# A prop is the circle its blades sweep, not the angle they happen to be at.
			var box := mi.mesh.get_aabb()
			var r := 0.5 * maxf(box.size.x, box.size.z)
			for i in PROP_RIM_POINTS:
				var a := TAU * i / PROP_RIM_POINTS
				for y in [box.position.y, box.end.y]:
					var p: Vector3 = xf * Vector3(r * cos(a), y, r * sin(a))
					rim[cloud.size()] = int(props[mi])
					cloud.append(p)
			continue
		cloud.append_array(xf * _hull_of(mi.mesh))
	if cloud.is_empty():
		return null
	return _from_cloud(cloud, rim)


## A mesh's extreme vertices, kept on the mesh itself so a shared GLB mesh is reduced once.
static func _hull_of(mesh: Mesh) -> PackedVector3Array:
	if mesh.has_meta(&"f11_hull"):
		return mesh.get_meta(&"f11_hull")
	var shape := mesh.create_convex_shape(true, false)
	var out := shape.points if shape != null else PackedVector3Array()
	if out.is_empty():
		out = mesh.get_faces()
	mesh.set_meta(&"f11_hull", out)
	return out


static func _from_cloud(cloud: PackedVector3Array, rim: Dictionary) -> GroundContact:
	var out := GroundContact.new()
	var taken := {}
	var reach := INF
	for polar in POLAR_DEG:
		for k in AZIMUTHS:
			var a := TAU * (k + 0.5) / AZIMUTHS
			var s := sin(deg_to_rad(polar))
			var dir := Vector3(s * cos(a), -cos(deg_to_rad(polar)), s * sin(a))
			var best := -INF
			var best_i := 0
			for i in cloud.size():
				var d := cloud[i].dot(dir)
				if d > best:
					best = d
					best_i = i
			reach = minf(reach, best)
			if taken.has(best_i):
				continue
			taken[best_i] = true
			out.points.append(cloud[best_i])
			out.motors.append(int(rim.get(best_i, -1)))
			out.bound_r = maxf(out.bound_r, cloud[best_i].length())
	out.min_reach_m = maxf(reach, 0.0)
	return out


## How far up the aircraft must be moved for no point to be below the ground, metres (0 when it is already clear).
func lift_needed(body: RigidBodyState, world: CollisionWorld) -> float:
	var lift := 0.0
	for p in points:
		var w := body.position_m + body.orientation * p
		lift = maxf(lift, world.ground_at(w.x, w.z) - w.y)
	return lift


## Before integration: true when the aircraft is standing and the ground can carry `force_n` (world, weight included) and
## `torque_n_m` (body), so it stays exactly where it is.
func holds(core: DroneCore, force_n: Vector3, torque_n_m: Vector3) -> bool:
	if not held:
		return false
	var rb := core.rigid_body
	held = rb.position_m == _held_pos and rb.orientation == _held_q and core.collision_world == _held_world \
		and rb.velocity_mps == Vector3.ZERO and rb.angular_velocity_rad_s == Vector3.ZERO \
		and _can_carry(force_n, rb.orientation * torque_n_m)
	return held


## Static equilibrium: the reaction that cancels force and torque must push (not pull), sit inside the touching points and
## inside the friction cone.
func _can_carry(force_n: Vector3, torque_w: Vector3) -> bool:
	var r := -force_n
	var rn := r.dot(_n)
	if rn <= 0.0 or (r - _n * rn).length() > CollisionConstants.FRICTION * rn:
		return false
	if absf(torque_w.dot(_n)) > CollisionConstants.FRICTION * rn * _foot_reach:
		return false
	var p := (r * -_foot_h - _n.cross(torque_w)) / rn
	return Geometry2D.is_point_in_polygon(Vector2(p.dot(_t), p.dot(_b)), _polygon)


## After integration: stands the aircraft on whatever of its points touch, and stops it there if it can stand.
func resolve(core: DroneCore, force_n: Vector3, torque_n_m: Vector3, dt: float) -> void:
	held = false
	since_touch_s += dt
	var rb := core.rigid_body
	var world := core.collision_world
	var com_gap := rb.position_m.y - world.ground_at(rb.position_m.x, rb.position_m.z)
	var flat := world.ground_is_flat()
	clear_world = world
	clear_above_y = bound_r + CollisionConstants.TOUCH_M if flat else INF
	# Flat: nothing reaches past bound_r. Elsewhere the ground may rise under the rim: 3x clears any slope under 63 degrees.
	if com_gap > (bound_r if flat else 3.0 * bound_r) + CollisionConstants.TOUCH_M:
		return
	var touch := PackedInt32Array()
	var gaps := PackedFloat64Array()
	var deepest := 0.0
	# The transform's rows once, so a point costs one dot product until it is near the ground.
	var basis := Basis(rb.orientation)
	var up_row := Vector3(basis.x.y, basis.y.y, basis.z.y)
	for i in points.size():
		var p := points[i]
		var gap := com_gap + up_row.dot(p)
		if not flat:
			var w := rb.position_m + basis * p
			gap = w.y - world.ground_at(w.x, w.z)
		deepest = minf(deepest, gap)
		if gap < CollisionConstants.TOUCH_M + 0.02:
			touch.append(i)
			gaps.append(gap)
	if touch.is_empty():
		return
	# Straight up, not along the normal: along it, the fall of each tick would come back as a creep downhill.
	rb.position_m.y -= deepest
	var rows := PackedInt32Array()
	var lowest := -1
	var lowest_gap := INF
	for k in touch.size():
		if gaps[k] - deepest < CollisionConstants.TOUCH_M:
			rows.append(touch[k])
			if lowest < 0 or gaps[k] < lowest_gap:
				lowest = touch[k]
				lowest_gap = gaps[k]
	if rows.is_empty():
		return
	var first := rb.position_m + basis * points[rows[0]]
	_n = world._ground_normal(rb.position_m if rows.size() > 2 else first)
	_t = _n.cross(Vector3.FORWARD if absf(_n.z) < 0.9 else Vector3.RIGHT).normalized()
	_b = _n.cross(_t)
	var polygon := _footprint(basis, rows)
	if motors[lowest] < 0:
		since_touch_s = 0.0
	_impulses(core, basis, _four(basis, rows, lowest), deepest < 0.0, rows)
	if polygon.size() < 4 or rb.velocity_mps.length() > CollisionConstants.STILL_SPEED_MPS \
			or rb.angular_velocity_rad_s.length() * bound_r > CollisionConstants.STILL_SPEED_MPS * 2.0:
		return
	_polygon = polygon
	if not _can_carry(force_n, basis * torque_n_m):
		return
	held = true
	rb.velocity_mps = Vector3.ZERO
	rb.angular_velocity_rad_s = Vector3.ZERO
	_held_pos = rb.position_m
	_held_q = rb.orientation
	_held_world = world


## The touching points' outline in the ground plane (closed, so a triangle is 4 long); also sets the plane's distance.
func _footprint(basis: Basis, rows: PackedInt32Array) -> PackedVector2Array:
	var flat := PackedVector2Array()
	_foot_h = 0.0
	_foot_reach = 0.0
	for i in rows:
		var w := basis * points[i]
		flat.append(Vector2(w.dot(_t), w.dot(_b)))
		_foot_h -= w.dot(_n) / rows.size()
		_foot_reach += flat[-1].length() / rows.size()
	return Geometry2D.convex_hull(flat) if flat.size() > 2 else PackedVector2Array()


## At most five of the touching points: the deepest, and the furthest each way. Four feet carry what forty vertices of a foot do.
func _four(basis: Basis, rows: PackedInt32Array, lowest: int) -> PackedInt32Array:
	if rows.size() <= 4:
		return rows
	var out := PackedInt32Array([lowest])
	for d in [_t + _b, _t - _b, -_t + _b, -_t - _b]:
		var best := -INF
		var best_i := rows[0]
		for i in rows:
			var s := (basis * points[i]).dot(d)
			if s > best + 1.0e-6:
				best = s
				best_i = i
		if not out.has(best_i):
			out.append(best_i)
	return out


const ITERATIONS := 8

func _impulses(core: DroneCore, basis: Basis, feet: PackedInt32Array, pressed: bool,
		rows: PackedInt32Array) -> void:
	var rb := core.rigid_body
	var inv := basis.transposed()
	var i_inv := core.mass_properties.inertia_inverse
	var m_inv := 1.0 / core.mass_properties.total_mass_kg
	# Everything in the body frame, where the inertia is.
	var v := inv * rb.velocity_mps
	var w := rb.angular_velocity_rad_s
	var n := inv * _n
	var t := inv * _t
	var b := inv * _b
	var dirs: Array[Vector3] = [n, t, b]
	var worst := 0.0
	var worst_i := -1
	if pressed:
		for i in rows:
			var s := -(v + w.cross(points[i])).dot(n)
			if motors[i] < 0 and s > 0.0:
				# The far end of a frame rocking onto its feet moves fast but carries little of the aircraft's weight: it
				# counts as the whole aircraft arriving with the same energy, and never less than its centre's own speed.
				var x := points[i].cross(n)
				s = maxf(minf(s, -v.dot(n)), s * sqrt(m_inv / (m_inv + x.dot(i_inv * x))))
			if s > worst:
				worst = s
				worst_i = i
	var restitution := 0.0
	if worst > 0.0:
		core.last_impact_speed_mps = maxf(core.last_impact_speed_mps, worst)
		core.peak_impact_speed_mps = maxf(core.peak_impact_speed_mps, worst)
		if worst >= CollisionConstants.CRASH_SPEED_MPS:
			core.crashed = true
		elif worst >= CollisionConstants.BOUNCE_SPEED_MPS:
			core._damage_from_hit(motors[worst_i], worst)
		else:
			restitution = CollisionConstants.RESTITUTION
	var count := feet.size()
	var rxd: Array[Vector3] = []
	var irxd: Array[Vector3] = []
	var mass := PackedFloat64Array()
	var want := PackedFloat64Array()
	var sum := PackedFloat64Array()
	for i in feet:
		var s := -(v + w.cross(points[i])).dot(n)
		# One that struck rebounds, as a single sphere does; one at rest stops.
		want.append(restitution * s if s >= CollisionConstants.REST_SPEED_MPS else 0.0)
		for d in dirs:
			var x := points[i].cross(d)
			rxd.append(x)
			irxd.append(i_inv * x)
			mass.append(1.0 / (m_inv + x.dot(i_inv * x)))
			sum.append(0.0)
	for _pass in ITERATIONS:
		var moved := 0.0
		for c in count:
			var k := 3 * c
			var j := maxf(0.0, sum[k] + (want[c] - v.dot(n) - w.dot(rxd[k])) * mass[k])
			var dj := j - sum[k]
			sum[k] = j
			v += n * (dj * m_inv)
			w += irxd[k] * dj
			moved = maxf(moved, absf(dj))
			var cap := CollisionConstants.FRICTION * j
			for a in [1, 2]:
				var d := dirs[a]
				var q := clampf(sum[k + a] - (v.dot(d) + w.dot(rxd[k + a])) * mass[k + a], -cap, cap)
				dj = q - sum[k + a]
				sum[k + a] = q
				v += d * (dj * m_inv)
				w += irxd[k + a] * dj
		if moved * m_inv < 1.0e-5:
			break
	rb.velocity_mps = basis * v
	rb.angular_velocity_rad_s = w
