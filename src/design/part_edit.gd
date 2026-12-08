class_name PartEdit
extends RefCounted
## THE edit path for swap / add / remove on a DesignSession + catalog (any-part). The Design Space UI and the MCP
## server both call these three, so a click and a tool call give byte-identical results.
##
## SLOTS. A slot key is a category ("battery") or an extra instance of one ("battery#2": ProjectSchema.slot_index).
## Only the battery and the optional components (Build.OPTIONAL_COMPONENTS) have extra instances; every other
## category has exactly one slot.
##
## NO-LIMITS RULE. Fit problems (props that strike the frame, a pack that cannot hover, a board that does not bolt
## on) never block: the edit is applied and `warnings` carries them. Only true impossibilities refuse: an unknown
## slot, a part of the wrong category, an unknown id, taking off the frame, an empty slot with nothing to remove.
##
## EVERY result is a plain Dictionary: {ok, reason, slot, part_id, replaced, warnings, fit_problems}. `warnings` and
## `fit_problems` are `warning_view` dicts {id, severity, message, item, short} of the resulting build's
## non-characteristic warnings / the geometry subset (PartSwap.HARD_IDS). Undo/redo is the session's: one step each.

## The categories that can hold more than one instance.
static func is_multi(category: String) -> bool:
	return category == "battery" or Build.OPTIONAL_COMPONENTS.has(category)


## One BuildWarning as a plain dictionary.
static func warning_view(w: BuildWarning) -> Dictionary:
	return {"id": String(w.id), "severity": BuildWarning.severity_name(w.severity), "message": w.message,
		"item": String(w.item), "short": w.short}


static func _refuse(reason: String, slot: String = "") -> Dictionary:
	return {"ok": false, "reason": reason, "slot": slot, "part_id": "", "replaced": "", "warnings": [], "fit_problems": []}


## The result's warnings, read off the session's build AFTER the edit.
## `judged_entries`: the warnings PartSwap.judge already worked out on the trial of THIS exact selection (judge's
## `_entries`); reused instead of building the aircraft and warning a second time (a UI click used to pay for that).
static func _finish(session: DesignSession, catalog: PartsCatalog, slot: String, part_id: String, replaced: String, judged_entries: Variant = null) -> Dictionary:
	var shown: Array = []
	var problems: Array = []
	var entries: Array = []
	if judged_entries is Array:
		entries = judged_entries
	else:
		var b := session.build(catalog)
		if b != null:
			entries = BuildWarning.by_severity(b.warnings())
	for w in entries:
		if w.severity != BuildWarning.Severity.CHARACTERISTIC:
			shown.append(warning_view(w))
		if PartSwap.HARD_IDS.has(w.id):
			problems.append(warning_view(w))
	return {"ok": true, "reason": "", "slot": slot, "part_id": part_id, "replaced": replaced,
		"warnings": shown, "fit_problems": problems}


## Puts `part_id` in the slot that already exists (a category or "category#N"). Swapping to "" is `remove`.
static func swap(session: DesignSession, catalog: PartsCatalog, slot: String, part_id: String) -> Dictionary:
	if slot == "frame":
		var verdict := session.swap_frame(catalog, part_id)
		if not verdict["ok"]:
			return _refuse(String(verdict["reason"]), slot)
		return _finish(session, catalog, slot, part_id, "", verdict.get("_entries", null))
	if not session.selection.has(slot) and not ProjectSchema.is_visual(slot):
		return _refuse("%s is not a part of this drone." % slot, slot)
	if part_id == "":
		return _refuse("Use remove to take %s off." % slot, slot)
	var replaced := String(session.selection[slot])
	var judged := session.swap(catalog, slot, part_id)
	if not judged["ok"]:
		var refused := _refuse(String(judged["reason"]), slot)
		refused["verdict"] = judged   # PartSwap's own verdict, for the UI callers that read it (in-process only)
		return refused
	var done := _finish(session, catalog, slot, part_id, replaced, judged.get("_entries", null))
	done["verdict"] = judged
	return done


## Fits `part_id` as one MORE of `category`: the primary slot if it is empty (a removed part goes back where it
## was), else the next free "category#N". A category without extra instances whose slot is taken is refused (swap
## it instead).
static func add(session: DesignSession, catalog: PartsCatalog, category: String, part_id: String) -> Dictionary:
	if not ProjectSchema.all_categories().has(category) and not ProjectSchema.is_visual(category):
		return _refuse("%s is not a part category." % category, category)
	if category == "frame":
		return _refuse("The frame is the drone; swap it instead.", category)
	if part_id == "":
		return _refuse("Nothing to add: no part given.", category)
	var slot := category
	if ProjectSchema.is_visual(category):
		# Absent means "as the class model draws it": already fitted, so swap it (or remove it first).
		var fitted := String(session.selection.get(category, "")) != "" \
				or (not session.selection.has(category) and SwapLook.class_draws(session.drone_class, category))
		if fitted:
			return _refuse("This drone already has its %s; swap it instead." % String(PartSwap.CATEGORY_NAMES.get(category, category)).to_lower(), category)
	elif String(session.selection.get(category, "")) != "":
		if not is_multi(category):
			return _refuse("A drone has one %s; swap it instead." % String(PartSwap.CATEGORY_NAMES.get(category, category)).to_lower(), category)
		var n := 2
		while session.selection.has(ProjectSchema.slot_name(category, n)):
			n += 1
		slot = ProjectSchema.slot_name(category, n)
	var judged := PartSwap.judge(session, catalog, slot, part_id, false)
	if not judged["ok"]:
		return _refuse(String(judged["reason"]), slot)
	if session.selection.has(slot):
		session.swap(catalog, slot, part_id)   # an emptied primary: one undo step, same as any swap
	else:
		session.add_slot(slot, part_id)
	return _finish(session, catalog, slot, part_id, "", judged.get("_entries", null))


## Several swaps / adds ({slot, part_id} each, all to different slots) as ONE undo step and one change. Refused whole,
## nothing touched, when any of them would be.
static func many(session: DesignSession, catalog: PartsCatalog, edits: Array) -> Dictionary:
	var parts := {}
	var trial := DesignSession.from_selection(session, "frame", String(session.selection["frame"]))
	var judged := {}
	for e in edits:
		var slot := String(e["slot"])
		if slot == "frame":
			return _refuse("The frame is swapped on its own.", slot)
		judged = PartSwap.judge(trial, catalog, slot, String(e["part_id"]), false)
		if not judged["ok"]:
			return _refuse(String(judged["reason"]), slot)
		trial.selection[slot] = String(e["part_id"])
		parts[slot] = String(e["part_id"])
	session.set_slots(parts)
	return _finish(session, catalog, String(edits[0]["slot"]), String(edits[0]["part_id"]), "", judged.get("_entries", null))


## Takes the slot's part off: an extra instance is deleted, a primary is set to "" (a REQUIRED one too: the drone
## still builds and says "cannot fly"). The frame is refused with its reason.
static func remove(session: DesignSession, catalog: PartsCatalog, slot: String) -> Dictionary:
	var replaced := String(session.selection.get(slot, ""))
	var verdict := session.remove(slot)
	if not verdict["ok"]:
		return _refuse(String(verdict["reason"]), slot)
	return _finish(session, catalog, slot, "", replaced)
