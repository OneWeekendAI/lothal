class_name PayloadPanel
extends VBoxContainer
## The payload controls of the Design Space: pick a kind (or none), then type the mass and the box if the
## kind's own figures are not yours. Every edit is one undo step on the session (`set_payload`), saved
## sparsely: only what differs from the kind is written (PayloadPart.to_saved).
##
## Below it, the lift line: "Can't lift: needs X g thrust, max Y g (T/W 0.zz)" in amber when peak thrust is
## under the weight, a quieter "Marginal lift" under T/W 1.5. It reads LiftVerdict, i.e. Build.can_hover.

const INK := Color(0.93, 0.93, 0.93)
const INK_MUTED := Color(0.58, 0.58, 0.58)

var ds: DesignSpace
var kind_option: OptionButton
var mass_stepper: DsStepper
var dim_fields: Array = []       ## LineEdit x3: length, width, height (mm)
var fore_edit: LineEdit          ## the slider's value, typed: any figure, past the frame's span too (overhang; amber)
var fore_slider: DsSlider        ## fore-aft seat along the frame's centreline, mm, + toward the nose (drag within the usual range)
var note_label: Label
var _fore_dragging := false
var lift_label: Label
var _detail: VBoxContainer
var _syncing := false


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "PayloadPanel"
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	lift_label = DsUi.label("", DsUi.WARN)
	lift_label.name = "LiftNote"
	lift_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lift_label.visible = false
	add_child(lift_label)

	add_child(SectionHeading.new("Payload", "", false))
	kind_option = OptionButton.new()
	kind_option.name = "PayloadKind"
	kind_option.clip_text = true
	# Sized by the panel, not by its longest kind: "Mapping camera (multispectral)" would push the panel off screen.
	kind_option.fit_to_longest_item = false
	kind_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DsUi.style_button(kind_option)
	kind_option.add_item("None")
	kind_option.set_item_metadata(0, PayloadPart.NONE)
	for e in PayloadPart.kinds():
		kind_option.add_item(String(e["name"]))
		kind_option.set_item_metadata(kind_option.item_count - 1, String(e["part_id"]))
	kind_option.item_selected.connect(_on_kind)
	add_child(kind_option)

	_detail = VBoxContainer.new()
	_detail.name = "PayloadDetail"
	_detail.add_theme_constant_override("separation", 6)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_detail)

	_detail.add_child(DsUi.label("Mass, g"))
	mass_stepper = DsStepper.new(0.0, PayloadPart.MAX_MASS_G, 1.0)
	mass_stepper.allow_greater = true
	mass_stepper.name = "PayloadMass"
	mass_stepper.edit.custom_minimum_size = Vector2(40, 0)
	mass_stepper.value_changed.connect(func(_v: float) -> void: _on_edit())
	_detail.add_child(mass_stepper)

	_detail.add_child(DsUi.label("Length, width, height, mm"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for axis in ["PayloadLength", "PayloadWidth", "PayloadHeight"]:
		var e := LineEdit.new()
		e.name = axis
		e.alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.custom_minimum_size = Vector2(0, 0)
		e.expand_to_text_length = false
		DsUi.style_field(e)
		# Three fields share a 212 px panel; the default four-character minimum would not.
		e.add_theme_constant_override("minimum_character_width", 1)
		for state in ["normal", "focus"]:
			var box := (e.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
			box.content_margin_left = 3
			box.content_margin_right = 3
			e.add_theme_stylebox_override(state, box)
		e.text_submitted.connect(func(_t: String) -> void: _on_edit())
		e.focus_exited.connect(_on_edit)
		row.add_child(e)
		dim_fields.append(e)
	_detail.add_child(row)

	# Where it hangs along the centreline. The range is the frame's own (Build.payload_fore_limit_m), set in refresh().
	fore_slider = DsSlider.new("Fore-aft position", " mm", -1.0, 1.0, 1.0)
	fore_slider.name = "PayloadFore"
	fore_slider.tag_label.get_parent().visible = false
	fore_slider.slider.drag_started.connect(func() -> void: _fore_dragging = true)
	fore_slider.slider.drag_ended.connect(func(_changed: bool) -> void:
		_fore_dragging = false
		_on_edit())
	fore_slider.value_changed.connect(func(v: float) -> void:
		DsUi.set_line_text(fore_edit, "%d" % int(roundf(v)))
		if not _fore_dragging:
			_on_edit())
	_detail.add_child(fore_slider)
	# The slider's own "0 mm" readout is the one typed field: click it, type any figure.
	fore_slider.value_label.visible = false
	fore_edit = LineEdit.new()
	fore_edit.name = "PayloadForeTyped"
	fore_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fore_edit.custom_minimum_size = Vector2(64, 0)
	fore_edit.select_all_on_focus = true
	DsUi.style_field(fore_edit)
	for state in ["normal", "focus"]:
		var fb := (fore_edit.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		fb.content_margin_top = 1
		fb.content_margin_bottom = 1
		fore_edit.add_theme_stylebox_override(state, fb)
	fore_edit.text_submitted.connect(func(t: String) -> void: _typed_fore(t))
	fore_edit.focus_exited.connect(func() -> void: _typed_fore(fore_edit.text))
	fore_slider.value_label.get_parent().add_child(fore_edit)
	fore_slider.value_label.get_parent().add_child(DsUi.label("mm", DsUi.INK_MUTED))

	# No note row: the 720 px window has no room for one beside the lift line. What it would say, and the kind's
	# source note, ride on the picker's tooltip.
	note_label = DsUi.label("")
	refresh()


## Reads the session into the controls and the lift line. Setting a control here never edits the design.
func refresh() -> void:
	_syncing = true
	var saved := ds.session.payload()
	var spec := PayloadPart.resolve(saved)
	var kind := String(spec.get("kind", PayloadPart.NONE))
	for i in kind_option.item_count:
		if String(kind_option.get_item_metadata(i)) == kind:
			kind_option.select(i)
	if kind != PayloadPart.NONE and kind_option.selected >= 0 and String(kind_option.get_item_metadata(kind_option.selected)) != kind:
		kind_option.select(0)
	_detail.visible = not spec.is_empty()
	if not spec.is_empty():
		mass_stepper.set_value_no_signal(float(spec["mass_g"]))
		var vals := [spec["length_mm"], spec["width_mm"], spec["height_mm"]]
		for i in 3:
			var e := dim_fields[i] as LineEdit
			if not e.has_focus():
				e.text = "%.0f" % float(vals[i])
		var edited := bool(spec["mass_edited"]) or bool(spec["size_edited"])
		note_label.text = "Your figures." if edited else "Approximate, type your own."
		kind_option.tooltip_text = "%s\n%s" % [note_label.text, String(spec["source"])]
	var b := ds.session.build(ds._catalog)
	if not spec.is_empty() and b != null:
		var lim_mm := floorf(b.payload_fore_limit_m() * 1000.0 + 1e-6)
		fore_slider.slider.min_value = -lim_mm
		fore_slider.slider.max_value = lim_mm
		fore_slider.slider.editable = lim_mm > 0.0
		# The figure is kept exactly as saved (it may hang past the frame's span); the slider only shows it clamped.
		fore_slider.value = float(spec["fore_mm"])
		DsUi.set_line_text(fore_edit, "%d" % int(roundf(float(spec["fore_mm"]))))
		var past := absf(float(spec["fore_mm"])) > lim_mm + 0.5
		fore_edit.tooltip_text = "Hangs past the frame's motor span (usual: within %.0f mm either way). Kept as typed; the box overhangs the arms." % lim_mm if past else ""
		if past:
			fore_edit.add_theme_color_override("font_color", SoftRange.AMBER)
		else:
			fore_edit.remove_theme_color_override("font_color")
	_syncing = false
	var verdict := LiftVerdict.of(b)
	lift_label.text = String(verdict["text"])
	lift_label.visible = lift_label.text != ""
	var ink: Color = DsUi.WARN if String(verdict["state"]) == LiftVerdict.CANNOT else INK_MUTED
	lift_label.add_theme_color_override("font_color", ink)


## A figure typed into the fore-aft field: kept as typed, however far; anything that is not a number puts the old one back.
func _typed_fore(t: String) -> void:
	if _syncing:
		return
	if t.strip_edges().is_valid_float() and not is_equal_approx(float(t), roundf(fore_slider.value)):
		fore_slider.value = float(t)
		_on_edit()
	else:
		DsUi.set_line_text(fore_edit, "%d" % int(roundf(fore_slider.value)))


func _on_kind(index: int) -> void:
	if _syncing:
		return
	var kind := String(kind_option.get_item_metadata(index))
	# A new kind starts from its own figures: the previous kind's edits do not follow it.
	Ops.run("set_payload", ds.op_ctx(), {"payload": {} if kind == PayloadPart.NONE else {"kind": kind}})


func _on_edit() -> void:
	if _syncing:
		return
	var kind := String(kind_option.get_item_metadata(kind_option.selected))
	if kind == PayloadPart.NONE:
		return
	var dims: Array = []
	for e in dim_fields:
		var t := (e as LineEdit).text
		dims.append(maxf(float(t) if t.is_valid_float() else 0.0, PayloadPart.MIN_DIM_MM))
	Ops.run("set_payload", ds.op_ctx(), {"payload": PayloadPart.to_saved(kind, mass_stepper.value, dims[0], dims[1], dims[2],
		roundf(fore_slider.value))})
