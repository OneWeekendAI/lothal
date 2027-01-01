class_name CrashView
extends VBoxContainer
## "Crashes" (frame work item 9), the block on the Arms tab under "Push the arms": pick a crash and a speed, see what touches first, every
## part ranked first to break first, what to replace, and what could not be worked out. All the physics is `CrashCases` and `CrashReport`;
## this only asks for them and lays the answer out with the shared templates. "Show this crash on the map" hands the same answer to the
## strength map above, so the map and the 3D frame colour for this crash.

## Parts listed before "Show all": the first parts to break are the ones that matter, a frame has dozens of holes and slots.
const SHOWN_PARTS := 8
## A part's note is shown to this many characters.
const NOTE_MAX := 110

var picker: OptionButton
var goal_strip: GoalStrip
var speed_box: SpinBox
## The crush distance, mm (nose, side and prop hits): the derived default until the user types one.
var crush_box: SpinBox
var preset_buttons: Array[Button] = []
var map_button: Button
## The decided push line and its tag (null until a push is shown): the sheet-fit test reads them.
var force_label: Label
## Width kept for the tag beside the push line, out of the text column.
const FORCE_TAG_ROOM := 110.0
var force_tag: Control
var all_button: Button
## The push block's map, set by the Arms tab: the crash is shown on it by `show_on_map`.
var map_block: StrengthMapBlock

var _ctx_fn := Callable()
var _arms_fn := Callable()
var _geometry_fn := Callable()
var _id: String = CrashCases.NOSE
var _speed := CrashCases.START_MS
## NAN: the derived default (`CrashCases.default_crush_mm`).
var _crush_mm := NAN
var _answer := {}
var _report := {}
var _arms: Array = []
var _show_all := false
var _dirty := true
var _queued := false
var _settling := false
var _body: VBoxContainer
var _how_button: Button
var _how_open := false


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(SectionHeading.new("Crashes", "Pick a crash and a speed to see which part breaks first, and what to replace."))
	# Item 16: the crash-speed goal, filled by the sheet the view sits in (hidden with no goal, or outside a design).
	goal_strip = GoalStrip.new("crash")
	add_child(goal_strip)
	picker = OptionButton.new()
	for id in CrashCases.IDS:
		picker.add_item(str(CrashCases.LABELS[id]))
	picker.item_selected.connect(func(i: int) -> void: select_crash(CrashCases.IDS[i]))
	# KEYBOARD: with the picker focused and closed, Up and Down step the crash (an OptionButton alone only opens its list on Enter, and a
	# key that did nothing read as a broken picker). The open list's own keys (arrows, then Enter) also choose, through item_selected.
	picker.focus_mode = Control.FOCUS_ALL
	picker.gui_input.connect(picker_key)
	# A click on an item of the open list, wired here as well as through item_selected, so the click path is this block's own and tested.
	picker.get_popup().index_pressed.connect(func(i: int) -> void: if i >= 0 and i < CrashCases.IDS.size(): select_crash(CrashCases.IDS[i]))
	add_child(FormRow.new("What hits", picker))
	speed_box = SpinBox.new()
	speed_box.min_value = CrashCases.SPEED_MIN_MS
	speed_box.max_value = CrashCases.SPEED_MAX_MS
	speed_box.allow_greater = true
	speed_box.step = 0.5
	speed_box.suffix = "m/s"
	speed_box.value = _speed
	speed_box.value_changed.connect(func(v: float) -> void: if not _settling: set_speed(v))
	add_child(FormRow.new("Speed", speed_box))
	crush_box = SpinBox.new()
	crush_box.min_value = 0.0
	crush_box.max_value = 200.0
	crush_box.allow_greater = true
	crush_box.step = 0.1
	crush_box.suffix = "mm"
	# The d typed last time (the open project's, `CrashCases.saved_crush_mm`), else the derived default.
	_crush_mm = CrashCases.saved_crush_mm
	crush_box.value = snappedf(CrashCases.default_crush_mm(), 0.1) if is_nan(_crush_mm) else _crush_mm
	crush_box.value_changed.connect(func(v: float) -> void: if not _settling: set_crush(v))
	var crush_row := HBoxContainer.new()
	crush_row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	crush_row.add_child(crush_box)
	crush_row.add_child(SourceTag.new(SourceTag.ESTIMATE))
	add_child(FormRow.new("Crush distance", crush_row))
	var crush_note := Tpl.text(CrashCases.CRUSH_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	crush_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	crush_note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	crush_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(crush_note)
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	for v in CrashCases.PRESETS_MS:
		var b := Button.new()
		b.text = "%s m/s preset" % str(snappedf(float(v), 0.1)).trim_suffix(".0")
		b.pressed.connect(func() -> void: set_speed(float(v)))
		presets.add_child(b)
		preset_buttons.append(b)
	add_child(presets)
	var note := Tpl.text(CrashCases.PRESET_NOTE, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(note)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_body)
	visibility_changed.connect(func() -> void: if is_visible_in_tree(): _queue())


## Hands the block the same three callables the push block gets (build and drawing, the arm models); drawn when it can be seen.
func show_for(ctx_fn: Callable, arms_fn: Callable, geometry_fn: Callable = Callable()) -> void:
	_ctx_fn = ctx_fn
	_arms_fn = arms_fn
	_geometry_fn = geometry_fn
	_dirty = true
	_queue()


func _queue() -> void:
	if _dirty and not _queued and is_inside_tree() and is_visible_in_tree():
		_queued = true
		flush.call_deferred()


## Draws now if what is shown is out of date.
func flush() -> void:
	_queued = false
	if not _dirty:
		return
	_dirty = false
	var geo: Dictionary = _geometry_fn.call() if _geometry_fn.is_valid() else {}
	var doc: AirframeDocument = geo.get("document", null)
	var build: Build = geo.get("build", null)
	var ctx: Dictionary = CrashCases.context(build)
	_arms = _arms_fn.call() if _arms_fn.is_valid() else []
	var mats: FrameMaterials = geo.get("materials", null)
	if mats == null:
		mats = FrameMaterials.load_default()
	_answer = CrashCases.evaluate(_id, ctx, _arms, doc, _speed, "front", _crush_mm)
	_report = CrashReport.of(doc, mats, ctx, _answer)
	_draw()


func select_crash(id: String) -> void:
	var at := CrashCases.IDS.find(id)
	if at < 0:
		return
	_id = id
	picker.select(at)
	_dirty = true
	flush()


func set_speed(v: float) -> void:
	_speed = maxf(v, 0.0)
	_settling = true
	speed_box.value = _speed
	_settling = false
	_dirty = true
	flush()


## The crush distance (mm). Never clamped: 0 or less is passed on and the crash says it cannot be worked out.
func set_crush(mm: float) -> void:
	_crush_mm = mm
	CrashCases.remember_crush(mm)
	_settling = true
	crush_box.value = mm
	_settling = false
	_dirty = true
	flush()


## Back to the derived default.
func reset_crush() -> void:
	set_crush(snappedf(CrashCases.default_crush_mm(), 0.1))
	_crush_mm = NAN
	CrashCases.remember_crush(NAN)
	_dirty = true
	flush()


func crush_mm() -> float:
	return CrashCases.default_crush_mm() if is_nan(_crush_mm) else _crush_mm


## Up / Down on the focused, closed picker: the previous or next crash. Returns whether the key was used.
func picker_key(ev: InputEvent) -> bool:
	if not (ev is InputEventKey) or not ev.is_pressed() or picker.get_popup().visible:
		return false
	var step := 0
	if ev.is_action("ui_down", true) or (ev as InputEventKey).keycode == KEY_DOWN:
		step = 1
	elif ev.is_action("ui_up", true) or (ev as InputEventKey).keycode == KEY_UP:
		step = -1
	if step == 0:
		return false
	var at := clampi(CrashCases.IDS.find(_id) + step, 0, CrashCases.IDS.size() - 1)
	select_crash(CrashCases.IDS[at])
	picker.accept_event()
	return true


func answer() -> Dictionary:
	flush()
	return _answer


func report() -> Dictionary:
	flush()
	return _report


func crash_id() -> String:
	return _id


## The crash shown on the strength map and the 3D frame above (the button's action).
func show_on_map() -> void:
	flush()
	if map_block == null or _answer.is_empty():
		return
	var geo: Dictionary = _geometry_fn.call() if _geometry_fn.is_valid() else {}
	map_block.set_answer(_answer, geo.get("document", null), geo.get("specs", {}), _arms)


func _text(s: String, ink: Color = LothalTheme.TEXT_MAIN, px: int = LothalTheme.FONT_SIZE_BODY, width: float = Tpl.TEXT_MAX_W) -> Label:
	var l := Tpl.text(s, px, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


func _clear() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()


func _draw() -> void:
	_clear()
	var rec: Dictionary = _report.get("case", {})
	if not bool(_report.get("known", false)):
		_body.add_child(_text(str(_report.get("reason", "This crash could not be worked out."))))
		return
	for w in rec.get("warnings", []):
		_body.add_child(_text(str(w), LothalTheme.WARNING))
	_body.add_child(_text(str(rec.get("touch_text", "")), LothalTheme.TEXT_MAIN))
	_body.add_child(_force_line(rec))
	_body.add_child(_text("%s: %s" % [str(CrashCases.LABELS.get(_id, _id)), CrashCases.model_label(_id)], LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL))
	_body.add_child(_text(CrashCases.SCALING_NOTE, LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL))
	_body.add_child(SectionHeading.new("Parts, first to break first", "", false))
	var rows: Array = _report["rows"]
	var shown := 0
	var more := 0
	for r in rows:
		var calc := str(r["state"]) == "ok"
		if calc and not _show_all and shown >= SHOWN_PARTS:
			more += 1
			continue
		if calc:
			shown += 1
		_body.add_child(_row(r))
	if more > 0 or _show_all:
		all_button = Tpl.link_button("Show fewer parts ▴" if _show_all else "Show %d more parts ▾" % more)
		all_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all_button.pressed.connect(func() -> void:
			_show_all = not _show_all
			_draw())
		_body.add_child(all_button)
	else:
		all_button = null
	_body.add_child(_text(str(_report.get("after_text", "")), LothalTheme.TEXT_MUTED))
	_body.add_child(SectionHeading.new("What to replace", "", false))
	var replace: Array = _report.get("replace", [])
	if replace.is_empty():
		_body.add_child(_text("Nothing: no part breaks in this crash.", LothalTheme.TEXT_MUTED))
	for rp in replace:
		_body.add_child(_replace_row(rp))
	var check: Array = _report.get("check", [])
	if not check.is_empty():
		_body.add_child(SectionHeading.new("Check these yourself, not calculated", "", false))
		for c in check:
			_body.add_child(_text("%s: %s" % [str(c["part"]), str(c["why"]).trim_prefix("not calculated: ")], LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL))
	map_button = Button.new()
	map_button.text = "Show this crash on the map"
	map_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	map_button.pressed.connect(show_on_map)
	_body.add_child(map_button)
	_how_button = Tpl.link_button("How this is worked out ▴" if _how_open else "How this is worked out ▸")
	_how_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_how_button.pressed.connect(func() -> void:
		_how_open = not _how_open
		_draw())
	_body.add_child(_how_button)
	if _how_open:
		_body.add_child(_how_section(rec))


## The decided push and, beside it, the rigid-contact upper bound that caps it.
func _force_line(rec: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var total := float(rec.get("total_n", NAN))
	var upper := float(rec.get("upper_bound_n", NAN))
	var crush := float(rec.get("crush_mm", NAN))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	if is_finite(total) and is_finite(crush):
		# The capped line is long (the X8 at 1280 ran it off the panel, cutting the tag): it wraps beside its tag.
		# A fixed wrap width (an expanding wrapped label in this box relayouts forever), leaving the tag its room in the text column.
		force_label = _text(force_text(rec), LothalTheme.TEXT_MAIN, LothalTheme.FONT_SIZE_BODY, Tpl.TEXT_MAX_W - FORCE_TAG_ROOM)
		head.add_child(force_label)
		force_tag = SourceTag.new(SourceTag.ESTIMATE)
		force_tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(force_tag)
	elif is_finite(total):
		head.add_child(Tpl.text("Push: %s N (the Arms tab's drop model)" % str(roundi(total)), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	else:
		head.add_child(Tpl.text("Push on the body: not calculated", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_FAINT))
	box.add_child(head)
	if is_finite(upper) and upper > 0.0:
		box.add_child(_text(upper_text(rec), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL))
	return box


static func force_text(rec: Dictionary) -> String:
	if bool(rec.get("capped", false)) and str(rec.get("touch", "")) != CrashCases.TOUCH_BODY:
		return "Push: %s N, deciding, %s (%s mm crush kept as entered)" % [str(roundi(float(rec["total_n"]))), CrashCases.CAPPED, PushCases._mm1(float(rec["crush_mm"]))]
	return "Push: %s N, deciding (m v^2 / d over a %s mm crush)" % [str(roundi(float(rec["total_n"]))), PushCases._mm1(float(rec["crush_mm"]))]


static func upper_text(rec: Dictionary) -> String:
	return "Upper bound %s: %s N. The push can never pass it." % [CrashCases.UPPER_LABEL, str(roundi(float(rec["upper_bound_n"])))]


func _row(r: Dictionary) -> Control:
	var state := str(r["state"])
	var calc := state == "ok"
	var failing := calc and str(r["verdict"]) == CrashReport.FAIL
	var ink := LothalTheme.DANGER if failing else (LothalTheme.TEXT_MAIN if calc else LothalTheme.TEXT_FAINT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	var figure := str(r["verdict"])
	if calc:
		figure += ", %s times" % CareLog.times_text(float(r["times"]))
	var f := Tpl.text(figure, LothalTheme.FONT_SIZE_BODY, ink)
	f.custom_minimum_size = Vector2(150, 0)
	f.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(f)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	var title := str(r["part"])
	if int(r.get("count", 0)) > 1:
		title += " (%d)" % int(r["count"])
	col.add_child(_text(title, ink, LothalTheme.FONT_SIZE_BODY, 330.0))
	var note := str(r.get("note", "")).trim_prefix("not calculated: ")
	if note != "":
		# A long note (a material's source) is cut to its start here; the whole is in the tooltip.
		var short := note if note.length() <= NOTE_MAX else note.substr(0, NOTE_MAX).rsplit(" ", true, 1)[0] + " ..."
		var nl := _text(short, LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL, 330.0)
		nl.tooltip_text = note
		col.add_child(nl)
	if calc and bool(r.get("breaks", false)) == false and not is_nan(float(r.get("after_times", NAN))) and str(r["verdict"]) == CrashReport.PASS and float(r["after_times"]) != float(r["times"]):
		col.add_child(_text("%s times over once the first part has broken" % CareLog.times_text(float(r["after_times"])), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL, 330.0))
	row.add_child(col)
	if calc:
		var tag := SourceTag.new(str(r.get("tag", SourceTag.ESTIMATE)))
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(tag)
	return row


func _replace_row(rp: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	var mass := float(rp.get("spares_mass_g", NAN))
	var count := int(rp["count"])
	var line := "%s x %d" % [str(rp["part"]), count]
	head.add_child(Tpl.text(line, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	if is_nan(mass):
		head.add_child(Tpl.text("mass not known", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_FAINT))
	else:
		head.add_child(Tpl.text("spares %s g" % str(snappedf(mass * maxf(float(count), 1.0), 0.1)), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
		head.add_child(SourceTag.new(str(rp.get("spares_tag", SourceTag.NOT_SOURCED))))
	box.add_child(head)
	box.add_child(_text(str(rp.get("what", "")), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL))
	return box


func _how_section(rec: Dictionary) -> DocSection:
	var d := DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	d.add_paragraph(str(rec.get("formula", "")))
	for i in rec.get("inputs", []):
		d.add_paragraph("%s: %s %s (%s)" % [str(i["label"]), CareLog.times_text(float(i["value"])) if float(i["value"]) >= 1.0 else str(snappedf(float(i["value"]), 0.001)), str(i["unit"]), str(i["source"])], LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	for a in rec.get("assumptions", []):
		d.add_paragraph(str(a), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	d.add_paragraph(str(rec.get("worst_case", "")), LothalTheme.TEXT_MUTED, LothalTheme.FONT_SIZE_SMALL)
	d.add_paragraph("Source: %s" % str(rec.get("source", "")), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	return d


## Every word on the block, one line per label and button, for tests.
func rendered_text() -> String:
	flush()
	var lines: Array[String] = []
	_collect(self, lines)
	return "\n".join(lines)


func _collect(n: Node, out: Array[String]) -> void:
	if n is Label and String((n as Label).text) != "":
		out.append((n as Label).text)
	elif n is Button and String((n as Button).text) != "":
		out.append((n as Button).text)
	elif n is OptionButton:
		out.append((n as OptionButton).get_item_text((n as OptionButton).selected))
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		_collect(c, out)
