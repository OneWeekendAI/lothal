class_name PackMapView
extends VBoxContainer
## The battery sheet's "Battery map" tab (battery item 8): how close each part of the pack is to its limit in one load case,
## as a coloured 3D pack and as a list saying the same in words. The sums are PackMap, the drawing PackMap3D.

const COLS := [["", 16], ["Part", 230], ["Share of its limit", 190], ["Why", 500]]
const SHELF_NOTE := "Layout assumed: a plain row of series groups."

var ds: DesignSpace
var case_id := "climb"
var _build: Build


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "MapTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	if ds != null and ds.session != null:
		ds.session.changed.connect(refresh)
		refresh()


func refresh() -> void:
	var build := ds.session.build(ds._catalog)
	if build != null:
		show_build(build)


func show_build(build: Build) -> void:
	_build = build
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	head.add_child(SectionHeading.new("Battery map"))
	var tag := SourceTag.new(SourceTag.ESTIMATE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(tag)
	add_child(head)
	if build.pack_cells_mismatch:
		add_child(_line("Missing", PackCells.MISMATCH_LINE, LothalTheme.TEXT_MAIN))
		return
	var rows := PackMap.parts(build, case_id)
	if rows.is_empty():
		add_child(_line("Missing", "Not calculated for more than one pack." if not build.battery_extras.is_empty()
			else "Nothing to work out until the drone has its parts and can hover.", LothalTheme.TEXT_MAIN))
		return
	add_child(_line("Lead", "How close each part comes to its limit, from a full pack.", LothalTheme.TEXT_MUTED))
	var pick := OptionButton.new()
	pick.name = "Case"
	pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for id in PackMap.CASES:
		pick.add_item(PackMap.CASE_NAMES[id])
	pick.select(PackMap.CASES.find(case_id))
	pick.item_selected.connect(func(i: int) -> void:
		case_id = PackMap.CASES[i]
		show_build.call_deferred(_build))
	add_child(pick)
	add_child(_line("First", first_words(rows), LothalTheme.TEXT_MAIN))
	var cells := cells_words(rows)
	if cells != "":
		add_child(_line("Cells", cells, LothalTheme.TEXT_MAIN))
	var map := PackMap3D.new()
	add_child(map)
	map.show_map(build, rows)
	add_child(_legend())
	var note := ("No white dot: none is first to give up." if PackMap.tied_first(rows).size() > 1
		else "The white dot marks the first to give up.") + " Leads and plug are not to scale."
	if not BatteryCard.is_designed(build.battery):
		note = SHELF_NOTE + " " + note
	add_child(_line("Layout", note, LothalTheme.TEXT_MUTED))
	add_child(_list(rows))
	var doc := DocSection.new()
	doc.name = "Basis"
	doc.add_prose("The first to give up is the part with the highest share of its limit, not the first in seconds. A cell group shows the worst of three: "
		+ "voltage drop against the low limit, temperature rise against the heat limit, and current against the printed rating. "
		+ "Wires are held against the usual chassis-wiring current table, the plug against its maker's or class's all-the-time rating. "
		+ "Both can take more for a few seconds, but no figure for 10 or 30 s is known, so in a punch or a climb a lead over its rating may still hold. "
		+ "Such a part is listed first, to look at, and is not called the first to give up. "
		+ "Hover and cruise run until the first group is down to its 20% reserve. The joints between cells are not modelled yet.", 2)
	add_child(doc)


## The part closest to its limit, how close, and why.
static func first_words(rows: Array) -> String:
	var out := ""
	var look := rows.filter(PackMap.is_look)
	if not look.is_empty():
		var names := PackedStringArray(look.map(func(r: Dictionary) -> String:
			return "%s (%s)" % [r["name"], PackMap.percent(r["share"])]))
		out = "Look at first, over %s all-the-time rating: %s. What %s for %.0f s is not known. " % [
			"its" if look.size() == 1 else "their", ", ".join(names), "it takes" if look.size() == 1 else "they take",
			float(look[0]["seconds"])]
	var first := PackMap.first_of(rows)
	if first.is_empty():
		return out + "First to give up: not calculated."
	var end := "Nothing with a known limit for this time goes over it." if not look.is_empty() \
		else "Nothing goes over its limit in this case."
	if PackMap.is_over(first["share"]):
		end = "That is over the limit."
	var tied := PackMap.tied_first(rows)
	if tied.size() > 1:
		return out + "None is first to give up: %s reach %s of the limit together. %s" % [_names(tied),
			PackMap.percent(first["share"]), end]
	return out + "First to give up: %s, at %s of the limit. %s. %s" % [first["name"], PackMap.percent(first["share"]),
		_sentence(first["reason"]), end]


static func _names(rows: Array) -> String:
	var names := PackedStringArray(rows.map(func(r: Dictionary) -> String: return r["name"]))
	return "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


## The same for the cells alone, when a lead or the plug is first to give up ("" when a group already is).
static func cells_words(rows: Array) -> String:
	if PackMap.tied_first(rows).any(func(r: Dictionary) -> bool: return not r["group"].is_empty()):
		return ""
	var cells := rows.filter(func(r: Dictionary) -> bool: return not r["group"].is_empty())
	if cells.is_empty():
		return ""
	var tied := PackMap.tied_first(cells)
	if tied.size() > 1:
		return "Of the cells: none is first, %s reach %s of the limit together." % [_names(tied), PackMap.percent(cells[0]["share"])]
	return "Of the cells: %s, at %s of the limit. %s." % [cells[0]["name"], PackMap.percent(cells[0]["share"]), _sentence(cells[0]["reason"])]


static func share_words(row: Dictionary) -> String:
	var share: float = row["share"]
	if is_nan(share):
		return "not calculated"
	return PackMap.percent(share) + ("" if not PackMap.is_over(share) else ", over its all-the-time rating" if row["all_time"] else ", over its limit")


static func _sentence(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


func _legend() -> Control:
	var out := HFlowContainer.new()
	out.name = "Legend"
	out.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	var strip := TextureRect.new()
	var tex := GradientTexture1D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray(StrengthMapCanvas.STOPS)
	tex.gradient.offsets = PackedFloat32Array([0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0])
	strip.texture = tex
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.custom_minimum_size = Vector2(140, 12)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.add_child(_row([Tpl.text("0%", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED), strip,
		Tpl.text("100% of its limit", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)]))
	for one in [[StrengthMapBlock._Swatch.OVER, "over its limit or rating"], [StrengthMapBlock._Swatch.UNCHECKED, "not calculated"]]:
		out.add_child(_row([StrengthMapBlock._Swatch.new(one[0]), Tpl.text(one[1], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)]))
	return out


static func _row(items: Array) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	for item in items:
		out.add_child(item)
	return out


func _list(rows: Array) -> Control:
	var grid := GridContainer.new()
	grid.name = "Parts"
	grid.columns = COLS.size()
	grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_3)
	grid.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	for col in COLS:
		var h := Tpl.text(col[0], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		h.custom_minimum_size = Vector2(col[1], 0)
		grid.add_child(h)
	for row in rows:
		var share: float = row["share"]
		if is_nan(share) or PackMap.is_over(share):
			grid.add_child(StrengthMapBlock._Swatch.new(StrengthMapBlock._Swatch.UNCHECKED if is_nan(share) else StrengthMapBlock._Swatch.OVER))
		else:
			var dot := ColorRect.new()
			dot.color = PackMap3D.colour_of(share)
			dot.custom_minimum_size = Vector2(16, 12)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			grid.add_child(dot)
		var why := String(row["reason"]).trim_prefix("not calculated (").trim_suffix(")") if is_nan(share) else String(row["reason"])
		var words := [row["name"], share_words(row), _sentence(why)]
		for i in words.size():
			var label := Tpl.text(words[i], LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED if is_nan(share) else LothalTheme.TEXT_MAIN)
			label.custom_minimum_size = Vector2(COLS[i + 1][1], 0)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			grid.add_child(label)
	return grid


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label
