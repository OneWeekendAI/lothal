class_name Notice
extends VBoxContainer
## T6: every warning, check result and advisory. A severity mark, a one-line summary, and a trailing "Why ▸" / "Why ▾" text
## button (one verb, the chevron flips) that opens the explanation as an indented DocSection. Severity colours live here and
## in SourceTag only; a figure is never recoloured to carry a warning.

enum Severity { DANGER, WARNING, SUCCESS, INFO, RESOLVED }

const MARKS := {Severity.DANGER: "●", Severity.WARNING: "▲", Severity.SUCCESS: "✓", Severity.INFO: "○", Severity.RESOLVED: "✓"}

var severity: Severity
var summary: String
var why: String
var why_button: Button
var summary_label: Label
var _body: DocSection
var _expanded := false


func _init(p_severity: Severity = Severity.INFO, p_summary := "", p_why := "") -> void:
	severity = p_severity
	summary = p_summary
	why = p_why
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(row)
	var mark := Tpl.text(MARKS[severity], LothalTheme.FONT_SIZE_SMALL, mark_ink(severity))
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(mark)
	var ink := LothalTheme.TEXT_MUTED if severity == Severity.RESOLVED else LothalTheme.TEXT_MAIN
	summary_label = Tpl.text(summary, LothalTheme.FONT_SIZE_BODY, ink)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W - 80, 0)
	row.add_child(summary_label)
	why_button = Tpl.link_button("")
	why_button.visible = why != ""
	why_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	why_button.pressed.connect(func() -> void: set_expanded(not _expanded))
	row.add_child(why_button)
	_update_button()


static func mark_ink(s: Severity) -> Color:
	match s:
		Severity.DANGER: return LothalTheme.DANGER
		Severity.WARNING: return LothalTheme.WARNING
		Severity.SUCCESS: return LothalTheme.SUCCESS
		Severity.RESOLVED: return LothalTheme.TEXT_MUTED
		_: return LothalTheme.TEXT_MUTED


## A Notice from a BuildWarning: the short line as the summary, the full message behind Why.
static func from_warning(w: BuildWarning) -> Notice:
	var sev := Severity.WARNING
	match w.severity:
		BuildWarning.Severity.IMPOSSIBLE: sev = Severity.DANGER
		BuildWarning.Severity.LIMITING: sev = Severity.WARNING
		_: sev = Severity.INFO
	var line := w.short if w.short != "" else w.message
	return Notice.new(sev, line, w.message if w.short != "" and w.short != w.message else "")


func set_expanded(on: bool) -> void:
	if why == "":
		return
	_expanded = on
	if on and _body == null:
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", LothalTheme.SPACE_4)
		_body = DocSection.new("", "", Tpl.TEXT_MAX_W - LothalTheme.SPACE_4)
		_body.add_paragraph(why)
		indent.add_child(_body)
		indent.name = "WhyBody"
		add_child(indent)
	if _body != null:
		_body.get_parent().visible = on
	_update_button()


func is_expanded() -> bool:
	return _expanded


func _update_button() -> void:
	why_button.text = "Why ▾" if _expanded else "Why ▸"
