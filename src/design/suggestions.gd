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


## {context, base, items, stats}. `opts`: slot ("battery", "battery#2", "motor"), category (same, primary slot),
## warning (a Build warning id: its slot is the focus), limit (default LIMIT).
## Items: {id, rank, kind "swap"|"add", slot, category, part_id, replaced, title, line, text, tier, class_note,
## score {warnings, capability}, before, after, delta, clears [{id, short}], adds [{id, short}], preview, after_selection}.
static func suggest(session: DesignSession, catalog: PartsCatalog, opts: Dictionary = {}) -> Dictionary:
	var out := {"context": {}, "base": {}, "items": [], "stats": {"candidates": 0, "built": 0, "checked": 0},
		"focus": [], "note": ""}
	var b0 := session.build(catalog)
	if b0 == null:
		out["note"] = "This drone does not build yet; fit its missing parts first."
		return out
	var base := _measure(b0)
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
	for cand in _candidates(session, catalog, focus):
		total += 1
		var trial := DesignSession.from_selection(session, String(cand["slot"]), String(cand["part_id"]))
		var b := trial.build(catalog)
		if b == null:
			continue
		built += 1
		var quick := _quick(b)
		if bool(base_quick["can_hover"]) and not bool(quick["can_hover"]):
			continue
		cand["gain"] = _relative_gain(base_quick, quick)
		cand["tier"] = 0 if ClassFit.verdict(session.drone_class, String(cand["category"]), String(cand["part_id"]), catalog)["fits"] else 1
		var key := String(cand["group"])
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(cand)
	out["stats"]["candidates"] = total
	out["stats"]["built"] = built
	# Stage B: the warning check on the best of each group.
	var per_group := FULL_PER_GROUP_FOCUSED if groups.size() <= 2 and (focus["slots"] as Array).size() <= 1 else FULL_PER_GROUP_WIDE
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
	for cand in chosen:
		var item := _full_item(session, catalog, cand, base, base_ids)
		checked += 1
		if not item.is_empty() and _offered(item):
			items.append(item)
	out["stats"]["checked"] = checked
	items.sort_custom(_better)
	if limit > 0 and items.size() > limit:
		items = items.slice(0, limit)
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
	var bits := id.split(":")
	if bits.size() != 3 or not (bits[0] in ["swap", "add"]):
		return {}
	var kind := String(bits[0])
	var category := String(bits[1])
	var part_id := String(bits[2])
	var b0 := session.build(catalog)
	if b0 == null or catalog.get_part(part_id).is_empty() or String(catalog.get_part(part_id).get("category", "")) != ProjectSchema.base_category(category):
		return {}
	var slot := category
	if kind == "add":
		slot = _next_slot(session, category)
	elif not session.selection.has(slot):
		return {}
	var cand := {"id": id, "kind": kind, "slot": slot, "category": ProjectSchema.base_category(slot), "part_id": part_id,
		"group": category}
	var trial := DesignSession.from_selection(session, slot, part_id)
	var b := trial.build(catalog)
	if b == null:
		return {}
	return _full_item(session, catalog, cand, _measure(b0), _serious(b0))


## Applies the suggestion `item` (as returned by `suggest`) through PartEdit: undoable, one step. Refused (nothing
## touched) when the drone has changed since the item was made, which the preview would no longer describe.
## {ok, reason, slot, part_id, after (the figures now), selection, matches_preview}.
static func apply(session: DesignSession, catalog: PartsCatalog, item: Dictionary) -> Dictionary:
	if item.is_empty():
		return {"ok": false, "reason": "No such suggestion."}
	var fresh := item_for(session, catalog, String(item.get("id", "")))
	if fresh.is_empty() or JSON.stringify(fresh["after_selection"]) != JSON.stringify(item.get("after_selection", {})):
		return {"ok": false, "reason": "The drone changed since this was suggested; ask again."}
	var done: Dictionary
	if String(item["kind"]) == "add":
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
			and JSON.stringify(after) == JSON.stringify(item["after"])}


# ---------------------------------------------------------------------------
# Candidates
# ---------------------------------------------------------------------------

static func _context(session: DesignSession, b: Build) -> Dictionary:
	var entry := DroneClass.by_id(session.drone_class)
	return {"drone_class": session.drone_class, "class_name": String(entry.get("name", session.drone_class)),
		"arm_count": b.geometry.count, "motor_count": b.motor_count()}


## Which slots to swap and whether to offer one more battery. {slots, add}.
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
	return {"slots": slots, "add": add}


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
			out.append({"id": "swap:%s:%s" % [slot, id], "kind": "swap", "slot": String(slot), "category": category,
				"part_id": id, "group": "swap:%s" % slot})
	if focus["add"] and session.selection.has("battery"):
		var next := _next_slot(session, "battery")
		for part in catalog.list_category("battery"):
			var id := String(part.get("part_id", ""))
			if id != "":
				out.append({"id": "add:battery:%s" % id, "kind": "add", "slot": next, "category": "battery",
					"part_id": id, "group": "add:battery"})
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
	for w in b.warnings():
		if w.severity != BuildWarning.Severity.CHARACTERISTIC:
			out[String(w.id) + "|" + String(w.item)] = {"id": String(w.id), "severity": w.severity, "short": w.short if w.short != "" else String(w.id)}
	return out


static func _weight(severity: int) -> int:
	return WEIGHT_IMPOSSIBLE if severity == BuildWarning.Severity.IMPOSSIBLE else WEIGHT_LIMITING


## Stage A figures: what is cheap (1-3 ms each) and moves with flight time. Hover time itself can cost 300 ms on a
## drone the prop tables extrapolate for, so only Stage B (the best few) pays for it.
static func _quick(b: Build) -> Dictionary:
	return {"rttw": b.reachable_thrust_to_weight(), "can_hover": b.can_hover(), "hover_a": b.hover_current_a(b.hover_throttle())}


## Stage A ordering: relative gain in air-reachable thrust:weight plus relative fall in hover current (the energy
## spent per minute of hover).
static func _relative_gain(base: Dictionary, now: Dictionary) -> float:
	var g := (float(now["rttw"]) - float(base["rttw"])) / maxf(float(base["rttw"]), 0.05)
	if float(base["hover_a"]) > 0.0 and float(now["hover_a"]) > 0.0:
		g += (float(base["hover_a"]) - float(now["hover_a"])) / float(base["hover_a"])
	return g


static func _full_item(session: DesignSession, catalog: PartsCatalog, cand: Dictionary, base: Dictionary, base_ids: Dictionary) -> Dictionary:
	var trial := DesignSession.from_selection(session, String(cand["slot"]), String(cand["part_id"]))
	var b := trial.build(catalog)
	if b == null:
		return {}
	var after := _measure(b)
	var ids := _serious(b)
	var clears: Array = []
	var adds: Array = []
	var score_w := 0
	for k in base_ids:
		if not ids.has(k):
			clears.append({"id": base_ids[k]["id"], "short": base_ids[k]["short"]})
			score_w += _weight(int(base_ids[k]["severity"]))
	for k in ids:
		if not base_ids.has(k):
			adds.append({"id": ids[k]["id"], "short": ids[k]["short"]})
			score_w -= _weight(int(ids[k]["severity"]))
	var hovers := bool(base["can_hover"])
	var capability := (float(after["flight_time_min"]) - float(base["flight_time_min"])) if hovers \
			else (float(after["reachable_thrust_to_weight"]) - float(base["reachable_thrust_to_weight"]))
	var fit := ClassFit.verdict(session.drone_class, String(cand["category"]), String(cand["part_id"]), catalog)
	var part := catalog.get_part(String(cand["part_id"]))
	var replaced_id := String(session.selection.get(cand["slot"], "")) if String(cand["kind"]) == "swap" else ""
	var item := {"id": String(cand["id"]), "rank": 0, "kind": cand["kind"], "slot": cand["slot"], "category": cand["category"],
		"part_id": cand["part_id"], "replaced": replaced_id,
		"tier": 0 if fit["fits"] else 1, "class_note": String(fit["reason"]),
		"score": {"warnings": score_w, "capability": capability},
		"before": base, "after": after, "delta": _delta(base, after),
		"clears": clears, "adds": adds,
		"after_selection": trial.selection.duplicate(true), "mass_g": float(part.get("mass_g", 0.0))}
	item["preview"] = _preview(item, catalog)
	item["title"] = String(item["preview"]["edits"][0]["text"])
	item["line"] = _line(item, base["can_hover"])
	item["text"] = "%s: %s" % [item["title"], item["line"]]
	return item


static func _delta(base: Dictionary, after: Dictionary) -> Dictionary:
	return {"auw_g": float(after["auw_g"]) - float(base["auw_g"]),
		"flight_time_min": float(after["flight_time_min"]) - float(base["flight_time_min"]),
		"thrust_to_weight": float(after["thrust_to_weight"]) - float(base["thrust_to_weight"]),
		"reachable_thrust_to_weight": float(after["reachable_thrust_to_weight"]) - float(base["reachable_thrust_to_weight"]),
		"hover_throttle": float(after["hover_throttle"]) - float(base["hover_throttle"])}


static func _offered(item: Dictionary) -> bool:
	var s: Dictionary = item["score"]
	if int(s["warnings"]) < 0:
		return false
	if int(s["warnings"]) > 0:
		return true
	var hovers := bool(item["before"]["can_hover"])
	return float(s["capability"]) > (MIN_HOVER_GAIN_MIN if hovers else MIN_TWR_GAIN)


static func _better(a: Dictionary, c: Dictionary) -> bool:
	if int(a["tier"]) != int(c["tier"]):
		return int(a["tier"]) < int(c["tier"])
	var aw := int(a["score"]["warnings"])
	var cw := int(c["score"]["warnings"])
	if aw != cw:
		return aw > cw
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
static func _preview(item: Dictionary, catalog: PartsCatalog) -> Dictionary:
	var category := String(item["category"])
	var label := String(PartSwap.CATEGORY_NAMES.get(category, category))
	var new_name := _part_name(catalog, String(item["part_id"]))
	var edit := {"op": item["kind"], "slot": item["slot"], "category": category, "part_id": item["part_id"],
		"from_part_id": item["replaced"]}
	if String(item["kind"]) == "add":
		edit["text"] = "Add a %s: %s" % [label.to_lower(), new_name]
		edit["from_name"] = ""
	else:
		var old_name := _part_name(catalog, String(item["replaced"]))
		var n := int(item["before"]["motor_count"])
		var count := "%d× " % n if category in ["motor", "propeller"] and n > 1 else ""
		edit["text"] = "%s: %s%s" % [label, count, new_name]
		edit["from_name"] = old_name
	edit["to_name"] = new_name
	var b: Dictionary = item["before"]
	var a: Dictionary = item["after"]
	var rows: Array = [
		_row("hover", "Hover", "%.1f min" % float(b["flight_time_min"]), "%.1f min" % float(a["flight_time_min"])),
		_row("auw_g", "Weight", _mass(float(b["auw_g"])), _mass(float(a["auw_g"]))),
		_row("thrust_to_weight", "Thrust:weight", "%.2f" % float(b["thrust_to_weight"]), "%.2f" % float(a["thrust_to_weight"])),
		_row("hover_throttle", "Hover throttle", "%.0f%%" % (float(b["hover_throttle"]) * 100.0), "%.0f%%" % (float(a["hover_throttle"]) * 100.0))]
	return {"edits": [edit], "figures": rows, "clears": item["clears"], "adds": item["adds"]}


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
	if not hovers:
		bits.append("lifts off: thrust:weight %.1f in air" % float(item["after"]["reachable_thrust_to_weight"]) if bool(item["after"]["can_hover"]) \
				else "thrust:weight %s in air" % _signed(float(d["reachable_thrust_to_weight"]), "", 1).strip_edges())
	elif absf(float(d["flight_time_min"])) >= 0.05:
		bits.append(_signed(float(d["flight_time_min"]), "min hover", 1))
	if absf(float(d["auw_g"])) >= 1.0:
		bits.append(_signed_mass(float(d["auw_g"])))
	var room := 3 - bits.size() - (1 if String(item["class_note"]) != "" else 0)
	for c in item["clears"]:
		if room <= 0:
			break
		bits.append("clears %s" % String(c["short"]).left(28))
		room -= 1
	if String(item["class_note"]) != "":
		bits.append("not made for this class")
	return ", ".join(bits)
