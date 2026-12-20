class_name FrameTestsTab
extends VBoxContainer
## The frame sheet's Tests tab (frame work item 5): every check the frame has, one row each, from `FrameTestReport` (the back end).
## One plain line on top ("12 pass, 3 to look at, 0 fail, 14 not predicted"), the user's own target margin, then the rows with the problems
## first. A row is a result (icon and word, never colour alone), the check in words, its value against its limit, its margin and its source
## tag; a click opens why, with a button to the place that fixes it. There is no overall "safe" or "approved" anywhere on it.
##
## It computes only while it is shown. A change to the design while it is hidden only marks it stale; the list is worked out when it is next
## shown (`on_shown`), and again only if the design or the push choice moved since (`computes` counts the times, for the tests).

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
var target_input: SpinBox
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


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameTestsTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	target = ds.session.target_margin()
	summary_label = Tpl.text("", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	summary_label.name = "Summary"
	add_child(summary_label)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(line)
	var label := Tpl.text(FrameTestReport.TARGET_LABEL, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	label.name = "TargetLabel"
	line.add_child(label)
	target_input = SpinBox.new()
	target_input.name = "Target"
	target_input.min_value = FrameTestReport.MIN_TARGET
	target_input.max_value = FrameTestReport.MAX_TARGET
	target_input.step = TARGET_STEP
	target_input.suffix = "times"
	target_input.custom_minimum_size = Vector2(120, 0)
	target_input.set_value_no_signal(target)
	target_input.value_changed.connect(set_target)
	line.add_child(target_input)
	_rules_button = Tpl.link_button("How results are decided ▸")
	_rules_button.name = "RulesButton"
	_rules_button.pressed.connect(_toggle_rules)
	line.add_child(_rules_button)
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
	_list = VBoxContainer.new()
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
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


func _on_design_changed() -> void:
	_stale = true
	if is_showing():
		refresh()


## The design and the push choice the list was last worked out for.
func _design_key() -> String:
	return "%d %s" % [ds.session.revision, var_to_str(PushCases.remembered())]


## Works the list out again if it is stale (the design or the push choice moved), and only while shown.
func refresh() -> void:
	if not is_showing():
		return
	var key := _design_key()
	if not _stale and key == _key:
		return
	var t0 := Time.get_ticks_usec()
	target = ds.session.target_margin()
	target_input.set_value_no_signal(target)
	_base = FrameTestReport.collect(ds.session, ds._catalog, target)
	computes += 1
	_key = key
	_stale = false
	_show_rows()
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## How long the last full work-out and draw took, ms.
var last_ms := 0.0


## The user's own target margin, typed or set: re-decides the strength rows (nothing else is worked out again) and is saved with the project.
func set_target(value: float) -> void:
	target = FrameTestReport.normalise_target(value)
	if not is_equal_approx(target_input.value, target):
		target_input.set_value_no_signal(target)
	ds.session.set_target_margin(target)
	_key = _design_key()
	if _base.is_empty():
		_stale = true
		refresh()
		return
	_show_rows()


func _show_rows() -> void:
	rows = FrameTestReport.sorted(FrameTestReport.rerate(_base, target))
	summary_label.text = FrameTestReport.summary_text(rows)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_row_nodes.clear()
	var current := ""
	for r in rows:
		if r["result"] != current:
			current = str(r["result"])
			_list.add_child(_group_heading(current))
		var node := _make_row(r)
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


func _make_row(r: Dictionary) -> Control:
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
	var tag := SourceTag.new(str(r["source"]))
	tag.name = "Source"
	tag.custom_minimum_size = Vector2(TAG_W, 0)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for c in tag.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(tag)
	panel.add_child(head)
	box.add_child(panel)
	head.toggled.connect(func(on: bool) -> void: _set_open(id, on))
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var why := Tpl.text(_why_text(r), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	why.name = "Why"
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size = Vector2(80, 0)
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", RESULT_W + LothalTheme.SPACE_3)
	indent.add_theme_constant_override("margin_bottom", LothalTheme.SPACE_2)
	indent.add_theme_constant_override("margin_right", LothalTheme.SPACE_6)
	indent.add_child(body)
	body.add_child(why)
	var go := Tpl.link_button("Go to the %s" % str((r["fix"] as Dictionary)["label"]).to_lower().replace("tab", "tab").replace("sheet", "sheet"))
	go.name = "Go"
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.pressed.connect(func() -> void: go_to_fix(id))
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
	if str(r["limit"]) != "" and str(r["limit"]) != "–":
		text += "  ·  limit: " + str(r["limit"])
	return text


static func _why_text(r: Dictionary) -> String:
	var why := str(r["why"])
	if bool(r.get("estimate", false)) and str(r["result"]) != FrameTestReport.NOT_PREDICTED:
		why += " This rests on an estimate, so treat it as a guide, not a certainty."
	return Tpl.user_text(why.strip_edges())


func _set_open(id: String, on: bool) -> void:
	_open[id] = on
	var node: Control = _row_nodes.get(id)
	if node == null:
		return
	(node.get_node("Open") as Control).visible = on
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
		if str(fix["category"]) == "frame" and sheet != null:
			return sheet.show_tab(str(fix["tab"]))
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
