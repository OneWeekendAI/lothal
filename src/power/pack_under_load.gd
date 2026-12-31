class_name PackUnderLoad
extends RefCounted
## The fitted pack's voltage through a load, stepped in time: the resting voltage from BatteryModel at the charge left,
## minus current x resistance, minus PackSag's slow term. Full throttle draws are the drone's own (Build.draw_at_a), so
## they fall as the pack sags. Every result is an estimate. Nothing here caps what the drone may do.

const CHARGES := [1.0, 0.5, 0.2]
const PUNCH_S := 10.0
const STEP_S := 0.1
const MAX_STEPS := 2000


## {r (ohm, whole pack), mah, cells, floor_v (per cell)}.
static func pack_of(build: Build) -> Dictionary:
	var s: Dictionary = build.battery.get("specs", {})
	var held: Dictionary = PackCanHold.pack(build.battery)
	var floor_v := float(held["inputs"].get("floor_v", 0.0))
	if not floor_v > 0.0:
		floor_v = BatteryModel.min_cell_v(String(s.get("chemistry", "")))
	return {"r": float(s["internal_r_ohm"]), "mah": float(s["mah"]), "cells": maxi(int(s.get("cells", 1)), 1), "floor_v": floor_v}


static func resting_v(build: Build, soc: float) -> float:
	var model := build.battery_model()
	model.used_mah = model.capacity_mah * (1.0 - soc)
	return model.resting_voltage_v()


## `seconds` of load from charge `soc`, the slow drop starting at `slow_v`. `draw` maps the voltage the drone sees with
## no current (resting less the slow drop) to amps. Returns pack volts and amps: start/end, the lowest volts, the charge
## and slow drop left behind, the mean current, and the volts at each time in `marks`.
static func run(build: Build, soc: float, seconds: float, draw: Callable, slow_v := 0.0, marks: Array = []) -> Dictionary:
	var p := pack_of(build)
	var r := float(p["r"])
	var charge_as := float(p["mah"]) * 3.6
	var steps := clampi(ceili(seconds / STEP_S), 1, MAX_STEPS)
	var dt := seconds / float(steps)
	var rest := resting_v(build, soc)
	var amps: float = draw.call(rest - slow_v)
	var start_v := rest - slow_v - amps * r
	var out := {"start_a": amps, "start_v": start_v, "min_v": start_v, "marks": {}}
	var left := soc
	var used_as := 0.0
	var end_v := start_v
	for i in steps:
		used_as += amps * dt
		left = maxf(soc - used_as / charge_as, 0.0)
		slow_v = PackSag.step_v(slow_v, amps, r, dt)
		rest = resting_v(build, left)
		amps = draw.call(rest - slow_v)
		end_v = rest - slow_v - amps * r
		out["min_v"] = minf(float(out["min_v"]), end_v)
		for t in marks:
			if not out["marks"].has(t) and float(i + 1) * dt >= float(t) - 1e-9:
				out["marks"][t] = end_v
	out.merge({"end_a": amps, "end_v": end_v, "soc": left, "slow_v": slow_v,
		"mean_a": used_as / seconds if seconds > 0.0 else amps})
	return out


static func steady(amps: float) -> Callable:
	return func(_v: float) -> float: return amps


static func at_throttle(build: Build, throttle: float) -> Callable:
	return func(v: float) -> float: return build.draw_at_a(throttle, v)


## The most throttle that keeps every cell at or over its low limit through a punch from charge `soc`.
static func throttle_over_floor(build: Build, soc: float) -> float:
	var p := pack_of(build)
	var floor_pack := float(p["floor_v"]) * float(p["cells"])
	var top := build.max_throttle_fraction()
	if float(run(build, soc, PUNCH_S, at_throttle(build, top))["min_v"]) >= floor_pack:
		return top
	var low := 0.0
	var high := top
	for _i in 20:
		var mid := (low + high) * 0.5
		if float(run(build, soc, PUNCH_S, at_throttle(build, mid))["min_v"]) < floor_pack:
			high = mid
		else:
			low = mid
	return low


## Full throttle from rest at each charge in CHARGES, then the throttle shut. Volts are per cell.
static func sag(build: Build) -> Array:
	var p := pack_of(build)
	var n := float(p["cells"])
	var out: Array = []
	var top := build.max_throttle_fraction()
	for soc in CHARGES:
		var drop := run(build, soc, 30.0, at_throttle(build, top), 0.0, [10.0, 30.0])
		var rest_after := resting_v(build, float(drop["soc"]))
		var slow := float(drop["slow_v"])
		var row := {"soc": soc, "rest_v": resting_v(build, soc) / n, "start_v": float(drop["start_v"]) / n,
			"v10": float(drop["marks"][10.0]) / n, "v30": float(drop["end_v"]) / n, "start_a": drop["start_a"],
			"end_a": drop["end_a"], "soc_after": drop["soc"], "rest_after_v": rest_after / n}
		for t in [0.0, 10.0, 60.0]:
			row["off%d" % int(t)] = (rest_after - PackSag.step_v(slow, 0.0, float(p["r"]), t)) / n
		row["throttle_ok"] = throttle_over_floor(build, soc)
		out.append(row)
	return out


## Hover and cruise as they are with only the landing reserve left: [{name, volts (per cell), floor_v}] for each that
## takes a cell under its low limit, and {name: "Hover", cannot: true} when the drone can no longer hold itself up.
static func reserve_problems(build: Build) -> Array:
	var out: Array = []
	if not build.absent.is_empty() or not build.can_hover() or not PackCanHold.pack(build.battery)["ok"]:
		return out
	var p := pack_of(build)
	var soc := 1.0 - Build.USABLE_CAPACITY_FRACTION
	var rest := resting_v(build, soc)
	for row in [["Hover", PowerFigures.hover_draw_a(build)], ["Cruise", PackCanHold.cruise_a(build)]]:
		var amps := float(row[1])
		var volts := (rest - PackSag.settled_v(amps, float(p["r"])) - amps * float(p["r"])) / float(p["cells"])
		if volts < float(p["floor_v"]):
			out.append({"name": row[0], "volts": volts, "floor_v": p["floor_v"]})
	var open_v := rest - PackSag.settled_v(PowerFigures.hover_draw_a(build), float(p["r"]))
	if build.thrust_at_throttle_n(build.max_throttle_fraction(), open_v) <= build.weight_n() and not build.can_hover(open_v):
		out.append({"name": "Hover", "cannot": true})
	return out
