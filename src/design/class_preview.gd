class_name ClassPreview
extends RefCounted
## A custom class drawn from its GEOMETRY, no model file: the frame (FrameModel, on the MotorGeometry the class describes),
## one motor stub per arm tip and a translucent prop disc per motor at the class's max prop size, so props that overlap
## their neighbours are visible. A coaxial arm gets a second, lower disc. Used by the class picker (a custom class has no
## GLB) and by the class editor's live preview. Plain nodes, no scene file; standing on y = 0, centred on the origin.

const INCH_M := 0.0254
const CW_TINT := Color(0.45, 0.70, 1.0, 0.30)
const CCW_TINT := Color(1.0, 0.70, 0.35, 0.30)


## The preview of a class SPEC (CustomClasses.spec_from), or {} when the spec cannot be drawn: a Node3D either way.
static func node_for_spec(spec: Dictionary) -> Node3D:
	return node_for_frame(CustomClasses.frame_record(spec, "preview"), float(spec["max_prop_inches"]))


static func node_for_entry(entry: Dictionary, frame: Dictionary) -> Node3D:
	return node_for_frame(frame, float((entry["prop_in"] as Vector2).x))


## `frame` is a catalog-shaped frame record (specs carry arm_mm, arm_count, arm_angles_deg, motors_per_arm).
static func node_for_frame(frame: Dictionary, prop_in: float) -> Node3D:
	var root := Node3D.new()
	root.name = "ClassPreview"
	var specs: Dictionary = frame.get("specs", {})
	var arm_m := float(specs.get("arm_mm", 0.0)) / 1000.0
	var geometry := MotorLayout.geometry_from_specs(specs, int(specs.get("motors_per_arm", 1)))
	if geometry.validate(arm_m) != "" or not is_finite(arm_m):
		return root
	var model := FrameModel.new()
	model.name = "Frame"
	model.rebuild(frame, -1.0, geometry, arm_m)
	root.add_child(model)
	var radius := maxf(prop_in, 0.0) * INCH_M * 0.5
	var coax := geometry.levels_per_position > 1
	for i in geometry.count:
		var at := geometry.position_at(i, arm_m)
		var pad := model.arm_tips.get(geometry.names[i]) as Node3D
		var y := (pad.position.y if pad != null else 0.0) + FrameModel.PAD_THICKNESS_M
		var spin := geometry.spins[i]
		var motor := MeshInstance3D.new()
		var stub := CylinderMesh.new()
		stub.top_radius = 0.0075
		stub.bottom_radius = 0.0075
		stub.height = 0.02
		motor.mesh = stub
		motor.position = Vector3(at.x, y + 0.01, at.z)
		motor.material_override = _solid(Color(0.18, 0.18, 0.2))
		root.add_child(motor)
		for level in (2 if coax else 1):
			if radius <= 0.0:
				continue
			var disc := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = radius
			cyl.bottom_radius = radius
			cyl.height = 0.0008
			cyl.radial_segments = 48
			disc.mesh = cyl
			disc.position = Vector3(at.x, y + 0.022 - 0.012 * level, at.z)
			disc.material_override = _tinted(CW_TINT if (spin > 0.0) != (level == 1) else CCW_TINT)
			root.add_child(disc)
	_stand_on_floor(root)
	return root


## Lowest point on y = 0, centred in x and z on the bounds (the way the picker stands a GLB).
static func _stand_on_floor(root: Node3D) -> void:
	var box := bounds_of(root)
	if box.size == Vector3.ZERO:
		return
	var centre := box.get_center()
	for child in root.get_children():
		(child as Node3D).position += Vector3(-centre.x, -box.position.y, -centre.z)


## The AABB of every visible mesh under `root`, in `root`'s frame.
static func bounds_of(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null or not inst.visible:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = inst
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b := xf * inst.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _solid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


static func _tinted(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Drawn after the picker's translucent floor, or the floor's own blend washes out the discs behind the aircraft.
	m.render_priority = 5
	return m
