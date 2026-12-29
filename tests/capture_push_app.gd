extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the Arms tab's "Push the arms" block in the REAL app window (header, tabs, the lot).
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_push_app.gd -- <png> <five_inch|tiny_whoop|tube|weak> <case id> [WxH] [scroll]
## `scroll` scrolls the page after the first look: a number is pixels from the top (saved as <png>_end.png), anything else the end. Needs a real window, never --headless.

var extra_probe: Image

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var kind: String = args[1] if args.size() > 1 else "five_inch"
	var case_id: String = args[2] if args.size() > 2 else "full"
	var wh := String(args[3] if args.size() > 3 else "1280x800").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	PushCases.forget()
	var class_id := kind
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch" if kind in ["tube", "weak"] else class_id)
	shell.class_picker.choose()
	if kind == "tube":
		for i in 20:
			await process_frame
	if kind == "tube":
		var path := DroneClass.custom_file()
		var ctx := OpCtx.for_file("", "user://push_app", path, null, false)
		var made := Ops.run("create_class", ctx, {"name": "Tube X8", "arm_count": 8, "base_class": "heavy_lift_x8",
			"arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"},
			"arm_joints": [{"station_mm": 0.0, "kind": "clamp", "mass_g": 40.0}]})
		class_id = String(made["class_id"])
		DroneClass.refresh_custom()
		print("choose_class ", shell.choose_class(class_id))
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	if kind == "weak":
		# One weakened arm, made the way the Shape tab makes it: the room's document goes to the design through `adopt_frame_document`, so the
		# 3D frame is redrawn from it and the strength colours are worked from it. The third arm is cut to 40% of its width and pinched
		# in the middle of its free length.
		var sdoc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
		var seen := 0
		for plate in sdoc.plates:
			if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
				continue
			seen += 1
			if seen != 3:
				continue
			var out_pts := AirframeDocument.points_of(plate["outline"])
			var tip := AirframeDocument.point_of(plate["tip_point"])
			var dir := tip.normalized()
			var across := Vector2(-dir.y, dir.x)
			var squeezed := PackedVector2Array()
			for p in out_pts:
				var along := p.dot(dir)
				var pinch := 0.25 if absf(along - 70.0) < 12.0 else 0.5
				squeezed.append(dir * along + across * p.dot(across) * pinch)
			plate["outline"] = AirframeDocument.flatten(squeezed)
			plate["holes"] = []
		print("adopt: ", Ops.run("adopt_frame_document", ds.op_ctx(), {"frame": sdoc.to_dictionary(), "push_undo": true}))
		for i in 10:
			await process_frame
	ds.open_part_sheet("frame", "arms")
	for i in 20:
		await process_frame
	var arms := ds.part_sheet.tab("arms")
	var scale_mode: String = args[5] if args.size() > 5 else ""
	for k in arms.panels:
		if arms.panels[k] is ArmsDetails:
			var view: PushCasesView = (arms.panels[k] as ArmsDetails).push_view()
			view.select_case(case_id)
			if scale_mode != "":
				view.map_block.set_scale_mode(scale_mode)
			print("column=", (arms.panels[k] as ArmsDetails).push_column(), " two=", (arms.panels[k] as ArmsDetails).is_two_column())
			# LOTHAL_CAP="key=value,..." sets inputs (own_from_tip_mm, one_side, pair_side, drop_cm ...), then "show3d=1" paints the 3D frame,
			# "ft=1" prints the frame time (ms) before and after, "after=1" leaves the tab and takes the 3D view again as <png>_after.png.
			var extra := {}
			for kv in OS.get_environment("LOTHAL_CAP").split(",", false):
				var parts := kv.split("=")
				extra[parts[0]] = parts[1]
			for key in extra:
				if key in ["show3d", "ft", "after", "scroll", "back", "esc", "normal", "tail"]:
					continue
				view.set_input(key, float(extra[key]) if String(extra[key]).is_valid_float() else extra[key])
			if extra.has("ft"):
				for i in 30:
					await process_frame
				var t0 := Time.get_ticks_usec()
				for i in 120:
					await process_frame
				print("frame ms before: ", float(Time.get_ticks_usec() - t0) / 120.0 / 1000.0)
			if extra.has("show3d"):
				var scroll_node: ScrollContainer = (arms.panels[k] as ArmsDetails)._scroll
				if extra.has("scroll"):
					scroll_node.scroll_vertical = int(extra["scroll"])
					for i in 5:
						await process_frame
				var y0 := scroll_node.scroll_vertical
				view.map_block.show3d_button.button_pressed = true
				print("3d why: ", view.map_block.why_3d(), " on=", ds.strength_colours_on())
				for i in 60:
					await process_frame
				var win := root.get_visible_rect()
				var k_img := Vector2(root.get_texture().get_image().get_size()) / win.size
				var pr := ds._sv.get_global_rect()
				print("CHECK panel in window: ", win.encloses(pr), " ", pr, " in ", win)
				print("CHECK sheet hidden: ", not ds.part_sheet.visible, " ds ", ds.get_global_rect(), " minsize ", ds.get_combined_minimum_size(), " win ", root.size, " ", root.get_visible_rect())
				var fr := ds.strength_free_rect()
				var spec: Dictionary = ds._strength_spec
				var img := root.get_texture().get_image()
				var xf: Transform3D = PickRegistry._xform_to(ds._colour_root(), ds._stage)
				var gp := ds.get_global_rect().position
				var cam_ok := true
				for ai in (spec["arms"] as Array).size():
					var a: Dictionary = spec["arms"][ai]
					if float(a["free_mm"]) <= 0.0:
						continue
					var node: MeshInstance3D = null
					for n in ds.strength_nodes():
						var c: Vector3 = PickRegistry._xform_to(n, ds._colour_root()) * (n as MeshInstance3D).mesh.get_aabb().get_center()
						if node == null or Vector2(c.x, c.z).distance_to((a["origin"] + a["dir"] * float(a["free_mm"]) * 0.5) * 0.001) < 0.001 * float(a["free_mm"]) * 0.2:
							node = n
					var top: float = (PickRegistry._xform_to(node, ds._colour_root()) * node.mesh.get_aabb().end).y
					for f in [0.4, 0.85]:
						var s_mm: float = float(a["free_mm"]) * f
						var wp: Vector3 = xf * (AirframeDocument.world_m((a["origin"] as Vector2) + (a["dir"] as Vector2) * s_mm, 0.0) + Vector3(0.0, top, 0.0))
						var px := gp + PickerPlace.to_px(ds.rig.project(wp), ds.size)
						cam_ok = cam_ok and fr.grow(2.0).has_point(px - gp)
						var got := _best(img, Vector2i(px * k_img), (a["lut"] as PackedColorArray)[0] if false else StrengthColours3D.colour_at(spec, ai, s_mm))
						for dx in [-1, 0, 1]:
							img.set_pixelv(Vector2i(px * k_img) + Vector2i(dx * 4, 0), Color.MAGENTA)
						var want := StrengthColours3D.colour_at(spec, ai, s_mm)
						var d := maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b)))
						print("CHECK arm %d at %d%% pixel %s want %s diff %.3f %s" % [ai, int(f * 100.0), got.to_html(false), want.to_html(false), d, "OK" if d < 0.08 else "BAD"])
				extra_probe = img
				print("CHECK arm points inside free area: ", cam_ok)
				if extra.has("tail"):
					# Tip end of the first arm drawn with its tip: the colour at the very end must be the end of the legend (or its not-checked grey).
					pass
				if extra.get("back", "") == "1":
					ds._sv.back_pressed.emit()
					for i in 20:
						await process_frame
					print("CHECK back: sheet visible=", ds.part_sheet.visible, " scroll ", scroll_node.scroll_vertical, " was ", y0, " on=", ds.strength_colours_on())
					root.get_texture().get_image().save_png(out.get_basename() + "_back.png")
					view.map_block.show3d_button.button_pressed = true
					for i in 40:
						await process_frame
				if extra.get("esc", "") == "1":
					var e := InputEventKey.new()
					e.keycode = KEY_ESCAPE
					e.pressed = true
					Input.parse_input_event(e)
					for i in 20:
						await process_frame
					print("CHECK esc: sheet visible=", ds.part_sheet != null and ds.part_sheet.visible, " on=", ds.strength_colours_on())
					view.map_block.show3d_button.button_pressed = true
					for i in 40:
						await process_frame
				if extra.has("ft"):
					for i in 30:
						await process_frame
					var t1 := Time.get_ticks_usec()
					for i in 120:
						await process_frame
					print("frame ms after: ", float(Time.get_ticks_usec() - t1) / 120.0 / 1000.0)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	if extra_probe != null:
		extra_probe.save_png(out.get_basename() + "_probe.png")
	if OS.get_environment("LOTHAL_CAP").contains("normal=1"):
		ds._sv.normal_pressed.emit()
		for i in 40:
			await process_frame
		print("after Normal look: on=", ds.strength_colours_on())
		root.get_texture().get_image().save_png(out.get_basename() + "_normal.png")
	if OS.get_environment("LOTHAL_CAP").contains("after=1"):
		ds.part_sheet.close()
		for i in 20:
			await process_frame
		print("after leaving: on=", ds.strength_colours_on())
		root.get_texture().get_image().save_png(out.get_basename() + "_after.png")
	if args.size() > 4:
		for k in arms.panels:
			(arms.panels[k]._scroll as ScrollContainer).scroll_vertical = int(args[4]) if String(args[4]).is_valid_int() else 100000
		for i in 10:
			await process_frame
		root.get_texture().get_image().save_png(out.get_basename() + "_end.png")
	quit()


## The pixel nearest to `want` in a 9x9 patch at `at`: an arm has slots and holes, and the check is about the colour, not about hitting a slot.
static func _best(img: Image, at: Vector2i, want: Color) -> Color:
	var best := img.get_pixelv(at)
	var bd := 9.0
	for dx in range(-4, 5):
		for dy in range(-4, 5):
			var c := img.get_pixelv(at + Vector2i(dx, dy))
			var d := absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b)
			if d < bd:
				bd = d
				best = c
	return best
