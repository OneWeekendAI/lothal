class_name FrameTestsTab
extends VBoxContainer
## The frame sheet's Tests tab (frame work item 5): every check the frame has, one row each, from `FrameTestReport` (the back end).
## One plain line on top ("12 pass, 3 to look at, 0 fail, 14 not predicted"), the user's own target margin, then the rows with the problems
## first. A row is a result (icon and word, never colour alone), the check in words, its value against its limit, its margin and its source
## tag; a click opens why, with a button to the place that fixes it. There is no overall "safe" or "approved" anywhere on it.
##
## It computes only while it is shown. A change to the design while it is hidden only marks it stale; the list is worked out when it is next
## shown (`on_shown`), and again only if the design or the push choice moved since (`computes` counts the times, for the tests).

const ARROW_W := 14
const RESULT_W := 150
const MARGIN_W := 84
const TAG_W := 96
const SCROLL_BAR_W := 8
const TARGET_STEP := 0.1

var ds: DesignSpace
var sheet: PartSheet
## How many times the list was worked out: a hidden tab must not move it.
var computes := 0
var target := FrameTestReport.DEFAULT_TARGET
var summary_label: Label
var target_input: LineEdit
var target_note: Label
## 45 deg weave fix: why some push rows carry two arm figures (the weave direction is not given).
var weave_note: Label
var target_message: Label
var banner: Label
var banner_go: Button
var _banner_box: HBoxContainer
var rows: Array = []

var _base: Array = []
var _key := ""
var _stale := true
var _rules: DocSection
var _rules_button: Button
var _list: VBoxContainer
var _scroll: ScrollContainer
var _row_nodes := {}
var _open := {}


## Item 19: the grey block of a printed, moulded or unknown-material frame.
var printed_block: PrintedFrameBlock
## Item 20: the bench and flight test records, predicted against measured.
var real_block: RealTestsBlock


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameTestsTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	target = ds.session.target_margin()
	# Says so at the top when the Shape tab holds a drawing that is not the frame being judged (a layout, New or Open).
	_banner_box = HBoxContainer.new()
	_banner_box.name = "BannerBox"
	_banner_box.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	banner = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.WARNING)
	banner.name = "Banner"
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.custom_minimum_size = Vector2(80, 0)
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner_box.add_child(banner)
	banner_go = Tpl.link_button("Go to the Shape tab")
	banner_go.name = "BannerGo"
	banner_go.pressed.connect(func() -> void: if sheet != null: sheet.show_tab("shape"))
	_banner_box.add_child(banner_go)
	_banner_box.visible = false
	add_child(_banner_box)
	summary_label = Tpl.text("", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	summary_label.name = "Summary"
	add_child(summary_label)
	# Two screens count "things to look at", and they count different things; each says what it counts.
	var counts_note := Tpl.text("This counts every check on the whole aircraft. The Shape tab's warning count covers only the drawn shape, so it is a shorter list.", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	counts_note.name = "CountsNote"
	add_child(counts_note)
	weave_note = Tpl.text(FrameTestReport.WEAVE_UNKNOWN_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	weave_note.name = "WeaveNote"
	weave_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	weave_note.custom_minimum_size = Vector2(80, 0)
	weave_note.visible = false
	add_child(weave_note)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(line)
	var label := Tpl.text(FrameTestReport.TARGET_LABEL, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	label.name = "TargetLabel"
	line.add_child(label)
	target_input = LineEdit.new()
	target_input.name = "Target"
	target_input.custom_minimum_size = Vector2(70, 0)
	target_input.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	target_input.text = _target_text(target)
	# Like the Arms tab's fields, a typed number takes effect as it is typed.
	target_input.text_changed.connect(type_target)
	target_input.text_submitted.connect(type_target)
	line.add_child(target_input)
	line.add_child(Tpl.text("times", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	_rules_button = Tpl.link_button("How results are decided ▸")
	_rules_button.name = "RulesButton"
	_rules_button.pressed.connect(_toggle_rules)
	line.add_child(_rules_button)
	target_message = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.WARNING)
	target_message.name = "TargetMessage"
	target_message.visible = false
	add_child(target_message)
	target_note = Tpl.text(FrameTestReport.TARGET_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	target_note.name = "TargetNote"
	target_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_note.custom_minimum_size = Vector2(80, 0)
	add_child(target_note)
	_rules = DocSection.new("", "", 760, false)
	_rules.name = "Rules"
	for text in FrameTestReport.RULES:
		_rules.add_paragraph(text)
	_rules.visible = false
	add_child(_rules)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.get_v_scroll_bar().custom_minimum_size = Vector2(SCROLL_BAR_W, 0.0)
	add_child(_scroll)
	var page := VBoxContainer.new()
	page.name = "Page"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(page)
	printed_block = PrintedFrameBlock.new(ds)
	printed_block.tab_id = "tests"
	page.add_child(printed_block)
	_list = VBoxContainer.new()
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	page.add_child(_list)
	# Item 20: the real tests, under the predicted checks they measure.
	real_block = RealTestsBlock.new(ds)
	page.add_child(real_block)
	ds.session.changed.connect(_on_design_changed)


func _exit_tree() -> void:
	if ds != null and ds.session != null and ds.session.changed.is_connected(_on_design_changed):
		ds.session.changed.disconnect(_on_design_changed)


## Whether the tab is on screen: shown by its sheet, and in the tree's visible part when it is in a tree.
func is_showing() -> bool:
	return visible and (not is_inside_tree() or is_visible_in_tree())


## The sheet calls this each time the tab is brought to the front.
func on_shown() -> void:
	refresh()
	update_banner()


func _on_design_changed() -> void:
	_stale = true
	if is_showing():
		refresh()


## The push choice the list was last worked out for. A design change is not in it: that sets `_stale` (the session's `changed`).
func _design_key() -> String:
	return var_to_str(PushCases.remembered())


## Works the list out again if it is stale (the design or the push choice moved), and only while shown.
func refresh() -> void:
	if not is_showing():
		return
	printed_block.render(PrintedFrameBlock.doc_of(ds))
	real_block.render()
	var key := _design_key()
	if not _stale and key == _key:
		return
	var t0 := Time.get_ticks_usec()
	target = ds.session.target_margin()
	target_input.text = _target_text(target)
	_base = FrameTestReport.collect(ds.session, ds._catalog, target)
	computes += 1
	_key = key
	_stale = false
	_show_rows()
	update_banner()
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## How long the last full work-out and draw took, ms.
var last_ms := 0.0


## The target as the field shows it: "2", "3.5".
static func _target_text(value: float) -> String:
	return ("%.2f" % value).rstrip("0").rstrip(".")


## The user's own target margin as typed: "3,5" is 3.5; text that is not a number, or is outside the range, gets a short message and
## the nearest usable target. It takes effect as it is typed.
func type_target(text: String) -> void:
	var t := text.strip_edges().replace(",", ".")
	if t == "" or not t.is_valid_float():
		target_message.text = "Type a number from %s to %s; using %s for now." % [_target_text(FrameTestReport.MIN_TARGET), _target_text(FrameTestReport.MAX_TARGET), _target_text(target)]
		target_message.visible = true
		return
	var v := float(t)
	if v < FrameTestReport.MIN_TARGET or v > FrameTestReport.MAX_TARGET or not is_finite(v):
		target_message.text = "A target must be from %s to %s times; using %s." % [_target_text(FrameTestReport.MIN_TARGET), _target_text(FrameTestReport.MAX_TARGET), _target_text(FrameTestReport.normalise_target(v))]
		target_message.visible = true
	else:
		target_message.visible = false
	set_target(v, false)


## Sets the target (a number): re-decides the strength rows (nothing else is worked out again) and is saved with the project.
func set_target(value: float, rewrite_field := true) -> void:
	target = FrameTestReport.normalise_target(value)
	if rewrite_field:
		target_input.text = _target_text(target)
		target_message.visible = false
	ds.session.set_target_margin(target)
	# Item 15: the weight saver on the Shape tab judges its rows by this target; it re-judges them now.
	if ds.part_sheet != null and ds.part_sheet.tab("shape") is FrameShapeTab:
		(ds.part_sheet.tab("shape") as FrameShapeTab).workbench.weight_saver.note_document_changed()
	_key = _design_key()
	if _base.is_empty():
		_stale = true
		refresh()
		return
	_show_rows()


## Says so at the top when the Shape tab is showing a drawing other than the frame this tab judges.
func update_banner() -> void:
	var text := other_drawing_text()
	banner.text = text
	_banner_box.visible = text != ""


func other_drawing_text() -> String:
	if sheet == null:
		return ""
	var shape := sheet.tab("shape") as FrameShapeTab
	if shape == null or shape.seam_live:
		return ""
	var frame: Dictionary = ds._catalog.get_part(str(ds.session.selection.get("frame", "")))
	return "The Shape tab is showing a different drawing from the frame being flown. These results are for the frame being flown: %s." % str(frame.get("name", "the fitted frame"))


func _show_rows() -> void:
	rows = FrameTestReport.sorted(FrameTestReport.rerate(_base, target))
	summary_label.text = FrameTestReport.summary_text(rows)
	weave_note.visible = FrameTestReport.weave_unknown_rows(rows)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_row_nodes.clear()
	var current := ""
	for r in rows:
		if r["result"] != current:
			current = str(r["result"])
			_list.add_child(_group_heading(current))
		var node := make_row(r, _set_open, go_to_fix)
		_row_nodes[str(r["id"])] = node
		_list.add_child(node)
		_set_open(str(r["id"]), _open.get(str(r["id"]), false))


func _group_heading(result: String) -> Control:
	var n := 0
	for r in rows:
		if r["result"] == result:
			n += 1
	var box := VBoxContainer.new()
	box.name = "Group_" + result
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_3)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	box.add_child(Tpl.text("%s  ·  %d" % [FrameTestReport.WORDS[result], n], LothalTheme.FONT_SIZE_BODY, _ink(result)))
	return box


static func _ink(result: String) -> Color:
	match result:
		FrameTestReport.PASS: return LothalTheme.SUCCESS
		FrameTestReport.LOOK: return LothalTheme.WARNING
		FrameTestReport.FAIL: return LothalTheme.DANGER
	return LothalTheme.TEXT_MUTED


## Where a row's title starts: the arrow, the result word and the gaps between them. The opened text is indented by exactly this, so it
## begins under the title and not under the result word.
static func title_x() -> int:
	return ARROW_W + LothalTheme.SPACE_3 + RESULT_W + LothalTheme.SPACE_3


## One row of a test report, as a node (the battery's Tests tab draws its rows here too). `on_toggle(id, on)` opens or closes
## it (`set_row_open`), `on_go(id)` goes to the place that explains it.
static func make_row(r: Dictionary, on_toggle: Callable, on_go: Callable) -> Control:
	var id := str(r["id"])
	var box := VBoxContainer.new()
	box.name = "Row_" + id
	box.add_theme_constant_override("separation", 0)
	var head := Button.new()
	head.name = "Head"
	head.flat = true
	head.toggle_mode = true
	head.focus_mode = Control.FOCUS_ALL
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hover := StyleBoxFlat.new()
	hover.bg_color = LothalTheme.ACCENT_FILL
	hover.set_corner_radius_all(4)
	for state in ["normal", "pressed", "focus", "disabled"]:
		head.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["hover", "hover_pressed"]:
		head.add_theme_stylebox_override(state, hover)
	# The row's own layout sizes it; the click target is a flat button laid over it.
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var line := HBoxContainer.new()
	line.name = "Line"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	panel.add_child(line)
	var result := str(r["result"])
	var arrow := Tpl.text("▸", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	arrow.name = "Arrow"
	arrow.custom_minimum_size = Vector2(ARROW_W, 0)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(arrow)
	var word := Tpl.text("%s  %s" % [FrameTestReport.ICONS[result], FrameTestReport.word_of(r)], LothalTheme.FONT_SIZE_BODY, _ink(result))
	word.name = "Result"
	word.custom_minimum_size = Vector2(RESULT_W, 0)
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	word.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(word)
	var mid := VBoxContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	line.add_child(mid)
	var title := Tpl.text(str(r["title"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(80, 0)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(title)
	var detail := Tpl.text(_detail_text(r), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	detail.name = "Detail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(80, 0)
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(detail)
	var margin := Tpl.text(FrameTestReport.margin_text(r), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	margin.name = "Margin"
	margin.custom_minimum_size = Vector2(MARGIN_W, 0)
	margin.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(margin)
	var tag := source_node(r)
	tag.name = "Source"
	tag.custom_minimum_size = Vector2(TAG_W, 0)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for c in tag.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(tag)
	panel.add_child(head)
	box.add_child(panel)
	head.toggled.connect(func(on: bool) -> void: on_toggle.call(id, on))
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var why := Tpl.text(_why_text(r), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	why.name = "Why"
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size = Vector2(80, 0)
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", title_x())
	indent.add_theme_constant_override("margin_bottom", LothalTheme.SPACE_2)
	indent.add_theme_constant_override("margin_right", LothalTheme.SPACE_6)
	indent.add_child(body)
	body.add_child(why)
	# The other warnings of a check that raised several, each in full, under the worst.
	if int(r.get("more", 0)) > 0:
		var more := Tpl.text("The other %d:\n%s" % [int(r["more"]), "\n".join((r["others"] as Array).map(func(t): return "•  " + str(t)))], LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
		more.name = "Others"
		more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more.custom_minimum_size = Vector2(80, 0)
		more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(more)
	# A button only where the place it leads to shows this very subject.
	if not (r["fix"] as Dictionary).is_empty():
		var go := Tpl.link_button("Go to the %s" % str((r["fix"] as Dictionary)["label"]).to_lower())
		go.name = "Go"
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		go.pressed.connect(func() -> void: on_go.call(id))
		body.add_child(go)
	indent.name = "Open"
	indent.visible = false
	box.add_child(indent)
	return box


## The line under a row's title: the value against its limit, and the plain reason for a row that is not predicted.
static func _detail_text(r: Dictionary) -> String:
	if str(r["result"]) == FrameTestReport.NOT_PREDICTED:
		return str(r["reason"])
	var text := str(r["value"])
	if int(r.get("more", 0)) > 0:
		text += " (and %d more)" % int(r["more"])
	if str(r["limit"]) != "" and str(r["limit"]) != "–":
		text += "  ·  limit: %s (%s)" % [str(r["limit"]), str(r.get("basis", FrameTestReport.BASIS_CALCULATED))]
	return text


static func _why_text(r: Dictionary) -> String:
	var why := str(r["why"])
	if bool(r.get("estimate", false)) and str(r["result"]) != FrameTestReport.NOT_PREDICTED:
		why += " This rests on an estimate, so treat it as a guide, not a certainty."
	return Tpl.user_text(why.strip_edges())


func _set_open(id: String, on: bool) -> void:
	_open[id] = on
	var node: Control = _row_nodes.get(id)
	if node != null:
		set_row_open(node, on)


static func set_row_open(node: Control, on: bool) -> void:
	(node.get_node("Open") as Control).visible = on
	var arrow := node.find_child("Arrow", true, false) as Label
	if arrow != null:
		arrow.text = "▾" if on else "▸"
	(node.find_child("Head", true, false) as Button).set_pressed_no_signal(on)


func _toggle_rules() -> void:
	_rules.visible = not _rules.visible
	_rules_button.text = "How results are decided ▾" if _rules.visible else "How results are decided ▸"


## Opens (or closes) one row's explanation. A test and keyboard seam beside the click.
func open_row(id: String, on := true) -> void:
	_set_open(id, on)


func row_node(id: String) -> Control:
	return _row_nodes.get(id)


## Goes to the tab or sheet that fixes a row. False when it cannot.
func go_to_fix(id: String) -> bool:
	for r in rows:
		if str(r["id"]) != id:
			continue
		var fix: Dictionary = r["fix"]
		if fix.is_empty():
			return false
		if str(fix["category"]) == "frame" and sheet != null:
			if fix.has("push") and PushCases.IDS.has(str(fix["push"])):
				PushCases.remember("case", str(fix["push"]))
			var shown := sheet.show_tab(str(fix["tab"]))
			if shown and fix.has("push") and sheet.tab(str(fix["tab"])) != null and sheet.tab(str(fix["tab"])).has_method("choose_push"):
				sheet.tab(str(fix["tab"])).choose_push(str(fix["push"]))
			# A joint row goes to its place on the Arms page, not just to the page.
			if shown and fix == FrameTestReport.FIX_JOINTS and sheet.tab(str(fix["tab"])) != null and sheet.tab(str(fix["tab"])).has_method("reveal_joints"):
				sheet.tab(str(fix["tab"])).reveal_joints()
			return shown
		return ds.open_part_sheet(str(fix["category"]), str(fix["tab"]))
	return false


## All the words on the tab, for the tests.
func rendered_text() -> String:
	var out: Array[String] = []
	_collect(self, out)
	return "\n".join(out)


static func _collect(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect(c, out)


## The row's tag column: its SourceTag, or for a check that does not apply ("not applicable: no gap") the words "not applicable" and
## no source dot: absent by choice is not unknown, so it never reads "not sourced" (`SourceTag.ABSENT`'s rule).
static func source_node(r: Dictionary) -> Control:
	if bool(r.get("not_applicable", false)):
		var words := Tpl.text("not applicable", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		words.set_meta("tag", SourceTag.ABSENT)
		return words
	return SourceTag.new(str(r["source"]))
