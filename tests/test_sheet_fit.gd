class_name TestSheetFit
extends RefCounted
## The part sheet FITS THE WINDOW at every UI zoom. Re-test 4 found that at 1.5x zoom (1280x800 window = 853x533 points) the frame sheet
## ran off the window: the tab row past the right edge, the Shape canvas cut at the bottom right, the Arms tab's left column missing.
##
## In the TREE (layout only happens there), at 1280x800 and 1024x600, at UI zoom 1.0 / 1.25 / 1.5 (the root's content_scale_factor, as
## DesignApp sets it from app_settings.json), for every tab of the frame sheet and of the flight controller's (the other long strip):
##   - the sheet's window, Back, the title, every tab button and the status line lie inside the viewport rect;
##   - the shown tab needs no sideways scroll (its stack is no wider than the body scroll);
##   - every main control of the tab (its own children, and every visible Button / Range / LineEdit / OptionButton in it that is not
##     inside a scroll of its own; the Shape canvas) lies inside the viewport rect, once the sheet has scrolled it into view.
##
## MUTATIONS (each makes the named cases fail):
##   - PartSheet._reflow: tabs always stay on the bar: every 1.5x case fails (the tab buttons and the window run past the right edge).
##   - FrameFiguresTab._fit_widths: never stack (vertical = false): the Hardware cases at 1.25x / 1.5x fail (sideways overflow).
##   - FrameFiguresTab.available_width: return the tab's own width: the same Hardware cases fail (the tab can never see it is narrow).
##   - PartSheet body: a bare Control again (no scroll): tall tabs (Sheet at 1.5x) put controls below the window.

const SIZES := [Vector2i(1280, 800), Vector2i(1024, 600)]
const ZOOMS := [1.0, 1.25, 1.5]
const CATEGORIES := ["frame", "flight_controller"]
## Half a pixel for fractional zoom.
const EPS := 0.5


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var saved_size := tree.root.size
	var saved_zoom := tree.root.content_scale_factor
	var counted := 0
	for sz in SIZES:
		for zoom in ZOOMS:
			for cat in CATEGORIES:
				var part: Array = await _one(tree, sz, zoom, cat)
				counted += part.size()
				out.append_array(part)
	tree.root.content_scale_factor = saved_zoom
	tree.root.size = saved_size
	# One result per tab per configuration, plus the bar: a section dying part way would otherwise pass quietly.
	var want := 0
	for cat in CATEGORIES:
		want += (PartSheetTabs.for_category(cat).size() + 1) * SIZES.size() * ZOOMS.size()
	out.append(TestResult.new("sheet fit: every configuration and tab was checked (%d of %d)" % [counted, want], counted == want, ""))
	for sz in SIZES:
		out.append(await _x8_push_line(tree, sz))
	tree.root.content_scale_factor = saved_zoom
	tree.root.size = saved_size
	return out


static func _inside(r: Rect2, view: Rect2) -> bool:
	return r.position.x >= view.position.x - EPS and r.position.y >= view.position.y - EPS \
		and r.end.x <= view.end.x + EPS and r.end.y <= view.end.y + EPS


static func _name(c: Control) -> String:
	var t := ""
	if c is Button:
		t = " '%s'" % (c as Button).text
	elif c is Label:
		t = " '%s'" % (c as Label).text.substr(0, 20)
	return "%s%s %s" % [c.name, t, c.get_global_rect()]


static func _one(tree: SceneTree, sz: Vector2i, zoom: float, cat: String) -> Array:
	var out: Array = []
	tree.root.size = sz
	tree.root.content_scale_factor = zoom
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet(cat, "sheet")
	await tree.process_frame
	await tree.process_frame
	var ps := ds.part_sheet
	var view := tree.root.get_visible_rect()
	var at := "%dx%d at %.2fx (%dx%d points), %s" % [sz.x, sz.y, zoom, view.size.x, view.size.y, cat]
	var bar_out: Array = []
	for c in [ps.window, ps.header.back_button, ps.title_label, ps.status_label, ps.body_scroll] + ps.tab_buttons.values():
		if not _inside((c as Control).get_global_rect(), view):
			bar_out.append(_name(c))
	out.append(TestResult.new("sheet fit: %s: the window, Back, title, every tab and the status lie inside the viewport" % at, bar_out.is_empty(), str(bar_out)))
	for t in ps.tab_ids():
		ps.show_tab(t)
		await tree.create_timer(0.2).timeout
		await tree.process_frame
		var tab := ps.tab(t)
		var bad: Array = []
		if ps.body.size.x > ps.body_scroll.size.x + EPS:
			bad.append("needs sideways scroll: tab %d wide in %d" % [ps.body.size.x, ps.body_scroll.size.x])
		var mains := _mains(tab, tab)
		if t == "shape":
			mains.append((tab as FrameShapeTab).workbench.editor)
		for m in mains:
			var area := ps.body_scroll.get_global_rect().intersection(view)
			if (m as Control).size.y > area.size.y:
				# Too tall to show whole: scroll its top to the top of the sheet's scroll.
				ps.body_scroll.scroll_vertical += int((m as Control).get_global_rect().position.y - area.position.y)
			else:
				ps.body_scroll.ensure_control_visible(m)
			await tree.process_frame
			var r := (m as Control).get_global_rect()
			# A control taller than the scroll area cannot lie wholly inside it: its top and its sides must.
			var ok := _inside(r, view) if r.size.y <= area.size.y + EPS \
				else (r.position.x >= view.position.x - EPS and r.end.x <= view.end.x + EPS and area.has_point(r.position + Vector2(EPS, EPS)))
			if not ok:
				bad.append(_name(m))
		out.append(TestResult.new("sheet fit: %s: the %s tab's %d main controls lie inside the viewport" % [at, t, mains.size()],
			bad.is_empty() and mains.size() > 0, str(bad.slice(0, 4))))
		ps.body_scroll.scroll_vertical = 0
	ds.get_parent().remove_child(ds)
	ds.free()
	return out


## The tab's own visible children, and every visible input under it that is not inside a scroll of its own (that one is reached by
## scrolling the inner scroll, which is the tab's business; the inner scroll itself is a child or input checked here).
static func _mains(tab: Control, node: Node) -> Array:
	var out: Array = []
	for k in node.get_children():
		if not (k is Control) or not (k as Control).visible:
			continue
		var c := k as Control
		if node == tab or c is BaseButton or c is Range or c is LineEdit:
			if c.size.x > 0.0 and c.size.y > 0.0 and not (c is ScrollBar):
				out.append(c)
		if not (c is ScrollContainer):
			out.append_array(_mains(tab, c))
	return out


## The X8's capped nose hit at 20 m/s (retest 2 of item 9c: at 1280 the long "capped" push line ran off the panel, its tag cut to
## "estima"): the push line wraps, so the whole line fits its box (every wrapped line is inside the label's height) and the line and its
## tag lie inside the sheet's scroll area. MUTATION: the label not wrapping (autowrap off) fails both sizes.
static func _x8_push_line(tree: SceneTree, sz: Vector2i) -> TestResult:
	tree.root.size = sz
	tree.root.content_scale_factor = 1.0
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), PartsCatalog.load_default())
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	var ps := ds.part_sheet
	var cv: CrashView = null
	for t in ps.tab_ids():
		ps.show_tab(t)
		await tree.create_timer(0.2).timeout
		await tree.process_frame
		var found := ps.tab(t).find_children("*", "CrashView", true, false)
		if not found.is_empty() and (found[0] as CrashView).is_visible_in_tree():
			cv = found[0]
			break
	var detail := "no crash view on the frame sheet"
	var ok := false
	if cv != null:
		cv.select_crash(CrashCases.NOSE)
		cv.set_speed(20.0)
		cv.flush()
		await tree.create_timer(0.2).timeout
		await tree.process_frame
		var lab := cv.force_label
		if lab != null and is_instance_valid(lab) and cv.force_tag != null:
			# The Arms tab scrolls in a scroll of its own: bring the line into it, then into the sheet's.
			var sc: Node = lab.get_parent()
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			if sc != null:
				(sc as ScrollContainer).ensure_control_visible(lab)
				await tree.process_frame
			ps.body_scroll.ensure_control_visible(lab)
			await tree.process_frame
			await tree.process_frame
			var area := ps.body_scroll.get_global_rect().intersection(tree.root.get_visible_rect())
			if sc != null:
				area = area.intersection((sc as Control).get_global_rect())
			var font := lab.get_theme_font("font")
			var px := lab.get_theme_font_size("font_size")
			var one_line := font.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var lines := lab.get_line_count()
			var need_h := lines * lab.get_line_height() - 1.0
			var lr := lab.get_global_rect()
			var tag_r := cv.force_tag.get_global_rect()
			var fits_box := lab.text.contains("capped") and (one_line <= lr.size.x + EPS or (lab.autowrap_mode != TextServer.AUTOWRAP_OFF and lines > 1)) \
				and lab.size.y >= need_h and lab.get_visible_line_count() >= lines
			ok = fits_box and _inside(lr, area) and _inside(tag_r, area) and tag_r.position.x >= lr.end.x - EPS
			detail = "root %s visible %s; text %d px wide, label %s, %d lines (%d visible), tag %s, area %s" % [tree.root.size, tree.root.get_visible_rect().size, one_line, lr, lines, lab.get_visible_line_count(), tag_r, area]
		else:
			detail = "no push line shown (in tree %s, known %s): %s" % [cv.is_visible_in_tree(), cv.report().get("known"), _hidden_chain(cv)]
	ds.get_parent().remove_child(ds)
	ds.free()
	return TestResult.new("sheet fit: %dx%d: the X8's capped nose-hit push line fits its box and lies, with its tag, inside the sheet" % [sz.x, sz.y], ok, detail)


static func _hidden_chain(n: Node) -> String:
	var out: Array = []
	while n != null:
		if n is CanvasItem and not (n as CanvasItem).visible:
			out.append("%s(%s)" % [n.name, n.get_class()])
		n = n.get_parent()
	return "hidden: " + str(out)
