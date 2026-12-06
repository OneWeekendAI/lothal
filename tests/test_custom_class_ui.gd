class_name TestCustomClassUi
extends RefCounted
## Custom classes, the screen half: nothing overlaps on the class picker or the class editor at 1280x720 (and the other
## window sizes), over the REAL scene tree (rects from get_global_rect() after frames, never from the layout constants);
## the weight ring's number fits its ring on the biggest aircraft. Spec: CUSTOM_CLASS_SPEC.md.
##
## The detector is the one tests/test_ui_overlap.gd proves first. Windowed screenshots are tests/capture_custom_class.gd.

## The layout sizes the app really lays out in. The window stretches canvas_items (expand) over a 1280x720 design size, so a
## 1920x1080 window is laid out at 1280x720, and the 1024x600 minimum window at 1280x750. A SubViewport of exactly that
## size stands in for the window: headless, `root.size` is clamped to 64x64 and says nothing about the layout.
const SIZES := [Vector2i(1280, 720), Vector2i(1280, 750), Vector2i(1440, 720)]
const DIR := "user://test_custom_class_ui"


static func run(tree: SceneTree) -> Array:
	var r: Array = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	r.append_array(_weight_ring())
	var saved_path := DroneClass.custom_file()
	var path := "%s/parts.json" % DIR
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var made := Ops.run("create_class", OpCtx.for_file("", DIR, path, null, false),
		{"name": "Overlap Hex", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 5.1, "mass_g": 140.0, "use": "A long line of use text so the row is as wide as it will get"})
	for sz in SIZES:
		r.append_array(await _picker_at(tree, sz, String(made["class_id"])))
		r.append_array(await _editor_at(tree, sz, String(made["class_id"])))
	DroneClass.use_file(saved_path)
	return r


static func _weight_ring() -> Array:
	var r: Array = []
	var x8 := DesignSession.default_for_class("heavy_lift_x8")
	var catalog := PartsCatalog.load_default()
	var auw := float(x8.readouts(catalog)["auw_g"])
	var text := DesignSpace.format_readout("auw_g", {"auw_g": auw})
	var inner := ReadoutGauge.RING_PX - 2.0 * ReadoutGauge.RING_W
	var font: Font = LothalTheme.get_theme().default_font   # the app's own font: the fallback font is narrower and hid the overflow
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LothalTheme.FONT_SIZE_SMALL).x
	r.append(TestResult.new("weight ring: the X8 (%.1f g) is written in kg" % auw, auw > 10000.0 and text.ends_with(" kg") and text == "%.1f kg" % (auw / 1000.0), text))
	r.append(TestResult.new("weight ring: the X8's text fits inside the ring (%.0f px of %.0f)" % [width, inner], width <= inner, text))
	# The old text was longer, so in ANY font it measures wider than the new one. (It used to be compared
	# with the ring itself, which only holds for the app's font as the Mac renders it: Windows renders it
	# narrower and the old text happened to fit.)
	var old := font.get_string_size("%.1f g" % auw, HORIZONTAL_ALIGNMENT_LEFT, -1, LothalTheme.FONT_SIZE_SMALL).x
	r.append(TestResult.new("weight ring: the check can fail (the old %.1f g text was %.0f px, wider than the %.0f px kg text)" % [auw, old, width], old > width, ""))
	for g in [20.0, 249.0, 725.3, 2492.0, 9999.9]:
		var t := DesignSpace.format_readout("auw_g", {"auw_g": g})
		r.append(TestResult.new("weight ring: %.1f g reads '%s' and fits" % [g, t], t == "%.1f g" % g and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, LothalTheme.FONT_SIZE_SMALL).x <= inner, t))
	return r


static func _hit(a: Rect2, b: Rect2) -> bool:
	return TestUiOverlap._hit(a, b)


## Every visible control in `named` against every other, and each against the window.
static func _no_overlap(tag: String, window: Vector2i, named: Dictionary) -> Array:
	var r: Array = []
	var keys := named.keys()
	for i in keys.size():
		var a: Control = named[keys[i]]
		if not a.is_visible_in_tree():
			continue
		var ra := a.get_global_rect()
		var inside := Rect2(Vector2.ZERO, Vector2(window)).encloses(ra) or ra.size == Vector2.ZERO
		r.append(TestResult.new("%s: %s is inside the window" % [tag, keys[i]], inside, str(ra)))
		for j in range(i + 1, keys.size()):
			var b: Control = named[keys[j]]
			if not b.is_visible_in_tree():
				continue
			r.append(TestResult.new("%s: %s does not overlap %s" % [tag, keys[i], keys[j]], not _hit(ra, b.get_global_rect()),
				"%s vs %s" % [ra, b.get_global_rect()]))
	return r


static func _host(tree: SceneTree, sz: Vector2i) -> SubViewport:
	var host := SubViewport.new()
	host.size = sz
	host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tree.root.add_child(host)
	return host


static func _picker_at(tree: SceneTree, sz: Vector2i, class_id: String) -> Array:
	var host := _host(tree, sz)
	await tree.process_frame
	var picker := ClassPicker.new()
	host.add_child(picker)
	for i in 4:
		await tree.process_frame
	picker.show_class(class_id)
	picker.status_label.text = "Moved to the trash. Projects that use it keep their frame."   # the longest text it ever shows
	for i in 6:
		await tree.process_frame
	var named := {"Back": picker.back_button, "Custom class": picker.custom_button, "Edit": picker.edit_button,
		"Duplicate": picker.duplicate_button, "Delete": picker.delete_button, "status": picker.status_label,
		"Prev": picker.prev_button, "Next": picker.next_button, "name": picker.name_label, "details": picker.details_label,
		"parts": picker.parts_label, "Choose": picker.choose_button}
	var out := _no_overlap("picker %dx%d" % [sz.x, sz.y], sz, named)
	out.append(TestResult.new("picker %dx%d: the custom controls were laid out (non-empty rects)" % [sz.x, sz.y],
		picker.custom_button.get_global_rect().size.x > 50.0 and picker.edit_button.get_global_rect().size.x > 10.0, str(picker.edit_button.get_global_rect())))
	host.queue_free()
	await tree.process_frame
	return out


static func _editor_at(tree: SceneTree, sz: Vector2i, class_id: String) -> Array:
	var host := _host(tree, sz)
	await tree.process_frame
	var editor := ClassEditor.new(DroneClass.custom_file())
	host.add_child(editor)
	editor.load_class(class_id)
	for i in 8:
		await tree.process_frame
	var form := editor.find_child("Form", true, false) as Control
	var info := editor.find_child("Info", true, false) as Control
	var preview := editor.find_child("Preview", true, false) as Control
	var named := {"form": form, "preview": preview, "info": info}
	var tag := "editor %dx%d" % [sz.x, sz.y]
	var out := _no_overlap(tag, sz, named)
	# Every field row sits inside the form column, and the last one ends above the info strip.
	var last_bottom := 0.0
	var rows_ok := true
	for row in form.get_children():
		var rr := (row as Control).get_global_rect()
		last_bottom = maxf(last_bottom, rr.end.y)
		rows_ok = rows_ok and rr.end.x <= form.get_global_rect().end.x + 0.5 and rr.position.x >= form.get_global_rect().position.x - 0.5
	out.append(TestResult.new("%s: every field row sits inside the form column" % tag, rows_ok, str(form.get_global_rect())))
	out.append(TestResult.new("%s: the last field (ends %.0f) is above the info strip (starts %.0f)" % [tag, last_bottom, info.get_global_rect().position.y],
		last_bottom <= info.get_global_rect().position.y, ""))
	var rows_apart := true
	var prev_end := -1.0
	for row in form.get_children():
		var rr := (row as Control).get_global_rect()
		rows_apart = rows_apart and rr.position.y >= prev_end - 0.5
		prev_end = rr.end.y
	out.append(TestResult.new("%s: no two field rows overlap" % tag, rows_apart, ""))
	var info_kids_apart := true
	var info_prev := -1.0
	for c in info.get_children():
		if not (c as Control).visible:
			continue
		var cr := (c as Control).get_global_rect()
		info_kids_apart = info_kids_apart and cr.position.y >= info_prev - 0.5
		info_prev = cr.end.y
	out.append(TestResult.new("%s: the info strip's lines do not overlap" % tag, info_kids_apart, ""))
	out.append(TestResult.new("%s: the live preview is drawing (a model with a size)" % tag, editor._preview != null and ClassPreview.bounds_of(editor._preview).size.x > 0.1, ""))
	out.append_array(await _defaults_follow_prop(tree, tag, host))
	host.queue_free()
	await tree.process_frame
	return out


## In the tree a SpinBox does emit value_changed: a new prop size re-defaults the arm, mounts and base class until the
## builder types their own arm length, after which their number is left alone.
static func _defaults_follow_prop(tree: SceneTree, tag: String, host: Node) -> Array:
	var out: Array = []
	var ed := ClassEditor.new(DroneClass.custom_file())
	host.add_child(ed)
	await tree.process_frame
	ed.prop_spin.value = 4.0
	await tree.process_frame
	var want := CustomClasses.defaults_for_prop(4.0)
	out.append(TestResult.new("%s: a 4\" prop re-defaults the arm (%.1f mm) and the base class (%s)" % [tag, want["arm_mm"], want["base_class"]],
		is_equal_approx(ed.arm_spin.value, float(want["arm_mm"])) and ed.args()["base_class"] == want["base_class"], str(ed.args())))
	ed.arm_spin.value = 123.0
	await tree.process_frame
	ed.prop_spin.value = 9.0
	await tree.process_frame
	out.append(TestResult.new("%s: a typed arm length survives a later prop-size change" % tag, is_equal_approx(ed.arm_spin.value, 123.0), str(ed.arm_spin.value)))
	ed.queue_free()
	return out
