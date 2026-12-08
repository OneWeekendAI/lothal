extends SceneTree
## Dev tool, not a test: the Design Space's labels on one class: callouts at home, a hover tag, the arm close-up, the Arms tab.
##   HOME=<scratch> godot --path . --script res://tests/capture_design_labels.gd -- <out_dir> <x6_tube|class id>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var which := String(args[1])
	var out := "%s/%s" % [args[0], which]
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	var class_id := which
	if which == "x6_tube":
		var sec := {"kind": "round_tube", "od_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0, "material_id": "carbon_roll_wrapped_uni_tube"}
		class_id = String(Ops.run("create_class", OpCtx.for_file("", "user://label_shots", CustomParts.SAVE_PATH, null, false), {"name": "Heavy Lift X6",
			"arm_count": 6, "arm_mm": 800.0, "base_class": "heavy_lift_x4", "max_prop_inches": 30.0, "motor_mount": "50x50", "arm_section": sec,
			"arm_hub": {"plates": {"count": 2, "radius_mm": 200.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
				"standoffs": {"count": 12, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 100.0, "material_id": "carbon_3k_twill_0_90"}}})["class_id"])
	var shell := DesignApp.new()
	root.add_child(shell)
	await _wait(4)
	shell._on_project_action("new")
	shell.class_picker.show_class(class_id)
	shell.class_picker.choose()
	await _wait(60)
	var ds: DesignSpace = shell.design_space
	ds.note_input()
	ds.update_callouts()
	await _wait(5)
	_save(out + "_callouts.png")
	# A generated frame (tube arms, custom classes) names its motors M1.., a class model by corner.
	var hover := ""
	for nm in ["M6", "FL", "M4", "M1"]:
		var box := ds.picks.box_of("part/motor/" + nm)
		if box.size != Vector3.ZERO:
			var ndc := ds.rig.project(box.get_center())
			hover = ds.hover_at(ndc, PickerPlace.to_px(ndc, ds.size))
			if hover != "":
				break
	print("HOVER %s: %s" % [which, hover if hover != "" else "NOTHING UNDER THE POINTER"])
	ds.note_input()
	await _wait(3)
	_save(out + "_hover.png")
	ds.hover_at(Vector2(5, 5))
	# Double-click the first place on an arm, out from the middle towards a motor.
	var closed := ""
	for nm in ["M3", "BR", "M1", "M2"]:
		var tip := ds.picks.box_of("part/motor/" + nm)
		var arm := ds.picks.box_of("frame/arm/" + nm)
		var y := arm.get_center().y if arm.size != Vector3.ZERO else tip.position.y
		for k in (range(30, 85, 2) if tip.size != Vector3.ZERO else []):
			var ndc := ds.rig.project(Vector3(tip.get_center().x * k / 100.0, y, tip.get_center().z * k / 100.0))
			var under := String(ds.pick(ndc).get("address", ""))
			if under.begins_with("frame/arm"):
				ds.frame_at(ndc)
				closed = under
				break
		if closed != "":
			break
	print("CLOSE-UP %s: %s" % [which, closed if closed != "" else "NO ARM FOUND"])
	await _wait(90)
	_save(out + "_arm_closeup.png")
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var frame: Dictionary = ds._catalog.get_part(String(ds.session.selection["frame"]))
	var build := ds.session.build(ds._catalog)
	shell.queue_free()
	var panel := ArmsDetails.new()
	panel.theme = LothalTheme.get_theme()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	panel.render(AirframeDocument.from_catalog_frame(frame))
	panel.render_tube(frame, build)
	await _wait(20)
	_save(out + "_arms_tab.png")
	quit()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _save(path: String) -> void:
	root.get_texture().get_image().save_png(path)
