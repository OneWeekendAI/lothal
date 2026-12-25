class_name RealTestsBlock
extends VBoxContainer
## Frame item 20, the screen half, at the foot of the Tests tab: pick a bench or flight test, read its short guide (what you need,
## how to set it up, what to read), enter the result, and see the predicted figure beside the measured one with the difference and
## what the measurement is good to. Saved results are listed with their dates, newest first, each as a Notice whose "Why" says the
## conditions, where the band comes from and where the prediction comes from. Every figure is `RealTests`' own; nothing here works
## one out, and a result never replaces the prediction on any tab.

## Mutation hook for the UI checks: "" in the app.
static var plant := ""

var ds: DesignSpace
var kind := RealTests.KIND_FRAME_MASS
var kind_picker: OptionButton
var guide: DocSection
var form: FormSection
var method_picker: OptionButton
var date_input: LineEdit
var conditions_input: LineEdit
## Input key -> LineEdit, for the chosen kind.
var inputs := {}
var input_rows := {}
var date_row: FormRow
var facts: FactTable
var verdict_notice: Notice
var records_box: VBoxContainer
var empty_label: Label
var message: Label
## Where the prediction and the band come from, under the table.
var sources: Label
## The record Notices as shown, newest first: [{id, notice}].
var record_rows: Array = []
var _verdict_box: VBoxContainer
## After a Remove: "Removed ... Undo", which puts the list back exactly as it was. Hidden until something is removed.
var undo_bar: HBoxContainer
var undo_label: Label
var undo_button: Button
var _before_remove: Array = []


func _init(p_ds: DesignSpace = null) -> void:
	ds = p_ds
	name = "RealTestsBlock"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(SectionHeading.new("Real tests", "Test the real frame against what Lothal predicts. A result is shown beside the prediction, never in its place."))
	kind_picker = OptionButton.new()
	kind_picker.name = "KindPicker"
	for k in RealTests.KIND_ORDER:
		var spec := RealTests.kind_of(k)
		kind_picker.add_item("%s (%s)" % [spec["title"], spec["where"]])
	kind_picker.item_selected.connect(func(i: int) -> void: select_kind(RealTests.KIND_ORDER[i]))
	add_child(FormRow.new("Test", kind_picker))
	guide = DocSection.new("How to do it", "", Tpl.TEXT_MAX_W, true)
	guide.name = "Guide"
	add_child(guide)
	form = FormSection.new("Enter a result", "", true)
	form.name = "Form"
	add_child(form)
	var save_button := form.set_primary("Save result")
	if plant != "save_unbound":
		save_button.pressed.connect(func() -> void: save())
	message = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.WARNING)
	message.name = "Message"
	message.visible = false
	add_child(message)
	add_child(SectionHeading.new("Predicted against measured"))
	facts = FactTable.new()
	facts.name = "Compare"
	add_child(facts)
	sources = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	sources.name = "Sources"
	sources.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sources.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
	sources.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(sources)
	_verdict_box = VBoxContainer.new()
	add_child(_verdict_box)
	add_child(SectionHeading.new("Results", "Every result saved with this design, newest first."))
	undo_bar = HBoxContainer.new()
	undo_bar.name = "UndoRemove"
	undo_bar.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	undo_label = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	undo_bar.add_child(undo_label)
	undo_button = Tpl.link_button("Undo")
	undo_button.pressed.connect(func() -> void: undo_remove())
	undo_bar.add_child(undo_button)
	undo_bar.visible = false
	add_child(undo_bar)
	empty_label = Tpl.text("No results yet.", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	add_child(empty_label)
	records_box = VBoxContainer.new()
	records_box.name = "Records"
	records_box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(records_box)
	select_kind(kind)


func _build() -> Build:
	if ds == null:
		return null
	return ds.session.build(ds._catalog)


## Shows the guide and the form for `p_kind`, cleared.
func select_kind(p_kind: String) -> void:
	kind = p_kind
	kind_picker.select(RealTests.KIND_ORDER.find(kind))
	var spec := RealTests.kind_of(kind)
	for r in form.rows:
		r.get_parent().remove_child(r)
		r.queue_free()
	form.rows.clear()
	inputs.clear()
	input_rows.clear()
	method_picker = OptionButton.new()
	method_picker.name = "Method"
	for m in spec["methods"]:
		method_picker.add_item(str(m["label"]))
	method_picker.item_selected.connect(func(_i: int) -> void: _method_changed())
	form.add_row(FormRow.new("Method", method_picker))
	date_input = LineEdit.new()
	date_input.name = "Date"
	date_input.custom_minimum_size = Vector2(140, 0)
	date_input.text = Time.get_date_string_from_system()
	date_input.text_changed.connect(func(_t: String) -> void: update_preview())
	date_row = form.add_row(FormRow.new("Date", date_input, "Year-month-day."))
	conditions_input = LineEdit.new()
	conditions_input.name = "Conditions"
	conditions_input.custom_minimum_size = Vector2(280, 0)
	conditions_input.placeholder_text = "Where, temperature, what was fitted"
	form.add_row(FormRow.new("Conditions", conditions_input))
	for inp in spec["inputs"]:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var field := LineEdit.new()
		field.name = "In_" + str(inp["key"])
		field.custom_minimum_size = Vector2(100, 0)
		field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		field.text_changed.connect(func(_t: String) -> void: update_preview())
		box.add_child(field)
		box.add_child(Tpl.text(str(inp["unit"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
		inputs[str(inp["key"])] = field
		input_rows[str(inp["key"])] = form.add_row(FormRow.new(str(inp["label"]), box, str(inp["help"])))
	_write_guide()
	_method_changed()


func _method_changed() -> void:
	if input_rows.has("frequency_step"):
		(input_rows["frequency_step"] as Control).visible = method_id() == "spectrum"
	update_preview()


func method_id() -> String:
	var spec := RealTests.kind_of(kind)
	var i := maxi(method_picker.selected, 0)
	return str(spec["methods"][i]["id"])


func set_method(id: String) -> void:
	var spec := RealTests.kind_of(kind)
	for i in (spec["methods"] as Array).size():
		if str(spec["methods"][i]["id"]) == id:
			method_picker.select(i)
	_method_changed()


func set_input(key: String, text: String) -> void:
	(inputs[key] as LineEdit).text = text
	update_preview()


## The guide: what you need, the steps, what to read, then the prediction it checks.
func _write_guide() -> void:
	for c in guide.paragraphs.duplicate():
		c.get_parent().remove_child(c)
		c.queue_free()
	guide.paragraphs.clear()
	var spec := RealTests.kind_of(kind)
	guide.add_paragraph("You need: " + str(spec["equipment"]))
	var n := 1
	for step in spec["setup"] + spec["read"]:
		guide.add_paragraph("%d. %s" % [n, step])
		n += 1
	if spec.has("note"):
		guide.add_paragraph(str(spec["note"]))
	var b := _build()
	if kind == RealTests.KIND_TIP_STIFFNESS:
		var g := RealTests.hang_needed_g(b, 0.01)
		if is_finite(g):
			guide.add_paragraph("This arm: hang at least %s g with a 0.01 mm dial gauge, or %s g with a 0.5 mm steel rule, so the drop is ten gauge steps." % [
				RealTests._num(g), RealTests._num(RealTests.hang_needed_g(b, 0.5))], LothalTheme.TEXT_MAIN)
	guide.add_paragraph("It checks: %s." % spec["predicts"], LothalTheme.TEXT_MAIN)


## The record the form holds now (inputs that do not parse are left out, so the check names them).
func draft() -> Dictionary:
	var vals := {}
	for key in inputs:
		var t := (inputs[key] as LineEdit).text.strip_edges()
		if t.is_valid_float():
			vals[key] = t.to_float()
	return RealTests.make(kind, date_input.text.strip_edges(), conditions_input.text.strip_edges(), method_id(), vals, _build(), "", _revision())


func _revision() -> String:
	return DesignFile.design_revision(ds.session) if ds != null else ""


## Fills the predicted / measured table and the verdict for the form as it stands. Returns the comparison.
func update_preview() -> Dictionary:
	if facts == null or date_input == null:
		return {}
	var c := RealTests.compare(draft(), _build(), _revision())
	facts.clear()
	var pred: Dictionary = c["predicted"]
	var meas: Dictionary = c["measured"]
	var unit := str(pred["unit"])
	var ranged := bool(pred["known"]) and float(pred["high"]) > float(pred["low"]) * (1.0 + RealTests.SAME_PREDICTION)
	if bool(pred["known"]):
		facts.add_fact("Predicted, 45 deg to weave" if ranged else "Predicted", RealTests._num(float(pred["value"])), unit, SourceTag.DERIVED)
		if ranged:
			facts.add_fact("Predicted, along weave", RealTests._num(float(pred["high"])), unit, SourceTag.DERIVED)
	else:
		facts.add_fact("Predicted", "—", unit, SourceTag.NOT_SOURCED)
	var mshow := float(meas["value"])
	if plant == "measured_shows_prediction" and bool(pred["known"]):
		mshow = float(pred["value"])
	facts.add_fact("Measured", RealTests._num(mshow) if bool(meas["ok"]) else "—", unit, SourceTag.MEASURED if bool(meas["ok"]) else SourceTag.NOT_SOURCED)
	# A ranged prediction is missed from its nearer end; inside the range is no difference to state.
	var off := float(c["off_by"])
	if ranged and is_finite(off):
		facts.add_fact("Difference", "inside the range" if off == 0.0 else RealTests.pct_text(off) + " from the nearer end", "")
	else:
		facts.add_fact("Difference", RealTests.pct_text(float(c["diff"])), "")
	var tool_bound := kind == RealTests.KIND_TAP_FREQUENCY and method_id() == "tap_tool"
	facts.add_fact("Tool's stated bound" if tool_bound else "Resolution band", ("±" + RealTests._num(float(c["band"]) * 100.0)) if is_finite(float(c["band"])) else "—", "%",
		SourceTag.DERIVED if bool(meas["ok"]) else "")
	sources.text = "Prediction: %s\nBand: %s" % [str(pred["source"]) if bool(pred["known"]) else str(pred["reason"]),
		(str(meas["band_source"]) + " " + str(meas["band_covers"])) if bool(meas["ok"]) else "worked once the readings are in."]
	for ch in _verdict_box.get_children():
		_verdict_box.remove_child(ch)
		ch.queue_free()
	verdict_notice = Notice.new(_severity(str(c["verdict"])), str(c["text"]) if (meas["ok"] or bool(pred["known"])) else "Enter the readings to compare.", "")
	_verdict_box.add_child(verdict_notice)
	return c


static func _severity(verdict: String) -> Notice.Severity:
	match verdict:
		RealTests.AGREES: return Notice.Severity.SUCCESS
		RealTests.DISAGREES: return Notice.Severity.WARNING
	return Notice.Severity.INFO


## Saves the form as a record. False, with the reason shown, when a reading or the date is not right; nothing is clamped.
func save() -> bool:
	var problems: Array[String] = []
	date_row.set_validation("" if RealTests.valid_date(date_input.text.strip_edges()) else "Write the date as year-month-day, such as 2026-12-25.")
	if not RealTests.valid_date(date_input.text.strip_edges()):
		problems.append("the date")
	var rec := draft()
	var m := RealTests.measured(rec)
	for key in input_rows:
		var row: FormRow = input_rows[key]
		if not row.visible:
			continue
		var t := (inputs[key] as LineEdit).text.strip_edges()
		var ok := t.is_valid_float() and t.to_float() > 0.0
		row.set_validation("" if ok else "A number above zero.")
		if not ok:
			problems.append(row.label_label.text.to_lower())
	if not problems.is_empty() or not bool(m["ok"]):
		message.text = "▲ Not saved: check %s." % ", ".join(PackedStringArray(problems)) if not problems.is_empty() else "▲ Not saved."
		message.visible = true
		return false
	message.visible = false
	undo_bar.visible = false
	_before_remove = []
	if plant != "save_dropped":
		ds.session.add_real_test(rec)
	render()
	return true


## Lists the saved records, newest first (by date, then by the order they were saved).
func render() -> void:
	if ds == null:
		return
	_write_guide()
	update_preview()
	for ch in records_box.get_children():
		records_box.remove_child(ch)
		ch.queue_free()
	record_rows.clear()
	var list: Array = ds.session.real_tests()
	var order: Array = []
	for i in list.size():
		order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		var dx := str(list[x]["date"])
		var dy := str(list[y]["date"])
		return dx > dy if dx != dy else x > y)
	var b := _build()
	var rev := _revision()
	for i in order:
		var r: Dictionary = list[i]
		var c := RealTests.compare(r, b, rev)
		var spec := RealTests.kind_of(str(r["kind"]))
		var why := PackedStringArray()
		if str(r["conditions"]) != "":
			why.append("Conditions: %s." % r["conditions"])
		why.append("Band: " + str(c["measured"]["band_source"]) + " " + str(c["measured"].get("band_covers", "")))
		if bool(c["predicted"]["known"]):
			why.append("Prediction: " + str(c["predicted"]["source"]))
		for w in c["warnings"]:
			why.append(str(w))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
		var notice := Notice.new(_severity(str(c["verdict"])), "%s  ·  %s  ·  %s" % [r["date"], spec["title"], c["text"]], " ".join(why))
		notice.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
		notice.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.add_child(notice)
		var remove := Tpl.link_button("Remove")
		var rid := str(r["id"])
		remove.pressed.connect(func() -> void: remove_record(rid))
		line.add_child(remove)
		records_box.add_child(line)
		record_rows.append({"id": rid, "notice": notice, "verdict": str(c["verdict"])})
	empty_label.visible = record_rows.is_empty()


## Removes a result, and offers Undo for it (the whole list as it was, so the order comes back too).
func remove_record(id: String) -> void:
	var before: Array = ds.session.real_tests()
	var gone := before.filter(func(r: Dictionary) -> bool: return str(r["id"]) == id)
	if gone.is_empty() or not ds.session.remove_real_test(id):
		return
	_before_remove = before
	undo_label.text = "Removed the %s result of %s." % [str(RealTests.kind_of(str(gone[0]["kind"])).get("title", "")).to_lower(), gone[0]["date"]]
	undo_bar.visible = plant != "no_undo"
	render()


func undo_remove() -> void:
	if _before_remove.is_empty():
		return
	ds.session.set_real_tests(_before_remove)
	_before_remove = []
	undo_bar.visible = false
	render()
