extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the Build tab's care block (item 21) in the REAL app window at 1024x600, on the stock 5" with a
## 5 m/s nose crash and one flight entered.
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_care.gd -- <dir> [WxH, default 1024x600]
## Writes <dir>/care_inspection.png, <dir>/care_crash.png and <dir>/care_spares.png.
## Needs a real window, never --headless. Typing is synthetic (the block's own setters), no export or file dialog is touched.

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _scroll_to(tab: FrameBuildTab, node: Control) -> void:
	var sc := tab.get_node("Scroll") as ScrollContainer
	for i in 4:
		await process_frame
	sc.scroll_vertical = int(node.global_position.y - sc.global_position.y + sc.scroll_vertical) - 8


func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var wh := String(OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "1024x600").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(out)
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
	ds.open_part_sheet("frame", "build")
	var tab := ds.part_sheet.tab("build") as FrameBuildTab
	for i in 20:
		await process_frame
	var b := tab.care_block
	b.date_input.text = "2026-12-24"
	b.select_case(CrashCases.NOSE)
	b.set_speed("5")
	b.hit_input.text = "a fence post"
	b.damaged_input.text = "front left arm, one prop"
	print("save crash ", b.save_crash())
	b.set_speed("5")
	await _scroll_to(tab, b.preview_box)
	await _shot(out + "/care_crash.png")
	b.f_date.text = "2026-12-24"
	b.f_minutes.text = "6"
	b.f_where.text = "the field"
	print("save flight ", b.save_flight())
	(b.ticks["arm_visual"] as CheckBox).button_pressed = true
	await _scroll_to(tab, b.checklist_box)
	await _shot(out + "/care_inspection.png")
	await _scroll_to(tab, b.rank_note)
	await _shot(out + "/care_spares.png")
	print("crashes ", b.crash_rows.size(), " spares ", b.spare_rows.size())
	quit()
