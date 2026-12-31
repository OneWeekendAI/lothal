class_name PackCanHold
extends RefCounted
## The current a pack (or cell) can really hold, beside the rating printed on it. INFORMATION and warnings only: the throttle
## cap still comes from the printed rating (Build.pack_max_amps) and no flight figure reads this. Pure: no files, no state.
##
## Three things end a steady current: the printed rating (never presented as passable), heat (PackHeat, under the limit from
## full to empty, in still air unless an air speed is given) and low voltage (the app's own resting curve minus I x R, no cell
## under its low limit until the usable share of the charge is used). The steady figure is the lowest of the three, and so
## is the figure for a short time. A missing input is "not calculated", never a guess.

const HEAT := "heat"
const VOLTAGE := "low voltage"
const PRINTED := "printed rating"
## A draw this close over the printed rating is the throttle cap itself, not an excess.
const CAP_SLACK := 1.005
const SHORT_TIMES_S := [10.0, 30.0]


## `p`: {r (ohm, whole pack), mah, amps (printed continuous), nominal_v, chemistry, mass_g, cells, floor_v (per cell, 0 = the
## chemistry's), area_m2 (outer surface), tags (the inputs' source tags), air_c, limit_c, cold_share, side (cells side by
## side), cp (J/kg K), slow_share}; the last six have the chemistry's, 25 C and charger-reading defaults.
static func calculate(p: Dictionary) -> Dictionary:
	var key := var_to_str(p)
	if _cache.has(key):
		return (_cache[key] as Dictionary).duplicate(true)
	var q := p.duplicate()
	var chem := String(p.get("chemistry", ""))
	q["cp"] = float(p.get("cp", PackHeat.cp(chem)))
	q["air_c"] = float(p.get("air_c", PackCold.REFERENCE_C))
	q["limit_c"] = float(p.get("limit_c", BatteryModel.max_temp_c(chem)))
	q["cold_share"] = float(p.get("cold_share", PackCold.share(float(PackCold.CAPACITY_AT_0C.get(chem, 0.85)), float(q["air_c"]))))
	q["side"] = int(p.get("side", p.get("cells", 1)))
	q["slow_share"] = float(p.get("slow_share", PackSag.SLOW_SHARE))
	var missing: Array = []
	for f in [["resistance", "r"], ["capacity", "mah"], ["current rating", "amps"], ["nominal voltage", "nominal_v"],
			["mass", "mass_g"], ["size", "area_m2"], ["cell count", "cells"]]:
		if not (float(p.get(f[1], 0.0)) > 0.0):
			missing.append(f[0])
	if not BatteryModel.is_known_chemistry(chem):
		missing.append("chemistry")
	var out := {"ok": missing.is_empty(), "missing": missing, "inputs": q, "rating": PackRatingCheck.check(q)}
	if not missing.is_empty():
		return out
	if not (float(q.get("floor_v", 0.0)) > 0.0):
		q["floor_v"] = BatteryModel.min_cell_v(chem)
	var ah := float(q["mah"]) / 1000.0
	var heat_a := _heat_amps(q, 0.0)
	var voltage_a := _amps_to_floor(q, _reserve_soc(q))
	out["heat_a"] = heat_a
	out["voltage_a"] = voltage_a
	out["steady_a"] = minf(float(q["amps"]), minf(heat_a, voltage_a))
	out["limited_by"] = _limit(float(q["amps"]), heat_a, voltage_a)
	out["steady_c"] = float(out["steady_a"]) / ah
	out["printed_a"] = float(q["amps"])
	out["printed_c"] = float(q["amps"]) / ah
	# Heat capacity and the resting curve are both class figures, so no result can read stronger than an estimate.
	out["tag"] = SourceTag.truth(SourceTag.DERIVED, {}, (q.get("tags", []) as Array) + [SourceTag.ESTIMATE])
	var short: Array = []
	for t in SHORT_TIMES_S:
		short.append(current_for(out, float(t)))
	out["short"] = short
	if _cache.size() > 200:
		_cache.clear()
	_cache[key] = out.duplicate(true)
	return out


static var _cache := {}


## The state of charge when the usable share of what there is at this temperature is used.
static func _reserve_soc(q: Dictionary) -> float:
	return 1.0 - Build.USABLE_CAPACITY_FRACTION * float(q["cold_share"])


## The highest steady current still under the limit when the pack is empty.
static func _heat_amps(q: Dictionary, speed: float) -> float:
	var limit := float(q["limit_c"])
	var peak := func(amps: float) -> float:
		return float(PackHeat.march(q, amps, float(q["mah"]) * 3.6 * float(q["cold_share"]) / amps, speed)["peak"])
	return _highest_under(limit, peak)


## The largest current whose `temperature` is still under `limit`, by doubling then halving.
static func _highest_under(limit: float, temperature: Callable) -> float:
	var high := 1.0
	while high < 1.0e5 and float(temperature.call(high)) < limit:
		high *= 2.0
	var low := 0.0
	for _i in 30:
		var mid := (low + high) * 0.5
		if float(temperature.call(mid)) < limit:
			low = mid
		else:
			high = mid
	return low


## What the pack can hold steady in air moving past it at `air_mps`: {amps, by}. Never above the printed rating.
static func in_air(result: Dictionary, speed: float) -> Dictionary:
	var q: Dictionary = result["inputs"]
	var heat := _heat_amps(q, speed)
	var voltage := float(result["voltage_a"])
	var printed := float(q["amps"])
	return {"amps": minf(printed, minf(heat, voltage)), "by": _limit(printed, heat, voltage), "air_mps": speed}


static func _limit(printed: float, heat: float, voltage: float) -> String:
	if printed <= minf(heat, voltage):
		return PRINTED
	return HEAT if heat <= voltage else VOLTAGE


static func _resting_v(q: Dictionary, soc: float) -> float:
	var model := BatteryModel.create(float(q["nominal_v"]), float(q["r"]), float(q["mah"]), int(q["cells"]), String(q["chemistry"]))
	model.used_mah = model.capacity_mah * (1.0 - soc)
	return model.resting_voltage_v()


## The current that puts a cell exactly on its low limit at state of charge `soc`.
static func _amps_to_floor(q: Dictionary, soc: float) -> float:
	return maxf(_resting_v(q, soc) - float(q["cells"]) * float(q["floor_v"]), 0.0) / (float(q["r"]) * PackCold.r_factor(float(q["air_c"]), String(q["chemistry"])))


## The share of the charge used when a cell reaches its low limit at `amps` (1 = the pack is empty first).
static func _used_at_floor(q: Dictionary, amps: float) -> float:
	if _amps_to_floor(q, 1.0) <= amps:
		return 0.0
	if _amps_to_floor(q, 0.0) > amps:
		return 1.0
	var low := 0.0
	var high := 1.0
	for _i in 50:
		var mid := (low + high) * 0.5
		if _amps_to_floor(q, mid) > amps:
			high = mid
		else:
			low = mid
	return 1.0 - high


## How long `amps` can be held, cooled by air at `air_mps`: {within (at or under what it can hold), seconds, by}. Within,
## `seconds` is the time to empty and `by` is "". Over heat or voltage, it is the earlier of the temperature limit and a cell
## reaching its low limit. Over the printed rating alone there is no time to give: `by` is PRINTED. `lands` is true when the
## only limit is heat and it comes after the usable share of the charge is flown, so a flight that lands on plan stays under
## it, at `land_c`.
static func hold(result: Dictionary, amps: float, speed := 0.0) -> Dictionary:
	var q: Dictionary = result["inputs"]
	var charge := float(q["mah"]) * 3.6
	var there := charge * float(q["cold_share"])
	var empty_s := there / amps if amps > 0.0 else INF
	var seconds := INF
	var by := ""
	if amps > 0.0:
		seconds = float(PackHeat.march(q, amps, empty_s, speed)["to_limit_s"])
		if not is_inf(seconds):
			by = HEAT
	if amps > float(result["voltage_a"]) + 1e-9:
		var t := minf(_used_at_floor(q, amps), float(q["cold_share"])) * charge / amps
		if t < seconds:
			seconds = t
			by = VOLTAGE
	if by != "":
		var land_s := Build.USABLE_CAPACITY_FRACTION * empty_s
		return {"within": false, "seconds": seconds, "by": by, "lands": by == HEAT and seconds >= land_s,
			"land_c": float(PackHeat.march(q, amps, land_s, speed)["end"])}
	if amps > float(result["printed_a"]) * CAP_SLACK:
		return {"within": false, "seconds": INF, "by": PRINTED}
	return {"within": true, "seconds": empty_s, "by": ""}


## The most that can be held for `seconds`: {seconds, amps, by}. Never above the printed rating.
static func current_for(result: Dictionary, seconds: float) -> Dictionary:
	var q: Dictionary = result["inputs"]
	var heat := _highest_under(float(q["limit_c"]), func(amps: float) -> float:
		return float(PackHeat.march(q, amps, seconds)["peak"]))
	var charge := float(q["mah"]) * 3.6
	var low := 0.0
	var high := _amps_to_floor(q, 1.0)
	for _i in 50:
		var mid := (low + high) * 0.5
		if minf(_used_at_floor(q, mid), float(q["cold_share"])) * charge / mid >= seconds:
			low = mid
		else:
			high = mid
	var printed := float(q["amps"])
	return {"seconds": seconds, "amps": minf(printed, minf(heat, low)), "by": _limit(printed, heat, low)}


## "about 40 s to 60 °C" / "a cell reaches 3.0 V in about 40 s", for a hold that is not within the steady figure.
static func time_words(result: Dictionary, held: Dictionary) -> String:
	var q: Dictionary = result["inputs"]
	if String(held["by"]) == PRINTED:
		return "over its printed %s A" % BatteryCard.number(snappedf(float(result["printed_a"]), 0.1))
	if String(held["by"]) == HEAT:
		return "about %s to %.0f °C" % [BatteryCard.duration(float(held["seconds"])), float(q["limit_c"])]
	return "a cell reaches %.1f V in about %s" % [float(q["floor_v"]), BatteryCard.duration(float(held["seconds"]))]


## A catalogue, designed or typed pack record, its air and the pack itself starting at `temp_c`.
static func pack(record: Dictionary, temp_c := PackCold.REFERENCE_C) -> Dictionary:
	return calculate(_pack_inputs(record, temp_c))


static func _pack_inputs(record: Dictionary, temp_c: float) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	var mah := float(s.get("mah", 0.0))
	var floor_v := 0.0
	if BatteryCard.is_designed(record):
		floor_v = float((BatteryCard.design_cell(record).get("specs", {}) as Dictionary).get("empty_v", 0.0))
	return {"r": float(s.get("internal_r_ohm", 0.0)), "mah": mah, "amps": mah / 1000.0 * float(s.get("c_rating", 0.0)),
		"nominal_v": float(s.get("nominal_v", 0.0)), "chemistry": String(s.get("chemistry", "")),
		"mass_g": float(record.get("mass_g", 0.0)), "area_m2": PackRatingCheck.outer_area_m2(s),
		"cells": int(s.get("cells", 0)), "floor_v": floor_v, "side": PackHeat.side_by_side(record),
		"slow_share": PackSag.share_of(record),
		"air_c": temp_c, "limit_c": PackHeat.limit_c(record), "cold_share": PackCold.capacity_factor(record, temp_c),
		"tags": _tags(record, false), "r_high": float(s.get("internal_r_ohm", 0.0)) * _high_ratio(record, false)}


## A cell library record.
static func cell(record: Dictionary, temp_c := PackCold.REFERENCE_C) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	return calculate({"r": float(s.get("r_mohm", 0.0)) / 1000.0, "mah": float(s.get("mah", 0.0)),
		"amps": float(s.get("max_cont_a", 0.0)), "nominal_v": float(s.get("nominal_v", 0.0)),
		"chemistry": String(record.get("chemistry", "")), "mass_g": float(s.get("mass_g", 0.0)),
		"area_m2": PackRatingCheck.outer_area_m2(s), "cells": 1, "side": 1, "slow_share": PackSag.share_of(record, true),
		"floor_v": float(s.get("empty_v", 0.0)), "air_c": temp_c, "limit_c": PackHeat.limit_c(record),
		"cold_share": PackCold.capacity_factor(record, temp_c), "tags": _tags(record, true),
		"r_high": float(s.get("r_mohm", 0.0)) / 1000.0 * _high_ratio(record, true)})


## The top of a record's printed resistance range (LipoResistance's) over the figure used; 0 = no range is printed for it.
## A designed pack takes its cell's; a custom cell takes it while its resistance is still the shelf rule's starting value.
static func _high_ratio(record: Dictionary, is_cell: bool) -> float:
	if not is_cell and BatteryCard.is_designed(record):
		return _high_ratio(BatteryCard.design_cell(record), true)
	var s: Dictionary = record.get("specs", {})
	var key := "r_mohm" if is_cell else "internal_r_ohm"
	var r := float(s.get(key, 0.0))
	var mah := float(s.get("mah", 0.0))
	var series := 1 if is_cell else int(s.get("cells", 0))
	if not (r > 0.0 and mah > 0.0 and series > 0):
		return 0.0
	var ranged := false
	if is_cell and not CellLibrary.start_of(record, key).is_empty():
		ranged = LipoResistance.covers(String(record.get("chemistry", ""))) and is_equal_approx(r, LipoResistance.mohm(mah))
	else:
		var p: Variant = (record.get("provenance", {}) as Dictionary).get(key, {})
		ranged = p is Dictionary and String((p as Dictionary).get("reason", "")) == LipoResistance.words(mah, series) \
			and is_equal_approx(float((p as Dictionary).get("value", 0.0)), r)
	if not ranged:
		return 0.0
	# A cell is stored in mOhm, a pack in ohms.
	return float(LipoResistance.spread_mohm(mah, series)[1]) / (r if is_cell else r * 1000.0)


static func has_range(result: Dictionary) -> bool:
	var q: Dictionary = result.get("inputs", {})
	return float(q.get("r_high", 0.0)) > float(q.get("r", 0.0))


## The same sums with the resistance at the top of its printed range; empty when there is no range.
static func at_high(result: Dictionary) -> Dictionary:
	if not result.get("ok", false) or not has_range(result):
		return {}
	var q: Dictionary = (result["inputs"] as Dictionary).duplicate()
	q["r"] = q["r_high"]
	return calculate(q)


## The low end of "can hold" where it is shown as a range: nothing limits the pack at the resistance used, but something does at
## the top of its range (that result is returned). Empty where one figure stands.
static func low_end(result: Dictionary) -> Dictionary:
	var high := at_high(result)
	if high.is_empty() or String(result["limited_by"]) != PRINTED or String(high["limited_by"]) == PRINTED:
		return {}
	return high


## "Heat may be the limit: at 18 mΩ it would hold 129 A." `high` is at_high's result, whose limit is not the print.
static func may_words(high: Dictionary, air := 0.0) -> String:
	var held := in_air(high, air)
	return "%s may be the limit: at %s it would hold %s A." % [
		"Heat" if String(held["by"]) == HEAT else "Low voltage", ohm_words(high),
		PowerFigures.amps_text(float(held["amps"]))]


static func ohm_words(result: Dictionary) -> String:
	return "%s mΩ" % BatteryCard.number(snappedf(float(result["inputs"]["r"]) * 1000.0, 0.1))


## The source tags of the figures used. A figure the builder typed carries none.
static func _tags(record: Dictionary, is_cell: bool) -> Array:
	var keys: Array = ["r_mohm", "mah", "nominal_v", "max_cont_a", "mass_g"] if is_cell \
		else ["internal_r_ohm", "mah", "nominal_v", "c_rating", "mass_g"]
	var out: Array = []
	if BatteryCard.is_designed(record):
		var from := BatteryCard.design_cell(record)
		for key in keys:
			out.append(PackDesign.worked_out_tag(from, key))
		return out
	if BatteryCard.is_own(record, is_cell):
		return out
	var provenance: Dictionary = record.get("provenance", {})
	var figures: Dictionary = record.get("specs", {})
	for key in keys:
		var p: Variant = provenance.get(key, {})
		var value := float(figures.get(key, record.get(key, 0.0)))
		out.append(BatteryCard.shown_tag(p if p is Dictionary else {}, value))
	return out


## The pack a drone flies (several packs already combined, as the app flies them), at the design's temperature.
static func fitted(build: Build) -> Dictionary:
	var inputs := _pack_inputs(build.battery, build.pack_temp_c)
	if not build.battery_extras.is_empty():
		var tags: Array = [SourceTag.ESTIMATE]
		# The combined record carries no range and no cell: the widest range and the lowest limit of the packs' own.
		var ratio := 0.0
		var share := 0.0
		for one in [build.battery_primary] + build.battery_extras:
			tags += _tags(one, false)
			ratio = maxf(ratio, _high_ratio(one, false))
			share = maxf(share, PackSag.share_of(one))
			inputs["limit_c"] = minf(float(inputs["limit_c"]), PackHeat.limit_c(one))
		inputs["r_high"] = float(inputs["r"]) * ratio
		inputs["slow_share"] = share
		var result := calculate(inputs)
		if result["ok"]:
			result["tag"] = SourceTag.truth(SourceTag.DERIVED, {}, tags)
		return result
	return calculate(inputs)


## The fitted drone's pack against its own hover, cruise and full-throttle currents, each cooled by the air it flies in
## (`air_mps`: the wind, and the cruise leg's own speed). `stop` is what caps full throttle below 100%: "battery" (the
## printed rating), "motors", "esc" or "". A current of 0 means the drone has none to give.
static func drone(build: Build) -> Dictionary:
	var result := fitted(build)
	var amps := {"hover": 0.0, "cruise": 0.0, "full": 0.0}
	if build.absent.is_empty():
		amps["full"] = PowerFigures.worst_draw_a(build)
		if build.can_hover():
			amps["hover"] = PowerFigures.hover_draw_a(build)
			amps["cruise"] = cruise_a(build)
	var states := {}
	for key in amps:
		var speed := air_mps(build, key)
		states[key] = {"amps": amps[key], "air_mps": speed,
			"hold": hold(result, amps[key], speed) if result["ok"] and float(amps[key]) > 0.0 else {}}
	var stop := ""
	if build.absent.is_empty() and build.max_throttle_fraction() < 0.99:
		stop = String(build.limiting_component()["name"])
	return {"pack": result, "states": states, "stop": stop}


## The air past the pack in a state: the cruise leg's airspeed for "cruise", else the wind alone (a hover's propeller air
## and a climb's speed are not worked out).
static func air_mps(build: Build, state: String) -> float:
	if state == "cruise":
		return float(_cruise_leg()["airspeed_mps"]) + build.field_wind_mps
	return build.field_wind_mps


static func _cruise_leg() -> Dictionary:
	for segment in Build.FREESTYLE_FLIGHT_PROFILE:
		if String(segment["name"]) == "cruise":
			return segment
	return {"airspeed_mps": 0.0, "load_factor": 1.0}


## The draw at the flight profile's "cruise" row, in the conditions' wind, as flight time counts it.
static func cruise_a(build: Build) -> float:
	var leg := _cruise_leg()
	return build.flight_current_at_a(float(leg["airspeed_mps"]) + build.field_wind_mps, float(leg["load_factor"]),
		float(build.peak_thrust()["throttle"]))
