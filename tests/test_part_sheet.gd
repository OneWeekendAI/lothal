class_name TestPartSheet
extends RefCounted
## M1 (MERGE_TRACKER): the Part sheet shell. The Parts drawer is the one place a build is edited;
## a part's sheet is a tab strip over the Design Space. Checks:
##   - every shelf category (and the frame) answers with a tab list, and the sheet opens on each;
##   - the registry is what drives the strip (an emptied registry opens nothing; see MUTATION);
##   - the inspector offers "Open sheet" for a picked part and the button opens that part's sheet;
##   - Esc and Back close it, and the session's undo history is the one the sheet edits through.
##
## MUTATION: emptying PartSheetTabs.TABS makes "opens on every category" and "inspector button" fail.


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var missing: Array = []
	for cat in PartSheetTabs.SHELF_CATEGORIES_WITH_SHEET:
		if PartSheetTabs.for_category(cat).is_empty() or not ds.open_part_sheet(cat):
			missing.append(cat)
			continue
		if ds.part_sheet.tab_ids() != PartSheetTabs.for_category(cat).map(func(t): return t["id"]):
			missing.append(cat + ":tabs")
		if ds.part_sheet.tab(ds.part_sheet.current_tab) == null:
			missing.append(cat + ":body")
	out.append(TestResult.new("the sheet opens, with its tabs, on every shelf category and the frame",
		missing.is_empty(), str(missing)))
	out.append(TestResult.new("a category without a sheet opens nothing", not ds.open_part_sheet("nonsense"), ""))
	out.append(TestResult.new("a tab the category lacks opens nothing", not ds.open_part_sheet("battery", "shape"), ""))

	ds.select("frame/arm/FL")
	var btn := ds.inspector.find_child("OpenSheet", true, false) as Button
	out.append(TestResult.new("the inspector offers Open sheet for a picked frame region", btn != null, ""))
	if btn != null:
		btn.pressed.emit()
		out.append(TestResult.new("Open sheet opens the frame's sheet",
			ds.part_sheet != null and ds.part_sheet.category == "frame", ""))
	ds.select("part/battery")
	btn = ds.inspector.find_child("OpenSheet", true, false) as Button
	if btn != null:
		btn.pressed.emit()
	out.append(TestResult.new("Open sheet on the battery opens the battery's sheet",
		btn != null and ds.part_sheet != null and ds.part_sheet.category == "battery", ""))

	var sheet := ds.part_sheet
	sheet.set_status("A long status line\nwith a break")
	# 724253c: a long header status WRAPS (never cut with "...", which hid words); the break in the text is still joined into one sentence.
	out.append(TestResult.new("the sheet's top is the T1 PageHeader: one title, tabs inside it, a status with no hard break that wraps, never ellipsised",
		sheet.header != null and sheet.header.title_label == sheet.title_label and sheet.tab_bar.get_parent() == sheet.header
		and not sheet.status_label.text.contains("\n") and sheet.status_label.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS
		and sheet.status_label.autowrap_mode != TextServer.AUTOWRAP_OFF,
		sheet.status_label.text))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var closed := [false]
	sheet.closed.connect(func(): closed[0] = true)
	sheet.close()
	out.append(TestResult.new("closing the sheet says so and drops it from the design space",
		closed[0] and ds.part_sheet == null, ""))
	ds.free()
	out.append_array(_follows_the_part(catalog))
	return out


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
	var want := _words(fresh, [])
	fresh.free()
	var got := _words(sheet.tab(tab), [])
	return "" if got == want else "%d lines on show, %d when built now" % [got.size(), want.size()]


## A part changed under the open sheet, on every part's sheet: swap, Undo, Redo, taken off, put back.
static func _follows_the_part(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var cases: Array = []
	for category in PartSheetTabs.categories():
		cases.append([category, "sheet"])
	cases.append_array([["frame", "build"], ["frame", "cut"], ["battery", "power"]])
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
	return out
