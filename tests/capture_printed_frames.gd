extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs frame tabs of a printed and a moulded frame in the REAL app window (1280x800). Needs a window.
##   HOME=<scratch> godot --path . --script res://tests/capture_printed_frames.gd -- <outdir>
## strength-printed is every plate printed flat, strength-printed-upright every plate upright.
## Nothing is exported or opened: the tabs are only shown.

func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0]
	var size := Vector2i(1280, 800)
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(out_dir)
	PushCases.forget()
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	for shot in [["printed", "pla_bambu_basic", "arms", "strength-printed"], ["printed", "pla_bambu_basic", "arms", "strength-printed-upright", "upright"], ["printed", "pla_bambu_basic", "cut", "cut-printed"], ["moulded", "glass_filled_nylon", "tests", "tests-moulded"]]:
		var dict: Dictionary = ds.session.frame_document().to_dictionary()
		dict["material_id"] = shot[1]
		for p in dict["plates"]:
			(p as Dictionary).erase("material_id")
			(p as Dictionary)["print_orientation"] = shot[4] if shot.size() > 4 else ArmBeam.ORIENT_FLAT
		ds.session.adopt_frame_document(dict, true, "material")
		ds.open_part_sheet("frame", shot[2])
		for i in 40:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot[3]])
		print("saved ", shot[3])
	quit()
