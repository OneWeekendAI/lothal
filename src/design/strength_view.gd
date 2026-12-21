class_name StrengthView
extends PanelContainer
## The small panel over the 3D view while the frame wears the strength colours: the push chosen (changeable here), the two scales, the
## legend with its end values, what "not checked yet" looks like, the first place to break named with its figures, and the two ways out.
## It draws nothing new: every figure is the map block's own, read again each time the block sends its colours.

signal back_pressed
signal normal_pressed

const WIDTH := 292.0

var picker: OptionButton
var places_button: Button
var limit_button: Button
var back_button: Button
var normal_button: Button
var _spec := {}
var _scale_label: Label
var _ends: Label
var _first: Label
var _over_row: Control
var _over_text: Label
var _not_pushed_row: Control
var _not_pushed_text: Label
var _unchecked_text: Label
var _strip: TextureRect
var _updating := false


func _init() -> void:
	name = "StrengthView"
	theme = LothalTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", DsUi.panel_style())
	custom_minimum_size = Vector2(WIDTH, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(Tpl.text("Where it would break", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	var pl := Tpl.text("How it is pushed", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	box.add_child(pl)
	picker = OptionButton.new()
	picker.name = "Push"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size = Vector2(WIDTH - 24.0, 0)
	picker.item_selected.connect(_on_pick)
	box.add_child(picker)
	var cl := Tpl.text("Colour against", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	box.add_child(cl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var group := ButtonGroup.new()
	places_button = _scale_button("Places", group, "Each place against this frame's own worst place.")
	limit_button = _scale_button("With the limit", group, "Each place against the arm's own limit: over 100% breaks.")
	places_button.pressed.connect(func() -> void: _on_scale(StrengthMap.COMPARE_PLACES))
	limit_button.pressed.connect(func() -> void: _on_scale(StrengthMap.COMPARE_LIMIT))
	row.add_child(places_button)
	row.add_child(limit_button)
	box.add_child(HSeparator.new())
	_scale_label = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	box.add_child(_scale_label)
	_strip = TextureRect.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray(StrengthMapCanvas.STOPS)
	grad.offsets = PackedFloat32Array([0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 256
	_strip.texture = tex
	_strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_strip.stretch_mode = TextureRect.STRETCH_SCALE
	_strip.custom_minimum_size = Vector2(WIDTH - 24.0, 12)
	box.add_child(_strip)
	_ends = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	box.add_child(_ends)
	_over_row = _swatch_row(box, StrengthMapBlock._Swatch.OVER)
	_over_text = _over_row.get_child(1)
	var u := _swatch_row(box, StrengthMapBlock._Swatch.UNCHECKED)
	_unchecked_text = u.get_child(1)
	_not_pushed_row = _swatch_row(box, StrengthMapBlock._Swatch.NOT_PUSHED)
	_not_pushed_text = _not_pushed_row.get_child(1)
	box.add_child(HSeparator.new())
	_first = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	_first.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_first.custom_minimum_size = Vector2(WIDTH - 24.0, 0)
	box.add_child(_first)
	back_button = Button.new()
	back_button.name = "BackToArms"
	back_button.text = "Back to the Arms tab"
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	box.add_child(back_button)
	normal_button = Button.new()
	normal_button.name = "NormalLook"
	normal_button.text = "Normal look"
	normal_button.tooltip_text = "Take the colours off and stay in the 3D view."
	normal_button.pressed.connect(func() -> void: normal_pressed.emit())
	box.add_child(normal_button)


func _scale_button(text: String, group: ButtonGroup, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.tooltip_text = tip
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _swatch_row(box: VBoxContainer, kind: int) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(StrengthMapBlock._Swatch.new(kind))
	h.add_child(Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	box.add_child(h)
	return h


## Reads the block again (a new push, a new scale): the same widgets, new figures.
func update(spec: Dictionary) -> void:
	_spec = spec
	var block: StrengthMapBlock = spec.get("block")
	if block == null:
		return
	_updating = true
	var lg := block.legend_parts()
	_scale_label.text = str(lg["scale"])
	_ends.text = "%s  to  %s" % [lg["lo"], lg["hi"]]
	_over_row.visible = bool(lg["over"])
	_over_text.text = "%s (breaks)" % lg["over_text"]
	_unchecked_text.text = "grey: %s" % lg["unchecked"]
	_not_pushed_row.visible = bool(lg["not_pushed"])
	_not_pushed_text.text = str(lg["not_pushed_text"])
	var first: Dictionary = spec.get("first", {})
	_first.text = str(first["text"]) + ". The white dot marks it." if not first.is_empty() else "No arm is pushed in this case."
	var cv: Control = block.case_view
	if cv != null and cv.get("picker") != null:
		var src: OptionButton = cv.picker
		if picker.item_count != src.item_count:
			picker.clear()
			for i in src.item_count:
				picker.add_item(src.get_item_text(i))
		picker.select(src.selected)
		picker.tooltip_text = picker.get_item_text(picker.selected) if picker.selected >= 0 else ""
	var mode := block.effective_scale()
	limit_button.disabled = block.limit_button.disabled
	places_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_PLACES)
	limit_button.set_pressed_no_signal(mode == StrengthMap.COMPARE_LIMIT)
	_updating = false


## The arm the pointer picked: its own figures under the first-to-break line ("" picked = none).
func show_arm(spec: Dictionary, inst: int) -> void:
	var block: StrengthMapBlock = spec.get("block")
	if block == null or inst < 0:
		return
	var map := block.map()
	for a in spec["arms"]:
		if int(a["inst"]) != inst:
			continue
		var prof: Dictionary = map["arms"][int(a["arm"])]["profile"]
		if not bool(prof["known"]):
			_first.text += "\n\nPicked: %s. Not calculated." % str(a.get("name", "arm"))
			return
		var verdict := PushCases.verdict(float((prof["times"] as PackedFloat64Array)[int(prof["peak_index"])]), bool(prof["strength_known"]), bool(map.get("upper_limit", false)))
		var tm := float((prof["times"] as PackedFloat64Array)[int(prof["peak_index"])])
		_first.text += "\n\nPicked: %s arm. Highest stress %.1f MPa, %.0f mm from the grip; %s." % [str(a.get("name", "arm")), float(prof["peak_mpa"]), float(prof["peak_mm"]),
			("holds %s times" % PushCases.times_number(tm)) if verdict == PushCases.VERDICT_HOLDS else verdict]
		return


func texts() -> Array[String]:
	var out: Array[String] = []
	for l in find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() or not is_inside_tree():
			if (l.get_parent() is Control) and not (l.get_parent() as Control).visible:
				continue
			out.append((l as Label).text)
	return out


func _on_pick(i: int) -> void:
	var block: StrengthMapBlock = _spec.get("block")
	if _updating or block == null or block.case_view == null:
		return
	block.case_view.select_case(PushCases.IDS[i])


func _on_scale(mode: String) -> void:
	var block: StrengthMapBlock = _spec.get("block")
	if _updating or block == null:
		return
	block.set_scale_mode(mode)
