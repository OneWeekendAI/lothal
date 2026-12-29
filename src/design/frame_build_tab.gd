class_name FrameBuildTab
extends VBoxContainer
## The frame sheet's Build tab, "Build guide" (frame item 18): the build sheet's assembly order as steps with a tick box each.
## A step lists its screws (count, size, length), the tool that fits, how tight (or grey: no sourced torque, with the reason) and
## whether to use thread lock; then the build checks (square with the drawn diagonals, flat, nothing pinched, props clear, screws
## long enough) as steps of their own. Every figure is `BuildGuide`'s; ticks are saved on the frame (one undo step each).

var ds: DesignSpace
var sheet: PartSheet
var summary: Label
var step_box: VBoxContainer
var check_box: VBoxContainer
var steps: Array = []
var printed_block: PrintedFrameBlock
var care_block: CareBlock
## Test hook ("" in the app): a named way of being wrong, so the UI suite can prove each check catches it.
static var plant := ""


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameBuildTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	scroll.add_child(body)
	body.add_child(SectionHeading.new("Build guide", "Step by step, in the build sheet's order. Tick each step as you finish it.", false))
	# Frame item 19: a printed, moulded or unknown-material frame says what this guide covers and greys what it does not.
	printed_block = PrintedFrameBlock.new(ds)
	printed_block.tab_id = "build"
	body.add_child(printed_block)
	summary = _wrap(Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	summary.name = "Summary"
	body.add_child(summary)
	step_box = VBoxContainer.new()
	step_box.name = "Steps"
	step_box.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	body.add_child(step_box)
	body.add_child(SectionHeading.new("Build checks", "Make these before the first flight."))
	check_box = VBoxContainer.new()
	check_box.name = "Checks"
	check_box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	body.add_child(check_box)
	care_block = CareBlock.new(ds)
	body.add_child(care_block)
	refresh()


## A notice in a row beside its tag: its summary takes the row's width (it wraps there), so the Why link cannot squeeze it to a
## one-word column (retest of item 18b: the X8's red torque warning at 80 px).
static func _fit_notice(n: Notice) -> Notice:
	n.summary_label.custom_minimum_size = Vector2(80, 0)
	if plant != "notice_squeezed":
		n.summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return n


static func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(80, 0)
	return l


func ticked(id: String) -> bool:
	var d: AirframeDocument = ds.session.frame_document() if ds != null and ds.session != null else null
	if d != null and ds.session.frame_editable():
		return bool(d.build_ticks.get(id, false))
	return bool(ds.session.build_ticks().get(id, false)) if ds != null and ds.session != null else false


## Ticks or unticks a step: saved on the frame (one undo step) when the frame is drawn; otherwise on the design (a catalogue frame
## such as the X8 has no drawing to hold them), which rides the project and design files the same way.
func set_tick(id: String, on: bool) -> void:
	if ds == null or ds.session == null:
		return
	var d: AirframeDocument = ds.session.frame_document()
	if d != null and ds.session.frame_editable():
		if plant != "tick_not_saved":
			Ops.run("adopt_frame_document", OpCtx.for_session(ds.session, ds._catalog), {"frame": BuildGuide.with_tick(d.to_dictionary(), id, on), "push_undo": true, "step": "tick a build step" if on else "untick a build step"})
	else:
		var t := ds.session.build_ticks()
		if on:
			t[id] = true
		else:
			t.erase(id)
		ds.session.set_build_ticks(t)
	refresh()


func refresh() -> void:
	for box in [step_box, check_box]:
		for c in (box as Node).get_children():
			(box as Node).remove_child(c)
			c.queue_free()
	if printed_block != null and ds != null and ds.session != null:
		printed_block.render(PrintedFrameBlock.doc_of(ds))
	var g: Dictionary = BuildGuide.guide(ds.session, ds._catalog) if ds != null and ds.session != null else {"ok": false, "steps": []}
	steps = g.get("steps", [])
	if not bool(g.get("ok", false)):
		summary.text = "No frame drawing to build."
		if care_block != null:
			care_block.render()
		return
	var n := 0
	var done := 0
	var number := 0
	for s in steps:
		n += 1
		if ticked(str(s["id"])):
			done += 1
		number += 1
		var block := _step_block(s, number)
		(step_box if str(s["group"]) == BuildGuide.GROUP_STEP else check_box).add_child(block)
	summary.text = "%d of %d ticked." % [done, n]
	if care_block != null:
		care_block.render(g)


func _step_block(s: Dictionary, number: int) -> Control:
	var id := str(s["id"])
	var block := VBoxContainer.new()
	block.name = "Step_%s" % id
	block.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	if plant == "rows_2400":
		block.custom_minimum_size = Vector2(2400, 0)
	var tick := CheckBox.new()
	tick.name = "Tick"
	tick.text = "%d. %s" % [number, str(s["title"])]
	# A step's title is its whole sentence: wrap it, or one long step widens the tab past a narrow sheet.
	tick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tick.custom_minimum_size = Vector2(80, 0)
	tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tick.button_pressed = ticked(id)
	tick.toggled.connect(func(on: bool) -> void: set_tick(id, on))
	block.add_child(tick)
	if str(s["group"]) == BuildGuide.GROUP_CHECK:
		var sev := Notice.Severity.INFO
		match str(s["state"]):
			BuildGuide.PASS: sev = Notice.Severity.SUCCESS
			BuildGuide.FAIL: sev = Notice.Severity.DANGER
			BuildGuide.LOOK: sev = Notice.Severity.WARNING
		# The tick box already carries the title: the notice leads with what to do or expect, not the title again.
		var head := str(s["text"])
		var why := ""
		if not str(s["expected"]).is_empty():
			head = "Expect " + str(s["expected"])
			if not str(s.get("tolerance", "")).is_empty() and plant != "no_hobby_label":
				head += ", " + str(s["tolerance"])
			head += "."
			why = str(s["text"])
		if plant == "summary_repeats_title":
			head = str(s["title"]) + ": " + head
		if not str(s["source"]).is_empty():
			why = (why + " " if not why.is_empty() else "") + "Source: %s, read 2026-12-25." % str(s["source"])
		var row := HBoxContainer.new()
		row.name = "Check"
		row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		# Notice's summary keeps a reading-width floor; here it must fit beside its tag on a narrow sheet.
		var note := _fit_notice(Notice.new(sev, head, why))
		row.add_child(note)
		row.add_child(SourceTag.new(str(s["tag"])))
		block.add_child(row)
		return block
	for r in s["screws"]:
		block.add_child(_screw_block(r))
	for l in s["lines"]:
		block.add_child(_line(str(l.get("what", "Tool")), str(l["text"]), str(l["tag"]), str(l.get("source", ""))))
	return block


func _line(what: String, text: String, tag: String, tip: String) -> Control:
	var row := HBoxContainer.new()
	row.name = what.replace(" ", "")
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var l := _wrap(Tpl.text("%s: %s" % [what, text], LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	l.name = "Text"
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(l)
	row.add_child(SourceTag.new(tag))
	return row


func _screw_block(r: Dictionary) -> Control:
	var j: Dictionary = r["joint"]
	var box := VBoxContainer.new()
	box.name = "Screw"
	box.add_theme_constant_override("separation", 0)
	box.add_child(_wrap(Tpl.text("%d x %s" % [int(r["count"]), str(r["label"])], LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)))
	var tool: Dictionary = j["tool"]
	box.add_child(_line("Tool", str(tool["text"]), str(tool["tag"]), str(tool.get("source", ""))))
	var t: Dictionary = j["torque"]
	if bool(t["known"]):
		var lim: Dictionary = t.get("limits", {})
		var extra := ""
		if not lim.is_empty():
			extra = " (%s %s %s)" % [str(lim["text"]), str(lim["strip"]["text"]), str(lim["crush"]["text"])]
		if bool(t.get("unsafe", false)) and plant != "unsafe_hidden":
			# The sourced figure would break the app's own limit: say so in red, and give the limit as a derived figure only.
			var warn := Notice.new(Notice.Severity.DANGER, "Torque: " + str(t["warning"]), str(t["source"]) + extra)
			warn.name = "TorqueUnsafe"
			_fit_notice(warn)
			var wrow := HBoxContainer.new()
			wrow.name = "Torque"
			wrow.add_theme_constant_override("separation", LothalTheme.SPACE_2)
			wrow.add_child(warn)
			wrow.add_child(SourceTag.new(SourceTag.DERIVED))
			box.add_child(wrow)
			box.add_child(_line("Limit", str(t["limit_text"]), SourceTag.DERIVED, str(lim.get("text", ""))))
		elif not bool(t.get("advised", false)):
			# No checked limit: the sourced figure only, greyed, and never as advice.
			var g := _line("Torque", "%s from the table, not advised: %s" % [str(t["text"]), str(t.get("limit_text", "limit not computable"))], SourceTag.NOT_SOURCED, str(t["source"]) + extra)
			g.name = "TorqueNotComputable"
			(g.get_node("Text") as Label).add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
			box.add_child(g)
		else:
			box.add_child(_line("Torque", str(t["text"]) if not bool(t.get("unsafe", false)) else "%.1f N m" % float(t["nm"]), SourceTag.SOURCED if bool(t.get("unsafe", false)) else str(t["tag"]), str(t["source"]) + extra))
		if not lim.is_empty():
			var bad := str(lim["strip"]["state"]) == BuildGuide.FAIL or str(lim["crush"]["state"]) == BuildGuide.FAIL
			var p := _line("Preload", "about %d N; the standoff thread strips at %s, the plate under the head %s" % [roundi(float(lim["preload_n"])),
				("%d N" % roundi(float(lim["strip"]["limit_n"]))) if is_finite(float(lim["strip"]["limit_n"])) else "(not checked)",
				("%d MPa against %d MPa" % [roundi(float(lim["crush"]["pressure_mpa"])), roundi(float(lim["crush"]["limit_mpa"]))]) if is_finite(float(lim["crush"]["pressure_mpa"])) else "(not checked)"],
				SourceTag.ESTIMATE, str(lim["text"]) + " " + str(lim["strip"]["text"]) + " " + str(lim["crush"]["text"]))
			if bad:
				(p.get_node("Text") as Label).add_theme_color_override("font_color", LothalTheme.DANGER)
			box.add_child(p)
	else:
		var grey := Notice.new(Notice.Severity.INFO, "Torque: " + (str(t["text"]) if plant != "grey_shows_number" else "1.0 N m"), str(t["reason"]))
		grey.name = "TorqueGrey"
		_fit_notice(grey)
		var row := HBoxContainer.new()
		row.name = "Torque"
		row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		grey.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(grey)
		row.add_child(SourceTag.new(SourceTag.NOT_SOURCED))
		box.add_child(row)
	var lock: Dictionary = j["lock"]
	var lock_text := str(lock["text"])
	if plant == "lock_shown_on_plastic" and bool(lock.get("never", false)):
		lock_text = "Loctite 222, one drop."
	box.add_child(_line("Thread lock", lock_text, str(lock["tag"]), str(lock.get("source", ""))))
	return box
