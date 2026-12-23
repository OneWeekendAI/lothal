class_name WeighSheetPanel
extends VBoxContainer
## The scale, as a calm ledger under the Harness tab (template T8): one EditableFactRow per gram-bearing line (name, grams as
## text, unit, source tag, one action), a total, any warnings as Notices, and a free adjustment form.
## A catalogue or derived figure is read-only until the user chooses "Use my number" (an inline field with Set); the tag then
## turns to "measured" and a "Reset" link puts the model figure back. A line nobody sourced shows "—", never 0.0 g.
## Nothing is clamped here: a value far from the model only draws the warning the op returns.
## Every edit goes through the op so the UI and the MCP surface are one path.

var ds: DesignSpace
var _rows_box: VBoxContainer
var _total: HBoxContainer
var _total_value: Label
var _warn_box: VBoxContainer
var _note: LineEdit
var _adjust: SpinBox
var _busy := false


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "WeighSheetPanel"
	add_child(SectionHeading.new("Mass sheet", "Every gram of this build. Use my number puts in what your scale says.", false))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 160)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	scroll.add_child(_rows_box)
	_total = HBoxContainer.new()
	_total.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var total_name := Tpl.text("Total", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	total_name.custom_minimum_size = Vector2(FactTable.LABEL_W, 0)
	_total.add_child(total_name)
	_total_value = Tpl.text("", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	_total_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_total_value.custom_minimum_size = Vector2(FactTable.VALUE_W, 0)
	_total.add_child(_total_value)
	var total_unit := Tpl.text("g", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MUTED)
	total_unit.custom_minimum_size = Vector2(FactTable.UNIT_W, 0)
	_total.add_child(total_unit)
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W - 48, 0)
	add_child(rule)
	add_child(_total)
	_warn_box = VBoxContainer.new()
	add_child(_warn_box)
	var form := FormSection.new("Add adjustment", "A few grams missing from the list: tape, zip ties, solder.")
	_note = LineEdit.new()
	_note.placeholder_text = "what is it?"
	_note.custom_minimum_size = Vector2(240, 0)
	form.add_row(FormRow.new("Note", _note))
	_adjust = SpinBox.new()
	_adjust.min_value = -100000.0
	_adjust.max_value = 100000.0
	_adjust.allow_lesser = true
	_adjust.allow_greater = true
	_adjust.step = 0.1
	_adjust.suffix = "g"
	form.add_row(FormRow.new("Mass", _adjust))
	form.set_primary("Add adjustment").pressed.connect(add_adjustment)
	add_child(form)
	ds.session.changed.connect(refresh)
	tree_exiting.connect(func():
		if ds.session.changed.is_connected(refresh):
			ds.session.changed.disconnect(refresh))
	refresh()


func refresh() -> void:
	if _busy:
		return
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	for c in _warn_box.get_children():
		_warn_box.remove_child(c)
		c.queue_free()
	var build := ds.session.build(ds._catalog)
	if build == null:
		_total_value.text = ""
		return
	for l in WeighSheet.lines(build):
		var id := str(l["id"])
		var is_adjust := id.begins_with("adjustment_")
		# The source tag beside the grams already says "not sourced"; the name must not say it a second time.
		var row := EditableFactRow.new(id, str(l["name"]).trim_suffix(" (not sourced)"),
			float(l["mass_g"]) if str(l["source"]) != "not sourced" and WeighSheet.in_total(l) else -1.0, str(l["source"]), str(l["basis"]), is_adjust)
		row.committed.connect(func(line_id: String, grams: float) -> void: set_measured(line_id, grams))
		row.reset.connect(func(line_id: String) -> void: clear_measured(line_id))
		_rows_box.add_child(row)
	_total_value.text = "%.1f" % WeighSheet.total_g(build)
	for w in WeighSheet.warnings(build):
		_warn_box.add_child(Notice.new(Notice.Severity.WARNING, str(w)))


## The ledger rows as shown, id -> {value, tag, action}, for tests.
func ledger() -> Dictionary:
	var out := {}
	for r in _rows_box.get_children():
		var row := r as EditableFactRow
		out[row.id] = {"value": row.shown_value(), "tag": row.tag.word, "action": row.action.text if row.action.visible else "",
			"can_reset": row.reset_button.visible}
	return out


## The total as shown.
func total_text() -> String:
	return "%s g" % _total_value.text if _total_value.text != "" else ""


## Driven from the spin boxes AND from tests: Range.value_changed does not fire for values set from code.
func set_measured(id: String, grams: float) -> Dictionary:
	if id.begins_with("adjustment_"):
		return {}
	return _run({"line_id": id, "grams": grams})


func clear_measured(id: String) -> Dictionary:
	return _run({"line_id": id, "clear": true})


func add_adjustment() -> Dictionary:
	var r := _run({"adjust_grams": _adjust.value, "adjust_note": _note.text})
	_adjust.value = 0.0
	_note.text = ""
	return r


func _run(args: Dictionary) -> Dictionary:
	_busy = true
	var r: Dictionary = Ops.run("set_weigh", ds.op_ctx(), args)
	_busy = false
	refresh()
	return r
