class_name WeighSheetPanel
extends VBoxContainer
## The scale, as a calm table under the Harness tab: one row per gram-bearing line (name, editable grams, source tag),
## the total, any warnings, and a free adjustment row. Typing a number is "my scale says this" (op set_weigh); the
## tag turns to "measured" and a small "model" button puts the model figure back. Nothing is clamped here: a value far
## from the model only draws the warning line the op returns.
## Every edit goes through the op so the UI and the MCP surface are one path.

var ds: DesignSpace
var _grid: GridContainer
var _total: Label
var _warn: Label
var _note: LineEdit
var _adjust: SpinBox
var _busy := false


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "WeighSheetPanel"
	var head := Label.new()
	head.text = "Mass sheet"
	add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 160)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	_total = Label.new()
	add_child(_total)
	_warn = Label.new()
	_warn.add_theme_color_override("font_color", Color(0.9, 0.7, 0.3))
	add_child(_warn)
	var row := HBoxContainer.new()
	add_child(row)
	_note = LineEdit.new()
	_note.placeholder_text = "a few grams missing: what is it?"
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_note)
	_adjust = SpinBox.new()
	_adjust.min_value = -100000.0
	_adjust.max_value = 100000.0
	_adjust.allow_lesser = true
	_adjust.allow_greater = true
	_adjust.step = 0.1
	_adjust.suffix = "g"
	row.add_child(_adjust)
	var add := Button.new()
	add.text = "Add adjustment"
	add.pressed.connect(add_adjustment)
	row.add_child(add)
	ds.session.changed.connect(refresh)
	tree_exiting.connect(func():
		if ds.session.changed.is_connected(refresh):
			ds.session.changed.disconnect(refresh))
	refresh()


func refresh() -> void:
	if _busy:
		return
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var build := ds.session.build(ds._catalog)
	if build == null:
		_total.text = ""
		return
	for l in WeighSheet.lines(build):
		var name_label := Label.new()
		# The source tag beside the grams already says "not sourced"; the name must not say it a second time.
		name_label.text = str(l["name"]).trim_suffix(" (not sourced)")
		name_label.tooltip_text = str(l["basis"])
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(name_label)
		var is_adjust := str(l["id"]).begins_with("adjustment_")
		var box := SpinBox.new()
		box.min_value = 0.0 if not is_adjust else -100000.0
		box.max_value = 100000.0
		box.allow_greater = true
		box.allow_lesser = is_adjust
		box.step = 0.01
		box.suffix = "g"
		box.set_value_no_signal(float(l["mass_g"]))
		var id := str(l["id"])
		box.value_changed.connect(func(v: float) -> void: set_measured(id, v))
		_grid.add_child(box)
		var tag := Label.new()
		tag.text = str(l["source"])
		tag.tooltip_text = str(l["basis"])
		_grid.add_child(tag)
		var undo := Button.new()
		if str(l["source"]) == "measured" and not is_adjust:
			undo.text = "model"
			undo.pressed.connect(func() -> void: clear_measured(id))
		else:
			undo.disabled = true
			undo.flat = true
		_grid.add_child(undo)
	_total.text = "Total %.1f g" % WeighSheet.total_g(build)
	_warn.text = "\n".join(WeighSheet.warnings(build))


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
