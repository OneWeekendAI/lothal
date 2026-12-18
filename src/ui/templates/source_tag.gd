class_name SourceTag
extends HBoxContainer
## T4's SourceTag: exactly five words, one look. `not sourced` is the single "unknown" presentation in the app: the
## value cell shows "—" and this tag says why. Old vocabularies map through `normalize` (spec section 2, T4).

const MEASURED := "measured"
const SOURCED := "sourced"
const DERIVED := "derived"
const ESTIMATE := "estimate"
const NOT_SOURCED := "not sourced"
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
