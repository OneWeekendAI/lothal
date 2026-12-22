class_name Tpl
extends RefCounted
## Shared helpers for the UI templates (docs/lothal/ui-templates.md). Tokens come from LothalTheme only; this file
## holds the two things every template needs and none should re-invent: a styled Label, and the one unit spelling table.

const TEXT_MAX_W := 520  ## about 70 characters at BODY
const TABLE_MAX_W := 560


static func text(s: String, size: int = LothalTheme.FONT_SIZE_BODY, ink: Color = LothalTheme.TEXT_MUTED) -> Label:
	var l := Label.new()
	l.text = user_text(s)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", ink)
	return l


## One spelling per unit, app-wide (spec section 2, "Units").
static func unit(s: String) -> String:
	var out := s
	for pair in [["g*cm^2", "g·cm²"], ["g*m^2", "g·m²"], ["kg*m^2", "kg·m²"], ["N*m^2", "N·m²"], ["N*m", "N·m"],
			["rad/s^2", "rad/s²"], ["mm^2", "mm²"], ["deg/s", "°/s"], ["°/N·m", "°/N·m"]]:
		out = out.replace(pair[0], pair[1])
	return out


static func superscript(n: int) -> String:
	const DIGITS := "⁰¹²³⁴⁵⁶⁷⁸⁹"
	var s := ""
	for c in str(n):
		s += DIGITS[int(c)]
	return s


## A text button: no box, accent ink, tight padding. Every "Why", "Reset", "More" and per-row action in the templates is one.
static func link_button(label: String) -> Button:
	var b := Button.new()
	b.text = label
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = LothalTheme.SPACE_1
	empty.content_margin_right = LothalTheme.SPACE_1
	empty.content_margin_top = 2
	empty.content_margin_bottom = 2
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, empty)
	b.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	b.add_theme_color_override("font_color", LothalTheme.ACCENT)
	b.add_theme_color_override("font_hover_color", LothalTheme.TEXT_MAIN)
	b.add_theme_color_override("font_pressed_color", LothalTheme.TEXT_MAIN)
	b.add_theme_color_override("font_focus_color", LothalTheme.ACCENT)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


## Phrases that only make sense inside the data file they were written in ("for this file", "below"), and what a reader sees instead.
const PHRASES := [
	[" for this file", ""],
	[" for this row", " for this figure"],
	["the three named products below", "the products named above"],
	["named products below", "named products above"],
]


## THE ONE DISPLAY FILTER for text a person reads. Source and provenance records are written for maintainers, so they name
## fields ("arm_width_mm"), point at schemas and files ("see _schema", "build_drone.py") and say "this file". The record is left
## as it is (its meaning is the provenance); what is shown has those parts rewritten or dropped: a parenthetical or a token that
## is a file or schema reference goes, a snake_case identifier becomes words, a file-scoped phrase is reworded. URLs are left
## alone (a Sources list shows them on purpose).
static func user_text(s: String) -> String:
	if s == "" or s.begins_with("http"):
		return s
	var out := s
	# A link inside a sentence is shown and copied exactly as stored: set aside here, put back at the end.
	var links: Array[String] = []
	var finder := RegEx.new()
	finder.compile("(?:https?://|www\\.)[^\\s)\\]>\"']+")
	var found := finder.search_all(out)
	for i in range(found.size() - 1, -1, -1):
		var m := found[i]
		links.push_front(m.get_string())
		out = out.substr(0, m.get_start()) + "\u0001%d\u0001" % i + out.substr(m.get_end())
	for pair in PHRASES:
		out = out.replace(pair[0], pair[1])
	var refs := RegEx.new()
	# "(see _schema)", "(tools/blender/build_drone.py)": a parenthetical that is only a reference.
	refs.compile("\\s*\\((?:[^()]*(?:_schema|res://|\\.json|\\.gd|\\.py|\\.md)[^()]*)\\)")
	out = refs.sub(out, "", true)
	# A bare file or path token (with its joining " · " or space).
	var paths := RegEx.new()
	paths.compile("(?:\\s·\\s|\\s)?(?:res://\\S*|[\\w./-]*/[\\w-]+\\.(?:py|gd|json|md)|[\\w-]+\\.(?:py|gd|json|md))\\b")
	out = paths.sub(out, "", true)
	var ids := RegEx.new()
	ids.compile("\\b([A-Za-z][A-Za-z0-9]*(?:_[A-Za-z0-9]+)+)\\b")
	var at := 0
	while true:
		var m := ids.search(out, at)
		if m == null:
			break
		var words := String(m.get_string(1)).to_lower().split("_")
		if words.size() > 1 and words[words.size() - 1] in ["mm", "g", "m", "kg", "mpa", "n", "deg", "hz", "pct"]:
			words.remove_at(words.size() - 1)
		var phrase := " ".join(words)
		var start := m.get_start()
		var sentence_start := start == 0 or out.substr(maxi(0, start - 2), 2) == ". "
		if sentence_start:
			phrase = phrase.substr(0, 1).to_upper() + phrase.substr(1)
		out = out.substr(0, start) + phrase + out.substr(m.get_end())
		at = start + phrase.length()
	for i in links.size():
		out = out.replace("\u0001%d\u0001" % i, links[i])
	return out.strip_edges() if out != s else s


## True when `s` still carries something a person should never read: a snake_case identifier, a file extension, a res:// path.
static func leaks_internals(s: String) -> bool:
	if s.contains("res://") or s.contains(".json") or s.contains(".gd") or s.contains(".py") or s.contains("_schema"):
		return true
	var ids := RegEx.new()
	ids.compile("(?<![A-Za-z0-9/.\\-])[A-Za-z][A-Za-z0-9]*(?:_[A-Za-z0-9]+)+(?![A-Za-z0-9/])")
	return ids.search(s) != null
