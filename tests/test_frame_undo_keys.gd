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

const PAUSE_MS := FramePlanEditor.NUDGE_RUN_GAP_MS


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	for gap_ms in [50, 200, 700]:
		out.append_array(await _two_taps(tree, Vector2i(1280, 800), gap_ms))
	out.append_array(await _two_taps(tree, Vector2i(1024, 768), 700))
	out.append_array(await _two_taps(tree, Vector2i(1280, 800), PAUSE_MS + 100))
	out.append_array(await _held_key(tree))
	out.append_array(await _undo_from_arms_tab(tree))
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
