extends SceneTree
## Dev tool: photographs the Pack designer with the 12S2P 22 Ah heavy-lift pack built, over a Heavy Lift X8 project.
##   godot --script res://tests/capture_heavy_pack.gd -- <out.png> [WxH]   (needs a real window; scratch HOME)
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "user://heavy_pack.png"
	if args.size() > 1 and args[1] != "":
		var p := args[1].split("x")
		DisplayServer.window_set_size(Vector2i(int(p[0]), int(p[1])))
		root.size = Vector2i(int(p[0]), int(p[1]))
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("heavy_lift_x8")
	shell.class_picker.choose()
	for i in 20:
		await process_frame
	var ds: DesignSpace = shell.design_space
	ds.shelf.set_open(true)
	ds.shelf.toggle_category("battery")
	ds.open_pack_designer()
	var d := ds.pack_designer
	d.open_new()
	d.set_cell("custom_cell")
	var fields := {"mah": 22000.0, "mass_g": 500.0, "r_mohm": 2.5, "max_cont_a": 550.0, "max_burst_a": 1100.0,
			"length_mm": 205.0, "width_mm": 77.0, "thickness_mm": 30.0}
	for k in fields:
		d.set_custom_field(k, fields[k])
	d.set_series(12)
	d.set_parallel(2)
	d.set_wiring("AS150", 8, 150.0)
	d.name_field.text = "Heavy 12S2P 22Ah"
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out_path)
	print("saved %s" % ProjectSettings.globalize_path(out_path))
	quit()
