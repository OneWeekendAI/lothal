extends SceneTree
## Dev tool, not a test (F11): the sim's aircraft on and near the ground, from a low side angle, with the grass hidden so the
## feet can be seen. Also the cost of a physics tick.
##   HOME=<scratch> godot --path . --script res://tests/capture_ground_contact.gd -- <out.png> <x6|class id> <rest|hover|slope|before>

func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: -- <out.png> <x6|class id> <rest|hover|slope|before>")
		quit(1)
		return
	root.size = Vector2i(1280, 800)
	var id := String(args[1])
	var mode := String(args[2])
	var dir := "user://capture_ground"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/parts.json"))
	DroneClass.use_file(dir + "/parts.json")
	if id == "x6":
		id = String(Ops.run("create_class", OpCtx.for_file("", dir, dir + "/parts.json", null, false), TestSimParts.X6)["class_id"])
	var hill: Terrain = TestGroundContact._hill() if mode == "slope" else null
	var sim: Node = await TestGroundContact._boot(self, id, false, hill)
	sim._rebuild_ground()
	if sim.terrain != hill and hill != null:
		sim.terrain = hill
		sim.ground_mesh.mesh = TerrainMesh.build_mesh(hill)
	if sim.field_look != null:
		sim.field_look.visible = false
	if mode == "before":
		sim.core.ground_contact = null   # exactly the old path: the spheres alone
	TestGroundContact._place(sim, 0.3 if mode == "hover" else 0.05)
	if mode == "hover":
		sim.core.collision_world = CollisionWorld.new(sim.terrain)
	else:
		TestGroundContact._fly(sim, 3.0, 0.0)
	var t0 := Time.get_ticks_usec()
	for i in 600:
		if mode == "hover":   # held at its height, near enough the ground for every point to be asked
			sim.core.rigid_body.position_m = sim.get_meta("drop")
			sim.core.rigid_body.velocity_mps = Vector3.ZERO
		sim._physics_process(1.0 / 120.0)
	print("TICK_MS %s %s %.3f gap %.1f mm" % [id, mode, (Time.get_ticks_usec() - t0) / 600000.0, TestGroundContact._gap(sim) * 1000.0])
	sim.set_process(false)
	sim._snap_visual(sim.core.rigid_body.position_m, sim.core.rigid_body.orientation)
	for layer in sim.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.near = 0.005
	var at: Vector3 = sim.core.rigid_body.position_m
	var r: float = sim.core.arm_m + sim.core.prop_radius_m
	for i in 20:
		cam.global_position = at + Vector3(0.95, -0.05 if r > 0.4 else 0.12, 0.45) * r * 2.6
		var floor_y: float = sim.terrain.height_at(cam.global_position.x, cam.global_position.z)
		cam.global_position.y = maxf(cam.global_position.y, floor_y + 0.12 * r)
		cam.look_at(at + Vector3.DOWN * 0.15 * r)
		cam.current = true
		await process_frame
	root.get_texture().get_image().save_png(args[0])
	quit()
