extends SceneTree
## Dev tool, not a test: photographs the frame sheet's Tests tab in the REAL app window (header, tabs, the lot).
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_frame_tests.gd -- <png> <five_inch|tiny_whoop|tube|bad|seven|heavy_lift_x8> [WxH] [scroll px|end] [open row id]
## `bad` is the 5 inch with one arm made thin and a pull typed, so a row fails. Needs a real window, never --headless.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var kind: String = args[1] if args.size() > 1 else "five_inch"
	var wh := String(args[2] if args.size() > 2 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	PushCases.forget()
	var class_id := "five_inch" if kind in ["bad", "tube", "nomotor", "wrongmotor", "moved", "several", "seven"] else kind
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(class_id)
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	if kind == "tube":
		var path := DroneClass.custom_file()
		var ctx := OpCtx.for_file("", "user://push_app", path, null, false)
		var made := Ops.run("create_class", ctx, {"name": "Tube X8", "arm_count": 8, "base_class": "heavy_lift_x8",
			"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
			"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}]})
		class_id = String(made["class_id"])
		DroneClass.refresh_custom()
		print("choose_class ", shell.choose_class(class_id), " ", class_id)
		for i in 40:
			await process_frame
	var ds: DesignSpace = shell.design_space
	if kind == "bad":
		for i in ds.session.frame_document().plates.size():
			if str(ds.session.frame_document().plates[i].get("role", "")) == AirframeDocument.ROLE_ARM:
				ds.session.set_plate_thickness(i, 1.0)
				ds.session.set_arm_width(i, 0.7)
				break
		PushCases.remember("case", PushCases.PULL)
		PushCases.remember("pull_g", 40.0)
	if kind == "nomotor":
		ds.session.remove("motor")
	if kind == "wrongmotor":
		for m in ds._catalog.list_category("motor"):
			if str(m.get("mount_pattern", "")) != "" and str(m.get("mount_pattern", "")) != str(ds._catalog.get_part(str(ds.session.selection["frame"]))["specs"].get("motor_mount", "")):
				ds.session.set_part("motor", str(m["part_id"]))
				break
	if kind == "moved":
		for p in ds._catalog.list_category("propeller"):
			if absf(float(p.get("specs", {}).get("diameter_inches", 0.0)) - 4.0) < 0.01:
				ds.session.set_part("propeller", str(p["part_id"]))
				break
		var d := ds.session.frame_document().to_dictionary()
		d["motors"][1]["position_mm"] = [float(d["motors"][0]["position_mm"][0]) + 20.0, float(d["motors"][0]["position_mm"][1])]
		print("adopt ", ds.session.adopt_frame_document(d))
	if kind == "seven":
		for p in ds._catalog.list_category("propeller"):
			if absf(float(p.get("specs", {}).get("diameter_inches", 0.0)) - 7.0) < 0.01:
				ds.session.set_part("propeller", str(p["part_id"]))
				break
	if kind == "several":
		ds.session.set_part("battery", "battery_6s_4000_liion")
	var t0 := Time.get_ticks_usec()
	ds.open_part_sheet("frame", "tests")
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	print("open_ms=", float(Time.get_ticks_usec() - t0) / 1000.0, " computes=", tab.computes, " summary=", tab.summary_label.text)
	for i in 30:
		await process_frame
	if args.size() > 4:
		tab.open_row(String(args[4]))
		for i in 6:
			await process_frame
	var scroll_arg := String(args[3]) if args.size() > 3 else ""
	if scroll_arg != "":
		var sc := tab.get_node("Scroll") as ScrollContainer
		sc.scroll_vertical = int(scroll_arg) if scroll_arg.is_valid_int() else 100000
		for i in 10:
			await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out, " tab buttons:", ds.part_sheet.tab_ids())
	quit()
