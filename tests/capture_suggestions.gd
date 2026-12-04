extends SceneTree
## Dev tool: photographs the suggestion card (list, preview, after apply) on the X8 under a 22 kg payload.
##   HOME=<scratch> godot --path . --script res://tests/capture_suggestions.gd -- <outdir>
## Needs a real window.
func _shot(path: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	var shell := DesignApp.new()
	root.add_child(shell)
	for i in 4: await process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("heavy_lift_x8")
	shell.class_picker.choose()
	for i in 40: await process_frame
	var ds: DesignSpace = shell.design_space
	ds.session.set_payload({"kind": "payload_custom", "mass_g": 22000.0})
	for i in 30: await process_frame
	var pin := {}
	for p in ds.warning_pins:
		if String(p["warning"]) == "current_limit": pin = p
	ds.open_warning([String(pin["id"])])
	for i in 20: await process_frame
	await _shot(out + "/1_warning_suggestions.png")
	ds.suggestion_card.make_it_work(0)
	for i in 10: await process_frame
	await _shot(out + "/2_preview.png")
	ds.suggestion_card.confirm()
	for i in 40: await process_frame
	await _shot(out + "/3_applied.png")
	ds.select("part/motor/FL")
	for i in 20: await process_frame
	ds.suggestion_card.compute()
	for i in 20: await process_frame
	await _shot(out + "/4_part_selected.png")
	if shell.container != null and shell.container.path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(shell.container.path))
	quit()
