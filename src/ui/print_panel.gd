class_name PrintPanel
extends PanelContainer
## The Printed room's one panel: how this drone's parts are printed, and the parts to print —
## printed-room slice PR0 (plans/2026-09-14-printed-room-plan.md).
##
## NO RAIL. There is nothing to shop for: printed parts are generated from the build (design §3), so
## the list lives on this panel beside the clearance that shapes every one of them, rather than on a
## left-hand rail that would look like a catalog.
##
## THE PANEL WRITES NOTHING, on CameraPanel's rule. The slider announces `clearance_edited` and each
## Export button announces `export_requested`; LabScreen owns the `printing` copy and the shell owns
## the files. What is shown is re-read on the next render, never taken from the slider.

signal clearance_edited(mm: float)
## The clearance row's Reset link: back to the default (no stored value).
signal clearance_reset
signal export_requested(part_id: String)
## An arm-guard setting moved under the mouse: `ArmGuard.FITTED` with a bool, or a length key in mm.
signal arm_guard_edited(key: String, value: Variant)
## A camera-mount setting moved: `CameraMount.FITTED` with a bool (PR19), or `PLATE_SPACING` in mm.
signal camera_mount_edited(key: String, value: Variant)
## An antenna-mount setting moved: `AntennaMount.FITTED` with a bool (PR20), or `STANDOFF_SPACING` or `STANDOFF_DIAMETER` in mm.
signal antenna_mount_edited(key: String, value: Variant)
## PR7: a "Printed before" finding's Keep or Reprint button, by part id.
signal divergence_kept(part_id: String)
## PR10: a GPS-mast setting moved: `GpsMast.FITTED` with a bool, or a length key in mm.
signal gps_mast_edited(key: String, value: Variant)
## PR11: a battery-pad setting moved: `BatteryPad.FITTED` with a bool, or a length key in mm.
signal battery_pad_edited(key: String, value: Variant)
signal divergence_reprint_requested(part_id: String)

## Label column of the rows here: the panel is narrow, so less than the 160 px of a page-wide form.
const ROW_LABEL_W := 110

var _slider: HSlider
var _typed: DsStepper                ## typed clearance, may go past the slider's usual top (amber)
var _gap_typed: Dictionary = {}      ## part id -> DsStepper for the camera-mount plate spacing
var _value: Label
var _hint: Label
var _parts: GridContainer
var _buttons: Dictionary = {}
var _fit_toggles: Dictionary = {}
var _before: VBoxContainer
var _divergence_buttons: Dictionary = {}
var _rows: Array = []
var _updating := false
## The column of rows, kept so its natural height can be measured.
var _root: VBoxContainer
## Lab dock (lab dock design §3): "" for the whole room, or the one part whose page this is — the
## sheet then shows only that part's line and its own "Printed before" buttons, and drops the
## panel's explanatory sentences (the page's drawing and numbers say them).
var _dock_part := ""
var _title: Label
var _intro: Label
var _parts_title: Control
var _before_title: Label
var _clearance_row: FormRow
## part id → its line (VBox) in `_parts`.
var _lines: Dictionary = {}
## part id → [message Label, button row] in `_before`.
var _before_entries: Dictionary = {}


## Lays the page out for a host this wide: the printed parts side by side from the two-column width, one column below it. The
## host calls it on every resize (a Control's `resized` does not fire outside the tree, so the decision is a plain predicate).
func apply_width(width: float) -> void:
	var wide := ArmsDetails.two_columns_for(width)
	_parts.columns = 2 if wide else 1
	size_flags_horizontal = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_BEGIN


func part_columns() -> int:
	return _parts.columns


## How tall the panel's rows are, unscrolled.
func content_height() -> float:
	return _root.get_combined_minimum_size().y


func _init() -> void:
	custom_minimum_size = Vector2(316, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root = root
	# Scrolls, on TunePanel's pattern: one row per printed part, each with its note and sliders, is
	# taller than a laptop window. Without the ScrollContainer the rows' whole height becomes this
	# panel's MINIMUM height, which beats the inspector's bottom offset, so the column grew past
	# BOTTOM_KEEPOUT, ran under the Lab / Sim / Rooms dock and off the window. Vertical only.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	AssemblyPanel._padded(scroll).add_child(root)

	# T2 heading (sentence case) with the room's one-line lead; T7 row for the one printer setting.
	var heading := SectionHeading.new("Printed parts",
		"Parts this drone needs printed, generated from what is fitted. Saved with this drone, not across drones.", false)
	root.add_child(heading)
	_title = heading.title_label
	_intro = heading.lead_label

	# The slider is the range model only (it drew no track and no range; one control per value, T7). `_typed` is the input.
	_slider = HSlider.new()
	_slider.min_value = PrintSettings.MIN_CLEARANCE_MM
	_slider.max_value = PrintSettings.MAX_CLEARANCE_MM
	_slider.step = PrintSettings.CLEARANCE_STEP_MM
	_slider.value_changed.connect(_on_slider_moved)
	_typed = DsStepper.new(PrintSettings.MIN_CLEARANCE_MM, PrintSettings.MAX_CLEARANCE_MM, PrintSettings.CLEARANCE_STEP_MM)
	_typed.name = "TypedClearance"
	_typed.allow_greater = true
	_typed.value_changed.connect(func(v: float) -> void:
		if not _updating:
			clearance_edited.emit(v))
	_clearance_row = FormRow.new("Fit clearance", _input_with_unit(_typed, "mm"), PrintSettings.CLEARANCE_HINT, ROW_LABEL_W)
	_clearance_row.reset_pressed.connect(func() -> void: clearance_reset.emit())
	root.add_child(_clearance_row)
	_hint = _clearance_row.help_label
	_value = Label.new()   # the row's text seam (`clearance_row_text`), never shown

	var parts_heading := SectionHeading.new("Parts to print")
	root.add_child(parts_heading)
	_parts_title = parts_heading

	_parts = GridContainer.new()
	_parts.columns = 1
	_parts.add_theme_constant_override("h_separation", LothalTheme.SPACE_6)
	_parts.add_theme_constant_override("v_separation", LothalTheme.SPACE_4)
	root.add_child(_parts)

	_before = VBoxContainer.new()
	_before.visible = false
	root.add_child(_before)


func render(build: Build, printing: Dictionary) -> void:
	_updating = true
	_slider.value = PrintSettings.clearance_mm(printing)
	_typed.value = PrintSettings.clearance_mm(printing)
	_updating = false
	_value.text = PrintSettings.clearance_row_text(printing)
	var overridden := PrintSettings.has_clearance_override(printing)
	_clearance_row.set_state(not overridden, overridden)

	for child in _parts.get_children():
		_parts.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_fit_toggles.clear()
	_gap_typed.clear()
	_lines.clear()
	_rows = PrintedParts.for_build(build)

	if _rows.is_empty():
		var empty := Tpl.text("Nothing on this build is printed yet.")
		_parts.add_child(empty)
		_apply_dock_part()
		return

	for row in _rows:
		var line := VBoxContainer.new()
		line.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var name_label := Tpl.text(String(row["label"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.custom_minimum_size = Vector2(280, 0)
		line.add_child(name_label)
		var row_facts: Array = row.get("facts", [])
		if row_facts.is_empty():
			var note_label := Tpl.text(String(row["note"]), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
			note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			note_label.custom_minimum_size = Vector2(280, 0)
			line.add_child(note_label)
		else:
			# The figures are a table with a source tag each (a guess is an estimate), never "(guess)" inside a sentence.
			var table := FactTable.new()
			for f in row_facts:
				table.add_fact(String(f["label"]), String(f["value"]), String(f["unit"]), String(f["tag"]))
			line.add_child(table)
			if String(row.get("summary", "")) != "":
				var summary := Tpl.text(String(row["summary"]), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
				summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				summary.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
				summary.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				line.add_child(summary)
		var id := String(row["id"])
		if bool(row.get("fittable", false)) and id == PrintedParts.ARM_GUARD:
			var fit := CheckBox.new()
			fit.text = "Fitted — count their weight"
			fit.button_pressed = bool(row["fitted"])
			fit.toggled.connect(func(on: bool) -> void: arm_guard_edited.emit(ArmGuard.FITTED, on))
			line.add_child(fit)
			_fit_toggles[id] = fit
		if bool(row.get("fittable", false)) and id == PrintedParts.GPS_MAST:
			var mast_fit := CheckBox.new()
			mast_fit.text = "Fitted — count its weight"
			mast_fit.button_pressed = bool(row["fitted"])
			mast_fit.toggled.connect(func(on: bool) -> void: gps_mast_edited.emit(GpsMast.FITTED, on))
			line.add_child(mast_fit)
			_fit_toggles[id] = mast_fit
		if bool(row.get("fittable", false)) and id == PrintedParts.BATTERY_PAD:
			var pad_fit := CheckBox.new()
			pad_fit.text = "Fitted — count its weight"
			pad_fit.button_pressed = bool(row["fitted"])
			pad_fit.toggled.connect(func(on: bool) -> void: battery_pad_edited.emit(BatteryPad.FITTED, on))
			line.add_child(pad_fit)
			_fit_toggles[id] = pad_fit
		if bool(row.get("fittable", false)) and id == PrintedParts.CAMERA_MOUNT:
			var cheek_fit := CheckBox.new()
			cheek_fit.text = "Fitted — draw them (no weight of their own)"
			cheek_fit.button_pressed = bool(row["fitted"])
			cheek_fit.toggled.connect(func(on: bool) -> void: camera_mount_edited.emit(CameraMount.FITTED, on))
			line.add_child(cheek_fit)
			_fit_toggles[id] = cheek_fit
		if id == PrintedParts.CAMERA_MOUNT and row.has("plate_spacing_mm"):
			var gap_typed := DsStepper.new(CameraMount.MIN_PLATE_SPACING_MM, CameraMount.MAX_PLATE_SPACING_MM, 0.5)
			gap_typed.name = "TypedPlateSpacing"
			gap_typed.allow_greater = true
			gap_typed.value = float(row["plate_spacing_mm"])
			gap_typed.tooltip_text = CameraMount.PLATE_SPACING_HINT
			gap_typed.value_changed.connect(func(mm: float) -> void:
				camera_mount_edited.emit(CameraMount.PLATE_SPACING, mm))
			var gap_row := FormRow.new("Plate spacing", _input_with_unit(gap_typed, "mm"), CameraMount.PLATE_SPACING_HINT, ROW_LABEL_W)
			_tag_setting(gap_row, bool(row.get("plate_spacing_guessed", true)))
			line.add_child(gap_row)
			_gap_typed[id] = gap_typed
		if bool(row.get("fittable", false)) and id == PrintedParts.ANTENNA_MOUNT:
			var tube_fit := CheckBox.new()
			tube_fit.text = "Fitted — draw it (no weight of its own)"
			tube_fit.button_pressed = bool(row["fitted"])
			tube_fit.toggled.connect(func(on: bool) -> void: antenna_mount_edited.emit(AntennaMount.FITTED, on))
			line.add_child(tube_fit)
			_fit_toggles[id] = tube_fit
		if id == PrintedParts.ANTENNA_MOUNT and row.has("standoff_spacing_mm"):
			for setting in [
					[AntennaMount.STANDOFF_SPACING, AntennaMount.MIN_STANDOFF_SPACING_MM,
						AntennaMount.MAX_STANDOFF_SPACING_MM, "standoff_spacing_mm", AntennaMount.STANDOFF_SPACING_HINT],
					[AntennaMount.STANDOFF_DIAMETER, AntennaMount.MIN_STANDOFF_DIAMETER_MM,
						AntennaMount.MAX_STANDOFF_DIAMETER_MM, "standoff_diameter_mm", AntennaMount.STANDOFF_DIAMETER_HINT]]:
				var key: String = setting[0]
				var field := DsStepper.new(float(setting[1]), float(setting[2]), 0.5)
				field.name = "Typed_" + key
				field.allow_greater = true
				field.value = float(row[setting[3]])
				field.tooltip_text = String(setting[4])
				field.value_changed.connect(func(mm: float) -> void: antenna_mount_edited.emit(key, mm))
				var label := "Standoff spacing" if key == AntennaMount.STANDOFF_SPACING else "Standoff diameter"
				var setting_row := FormRow.new(label, _input_with_unit(field, "mm"), String(setting[4]), ROW_LABEL_W)
				_tag_setting(setting_row, bool(row.get("standoff_spacing_guessed" if key == AntennaMount.STANDOFF_SPACING else "standoff_diameter_guessed", true)))
				line.add_child(setting_row)
		var button := DsUi.button("Export STL…")
		button.disabled = not bool(row["exportable"])
		button.pressed.connect(func() -> void: export_requested.emit(id))
		line.add_child(button)
		_parts.add_child(line)
		_buttons[id] = button
		_lines[id] = line
	_apply_dock_part()


## The "Printed before" list (PR7): one line per divergence the shell found on open, each with Keep and
## Reprint. Separate from `render`, which runs on every selection change; findings change only when the
## shell checks again.
func set_divergence(findings: Array) -> void:
	for child in _before.get_children():
		_before.remove_child(child)
		child.queue_free()
	_divergence_buttons.clear()
	_before_entries.clear()
	_before.visible = not findings.is_empty()
	if findings.is_empty():
		_apply_dock_part()
		return
	var title := Tpl.text("Printed before — differs from today", LothalTheme.FONT_SIZE_SUBTITLE, LothalTheme.TEXT_MAIN)
	_before.add_child(title)
	_before_title = title
	for finding in findings:
		var part := String(finding["part"])
		var message := Tpl.text(String(finding["message"]))
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.custom_minimum_size = Vector2(280, 0)
		_before.add_child(message)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var keep := DsUi.button("Keep the printed one")
		keep.pressed.connect(func() -> void: divergence_kept.emit(part))
		row.add_child(keep)
		var reprint := DsUi.button("Reprint")
		reprint.disabled = String(finding["kind"]) == "gone"
		reprint.pressed.connect(func() -> void: divergence_reprint_requested.emit(part))
		row.add_child(reprint)
		_before.add_child(row)
		_divergence_buttons["%s|keep" % part] = keep
		_divergence_buttons["%s|reprint" % part] = reprint
		_before_entries[part] = [message, row]
	_apply_dock_part()


## Cuts the panel to one part's page (lab dock design §3: each page shows only its own item): its
## line — note, settings and Export — the clearance that shapes it, and its own Keep / Reprint.
## The finding's sentence goes too: the page lists it behind Why?. "" puts the whole room back.
func set_dock_part(part_id: String) -> void:
	_dock_part = part_id
	_apply_dock_part()


func _apply_dock_part() -> void:
	var whole := _dock_part == ""
	_intro.visible = whole
	_hint.visible = whole
	_parts_title.visible = whole
	_title.text = "Printed parts"
	for id in _lines:
		(_lines[id] as Control).visible = whole or id == _dock_part
		if id == _dock_part:
			for row in _rows:
				if String(row["id"]) == id:
					_title.text = String(row["label"]).split(" — ")[0]
	var own_finding := false
	for part in _before_entries:
		var mine: bool = part == _dock_part
		own_finding = own_finding or mine
		(_before_entries[part][0] as Control).visible = whole
		(_before_entries[part][1] as Control).visible = whole or mine
	if _before_title != null and is_instance_valid(_before_title):
		_before_title.text = "Printed before — differs from today" if whole \
			else "Printed before — keep it, or reprint?"
	_before.visible = not _before_entries.is_empty() and (whole or own_finding)


## Which part's lines are showing, in order, for tests.
func shown_parts() -> Array:
	var out: Array = []
	for row in _rows:
		var id := String(row["id"])
		if _lines.has(id) and (_lines[id] as Control).visible:
			out.append(id)
	return out


## The panel's explanatory sentences (the room's intro, the clearance hint) are showing.
func prose_visible() -> bool:
	return _intro.visible or _hint.visible


## The "Printed before" block, and one part's sentence in it, are showing. For tests.
func before_visible() -> bool:
	return _before.visible


func finding_text_visible(part_id: String) -> bool:
	return _before_entries.has(part_id) and (_before_entries[part_id][0] as Control).is_visible_in_tree()


## A "Printed before" button, `which` = "keep" or "reprint", or null. For tests.
func divergence_button(part_id: String, which: String) -> Button:
	return _divergence_buttons.get("%s|%s" % [part_id, which], null)


func clearance_row_text() -> String:
	return _value.text


func hint_text() -> String:
	return _hint.text


func slider_range() -> Vector2:
	return Vector2(_slider.min_value, _slider.max_value)


## The rows rendered last, as PrintedParts gave them.
func rows() -> Array:
	return _rows


## The Export button for one part, or null when the part is not listed. For tests.
func export_button(part_id: String) -> Button:
	return _buttons.get(part_id, null)


## The fitted toggle for one part, or null. For tests.
func fit_toggle(part_id: String) -> CheckBox:
	return _fit_toggles.get(part_id, null)


## The note printed under one part, or "" when it is not listed. For tests.
func row_note(part_id: String) -> String:
	for row in _rows:
		if String(row["id"]) == part_id:
			return String(row["note"])
	return ""


## A setting still at its guessed default carries the estimate tag; one the builder has set says "yours".
static func _tag_setting(row: FormRow, guessed: bool) -> void:
	row.tag.visible = guessed
	row.yours_label.visible = not guessed


## A stepper with its unit beside it, as one input for a FormRow.
static func _input_with_unit(stepper: Control, unit: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	box.add_child(stepper)
	box.add_child(Tpl.text(unit))
	return box


func _on_slider_moved(mm: float) -> void:
	if _updating:
		return
	clearance_edited.emit(mm)
