class_name FrameRulesTab
extends VBoxContainer
## The frame sheet's Rules tab (frame item 22): where you fly (saved), the drone's take-off mass and its weight class there, the next
## line and the grams to go, what the class asks for (registration, ID, marking, pilot test), each with the official page's own words,
## its section and the date it was opened; the pages as links; and a note when the last edit moved the drone across a line. Every
## figure is `WeightRules`'. Information, not legal advice; it warns and never blocks.

var ds: DesignSpace
var sheet: PartSheet
var pick: OptionButton
var mass_label: Label
var basis_label: Label
var uncertain_box: VBoxContainer
var class_label: Label
var class_source: Label
var next_label: Label
var over_label: Label
var note_box: VBoxContainer
var needs_box: VBoxContainer
var marking_box: VBoxContainer
var grey_box: VBoxContainer
var source_box: VBoxContainer
## Each source row as shown: [{id, url, date_label: Label, link: Button}].
var source_rows: Array = []
var shown: Dictionary = {}
## Test hook ("" in the app): a named way of being wrong, so the UI suite can prove each check catches it.
static var plant := ""


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameRulesTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	scroll.add_child(body)
	body.add_child(SectionHeading.new("Weight rules", "The weight classes where you fly, from the regulator's own pages.", false))
	body.add_child(_wrap(Tpl.text(WeightRules.disclaimer(), _note_size(), LothalTheme.TEXT_MUTED)))
	pick = OptionButton.new()
	pick.name = "Jurisdiction"
	var names: Array = WeightRules.ORDER.map(func(id: String) -> String: return WeightRules.name_of(id))
	if plant == "popup_order":
		names = [names[0], names[1], names[3], names[2]]
	for n in names:
		pick.add_item(str(n))
	pick.select(WeightRules.ORDER.find(WeightRules.saved_jurisdiction()))
	pick.item_selected.connect(_on_pick)
	body.add_child(FormRow.new("Where you fly", pick))
	mass_label = _wrap(Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	mass_label.name = "Mass"
	body.add_child(mass_label)
	basis_label = _wrap(Tpl.text("", _note_size(), LothalTheme.TEXT_MUTED))
	body.add_child(basis_label)
	uncertain_box = VBoxContainer.new()
	body.add_child(uncertain_box)
	note_box = VBoxContainer.new()
	note_box.name = "Note"
	body.add_child(note_box)
	body.add_child(SectionHeading.new("Class"))
	class_label = _wrap(Tpl.text("", LothalTheme.FONT_SIZE_TITLE, LothalTheme.TEXT_MAIN))
	class_label.name = "Class"
	body.add_child(class_label)
	class_source = _wrap(Tpl.text("", _note_size(), LothalTheme.TEXT_MUTED))
	body.add_child(class_source)
	next_label = _wrap(Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	next_label.name = "Next"
	body.add_child(next_label)
	over_label = _wrap(Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
	body.add_child(over_label)
	body.add_child(SectionHeading.new("What this class asks for", "Each line quotes its page. Why shows the words."))
	needs_box = VBoxContainer.new()
	needs_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	body.add_child(needs_box)
	body.add_child(SectionHeading.new("Marking", "Where the number goes on the drone."))
	marking_box = VBoxContainer.new()
	body.add_child(marking_box)
	body.add_child(SectionHeading.new("Not checked", "No official page that says these was opened, so nothing is shown for them."))
	grey_box = VBoxContainer.new()
	body.add_child(grey_box)
	body.add_child(SectionHeading.new("Pages", "The pages these rules come from, with the date each was opened."))
	source_box = VBoxContainer.new()
	source_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	body.add_child(source_box)
	if ds != null and ds.session != null:
		ds.session.changed.connect(refresh)
	refresh()


static func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(80, 0)
	return l


func jurisdiction() -> String:
	return WeightRules.ORDER[maxi(pick.selected, 0)]


func choose(id: String) -> void:
	pick.select(WeightRules.ORDER.find(id))
	_on_pick(pick.selected)


func _on_pick(_i: int) -> void:
	if plant != "pick_not_saved":
		WeightRules.save_jurisdiction(jurisdiction())
	refresh()


static func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _notice(sev: Notice.Severity, summary: String, why := "") -> Notice:
	var n := Notice.new(sev, summary, why)
	n.summary_label.custom_minimum_size = Vector2(80, 0)
	n.summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return n


## The grey and source lines are body size, the templates' own reading size (Notice and SectionHeading text): at the 0.8 content
## scale of a 1024x600 window, the small size drew them about 9 px tall.
static func _note_size() -> int:
	return LothalTheme.FONT_SIZE_SMALL if plant == "small_text" else LothalTheme.FONT_SIZE_BODY


func _grey(text: String) -> Label:
	var l := _wrap(Tpl.text(text, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_FAINT))
	return l


func _why(rule: Dictionary, j: Dictionary) -> String:
	var src: Dictionary = (j.get("sources", {}) as Dictionary).get(str(rule.get("source", "")), {})
	return "\"%s\" (%s, %s; opened %s)" % [str(rule.get("quote", "")), str(src.get("name", "")), str(rule.get("where", "")), str(src.get("opened", ""))]


func refresh() -> void:
	if ds == null or ds.session == null or not is_instance_valid(ds):
		return
	for box in [uncertain_box, note_box, needs_box, marking_box, grey_box, source_box]:
		_clear(box)
	source_rows = []
	var id := jurisdiction()
	var j := WeightRules.jurisdiction(id)
	var b := ds.session.build(ds._catalog)
	var cam := str(ds.session.selection.get("camera", "")) != ""
	var st := WeightRules.status(id, b, ds._catalog, cam)
	shown = st
	var t: Dictionary = st["take_off"]
	mass_label.text = "Take-off mass %.1f g: the whole drone with battery (%.1f g) and payload (%.1f g) on. The frame alone is %.1f g." % [
		float(t["mass_g"]), float(t["battery_g"]), float(t["payload_g"]), float(t["frame_g"])]
	var basis: Dictionary = j.get("mass_basis", {})
	basis_label.text = "What the rule weighs: %s %s" % [str(basis.get("text", "")), "(" + str(basis.get("where", "")) + ")" if str(basis.get("where", "")) != "" else ""]
	if bool(st["uncertain"]):
		uncertain_box.add_child(_notice(Notice.Severity.WARNING, str(st["uncertain_text"])))
	var c: Dictionary = st["class"]
	class_label.text = str(c.get("label", ""))
	class_source.text = "\"%s\" (%s)" % [str(c.get("quote", "")), str(c.get("where", ""))]
	next_label.text = str(c["next_text"]) if str(c.get("next_text", "")) != "" else "No heavier class."
	var low: Dictionary = c.get("lower", {})
	over_label.text = "%.1f g over %s." % [float(c["over_g"]), WeightRules.limit_text(low)] if not low.is_empty() else "The lightest class."
	var edit: Dictionary = ds.weight_last_edit
	if not edit.is_empty() and plant != "note_not_shown":
		var note := WeightRules.crossing(id, float(edit["before_g"]), float(edit["after_g"]), bool(edit["cam_before"]), bool(edit["cam_after"]))
		if note != "":
			var n := _notice(Notice.Severity.WARNING, note, "The last edit moved the take-off mass from %.1f g to %.1f g. Nothing is blocked: this is a note." % [float(edit["before_g"]), float(edit["after_g"])])
			n.name = "CrossingNote"
			note_box.add_child(n)
	var needs: Array = c.get("needs", [])
	if needs.is_empty():
		needs_box.add_child(_grey("Not checked: no page opened says what applies to this class."))
	for r in needs:
		needs_box.add_child(_notice(Notice.Severity.INFO, str(r["text"]), _why(r, j)))
	var mk: Dictionary = j.get("marking", {})
	if str(mk.get("text", "")) == "":
		marking_box.add_child(_grey("Not checked: no page opened says where the number goes."))
	else:
		marking_box.add_child(_notice(Notice.Severity.INFO, str(mk["text"]), _why(mk, j)))
	for r in j.get("class_marks", []):
		marking_box.add_child(_notice(Notice.Severity.INFO, str(r["text"]), _why(r, j)))
	for g in j.get("not_checked", []):
		grey_box.add_child(_grey(str(g)))
	for e in WeightRules.sources(id):
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row.add_child(_wrap(Tpl.text(str(e["name"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)))
		var stale := bool(e["stale"])
		var dl := _wrap(Tpl.text("", _note_size(), LothalTheme.WARNING if stale else LothalTheme.TEXT_MUTED))
		if plant != "date_hidden":
			dl.text = "Opened %s%s. The page's own date: %s." % [str(e["opened"]), ", over a year ago: check it again" if stale else "", str(e.get("page_updated", "none shown"))]
		row.add_child(dl)
		var url := str(e["url"])
		var link := Tpl.link_button("Open page")
		link.tooltip_text = url
		link.pressed.connect(func() -> void: OS.shell_open(url))
		row.add_child(link)
		source_box.add_child(row)
		source_rows.append({"id": str(e["id"]), "url": url, "date_label": dl, "link": link})
