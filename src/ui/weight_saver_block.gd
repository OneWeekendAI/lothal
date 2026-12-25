class_name WeightSaverBlock
extends VBoxContainer
## Frame work item 15 on screen: the "Weight saver" block under the controls column of the frame editor. A threshold, a "Find
## cutouts" button (the search takes about a second, so it runs only on that click, never on an edit), then one row per suggestion
## (`WeightSaver.suggest`): grams saved, the cut arm's and the frame's margins before and after, Kt, the arm's first mode and the
## verdict. A Fail row is listed like any other. "Preview" only draws the cut on the plan (`preview_changed`); "Apply" asks the
## room to write it (`apply_requested`). Nothing here writes to the document.

signal preview_changed(cuts: Array)
signal apply_requested(sg: Dictionary)

const LABEL_W := 118
const VALUE_W := 84
const UNIT_W := 36
const TAG_W := 64
const NOTES_W := 300.0
const ARROW := " → "
## The threshold's label on the control line; the full label and its note sit under the results.
const SHORT_LABEL := "Low-load threshold (app's choice)"

## A test seam: names one deliberately wrong step (tests/test_weight_saver_ui.gd). Always "" in the app.
static var plant := ""

## `func() -> AirframeDocument` and `func() -> Build`, set by the room.
var document_source := Callable()
## What the canvas is, when it is not the frame that flies: "tube" (the fitted frame has tube arms and the canvas is a drawn copy),
## "copy" (the fitted frame has no drawing; the canvas is a copy made from its catalogue figures), "" otherwise. On either copy no
## plate cut is offered (item15-retest3: a 399 g slot was offered on a 6-plate document the tube aircraft never uses).
var copy_source := Callable()
const TUBE_REASON := "this build flies tube arms, and the drawing here is a copy that does not fly, so no cut is offered on it"
const COPY_REASON := "the frame that flies has no drawing here, and the drawing is a copy made from its catalogue figures, so no cut is offered on it"
const GREY_COPY := "Drawn copy: not the frame that flies, so the weight saver does not cut it."
var build_source := Callable()
## `func() -> float`: the Tests tab's target margin, which decides Look against Pass. Unset: the app's default target.
var target_source := Callable()
## `func() -> Dictionary`: the mass goal's row (`FrameGoals.compare` for AUW: target and current all-up weight), {} with no mass goal.
## Set by the design's Shape tab; each suggestion then says how far the build would be from the goal with it applied.
var mass_goal_source := Callable()
var goal_strip: GoalStrip
var printed_block: PrintedFrameBlock
var materials := FrameMaterials.load_default()
## The last answer of `WeightSaver.suggest` ({} before the first search) and the suggestions shown from it.
var result: Dictionary = {}
var shown: Array = []
var stale := false
var threshold := WeightSaver.DEFAULT_THRESHOLD
## One entry per row drawn: {sg, card, table, preview_button, apply_button, verdict_label}. A test seam.
var rows: Array = []
## Which suggestion (its id) is drawn on the plan, 0 for none.
var previewing := 0

var _key := ""
var _spin: SpinBox
var _find: Button
var _status: Label
var _list: VBoxContainer
var _notes: VBoxContainer


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	# One line of controls first, so the list starts high enough to read at 1024x600 in the column's own scroll; the threshold's
	# long label and note follow the results (still on screen, never only in a tooltip).
	add_child(Tpl.text("Weight saver", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	# Item 19: what is not calculated for a printed, moulded or unknown-material frame.
	printed_block = PrintedFrameBlock.new()
	printed_block.tab_id = "weight_saver"
	add_child(printed_block)
	# Item 16: the mass goal, filled by the sheet the room sits in.
	goal_strip = GoalStrip.new("weight_saver")
	add_child(goal_strip)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var short := Tpl.text(SHORT_LABEL, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	short.tooltip_text = WeightSaver.THRESHOLD_LABEL
	short.mouse_filter = Control.MOUSE_FILTER_PASS
	short.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	short.custom_minimum_size = Vector2(130, 0)
	short.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(short)
	_spin = SpinBox.new()
	_spin.min_value = WeightSaver.THRESHOLD_MIN
	_spin.max_value = WeightSaver.THRESHOLD_MAX
	_spin.step = 0.01
	_spin.custom_arrow_step = 0.05
	_spin.get_line_edit().focus_exited.connect(_spin.apply)
	_spin.value = WeightSaver.DEFAULT_THRESHOLD
	_spin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_spin.value_changed.connect(func(v: float) -> void:
		threshold = v
		if not result.is_empty():
			_set_stale(true))
	line.add_child(_spin)
	_find = Button.new()
	_find.text = "Find cutouts"
	_find.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_find.pressed.connect(find_now)
	line.add_child(_find)
	if plant == "cramped":
		line.custom_minimum_size.y = 220
	add_child(line)
	_status = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(NOTES_W, 0)
	add_child(_status)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(_list)
	_notes = VBoxContainer.new()
	_notes.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(_notes)
	for t in [WeightSaver.THRESHOLD_LABEL + ".", WeightSaver.THRESHOLD_NOTE]:
		var l := Tpl.text(t, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(NOTES_W, 0)
		add_child(l)


func set_threshold(v: float) -> void:
	_spin.value = v
	threshold = _spin.value


## The search, on the click only: every push case evaluated again for the suggestions and each one costed on a copy (about a second).
func find_now() -> void:
	var doc: AirframeDocument = document_source.call() if document_source.is_valid() else null
	var build: Build = build_source.call() if build_source.is_valid() else null
	set_preview(0)
	var copy_kind := str(copy_source.call()) if copy_source.is_valid() and plant != "tube_offer" else ""
	if copy_kind == "tube":
		result = {"known": false, "reason": TUBE_REASON, "suggestions": [], "grey": [WeightSaver.GREY_TUBE]}
	elif copy_kind == "copy":
		result = {"known": false, "reason": COPY_REASON, "suggestions": [], "grey": [GREY_COPY]}
	elif doc == null:
		result = {"known": false, "reason": "no frame is open", "suggestions": [], "grey": []}
	else:
		result = WeightSaver.suggest(doc, materials, build, threshold, target_margin())
	_key = _fingerprint(doc)
	_judged_target = target_margin()
	_rebuild()
	_set_stale(false)


## The target the suggestions are judged against: the Tests tab's own, else the app's default.
func target_margin() -> float:
	if plant == "target_ignored" or not target_source.is_valid():
		return FrameTestReport.DEFAULT_TARGET
	return FrameTestReport.normalise_target(target_source.call())


func _fingerprint(doc: AirframeDocument) -> String:
	return "" if doc == null else str(JSON.stringify(doc.to_dictionary()).hash()) + "|" + str(threshold)


## The Tests tab's target the shown verdicts were judged against.
var _judged_target := NAN


func _notification(what: int) -> void:
	# The target is set on the Tests tab, another tab: coming back to this one re-judges against it.
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		note_document_changed()


## The room calls this after every edit: the list is marked stale (and its Apply buttons off) once the drawing is not the one searched.
func note_document_changed() -> void:
	printed_block.render(document_source.call() if document_source.is_valid() else null)
	if result.is_empty():
		return
	var doc: AirframeDocument = document_source.call() if document_source.is_valid() else null
	var changed := _fingerprint(doc) != _key
	if changed:
		set_preview(0)
	elif bool(result.get("known", false)) and not is_equal_approx(target_margin(), _judged_target) and plant != "target_change_ignored":
		# Only the target moved: the margins do not depend on it, so every row is judged again against it (no new search).
		_judged_target = target_margin()
		WeightSaver.rejudge(result, _judged_target)
		set_preview(0)
		_rebuild()
	_set_stale(changed)


func _set_stale(on: bool) -> void:
	stale = on
	for r in rows:
		(r["apply_button"] as Button).disabled = on
		(r["preview_button"] as Button).disabled = on
		(r["card"] as Control).modulate = Color(1, 1, 1, 0.5 if on else 1.0)
	if result.is_empty():
		_status.text = ""
	elif on:
		_status.text = "The frame or the threshold changed since the search: press Find cutouts again."
	elif not bool(result.get("known", false)):
		_status.text = "Not calculated: %s." % str(result.get("reason", ""))
	elif shown.is_empty() and not (result.get("no_room", []) as Array).is_empty():
		_status.text = "No cutout found. %s." % "; ".join(PackedStringArray(result["no_room"]))
	elif shown.is_empty() and str(result.get("why_none", "")) != "":
		_status.text = "No cutout found: %s." % str(result["why_none"])
	elif shown.is_empty():
		_status.text = "No cutout found: no run of arm is under the threshold with room for a slot that keeps the rules."
	else:
		_status.text = "%d suggestion%s. Nothing is cut until you press Apply." % [shown.size(), "" if shown.size() == 1 else "s"]


func _rebuild() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for c in _notes.get_children():
		_notes.remove_child(c)
		c.queue_free()
	rows = []
	shown = []
	if bool(result.get("known", false)):
		for sg in result["suggestions"]:
			# A Fail row is shown, never hidden (the plant proves a test notices if it were).
			if plant == "fail_hidden" and str(sg["verdict"]) == WeightSaver.FAIL:
				continue
			shown.append(sg)
			_list.add_child(_row(sg))
	for g in result.get("grey", []):
		var t := FactTable.new([], LABEL_W, VALUE_W, UNIT_W, TAG_W)
		t.add_fact("Not offered", "not calculable", "", SourceTag.ABSENT, str(g))
		_notes.add_child(t)
	if not bool(result.get("known", false)) and str(result.get("reason", "")) != "":
		var why := Tpl.text(str(result["reason"]), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(NOTES_W, 0)
		_notes.add_child(why)


## "before → after" in the app's margin spelling; a third digit when two figures that differ would print alike.
static func margin_pair(a: float, b: float) -> String:
	var x := PushCases.times_number(a)
	var y := PushCases.times_number(b)
	if x == y and not is_equal_approx(a, b):
		x = "%.3f" % a
		y = "%.3f" % b
	return x + ARROW + y


func _arm_title(sg: Dictionary) -> String:
	var total := 0
	for a in (result.get("before", {}) as Dictionary).get("arms", []):
		total += (a["plates"] as Array).size()
	if int(sg["count"]) == total:
		return "Slot on all %d arms" % total
	# The count says how many arms get the slot, out of how many: a bare "(2)" read as nothing.
	return "Slot on %d of %d arms: the %s arms" % [int(sg["count"]), total, str(sg["arm"])]


func _row(sg: Dictionary) -> Control:
	var card := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	card.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var title := Tpl.text(_arm_title(sg), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(190, 0)
	head.add_child(title)
	var verdict := str(sg["verdict"])
	var vl := Tpl.text(str(WeightSaver.WORDS[verdict]), LothalTheme.FONT_SIZE_BODY, FrameTestsTab._ink(verdict))
	head.add_child(vl)
	box.add_child(head)
	# The verdict's reason sits in the row, right under the verdict, in the verdict's own ink: a red Fail beside a rising margin
	# must say why at once (the frame or the arm was already under 1x), not in a footnote further down.
	var why := Tpl.text("" if plant == "why_hidden" else str(sg.get("verdict_why", "")), LothalTheme.FONT_SIZE_SMALL, FrameTestsTab._ink(verdict))
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size = Vector2(NOTES_W, 0)
	box.add_child(why)

	var notes: Array = []
	var table := FactTable.new(notes, LABEL_W, VALUE_W, UNIT_W, TAG_W)
	table.value_fits_chars = 14
	var grams := float(sg["grams"])
	if plant == "grams_one_arm":
		grams /= float(maxi(1, int(sg["count"])))
	table.add_fact("Weight saved", "%.2f" % grams, "g", SourceTag.DERIVED,
		"Slot area x plate thickness x density (%.0f kg/m³, %s), over %d arm%s." % [float(sg["density"]), str(sg["density_source"]), int(sg["count"]), "" if int(sg["count"]) == 1 else "s"])
	var ab := float(sg["arm_before"])
	var goal_text := goal_words(grams)
	if goal_text != "":
		table.add_fact("Against your mass goal", goal_text, "", SourceTag.DERIVED,
			"All-up weight now less the grams this cut saves, against your mass goal.")
	table.add_fact("Cut arm, worst margin", margin_pair(ab, float(sg["arm_after"])), "x", SourceTag.DERIVED,
		"Lowest margin of this arm over every push case, your own push included, each arm in turn the one that hits; worked out again with the slot drawn.")
	table.add_fact("Frame, worst margin", margin_pair(float(sg["frame_before"]), float(sg["frame_after"])), "x", SourceTag.DERIVED,
		"The weakest place of the whole frame, over the same cases, with the slot drawn.")
	table.add_fact("First to break after", str(sg["first_after"]), "", SourceTag.DERIVED, "", true)
	table.add_fact("Kt at the slot sides", "%.2f" % float(sg["kt"]), "", SourceTag.ESTIMATE, str(sg.get("kt_text", "")))
	table.add_fact("Arm first mode", "%.0f%s%.0f" % [float(sg["f1_before"]), ARROW, float(sg["f1_after"])], "Hz", SourceTag.DERIVED,
		"The arm's first bending mode before and after the cut (the arm's beam model).")
	box.add_child(table)
	var foot := PackedStringArray()
	for i in notes.size():
		foot.append("%s %s" % [Tpl.superscript(i + 1), str(notes[i])])
	var fl := Tpl.text("\n".join(foot), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT)
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fl.custom_minimum_size = Vector2(NOTES_W, 0)
	box.add_child(fl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var pv := Button.new()
	pv.text = "Preview"
	pv.toggle_mode = true
	var ap := Button.new()
	ap.text = "Apply"
	btns.add_child(pv)
	btns.add_child(ap)
	box.add_child(btns)
	var id := int(sg["id"])
	pv.toggled.connect(func(on: bool) -> void:
		set_preview(id if on else 0))
	ap.pressed.connect(func() -> void:
		apply_requested.emit(sg))
	card.mouse_entered.connect(func() -> void:
		_draw_preview(sg))
	card.mouse_exited.connect(func() -> void:
		_draw_preview(_by_id(previewing)))
	rows.append({"sg": sg, "card": card, "table": table, "preview_button": pv, "apply_button": ap, "verdict_label": vl, "why_label": why, "footer": fl})
	return card


## "12.3 g over the goal" / "4.0 g under the goal" with `grams` taken off the all-up weight; "" with no mass goal set.
func goal_words(grams: float) -> String:
	var g: Dictionary = mass_goal_source.call() if mass_goal_source.is_valid() else {}
	if g.is_empty() or not bool(g.get("known", false)):
		return ""
	var after := float(g["current"]) - grams
	if plant == "goal_ignores_saving":
		after = float(g["current"])
	var d := after - float(g["target"])
	if plant == "goal_sign_flipped":
		d = -d
	if absf(d) < 0.005:
		return "on the goal (%s g)" % str(snappedf(after, 0.01))
	return "%s g %s the goal" % [str(snappedf(absf(d), 0.01)), "over" if d > 0.0 else "under"]


func _by_id(id: int) -> Dictionary:
	for sg in shown:
		if int(sg["id"]) == id:
			return sg
	return {}


## Toggles the cut on the plan (drawing only); 0 clears. Never touches the document, except the planted error.
func set_preview(id: int) -> void:
	previewing = id
	var sg := _by_id(id)
	for r in rows:
		var pv := r["preview_button"] as Button
		var want := int((r["sg"] as Dictionary)["id"]) == id
		if pv.button_pressed != want:
			pv.set_pressed_no_signal(want)
	_draw_preview(sg)
	if plant == "preview_writes" and not sg.is_empty() and document_source.is_valid():
		var doc: AirframeDocument = document_source.call()
		for k in (sg["plates"] as Array).size():
			FrameTools.pocket(doc, int(sg["plates"][k]), sg["cuts"][k])


func _draw_preview(sg: Dictionary) -> void:
	var cuts: Array = []
	if not sg.is_empty():
		for k in (sg["plates"] as Array).size():
			cuts.append({"plate": int(sg["plates"][k]), "points": sg["cuts"][k]})
	preview_changed.emit(cuts)
