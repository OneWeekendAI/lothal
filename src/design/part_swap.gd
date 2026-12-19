class_name PartSwap
extends RefCounted
## Click to swap (PLAN Section 3, §4.1): which catalog parts can replace the one under the pointer,
## what each would do to the five readouts, and whether it is refused. Pure: no Node, no drawing,
## nothing kept between calls.
##
## A swap changes ONE id of the session's selection and builds the result through the session's own
## path (`DesignSession.build`, i.e. `Project.to_build`), so the preview, the applied swap and a
## direct `Build.from_ids` of the same selection are the same aircraft by construction.
##
## NOTHING IS REFUSED FOR FIT (policy: any part on any drone). Bolt holes that do not line up, props
## that strike the frame, a pack that cannot hover: the swap is applied and the build's warnings say
## so (`fit_problems` carries the geometry ones). Only a part of the wrong category, an unknown id or
## a required slot left empty is refused, and each says why.

## Pick slot (PickRegistry `part/<slot>`) -> the catalog categories its picker lists, in order.
## The receiver has no drawn mesh of its own and lives beside the stack; a guard wraps the props.
const SLOTS := {
	"battery": ["battery"],
	"motor": ["motor", "mount"],
	"prop": ["propeller", "guard"],
	"stack": ["flight_controller", "esc", "receiver", "buzzer", "gps"],
	"camera": ["camera"],
	"antennas": ["vtx", "antenna"],
}
const CATEGORY_NAMES := {"battery": "Battery", "motor": "Motors", "propeller": "Props",
	"mount": "Soft mounts", "guard": "Prop guards", "flight_controller": "Flight controller", "esc": "ESC",
	"receiver": "Receiver", "buzzer": "Buzzer", "gps": "GPS", "camera": "Camera", "vtx": "Video transmitter", "antenna": "Antenna",
	"gear": "Landing gear", "gimbal": "Cine camera / gimbal", "pod": "Payload pod"}
## The geometry warnings (shown as blocking-looking pins, never a refusal): fit problems of a swap.
const HARD_IDS := [&"motor_mount", &"prop_clearance", &"stack_mount", &"fc_stack_mount"]
const READOUT_KEYS := ["auw_g", "thrust_to_weight", "hover_throttle", "flight_time_min", "top_speed_kmh"]


## The slot whose tiles swap `category` ("mount" -> "motor"), "" for a category with no slot.
static func slot_of_category(category: String) -> String:
	for slot in SLOTS:
		if (SLOTS[slot] as Array).has(category):
			return String(slot)
	return ""


## The address a click on a tile selects for its slot, "" where the slot has no single drawn part to select (it is then opened,
## with nothing highlighted).
static func anchor_of_slot(slot: String) -> String:
	return String({"battery": "part/battery", "motor": "part/motor/FR", "prop": "part/prop/FL"}.get(slot, ""))


## The pick slot an address belongs to ("part/motor/FL" -> "motor"), or "" if it has no picker.
static func slot_of(address: String) -> String:
	var p := address.split("/")
	if p.size() < 2 or p[0] != "part":
		return ""
	return p[1] if SLOTS.has(p[1]) else ""


## May this category be left empty? Optional components can be "not fitted"; required ones cannot.
static func can_be_empty(category: String) -> bool:
	return ProjectSchema.OPTIONAL_CATEGORIES.has(category) or ProjectSchema.is_visual(category)


## The verdict on fitting `part_id` as `category`: {ok, reason, readouts, warnings}. `readouts` is
## what the session would show after the swap ({} when refused or unbuildable); `warnings` are the
## first sentences of the build's impossible and limiting warnings, for showing beside it.
## `with_readouts` false skips the readouts (the slow half): the picker's list needs only the verdict.
static func judge(session: DesignSession, catalog: PartsCatalog, category: String,
		part_id: String, with_readouts := true) -> Dictionary:
	var out := {"ok": false, "reason": "", "readouts": {}, "warnings": []}
	# `category` is a SLOT KEY: a category, or "category#N" for an extra instance (ProjectSchema.slot_index).
	var base := ProjectSchema.base_category(category)
	if not ProjectSchema.is_slot_key(category) or (not session.selection.has(category) and not ProjectSchema.is_extra_slot(category) and not ProjectSchema.is_visual(category)):
		out["reason"] = "%s is not a part of this drone." % category
		return out
	if part_id == "":
		if not can_be_empty(base):
			out["reason"] = "A drone cannot fly without its %s." % CATEGORY_NAMES.get(base, base).to_lower()
			return out
	else:
		var part := catalog.get_part(part_id)
		if part.is_empty():
			out["reason"] = "%s is not in the catalog." % part_id
			return out
		var actual := String(part.get("category", ""))
		if actual != base:
			out["reason"] = "%s is a %s part, not a %s." % [part.get("name", part_id), actual, base]
			return out
	var trial := DesignSession.from_selection(session, category, part_id)
	var b := trial.build(catalog)
	if b == null:
		out["reason"] = "That selection does not build."
		return out
	var warnings := BuildWarning.by_severity(b.warnings())
	# POLICY (any part on any drone): a misfit is never refused. The fit problems (HARD_IDS) are
	# listed under "fit_problems" and shown as warnings and warning pins; the swap goes through.
	var problems: Array = []
	for w in warnings:
		if HARD_IDS.has(w.id):
			problems.append(w)
	out["fit_problems"] = problems
	out["_entries"] = warnings   # in-process: PartEdit reuses them rather than building and warning the same selection again
	out["ok"] = true
	if with_readouts:
		out["readouts"] = DesignSession.readouts_of(b)
	var shown: Array = []
	for w in warnings:
		if w.severity != BuildWarning.Severity.CHARACTERISTIC:
			shown.append(first_sentence(w.message))
	out["warnings"] = shown
	return out


## The first sentence of a warning: up to the first ". " (so "5.0\"" and "30.5x30.5" survive).
static func first_sentence(message: String) -> String:
	var cut := message.find(". ")
	return message if cut < 0 else message.substr(0, cut + 1)


## The picker's rows for one category: every catalog part of it (and "not fitted" for an optional
## one), each {category, id, name, numbers, fitted, ok, reason, warnings}. No readouts: a row's
## deltas are worked out when it is hovered (DesignSpace.preview), so opening a picker builds each
## alternative once for its verdict and nothing more.
##
## `memo` (optional, kept by the caller for one catalog) remembers verdicts by the exact selection
## they judged, so reopening a picker after a swap in the same category builds nothing again: its
## rows' trial selections are the same ones as before.
static func options(session: DesignSession, catalog: PartsCatalog, category: String,
		memo: Variant = null) -> Array:
	# Null, not {}: a default dictionary could be one shared instance, keyed without the catalog.
	var m: Dictionary = memo if memo != null else {}
	var fitted := String(session.selection.get(category, ""))
	var ids: Array = []
	if can_be_empty(category):
		ids.append("")
	for part in catalog.list_category(category):
		ids.append(String((part as Dictionary).get("part_id", "")))
	var out: Array = []
	for id in ids:
		var trial: Dictionary = session.selection.duplicate()
		trial[category] = id
		var key := "%s|%s" % [category, var_to_str(trial)]
		if not m.has(key):
			if m.size() > 4000:
				m.clear()
			m[key] = judge(session, catalog, category, id, false)
		var v: Dictionary = m[key]
		var part := catalog.get_part(id) if id != "" else {}
		var shown_name := String(part.get("name", "Not fitted")) if id != "" else "Not fitted"
		var numbers := deciding_numbers(part, category)
		if category == "motor" and PartCaption.name_states_kv(shown_name):
			# The name already says the KV; a second, measured one beside it reads as two products.
			numbers = numbers.filter(func(n): return not String(n).ends_with(" KV"))
		out.append({"category": category, "id": id,
			"name": shown_name,
			"numbers": numbers, "fitted": id == fitted,
			"ok": v["ok"], "reason": v["reason"], "warnings": v["warnings"]})
	return out


## Two or three numbers that decide between parts of a category, as display strings.
static func deciding_numbers(part: Dictionary, category: String) -> Array:
	if part.is_empty():
		return []
	var s: Dictionary = part.get("specs", {})
	var g := "%.0f g" % float(part.get("mass_g", 0.0)) if float(part.get("mass_g", 0.0)) >= 10.0 \
		else "%.1f g" % float(part.get("mass_g", 0.0))
	match category:
		"battery":
			return ["%dS" % int(s.get("cells", 0)), "%d mAh" % int(s.get("mah", 0)), g,
				"%dC" % int(s.get("c_rating", 0))]
		"motor":
			return ["%02d%02d" % [int(round(float(s.get("stator_diameter_mm", 0)))),
				int(round(float(s.get("stator_height_mm", 0))))], "%d KV" % int(s.get("kv", 0)), g]
		"propeller":
			return ["%s x %s x %d" % [_trim(float(s.get("diameter_inches", 0))),
				_trim(float(s.get("pitch_inches", 0))), int(s.get("blades", 0))], g]
		"esc":
			return ["%d A" % int(s.get("continuous_a", 0)), "%d ch" % int(s.get("channels", 0)),
				String(part.get("mounting", {}).get("pattern", "")), g]
		"flight_controller":
			return [String(part.get("mounting", {}).get("pattern", "")), g]
		"guard":
			return [String(s.get("kind", "")).replace("_", " "), g]
		"mount":
			# Hardness and grommet count decide the pad's stiffness; its mass (milligrams) does not.
			return [String((part.get("catalog", {}) as Dictionary).get("shore_class", "")) + " Shore",
				"%d per motor" % int(s.get("grommets_per_motor", 0))]
	if category == "gps" and s.has("length_mm"):
		# The mast is what moves the centre of mass, so it is a deciding number beside the box.
		var mast := float(s.get("mast_height_mm", 0.0))
		return ["%s x %s mm" % [_trim(float(s["length_mm"])), _trim(float(s.get("width_mm", 0)))],
			"%s mm mast" % _trim(mast) if mast > 0.0 else "flat", g]
	if s.has("length_mm"):
		return ["%s x %s x %s mm" % [_trim(float(s["length_mm"])), _trim(float(s.get("width_mm", 0))),
			_trim(float(s.get("height_mm", 0)))], g]
	return [g]


static func _trim(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0")
