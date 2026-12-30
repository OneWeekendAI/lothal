class_name TestHoverStart
extends RefCounted
## Fly it opens in a still hover, whatever the arm count. Each case boots Main on a class's own default design and leaves the
## sticks alone for three seconds.
## Fail-without-fix: give Main.dynamic_hover_throttle four commands again ([thr, thr, thr, thr]); every six- and eight-motor case
## goes red (the motors past the fourth read as stopped, so the solve asks the rest to carry the lot). Give DsHud mean rpm over
## the ceiling rpm again and every case goes red: that is not the throttle.

const DIR := "user://test_hover_start"
const DT := 1.0 / 120.0
const SECONDS := 3.0
const STILL_MPS := 1.0
## HUD throttle against Build's own solve on the same pack, points.
const POINTS := 2.0
const LOAD_G := 10000.0


static func run(tree: SceneTree) -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved := DroneClass.custom_file()
	var path := DIR + "/parts.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var out: Array = []
	for check in [_five_inch, _x4, _x4_loaded, _x6, _x6_loaded, _octo, _octo_loaded, _coax, _coax_loaded, _cinelifter,
			_quad_pin]:
		out.append(await check.call(tree))
	DroneClass.use_file(saved)
	return out


static func _five_inch(tree: SceneTree) -> TestResult:
	return await _still(tree, "5 inch", "five_inch", 4, 0.0)


static func _x4(tree: SceneTree) -> TestResult:
	return await _still(tree, "Heavy Lift X4", "heavy_lift_x4", 4, 0.0)


static func _x4_loaded(tree: SceneTree) -> TestResult:
	return await _still(tree, "Heavy Lift X4 + 10 kg", "heavy_lift_x4", 4, LOAD_G)


static func _x6(tree: SceneTree) -> TestResult:
	return await _still(tree, "Heavy Lift X6", _armed(6), 6, 0.0)


static func _x6_loaded(tree: SceneTree) -> TestResult:
	return await _still(tree, "Heavy Lift X6 + 10 kg", _armed(6), 6, LOAD_G)


static func _octo(tree: SceneTree) -> TestResult:
	return await _still(tree, "eight-arm heavy", _armed(8), 8, 0.0)


static func _octo_loaded(tree: SceneTree) -> TestResult:
	return await _still(tree, "eight-arm heavy + 10 kg", _armed(8), 8, LOAD_G)


## Coax flies as four lumped thrusters (Build.lumped_k_t).
static func _coax(tree: SceneTree) -> TestResult:
	return await _still(tree, "coax Heavy Lift X8", "heavy_lift_x8", 4, 0.0)


static func _coax_loaded(tree: SceneTree) -> TestResult:
	return await _still(tree, "coax Heavy Lift X8 + 10 kg", "heavy_lift_x8", 4, LOAD_G)


static func _cinelifter(tree: SceneTree) -> TestResult:
	return await _still(tree, "coax Cinelifter", "cinelifter", 4, 0.0)


## Four motors: the number the four-command solve gave. Battery 2a (2026-12-30): 0.29109 -> 0.29200, the pack R moved. F10 (2026-12-09): 0.29109031429 -> 0.29109031727 (1e-8 relative), the
## damped (Newton) pack-sag update settling to the same fixed point by a different path.
static func _quad_pin(_tree: SceneTree) -> TestResult:
	var b := ReferenceBuild.build()
	var thr: float = load("res://src/scenes/main.gd").dynamic_hover_throttle(b, b.hover_throttle(), PackCharge.new())
	return TestResult.new("HOVER START a four-motor build's hover throttle is what it was before the per-motor commands", absf(thr - 0.29179469997369623) < 1.0e-12, "%.17f" % thr)


## A heavy class with `n` arms, its arms long enough for its props to clear.
static func _armed(n: int) -> String:
	# 800 mm clears six 30" props round the hub and 1100 mm clears eight.
	var spec := {"name": "Hover X%d" % n, "arm_count": n, "arm_mm": 800.0 if n == 6 else 1100.0, "max_prop_inches": 30.0,
		"base_class": "heavy_lift_x4", "motor_mount": "50x50", "mass_g": 5200.0}
	var id := "custom_hover_x%d" % n
	if DroneClass.ids().has(id):
		return id
	return String(Ops.run("create_class", OpCtx.for_file("", DIR, DIR + "/parts.json", null, false), spec).get("class_id", ""))


static func _still(tree: SceneTree, what: String, id: String, motors: int, load_g: float) -> TestResult:
	var s := DesignSession.default_for_class(id)
	if load_g > 0.0:
		s.set_payload({"kind": "payload_custom", "mass_g": load_g, "size_mm": [300.0, 300.0, 200.0]})
	var sim: Node = load("res://src/scenes/main.tscn").instantiate()
	sim.initial_build = s.build(PartsCatalog.load_with_custom(DroneClass.custom_file()))
	sim.initial_drone_class = id
	sim.pack_charge = PackCharge.new()
	sim.conditions_library = ConditionsLibrary.with_default()
	tree.root.add_child(sim)
	await tree.process_frame
	sim.set_physics_process(false)
	sim._restart_course()
	var b: Build = sim.build
	var want := 100.0 * b.hover_throttle_for(sim.core.powertrain.battery)
	for i in int(SECONDS / DT):
		sim._physics_process(DT)
	var v: Vector3 = sim.core.rigid_body.velocity_mps
	sim.hud.render(sim.core, b, sim.course, sim.lap_timer, false)
	var hud: float = sim.hud._throttle_bar.value
	var stick: float = 100.0 * sim.rc.throttle
	var across := Vector2(v.x, v.z).length()
	var n: int = sim.core.powertrain.motor_rpm.size()
	var res := TestResult.new("HOVER START %s: hands off for 3 s it hovers still at its own hover throttle" % what,
		n == motors and b.can_hover() and not sim.core.crashed and absf(v.y) < STILL_MPS and across < STILL_MPS and absf(hud - want) < POINTS and absf(stick - want) < POINTS,
		"%d motors, %.1f kg, vertical %.2f m/s, across %.2f m/s, y %.2f, HUD %.1f%%, stick %.1f%%, solved %.1f%% (nominal %.1f%%)" % [n,
			b.mass_properties.total_mass_kg, v.y, across, sim.core.rigid_body.position_m.y, hud, stick, want, 100.0 * b.hover_throttle()])
	sim.free()
	return res
