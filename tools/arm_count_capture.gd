extends SceneTree
## C: real-window screenshot of an N-arm aircraft. godot --path . --script res://tools/arm_count_capture.gd -- /tmp/out.png 6
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[1])
	var build := ReferenceBuild.build()
	build.frame = build.frame.duplicate(true)
	build.frame["specs"]["arm_count"] = n
	build._recompute()
	DisplayServer.window_set_size(Vector2i(900, 700))
	root.size = Vector2i(900, 700)
	var model := SimDroneModel.new()
	root.add_child(model)
	model.rebuild(build, "five_inch", PartsCatalog.load_default())
	model.set_all_rates_rpm(0.0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.28, 0.33)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0.0, 0.42, 0.34) * (build.arm_m / 0.11)
	await process_frame
	cam.look_at(Vector3.ZERO)
	cam.make_current()
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	print("wrote ", args[0], " glb=", model.uses_glb)
	quit()
