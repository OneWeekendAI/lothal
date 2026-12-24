class_name ProtectionView
extends PanelContainer
## The protection checklist (frame work item 13), docked beside the 3D layout: a line of counts, then the four groups. A MODELLED row is a button
## in its state's colour (pass, look, fail, grey) carrying its figure and tag; pressing it says which, and the 3D view marks and looks at the
## spot. A CHECKLIST row is a tick box the builder ticks, saved in the design file; one with no source is grey. Nothing is worked out here:
## the rows are `ElectronicsProtection.report`'s own.

signal check_picked(index: int)
signal tick_changed(id: String, ticked: bool)
## The builder moved `part` ("antenna" or "vtx") to `offset` (aft mm, up mm) from where the class model draws it.
signal offset_changed(part: String, offset: Vector2)
signal closed

const WIDTH := 380.0
const PASS_COL := Color(0.36, 0.78, 0.47)
const LOOK_COL := Color(0.96, 0.66, 0.18)
const FAIL_COL := Color(0.92, 0.22, 0.22)
const GREY_COL := Color(0.6, 0.62, 0.66)
const STATE_WORDS := {"pass": "pass", "look": "look", "fail": "fail", "grey": "not calculable"}

## A test seam (tests/test_electronics_protection.gd): one deliberately wrong behaviour of the screen. Always "" in the app.
##   "grey_item_coloured" draws an unsourced checklist item like a sourced one; "tag_dropped" leaves the tag off a modelled row;
##   "rebuild_on_step" rebuilds the whole panel on every report, as it did before frame-fix-13c.
static var plant := ""

var checks: Array = []          ## the modelled rows, in the order their buttons show
var check_buttons: Array[Button] = []
var item_boxes: Array[CheckBox] = []
var offset_steppers := {}       ## "antenna_aft", "antenna_up", "vtx_aft", "vtx_up" -> DsStepper
const OFFSET_LIMIT_MM := 200.0
var counts_label: Label
var close_button: Button
var max_height := 600.0
var rows_scroll: ScrollContainer
## How many times the panel was built from scratch. A report with the same rows (a stepper step, a tick) updates them in place instead,
## so keyboard focus, the list's scroll and a button under the pointer survive it.
var builds := 0
var _shape: Array = []


static func colour_of(state: String) -> Color:
	match state:
		"pass":
			return PASS_COL
		"look":
			return LOOK_COL
		"fail":
			return FAIL_COL
	return GREY_COL


static func counts_text(counts: Dictionary) -> String:
	return "%d fail, %d look, %d pass, %d not calculable; %d of %d checklist items ticked" % [int(counts.get("fail", 0)), int(counts.get("look", 0)),
		int(counts.get("pass", 0)), int(counts.get("grey", 0)), int(counts.get("ticked", 0)), int(counts.get("items", 0))]


## The words on a modelled row's button: its title (which carries the figure), then its tag.
static func check_text(row: Dictionary) -> String:
	var tag := "" if plant == "tag_dropped" else "  [%s]" % str(row.get("tag", ""))
	return "\u25CF  " + Tpl.user_text(str(row["title"])) + tag


func _init() -> void:
	name = "ProtectionView"
	theme = LothalTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", DsUi.panel_style())
	custom_minimum_size = Vector2(WIDTH, 0)


static func _shape_of(report: Dictionary) -> Array:
	var out: Array = [str(report.get("reason", ""))]
	for r in report.get("rows", []):
		out.append(str(r["kind"]) + ":" + str(r["id"]))
	return out


func show_report(report: Dictionary) -> void:
	var shape := _shape_of(report)
	if shape == _shape and get_child_count() > 0 and plant != "rebuild_on_step":
		_update_in_place(report)
		return
	_shape = shape
	builds += 1
	for c in get_children():
		remove_child(c)
		c.free()
	checks.clear()
	check_buttons.clear()
	item_boxes.clear()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(Tpl.text("Protecting electronics", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	counts_label = Tpl.text(counts_text(report.get("counts", {})), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	counts_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counts_label.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	box.add_child(counts_label)
	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.name = "Rows"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDTH - 28.0, maxf(160.0, max_height - 150.0))
	box.add_child(scroll)
	rows_scroll = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	var rows: Array = report.get("rows", [])
	if rows.is_empty():
		list.add_child(Tpl.text(Tpl.user_text(str(report.get("reason", "Nothing to check."))), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	_add_offsets(list, report.get("offsets", {}))
	for group in ElectronicsProtection.GROUPS:
		var heading := Tpl.text(str(group).capitalize(), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
		list.add_child(heading)
		for r in rows:
			if str(r["group"]) != group:
				continue
			if str(r["kind"]) == ElectronicsProtection.KIND_CHECK:
				var i := checks.size()
				checks.append(r)
				var col := colour_of(str(r["state"]))
				var b := Button.new()
				b.name = "Check%d" % i
				b.flat = true
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.text = check_text(r)
				b.tooltip_text = Tpl.user_text(str(r["text"]))
				b.custom_minimum_size = Vector2(WIDTH - 44.0, 0)
				b.set_meta("colour", col)
				b.set_meta("state", str(r["state"]))
				for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
					b.add_theme_color_override(k, col)
				b.pressed.connect(func() -> void: check_picked.emit(i))
				list.add_child(b)
				check_buttons.append(b)
			else:
				var cb := CheckBox.new()
				cb.name = "Item_" + str(r["id"])
				cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				cb.text = Tpl.user_text(str(r["title"])) + ("" if str(r["state"]) == ElectronicsProtection.STATE_ITEM else "  [not sourced]")
				cb.tooltip_text = Tpl.user_text(str(r["text"]))
				cb.custom_minimum_size = Vector2(WIDTH - 44.0, 0)
				cb.set_pressed_no_signal(bool(r.get("ticked", false)))
				var grey := str(r["state"]) == ElectronicsProtection.STATE_GREY and plant != "grey_item_coloured"
				var col2 := GREY_COL if grey else LothalTheme.TEXT_MAIN
				cb.set_meta("colour", col2)
				cb.set_meta("item_id", str(r["id"]))
				for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
					cb.add_theme_color_override(k, col2)
				var id := str(r["id"])
				cb.toggled.connect(func(on: bool) -> void: tick_changed.emit(id, on))
				list.add_child(cb)
				item_boxes.append(cb)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "Close"
	close_button.pressed.connect(func() -> void: closed.emit())
	box.add_child(close_button)


## The same rows with new figures: each button's words, colour and state, each box's tick, the counts and the steppers, set on the nodes
## already there.
func _update_in_place(report: Dictionary) -> void:
	counts_label.text = counts_text(report.get("counts", {}))
	var ci := 0
	var ii := 0
	for r in report.get("rows", []):
		if str(r["kind"]) == ElectronicsProtection.KIND_CHECK:
			checks[ci] = r
			var b := check_buttons[ci]
			var col := colour_of(str(r["state"]))
			b.text = check_text(r)
			b.tooltip_text = Tpl.user_text(str(r["text"]))
			b.set_meta("colour", col)
			b.set_meta("state", str(r["state"]))
			for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(k, col)
			ci += 1
		else:
			var cb := item_boxes[ii]
			if cb.button_pressed != bool(r.get("ticked", false)):
				cb.set_pressed_no_signal(bool(r.get("ticked", false)))
			ii += 1
	var offsets: Dictionary = report.get("offsets", {})
	for part in DesignSession.PROTECTION_PARTS:
		var at: Vector2 = offsets.get(part, Vector2.ZERO)
		for axis in ["aft", "up"]:
			var st: DsStepper = offset_steppers.get("%s_%s" % [part, axis])
			var want := at.x if axis == "aft" else at.y
			if st != null and not is_equal_approx(st.value, want):
				st.set_value_no_signal(want)


## Fore/aft and height for the antenna and the VTX: the only parts these checks place, so the only ones moved here. Two steppers a part.
func _add_offsets(list: VBoxContainer, offsets: Dictionary) -> void:
	offset_steppers.clear()
	var head := Tpl.text("Move parts (mm from where they are drawn; + is aft, + is up)", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MAIN)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size = Vector2(WIDTH - 44.0, 0)
	list.add_child(head)
	for part in DesignSession.PROTECTION_PARTS:
		var at: Vector2 = offsets.get(part, Vector2.ZERO)
		for axis in ["aft", "up"]:
			var row := HBoxContainer.new()
			row.name = "Move_%s_%s" % [part, axis]
			row.add_theme_constant_override("separation", 6)
			var lab := Tpl.text("%s %s" % ["Antenna" if part == "antenna" else "VTX", axis], LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
			lab.custom_minimum_size = Vector2(110, 0)
			row.add_child(lab)
			var st := DsStepper.new(-OFFSET_LIMIT_MM, OFFSET_LIMIT_MM, 1.0)
			st.name = "%s_%s" % [part, axis]
			st.hold_repeat = true
			st.set_value_no_signal(at.x if axis == "aft" else at.y)
			var p: String = part
			st.value_changed.connect(func(_v: float) -> void: offset_changed.emit(p, offset_of(p)))
			row.add_child(st)
			offset_steppers["%s_%s" % [part, axis]] = st
			list.add_child(row)


## The offset the steppers show for `part`.
func offset_of(part: String) -> Vector2:
	var a: DsStepper = offset_steppers.get(part + "_aft")
	var u: DsStepper = offset_steppers.get(part + "_up")
	return Vector2(a.value if a != null else 0.0, u.value if u != null else 0.0)


## Sizes the rows' scroll so the whole panel is `h` tall (never under 80 px of rows): the header, counts and Close keep their own height.
func fit_to(h: float) -> void:
	if rows_scroll == null:
		return
	rows_scroll.custom_minimum_size.y = 0.0
	var rest := get_combined_minimum_size().y
	rows_scroll.custom_minimum_size.y = maxf(80.0, h - rest)
