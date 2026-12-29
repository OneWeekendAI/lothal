class_name CareBlock
extends VBoxContainer
## Frame item 21, the screen half, on the frame sheet's Build tab below "Build checks": when to inspect, the inspection checklist (ticks
## saved with the design), when to replace an arm, the crash record (with what the crash model expected to go first), the spares and the
## flight log. Every figure and line is `CareLog`'s; a sourced line shows its source, an unsourced one is grey with its reason.

## Mutation hook for the UI checks: "" in the app.
static var plant := ""

var ds: DesignSpace
var schedule_box: VBoxContainer
var checklist_box: VBoxContainer
var replace_box: VBoxContainer
## Check id -> CheckBox.
var ticks := {}
var clear_button: Button
var crash_form: FormSection
var date_input: LineEdit
var case_picker: OptionButton
var hit_input: LineEdit
var speed_input: LineEdit
var damaged_input: LineEdit
var action_picker: OptionButton
var notes_input: LineEdit
var speed_row: FormRow
var date_row: FormRow
var preview_box: VBoxContainer
var preview_notice: Notice
var message: Label
var crash_list: VBoxContainer
var crash_empty: Label
## The saved crashes as shown, newest first: [{id, notice}].
var crash_rows: Array = []
var undo_bar: HBoxContainer
var undo_label: Label
var undo_button: Button
var rank_note: Label
var scope_label: Label
var spares_box: VBoxContainer
## The spares table (the standard FactTable) and its footnote book.
var spares_table: FactTable
## The spares as shown: [{part, size, count, note}].
var spare_rows: Array = []
var flight_form: FormSection
var f_date: LineEdit
var f_minutes: LineEdit
var f_where: LineEdit
var f_date_row: FormRow
var f_minutes_row: FormRow
var f_message: Label
var flight_list: VBoxContainer
var flight_rows: Array = []
var totals_label: Label
var sim_box: VBoxContainer
var _before_remove: Array = []
## The inspection list and the spares are slow to work out and depend only on the design (and the speed), so they are kept per revision.
var _cache_rev := ""
var _inspection: Array = []
var _spares_key := ""
var _spares: Dictionary = {}


func _init(p_ds: DesignSpace = null) -> void:
	ds = p_ds
	name = "CareBlock"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(SectionHeading.new("Care and repair", "What to check, when to replace a part, and the record of what this frame has been through."))
	scope_label = _para("", LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	scope_label.name = "Scope"
	add_child(scope_label)
	add_child(SectionHeading.new("When to inspect"))
	schedule_box = _box("Schedule")
	add_child(SectionHeading.new("Inspection checklist", "Tick each as you check it. Ticks are saved with the design."))
	checklist_box = _box("Checklist")
	clear_button = Tpl.link_button("Clear ticks (new session)")
	clear_button.name = "ClearTicks"
	clear_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	clear_button.pressed.connect(func() -> void: clear_ticks())
	add_child(clear_button)
	add_child(SectionHeading.new("When to replace an arm"))
	replace_box = _box("Replace")
	_build_crash_form()
	_build_lists()
	_build_flight_form()


func _box(n: String) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.name = n
	b.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(b)
	return b


static func _para(s: String, ink: Color = LothalTheme.TEXT_MAIN, fsize: int = LothalTheme.FONT_SIZE_BODY) -> Label:
	var l := Tpl.text(s, fsize, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


static func _num(v: float) -> String:
	return ("%.2f" % v).rstrip("0").rstrip(".")


static func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _build_crash_form() -> void:
	crash_form = FormSection.new("Crash record", "Write down a crash. Lothal says which part its crash model expected to go first.", true)
	crash_form.name = "CrashForm"
	add_child(crash_form)
	date_input = LineEdit.new()
	date_input.name = "Date"
	date_input.custom_minimum_size = Vector2(140, 0)
	date_input.text = Time.get_date_string_from_system()
	date_row = crash_form.add_row(FormRow.new("Date", date_input, "Year-month-day."))
	case_picker = OptionButton.new()
	case_picker.name = "Direction"
	for id in CrashCases.IDS:
		case_picker.add_item(str(CrashCases.LABELS[id]))
	case_picker.add_item("not known")
	case_picker.selected = 0
	case_picker.item_selected.connect(func(_i: int) -> void: update_preview())
	crash_form.add_row(FormRow.new("Direction", case_picker))
	hit_input = LineEdit.new()
	hit_input.name = "WhatHit"
	hit_input.custom_minimum_size = Vector2(240, 0)
	hit_input.placeholder_text = "A tree, the ground, a gate"
	crash_form.add_row(FormRow.new("What it hit", hit_input))
	speed_input = LineEdit.new()
	speed_input.name = "Speed"
	speed_input.custom_minimum_size = Vector2(100, 0)
	speed_input.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_input.text_changed.connect(func(_t: String) -> void: update_preview())
	var sbox := HBoxContainer.new()
	sbox.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	sbox.add_child(speed_input)
	sbox.add_child(Tpl.text("m/s", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	speed_row = crash_form.add_row(FormRow.new("Impact speed", sbox, "Leave blank if you do not know."))
	damaged_input = LineEdit.new()
	damaged_input.name = "Damaged"
	damaged_input.custom_minimum_size = Vector2(240, 0)
	damaged_input.placeholder_text = "Parts damaged, separated by commas"
	crash_form.add_row(FormRow.new("Parts damaged", damaged_input))
	action_picker = OptionButton.new()
	action_picker.name = "Action"
	for a in CareLog.ACTIONS:
		action_picker.add_item(str(CareLog.ACTION_LABELS[a]))
	crash_form.add_row(FormRow.new("What you did", action_picker))
	notes_input = LineEdit.new()
	notes_input.name = "Notes"
	notes_input.custom_minimum_size = Vector2(240, 0)
	crash_form.add_row(FormRow.new("Notes", notes_input))
	preview_box = VBoxContainer.new()
	preview_box.name = "Preview"
	add_child(preview_box)
	var save_button := crash_form.set_primary("Save crash")
	if plant != "save_unbound":
		save_button.pressed.connect(func() -> void: save_crash())
	message = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.WARNING)
	message.name = "Message"
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	message.visible = false
	add_child(message)


func _build_lists() -> void:
	add_child(SectionHeading.new("Saved crashes", "Newest first."))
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
	crash_empty = Tpl.text("No crashes recorded.", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	add_child(crash_empty)
	crash_list = _box("Crashes")
	crash_list.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(SectionHeading.new("Spares", "What to keep, the part the crash model says goes first at the top."))
	rank_note = _para("", LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	rank_note.name = "RankNote"
	add_child(rank_note)
	spares_box = _box("Spares")


func _build_flight_form() -> void:
	add_child(SectionHeading.new("Flight log", "Flights you enter by hand, and the sim's flights of this frame."))
	flight_form = FormSection.new("", "", false)
	flight_form.name = "FlightForm"
	add_child(flight_form)
	f_date = LineEdit.new()
	f_date.name = "FlightDate"
	f_date.custom_minimum_size = Vector2(140, 0)
	f_date.text = Time.get_date_string_from_system()
	f_date_row = flight_form.add_row(FormRow.new("Date", f_date, "Year-month-day."))
	f_minutes = LineEdit.new()
	f_minutes.name = "FlightMinutes"
	f_minutes.custom_minimum_size = Vector2(100, 0)
	f_minutes.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var mbox := HBoxContainer.new()
	mbox.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	mbox.add_child(f_minutes)
	mbox.add_child(Tpl.text("min", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	f_minutes_row = flight_form.add_row(FormRow.new("Duration", mbox, "Leave blank if you did not time it."))
	f_where = LineEdit.new()
	f_where.name = "FlightWhere"
	f_where.custom_minimum_size = Vector2(240, 0)
	flight_form.add_row(FormRow.new("Where", f_where))
	var fsave := flight_form.set_primary("Save flight")
	if plant != "flight_unbound":
		fsave.pressed.connect(func() -> void: save_flight())
	f_message = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.WARNING)
	f_message.name = "FlightMessage"
	f_message.visible = false
	add_child(f_message)
	totals_label = _para("", LothalTheme.TEXT_MUTED)
	totals_label.name = "Totals"
	add_child(totals_label)
	flight_list = _box("Flights")
	add_child(SectionHeading.new("Sim flights of this frame"))
	sim_box = _box("SimFlights")


func _case_id() -> String:
	var i := case_picker.selected
	return CareLog.UNKNOWN_CASE if i < 0 or i >= CrashCases.IDS.size() else str(CrashCases.IDS[i])


## The speed typed: {ok, speed (-1 = not known), text}. A non-number or a negative number is not ok; a large one is kept as it is.
func _speed() -> Dictionary:
	var t := speed_input.text.strip_edges()
	if t == "":
		return {"ok": true, "speed": -1.0}
	if not t.is_valid_float() or t.to_float() < 0.0 or not is_finite(t.to_float()):
		return {"ok": false, "speed": -1.0}
	var v := t.to_float()
	if plant == "speed_clamped_ui":
		v = minf(v, CrashCases.SPEED_MAX_MS)
	return {"ok": true, "speed": v}


func set_speed(t: String) -> void:
	speed_input.text = t
	update_preview()


func select_case(id: String) -> void:
	case_picker.select(CrashCases.IDS.find(id) if id != CareLog.UNKNOWN_CASE else CrashCases.IDS.size())
	update_preview()


## The live line: what the crash model expects for the entered direction and speed.
func update_preview() -> void:
	if preview_box == null or ds == null:
		return
	_clear(preview_box)
	var sp := _speed()
	var speed := float(sp["speed"])
	var p := CareLog.prediction(ds.session, ds._catalog, _case_id(), speed)
	var text := CareLog.prediction_text(p)
	if not bool(sp["ok"]):
		text = "The speed is not a number, so no crash is worked out."
	var sev := Notice.Severity.INFO if not bool(p["known"]) or not bool(sp["ok"]) else (Notice.Severity.WARNING if bool(p["breaks"]) else Notice.Severity.SUCCESS)
	var warn := " ".join(PackedStringArray((p["warnings"] as Array).map(func(w: Variant) -> String: return str(w)))) if bool(sp["ok"]) else ""
	preview_notice = Notice.new(sev, text, "")
	preview_notice.name = "PreviewNotice"
	preview_notice.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
	preview_notice.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if plant != "preview_hidden":
		preview_box.add_child(preview_notice)
		if warn != "":
			var w := _para("▲ " + warn, LothalTheme.WARNING, LothalTheme.FONT_SIZE_SMALL)
			w.name = "Warning"
			preview_box.add_child(w)


## Saves the crash form. False, with the reason shown, when the date or the speed is not right; nothing is clamped.
func save_crash() -> bool:
	var date := date_input.text.strip_edges()
	var date_ok := RealTests.valid_date(date)
	date_row.set_validation("" if date_ok else "Write the date as year-month-day, such as 2026-12-25.")
	var sp := _speed()
	speed_row.set_validation("" if bool(sp["ok"]) else "A number of m/s, zero or more, or leave it blank.")
	if not date_ok or not bool(sp["ok"]):
		message.text = "▲ Not saved: check %s." % ("the date and the impact speed" if not date_ok and not bool(sp["ok"]) else ("the date" if not date_ok else "the impact speed"))
		message.visible = true
		return false
	message.visible = false
	var damaged: Array = []
	for d in damaged_input.text.split(","):
		if d.strip_edges() != "":
			damaged.append(d.strip_edges())
	var rec := CareLog.make_crash(ds.session, ds._catalog, date, _case_id(), hit_input.text.strip_edges(), float(sp["speed"]), damaged,
		str(CareLog.ACTIONS[maxi(action_picker.selected, 0)]), notes_input.text.strip_edges())
	undo_bar.visible = false
	_before_remove = []
	ds.session.add_care_record("crashes", rec)
	render()
	return true


func save_flight() -> bool:
	var date := f_date.text.strip_edges()
	var date_ok := RealTests.valid_date(date)
	var t := f_minutes.text.strip_edges()
	var min_ok := t == "" or (t.is_valid_float() and t.to_float() > 0.0 and is_finite(t.to_float()))
	f_date_row.set_validation("" if date_ok else "Write the date as year-month-day, such as 2026-12-25.")
	f_minutes_row.set_validation("" if min_ok else "A number of minutes above zero, or leave it blank.")
	if not date_ok or not min_ok:
		f_message.text = "▲ Not saved: check %s." % ("the date and the duration" if not date_ok and not min_ok else ("the date" if not date_ok else "the duration"))
		f_message.visible = true
		return false
	f_message.visible = false
	if plant == "flight_place_dropped":
		f_where.text = ""
	if plant == "flight_minutes_dropped":
		t = ""
	ds.session.add_care_record("flights", CareLog.make_flight(date, t.to_float() if t != "" else -1.0, f_where.text.strip_edges()))
	# A saved flight clears its duration and place, so the form says it took the entry (the date stays: flights come in runs).
	f_minutes.text = ""
	f_where.text = ""
	render()
	return true


## Ticks one check: saved in the design's care block.
func set_tick(id: String, on: bool) -> void:
	if plant == "tick_not_saved":
		return
	var c := ds.session.care()
	if on:
		(c["ticks"] as Dictionary)[id] = true
	else:
		(c["ticks"] as Dictionary).erase(id)
	ds.session.set_care(c)


func clear_ticks() -> void:
	var c := ds.session.care()
	c["ticks"] = {}
	ds.session.set_care(c)
	render()


func render(guide := {}) -> void:
	if ds == null:
		return
	scope_label.text = CareLog.scope_note()
	_render_schedule()
	_render_checklist(guide)
	_render_replace()
	update_preview()
	_render_crashes()
	_render_spares()
	_render_flights()


func _render_schedule() -> void:
	_clear(schedule_box)
	for r in CareLog.schedule():
		schedule_box.add_child(_para("• " + str(r["text"]), LothalTheme.TEXT_MAIN))
		if str(r["grey"]) != "":
			schedule_box.add_child(_para("  " + str(r["grey"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
		elif str(r["source"]) != "":
			schedule_box.add_child(_para("  " + str(r["source"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
		if str(r.get("caveat", "")) != "":
			schedule_box.add_child(_para("  " + str(r["caveat"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))


func _cached_inspection(guide := {}) -> Array:
	var rev := DesignFile.design_revision(ds.session)
	if rev != _cache_rev:
		_cache_rev = rev
		_inspection = CareLog.inspection(ds.session, ds._catalog, guide)
		_spares_key = ""
	return _inspection


func _render_checklist(guide := {}) -> void:
	_clear(checklist_box)
	ticks.clear()
	var saved: Dictionary = ds.session.care()["ticks"]
	for c in _cached_inspection(guide):
		var id := str(c["id"])
		var item := VBoxContainer.new()
		item.name = "Check_" + id
		var cb := CheckBox.new()
		cb.name = "Tick"
		cb.text = "%s (%s)" % [str(c["text"]), "; ".join(PackedStringArray(c["when"]))]
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
		cb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		cb.button_pressed = bool(saved.get(id, false))
		cb.toggled.connect(func(on: bool) -> void: set_tick(id, on))
		if plant != "tick_unstyled":
			# The theme gives a pressed button the pressed-button look and leaves hover-pressed to the engine (no card, no padding): a
			# ticked check keeps the same card as an unticked one; the tick glyph is what says it is done.
			# Read once the box is in the tree, where the theme's card is what it inherits.
			cb.tree_entered.connect(_keep_card.bind(cb))
		item.add_child(cb)
		var src := str(c["source"])
		if str(c["quote"]) != "":
			src += "  \"%s\"" % str(c["quote"])
		if str(c["caveat"]) != "":
			src += "  " + str(c["caveat"])
		item.add_child(_para(src, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
		checklist_box.add_child(item)
		ticks[id] = cb


static func _keep_card(cb: CheckBox) -> void:
	cb.add_theme_stylebox_override("pressed", cb.get_theme_stylebox("normal"))
	cb.add_theme_stylebox_override("hover_pressed", cb.get_theme_stylebox("hover"))
	cb.add_theme_color_override("font_pressed_color", cb.get_theme_color("font_color"))
	cb.add_theme_color_override("font_hover_pressed_color", cb.get_theme_color("font_hover_color"))


func _render_replace() -> void:
	_clear(replace_box)
	var r := CareLog.replace_arm()
	replace_box.add_child(_para(str(r["rule"]), LothalTheme.TEXT_MAIN))
	replace_box.add_child(_para(str(r["criteria_source"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
	replace_box.add_child(_para(str(r["no_repair"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
	replace_box.add_child(_para(str(r["no_repair_meaning"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
	var rp := _para(str(r["repair"]), LothalTheme.TEXT_MUTED)
	rp.name = "Repair"
	replace_box.add_child(rp)
	replace_box.add_child(_para(str(r["maker"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
	var f := _para(str(r["fatigue"]), LothalTheme.TEXT_MUTED if bool(r["fatigue_grey"]) else LothalTheme.TEXT_MAIN)
	f.name = "Fatigue"
	replace_box.add_child(f)
	replace_box.add_child(_para(str(r["not_in_sources"]), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))


func _newest_first(list: Array) -> Array:
	var order: Array = []
	for i in list.size():
		order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		var dx := str(list[x]["date"])
		var dy := str(list[y]["date"])
		return dx > dy if dx != dy else x > y)
	return order.map(func(i: int) -> Dictionary: return list[i])


func _render_crashes() -> void:
	_clear(crash_list)
	crash_rows.clear()
	var care := ds.session.care()
	for r in _newest_first(care["crashes"]):
		var v := CareLog.crash_view(ds.session, ds._catalog, r)
		var label := "direction not known" if str(r["case"]) == CareLog.UNKNOWN_CASE else str(CrashCases.LABELS.get(str(r["case"]), r["case"]))
		var speed := "speed not known" if float(r["speed_ms"]) < 0.0 else "%s m/s" % _num(float(r["speed_ms"]))
		var parts: Array = [str(r["date"]), label, "hit: " + str(r["what_hit"]) if str(r["what_hit"]) != "" else "what it hit not stated", speed,
			"damaged: " + ", ".join(PackedStringArray(r["damaged"])) if not (r["damaged"] as Array).is_empty() else "no damage listed",
			"action: " + str(CareLog.ACTION_LABELS.get(str(r["action"]), "not stated"))]
		var text := "  ·  ".join(PackedStringArray(parts)) + "\n" + str(v["text"])
		if bool(v["changed"]):
			text += "\n" + CareLog.CHANGED
		if str(r["notes"]) != "":
			text += "\nNotes: " + str(r["notes"])
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
		var n := Notice.new(Notice.Severity.INFO if not bool(v["known"]) else (Notice.Severity.WARNING if bool(v["breaks"]) else Notice.Severity.SUCCESS), text, "")
		n.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
		n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.add_child(n)
		var rid := str(r["id"])
		var remove := Tpl.link_button("Remove")
		remove.pressed.connect(func() -> void: remove_crash(rid))
		line.add_child(remove)
		crash_list.add_child(line)
		crash_rows.append({"id": rid, "notice": n})
	crash_empty.visible = crash_rows.is_empty()


func remove_crash(id: String) -> void:
	var before: Array = ds.session.care()["crashes"]
	var gone := before.filter(func(r: Dictionary) -> bool: return str(r["id"]) == id)
	if gone.is_empty() or not ds.session.remove_care_record("crashes", id):
		return
	_before_remove = before
	undo_label.text = "Removed the crash of %s." % gone[0]["date"]
	undo_bar.visible = true
	render()


func undo_remove() -> void:
	if _before_remove.is_empty():
		return
	var c := ds.session.care()
	c["crashes"] = _before_remove
	ds.session.set_care(c)
	_before_remove = []
	undo_bar.visible = false
	render()


func _render_spares() -> void:
	_clear(spares_box)
	spare_rows.clear()
	var care := ds.session.care()
	var rs := CareLog.rank_speed(care)
	rank_note.text = "Ranked by the crash model's margin, lowest first, %s." % str(rs["note"])
	_cached_inspection()
	var key := "%s|%s" % [_cache_rev, str(rs["speed_ms"])]
	if key != _spares_key:
		_spares = CareLog.spares(ds.session, ds._catalog, float(rs["speed_ms"]))
		_spares_key = key
	var sp := _spares
	if not bool(sp["ok"]):
		spares_box.add_child(_para(str(sp["reason"]), LothalTheme.TEXT_MUTED))
		return
	var rows: Array = sp["rows"]
	if plant == "spares_reordered":
		rows = rows.duplicate()
		rows.reverse()
	var book: Array = []
	spares_table = FactTable.new(book)
	spares_table.name = "SparesTable"
	if plant != "spares_plain":
		spares_box.add_child(spares_table)
	for r in rows:
		var label := "%d x %s%s" % [int(r["count"]), str(r["part"]), " " + str(r["size"]) if str(r["size"]) != "" else ""]
		var t := float(r["times"])
		var grey := str(r["note"]) == CareLog.NOT_MODELLED
		if plant == "spares_plain":
			spares_box.add_child(_para(label + "  " + str(r["note"]), LothalTheme.TEXT_MUTED if grey else LothalTheme.TEXT_MAIN))
		else:
			spares_table.add_fact(label, "—" if grey else (PushCases.times_number(t) if plant == "spares_times_short" else CareLog.times_text(t)), "" if grey else "x", "" if grey else str(r["tag"]), str(r["note"]))
		spare_rows.append({"part": str(r["part"]), "size": str(r["size"]), "count": int(r["count"]), "note": str(r["note"]), "times": float(r["times"])})
	for para in FactTable.footnote_paragraphs(book):
		spares_box.add_child(_para(para, LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))


func _render_flights() -> void:
	_clear(flight_list)
	flight_rows.clear()
	var care := ds.session.care()
	var t := CareLog.flight_totals(care)
	totals_label.text = "%d flight%s entered by hand, %s minutes timed (%d of them)." % [int(t["count"]), "" if int(t["count"]) == 1 else "s",
		PushCases.times_number(float(t["minutes"])), int(t["timed"])] if int(t["count"]) > 0 else "No flights entered by hand."
	for r in _newest_first(care["flights"]):
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", LothalTheme.SPACE_3)
		var dur := "duration not known" if float(r["duration_min"]) <= 0.0 else "%s min" % PushCases.times_number(float(r["duration_min"]))
		var l := _para("%s  ·  %s  ·  %s" % [r["date"], dur, str(r["where"]) if str(r["where"]) != "" else "place not stated"])
		l.custom_minimum_size = Vector2(Tpl.TABLE_MAX_W, 0)
		line.add_child(l)
		var rid := str(r["id"])
		var remove := Tpl.link_button("Remove")
		remove.pressed.connect(func() -> void:
			ds.session.remove_care_record("flights", rid)
			render())
		line.add_child(remove)
		flight_list.add_child(line)
		flight_rows.append({"id": rid, "label": l})
	_clear(sim_box)
	var build := ds.session.build(ds._catalog)
	var fid := str(build.frame.get("part_id", "")) if build != null else ""
	var sims := CareLog.sim_flights(FlightLogLibrary.load_from(), fid)
	if sims.is_empty():
		sim_box.add_child(_para("None recorded for this frame.", LothalTheme.TEXT_MUTED))
	for s in sims:
		sim_box.add_child(_para("%s  ·  %s s  ·  %d respawn%s" % [str(s["when"]), PushCases.times_number(float(s["duration_s"])), int(s["respawns"]),
			"" if int(s["respawns"]) == 1 else "s"]))
	sim_box.add_child(_para("The sim's logs record no impact speed.", LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
