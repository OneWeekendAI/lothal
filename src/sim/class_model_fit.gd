class_name ClassModelFit
extends RefCounted
## Does a class's Blender GLB draw the motor arrangement a Build actually has? The GLB is a quad (four
## corner motors; coaxial classes add a lower prop under each). A hex, an octo or a stretched quad has a
## different layout, so drawing the GLB would show four arms for a six-arm aircraft. This is the one rule:
## the GLB is used only when its motors sit where the geometry's do, else the procedural frame is drawn.
##
## Compared by AZIMUTH (angle clockwise from the nose, as MotorGeometry.angles_deg) and COUNT, not by
## radius: a class GLB is drawn at the class's own wheelbase and a Build is free to differ from it, which
## the GLB has always been scaled for. Pure functions of numbers, so a headless test needs no rendering.

const ANGLE_TOL_DEG := 6.0


## `glb_positions`: Array of Vector3 (body-frame hubs of the GLB's motors, one per arm position).
## True when the count equals geometry.count and every geometry arm has a GLB motor within tolerance
## (and no GLB motor is claimed twice).
static func matches(glb_positions: Array, geometry: MotorGeometry, tol_deg: float = ANGLE_TOL_DEG) -> bool:
	if geometry == null:
		return glb_positions.size() == 4
	if glb_positions.size() != geometry.count or geometry.count < 1:
		return false
	var taken := {}
	for i in geometry.count:
		var want := fposmod(geometry.angles_deg[i], 360.0)
		var hit := -1
		for k in glb_positions.size():
			if taken.has(k):
				continue
			var p: Vector3 = glb_positions[k]
			var got := fposmod(rad_to_deg(atan2(p.x, -p.z)), 360.0)
			var d := absf(fposmod(got - want + 180.0, 360.0) - 180.0)
			if d <= tol_deg:
				hit = k
				break
		if hit < 0:
			return false
		taken[hit] = true
	return true


## The hubs of a GLB's four corner motors (SwapLook names motor_FL .. motor_BR), body frame, y = 0, from
## each motor mesh's AABB centre through its own transform. Empty entries are skipped.
static func glb_motor_positions(part_nodes: Dictionary) -> Array:
	var out: Array = []
	for corner in ["FL", "FR", "BL", "BR"]:
		var mi := part_nodes.get("motor_" + corner) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var c: Vector3 = mi.transform * mi.mesh.get_aabb().get_center()
		out.append(Vector3(c.x, 0.0, c.z))
	return out
