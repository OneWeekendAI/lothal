class_name ProjectsTrashView
extends PanelContainer
## "Recently deleted": the trashed drones and trashed custom parts, with Restore, Delete forever and
## Empty trash. Sits in the Projects screen where the table is, in the same monochrome.
##
## Selection is by key ("d:<file>" for a drone, "p:<index>" for a part); both lists share it so one
## Restore or Delete-forever button covers a mixed batch. Delete forever and Empty trash always ask
## first, and say it cannot be undone. Nothing here is on a timer.

signal back_requested
## Something was put back (a drone's new path); the screen re-reads its table.
signal restored(path: String)

const INK := ProjectsScreen.INK
const INK_MUTED := ProjectsScreen.INK_MUTED
const INK_FAINT := ProjectsScreen.INK_FAINT
const HAIRLINE := ProjectsScreen.HAIRLINE

var parts_path: String = CustomParts.SAVE_PATH
var selected: Dictionary = {}
var drones: Array = []
var parts: Array = []

var _rows: VBoxContainer
var _restore_btn: Button
var _forever_btn: Button
var _empty_btn: Button
var _summary: Label
var _confirm: ConfirmationDialog
var _pending_keys: Array = []
var _pending_all := false


func _init() -> void:
	add_theme_stylebox_override("panel", ProjectsScreen._plain_box(Color(1, 1, 1, 0.03), LothalTheme.RADIUS_PANEL))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(box)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	box.add_child(bar)
	var back := Button.new()
	back.name = "Back"
	back.text = "‹ Projects"
	ProjectsScreen._style_button(back, false)
	back.pressed.connect(func() -> void: back_requested.emit())
	bar.add_child(back)
	var title := Label.new()
	title.text = "RECENTLY DELETED"
	DsUi.quiet(title)
	title.add_theme_color_override("font_color", INK_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_restore_btn = _action("Restore", false, func() -> void: restore_selected())
	_forever_btn = _action("Delete forever", false, func() -> void: request_forever_selected())
	_empty_btn = _action("Empty trash", false, func() -> void: request_empty())
	for b in [_restore_btn, _forever_btn, _empty_btn]:
		bar.add_child(b)

	_summary = Label.new()
	DsUi.quiet(_summary)
	_summary.add_theme_color_override("font_color", INK_FAINT)
	box.add_child(_summary)
	var rule := ColorRect.new()
	rule.color = HAIRLINE
	rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(rule)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 0)
	scroll.add_child(_rows)

	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "Delete forever"
	_confirm.cancel_button_text = "Cancel"
	_confirm.confirmed.connect(_on_forever_confirmed)
	_confirm.canceled.connect(func() -> void: _pending_keys = []; _pending_all = false)
	ProjectsScreen._style_dialog(_confirm, "Delete forever")
	add_child(_confirm)


func _action(text: String, primary: bool, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	ProjectsScreen._style_button(b, primary)
	b.pressed.connect(on_press)
	return b


## Re-reads the trash folder and the parts file.
func refresh() -> void:
	drones = ProjectTrash.list()
	parts = PartsTrash.list(parts_path)
	var live := {}
	for k in _all_keys():
		live[k] = true
	for k in selected.keys():
		if not live.has(k):
			selected.erase(k)
	_render()


func _all_keys() -> Array:
	var keys: Array = []
	for d in drones:
		keys.append("d:%s" % d["file"])
	for p in parts:
		keys.append("p:%d" % int(p["index"]))
	return keys


func total() -> int:
	return drones.size() + parts.size()


func toggle(key: String) -> void:
	if selected.has(key):
		selected.erase(key)
	else:
		selected[key] = true
	_render()


func select_all() -> void:
	for k in _all_keys():
		selected[k] = true
	_render()


## Restores every selected item. Returns how many were put back.
func restore_selected() -> int:
	var n := _restore_keys(selected.keys())
	selected.clear()
	refresh()
	return n


func _trash_ctx() -> OpCtx:
	return OpCtx.for_file("", ProjectLibrary.root, parts_path, null, false)


func _restore_keys(keys: Array) -> int:
	var n := 0
	var part_indexes: Array = []
	for k in keys:
		var key := str(k)
		if key.begins_with("d:"):
			var result := Ops.run("restore_project", OpCtx.for_file("", ProjectLibrary.root, parts_path, null, false), {"file": key.substr(2)})
			if bool(result["ok"]):
				n += 1
				restored.emit(str(result["path"]))
		elif key.begins_with("p:"):
			part_indexes.append(int(key.substr(2)))
	# Highest index first: a restore removes its entry and shifts the ones after it down.
	part_indexes.sort()
	part_indexes.reverse()
	for i in part_indexes:
		if bool(Ops.run("restore_trashed_part", _trash_ctx(), {"index": i})["ok"]):
			n += 1
	return n


func restore_one(key: String) -> int:
	var n := _restore_keys([key])
	selected.erase(key)
	refresh()
	return n


## Asks before deleting the selection forever.
func request_forever_selected() -> void:
	request_forever(selected.keys())


func request_forever(keys: Array) -> void:
	if keys.is_empty():
		return
	_pending_keys = keys.duplicate()
	_pending_all = false
	_ask("Delete %s forever?\nThis can't be undone." % _describe(keys.size()))


func request_empty() -> void:
	if total() == 0:
		return
	_pending_keys = []
	_pending_all = true
	_ask("Empty the trash? %s will be deleted forever.\nThis can't be undone." % _describe(total()))


func _describe(n: int) -> String:
	return "%d item%s" % [n, "" if n == 1 else "s"]


func _ask(message: String) -> void:
	_confirm.dialog_text = message
	(_confirm.get_meta("message") as Label).text = message
	if _confirm.is_inside_tree():
		_confirm.popup_centered()
	else:
		_confirm.visible = true


func _on_forever_confirmed() -> void:
	if _pending_all:
		Ops.run("empty_trash", _trash_ctx(), {})
		Ops.run("empty_parts_trash", _trash_ctx(), {})
		selected.clear()
	else:
		var part_indexes: Array = []
		for k in _pending_keys:
			var key := str(k)
			if key.begins_with("d:"):
				Ops.run("purge_trashed", _trash_ctx(), {"file": key.substr(2)})
			elif key.begins_with("p:"):
				part_indexes.append(int(key.substr(2)))
			selected.erase(key)
		if not part_indexes.is_empty():
			Ops.run("purge_trashed_parts", _trash_ctx(), {"indexes": part_indexes})
	_pending_keys = []
	_pending_all = false
	refresh()


func _render() -> void:
	if _rows == null:
		return
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_summary.text = "Nothing is removed from your disk until you delete it forever." if total() > 0 \
		else "Nothing here. Deleted drones and parts wait here until you delete them forever."
	_restore_btn.text = "Restore %d" % selected.size() if selected.size() > 0 else "Restore"
	_forever_btn.text = "Delete %d forever" % selected.size() if selected.size() > 0 else "Delete forever"
	_restore_btn.disabled = selected.is_empty()
	_forever_btn.disabled = selected.is_empty()
	_empty_btn.disabled = total() == 0

	if not drones.is_empty():
		_rows.add_child(_heading("DRONES  %d" % drones.size()))
		for d in drones:
			_rows.add_child(_drone_row(d))
	if not parts.is_empty():
		_rows.add_child(_heading("PARTS  %d" % parts.size()))
		for p in parts:
			_rows.add_child(_part_row(p))


func _heading(text: String) -> Control:
	var l := Label.new()
	l.text = text
	DsUi.quiet(l)
	l.add_theme_color_override("font_color", INK_FAINT)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", LothalTheme.SPACE_3)
	m.add_theme_constant_override("margin_bottom", LothalTheme.SPACE_1)
	m.add_child(l)
	return m


func _drone_row(d: Dictionary) -> Control:
	var when := _when(int(d["deleted_at"]), bool(d["legacy"]))
	return _row("d:%s" % d["file"], str(d["name"]), _size(int(d["size_bytes"])), when)


func _part_row(p: Dictionary) -> Control:
	return _row("p:%d" % int(p["index"]), str(p["name"]), str(p["array_key"]), _when(int(p["deleted_at"]), false))


func _row(key: String, label_text: String, size_text: String, when: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	row.custom_minimum_size = Vector2(0, ProjectsScreen.ROW_HEIGHT)
	var check := ProjectsScreen.TickBox.new()
	check.name = "Check"
	check.button_pressed = selected.has(key)
	check.toggled.connect(func(_on: bool) -> void: toggle(key))
	row.add_child(check)
	var label := Label.new()
	label.text = label_text
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", INK)
	row.add_child(label)
	for pair in [[size_text, 72], [when, 150]]:
		var c := Label.new()
		c.text = pair[0]
		c.custom_minimum_size = Vector2(pair[1], 0)
		DsUi.readout(c)
		c.add_theme_color_override("font_color", INK_MUTED)
		row.add_child(c)
	var restore := _action("Restore", false, func() -> void: restore_one(key))
	restore.name = "RestoreOne"
	row.add_child(restore)
	var forever := _action("Delete forever", false, func() -> void: request_forever([key]))
	forever.name = "ForeverOne"
	row.add_child(forever)
	return row


static func _size(bytes: int) -> String:
	if bytes >= 1048576:
		return "%.1f MB" % (bytes / 1048576.0)
	return "%d KB" % maxi(1, roundi(bytes / 1024.0))


## "2026-12-02 14:03", with a "~" for a file trashed before dates were recorded (its last-edited time).
static func _when(unix: int, approx: bool) -> String:
	if unix <= 0:
		return "—"
	var local := unix + int(Time.get_time_zone_from_system()["bias"]) * 60
	var text := Time.get_datetime_string_from_unix_time(local, true).substr(0, 16)
	return ("~" + text) if approx else text
