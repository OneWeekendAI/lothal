class_name TestUiOverlap
extends RefCounted
## The Design Space HUD overlaps nothing, at three real window sizes (headless, over the REAL scene tree: a DesignApp
## in the root window, laid out by the engine, not a model of it).
##
## Found in screenshots (heavy-lift-handover to-do 3): the open parts shelf sat over the 3D drone, and the "Untitled"
## project title sat over "< Classes". Two causes, both measured here and not guessed:
##  - the shelf was framed against `PartsShelf.WIDTH` (240) but one unwrapped note label made it 290 wide;
##  - the file row started at x=150 while the "Classes" button runs 148..256.
##
## ## The checks that could have passed while proving nothing
## - Rects come from `get_global_rect()` after real frames, never from the constants the layout is built from.
## - The detector is proven first: two rects known to overlap are flagged, a pair known apart is not.
## - The window sizes are real (`root.size`), so the stretch (canvas_items, expand) turns them into the virtual sizes
##   the HUD is actually laid out in; 1024x600 is the window's minimum.
## - One test per (size, pair), so a failure count means something.

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 600)]
const CLASS_ID := "five_inch"


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	results.append_array(_detector_cases())
	for sz in SIZES:
		results.append_array(await _one_size(tree, sz))
	tree.root.size = Vector2i(1280, 720)
	return results


static func _detector_cases() -> Array:
	var a := Rect2(0, 0, 100, 20)
	return [
		TestResult.new("overlap detector: 150..270 over 148..256 is flagged", _hit(Rect2(150, 26, 120, 20), Rect2(148, 20, 108, 36)), ""),
		TestResult.new("overlap detector: 268.. beside ..256 is not flagged", not _hit(Rect2(268, 26, 120, 20), Rect2(148, 20, 108, 36)), ""),
		TestResult.new("overlap detector: touching edges are not an overlap", not _hit(a, Rect2(100, 0, 50, 20)), ""),
		TestResult.new("overlap detector: an empty rect never overlaps", not _hit(a, Rect2(10, 5, 0, 0)), ""),
	]


## Intersection with real area (touching edges and empty rects do not count).
static func _hit(a: Rect2, b: Rect2) -> bool:
	if a.size.x <= 0.0 or a.size.y <= 0.0 or b.size.x <= 0.0 or b.size.y <= 0.0:
		return false
	var i := a.intersection(b)
	return i.size.x > 0.5 and i.size.y > 0.5


static func _one_size(tree: SceneTree, sz: Vector2i) -> Array:
	var out: Array = []
	tree.root.size = sz
	await tree.process_frame
	var shell := DesignApp.new()
	tree.root.add_child(shell)
	for i in 4:
		await tree.process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(CLASS_ID)
	shell.class_picker.choose()
	for i in 20:
		await tree.process_frame
	var ds: DesignSpace = shell.design_space
	# The worst case for width: the shelf open with the battery and motor lists expanded (chips, notes, cards).
	ds.shelf.set_open(true)
	for cat in ["battery", "motor"]:
		ds.shelf.toggle_category(cat)
	ds.go_home()
	for i in 12:
		await tree.process_frame
	ds.rig.snap()
	await tree.process_frame

	var tag := "%dx%d" % [sz.x, sz.y]
	var items := {
		"Projects": ds.projects_button, "Classes": ds.back_button, "title": ds.file_bar.name_label,
		"Fly it": ds.file_bar.fly_button, "menu": ds.file_bar.menu_button, "status": ds.file_bar.status_label,
		"parts shelf": ds.shelf, "Home": ds.home_button, "eye": ds.labels_button, "readouts": ds.panel,
	}
	if ds.file_bar.identity_button.visible:
		items["identity chip"] = ds.file_bar.identity_button
	var names: Array = items.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Control = items[names[i]]
			var b: Control = items[names[j]]
			if not (a.is_visible_in_tree() and b.is_visible_in_tree()):
				continue
			out.append(TestResult.new("%s: %s does not overlap %s" % [tag, names[i], names[j]],
				not _hit(a.get_global_rect(), b.get_global_rect()), "%s vs %s" % [a.get_global_rect(), b.get_global_rect()]))
	var drone := ds.drone_screen_rect()
	for n in ["parts shelf", "readouts", "Classes", "Projects", "title", "Fly it", "Home", "eye"]:
		var c: Control = items[n]
		out.append(TestResult.new("%s: the 3D drone does not overlap %s" % [tag, n],
			not _hit(drone, c.get_global_rect()), "drone %s vs %s" % [drone, c.get_global_rect()]))
	out.append(TestResult.new("%s: the shelf is inside the window" % tag,
		Rect2(Vector2.ZERO, ds.size).encloses(ds.shelf.get_global_rect()), "%s in %s" % [ds.shelf.get_global_rect(), ds.size]))
	if shell.container != null and shell.container.path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(shell.container.path))
	shell.queue_free()
	await tree.process_frame
	return out
