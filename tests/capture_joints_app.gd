extends SceneTree
## Dev tool, not a test: photographs "Bolts and holes" (frame work item 6) in the REAL app window. Needs a real window, never --headless.
##   HOME=<scratch> godot --path . --script res://tests/capture_joints_app.gd -- <png base> <five_inch|tube> <case id> [WxH]
## LOTHAL_CAP="add=1,weak=1,thin=<mm of the bolted plate>,open=<index>,shots=shape;map;rows;open;3d" : add presses "Add arm bolts" (the real button), weak moves every arm bolt to within 2.4 mm of
## its arm's edge (an edit made the way the Shape tab makes one), open opens that joint's row, shots names what to photograph.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var base: String = args[0]
	var kind: String = args[1] if args.size() > 1 else "five_inch"
	var case_id: String = args[2] if args.size() > 2 else "full"
	var wh := String(args[3] if args.size() > 3 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(base.get_base_dir())
	var cap := {}
	for kv in OS.get_environment("LOTHAL_CAP").split(",", false):
		var parts := kv.split("=")
		cap[parts[0]] = parts[1]
	var shots := String(cap.get("shots", "rows")).split(";", false)
	PushCases.forget()
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	if kind == "tube":
		for i in 20:
			await process_frame
		var path := DroneClass.custom_file()
		var ctx := OpCtx.for_file("", "user://joints_app", path, null, false)
		var made := Ops.run("create_class", ctx, {"name": "Tube X8", "arm_count": 8, "base_class": "heavy_lift_x8",
			"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
			"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}]})
		DroneClass.refresh_custom()
		shell.choose_class(String(made["class_id"]))
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "arms")
	for i in 20:
		await process_frame
	var arms := ds.part_sheet.tab("arms")
	var details: ArmsDetails = arms.panels["arms"]
	var view: PushCasesView = details.push_view()
	view.select_case(case_id)
	for i in 10:
		await process_frame
	if cap.has("add"):
		view.joints_block.add_button.pressed.emit()
		for i in 20:
			await process_frame
		print("added: ", view.joints_block.result_text().substr(0, 120))
	if cap.has("weak"):
		var doc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
		for j in JointStrength.find(doc)["joints"]:
			if str(j["kind"]) != JointStrength.KIND_ARM:
				continue
			for b in j["bolts"]:
				var at: Vector2 = b["centre"]
				var arm: Dictionary = doc.plates[int(b["plates"][0])]
				var dir: Vector2 = ((j["tip"] as Vector2) - (j["root"] as Vector2)).normalized()
				var across := Vector2(-dir.y, dir.x)
				var reach := JointStrength.ray_to_edge(arm, at, across)
				var shift := across * (reach - 2.4)
				for pi in b["plates"]:
					var plate: Dictionary = doc.plates[int(pi)]
					var holes: Array = plate["holes"]
					for hi in holes.size():
						var pts := AirframeDocument.points_of(holes[hi])
						if PolygonProps.centroid(pts).distance_to(at) < 0.3:
							for q in pts.size():
								pts[q] += shift
							holes[hi] = AirframeDocument.flatten(pts)
		if cap.has("thin"):
			# The plate the arms are bolted to made thin (the Numbers/Shape thickness edit): arm bolts bear on it.
			for pl in doc.plates:
				if str(pl["role"]) == AirframeDocument.ROLE_BOTTOM:
					pl["thickness_mm"] = float(cap["thin"])
		JointStrength.sync_arm_bolt_screws(doc)
		print("adopt: ", Ops.run("adopt_frame_document", ds.op_ctx(), {"frame": doc.to_dictionary(), "push_undo": true})["ok"])
		for i in 20:
			await process_frame
	if cap.has("open"):
		var rws := view.joints_block.rows()
		if not rws.is_empty():
			view.joints_block.open_row(str(rws[int(cap["open"])]["joint"]))
	for i in 10:
		await process_frame
	for r in view.joints_block.rows():
		print("ROW ", JointRings.title_of(r), " | ", JointsBlock.summary_of(r, false), " | colour ", JointRings.colour_of(r).to_html(false))
	print("FIRST ", view.joints_block.first_to_break().get("text", "none"))
	var scroll_node: ScrollContainer = details._scroll
	for s in shots:
		match s:
			"shape":
				ds.open_part_sheet("frame", "shape")
				for i in 40:
					await process_frame
				root.get_texture().get_image().save_png(base + "_shape.png")
				ds.open_part_sheet("frame", "arms")
				for i in 20:
					await process_frame
				arms = ds.part_sheet.tab("arms")
				details = arms.panels["arms"]
				view = details.push_view()
				scroll_node = details._scroll
				if cap.has("open") and not view.joints_block.rows().is_empty():
					view.joints_block.open_row(str(view.joints_block.rows()[int(cap["open"])]["joint"]))
				for i in 10:
					await process_frame
			"map":
				details.scroll_to_control(view.map_block)
				for i in 8:
					await process_frame
				root.get_texture().get_image().save_png(base + "_map.png")
			"rows", "open":
				details.scroll_to_control(view.joints_block)
				for i in 8:
					await process_frame
				scroll_node.scroll_vertical = int(view.joints_block.get_global_rect().position.y - scroll_node.get_global_rect().position.y + scroll_node.scroll_vertical) - 6
				for i in 8:
					await process_frame
				root.get_texture().get_image().save_png(base + "_" + s + ".png")
			"3d":
				view.map_block.show3d_button.button_pressed = true
				for i in 60:
					await process_frame
				print("3d why: ", view.map_block.why_3d(), " rings ", ds.strength_rings().size())
				root.get_texture().get_image().save_png(base + "_3d.png")
				ds._sv.back_pressed.emit()
				for i in 20:
					await process_frame
	quit()
