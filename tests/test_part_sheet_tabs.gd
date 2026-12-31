class_name TestPartSheetTabs
extends RefCounted
## A part changed under its open sheet: every tab of every sheet reads as it would opened afresh. Split in three so the parts can run
## side by side.


## Every line on show under `n` (a hidden page and what is about to be freed are not on show).
static func _words(n: Node, out: Array) -> Array:
	if n.is_queued_for_deletion() or (n is CanvasItem and not (n as CanvasItem).visible):
		return out
	if n is Label and (n as Label).text != "":
		out.append((n as Label).text)
	for c in n.get_children():
		_words(c, out)
	return out


## What an open sheet must read as: the fitted part's name, and the tab as it is when built now.
static func _stale(ds: DesignSpace, category: String, tab: String) -> String:
	var sheet := ds.part_sheet
	var id := String(ds.session.selection.get(category, ""))
	var part := ds._catalog.get_part(id)
	var title := category.capitalize() if part.is_empty() else String(part["name"])
	if sheet.title_label.text != title:
		return "title '%s', fitted '%s'" % [sheet.title_label.text, title]
	var fresh := PartSheetTabs.build(category, tab, ds, sheet)
	if fresh.has_method("on_shown"):
		fresh.call("on_shown")   # some tabs work their figures out when they are brought to the front
	var want := _words(fresh, [])
	fresh.free()
	var got := _words(sheet.tab(tab), [])
	return "" if got == want else "%d lines on show, %d when built now" % [got.size(), want.size()]


## A part changed under the open sheet, on every part's sheet: swap, Undo, Redo, taken off, put back.
static func run(part: int, parts: int) -> Array:
	var catalog := PartsCatalog.load_default()
	var out: Array = []
	var cases: Array = []
	var n := 0
	for category in PartSheetTabs.categories():
		for t in PartSheetTabs.for_category(category):
			if n % parts == part and String(t["id"]) != "bench":   # a bench is raised only on screen; it has its own check below
				cases.append([category, String(t["id"])])
			n += 1
	var swapped: Array = []
	for row in cases:
		var category: String = row[0]
		var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
		var other := ""
		for p in catalog.list_category(category):
			var id := String(p["part_id"])
			if other == "" and id != String(ds.session.selection.get(category, "")) and not PartsCatalog.is_custom(id) \
					and PartSwap.judge(ds.session, catalog, category, id, false)["ok"]:
				other = id
		ds.open_part_sheet(category, row[1])
		var wrong: Array = []
		var first := String(ds.session.selection.get(category, ""))
		var steps := {"swap": func(): return ds.session.swap_frame(catalog, other) if category == "frame" else ds.session.swap(catalog, category, other),
			"undo": func(): ds.session.undo(), "redo": func(): ds.session.redo()}
		if category != "frame":
			steps["taken off"] = func(): ds.session.remove(category)
			steps["put back"] = func(): ds.session.undo()
		for step in steps:
			(steps[step] as Callable).call()
			var id := String(ds.session.selection.get(category, ""))
			if step == "swap" and id == other and id != first:
				swapped.append(category)
			if step == "undo" and id != first:
				wrong.append("undo left %s" % id)
			var said := _stale(ds, category, row[1])
			if said != "":
				wrong.append("%s: %s" % [step, said])
		out.append(TestResult.new("%s sheet, %s tab: follows a swap, undo, redo and removal" % row, wrong.is_empty(), str(wrong)))
		ds.free()
	out.append(TestResult.new("every sheet had another part to swap in", swapped.size() == cases.size(), str(swapped)))
	if part != 0:
		return out
	# A bench is built again for the new part; a tab with nothing of the part on it is left alone.
	var ds2 := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds2.open_part_sheet("motor", "bench")
	var bench := ds2.part_sheet.tab("bench")
	ds2.session.swap(catalog, "battery", "battery_4s_650")
	var kept := ds2.part_sheet.tab("bench") == bench
	ds2.session.remove("motor")
	out.append(TestResult.new("motor bench: kept when another part changes, built again when the motor does",
		kept and ds2.part_sheet.tab("bench") != bench, ""))
	ds2.free()
	out.append_array(_one_tab_each(catalog))
	out.append_array(_shape_canvas(catalog))
	return out


## A rebuilt tab replaces the old one, and a tab out of sight has caught up by the time it is shown.
static func _one_tab_each(catalog: PartsCatalog) -> Array:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.open_part_sheet("frame", "build")
	ds.part_sheet.show_tab("sheet")
	var before := ds.part_sheet.body.get_child_count()
	ds.session.swap_frame(catalog, "heavy_lift_frame_x4_1200_tube")
	var out: Array = [TestResult.new("a rebuilt Sheet tab leaves no old one under it", ds.part_sheet.body.get_child_count() == before,
		"%d, then %d" % [before, ds.part_sheet.body.get_child_count()])]
	ds.part_sheet.show_tab("build")
	var said := _stale(ds, "frame", "build")
	out.append(TestResult.new("a hidden Build tab shows the new frame when brought back", said == "", said))
	ds.free()
	return out


static func _drawn(ds: DesignSpace) -> String:
	return (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.editor.document.name


## The Shape canvas between a frame that can be edited (the 5 inch) and one that cannot (the tube X4).
static func _shape_canvas(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var x4 := "heavy_lift_frame_x4_1200_tube"
	var x4_name := String(catalog.get_part(x4)["name"])
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	var five := ds.session.frame_document().name
	ds.session.swap_frame(catalog, x4)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	out.append(TestResult.new("Shape opens on a copy of the X4", _drawn(ds).begins_with(x4_name) and not shape.seam_live, _drawn(ds)))
	ds.session.undo()
	out.append(TestResult.new("Undo to the 5 inch: the canvas shows it and its edits fly", _drawn(ds) == five and shape.seam_live, _drawn(ds)))
	ds.session.redo()
	out.append(TestResult.new("Redo to the X4: the canvas shows it, as a copy", _drawn(ds).begins_with(x4_name) and not shape.seam_live, _drawn(ds)))
	ds.part_sheet.show_tab("sheet")
	ds.session.undo()
	ds.part_sheet.show_tab("shape")
	out.append(TestResult.new("Undone on another tab: Shape shows the 5 inch when brought back", _drawn(ds) == five and shape.seam_live, _drawn(ds)))
	# An edit waiting to be handed over when the frame changes belongs to the old frame.
	shape.workbench._on_add_plate()
	ds.session.swap_frame(catalog, x4)
	out.append(TestResult.new("a waiting edit is not handed to the next frame", not shape.flush() and _drawn(ds).begins_with(x4_name), _drawn(ds)))
	# The person's own drawing is never thrown away.
	shape.workbench._on_layout_chosen("hex_v")
	var mine := JSON.stringify(shape.workbench.editor.document.to_dictionary())
	ds.session.undo()
	out.append(TestResult.new("a draft on the canvas stays when the fitted frame changes",
		JSON.stringify(shape.workbench.editor.document.to_dictionary()) == mine and not shape.seam_live, _drawn(ds)))
	out.append(TestResult.new("and the header says it does not fly, naming the frame that does",
		ds.part_sheet.status_label.text == FrameShapeTab.draft_status(_drawn(ds), String(catalog.get_part(ds.session.selection["frame"])["name"])), ds.part_sheet.status_label.text))
	ds.free()
	out.append_array(_redo_past_a_swap(catalog))
	return out


static func _canvas(ds: DesignSpace) -> String:
	var d := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.editor.document.to_dictionary()
	d.erase("id")   # a copy gets a new id each time it is made
	return JSON.stringify(d)


## What was undone on the canvas comes back with Redo, also when the undo went on past a swap of the frame. Undo and Redo here are
## the Design Space's own, as the keys call them.
static func _redo_past_a_swap(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var x4 := "heavy_lift_frame_x4_1200_tube"
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	var five := String(ds.session.selection["frame"])
	ds.session.swap_frame(catalog, x4)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	shape.workbench._on_add_plate()
	shape.workbench._on_add_plate()
	var drawn := _canvas(ds)
	for i in 3:
		ds.undo()
	var back := String(ds.session.selection["frame"])
	for i in 3:
		ds.redo()
	out.append(TestResult.new("two plates on the X4 copy, undone past the swap and redone: both are back",
		back == five and ds.session.selection["frame"] == x4 and _canvas(ds) == drawn, back))
	# Undone on the canvas, then the swap undone and redone on another tab.
	ds.undo()
	ds.part_sheet.show_tab("sheet")
	ds.session.undo()
	ds.part_sheet.show_tab("shape")
	ds.part_sheet.show_tab("sheet")
	ds.session.redo()
	ds.part_sheet.show_tab("shape")
	ds.redo()
	out.append(TestResult.new("swap undone and redone on the Sheet tab: the canvas's own redo is still there", _canvas(ds) == drawn, ""))
	ds.free()

	ds = DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.session.swap_frame(catalog, x4)
	ds.session.swap_frame(catalog, five)
	ds.open_part_sheet("frame", "shape")
	shape = ds.part_sheet.tab("shape") as FrameShapeTab
	shape.workbench._on_layout_chosen("hex_v")
	shape.workbench._on_add_plate()
	drawn = _canvas(ds)
	for i in 3:
		ds.undo()
	back = String(ds.session.selection["frame"])
	for i in 3:
		ds.redo()
	out.append(TestResult.new("a layout and its plate, undone past a swap and redone: both are back",
		back == x4 and ds.session.selection["frame"] == five and _canvas(ds) == drawn and not shape.seam_live, back))
	# While another tab is in front the header is that tab's, and the canvas waits.
	ds.part_sheet.show_tab("sheet")
	ds.part_sheet.set_status("mine")
	ds.session.swap_frame(catalog, x4)
	out.append(TestResult.new("a hidden Shape tab writes nothing in the header", ds.part_sheet.status_label.text == "mine",
		ds.part_sheet.status_label.text))
	ds.free()

	# Undone on Shape after the frame changed on another tab.
	ds = DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.session.swap_frame(catalog, x4)
	ds.open_part_sheet("frame", "shape")
	shape = ds.part_sheet.tab("shape") as FrameShapeTab
	shape.workbench._on_add_plate()
	drawn = _canvas(ds)
	ds.part_sheet.show_tab("sheet")
	ds.session.undo()
	ds.part_sheet.show_tab("shape")
	var five_name := String(catalog.get_part(five)["name"])
	out.append(TestResult.new("the X4 copy with a plate stays, and the header says the 5 inch flies", _canvas(ds) == drawn
		and ds.part_sheet.status_label.text == FrameShapeTab.draft_status(_drawn(ds), five_name), ds.part_sheet.status_label.text))
	ds.undo()
	ds.part_sheet.show_tab("sheet")
	ds.session.redo()
	ds.part_sheet.show_tab("shape")
	ds.redo()
	out.append(TestResult.new("plate undone while the 5 inch was fitted: Redo brings it back with the X4", _canvas(ds) == drawn
		and ds.session.selection["frame"] == x4, ""))
	# A newer edit ends what was undone before it, whatever frames came between.
	ds.undo()
	shape.workbench._on_layout_chosen("quad_plus")
	var newer := _canvas(ds)
	ds.session.swap_frame(catalog, five)
	ds.undo()
	ds.undo()
	ds.redo()
	out.append(TestResult.new("Redo brings back the newer drawing, never the plate it replaced", _canvas(ds) == newer, _drawn(ds)))
	ds.free()

	# A layout undone on the 5 inch, then another frame and back: the step that moved the design says what is not flying.
	ds = DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.session.swap_frame(catalog, x4)
	ds.session.swap_frame(catalog, five)
	ds.open_part_sheet("frame", "shape")
	shape = ds.part_sheet.tab("shape") as FrameShapeTab
	shape.workbench._on_layout_chosen("hex_v")
	ds.undo()
	var flies := shape.seam_live
	ds.undo()
	var x4_name := String(catalog.get_part(x4)["name"])
	out.append(TestResult.new("the undo that fits the X4 again says the canvas is not what flies", flies and not shape.seam_live
		and ds.part_sheet.status_label.text.begins_with("Undid: ")
		and ds.part_sheet.status_label.text.ends_with(FrameShapeTab.draft_status(_drawn(ds), x4_name)), ds.part_sheet.status_label.text))
	ds.session.redo()
	out.append(TestResult.new("back on the 5 inch the canvas flies again", shape.seam_live, ds.part_sheet.status_label.text))
	shape.workbench._on_add_plate()
	out.append(TestResult.new("and an edit reaches the design", shape.flush(), ""))
	ds.free()

	# A plate that is not on the fitted frame, undone and redone on the canvas, does not get onto the frame that flies.
	ds = DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.open_part_sheet("frame", "shape")
	shape = ds.part_sheet.tab("shape") as FrameShapeTab
	shape.workbench._on_add_plate()
	shape.workbench._on_layout_chosen("hex_v")
	ds.session.swap_frame(catalog, x4)
	ds.session.swap_frame(catalog, five)
	var flown := _walk_state(ds)[2] as String
	ds.undo()
	ds.undo()
	ds.redo()
	shape.flush()
	out.append(TestResult.new("the canvas's own Redo never changes the frame that flies", _walk_state(ds)[2] == flown and not shape.seam_live,
		ds.part_sheet.status_label.text))
	ds.free()
	return out


## Seeded walks of edits, layouts, frame swaps, undos and redos with Shape in front. Whatever is undone at the end of one, redoing
## everything must end on the same drawing, the same fitted frame and the same frame drawing in the design: nothing is lost. (The
## canvas and the design each keep their own steps, so the order they come back in is not checked.)
static func random_walks(catalog: PartsCatalog, first_seed: int, walks: int) -> TestResult:
	var frames := ["frame_5in_freestyle", "heavy_lift_frame_x4_1200_tube"]
	var wrong: Array = []
	var undone := 0
	for w in walks:
		var rng := RandomNumberGenerator.new()
		rng.seed = first_seed + w
		var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
		ds.open_part_sheet("frame", "shape")
		var shape := ds.part_sheet.tab("shape") as FrameShapeTab
		var did: Array = []
		for step in 8:
			var pick := rng.randi_range(0, 6)
			did.append(["plate", "plate", "layout", "swap", "swap", "undo", "redo"][pick])
			match pick:
				0, 1:
					shape.workbench._on_add_plate()
				2:
					shape.workbench._on_layout_chosen(["hex_v", "quad_plus"][rng.randi_range(0, 1)])
				3, 4:
					ds.session.swap_frame(catalog, frames[0] if String(ds.session.selection["frame"]) == frames[1] else frames[1])
				5:
					ds.undo()
				6:
					ds.redo()
			shape.flush()
		_redo_all(ds)
		var end := _walk_state(ds)
		for again in 2:
			var n := 0
			for i in rng.randi_range(1, 7):
				if ds.undo():
					n += 1
			undone += n
			_redo_all(ds)
			if _walk_state(ds) != end:
				wrong.append("seed %d, %s, then %d undone" % [rng.seed, " ".join(PackedStringArray(did)), n])
				break
		ds.free()
	return TestResult.new("random walks: %d steps undone, all came back" % undone, wrong.is_empty() and undone >= walks * 3,
		"%d of %d walks: %s" % [wrong.size(), walks, str(wrong.slice(0, 5))])


static func _redo_all(ds: DesignSpace) -> void:
	for i in 40:
		if not ds.redo():
			return


static func _walk_state(ds: DesignSpace) -> Array:
	var d := ds.session.frame_document()
	return [_canvas(ds), ds.session.selection["frame"], JSON.stringify(d.to_dictionary()) if d != null else ""]
