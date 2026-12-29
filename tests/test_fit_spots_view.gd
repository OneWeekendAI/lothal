class_name TestFitSpotsView
extends RefCounted
## Frame work item 12 (screen half): the blocked spots marked on the 3D frame and listed in a panel. One test per claim: the panel lists only the
## spots that are not clear, ordered clash, close, grey, in their colours; the markers number the spots plus their extra places and carry the state's
## colour; pressing an entry takes the camera to that spot's marker; clearing removes everything.
##
## MUTATION: making `FitSpotsView.spots_of` keep the clear rows fails the "only non-clear" and marker-count tests; swapping `colour_of`'s clash and close
## colours fails the colour tests; `focus_fit_spot` leaving `rig.goal_target` alone fails the focus test.


static func _expected(rep: Dictionary) -> Array:
	var out: Array = []
	for st in ["clash", "close", "grey"]:
		for it in rep["items"]:
			if str(it["state"]) == st:
				out.append(it)
	return out


static func _marker_total(items: Array) -> int:
	var n := 0
	for it in items:
		n += 1 + ((it.get("values", {}) as Dictionary).get("more_at", []) as Array).size()
	return n


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var rep := FitSpace.report(ds.session, catalog)
	var want := _expected(rep)
	var shown := ds.show_fit_spots()
	out.append(TestResult.new("showing the spots succeeds and there is something to show", bool(shown["ok"]) and want.size() > 0, str(shown)))
	var panel := ds.fit_spots_panel()
	out.append(TestResult.new("the panel exists and its entries are one per non-clear spot", panel != null and panel.entries.size() == want.size(),
		"%s vs %d" % [str(panel.entries.size() if panel != null else -1), want.size()]))
	if panel == null:
		ds.free()
		return out
	var states: Array = []
	for it in panel.items:
		states.append(str(it["state"]))
	out.append(TestResult.new("the panel lists no clear spot", not states.has("clear") and rep["counts"]["clear"] > 0, str(states)))
	var rank := {"clash": 0, "close": 1, "grey": 2}
	var ordered := true
	for k in range(1, states.size()):
		if rank[states[k]] < rank[states[k - 1]]:
			ordered = false
	var titles_match := true
	for k in want.size():
		if str(panel.items[k]["id"]) != str(want[k]["id"]):
			titles_match = false
	out.append(TestResult.new("the entries run clash, then close, then grey, and are the report's own rows", ordered and titles_match, str(states)))
	var colours_ok := true
	for k in panel.entries.size():
		var c: Color = panel.entries[k].get_theme_color("font_color")
		var want_c := Color(0.92, 0.22, 0.22) if states[k] == "clash" else (Color(0.96, 0.66, 0.18) if states[k] == "close" else Color(0.6, 0.62, 0.66))
		if not c.is_equal_approx(want_c):
			colours_ok = false
	out.append(TestResult.new("entry colours are red, amber and grey by state", colours_ok, ""))
	out.append(TestResult.new("the counts line names the blocked, close, not calculable and clear counts",
		panel.counts_label.text == FitSpotsView.counts_text(rep["counts"]) and panel.counts_label.text.contains("blocked"), panel.counts_label.text))
	var markers := ds.fit_spot_markers()
	out.append(TestResult.new("markers number the non-clear spots plus their extra places", markers.size() == _marker_total(want), "%d vs %d" % [markers.size(), _marker_total(want)]))
	var mcol_ok := true
	for m in markers:
		var st := str(want[int(m.get_meta("spot"))]["state"])
		var want_m := Color(0.92, 0.22, 0.22) if st == "clash" else (Color(0.96, 0.66, 0.18) if st == "close" else Color(0.6, 0.62, 0.66))
		var mat := ((m as MeshInstance3D).mesh as TorusMesh).material as StandardMaterial3D
		if not mat.albedo_color.is_equal_approx(want_m) or not mat.no_depth_test:
			mcol_ok = false
	out.append(TestResult.new("marker colours follow the spot's state", mcol_ok, ""))
	var named := markers.size() > 0 and ds.fit_spot_markers().any(func(m): return str(m.name) == "fit_spot_0")
	out.append(TestResult.new("the first marker is named fit_spot_0", named, ""))
	# Pressing the last entry, so a focus that always went to marker 0 would fail.
	var last := panel.entries.size() - 1
	ds.rig.goal_target = Vector3(9, 9, 9)
	panel.entries[last].pressed.emit()
	var target_marker: Node3D = null
	for m in markers:
		if int(m.get_meta("spot")) == last:
			target_marker = m
			break
	var expect_pos := PickRegistry._xform_to(target_marker, ds._stage) * Vector3.ZERO
	var ndc := _ndc(ds, expect_pos)
	out.append(TestResult.new("pressing the last entry moves the camera and brings its marker into view", not ds.rig.goal_target.is_equal_approx(Vector3(9, 9, 9)) and absf(ndc.x) < 1.0 and absf(ndc.y) < 1.0,
		"%s ndc %s" % [ds.rig.goal_target, ndc]))
	out.append(TestResult.new("the chosen marker is drawn 1.6 times larger", is_equal_approx(target_marker.scale.x, 1.6), str(target_marker.scale)))
	ds.clear_fit_spots()
	out.append(TestResult.new("clearing removes every marker and the panel", ds.fit_spot_markers().is_empty() and ds.fit_spots_panel() == null
		and ds._colour_root().find_children("fit_spot_*", "MeshInstance3D", true, false).is_empty(), ""))
	ds.free()
	await tree.process_frame
	# The screen: where the panel sits, whether the frame and rings are beside it, the rows, the Back click, the X8 focus.
	FitSpotsView.plant = ""
	var real := await screen_cases(tree, catalog)
	for c in real:
		out.append(TestResult.new("fit spots screen: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	out.append(TestResult.new("fit spots screen: all %d screen cases ran" % SCREEN_CASES, real.size() == SCREEN_CASES, str(real.size())))
	for p in PLANTS:
		FitSpotsView.plant = p
		var got := await screen_cases(tree, catalog)
		FitSpotsView.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		out.append(TestResult.new("fit spots screen: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	# 12c: the panel's own figures, so a wrong sum in the report shows on the screen too (the review's misses: tilt dropped, the camera maths on a
	# non-cube box, grey counted as clash, the XT60's size).
	var fig := panel_figure_cases(catalog)
	for c in fig:
		out.append(TestResult.new("fit spots figures: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	out.append(TestResult.new("fit spots figures: all %d cases ran" % FIGURE_CASES, fig.size() == FIGURE_CASES, str(fig.size())))
	for p in FIGURE_PLANTS:
		FitSpace.plant = p
		var got := panel_figure_cases(catalog)
		FitSpace.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		out.append(TestResult.new("fit spots figures: planted error '%s' is caught (all %d cases ran)" % [p, fig.size()], got.size() == fig.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return out


const FIGURE_CASES := 4
const FIGURE_PLANTS := ["tilt_left_out", "tilt_cos_sin_swapped", "grey_counted_as_clash", "xt60_face_shrunk"]


## The 5" panel read against hand figures. A fixture source table (restored after) gives the micro camera a non-cube 19 x 16 x 22 box, and the
## XT60 a 26.5 mm wide face so its row is on the panel (a clear row is not listed):
##   camera, 25 deg: first orientation 19 wide, 16 high, 22 long stands 22 sin 25 + 16 cos 25 = 23.80 mm in 21.5: blocked, "stands 23.8 mm".
##   XT60 26.5 x 8.1 past the 26.0 mm between the rear standoffs: laid flat min(21.5 - 8.1, 26.0 - 26.5) = -0.5: "0.5 mm short".
##   props at full throttle with the disc tilt: 5.42 mm (fit space's own hand case; 5.47 unloaded less 0.049). Was 5.43 (less 0.035)
##   before 4239d06 bent the 45-degree arm at 49 GPa instead of 70. Re-pinned 2026-12-29.
##   the counts line's blocked count is the number of red rows on the panel.
static func panel_figure_cases(catalog: PartsCatalog) -> Array:
	var cs: Array = []
	var real_src := FitSpace.sources()
	var fixture := real_src.duplicate(true)
	fixture["cameras"]["micro"]["box_mm"] = [19.0, 16.0, 22.0]
	fixture["plugs"]["families"]["XT60"]["face_mm"] = [26.5, 8.1]
	FitSpace._sources = fixture
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.show_fit_spots()
	var panel := ds.fit_spots_panel()
	var titles: Array = []
	var tips: Array = []
	var red := 0
	if panel != null:
		for k in panel.items.size():
			titles.append(str(panel.items[k]["title"]))
			tips.append(panel.entries[k].tooltip_text)
			if str(panel.items[k]["state"]) == "clash":
				red += 1
	var cam_tip := ""
	for k in titles.size():
		if str(titles[k]).begins_with("Micro camera"):
			cam_tip = str(tips[k])
	cs.append({"label": "non-cube micro camera row says it stands 23.8 mm (22 sin 25 + 16 cos 25)", "ok": cam_tip.contains("stands 23.8 mm"), "got": cam_tip.left(160)})
	cs.append({"label": "XT60 row (26.5 mm face) is on the panel, 0.5 mm short", "ok": titles.has("Battery plug (XT60): 0.5 mm short"), "got": str(titles.filter(func(t): return str(t).begins_with("Battery")))})
	cs.append({"label": "a prop row carries the full-throttle 5.42 mm", "ok": titles.any(func(t): return str(t).ends_with(": 5.42 mm")), "got": str(titles.filter(func(t): return str(t).begins_with("props")))})
	var counts_txt := panel.counts_label.text if panel != null else ""
	cs.append({"label": "the counts line's blocked number is the panel's red rows", "ok": panel != null and red > 0 and counts_txt.begins_with("%d blocked" % red), "got": "%s / %d red" % [counts_txt, red]})
	ds.clear_fit_spots()
	ds.free()
	FitSpace._sources = real_src
	return cs


const SCREEN_CASES := 30
const PLANTS := ["clip_text", "back_hidden", "panel_full_width", "keep_sheet", "x8_spot_only", "ring_fixed", "grey_not_grouped", "default_unframed", "callout_under_panel"]
const SIZES := [Vector2(1280, 800), Vector2(1024, 600)]


static func _ndc(ds: DesignSpace, p: Vector3) -> Vector2:
	var cam := CameraRig.new()
	cam.yaw = ds.rig.goal_yaw
	cam.pitch = ds.rig.goal_pitch
	cam.target = ds.rig.goal_target
	cam.distance = ds.rig.goal_distance
	cam.aspect = ds.rig.aspect
	return cam.project(p)


static func _px(ds: DesignSpace, p: Vector3) -> Vector2:
	var cam := CameraRig.new()
	cam.yaw = ds.rig.goal_yaw
	cam.pitch = ds.rig.goal_pitch
	cam.target = ds.rig.goal_target
	cam.distance = ds.rig.goal_distance
	cam.aspect = ds.rig.aspect
	var ndc := cam.project(p)
	return Vector2((ndc.x + 1.0) * 0.5 * ds.size.x, (1.0 - ndc.y) * 0.5 * ds.size.y)


static func _clear_of(ds: DesignSpace, px: Vector2, avoid: Array) -> bool:
	if px.x < 0.0 or px.y < 0.0 or px.x > ds.size.x or px.y > ds.size.y:
		return false
	for r in avoid:
		if (r as Rect2).has_point(px):
			return false
	return true


static func _click(tree: SceneTree, at: Vector2) -> void:
	var root := tree.root
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	root.push_input(mv, false)
	await tree.process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(ev, false)
		await tree.process_frame


## What is on the screen that the panel must keep clear: the panel itself and, if the plant leaves it up, the sheet.
static func _covers(ds: DesignSpace) -> Array:
	var out: Array = []
	if ds.fit_spots_panel() != null:
		out.append(ds.fit_spots_panel().get_global_rect())
	if ds.part_sheet != null and is_instance_valid(ds.part_sheet) and ds.part_sheet.visible:
		out.append(Rect2(Vector2.ZERO, ds.size))
	return out


static func _open(tree: SceneTree, catalog: PartsCatalog, cls: String, size: Vector2) -> DesignSpace:
	var root := tree.root
	root.size = Vector2i(SIZES[0])   # a headless root is 64x64, and the gui hit-tests inside it (the largest size, kept for every case)
	var ds := DesignSpace.new(DesignSession.default_for_class(cls), catalog)
	ds.size = size
	root.add_child(ds)
	ds.size = size
	return ds


static func _drop(ds: DesignSpace) -> void:
	ds.get_parent().remove_child(ds)
	ds.free()


## Each case {label, ok, got}; the same list runs for the real code and for every plant.
static func screen_cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var cs: Array = []
	var root_size := tree.root.size
	for size in SIZES:
		var tag := "%dx%d " % [int(size.x), int(size.y)]
		var ds := _open(tree, catalog, "five_inch", size)
		ds.open_part_sheet("frame", "fit")
		var fit := ds.part_sheet.tab("fit") if ds.part_sheet != null else null
		var btn: Button = fit.spots_button if fit != null else null
		var had_btn := btn != null
		if btn != null:
			btn.pressed.emit()
		await tree.process_frame
		await tree.process_frame
		var panel := ds.fit_spots_panel()
		cs.append({"label": tag + "the button shows the panel", "ok": panel != null and had_btn, "got": str(panel)})
		if panel == null:
			for k in 6:
				cs.append({"label": tag + "skipped %d" % k, "ok": false, "got": "no panel"})
			_drop(ds)
			continue
		var rect := panel.get_global_rect()
		cs.append({"label": tag + "the frame sheet is gone from over the 3D view", "ok": ds.part_sheet == null or not ds.part_sheet.visible, "got": str(ds.part_sheet)})
		cs.append({"label": tag + "the panel lies inside the window", "ok": Rect2(Vector2.ZERO, size).encloses(rect), "got": str(rect)})
		var sheet_back := Rect2()
		if ds.part_sheet != null and is_instance_valid(ds.part_sheet) and ds.part_sheet.visible:
			sheet_back = ds.part_sheet.header.back_button.get_global_rect()
		cs.append({"label": tag + "the panel does not cover the sheet's Back", "ok": not rect.intersects(sheet_back) and (ds.part_sheet == null or not ds.part_sheet.visible), "got": "%s vs %s" % [rect, sheet_back]})
		var covers := _covers(ds)
		var rings_ok := not ds.fit_spot_markers().is_empty()
		for m in ds.fit_spot_markers():
			var pos := PickRegistry._xform_to(m as Node3D, ds._stage) * Vector3.ZERO
			if not _clear_of(ds, _px(ds, pos), covers):
				rings_ok = false
		cs.append({"label": tag + "every ring is on screen and not under the panel or the sheet", "ok": rings_ok, "got": ""})
		var bounds := ds.fit_frame_bounds()
		cs.append({"label": tag + "the frame's centre is on screen beside the panel", "ok": _clear_of(ds, _px(ds, bounds.get_center()), covers), "got": str(_px(ds, bounds.get_center()))})
		var rows_ok := panel.entries.size() > 0
		var got_rows := ""
		for k in panel.entries.size():
			var b := panel.entries[k]
			if b.clip_text or b.autowrap_mode == TextServer.AUTOWRAP_OFF or not b.text.ends_with(Tpl.user_text(str(panel.items[k]["title"]))):
				rows_ok = false
				got_rows = b.text
		cs.append({"label": tag + "every row shows its whole title (wrapped, not clipped)", "ok": rows_ok, "got": got_rows})
		var bb := panel.back_button
		var brect := bb.get_global_rect()
		var dbg := ""
		var click_ok := bb.is_visible_in_tree() and rect.encloses(brect) and Rect2(Vector2.ZERO, size).encloses(brect)
		await _click(tree, brect.get_center())
		dbg = "hover=%s rootsize=%s" % [str(tree.root.gui_get_hovered_control()), str(tree.root.size)]
		cs.append({"label": tag + "a real click on Back returns to the Fit sheet and clears the panel", "ok": click_ok and ds.fit_spots_panel() == null and ds.fit_spot_markers().is_empty()
			and ds.part_sheet != null and ds.part_sheet.visible and ds.part_sheet.current_tab == "fit", "got": "ok=%s back=%s sheet=%s panel=%s markers=%d %s" % [click_ok, brect, str(ds.part_sheet), str(ds.fit_spots_panel()), ds.fit_spot_markers().size(), dbg]})
		_drop(ds)
	# X8: the focus keeps the frame in view, whichever entry is pressed.
	var x8 := _open(tree, catalog, "heavy_lift_x8", SIZES[0])
	var shown := x8.show_fit_spots()
	var xp := x8.fit_spots_panel()
	cs.append({"label": "X8 shows spots", "ok": bool(shown["ok"]) and xp != null and xp.entries.size() > 1, "got": str(shown)})
	# 12c: identical grey rows are one row. The X8 drawing's 24 unknown-head screws give one "24 screws: not sourced — ..." row, no two rows share a
	# title, and every place still has its ring (raw non-clear rows plus their extra places).
	if xp != null:
		var raw := FitSpace.report(x8.session, catalog)
		var raw_rings := 0
		var screws := 0
		for it in raw["items"]:
			if str(it["state"]) != "clear":
				raw_rings += 1 + ((it.get("values", {}) as Dictionary).get("more_at", []) as Array).size()
				if str(it["state"]) == "grey" and str(it["title"]).begins_with("screw (M3 unknown head)"):
					screws += 1
		var titles := {}
		var dup := ""
		var n24 := 0
		for it in xp.items:
			var t := str(it["title"])
			if titles.has(t):
				dup = t
			titles[t] = true
			if t.begins_with("%d screws: not sourced — M3 unknown head" % screws):
				n24 += 1
		cs.append({"label": "X8: the 24 identical grey screw rows are one row, no title repeats", "ok": screws == 24 and n24 == 1 and dup == "" and xp.entries.size() == xp.items.size(),
			"got": "screws %d, grouped rows %d, dup '%s', entries %d" % [screws, n24, dup, xp.entries.size()]})
		cs.append({"label": "X8: every blocked place still has its ring after grouping", "ok": x8.fit_spot_markers().size() == raw_rings, "got": "%d vs %d" % [x8.fit_spot_markers().size(), raw_rings]})
	else:
		cs.append({"label": "X8 grouping skipped", "ok": false, "got": ""})
		cs.append({"label": "X8 rings skipped", "ok": false, "got": ""})
	var all_ok := xp != null
	var worst := ""
	if xp != null:
		var avoid := _covers(x8)
		var mk := x8.fit_spot_markers()
		for k in xp.entries.size():
			xp.entries[k].pressed.emit()
			var spot_pos := Vector3.ZERO
			for m in mk:
				if int(m.get_meta("spot")) == k:
					spot_pos = PickRegistry._xform_to(m as Node3D, x8._stage) * Vector3.ZERO
					break
			var b3 := x8.fit_frame_bounds()
			var ok_k := _clear_of(x8, _px(x8, spot_pos), avoid) and _clear_of(x8, _px(x8, b3.get_center()), avoid)
			for c in 8:
				if not _clear_of(x8, _px(x8, b3.get_endpoint(c)), avoid):
					ok_k = false
			if not ok_k:
				all_ok = false
				worst = "entry %d" % k
	cs.append({"label": "X8 focus on every entry keeps the spot, the frame centre and the frame's corners on screen beside the panel", "ok": all_ok, "got": worst})
	# 12c: the X8 framed on its size, at both window sizes. Rings readable at the default view (at least 3 px across the radius), and focus on the
	# first, second and last entries ends with the spot and the frame's bounds inside the viewport clear of the panel, short of the rig's limit.
	for size in SIZES:
		var tag8 := "X8 %dx%d " % [int(size.x), int(size.y)]
		var xs := _open(tree, catalog, "heavy_lift_x8", size)
		xs.show_fit_spots()
		var xsp := xs.fit_spots_panel()
		var r := xs.fit_ring_radius()
		var smallest := INF
		for m in xs.fit_spot_markers():
			var c3 := PickRegistry._xform_to(m as Node3D, xs._stage) * Vector3.ZERO
			var pc := _px(xs, c3)
			smallest = minf(smallest, maxf(pc.distance_to(_px(xs, c3 + Vector3(r, 0, 0))), pc.distance_to(_px(xs, c3 + Vector3(0, 0, r)))))
		# 12d: the default view, panel open, already shows every frame corner beside the panel (it left one under it).
		var av0 := _covers(xs)
		var bx0 := xs.fit_frame_bounds()
		var off0 := 0
		for c in 8:
			if not _clear_of(xs, _px(xs, bx0.get_endpoint(c)), av0):
				off0 += 1
		cs.append({"label": tag8 + "default view: all 8 frame corners on screen beside the panel", "ok": bx0.size != Vector3.ZERO and off0 == 0, "got": "%d off" % off0})
		# 12d: no callout sits under the panel; the "FC / ESC stack" label is shown whole, inside the window and clear of the panel.
		xs.update_callouts()
		var prect := xsp.get_global_rect() if xsp != null else Rect2()
		var under := ""
		var fc_ok := false
		for it in xs.callouts.shown:
			var rr: Rect2 = it["rect"]
			if rr.intersects(prect):
				under += str(it.get("name", "")) + " "
			if str(it.get("name", "")) == "FC / ESC stack":
				fc_ok = Rect2(Vector2.ZERO, xs.size).encloses(rr) and not rr.intersects(prect)
		cs.append({"label": tag8 + "no callout under the panel, and the FC / ESC stack label fits whole", "ok": xsp != null and under == "" and fc_ok, "got": under if under != "" else ("FC / ESC stack not shown whole" if not fc_ok else "")})
		cs.append({"label": tag8 + "every ring is at least 3 px in radius at the default view", "ok": not xs.fit_spot_markers().is_empty() and smallest >= 3.0, "got": "%.2f px (r %.4f m)" % [smallest, r]})
		var held := xsp != null and xsp.entries.size() > 1
		var got8 := ""
		if xsp != null:
			var avoid8 := _covers(xs)
			for k in [0, 1, xsp.entries.size() - 1]:
				xsp.entries[k].pressed.emit()
				var sp := Vector3.ZERO
				for m in xs.fit_spot_markers():
					if int(m.get_meta("spot")) == k:
						sp = PickRegistry._xform_to(m as Node3D, xs._stage) * Vector3.ZERO
						break
				var bx := xs.fit_frame_bounds()
				var ok8 := xs.rig.goal_distance < xs.rig.max_distance() * 0.99 and _clear_of(xs, _px(xs, sp), avoid8)
				for c in 8:
					ok8 = ok8 and _clear_of(xs, _px(xs, bx.get_endpoint(c)), avoid8)
				if not ok8:
					held = false
					got8 = "entry %d d=%.2f limit=%.2f" % [k, xs.rig.goal_distance, xs.rig.max_distance()]
		cs.append({"label": tag8 + "focus on entries 0, 1 and last: the spot and the frame's corners project inside the viewport, beside the panel, short of the limit", "ok": held, "got": got8})
		_drop(xs)
	# The 5-inch: pressing an entry still lands on its ring.
	var fv := _open(tree, catalog, "five_inch", SIZES[0])
	fv.show_fit_spots()
	var fp := fv.fit_spots_panel()
	var ring_ok := fp != null
	if fp != null:
		fp.entries[fp.entries.size() - 1].pressed.emit()
		for m in fv.fit_spot_markers():
			if int(m.get_meta("spot")) == fp.entries.size() - 1:
				ring_ok = _clear_of(fv, _px(fv, PickRegistry._xform_to(m as Node3D, fv._stage) * Vector3.ZERO), _covers(fv))
	cs.append({"label": "5 inch focus keeps the ring on screen beside the panel", "ok": ring_ok, "got": ""})
	var wording := true
	if fp != null:
		for t in [fp.back_button.text, fp.close_button.text, fp.counts_label.text]:
			if str(t).contains("Esc plug"):
				wording = false
	cs.append({"label": "no 'Esc plugs' in the screen's text (it is ESC)", "ok": wording, "got": ""})
	_drop(fv)
	_drop(x8)
	tree.root.size = root_size
	return cs
