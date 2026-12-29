class_name InstrumentPanel
extends PanelContainer
## The readout beside a bench: one or two numbers given real weight, a grid of supporting rows
## under them, and two notes at the bottom.
##
## This was BenchInstruments, and it was the thrust stand's alone until the battery bench needed
## the same panel with different numbers in it. Generalised rather than copied, because the shape
## is an opinion worth holding in one place:
##
## **ONE NUMBER GETS THE WEIGHT.** A panel that renders six figures at the same size teaches
## nothing about which one to read. Every bench has a number that actually decides the question —
## grams per watt on the thrust stand, sag on the battery bench — and it is set apart and set
## large. The rest are context for it.
##
## Nothing here computes anything. It is given strings and it draws them, which is what lets both
## benches feed it straight off the published Observables without either one growing a second
## opinion about what the numbers are.

## Named against LothalTheme rather than restated as literals: a copied colour that agrees with
## the theme today is a colour that disagrees with it after the next palette change, silently.
const LABEL_COLOUR := LothalTheme.TEXT_MUTED
const VALUE_COLOUR := LothalTheme.TEXT_MAIN
const EFFICIENCY_COLOUR := LothalTheme.SUCCESS
const SAG_COLOUR := LothalTheme.DANGER
const LIMIT_COLOUR := LothalTheme.WARNING
const MUTED_COLOUR := LothalTheme.TEXT_MUTED

const PANEL_WIDTH := 336
const CAPTION_WIDTH := 280
## The table mode's columns: label | value | unit | source tag.
const TABLE_LABEL_W := 170
const TABLE_VALUE_W := 64
const TABLE_UNIT_W := 46
const TABLE_TAG_W := 84

var _headlines: Dictionary = {}   # key -> Label holding the big value
var _values: Dictionary = {}      # row key -> Label
var _units: Dictionary = {}       # row key -> the unit Label (table mode)
var _texts: Dictionary = {}       # row key -> the whole text last set (table mode)
var _table_mode := false
var _table: FactTable
var _notes: Dictionary = {}   # row key -> the inline "after a run" label, while the reading is empty
var _note_top: Label
var _note_bottom: Label

## `headlines` is an Array of {"key", "label", "caption", "colour"} — one or two, never six.
## `rows` is an Array of {"key", "label"} for the supporting grid.
## `tabled` shows the rows as a FactTable (label | value | unit | source tag; a row's optional "tag" is its SourceTag word)
## instead of the plain grid: the frame bench's figures carry tags and a value/unit split.
func _init(headlines: Array, rows: Array, tabled := false) -> void:
	_table_mode = tabled
	mouse_filter = Control.MOUSE_FILTER_STOP

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PartDetails._padded(scroll).add_child(root)

	for headline in headlines:
		var box := VBoxContainer.new()
		root.add_child(box)

		# T3: label (SMALL, muted, sentence case) over the value; the value is never recoloured by its own meaning.
		var name_label := Tpl.text(_sentence(String(headline["label"])), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		box.add_child(name_label)

		var value := Label.new()
		value.text = "—"
		DsUi.readout(value, LothalTheme.FONT_SIZE_HERO if headlines.size() == 1 else LothalTheme.FONT_SIZE_TITLE)
		# Exception: Dynamic headline color initialization
		value.add_theme_color_override("font_color", headline.get("colour", VALUE_COLOUR))
		box.add_child(value)
		_headlines[headline["key"]] = value

		var caption := Tpl.text(String(headline.get("caption", "")), LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.custom_minimum_size = Vector2(CAPTION_WIDTH, 0)
		box.add_child(caption)
		if headlines.size() > 1:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_2)
			box.add_child(gap)

	root.add_child(_spacer())

	if _table_mode:
		var table := FactTable.new([], TABLE_LABEL_W, TABLE_VALUE_W, TABLE_UNIT_W, TABLE_TAG_W)
		root.add_child(table)
		_table = table
		for row in rows:
			var value_label := table.add_fact(String(row["label"]), "—", "", String(row.get("tag", "")))
			_values[row["key"]] = value_label
			_units[row["key"]] = table.last_unit_label
			if table.last_note_label != null:
				_notes[row["key"]] = table.last_note_label
		root.add_child(_spacer())
		_note_top = _note(root)
		_note_bottom = _note(root)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	grid.add_theme_constant_override("v_separation", LothalTheme.SPACE_2)
	root.add_child(grid)

	for row in rows:
		var name_label := Label.new()
		name_label.text = row["label"]
		DsUi.quiet(name_label, LothalTheme.FONT_SIZE_BODY)
		grid.add_child(name_label)

		var value := Label.new()
		value.text = "—"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		DsUi.readout(value)
		grid.add_child(value)
		_values[row["key"]] = value

	root.add_child(_spacer())

	_note_top = _note(root)
	_note_bottom = _note(root)


## T5: notes are muted prose (SMALL here, the panel is narrow), never in a warning colour.
func _note(root: VBoxContainer) -> Label:
	var label := Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(CAPTION_WIDTH, 0)
	root.add_child(label)
	return label


static func _spacer() -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_3)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## "PEAK ANGULAR ACCELERATION" -> "Peak angular acceleration"; short all-caps units (RPM, ESC) stay as they are.
static func _sentence(text: String) -> String:
	if text.length() <= 4 or text != text.to_upper():
		return text
	return text.substr(0, 1) + text.substr(1).to_lower()


func set_headline(key: String, text: String) -> void:
	_headlines[key].text = text

func set_headline_colour(key: String, colour: Color) -> void:
	# Exception: Dynamic headline readout color change
	_headlines[key].add_theme_color_override("font_color", colour)

func set_value(key: String, text: String) -> void:
	if _table_mode:
		_texts[key] = text
		var cells := RowFacts.split(text, "")
		_values[key].text = String(cells["value"])
		(_units[key] as Label).text = String(cells["unit"])
		if _notes.has(key):
			(_notes[key] as Label).visible = String(cells["value"]) == "—"
		return
	_values[key].text = text

## Sets the source tag of a tabled row once the build is known (SourceTag.UNTAGGED or "" clears it).
func set_tag(key: String, word: String) -> void:
	if _table_mode:
		_table.set_tag(_values[key], word)


## The tag a tabled row currently shows ("" for none), for tests.
func tag_of(key: String) -> String:
	if not _table_mode:
		return ""
	var at: int = (_values[key] as Label).get_parent().get_index()
	return String((_table.facts()[at] as Dictionary)["tag"])


func set_value_colour(key: String, colour: Color) -> void:
	# Exception: Dynamic grid readout color change
	_values[key].add_theme_color_override("font_color", colour)

func set_notes(top: String, bottom: String) -> void:
	_note_top.text = top
	_note_bottom.text = bottom


## Everything on the panel, as data. Exposed so tests can assert the bench shows what
## labs-and-sim.md says it must without depending on label wording or on reading pixels.
func readout_text() -> Dictionary:
	var out: Dictionary = {}
	for key in _headlines:
		out[key] = _headlines[key].text
	for key in _values:
		out[key] = _texts.get(key, _values[key].text)
	out["note_top"] = _note_top.text
	out["note_bottom"] = _note_bottom.text
	return out
