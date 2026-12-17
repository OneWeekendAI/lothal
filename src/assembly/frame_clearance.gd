class_name FrameClearance
extends RefCounted
## How big a prop a frame's own GEOMETRY lets through: two neighbouring motors sit
## 2 r sin(dtheta / 2) apart (r = centre-to-motor arm, dtheta = the angle between the two arms), and props wider than
## that spacing occupy the same air. Pure.
##
## It applies to a frame that DRAWS its own layout (a hex, an octo, a tri, uneven angles, a coaxial pair, or any custom
## class frame); a catalog frame's declared max_prop_inches (its clearance to the frame itself) is not touched. For a
## frame it applies to, the limit is the smaller of the declared figure and the geometric one, so a typed 30" on a
## hex whose neighbours are 25" apart is warned on, and a 30" on a 31.5" spacing is not.

const INCH_M := 0.0254


## True when the frame's own arms decide the spacing.
static func applies(frame: Dictionary) -> bool:
	var specs: Dictionary = frame.get("specs", {})
	if specs.has("arm_count") or specs.has("arm_angles_deg") or specs.has("motors_per_arm"):
		return true
	return String((frame.get("catalog", {}) as Dictionary).get("frame_type", "")) == "custom class"


## Closest centre-to-centre distance between two neighbouring motor positions, in inches; 0 when it cannot be read
## (one position, no arm length). Coaxial pairs share a position, so they are one.
static func spacing_inches(frame: Dictionary) -> float:
	var specs: Dictionary = frame.get("specs", {})
	var arm_m := float(specs.get("arm_mm", 0.0)) / 1000.0
	if arm_m <= 0.0 or not is_finite(arm_m):
		return 0.0
	var geometry := MotorLayout.geometry_from_specs(specs, int(specs.get("motors_per_arm", 1)))
	if geometry.validate(arm_m) != "":
		return 0.0
	var spots: Array[Vector3] = []
	for i in geometry.count:
		var p := geometry.position_at(i, arm_m)
		var seen := false
		for q in spots:
			if q.distance_to(p) < 1.0e-6:
				seen = true
				break
		if not seen:
			spots.append(p)
	if spots.size() < 2:
		return 0.0
	var best := INF
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			best = minf(best, spots[i].distance_to(spots[j]))
	return best / INCH_M


## The biggest prop the frame clears: the declared figure, held down to the geometry's where the frame draws its own layout.
static func max_prop_inches(frame: Dictionary) -> float:
	var declared := float((frame.get("specs", {}) as Dictionary).get("max_prop_inches", 0.0))
	if not applies(frame):
		return declared
	var spacing := spacing_inches(frame)
	if spacing <= 0.0:
		return declared
	return minf(declared, spacing) if declared > 0.0 else spacing


## Gap between the tips of two neighbouring props of `prop_inches`, in mm: the motors' spacing minus the prop's diameter. Negative means
## the discs overlap. NAN when the spacing cannot be read (no arm length, bad layout) or the prop has no diameter. Computed from the motor
## positions (`spacing_inches`), so a catalogue frame and a frame the builder drew are measured by the same method.
static func neighbour_tip_gap_mm(frame: Dictionary, prop_inches: float) -> float:
	var spacing := spacing_inches(frame)
	if spacing <= 0.0 or prop_inches <= 0.0:
		return NAN
	return (spacing - prop_inches) * 25.4
