class_name GuardLook
extends RefCounted
## The fitted prop guard, drawn on the drone in the Design Space: one ring round each drawn propeller, made by GuardMesh (the
## Lab's own guard geometry, fitted to the prop's tip), so the mass the build weighs for the guard is also a ring on the aircraft.
## Static; the caller owns the nodes it returns. No guard fitted, no drawn propeller or no readable spec: nothing is made.

const GROUP := "guard_look"


static func draw(look: Dictionary, b: Build) -> Array:
	var made: Array = []
	if b == null or b.guard.is_empty():
		return made
	var radius_m := float(b.propeller.get("specs", {}).get("diameter_inches", 0.0)) * Build.INCH_M * 0.5
	if radius_m <= 0.0:
		return made
	var nodes: Dictionary = look["nodes"]
	var names: Array = nodes.keys().filter(func(n): return String(n).begins_with("prop_"))
	names.sort()
	for nm in names:
		var prop := nodes[nm] as MeshInstance3D
		if prop == null or not prop.visible or prop.mesh == null or prop.get_parent() == null:
			continue
		var centre := (prop.transform * prop.mesh.get_aabb()).get_center()
		var ring := GuardMesh.new()
		ring.name = "Guard_%s" % String(nm).trim_prefix("prop_")
		ring.rebuild(b.guard, radius_m)
		if ring.outer_radius_m <= 0.0:
			ring.free()
			continue
		ring.position = centre
		ring.add_to_group(GROUP)
		prop.get_parent().add_child(ring)
		made.append(ring)
	return made
