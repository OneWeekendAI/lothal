class_name HardwareLook
extends RefCounted
## The small hardware the weigh sheet lists, drawn on the drone so what is weighed is also seen. Used by the Design Space
## and the sim (SimDroneModel), beside DroneLook's extras. Static; the caller owns the nodes it returns.
##
## Drawn only where the weigh sheet has the line AND its size is sourced (data/parts/hardware_geometry.json):
##   - Motor screws: shanks only (thread d x length), count and thread from the motor's own listing row in hardware.json.
##     No listing states the head type, so no head is drawn. One screw per hole of the motor's mount pattern (MotorDetailMesh's
##     (+-half, +-half) square), shank hanging down from the motor base through the arm.
##   - Main lead (2 conductors, stack to the pack's rear end) and motor leads (3 per motor, stack to motor base): tubes of the
##     sourced AWG outer diameter, each route as long as the harness length the build uses. The route is ESTIMATED; any
##     length past the straight route is a sideways bow in its longest leg.
## Stack standoffs and signal wires are "not sourced" on the sheet and are not drawn.

const GEOMETRY_PATH := "res://data/parts/hardware_geometry.json"
const SIDES := 6
const GROUP := "hardware_look"

static var _geo: Dictionary = {}
static var _metal: StandardMaterial3D
static var _silicone: StandardMaterial3D


static func geometry() -> Dictionary:
	if _geo.is_empty():
		_geo = JSON.parse_string(FileAccess.get_file_as_string(GEOMETRY_PATH))
	return _geo


## {thread, d_m, length_m, per_motor} for this build's motor, or {} when its listing gives no screws or the thread is unsourced.
static func motor_screw(b: Build) -> Dictionary:
	if b == null:
		return {}
	var name := str(b.motor.get("name", ""))
	for row in WeighSheet.hardware()["motor_screws"]:
		if not name.contains(str(row["motor_name_contains"])):
			continue
		var parts := String(row["screw"]).split("x")
		var t: Dictionary = geometry()["screw_threads"].get(parts[0], {})
		if parts.size() != 2 or t.is_empty():
			return {}
		return {"thread": parts[0], "d_m": float(t["d_mm"]) / 1000.0, "length_m": float(parts[1]) / 1000.0,
			"per_motor": int(row["per_motor"])}
	return {}


## Sourced outer diameter in metres for `awg`, or 0 when unsourced (not drawn).
static func wire_od_m(awg: int) -> float:
	var row: Dictionary = geometry()["wire_od_mm"].get(str(awg), {})
	return float(row.get("od_mm", 0.0)) / 1000.0


## Draws the hardware for `b` onto the model `look` describes. Returns the nodes made.
## A design with no build (no frame fitted, or a part id the catalog no longer knows: `Project.to_build` returns null)
## has no hardware to draw: nothing is made.
static func draw(look: Dictionary, b: Build) -> Array:
	var made: Array = []
	if b == null:
		return made
	var nodes: Dictionary = look["nodes"]
	var motors: Array = []
	for nm in nodes:
		var n := String(nm)
		if n.begins_with("motor_") and (nodes[nm] as MeshInstance3D).visible:
			motors.append(n)
	motors.sort()
	var parent: Node = null
	for nm in motors:
		parent = (nodes[nm] as Node).get_parent()
		break
	if parent == null:
		return made
	var lines := {}
	for l in WeighSheet.lines(b):
		lines[String(l["id"])] = l

	var screw := motor_screw(b)
	if not screw.is_empty() and lines.has("hw_motor_screws"):
		var half := MotorDetailMesh.mount_spacing_mm(b.motor) / 2000.0
		for nm in motors:
			var base := _base_of(nodes[nm])
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var top := base + Vector3(sx * half, 0, sz * half)
					made.append(_add(parent, _tube("Screw_%s_%d" % [nm, made.size()],
						[top, top - Vector3(0, screw["length_m"], 0)], screw["d_m"] * 0.5, _metal_mat()),
						{"kind": "motor_screw", "motor": nm, "thread": screw["thread"], "length_m": screw["length_m"], "head": "unknown"}))

	var stack := nodes.get("stack") as MeshInstance3D
	if stack == null or not stack.visible:
		return made
	var sbox := stack.transform * stack.mesh.get_aabb()
	var pad := Vector3(sbox.get_center().x, sbox.position.y, sbox.get_center().z)
	var h := b.harness

	var od_motor := wire_od_m(int(h.value(Harness.MOTOR_LEAD_AWG, b)))
	if od_motor > 0.0 and lines.has("motor_leads"):
		var length := float(h.value(Harness.MOTOR_LEAD_LENGTH_MM, b)) / 1000.0
		for nm in motors:
			var end := _base_of(nodes[nm])
			var flat := Vector3(end.x - pad.x, 0, end.z - pad.z)
			var edge := pad + flat.normalized() * minf(flat.length(), 0.5 * maxf(sbox.size.x, sbox.size.z))
			made.append_array(_lead(parent, "Lead_%s" % nm, [pad, Vector3(edge.x, end.y, edge.z), end], length, od_motor,
				Harness.MOTOR_LEAD_CONDUCTORS, {"kind": "motor_lead", "motor": nm}))

	var pack := nodes.get("battery") as MeshInstance3D
	var od_main := wire_od_m(int(h.value(Harness.MAIN_LEAD_AWG, b)))
	if od_main > 0.0 and lines.has("main_lead") and float(lines["main_lead"]["mass_g"]) > 0.0 and pack != null and pack.visible:
		var cells := pack.transform * DroneLook.cells_box(pack.mesh)
		var exit := Vector3(cells.get_center().x, cells.get_center().y, cells.end.z)
		var length := float(h.value(Harness.MAIN_LEAD_LENGTH_MM, b)) / 1000.0
		made.append_array(_lead(parent, "Lead_main", [pad, Vector3(pad.x, pad.y, exit.z), exit], length, od_main,
			Harness.MAIN_LEAD_CONDUCTORS, {"kind": "main_lead"}))
	return made


## The motor's base centre (bottom of its mesh box) in the parent's space.
static func _base_of(mi: MeshInstance3D) -> Vector3:
	var box := mi.transform * mi.mesh.get_aabb()
	return Vector3(box.get_center().x, box.position.y, box.get_center().z)


## The route with its longest leg bowed sideways so the whole is `length` long (unchanged when already that long or longer).
static func route(points: Array, length: float) -> Array:
	var total := 0.0
	var longest := 0
	var best := -1.0
	for i in points.size() - 1:
		var d: float = (points[i + 1] - points[i]).length()
		total += d
		if d > best:
			best = d
			longest = i
	var extra := length - total
	if extra <= 1e-6 or best <= 1e-9:
		return points
	var a: Vector3 = points[longest]
	var c: Vector3 = points[longest + 1]
	var side := (c - a).cross(Vector3.UP)
	if side.length() < 1e-9:
		side = Vector3.RIGHT
	var want := best + extra
	var bow := sqrt(maxf(want * want * 0.25 - best * best * 0.25, 0.0))
	var out := points.slice(0, longest + 1)
	out.append((a + c) * 0.5 + side.normalized() * bow)
	out.append_array(points.slice(longest + 1))
	return out


static func path_length(points: Array) -> float:
	var s := 0.0
	for i in points.size() - 1:
		s += (points[i + 1] - points[i]).length()
	return s


static func _lead(parent: Node, nm: String, points: Array, length: float, od: float, conductors: int, meta: Dictionary) -> Array:
	var made: Array = []
	var path := route(points, length)
	for k in conductors:
		var off := Vector3(0, (float(k) - float(conductors - 1) * 0.5) * od, 0)
		var p: Array = path.map(func(v): return v + off)
		var m := meta.duplicate()
		m["length_m"] = path_length(p)
		m["od_m"] = od
		made.append(_add(parent, _tube("%s_%d" % [nm, k], p, od * 0.5, _silicone_mat()), m))
	return made


static func _add(parent: Node, mi: MeshInstance3D, meta: Dictionary) -> MeshInstance3D:
	for k in meta:
		mi.set_meta(k, meta[k])
	mi.add_to_group(GROUP)
	parent.add_child(mi)
	return mi


## A low-poly tube (SIDES-gon rings at each point, open ends) along a polyline.
static func _tube(nm: String, points: Array, r: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in points.size():
		var p: Vector3 = points[i]
		var dir: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := dir.cross(u)
		var ring: Array = []
		for s in SIDES:
			var a := TAU * float(s) / float(SIDES)
			ring.append(p + (u * cos(a) + v * sin(a)) * r)
		rings.append(ring)
	for i in rings.size() - 1:
		for s in SIDES:
			var s2 := (s + 1) % SIDES
			for q in [rings[i][s], rings[i + 1][s], rings[i][s2], rings[i][s2], rings[i + 1][s], rings[i + 1][s2]]:
				st.add_vertex(q)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


static func _metal_mat() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.55, 0.56, 0.58)
		_metal.metallic = 0.8
		_metal.roughness = 0.4
		_metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _metal


static func _silicone_mat() -> StandardMaterial3D:
	if _silicone == null:
		_silicone = StandardMaterial3D.new()
		_silicone.albedo_color = Color(0.06, 0.06, 0.06)
		_silicone.roughness = 0.8
		_silicone.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _silicone
