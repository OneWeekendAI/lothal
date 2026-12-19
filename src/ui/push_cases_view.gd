class_name PushCasesView
extends VBoxContainer
## "Push the arms" (frame work item 3), the block on the Arms tab: choose how the frame is pushed, give the case's numbers, and read what
## happens to each distinct arm. All the physics is `PushCases`; this only asks for it and lays it out with the shared templates.
##
## One focal number (how many times over the weakest arm holds the push), then per distinct arm the force, the bending moment, the
## highest stress and where, how far the motor end moves, and what breaks first. The formulas, inputs and assumptions are under a
## "How this is worked out" fold. The case and every input are remembered in `PushCases.chosen`, so they survive leaving the tab.

signal changed

var picker: OptionButton
var spins := {}            # input key -> SpinBox
var direction_picker: OptionButton
var all_arms_check: CheckBox
var fold_button: Button

var _inputs_box: VBoxContainer
var _strip: FigureStrip
var _says: Label
var _results: VBoxContainer
var _notices: VBoxContainer
var _how: DocSection
var _ctx := {}
var _ctx_fn := Callable()
var _arms_fn := Callable()
var _arms: Array = []
## True when what is shown is out of date. The block is drawn only while it can be seen, once per frame however many times the
## page is rendered (a tab you are not on costs nothing), and at once when something reads it (`answer`, `rendered_text`).
var _dirty := false
var _queued := false
var _answer := {}
var _built := false


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(SectionHeading.new("Push the arms", "Pick how the frame is pushed to see what each arm goes through."))
	picker = OptionButton.new()
	for id in PushCases.IDS:
		picker.add_item(str(PushCases.LABELS[id]))
	picker.item_selected.connect(_on_case_picked)
	add_child(FormRow.new("How it is pushed", picker))
	_inputs_box = VBoxContainer.new()
	_inputs_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_inputs_box)
	_strip = FigureStrip.new(true)
	add_child(_strip)
	_says = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_says.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_says)
	_notices = VBoxContainer.new()
	add_child(_notices)
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(_results)
	fold_button = Tpl.link_button("How this is worked out ▸")
	fold_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fold_button.pressed.connect(_toggle_fold)
	add_child(fold_button)
	_how = DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	_how.visible = false
	add_child(_how)
	_build_inputs()
	_built = true
	visibility_changed.connect(func() -> void: if is_visible_in_tree(): _queue())


## Gives the block the build's numbers and the arms to push on, and draws the answer. A moulded frame passes no arms.
## `ctx_fn` and `arms_fn` return the build's numbers and the arm models when asked (the peak-thrust sweep and measuring the arms are
## the costly parts, and only a visible block needs them).
func show_for(ctx_fn: Callable, arms_fn: Callable) -> void:
	_ctx_fn = ctx_fn
	_arms_fn = arms_fn
	_dirty = true
	_queue()


func _queue() -> void:
	if _dirty and not _queued and is_inside_tree() and is_visible_in_tree():
		_queued = true
		flush.call_deferred()


## Draws now if what is shown is out of date.
func flush() -> void:
	_queued = false
	if not _dirty or not _built:
		return
	_dirty = false
	_ctx = _ctx_fn.call() if _ctx_fn.is_valid() else PushCases.context_of_build(null)
	_arms = _arms_fn.call() if _arms_fn.is_valid() else []
	_draw()


func case_id() -> String:
	flush()
	return str(PushCases.remembered()["case"])


## The case chosen from code or a test: the same path as the picker.
func select_case(id: String) -> void:
	var at := PushCases.IDS.find(id)
	if at < 0:
		return
	picker.select(at)
	_on_case_picked(at)


## An input typed from code or a test: the same path as the spin box (a Range does not signal when set from code).
func set_input(key: String, value: Variant) -> void:
	if key == "own_dir" and direction_picker != null:
		direction_picker.select(PushCases.DIRECTIONS.find(str(value)))
	elif key == "own_all" and all_arms_check != null:
		all_arms_check.button_pressed = bool(value)
	elif spins.has(key):
		(spins[key] as SpinBox).set_value_no_signal(float(value))
	PushCases.remember(key, value)
	flush()
	_draw()


func answer() -> Dictionary:
	flush()
	return _answer


func is_folded_open() -> bool:
	return _how.visible


## Everything the block shows, one line each, for tests and for the text seam of the Arms tab.
func rendered_text() -> String:
	flush()
	var lines: Array[String] = [str(PushCases.LABELS[case_id()]), _says.text]
	for c in _strip.cells():
		lines.append("%s %s %s" % [c["label"], c["value"], c["unit"]])
	_collect(_results, lines)
	_collect(_notices, lines)
	return "\n".join(lines)


static func _collect(node: Node, lines: Array[String]) -> void:
	for c in node.get_children():
		if c is Label:
			lines.append((c as Label).text)
		elif c is FactTable:
			for f in (c as FactTable).facts():
				lines.append("%s: %s %s" % [f.get("label", ""), f.get("value", ""), f.get("unit", "")])
		else:
			_collect(c, lines)


func _on_case_picked(index: int) -> void:
	PushCases.remember("case", PushCases.IDS[index])
	_build_inputs()
	flush()
	_draw()


func _toggle_fold() -> void:
	_how.visible = not _how.visible
	fold_button.text = "How this is worked out ▾" if _how.visible else "How this is worked out ▸"


func _build_inputs() -> void:
	for c in _inputs_box.get_children():
		_inputs_box.remove_child(c)
		c.queue_free()
	spins.clear()
	direction_picker = null
	all_arms_check = null
	var state := PushCases.remembered()
	picker.select(maxi(PushCases.IDS.find(str(state["case"])), 0))
	for spec in PushCases.inputs_of(str(state["case"])):
		var spin := SpinBox.new()
		spin.min_value = float(spec["min"])
		spin.max_value = float(spec["max"])
		spin.step = float(spec["step"])
		spin.suffix = str(spec["unit"])
		spin.set_value_no_signal(float(state[spec["key"]]))
		var key := str(spec["key"])
		spin.value_changed.connect(func(v: float) -> void: _on_spin(key, v))
		spins[key] = spin
		_inputs_box.add_child(FormRow.new(str(spec["label"]), spin, "", 260))
	if str(state["case"]) == PushCases.OWN:
		direction_picker = OptionButton.new()
		for d in PushCases.DIRECTIONS:
			direction_picker.add_item({PushCases.UP: "Up", PushCases.DOWN: "Down", PushCases.SIDE: "Sideways"}[d])
		direction_picker.select(maxi(PushCases.DIRECTIONS.find(str(state["own_dir"])), 0))
		direction_picker.item_selected.connect(func(i: int) -> void: set_input("own_dir", PushCases.DIRECTIONS[i]))
		_inputs_box.add_child(FormRow.new("Direction", direction_picker, "", 260))
		all_arms_check = CheckBox.new()
		all_arms_check.text = "on every arm at once"
		all_arms_check.button_pressed = bool(state["own_all"])
		all_arms_check.toggled.connect(func(on: bool) -> void: set_input("own_all", on))
		_inputs_box.add_child(FormRow.new("Where", all_arms_check, "", 260))


func _on_spin(key: String, value: float) -> void:
	PushCases.remember(key, value)
	flush()
	_draw()


static func _n(v: float) -> String:
	return "%.0f" % v if v >= 100.0 else "%.1f" % v if v >= 10.0 else "%.2f" % v


func _draw() -> void:
	if not _built:
		return
	var state := PushCases.remembered()
	_answer = PushCases.evaluate(str(state["case"]), _ctx, _arms, state)
	var rec: Dictionary = _answer["case"]
	for box in [_results, _notices]:
		for c in (box as Node).get_children():
			(box as Node).remove_child(c)
			c.queue_free()
	var notes: Array = []
	var figures: Array = []
	if not bool(rec["known"]):
		_says.text = str(rec["reason"])
		figures.append({"label": "Holds this push", "value": "—", "unit": "", "tag": SourceTag.NOT_SOURCED, "unknown": true})
	else:
		var worst_i := int(_answer["worst"])
		var shown: Dictionary = _answer["arms"][worst_i] if worst_i >= 0 else _answer["arms"][0]
		var res: Dictionary = shown["result"]
		var focal := "—"
		var unit := ""
		if bool(res.get("known", false)) and bool(res.get("strength_known", false)):
			var times := float(res["times"])
			if is_inf(times):
				focal = "no push"
			elif times < 1.0:
				# Under 1 the arm does not hold: say so, never "0.7 times over".
				focal = "breaks"
				unit = "(%.1f times too hard)" % (1.0 / times)
			else:
				focal = "%.1f" % times if times < 100.0 else "%.0f" % times
				unit = "times over"
		figures.append({"label": "Holds this push" if focal != "—" else "Holds this push (not computed)", "value": focal, "unit": unit,
			"tag": str(rec["tag"]), "unknown": focal == "—"})
		_says.text = _statement(rec, shown)
		_draw_arms(rec)
		for w in rec["warnings"]:
			notes.append(w)
	_strip.set_figures(figures)
	for w in notes:
		_notices.add_child(Notice.new(Notice.Severity.WARNING, str(w)))
	_fill_how(rec)
	changed.emit()


func _statement(rec: Dictionary, shown: Dictionary) -> String:
	var dir: String = {PushCases.UP: "up", PushCases.DOWN: "down", PushCases.SIDE: "sideways"}.get(str(rec["direction"]), "")
	var lead := "%s: %s N pushing %s %s." % [rec["label"], _n(float(shown["force_n"])), dir, rec["where"]]
	return lead


static func _cap(s: String) -> String:
	return s if s == "" else s[0].to_upper() + s.substr(1)


func _draw_arms(rec: Dictionary) -> void:
	var rows: Array = _answer["arms"]
	var named := rows.size() > 1 or (str((rows[0]["arm"] as Dictionary).get("name", "")) != "" and int((rows[0]["arm"] as Dictionary).get("count", 1)) > 1)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var arm: Dictionary = row["arm"]
		var res: Dictionary = row["result"]
		var table := FactTable.new([])
		if named:
			var title := _cap(str(arm.get("name", "")))
			if int(arm.get("count", 1)) > 1:
				title += " (%d arms like it)" % int(arm["count"])
			_results.add_child(Tpl.text(title, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
		var tag := str(rec["tag"])
		table.add_fact("Push on this arm", _n(float(row["force_n"])), "N", tag)
		if not bool(res.get("known", false)):
			table.add_fact("Arm figures", "not computed: " + str(res.get("reason", "")).trim_prefix("not computed: "), "", SourceTag.NOT_SOURCED, "", true)
		else:
			# Computed from the geometry and a characteristic strength: an estimate when the case or the strength is, else derived.
			var tier_word := str(res["tier"])
			var arm_tag := SourceTag.ESTIMATE if (tag == SourceTag.ESTIMATE or tier_word.contains("character") or tier_word.contains("estimat")) else SourceTag.DERIVED
			table.add_fact("Bending moment", _n(float(res["moment_nm"])), "N·m", arm_tag)
			table.add_fact("Highest stress", _n(float(res["stress_mpa"])), "MPa", arm_tag)
			table.add_fact("Where", str(res["where"]), "", "", "", true)
			var move_mm := float(res["tip_m"]) * 1000.0
			table.add_fact("Motor end moves", "%.2f" % move_mm if move_mm >= 0.005 else "under 0.01", "mm", arm_tag)
			table.add_fact("Holds the sideways push (bending only)" if str(rec["id"]) == PushCases.TWIST else "Holds this push", PushCases.times_words(float(res["times"]), bool(res["strength_known"])), "", arm_tag, "", true)
			table.add_fact("What breaks first", str(res["breaks_first"]), "", "", "", true)
		var tw: Dictionary = row["twist"]
		if not tw.is_empty():
			table.add_fact("Motor torque on the arm", "%.3f" % float(tw["torque_nm"]), "N·m", SourceTag.DERIVED)
			table.add_fact("Twist stress", _n(float(tw["shear_mpa"])), "MPa", SourceTag.DERIVED)
			table.add_fact("Twist angle", str(tw["twist"]), "", SourceTag.NOT_SOURCED if str(tw["twist"]) == "not sourced" else SourceTag.DERIVED, "", true)
			table.add_fact("Twist holds", str(tw["holds"]), "", SourceTag.NOT_SOURCED if str(tw["holds"]) == "not sourced" else SourceTag.DERIVED, "", true)
		_results.add_child(table)


func _fill_how(rec: Dictionary) -> void:
	remove_child(_how)
	_how.queue_free()
	_how = DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	_how.visible = fold_button.text.ends_with("▾")
	add_child(_how)
	_how.add_paragraph(str(rec["formula"]), LothalTheme.TEXT_MUTED)
	for i in rec["inputs"]:
		_how.add_paragraph("%s: %s %s (%s)" % [i["label"], _n(float(i["value"])), i["unit"], i["source"]], LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	for a in rec["assumptions"]:
		_how.add_paragraph(str(a), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	_how.add_paragraph("Strength is the material's tensile figure from the materials table, a characteristic number: no bending strength is sourced for carbon plate. No stress concentration at slot ends.",
		LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
