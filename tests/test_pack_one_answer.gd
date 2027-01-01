class_name TestPackOneAnswer
extends RefCounted
## ONE ANSWER: the same question of volts, heat or time under load, asked on the Power tab, the Under load tab, the Cells
## tab, the battery map and the drone's warnings, on every stock drone at 25, 0 and -10 C. It fails when two of them differ.
## No figure here is pinned; the sums' own figures are checked by test_pack_can_hold and test_pack_fixes.
##
## A question close to a limit is not asked: the tabs step the same sums with different step lengths, so each side of a
## limit is taken a margin away (MARGIN of the current, TIME_MARGIN of the time).

const TEMPS := [25.0, 0.0, -10.0]
const MARGIN := 0.03
const TIME_MARGIN := 0.08
const TIME_SLACK_S := 1.5
## A map share this close to 1 is at the limit, and is not held against the other tabs.
const NEAR := 0.03


static func _t(name: String, bad: PackedStringArray) -> TestResult:
	return TestResult.new("one answer: " + name, bad.is_empty(), "; ".join(bad))


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for cls in TestPackCells.STOCK:
		for temp in TEMPS:
			var build: Build = DesignSession.default_for_class(cls).build(catalog)
			build.set_pack_temp_c(temp)
			var tag := "%s at %.0f C" % [cls, temp]
			out.append(_t("can hold, " + tag, _can_hold(build)))
			out.append(_t("how long, " + tag, _how_long(build)))
			out.append(_t("the map, " + tag, _map(build)))
			out.append(_t("full throttle is held, " + tag, _held(build)))
			out.append(_t("warnings, " + tag, _warnings(build)))
			out.append(_t("flight time and percent left, " + tag, _flight(build)))
	# No stock pack's volts end a long run warm, where the slow drop matters most: a heavy, weak 5 inch pack does.
	for temp in TEMPS:
		var weak: Build = DesignSession.default_for_class("five_inch").build(catalog)
		weak.battery = weak.battery.duplicate(true)
		weak.battery["specs"]["internal_r_ohm"] = float(weak.battery["specs"]["internal_r_ohm"]) * 2.5
		weak.battery["mass_g"] = float(weak.battery["mass_g"]) * 4.0
		weak._recompute()
		weak.set_pack_temp_c(temp)
		var tag := "a weak heavy 5 inch pack at %.0f C" % temp
		out.append(_t("can hold, " + tag, _can_hold(weak)))
		out.append(_t("how long, " + tag, _how_long(weak)))
		out.append(_t("the map, " + tag, _map(weak)))
		out.append(_t("warnings, " + tag, _warnings(weak)))
		if temp == 25.0:
			out.append(_t("the Power tab's low-voltage time, " + tag, _volts_time(weak)))
	return out


## Over what the volts let it hold, the Power tab says how long until a cell is low: the Under load tab's run at that current
## agrees, a margin before and after.
static func _volts_time(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	var pack: Dictionary = PackCanHold.drone(build)["pack"]
	var tried := 0
	for times in [1.05, 1.1, 1.25, 1.5]:
		var amps: float = float(pack["steady_a"]) * times
		var held := PackCanHold.hold(pack, amps)
		if held["within"] or String(held["by"]) != PackCanHold.VOLTAGE:
			continue
		var seconds := float(held["seconds"])
		var slack := maxf(seconds * TIME_MARGIN, TIME_SLACK_S)
		if seconds <= slack:
			continue
		tried += 1
		if PackLoadCases.LOW_V in _typed(build, amps, seconds - slack):
			bad.append("%.1f A: low before %.0f s" % [amps, seconds])
		if not PackLoadCases.LOW_V in _typed(build, amps, seconds + slack):
			bad.append("%.1f A: not low by %.0f s" % [amps, seconds + slack])
	if tried == 0:
		bad.append("no volts-limited time to ask about (%s)" % pack["limited_by"])
	return bad


## The stops of the Under load tab's run at a typed current for a time, from a full pack, in still air.
static func _typed(build: Build, amps: float, seconds: float) -> Array:
	return PackLoadCases.answer(build, amps, seconds, {"soc": 1.0, "slow_v": 0.0, "rise": 0.0}, build.pack_temp_c, 0.0,
		0.0)["stops"]


static func _empty_s(build: Build, amps: float) -> float:
	return PackLoadCases.usable_as(build, build.pack_temp_c) / Build.USABLE_CAPACITY_FRACTION / amps


## The Power tab's "can hold" as the Under load tab sees it: just under it, nothing stops the run (volts up to 20% left,
## heat up to empty); just over it, where it is not the print, the named limit does.
static func _can_hold(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	var pack: Dictionary = PackCanHold.drone(build)["pack"]
	if not pack["ok"]:
		return PackedStringArray(["not calculated"])
	var under := float(pack["steady_a"]) * (1.0 - MARGIN)
	var empty := _empty_s(build, under)
	var low := _typed(build, under, empty * Build.USABLE_CAPACITY_FRACTION)
	var hot := _typed(build, under, empty * 0.999)
	if PackLoadCases.LOW_V in low or PackLoadCases.HEAT in hot:
		bad.append("%.1f A is under the %.1f A it can hold, but Under load says %s / %s" % [under, pack["steady_a"], low, hot])
	if String(pack["limited_by"]) != PackCanHold.PRINTED:
		var over := float(pack["steady_a"]) * (1.0 + MARGIN)
		var run_s := _empty_s(build, over)
		if pack["limited_by"] == PackCanHold.VOLTAGE:
			run_s *= Build.USABLE_CAPACITY_FRACTION
		if not String(pack["limited_by"]) in _typed(build, over, run_s * 0.999):
			bad.append("Power tab: %s limits at %.1f A; Under load at %.1f A does not say so" % [pack["limited_by"],
				pack["steady_a"], over])
	return bad


## The Power tab's "how long" at full throttle, against the Under load tab and the Cells tab at the same current.
static func _how_long(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	var d := PackCanHold.drone(build)
	var state: Dictionary = d["states"]["full"]
	var amps := float(state["amps"])
	var held: Dictionary = state["hold"]
	var ctx := PackCells.context(build)
	var cells := PackCells.steady(ctx, PackCells.groups(ctx["lay"], {}), amps, float(state["air_mps"]), true)
	if held["within"] or String(held["by"]) == PackCanHold.PRINTED:
		var stops := _typed(build, amps, _empty_s(build, amps) * Build.USABLE_CAPACITY_FRACTION)
		if float(state["air_mps"]) == 0.0 and (PackLoadCases.LOW_V in stops or PackLoadCases.HEAT in stops):
			bad.append("Power tab holds %.1f A; Under load says %s" % [amps, stops])
		if not String(cells["why"]) in [PackCells.RESERVE, ""]:
			bad.append("Power tab holds %.1f A; Cells says %s at %.0f s" % [amps, cells["why"], cells["first_s"]])
		return bad
	var seconds := float(held["seconds"])
	var by := String(held["by"])
	var slack := maxf(seconds * TIME_MARGIN, TIME_SLACK_S)
	# A flight on the Cells tab ends at the 20% left: a limit reached after that is not in it.
	var in_flight := seconds < Build.USABLE_CAPACITY_FRACTION * _empty_s(build, amps)
	if float(state["air_mps"]) == 0.0:
		if seconds > slack and by in _typed(build, amps, seconds - slack):
			bad.append("Power tab: %s after %.0f s at %.1f A; Under load has it sooner" % [by, seconds, amps])
		if not by in _typed(build, amps, seconds + slack):
			bad.append("Power tab: %s after %.0f s at %.1f A; Under load does not have it by %.0f s" % [by, seconds, amps,
				seconds + slack])
	if not in_flight:
		if String(cells["why"]) != PackCells.RESERVE:
			bad.append("Power tab: %s after %.0f s, in the reserve; Cells: %s after %.0f s" % [by, seconds, cells["why"], cells["first_s"]])
	elif String(cells["why"]) != by or absf(float(cells["first_s"]) - seconds) > slack:
		bad.append("Power tab: %s after %.0f s; Cells: %s after %.0f s" % [by, seconds, cells["why"], cells["first_s"]])
	return bad


## The battery map's cells, each load case against the Under load tab's "From full": over a limit on one is over on both.
## Hover and cruise on the map end at the 20% left, as the Under load case does.
static func _map(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	if not build.can_hover():
		return bad
	var rows := PackLoadCases.rows(build)
	for i in PackMap.CASES.size():
		var id: String = PackMap.CASES[i]
		var share := 0.0
		for row in PackMap.parts(build, id):
			if not row["group"].is_empty():
				share = maxf(share, row["share"])
		var stops: Array = rows[i]["full"]["stops"]
		var said: bool = PackLoadCases.LOW_V in stops or PackLoadCases.HEAT in stops
		if (share > 1.0 + NEAR and not said) or (share < 1.0 - NEAR and said):
			bad.append("%s: the map's cells are at %.0f%%, Under load says %s" % [id, 100.0 * share, stops])
	return bad


## Every tab's full throttle stays at or under the printed current while the pack warms.
static func _held(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	var most := build.pack_max_amps() * (1.0 + 1e-6)
	for row in PackLoadCases.rows(build, NAN, DroneClass.payload_for("five_inch")):
		if is_nan(float(row["amps"])) and not row.has("none"):
			for key in ["full", "low"]:
				var stepped: Dictionary = row[key]["run"]
				if maxf(stepped["start_a"], maxf(stepped["end_a"], stepped["mean_a"])) > most:
					bad.append("%s %s draws %.1f A over %.1f A" % [row["id"], key, stepped["end_a"], build.pack_max_amps()])
	for one in PackUnderLoad.sag(build):
		if maxf(one["start_a"], one["end_a"]) > most:
			bad.append("sag from %.0f%% draws %.1f A" % [100.0 * float(one["soc"]), one["end_a"]])
	var ctx := PackCells.context(build)
	var cells := PackCells.picked(build, "full", {})
	if float(cells["amps"]) > most:
		bad.append("Cells tab full throttle %.1f A" % cells["amps"])
	for group in PackCells.run(ctx, PackCells.groups(ctx["lay"], {}), PackUnderLoad.at_throttle(build,
			build.max_throttle_fraction()), 30.0, 0.0, 0.0, false, true)["groups"]:
		if float(group["draw_a"]) > most:
			bad.append("map climb draws %.1f A" % group["draw_a"])
	return bad


static func _has(warnings: Array, id: StringName) -> bool:
	return warnings.any(func(w: BuildWarning) -> bool: return w.id == id)


## The warning list against the Power tab's states and its flight chart, and the Under load tab's "From 20% left".
static func _warnings(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	if not build.can_hover():
		return bad
	var warnings := build.warnings()
	var d := PackCanHold.drone(build)
	var over := false
	for key in ["hover", "cruise"]:
		var held: Dictionary = d["states"][key]["hold"]
		over = over or (not held.is_empty() and not held["within"] and not held.get("lands", false))
	if over != _has(warnings, &"pack_cant_hold"):
		bad.append("Power tab says hover or cruise %s the pack; the warning list %s" % ["is over" if over else "is within",
			"warns" if _has(warnings, &"pack_cant_hold") else "is silent"])
	var trace := PackHeat.flight(build)
	var hot := not trace.is_empty() and not is_inf(float(trace["to_limit_s"]))
	if not over and hot != _has(warnings, &"pack_hot_in_flight"):
		bad.append("the flight chart %s the limit; the warning list disagrees" % ("reaches" if hot else "stays under"))
	var low := false
	for row in PackLoadCases.rows(build):
		if row["id"] in ["hover", "cruise"]:
			low = low or PackLoadCases.LOW_V in row["low"]["stops"]
	if not over and low != _has(warnings, &"pack_low_at_reserve") and not PackLoadCases.hover_lost(build,
			PackLoadCases.starts(build)[1]["slow_v"]):
		bad.append("Under load from 20%% left %s the low limit; the warning list disagrees" % ("reaches" if low else "stays over"))
	return bad


## The chart lasts as long as the flight time beside it, cold never flies longer than 25 C, and "20% left" is one charge.
static func _flight(build: Build) -> PackedStringArray:
	var bad := PackedStringArray()
	var minutes := build.flight_time_min()
	var trace := PackHeat.flight(build)
	if not trace.is_empty() and absf(float(trace["seconds"]) / 60.0 - minutes) > 0.001:
		bad.append("flight time %.2f min, the chart %.2f" % [minutes, float(trace["seconds"]) / 60.0])
	var temp := build.pack_temp_c
	if temp < 25.0:
		build.set_pack_temp_c(25.0)
		var warm := build.flight_time_min()
		build.set_pack_temp_c(temp)
		if minutes > warm:
			bad.append("%.2f min cold, %.2f at 25 C" % [minutes, warm])
	var sag: Dictionary = PackUnderLoad.sag(build)[2]
	var reserve: Dictionary = PackLoadCases.starts(build)[1]
	if absf(float(sag["start_soc"]) - float(reserve["soc"])) > 1e-9:
		bad.append("sag table's 20%% left is %.3f of the rating, the load cases' %.3f" % [sag["start_soc"], reserve["soc"]])
	return bad
