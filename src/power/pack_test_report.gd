class_name PackTestReport
extends RefCounted
## The battery test report (battery item 9), the back end: ONE list of every battery check, each with its result, margin and
## source. No UI here. The frame's report (`FrameTestReport`) is the pattern: the same results, words, icons and row shape.
##
## ## Collect, never recalculate
##
## A row reads what another battery tab already works out: PackCanHold and PackRatingCheck (Power), PackLoadCases (Under load),
## PackHeat.flight (Power), PackCells (Cells), PackMap (Battery map), the assembled airframe's battery fit and the drone's own
## warnings. There is no second sum.
##
## ## The rules
##
##   - A margin is the limit over what the case asks of it (1 = at it). PASS needs YOUR target or more; LOOK is under it.
##   - FAIL only where a sum really reaches a limit (`reached`). An estimate short of its limit is LOOK.
##   - A wire or plug over its all-the-time rating only in a short case is LOOK, never FAIL: no 10 to 30 s figure is known.
##   - NOT PREDICTED means there is no check for it: never a pass.

const PASS := FrameTestReport.PASS
const LOOK := FrameTestReport.LOOK
const FAIL := FrameTestReport.FAIL
const NOT_PREDICTED := FrameTestReport.NOT_PREDICTED

## Our choice, not a standard: about a sixth of each limit kept in hand, since nearly every figure here is an estimate.
const NORMAL := "normal"
const PUSHED := "pushed"
const GROUPS := [NORMAL, PUSHED]
const GROUP_NAMES := {NORMAL: "In normal flight", PUSHED: "Pushed hard"}
const PUSHED_NOTE := "Long full throttle, hard use on a nearly empty pack, and a cold day: harder than most flying. A Fail here is still a limit reached."
## The cases that push hard. Every other row that has a check is normal flight; one with none is in neither.
const PUSHED_IDS := ["load_climb_full", "load_climb_low", "load_payload_full", "load_payload_low", "load_punch_low",
	"cold_hover", "cold_cruise", "cold_punch", "cold_climb", "cold_payload"]

const DEFAULT_TARGET := 1.2
const MIN_TARGET := 1.0
const MAX_TARGET := 10.0
const TARGET_LABEL := "Your target margin (your own number, not a standard)"
const TARGET_NOTE := "Margin is the limit divided by what the case asks. The default, 1.2, is our choice, not a standard. ASTM F3005 covers such batteries; its text is paid and unread."
const RULES := [
	"Margin is how many times over the pack, wire or plug holds: its limit divided by what the case asks of it.",
	"Volts: at each moment, the room is the pack's resting volts at the charge then left, less the low limit; the drop is how far the load pulls the volts under resting. The margin is room divided by drop at the tightest moment. The fall of resting volts as the pack empties is not counted as drop.",
	"A case row's margin is the smallest of its volts, heat and printed-current margins.",
	"Heat: the margin is the room from the air to the heat limit, divided by the temperature rise the sums give. A margin over 5 reads \"over 5 times\".",
	"Pass: the margin is at or above your target. Look at this: under your target, and no limit reached by the sums.",
	"Fail: the sums really reach a limit, estimate or not (the row then says \"estimate\").",
	"A wire or plug over its all-the-time rating in a punch or a climb is Look at this, never Fail: what it takes for 10 to 30 s is not known.",
	"Not predicted means there is no check for it yet. It is never a pass.",
]
const COLD_C := 0.0
## The margin a row shows at most; the exact figure still sorts and judges it.
const MARGIN_CAP := 5.0
## The cases that start from a hover or are one. None is predicted for a drone that cannot hover.
const HOVER_CASES := [["hover", "full"], ["hover", "low"], ["cruise", "full"], ["cruise", "low"], ["punch", "low"], ["climb", "low"], ["payload", "low"]]
const NEEDS_HOVER := "It starts from a hover, and this drone cannot hover."
const LOAD_IDS := ["hover", "cruise", "punch", "climb", "payload"]
const LOAD_NAMES := {"hover": "Hover", "cruise": "Cruise", "punch": "10 s punch", "climb": "30 s full climb", "payload": "30 s climb with payload"}
const FROM := {"full": "from full", "low": "from 20% left"}
## Stops that are the battery's own limits. The others ("motors", "ESC") are not.
const BATTERY_STOPS := [PackLoadCases.LOW_V, PackLoadCases.HEAT, PackLoadCases.PRINTED, PackLoadCases.EMPTY, PackLoadCases.NO_LIFT]

const FIX_SHEET := {"category": "battery", "tab": "sheet", "label": "Sheet tab"}
const FIX_POWER := {"category": "battery", "tab": "power", "label": "Power tab"}
const FIX_LOAD := {"category": "battery", "tab": "load", "label": "Under load tab"}
const FIX_CELLS := {"category": "battery", "tab": "cells", "label": "Cells tab"}
const FIX_MAP := {"category": "battery", "tab": "map", "label": "Battery map tab"}
const FIX_FIT := {"category": "frame", "tab": "fit", "label": "Frame's Fit tab"}

## What is not predicted, with the battery work item that will bring it.
const NOT_PREDICTED_ROWS := [
	{"id": "np_joints", "title": "Joints inside the pack", "reason": "No figure for a weld or solder joint. Comes with: joints, leads and plugs."},
	{"id": "np_burst", "title": "Wires and plugs for 10 to 30 s", "reason": "Only all-the-time ratings are known. Comes with: joints, leads and plugs."},
	{"id": "np_strap", "title": "The strap's hold on the pack", "reason": "No strap strength in the app. Comes with: holding the pack."},
	{"id": "np_crash", "title": "Crash damage to a cell", "reason": "No model of a dented or pierced cell. Comes with: crash and damage."},
	{"id": "np_fire", "title": "Fire", "reason": "No model of a cell catching fire. Comes with: crash and damage."},
	{"id": "np_worn", "title": "A worn pack", "reason": "Every figure is for a new pack. Comes with: life and care."},
	{"id": "np_uneven_packs", "title": "Two packs at different charge", "reason": "Packs are read as equally full. Comes with: more than one pack."},
]
const NP_SHELF_LEADS := {"id": "np_shelf_leads", "title": "The pack's own leads", "reason": "Their wire size is not known for a shelf pack. Comes with: joints, leads and plugs."}

const MISMATCH := "The packs do not match."
## The only warnings still said when the packs do not match: the rest are worked from a pack that does not exist.
const MISMATCH_WARNINGS := ["pack_cells_mismatch", "connector_mismatch", "connector_unrated"]

## Which row a battery or harness warning belongs to. One not named here gets its own row.
const WARNING_HOMES := {"pack_hot_in_flight": "flight_heat", "pack_cant_hold": "rating", "pack_cells": "weak_cell",
	"connector_mismatch": "wire_plug", "connector_rating": "wire_plug", "connector_unrated": "wire_plug",
	"harness_voltage_drop": "wire_main_lead"}


static func normalise_target(value: Variant) -> float:
	if not (value is float or value is int) or not is_finite(float(value)):
		return DEFAULT_TARGET
	return clampf(float(value), MIN_TARGET, MAX_TARGET)


## The whole list, in one go.
static func collect(session: DesignSession, catalog: PartsCatalog, target := DEFAULT_TARGET) -> Array:
	var rows: Array = []
	for stage in stages(session, catalog):
		rows.append_array((stage["run"] as Callable).call())
	return finish(rows, session, catalog, target)


## The list in pieces, so a screen can fill it as it goes: [{titles, run}]. Empty with no battery.
static func stages(session: DesignSession, catalog: PartsCatalog) -> Array:
	var build := session.build(catalog)
	if build == null or build.absent.has("battery"):
		return []
	if build.pack_cells_mismatch:
		return [{"titles": ["The load cases"], "run": func() -> Array: return _mismatch_rows(build)},
			{"titles": ["The pack fits the frame and clears the props"], "run": func() -> Array: return _fit_rows(build, session)}]
	var payload := DroneClass.payload_for(session.drone_class)
	var warm := {"build": build}
	var out: Array = [
		{"titles": ["Printed rating against the pack's resistance"], "run": func() -> Array: return [_rating_row(build)]},
	]
	out.append_array(_priming(warm))
	out.append_array([
		{"titles": LOAD_IDS.map(func(id: String) -> String: return LOAD_NAMES[id] + ", full and 20% left"),
			"run": func() -> Array: return _load_rows(build, payload)},
		{"titles": ["Heat over the flight"], "run": func() -> Array: return [_flight_row(build)]},
	])
	if build.pack_temp_c > COLD_C:
		var cold := {}
		out.append({"titles": [], "run": func() -> Array:
			cold["build"] = session.build(catalog)
			(cold["build"] as Build).set_pack_temp_c(COLD_C)
			return []})
		out.append_array(_priming(cold))
		out.append({"titles": ["A cold day, the same cases at 0 °C"], "run": func() -> Array:
			return _cold_rows(cold["build"], payload)})
	out.append({"titles": ["The weakest cell"], "run": func() -> Array: return [_cell_row(build)]})
	out.append({"titles": ["Main lead, motor leads and plug"], "run": func() -> Array: return _wire_rows(build)})
	out.append({"titles": ["The pack fits the frame and clears the props"], "run": func() -> Array: return _fit_rows(build, session)})
	return out


## The slow sums the load cases start from, one to a piece so no frame is held long: the motors at the cruise, then (under
## 25 °C) each pass of the flight's own temperature, then the flight's legs. They are kept, so the cases that follow only read
## them. No rows come of these pieces.
static func _priming(holder: Dictionary) -> Array:
	var pieces: Array[Callable] = [func(b: Build) -> void:
		if b.can_hover():
			PackCanHold.cruise_a(b)]
	var pass_temp := {}
	for i in 3:
		pieces.append(func(b: Build) -> void:
			if b.pack_temp_c < PackCold.REFERENCE_C and b.can_hover():
				var next := PackHeat.r_temp_pass(b, b.field_wind_mps, pass_temp.get("c", b.pack_temp_c))
				if not is_nan(next):
					pass_temp["c"] = next)
	pieces.append(func(b: Build) -> void:
		if b.can_hover():
			FlightLegs.legs(b, Build.AT_NOMINAL, b.field_wind_mps))
	var out: Array = []
	for piece in pieces:
		out.append({"titles": [], "run": func() -> Array:
			piece.call(holder["build"])
			return []})
	return out


## The rows of the stages, plus the warnings and the not-predicted ones, judged against `target`.
static func finish(rows: Array, session: DesignSession, catalog: PartsCatalog, target: float) -> Array:
	var build := session.build(catalog)
	if build == null or build.absent.has("battery"):
		return []
	var out := rows.duplicate(true)
	var warnings: Array = build.warnings(true)
	if build.pack_cells_mismatch:
		warnings = warnings.filter(func(w: BuildWarning) -> bool: return String(w.id) in MISMATCH_WARNINGS)
	_add_warnings(out, warnings)
	var np: Array = NOT_PREDICTED_ROWS.duplicate()
	if not BatteryCard.is_designed(build.battery):
		np.insert(1, NP_SHELF_LEADS)
	for one in np:
		out.append(_missing(one["id"], one["title"], one["reason"], {}))
	return rerate(out, target)


## The results again for another target: nothing is worked out again. Normal flight first, then pushed hard, then what is
## not predicted; worst first inside each.
static func rerate(rows: Array, target: float) -> Array:
	target = normalise_target(target)
	var judged: Array = []
	for r in rows:
		var row: Dictionary = (r as Dictionary).duplicate()
		row["group"] = ""
		if row["result"] != NOT_PREDICTED:
			row["group"] = PUSHED if row["id"] in PUSHED_IDS else NORMAL
			row["result"] = judge(row, target)
			if row["has_margin"]:
				row["target"] = target
		judged.append(row)
	var out: Array = []
	for group in GROUPS + [""]:
		var sorted := FrameTestReport.sorted(judged.filter(func(r: Dictionary) -> bool: return r["group"] == group))
		out.append_array(sorted.filter(func(r: Dictionary) -> bool: return r.get("first", false)))
		out.append_array(sorted.filter(func(r: Dictionary) -> bool: return not r.get("first", false)))
	return out


## THE rule, said once.
static func judge(row: Dictionary, target: float) -> String:
	if bool(row.get("reached", false)):
		return FAIL
	if bool(row.get("watch", false)) or (bool(row["has_margin"]) and float(row["margin"]) < target):
		return LOOK
	return PASS


## The counts of each group, worst first, and of what is not predicted: one line each.
static func summary_text(rows: Array) -> String:
	var lines := PackedStringArray()
	for group in GROUPS:
		lines.append("%s: %s" % [GROUP_NAMES[group], group_counts(rows, group)])
	lines.append("Not predicted: %d" % FrameTestReport.counts(rows)[NOT_PREDICTED])
	return "\n".join(lines)


static func group_counts(rows: Array, group: String) -> String:
	var c := FrameTestReport.counts(rows.filter(func(r: Dictionary) -> bool: return r["group"] == group))
	return "%d fail, %d to look at, %d pass" % [c[FAIL], c[LOOK], c[PASS]]


static func _row(id: String, title: String, value: String, why: String, fix: Dictionary, tag: String, margin := NAN,
		reached := false, watch := false) -> Dictionary:
	var has := not is_nan(margin)
	return {"id": id, "group": "", "title": title, "result": PASS, "value": value, "limit": "", "margin": margin if has else 0.0,
		"has_margin": has, "source": tag, "estimate": tag == SourceTag.ESTIMATE, "why": why, "fix": fix, "reason": "",
		"basis": FrameTestReport.BASIS_CALCULATED, "margin_cap": MARGIN_CAP, "more": 0, "others": [], "reached": reached, "watch": watch}


static func _missing(id: String, title: String, reason: String, fix: Dictionary) -> Dictionary:
	var r := _row(id, title, "not predicted", reason, fix, SourceTag.NOT_SOURCED)
	r.merge({"result": NOT_PREDICTED, "reason": reason, "estimate": false}, true)
	return r


# ---- packs that do not match ------------------------------------------------

## Packs of different cell counts: no case is worked out, since the one combined pack they would be read as is not real.
## The mismatch itself is the Fail (from the drone's own warning).
static func _mismatch_rows(build: Build) -> Array:
	var out: Array = [_missing("rating", "Printed rating against the pack's resistance", MISMATCH, FIX_SHEET)]
	for id in LOAD_IDS:
		for key in FROM:
			out.append(_missing("load_%s_%s" % [id, key], "%s, %s" % [LOAD_NAMES[id], FROM[key]], MISMATCH, FIX_SHEET))
	out.append(_missing("flight_heat", "Heat over the flight", MISMATCH, FIX_SHEET))
	if build.pack_temp_c > COLD_C:
		for id in LOAD_IDS:
			out.append(_missing("cold_%s" % id, "Cold day (0 °C): %s" % String(LOAD_NAMES[id]).to_lower(), MISMATCH, FIX_SHEET))
	out.append(_missing("weak_cell", "The weakest cell", MISMATCH, FIX_SHEET))
	for pair in [["main_lead", "Main lead"], ["motor_lead", "Motor leads"], ["plug", "Plug"]]:
		out.append(_missing("wire_%s" % pair[0], pair[1], MISMATCH, FIX_SHEET))
	return out


# ---- the printed rating ------------------------------------------------------

static func _rating_row(build: Build) -> Dictionary:
	var title := "Printed rating against the pack's resistance"
	var held := PackCanHold.fitted(build)
	var rating: Dictionary = held.get("rating", {})
	if not held["ok"] or String(rating.get("verdict", "")) == PackRatingCheck.NOT_CALCULATED:
		return _missing("rating", title, "Needs %s." % String(rating.get("reason", "the pack's own figures")).trim_prefix("no usable "), FIX_SHEET)
	var agrees := String(rating["verdict"]) == PackRatingCheck.AGREES
	var amps := BatteryCard.number(snappedf(float(rating["current_a"]), 0.1))
	var value := "At its printed %s A it stays under %.0f °C until empty." % [amps, rating["limit_c"]] if agrees \
		else "At its printed %s A it reaches %.0f °C after %s; empty takes %s." % [amps, rating["limit_c"],
			BatteryCard.duration(float(rating["time_to_limit_s"])), BatteryCard.duration(float(rating["time_to_empty_s"]))]
	return _row("rating", title, value, "The maker's current figure run from full to empty in still air with the pack's own resistance. A disagreement means one of the two printed figures is hopeful; it is not a limit your flight reaches.",
		FIX_POWER, SourceTag.ESTIMATE, NAN, false, not agrees)


# ---- load cases ---------------------------------------------------------------

## What one answer of a load case asks of each limit, as shares (1 = at it), and the words for each.
static func shares(build: Build, one: Dictionary) -> Array:
	var out: Array = []
	if not one.has("run"):
		return out
	var run: Dictionary = one["run"]
	var p := PackUnderLoad.pack_of(build)
	var n := float(p["cells"])
	var floor_v := float(p["floor_v"])
	var low := float(run["min_v"]) / n
	var sag := float(run["sag_share"])
	out.append({"stop": PackLoadCases.LOW_V, "share": sag,
		"words": "the load takes %.0f%% of the room to the %.1f V low limit; lowest %.2f V a cell" % [100.0 * sag, floor_v, low]})
	var held := PackCanHold.fitted(build)
	if held["ok"]:
		var limit := float(held["inputs"]["limit_c"])
		var peak := build.pack_temp_c + float(run["peak_rise"])
		out.append({"stop": PackLoadCases.HEAT, "share": maxf(float(run["peak_rise"]), 0.0) / maxf(limit - build.pack_temp_c, 1e-3),
			"words": "reaches %.0f °C; the limit is %.0f °C" % [peak, limit]})
		var printed := float(held["printed_a"])
		if printed > 0.0:
			var share := float(run["start_a"]) / printed
			var words := "%s A of the printed %s A" % [PowerFigures.amps_text(float(run["start_a"])), PowerFigures.amps_text(printed)]
			if share >= 0.999 and share <= PackCanHold.CAP_SLACK:
				words = "held at the printed %s A" % PowerFigures.amps_text(printed)
			out.append({"stop": PackLoadCases.PRINTED, "share": share, "words": words})
	return out


## {margin (NAN none), reached, watch, words} for one answer over `seconds`. The margin and the words are of the same limit.
## A case that is stopped gets the smallest real figure of what stops it: a share past its limit, the share of the time the
## charge lasted, or the thrust over the weight. With no such figure there is no margin; none is made up.
static func _judged(build: Build, one: Dictionary, seconds: float) -> Dictionary:
	var stops: Array = one["stops"]
	var mine: Array = stops.filter(func(s: String) -> bool: return s in BATTERY_STOPS)
	var all := shares(build, one)
	if one.get("cannot", false):
		return {"margin": NAN, "reached": true, "watch": false, "words": "this pack cannot give that current"}
	if not mine.is_empty():
		var found := NAN
		var why := ""
		for stop in mine:
			var at := NAN
			var said := ""
			if stop == PackLoadCases.EMPTY:
				at = float(one["empty_s"]) / seconds
				said = "the pack runs empty after %s of %s" % [BatteryCard.duration(float(one["empty_s"])), BatteryCard.duration(seconds)]
			elif stop == PackLoadCases.NO_LIFT:
				at = float(one.get("lift", NAN))
				said = "cannot lift it: the thrust at the end is %.2f times the weight" % at
			else:
				for x in all:
					if x["stop"] == stop and float(x["share"]) > 1.0:
						at = 1.0 / float(x["share"])
						said = "stops on %s: %s" % [stop, x["words"]]
			if not is_nan(at) and at <= 1.0 and (is_nan(found) or at < found):
				found = at
				why = said
		if why == "":
			why = "the pack runs empty before the time is up" if PackLoadCases.EMPTY in mine \
				else ("cannot lift it" if PackLoadCases.NO_LIFT in mine else "stops on %s: it cannot hold itself up on the charge left" % mine[0])
		return {"margin": found, "reached": true, "watch": false, "words": why}
	var worst := {"share": NAN, "words": ""}
	for x in all:
		if is_nan(float(worst["share"])) or float(x["share"]) > float(worst["share"]):
			worst = x
	var share := float(worst["share"])
	var margin := NAN if is_nan(share) else (INF if share <= 0.0 else 1.0 / share)
	# The app's own cap holds the current at the printed figure; that is at the limit, not past it.
	if not is_nan(margin):
		margin = maxf(margin, 1.0)
	var words: String = worst["words"]
	if not stops.is_empty():
		words = "the %s cannot reach it (not a battery limit)%s" % [stops[0], "" if words == "" else ": " + words]
	return {"margin": margin, "reached": false, "watch": not stops.is_empty(), "words": words}


## A limit reached is worse than none; of two alike the smaller margin, and a reached one with no figure is the worst.
static func _worse(a: Dictionary, b: Dictionary) -> bool:
	if a["reached"] != b["reached"]:
		return a["reached"]
	var none := -1.0 if a["reached"] else INF
	var ma := float(a["margin"])
	var mb := float(b["margin"])
	return (none if is_nan(ma) else ma) < (none if is_nan(mb) else mb)


## One row per case and starting charge, from PackLoadCases: the Under load tab's own answers.
static func _load_answers(build: Build, payload: Dictionary) -> Array:
	var out: Array = []
	for row in PackLoadCases.rows(build, build.pack_temp_c, payload):
		for i in 2:
			var key: String = ["full", "low"][i]
			var made := {"case": row["id"], "from": key, "name": row["name"], "none": row.get("none", "")}
			if not row.has("none"):
				made.merge(_judged(build, row[key], float(row["seconds"][i])))
			out.append(made)
	return out


static func _no_load_reason(build: Build) -> String:
	return "A motor, propeller, ESC or flight controller is missing." if not build.absent.is_empty() \
		else "The drone's parts do not give a load to work out."


static func _load_rows(build: Build, payload: Dictionary) -> Array:
	var out: Array = []
	var answers := _load_answers(build, payload)
	if answers.is_empty():
		for id in LOAD_IDS:
			for key in FROM:
				out.append(_missing("load_%s_%s" % [id, key], "%s, %s" % [LOAD_NAMES[id], FROM[key]], _no_load_reason(build), FIX_LOAD))
		return out
	var known: bool = PackCanHold.fitted(build)["ok"]
	var grounded := not build.can_hover()
	# With no payload there is one row to say so, not one for each starting charge.
	answers = answers.filter(func(a: Dictionary) -> bool: return a["none"] == "" or a["from"] == "full")
	for one in answers:
		var id := "load_%s_%s" % [one["case"], one["from"]]
		var title := "%s, %s" % [one["name"], FROM[one["from"]]]
		if one["none"] != "":
			id = "load_payload"
			title = one["name"]
		if one["none"] != "":
			out.append(_missing(id, title, one["none"], FIX_LOAD))
		elif grounded and id == "load_hover_full":
			out.append(_cannot_hover_row(build, id, ""))
		elif grounded and [one["case"], one["from"]] in HOVER_CASES:
			out.append(_missing(id, title, NEEDS_HOVER, FIX_LOAD))
		elif not known and not one["reached"]:
			out.append(_missing(id, title, "The pack's own figures are not complete.", FIX_SHEET))
		else:
			out.append(_row(id, title, _sentence(one["words"]), _case_why(one["case"]), FIX_LOAD, SourceTag.ESTIMATE,
				one["margin"], one["reached"], one["watch"]))
	return out


static func _case_why(case_id: String) -> String:
	var why: String = {"hover": "Hovering from full to 20% left, or the 30 s landing from there.",
		"cruise": "Cruising from full to 20% left, or 30 s from there.", "punch": "Full throttle for 10 s.",
		"climb": "Full throttle for 30 s.", "payload": "Full throttle for 30 s with the payload on."}[case_id]
	return why + " The margin is the tightest of low voltage, heat and the printed current, as on the Under load tab. All are estimates."


## The same cases at 0 °C, one row each: the worse of the two starting charges.
static func _cold_rows(cold: Build, payload: Dictionary) -> Array:
	var out: Array = []
	var answers := _load_answers(cold, payload)
	var known: bool = PackCanHold.fitted(cold)["ok"]
	var grounded := not answers.is_empty() and not cold.can_hover()
	for id in LOAD_IDS:
		var rid := "cold_%s" % id
		var title := "Cold day (0 °C): %s" % String(LOAD_NAMES[id]).to_lower()
		var pair: Array = answers.filter(func(a: Dictionary) -> bool: return a["case"] == id)
		if pair.is_empty():
			out.append(_missing(rid, title, _no_load_reason(cold), FIX_LOAD))
			continue
		if pair[0]["none"] != "":
			continue
		if grounded:
			if id == "hover":
				out.append(_cannot_hover_row(cold, rid, "Cold day (0 °C): "))
				continue
			if id == "cruise":
				out.append(_missing(rid, title, NEEDS_HOVER, FIX_LOAD))
				continue
			pair = pair.filter(func(a: Dictionary) -> bool: return a["from"] == "full")
		var worst: Dictionary = pair[-1] if _worse(pair[-1], pair[0]) else pair[0]
		if not known and not worst["reached"]:
			out.append(_missing(rid, title, "The pack's own figures are not complete.", FIX_SHEET))
			continue
		out.append(_row(rid, title, _sentence("%s: %s" % [FROM[worst["from"]], worst["words"]]),
			_case_why(id) + " Pack and air at 0 °C: the worse of the two starting charges. To see the figures, set the temperature to 0 on the Under load tab.",
			FIX_LOAD, SourceTag.ESTIMATE, worst["margin"], worst["reached"], worst["watch"]))
	return out


## The drone is too heavy for its motors (or its motors too weak): the thrust it has at full throttle and the thrust it needs.
static func _cannot_hover_row(build: Build, id: String, prefix: String) -> Dictionary:
	var has_g := float(build.peak_thrust()["thrust_n"]) / Build.GRAVITY_MPS2 * 1000.0
	var needs_g := build.weight_n() / Build.GRAVITY_MPS2 * 1000.0
	var row := _row(id, prefix + "Cannot lift its own weight", "Full throttle gives %.0f g of thrust; it needs %.0f g to hover." % [has_g, needs_g],
		"Worked from the drone's weight and its thrust at full throttle. The cases that start from a hover are not predicted.",
		FIX_LOAD, SourceTag.ESTIMATE, has_g / maxf(needs_g, 1e-9), true)
	row["first"] = true
	return row


# ---- heat over the flight -------------------------------------------------------

static func _flight_row(build: Build) -> Dictionary:
	var title := "Heat over the flight"
	var trace := PackHeat.flight(build)
	if trace.is_empty():
		return _missing("flight_heat", title, "Needs a drone that can hover and a pack with all its figures.", FIX_POWER)
	var air := float(trace["air_c"])
	var limit := float(trace["limit"])
	var rise := float(trace["peak"]) - air
	var over := not is_inf(float(trace["to_limit_s"]))
	var margin := INF if rise <= 0.0 else (limit - air) / rise
	return _row("flight_heat", title, PackFlightBlock.verdict(trace), "The pack's temperature through the app's flight mix, as on the Power tab. " + PackFlightBlock.HOT_SIDE,
		FIX_POWER, SourceTag.ESTIMATE, margin, over)


# ---- the weakest cell -------------------------------------------------------------

static func _cell_row(build: Build) -> Dictionary:
	var title := "The weakest cell"
	if not build.battery_extras.is_empty():
		return _missing("weak_cell", title, "Not calculated for more than one pack. Comes with: more than one pack.", FIX_CELLS)
	if not build.absent.is_empty() or not build.can_hover() or not PackCanHold.fitted(build)["ok"]:
		return _missing("weak_cell", title, "Needs a drone that can hover and a pack with all its figures.", FIX_CELLS)
	var typed := PackCells.entries(build)
	var mine := not typed.is_empty()
	var ctx := PackCells.context(build)
	var lay: Dictionary = ctx["lay"]
	if not mine:
		typed = PackCells.typical_block(lay)["cells"]
	var even := PackCells.groups(lay, {})
	var real := PackCells.groups(lay, typed)
	var amps := build.flown_flight_current_a()
	var air := PackCanHold.air_mps(build, "cruise")
	var base_s := float(PackCells.steady(ctx, even, amps, air, true)["first_s"])
	var real_s := float(PackCells.steady(ctx, real, amps, air, true)["first_s"])
	var lost := clampf(1.0 - real_s / base_s, 0.0, 1.0) if base_s > 0.0 and is_finite(base_s) else 0.0
	var base := PackCells.cases(build, ctx, even)
	var now := PackCells.cases(build, ctx, real)
	var newly: Array = []
	for id in now:
		if base[id] == "" and now[id] != "":
			newly.append(("the %s%s stops: a cell %s" if now[id] == PackCells.CANNOT else "the %s%s stops on %s") % [{"hover": "hover", "cruise": "cruise", "punch": "10 s punch",
				"climb": "30 s climb"}[String(id).get_slice(" ", 0)], " from 20% left" if String(id).ends_with("low") else "", now[id]])
	var who := "Your cell figures" if mine else "A typical spread"
	var words := "%s: flight %.0f%% shorter" % [who, 100.0 * lost]
	if lost >= 1.0:
		words = "%s: %s" % [who, PackCells.no_flight_words(build, typed).trim_suffix(".")]
	elif not newly.is_empty():
		words += ", and " + ", ".join(PackedStringArray(newly))
	var bad := not newly.is_empty() or lost >= PackCells.FLIGHT_LOSS
	return _row("weak_cell", title, words + ".", ("From the Cells tab's own entries." if mine else "No cell figures typed, so one cell is taken 1% low in capacity and 9% high in resistance. " + PackCells.TYPICAL_WHY)
		+ " " + PackCells.RULE, FIX_CELLS, SourceTag.ESTIMATE, NAN, mine and bad, bad)


# ---- wires and plug ------------------------------------------------------------------

static func _wire_rows(build: Build) -> Array:
	var wanted := [["main_lead", "Main lead"], ["motor_lead", "Motor leads"], ["plug", "Plug"]]
	if BatteryCard.is_designed(build.battery):
		wanted.insert(0, ["pack_lead", "Pack's own leads"])
	var by_case := {}
	for case_id in PackMap.CASES:
		by_case[case_id] = PackMap.parts(build, case_id)
	var out: Array = []
	for pair in wanted:
		var id := "wire_%s" % pair[0]
		if (by_case["climb"] as Array).is_empty():
			out.append(_missing(id, pair[1], "Not calculated for more than one pack. Comes with: more than one pack." if not build.battery_extras.is_empty()
				else "Needs a drone that can hover.", FIX_MAP))
			continue
		var worst := {}
		var worst_case := ""
		var long_over := ""
		var long_worst := {}
		for case_id in PackMap.CASES:
			for part in by_case[case_id]:
				if part["id"] != pair[0] or is_nan(float(part["share"])):
					continue
				if worst.is_empty() or float(part["share"]) > float(worst["share"]):
					worst = part
					worst_case = case_id
				if case_id in ["hover", "cruise"] and PackMap.is_over(part["share"]) \
						and (long_worst.is_empty() or float(part["share"]) > float(long_worst["share"])):
					long_worst = part
					long_over = case_id
		if worst.is_empty():
			var reason := String((by_case["climb"] as Array).filter(func(p: Dictionary) -> bool: return p["id"] == pair[0])[0]["reason"])
			out.append(_missing(id, pair[1], _sentence(reason), FIX_MAP))
			continue
		# Over a rating for all the time in hover or cruise: that case is what fails, so its share is the margin too.
		if long_over != "":
			worst = long_worst
			worst_case = long_over
		var share := float(worst["share"])
		var value := "%s: %s of its rating" % [PackMap.CASE_NAMES[worst_case], PackMap.percent(share)]
		if long_over != "":
			value = "%s: over its rating, which is for all the time" % PackMap.CASE_NAMES[long_over]
		elif PackMap.is_over(share):
			value += "; what it takes for that long is not known"
		out.append(_row(id, String(worst["name"]), value + ".", "%s on the Battery map. In the %s it %s." % [
			"The worst case that lasts, where the all-the-time rating applies," if long_over != "" else "Worst of hover, cruise, punch and climb",
			String(PackMap.CASE_NAMES[worst_case]).to_lower(), worst["reason"]], FIX_MAP, SourceTag.ESTIMATE,
			INF if share <= 0.0 else 1.0 / share, long_over != "", PackMap.is_over(share)))
	return out


# ---- fit ------------------------------------------------------------------------------

static func _fit_rows(build: Build, session: DesignSession) -> Array:
	var frame_title := "The pack fits the frame"
	var prop_title := "The pack clears the props"
	var model := AirframeModel.new()
	model.rebuild(build, session.tweaks, session.frame_document())
	var found := {}
	for w in model.battery_fit_warnings():
		found[String(w.id)] = w
	var out: Array = []
	var note := " Only the first pack is checked." if not build.battery_extras.is_empty() else ""
	if model.battery_mesh == null:
		out.append(_missing("fit_frame", frame_title, "No pack is drawn on this frame.", FIX_FIT))
	elif found.has("pack_wider_than_plate"):
		out.append(_row("fit_frame", frame_title, found["pack_wider_than_plate"].message, "Measured on the assembled drone." + note, FIX_FIT, SourceTag.DERIVED, NAN, false, true))
	else:
		out.append(_row("fit_frame", frame_title, "No wider than the centre plate.", "Measured on the assembled drone. Length may overhang, as on most builds." + note, FIX_FIT, SourceTag.DERIVED))
	if model.battery_mesh == null or model.propeller_meshes.is_empty() or build.absent.has("propeller"):
		out.append(_missing("fit_props", prop_title, "Needs the pack and the props on the drone.", FIX_FIT))
	else:
		var mm := model.battery_prop_clearance_m() * 1000.0
		var why := "Closest distance from the pack to a prop disc, height included." + note
		if found.has("pack_in_prop_disc"):
			out.append(_row("fit_props", prop_title, found["pack_in_prop_disc"].message, why, FIX_FIT, SourceTag.DERIVED, NAN, true))
		else:
			out.append(_row("fit_props", prop_title, "%.0f mm to the nearest prop disc." % mm, why + " Under %.0f mm is tight (a guess)." % AirframeModel.TIGHT_PROP_CLEARANCE_MM,
				FIX_FIT, SourceTag.DERIVED, NAN, false, mm < AirframeModel.TIGHT_PROP_CLEARANCE_MM))
	model.free()
	return out


# ---- the drone's own warnings ------------------------------------------------------------

## Each battery or harness warning goes to its row (said there in full, and never left a Pass), else gets a row of its own.
static func _add_warnings(rows: Array, warnings: Array) -> void:
	var at := {}
	for r in rows:
		at[r["id"]] = r
	for w in warnings:
		var id := String(w.id)
		var item := String(WarningRows.item_of(w.id, w.values)) if WarningRows.has(w.id) else ""
		if not (item == WarningRows.BATTERY or WARNING_HOMES.has(id)) or id.begins_with("capacitor"):
			continue
		var home: String = WARNING_HOMES.get(id, "")
		var fails: bool = w.severity == BuildWarning.Severity.IMPOSSIBLE or id == "pack_cells_mismatch"
		if at.has(home):
			var row: Dictionary = at[home]
			if row["result"] == NOT_PREDICTED:
				row.merge({"result": PASS, "reason": "", "value": w.message, "source": SourceTag.ESTIMATE, "estimate": true}, true)
			row["more"] = int(row["more"]) + 1
			(row["others"] as Array).append(Tpl.user_text(w.message))
			row["watch"] = true
			row["reached"] = bool(row.get("reached", false)) or fails
		else:
			var row := _row("warn_" + id, _sentence(WarningRows.short_of(w.id, w.values)).trim_suffix("."),
				Tpl.user_text(w.message), "One of the drone's own warnings.", FIX_LOAD if id in ["pack_sag", "pack_cold"] else FIX_SHEET,
				SourceTag.ESTIMATE, NAN, fails, true)
			# Packs that do not match go above everything else.
			if id == "pack_cells_mismatch":
				rows.push_front(row)
			else:
				rows.append(row)
			at[row["id"]] = row


static func _sentence(text: String) -> String:
	var t := text.strip_edges()
	if t == "":
		return t
	return t.substr(0, 1).to_upper() + t.substr(1) + ("" if t.ends_with(".") else ".")
