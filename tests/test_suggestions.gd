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


## How many single edits there should be, counted here from the parts list: every other part for each fitted slot of the kinds
## suggested, plus one more pack of each kind that matches the fitted one. For a drone with one pack.
static func _expected_singles(s: DesignSession, catalog: PartsCatalog) -> int:
	var n := 0
	for slot in s.selection:
		var category := ProjectSchema.base_category(String(slot))
		if not Suggestions.DEFAULT_CATEGORIES.has(category):
			continue
		for part in catalog.list_category(category):
			if String(part["part_id"]) != String(s.selection[slot]):
				n += 1
	var fitted: Dictionary = catalog.get_part(String(s.selection["battery"]))["specs"]
	for part in catalog.list_category("battery"):
		var specs: Dictionary = part["specs"]
		if String(specs.get("chemistry", "LiPo")) == String(fitted.get("chemistry", "LiPo")) and int(specs["cells"]) == int(fitted["cells"]):
			n += 1
	return n


## Nothing offered puts two chemistries or two cell counts side by side; a whole-pack swap to another chemistry still may be offered.
static func _one_chemistry(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var chem := func(id: String) -> String: return String(catalog.get_part(id)["specs"].get("chemistry", "LiPo"))
	# [case, class, a second pack already fitted]
	for case in [["5 inch", "five_inch", ""], ["mapper", "mapper", ""], ["6 inch with two packs", "six_inch", "same"], ["sub 250", "sub250_35", ""],
			["toothpick", "toothpick", ""]]:
		var s := DesignSession.default_for_class(case[1])
		if case[2] != "":
			s.selection["battery#2"] = s.selection["battery"]
		var mixed: Array = []
		var offered := 0
		for opts in [{"limit": 0}, {"limit": 0, "slot": "battery"}]:
			for item in Suggestions.suggest(s, catalog, opts)["items"]:
				offered += 1
				var found := {}
				for slot in item["after_selection"]:
					if ProjectSchema.base_category(String(slot)) == "battery":
						var id := String(item["after_selection"][slot])
						found["%s %d" % [chem.call(id), int(catalog.get_part(id)["specs"]["cells"])]] = true
				if found.size() > 1:
					mixed.append(item["id"])
		out.append(TestResult.new("%s: no suggestion mixes pack chemistries or cell counts" % case[0], mixed.is_empty(), "%d offered, mixed %s" % [offered, mixed]))
	var five := DesignSession.default_for_class("five_inch")
	var note := String(Suggestions.suggest(five, catalog, {"slot": "battery"})["note"])
	out.append(TestResult.new("the 5 inch with its pack selected is told plainly that nothing helps",
		note.begins_with("Nothing better found"), note))
	var mapper: Array = Suggestions.suggest(DesignSession.default_for_class("mapper"), catalog, {"limit": 0, "slot": "battery"})["items"]
	out.append(TestResult.new("a whole-pack swap to another chemistry is still offered",
		mapper.any(func(i): return i["kind"] == "swap" and chem.call(String(i["part_id"])) == "LiPo"), str(mapper.map(func(i): return i["id"]))))
	return out


static func run(tree: SceneTree) -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	r.append_array(_ranking(catalog))
	r.append_array(_class_and_arms(catalog))
	r.append_array(_apply_undo(catalog))
	r.append_array(_mcp_ui(catalog))
	r.append_array(_bounded(catalog))
	r.append_array(_one_chemistry(catalog))
	# One function per case: each returns its own result, so the failure count is the case count.
	for case in [_pair_only, _pair_last, _pair_words, _pair_numbers, _pair_no_single, _single_no_pair, _slot_no_pair, _pair_undo, _pair_redo,
			_pair_one_change, _pair_really_clears, _pair_adds_nothing_worse, _pair_worse_refused, _pair_half_bad_refused,
			_pair_budget_warning, _pair_budget_wide, _pair_budget_hard, _pair_mcp, _moved_not_cleared, _wire_offered, _wire_clears, _wire_undo, _wire_mcp]:
		var got: Variant = case.call(catalog)
		r.append(got if got is TestResult else TestResult.new("%s ran to its end" % case, false, "aborted"))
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
	# Battery item 2a: a MECHANISM fixture for tier order. On its default 1S 300 (now 29.3 mOhm, not 90) nothing is better,
	# so there is no list to order. The whoop starts on the shelf 2S 450 instead.
	whoop.selection["battery"] = "battery_2s_450"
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
	# The same part is judged per drone: a 4S pack is a misfit on the whoop but not on a 5 inch.
	# The 5 inch starts on the 4S 650 here: on its shipped pack no LiPo is better than what is fitted, so none is listed.
	var small := DesignSession.default_for_class("five_inch")
	small.selection["battery"] = "battery_4s_650"
	var five := Suggestions.suggest(small, catalog, {"slot": "battery", "limit": 40})
	var five_tier: Variant = null
	for it in five["items"]:
		if String(it["id"]) == "swap:battery:battery_4s_1300" or String(it["id"]) == "add:battery:battery_4s_1300":
			five_tier = it["tier"]
	var whoop_tier: Variant = null
	for it in wide["items"]:
		if String(it["id"]) == "swap:battery:battery_4s_1300":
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
	r.append(TestResult.new("every candidate is built, none left out, and no more than 16 get the warning check",
		int(wide["stats"]["built"]) == int(wide["stats"]["candidates"]) and int(wide["stats"]["candidates"]) == _expected_singles(s, catalog)
		and int(wide["stats"]["checked"]) <= 16, "%s, expected %d" % [wide["stats"], _expected_singles(s, catalog)]))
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
# Pairs (two edits when no one edit clears a warning), and the wire gauge
# ---------------------------------------------------------------------------

## An X8 whose prop is too much for its motors: no one part clears the current cap; a motor and a prop together do.
static func _pair_drone() -> DesignSession:
	var s := DesignSession.default_for_class("heavy_lift_x8")
	s.selection["motor"] = "motor_u12ii_kv120"
	s.selection["propeller"] = "prop_hobbywing_30x11"
	return s


static func _pair_item(s: DesignSession, catalog: PartsCatalog) -> Dictionary:
	for it in Suggestions.suggest(s, catalog, {"warning": "current_limit"})["items"]:
		if it["kind"] == "pair":
			return it
	return {}


static func _has_warning(s: DesignSession, catalog: PartsCatalog, id: String) -> bool:
	return s.build(catalog).warnings().any(func(w): return String(w.id) == id)


static func _pair_only(catalog: PartsCatalog) -> TestResult:
	var it := _pair_item(_pair_drone(), catalog)
	return TestResult.new("pair: a build no one change fixes is offered two, in different slots",
		not it.is_empty() and it["edits"].size() == 2 and it["edits"][0]["slot"] != it["edits"][1]["slot"], str(it.get("id", "none")))


static func _pair_last(catalog: PartsCatalog) -> TestResult:
	var items: Array = Suggestions.suggest(_pair_drone(), catalog, {})["items"]
	return TestResult.new("pair: unfocused, it is listed once, after the singles, inside the limit of three",
		items.size() == 3 and items.map(func(i): return i["kind"] == "pair") == [false, false, true], str(items.map(func(i): return i["id"])))


static func _pair_words(catalog: PartsCatalog) -> TestResult:
	var it := _pair_item(_pair_drone(), catalog)
	var ok := not it.is_empty()
	for e in it.get("edits", []):
		ok = ok and String(it["text"]).contains(String(catalog.get_part(String(e["part_id"]))["name"]))
	return TestResult.new("pair: the text names both parts, the net hover and weight, and the warning it clears",
		ok and String(it["text"]).contains("min hover") and String(it["text"]).contains("g, ") and String(it["text"]).contains("clears Current cap"), str(it.get("text", "")))


static func _pair_numbers(catalog: PartsCatalog) -> TestResult:
	var it := _pair_item(_pair_drone(), catalog)
	var hand := _pair_drone()
	for e in it.get("edits", []):
		hand.selection[String(e["slot"])] = String(e["part_id"])
	return TestResult.new("pair: its figures are the real Build with both edits made, byte for byte",
		not it.is_empty() and JSON.stringify(it["after"]) == JSON.stringify(_figures(hand, catalog)), "")


## Brute force: every single edit, fully checked.
static func _pair_no_single(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var by: Array = []
	var tried := 0
	for cand in Suggestions._candidates(s, catalog, {"slots": Suggestions.DEFAULT_CATEGORIES, "add": true}):
		tried += 1
		var one := Suggestions.item_for(s, catalog, String(cand["id"]))
		if not one.is_empty() and Suggestions._offered(one) and not one["clears"].filter(func(c): return c["id"] == "current_limit").is_empty() \
				and one["adds"].filter(func(c): return c["id"] == "current_limit").is_empty():
			by.append(one["id"])
	return TestResult.new("pair: brute force agrees no offerable single clears that warning, and a pair was offered",
		tried == _expected_singles(s, catalog) and by.is_empty() and not _pair_item(s, catalog).is_empty(),
		"%d tried, expected %d, %s" % [tried, _expected_singles(s, catalog), by])


static func _single_no_pair(catalog: PartsCatalog) -> TestResult:
	var items: Array = Suggestions.suggest(DesignSession.default_for_class("mapper"), catalog, {"warning": "current_limit", "limit": 0})["items"]
	return TestResult.new("pair: a build one change fixes lists that change first and no pair",
		not items.is_empty() and items[0]["edits"].size() == 1 and items[0]["clears"].any(func(c): return c["id"] == "current_limit")
		and not items.any(func(i): return i["kind"] == "pair"), str(items.map(func(i): return i["id"])))


static func _slot_no_pair(catalog: PartsCatalog) -> TestResult:
	var items: Array = Suggestions.suggest(_pair_drone(), catalog, {"slot": "propeller", "warning": "current_limit", "limit": 0})["items"]
	return TestResult.new("pair: asking about one slot never suggests changing another", not items.is_empty()
		and items.all(func(i): return i["slot"] == "propeller" and i["edits"].size() == 1), "")


static func _pair_undo(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var original := JSON.stringify(s.selection)
	var it := _pair_item(s, catalog)
	var done := Suggestions.apply(s, catalog, it)
	var moved := JSON.stringify(s.selection) == JSON.stringify(it.get("after_selection", {}))
	return TestResult.new("pair: apply makes both edits as previewed and ONE undo restores both, with no step left",
		done["ok"] and done["matches_preview"] and moved and s.undo() and JSON.stringify(s.selection) == original and not s.can_undo(), str(done.get("reason", "")))


static func _pair_redo(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var it := _pair_item(s, catalog)
	Suggestions.apply(s, catalog, it)
	s.undo()
	return TestResult.new("pair: one redo puts both back", s.redo() and JSON.stringify(s.selection) == JSON.stringify(it.get("after_selection", {})), "")


## Two change signals would refill the inspector (and recompute) in between, on a half-made edit.
static func _pair_one_change(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var it := _pair_item(s, catalog)
	var rev := s.revision
	Suggestions.apply(s, catalog, it)
	return TestResult.new("pair: applying is one change of the design, never a half-made one", s.revision == rev + 1, str(s.revision - rev))


static func _pair_really_clears(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var before := _has_warning(s, catalog, "current_limit")
	var done := Suggestions.apply(s, catalog, _pair_item(s, catalog))
	return TestResult.new("pair: the applied drone's own warnings no longer hold the one it was offered for",
		before and done["ok"] and not _has_warning(s, catalog, "current_limit"), str(_serious_ids(s, catalog)))


static func _pair_adds_nothing_worse(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var before := _serious_ids(s, catalog)
	var done := Suggestions.apply(s, catalog, _pair_item(s, catalog))
	var worse := s.build(catalog).warnings().filter(func(w): return w.severity == BuildWarning.Severity.IMPOSSIBLE)
	var came := _serious_ids(s, catalog).filter(func(k): return not before.has(k))
	return TestResult.new("pair: the applied drone has no impossible warning and fewer serious ones than before",
		done["ok"] and worse.is_empty() and came.size() < before.filter(func(k): return not _serious_ids(s, catalog).has(k)).size(), str(came))


## The gate itself: a pair that clears plenty but adds one warning more severe than its target is not offered.
static func _pair_worse_refused(catalog: PartsCatalog) -> TestResult:
	var it := _pair_item(_pair_drone(), catalog)
	if it.is_empty():
		return TestResult.new("pair: one that adds a worse warning is not offered", false, "no pair")
	var ok := Suggestions._pair_offered(it, "current_limit")
	it["score"]["warnings"] = 5
	it["adds"] = [{"id": "component_in_prop_disc", "short": "x", "severity": BuildWarning.Severity.IMPOSSIBLE}]
	return TestResult.new("pair: one that adds a worse warning is not offered", ok and not Suggestions._pair_offered(it, "current_limit"), "")


static func _pair_half_bad_refused(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var original := JSON.stringify(s.selection)
	var done := PartEdit.many(s, catalog, [{"slot": "motor", "part_id": "motor_hobbywing_x8g2"}, {"slot": "esc", "part_id": "nope"}])
	return TestResult.new("pair: when one half cannot be made neither is", not done["ok"] and JSON.stringify(s.selection) == original and not s.can_undo(), "")


static func _pair_budget_warning(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var t0 := Time.get_ticks_msec()
	var got := Suggestions.suggest(s, catalog, {"warning": "current_limit"})
	var ms := Time.get_ticks_msec() - t0
	# The better of two: the cost of the search, not of whatever else this Mac ran meanwhile.
	t0 = Time.get_ticks_msec()
	Suggestions.suggest(s, catalog, {"warning": "current_limit"})
	ms = mini(ms, Time.get_ticks_msec() - t0)
	return TestResult.new("pair: with a warning open the search holds the focused %d ms and 16 checks" % FOCUSED_MS,
		got["items"].any(func(i): return i["kind"] == "pair") and ms <= FOCUSED_MS and int(got["stats"]["checked"]) <= 16, "%d ms, %s" % [ms, got["stats"]])


static func _pair_budget_wide(catalog: PartsCatalog) -> TestResult:
	var s := _pair_drone()
	var t0 := Time.get_ticks_msec()
	var got := Suggestions.suggest(s, catalog, {})
	var ms := Time.get_ticks_msec() - t0
	return TestResult.new("pair: unfocused the search holds the %d ms and 16 checks" % UNFOCUSED_MS,
		got["items"].any(func(i): return i["kind"] == "pair") and ms <= UNFOCUSED_MS and int(got["stats"]["checked"]) <= 16, "%d ms, %s" % [ms, got["stats"]])


## A drone with many class-fitting pairs to try and three warnings to try them for: uncapped, it checks more.
## Counted, not timed: its singles alone cost most of the ceiling.
static func _pair_budget_hard(catalog: PartsCatalog) -> TestResult:
	var s := DesignSession.default_for_class("cinelifter")
	s.selection["propeller"] = "prop_10x5x2"
	s.selection["battery"] = "mapper_battery_6s3p_15000_liion"
	var t0 := Time.get_ticks_msec()
	var got := Suggestions.suggest(s, catalog, {})
	var ms := Time.get_ticks_msec() - t0
	return TestResult.new("pair: a drone with many pairs to try still holds the 16 checks",
		int(got["stats"]["checked"]) <= 16, "%d ms, %s" % [ms, got["stats"]])


## A project file through MCP: `parts` are fitted, then the item of `kind` that suggest lists is applied. {ok, project, item}.
static func _through_mcp(class_id: String, parts: Dictionary, warning: String, kind: String) -> Dictionary:
	var saved_root := ProjectLibrary.root
	var dir := ProjectSettings.globalize_path(SCRATCH)
	OS.execute("rm", ["-rf", dir])
	var core := McpCore.new(SCRATCH + "/builds", SCRATCH + "/parts.json")
	var made := _call(core, "create_project", {"name": "Sp", "drone_class": class_id})
	var id: String = made["result"]["id"]
	var rev := String(_call(core, "open_project", {"project": id})["result"]["revision"])
	for slot in parts:
		rev = String(_call(core, "swap_part", {"project": id, "revision": rev, "category": slot, "part_id": parts[slot]}).get("result", {}).get("revision", rev))
	var out := {"ok": false, "item": {}, "project": null}
	for it in _call(core, "suggest", {"project": id, "warning": warning}).get("result", {}).get("suggestions", {}).get("items", []):
		if it["kind"] == kind:
			out["item"] = it
	if not (out["item"] as Dictionary).is_empty():
		var applied := _call(core, "apply_suggestion", {"project": id, "revision": rev, "suggestion": out["item"]["id"]})
		out["ok"] = applied["ok"] and bool(applied["result"]["applied"]["matches_preview"])
		out["project"] = ProjectContainer.open(made["result"]["path"]).project
	ProjectLibrary.root = saved_root
	OS.execute("rm", ["-rf", dir])
	return out


static func _pair_mcp(_catalog: PartsCatalog) -> TestResult:
	var got := _through_mcp("heavy_lift_x8", {"motor": "motor_u12ii_kv120", "propeller": "prop_hobbywing_30x11"}, "current_limit", "pair")
	var ok: bool = got["ok"]
	for e in got["item"].get("edits", []):
		ok = ok and got["project"].parts[e["slot"]] == e["part_id"]
	return TestResult.new("pair: MCP suggest lists it and apply_suggestion writes both parts", ok, str(got["item"].get("id", "none")))


## The ESC swap on this X8 only moves the current cap from the ESC to another part.
static func _moved_not_cleared(catalog: PartsCatalog) -> TestResult:
	var s := DesignSession.default_for_class("heavy_lift_x8")
	s.selection["motor"] = "motor_u12ii_kv120"
	s.selection["esc"] = "esc_4in1_60a_30x30"
	var it := Suggestions.item_for(s, catalog, "swap:esc:esc_tmotor_flame_100a_14s_8x")
	var moved: bool = it.get("adds", []).any(func(w): return w["id"] == "current_limit") and it["clears"].any(func(w): return w["id"] == "current_limit")
	return TestResult.new("a current cap that only moves to another part is not called cleared", moved and not String(it["text"]).contains("Current cap")
		and not it["preview"]["clears"].any(func(w): return w["id"] == "current_limit"), str(it.get("text", "")))


static func _wire_item(s: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var items: Array = Suggestions.suggest(s, catalog, {"warning": "harness_ampacity"})["items"]
	return items[0] if not items.is_empty() and items[0]["kind"] == "wire" else {}


# Battery item 2a: a MECHANISM fixture for the wire suggestion. The cinewhoop's shipped 4S 650 is now 54.2 mOhm and no longer
# overloads its 18 AWG lead (test_class_leads holds that), so these run it on the shelf 4S 1300, which does.
static func _cinewhoop() -> DesignSession:
	var s := DesignSession.default_for_class("cinewhoop_3")
	s.selection["battery"] = "battery_4s_1300"
	return s


static func _wire_offered(catalog: PartsCatalog) -> TestResult:
	var s := _cinewhoop()
	var gauge := 0
	for w in s.build(catalog).warnings():
		if String(w.id) == "harness_ampacity":
			gauge = int(w.values["gauge_that_clears"])
	var it := _wire_item(s, catalog)
	return TestResult.new("wire: under Wire overloaded the warning's own gauge is offered first", gauge > 0 and not it.is_empty()
		and String(it["title"]) == "Main lead: %d AWG" % gauge and String(it["line"]).contains("clears Wire overloaded"), str(it.get("text", "none")))


static func _wire_clears(catalog: PartsCatalog) -> TestResult:
	var s := _cinewhoop()
	var done := Suggestions.apply(s, catalog, _wire_item(s, catalog))
	return TestResult.new("wire: applied, the overload is really gone and the figures are the preview's",
		done["ok"] and done["matches_preview"] and not _has_warning(s, catalog, "harness_ampacity"), str(done.get("reason", "")))


static func _wire_undo(catalog: PartsCatalog) -> TestResult:
	var s := _cinewhoop()
	var original := JSON.stringify(s.harness_overrides)
	var done := Suggestions.apply(s, catalog, _wire_item(s, catalog))
	return TestResult.new("wire: one undo puts the old gauge back", done["ok"] and JSON.stringify(s.harness_overrides) != original and s.undo()
		and JSON.stringify(s.harness_overrides) == original and not s.can_undo() and _has_warning(s, catalog, "harness_ampacity"), "")


static func _wire_mcp(_catalog: PartsCatalog) -> TestResult:
	var got := _through_mcp("cinewhoop_3", {"battery": "battery_4s_1300"}, "harness_ampacity", "wire")
	return TestResult.new("wire: MCP suggest lists it and apply_suggestion writes the gauge", got["ok"]
		and int(got["project"].harness.get("main_lead_awg", 0)) == 16, str(got["item"].get("id", "none")))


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
