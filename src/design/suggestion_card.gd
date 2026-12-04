class_name SuggestionCard
extends VBoxContainer
## The Design Space's suggestions, as a small card in the inspector: at most three rows, each ONE line of explanation
## with real numbers and a "Make it work" button. The button does not apply: it first shows a PREVIEW (the part it
## changes and the figures before -> after) and applies only on "Apply". Applying goes through `Suggestions.apply`
## (PartEdit), so Undo takes it back in one step. Nothing here ever blocks a part choice.
##
## Two ways in. `auto` (a warning was opened) computes at once; otherwise the card shows a single "Suggest" button and
## computes when asked (a part was selected: a click on a part must stay instant).
##
## All logic lives in `Suggestions`; this class only draws it and forwards the clicks. Node names are stable for tests:
## "Ask", "Row<i>", "MakeItWork<i>", "Apply", "Back", "Undo".

signal applied(result: Dictionary)

const WIDTH := 300.0

var space: DesignSpace
var opts: Dictionary
var result: Dictionary = {}
var preview_item: Dictionary = {}
var note := ""
var computed := false
var last_apply: Dictionary = {}


func _init(p_space: DesignSpace, p_opts: Dictionary, auto: bool, p_note := "") -> void:
	name = "Suggestions"
	space = p_space
	opts = p_opts
	note = p_note
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	if opts.get("note_only", false):
		_clear()
		_add_note()
	elif auto:
		compute()
	else:
		_draw_ask()


func compute() -> void:
	result = space.suggestions(opts)
	computed = true
	preview_item = {}
	_draw_list()


## The rows shown, as text (tests, screenshots).
func row_texts() -> Array:
	var out: Array = []
	for item in result.get("items", []):
		out.append(String(item["text"]))
	return out


## The "Make it work" press on row `i`: shows the preview, changes nothing.
func make_it_work(i: int) -> bool:
	var items: Array = result.get("items", [])
	if i < 0 or i >= items.size():
		return false
	preview_item = items[i]
	_draw_preview()
	return true


func back() -> void:
	preview_item = {}
	_draw_list()


## The "Apply" press: makes the previewed suggestion. {ok, reason, ...} as Suggestions.apply.
func confirm() -> Dictionary:
	if preview_item.is_empty():
		return {"ok": false, "reason": "Nothing to apply."}
	var item := preview_item
	# The card is rebuilt by the change itself (the inspector refills), so the note travels through the space.
	space.suggestion_note = "Done: %s" % String(item["title"])
	var ran := Ops.run("apply_suggestion", space.op_ctx(), {"suggestion": String(item["id"])})   # the op the MCP tool runs
	var done: Dictionary = ran.get("_done", {"ok": false, "reason": String(ran.get("error", ""))})
	last_apply = done
	if not done["ok"]:
		space.suggestion_note = ""
		note = String(done["reason"])
		preview_item = {}
		if is_inside_tree():
			_draw_list()
		return done
	applied.emit(done)
	return done


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()


func _heading(text: String) -> void:
	add_child(DsUi.section(text))


func _draw_ask() -> void:
	_clear()
	if note != "":
		_add_note()
	var ask := DsUi.button("Suggest")
	ask.name = "Ask"
	ask.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ask.pressed.connect(compute)
	add_child(ask)


func _add_note() -> void:
	var row := HBoxContainer.new()
	row.name = "Note"
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := DsUi.label(note, DsUi.INK)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	if space.session.can_undo():
		var undo := DsUi.button("Undo")
		undo.name = "Undo"
		undo.pressed.connect(func(): space.undo())
		row.add_child(undo)
	add_child(row)


func _draw_list() -> void:
	_clear()
	if note != "":
		_add_note()
		note = ""
	var items: Array = result.get("items", [])
	if items.is_empty():
		add_child(DsUi.label(String(result.get("note", "Nothing better found.")), DsUi.INK_MUTED))
		return
	_heading("Suggestions")
	for i in items.size():
		var item: Dictionary = items[i]
		var row := VBoxContainer.new()
		row.name = "Row%d" % i
		row.add_theme_constant_override("separation", 2)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := DsUi.label(String(item["text"]), DsUi.INK)
		l.name = "Text"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(WIDTH, 0)
		row.add_child(l)
		var b := DsUi.button("Make it work")
		b.name = "MakeItWork%d" % i
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(make_it_work.bind(i))
		row.add_child(b)
		add_child(row)


func _draw_preview() -> void:
	_clear()
	var pv: Dictionary = preview_item["preview"]
	_heading("This will change")
	for e in pv["edits"]:
		var l := DsUi.label(String(e["text"]), DsUi.INK)
		l.name = "Edit"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(WIDTH, 0)
		add_child(l)
		if String(e["from_name"]) != "":
			var from := DsUi.label("%s  →  %s" % [e["from_name"], e["to_name"]], DsUi.INK_MUTED)
			from.name = "Swap"
			from.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			from.custom_minimum_size = Vector2(WIDTH, 0)
			add_child(from)
	for f in pv["figures"]:
		if String(f["key"]) == "hover_throttle":
			continue
		var fl := DsUi.label(String(f["text"]), DsUi.INK)
		fl.name = "Figure_%s" % f["key"]
		add_child(fl)
	for c in pv["clears"]:
		var cl := DsUi.label("Clears: %s" % c["short"], DsUi.INK_MUTED)
		cl.name = "Clears"
		add_child(cl)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ok := DsUi.button("Apply", false, true)
	ok.name = "Apply"
	ok.pressed.connect(confirm)
	buttons.add_child(ok)
	var no := DsUi.button("Back")
	no.name = "Back"
	no.pressed.connect(back)
	buttons.add_child(no)
	add_child(buttons)
