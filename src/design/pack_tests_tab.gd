class_name PackTestsTab
extends VBoxContainer
## The battery sheet's "Tests" tab (battery item 9): every battery check, one row each, from `PackTestReport`, drawn with the
## frame Tests tab's rows (`FrameTestsTab.make_row`). On top a count of each result and the user's own target margin; then
## the rows, worst first. A row opens to why, with a button to the tab that explains it.
##
## It works only while shown. In a window the sums are done a piece per frame: the list is up at once and fills in.

var ds: DesignSpace
var sheet: PartSheet
var target := PackTestReport.DEFAULT_TARGET
var rows: Array = []
## How many times the sums were worked out; a change of target alone must not move it.
var computes := 0
## How long the last full work-out took, ms, and whether one is still going.
var last_ms := 0.0
var working := false

var summary_label: Label
var target_input: LineEdit
var target_message: Label
var _lead: Label
var _head: VBoxContainer
var _list: VBoxContainer
var _rules: DocSection
var _rules_button: Button
var _row_nodes := {}
var _open := {}
var _base: Array = []
var _key := ""
var _run := 0


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "BatteryTests"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	_head = VBoxContainer.new()
	_head.name = "Head"
	_head.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_head)
	summary_label = Tpl.text("", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	summary_label.name = "Summary"
	_head.add_child(summary_label)
	_lead = _wrapped("Lead", "", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	_head.add_child(_lead)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	_head.add_child(line)
	line.add_child(Tpl.text(PackTestReport.TARGET_LABEL, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	target_input = LineEdit.new()
	target_input.name = "Target"
	target_input.custom_minimum_size = Vector2(70, 0)
	target_input.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# One undo step each, so it takes effect on Enter or on leaving the box, not at every key.
	target_input.text_submitted.connect(type_target)
	target_input.focus_exited.connect(func() -> void: type_target(target_input.text))
	line.add_child(target_input)
	line.add_child(Tpl.text("times", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	_rules_button = Tpl.link_button("How results are decided ▸")
	_rules_button.name = "RulesButton"
	_rules_button.pressed.connect(_toggle_rules)
	line.add_child(_rules_button)
	target_message = _wrapped("TargetMessage", "", LothalTheme.FONT_SIZE_SMALL, LothalTheme.WARNING)
	target_message.visible = false
	_head.add_child(target_message)
	_head.add_child(_wrapped("TargetNote", PackTestReport.TARGET_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	_rules = DocSection.new("", "", 760, false)
	_rules.name = "Rules"
	for text in PackTestReport.RULES:
		_rules.add_paragraph(text)
	_rules.visible = false
	_head.add_child(_rules)
	_list = VBoxContainer.new()
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	add_child(_list)
	if ds != null and ds.session != null:
		ds.session.changed.connect(_on_design_changed)
		ds.session.rejudged.connect(_on_rejudged)
		# On a sheet the work starts when the tab is shown, in the tree, so that the list can go up first.
		if sheet == null:
			refresh()


func _exit_tree() -> void:
	_run += 1
	working = false
	_key = ""
	if ds != null and ds.session != null and ds.session.changed.is_connected(_on_design_changed):
		ds.session.changed.disconnect(_on_design_changed)
	if ds != null and ds.session != null and ds.session.rejudged.is_connected(_on_rejudged):
		ds.session.rejudged.disconnect(_on_rejudged)


func _enter_tree() -> void:
	if ds != null and ds.session != null and not ds.session.changed.is_connected(_on_design_changed):
		ds.session.changed.connect(_on_design_changed)
	if ds != null and ds.session != null and not ds.session.rejudged.is_connected(_on_rejudged):
		ds.session.rejudged.connect(_on_rejudged)


## The target moved: judge the rows again, work nothing out. While the sums are still going they pick it up themselves.
func _on_rejudged() -> void:
	target = ds.session.battery_target()
	target_input.text = FrameTestsTab._target_text(target)
	if not working and not _base.is_empty() and (not is_inside_tree() or is_visible_in_tree()):
		_show_rows()


func on_shown() -> void:
	refresh()


func _on_design_changed() -> void:
	if visible and (not is_inside_tree() or is_visible_in_tree()):
		refresh()


## Everything the sums read. The target is left out: it only re-judges the rows.
func _design_key(build: Build) -> String:
	var mission := ds.session.mission_block()
	mission.erase("battery_tests")
	return var_to_str([ds.session.selection, ds.session.pack_temp_c(), ds.session.cell_entries(), ds.session.harness_overrides,
		ds.session.config(), ds.session.payload(), ds.session.tweaks.to_dict(), mission, ds.session.drone_class,
		build.mass_properties.total_mass_kg if build != null and build.mass_properties != null else 0.0,
		build.field_wind_mps if build != null else 0.0, build.flight_time_min() if build != null and build.can_hover() else 0.0])


## Works the list out again if the design moved; else only judges it again for the target.
func refresh() -> void:
	var build := ds.session.build(ds._catalog)
	target = ds.session.battery_target()
	target_input.text = FrameTestsTab._target_text(target)
	var key := _design_key(build)
	if key == _key:
		if not working:
			_show_rows()
		return
	_key = key
	_run += 1
	var run := _run
	var stages := PackTestReport.stages(ds.session, ds._catalog)
	_open_head(build, not stages.is_empty())
	if stages.is_empty():
		rows = []
		_base = []
		working = false
		_clear()
		return
	var slow := is_inside_tree() and DisplayServer.get_name() != "headless"
	var t0 := Time.get_ticks_usec()
	working = true
	if slow:
		_show_waiting(stages)
		await get_tree().process_frame
		await get_tree().process_frame
	var made: Array = []
	for i in stages.size():
		if run != _run:
			return
		made.append_array((stages[i]["run"] as Callable).call())
		if slow:
			_show_waiting(stages.slice(i + 1), PackTestReport.rerate(made, target))
			await get_tree().process_frame
	if run != _run:
		return
	_base = PackTestReport.finish(made, ds.session, ds._catalog, target)
	computes += 1
	working = false
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_show_rows()


## The lines above the list: nothing to judge without a pack, and what a second pack means here.
func _open_head(build: Build, has_pack: bool) -> void:
	for c in _head.get_children():
		if c != summary_label and c != _lead and c != _rules and c != target_message:
			(c as Control).visible = has_pack
	if not has_pack:
		summary_label.text = "No battery is fitted."
		_lead.text = "Fit a battery to run its checks."
		target_message.visible = false
		_rules.visible = false
		return
	var words := "Worked at %.0f °C, the design's temperature." % build.pack_temp_c
	if build.pack_cells_mismatch:
		words += " The packs do not match, so the load cases are not worked out."
	elif not build.battery_extras.is_empty():
		words += " %d packs are fitted: they are read as one combined pack." % (build.battery_extras.size() + 1)
	_lead.text = words


func _clear() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_row_nodes.clear()


## The list before it is filled: what is done, then what is still being worked out.
func _show_waiting(waiting: Array, done: Array = []) -> void:
	_clear()
	summary_label.text = "Working out the checks…"
	for r in done:
		_add_row(r)
	for stage in waiting:
		for title in stage["titles"]:
			_list.add_child(Tpl.text("…  %s" % title, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))


func _show_rows() -> void:
	rows = PackTestReport.rerate(_base, target)
	if not rows.is_empty():
		summary_label.text = PackTestReport.summary_text(rows)
	_clear()
	var group := "-"
	var current := ""
	for r in rows:
		if r["group"] != group:
			group = str(r["group"])
			current = ""
			_add_group(group)
		if group != "" and r["result"] != current:
			current = str(r["result"])
			var heading := Tpl.text("%s  ·  %d" % [FrameTestReport.WORDS[current], rows.filter(func(o: Dictionary) -> bool:
				return o["group"] == group and o["result"] == current).size()], LothalTheme.FONT_SIZE_BODY, FrameTestsTab._ink(current))
			heading.name = "Result_%s_%s" % [group, current]
			_list.add_child(heading)
		_add_row(r)


## A group's heading: its name and counts, and for the hard cases one line on what they are.
func _add_group(group: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_3)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(gap)
	var words := "%s  ·  %d" % [FrameTestReport.WORDS[PackTestReport.NOT_PREDICTED], FrameTestReport.counts(rows)[PackTestReport.NOT_PREDICTED]] \
		if group == "" else "%s  ·  %s" % [PackTestReport.GROUP_NAMES[group], PackTestReport.group_counts(rows, group)]
	var heading := Tpl.text(words, LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	heading.name = "Group_" + ("not_predicted" if group == "" else group)
	_list.add_child(heading)
	if group == PackTestReport.PUSHED:
		_list.add_child(_wrapped("PushedNote", PackTestReport.PUSHED_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))


func _add_row(r: Dictionary) -> void:
	var id := str(r["id"])
	var node := FrameTestsTab.make_row(r, open_row, go_to_fix)
	_row_nodes[id] = node
	_list.add_child(node)
	FrameTestsTab.set_row_open(node, _open.get(id, false))


func open_row(id: String, on := true) -> void:
	_open[id] = on
	if _row_nodes.has(id):
		FrameTestsTab.set_row_open(_row_nodes[id], on)


func row_node(id: String) -> Control:
	return _row_nodes.get(id)


## Goes to the tab that explains a row. False when it cannot.
func go_to_fix(id: String) -> bool:
	for r in rows:
		if str(r["id"]) != id:
			continue
		var fix: Dictionary = r["fix"]
		if fix.is_empty():
			return false
		if str(fix["category"]) == "battery" and sheet != null:
			return sheet.show_tab(str(fix["tab"]))
		return ds.open_part_sheet(str(fix["category"]), str(fix["tab"]))
	return false


## A typed target: "1,5" is 1.5; text that is not a number is turned away, one out of range is brought inside it and said.
func type_target(text: String) -> void:
	var t := text.strip_edges().replace(",", ".")
	var range_words := "from %s to %s" % [FrameTestsTab._target_text(PackTestReport.MIN_TARGET), FrameTestsTab._target_text(PackTestReport.MAX_TARGET)]
	if not t.is_valid_float() or not is_finite(float(t)):
		target_message.text = "Type a number %s; using %s." % [range_words, FrameTestsTab._target_text(target)]
		target_message.visible = true
		target_input.text = FrameTestsTab._target_text(target)
		return
	var v := PackTestReport.normalise_target(float(t))
	target_message.visible = not is_equal_approx(v, float(t))
	if target_message.visible:
		target_message.text = "A target must be %s times; using %s." % [range_words, FrameTestsTab._target_text(v)]
	target = v
	target_input.text = FrameTestsTab._target_text(v)
	ds.session.set_battery_target(v)


func _toggle_rules() -> void:
	_rules.visible = not _rules.visible
	_rules_button.text = "How results are decided ▾" if _rules.visible else "How results are decided ▸"


func _wrapped(node_name: String, words: String, font_size: int, ink: Color) -> Label:
	var label := Tpl.text(words, font_size, ink)
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(80, 0)
	return label


## All the words on the tab, for the tests.
func rendered_text() -> String:
	var out: Array[String] = []
	FrameTestsTab._collect(self, out)
	return "\n".join(out)
