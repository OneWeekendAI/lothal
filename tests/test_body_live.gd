class_name TestBodyLive
extends RefCounted
## Frame work item 7, the screen as the builder sees it: the real Design Space in the tree at 1280x800 and 1024x600, the Arms tab's strength map and its headline.
## Suite "body live". One test per case.
##   1 the weak-spot words on the map never overlap and never leave the canvas (stock 5in, flat landing and full throttle, both window sizes)
##   2 "the worst place" (the legend), the list's lead row, the line under the headline and the headline all name the SAME part, from FirstBreak's one record
##   3 the headline carries exactly ONE verdict word, and it is `PushCases.verdict` of the first-break margin
##   4 "Round sharp corners" by real mouse clicks (synthetic button events pushed through the viewport at the button's centre): one plate, then all plates; one
##     undo step named so; the corner margin goes from flagged to a number and the plate margin does not drop; save and reopen keeps the rounded corners
## MUTATIONS (planted by hand; each must fail the named test, see the commit message):
##   L1 labels laid out by the old rule (beside the ring, clamped, no clash check)       -> "labels ... never overlap"
##   L2 a label allowed past the canvas edge                                              -> "labels ... inside the canvas"
##   W1 the legend's "worst place" reading the arm list's first place instead of FirstBreak -> "same part"
##   V1 the headline label keeping "Holds this push" whatever the verdict                  -> "one verdict word"
##   R1 "Round sharp corners" adopted as two steps                                         -> "one undo step"
##   R2 the click handler ignoring the chosen plate (always all)                          -> "one plate"

const SCRATCH := "user://test_body_live"
const SIZES := [Vector2i(1280, 800), Vector2i(1024, 600)]
const WORDS := ["could break", "breaks", "right at its limit", "holds", "no push", "no strength figure"]


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("body live: " + name, ok, detail)


class Stage extends RefCounted:
	var shell: DesignApp
	var ds: DesignSpace
	var session: DesignSession
	var details: ArmsDetails
	var view: PushCasesView


## A DesignApp in the tree at `size`, a 5in project, the Arms tab open, `case_id` chosen. `notch`: a notch cut in every body plate's right edge (two sharp inside corners each).
static func stage(tree: SceneTree, size: Vector2i, case_id: String, notch := false) -> Stage:
	tree.root.size = size
	PushCases.forget()
	var st := Stage.new()
	st.shell = DesignApp.new()
	tree.root.add_child(st.shell)
	await tree.process_frame
	st.shell._on_project_action("new")
	st.shell.class_picker.show_class("five_inch")
	st.shell.class_picker.choose()
	for i in 12:
		await tree.process_frame
	st.ds = st.shell.design_space
	st.session = st.ds.session
	if notch:
		var cdoc := AirframeDocument.from_dictionary(st.session.frame_document().to_dictionary())
		for i in BodyPlates.body_indices(cdoc):
			var o := AirframeDocument.plate_outline(cdoc.plates[int(i)])
			var box := Rect2(o[0], Vector2.ZERO)
			for q in o:
				box = box.expand(q)
			var rx := box.end.x
			cdoc.plates[int(i)]["outline"] = AirframeDocument.flatten(PackedVector2Array([box.position, Vector2(rx, box.position.y), Vector2(rx, -6), Vector2(rx - 12, -6), Vector2(rx - 12, 6), Vector2(rx, 6), box.end, Vector2(box.position.x, box.end.y)]))
		st.session.adopt_frame_document(cdoc.to_dictionary(), true, "set up")
		for i in 12:
			await tree.process_frame
	st.ds.open_part_sheet("frame", "arms")
	for i in 20:
		await tree.process_frame
	st.details = st.ds.part_sheet.tab("arms").panels["arms"]
	st.view = st.details.push_view()
	st.view.select_case(case_id)
	for i in 10:
		await tree.process_frame
	return st


static func drop(st: Stage) -> void:
	if st.shell != null and st.shell.get_parent() != null:
		st.shell.get_parent().remove_child(st.shell)
		st.shell.free()


## Every label rectangle the canvas drew (the joints' words and the weak spots' words).
static func label_rects(view: PushCasesView) -> Array:
	var out: Array = []
	for it in view.map_block.canvas.plan():
		if str(it["t"]) in ["slabel", "jlabel"]:
			out.append({"rect": it["rect"], "label": str(it["label"]), "t": str(it["t"])})
	return out


## `[]` when no two rectangles touch; else a description of the first clash.
static func clashes(rects: Array) -> Array:
	var bad: Array = []
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if (rects[i]["rect"] as Rect2).intersects(rects[j]["rect"]):
				bad.append("%s / %s" % [rects[i]["label"], rects[j]["label"]])
	return bad


static func outside(rects: Array, canvas: Vector2) -> Array:
	var bad: Array = []
	var box := Rect2(Vector2.ZERO, canvas)
	for r in rects:
		var rr: Rect2 = r["rect"]
		if rr.position.x < -0.01 or rr.position.y < -0.01 or rr.end.x > box.end.x + 0.01 or rr.end.y > box.end.y + 0.01:
			bad.append("%s %s" % [r["label"], rr])
	return bad


static func headline_text(view: PushCasesView) -> String:
	var c: Dictionary = view._strip.cells()[0]
	return "%s %s %s %s" % [c.get("label", ""), c.get("value", ""), c.get("unit", ""), c.get("caption", "")]


## How many times a verdict word is said in `text` (each word counted once per place it occurs; "could break" is not also "breaks").
static func verdict_words(text: String) -> Array:
	var t := text.to_lower()
	var found: Array = []
	for w in WORDS:
		var at := t.find(w)
		while at >= 0:
			found.append(w)
			at = t.find(w, at + w.length())
	return found


## Press a control with a real left click through the viewport: a button-down and a button-up at the centre of its global rectangle.
static func click(tree: SceneTree, c: Control) -> void:
	var p := c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		tree.root.push_input(e)
		await tree.process_frame


static func spots_of(view: PushCasesView) -> Array:
	return view.map_block.body().get("spots", [])


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var saved_size := tree.root.size
	var held := RealFiles.hold([AppSettings.SAVE_PATH, AssemblyTweaks.SAVE_PATH])
	var saved_root := ProjectLibrary.root
	ProjectLibrary.root = SCRATCH
	_clean()
	ProjectLibrary.ensure_dir()
	# ---- 5 labels, 6 same part, 7 one verdict: stock 5in, both pushes, both window sizes
	for size in SIZES:
		for case_id in [PushCases.LANDING, PushCases.FULL, PushCases.ONE_ARM]:

			var st: Stage = await stage(tree, size, case_id)
			var view := st.view
			var cv := view.map_block.canvas
			var at := "%dx%d, %s" % [size.x, size.y, case_id]
			var rects := label_rects(view)
			var spot_labels := rects.filter(func(r): return r["t"] == "slabel")
			out.append(_r("labels %s: the map has real size and words to place" % at, cv.size.x > 250.0 and cv.size.y > 150.0 and spot_labels.size() >= 1, "%s, %d spot labels" % [cv.size, spot_labels.size()]))
			out.append(_r("labels %s: no two label rectangles overlap" % at, clashes(rects).is_empty(), str(clashes(rects))))
			out.append(_r("labels %s: every label lies inside the canvas" % at, outside(rects, cv.size).is_empty(), str(outside(rects, cv.size))))
			# Item 7c: scrolled into view as a reader would, every label also lies inside the scroll's visible rectangle (s12 had the top one cut).
			var sc: Node = cv.get_parent()
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			var cut: Array = []
			if sc != null:
				(sc as ScrollContainer).ensure_control_visible(cv)
				for i in 6:
					await tree.process_frame
				var vis := (sc as ScrollContainer).get_global_rect()
				var cg := cv.get_global_rect().position
				for r in rects:
					var g := Rect2((r["rect"] as Rect2).position + cg, (r["rect"] as Rect2).size)
					if not vis.grow(0.01).encloses(g):
						cut.append("%s %s" % [r["label"], g])
			out.append(_r("labels %s: scrolled into view, every label lies inside the visible scroll rectangle" % at, sc != null and cut.is_empty(), "scroll %s, cut %s" % [sc != null, cut]))
			# Item 7c, legend: the places scale's top is the arms' own peak (StrengthMap takes it over the arms only), and it says so; never "this frame's worst".
			var arm_peak := 0.0
			for a in view.map_block._map["arms"]:
				if bool(a["profile"]["known"]):
					arm_peak = maxf(arm_peak, float(a["profile"]["peak_mpa"]))
			var lg := view.map_block.legend_text()
			var first := view.map_block.first_break()
			if not lg.begins_with("Compared with the limit") and str(first.get("which", "")) == FirstBreak.ARM:
				out.append(_r("legend %s: the scale's top is the arms' most stressed place, %s MPa, and the legend never calls it the frame's worst" % [at, StrengthMapBlock._n(arm_peak)],
					arm_peak > 0.0 and lg.contains("%s MPa, the arms' most stressed place" % StrengthMapBlock._n(arm_peak)) and not lg.contains("frame's worst place"), lg))
			elif not lg.begins_with("Compared with the limit"):
				# Item 7d B: a joint or body place goes before the arms, so the places scale ranks every part against it, and the legend says so.
				out.append(_r("legend %s: a %s place goes first, so the scale's top is the place that goes first and the legend names it (%s)" % [at, str(first.get("which", "")), str(first.get("name", ""))],
					lg.begins_with("Compared with the place that goes first") and lg.contains("The worst place: %s" % str(first.get("name", "?"))) and not lg.contains("arms' most stressed place"), lg))
			# Item 7d B/I: on the live page the part that breaks first is the hottest colour on the map and the 3D frame, at its own figure.
			var hot := TestBodyScreen.hottest_problem(view)
			view.map_block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
			var hot_lim := TestBodyScreen.hottest_problem(view)
			view.map_block.set_scale_mode(StrengthMap.COMPARE_PLACES)
			out.append(_r("hottest %s: on both scales the first break's part is the hottest colour on map and 3D, at its own figure, and every over mark matches its value" % at, hot == "" and hot_lim == "", hot + " | " + hot_lim))
			var name := str(first.get("name", ""))
			var line_text: String = view._joint_first.text
			var wp := view.map_block.worst_place_text()
			var fr := view.map_block.first_row_text()
			var head := headline_text(view)
			out.append(_r("same part %s: the legend's worst place, the list's lead row, the line and the headline all name FirstBreak's part" % at,
				name != "" and wp.contains(name) and fr.contains(name) and line_text.contains(name) and head.contains(name), "%s | %s | %s | %s | %s" % [name, wp, fr, line_text, head]))
			var upper := bool(view._answer["case"]["upper_limit"])
			var want := PushCases.verdict(float(first["times"]), true, upper) if not first.is_empty() else ""
			var found := verdict_words(head)
			out.append(_r("one verdict word %s: the headline says exactly one, and it is the verdict of the first-break margin (%s)" % [at, want], found.size() == 1 and (found[0] == want.to_lower() or (want == PushCases.VERDICT_HOLDS and found[0] == "holds")), "%s -> %s" % [head, found]))
			if size == SIZES[0] and case_id == PushCases.LANDING:
				_shot(tree, st, "map_%dx%d_landing" % [size.x, size.y])
			drop(st)
	# A canvas with room for only two of five wide labels: the rest are left out, never overlapped, never cut off at an edge.
	var wanted: Array = []
	for k in 5:
		wanted.append({"id": "w%d" % k, "at": Vector2(100.0 + 3.0 * k, 20.0 + 11.0 * k), "r": 6.0, "w": 190.0})
	wanted.push_front({"id": "wide", "at": Vector2(150.0, 30.0), "r": 6.0, "w": 260.0})
	var tight := StrengthMapCanvas.place_labels(wanted, [], wanted.map(func(w): return w["at"]), Vector2(200.0, 40.0), 100.0)
	var trects: Array = tight.values().map(func(v): return {"rect": v["rect"], "label": "x"})
	out.append(_r("labels: in a canvas with room for two of five (and a sixth wider than it), the rest are left out; none overlap or leave the canvas", tight.size() >= 1 and tight.size() < 6 and not tight.has("wide") and clashes(trects).is_empty() and outside(trects, Vector2(200.0, 40.0)).is_empty(), "%d placed" % tight.size()))
	# Item 7c: a joint ring at the very top or bottom of the map keeps its words inside the canvas (the label was placed at ring y - 9, unclamped).
	var top := StrengthMapCanvas.joint_label_rect(Vector2(400.0, 3.0), 12.0, 40.0, 260.0, 520.0, 290.0)
	var bottom := StrengthMapCanvas.joint_label_rect(Vector2(400.0, 289.0), 12.0, 40.0, 260.0, 520.0, 290.0)
	out.append(_r("labels: a joint ring at the canvas's top or bottom edge has its label inside the canvas", top.position.y >= 0.0 and bottom.end.y <= 290.0 + 0.01, "%s %s" % [top, bottom]))
	# ---- item 7e: one verdict per push on every surface, Tests independent of the picker, colours read from the screen
	out.append_array(await _every_push(tree))
	# ---- 4 round sharp corners by real clicks
	out.append_array(await _round_case(tree, "one plate", true))
	out.append_array(await _round_case(tree, "all plates", false))
	tree.root.size = saved_size
	ProjectLibrary.root = saved_root
	_clean()
	held.restore()
	return out


## The colour every drawn value must carry, read independently of JointRings / BodyRings: pink (OVER) past 1, else the ramp of the shown value.
## The shown value is already relative on the places scale (share / first break's share), so one rule covers both scales.
static func colour_problems(view: PushCasesView) -> Array:
	var bad: Array = []
	var vals: Array = []
	for f in TestBodyScreen.items(view, "fill", "body"):
		vals.append(["plate %d" % int(f["plate"]), float(f["value"]), (f["cols"] as PackedColorArray)[0]])
	for r in TestBodyScreen.items(view, "spot"):
		vals.append(["spot %s" % str(r["id"]), float(r["value"]), r["col"]])
	var spec := StrengthColours3D.of_block(view.map_block)
	for p in spec.get("plates", []):
		vals.append(["3D plate %d" % int(p["index"]), float(p["value"]), p["col"]])
	for sp in spec.get("spots", []):
		vals.append(["3D spot %s" % str(sp["id"]), float(sp["value"]), sp["col"]])
	for v in vals:
		if is_nan(float(v[1])) or float(v[1]) == 0.0:
			continue   # no figure, or no push reaches it: drawn grey by design
		var want: Color = StrengthMapCanvas.OVER if float(v[1]) > 1.0 + 1.0e-9 else StrengthMapCanvas.ramp(float(v[1]))
		if not (v[2] as Color).is_equal_approx(want):
			bad.append("%s value %s colour %s want %s" % [v[0], v[1], v[2], want])
	return bad


## ITEM 7f: the ARMS follow their rows too. On the limit scale every pushed arm whose row is over (times < 1) has a pink over area on the map, some of
## it outside every body plate (seen, not hidden under a pink plate), and pink in its 3D strip; an arm whose row holds has neither; and no arm slice
## corner past 1 is drawn in a ramp colour (the yellow top of the ramp read as "holds"). Read from the plan and the 3D spec, not from colour_of.
static func arm_colour_problems(view: PushCasesView) -> Array:
	var bad: Array = []
	var blk := view.map_block
	var cv := blk.canvas
	if cv.scale_mode != StrengthMap.COMPARE_LIMIT:
		return bad
	var map := blk.map()
	var shapes := blk.shapes()
	var spec := StrengthColours3D.of_block(blk)
	var plates_px: Array = []
	for pl in shapes.get("plates", []):
		if not bool(pl["arm"]):
			plates_px.append(cv._px_poly(pl["outline"]))
	for ii in (shapes.get("insts", []) as Array).size():
		var ai := int(shapes["insts"][ii]["arm"])
		if not cv.is_pushed(ii) or not bool(map["arms"][ai]["profile"]["known"]):
			continue
		var t := float(map["arms"][ai]["times"])
		var over := is_finite(t) and t < 1.0 and str(map["arms"][ai].get("decided_by", "bending")) == "bending"
		var seen := 0.0
		var any_fill := false
		for f in TestBodyScreen.items(view, "fill", "over"):
			if int(f.get("inst", -1)) != ii:
				continue
			any_fill = true
			var rest: Array = [f["poly"]]
			for pp in plates_px:
				var nxt: Array = []
				for r in rest:
					nxt.append_array(Geometry2D.clip_polygons(r, pp))
				rest = nxt
			for r in rest:
				seen += absf(_area(r))
		var lut_over := false
		for a in spec.get("arms", []):
			if int(a["inst"]) == ii:
				for c in a["lut"]:
					lut_over = lut_over or (c as Color).is_equal_approx(StrengthMapCanvas.OVER)
		var nm := str(shapes["insts"][ii].get("name", ii))
		if over and (not any_fill or seen < 4.0 or not lut_over):
			bad.append("arm %s row %.2fx over but map pink %s (%.1f px2 outside the plates), 3D pink %s" % [nm, 1.0 / t, any_fill, seen, lut_over])
		if not over and is_finite(t) and t >= 1.0 and (any_fill or lut_over):
			bad.append("arm %s holds (%.2fx) but is drawn pink" % [nm, t])
		var fills := TestBodyScreen.items(view, "fill", "slice")
		var sl_all: Array = (shapes["slices"] as Array).filter(func(x): return cv.is_pushed(int(x["inst"])))
		if fills.size() == sl_all.size():
			for k in fills.size():
				if int(fills[k]["inst"]) != ii:
					continue
				var sv: PackedFloat64Array = sl_all[k]["s"]
				for c in (fills[k]["cols"] as PackedColorArray).size():
					var v := cv.value_at_s(ai, sv[c])
					if v > 1.0 + 1.0e-9 and not (fills[k]["cols"][c] as Color).is_equal_approx(StrengthMapCanvas.OVER):
						bad.append("arm %s slice corner at %.1f mm reads %.2f but is drawn %s" % [nm, sv[c], v, fills[k]["cols"][c]])
						break
		else:
			bad.append("slice items %d vs pushed slices %d" % [fills.size(), sl_all.size()])
		var top := -INF
		for sv in map["arms"][ai]["profile"]["s_mm"]:
			top = maxf(top, cv.value_at_s(ai, float(sv)))
		if over and absf(top - 1.0 / t) > 1.0e-6 * top:
			bad.append("arm %s: drawn top %.4f is not its row's %.4f" % [nm, top, 1.0 / t])
	return bad


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a * 0.5


## The largest shown body value at or below 1.5 and above 1 (a figure the colour rule must call pink), or NAN: the fixture that makes the colour check bite.
static func near_over(view: PushCasesView) -> float:
	var best := NAN
	for f in TestBodyScreen.items(view, "fill", "body") + TestBodyScreen.items(view, "spot"):
		var v := float(f["value"])
		if v > 1.0 + 1.0e-9 and v <= 1.5:
			best = v
	return best


## Item 7e (review 4, items 5, 6, 8): for EVERY push, the Arms headline, its map line, the map's worst-place legend, the 3D frame's hottest part and
## the Tests tab's push row name the same part at the same figure; the Tests tab's list (summary and every row) does not move with the Arms
## picker; and every body colour on the map and in 3D is the colour its shown value demands, on both scales.
static func _every_push(tree: SceneTree) -> Array:
	var out: Array = []
	var st: Stage = await stage(tree, Vector2i(1280, 800), PushCases.HOVER)
	var sheet := st.ds.part_sheet
	var lists: Dictionary = {}
	var near := NAN
	for id in PushCases.IDS:
		if str(id) == PushCases.OWN:
			continue
		sheet.show_tab("arms")
		for i in 4:
			await tree.process_frame
		st.view.select_case(str(id))
		for i in 8:
			await tree.process_frame
		var view := st.view
		var first := view.map_block.first_break()
		var name := str(first.get("name", ""))
		var ft := float(first.get("times", NAN))
		var fig := str(PushCases.times_figure(ft, bool(view._answer["case"]["upper_limit"]))["value"])
		var head := headline_text(view)
		var line_text: String = view._joint_first.text
		var wp := view.map_block.worst_place_text()
		var hot := TestBodyScreen.hottest_problem(view)
		var cols := colour_problems(view)
		view.map_block.set_scale_mode(StrengthMap.COMPARE_LIMIT)
		for i in 2:
			await tree.process_frame
		cols.append_array(colour_problems(view))
		var arm_cols := arm_colour_problems(view)
		out.append(_r("arm colours %s: on the limit scale an arm whose row is over is pink on the map (some of it outside the body plates) and in 3D, an arm that holds is not" % id, arm_cols.is_empty(), str(arm_cols)))
		var hot_lim := TestBodyScreen.hottest_problem(view)
		if is_nan(near):
			near = near_over(view)
		view.map_block.set_scale_mode(StrengthMap.COMPARE_PLACES)
		sheet.show_tab("tests")
		for i in 6:
			await tree.process_frame
		var tab := sheet.tab("tests") as FrameTestsTab
		var row := {}
		for r in tab.rows:
			if str(r["id"]) == "push_" + str(id):
				row = r
		var named_ok := str(first.get("which", "")) == FirstBreak.ARM or str(row.get("limit", "")).contains(name)
		out.append(_r("one verdict %s: headline, map line, legend, Tests push row name %s at %s, and the 3D frame's hottest part is it on both scales" % [id, name, fig],
			name != "" and head.contains(name) and head.contains(fig) and line_text.contains(name) and wp.contains(name) and not row.is_empty()
			and absf(float(row.get("margin", NAN)) - ft) <= 1.0e-9 * maxf(1.0, ft) and named_ok and hot == "" and hot_lim == "",
			"%s %s | head %s | line %s | legend %s | row %s %s | 3D %s / %s" % [name, ft, head, line_text, wp, row.get("margin"), row.get("limit"), hot, hot_lim]))
		out.append(_r("colours %s: every body plate and spot on the map and in 3D carries the colour of its shown value (pink past 1, else the ramp), both scales" % id, cols.is_empty(), str(cols.slice(0, 4))))
		var lst: Array = [tab.summary_label.text]
		for r in tab.rows:
			lst.append("%s %s %s" % [r["id"], r["result"], r.get("margin", "")])
		lists[str(id)] = lst
	out.append(_r("colours: the run met a body value between 1 and 1.5 on the limit scale (%s), so a pink threshold moved off 1 is seen" % near, not is_nan(near)))
	var base: Array = lists.values()[0]
	var moved: Array = []
	for k in lists:
		if lists[k] != base:
			for j in maxi((lists[k] as Array).size(), base.size()):
				var a := str(base[j]) if j < base.size() else "-"
				var b := str(lists[k][j]) if j < (lists[k] as Array).size() else "-"
				if a != b:
					moved.append("%s: %s -> %s" % [k, a, b])
					break
	out.append(_r("Tests list: the summary and every row are the same whichever push the Arms tab shows (%d pushes)" % lists.size(), lists.size() == PushCases.IDS.size() - 1 and moved.is_empty(), str(moved)))
	drop(st)
	return out


static func _shot(_tree: SceneTree, _st: Stage, _name: String) -> void:
	pass


static func _clean() -> void:
	var d := DirAccess.open(SCRATCH)
	if d != null:
		for f in d.get_files():
			d.remove(f)


static func _tap_undo(tree: SceneTree) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_Z
		e.physical_keycode = KEY_Z
		e.pressed = pressed
		e.meta_pressed = true
		tree.root.push_input(e)
		await tree.process_frame


static func _round_case(tree: SceneTree, what: String, one_plate: bool) -> Array:
	var out: Array = []
	var st: Stage = await stage(tree, Vector2i(1280, 800), PushCases.FULL, true)
	var view := st.view
	var bb: BodyBlock = view.body_block
	var bodies: Array = BodyPlates.body_indices(st.session.frame_document())
	var chosen := -1
	if one_plate:
		for i in bodies:
			if str(st.session.frame_document().plates[int(i)]["role"]) == AirframeDocument.ROLE_BOTTOM:
				chosen = int(i)
		bb.picker.select(1 + bodies.find(chosen))
		bb.picker.item_selected.emit(1 + bodies.find(chosen))
	var targets: Array = [chosen] if one_plate else bodies
	var before_spots: Array = spots_of(view).duplicate(true)
	var flagged0 := before_spots.filter(func(sp): return str(sp["state"]) == BodyPlates.FLAGGED and targets.has(int(sp["plate"])))
	var plates0: Dictionary = view.map_block.body()["plates"].duplicate(true)
	var depth0 := st.session._undo.size()
	var sharp_before := {}
	for i in bodies:
		sharp_before[int(i)] = BodyPlates.sharp_corners(st.session.frame_document(), int(i)).size()
	st.details.scroll_to_control(bb)
	for i in 6:
		await tree.process_frame
	var enabled := not bb.round_button.disabled and bb.round_button.is_visible_in_tree()
	await click(tree, bb.round_button)
	for i in 14:
		await tree.process_frame
	var after_spots := spots_of(view)
	var doc := st.session.frame_document()
	out.append(_r("rounding %s: the real click pressed an enabled button (setup)" % what, enabled and flagged0.size() >= 1, "enabled %s, %d flagged on the target" % [enabled, flagged0.size()]))
	var steps := st.session._undo.size() - depth0
	out.append(_r("rounding %s: exactly one undo step, named 'Round sharp corners' (the words, not the constant)" % what, steps == 1 and str((st.session._undo.back() as Dictionary).get(DesignSession.STEP_KEY, "")) == "Round sharp corners", "%d steps" % steps))
	var now := after_spots.filter(func(sp): return flagged0.any(func(f): return str(f["id"]) == str(sp["id"])))
	out.append(_r("rounding %s: each rounded corner's margin goes from flagged to a number" % what, now.size() == flagged0.size() and now.all(func(sp): return str(sp["state"]) == BodyPlates.OK and is_finite(float(sp["times"]))), str(now.map(func(sp): return [sp["state"], sp["times"]]))))
	var plates1: Dictionary = view.map_block.body()["plates"]
	var drop_bad: Array = []
	for k in plates0:
		if plates1.has(k) and str(plates0[k]["state"]) == BodyPlates.OK and str(plates1[k]["state"]) == BodyPlates.OK and float(plates1[k]["times"]) < float(plates0[k]["times"]) * (1.0 - 1.0e-6):
			drop_bad.append("plate %s %s -> %s" % [k, plates0[k]["times"], plates1[k]["times"]])
	out.append(_r("rounding %s: no plate's margin drops" % what, drop_bad.is_empty() and plates1.size() == plates0.size(), str(drop_bad)))
	var left := 0
	for i in bodies:
		left += BodyPlates.sharp_corners(doc, int(i)).size()
	var want_left := 0
	for i in bodies:
		if not targets.has(int(i)):
			want_left += int(sharp_before[int(i)])
	out.append(_r("rounding %s: the chosen plate%s have no sharp corner left%s" % [what, "" if one_plate else "s", ", the other plate keeps its own" if one_plate else ""], left == want_left, "left %d, want %d" % [left, want_left]))
	# Item 7e: Cmd+Z by a synthetic key press takes the rounding back and the sheet's status line says so in words; the next edit (a second
	# real click on the button) clears that line, so "Undid" is never left up describing something it did not do.
	var stl: Label = st.ds.part_sheet.header.status_label
	await _tap_undo(tree)
	for i in 10:
		await tree.process_frame
	var said := stl.text
	var fb_said: String = st.ds.file_bar.status_label.text if st.ds.file_bar != null else said
	var back_sharp := 0
	for i in bodies:
		back_sharp += BodyPlates.sharp_corners(st.session.frame_document(), int(i)).size()
	out.append(_r("rounding %s: a real Cmd+Z puts the sharp corners back and the status line reads 'Undid: Round sharp corners'" % what, said == "Undid: Round sharp corners" and fb_said == said and back_sharp > left, "'%s' / '%s', sharp %d" % [said, fb_said, back_sharp]))
	await click(tree, bb.round_button)
	for i in 14:
		await tree.process_frame
	var fb_now: String = st.ds.file_bar.status_label.text if st.ds.file_bar != null else ""
	out.append(_r("rounding %s: the next rounding clears the stale 'Undid' line on the sheet and the file bar" % what, not stl.text.begins_with("Undid") and not fb_now.begins_with("Undid"), "'%s' / '%s'" % [stl.text, fb_now]))
	doc = st.session.frame_document()
	# save, quit, reopen: the rounded corners are in the file
	var want_doc := JSON.stringify(doc.to_dictionary())
	var path: String = st.shell.container.path
	st.shell._on_autosave_tick()
	drop(st)
	var boot := DesignApp.new()
	tree.root.add_child(boot)
	await tree.process_frame
	var ds2 := boot.show_design_space()
	var back := JSON.stringify(ds2.session.frame_document().to_dictionary()) if ds2 != null else ""
	var same_path: bool = boot.container != null and boot.container.path == path
	var sharp_back := 0
	if ds2 != null:
		for i in BodyPlates.body_indices(ds2.session.frame_document()):
			sharp_back += BodyPlates.sharp_corners(ds2.session.frame_document(), int(i)).size()
	out.append(_r("rounding %s: save and reopen keeps the rounded corners" % what, same_path and back == want_doc and sharp_back == left, "same path %s, same drawing %s, sharp after reopen %d (want %d)" % [same_path, back == want_doc, sharp_back, left]))
	boot.get_parent().remove_child(boot)
	boot.free()
	return out
