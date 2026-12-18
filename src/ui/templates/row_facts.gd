class_name RowFacts
extends RefCounted
## Splits the one-line text a spec row has always produced ("8 × 25 mm  (6 mm OD, steel)", "~290 Hz  (characteristic)",
## "— (no bolted joint modelled)") into the four cells and a footnote the FactTable template wants: value, unit, tag, note,
## and a tooltip for a second unit. The row text stays the panels' test seam; this is only how it is presented.

## Units the value cell hands to the unit column (anything else stays in the value).
const UNITS := ["mm²", "mm", "g·m²", "kg·m²", "°/s", "rad/s²", "g", "Hz", "MN/m", "N/m", "N·m", "N", "MPa", "kg", "%", "°", "ms", "s", "A", "V"]
## Words a parenthetical may carry that are really a source tag.
const TIER_WORDS := {"exact": "derived", "characteristic": "estimate", "guess": "estimate", "assumed": "estimate",
	"engineering-grade": "derived", "estimate": "estimate"}


## Words after a dash that say the thing is absent by choice (not unknown): the wording shown in the value cell.
const ABSENT_MARKERS := {"not fitted": "not fitted", "no bolted joint": "not applicable", "no vendor figure": "not applicable",
	"not a plate frame": "not applicable", "no plate for": "not applicable", "no layout modelled": "not applicable"}


## The cells for one row text. `default_tag` is the tag when the text names none (a figure computed from geometry is derived).
static func split(text: String, default_tag := SourceTag.DERIVED) -> Dictionary:
	var tag := ""
	var notes: Array[String] = []
	var tooltip := ""
	var head := text.strip_edges()
	# Peel trailing parentheticals, last first.
	while head.ends_with(")") and head.contains("("):
		var open := head.rfind("(")
		var inner := head.substr(open + 1, head.length() - open - 2).strip_edges()
		var before := head.substr(0, open).strip_edges()
		if before == "" and not head.begins_with("("):
			break
		if TIER_WORDS.has(inner.to_lower()):
			tag = String(TIER_WORDS[inner.to_lower()])
		elif _is_second_unit(inner):
			tooltip = "Also " + inner
		elif inner != "":
			notes.push_front(_sentence(inner))
		head = before
	if head.contains(" (guess)"):
		head = head.replace(" (guess)", "")
		tag = SourceTag.ESTIMATE
	var value := head
	var unit := ""
	if head.begins_with("—"):
		var tail := head.trim_prefix("—").strip_edges().trim_prefix("—").strip_edges()
		value = "—"
		var haystack := (tail + " " + " ".join(notes)).to_lower()
		for marker in ABSENT_MARKERS:
			if haystack.contains(marker):
				var kept := ""
				if marker == "not fitted":
					kept = " ".join(notes)
				return {"value": String(ABSENT_MARKERS[marker]), "unit": "", "tag": SourceTag.ABSENT, "note": kept, "tooltip": tooltip}
		if tail != "":
			notes.push_front(_sentence(tail))
		tag = SourceTag.NOT_SOURCED
	else:
		var rx := RegEx.new()
		rx.compile("^([~+\\-−]?\\d[\\d.,]*(?:\\s*[×→:]\\s*[~+\\-−]?\\d[\\d.,]*)*)\\s+(\\S+)\\s*(.*)$")
		var m := rx.search(head)
		# A number then a unit then nothing else splits into value and unit; any trailing words mean the whole text is the value.
		if m != null and String(m.get_string(2)) in UNITS and String(m.get_string(3)).strip_edges() == "":
			value = m.get_string(1)
			unit = m.get_string(2)
	return {"value": value, "unit": unit, "tag": tag if tag != "" else default_tag,
		"note": " ".join(notes), "tooltip": tooltip}


static func _is_second_unit(s: String) -> bool:
	var rx := RegEx.new()
	rx.compile("^[~]?\\d[\\d.,]*\\s*\\S{1,8}$")
	return rx.search(s) != null


static func _sentence(s: String) -> String:
	var t := s.strip_edges()
	if t == "":
		return ""
	t = t.substr(0, 1).to_upper() + t.substr(1)
	return t if t.ends_with(".") else t + "."


## A name safe to show a person: ids lose their underscores, and a spelled-out inch class reads as its size.
static func display_name(raw: String) -> String:
	var s := raw.replace("_", " ")
	for pair in [["three inch", "3\""], ["four inch", "4\""], ["five inch", "5\""], ["six inch", "6\""], ["seven inch", "7\""],
			["eight inch", "8\""], ["ten inch", "10\""]]:
		s = s.replace(pair[0], pair[1])
	return s


## True for text that is a file path or script name, never shown to a user.
static func looks_like_path(s: String) -> bool:
	return s.contains("/") or s.ends_with(".py") or s.ends_with(".gd") or s.contains("\\")


## Acronyms and brand codes that are capitals on purpose.
const KEEP_CAPS := ["CNC", "TPU", "FPV", "ESC", "GPS", "VTX", "UAV", "LED", "USB", "PCB", "CAD", "STL", "CW", "CCW", "TBS", "PLA", "PETG", "ABS"]


## Emphasis is a bold word, never CAPS: a lone capitalised word of five or more letters, or a run of two or more capitalised words
## ("NO VENDOR PUBLISHES ARM WIDTH"), becomes lower case. Short acronyms (CNC), and a name written beside a model number
## ("GEPRC GEP-MK5", "UAVMODEL 2026"), stay as they are.
static func lower_caps(text: String) -> String:
	var words := text.split(" ")
	var is_caps: Array[bool] = []
	var has_digit: Array[bool] = []
	for w in words:
		var letters := w.replace("-", "").replace(",", "").replace(".", "").replace(";", "").replace(":", "").replace("(", "").replace(")", "")
		var digit := false
		for c in letters:
			if c >= "0" and c <= "9":
				digit = true
		has_digit.append(digit)
		is_caps.append(letters.length() >= 2 and letters == letters.to_upper() and letters != letters.to_lower() and not (letters in KEEP_CAPS))
	var out: Array[String] = []
	for i in words.size():
		var keep := has_digit[i] or (i > 0 and has_digit[i - 1]) or (i + 1 < words.size() and has_digit[i + 1])
		var run := is_caps[i] and ((i > 0 and is_caps[i - 1]) or (i + 1 < words.size() and is_caps[i + 1]))
		var letters_n := words[i].replace("-", "").length()
		if is_caps[i] and not keep and (run or letters_n >= 5):
			out.append(words[i].to_lower())
		else:
			out.append(words[i])
	return " ".join(out)
