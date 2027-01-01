class_name PackUnderLoad
extends RefCounted
## The fitted pack's voltage through a load, stepped in time: the resting voltage from BatteryModel at the charge left,
## minus current x resistance, minus PackSag's slow term. Full throttle draws are the drone's own (Build.draw_at_a), so
## they fall as the pack sags. Every result is an estimate. Nothing here caps what the drone may do.

const CHARGES := [1.0, 0.5, 0.2]
const PUNCH_S := 10.0
const RECOVERY_S := 60.0
const STEP_S := 0.1
const MAX_STEPS := 2000


## {r (ohm, whole pack), mah, cells, floor_v (per cell)}.
static func pack_of(build: Build) -> Dictionary:
	var s: Dictionary = build.battery.get("specs", {})
	var floor_v := 0.0
	if BatteryCard.is_designed(build.battery):
		floor_v = float((BatteryCard.design_cell(build.battery).get("specs", {}) as Dictionary).get("empty_v", 0.0))
	if not floor_v > 0.0:
		floor_v = BatteryModel.min_cell_v(String(s.get("chemistry", "")))
	return {"r": float(s["internal_r_ohm"]), "mah": float(s["mah"]), "cells": maxi(int(s.get("cells", 1)), 1), "floor_v": floor_v}


static func resting_v(build: Build, soc: float) -> float:
	var model := build.battery_model()
	model.used_mah = model.capacity_mah * (1.0 - soc)
	return model.resting_voltage_v()


## `seconds` of load from charge `soc`, the slow drop starting at `slow_v`. `draw` maps the voltage the drone sees with
## no current (resting less the slow drop) and the instant resistance to amps. Returns pack volts and amps: start/end, the
## lowest volts, the charge and slow drop left behind, the mean current, the volts at each time in `marks`, and `trace`,
## (seconds, volts) at every step. The air is at `temp_c` (NAN = the design's), the pack starts `rise` over it and is cooled
## by air at `air_mps`; resistance follows the charge left and the pack's own temperature as PackHeat warms it. `rise` is
## the average at the end over the air, `peak_rise` the hottest. `empty_s` is when the charge there is at `temp_c` ran out
## (-1 if it did not). `sag_share`: at the tightest moment, the drop under the load (resting volts at the charge then left, less
## the volts) over the room there is (those resting volts less the low limit); 1 = at the limit. The resting volts' own fall
## as the pack empties is not counted as drop.
static func run(build: Build, soc: float, seconds: float, draw: Callable, slow_v := 0.0, marks: Array = [],
		temp_c := NAN, rise := 0.0, air_mps := 0.0) -> Dictionary:
	var air := build.pack_temp_c if is_nan(temp_c) else temp_c
	var p := pack_of(build)
	var r := float(p["r"])
	var charge_as := float(p["mah"]) * 3.6
	var locked := 1.0 - PackCold.capacity_factor(build.battery, air)
	var steps := clampi(ceili(seconds / STEP_S), 1, MAX_STEPS)
	var dt := seconds / float(steps)
	var held := PackCanHold.fitted(build)
	var q: Dictionary = held["inputs"]
	var thermal: bool = held["ok"]
	var ha := PackHeat.conductance_w_per_k(float(q["area_m2"]), air_mps) if thermal else 0.0
	var capacity := float(q["mass_g"]) / 1000.0 * float(q["cp"]) if thermal else 0.0
	var side := int(q["side"])
	var temp := air + rise
	var peak := PackHeat.hottest_c(temp, air, side)
	var rest := resting_v(build, soc)
	var chem := String(q.get("chemistry", ""))
	var fast_r := r * PackSag.fast_factor(soc, temp, chem)
	var amps: float = draw.call(rest - slow_v, fast_r)
	var start_v := rest - slow_v - amps * fast_r
	var trace := PackedVector2Array([Vector2(0.0, start_v)])
	var floor_pack := float(p["floor_v"]) * float(p["cells"])
	var tight := maxf(rest - start_v, 0.0) / maxf(rest - floor_pack, 1e-3)
	var out := {"start_a": amps, "start_v": start_v, "min_v": start_v, "marks": {}}
	var left := soc
	var used_as := 0.0
	var end_v := start_v
	var empty_s := -1.0
	for i in steps:
		var next_slow := PackSag.step_v(slow_v, amps, r * PackSag.slow_factor(left, temp, chem), dt, float(q["slow_share"]))
		if thermal and left > locked:
			temp = PackHeat.step_c(temp, air, PackHeat.watts(amps, fast_r, (slow_v + next_slow) * 0.5), ha, capacity, dt)
			peak = maxf(peak, PackHeat.hottest_c(temp, air, side))
		used_as += amps * dt
		left = maxf(soc - used_as / charge_as, 0.0)
		if left <= locked and empty_s < 0.0 and amps > 0.0:
			empty_s = float(i + 1) * dt
		slow_v = next_slow
		rest = resting_v(build, left)
		fast_r = r * PackSag.fast_factor(left, temp, chem)
		amps = draw.call(rest - slow_v, fast_r)
		end_v = rest - slow_v - amps * fast_r
		trace.append(Vector2(float(i + 1) * dt, end_v))
		out["min_v"] = minf(float(out["min_v"]), end_v)
		tight = maxf(tight, maxf(rest - end_v, 0.0) / maxf(rest - floor_pack, 1e-3))
		for t in marks:
			if not out["marks"].has(t) and float(i + 1) * dt >= float(t) - 1e-9:
				out["marks"][t] = end_v
	out.merge({"end_a": amps, "end_v": end_v, "soc": left, "slow_v": slow_v, "temp_c": temp,
		"rise": temp - air, "peak_rise": peak - air, "empty_s": empty_s,
		"sag_share": tight, "mean_a": used_as / seconds if seconds > 0.0 else amps, "trace": trace})
	return out


static func steady(amps: float) -> Callable:
	return func(_v: float, _r: float) -> float: return amps


## The motors at `throttle`, held back so the pack never gives more than its printed current: a warming pack would pass it.
static func at_throttle(build: Build, throttle: float) -> Callable:
	return func(v: float, r: float) -> float: return held_a(build, build.draw_at_a(throttle, v, r))


## `amps`, no higher than the fitted pack's printed current (0 = none printed).
static func held_a(build: Build, amps: float) -> float:
	var printed := build.pack_max_amps()
	return minf(amps, printed) if printed > 0.0 else amps


## The most throttle that keeps every cell at or over its low limit through a punch from charge `soc`.
static func throttle_over_floor(build: Build, soc: float, temp_c := NAN) -> float:
	var p := pack_of(build)
	var floor_pack := float(p["floor_v"]) * float(p["cells"])
	var top := build.max_throttle_fraction()
	if float(run(build, soc, PUNCH_S, at_throttle(build, top), 0.0, [], temp_c)["min_v"]) >= floor_pack:
		return top
	var low := 0.0
	var high := top
	for _i in 20:
		var mid := (low + high) * 0.5
		if float(run(build, soc, PUNCH_S, at_throttle(build, mid), 0.0, [], temp_c)["min_v"]) < floor_pack:
			high = mid
		else:
			low = mid
	return low


## Full throttle from rest at each charge in CHARGES (shares of what there is at this temperature), then the throttle shut. Volts are per cell.
static func sag(build: Build, temp_c := NAN) -> Array:
	var p := pack_of(build)
	var n := float(p["cells"])
	var out: Array = []
	var top := build.max_throttle_fraction()
	var locked := 1.0 - PackCold.capacity_factor(build.battery, build.pack_temp_c if is_nan(temp_c) else temp_c)
	for share_left in CHARGES:
		# A share of the charge there is at this temperature, as "From 20% left" is in the load cases.
		var soc: float = locked + float(share_left) * (1.0 - locked)
		var drop := run(build, soc, 30.0, at_throttle(build, top), 0.0, [10.0, 30.0], temp_c)
		var rest_after := resting_v(build, float(drop["soc"]))
		var slow := float(drop["slow_v"])
		var row := {"soc": share_left, "start_soc": soc, "rest_v": resting_v(build, soc) / n, "start_v": float(drop["start_v"]) / n,
			"v10": float(drop["marks"][10.0]) / n, "v30": float(drop["end_v"]) / n, "start_a": drop["start_a"],
			"end_a": drop["end_a"], "soc_after": drop["soc"], "rest_after_v": rest_after / n,
			"flat": float(drop["empty_s"]) >= 0.0}
		for t in [0.0, 10.0, 60.0]:
			row["off%d" % int(t)] = (rest_after - PackSag.step_v(slow, 0.0, float(p["r"]), t)) / n
		row["throttle_ok"] = throttle_over_floor(build, soc, temp_c)
		out.append(row)
	return out


## Hover and cruise with only the landing reserve left, the same runs as the load cases' "From 20% left":
## [{name, volts (the lowest, per cell), floor_v}] for each that takes a cell under its low limit, and
## {name: "Hover", cannot: true} when the drone can no longer hold itself up.
static func reserve_problems(build: Build) -> Array:
	var out: Array = []
	if not build.absent.is_empty() or not build.can_hover() or not PackCanHold.fitted(build)["ok"]:
		return out
	var p := pack_of(build)
	var from: Dictionary = PackLoadCases.starts(build, build.pack_temp_c)[1]
	for row in [["Hover", PowerFigures.hover_draw_a(build), "hover"], ["Cruise", PackCanHold.cruise_a(build), "cruise"]]:
		var one := PackLoadCases.answer(build, float(row[1]), PackLoadCases.LANDING_S, from, build.pack_temp_c, 0.0,
			PackCanHold.air_mps(build, row[2]))
		var volts := float(one["run"]["min_v"]) / float(p["cells"])
		if volts < float(p["floor_v"]):
			out.append({"name": row[0], "volts": volts, "floor_v": p["floor_v"]})
	if PackLoadCases.hover_lost(build, float(from["slow_v"])):
		out.append({"name": "Hover", "cannot": true})
	return out
