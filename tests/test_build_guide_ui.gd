class_name TestBuildGuideUi
extends RefCounted
## Frame item 18, the screen: the frame sheet's Build tab on the stock 5", through the real Part sheet in the tree. One block per
## step with a tick box; the top plate's screws show the 2 mm key, 1.0 N m tagged sourced, the preload line and Loctite 222; the
## motor screws show a grey "no sourced torque" notice; the square check expects 220 mm; a synthetic tick toggle is saved on the
## frame, survives the design file's save and reopen, and an undo removes it. Planted errors must each turn a case red.

const PLANTS := ["tab:tick_not_saved", "tab:grey_shows_number", "tab:lock_shown_on_plastic", "guide:diagonal_radius", "tab:summary_repeats_title", "tab:no_hobby_label", "tab:unsafe_hidden", "tab:session_ticks_not_saved", "guide:no_retighten", "tab:notice_squeezed", "guide:skip_check_standoff", "tab:rows_2400", "ds:keep_doubled"]
const CASES := 16


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _texts(n: Node) -> String:
	var out := PackedStringArray()
	if n is Label:
		out.append((n as Label).text)
	if n is Button:
		out.append((n as Button).text)
	if n is Notice:
		out.append((n as Notice).summary + " " + (n as Notice).why)
	for c in n.get_children():
		out.append(_texts(c))
	return " ".join(out)


## Item 18d: the first sheet a run opens, sized to a window before it enters the tree, laid out at 2460 px in a 1280
## window. Measured against the window (and the root viewport), never against the tab, which was itself 2460 wide.
static func _first_open_fit(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var bad: Array = []
	for win in [Vector2(1280, 800), Vector2(1024, 600)]:
		for tab_id in ["build", "cut", "tests"]:
			var d := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
			d.size = win
			tree.root.add_child(d)
			d.open_part_sheet("frame", "sheet")
			d.part_sheet.show_tab(tab_id)
			for i in 3:
				await tree.process_frame
			# The window is the size the DesignSpace was given (the headless root viewport is not the window).
			var limit: float = win.x + 0.5
			var t := d.part_sheet._built.get(tab_id) as Control
			if t == null:
				bad.append("%d %s: no tab" % [win.x, tab_id])
			else:
				if d.size.x > limit:
					bad.append("%d %s: design space %d" % [win.x, tab_id, d.size.x])
				if t.get_global_rect().end.x > limit:
					bad.append("%d %s: tab ends at %d" % [win.x, tab_id, t.get_global_rect().end.x])
				var rows: Array = (t as FrameBuildTab).step_box.get_children() if t is FrameBuildTab else t.get_children()
				for r in rows:
					if r is Control and (r as Control).is_visible_in_tree() and (r as Control).get_global_rect().end.x > limit:
						bad.append("%d %s: %s ends at %d" % [win.x, tab_id, r.name, (r as Control).get_global_rect().end.x])
			d.queue_free()
			await tree.process_frame
	return bad


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var first_bad: Array = await _first_open_fit(tree, catalog)
	out.append(_r("first sheet opened in the run (X8 Build, Cut, Tests at 1280x800 and 1024x600): the tab and every row fit the window",
		first_bad.is_empty(), "; ".join(PackedStringArray(first_bad.slice(0, 4)))))
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	ds.open_part_sheet("frame", "sheet")
	var sheet := ds.part_sheet
	sheet.show_tab("build")
	await tree.process_frame
	await tree.process_frame
	var tab := sheet._built.get("build") as FrameBuildTab
	var ids: Array = PartSheetTabs.for_category("frame").map(func(t): return t["id"])
	out.append(_r("the frame sheet has a Build tab after Cut that builds a FrameBuildTab", tab != null and ids.find("build") == ids.find("cut") + 1, ids))
	if tab == null:
		ds.queue_free()
		return out
	var top: Node = tab.step_box.get_node_or_null("Step_top")
	var top_text := _texts(top) if top != null else ""
	out.append(_r("each assembly step is a block with a tick box (8 steps, 5 checks)",
		tab.step_box.get_child_count() == 8 and tab.check_box.get_child_count() == 5 and top != null and top.get_node_or_null("Tick") is CheckBox,
		"%d %d" % [tab.step_box.get_child_count(), tab.check_box.get_child_count()]))
	var tq: Node = top.get_node_or_null("Screw/Torque") if top != null else null
	out.append(_r("top plate: 8 x M3 x 8, 2 mm key, 1.0 N m tagged sourced, preload 1642 N, Loctite 222",
		top_text.contains("8 x M3 x 8 mm screw") and top_text.contains("Tool: 2 mm hex key") and top_text.contains("Torque: 1.0 N m")
		and tq != null and (tq.get_child(1) as SourceTag).word == SourceTag.SOURCED and top_text.contains("about 1642 N") and top_text.contains("Thread lock: Loctite 222"), top_text.left(300)))
	var mot: Node = tab.step_box.get_node_or_null("Step_motors")
	var grey: Notice = mot.get_node_or_null("Screw/Torque/TorqueGrey") as Notice if mot != null else null
	out.append(_r("motor screws: grey notice 'tighten by hand-feel; no sourced torque' with the reason, tagged not sourced",
		grey != null and grey.severity == Notice.Severity.INFO and grey.summary == "Torque: " + BuildGuide.NO_TORQUE and grey.why.contains("thread material")
		and (grey.get_parent().get_child(1) as SourceTag).word == SourceTag.NOT_SOURCED, grey.summary if grey != null else "none"))
	var rt: Node = tab.step_box.get_node_or_null("Step_retighten")
	var rtext := _texts(rt) if rt != null else ""
	out.append(_r("carbon creep: a tickable 're-check tightness after the first flights' step with its why on screen",
		rt != null and rt.get_node_or_null("Tick") is CheckBox and rtext.contains("re-check the tightness") and rtext.contains("Why: Clamped carbon relaxes"), rtext.left(200)))
	var sq: Node = tab.check_box.get_node_or_null("Step_check_square")
	out.append(_r("the square check expects both diagonals at 220 mm", sq != null and _texts(sq).contains("Expect M4 to M1 220 mm, M2 to M3 220 mm"), _texts(sq).left(120) if sq != null else ""))
	var sq_note: Notice = sq.get_node_or_null("Check").get_child(0) as Notice if sq != null and sq.get_node_or_null("Check") != null else null
	out.append(_r("the square tolerance is labelled on screen as hobby guidance, not a standard", sq_note != null and sq_note.summary.contains("+/-1 mm (hobby guidance, not a standard)"), sq_note.summary if sq_note != null else "none"))
	var repeats := PackedStringArray()
	for c in tab.check_box.get_children():
		var row: Node = c.get_node_or_null("Check")
		var n: Notice = row.get_child(0) as Notice if row != null else null
		var title := (c.get_node("Tick") as CheckBox).text.split(". ", true, 1)[1]
		if n == null or n.summary.is_empty() or n.summary.begins_with(title) or n.summary == title:
			repeats.append(c.name)
	out.append(_r("no check's notice summary repeats its title (the tick box carries it)", repeats.is_empty() and tab.check_box.get_child_count() == 5, ", ".join(repeats)))
	# Thread lock on a printed plate: never. Set the frame's top plate to PA12 through the session, then read the screen.
	var d := ds.session.frame_document().to_dictionary()
	for p in d["plates"]:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP:
			p["material_id"] = "pa12_sls"
	ds.session.adopt_frame_document(d, true, "test: printed top plate")
	tab.refresh()
	var ptext := _texts(tab.step_box.get_node("Step_top"))
	out.append(_r("with a printed top plate the screen says never use thread lock", ptext.contains("Thread lock: Never") and not ptext.contains("Loctite 222 (low"), ptext.left(200)))
	ds.session.undo()
	tab.refresh()
	# Tick the standoffs step with a synthetic toggle.
	var tick: CheckBox = tab.step_box.get_node("Step_standoffs/Tick") as CheckBox
	tick.button_pressed = true  # emits toggled
	await tree.process_frame
	var saved: AirframeDocument = ds.session.frame_document()
	var reopened: DesignSession = DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(ds.session, "build guide test"))), catalog).get("session")
	var re_doc: AirframeDocument = reopened.frame_document() if reopened != null else null
	out.append(_r("a tick is saved on the frame and survives the design file's save and reopen",
		saved != null and bool(saved.build_ticks.get("standoffs", false)) and re_doc != null and bool(re_doc.build_ticks.get("standoffs", false))
		and tab.summary.text.begins_with("1 of 13"), "%s / %s" % [str(saved.build_ticks) if saved else "", str(re_doc.build_ticks) if re_doc else "no reopen"]))
	var t2: CheckBox = tab.step_box.get_node("Step_standoffs/Tick") as CheckBox
	t2.button_pressed = false
	await tree.process_frame
	out.append(_r("unticking clears it from the frame", ds.session.frame_document() != null and not ds.session.frame_document().build_ticks.has("standoffs"), ds.session.frame_document().build_ticks))
	ds.queue_free()
	await tree.process_frame
	# The X8: its top plate's sourced 1.0 N m would strip the standoff thread. The screen must refuse it in red, with the limit.
	var dx := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	dx.size = Vector2(1280, 800)
	tree.root.add_child(dx)
	dx.open_part_sheet("frame", "sheet")
	dx.part_sheet.show_tab("build")
	await tree.process_frame
	await tree.process_frame
	var tx := dx.part_sheet._built.get("build") as FrameBuildTab
	var xtop: Node = tx.step_box.get_node_or_null("Step_top") if tx != null else null
	var warn: Notice = null
	if xtop != null:
		for sc in xtop.get_children():
			var w := sc.get_node_or_null("Torque/TorqueUnsafe") as Notice
			if w != null:
				warn = w
	var xtext := _texts(xtop) if xtop != null else ""
	out.append(_r("X8 top plate: red 'the sourced 1.0 N m would strip this thread (1642 N vs 1160 N); no safe sourced torque', a derived limit, no 'Torque: 1.0 N m'",
		warn != null and warn.severity == Notice.Severity.DANGER and warn.summary == "Torque: the sourced 1.0 N m would strip this thread (1642 N vs 1160 N); no safe sourced torque"
		and xtext.contains("Limit: not a recommendation") and not xtext.contains("Torque: 1.0 N m"), warn.summary if warn != null else xtext.left(200)))
	# The X8's bottom standoff screws: no thread engaged and no hole drawn, so no limit can be worked: greyed, never advised.
	var xso: Node = tx.step_box.get_node_or_null("Step_standoffs") if tx != null else null
	var nc: Node = xso.get_node_or_null("Screw/TorqueNotComputable") if xso != null else null
	var sotext := _texts(xso) if xso != null else ""
	out.append(_r("X8 bottom standoffs: 'not advised: limit not computable', tagged not sourced, no 'Torque: 1.0 N m'",
		nc != null and sotext.contains("not advised: limit not computable") and not sotext.contains("Torque: 1.0 N m\n") and not sotext.ends_with("Torque: 1.0 N m")
		and (nc.get_child(1) as SourceTag).word == SourceTag.NOT_SOURCED, sotext.left(300)))
	# Layout, at 1280 and 1024: the red warning's text takes most of its row (it was squeezed to 80 px), and no row is wider than the tab.
	var fit_bad: Array = []
	for w in [1280.0, 1024.0]:
		dx.size = Vector2(w, 800)
		await tree.process_frame
		await tree.process_frame
		if warn == null or not is_instance_valid(warn):
			fit_bad.append("no warning")
			break
		var row_w := (warn.get_parent() as Control).size.x
		if warn.summary_label.size.x < 0.5 * row_w:
			fit_bad.append("%d: warning text %d of %d" % [w, warn.summary_label.size.x, row_w])
		for b in tx.step_box.get_children():
			if (b as Control).size.x > tx.size.x + 0.5:
				fit_bad.append("%d: %s %d wide in %d" % [w, b.name, (b as Control).size.x, tx.size.x])
	dx.size = Vector2(1280, 800)
	out.append(_r("X8 at 1280 and 1024: the red torque warning wraps across its row; no step is wider than the tab", fit_bad.is_empty(), fit_bad))
	# The X8 has no frame drawing (frame_editable false): a tick must still survive the design file's save and reopen.
	var xt: CheckBox = null
	var x_clicked := false
	if tx != null:
		xt = tx.step_box.get_node("Step_top/Tick") as CheckBox
	if xt != null:
		x_clicked = true
		xt.button_pressed = true  # emits toggled; the tab rebuilds, so xt is freed after this
		await tree.process_frame
	var xre: DesignSession = DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(dx.session, "x8 ticks"))), catalog).get("session")
	var dy: DesignSpace = null
	if xre != null:
		dy = DesignSpace.new(xre, catalog)
	var reticked := false
	if dy != null:
		dy.size = Vector2(1280, 800)
		tree.root.add_child(dy)
		dy.open_part_sheet("frame", "sheet")
		dy.part_sheet.show_tab("build")
		await tree.process_frame
		var ty := dy.part_sheet._built.get("build") as FrameBuildTab
		reticked = ty != null and (ty.step_box.get_node("Step_top/Tick") as CheckBox).button_pressed and ty.summary.text.begins_with("1 of 13")
		dy.queue_free()
	out.append(_r("X8 (no frame drawing): a tick survives the design file's save and reopen, and shows ticked",
		not dx.session.frame_editable() and x_clicked and reticked, "editable %s, reopened ticked %s, %s" % [dx.session.frame_editable(), reticked, str(xre.build_ticks()) if xre != null else "no reopen"]))
	dx.queue_free()
	await tree.process_frame
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FrameBuildTab.plant = ""
	BuildGuide.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("build guide ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("build guide ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		if p.begins_with("tab:"):
			FrameBuildTab.plant = p.substr(4)
		elif p.begins_with("ds:"):
			DesignSpace.size_plant = p.substr(3)
		else:
			BuildGuide.plant = p.substr(6)
		var got: Array = await cases(tree, catalog)
		FrameBuildTab.plant = ""
		BuildGuide.plant = ""
		DesignSpace.size_plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(50))
		results.append(TestResult.new("build guide ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
