extends SceneTree
const CaptureScale := preload("res://tests/capture_scale.gd")
## Dev tool, not a test: photographs the frame sheet's Rules tab (item 22) in the REAL app window at 1024x600: the stock 5" in India,
## its page list, the UK, and the 3" cinewhoop crossing 250 g when the 8 g camera is fitted (the tab's note and the file bar's).
##   HOME=<scratch> XDG_DATA_HOME=<scratch> godot --path . --script res://tests/capture_weight_rules.gd -- <dir> [WxH, default 1024x600]
## Needs a real window, never --headless. Choices are the tab's own setters; no link is opened, no export or file dialog is touched.

func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _scroll_to(tab: FrameRulesTab, node: Control) -> void:
	var sc := tab.get_node("Scroll") as ScrollContainer
	for i in 4:
		await process_frame
	sc.scroll_vertical = int(node.global_position.y - sc.global_position.y + sc.scroll_vertical) - 8


func _open(shell: DesignApp, cls: String) -> FrameRulesTab:
	shell._on_project_action("new")
	shell.class_picker.show_class(cls)
	shell.class_picker.choose()
	for i in 40:
		await process_frame
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("frame", "rules")
	for i in 20:
		await process_frame
	return ds.part_sheet.tab("rules") as FrameRulesTab


func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var wh := String(OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "1024x600").split("x")
	var size := Vector2i(int(wh[0]), int(wh[1]))
	CaptureScale.apply(root, size)
	DirAccess.make_dir_recursive_absolute(out)
	WeightRules.save_jurisdiction("IN")
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4:
		await process_frame
	var tab: FrameRulesTab = await _open(shell, "five_inch")
	await _shot(out + "/rules_5in_india.png")
	await _scroll_to(tab, tab.needs_box)
	await _shot(out + "/rules_5in_india_needs.png")
	await _scroll_to(tab, tab.source_box)
	await _shot(out + "/rules_5in_india_pages.png")
	tab.choose("UK")
	await _scroll_to(tab, tab.class_label)
	await _shot(out + "/rules_5in_uk.png")
	tab.choose("IN")
	var cw: FrameRulesTab = await _open(shell, "cinewhoop_3")
	shell.design_space.session.set_part("camera", "cam_micro_analog")
	for i in 4:
		await process_frame
	await _shot(out + "/rules_cinewhoop_crossing.png")
	print("note ", shell.design_space.weight_note.left(120))
	print("class ", cw.class_label.text, " mass ", cw.mass_label.text.left(40))
	quit()
