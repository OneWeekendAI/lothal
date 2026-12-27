extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the Tests tab's real tests block (item 20) in the REAL app window, with two results saved on the
## stock 5" (a 100 g tip hang read 0.030 mm on a dial gauge, and the frame weighed 118 g), then the form showing the tip stiffness guide.
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_real_tests.gd -- <dir>
## Writes <dir>/form.png (the guide), <dir>/entry.png (the filled form) and <dir>/results.png (the saved results, one opened).
## Needs a real window, never --headless. Typing is synthetic (set_input), no export or file dialog is touched.

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _scroll_to(tab: FrameTestsTab, node: Control) -> void:
	var sc := tab.get_node("Scroll") as ScrollContainer
	for i in 4:
		await process_frame
	sc.scroll_vertical = int(node.global_position.y - sc.global_position.y + sc.scroll_vertical) - 8


func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var size := Vector2i(1280, 800)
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
	ds.open_part_sheet("frame", "tests")
	var tab := ds.part_sheet.tab("tests") as FrameTestsTab
	for i in 20:
		await process_frame
	var block := tab.real_block
	block.select_kind(RealTests.KIND_FRAME_MASS)
	block.set_input("mass", "118")
	block.set_input("scale_step", "1")
	block.date_input.text = "2026-12-23"
	block.conditions_input.text = "bare frame, kitchen scale"
	print("save mass ", block.save())
	block.select_kind(RealTests.KIND_TIP_STIFFNESS)
	for k in {"hang_mass": "100", "mass_step": "1", "deflection": "0.03", "deflection_step": "0.01"}.keys():
		block.set_input(k, {"hang_mass": "100", "mass_step": "1", "deflection": "0.03", "deflection_step": "0.01"}[k])
	block.date_input.text = "2026-12-24"
	block.conditions_input.text = "bench, body plates clamped, 21 C"
	print("save stiffness ", block.save())
	# The form again, filled, so the guide and the comparison are on screen together.
	for k in {"hang_mass": "100", "mass_step": "1", "deflection": "0.03", "deflection_step": "0.01"}.keys():
		block.set_input(k, {"hang_mass": "100", "mass_step": "1", "deflection": "0.03", "deflection_step": "0.01"}[k])
	await _scroll_to(tab, block)
	await _shot(out + "/form.png")
	await _scroll_to(tab, block.form)
	await _shot(out + "/entry.png")
	var heading := block.records_box
	await _scroll_to(tab, block.facts)
	if not block.record_rows.is_empty():
		(block.record_rows[0]["notice"] as Notice).set_expanded(true)
	await _shot(out + "/results.png")
	print("rows ", block.record_rows.size(), " ", heading != null)
	quit()
