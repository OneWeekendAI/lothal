class_name GoalStrip
extends VBoxContainer
## Frame work item 16: the small goal strip under the frame sheet's header. It shows the goals relevant to the tab on show
## (`FrameGoals.TAB_GOALS`), each as a Notice (target, current, distance; a check mark when it meets the target, a triangle when it is
## short: a warning, never a block) with the figure's own SourceTag. No goals set: hidden. Goals set but none for this tab: one line
## saying so. The figures are the app's own (`FrameGoals.compare`), worked out when the strip is refreshed.

var heading: Label
var body: VBoxContainer
var edit_button: Button
## The rows on show, as `FrameGoals.compare` gave them (for tests).
var rows: Array = []
var tab_id := ""
## A test seam (tests/test_frame_goals_ui.gd) naming one deliberately wrong screen behaviour; also read by PartSheet, GoalsForm and
## DesignApp for theirs. Always "" in the app.
static var plant := ""


func _init() -> void:
	name = "GoalStrip"
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	add_child(top)
	heading = Tpl.text("Goals", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	top.add_child(heading)
	edit_button = Tpl.link_button("Edit goals")
	edit_button.name = "EditGoals"
	top.add_child(edit_button)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	add_child(body)
	visible = false


## Shows `record`'s goals for `p_tab` on `session`.
func refresh(session: DesignSession, catalog: PartsCatalog, record: Dictionary, p_tab: String) -> void:
	tab_id = p_tab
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
	var keys := FrameGoals.for_tab(clean, "sheet" if plant == "strip_all_tabs" else p_tab)
	if keys.is_empty():
		body.add_child(Tpl.text("No goal for this tab." if FrameGoals.has_targets(clean) else "No target set.", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
		return
	rows = FrameGoals.compare(session, catalog, clean, keys)
	for r in rows:
		body.add_child(_row(r))


func _row(r: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var sev := Notice.Severity.INFO
	if bool(r["known"]):
		sev = Notice.Severity.SUCCESS if bool(r["meets"]) else Notice.Severity.WARNING
	var parts := PackedStringArray()
	for s in [str(r["detail"]), str(r["note"])]:
		if s != "":
			parts.append(s)
	var why := " ".join(parts)
	var n := Notice.new(sev, FrameGoals.line(r), why)
	n.name = "Goal_" + str(r["key"])
	line.add_child(n)
	if bool(r["known"]) and str(r["tag"]) != SourceTag.ABSENT:
		line.add_child(SourceTag.new(str(r["tag"])))
	return line


## The lines on show, for tests: [{key, text, severity}].
func shown() -> Array:
	var out: Array = []
	for line in body.get_children():
		for c in line.get_children():
			if c is Notice:
				out.append({"key": str(c.name).trim_prefix("Goal_"), "text": (c as Notice).summary, "severity": (c as Notice).severity})
	return out
