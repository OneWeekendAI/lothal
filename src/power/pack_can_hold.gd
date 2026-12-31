class_name PackCanHold
extends RefCounted
## The current a pack (or cell) can really hold, beside the rating printed on it. INFORMATION and warnings only: the throttle
## cap still comes from the printed rating (Build.pack_max_amps) and no flight figure reads this. Pure: no files, no state.
##
## Three things end a steady current: the printed rating (never presented as passable), heat (PackRatingCheck: still air,
## no prop wind, under the limit from full to empty) and low voltage (the app's own resting curve minus I x R, no cell
## under its low limit until the usable share of the charge is used). The steady figure is the lowest of the three, and so
## is the figure for a short time. A missing input is "not calculated", never a guess.

const HEAT := "heat"
const VOLTAGE := "low voltage"
const PRINTED := "printed rating"
## A draw this close over the printed rating is the throttle cap itself, not an excess.
const CAP_SLACK := 1.005
const SHORT_TIMES_S := [10.0, 30.0]


## `p`: {r (ohm, whole pack), mah, amps (printed continuous), nominal_v, chemistry, mass_g, cells, floor_v (per cell, 0 = the
## chemistry's), area_m2 (outer surface), tags (the inputs' source tags), cp (J/kg K, optional)}.
static func calculate(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	q["cp"] = float(p.get("cp", PackRatingCheck.SPECIFIC_HEAT_J_PER_KG_K))
	var chem := String(p.get("chemistry", ""))
	var missing: Array = []
	for f in [["resistance", "r"], ["capacity", "mah"], ["current rating", "amps"], ["nominal voltage", "nominal_v"],
			["mass", "mass_g"], ["size", "area_m2"], ["cell count", "cells"]]:
		if not (float(p.get(f[1], 0.0)) > 0.0):
			missing.append(f[0])
	if not BatteryModel.is_known_chemistry(chem):
		missing.append("chemistry")
	var out := {"ok": missing.is_empty(), "missing": missing, "inputs": q,
		"rating": PackRatingCheck.check(float(p.get("r", 0.0)), float(p.get("mah", 0.0)), float(p.get("amps", 0.0)),
			float(p.get("nominal_v", 0.0)), chem, float(p.get("mass_g", 0.0)), float(p.get("area_m2", 0.0)), float(q["cp"]))}
	if not missing.is_empty():
		return out
	if not (float(q.get("floor_v", 0.0)) > 0.0):
		q["floor_v"] = BatteryModel.min_cell_v(chem)
	var ah := float(q["mah"]) / 1000.0
	var heat_a := PackRatingCheck.amps_until_empty(float(q["r"]), float(q["mah"]), float(q["mass_g"]), float(q["area_m2"]),
		chem, float(q["cp"]))
	var voltage_a := _amps_to_floor(q, 1.0 - Build.USABLE_CAPACITY_FRACTION)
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
	return out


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
	return maxf(_resting_v(q, soc) - float(q["cells"]) * float(q["floor_v"]), 0.0) / float(q["r"])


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


## How long `amps` can be held: {within (at or under the steady figure), seconds, by}. Within, `seconds` is the time to empty
## and `by` is "". Over heat or voltage, it is the earlier of the temperature limit and a cell reaching its low limit. Over
## the printed rating alone there is no time to give: `by` is PRINTED. `lands` is true when the only limit is heat and it comes
## after the usable share of the charge is flown, so a flight that lands on plan stays under it, at `land_c`.
static func hold(result: Dictionary, amps: float) -> Dictionary:
	var q: Dictionary = result["inputs"]
	var charge := float(q["mah"]) * 3.6
	var empty_s := charge / amps if amps > 0.0 else INF
	var seconds := INF
	var by := ""
	if amps > float(result["heat_a"]) + 1e-9:
		seconds = PackRatingCheck.time_to_limit_s(amps, float(q["r"]), float(q["mass_g"]), float(q["area_m2"]),
			String(q["chemistry"]), float(q["cp"]))
		by = HEAT
	if amps > float(result["voltage_a"]) + 1e-9:
		var t := _used_at_floor(q, amps) * empty_s
		if t < seconds:
			seconds = t
			by = VOLTAGE
	if by != "":
		var land_s := Build.USABLE_CAPACITY_FRACTION * empty_s
		return {"within": false, "seconds": seconds, "by": by, "lands": by == HEAT and seconds >= land_s,
			"land_c": PackRatingCheck.START_C + PackRatingCheck.rise_c(amps, float(q["r"]), float(q["mass_g"]),
				float(q["area_m2"]), land_s, float(q["cp"]))}
	if amps > float(result["printed_a"]) * CAP_SLACK:
		return {"within": false, "seconds": INF, "by": PRINTED}
	return {"within": true, "seconds": empty_s, "by": ""}


## The most that can be held for `seconds`: {seconds, amps, by}. Never above the printed rating.
static func current_for(result: Dictionary, seconds: float) -> Dictionary:
	var q: Dictionary = result["inputs"]
	var heat := PackRatingCheck.amps_for_seconds(seconds, float(q["r"]), float(q["mass_g"]), float(q["area_m2"]),
		String(q["chemistry"]), float(q["cp"]))
	var charge := float(q["mah"]) * 3.6
	var low := 0.0
	var high := _amps_to_floor(q, 1.0)
	for _i in 50:
		var mid := (low + high) * 0.5
		if _used_at_floor(q, mid) * charge / mid >= seconds:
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
		return "about %s to %.0f °C" % [BatteryCard.duration(float(held["seconds"])), BatteryModel.max_temp_c(String(q["chemistry"]))]
	return "a cell reaches %.1f V in about %s" % [float(q["floor_v"]), BatteryCard.duration(float(held["seconds"]))]


## A catalogue, designed or typed pack record.
static func pack(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	var mah := float(s.get("mah", 0.0))
	var floor_v := 0.0
	if BatteryCard.is_designed(record):
		floor_v = float((BatteryCard.design_cell(record).get("specs", {}) as Dictionary).get("empty_v", 0.0))
	return calculate({"r": float(s.get("internal_r_ohm", 0.0)), "mah": mah, "amps": mah / 1000.0 * float(s.get("c_rating", 0.0)),
		"nominal_v": float(s.get("nominal_v", 0.0)), "chemistry": String(s.get("chemistry", "")),
		"mass_g": float(record.get("mass_g", 0.0)), "area_m2": PackRatingCheck.outer_area_m2(s),
		"cells": int(s.get("cells", 0)), "floor_v": floor_v,
		"tags": _tags(record, false), "r_high": float(s.get("internal_r_ohm", 0.0)) * _high_ratio(record, false)})


## A cell library record.
static func cell(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	return calculate({"r": float(s.get("r_mohm", 0.0)) / 1000.0, "mah": float(s.get("mah", 0.0)),
		"amps": float(s.get("max_cont_a", 0.0)), "nominal_v": float(s.get("nominal_v", 0.0)),
		"chemistry": String(record.get("chemistry", "")), "mass_g": float(s.get("mass_g", 0.0)),
		"area_m2": PackRatingCheck.outer_area_m2(s), "cells": 1,
		"floor_v": float(s.get("empty_v", 0.0)), "tags": _tags(record, true),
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
static func may_words(high: Dictionary) -> String:
	return "%s may be the limit: at %s it would hold %s A." % [
		"Heat" if String(high["limited_by"]) == HEAT else "Low voltage", ohm_words(high),
		PowerFigures.amps_text(float(high["steady_a"]))]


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


## The fitted drone: the pack it flies (several packs already combined, as the app flies them) against its own hover, cruise
## and full-throttle currents. `stop` is what caps full throttle below 100%: "battery" (the printed rating), "motors", "esc"
## or "". A current of 0 means the drone has none to give (it cannot hover, or a part is missing).
static func drone(build: Build) -> Dictionary:
	var result := pack(build.battery)
	# The combined record carries the first pack's provenance, so the tags come from each pack fitted.
	if not build.battery_extras.is_empty() and result["ok"]:
		var tags: Array = [SourceTag.ESTIMATE]
		for one in [build.battery_primary] + build.battery_extras:
			tags += _tags(one, false)
		result["tag"] = SourceTag.truth(SourceTag.DERIVED, {}, tags)
		# Nor does the combined record carry a range: the widest of the packs' own is used.
		var ratio := 0.0
		for one in [build.battery_primary] + build.battery_extras:
			ratio = maxf(ratio, _high_ratio(one, false))
		result["inputs"]["r_high"] = float(result["inputs"]["r"]) * ratio
	var amps := {"hover": 0.0, "cruise": 0.0, "full": 0.0}
	if build.absent.is_empty():
		amps["full"] = PowerFigures.worst_draw_a(build)
		if build.can_hover():
			amps["hover"] = PowerFigures.hover_draw_a(build)
			amps["cruise"] = cruise_a(build)
	var states := {}
	for key in amps:
		states[key] = {"amps": amps[key], "hold": hold(result, amps[key]) if result["ok"] and float(amps[key]) > 0.0 else {}}
	var stop := ""
	if build.absent.is_empty() and build.max_throttle_fraction() < 0.99:
		stop = String(build.limiting_component()["name"])
	return {"pack": result, "states": states, "stop": stop}


## The draw at the flight profile's "cruise" row, in the conditions' wind, as flight time counts it.
static func cruise_a(build: Build) -> float:
	for segment in Build.FREESTYLE_FLIGHT_PROFILE:
		if String(segment["name"]) == "cruise":
			return build.flight_current_at_a(float(segment["airspeed_mps"]) + build.field_wind_mps,
				float(segment["load_factor"]), float(build.peak_thrust()["throttle"]))
	return 0.0
