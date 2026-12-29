class_name FrameGoals
extends RefCounted
## Frame work item 16, frame goals: what the builder wants this drone to be and do, and how far the design is from it. No UI.
##
## ## The record
##
## `{purpose?, auw_g?, payload_g?, top_speed_kmh?, flight_time_min?, crash_speed_ms?}`, sparse. Every number is THE BUILDER'S OWN: the
## app suggests none and fills none in. An absent key is "no target", which means NO COMPARISON for it (never a made-up goal); a record
## with nothing in it is no goals at all, and that is every file written before this existed. A target is kept only when it is a finite
## number above zero; anything else is dropped, so a bad entry never turns into a figure. Kept in the session's mission block under
## "targets" (beside the Tests tab's target margin), so it rides the project file and the design file ("targets"). Not a design change:
## no undo step and no rebuild. NOTHING HERE IS READ BY THE BUILD: a goal never changes the physics.
##
## `purpose` is one of PURPOSES. It is a label of what the frame is for; it is NOT the same list as `MissionGoals` (light, tough, ...),
## which orders warnings and steers suggestions, and setting it changes neither.
##
## ## What each goal is compared against (the app's own figure, never a new calculation)
##
##   - Mass (auw_g): `Build.all_up_weight_g`, the Mass readout, the sum of the build sheet's parts table. Tag: the weakest of that
##     table's row sources (an "est." row makes it an estimate). Meets when the build is at or under the target.
##   - Payload (payload_g): the app has NO lift-capacity rule (nothing says how much a build can carry), so no capacity is claimed. The
##     row compares the payload carried now (`carried_g`: the payload part plus a class payload, 0 when none) with the target, and states the mass the drone
##     would have with the target payload on instead: the Mass readout less the fitted payload plus the target. Meets when the fitted
##     payload is at least the target.
##   - Top speed (top_speed_kmh): `Build.top_speed_kmh`, the Top speed readout ("est." on the panel: an estimate). Meets at or above.
##   - Flight time (flight_time_min): `Build.flight_time_min`, the Flight readout ("est.": an estimate). Meets at or above.
##   - Crash speed to survive (crash_speed_ms): every crash of the Crash block (`CrashCases.IDS`: nose, side, prop, and the three
##     landings) worked out AT THE TARGET SPEED with the design's own crush distance, and each read by `CrashReport.of`. The figure is
##     the weakest first-break margin over all of them (the lowest calculated row's times over). Meets when it is at least 1x (nothing
##     breaks). Tag: the weakest of that row's tag. A crash that cannot be worked out is said, never counted as a pass.
##
## Distance = current - target, in the goal's own unit (for the crash: times - 1x). `meets` says which side of the target it is on;
## a goal that is short is a warning on the screen, never a block and never a clamp.

const PURPOSES := ["freestyle", "racing", "long_flight", "filming", "carrying"]
const PURPOSE_LABELS := {"freestyle": "Freestyle", "racing": "Racing", "long_flight": "Long flight", "filming": "Filming", "carrying": "Carrying"}

const AUW := "auw_g"
const PAYLOAD := "payload_g"
const TOP_SPEED := "top_speed_kmh"
const FLIGHT := "flight_time_min"
const CRASH := "crash_speed_ms"
const KEYS := [AUW, PAYLOAD, TOP_SPEED, FLIGHT, CRASH]
## key -> {label, unit, more_is_better}.
const FIELDS := {
	AUW: {"label": "Mass", "unit": "g", "more": false},
	PAYLOAD: {"label": "Payload", "unit": "g", "more": true},
	TOP_SPEED: {"label": "Top speed", "unit": "km/h", "more": true},
	FLIGHT: {"label": "Flight time", "unit": "min", "more": true},
	CRASH: {"label": "Crash to survive", "unit": "m/s", "more": true},
}

## Which goals each frame tab shows (a product decision, not a physical fact): the goals whose figure that tab's work moves.
## The Sheet shows them all. A tab not named shows them all too.
const TAB_GOALS := {
	"sheet": [AUW, PAYLOAD, TOP_SPEED, FLIGHT, CRASH],
	"shape": [AUW, TOP_SPEED, FLIGHT, CRASH],
	"numbers": [AUW, TOP_SPEED, FLIGHT],
	"arms": [AUW, CRASH, TOP_SPEED, FLIGHT],
	"tests": [AUW, PAYLOAD, TOP_SPEED, FLIGHT, CRASH],
	"vibration": [AUW],
	"hardware": [AUW, CRASH],
	"layout": [AUW, PAYLOAD],
	"fit": [AUW, PAYLOAD],
	"print": [AUW],
	"cut": [AUW, CRASH],
	"build": [AUW],
	"bench": [TOP_SPEED, FLIGHT],
	"rules": [AUW],
	# Other parts' sheets: the goals the part moves.
	"spin": [TOP_SPEED, FLIGHT],
	"blade": [TOP_SPEED, FLIGHT],
	"harness": [AUW, FLIGHT],
	"payload": [AUW, PAYLOAD],
	"uptilt": [TOP_SPEED],
	# Blocks inside a tab (GoalStrip.block_id).
	"weight_saver": [AUW],
	"air": [TOP_SPEED, FLIGHT],
	"crash": [CRASH],
}

const NO_ARMS := "The crash cases cannot model the arms of a tube or moulded frame, so the crash goal cannot be worked out here (the Arms tab's push test still models the arm)."
## The speed and flight goals compare against the Build readouts, which fly the sim's calibrated drag, not the drawn shape's.
const AS_FLOWN := "as the sim flies it"
const NO_PAYLOAD := "no payload fitted"
const NO_CAPACITY := "The app has no rule for how much a build can lift, so this compares the payload fitted now with your figure."

## A test seam: names one deliberately wrong calculation (tests/test_frame_goals.gd). Always "" in the app.
static var plant := ""
## The slow figures (top speed, flight time, the crash cases) keyed on the session's revision, so a goal strip redrawn on
## every tab show does not rerun the physics. Any change through the session bumps `revision`, which drops the entry.
static var _memo := {}


static func _memo_key(session: DesignSession, catalog: PartsCatalog, what: String) -> String:
	return "%d:%d:%d:%s:%s" % [session.get_instance_id(), session.revision, catalog.get_instance_id() if catalog != null else 0, what, plant]


static func _remember(key: String, value: Variant) -> Variant:
	if _memo.size() > 256:
		_memo.clear()
	_memo[key] = value
	return value


## `data` as a clean record: a known purpose, and targets that are finite numbers above zero. Everything else is dropped.
static func normalise(data: Variant) -> Dictionary:
	var out := {}
	if not (data is Dictionary):
		return out
	var d: Dictionary = data
	var p: Variant = d.get("purpose", null)
	if p is String and PURPOSES.has(p):
		out["purpose"] = p
	for k in KEYS:
		var v: Variant = d.get(k, null)
		if (v is float or v is int) and is_finite(float(v)) and float(v) > 0.0:
			out[k] = float(v)
	return out


static func has_targets(record: Dictionary) -> bool:
	for k in KEYS:
		if record.has(k):
			return true
	return false


static func purpose_label(id: String) -> String:
	return str(PURPOSE_LABELS.get(id, ""))


## The goals a tab shows that the record sets (`compare` lists them in KEYS order).
static func for_tab(record: Dictionary, tab_id: String) -> Array:
	var out: Array = []
	for k in (TAB_GOALS.get(tab_id, KEYS) as Array):
		if record.has(k):
			out.append(k)
	return out


## One row per target set: `{key, label, unit, target, current, distance, meets, known, tag, reason, note, detail}`.
## `keys` limits the rows (a tab's goals); empty = every target set.
static func compare(session: DesignSession, catalog: PartsCatalog, record: Dictionary, keys: Array = []) -> Array:
	var rows: Array = []
	var clean := normalise(record)
	var wanted: Array = keys if not keys.is_empty() else KEYS
	var build: Build = null
	var built := false
	for k in KEYS:
		if not clean.has(k) or not wanted.has(k):
			continue
		if not built:
			build = session.build(catalog) if session != null and catalog != null else null
			built = true
		var row := _base(k, float(clean[k]))
		if build == null or not build.is_flyable():
			var miss := FrameTestReport.missing_parts(session, build) if session != null else []
			row["reason"] = "Fit %s to work this out." % " and ".join(PackedStringArray(miss.map(func(c: String) -> String: return "a " + c))) if not miss.is_empty() else "This design does not build, so it cannot be worked out."
		else:
			match k:
				AUW: _auw(row, session, catalog, build)
				PAYLOAD: _payload(row, build)
				TOP_SPEED: _figure(row, _cached(session, catalog, "top_speed", func() -> float: return build.top_speed_kmh()))
				FLIGHT: _figure(row, _cached(session, catalog, "flight", func() -> float: return build.flight_time_min()))
				CRASH: _crash(row, session, catalog)
		rows.append(row)
	return rows


static func _base(k: String, target: float) -> Dictionary:
	var f: Dictionary = FIELDS[k]
	return {"key": k, "label": f["label"], "unit": f["unit"], "target": target, "current": NAN, "distance": NAN, "meets": false,
		"known": false, "tag": SourceTag.NOT_SOURCED, "reason": "", "note": "", "detail": ""}


static func _settle(row: Dictionary, current: float, tag: String) -> void:
	row["current"] = current
	row["known"] = true
	row["tag"] = tag
	row["distance"] = current - float(row["target"])
	if plant == "distance_flipped":
		row["distance"] = float(row["target"]) - current
	var more: bool = FIELDS[row["key"]]["more"]
	if plant == "auw_more_is_better" and row["key"] == AUW:
		more = true
	row["meets"] = current >= float(row["target"]) if more else current <= float(row["target"])
	if plant == "strict_meets":
		row["meets"] = current > float(row["target"]) if more else current < float(row["target"])


static func _auw(row: Dictionary, session: DesignSession, catalog: PartsCatalog, build: Build) -> void:
	var sources: Array = []
	for r in DesignBuildSheet.part_rows(session, catalog, build):
		sources.append(str(r.get("source", "")))
	var tag := SourceTag.truth(SourceTag.DERIVED, {}, sources)
	if plant == "auw_tag_sourced":
		tag = SourceTag.SOURCED
	var auw := build.all_up_weight_g()
	if plant == "auw_without_payload":
		auw -= carried_g(build)
	_settle(row, auw, tag)


static func _payload(row: Dictionary, build: Build) -> void:
	var fitted := carried_g(build)
	_settle(row, fitted, SourceTag.ESTIMATE if fitted > 0.0 else SourceTag.ABSENT)
	# Nothing fitted is not a shortfall in what the drone can carry (there is no lift rule): said plainly, neither met nor short.
	row["neutral"] = is_zero_approx(fitted) and plant != "payload_none_short"
	var with_target := build.all_up_weight_g() - fitted + float(row["target"])
	if plant == "payload_not_swapped":
		with_target = build.all_up_weight_g() + float(row["target"])
	row["with_target_g"] = with_target
	row["note"] = NO_CAPACITY
	row["detail"] = "With your %s g payload on: %s g." % [_num(float(row["target"])), _num(with_target)]


## What the build carries now: the payload part (`Build.payload_part_mass_g`) and a class payload's mass (`Build.payload_mass_g`).
static func carried_g(build: Build) -> float:
	return build.payload_part_mass_g() + build.payload_mass_g


static func _figure(row: Dictionary, value: float) -> void:
	_settle(row, value, SourceTag.ESTIMATE)


## The weakest first break over every crash at the target speed.
static func _crash(row: Dictionary, session: DesignSession, catalog: PartsCatalog) -> void:
	var r := crash_at(session, catalog, float(row["target"]))
	if not bool(r["known"]):
		row["reason"] = str(r["reason"])
		row["grey"] = bool(r.get("no_arms", false))
		return
	_settle(row, float(r["times"]), str(r["tag"]))
	# The crash figure is times over, compared with 1x: the distance is times - 1.
	row["distance"] = float(r["times"]) - 1.0
	if plant == "crash_against_target":
		row["distance"] = float(r["times"]) - float(row["target"])
	row["meets"] = float(r["times"]) >= 1.0
	if plant == "crash_meets_inverted":
		row["meets"] = float(r["times"]) < 1.0
	row["unit"] = "x"
	row["crash_id"] = r["crash_id"]
	row["part"] = r["part"]
	row["detail"] = "Weakest at %s m/s: %s, %s." % [_num(float(row["target"])), str(r["part"]), str(CrashCases.LABELS.get(r["crash_id"], r["crash_id"])).to_lower()]


## `{known, reason, times, tag, crash_id, part, not_worked: [crash ids]}`: the lowest calculated first-break figure over every crash.
static func _cached(session: DesignSession, catalog: PartsCatalog, what: String, f: Callable) -> float:
	var k := _memo_key(session, catalog, what)
	return float(_memo[k]) if _memo.has(k) else float(_remember(k, f.call()))


static func crash_at(session: DesignSession, catalog: PartsCatalog, speed_ms: float) -> Dictionary:
	var k := _memo_key(session, catalog, "crash:%s" % str(speed_ms))
	if not _memo.has(k):
		_remember(k, _crash_at(session, catalog, speed_ms))
	return (_memo[k] as Dictionary).duplicate(true)


static func _crash_at(session: DesignSession, catalog: PartsCatalog, speed_ms: float) -> Dictionary:
	var out := {"known": false, "reason": "", "times": NAN, "tag": SourceTag.NOT_SOURCED, "crash_id": "", "part": "", "not_worked": [], "no_arms": false}
	var inp := FrameTestReport.inputs_of(session, catalog)
	var build: Build = inp["build"]
	var doc: AirframeDocument = inp["arms_doc"]
	# A tube or moulded frame has no drawn arms for the crash cases to break: the goal cannot be measured, and says why.
	if (bool(inp["tube"]) or bool(inp["moulded"])) and plant != "tube_crash_tried":
		out["no_arms"] = true
		out["reason"] = NO_ARMS if plant != "no_arms_old_text" else "This frame has no arms to model (a tube or moulded frame), so the crash goal cannot be worked out."
		return out
	if build == null or doc == null:
		out["reason"] = "No frame drawing to work the crashes out on."
		return out
	var arms := FrameTestReport.push_arms(inp, {})
	if arms.is_empty():
		out["no_arms"] = true
		out["reason"] = "The arms of this frame cannot be modelled, so a crash cannot be worked out."
		return out
	var ctx := CrashCases.context(build)
	var crush := CrashCases.crush_of(session.crash_state())
	var ids: Array = CrashCases.IDS
	if plant == "crash_nose_only":
		ids = [CrashCases.NOSE]
	if plant == "crash_two_arm_only":
		ids = [PushCases.TWO_ARM]
	for id in ids:
		var answer := CrashCases.evaluate(id, ctx, arms, doc, speed_ms, "front", crush)
		var rep := CrashReport.of(doc, inp["materials"], ctx, answer)
		var rows: Array = rep.get("rows", [])
		if not bool(rep["known"]) or rows.is_empty() or str(rows[0]["state"]) != "ok":
			(out["not_worked"] as Array).append(id)
			continue
		var t := float(rows[0]["times"])
		if not bool(out["known"]) or t < float(out["times"]):
			out["known"] = true
			out["times"] = t
			out["tag"] = SourceTag.truth(SourceTag.DERIVED, {}, [str(rows[0]["tag"])])
			out["crash_id"] = id
			out["part"] = str(rows[0]["part"])
	if not bool(out["known"]):
		out["reason"] = "None of the crashes could be worked out for this frame."
	return out


## "62 g over", "4.1 km/h short", "0.42x short of 1x": the distance in words, the unit the goal's own.
static func distance_text(row: Dictionary) -> String:
	if not bool(row["known"]):
		return ""
	var d := float(row["distance"])
	var more: bool = FIELDS[row["key"]]["more"]
	if row["key"] == CRASH:
		return "nothing breaks (%sx over 1x)" % _num(d) if bool(row["meets"]) else "%sx short of 1x: something breaks" % _num(-d)
	var unit := str(row["unit"])
	if is_zero_approx(d):
		return "on target"
	if more:
		return "%s %s above" % [_num(d), unit] if d > 0.0 else "%s %s short" % [_num(-d), unit]
	return "%s %s under" % [_num(-d), unit] if d < 0.0 else "%s %s over" % [_num(d), unit]


## One line for a goal row: "Mass: 712 g now, target 650 g, 62 g over".
static func line(row: Dictionary) -> String:
	var unit := str(row["unit"])
	var target_unit: String = FIELDS[row["key"]]["unit"]
	var head := "%s, target %s %s" % [str(row["label"]), _num(float(row["target"])), target_unit]
	if not bool(row["known"]):
		return "%s: not worked out. %s" % [head, str(row["reason"])]
	var now := "%sx" % _num(float(row["current"])) if unit == "x" else "%s %s" % [_num(float(row["current"])), unit]
	if bool(row.get("neutral", false)):
		return "%s: %s" % [head, NO_PAYLOAD]
	if row["key"] == PAYLOAD and is_zero_approx(float(row["current"])):
		now = "none fitted"
	var flown := " " + AS_FLOWN if (row["key"] == TOP_SPEED or row["key"] == FLIGHT) and plant != "no_flown_label" else ""
	return "%s: %s%s%s, %s" % [head, now, "" if now == "none fitted" else " now", flown, distance_text(row)]


## The second line under a speed or flight goal where the air block is on show: the drawn frame's figure (the air block's low-high
## span, `FrameAir.report_of`'s "low"/"high") and its distance from the target. "" for any other goal, or with no air report.
static func drawn_line(row: Dictionary, air: Dictionary) -> String:
	var k := str(row["key"])
	if (k != TOP_SPEED and k != FLIGHT) or not bool(air.get("ok", false)) or not air.has("low") or not air.has("high"):
		return ""
	var f := "top_kmh" if k == TOP_SPEED else "flight_min"
	var a := float((air["low"] as Dictionary)[f])
	var b := float((air["high"] as Dictionary)[f])
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var t := float(row["target"])
	var unit := str(FIELDS[k]["unit"])
	var span := _num(lo) if is_equal_approx(_num(lo).to_float(), _num(hi).to_float()) else "%s-%s" % [_num(lo), _num(hi)]
	var dist: String
	if lo >= t:
		dist = "meets the target"
	elif hi < t:
		var ds := _num(t - hi) if is_equal_approx(_num(t - hi).to_float(), _num(t - lo).to_float()) else "%s-%s" % [_num(t - hi), _num(t - lo)]
		dist = "%s %s short" % [ds, unit]
	else:
		dist = "on either side of the target"
	return "Drawn frame (the air block's figure): %s %s, %s" % [span, unit, dist]


static func _num(v: float) -> String:
	if absf(v) >= 100.0:
		return str(roundi(v))
	return str(snappedf(v, 0.1)) if absf(v) >= 10.0 else str(snappedf(v, 0.01))
