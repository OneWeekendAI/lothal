extends RefCounted
## Dev tool, not a test: sizes a capture script's window. `logical` is the size the app lays out at; with
## LOTHAL_CAPTURE_SCALE=2 in the environment the window is twice that in pixels and the root draws at exactly 2x
## (content_scale_size pinned to `logical`), so a 1280x800 shot saves as a sharp 2560x1600 PNG with the same layout.
## Without the variable it does what the scripts always did: window and root at `logical`.


static func factor() -> int:
	return maxi(1, int(OS.get_environment("LOTHAL_CAPTURE_SCALE")))


static func apply(root: Window, logical: Vector2i) -> void:
	var k := factor()
	DisplayServer.window_set_size(logical * k)
	root.size = logical * k
	if k > 1:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		root.content_scale_size = logical
		root.content_scale_factor = 1.0
