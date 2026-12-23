class_name JointsBlock
extends VBoxContainer
## "Bolts and holes" (frame work item 6), under the strength map on the Arms tab: one row per bolted joint, for the push chosen above it. The rows are
## `JointStrength.for_case` for that one push, worked out here once per change and stored (`rows()`); the map's rings and the 3D frame's rings read the
## same stored rows, and the colour of all three is `JointRings.colour_of`.
##
## A row says which joint ("front left arm to body, 2 x M3"; "motor front left, 4 x M3"), its weakest check, how many times over the push it holds, and the
## tag and source of that figure. Opening it lists every check: the value, the limit, the times over, the source, and "not calculated: why" for each that
## could not be worked out. The edge rule is a guideline row under them, amber, never a result.
##
## Where the drawing has no arm bolts it says so at the joint and offers one button, "Add arm bolts", that is never pressed by itself.

signal changed
## "Add arm bolts" pressed: the owner draws them through the normal edit path.
signal add_requested
## A row was opened (from its own button, or a ring on a map).
signal joint_opened(id: String)

## What each check means, in plain words.
const MEANING := {
	"crushing": "the bolt squashes the edge of its hole",
	"tear_out": "the bolt rips through the plate's edge",
	"splitting": "the plate splits across the hole",
	"screw_shear": "the screw snaps sideways",
	"screw_tension": "the screw is pulled apart",
	"pull_through": "the screw head pulls through the plate",
}
const TUBE_NOTE := "Not calculated: this frame's arms are round tubes held by a hub, so there is no plate, bolt hole or motor screw drawn to check. Its tube arms are worked out above."

var add_button: Button
var _rows: Array = []
var _found := {}
var _case_label := ""
var _upper := false
var _first := {}
var _opened := ""
var _list: VBoxContainer
var _head: Label
var _lead: Label
var _add_note: Label
var _edge: Notice
var _unavailable := ""
var _swatch := {}     # joint id -> its colour swatch
var _details := {}    # joint id -> the opened table
var _titles := {}
var _closest_e_d := NAN
var _result: Label


func _init() -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(SectionHeading.new("Bolts and holes", "Each bolted joint, for the push chosen above."))
	_lead = _wrapped(LothalTheme.TEXT_MUTED)
	add_child(_lead)
	_head = _wrapped(LothalTheme.TEXT_MAIN)
	add_child(_head)
	_result = _wrapped(LothalTheme.TEXT_MUTED)
	_result.visible = false
	add_child(_result)
	_add_note = _wrapped(LothalTheme.TEXT_MUTED)
	add_child(_add_note)
	add_button = Button.new()
	add_button.text = "Add arm bolts"
	add_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_button.focus_mode = Control.FOCUS_ALL
	add_button.tooltip_text = "Draw the bolts that hold each arm to the centre plate: a matching hole in both plates and a screw each. Nothing is added until you press this."
	add_button.pressed.connect(func() -> void: add_requested.emit())
	add_child(add_button)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_list)


static func _wrapped(ink: Color) -> Label:
	var l := Tpl.text("", LothalTheme.FONT_SIZE_BODY, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


## Hands the block one push. `unavailable` is why no joint can be worked out for this frame ("" when they can); `can_add` whether "Add arm bolts" may be
## offered (the frame is one the design can edit); `add_note` the sentence under the button (what it will do to the mass).
func set_data(document: AirframeDocument, materials: FrameMaterials, ctx: Dictionary, answer: Dictionary, unavailable: String, can_add: bool, add_note := "") -> void:
	_rows = []
	_found = {}
	_unavailable = unavailable
	_case_label = ""
	_closest_e_d = NAN
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _edge != null:
		_edge = null
	_swatch.clear()
	_details.clear()
	_titles.clear()
	add_button.visible = false
	_add_note.visible = false
	_head.visible = false
	if unavailable != "":
		_lead.text = unavailable
		_lead.visible = true
		changed.emit()
		return
	_found = JointStrength.find(document)
	var rec: Dictionary = answer.get("case", {})
	if bool(rec.get("known", false)):
		_case_label = str(rec.get("label", ""))
		_upper = bool(rec.get("upper_limit", false))
		_rows = JointStrength.for_case(document, materials, _found, answer, ctx)
	_lead.visible = true
	if not bool(rec.get("known", false)):
		_lead.text = "Not calculated: %s" % str(rec.get("reason", "this push is not worked out yet")).trim_prefix("not computed: ")
	elif _rows.is_empty() and (_found["joints"] as Array).is_empty():
		_lead.text = "Not calculated: no bolt holes were found on this frame's arms."
	else:
		_lead.text = "For \"%s\", the push chosen above. Each row is the joint's weakest check. The Tests tab shows the worst of all pushes, so its figure can be lower. Click a row to see every check." % _case_label
	if not bool(_found["arm_bolts_drawn"]):
		_head.text = "No arm bolts are drawn: nothing in this drawing holds each arm to the body, so the arm-to-body joint is not calculated. %s" % str(_found["note"]).trim_prefix("not calculated: no arm bolts drawn").strip_edges()
		_head.visible = true
		if can_add:
			add_button.visible = true
			_add_note.text = add_note
			_add_note.visible = add_note != ""
	for r in _rows:
		_list.add_child(_make_row(r))
	_list.add_child(_make_edge())
	if _opened != "" and not _swatch.has(_opened):
		_opened = ""
	if _opened != "":
		_set_open(_opened, true)
	changed.emit()


## What the last "Add arm bolts" did, said while the arm bolts it drew are there ("" hides it).
func set_result(text: String) -> void:
	_result.text = text
	_result.visible = text != "" and bool(_found.get("arm_bolts_drawn", false))


func result_text() -> String:
	return _result.text if _result.visible else ""


## The rows (one per joint found, each a `JointStrength.for_case` answer with `bolt_centres`), the same ones the map and the 3D frame draw.
func rows() -> Array:
	return _rows


func found() -> Dictionary:
	return _found


func unavailable_text() -> String:
	return _unavailable


func row(id: String) -> Dictionary:
	for r in _rows:
		if str(r["joint"]) == id:
			return r
	return {}


func opened() -> String:
	return _opened


func swatch_colour(id: String) -> Color:
	return (_swatch[id] as _Swatch).colour if _swatch.has(id) else Color(0, 0, 0, 0)


## Whether row `id`'s swatch is outlined as over its limit.
func swatch_over(id: String) -> bool:
	return _swatch.has(id) and (_swatch[id] as _Swatch).over


func title_of(id: String) -> String:
	return str(_titles.get(id, ""))


## Opens (or closes, when it is the open one) joint `id`'s row. Also what a ring on a map calls.
func open_row(id: String) -> void:
	if not _swatch.has(id):
		return
	_set_open(id, _opened != id)
	joint_opened.emit(id)


func _set_open(id: String, on: bool) -> void:
	for k in _details:
		(_details[k] as Control).visible = on and k == id
	_opened = id if on else ""
	for k in _swatch:
		(_swatch[k] as _Swatch).opened = on and k == id
		(_swatch[k] as _Swatch).queue_redraw()


## The one answer to "what breaks first" (`FirstBreak`, stored on the strength map block), handed here so this block and the headline name the same thing.
func set_first(first: Dictionary) -> void:
	_first = first


## Each row's swatch on the map's scale in use (item 7d B: the places scale ranks every part against the first break), so row, map ring and 3D ring agree.
func recolour(scale_mode: String, ref: float) -> void:
	for r in _rows:
		var id := str(r["joint"])
		if _swatch.has(id):
			var sw: _Swatch = _swatch[id]
			sw.colour = JointRings.colour_of(r, scale_mode, ref)
			sw.over = JointRings.is_over(r, scale_mode, ref)
			sw.queue_redraw()


## The row of the weakest joint when it is weaker than every place on the arm: `{id, text}` (the same sentence the 3D panel and the headline use), else {}.
func first_to_break() -> Dictionary:
	if str(_first.get("which", "")) != FirstBreak.JOINT:
		return {}
	return {"id": str(_first["joint"]), "text": str(_first["text"])}


const NO_LOAD_WORDS := "carries no load in this push"


func _times_only(times: float) -> String:
	return "%s times over" % PushCases.times_number(times) if times >= 1.0 else "%s times too hard" % PushCases.ratio_text(1.0 / times)


func _make_row(r: Dictionary) -> Control:
	var id := str(r["joint"])
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	box.add_child(top)
	var sw := _Swatch.new(JointRings.colour_of(r), JointRings.is_over(r))
	_swatch[id] = sw
	top.add_child(sw)
	var title := JointRings.title_of(r)
	_titles[id] = title
	var b := Button.new()
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 30, 0)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	b.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	b.text = "%s: %s" % [title, summary_of(r, _upper)]
	b.pressed.connect(func() -> void: open_row(id))
	b.name = "Row_" + id
	top.add_child(b)
	if str(r["state"]) == "ok" and not (r["worst"] as Dictionary).is_empty():
		var w: Dictionary = r["worst"]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(20, 0)
		line.add_child(pad)
		line.add_child(SourceTag.new(str(w["tag"])))
		var src := _wrapped(LothalTheme.TEXT_FAINT)
		src.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		src.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 100, 0)
		var full := "%s. Source: %s" % [sentence(str(MEANING.get(str(w["id"]), ""))), str(w["source"])]
		src.text = _short(full)
		# A cut line ("...") is whole on hover, and a click on it swaps the short line for the whole one and back.
		if src.text != full:
			src.tooltip_text = full
			src.mouse_filter = Control.MOUSE_FILTER_STOP
			src.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			src.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					src.text = full if src.text != full else _short(full)
					changed.emit())
		line.add_child(src)
		box.add_child(line)
	# What is odd about the holes is said on the row itself, not only when it is opened.
	var notes: Array = r.get("hole_notes", [])
	var mism: Dictionary = _found.get("stated_mismatch", {})
	if not mism.is_empty() and str(r["kind"]) == JointStrength.KIND_MOTOR:
		notes = notes + [str(mism["text"])]
	for n in notes:
		var note := _wrapped(LothalTheme.WARNING)
		note.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		note.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 30, 0)
		note.name = "HoleNote_" + id
		note.text = sentence(str(n))
		box.add_child(note)
	var table := _details_of(r)
	table.visible = false
	_details[id] = table
	box.add_child(table)
	return box


## One line: the weakest check and how many times over.
static func summary_of(r: Dictionary, upper: bool) -> String:
	match str(r["state"]):
		"not_calculated":
			return "not calculated: %s" % str(r["reason"])
		"no_load":
			return NO_LOAD_WORDS
	var w: Dictionary = r["worst"]
	if JointRings.times_text(r, upper) == "no push on it":
		# A check with nothing pushing on it has no "weakest": the row says so and names no check.
		return NO_LOAD_WORDS
	return "weakest: %s (%s), %s" % [str(w["label"]).to_lower(), MEANING.get(str(w["id"]), ""), JointRings.times_text(r, upper)]


static func _short(s: String) -> String:
	return s if s.length() <= 150 else s.substr(0, 147) + "..."


## The first letter a capital and the rest as written (never title case: `String.capitalize` would make "The Screw Snaps Sideways.").
static func sentence(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


func _details_of(r: Dictionary) -> Control:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var table := FactTable.new([])
	for c in (r["checks"] as Array):
		var ok_unit := str(c["unit"])
		var val := "%s of %s %s, %s" % [_n(float(c["force"])), _n(float(c["limit"])), ok_unit, _times_only(float(c["times"])) if not is_inf(float(c["times"])) else "no load"]
		var label := str(c["label"])
		if str(c.get("plate", "")) != "":
			label += " (%s)" % str(c["plate"])
		table.add_fact(label, val, "", str(c["tag"]), "%s. Source: %s" % [sentence(str(MEANING.get(str(c["id"]), ""))), str(c["source"])], true)
	for m in (r["missing"] as Array):
		var ml := str(m["label"])
		if str(m.get("plate", "")) != "":
			ml += " (%s)" % str(m["plate"])
		table.add_fact(ml, "not calculated: %s" % str(m["reason"]), "", SourceTag.NOT_SOURCED, sentence(str(MEANING.get(str(m["id"]), ""))), true)
	holder.add_child(table)
	for n in (r["not_included"] as Array):
		var l := _wrapped(LothalTheme.TEXT_FAINT)
		l.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		l.text = "Not included: %s." % str(n)
		holder.add_child(l)
	var cls := _wrapped(LothalTheme.TEXT_FAINT)
	cls.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	cls.text = "Screw strength class %s is assumed (an input, not read from your screws)." % str(r["screw_class"])
	holder.add_child(cls)
	return holder


func _make_edge() -> Control:
	var rule := JointStrength.edge_rule()
	var closest := ""
	for r in _rows:
		for c in (r["checks"] as Array):
			if c.has("e_over_d"):
				var v := float(c["e_over_d"])
				if is_nan(_closest_e_d) or v < _closest_e_d:
					_closest_e_d = v
	if not is_nan(_closest_e_d):
		closest = " The closest bolt here is %.1f hole widths from an edge." % _closest_e_d
	var text := "Edge rule, a guideline and not a calculated limit: keep a bolt at least %s hole widths from an edge (the app flags below %s, the lowest of the metals' range).%s" % [
		FrameHardware._trim(float(rule["metals"][0])), FrameHardware._trim(float(rule["flag_ratio"])), closest]
	_edge = Notice.new(Notice.Severity.WARNING, text, str(rule["text"]))
	_edge.name = "EdgeRule"
	return _edge


func edge_text() -> String:
	return _edge.summary if _edge != null else ""


func edge_why() -> String:
	return _edge.why if _edge != null else ""


func _n(v: float) -> String:
	return "%.0f" % v if v >= 100.0 else "%.1f" % v if v >= 10.0 else "%.2f" % v


## Everything the block says, one line each, for tests and the text seam.
func rendered_text() -> String:
	var lines: Array[String] = [_lead.text]
	if _head.visible:
		lines.append(_head.text)
	if add_button.visible:
		lines.append("[%s] %s" % [add_button.text, _add_note.text])
	for r in _rows:
		lines.append("%s: %s" % [title_of(str(r["joint"])), summary_of(r, _upper)])
	if _edge != null:
		lines.append(_edge.summary)
	return "\n".join(lines)


## The opened row's checks, one line each (label: value, tag, source), for tests.
func detail_text(id: String) -> String:
	var lines: Array[String] = []
	if not _details.has(id):
		return ""
	_collect(_details[id], lines)
	return "\n".join(lines)


static func _collect_text(node: Node) -> String:
	var lines: Array[String] = []
	_collect(node, lines)
	return "\n".join(lines)


static func _collect(node: Node, lines: Array[String]) -> void:
	for c in node.get_children():
		if c is Label:
			lines.append((c as Label).text)
		elif c is FactTable:
			for f in (c as FactTable).facts():
				lines.append("%s: %s | %s | %s" % [f.get("label", ""), f.get("value", ""), f.get("tag", ""), f.get("note", "")])
		else:
			_collect(c, lines)


## The colour square of a row: the joint's own colour, outlined in white when over the limit, ringed when its row is open.
class _Swatch extends Control:
	var colour := Color.WHITE
	var over := false
	var opened := false

	func _init(p_colour: Color, p_over: bool) -> void:
		colour = p_colour
		over = p_over
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_circle(r.get_center(), 7.0, colour)
		draw_arc(r.get_center(), 7.0, 0.0, TAU, 20, StrengthMapCanvas.OVER_OUTLINE if over or opened else LothalTheme.BORDER_STRONG, 1.5 if opened else 1.0)
