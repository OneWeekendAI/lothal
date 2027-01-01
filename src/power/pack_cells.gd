class_name PackCells
extends RefCounted
## A pack whose cells differ (battery item 7). The same current runs through every series group; cells side by side share it by
## their own resistance and voltage. The voltage, slow drop and heat of each cell are PackUnderLoad's and PackHeat's own sums,
## with the pack's mass and surface split evenly between cells (no heat passing from cell to cell: an estimate).
##
## A group reaches its limit at the first of: under the low voltage with the load on; down to the landing reserve of its own
## charge (flights only; a load case counts empty); over the heat limit. Entries never cap what the drone may do.

const LOW_V := "low voltage"
const EMPTY := "empty"
const RESERVE := "down to its reserve"
const HEAT := "heat"
## The load drops all of a cell's volts: it has none left to give.
const CANNOT := "cannot give the current"
## Groups this close in time to the first reach their limit with it: none of them is "first".
const TIE_SHARE := 0.005
## A matched pack, "typical spread": one cell this much short in capacity and this much high in resistance (estimates).
const TYPICAL_MAH_PCT := 1.0
const TYPICAL_R_PCT := 9.0
const TYPICAL_MAH_RANGE := [0.3, 3.0]
const TYPICAL_R_RANGE := [1.0, 30.0]
const SPREAD_URL := "https://portal.fis.tum.de/en/publications/experimental-investigation-of-parametric-cell-to-cell-variation-a/"
const TYPICAL_WHY := "Estimate. Capacity 1% low (0.3 to 3%): 1100 new cells of one maker varied 0.3% (standard deviation). Resistance 9% high (1 to 30%): one 4S 1300 pack read 6.1, 5.8, 5.9 and 4.5 mΩ, its highest 9% over the average."
## Capacity (mAh) and resistance (mΩ) are held inside this for the sums.
const FIGURE_RANGE := [1.0e-6, 1.0e12]
## A cell starting this many points of charge below a cell beside it is warned about (a choice, not a sourced figure).
const LOW_CELL_POINTS := 20.0
const EVEN_WORDS := "Cells side by side even out before the flight: this group starts at %.0f%%."
const LOW_CELL_WORDS := "Joining a cell this empty makes the others charge it in a rush, which can damage it. Charge them to match first."
const MISMATCH_LINE := "The packs do not match, so nothing is worked out here. Fit packs with the same cell count."
const RULE := "Rule: the difference in one cell at which the flight is 5% shorter, or a load case that passed now fails."
const FLIGHT_LOSS := 0.05
const MAH_MAX_PCT := 60.0
const R_MAX_PCT := 900.0
const STEPS := 400
const CASES := ["flight", "hover", "full"]
const CASE_NAMES := {"flight": "In flight (average current)", "hover": "Hover", "full": "Full throttle"}

static var _cache := {}


## {series, parallel, mah, r (ohm, one cell), lead (ohm), floor_v, id}: what every cell is unless the builder said otherwise.
static func layout(build: Build) -> Dictionary:
	var p := PackUnderLoad.pack_of(build)
	var design: Dictionary = build.battery.get("design", {})
	var series: int = p["cells"]
	var side := maxi(int(design.get("parallel", 1)), 1)
	var r := float(p["r"])
	var lead := 0.0
	if BatteryCard.is_designed(build.battery):
		var cell_r := float((BatteryCard.design_cell(build.battery).get("specs", {}) as Dictionary).get("r_mohm", 0.0)) / 1000.0
		lead = maxf(r - cell_r * series / side, 0.0)
	return {"series": series, "parallel": side, "mah": float(p["mah"]) / side, "r": (r - lead) * side / series,
		"lead": lead, "floor_v": float(p["floor_v"]), "id": String(build.battery.get("part_id", ""))}


static func key_of(s: int, c: int) -> String:
	return "%d/%d" % [s + 1, c + 1]


## The entries that belong to the fitted pack and have a cell to go to: {"s/p": {mah, r_mohm, soc}} (only what was typed).
static func entries(build: Build) -> Dictionary:
	var out := {}
	if build.cell_entries.is_empty() or not build.battery_extras.is_empty():
		return out
	var lay := layout(build)
	if String(build.cell_entries.get("pack", "")) != lay["id"]:
		return out
	var typed: Dictionary = build.cell_entries.get("cells", {})
	for s in int(lay["series"]):
		for c in int(lay["parallel"]):
			var k := key_of(s, c)
			if typed.has(k):
				out[k] = typed[k]
	return out


## One cell as it is: {mah, r (ohm), soc (0 to 1)}.
static func cell(lay: Dictionary, typed: Dictionary, s: int, c: int) -> Dictionary:
	var e: Dictionary = typed.get(key_of(s, c), {})
	# The ends of FIGURE_RANGE only keep the sums finite for a figure no cell has (1e300 mAh); nothing real is near them.
	return {"mah": clampf(float(e.get("mah", lay["mah"])), FIGURE_RANGE[0], FIGURE_RANGE[1]),
		"r": clampf(float(e.get("r_mohm", float(lay["r"]) * 1000.0)), FIGURE_RANGE[0], FIGURE_RANGE[1]) / 1000.0,
		"soc": float(e.get("soc", 100.0)) / 100.0}


## "" when the figure can be a cell's, else why not, in plain words.
static func refusal(field: String, value: float) -> String:
	if not is_finite(value):
		return "That is not a number."
	if field == "mah" and value <= 0.0:
		return "A cell's capacity must be more than 0 mAh."
	if field == "r_mohm" and value <= 0.0:
		return "A cell's resistance must be more than 0 mΩ."
	if field == "soc" and (value < 0.0 or value > 100.0):
		return "A cell's charge is between 0 and 100%."
	return ""


## The block with one figure of one cell set; NAN takes that entry away.
static func with_entry(block: Dictionary, lay: Dictionary, s: int, c: int, field: String, value: float) -> Dictionary:
	var out := block.duplicate(true)
	if String(out.get("pack", "")) != lay["id"]:
		out = {"pack": lay["id"], "cells": {}}
	var cells: Dictionary = out.get("cells", {})
	var k := key_of(s, c)
	var e: Dictionary = cells.get(k, {})
	if is_nan(value):
		e.erase(field)
	else:
		e[field] = value
	if e.is_empty():
		cells.erase(k)
	else:
		cells[k] = e
	if cells.is_empty():
		return {}
	out["cells"] = cells
	return out


static func typical_block(lay: Dictionary) -> Dictionary:
	return {"pack": lay["id"], "cells": {key_of(0, 0): {"mah": float(lay["mah"]) * (1.0 - TYPICAL_MAH_PCT / 100.0),
		"r_mohm": float(lay["r"]) * 1000.0 * (1.0 + TYPICAL_R_PCT / 100.0)}}}


## Series group `s` as it is when a run starts. Cells side by side are joined for good and even out long before take-off,
## so each starts at the share of charge that keeps the group's total (capacity x charge, summed). The rush of current while
## they even out is not part of the flight and adds no heat to it. {cells, share (0 to 1), uneven, points (highest less
## lowest charge entered, %)}.
static func group_start(lay: Dictionary, typed: Dictionary, s: int) -> Dictionary:
	var cells: Array = []
	var charge := 0.0
	var full := 0.0
	var low := INF
	var high := -INF
	for c in int(lay["parallel"]):
		var one := cell(lay, typed, s, c)
		charge += float(one["mah"]) * float(one["soc"])
		full += float(one["mah"])
		low = minf(low, one["soc"])
		high = maxf(high, one["soc"])
		cells.append(one)
	var uneven := high - low > 1e-9
	var share := charge / full if uneven else low
	for one in cells:
		one["soc"] = share
	return {"cells": cells, "share": share, "uneven": uneven, "points": 100.0 * (high - low)}


## The series groups, alike ones counted together, evened out: [{cells: [{mah, r, soc, n}], n, members [s]}].
static func groups(lay: Dictionary, typed: Dictionary) -> Array:
	var out: Array = []
	var at := {}
	for s in int(lay["series"]):
		var kinds := {}
		for one in group_start(lay, typed, s)["cells"]:
			var k := "%f/%f/%f" % [one["mah"], one["r"], one["soc"]]
			if not kinds.has(k):
				one["n"] = 0
				kinds[k] = one
			kinds[k]["n"] += 1
		var keys := kinds.keys()
		keys.sort()
		var key := str(keys.map(func(k: String) -> String: return "%s x%d" % [k, kinds[k]["n"]]))
		if not at.has(key):
			at[key] = out.size()
			out.append({"cells": keys.map(func(k: String) -> Dictionary: return kinds[k]), "members": []})
		out[at[key]]["members"].append(s)
	return out


## What one run needs from the drone: the resting curve, the floor, the thermal figures.
static func context(build: Build) -> Dictionary:
	var lay := layout(build)
	var held := PackCanHold.fitted(build)
	var q: Dictionary = held["inputs"]
	var model := build.battery_model()
	var ocv := PackedFloat64Array()
	for i in 101:
		model.used_mah = model.capacity_mah * (1.0 - i / 100.0)
		ocv.append(model.resting_voltage_v() / float(lay["series"]))
	var n := float(int(lay["series"]) * int(lay["parallel"]))
	return {"lay": lay, "ocv": ocv, "thermal": held["ok"], "air": build.pack_temp_c, "chem": String(q.get("chemistry", "")),
		"share": float(q.get("slow_share", PackSag.SLOW_SHARE)), "limit": float(q.get("limit_c", 60.0)),
		"side": int(q.get("side", 1)), "area": float(q.get("area_m2", 0.0)) / n,
		"capacity": float(q.get("mass_g", 0.0)) / 1000.0 * float(q.get("cp", 900.0)) / n,
		"locked": 1.0 - PackCold.capacity_factor(build.battery, build.pack_temp_c)}


static func _ocv(table: PackedFloat64Array, soc: float) -> float:
	var x := clampf(soc, 0.0, 1.0) * 100.0
	var i := mini(int(x), 99)
	return lerpf(table[i], table[i + 1], x - i)


## `draw` (no-current volts, ohm) -> amps, for up to `seconds`, `used` of the pack's printed charge already gone. `flight`:
## a group stops at its landing reserve, else when it is empty. Stops once every group has reached a limit or one is flat.
## {first_s (INF), first (group index), why, pack_v (a cell, at that moment), group_v, groups: [{members, limit_s, why, min_v
## (up to the first limit), temp_c (same), amps (most any one cell gave, same)}], amps (at the start)}.
## `whole`: play the case to its end instead of stopping once every group is past a limit (a flight's end is the first group
## at its reserve), so share_v, share_h, peak_a and peak_c (amps for each Ah of the cell's own capacity) are the whole case's worst.
static func run(ctx: Dictionary, packs: Array, draw: Callable, seconds: float, used := 0.0, air_mps := 0.0, flight := false,
		whole := false) -> Dictionary:
	var lay: Dictionary = ctx["lay"]
	var air: float = ctx["air"]
	var locked: float = ctx["locked"]
	var stop_at: float = (1.0 - Build.USABLE_CAPACITY_FRACTION * (1.0 - locked)) if flight else locked
	var ha := PackHeat.conductance_w_per_k(ctx["area"], air_mps) if ctx["thermal"] else 0.0
	var state: Array = []
	for g in packs:
		var cells: Array = []
		for c in g["cells"]:
			var soc := clampf(c["soc"] - used * float(lay["mah"]) / float(c["mah"]), 0.0, 1.0)
			cells.append({"as": float(c["mah"]) * 3.6, "r": c["r"], "soc": soc, "slow": 0.0, "temp": air, "n": c["n"],
				"i": 0.0, "now_r": 0.0, "e": 0.0})
		state.append({"cells": cells, "members": g["members"], "limit_s": INF, "why": "", "min_v": INF, "temp_c": air, "amps": 0.0,
			"v": 0.0, "g": 0.0, "eg": 0.0, "was": {}, "share_v": 0.0, "share_h": 0.0, "peak_a": 0.0, "peak_c": 0.0, "draw_a": 0.0})
	var out := {"first_s": INF, "first": -1, "why": "", "pack_v": 0.0, "group_v": 0.0, "groups": state, "amps": 0.0}
	var dt := seconds / STEPS
	var t := 0.0
	for step in STEPS * 4 + 1:
		var open_v := 0.0
		var r_eq: float = lay["lead"]
		for g in state:
			var cond := 0.0
			var eg := 0.0
			# An empty cell gives nothing and the cells beside it carry its current; only a whole empty group ends the run.
			var charged: bool = g["cells"].any(func(c: Dictionary) -> bool: return float(c["soc"]) > 0.0)
			for c in g["cells"]:
				c["now_r"] = float(c["r"]) * PackSag.fast_factor(c["soc"], c["temp"], ctx["chem"])
				c["e"] = _ocv(ctx["ocv"], c["soc"]) - float(c["slow"])
				c["out"] = charged and float(c["soc"]) <= 0.0
				if c["out"]:
					continue
				cond += c["n"] / float(c["now_r"])
				eg += c["n"] * float(c["e"]) / float(c["now_r"])
			g["g"] = cond
			g["eg"] = eg
			var count: int = g["members"].size()
			open_v += count * eg / cond
			r_eq += count / cond
		var amps: float = draw.call(open_v, r_eq)
		if step == 0:
			out["amps"] = amps
		var pack_v := open_v - amps * r_eq
		var all_done := true
		var landed := false
		var flat := false
		# Read once a step: a group whose limit comes at time 0 must not leave the groups after it with no figures.
		var before := is_inf(float(out["first_s"]))
		for gi in state.size():
			var g: Dictionary = state[gi]
			var v: float = (float(g["eg"]) - amps) / float(g["g"])
			g["v"] = v
			var left := 0.0
			var full := 0.0
			var hot := -INF
			for c in g["cells"]:
				c["i"] = 0.0 if c["out"] else (float(c["e"]) - v) / float(c["now_r"])
				left += c["n"] * float(c["soc"]) * float(c["as"])
				full += c["n"] * float(c["as"])
				hot = maxf(hot, PackHeat.hottest_c(c["temp"], air, ctx["side"]))
			# The whole run's worst, as shares of each limit (the battery map).
			var rest := 0.0
			var cells_n := 0.0
			for c in g["cells"]:
				rest += c["n"] * _ocv(ctx["ocv"], c["soc"])
				cells_n += c["n"]
				g["peak_a"] = maxf(g["peak_a"], c["i"])
				g["peak_c"] = maxf(g["peak_c"], float(c["i"]) * 3600.0 / float(c["as"]))
			rest /= cells_n
			flat = flat or left <= 0.0
			g["share_v"] = maxf(g["share_v"], maxf(rest - maxf(v, 0.0), 0.0) / maxf(rest - float(lay["floor_v"]), 1e-3))
			g["share_h"] = maxf(g["share_h"], maxf(hot - air, 0.0) / maxf(float(ctx["limit"]) - air, 1e-3))
			g["draw_a"] = maxf(g["draw_a"], amps)
			# Before the first limit: the lowest volts, the warmest and the hardest worked.
			if before:
				g["min_v"] = minf(g["min_v"], v)
				g["temp_c"] = maxf(g["temp_c"], hot)
				for c in g["cells"]:
					g["amps"] = maxf(g["amps"], c["i"])
			var margins := {CANNOT: v, LOW_V: v - float(lay["floor_v"]), (RESERVE if flight else EMPTY): left / full - stop_at,
				HEAT: (float(ctx["limit"]) - hot) if ctx["thermal"] else 1.0}
			if is_inf(float(g["limit_s"])):
				for why in margins:
					var m: float = margins[why]
					if m > 1e-12:
						continue
					var at := 0.0
					if step > 0:
						var was: float = g["was"][why]
						at = t - dt + dt * clampf(was / maxf(was - m, 1e-12), 0.0, 1.0)
					if at < float(g["limit_s"]):
						g["limit_s"] = at
						g["why"] = why
			g["was"] = margins
			landed = landed or (flight and float(margins[RESERVE]) <= 1e-12)
			all_done = all_done and not is_inf(float(g["limit_s"]))
			if float(g["limit_s"]) < float(out["first_s"]):
				out.merge({"first_s": g["limit_s"], "first": gi, "why": g["why"], "pack_v": pack_v / float(lay["series"]),
					"group_v": v}, true)
		# A group with no volts left ends it: the drone cannot fly on, and nothing after it means anything.
		var dead := state.any(func(g: Dictionary) -> bool: return float(g["v"]) <= 0.0)
		if (landed if whole else all_done) or flat or dead or t >= seconds * 4.0 - 1e-9 or (step >= STEPS and not flight):
			break
		for g in state:
			for c in g["cells"]:
				var i: float = c["i"]
				var slow_r := float(c["r"]) * PackSag.slow_factor(c["soc"], c["temp"], ctx["chem"])
				var next := PackSag.step_v(c["slow"], i, slow_r, dt, ctx["share"])
				if ctx["thermal"]:
					c["temp"] = PackHeat.step_c(c["temp"], air, PackHeat.watts(i, c["now_r"], (float(c["slow"]) + next) * 0.5),
						ha, ctx["capacity"], dt)
				c["slow"] = next
				c["soc"] = maxf(float(c["soc"]) - i * dt / float(c["as"]), 0.0)
		t += dt
	return out


## The groups (indices into `groups`) that reach a limit within TIE_SHARE of the first's time.
static func tied(r: Dictionary) -> Array:
	var out: Array = []
	if int(r["first"]) < 0:
		return out
	var latest := float(r["first_s"]) * (1.0 + TIE_SHARE) + 1e-6
	for gi in r["groups"].size():
		if float(r["groups"][gi]["limit_s"]) <= latest:
			out.append(gi)
	return out


## The one series group that is first, or -1: none, or several reach a limit together.
static func sole_first(r: Dictionary) -> int:
	var t := tied(r)
	return t[0] if t.size() == 1 and r["groups"][t[0]]["members"].size() == 1 else -1


## A steady current run long enough to reach a limit.
static func steady(ctx: Dictionary, packs: Array, amps: float, air_mps: float, flight: bool, whole := false) -> Dictionary:
	var lay: Dictionary = ctx["lay"]
	var seconds := float(lay["mah"]) * int(lay["parallel"]) * 3.6 / maxf(amps, 1e-3)
	return run(ctx, packs, PackUnderLoad.steady(amps), seconds, 0.0, air_mps, flight, whole)


## The load picked on screen, from a full pack.
static func picked(build: Build, id: String, typed: Dictionary) -> Dictionary:
	var ctx := context(build)
	var packs := groups(ctx["lay"], typed)
	if id == "full":
		var out := run(ctx, packs, PackUnderLoad.at_throttle(build, build.max_throttle_fraction()),
			float(ctx["lay"]["mah"]) * int(ctx["lay"]["parallel"]) * 3.6 / maxf(PowerFigures.worst_draw_a(build), 1.0),
			0.0, build.field_wind_mps, true)
		return out
	var amps := PowerFigures.hover_draw_a(build) if id == "hover" else build.flown_flight_current_a()
	return steady(ctx, packs, amps, PackCanHold.air_mps(build, "hover" if id == "hover" else "cruise"), true)


## The load cases, each with the limit a cell reaches inside it ("" none). The long ones end at the reserve, which is no fault.
static func cases(build: Build, ctx: Dictionary, packs: Array) -> Dictionary:
	var out := {}
	if not build.can_hover():
		return out
	for one in [["hover", PowerFigures.hover_draw_a(build), "hover"], ["cruise", PackCanHold.cruise_a(build), "cruise"]]:
		var r := steady(ctx, packs, one[1], PackCanHold.air_mps(build, one[2]), true)
		out[one[0]] = "" if r["why"] == RESERVE else r["why"]
	var full := PackUnderLoad.at_throttle(build, build.max_throttle_fraction())
	for one in [["punch", PackLoadCases.PUNCH_S], ["climb", PackLoadCases.CLIMB_S]]:
		for from in [["full", 0.0], ["low", Build.USABLE_CAPACITY_FRACTION * (1.0 - float(ctx["locked"]))]]:
			var r := run(ctx, packs, full, one[1], from[1], build.field_wind_mps)
			out["%s %s" % [one[0], from[0]]] = r["why"] if float(r["first_s"]) <= float(one[1]) else ""
	return out


## How much sooner the weakest group ends a flight: 1 with no entries or no difference.
static func flight_share(build: Build) -> float:
	var typed := entries(build)
	if typed.is_empty() or not build.absent.is_empty() or not build.can_hover():
		return 1.0
	var ctx := context(build)
	var amps := build.flown_flight_current_a()
	var air := PackCanHold.air_mps(build, "cruise")
	var key := var_to_str([ctx, typed, amps, air])
	if not _cache.has(key):
		if _cache.size() > 100:
			_cache.clear()
		var even := float(steady(ctx, groups(ctx["lay"], {}), amps, air, true)["first_s"])
		var real := float(steady(ctx, groups(ctx["lay"], typed), amps, air, true)["first_s"])
		_cache[key] = clampf(real / even, 0.0, 1.0) if even > 0.0 and is_finite(even) else 1.0
	return _cache[key]


## Seconds of full throttle from full before a cell is under its low limit (INF: not in `PUNCH_S`).
static func punch_s(build: Build, typed: Dictionary) -> float:
	var ctx := context(build)
	var r := run(ctx, groups(ctx["lay"], typed), PackUnderLoad.at_throttle(build, build.max_throttle_fraction()),
		PackLoadCases.PUNCH_S, 0.0, build.field_wind_mps)
	return float(r["first_s"]) if r["why"] in [LOW_V, CANNOT] and float(r["first_s"]) <= PackLoadCases.PUNCH_S else INF


## How far one cell may be from the rest before it matters (RULE). {mah: {pct (INF past the most tried), why}, r: {...}}.
static func tolerance(build: Build) -> Dictionary:
	if not build.absent.is_empty() or not build.can_hover():
		return {}
	var ctx := context(build)
	var amps := build.flown_flight_current_a()
	var air := PackCanHold.air_mps(build, "cruise")
	var key := "t" + var_to_str([ctx, amps, air, build.max_throttle_fraction(), PowerFigures.hover_draw_a(build), build.field_wind_mps])
	if _cache.has(key):
		return _cache[key]
	var lay: Dictionary = ctx["lay"]
	var even := groups(lay, {})
	var base_s := float(steady(ctx, even, amps, air, true)["first_s"])
	var base := cases(build, ctx, even)
	var why_at := func(field: String, pct: float) -> String:
		var e := {"mah": float(lay["mah"]) * (1.0 - pct / 100.0)} if field == "mah" \
			else {"r_mohm": float(lay["r"]) * 1000.0 * (1.0 + pct / 100.0)}
		var packs := groups(lay, {key_of(0, 0): e})
		if float(steady(ctx, packs, amps, air, true)["first_s"]) <= base_s * (1.0 - FLIGHT_LOSS) + 1e-6:
			return "the flight is 5% shorter"
		var now := cases(build, ctx, packs)
		for id in now:
			if base[id] == "" and now[id] != "":
				return "the %s%s stops on %s" % [{"hover": "hover", "cruise": "cruise", "punch": "10 s punch",
					"climb": "30 s climb"}[id.get_slice(" ", 0)], " from 20% left" if id.ends_with("low") else "", now[id]]
		return ""
	var out := {}
	for one in [["mah", MAH_MAX_PCT], ["r", R_MAX_PCT]]:
		var high: float = one[1]
		var why: String = why_at.call(one[0], high)
		if why == "":
			out[one[0]] = {"pct": INF, "why": ""}
			continue
		var low := 0.0
		for _i in 10:
			var mid := (low + high) * 0.5
			var w: String = why_at.call(one[0], mid)
			if w == "":
				low = mid
			else:
				high = mid
				why = w
		out[one[0]] = {"pct": high, "why": why}
	_cache[key] = out
	return out


## The drone's warning list: only when the entries make something worse.
static func warnings(build: Build) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var typed := entries(build)
	if typed.is_empty() or not build.can_hover():
		return out
	var share := flight_share(build)
	var punch := punch_s(build, typed)
	var low := punch < punch_s(build, {}) - 1e-3
	if share >= 0.995 and not low:
		return out
	var words := PackedStringArray()
	if share < 0.995:
		words.append(no_flight_words(build, typed) if share <= 0.0
			else "The weakest cell group ends the flight about %.0f%% sooner than cells all alike." % (100.0 * (1.0 - share)))
	if low:
		words.append("At full throttle a cell is under its low limit after %.1f s, though the pack's total may look fine." % punch)
	out.append(BuildWarning.limiting(&"pack_cells", " ".join(words), {"flight_share": share, "punch_s": punch}))
	return out


## Why the flight mix cannot start on these cells (`flight_share` 0), and what the pack can still do. The Cells tab, the drone's
## warning and the Tests tab all say this. "Cannot fly" only when the pack cannot carry the hover either.
static func no_flight_words(build: Build, typed: Dictionary) -> String:
	var ctx := context(build)
	var packs := groups(ctx["lay"], typed)
	var hover := steady(ctx, packs, PowerFigures.hover_draw_a(build), PackCanHold.air_mps(build, "hover"), true)
	var grounded := float(hover["first_s"]) <= 0.0
	var worst := hover if grounded else steady(ctx, packs, build.flown_flight_current_a(), PackCanHold.air_mps(build, "cruise"), true)
	var why: String = worst["why"]
	var members: Array = []
	for g in worst["groups"]:
		if g["why"] == why and float(g["limit_s"]) <= 0.0:
			members.append_array(g["members"])
	members.sort()
	var one := members.size() == 1
	var who := PackMap.group_name(members) if members.size() <= 4 else "%d cell groups" % members.size()
	var what: String = {LOW_V: "%s under %s low-voltage limit from take-off" % ["is" if one else "are", "its" if one else "their"],
		RESERVE: "%s no charge to fly on" % ("has" if one else "have"),
		CANNOT: "cannot give the current"}.get(why, "%s at a limit (%s) from take-off" % ["is" if one else "are", why])
	if grounded:
		return "The drone cannot fly on this pack, not even hover: %s %s." % [who.left(1).to_lower() + who.substr(1), what]
	return "%s %s in the flight mix. The drone can still hover, for about %s." % [who, what, BatteryCard.duration(float(hover["first_s"]))]


## The pack designer's line: what series groups and side-by-side cells make of the same rule (capacity is a sum).
static func match_advice(parallel: int) -> String:
	var side := maxi(parallel, 1)
	var one := "" if side == 1 else " With %d side by side, one cell may be about %.0f%% short before its group is." % [side, FLIGHT_LOSS * 100.0 * side]
	return "Before joining cells, match them: a series group 5%% short of the others ends the flight 5%% sooner.%s Match resistance too: a high cell sags, warms and ages first." % one
