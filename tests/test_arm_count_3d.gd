class_name TestArmCount3d
extends RefCounted
## Arm-count spec, C: the aircraft is DRAWN from Build.geometry. ClassModelFit decides whether the class GLB
## (a quad) may be shown; any other layout draws the procedural airframe with one arm, motor and prop per arm.

static func _build(n: int) -> Build:
	var build := ReferenceBuild.build()
	build.frame = build.frame.duplicate(true)
	if n != 4:
		build.frame["specs"]["arm_count"] = n
	build._recompute()
	return build


static func run() -> Array:
	var results: Array = []
	var quad_pos: Array = [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]
	var hex := MotorGeometry.from_arms(6)
	results.append(TestResult.new("ClassModelFit: quad GLB matches the quad geometry",
		ClassModelFit.matches(quad_pos, MotorGeometry.quad()), ""))
	results.append(TestResult.new("ClassModelFit: quad GLB does NOT match a hex (count)",
		not ClassModelFit.matches(quad_pos, hex), ""))
	results.append(TestResult.new("ClassModelFit: quad GLB does NOT match a stretched quad (angles)",
		not ClassModelFit.matches(quad_pos, MotorGeometry.from_arms(4, [30, 150, 210, 330])), ""))
	var six: Array = []
	for i in 6:
		six.append(hex.position_at(i, 0.1))
	results.append(TestResult.new("ClassModelFit: a six-motor layout matches the hex, at another radius",
		ClassModelFit.matches(six, hex), ""))

	var catalog := PartsCatalog.load_default()
	for n in [4, 6, 8]:
		var build := _build(n)
		var model := SimDroneModel.new()
		model.rebuild(build, "five_inch", catalog)
		var drawn := 0
		var props := 0
		var arms := 0
		if model.fallback != null:
			drawn = model.fallback.motor_meshes.size()
			props = model.fallback.propeller_meshes.size()
			arms = model.fallback.frame_model.arm_tips.size()
		if n == 4:
			results.append(TestResult.new("quad keeps its class GLB", model.uses_glb and model.fallback == null, ""))
			var glb_pos := ClassModelFit.glb_motor_positions(model.part_nodes)
			results.append(TestResult.new("the real five_inch GLB's motor nodes match the quad geometry and not a hex",
				glb_pos.size() == 4 and ClassModelFit.matches(glb_pos, build.geometry)
				and not ClassModelFit.matches(glb_pos, MotorGeometry.from_arms(6)), str(glb_pos)))
		else:
			results.append(TestResult.new("%d arms: GLB hidden, procedural frame drawn" % n,
				not model.uses_glb and model.fallback != null, ""))
			results.append(TestResult.new("%d arms: %d motors, %d props, %d pads" % [n, n, n, n],
				drawn == n and props == n and arms == n, "%d %d %d" % [drawn, props, arms]))
			var spread := true
			for i in n:
				var hub: Vector3 = model.fallback.frame_model.arm_tips[build.geometry.names[i]].position
				var want := build.geometry.position_at(i, build.arm_m)
				if Vector2(hub.x - want.x, hub.z - want.z).length() > 1e-6:
					spread = false
			results.append(TestResult.new("%d arms: pads sit at geometry positions" % n, spread, ""))
			var arm_nodes := 0
			for c in model.fallback.frame_model.get_children():
				if String(c.name).begins_with("Arm_"):
					arm_nodes += 1
			results.append(TestResult.new("%d arms: %d arm bars radiate from the centre" % [n, n], arm_nodes == n, str(arm_nodes)))
			model.set_all_rates_rpm(1000.0)
			model.set_rates_rpm(PackedFloat32Array([1000, 1000, 1000, 1000, 1000, 1000, 1000, 1000]))
			results.append(TestResult.new("%d arms: props take rates for every motor" % n,
				absf((model.fallback.propeller_meshes[build.geometry.names[n - 1]] as PropellerMesh).rate_rad_s()) > 1.0, ""))
		model.free()
	return results
