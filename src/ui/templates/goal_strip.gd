class_name GoalStrip
extends VBoxContainer
## Frame work item 16: the small goal strip under every part sheet's header, and inside the blocks that answer one goal (weight
## saver, air block, crash view). It shows the goals relevant to the tab on show
## (`FrameGoals.TAB_GOALS`), each as a Notice (target, current, distance; a check mark when it meets the target, a triangle when it is
## short: a warning, never a block) with the figure's own SourceTag. No goals set: hidden. Goals set but none for this tab: one line
## saying so. The figures are the app's own (`FrameGoals.compare`), worked out when the strip is refreshed.

var heading: Label
## The goal lines. A flow, not a column: two goals side by side when the strip is wide enough, so four goals take two lines and the
## strip fits under the header at 1024x600 (item 16c).
var body: HFlowContainer
var edit_button: Button
## The rows on show, as `FrameGoals.compare` gave them (for tests).
var rows: Array = []
var tab_id := ""
## A strip inside one block of a tab (the weight saver, the air block, the crash view) names that block here: it then shows that
## block's goals (`FrameGoals.TAB_GOALS`), not the sheet tab's. "" for the strip under a sheet's header.
var block_id := ""
## The air block's own report (`FrameAir.report_of`), set by the air block's strip only: the speed and flight goals then add a second
## line with the drawn frame's figure (`FrameGoals.drawn_line`). {} everywhere else.
var air: Dictionary = {}
## A test seam (tests/test_frame_goals_ui.gd) naming one deliberately wrong screen behaviour; also read by PartSheet, GoalsForm and
## DesignApp for theirs. Always "" in the app.
static var plant := ""


func _init(p_block_id := "") -> void:
	block_id = p_block_id
	name = "GoalStrip" if block_id == "" else "GoalStrip_" + block_id
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(top)
	heading = Tpl.text("Goals", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	top.add_child(heading)
	edit_button = Tpl.link_button("Edit goals")
	edit_button.name = "EditGoals"
	top.add_child(edit_button)
	body = HFlowContainer.new()
	body.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	body.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	add_child(body)
	# A block's strip is the goals line only: the form is opened from the sheet's own Goals button.
	edit_button.visible = block_id == ""
	visible = false


## Shows `record`'s goals for `p_tab` on `session`.
func refresh(session: DesignSession, catalog: PartsCatalog, record: Dictionary, p_tab: String) -> void:
	tab_id = block_id if block_id != "" else p_tab
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	rows = []
	var clean := FrameGoals.normalise(record)
	visible = not clean.is_empty() or plant == "shown_when_empty"
	if not visible:
		return
	var purpose := FrameGoals.purpose_label(str(clean.get("purpose", "")))
	heading.text = "Goals" + (" · for %s" % purpose.to_lower() if purpose != "" else "")
	var keys := FrameGoals.for_tab(clean, "sheet" if plant == "strip_all_tabs" else tab_id)
	if keys.is_empty():
		body.add_child(Tpl.text("No goal for this tab." if FrameGoals.has_targets(clean) else "No target set.", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
		return
	rows = FrameGoals.compare(session, catalog, clean, keys)
	_draw_rows()


## The air block's report changed: redraws the lines with the drawn-frame figures (no recompute of the goals).
func set_air(report: Dictionary) -> void:
	air = report
	if visible and not rows.is_empty():
		_draw_rows()


func _draw_rows() -> void:
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	for r in rows:
		body.add_child(_row(r))


func _row(r: Dictionary) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)
	if plant == "strip_one_column":
		cell.custom_minimum_size.x = 1200
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	cell.add_child(line)
	var sev := Notice.Severity.INFO
	if bool(r["known"]) and not bool(r.get("neutral", false)):
		sev = Notice.Severity.SUCCESS if bool(r["meets"]) else Notice.Severity.WARNING
	var grey := bool(r.get("grey", false)) and plant != "grey_not_shown"
	var parts := PackedStringArray()
	for s in [str(r["detail"]), str(r["note"])]:
		if s != "":
			parts.append(s)
	var why := " ".join(parts)
	var n := Notice.new(sev, FrameGoals.line(r), why)
	n.name = "Goal_" + str(r["key"])
	# A strip line, not a page notice: the small size and no fixed text width, so two goals sit side by side in a strip as wide as
	# the sheet (item 16c, 1024x600).
	if plant != "strip_one_column":
		n.summary_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
		n.summary_label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 160, 0)
		n.summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A goal this design cannot be measured against (a crash on a frame with no arms): shown grey, with the reason in the line.
	if grey:
		n.modulate = LothalTheme.TEXT_FAINT
		n.set_meta("grey", true)
	line.add_child(n)
	if bool(r["known"]) and str(r["tag"]) != SourceTag.ABSENT:
		line.add_child(SourceTag.new(str(r["tag"])))
	var drawn := FrameGoals.drawn_line(r, air)
	if drawn != "" and plant != "drawn_not_shown":
		var d := Tpl.text(drawn, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		d.name = "Drawn_" + str(r["key"])
		cell.add_child(d)
	return cell


## Every block strip (a `GoalStrip` with a `block_id`) under `root`, in tree order.
static func blocks_under(root: Node) -> Array:
	var out: Array = []
	if root == null:
		return out
	for c in root.get_children():
		if c is GoalStrip and (c as GoalStrip).block_id != "":
			out.append(c)
		out.append_array(blocks_under(c))
	return out


## The lines on show, for tests: [{key, text, severity}].
func shown() -> Array:
	var out: Array = []
	for cell in body.get_children():
		for c in _all(cell):
			if c is Notice:
				out.append({"key": str(c.name).trim_prefix("Goal_"), "text": (c as Notice).summary, "severity": (c as Notice).severity, "grey": bool(c.get_meta("grey", false))})
	return out


## The drawn-frame second lines on show, for tests: key -> text.
func drawn_lines() -> Dictionary:
	var out := {}
	for cell in body.get_children():
		for c in _all(cell):
			if c is Label and str(c.name).begins_with("Drawn_"):
				out[str(c.name).trim_prefix("Drawn_")] = (c as Label).text
	return out


static func _all(n: Node) -> Array:
	var out: Array = [n]
	for c in n.get_children():
		if not (c is Notice):
			out.append_array(_all(c))
		else:
			out.append(c)
	return out
