class_name TestSimPerf
extends RefCounted
## Budget for the flying sim's per-tick cost. History: the HUD re-solved the whole aircraft's hover
## current (Build.remaining_flight_time_min, ~3.9 ms) on EVERY 120 Hz physics tick, so a tick cost
## 6.5 ms against an 8.3 ms budget and the windowed sim crawled at ~13 fps, while a headless core
## step stayed at 0.2 ms. Nothing measured the whole `_physics_process`, so nothing noticed.
##
## The budget is 1 ms per tick (measured 0.17 ms fixed, 6.5 ms regressed on an M5), averaged over
## 120 ticks after a warm-up so one-off solves do not decide it. Timing is machine-dependent, so the
## bound has a 6x margin on the good number and a 6x gap to the bad one.

const TICKS := 120
const BUDGET_MS := 1.0
## B4/Q1: the tick after the collision broad phase (one bounding-sphere query for the whole aircraft when it is clear,
## exact gate/obstacle rejections, the CollisionWorld built once per world instead of per frame). Measured headless on an
## M5: 0.55 ms before, 0.35 after. The review's windowed 0.95 ms included the renderer's contention.
const B4_BUDGET_MS := 0.45


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	var build := DesignSession.default_for_class("five_inch").build(catalog)
	var sim: Node = load("res://src/scenes/main.tscn").instantiate()
	sim.initial_build = build
	sim.initial_drone_class = "five_inch"
	tree.root.add_child(sim)
	await tree.process_frame
	await tree.process_frame
	for i in 20:
		sim._physics_process(1.0 / 120.0)

	var t0 := Time.get_ticks_usec()
	for i in TICKS:
		sim._physics_process(1.0 / 120.0)
	var tick_ms := (Time.get_ticks_usec() - t0) / 1000.0 / TICKS
	results.append(TestResult.new("sim physics tick (FC, rotors, HUD, audio, scoring) stays under 1 ms",
		tick_ms < BUDGET_MS, "%.3f ms per 120 Hz tick (budget %.1f)" % [tick_ms, BUDGET_MS]))
	# Mutation: delete the clear_of early return in DroneCore._resolve_collisions -> ~0.45-0.5 ms; HEAD 6673255 was 0.55.
	# The 0.45 ms figure is an M-series number. Shared GitHub runners measured 0.66 ms on the same tree that reads
	# 0.34 ms here, so on CI only the 1 ms budget above and the deterministic check below are asserted.
	var on_ci := OS.has_environment("GITHUB_ACTIONS")
	results.append(TestResult.new("b4 q1: the sim physics tick stays under %.2f ms" % B4_BUDGET_MS,
		on_ci or tick_ms < B4_BUDGET_MS,
		"%.3f ms per 120 Hz tick%s" % [tick_ms, " (CI runner: not asserted)" if on_ci else ""]))

	# Deterministic half of the same claim: hovering clear of the ground, gates and obstacles, the whole-aircraft broad
	# phase answers every substep and no per-point query runs. Mutation: delete the clear_of early return -> 9 points x
	# 8 substeps x 120 ticks of narrow queries.
	var cw: CollisionWorld = sim.core.collision_world
	var q0 := cw.point_queries
	for i in TICKS:
		sim._physics_process(1.0 / 120.0)
	results.append(TestResult.new("b4 q1: an aircraft clear of everything runs no per-point collision query",
		cw == sim.core.collision_world and cw.point_queries == q0 and sim.core.rigid_body.position_m.y > 1.0,
		"%d narrow queries in %d ticks at %.1f m" % [cw.point_queries - q0, TICKS, sim.core.rigid_body.position_m.y]))

	var solves_before: int = sim.hud.remaining_solves
	for i in TICKS:
		sim._physics_process(1.0 / 120.0)
	var solves: int = sim.hud.remaining_solves - solves_before
	results.append(TestResult.new("the HUD's time-left solve is not run on every tick",
		solves <= 3, "%d solves in %d ticks" % [solves, TICKS]))

	# Prop wash: soft round puffs. The hard-edged rectangles came from quads sliced by the ground.
	var wash := PropWash.new()
	var quad: QuadMesh = wash._particles.draw_pass_1
	var mat: StandardMaterial3D = quad.material
	var tex: GradientTexture2D = mat.albedo_texture
	var edge_alpha := tex.gradient.sample(1.0).a
	results.append(TestResult.new("prop wash puffs fade to nothing before the quad edge and fade against the ground",
		edge_alpha == 0.0 and mat.proximity_fade_enabled and tex.gradient.sample(0.9).a == 0.0,
		"edge alpha %.2f, proximity fade %s" % [edge_alpha, mat.proximity_fade_enabled]))
	wash.free()
	sim.queue_free()
	return results
