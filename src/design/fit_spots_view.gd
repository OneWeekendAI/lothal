class_name FitSpotsView
extends PanelContainer
## The small panel over the 3D view while the blocked spots are marked on the frame: a line of counts, then every spot that is not clear (blocked first,
## then close, then not calculable), one button each. Pressing one says which; the 3D view then looks at it. Nothing is worked out here: the rows are
## `FitSpace.report`'s own.

signal spot_picked(index: int)
signal closed
signal back_pressed

const WIDTH := 320.0
const CLASH_COL := Color(0.92, 0.22, 0.22)
const CLOSE_COL := Color(0.96, 0.66, 0.18)
const GREY_COL := Color(0.6, 0.62, 0.66)
const ORDER := ["clash", "close", "grey"]

## A test seam (tests/test_fit_spots_view.gd): names one deliberately wrong behaviour of the screen. Always "" in the app.
##   "clip_text" rows clip their title; "back_hidden" hides the Back button; "panel_full_width" docks the panel across the whole window;
##   "keep_sheet" leaves the frame sheet over the 3D view; "x8_spot_only" focuses on the spot alone, not keeping the frame in view;
##   "default_unframed" skips fitting the whole frame at the default view; "callout_under_panel" lets callouts sit under the panel.
static var plant := ""

var entries: Array[Button] = []
var items: Array = []   ## the non-clear rows, in the order the entries show them
var counts_label: Label
var close_button: Button
var back_button: Button


static func colour_of(state: String) -> Color:
	match state:
		"clash":
			return CLASH_COL
		"close":
			return CLOSE_COL
	return GREY_COL


## The rows a panel (and the markers) show: everything not clear, ordered clash, close, grey; the report's own order inside a state.
##
## Grey rows that say exactly the same thing (same title and text: the X8's 24 "screw (M3 unknown head): key size not sourced") are one row,
## "24 screws: not sourced — M3 unknown head, key size not sourced", whose other places ride in `more_at` (and their heights in `more_z`), so
## every ring is still drawn. Red and amber rows are never merged: each carries its own figure.
static func spots_of(report: Dictionary) -> Array:
	var out: Array = []
	for state in ORDER:
		var groups := {}
		for it in report.get("items", []):
			if str(it["state"]) != state:
				continue
			var key := "%s\n%s" % [str(it["title"]), str(it["text"])]
			if state == "grey" and plant != "grey_not_grouped" and groups.has(key):
				(groups[key] as Array).append(it)
				continue
			groups[key] = [it]
			out.append(it)
		for k in out.size():
			var first: Dictionary = out[k]
			var key := "%s\n%s" % [str(first["title"]), str(first["text"])]
			if str(first["state"]) == state and groups.has(key) and (groups[key] as Array).size() > 1 and (groups[key] as Array)[0] == first:
				out[k] = _grouped(groups[key])
	return out


static func _grouped(rows: Array) -> Dictionary:
	var first: Dictionary = rows[0]
	var g := first.duplicate(true)
	var vals: Dictionary = (g.get("values", {}) as Dictionary).duplicate(true)
	var more: Array = (vals.get("more_at", []) as Array).duplicate()
	var more_z: Array = []
	for _m in more:
		more_z.append(float(first.get("z_mm", 0.0)))
	for i in range(1, rows.size()):
		var r: Dictionary = rows[i]
		more.append(r["at_mm"])
		more_z.append(float(r.get("z_mm", 0.0)))
		for extra in (r.get("values", {}) as Dictionary).get("more_at", []):
			more.append(extra)
			more_z.append(float(r.get("z_mm", 0.0)))
	vals["more_at"] = more
	vals["more_z"] = more_z
	vals["count"] = rows.size()
	g["values"] = vals
	g["id"] = "%s_x%d" % [str(first["id"]), rows.size()]
	g["title"] = group_title(str(first["title"]), rows.size())
	return g


## "screw (M3 unknown head): key size not sourced" x 24 -> "24 screws: not sourced — M3 unknown head, key size not sourced".
static func group_title(title: String, n: int) -> String:
	var head := title.get_slice(":", 0).strip_edges()
	var reason := title.substr(head.length() + 1).strip_edges() if title.contains(":") else ""
	var noun := head
	var detail := ""
	var open := head.find(" (")
	if open >= 0 and head.ends_with(")"):
		noun = head.left(open)
		detail = head.substr(open + 2, head.length() - open - 3)
	var why := ", ".join(PackedStringArray([detail, reason].filter(func(x: String) -> bool: return x != "")))
	return "%d %ss: not sourced%s" % [n, noun, " — " + why if why != "" else ""]


static func counts_text(counts: Dictionary) -> String:
	var parts: Array[String] = []
	for pair in [["clash", "blocked"], ["close", "close"], ["grey", "not calculable"], ["clear", "clear"]]:
		parts.append("%d %s" % [int(counts.get(pair[0], 0)), pair[1]])
	return ", ".join(parts)


func _init() -> void:
	name = "FitSpotsView"
	theme = LothalTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", DsUi.panel_style())
	custom_minimum_size = Vector2(WIDTH, 0)


func show_report(report: Dictionary) -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	entries.clear()
	items = spots_of(report)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(Tpl.text("Fit and space", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	counts_label = Tpl.text(counts_text(report.get("counts", {})), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	counts_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counts_label.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	box.add_child(counts_label)
	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDTH - 28.0, minf(40.0 * maxf(items.size(), 1.0), 240.0))
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	if items.is_empty():
		list.add_child(Tpl.text("Nothing blocked or close.", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED))
	for i in items.size():
		var it: Dictionary = items[i]
		var col := colour_of(str(it["state"]))
		var b := Button.new()
		b.name = "Spot%d" % i
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = plant == "clip_text"
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.text = "\u25CF  " + Tpl.user_text(str(it["title"]))
		b.tooltip_text = Tpl.user_text(str(it["text"]))
		b.custom_minimum_size = Vector2(WIDTH - 44.0, 0)
		b.set_meta("colour", col)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, col)
		b.pressed.connect(func() -> void: spot_picked.emit(i))
		list.add_child(b)
		entries.append(b)
	back_button = Button.new()
	back_button.name = "BackToFit"
	back_button.text = "Back to Fit sheet"
	back_button.visible = plant != "back_hidden"
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	box.add_child(back_button)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "Close"
	close_button.pressed.connect(func() -> void: closed.emit())
	box.add_child(close_button)
