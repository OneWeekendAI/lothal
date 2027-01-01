class_name PackTempBlock
extends VBoxContainer
## The one control for the design's air and pack temperature (saved with the project, one undo step a change), shown on the
## battery sheet's tabs. Beside it: flight time and punch at that temperature and at 25 C, and the cold take-off warning.

const TEMPS_C := [-20, -10, -5, 0, 5, 10, 15, 20, 25, 30, 35, 40]

## Said after the builder picks a temperature and the design holds it.
signal picked

var ds: DesignSpace


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "PackTemp"
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	ds.session.changed.connect(refresh)
	refresh()


func refresh() -> void:
	# A tab that has been replaced but not yet freed still hears the design change: it has nothing to redraw.
	var above: Node = self
	while above != null:
		if above.is_queued_for_deletion():
			return
		above = above.get_parent()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var temp := ds.session.pack_temp_c()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	row.add_child(Tpl.text("Air and pack temperature", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	var pick := OptionButton.new()
	pick.name = "Temperature"
	var temps: Array = TEMPS_C.map(func(t: int) -> float: return float(t))
	if not temp in temps:
		temps.append(temp)
		temps.sort()
	for t in temps:
		pick.add_item("%.0f °C" % t)
	pick.select(temps.find(temp))
	pick.item_selected.connect(func(i: int) -> void: _apply.call_deferred(float(temps[i])))
	row.add_child(pick)
	var tag := SourceTag.new(SourceTag.ESTIMATE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tag)
	add_child(row)
	var build := ds.session.build(ds._catalog)
	if build == null or not build.absent.is_empty():
		return
	if build.pack_cells_mismatch:
		add_child(_line("TempMismatch", PackCells.MISMATCH_LINE, LothalTheme.TEXT_MAIN))
		_cold_warning(temp)
		return
	add_child(_line("TempNow", words(build), LothalTheme.TEXT_MAIN))
	if temp != PackCold.REFERENCE_C:
		build.set_pack_temp_c(PackCold.REFERENCE_C)
		add_child(_line("TempReference", words(build), LothalTheme.TEXT_MUTED))
	_cold_warning(temp)


func _cold_warning(temp: float) -> void:
	var warning := PackCold.warning_words(temp)
	if warning != "":
		add_child(_line("ColdWarning", warning, LothalTheme.TEXT_MAIN))
		var doc := DocSection.new()
		doc.name = "ColdSources"
		doc.add_sources([PackCold.WARN_URL, PackCold.STRONG_URL])
		doc.visible = false
		var link := Tpl.link_button("Sources ▸")
		link.name = "ColdSourcesLink"
		link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		link.pressed.connect(func() -> void:
			doc.visible = not doc.visible
			link.text = "Sources ▾" if doc.visible else "Sources ▸")
		add_child(link)
		add_child(doc)


func _apply(temp_c: float) -> void:
	if ds.session.set_pack_temp_c(temp_c):
		picked.emit()


## Flight time, and punch: the thrust to weight and the volts a cell is left with after a 10 s punch from full.
static func figures(build: Build) -> Dictionary:
	var top := build.max_throttle_fraction()
	var punch := PackUnderLoad.run(build, 1.0, PackUnderLoad.PUNCH_S, PackUnderLoad.at_throttle(build, top))
	return {"minutes": build.flight_time_min(), "thrust": float(build.peak_thrust()["thrust_n"]) / build.weight_n(),
		"punch_v": float(punch["end_v"]) / float(PackUnderLoad.pack_of(build)["cells"])}


static func words(build: Build) -> String:
	var f := figures(build)
	var flight := "flight %.1f min" % f["minutes"] if build.can_hover() else "cannot hover"
	return "At %.0f °C: %s, thrust %.1f × weight, %.2f V a cell after a 10 s punch." % [build.pack_temp_c, flight,
		f["thrust"], f["punch_v"]]


func _line(line_name: String, text: String, colour: Color) -> Label:
	var label := Tpl.text(text, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label
