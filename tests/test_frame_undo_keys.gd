class_name TestFrameUndoKeys
extends RefCounted
## Arrow-key nudge runs in the TREE, with real key presses AND releases pushed through the viewport (`Viewport.push_input`), real
## timers, the real settle timer and the real hand-off to the design (`FrameShapeTab.flush`), at the window widths the re-test used.
##
## Why in the tree: the re-test found two quick Right taps (~0.5 s apart, well under the 0.8 s pause) became TWO undo steps in the
## real window, while every headless case said one. The headless cases drive `_gui_input` with a fake clock and never let the
## settle timer fire; in the window it fires 0.25 s after the first tap and the hand-off redraws the drone, which takes most of a
## second, so the second tap was read after the pause had (by the app's clock) run out. Only a run with the real timer sees it.
##
## MUTATIONS (each makes the named cases fail):
##   - FrameShapeTab._on_settled: flush at once (no wait for the open run): the 700 ms cases (1280 and 1024) split into two steps (200 ms lands before the 0.25 s settle).
##   - DesignSpace.say_step: write nothing: the "Undid:" cases fail.
##   - DesignSession._push_undo: drop the step name: the "nudge bolt (Shape)" cases fail.
##   - DesignSpace.undo / redo: say nothing when no step is left: the "Nothing to undo/redo" key cases fail.
##   - FrameWorkbench._say_nothing: always say on the canvas line only: the toolbar "Nothing to undo" case fails (header, file bar).
##   - DesignSpace.clear_step_said: return at once: the three "gone after the next ..." cases fail.
##   - DesignFileBar.show_status: keep the fixed 150 px box: the file bar fit cases fail for "Undid: add arm bolts (Shape)".

const PAUSE_MS := FramePlanEditor.NUDGE_RUN_GAP_MS


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	for gap_ms in [50, 200, 700]:
		out.append_array(await _two_taps(tree, Vector2i(1280, 800), gap_ms))
	out.append_array(await _two_taps(tree, Vector2i(1024, 768), 700))
	out.append_array(await _two_taps(tree, Vector2i(1280, 800), PAUSE_MS + 100))
	out.append_array(await _held_key(tree))
	out.append_array(await _undo_from_arms_tab(tree))
	out.append_array(await _nothing_left(tree))
	out.append_array(await _file_bar_status_fits(tree))
	out.append_array(await _undid_goes_away(tree))
	return out


static func _r(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new("frame undo keys: " + name, ok, detail)


## A Design Space in the tree at `size`, on the Shape tab with arm bolts added (from the Arms tab) and the first bolt picked and focused.
static func _stage(tree: SceneTree, size: Vector2i) -> DesignSpace:
	tree.root.size = size
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "shape")
	await tree.process_frame
	ds.part_sheet.show_tab("arms")
	await tree.process_frame
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	await tree.process_frame
	var wb := _wb(ds)
	TestFrameUndo._pick_first_bolt(wb, 0)
	wb.editor.grab_focus()
	await tree.process_frame
	return ds


static func _wb(ds: DesignSpace) -> FrameWorkbench:
	return (ds.part_sheet.tab("shape") as FrameShapeTab).workbench


static func _key(tree: SceneTree, k: Key, pressed: bool, echo := false, command := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pressed
	e.echo = echo
	e.meta_pressed = command
	tree.root.push_input(e)


## One tap: press, held 60 ms, release.
static func _tap(tree: SceneTree, k: Key, command := false) -> void:
	_key(tree, k, true, false, command)
	await tree.create_timer(0.06).timeout
	_key(tree, k, false, false, command)


static func _saved(ds: DesignSpace) -> String:
	return JSON.stringify(ds.session.frame_document().to_dictionary(), "", true)


static func _canvas(ds: DesignSpace) -> String:
	return JSON.stringify(_wb(ds).editor.document.to_dictionary(), "", true)


static func _done(ds: DesignSpace) -> void:
	ds.get_parent().remove_child(ds)
	ds.free()


## Right, a pause of `gap_ms`, Right; wait for the hand-off; one Cmd+Z. Within the pause: ONE step of the design's history, and one Cmd+Z takes
## both taps back to exactly the frame before them. Past it: two steps, and one Cmd+Z takes back only the second tap.
static func _two_taps(tree: SceneTree, size: Vector2i, gap_ms: int) -> Array:
	var out: Array = []
	var ds: DesignSpace = await _stage(tree, size)
	var at := "%dx%d, taps %d ms apart" % [size.x, size.y, gap_ms]
	var before := _saved(ds)
	var undo0: int = ds.session._undo.size()
	await _tap(tree, KEY_RIGHT)
	var after_one := _canvas(ds)
	await tree.create_timer(gap_ms / 1000.0).timeout
	await _tap(tree, KEY_RIGHT)
	var after_two := _canvas(ds)
	# Past the pause and the settle: the run is in the design's history now.
	await tree.create_timer((PAUSE_MS + 600) / 1000.0).timeout
	var steps: int = ds.session._undo.size() - undo0
	var joins := gap_ms <= PAUSE_MS
	out.append(_r("%s: both taps moved the bolt" % at, after_one != before and after_two != after_one and _saved(ds) == after_two, ""))
	out.append(_r("%s: %s" % [at, "ONE undo step (the taps join a run)" if joins else "two undo steps (the pause ended the run)"], steps == (1 if joins else 2), "%d steps" % steps))
	await _tap(tree, KEY_Z, true)
	await tree.process_frame
	var want := before if joins else after_one
	out.append(_r("%s: one Cmd+Z gives %s, on the design and the canvas" % [at, "the frame before both taps" if joins else "the frame after the first tap"], _saved(ds) == want and _canvas(ds) == want, ""))
	out.append(_r("%s: the Cmd+Z says what it took back: 'Undid: nudge bolt (Shape)'" % at, ds.last_step_said == "Undid: nudge bolt (Shape)"
		and ds.part_sheet.header.status_label.text == "Undid: nudge bolt (Shape)" and _wb(ds).status_text() == "Undid: nudge bolt (Shape)", "%s | %s" % [ds.last_step_said, ds.part_sheet.header.status_label.text]))
	_done(ds)
	return out


## A key held down: one press, the OS repeating it (echo events, 40 ms apart), one release. One step.
static func _held_key(tree: SceneTree) -> Array:
	var ds: DesignSpace = await _stage(tree, Vector2i(1280, 800))
	var before := _saved(ds)
	var undo0: int = ds.session._undo.size()
	_key(tree, KEY_RIGHT, true)
	for i in 8:
		await tree.create_timer(0.04).timeout
		_key(tree, KEY_RIGHT, true, true)
	_key(tree, KEY_RIGHT, false)
	await tree.create_timer((PAUSE_MS + 600) / 1000.0).timeout
	var steps: int = ds.session._undo.size() - undo0
	var moved := _saved(ds) != before
	_done(ds)
	return [_r("a held Right (press, eight repeats, release) is one undo step", moved and steps == 1, "%d steps" % steps)]


## The design's history is one app-wide history: Cmd+Z on the Arms tab takes back the Shape tab's nudge. It must SAY so, on the sheet's
## status line the Arms tab shows; and Cmd+Shift+Z there says what it put back.
static func _undo_from_arms_tab(tree: SceneTree) -> Array:
	var out: Array = []
	var ds: DesignSpace = await _stage(tree, Vector2i(1280, 800))
	var before := _saved(ds)
	await _tap(tree, KEY_RIGHT)
	await tree.create_timer((PAUSE_MS + 600) / 1000.0).timeout
	var nudged := _saved(ds)
	ds.part_sheet.show_tab("arms")
	var focus := tree.root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	await tree.process_frame
	await _tap(tree, KEY_Z, true)
	await tree.process_frame
	var status: String = ds.part_sheet.header.status_label.text
	out.append(_r("Cmd+Z on the Arms tab takes back the Shape nudge and the status line says 'Undid: nudge bolt (Shape)'",
		_saved(ds) == before and nudged != before and status == "Undid: nudge bolt (Shape)", status))
	var e := InputEventKey.new()
	e.keycode = KEY_Z
	e.pressed = true
	e.meta_pressed = true
	e.shift_pressed = true
	tree.root.push_input(e)
	await tree.process_frame
	status = ds.part_sheet.header.status_label.text
	out.append(_r("Cmd+Shift+Z on the Arms tab puts it back and says 'Redid: nudge bolt (Shape)'", _saved(ds) == nudged and status == "Redid: nudge bolt (Shape)", status))
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	_done(ds)
	return out


static func _cmd_z(tree: SceneTree, shift: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_Z
	e.physical_keycode = KEY_Z
	e.pressed = true
	e.meta_pressed = true
	e.shift_pressed = shift
	tree.root.push_input(e)
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	tree.root.push_input(u)
	await tree.process_frame


## The three lines a step is named on: the sheet header, the Shape canvas, the file bar.
static func _lines(ds: DesignSpace) -> Array:
	return [ds.part_sheet.header.status_label.text, _wb(ds).status_text(), ds.file_bar.status_label.text]


static func _all_say(ds: DesignSpace, text: String) -> bool:
	for l in _lines(ds):
		if l != text:
			return false
	return true


## Cmd+Z with nothing left to take back must SAY so: the old "Undid: ..." staying up read as if it had undone that step again. Same for
## redo, through the keys on the Shape tab, the keys on the Arms tab, and the toolbar's own Undo (the canvas's `undo_edit`).
static func _nothing_left(tree: SceneTree) -> Array:
	var out: Array = []
	var ds: DesignSpace = await _stage(tree, Vector2i(1280, 800))
	var wb := _wb(ds)
	var steps := 0
	while (ds.session.can_undo() or wb.editor.history.can_undo()) and steps < 40:
		await _cmd_z(tree, false)
		steps += 1
	var before: Array = _lines(ds)
	await _cmd_z(tree, false)
	out.append(_r("Cmd+Z on the Shape tab with nothing left says 'Nothing to undo' on all three lines (after %d steps)" % steps,
		steps > 0 and str(before[0]).begins_with("Undid") and _all_say(ds, "Nothing to undo"), "before %s, after %s" % [before, _lines(ds)]))
	wb.redo_edit()
	await tree.process_frame
	var redid: Array = _lines(ds)
	wb.undo_edit()
	await tree.process_frame
	var undid: Array = _lines(ds)
	wb.undo_edit()
	await tree.process_frame
	out.append(_r("the toolbar's Undo with nothing left says 'Nothing to undo' on all three lines",
		str(redid[0]).begins_with("Redid") and str(undid[0]).begins_with("Undid") and _all_say(ds, "Nothing to undo"), "%s | %s | %s" % [redid, undid, _lines(ds)]))
	ds.part_sheet.show_tab("arms")
	var focus := tree.root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	await tree.process_frame
	steps = 0
	while ds.session.can_redo() and steps < 40:
		await _cmd_z(tree, true)
		steps += 1
	before = _lines(ds)
	await _cmd_z(tree, true)
	var header: String = ds.part_sheet.header.status_label.text
	out.append(_r("Cmd+Shift+Z on the Arms tab with nothing left says 'Nothing to redo' (header and file bar)",
		steps > 0 and str(before[0]).begins_with("Redid") and header == "Nothing to redo" and ds.file_bar.status_label.text == "Nothing to redo", "before %s, after %s" % [before, _lines(ds)]))
	steps = 0
	while ds.session.can_undo() and steps < 40:
		await _cmd_z(tree, false)
		steps += 1
	before = _lines(ds)
	await _cmd_z(tree, false)
	header = ds.part_sheet.header.status_label.text
	out.append(_r("Cmd+Z on the Arms tab with nothing left says 'Nothing to undo' (header and file bar)",
		steps > 0 and str(before[0]).begins_with("Undid") and header == "Nothing to undo" and ds.file_bar.status_label.text == "Nothing to undo", "before %s, after %s" % [before, _lines(ds)]))
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	_done(ds)
	return out


## The file bar's copy of the status was cut by 3 px ("Undid: add arm bolts (Shape)" needs 153 px in a 150 px box). Its box, laid out in the
## tree, and its minimum size must both hold the whole message, for the longest step names the sheet says.
static func _file_bar_status_fits(tree: SceneTree) -> Array:
	var out: Array = []
	var ds: DesignSpace = await _stage(tree, Vector2i(1280, 800))
	var bar := ds.file_bar
	for text in ["Undid: add arm bolts (Shape)", "Redid: add arm bolts (Shape)", "Undid: nudge bolt (Shape)", "Nothing to undo", "Undid: drag corner (Shape)"]:
		bar.show_status(text)
		await tree.process_frame
		await tree.process_frame
		var need := bar.status_text_width(text)
		var box := bar.status_label.size.x
		var least := bar.status_label.get_combined_minimum_size().x
		var inside := bar.status_label.get_global_rect().end.x <= float(tree.root.size.x)
		out.append(_r("file bar: '%s' (%.0f px) fits its status box (box %.0f, minimum %.0f, on screen %s)" % [text, need, box, least, inside],
			need > 0.0 and box >= need and least >= need and inside))
	_done(ds)
	return out


## A mouse click (press and release) at `node`'s middle, through the viewport.
static func _click(tree: SceneTree, node: Control) -> void:
	var at := node.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		tree.root.push_input(e)
		await tree.process_frame


static func _says_undid(ds: DesignSpace) -> bool:
	for l in _lines(ds):
		if str(l).begins_with("Undid"):
			return true
	return false


## "Undid: ..." is news only until the next thing happens. After the next edit (a Right tap on the canvas), the next tab change (a click
## on the Arms tab button) and the next push change (a number typed in the push box and Enter), no line still says it.
static func _undid_goes_away(tree: SceneTree) -> Array:
	var out: Array = []
	var ds: DesignSpace = await _stage(tree, Vector2i(1280, 800))
	await _tap(tree, KEY_RIGHT)
	await tree.create_timer((PAUSE_MS + 600) / 1000.0).timeout
	await _cmd_z(tree, false)
	var shown := _lines(ds)
	TestFrameUndo._pick_first_bolt(_wb(ds), 0)
	_wb(ds).editor.grab_focus()
	await tree.process_frame
	var pre := _canvas(ds)
	await _tap(tree, KEY_RIGHT)
	await tree.create_timer((PAUSE_MS + 600) / 1000.0).timeout
	var moved := _canvas(ds) != pre
	out.append(_r("'Undid: ...' is gone from all three lines after the next edit (a Right tap)",
		str(shown[0]).begins_with("Undid") and str(shown[1]).begins_with("Undid") and str(shown[2]).begins_with("Undid") and moved and not _says_undid(ds),
		"before %s, after %s (moved %s)" % [shown, _lines(ds), moved]))
	await _cmd_z(tree, false)
	shown = _lines(ds)
	await _click(tree, ds.part_sheet.tab_buttons["arms"] as Control)
	await tree.process_frame
	out.append(_r("'Undid: ...' is gone after the next tab change (a click on Arms)",
		str(shown[0]).begins_with("Undid") and ds.part_sheet.current_tab == "arms" and not _says_undid(ds),
		"before %s, after %s (tab %s)" % [shown, _lines(ds), ds.part_sheet.current_tab]))
	var focus := tree.root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	await tree.process_frame
	# Set-up, not the change tested: a case with numbers to type (the default case has none). Put back at the end.
	var push := ((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()
	var case_was := push.case_id()
	push.select_case(PushCases.OWN)
	await tree.process_frame
	await _cmd_z(tree, true)
	await _cmd_z(tree, false)
	shown = _lines(ds)
	var spin: SpinBox = null
	for k in push.spins:
		spin = push.spins[k]
		break
	var typed := false
	if spin != null:
		var le := spin.get_line_edit()
		await _click(tree, le)
		if not le.has_focus():
			le.grab_focus()
		await tree.process_frame
		le.select_all()
		var want := str(int(clampf(spin.value + spin.step * 2.0, spin.min_value, spin.max_value)))
		if float(want) == spin.value:
			want = str(int(spin.min_value))
		for ch in want:
			var e := InputEventKey.new()
			e.keycode = ch.unicode_at(0) as Key
			e.unicode = ch.unicode_at(0)
			e.pressed = true
			tree.root.push_input(e)
		var ent := InputEventKey.new()
		ent.keycode = KEY_ENTER
		ent.physical_keycode = KEY_ENTER
		ent.pressed = true
		tree.root.push_input(ent)
		await tree.process_frame
		await tree.process_frame
		await tree.create_timer(1.0).timeout
		typed = absf(spin.value - float(want)) < 1e-6
		if not typed:
			print("PUSH TYPE: want=%s value=%s text=%s focus=%s" % [want, spin.value, le.text, tree.root.gui_get_focus_owner()])
	out.append(_r("'Undid: ...' is gone after the next push change (a number typed in the push box)",
		str(shown[0]).begins_with("Undid") and typed and not _says_undid(ds),
		"before %s, after %s (typed %s)" % [shown, _lines(ds), typed]))
	push.select_case(case_was)
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	_done(ds)
	return out
