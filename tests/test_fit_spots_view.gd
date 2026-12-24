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


static func run() -> Array:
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
	out.append(TestResult.new("pressing the last entry sends the camera to its marker", ds.rig.goal_target.is_equal_approx(expect_pos) and absf(ds.rig.goal_distance - 0.18) < 1e-6,
		"%s vs %s" % [ds.rig.goal_target, expect_pos]))
	out.append(TestResult.new("the chosen marker is drawn 1.6 times larger", is_equal_approx(target_marker.scale.x, 1.6), str(target_marker.scale)))
	ds.clear_fit_spots()
	out.append(TestResult.new("clearing removes every marker and the panel", ds.fit_spot_markers().is_empty() and ds.fit_spots_panel() == null
		and ds._colour_root().find_children("fit_spot_*", "MeshInstance3D", true, false).is_empty(), ""))
	ds.free()
	return out
