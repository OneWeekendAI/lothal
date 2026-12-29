class_name SourceTag
extends HBoxContainer
## T4's SourceTag: exactly five words, one look. `not sourced` is the single "unknown" presentation in the app: the
## value cell shows "—" and this tag says why. Old vocabularies map through `normalize` (spec section 2, T4).

const MEASURED := "measured"
const SOURCED := "sourced"
const DERIVED := "derived"
const ESTIMATE := "estimate"
const NOT_SOURCED := "not sourced"
## Not a sixth tag: the marker for a row that is absent by choice ("not fitted", "not applicable"). It has no source dot, because
## nothing is claimed about it; the wording is the row's own value. FactTable draws it, FactsPage collapses a block of it.
const ABSENT := "absent"
const VOCAB := [MEASURED, SOURCED, DERIVED, ESTIMATE, NOT_SOURCED]

const LEGACY := {
	"catalog": SOURCED, "published": SOURCED, "typical": SOURCED,
	"characteristic": DERIVED, "engineering-grade": DERIVED, "computed": DERIVED,
	"guess": ESTIMATE, "est.": ESTIMATE, "assumed": ESTIMATE, "assumption": ESTIMATE, "rough": ESTIMATE,
	"as built": ESTIMATE,
}

var word := NOT_SOURCED


func _init(p_word: String = NOT_SOURCED) -> void:
	add_theme_constant_override("separation", LothalTheme.SPACE_1)
	set_word(p_word)


## Words in a part record's `source` or `mass_note` that say the figure is a class guess, not a listed product's.
const ESTIMATE_MARKERS := ["representative", "class-typical", "class typical", "rough", "estimated", "approximate",
	"placeholder", "assumed", "fitted to", "not a specific product", "no figure published", "none invented", "starting point"]
## Markers that condemn the whole record wherever they appear; the rest only count in a sentence about mass or weight.
const CLASS_WIDE := ["representative", "class-typical", "class typical", "not a specific product", "estimated", "approximate",
	"no figure published", "placeholder"]
## Words that name a real source (a page, listing or datasheet) for a figure.
const SOURCE_MARKERS := ["http", "www.", ".com", "datasheet", "data sheet", "listing", "product page", "manual", "spec page",
	"published", "manufacturer"]
## Strength order, weakest first: a value is only as trustworthy as its weakest input.
const STRENGTH := [NOT_SOURCED, ESTIMATE, DERIVED, SOURCED, MEASURED]


## THE ONE PLACE a tag is decided (spec section 2, T4: a tag reflects the value's actual provenance, never its category).
## `declared` is the word the caller would have shown (any old spelling). Then:
##   - `characteristic` (a ranking-only carbon strength) is an ESTIMATE, not derived;
##   - a SOURCED figure keeps that word only if its `record` carries a real source for it: a record that calls itself
##     representative / class-typical / ROUGH / estimated, or has no URL, listing or datasheet, is an ESTIMATE;
##   - a DERIVED figure inherits the weakest tag of its `inputs` (an input list may hold any spelling).
## An empty record means "no record to check" and leaves a sourced word alone. Unknown words are estimates, never claims.
static func truth(declared: String, record := {}, inputs := []) -> String:
	var w := declared.strip_edges().to_lower()
	var tag := ESTIMATE if w == "characteristic" else normalize(declared)
	if tag == "":
		return ESTIMATE
	if tag == SOURCED and not record.is_empty() and not record_has_source(record):
		tag = ESTIMATE
	if tag == DERIVED or tag == SOURCED:
		for raw in inputs:
			var t := truth(str(raw))
			if STRENGTH.find(t) < STRENGTH.find(tag):
				tag = t
	return tag


## Not a sixth word: what `field` returns for a figure that carries NO tag at all. A fact of the design itself (a count, a
## choice the builder made) is not a claim about the real world, and a live reading is not "not sourced": it is empty until it runs.
const UNTAGGED := "untagged"

## Facts of the design, by lowercase label: counts and choices. They are true by construction, so they wear no tag.
const DESIGN_FACTS := ["motors", "layout", "controllable", "plates", "plates modelled", "pack mount"]
## Live readings, by lowercase label: no tag, and "—" (with "after a run") until the bench has run.
const LIVE_READINGS := ["rate now", "peak torque"]
## Figures that rest on the fitted frame's RECORD, by lowercase label, mapped to one family. Every page that shows one of these
## has to give the same tag, so the family is judged once, against the record, whatever the page calls it.
const RECORD_FIELDS := {
	"arm length": "arm_length", "arm (centre to motor)": "arm_length", "arm (centre→motor)": "arm_length",
	"arm thickness": "arm_thickness", "catalogue arm length": "arm_length",
}
## What a live reading shows while it is empty.
const AFTER_A_RUN := "after a run"


## THE ONE PROVENANCE LOOKUP FOR A NAMED FIELD. Every page that shows a field by name asks here, so the same value cannot wear
## two tags on two pages. `declared` is what the page would have said; `record` is the fitted part's record (for a figure that
## rests on it); `inputs` are the tags of whatever the figure is computed from (a derived figure is its weakest input).
##   - design facts and live readings: UNTAGGED;
##   - a record-bound figure (arm length, arm thickness): judged against the record, so a class-typical record is an ESTIMATE
##     on every page; with no record to judge it takes `declared`;
##   - anything else: `truth(declared, record, inputs)`.
static func field(label: String, declared := "", record := {}, inputs := []) -> String:
	var key := label.strip_edges().to_lower()
	if key in DESIGN_FACTS or key in LIVE_READINGS:
		return UNTAGGED
	if RECORD_FIELDS.has(key):
		if record.is_empty():
			return truth(declared if declared != "" else ESTIMATE, {}, inputs)
		return truth(SOURCED, record, inputs)
	if declared == "" and inputs.is_empty():
		return ""
	return truth(declared if declared != "" else DERIVED, record, inputs)


## True when a part record's mass/figure is backed by a real source rather than a class guess.
static func record_has_source(record: Dictionary) -> bool:
	var text := (str(record.get("source", "")) + " " + str(record.get("mass_note", ""))).to_lower()
	if text.strip_edges() == "":
		return false
	# A guess named in the MASS sentence (or anywhere class-wide) wins over a URL elsewhere in the record.
	for sentence in text.split(". "):
		var s: String = sentence
		var about_mass := s.contains("mass") or s.contains("weight")
		for m in ESTIMATE_MARKERS:
			if _has_word(s, m) and (about_mass or m in CLASS_WIDE):
				return false
	for m in SOURCE_MARKERS:
		if text.contains(m):
			return true
	return false


static func _has_word(text: String, needle: String) -> bool:
	var at := text.find(needle)
	while at >= 0:
		var before_ok := at == 0 or not text[at - 1].is_valid_identifier()
		var end := at + needle.length()
		var after_ok := end >= text.length() or not text[end].is_valid_identifier()
		if before_ok and after_ok:
			return true
		at = text.find(needle, at + 1)
	return false


## The tag word for any old or new spelling, or "" when it is none of them (a caller bug a test can see).
static func normalize(raw: String) -> String:
	var w := raw.strip_edges().to_lower()
	if w in VOCAB:
		return w
	return String(LEGACY.get(w, ""))


static func ink(w: String) -> Color:
	match w:
		MEASURED: return LothalTheme.SUCCESS
		SOURCED: return LothalTheme.TEXT_MUTED
		DERIVED: return LothalTheme.ACCENT_DIM
		ESTIMATE: return LothalTheme.WARNING
		_: return LothalTheme.TEXT_FAINT


func set_word(raw: String) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	word = normalize(raw)
	if word == "":
		word = NOT_SOURCED
		push_error("SourceTag: '%s' is not in the five-word vocabulary" % raw)
	var dot := Tpl.text("○" if word == NOT_SOURCED else "●", LothalTheme.FONT_SIZE_SMALL, ink(word))
	add_child(dot)
	var name_label := Tpl.text(word, LothalTheme.FONT_SIZE_SMALL,
		LothalTheme.TEXT_FAINT if word == NOT_SOURCED else LothalTheme.TEXT_MUTED)
	add_child(name_label)
