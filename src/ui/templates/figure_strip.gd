class_name FigureStrip
extends HBoxContainer
## T3: two to five headline figures a page is about. Per cell: label (SMALL, muted) over value (HERO on pages, SUBTITLE when
## compact) with the unit on the same line at BODY muted, and an optional SourceTag under it. Left-aligned, SPACE_6 apart.
##
## A figure is never recoloured (a warning is a Notice row beneath, not a green or amber number), never repeats its unit in
## prose, and a value nobody has measured is "—" with a tag or a caption, never 0.
##
## Figure dictionary: label, value (String), unit, tag (SourceTag word or ""), pending (bool, "—" + caption), unknown
## (bool, "—" + not sourced).

const PENDING_CAPTION := "Throw the stick to measure"

var compact := false
var _cells: Array = []


func _init(p_compact := false) -> void:
	compact = p_compact
	add_theme_constant_override("separation", LothalTheme.SPACE_6)


func set_figures(figures: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_cells.clear()
	for f in figures:
		add_child(_cell(f))


## What each cell shows, label/value/unit/caption, for tests.
func cells() -> Array:
	return _cells.duplicate()


func _cell(f: Dictionary) -> Control:
	var unknown := bool(f.get("unknown", false))
	var pending := bool(f.get("pending", false))
	var value := "—" if (unknown or pending) else str(f.get("value", "—"))
	var tag := SourceTag.NOT_SOURCED if unknown else str(f.get("tag", ""))
	# The one provenance lookup: a fact of the design wears no tag, here as on every other page.
	if SourceTag.field(str(f.get("label", "")), tag) == SourceTag.UNTAGGED:
		tag = ""
	var caption := PENDING_CAPTION if pending else ""
	var unit := "" if value == "—" else Tpl.unit(str(f.get("unit", "")))
	_cells.append({"label": str(f.get("label", "")), "value": value, "unit": unit, "tag": tag, "caption": caption})
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(Tpl.text(str(f.get("label", "")), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	var big := LothalTheme.FONT_SIZE_SUBTITLE if compact else LothalTheme.FONT_SIZE_HERO
	line.add_child(Tpl.text(value, big, LothalTheme.TEXT_MAIN))
	if unit != "":
		var u := Tpl.text(unit, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
		u.size_flags_vertical = Control.SIZE_SHRINK_END
		line.add_child(u)
	box.add_child(line)
	if caption != "":
		box.add_child(Tpl.text(caption, LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_FAINT))
	elif tag != "":
		box.add_child(SourceTag.new(tag))
	return box
