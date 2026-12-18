class_name Tpl
extends RefCounted
## Shared helpers for the UI templates (docs/lothal/ui-templates.md). Tokens come from LothalTheme only; this file
## holds the two things every template needs and none should re-invent: a styled Label, and the one unit spelling table.

const TEXT_MAX_W := 520  ## about 70 characters at BODY
const TABLE_MAX_W := 560


static func text(s: String, size: int = LothalTheme.FONT_SIZE_BODY, ink: Color = LothalTheme.TEXT_MUTED) -> Label:
	var l := Label.new()
	l.text = s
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
