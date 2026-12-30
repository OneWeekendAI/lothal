class_name Suggestions
extends RefCounted
## Class-aware suggestions: which part swaps (or one more pack) would improve THIS drone, ranked, each explained in
## one line with numbers from the real Build path. Pure: no Node, nothing kept between calls. The Design Space card
## and the MCP `suggest` / `apply_suggestion` tools both call `suggest` and `apply`, so a click and a tool call see
## the same list and make the same edit.
##
## EVERY NUMBER IS A BUILD. A candidate is a copy of the session with ONE edit (`DesignSession.from_selection`),
## built through `DesignSession.build`, the path the Design Space reads. Nothing is estimated from a spec sheet.
## Applying goes through `PartEdit` (undoable, one step per edit) and lands on the very selection the preview
## showed (`after_selection`).
##
## NEVER A BLOCK. A suggestion is advice; every part stays pickable (no-limits policy). A candidate is only OFFERED
## when it makes the drone better; nothing is hidden or refused because of this module.
##
## WHAT IT CONSIDERS
## - swaps: every catalog part of a category (default battery, motor, propeller, ESC; or the category / slot named,
##   or the slot a warning belongs to, `WarningPins.ROW_SLOT`);
## - multi-instance: one MORE battery (every catalog pack, wired in parallel as PartEdit.add does), as battery#N.
## The class matters twice: a part the class says it is not made for (`ClassFit`) ranks BELOW every part it is made
## for (it is still offered when nothing better fits), and the arm count (`Build.motor_count`, 8 on an X8) is in the
## real mass, current and thrust of every motor / ESC / prop candidate because the Build counts every motor.
##
## RANKING (a tuple, best first): class tier (fits first), then warning score, then capability gain, then lighter,
## then id. Warning score = the weight of the serious warnings the edit CLEARS minus those it ADDS (impossible 3,
## limiting 1; characteristic ones are descriptions and do not count). Capability gain = hover time gained when the
## drone hovers, else air-reachable thrust:weight gained. An edit that adds serious warnings, makes a hovering drone
## unable to hover, or gains nothing is not offered.
##
## GOALS (FRAME-100 D1, MissionGoals). The design's goals (`session.goals()`, or `opts.goals`) change three things and add no limit:
## (1) after class tier, an edit that clears more of the warnings the goals name (counted, not weighted) ranks first;
## (2) after the warning score, the goals' own measure (lighter / hover time / thrust:weight, relative change) ranks before the
## default capability gain; (3) an edit that gains on a goal's measure past that measure's usual minimum is offered although the
## default rule would not have offered it. It still may not add serious warnings. No goals: everything as before.
##
## PAIRS. When NO single edit that may be offered clears a warning (the one opened, or on an unfocused ask the first such), the best COMBINATION OF TWO that does is offered, after the singles. Only for PAIR_TARGETS, the warnings with
## a cheap exact test, so "no single clears it" is checked on EVERY swap of every default category and every extra
## pack. A pair is a real Build of both edits, must clear the target outright, must come out ahead on the warning score
## and may add nothing more severe than what it clears. Pruned: PAIR_PER_GROUP best singles per group (half nearest to
## clearing the target, half by gain), every two groups crossed on the cheap test, PAIR_CHECKS of them fully checked. Both parts
## must be made for the class. A single that clears the opened warning from another slot is listed too, and those that clear it come first.
##
## ONE KIND OF PACK. No suggestion puts packs of two chemistries or two cell counts side by side (`_mixes_packs`): joined, the
## higher one would push current into the lower one.
## A whole-pack swap to another chemistry is still offered. Advice only; the person can fit anything.
##
## WIRE. Under "Wire overloaded" the gauges that clear it (the warning's own `gauge_that_clears`) are offered as one edit.
##
## COST IS BOUNDED BY COUNT, NOT BY LUCK. Stage A builds EVERY candidate (about 10 ms each: build, hover check,
## reachable thrust:weight, flight time). Stage B runs the 50 ms warning check on only the best FULL_PER_GROUP
## per group by relative capability gain (the group list is capped at FULL_MAX in all). Measured on this Mac:
## see tests/test_suggestions.gd, which asserts the counts and a time ceiling.

const DEFAULT_CATEGORIES := ["battery", "motor", "propeller", "esc"]
const LIMIT := 3
## Candidates per group that get the warning check when several groups are scanned / when one is.
const FULL_PER_GROUP_WIDE := 2
const FULL_PER_GROUP_FOCUSED := 8
const FULL_MAX := 16
## Smallest hover-time gain worth offering (min) and reachable thrust:weight gain (ratio) when it cannot hover.
const MIN_HOVER_GAIN_MIN := 0.05
const MIN_TWR_GAIN := 0.01
const WEIGHT_IMPOSSIBLE := 3
const WEIGHT_LIMITING := 1
const MINUS := "−"
## The warnings a pair may be looked for. `_margin` is the cheap test of each: >= 0 means clear.
const PAIR_TARGETS := ["cannot_hover", "current_limit", "pack_sag"]
const PAIR_PER_GROUP := 4
const PAIR_HALF := 2
## Full warning checks spent on singles that clear a target, and on pairs. With a warning open the focused groups get
## fewer, so the total stays within FULL_MAX.
const SINGLE_CHECKS := 3
const PAIR_CHECKS := 2
const FULL_PER_GROUP_WARNING := 4
## For a warning of PAIR_TARGETS: the singles that clear it are found by the cheap test instead.
const FULL_PER_GROUP_TARGET := 2
const WIRE_WARNING := "harness_ampacity"
const PAIR_JOIN := "+"


## {context, base, items, stats}. `opts`: slot ("battery", "battery#2", "motor"), category (same, primary slot),
## warning (a Build warning id: its slot is the focus), limit (default LIMIT).
## Items: {id, rank, kind "swap"|"add"|"wire"|"pair" (slot and part_id are then its first edit's), edits, after_harness, slot, category, part_id, replaced, title, line, text, tier, class_note,
## score {warnings, capability}, before, after, delta, clears [{id, short}], adds [{id, short}], preview, after_selection}.
static func suggest(session: DesignSession, catalog: PartsCatalog, opts: Dictionary = {}) -> Dictionary:
	var out := {"context": {}, "base": {}, "items": [], "stats": {"candidates": 0, "built": 0, "checked": 0},
		"focus": [], "note": ""}
	var b0 := session.build(catalog)
	if b0 == null:
		out["note"] = "This drone does not build yet; fit its missing parts first."
		return out
	var base := _measure(b0)
	var goals := MissionGoals.normalise(opts.get("goals", session.goals()))
	out["goals"] = goals
	out["context"] = _context(session, b0)
	out["base"] = base
	var limit := int(opts.get("limit", LIMIT))
	var focus := _focus(session, catalog, b0, opts)
	out["focus"] = focus["slots"]
	var base_ids := _serious(b0)
	var base_quick := _quick(b0)
	# Stage A: build every candidate.
	var groups := {}
	var built := 0
	var total := 0
	var skip_for := String(opts.get("warning", "")) if base_ids.values().any(func(w): return w["id"] == opts.get("warning", "") and w["id"] in PAIR_TARGETS) else ""
	for cand in _candidates(session, catalog, focus):
		total += 1
		if not _stage_a(session, catalog, cand, base_quick, skip_for, goals):
			built += 1 if cand.has("built") else 0
			continue
		built += 1
		var key := String(cand["group"])
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(cand)
	out["stats"]["candidates"] = total
	out["stats"]["built"] = built
	# Stage B: the warning check on the best of each group.
	var per_group := FULL_PER_GROUP_FOCUSED if groups.size() <= 2 and (focus["slots"] as Array).size() <= 1 else FULL_PER_GROUP_WIDE
	var opened := String(opts.get("warning", ""))
	if opened != "":
		per_group = mini(per_group, FULL_PER_GROUP_TARGET if opened in PAIR_TARGETS else FULL_PER_GROUP_WARNING)
	var chosen: Array = []
	var group_keys: Array = groups.keys()
	group_keys.sort()
	for key in group_keys:
		var list: Array = groups[key]
		list.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
			if int(a["tier"]) != int(c["tier"]):
				return int(a["tier"]) < int(c["tier"])
			if not is_equal_approx(float(a["gain"]), float(c["gain"])):
				return float(a["gain"]) > float(c["gain"])
			return String(a["part_id"]) < String(c["part_id"]))
		chosen.append_array(list.slice(0, per_group))
	if chosen.size() > FULL_MAX:
		chosen.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
			if int(a["tier"]) != int(c["tier"]):
				return int(a["tier"]) < int(c["tier"])
			if not is_equal_approx(float(a["gain"]), float(c["gain"])):
				return float(a["gain"]) > float(c["gain"])
			return String(a["id"]) < String(c["id"]))
		chosen = chosen.slice(0, FULL_MAX)
	var items: Array = []
	var checked := 0
	var seen := {}
	if opened == WIRE_WARNING:
		var wire := _wire_candidate(b0)
		if not wire.is_empty():
			chosen.push_front(wire)
	for cand in chosen:
		var item := _full_item(session, catalog, [cand], base, base_ids, goals)
		checked += 1
		seen[String(cand["id"])] = true
		if not item.is_empty() and _offered(item, goals):
			items.append(item)
	var pair := {}
	var b0_has := PAIR_TARGETS.filter(func(t): return _margin(b0, t) < 0.0)
	if not focus["slot_asked"]:
		var all := groups
		var targets := PAIR_TARGETS.filter(func(t): return base_ids.values().any(func(w): return String(w["id"]) == t) and (opened == "" or opened == t))
		for target in targets:
			if items.any(func(it): return _clears(it, target)):
				continue
			if opened != "" and all == groups:
				all = _all_groups(session, catalog, groups, base_quick, target, goals)
			# Every single that clears it, best first; those the warning check lets through are offered instead of a pair.
			var singles := _clearing_singles(all, target, seen)
			var single_found := false
			for cand in singles.slice(0, SINGLE_CHECKS):
				if checked >= FULL_MAX:
					break
				var item := _full_item(session, catalog, [cand], base, base_ids, goals)
				checked += 1
				seen[String(cand["id"])] = true
				if not item.is_empty() and _offered(item, goals) and _clears(item, target):
					items.append(item)
					single_found = true
					if opened == "":
						break   # unfocused, knowing there is one is enough
			# One not checked that could still be offered: assume it would be, never a pair where a single does.
			for cand in singles.slice(SINGLE_CHECKS):
				if not single_found and _cheap_score(b0_has, cand["build"]) >= 0:
					single_found = true
			if single_found:
				continue
			for edits in _pairs(session, catalog, all, target, b0_has, base_quick).slice(0, PAIR_CHECKS):
				if checked >= FULL_MAX:
					break
				var item := _full_item(session, catalog, edits, base, base_ids, goals)
				checked += 1
				if not item.is_empty() and _pair_offered(item, target, goals) and (pair.is_empty() or _better(item, pair)):
					pair = item
			if not pair.is_empty():
				# The warning it is offered for is the one its line names.
				pair["clears"].sort_custom(func(a, c): return String(a["id"]) == target and String(c["id"]) != target)
				_word(pair)
			break   # one pair search per ask, found or not: it is the costly part
	out["stats"]["checked"] = checked
	items.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
		if opened != "" and _clears(a, opened) != _clears(c, opened):
			return _clears(a, opened)
		return _better(a, c))
	if limit > 0:
		items = items.slice(0, maxi(limit - (0 if pair.is_empty() else 1), 1))
	if not pair.is_empty() and (limit <= 0 or items.size() < limit):
		items.append(pair)
	for i in items.size():
		items[i]["rank"] = i + 1
	out["items"] = items
	if items.is_empty():
		out["note"] = "Nothing better found among %d options." % built
	return out


## One candidate by id ("swap:esc:esc_x", "add:battery:battery_y"), measured fully, offered or not: what a click on
## a suggestion previews and what `apply` re-derives to check the drone has not moved. {} for a malformed id, an
## unknown slot or part, or a drone that does not build.
static func item_for(session: DesignSession, catalog: PartsCatalog, id: String) -> Dictionary:
	var b0 := session.build(catalog)
	if b0 == null:
		return {}
	var ids := id.split(PAIR_JOIN)
	var edits: Array = []
	for one in ids:
		var edit := _parse(session, catalog, one)
		if edit.is_empty() or edits.any(func(e): return e["slot"] == edit["slot"]):
			return {}
		edits.append(edit)
	if edits.size() > 2 or (edits.size() == 2 and edits.any(func(e): return e["kind"] == "wire")):
		return {}
	return _full_item(session, catalog, edits, _measure(b0), _serious(b0), session.goals())


## One edit's id as a candidate, {} when malformed or not for this drone.
static func _parse(session: DesignSession, catalog: PartsCatalog, id: String) -> Dictionary:
	var bits := id.split(":")
	if bits.size() != 3 or not (bits[0] in ["swap", "add", "wire"]):
		return {}
	var kind := String(bits[0])
	var category := String(bits[1])
	var part_id := String(bits[2])
	if kind == "wire":
		var gauges := _gauges(part_id)
		return {} if gauges.is_empty() or category != "harness" else _wire(gauges)
	if catalog.get_part(part_id).is_empty() or String(catalog.get_part(part_id).get("category", "")) != ProjectSchema.base_category(category):
		return {}
	var slot := category
	if kind == "add":
		slot = _next_slot(session, category)
	elif not session.selection.has(slot):
		return {}
	return {"id": id, "kind": kind, "slot": slot, "category": ProjectSchema.base_category(slot), "part_id": part_id,
		"group": category}


## Applies the suggestion `item` (as returned by `suggest`) through PartEdit: undoable, one step. Refused (nothing
## touched) when the drone has changed since the item was made, which the preview would no longer describe.
## {ok, reason, slot, part_id, after (the figures now), selection, matches_preview}.
static func apply(session: DesignSession, catalog: PartsCatalog, item: Dictionary) -> Dictionary:
	if item.is_empty():
		return {"ok": false, "reason": "No such suggestion."}
	var fresh := item_for(session, catalog, String(item.get("id", "")))
	if fresh.is_empty() or JSON.stringify(fresh["after_selection"]) != JSON.stringify(item.get("after_selection", {})) \
			or JSON.stringify(fresh["after_harness"]) != JSON.stringify(item.get("after_harness", {})):
		return {"ok": false, "reason": "The drone changed since this was suggested; ask again."}
	var done: Dictionary
	if String(item["kind"]) == "pair":
		done = PartEdit.many(session, catalog, item["edits"])
	elif String(item["kind"]) == "wire":
		session.set_harness_overrides(item["after_harness"])
		done = {"ok": true, "slot": item["slot"]}
	elif String(item["kind"]) == "add":
		done = PartEdit.add(session, catalog, String(item["category"]), String(item["part_id"]))
	else:
		done = PartEdit.swap(session, catalog, String(item["slot"]), String(item["part_id"]))
	if not done["ok"]:
		return {"ok": false, "reason": String(done["reason"])}
	var b := session.build(catalog)
	var after := _measure(b) if b != null else {}
	return {"ok": true, "reason": "", "slot": String(done["slot"]), "part_id": String(item["part_id"]),
		"after": after, "selection": session.selection.duplicate(true),
		"matches_preview": JSON.stringify(session.selection) == JSON.stringify(item["after_selection"])
			and JSON.stringify(session.harness_overrides) == JSON.stringify(item["after_harness"])
			and JSON.stringify(after) == JSON.stringify(item["after"])}


# ---------------------------------------------------------------------------
# Candidates
# ---------------------------------------------------------------------------

static func _context(session: DesignSession, b: Build) -> Dictionary:
	var entry := DroneClass.by_id(session.drone_class)
	return {"drone_class": session.drone_class, "class_name": String(entry.get("name", session.drone_class)),
		"arm_count": b.geometry.count, "motor_count": b.motor_count()}


## Which slots to swap and whether to offer one more battery. {slots, add, slot_asked: the caller named a slot}.
static func _focus(session: DesignSession, catalog: PartsCatalog, b: Build, opts: Dictionary) -> Dictionary:
	var slots: Array = []
	var wanted := String(opts.get("slot", opts.get("category", "")))
	if wanted == "" and String(opts.get("warning", "")) != "":
		for w in b.warnings():
			if String(w.id) == String(opts["warning"]):
				wanted = String(WarningPins.ROW_SLOT.get(w.item, ""))
				break
	if wanted != "" and wanted != "frame" and session.selection.has(wanted) and not catalog.list_category(ProjectSchema.base_category(wanted)).is_empty():
		slots.append(wanted)
	else:
		for cat in DEFAULT_CATEGORIES:
			if session.selection.has(cat):
				slots.append(cat)
	var add := false
	for s in slots:
		if ProjectSchema.base_category(String(s)) == "battery":
			add = true
	if wanted == "" or wanted == "frame":
		add = true
	return {"slots": slots, "add": add,
		"slot_asked": String(opts.get("slot", opts.get("category", ""))) != ""}


static func _next_slot(session: DesignSession, category: String) -> String:
	var n := 2
	while session.selection.has(ProjectSchema.slot_name(category, n)):
		n += 1
	return ProjectSchema.slot_name(category, n)


static func _candidates(session: DesignSession, catalog: PartsCatalog, focus: Dictionary) -> Array:
	var out: Array = []
	for slot in focus["slots"]:
		var category := ProjectSchema.base_category(String(slot))
		var fitted := String(session.selection.get(slot, ""))
		for part in catalog.list_category(category):
			var id := String(part.get("part_id", ""))
			if id == "" or id == fitted:
				continue
			var swap := {"id": "swap:%s:%s" % [slot, id], "kind": "swap", "slot": String(slot), "category": category,
				"part_id": id, "group": "swap:%s" % slot}
			if not _mixes_packs(session, catalog, [swap]):
				out.append(swap)
	if focus["add"] and session.selection.has("battery"):
		var next := _next_slot(session, "battery")
		for part in catalog.list_category("battery"):
			var id := String(part.get("part_id", ""))
			if id == "":
				continue
			var add := {"id": "add:battery:%s" % id, "kind": "add", "slot": next, "category": "battery",
				"part_id": id, "group": "add:battery"}
			if not _mixes_packs(session, catalog, [add]):
				out.append(add)
	return out


## Would these edits leave fitted packs of two chemistries, or two cell counts, side by side? False when no edit touches a pack.
static func _mixes_packs(session: DesignSession, catalog: PartsCatalog, edits: Array) -> bool:
	if not edits.any(func(e): return String(e.get("category", "")) == "battery"):
		return false
	var found := {}
	var after := _trial(session, edits).selection
	for slot in after:
		if ProjectSchema.base_category(String(slot)) == "battery":
			var specs: Dictionary = catalog.get_part(String(after[slot])).get("specs", {})
			found["%s %d" % [String(specs.get("chemistry", "LiPo")), int(specs.get("cells", 0))]] = true
	return found.size() > 1


# ---------------------------------------------------------------------------
# Pairs and wire
# ---------------------------------------------------------------------------

## The session with every edit of `edits` made.
static func _trial(session: DesignSession, edits: Array) -> DesignSession:
	var trial := DesignSession.from_selection(session, "frame", String(session.selection.get("frame", "")))
	for e in edits:
		if e["kind"] == "wire":
			trial.harness_overrides = session.harness_overrides.duplicate(true)
			trial.harness_overrides.merge(_gauges(String(e["part_id"])), true)
		else:
			trial.selection[String(e["slot"])] = String(e["part_id"])
	return trial


static func _replaced(session: DesignSession, edit: Dictionary) -> String:
	return String(session.selection.get(edit["slot"], "")) if String(edit["kind"]) == "swap" else ""


## Builds the candidate and notes its gain and tier. False when it does not build or would ground a drone that hovers,
## or (with `target`) is a misfit that does not clear that warning: no use as a single, and never half of a pair.
static func _stage_a(session: DesignSession, catalog: PartsCatalog, cand: Dictionary, base_quick: Dictionary, target := "", goals: Array = []) -> bool:
	var b := _trial(session, [cand]).build(catalog)
	if b == null:
		return false
	cand["built"] = true
	cand["tier"] = 0 if ClassFit.verdict(session.drone_class, String(cand["category"]), String(cand["part_id"]), catalog)["fits"] else 1
	if target != "" and int(cand["tier"]) > 0 and _margin(b, target) < 0.0:
		return false
	var quick := _quick(b)
	if bool(base_quick["can_hover"]) and not bool(quick["can_hover"]):
		return false
	cand["build"] = b
	cand["gain"] = _relative_gain(base_quick, quick) + _goal_stage_a(goals, base_quick, quick)
	return true


## `groups` plus the default categories (and one more pack) it did not scan.
static func _all_groups(session: DesignSession, catalog: PartsCatalog, groups: Dictionary, base_quick: Dictionary, target: String, goals: Array = []) -> Dictionary:
	var out := groups.duplicate()
	for cand in _candidates(session, catalog, {"slots": DEFAULT_CATEGORIES.filter(func(c): return session.selection.has(c)), "add": true}):
		var key := String(cand["group"])
		if not groups.has(key) and _stage_a(session, catalog, cand, base_quick, target, goals):
			if not out.has(key):
				out[key] = []
			(out[key] as Array).append(cand)
	return out


## How far `b` is from the target warning: below 0 it has it, as Build.warnings words each rule.
static func _margin(b: Build, target: String) -> float:
	match target:
		"current_limit":
			return b.max_throttle_fraction() - 0.99
		"pack_sag":
			return float(b.peak_thrust()["thrust_n"]) / b.max_total_thrust_n() - Build.SAG_WORTH_NAMING
		_:
			return 0.0 if b.can_hover() else minf(b.reachable_thrust_to_weight() - 1.0, -0.000001)


## The warning score of PAIR_TARGETS alone (no 50 ms check); `b0_has` are those the drone has now.
static func _cheap_score(b0_has: Array, b: Build) -> int:
	var score := 0
	for t in PAIR_TARGETS:
		var weight := WEIGHT_IMPOSSIBLE if t == "cannot_hover" else WEIGHT_LIMITING
		score += weight * (int(b0_has.has(t)) - int(_margin(b, t) < 0.0))
	return score


## Does `item` leave the drone without the warning `id`? (A current cap that only moves to another part is not cleared.)
static func _clears(item: Dictionary, id: String) -> bool:
	var of_id := func(w): return String(w["id"]) == id
	return (item["clears"] as Array).any(of_id) and not (item["adds"] as Array).any(of_id)


static func _pair_offered(item: Dictionary, target: String, goals: Array = []) -> bool:
	if not _clears(item, target) or int(item["score"]["warnings"]) <= 0 or not _offered(item, goals):
		return false
	if bool(item["before"]["can_hover"]) and not bool(item["after"]["can_hover"]):
		return false
	var cleared := 0
	for c in item["clears"]:
		if String(c["id"]) == target:
			cleared = maxi(cleared, _weight(int(c["severity"])))
	return not (item["adds"] as Array).any(func(w): return _weight(int(w["severity"])) > cleared)


## Best first: class fit, then `rank` (higher is better), then id.
static func _by_rank(a: Dictionary, c: Dictionary) -> bool:
	if int(a["tier"]) != int(c["tier"]):
		return int(a["tier"]) < int(c["tier"])
	if not is_equal_approx(float(a["rank"]), float(c["rank"])):
		return float(a["rank"]) > float(c["rank"])
	return String(a["id"]) < String(c["id"])


## Every candidate not in `seen` whose own build is free of the target warning, best first.
static func _clearing_singles(groups: Dictionary, target: String, seen: Dictionary) -> Array:
	var out: Array = []
	for key in groups:
		for cand in groups[key]:
			cand["margin"] = _margin(cand["build"], target)
			if not seen.has(cand["id"]) and float(cand["margin"]) >= 0.0:
				cand["rank"] = float(cand["gain"])
				out.append(cand)
	out.sort_custom(_by_rank)
	return out


## (After `_clearing_singles`, which notes each candidate's margin. Only parts made for the class: two misfits are no fix.)
## Two-edit candidates whose combined real Build is free of the target warning, best first: [[edit, edit], ...].
static func _pairs(session: DesignSession, catalog: PartsCatalog, groups: Dictionary, target: String, b0_has: Array, base_quick: Dictionary) -> Array:
	var short := {}
	for key in groups:
		var picks: Array = []
		for by_margin in [true, false]:
			var list: Array = (groups[key] as Array).filter(func(c): return int(c["tier"]) == 0)
			for cand in list:
				cand["rank"] = float(cand["margin"]) if by_margin else float(cand["gain"])
			list.sort_custom(_by_rank)
			var want: int = picks.size() + PAIR_HALF if by_margin else PAIR_PER_GROUP
			for cand in list:
				if picks.size() >= want:
					break
				if not picks.has(cand):
					picks.append(cand)
		short[key] = picks
	var keys: Array = short.keys()
	keys.sort()
	var found: Array = []
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			for one in short[keys[i]]:
				for two in short[keys[j]]:
					if one["slot"] == two["slot"] or _mixes_packs(session, catalog, [one, two]):
						continue
					var b := _trial(session, [one, two]).build(catalog)
					if b == null or _margin(b, target) < 0.0:
						continue
					var score := _cheap_score(b0_has, b)
					if score <= 0:
						continue
					var quick := _quick(b)
					if bool(base_quick["can_hover"]) and not bool(quick["can_hover"]):
						continue
					found.append({"edits": [one, two], "id": String(one["id"]) + PAIR_JOIN + String(two["id"]),
						"tier": maxi(int(one["tier"]), int(two["tier"])), "rank": 1000.0 * score + _relative_gain(base_quick, quick)})
	found.sort_custom(_by_rank)
	return found.map(func(f): return f["edits"])


## "main_lead_awg=12,motor_lead_awg=18" -> {key: gauge}; {} when malformed.
static func _gauges(text: String) -> Dictionary:
	var out := {}
	for bit in text.split(","):
		var kv := bit.split("=")
		if kv.size() != 2 or not (kv[0] in [Harness.MAIN_LEAD_AWG, Harness.MOTOR_LEAD_AWG]) or not WireGauge.gauges().has(int(kv[1])):
			return {}
		out[String(kv[0])] = int(kv[1])
	return out


static func _wire(gauges: Dictionary) -> Dictionary:
	var text := ",".join(PackedStringArray(gauges.keys().map(func(k): return "%s=%d" % [k, gauges[k]])))
	return {"id": "wire:harness:%s" % text, "kind": "wire", "slot": "harness", "category": "harness", "part_id": text, "group": "wire"}


## The gauge each overloaded lead's own warning names, as one edit; {} when there is none to name.
static func _wire_candidate(b0: Build) -> Dictionary:
	var gauges := {}
	for w in HarnessChecks.warnings_for(b0):
		if String(w.id) == WIRE_WARNING and int(w.values["gauge_that_clears"]) > 0:
			gauges[Harness.MAIN_LEAD_AWG if String(w.values["segment"]) == "main_lead" else Harness.MOTOR_LEAD_AWG] = int(w.values["gauge_that_clears"])
	return {} if gauges.is_empty() else _wire(gauges)


static func _wire_edits(edit: Dictionary, b0: Build) -> Array:
	var out: Array = []
	var gauges := _gauges(String(edit["part_id"]))
	for key in gauges:
		out.append({"op": "wire", "slot": "harness", "category": "harness", "part_id": "%s=%d" % [key, gauges[key]], "from_part_id": "",
			"text": "%s: %d AWG" % ["Main lead" if key == Harness.MAIN_LEAD_AWG else "Motor leads", gauges[key]],
			"from_name": "%d AWG" % int(b0.harness.value(key, b0)), "to_name": "%d AWG" % gauges[key]})
	return out


# ---------------------------------------------------------------------------
# Measuring
# ---------------------------------------------------------------------------

## The figures the preview shows. `with_top_speed` is false everywhere on purpose: top speed costs 230 ms and no
## suggestion is judged on it. Keys are the same for every call so before/after compare byte for byte.
static func _measure(b: Build) -> Dictionary:
	return {"auw_g": b.all_up_weight_g(), "thrust_to_weight": b.thrust_to_weight(),
		"reachable_thrust_to_weight": b.reachable_thrust_to_weight(), "hover_throttle": b.hover_throttle(),
		"flight_time_min": b.flight_time_min(), "can_hover": b.can_hover(), "motor_count": b.motor_count()}


## {warning id: severity} of the build's serious warnings (impossible, limiting).
static func _serious(b: Build) -> Dictionary:
	var out := {}
	for w in b.warnings(true):
		if w.severity != BuildWarning.Severity.CHARACTERISTIC:
			out[String(w.id) + "|" + String(w.item)] = {"id": String(w.id), "severity": w.severity, "short": w.short if w.short != "" else String(w.id)}
	return out


static func _weight(severity: int) -> int:
	return WEIGHT_IMPOSSIBLE if severity == BuildWarning.Severity.IMPOSSIBLE else WEIGHT_LIMITING


## Stage A figures: what is cheap (1-3 ms each) and moves with flight time. Hover time itself can cost 300 ms on a
## drone the prop tables extrapolate for, so only Stage B (the best few) pays for it.
static func _quick(b: Build) -> Dictionary:
	return {"rttw": b.reachable_thrust_to_weight(), "can_hover": b.can_hover(), "hover_a": b.hover_current_a(b.hover_throttle()),
		"auw_g": b.all_up_weight_g()}


## Stage A's extra term for a goal that cares about mass: the relative fall in all-up weight (the other goals' measures,
## thrust:weight and hover current, are already in `_relative_gain`).
static func _goal_stage_a(goals: Array, base: Dictionary, now: Dictionary) -> float:
	if not MissionGoals.measures(goals).has(MissionGoals.MEASURE_LIGHTER) or float(base["auw_g"]) <= 0.0:
		return 0.0
	return (float(base["auw_g"]) - float(now["auw_g"])) / float(base["auw_g"])


## Stage A ordering: relative gain in air-reachable thrust:weight plus relative fall in hover current (the energy
## spent per minute of hover).
static func _relative_gain(base: Dictionary, now: Dictionary) -> float:
	var g := (float(now["rttw"]) - float(base["rttw"])) / maxf(float(base["rttw"]), 0.05)
	if float(base["hover_a"]) > 0.0 and float(now["hover_a"]) > 0.0:
		g += (float(base["hover_a"]) - float(now["hover_a"])) / float(base["hover_a"])
	return g


## `edits`: one candidate, or the two of a pair.
static func _full_item(session: DesignSession, catalog: PartsCatalog, edits: Array, base: Dictionary, base_ids: Dictionary, goals: Array = []) -> Dictionary:
	var cand: Dictionary = edits[0]
	var trial := _trial(session, edits)
	var b := trial.build(catalog)
	if b == null:
		return {}
	var after := _measure(b)
	var ids := _serious(b)
	var clears: Array = []
	var adds: Array = []
	var score_w := 0
	var goal_w := 0
	for k in base_ids:
		if not ids.has(k):
			goal_w += int(MissionGoals.relevant(String(base_ids[k]["id"]), goals))
			clears.append({"id": base_ids[k]["id"], "short": base_ids[k]["short"], "severity": base_ids[k]["severity"]})
			score_w += _weight(int(base_ids[k]["severity"]))
	for k in ids:
		if not base_ids.has(k):
			goal_w -= int(MissionGoals.relevant(String(ids[k]["id"]), goals))
			adds.append({"id": ids[k]["id"], "short": ids[k]["short"], "severity": ids[k]["severity"]})
			score_w -= _weight(int(ids[k]["severity"]))
	var hovers := bool(base["can_hover"])
	var capability := (float(after["flight_time_min"]) - float(base["flight_time_min"])) if hovers \
			else (float(after["reachable_thrust_to_weight"]) - float(base["reachable_thrust_to_weight"]))
	var tier := 0
	var class_note := ""
	var mass := 0.0
	var plain: Array = []   # the edits as data: no Build travels in an item
	for e in edits:
		if e["kind"] != "wire":
			var fit := ClassFit.verdict(session.drone_class, String(e["category"]), String(e["part_id"]), catalog)
			tier = maxi(tier, 0 if fit["fits"] else 1)
			class_note = class_note if class_note != "" else String(fit["reason"])
			mass += float(catalog.get_part(String(e["part_id"])).get("mass_g", 0.0))
		plain.append({"id": String(e["id"]), "kind": e["kind"], "slot": e["slot"], "category": e["category"], "part_id": e["part_id"],
			"replaced": _replaced(session, e)})
	var id := PAIR_JOIN.join(PackedStringArray(edits.map(func(e): return String(e["id"]))))
	var item := {"id": id, "rank": 0, "kind": "pair" if edits.size() > 1 else cand["kind"], "edits": plain,
		"slot": cand["slot"], "category": cand["category"], "part_id": cand["part_id"], "replaced": plain[0]["replaced"],
		"tier": tier, "class_note": class_note,
		"score": {"warnings": score_w, "capability": capability, "goal_warnings": goal_w,
			"goal_gain": MissionGoals.gain_score(goals, base, after), "goal_offer": MissionGoals.worth_offering(goals, base, after)},
		"before": base, "after": after, "delta": _delta(base, after),
		"clears": clears, "adds": adds,
		"after_selection": trial.selection.duplicate(true), "after_harness": trial.harness_overrides.duplicate(true), "mass_g": mass}
	item["preview"] = _preview(item, catalog, session.build(catalog))
	item["title"] = " + ".join(PackedStringArray(item["preview"]["edits"].map(func(e): return String(e["text"]))))
	_word(item)
	return item


static func _word(item: Dictionary) -> void:
	item["line"] = _line(item, item["before"]["can_hover"])
	item["text"] = "%s: %s" % [item["title"], item["line"]]


static func _delta(base: Dictionary, after: Dictionary) -> Dictionary:
	return {"auw_g": float(after["auw_g"]) - float(base["auw_g"]),
		"flight_time_min": float(after["flight_time_min"]) - float(base["flight_time_min"]),
		"thrust_to_weight": float(after["thrust_to_weight"]) - float(base["thrust_to_weight"]),
		"reachable_thrust_to_weight": float(after["reachable_thrust_to_weight"]) - float(base["reachable_thrust_to_weight"]),
		"hover_throttle": float(after["hover_throttle"]) - float(base["hover_throttle"])}


static func _offered(item: Dictionary, goals: Array = []) -> bool:
	var s: Dictionary = item["score"]
	if int(s["warnings"]) < 0:
		return false
	if int(s["warnings"]) > 0:
		return true
	# A gain on what the design is for is worth offering at its own measure's minimum; it still may not add a serious warning (above).
	if not goals.is_empty() and bool(s.get("goal_offer", false)):
		return true
	var hovers := bool(item["before"]["can_hover"])
	return float(s["capability"]) > (MIN_HOVER_GAIN_MIN if hovers else MIN_TWR_GAIN)


static func _better(a: Dictionary, c: Dictionary) -> bool:
	if int(a["tier"]) != int(c["tier"]):
		return int(a["tier"]) < int(c["tier"])
	var ag := int(a["score"].get("goal_warnings", 0))
	var cg := int(c["score"].get("goal_warnings", 0))
	if ag != cg:
		return ag > cg
	var aw := int(a["score"]["warnings"])
	var cw := int(c["score"]["warnings"])
	if aw != cw:
		return aw > cw
	var agg := float(a["score"].get("goal_gain", 0.0))
	var cgg := float(c["score"].get("goal_gain", 0.0))
	if not is_equal_approx(agg, cgg):
		return agg > cgg
	var ac := float(a["score"]["capability"])
	var cc := float(c["score"]["capability"])
	if not is_equal_approx(ac, cc):
		return ac > cc
	if not is_equal_approx(float(a["after"]["auw_g"]), float(c["after"]["auw_g"])):
		return float(a["after"]["auw_g"]) < float(c["after"]["auw_g"])
	return String(a["id"]) < String(c["id"])


# ---------------------------------------------------------------------------
# Words
# ---------------------------------------------------------------------------

static func _part_name(catalog: PartsCatalog, id: String) -> String:
	var part := catalog.get_part(id)
	return String(part.get("name", id)) if not part.is_empty() else id


## The edit as a sentence and as fields, and the figure rows of the preview. Everything the card prints.
static func _preview(item: Dictionary, catalog: PartsCatalog, b0: Build) -> Dictionary:
	var edits: Array = []
	for e in item["edits"]:
		if String(e["kind"]) == "wire":
			edits.append_array(_wire_edits(e, b0))
			continue
		var category := String(e["category"])
		var label := String(PartSwap.CATEGORY_NAMES.get(category, category))
		var new_name := _part_name(catalog, String(e["part_id"]))
		var edit := {"op": e["kind"], "slot": e["slot"], "category": category, "part_id": e["part_id"],
			"from_part_id": e["replaced"]}
		if String(e["kind"]) == "add":
			edit["text"] = "Add a %s: %s" % [label.to_lower(), new_name]
			edit["from_name"] = ""
		else:
			var old_name := _part_name(catalog, String(e["replaced"]))
			var n := int(item["before"]["motor_count"])
			var count := "%d× " % n if category in ["motor", "propeller"] and n > 1 else ""
			edit["text"] = "%s: %s%s" % [label, count, new_name]
			edit["from_name"] = old_name
		edit["to_name"] = new_name
		edits.append(edit)
	var b: Dictionary = item["before"]
	var a: Dictionary = item["after"]
	var rows: Array = [
		_row("hover", "Hover", "%.1f min" % float(b["flight_time_min"]), "%.1f min" % float(a["flight_time_min"])),
		_row("auw_g", "Mass", _mass(float(b["auw_g"])), _mass(float(a["auw_g"]))),
		_row("thrust_to_weight", "Thrust:weight", "%.2f" % float(b["thrust_to_weight"]), "%.2f" % float(a["thrust_to_weight"])),
		_row("hover_throttle", "Hover throttle", "%.0f%%" % (float(b["hover_throttle"]) * 100.0), "%.0f%%" % (float(a["hover_throttle"]) * 100.0))]
	return {"edits": edits, "figures": rows, "clears": _gone(item), "adds": item["adds"]}


static func _row(key: String, label: String, before: String, after: String) -> Dictionary:
	return {"key": key, "label": label, "before": before, "after": after, "text": "%s  %s → %s" % [label, before, after]}


static func _mass(g: float) -> String:
	return "%.2f kg" % (g / 1000.0) if absf(g) >= 1000.0 else "%.0f g" % g


static func _signed(v: float, unit: String, digits: int) -> String:
	var body := ("%." + str(digits) + "f") % absf(v)
	return "%s%s %s" % ["+" if v >= 0.0 else MINUS, body, unit]


static func _signed_mass(g: float) -> String:
	if absf(g) >= 1000.0:
		return "%s%.2f kg" % ["+" if g >= 0.0 else MINUS, absf(g) / 1000.0]
	return "%s%.0f g" % ["+" if g >= 0.0 else MINUS, absf(g)]


## "+3.1 min hover, −40 g, clears Current cap": at most three clauses, each a real delta.
static func _line(item: Dictionary, hovers: bool) -> String:
	var d: Dictionary = item["delta"]
	var bits: PackedStringArray = []
	if not hovers and (bool(item["after"]["can_hover"]) or absf(float(d["reachable_thrust_to_weight"])) >= 0.05):
		bits.append("lifts off: thrust:weight %.1f in air" % float(item["after"]["reachable_thrust_to_weight"]) if bool(item["after"]["can_hover"]) \
				else "thrust:weight %s in air" % _signed(float(d["reachable_thrust_to_weight"]), "", 1).strip_edges())
	elif hovers and absf(float(d["flight_time_min"])) >= 0.05:
		bits.append(_signed(float(d["flight_time_min"]), "min hover", 1))
	if absf(float(d["auw_g"])) >= 1.0:
		bits.append(_signed_mass(float(d["auw_g"])))
	# A pair or a gauge is offered FOR the warning it clears, so that clause is never the one squeezed out.
	var room := maxi(3 - bits.size() - (1 if String(item["class_note"]) != "" else 0), 1 if String(item["kind"]) in ["pair", "wire"] else 0)
	for c in _gone(item):
		if room <= 0:
			break
		bits.append("clears %s" % _clear_name(c))
		room -= 1
	if String(item["class_note"]) != "":
		bits.append("not made for this class")
	return ", ".join(bits)


## The warnings really gone: one that only moved to another part (a current cap from the pack to the ESC) is not.
static func _gone(item: Dictionary) -> Array:
	return (item["clears"] as Array).filter(func(c): return _clears(item, String(c["id"])))


## What a cleared warning is called in a line: its pin's words ("Current cap"), else its short text.
static func _clear_name(c: Dictionary) -> String:
	return String((WarningPins.TABLE.get(StringName(c["id"]), {}) as Dictionary).get("tag", c["short"]))
