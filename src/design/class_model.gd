class_name ClassModel
extends RefCounted
## The Design Space's 3D for a custom class (or any frame that draws its own layout): the class's REAL geometry, not the
## base class GLB standing in for it. The GLB is a four-arm quad, so its arms, motors, props and wiring are taken out;
## in their place go the frame FrameModel draws on the class's MotorGeometry (arms at the class angles, a centre body,
## a pad per motor), and one motor and one prop node per motor at the generated positions, named motor_<name> and
## prop_<name> like the GLB's own so SwapLook, the pick registry and the snap map treat them as the parts they are.
## The GLB's other drawn parts (stack, battery, camera, antennas, gear, payload, cine camera) stay as separate parts.
## No scene file; static, one call per model load.

const MOTOR_TEMPLATE := "motor_FL"
const PROP_TEMPLATES := ["prop_FL", "prop_FR"]
const GEN_NAME := "ClassFrame"


## Does this frame get the generated model? A custom frame that draws its own layout, or any frame with tube arms (F5: the
## built-in heavy lifters), whose GLB would draw arms it does not have.
static func wanted(frame: Dictionary, frame_id: String) -> bool:
	return not FrameModel._tube_model(frame).is_empty() or not frame.is_empty() and PartsCatalog.is_custom(frame_id) and FrameClearance.applies(frame)


## The geometry the frame describes.
static func geometry_of(frame: Dictionary) -> MotorGeometry:
	var specs: Dictionary = frame.get("specs", {})
	return MotorLayout.geometry_from_specs(specs, int(specs.get("motors_per_arm", 1)))


## Replaces the quad's arms, motors, props and wiring under `root` (the instantiated GLB) with the frame's own.
## Returns true when it drew. `root` is left untouched when the frame cannot be drawn (no arm length, an invalid layout).
static func adapt(root: Node3D, frame: Dictionary) -> bool:
	var specs: Dictionary = frame.get("specs", {})
	var arm_m := float(specs.get("arm_mm", 0.0)) / 1000.0
	var geometry := geometry_of(frame)
	if arm_m <= 0.0 or not is_finite(arm_m) or geometry.validate(arm_m) != "":
		return false
	var motor_t := root.find_child(MOTOR_TEMPLATE, true, false) as MeshInstance3D
	var prop_ts: Array[MeshInstance3D] = []
	for n in PROP_TEMPLATES:
		var p := root.find_child(n, true, false) as MeshInstance3D
		if p != null:
			prop_ts.append(p)
	if motor_t == null or prop_ts.is_empty():
		return false
	var motor_y := motor_t.position.y
	var prop_y: Array[float] = []
	for p in prop_ts:
		prop_y.append(p.position.y)
	var parent := motor_t.get_parent()
	# Copies of the drawn motor and props, taken before the quad's own come out.
	var motor_copy := motor_t.duplicate() as MeshInstance3D
	var prop_copies: Array[MeshInstance3D] = []
	for p in prop_ts:
		prop_copies.append(p.duplicate() as MeshInstance3D)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if nm.begins_with("motor_") or nm.begins_with("prop_") or nm.begins_with("frame") or nm == "wires" \
				or nm.begins_with(PickRegistry.PROXY_PREFIX):
			mi.get_parent().remove_child(mi)
			mi.free()
	var gen := FrameModel.new()
	gen.name = GEN_NAME
	gen.rebuild(frame, -1.0, geometry, arm_m)
	pick_names(gen)
	parent.add_child(gen)
	_rest_on_hub(parent, gen)
	var coax := geometry.levels_per_position > 1
	for i in geometry.count:
		var at := geometry.position_at(i, arm_m)
		var up_prop := 0 if geometry.spins[i] > 0.0 else mini(1, prop_copies.size() - 1)
		for level in (2 if coax else 1):
			var suffix := "" if level == 0 else "_lo"
			# The drawn motor's origin is its base. Upper: base on the pad. Lower: the pair upside down under the arm, as the X8's GLB.
			var seat := gen.motor_seat_y(geometry.names[i]) if level == 0 else gen.lower_seat_y(geometry.names[i])
			var turn := Basis.IDENTITY if level == 0 else Basis(Vector3.RIGHT, PI)
			var m := motor_copy.duplicate() as MeshInstance3D
			m.name = "motor_%s%s" % [geometry.names[i], suffix]
			m.transform = Transform3D(turn * m.basis, Vector3(at.x, seat, at.z))
			parent.add_child(m)
			var pr := prop_copies[up_prop].duplicate() as MeshInstance3D
			pr.name = "prop_%s%s" % [geometry.names[i], suffix]
			var stand := (prop_y[up_prop] - motor_y) * (1.0 if level == 0 else -1.0)
			pr.transform = Transform3D(turn * pr.basis, Vector3(at.x, seat + stand, at.z))
			parent.add_child(pr)
	motor_copy.free()
	for p in prop_copies:
		p.free()
	return true


## A tube frame's hub is as tall as its tubes: the GLB's stack is stood on its top plate, and what is carried above the stack
## is raised with it when the hub is taller than the GLB's own body.
static func _rest_on_hub(parent: Node, gen: Node) -> void:
	var top := gen.get_node_or_null("frame_hub_top") as MeshInstance3D
	var stack := parent.get_node_or_null("stack") as MeshInstance3D
	if top == null or stack == null:
		return
	var lift := (top.transform * top.get_aabb()).end.y - (stack.transform * stack.get_aabb()).position.y
	stack.position.y += lift
	for n in ["battery", "antennas", "camera"]:
		var mi := parent.get_node_or_null(n) as MeshInstance3D
		if mi != null:
			mi.position.y += maxf(lift, 0.0)
	# What the GLB hangs under its own body (the legs, the belly rail and the cinema camera slung from it) is bolted under the
	# hub's bottom plate instead: their tops meet its underside. The FPV camera, drawn on the GLB's longer nose, is bolted to the
	# hub's front edge, standing on the bottom plate's level. Drawing only: Build weighs none of these by where they are drawn.
	var bottom := gen.get_node_or_null("frame_hub_bottom") as MeshInstance3D
	if bottom == null:
		return
	var hub: AABB = bottom.transform * bottom.get_aabb()
	for group in [["gear"], ["payload", "cine_camera"]]:
		var lead := parent.get_node_or_null(group[0]) as MeshInstance3D
		if lead == null:
			continue
		var drop: float = hub.position.y - (lead.transform * lead.get_aabb()).end.y
		for n in group:
			var mi := parent.get_node_or_null(n) as MeshInstance3D
			if mi != null:
				mi.position.y += drop
	var cam := parent.get_node_or_null("camera") as MeshInstance3D
	if cam != null and cam.mesh != null:
		var c: AABB = cam.transform * cam.get_aabb()
		cam.position.y += hub.position.y + 0.001 - c.position.y
		cam.position.z += _clear_of_hub(cam, hub, top.transform * top.get_aabb()) - cam.position.z


## The camera's z that leaves its nearest drawn surface 1 mm in front of the hub's edge (its plates are squares, side = 2 x radius), between the plates' heights.
## Points on its triangles (not only its corners: a tilted box's faces cross the plates' band between them) are tested.
static func _clear_of_hub(cam: MeshInstance3D, hub: AABB, top: AABB) -> float:
	var faces := cam.mesh.get_faces()
	var pts: Array[Vector3] = []
	for i in range(0, faces.size(), 3):
		for u in 5:
			for v in 5 - u:
				var w := 4 - u - v
				pts.append(cam.transform * ((faces[i] * u + faces[i + 1] * v + faces[i + 2] * w) / 4.0))
	var r := hub.size.x / 2.0
	var half := Vector2(hub.size.x, hub.size.z) / 2.0
	var centre := hub.get_center()
	var lo := hub.position.y
	var hi := top.end.y
	var clear := func(dz: float) -> float:
		var best := INF
		for p in pts:
			if p.y >= lo and p.y <= hi:
				var out := (Vector2(p.x - centre.x, p.z + dz - centre.z).abs() - half)
				best = minf(best, Vector2(maxf(out.x, 0.0), maxf(out.y, 0.0)).length() if out.x > 0.0 or out.y > 0.0 else maxf(out.x, out.y))
		return best
	# Slide from well in front (clear) back toward the hub until the gap is 1 mm.
	var front := -(r + 1.0)
	var back := 1.0 * r
	for _i in 40:
		var mid := (front + back) / 2.0
		if clear.call(mid) > 0.001:
			front = mid
		else:
			back = mid
	return cam.position.z + front


## The generated model's motors, name -> node (empty when the root carries the plain GLB).
static func motor_nodes(root: Node) -> Dictionary:
	var out := {}
	if root == null or root.find_child(GEN_NAME, true, false) == null:
		return out
	for mi in root.find_children("motor_*", "MeshInstance3D", true, false):
		if not String(mi.name).ends_with("_lo"):
			out[String(mi.name).substr(6)] = mi
	return out


## The motor whose pad is nearest this arm mesh's middle, "" with no pads.
static func _pad_of(gen: Node, arm: MeshInstance3D) -> String:
	var best := ""
	var best_d := INF
	if arm == null:
		return best
	var c := arm.transform * arm.get_aabb().get_center()
	for pad in gen.find_children("Pad_*", "MeshInstance3D", false, false):
		var p := (pad as Node3D).position
		var d := Vector2(p.x, p.z).distance_to(Vector2(c.x, c.z))
		if d < best_d:
			best_d = d
			best = String(pad.name).substr(4)
	return best


## The pick registry reads the GLB's names: frame_arm_<motor> is "frame/arm/<motor>", whose pad the motor sits on. The generated
## frame's nodes are renamed to match (the tube arms' joints and hub standoffs too: frame/joint/<motor>/root|mid, frame/hub).
static func pick_names(gen: Node) -> void:
	# A tube frame's plates are its hub (the hub's standoffs are too): one address, frame/hub.
	var tube := gen.get_node_or_null("Hub_standoffs") != null or gen.find_children("Arm_*", "MeshInstance3D", false, false).any(func(a): return (a as MeshInstance3D).mesh is ArrayMesh)
	for child in gen.get_children():
		var cn := String(child.name)
		if cn.begins_with("Plate_arm_"):
			# A plate quad's arms are drawn from its document, by plate index: each is the arm of the pad it reaches.
			var motor := _pad_of(gen, child as MeshInstance3D)
			if motor != "":
				child.name = "frame_arm_" + motor
		elif cn.begins_with("Arm_"):
			child.name = "frame_arm_" + cn.substr(4)
		elif cn.begins_with("Joint_"):
			child.name = "frame_joint_" + cn.substr(6)
		elif cn == "Hub_standoffs":
			child.name = "frame_hub_standoffs"
		elif cn == "PlateTop":
			child.name = "frame_hub_top" if tube else "frame_plate_top"
		elif cn == "PlateBottom":
			child.name = "frame_hub_bottom" if tube else "frame_plate_bottom"
