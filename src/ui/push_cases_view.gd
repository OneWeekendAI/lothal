class_name PushCasesView
extends VBoxContainer
## "Push the arms" (frame work item 3), the block on the Arms tab: choose how the frame is pushed, give the case's numbers, and read what
## happens to each distinct arm. All the physics is `PushCases`; this only asks for it and lays it out with the shared templates.
##
## One focal number (how many times over the weakest arm holds the push), then per distinct arm the force, the bending moment, the
## highest stress and where, how far the motor end moves, and what breaks first. The formulas, inputs and assumptions are under a
## "How this is worked out" fold. The case and every input are remembered in `PushCases.chosen`, so they survive leaving the tab.

signal changed
## The builder changed the push (case, side, direction, a number, a point on the map). Not emitted for a redraw.
signal push_changed

## Said in "How this is worked out" for every case that rests on the motors' thrust.
const THRUST_NOTE := "The thrust here is what this battery can really deliver at full throttle, with the pack sagging under load. That is why it can be lower than the bench thrust-to-weight shown elsewhere, which is the motor and prop on a stand with a full supply."

var picker: OptionButton
var spins := {}            # input key -> SpinBox
var direction_picker: OptionButton
var all_arms_check: CheckBox
## The side choice of the one-sided throttle and the two-arm landing (null on the other cases).
var side_picker: OptionButton
var fold_button: Button
## A typed number counts when typing pauses this long, when the field loses focus, and on Enter. (Godot only counts it on the last two.)
const TYPING_PAUSE_S := 0.5

var _inputs_box: VBoxContainer
var _strip: FigureStrip
var _says: Label
var _worst: Label
var _twist: Label
var _body: Label
var _typing: Timer
var _pending := {}         # input key -> true while its field holds typing not yet counted
var _settling := false
var _limit_notes := {}     # input key -> what was said when a typed number was beyond the box's range
var _results: VBoxContainer
var _notices: VBoxContainer
var _how: DocSection
var _ctx := {}
var _ctx_fn := Callable()
var _arms_fn := Callable()
var _geometry_fn := Callable()
var _arms: Array = []
## "Where it would break": the strength map, drawn from the same answer (one state, not two). Computed once per change.
var map_block: StrengthMapBlock
## "Bolts and holes" (frame work item 6): one row per bolted joint for this same push; its rows are the map's and the 3D frame's rings.
var joints_block: JointsBlock
## Called by "Add arm bolts" (the owner draws them through the design's edit path): `{ok, reason, mass_before_g, mass_after_g}`. Unset: no button.
var add_arm_bolts_handler := Callable()
## "Round sharp corners" (item 7): takes the body plate indices to round (all when empty) and answers `{ok, rounded, reason}`; the owner makes ONE undo step.
var round_corners_handler := Callable()
var body_block: BodyBlock
var _joint_first: Label
var _added_text := ""
var _map_sig := 0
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
	_joint_first = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	_joint_first.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_joint_first.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_joint_first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_joint_first.visible = false
	add_child(_joint_first)
	_worst = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	_worst.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_worst.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_worst.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_worst.visible = false
	add_child(_worst)
	_twist = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	_twist.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_twist.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_twist.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_twist.visible = false
	add_child(_twist)
	_body = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	_body.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_body.visible = false
	add_child(_body)
	map_block = StrengthMapBlock.new()
	map_block.case_view = self
	map_block.push_point_picked.connect(func(mm: float) -> void: _pick_point(mm))
	map_block.changed.connect(func() -> void: if joints_block != null: joints_block.recolour(map_block.canvas.scale_mode, map_block.canvas.places_ref))
	add_child(map_block)
	body_block = BodyBlock.new()
	body_block.round_requested.connect(_on_round_corners)
	add_child(body_block)
	joints_block = JointsBlock.new()
	joints_block.add_requested.connect(_on_add_arm_bolts)
	joints_block.joint_opened.connect(func(id: String) -> void: map_block.canvas.set_joint_picked(id))
	map_block.canvas.joint_clicked.connect(func(id: String) -> void: if joints_block.opened() != id: joints_block.open_row(id))
	add_child(joints_block)
	_notices = VBoxContainer.new()
	add_child(_notices)
	_typing = Timer.new()
	_typing.one_shot = true
	_typing.wait_time = TYPING_PAUSE_S
	_typing.timeout.connect(settle_typing)
	add_child(_typing)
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
func show_for(ctx_fn: Callable, arms_fn: Callable, geometry_fn: Callable = Callable()) -> void:
	_ctx_fn = ctx_fn
	_arms_fn = arms_fn
	_geometry_fn = geometry_fn
	_map_sig = 0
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
	_show_defaults()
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
	if (key == "one_side" or key == "pair_side") and side_picker != null:
		side_picker.select(PushCases.SIDES.find(str(value)))
	elif key == "own_dir" and direction_picker != null:
		direction_picker.select(PushCases.DIRECTIONS.find(str(value)))
	elif key == "own_all" and all_arms_check != null:
		all_arms_check.button_pressed = bool(value)
	elif spins.has(key):
		(spins[key] as SpinBox).set_value_no_signal(float(value))
	PushCases.remember(key, value)
	flush()
	_draw()
	_said_push_changed()


func answer() -> Dictionary:
	flush()
	return _answer


func is_folded_open() -> bool:
	return _how.visible


## Everything the block shows, one line each, for tests and for the text seam of the Arms tab.
func rendered_text() -> String:
	flush()
	var lines: Array[String] = [str(PushCases.LABELS[case_id()]), _says.text]
	if _worst.visible:
		lines.append(_worst.text)
	if _twist.visible:
		lines.append(_twist.text)
	if _body.visible:
		lines.append(_body.text)
	for c in _strip.cells():
		lines.append("%s %s %s" % [c["label"], c["value"], c["unit"]])
	_collect(_results, lines)
	_collect(_notices, lines)
	return "\n".join(lines)


## The tag the arm tables show for the row with this label (the first such row), "" when none; a row inside a group wears the group's.
func row_tag(label: String) -> String:
	flush()
	for t in _fact_tables(_results):
		for f in (t as FactTable).facts():
			if str(f.get("label", "")) == label:
				return str(f.get("tag", ""))
	return ""


## How many tag chips the arm tables draw (a group's one chip counts once).
func chips_drawn() -> int:
	flush()
	return _count_chips(_results)


## The text under "How this is worked out", folded or not.
func how_text() -> String:
	flush()
	var lines: Array[String] = []
	_collect(_how, lines)
	return "\n".join(lines)


func _fact_tables(node: Node) -> Array:
	var out: Array = []
	for c in node.get_children():
		if c is FactTable:
			out.append(c)
		else:
			out.append_array(_fact_tables(c))
	return out


static func _count_chips(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		n += 1 if c is SourceTag else _count_chips(c)
	return n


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
	_said_push_changed()


func _toggle_fold() -> void:
	_how.visible = not _how.visible
	fold_button.text = "How this is worked out ▾" if _how.visible else "How this is worked out ▸"


func _build_inputs() -> void:
	for c in _inputs_box.get_children():
		_inputs_box.remove_child(c)
		c.queue_free()
	spins.clear()
	_pending.clear()
	_limit_notes.clear()
	direction_picker = null
	all_arms_check = null
	side_picker = null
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
		spin.get_line_edit().text_changed.connect(func(_t: String) -> void: _typed(key))
		spin.get_line_edit().focus_exited.connect(settle_typing)
		spins[key] = spin
		var in_row := FormRow.new(str(spec["label"]), spin, "", 260)
		_inputs_box.add_child(in_row)
	if str(state["case"]) == PushCases.ONE_SIDED or str(state["case"]) == PushCases.TWO_ARM:
		var key := "one_side" if str(state["case"]) == PushCases.ONE_SIDED else "pair_side"
		side_picker = OptionButton.new()
		for sd in PushCases.SIDES:
			side_picker.add_item(str(sd).capitalize() + " side")
		side_picker.select(maxi(PushCases.SIDES.find(str(state[key])), 0))
		side_picker.item_selected.connect(func(i: int) -> void: set_input(key, PushCases.SIDES[i]))
		_inputs_box.add_child(FormRow.new("Side at full throttle" if key == "one_side" else "Arms that hit first", side_picker, "", 260))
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
	_show_defaults()


## A box whose 0 means "the build's own figure" shows that figure, not "0.0": the pull the motors can make, a sideways push of one arm's
## share of the weight. What is remembered stays 0 until the number is changed, so the answer stays exactly the build's.
func _show_defaults() -> void:
	if not bool(_ctx.get("known", false)):
		return
	var real := {"pull_g": float(_ctx["twr"]), "side_n": float(_ctx["weight_n"]) / float(maxi(int(_ctx["arms"]), 1))}
	for key in real:
		if spins.has(key) and float(PushCases.remembered()[key]) <= 0.0:
			var spin: SpinBox = spins[key]
			spin.step = 0.01
			spin.set_value_no_signal(snappedf(float(real[key]), 0.01))


## What box `key` shows (for tests).
func shown_value(key: String) -> float:
	return (spins[key] as SpinBox).value if spins.has(key) else NAN


func _on_spin(key: String, value: float) -> void:
	PushCases.remember(key, value)
	if not _settling:
		_limit_notes.erase(key)
	flush()
	_draw()
	_said_push_changed()


## Something was typed in a field and not yet counted: count it after a short pause (or at once on losing focus, or on Enter).
func _typed(key: String) -> void:
	_pending[key] = true
	if _typing != null and _typing.is_inside_tree():
		_typing.start()


## Counts every number typed and not yet counted, so the field and the answer cannot disagree: the text is read as the box itself reads
## it (clamped to its range, rounded to its step) and the box then shows what was used. A number beyond the range is said, never
## silently cut. Also what the pause timer, losing focus and tests call.
func settle_typing() -> void:
	if _pending.is_empty():
		return
	var keys := _pending.keys()
	_pending.clear()
	_settling = true
	for key in keys:
		if not spins.has(key):
			continue
		var spin: SpinBox = spins[key]
		var text := spin.get_line_edit().text.strip_edges()
		var typed := text.to_float()
		if text != "" and (typed > spin.max_value or typed < spin.min_value):
			var used := spin.max_value if typed > spin.max_value else spin.min_value
			_limit_notes[key] = "The most this box takes is %.0f %s and the least %s: %.0f %s was used, not what was typed." % [
				spin.max_value, spin.suffix, _n(spin.min_value), used, spin.suffix]
		else:
			_limit_notes.erase(key)
		spin.apply()   # signals value_changed, which would erase the note just made: _settling holds it
		PushCases.remember(key, spin.value)
	_settling = false
	_show_defaults()
	flush()
	_draw()
	_said_push_changed()


## A push change ends what the last Undo said in the Design Space holding this view (if any).
func _said_push_changed() -> void:
	push_changed.emit()
	var n := get_parent()
	while n != null:
		if n.has_method("clear_step_said"):
			n.clear_step_said()
			return
		n = n.get_parent()


static func _n(v: float) -> String:
	return "%.0f" % v if v >= 100.0 else "%.1f" % v if v >= 10.0 else "%.2f" % v


func _draw() -> void:
	if not _built:
		return
	if _ctx.is_empty():
		_ctx = PushCases.context_of_build(null)
	var state := PushCases.remembered()
	_answer = PushCases.evaluate(str(state["case"]), _ctx, _arms, state)
	var rec: Dictionary = _answer["case"]
	_draw_map(state)
	_draw_joints()
	for box in [_results, _notices]:
		for c in (box as Node).get_children():
			(box as Node).remove_child(c)
			c.queue_free()
	var notes: Array = []
	var figures: Array = []
	# What touches first in a flat landing is said beside the worst case (on a catalogue frame it is not known: its heights are generated).
	var touch := str(rec.get("touch_text", ""))
	_worst.text = (touch + " " if touch != "" else "") + str(rec.get("worst_case", ""))
	_worst.visible = _worst.text != "" and bool(rec["known"])
	if not bool(rec["known"]):
		_says.text = str(rec["reason"])
		figures.append({"label": "Holds this push", "value": "—", "unit": "", "tag": SourceTag.NOT_SOURCED, "unknown": true})
	else:
		var worst_i := int(_answer["worst"])
		var shown: Dictionary = _answer["arms"][worst_i] if worst_i >= 0 else _answer["arms"][0]
		var res: Dictionary = shown["result"]
		var focal := "—"
		var unit := ""
		var named := _is_named(_answer["arms"])
		if bool(res.get("known", false)) and bool(res.get("strength_known", false)):
			var fig := PushCases.times_figure(float(res["times"]), bool(rec["upper_limit"]))
			focal = str(fig["value"])
			unit = str(fig["unit"])
		# The headline is only as sound as the weakest thing it uses: the case, and the arm's breaking load.
		var head_tag := PushCases.weakest_tag([str(rec["tag"]), PushCases.tier_tag(str(res.get("tier", "")))])
		# A joint that gives way before every place on the arm is what the headline is about (the same record the map line and the 3D panel read).
		var first := map_block.first_break()
		# (a bolted joint or a body plate place: both are named in the headline's label, from the same stored record)
		var joint_first := str(first.get("which", "")) in [FirstBreak.JOINT, FirstBreak.BODY, FirstBreak.HARDWARE]
		if joint_first:
			var jfig := PushCases.times_figure(float(first["times"]), bool(rec["upper_limit"]))
			focal = str(jfig["value"])
			unit = str(jfig["unit"])
			head_tag = PushCases.weakest_tag([head_tag, str(first["tag"])])
		# ONE verdict sentence: "Holds this push (name)" when it holds; otherwise the label only says which place and the figure beside it carries the single
		# verdict word ("could break"), so the headline never says "holds" and "could break" together.
		var head_times := float(first["times"]) if joint_first else float(res["times"]) if bool(res.get("known", false)) else NAN
		var head_word := PushCases.verdict(head_times, true, bool(rec["upper_limit"])) if not is_nan(head_times) else ""
		var label := "Holds this push" if head_word in ["", PushCases.VERDICT_HOLDS] else "This push, weakest place"
		if focal == "—":
			label = "Holds this push (not computed)"
		var place := head_place(first, shown, named)
		if place != "" and focal != "—":
			label += " (%s)" % place
		if focal != "—" and bool(res.get("large_move", false)) and not joint_first:
			# The beam formula cannot tell a bend this big: the figure stays, with the warning beside it.
			label += " - outside the beam formula's range"
		figures.append({"label": label, "value": focal, "unit": unit, "tag": head_tag, "unknown": focal == "—"})
		_says.text = _statement(rec, _answer["arms"])
		_draw_arms(rec)
		for w in rec["warnings"]:
			notes.append(w)
		for row in _answer["arms"]:
			var r: Dictionary = row["result"]
			if bool(r.get("large_move", false)):
				notes.append("%s moves more than a tenth of its free length at the motor end (%.0f of %.0f mm). The beam formula is only valid for small bends, so its movement, stress and times-over are outside what it can tell." % [
					_cap(str((row["arm"] as Dictionary).get("name", "the arm"))), float(r["tip_m"]) * 1000.0, float(r["free_length_m"]) * 1000.0])
				break
	_twist.text = str(rec.get("twist_note", "")) if bool(rec["known"]) else ""
	_twist.visible = _twist.text != ""
	_body.text = body_text(rec, map_block.body()) if bool(rec["known"]) else ""
	_body.visible = _body.text != ""
	for k in _limit_notes:
		notes.append(str(_limit_notes[k]))
	_strip.set_figures(figures)
	for w in notes:
		_notices.add_child(Notice.new(Notice.Severity.WARNING, str(w)))
	_fill_how(rec)
	changed.emit()


## "Bolts and holes", for the push just worked out; the rows are handed on to the map's rings (one calculation).
func _draw_joints() -> void:
	var geo: Dictionary = _geometry_fn.call() if _geometry_fn.is_valid() else {}
	var doc: AirframeDocument = geo.get("document", null)
	var unavailable := str(geo.get("joints_unavailable", ""))
	if unavailable == "" and (doc == null or doc.plates.is_empty()):
		unavailable = "Not calculated: this frame has no plates drawn, so its bolts are not modelled."
	var ctx := JointStrength.with_motor(_ctx, geo.get("build", null))
	var materials: FrameMaterials = geo.get("materials", null)
	if materials == null:
		materials = ArmStrength.shared_materials()
	var can_add := add_arm_bolts_handler.is_valid() and unavailable == "" and doc != null
	var note := ""
	if can_add and not bool(JointStrength.find(doc)["arm_bolts_drawn"]):
		note = JointStrength.add_preview(doc, materials)
	body_block.set_data(doc, round_corners_handler.is_valid() and unavailable == "")
	joints_block.set_data(doc, materials, ctx, _answer, unavailable, can_add, note)
	joints_block.set_result(_added_text)
	map_block.set_joints(joints_block.rows())
	# The one answer to "what breaks first" (arms and joints), stored on the map block: the line here, the headline's figure and the 3D panel all read it.
	var first := map_block.first_break()
	joints_block.set_first(first)
	joints_block.recolour(map_block.canvas.scale_mode, map_block.canvas.places_ref)
	_joint_first.text = str(first.get("text", "")) if not joints_block.rows().is_empty() or str(first.get("which", "")) in [FirstBreak.BODY, FirstBreak.HARDWARE] else ""
	_joint_first.visible = _joint_first.text != ""


func _on_add_arm_bolts() -> void:
	if not add_arm_bolts_handler.is_valid():
		return
	var res: Dictionary = add_arm_bolts_handler.call()
	if bool(res.get("ok", false)):
		_added_text = FrameWorkbench.mass_words(int(res.get("bolts", 0)), float(res["mass_before_g"]), float(res["mass_after_g"]), float(res.get("mass_flown_g", -1.0)))
	else:
		_added_text = str(res.get("reason", "Arm bolts could not be added."))
	_dirty = true
	_map_sig = 0
	_queue()
	flush()


func _on_round_corners(plates: Array) -> void:
	if not round_corners_handler.is_valid():
		return
	var res: Dictionary = round_corners_handler.call(plates)
	if bool(res.get("ok", false)):
		body_block.set_result(body_block.rounded_words(int(res.get("rounded", 0))) + " The margins above and on the Tests tab are worked out again.")
	else:
		body_block.set_result(str(res.get("reason", "No corner could be rounded.")))
	_dirty = true
	_map_sig = 0
	_queue()
	flush()


## A push point clicked on the map: the box and the answer take it.
func _pick_point(from_tip_mm: float) -> void:
	if PushCases.remembered()["case"] == PushCases.OWN:
		set_input("own_from_tip_mm", snappedf(from_tip_mm, 1.0))


## The strength map, once per change: skipped when nothing it reads has moved since it was last drawn (this runs twice per edit).
func _draw_map(state: Dictionary) -> void:
	var geo: Dictionary = _geometry_fn.call() if _geometry_fn.is_valid() else {}
	var gdoc: AirframeDocument = geo.get("document", null)
	var sig := hash([state, _ctx, _arms, gdoc.plates if gdoc != null else []])
	if sig == _map_sig:
		return
	_map_sig = sig
	map_block.set_answer(_answer, geo.get("document", null), geo.get("specs", {}), _arms)


## ONE ARM HITS FIRST (item 7f): the row of the arm that hits in the answer shown: the arm at the body's worst hit point when the body was worked
## (`BodyPlates.for_answer` keeps `hit_at`), else the answer's worst arm.
func hit_row(rows: Array) -> int:
	var at = map_block.body().get("hit_at", null) if map_block != null else null
	if at is Vector2:
		for i in rows.size():
			for tip in (rows[i]["arm"] as Dictionary).get("tips", []):
				if (tip as Vector2).distance_to(at) < 1.0e-6:
					return i
	var w := int(_answer.get("worst", 0))
	return w if w >= 0 and w < rows.size() else 0


static func _is_named(rows: Array) -> bool:
	return rows.size() > 1 or (str((rows[0]["arm"] as Dictionary).get("name", "")) != "" and int((rows[0]["arm"] as Dictionary).get("count", 1)) > 1)


## The sentence under the headline. Arms that are pushed differently each get their own figure; the headline names the arm it is about.
func _statement(rec: Dictionary, rows: Array) -> String:
	var dir: String = {PushCases.UP: "up", PushCases.DOWN: "down", PushCases.SIDE: "sideways"}.get(str(rec["direction"]), "")
	var same := true
	for r in rows:
		same = same and absf(float(r["force_n"]) - float(rows[0]["force_n"])) <= 1.0e-9 * maxf(1.0, absf(float(rows[0]["force_n"])))
	var lead := ""
	if same:
		lead = "%s: %s N pushing %s %s." % [rec["label"], _n(float(rows[0]["force_n"])), dir, rec["where"]]
	elif str(rec["id"]) == PushCases.ONE_ARM:
		# ITEM 7f: ONE arm hits first, whatever the drawing. Arms drawn unlike (a dragged plate corner changes each arm's held length, so its
		# stiffness, so the force it would take) give each its own figure, but only one of them hits: the arm the answer above is for. Listing
		# every arm's figure read as three arms pushed at once.
		var hr: Dictionary = rows[hit_row(rows)]
		lead = "%s: %s N pushing %s at the motor end of the arm that hits, %s. Each arm is taken in turn; this is the one the answer above is for." % [
			rec["label"], _n(float(hr["force_n"])), dir, _arm_title(hr["arm"])]
	else:
		var parts: Array[String] = []
		var idle := false
		for r in rows:
			if bool((r["arm"] as Dictionary).get("pushed", true)):
				parts.append("%s %s N" % [_arm_title(r["arm"]), _n(float(r["force_n"]))])
			else:
				idle = true
		lead = "%s: pushing %s at the motor end of each arm that is pushed, with %s%s." % [rec["label"], dir, ", ".join(parts), "; the other arms carry no push" if idle else ""]
	if str(rec["id"]) == PushCases.TWIST:
		lead += " The motor's torque (%.3f N·m net on each arm) bends the arm sideways as well." % float(rec["torque_nm"])
	# Item 7d E: the line under the headline names the SAME place the headline does, from the one source (`head_place`).
	var worst_i := int(_answer["worst"])
	var place := head_place(map_block.first_break(), rows[worst_i] if worst_i >= 0 else rows[0], _is_named(rows))
	if place != "" and _is_named(rows):
		lead += " The answer above is for the %s." % place
	return lead


## Item 7d F: under "one side at full throttle" the body is worked with the SAME body-plate model as every push (`BodyPlates.for_answer`, stored on the map
## block): its weakest place and figure, or not calculated with the model's own reason. Every other push keeps the case's own note.
static func body_text(rec: Dictionary, body: Dictionary) -> String:
	var note := str(rec.get("body_note", ""))
	if str(rec.get("id", "")) != PushCases.ONE_SIDED or not rec.has("body"):
		return note
	var b: Dictionary = rec["body"]
	var head := "The body between the two sides carries %.1f N (the pushing arms' thrust added) and a turning moment of %.2f N·m across the centre plate." % [float(b["force_n"]), float(b["moment_nm"])]
	var w := BodyPlates.weakest(body)
	if w.is_empty():
		var why := str(body.get("reason", ""))
		for sec in body.get("sections", []):
			if why == "" and str(sec["state"]) == BodyPlates.NOT_CALCULATED:
				why = str(sec["reason"])
		if why == "":
			why = "no body plate place has a figure"
		return head + " Its strength is not calculated: %s." % why.trim_prefix("not calculated: ")
	var t := float(w["times"])
	var word := PushCases.verdict(t, true, bool(body.get("upper", false)))
	var said := "holds %s times over" % PushCases.times_number(t) if word == PushCases.VERDICT_HOLDS else PushCases.times_over_text(t, bool(body.get("upper", false)))
	return head + " Worked out on the body plates with the model every push uses (bending with the standoff tie, twisting, weak spots): the weakest body place is %s, %s." % [str(w["name"]), said]


## The place the headline is about, the ONE source for the headline's label and the line under it: the stored first break (an arm instance by its name,
## a joint or a body place), else the worst arm's name when arms are named, else "".
static func head_place(first: Dictionary, shown: Dictionary, named: bool) -> String:
	if not first.is_empty():
		return str(first["name"])
	if named:
		return str((shown["arm"] as Dictionary).get("name", "arm"))
	return ""


## An arm's name, and for a case that pushes only some arms whether this group is pushed.
static func _arm_title(arm: Dictionary) -> String:
	var title := str(arm.get("name", "arm"))
	if arm.has("pushed"):
		title += " - pushed" if bool(arm["pushed"]) else " - not pushed"
	return title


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
			var title := _cap(_arm_title(arm))
			if int(arm.get("count", 1)) > 1:
				title += " (%d arms like it)" % int(arm["count"])
			_results.add_child(Tpl.text(title, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
		var tag := str(rec["tag"])
		var facts: Array = []
		facts.append(["Push on this arm", _n(float(row["force_n"])), "N", tag, "", false])
		if not bool(res.get("known", false)):
			facts.append(["Arm figures", "not computed: " + str(res.get("reason", "")).trim_prefix("not computed: "), "", SourceTag.NOT_SOURCED, "", true])
		else:
			# Each figure wears the weakest tag of what it uses. Moment and stress: the push (and the motor's torque) and the drawn
			# geometry. Movement: those and the arm's stiffness. Times over: the stress and the breaking load.
			var stress_tag := PushCases.weakest_tag([tag, SourceTag.DERIVED])
			var move_tag := PushCases.weakest_tag([tag, PushCases.tier_tag(str(res.get("stiffness_tier", "")))])
			var break_tag := PushCases.weakest_tag([tag, PushCases.tier_tag(str(res["tier"]))])
			facts.append(["Bending moment", _n(float(res["moment_nm"])), "N·m", stress_tag, "", false])
			facts.append(["Highest stress", _n(float(res["stress_mpa"])), "MPa", stress_tag, "", false])
			facts.append(["Where", str(res["where"]), "", "", "", true])
			var move_mm := float(res["tip_m"]) * 1000.0
			var move_text := "%.2f" % move_mm if move_mm >= 0.005 else "under 0.01"
			if bool(res["large_move"]):
				move_text = "outside what the formula can tell (it says %.0f mm)" % move_mm
			facts.append(["Motor end moves", move_text, "" if bool(res["large_move"]) else "mm", move_tag, "", false])
			var tw: Dictionary = res.get("twist", {})
			if not tw.is_empty():
				if not bool(tw.get("applies", false)):
					facts.append(["Twisting along the arm", "none: a push on the centre line has no lever", "", "", "", true])
				elif not bool(tw.get("known", false)) or float(tw["torque_nm"]) <= 0.0:
					facts.append(["Twisting along the arm", str(tw.get("reason", "")).trim_prefix("not computed: "), "", "" if bool(tw.get("known", false)) else SourceTag.NOT_SOURCED, "", true])
				else:
					facts.append(["Twisting moment", _n(float(tw["torque_nm"])), "N·m", PushCases.weakest_tag([tag, SourceTag.ESTIMATE]), "", false])
					facts.append(["Twisting shear stress", _n(float(tw["tau_mpa"])), "MPa", PushCases.weakest_tag([tag, SourceTag.ESTIMATE]), "", false])
					facts.append(["Twisting limit", ("%s MPa (%s), holds %s times" % [_n(float(tw["limit_mpa"])), str(tw.get("limit_label", "")) if str(tw.get("limit_label", "")) != "" else JointStrength.TEAR_OUT_LIMIT_LABEL, PushCases.times_number(float(tw["times"]))]) if bool(tw["limit_known"]) else "limit not sourced: not predicted", "", "" if bool(tw["limit_known"]) else SourceTag.NOT_SOURCED, "", true])
			# One arm shown: the headline above already answers it. Several: each arm's own answer, under its own name.
			if rows.size() > 1:
				facts.append(["This arm", PushCases.times_words(float(res["times"]), bool(res["strength_known"]), bool(rec["upper_limit"])), "", break_tag, "", true])
			facts.append(["What breaks first", str(res["breaks_first"]), "", "", "", true])
			if str(arm.get("kind", "")) == "tube":
				facts.append(["Limit used", "the tube's pulling strength: bending may break it earlier", "", "", "", true])
		# When every tagged row wears the same tag, say it once above the rows instead of on each.
		var seen := {}
		var tagged := 0
		for f in facts:
			if str(f[3]) != "":
				seen[str(f[3])] = true
				tagged += 1
		if seen.size() == 1 and tagged >= 3:
			table.set_group_tag(str(seen.keys()[0]))
		for f in facts:
			table.add_fact(str(f[0]), str(f[1]), str(f[2]), str(f[3]), str(f[4]), bool(f[5]))
		_results.add_child(table)


func _fill_how(rec: Dictionary) -> void:
	remove_child(_how)
	_how.queue_free()
	_how = DocSection.new("", "", Tpl.TEXT_MAX_W, false)
	_how.visible = fold_button.text.ends_with("▾")
	add_child(_how)
	_how.add_paragraph(str(rec["formula"]), LothalTheme.TEXT_MUTED)
	if str(rec["id"]) in [PushCases.FULL, PushCases.PULL, PushCases.TWIST]:
		_how.add_paragraph(THRUST_NOTE, LothalTheme.TEXT_MUTED)
	for i in rec["inputs"]:
		_how.add_paragraph("%s: %s %s (%s)" % [i["label"], _n(float(i["value"])), i["unit"], i["source"]], LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	for a in rec["assumptions"]:
		_how.add_paragraph(str(a), LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	_how.add_paragraph("Strength is the material's pulling (tensile) figure from the materials table, a characteristic number, and it is the lower of the two on file. The table also holds bending strengths for carbon twill, but they were measured on other products (an estimate for this frame) and are higher, so they are not used here. No stress concentration at slot ends.",
		LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
	_how.add_paragraph("A typed force or sideways push is accepted up to %.0f N, far above any arm's breaking load; a larger number is cut to that and says so." % PushCases.FORCE_CAP_N,
		LothalTheme.TEXT_FAINT, LothalTheme.FONT_SIZE_SMALL)
