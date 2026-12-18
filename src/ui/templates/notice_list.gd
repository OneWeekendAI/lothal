class_name NoticeList
extends WarningList
## A WarningList that shows each warning as a Notice (T6): severity mark, one-line summary, "Why ▸" for the full message.
## It keeps WarningList's data seams (`shown`, `text_for`, `ordered_text`) so every check that reads those still works; only
## the presentation changes, and the old per-severity labels stay hidden.

var _notices: VBoxContainer


func _init(width: float = 280.0) -> void:
	super(width)
	for severity in ORDER:
		(_labels[severity] as Label).visible = false
	_notices = VBoxContainer.new()
	_notices.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(_notices)


func show_warnings(entries: Array[BuildWarning]) -> void:
	super(entries)
	for severity in ORDER:
		(_labels[severity] as Label).visible = false
	for c in _notices.get_children():
		_notices.remove_child(c)
		c.queue_free()
	for entry in BuildWarning.by_severity(entries):
		_notices.add_child(Notice.from_warning(entry))


## The notices on screen, for tests.
func notices() -> Array:
	return _notices.get_children()
