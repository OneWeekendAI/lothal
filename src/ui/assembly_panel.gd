class_name AssemblyPanel
extends PanelContainer
## The fit adjustments: a mount dropdown, four sliders and a reset, over the AssemblyTweaks the
## builder's configuration lives in.
##
## This panel owns no dimensions and no ranges. Every slider's minimum, maximum and default come
## from AssemblyTweaks.limits() for the CURRENT build, which derives them from the parts on screen
## — so choosing a smaller motor narrows the shim slider while you watch, and a slider can never
## offer a shim the motor has no thread for. A panel with its own numbers in it would be a second
## opinion about what the hardware allows, and the whole point of deriving the limits is that there
## is only one.
##
## Each row also shows what the value IS in millimetres, because a slider position is not a
## dimension and a builder thinks in millimetres. The rows are described by AssemblyTweaks.ROWS
## rather than here, so this file has no opinion about what a tweak means.

## Slider granularity. Real shim washers come in half-millimetres and standoffs in whole ones, so a
## tenth of a millimetre is finer than anything you could actually fit — which is deliberate: the
## range is what has to be honest, and rounding the builder's intent up to the nearest available
## washer is a decision for the build sheet, not for the input.
const STEP_MM := 0.1

## The three fit measurements, all taken off the assembled geometry rather than off the catalog.
## Fore/aft overhang is reported and never warned about — a 75 mm pack on a 60 mm plate is what
## every real 5" build looks like — while being wider than the plate, or reaching the props, is.
const FIT_ROWS := [
	{"key": "fore_aft", "label": "Overhang, fore/aft"},
	{"key": "lateral", "label": "Overhang, each side"},
	{"key": "prop_clearance", "label": "Clearance to props"},
]

signal tweaks_changed

var tweaks: AssemblyTweaks

var _mount_buttons: Dictionary = {}   # CHOICE_ROWS key -> OptionButton
## key -> Array[String] of the mount ids currently in that dropdown, in the order they were added.
## Held because an OptionButton stores an index and the configuration stores a NAME, and the map
## between the two changes with the frame.
var _mount_ids: Dictionary = {}
var _sliders: Dictionary = {}   # key -> HSlider
var _typed: Dictionary = {}     # key -> DsStepper: the typed entry beside each slider; it may go past the slider's (usual) range
var _values: Dictionary = {}    # key -> Label
var _fit_text: Dictionary = {}   # FIT_ROWS key -> the row's text ("12 mm over"), the seam behind the fact table
var _form: FormSection
var _rows: Dictionary = {}       # key -> FormRow
var _fit_table_box: VBoxContainer
var _fit_warnings: NoticeList
## False on the Lab dock's Layout & fit page, whose own "Why?" list shows the row's warnings; the
## block here mixes in the camera's and the mounts', which are other rows'.
var _warnings_shown := true
## Set while the panel is writing its own controls from the model, so that programmatic slider
## moves do not read back as the builder having dragged something.
var _updating := false

func _init(p_tweaks: AssemblyTweaks) -> void:
	tweaks = p_tweaks

	custom_minimum_size = Vector2(316, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# It scrolls, and for the same reason Lab's pack tab does: this panel now carries a mount
	# dropdown, four sliders with their hints, three fit rows and a warning block, which on a
	# laptop-height window puts the warning below the bottom of the screen — and the warning is the
	# one thing on here nobody can afford to miss. Vertical only: a details column that scrolls
	# sideways has a layout bug rather than a scrollbar.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.get_v_scroll_bar().custom_minimum_size = Vector2(8, 0)   # the theme draws none, and a clipped row gave no hint
	add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_padded(scroll).add_child(root)

	# T7: one FormSection of rows (label | one input with its unit | tag or Reset | help), then the measured fit as a fact table.
	_form = FormSection.new("Mounting and shims", "Changes the fit, not the flight numbers.", false)
	root.add_child(_form)
	for row in AssemblyTweaks.CHOICE_ROWS:
		_add_mount_row(row)
	for row in AssemblyTweaks.ROWS:
		_add_row(row)

	root.add_child(SectionHeading.new("Pack on the plate",
		"Positive means over the plate edge or into the prop disc; negative means clear."))
	_fit_table_box = VBoxContainer.new()
	root.add_child(_fit_table_box)
	_fit_warnings = NoticeList.new(280)
	root.add_child(_fit_warnings)

	var reset_button := DsUi.button("Reset all to as built")
	reset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset_button.pressed.connect(reset)
	root.add_child(reset_button)
	_rebuild_fit_table()


static func _padded(parent: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	# Exception: Programmatic margin container insets using spacing scale
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, LothalTheme.SPACE_2)
	parent.add_child(margin)
	return margin


## A dropdown rather than a slider, because where a pack is strapped is a choice between named
## places and not a dimension. Its ENTRIES are filled in by render() from the frame that is fitted,
## never here — a panel holding its own list of mounts would be exactly the second opinion about
## what the hardware allows that deriving the limits exists to prevent.
func _add_mount_row(row: Dictionary) -> void:
	var key: String = row["key"]
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(240, 0)
	button.item_selected.connect(func(index: int) -> void: _on_mount_selected(key, index))
	_form.add_row(FormRow.new(str(row["label"]), button, str(row["hint"])))
	_mount_buttons[key] = button
	_mount_ids[key] = ([] as Array[String])


## One number: a single stepper with its unit beside it. The slider is not drawn (it drew no track and no range, and a second
## control for one value is what T7 forbids); it stays as the range model `set_tweak_mm` clamps against.
func _add_row(row: Dictionary) -> void:
	var key: String = row["key"]
	var slider := HSlider.new()
	slider.step = STEP_MM
	_sliders[key] = slider
	var typed := DsStepper.new(-1.0e9 if AssemblyTweaks.is_open_below(key) else 0.0, 1.0, STEP_MM)
	typed.name = "Typed_" + key
	typed.allow_greater = true
	typed.value_changed.connect(func(v: float) -> void: set_tweak_mm(key, v))
	_typed[key] = typed
	var input := HBoxContainer.new()
	input.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	input.add_child(typed)
	var unit := Tpl.text(String(row.get("unit", "mm")))
	unit.custom_minimum_size = Vector2(32, 0)
	input.add_child(unit)
	var form_row := _form.add_row(FormRow.new(str(row["label"]), input, str(row["hint"])))
	form_row.reset_pressed.connect(func() -> void: clear_tweak(key))
	_rows[key] = form_row
	_values[key] = Label.new()   # the row's text seam (`tweak_row_text`), never shown


## The measured fit, one fact each: signed millimetres (positive = over or into the disc), derived from the assembled geometry.
func _rebuild_fit_table() -> void:
	for c in _fit_table_box.get_children():
		_fit_table_box.remove_child(c)
		c.queue_free()
	var table := FactTable.new()
	for row in FIT_ROWS:
		var text := str(_fit_text.get(row["key"], "—"))
		if text == "—":
			table.add_fact(str(row["label"]), "—")
			continue
		var mm := text.split(" ")[0]
		table.add_fact(str(row["label"]), ("−" + mm) if text.ends_with("clear") else ("+" + mm), "mm", SourceTag.DERIVED)
	_fit_table_box.add_child(table)


## Takes one tweak back to what the build gives (the row's Reset link).
func clear_tweak(key: String) -> void:
	tweaks.clear(key)
	tweaks_changed.emit()


func render(build: Build, airframe: AirframeModel = null) -> void:
	_render_fit(airframe)

	_updating = true
	for row in AssemblyTweaks.CHOICE_ROWS:
		var choice_key: String = row["key"]
		var choices: Dictionary = AssemblyTweaks.mount_choices(build)[choice_key]
		var button: OptionButton = _mount_buttons[choice_key]
		var ids: Array[String] = []
		button.clear()
		for i in (choices["options"] as Array).size():
			ids.append(String(choices["options"][i]))
			button.add_item(String(choices["labels"][i]))
		_mount_ids[choice_key] = ids
		var in_force := tweaks.value_choice(choice_key, build)
		if ids.has(in_force):
			button.selected = ids.find(in_force)

	for row in AssemblyTweaks.ROWS:
		var key: String = row["key"]
		var limits: Dictionary = AssemblyTweaks.limits(build)[key]
		var slider: HSlider = _sliders[key]
		slider.min_value = limits["min"]
		slider.max_value = limits["max"]
		var current := tweaks.value_mm(key, build)
		slider.value = current
		var typed: DsStepper = _typed[key]
		typed.min_value = -1.0e9 if AssemblyTweaks.is_open_below(key) else float(limits["min"])
		typed.max_value = float(limits["max"])
		typed.value = current
		var note := tweaks.usual_note(key, build)
		_values[key].tooltip_text = note
		var form_row: FormRow = _rows[key]
		form_row.input.tooltip_text = note
		form_row.set_validation(note)
		form_row.set_state(not tweaks.has_override(key), tweaks.has_override(key), bool(row.get("estimated", false)))
		_values[key].text = "%.1f %s%s" % [current, String(row.get("unit", "mm")), "  (as built)" if not tweaks.has_override(key) else ""]
	_updating = false


## The three fit rows and any warning, straight from the airframe's own measurements. Signed and
## labelled in words rather than as a bare number: "+18 mm over" and "-28 mm clear" are the same
## measurement, and which of the two you are looking at is the whole point.
func _render_fit(airframe: AirframeModel) -> void:
	if airframe == null or airframe.battery_mesh == null:
		for row in FIT_ROWS:
			_fit_text[row["key"]] = "—"
		_rebuild_fit_table()
		_fit_warnings.visible = false
		return

	var overhang := airframe.battery_overhang_m()
	for key in ["fore_aft", "lateral"]:
		_fit_text[key] = _signed_mm(overhang[key], "over", "clear")
	_fit_text["prop_clearance"] = _signed_mm(-airframe.battery_prop_clearance_m(), "into disc", "clear")
	_rebuild_fit_table()

	var warnings := airframe.mount_warnings()
	warnings.append_array(airframe.battery_fit_warnings())
	warnings.append_array(airframe.component_fit_warnings())
	warnings.append_array(airframe.camera_view_warnings())
	_fit_warnings.show_warnings(warnings)
	if not _warnings_shown:
		_fit_warnings.visible = false


func fit_row_text(key: String) -> String:
	return String(_fit_text.get(key, ""))


## What one tweak row currently reads, in the panel's own words and formatting. Named accessor for
## `fit_row_text`'s reason — the panel's internals stay its own — and public because PW6's pack view
## shows this same value in the Power room, and the check that the two cannot diverge has to be able
## to ask both what they SAY rather than what they hold.
## The tag shown beside a row: "estimate" while it is still the build's own default, "" once the builder has set it.
func tweak_tag(key: String) -> String:
	var row: FormRow = _rows.get(key)
	return row.tag.word if row != null and row.tag.visible else ""


## True when the row shows "yours" (the builder has changed it).
func tweak_yours(key: String) -> bool:
	var row: FormRow = _rows.get(key)
	return row != null and row.yours_label.visible


func tweak_row_text(key: String) -> String:
	return (_values[key] as Label).text if _values.has(key) else ""


func set_warnings_visible(shown: bool) -> void:
	_warnings_shown = shown
	if not shown:
		_fit_warnings.visible = false


func warnings_shown() -> bool:
	return _warnings_shown


func fit_warning_text() -> String:
	return _fit_warnings.ordered_text() if _fit_warnings.visible else ""


static func _signed_mm(metres: float, over_word: String, clear_word: String) -> String:
	if metres > 0.0:
		return "%.0f mm %s" % [metres * 1000.0, over_word]
	return "%.0f mm %s" % [-metres * 1000.0, clear_word]


## Sets one row, and returns the value that actually landed: the asked-for value snapped to STEP_MM
## and held inside the slider's derived range, which is not necessarily what was asked for.
##
## THIS is the single path a change takes. The slider's own value_changed hands straight through to
## it rather than writing the model itself, deliberately — Godot's Range does not emit that signal
## for a value set from code (verified on 4.7.1), so a panel whose model was only ever updated from
## inside the signal would work under the mouse and do nothing when driven any other way, including
## from a test. One function, and the mouse is just one of its callers.
func set_tweak_mm(key: String, millimetres: float) -> float:
	var slider: HSlider = _sliders[key]
	# Past the slider's (usual) top is kept as typed; the floor holds unless the row is open below. The slider only SHOWS it.
	var applied := snappedf(millimetres, STEP_MM)
	if not AssemblyTweaks.is_open_below(key):
		applied = maxf(applied, slider.min_value)

	_updating = true
	slider.value = applied
	(_typed[key] as DsStepper).value = applied
	_updating = false

	tweaks.set_mm(key, applied)
	tweaks_changed.emit()
	return applied


## The mount ids currently in one dropdown, in order. Named accessor rather than tests reaching
## into the OptionButton, for the reason fit_row_text exists: the panel's internals stay its own.
func mount_options(key: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(_mount_ids.get(key, []))
	return out


## Sets one mount, and it is the single path a mount change takes — the dropdown's own
## item_selected hands straight through to it rather than writing the model itself. Same reasoning
## as set_tweak_mm: a panel whose model was only updated from inside a signal works under the mouse
## and does nothing when driven any other way, including from a test.
##
## A mount id this frame does not offer is recorded anyway rather than rejected. That is the
## unclamped-storage rule the shims already follow: a pack mounted underneath has to still be
## underneath when you come back from trying the build on a toothpick.
func set_mount(key: String, mount_id: String) -> void:
	var ids: Array = _mount_ids.get(key, [])
	if ids.has(mount_id):
		_updating = true
		(_mount_buttons[key] as OptionButton).selected = ids.find(mount_id)
		_updating = false

	tweaks.set_choice(key, mount_id)
	tweaks_changed.emit()


func _on_mount_selected(key: String, index: int) -> void:
	if _updating:
		return
	var ids: Array = _mount_ids.get(key, [])
	if index < 0 or index >= ids.size():
		return
	set_mount(key, String(ids[index]))


## The reset button, pressed.
func reset() -> void:
	tweaks.reset()
	tweaks_changed.emit()


func _on_slider_moved(key: String, millimetres: float) -> void:
	if _updating:
		return
	set_tweak_mm(key, millimetres)
