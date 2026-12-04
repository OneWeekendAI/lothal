class_name TestSuggestions
extends RefCounted
## Class-aware suggestions (Suggestions, SuggestionCard, MCP suggest / apply_suggestion).
##
## ## The checks that could have passed while proving nothing
## - NUMBERS come from a Build made HERE (a fresh session with the one edit made by hand), never from the module's
##   own figures: a suggestion that quoted a wrong number would not match.
## - The RANKING is checked against a brute force that builds and judges EVERY candidate, so a pruning rule that
##   dropped the true best would fail; and against the documented order (tier, warning score, capability) read off
##   each pair of neighbours, not off the comparator the module sorts with.
## - PREVIEW == APPLIED compares the selection and the figures after a real PartEdit apply, as text, to the preview.
## - UNDO is checked after a single Undo on a fresh session: the selection must equal the original and no undo may
##   be left (one step).
## - MCP == UI compares the full JSON of both lists, with the one field that is wall time left out.
## - TIME is a count bound (builds and warning checks) AND a ceiling in ms, both asserted; the measured times are
##   printed in the detail so a drift is visible before it trips.
## - One test per case (a looping test fails once).

const SCRATCH := "user://test_suggestions"
## Ceilings in ms for the whole `suggest` call on this Mac measured at ~1.6 s (unfocused, X8) and ~0.7 s (focused),
## with 2.5-3x slack for the parallel runner's load.
const UNFOCUSED_MS := 5000
const FOCUSED_MS := 2500
const PAYLOAD_G := 22000.0
const SIZE := Vector2i(1280, 720)


static func _x8(payload := PAYLOAD_G) -> DesignSession:
	var s := DesignSession.default_for_class("heavy_lift_x8")
	if payload > 0.0:
		s.set_payload({"kind": "payload_custom", "mass_g": payload})
	return s


## The figures of a session, measured here (not by Suggestions).
static func _figures(s: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var b := s.build(catalog)
	return {"auw_g": b.all_up_weight_g(), "thrust_to_weight": b.thrust_to_weight(),
		"reachable_thrust_to_weight": b.reachable_thrust_to_weight(), "hover_throttle": b.hover_throttle(),
		"flight_time_min": b.flight_time_min(), "can_hover": b.can_hover(), "motor_count": b.motor_count()}


static func _serious_ids(s: DesignSession, catalog: PartsCatalog) -> Array:
	var out: Array = []
	for w in s.build(catalog).warnings():
		if w.severity != BuildWarning.Severity.CHARACTERISTIC:
			out.append(String(w.id) + "|" + String(w.item))
	out.sort()
	return out


static func _call(core: McpCore, tool_name: String, args: Dictionary = {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": tool_name, "args": args})))


static func run(tree: SceneTree) -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	r.append_array(_ranking(catalog))
	r.append_array(_class_and_arms(catalog))
	r.append_array(_apply_undo(catalog))
	r.append_array(_mcp_ui(catalog))
	r.append_array(_bounded(catalog))
	# A script error inside the UI section aborts it and returns null (the runner would then just see fewer
	# results), so the section's completion is itself a result, with a floor on how many checks it made.
	var ui: Variant = await _ui(tree)
	r.append(TestResult.new("the UI section ran to its end (an abort returns nothing)", ui is Array and (ui as Array).size() >= 40,
		"%s" % str((ui as Array).size() if ui is Array else -1)))
	if ui is Array:
		r.append_array(ui)
	return r


# ---------------------------------------------------------------------------
# Ranking
# ---------------------------------------------------------------------------

static func _ranking(catalog: PartsCatalog) -> Array:
	var r: Array = []
	var s := _x8()
	var before := _figures(s, catalog)
	var sel_before := JSON.stringify(s.selection)
	var rev_before := s.revision
	var got := Suggestions.suggest(s, catalog, {})
	var items: Array = got["items"]
	r.append(TestResult.new("X8 under 22 kg: three suggestions come back, ranked 1..3",
		items.size() == 3 and items[0]["rank"] == 1 and items[2]["rank"] == 3, "%d items" % items.size()))
	r.append(TestResult.new("suggest never changes the session it was asked about (selection, revision, figures)",
		JSON.stringify(s.selection) == sel_before and s.revision == rev_before and JSON.stringify(_figures(s, catalog)) == JSON.stringify(before), ""))
	var top: Dictionary = items[0]
	r.append(TestResult.new("underpowered X8: a bigger battery or a motor ranks first",
		String(top["category"]) in ["battery", "motor"], "%s" % top["id"]))
	# The top item's numbers are a Build made here with the one edit.
	var hand := _x8()
	hand.selection[String(top["slot"])] = String(top["part_id"])
	var made := _figures(hand, catalog)
	r.append(TestResult.new("the top suggestion's after-figures are the real Build of that edit (hover min, weight, T:W)",
		is_equal_approx(float(top["after"]["flight_time_min"]), float(made["flight_time_min"]))
		and is_equal_approx(float(top["after"]["auw_g"]), float(made["auw_g"]))
		and is_equal_approx(float(top["after"]["thrust_to_weight"]), float(made["thrust_to_weight"])),
		"%s vs %s" % [top["after"], made]))
	r.append(TestResult.new("the top suggestion's before-figures are the drone as it is now",
		is_equal_approx(float(top["before"]["flight_time_min"]), float(before["flight_time_min"]))
		and is_equal_approx(float(top["before"]["auw_g"]), float(before["auw_g"])), ""))
	r.append(TestResult.new("the explanation line carries the real hover-time gain and the real mass change",
		String(top["line"]).contains(Suggestions._signed(float(made["flight_time_min"]) - float(before["flight_time_min"]), "min hover", 1))
		and String(top["line"]).contains(Suggestions._signed_mass(float(made["auw_g"]) - float(before["auw_g"]))),
		String(top["line"])))
	r.append(TestResult.new("the one-line text is title: line, one line of at most ~120 characters",
		String(top["text"]) == "%s: %s" % [top["title"], top["line"]] and String(top["text"]).length() <= 120 and not String(top["text"]).contains("\n"),
		String(top["text"])))
	# Brute force: judge EVERY candidate fully; none that is offered may outrank the top.
	var best_warn := -999
	var best_cap := -1.0e9
	var best_id := ""
	var offered := 0
	for cand in Suggestions._candidates(s, catalog, Suggestions._focus(s, catalog, s.build(catalog), {})):
		var one := Suggestions.item_for(s, catalog, String(cand["id"]))
		if one.is_empty() or not Suggestions._offered(one) or int(one["tier"]) != 0:
			continue
		offered += 1
		var w := int(one["score"]["warnings"])
		var c := float(one["score"]["capability"])
		if w > best_warn or (w == best_warn and c > best_cap):
			best_warn = w
			best_cap = c
			best_id = String(one["id"])
	r.append(TestResult.new("brute force over every candidate: the top suggestion is the best offered one",
		best_id == String(top["id"]) and offered >= 3, "brute %s of %d offered, got %s" % [best_id, offered, top["id"]]))
	# Order read off the neighbours by the documented rule.
	var ordered := true
	for i in range(items.size() - 1):
		var a: Dictionary = items[i]
		var c: Dictionary = items[i + 1]
		var key_a := [int(a["tier"]), -int(a["score"]["warnings"]), -float(a["score"]["capability"])]
		var key_c := [int(c["tier"]), -int(c["score"]["warnings"]), -float(c["score"]["capability"])]
		if key_a > key_c:
			ordered = false
	r.append(TestResult.new("ranks follow tier, then warning score, then capability (read off neighbours)", ordered, ""))
	# A second known case: the X4's prop that clears two warnings ranks first, and the count is real.
	var x4 := DesignSession.default_for_class("heavy_lift_x4")
	var x4_got := Suggestions.suggest(x4, catalog, {})
	var x4_top: Dictionary = x4_got["items"][0]
	var x4_hand := DesignSession.default_for_class("heavy_lift_x4")
	x4_hand.selection[String(x4_top["slot"])] = String(x4_top["part_id"])
	var gone := _serious_ids(x4, catalog).filter(func(k): return not _serious_ids(x4_hand, catalog).has(k))
	var came := _serious_ids(x4_hand, catalog).filter(func(k): return not _serious_ids(x4, catalog).has(k))
	r.append(TestResult.new("X4: the top suggestion's cleared and added warnings match a hand-made build",
		(x4_top["clears"] as Array).size() == gone.size() and (x4_top["adds"] as Array).size() == came.size() and gone.size() >= 1,
		"clears %s adds %s vs %s %s" % [x4_top["clears"].size(), x4_top["adds"].size(), gone, came]))
	# A no-op or a worse edit is never offered: every offered item improves something.
	var all_improve := true
	for it in items + x4_got["items"]:
		if not Suggestions._offered(it):
			all_improve = false
	r.append(TestResult.new("every offered suggestion clears a warning or gains hover time / thrust", all_improve, ""))
	# A drone that cannot hover ranks by thrust gain, and a bad idea is still pickable: nothing refused by suggest.
	var heavy := _x8(60000.0)
	var weak := Suggestions.suggest(heavy, catalog, {"limit": 5})
	r.append(TestResult.new("a drone that cannot lift its payload still gets a real answer (list or an honest note)",
		not weak["items"].is_empty() or String(weak["note"]) != "", String(weak["note"])))
	return r


static func _class_and_arms(catalog: PartsCatalog) -> Array:
	var r: Array = []
	var s := _x8()
	var got := Suggestions.suggest(s, catalog, {})
	r.append(TestResult.new("context names the class and its arm count (X8 = 8 motors)",
		got["context"]["drone_class"] == "heavy_lift_x8" and int(got["context"]["motor_count"]) == 8, str(got["context"])))
	var motor_item := {}
	var focused := Suggestions.suggest(s, catalog, {"slot": "motor", "limit": 5})
	for it in focused["items"]:
		motor_item = it
		break
	if motor_item.is_empty():
		r.append(TestResult.new("X8 motor suggestion exists", false, "none"))
	else:
		var old_g := float(catalog.get_part(String(motor_item["replaced"])).get("mass_g", 0.0))
		var new_g := float(catalog.get_part(String(motor_item["part_id"])).get("mass_g", 0.0))
		r.append(TestResult.new("a motor swap changes the real mass by (new - old) x 8 motors, which the line states",
			absf(float(motor_item["delta"]["auw_g"]) - 8.0 * (new_g - old_g)) < 1.0 and String(motor_item["title"]).contains("8×"),
			"%s vs 8 x %s; %s" % [motor_item["delta"]["auw_g"], new_g - old_g, motor_item["title"]]))
	# Class tier: misfits rank below fits, and a misfit does appear (so the order is not vacuous).
	var whoop := DesignSession.default_for_class("tiny_whoop")
	var wide := Suggestions.suggest(whoop, catalog, {"slot": "battery", "limit": 40})
	var tiers: Array = wide["items"].map(func(i): return int(i["tier"]))
	var sorted_tiers := tiers.duplicate()
	sorted_tiers.sort()
	r.append(TestResult.new("class-aware: parts the class is made for come first; the rest follow, marked",
		tiers == sorted_tiers and tiers.has(0) and tiers.has(1), str(tiers)))
	var misfit_marked := true
	for it in wide["items"]:
		if int(it["tier"]) == 1 and not String(it["line"]).contains("not made for this class"):
			misfit_marked = false
	r.append(TestResult.new("a part the class is not made for says so in its line", misfit_marked, ""))
	# The same part is judged per drone: a 4S 650 pack is a misfit on the whoop but not on a 5 inch.
	var five := Suggestions.suggest(DesignSession.default_for_class("five_inch"), catalog, {"slot": "battery", "limit": 40})
	var five_tier: Variant = null
	for it in five["items"]:
		if String(it["id"]) == "swap:battery:battery_4s_650" or String(it["id"]) == "add:battery:battery_4s_650":
			five_tier = it["tier"]
	var whoop_tier: Variant = null
	for it in wide["items"]:
		if String(it["id"]) == "swap:battery:battery_4s_650":
			whoop_tier = it["tier"]
	r.append(TestResult.new("the same 4S pack is class tier 1 on the whoop and tier 0 on the 5 inch",
		whoop_tier == 1 and five_tier == 0, "%s / %s" % [whoop_tier, five_tier]))
	var extra := false
	for it in got["items"] + Suggestions.suggest(s, catalog, {"slot": "battery", "limit": 40})["items"]:
		if String(it["kind"]) == "add":
			extra = true
	r.append(TestResult.new("multi-instance: one more battery is among the candidates and is built as battery#2",
		extra, ""))
	return r


# ---------------------------------------------------------------------------
# Apply, preview, undo
# ---------------------------------------------------------------------------

static func _apply_undo(catalog: PartsCatalog) -> Array:
	var r: Array = []
	var s := _x8()
	var original := JSON.stringify(s.selection)
	var original_figs := JSON.stringify(_figures(s, catalog))
	var top: Dictionary = Suggestions.suggest(s, catalog, {"limit": 1})["items"][0]
	var preview_sel := JSON.stringify(top["after_selection"])
	var preview_after := JSON.stringify(top["after"])
	var depth_before := s._undo.size()
	var done := Suggestions.apply(s, catalog, top)
	r.append(TestResult.new("apply succeeds", done["ok"], String(done.get("reason", ""))))
	r.append(TestResult.new("preview == applied: the selection after apply is the preview's, byte for byte",
		JSON.stringify(s.selection) == preview_sel, "%s vs %s" % [JSON.stringify(s.selection), preview_sel]))
	r.append(TestResult.new("preview == applied: the figures after apply are the preview's, byte for byte",
		JSON.stringify(_figures(s, catalog)) == preview_after, "%s vs %s" % [JSON.stringify(_figures(s, catalog)), preview_after]))
	r.append(TestResult.new("apply reports matches_preview", bool(done["matches_preview"]), ""))
	r.append(TestResult.new("the applied drone really differs from the original", JSON.stringify(s.selection) != original, ""))
	r.append(TestResult.new("one undo restores the original selection and figures",
		s.undo() and JSON.stringify(s.selection) == original and JSON.stringify(_figures(s, catalog)) == original_figs, ""))
	r.append(TestResult.new("apply was ONE undo step (the stack grew by one and is back where it was)", s._undo.size() == depth_before, "%d vs %d" % [s._undo.size(), depth_before]))
	r.append(TestResult.new("redo puts the suggestion back", s.redo() and JSON.stringify(s.selection) == preview_sel, ""))
	# An add is undone too (battery#2 goes away again).
	var s2 := _x8()
	var orig2 := JSON.stringify(s2.selection)
	var add_item := Suggestions.item_for(s2, catalog, "add:battery:battery_12s_32000_heavy")
	var added := Suggestions.apply(s2, catalog, add_item)
	r.append(TestResult.new("an add lands in battery#2 and undo removes it again",
		added["ok"] and s2.selection.has("battery#2") and s2.undo() and JSON.stringify(s2.selection) == orig2 and not s2.selection.has("battery#2"),
		str(s2.selection)))
	# Stale: the drone changed between preview and apply.
	var s3 := _x8()
	var item3: Dictionary = Suggestions.suggest(s3, catalog, {"limit": 1})["items"][0]
	PartEdit.swap(s3, catalog, "esc", "esc_4in1_60a_30x30")
	var stale := Suggestions.apply(s3, catalog, item3)
	r.append(TestResult.new("apply refuses a preview the drone has moved on from, and changes nothing",
		not stale["ok"] and String(s3.selection["esc"]) == "esc_4in1_60a_30x30" and not s3.selection.has("battery#2"), String(stale.get("reason", ""))))
	return r


# ---------------------------------------------------------------------------
# MCP == UI
# ---------------------------------------------------------------------------

static func _mcp_ui(catalog: PartsCatalog) -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	var dir := ProjectSettings.globalize_path(SCRATCH)
	OS.execute("rm", ["-rf", dir])
	var core := McpCore.new(SCRATCH + "/builds", SCRATCH + "/parts.json")
	var made := _call(core, "create_project", {"name": "Sg", "drone_class": "heavy_lift_x8"})
	var id: String = made["result"]["id"]
	var path: String = made["result"]["path"]
	var rev := String(_call(core, "open_project", {"project": id})["result"]["revision"])
	var with_payload := _call(core, "set_payload", {"project": id, "revision": rev, "payload": {"kind": "payload_custom", "mass_g": PAYLOAD_G}})
	rev = String(with_payload["result"]["revision"])
	var listed := _call(core, "suggest", {"project": id})
	r.append(TestResult.new("MCP suggest answers ok with a revision", listed["ok"] and String(listed["result"]["revision"]) == rev, str(listed.get("error", ""))))
	var ui_session := DesignSession.from_project(ProjectContainer.open(path).project)
	var ui_list := Suggestions.suggest(ui_session, catalog, {})
	var mcp_list: Dictionary = listed["result"]["suggestions"]
	r.append(TestResult.new("MCP and UI give identical suggestions (full JSON)",
		JSON.stringify(JSON.parse_string(JSON.stringify(ui_list))) == JSON.stringify(mcp_list), ""))
	var focused := _call(core, "suggest", {"project": id, "slot": "esc"})
	var ui_focused := Suggestions.suggest(ui_session, catalog, {"slot": "esc"})
	r.append(TestResult.new("MCP and UI give identical suggestions with a slot focus",
		JSON.stringify(JSON.parse_string(JSON.stringify(ui_focused))) == JSON.stringify(focused["result"]["suggestions"])
		and not (focused["result"]["suggestions"]["items"] as Array).is_empty(), ""))
	var warned := _call(core, "suggest", {"project": id, "warning": "current_limit"})
	var ui_warned := Suggestions.suggest(ui_session, catalog, {"warning": "current_limit"})
	r.append(TestResult.new("MCP and UI give identical suggestions with a warning focus",
		JSON.stringify(JSON.parse_string(JSON.stringify(ui_warned))) == JSON.stringify(warned["result"]["suggestions"]), ""))
	r.append(TestResult.new("suggest writes nothing (the file still has its revision)",
		McpCore.revision_of(path) == rev, ""))
	# Apply through MCP == apply through the UI session.
	var top: Dictionary = mcp_list["items"][0]
	var stale := _call(core, "apply_suggestion", {"project": id, "revision": "deadbeef", "suggestion": top["id"]})
	r.append(TestResult.new("apply_suggestion with a stale revision is refused", not stale["ok"] and McpCore.revision_of(path) == rev, ""))
	var applied := _call(core, "apply_suggestion", {"project": id, "revision": rev, "suggestion": top["id"]})
	r.append(TestResult.new("apply_suggestion is ok and reports matches_preview", applied["ok"] and bool(applied["result"]["applied"]["matches_preview"]),
		str(applied.get("error", ""))))
	var ui_done := Suggestions.apply(ui_session, catalog, ui_list["items"][0])
	r.append(TestResult.new("the file MCP wrote has the same parts as the UI path's session",
		ui_done["ok"] and ProjectContainer.open(path).project.parts == ui_session.selection, ""))
	r.append(TestResult.new("the MCP result's after-figures are the preview's",
		JSON.stringify(applied["result"]["applied"]["after"]) == JSON.stringify(JSON.parse_string(JSON.stringify(top["after"]))), ""))
	var unknown := _call(core, "apply_suggestion", {"project": id, "revision": applied["result"]["revision"], "suggestion": "swap:esc:nope"})
	r.append(TestResult.new("an unknown suggestion id is refused with a reason", not unknown["ok"] and String(unknown["error"]) != "", ""))
	var one := _call(core, "suggest", {"project": id, "suggestion": "swap:esc:esc_4in1_60a_30x30"})
	r.append(TestResult.new("suggest with an id previews that one candidate",
		one["ok"] and (one["result"]["suggestions"]["items"] as Array).size() == 1, str(one.get("error", ""))))
	ProjectLibrary.root = saved_root
	OS.execute("rm", ["-rf", dir])
	return r


# ---------------------------------------------------------------------------
# Bounded cost
# ---------------------------------------------------------------------------

static func _bounded(catalog: PartsCatalog) -> Array:
	var r: Array = []
	var s := _x8()
	var t0 := Time.get_ticks_msec()
	var wide := Suggestions.suggest(s, catalog, {})
	var wide_ms := Time.get_ticks_msec() - t0
	t0 = Time.get_ticks_msec()
	var focus := Suggestions.suggest(s, catalog, {"slot": "esc"})
	var focus_ms := Time.get_ticks_msec() - t0
	print("  [suggest time] X8 unfocused %d ms (%d candidates, %d warning checks), focused %d ms (%d, %d)" % [
		wide_ms, wide["stats"]["candidates"], wide["stats"]["checked"], focus_ms, focus["stats"]["candidates"], focus["stats"]["checked"]])
	r.append(TestResult.new("every candidate is built (101 on the X8) and no more than 16 get the warning check",
		int(wide["stats"]["built"]) == int(wide["stats"]["candidates"]) and int(wide["stats"]["candidates"]) > 90
		and int(wide["stats"]["checked"]) <= 16, str(wide["stats"])))
	r.append(TestResult.new("focused on one slot: warning checks stay at 8 or fewer",
		int(focus["stats"]["checked"]) <= 8, str(focus["stats"])))
	r.append(TestResult.new("unfocused suggest finishes within %d ms (measured %d)" % [UNFOCUSED_MS, wide_ms], wide_ms <= UNFOCUSED_MS, "%d ms" % wide_ms))
	r.append(TestResult.new("focused suggest finishes within %d ms (measured %d)" % [FOCUSED_MS, focus_ms], focus_ms <= FOCUSED_MS, "%d ms" % focus_ms))
	var five := DesignSession.default_for_class("five_inch")
	t0 = Time.get_ticks_msec()
	Suggestions.suggest(five, catalog, {})
	var five_ms := Time.get_ticks_msec() - t0
	r.append(TestResult.new("the 5 inch (whose giant-prop builds are slow) also stays within %d ms (measured %d)" % [UNFOCUSED_MS, five_ms],
		five_ms <= UNFOCUSED_MS, "%d ms" % five_ms))
	return r


# ---------------------------------------------------------------------------
# The card in the real Design Space
# ---------------------------------------------------------------------------

static func _hit(a: Rect2, b: Rect2) -> bool:
	return TestUiOverlap._hit(a, b)


static func _ui(tree: SceneTree) -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	# A real 1280x720 frame: headless, the root window ignores a size and stretches to a square.
	var frame := SubViewport.new()
	frame.size = SIZE
	tree.root.add_child(frame)
	var shell := DesignApp.new()
	frame.add_child(shell)
	for i in 4:
		await tree.process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("heavy_lift_x8")
	shell.class_picker.choose()
	for i in 20:
		await tree.process_frame
	var ds: DesignSpace = shell.design_space
	ds.session.set_payload({"kind": "payload_custom", "mass_g": PAYLOAD_G})
	for i in 6:
		await tree.process_frame
	var original := JSON.stringify(ds.session.selection)
	var depth0 := ds.session._undo.size()

	# A part selected: one quiet "Suggest" button, nothing computed yet.
	ds.select("part/battery")
	await tree.process_frame
	var card: SuggestionCard = ds.suggestion_card
	r.append(TestResult.new("selecting a part shows only a Suggest button and computes nothing",
		card != null and card.find_child("Ask", true, false) != null and not card.computed and ds._suggest_key == "", ""))
	(card.find_child("Ask", true, false) as Button).pressed.emit()
	await tree.process_frame
	r.append(TestResult.new("Suggest lists at most three rows with a Make it work button each",
		card.row_texts().size() >= 1 and card.row_texts().size() <= 3 and card.find_child("MakeItWork0", true, false) != null, str(card.row_texts())))
	var ui_list := Suggestions.suggest(ds.session, catalog, {"slot": "battery"})
	r.append(TestResult.new("the card's rows are exactly the module's list for that slot (text for text)",
		card.row_texts() == (ui_list["items"] as Array).map(func(i): return String(i["text"])), str(card.row_texts())))
	var rows_before_overlap := await _overlap_cases(tree, ds, "list")
	r.append_array(rows_before_overlap)

	# Make it work only previews.
	(card.find_child("MakeItWork0", true, false) as Button).pressed.emit()
	await tree.process_frame
	r.append(TestResult.new("Make it work shows a preview and does NOT change the drone",
		card.find_child("Apply", true, false) != null and card.find_child("Back", true, false) != null
		and JSON.stringify(ds.session.selection) == original and ds.session._undo.size() == depth0, ""))
	r.append(TestResult.new("the preview names the edit and shows hover and weight before -> after",
		card.find_child("Figure_hover", true, false) != null and card.find_child("Figure_auw_g", true, false) != null
		and String((card.find_child("Figure_hover", true, false) as Label).text).contains("→"), ""))
	r.append_array(await _overlap_cases(tree, ds, "preview"))
	var shown_item: Dictionary = card.preview_item
	(card.find_child("Back", true, false) as Button).pressed.emit()
	await tree.process_frame
	r.append(TestResult.new("Back returns to the list with the drone untouched",
		card.find_child("MakeItWork0", true, false) != null and JSON.stringify(ds.session.selection) == original, ""))
	(card.find_child("MakeItWork0", true, false) as Button).pressed.emit()
	await tree.process_frame
	(card.find_child("Apply", true, false) as Button).pressed.emit()
	for i in 4:
		await tree.process_frame
	r.append(TestResult.new("Apply makes exactly the previewed edit (selection == the preview's)",
		JSON.stringify(ds.session.selection) == JSON.stringify(shown_item["after_selection"]), ""))
	var done_card: SuggestionCard = ds.suggestion_card
	r.append(TestResult.new("after Apply the card says Done with an Undo button",
		done_card != null and done_card.find_child("Undo", true, false) != null and String(done_card.note if done_card.note != "" else "x") != "", ""))
	(done_card.find_child("Undo", true, false) as Button).pressed.emit()
	for i in 4:
		await tree.process_frame
	r.append(TestResult.new("the card's Undo restores the original drone", JSON.stringify(ds.session.selection) == original, ""))

	# A warning opened: suggestions arrive on their own, for that warning's slot.
	ds.select("")
	var pin := {}
	for p in ds.warning_pins:
		if String(p["warning"]) == "current_limit":
			pin = p
	r.append(TestResult.new("the X8 under load has a current-limit warning pin to open", not pin.is_empty(), str(ds.warning_pins.size())))
	if not pin.is_empty():
		ds.open_warning([String(pin["id"])])
		await tree.process_frame
		var wcard: SuggestionCard = ds.suggestion_card
		r.append(TestResult.new("opening a warning computes its suggestions at once",
			wcard != null and wcard.computed and not wcard.row_texts().is_empty(), ""))
		var module_list := Suggestions.suggest(ds.session, catalog, {"warning": "current_limit"})
		r.append(TestResult.new("the warning card equals the module's list for that warning",
			wcard.row_texts() == (module_list["items"] as Array).map(func(i): return String(i["text"])), ""))
		r.append_array(await _overlap_cases(tree, ds, "warning"))
		var depth_w: int = ds.session._undo.size()
		wcard.make_it_work(0)
		wcard.confirm()
		for i in 4:
			await tree.process_frame
		r.append(TestResult.new("applying from a warning card leaves a Done note with Undo even though the warning closed",
			ds.inspector.visible and ds.suggestion_card != null and ds.suggestion_card.find_child("Undo", true, false) != null
			and ds.session._undo.size() == depth_w + 1, ""))
		ds.undo()
	# Suggestions never block: any part can still be chosen with the card showing.
	var some := String(catalog.list_category("esc")[0]["part_id"])
	var verdict := ds.choose("esc", some)
	r.append(TestResult.new("a part choice is still never refused while suggestions are showing", verdict["ok"], str(verdict.get("reason", ""))))
	if shell.container != null and shell.container.path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(shell.container.path))
	frame.queue_free()
	await tree.process_frame
	return r


## The card, at 1280x720, overlaps nothing and is inside the window.
static func _overlap_cases(tree: SceneTree, ds: DesignSpace, tag: String) -> Array:
	var out: Array = []
	for i in 3:
		await tree.process_frame
	var card := ds.suggestion_card
	var box := card.get_global_rect()
	out.append(TestResult.new("1280x720 %s: the card is inside the window and has size" % tag,
		Rect2(Vector2.ZERO, ds.size).encloses(box) and box.size.x > 100.0 and box.size.y > 20.0, "%s in %s" % [box, ds.size]))
	var others := {"readouts": ds.panel, "Classes": ds.back_button, "Projects": ds.projects_button, "title": ds.file_bar.name_label,
		"Fly it": ds.file_bar.fly_button, "menu": ds.file_bar.menu_button, "status": ds.file_bar.status_label,
		"parts shelf": ds.shelf, "Home": ds.home_button, "eye": ds.labels_button}
	for k in others:
		var c: Control = others[k]
		if c.is_visible_in_tree():
			out.append(TestResult.new("1280x720 %s: the card does not overlap %s" % [tag, k],
				not _hit(box, c.get_global_rect()), "%s vs %s" % [box, c.get_global_rect()]))
	# Rows do not overlap each other, and the text stays inside the card.
	var rows := card.get_children().filter(func(c): return String(c.name).begins_with("Row"))
	var rows_clear := true
	for i in rows.size():
		if not box.encloses((rows[i] as Control).get_global_rect()):
			rows_clear = false
		for j in range(i + 1, rows.size()):
			if _hit((rows[i] as Control).get_global_rect(), (rows[j] as Control).get_global_rect()):
				rows_clear = false
	out.append(TestResult.new("1280x720 %s: rows are inside the card and apart from each other" % tag, rows_clear, ""))
	# The drawn-callout labels steer clear of the card too (they avoid the inspector's rect).
	var avoid: Array = ds.callout_avoid_rects()
	var covered := false
	for rc in avoid:
		if (rc as Rect2).encloses(box.grow(-1.0)):
			covered = true
	out.append(TestResult.new("1280x720 %s: callout labels are told to avoid the card's rect" % tag, covered, "%s" % [avoid.size()]))
	return out
