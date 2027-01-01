class_name PackLoadCases
extends RefCounted
## Ways of loading this drone's pack, each worked from a full pack and from a nearly empty one (the landing reserve): hover,
## cruise, a punch, a climb at full throttle, and the climb with the design's payload. Volts and heat from PackUnderLoad,
## the printed rating and the heat limit from PackCanHold's inputs. A case says what stops it; nothing is capped by that.

const LOW_V := "low voltage"
const HEAT := "heat"
const PRINTED := "printed rating"
const EMPTY := "pack runs empty"
const NO_LIFT := "cannot lift it"
## The hover from the reserve is the landing.
const LANDING_S := 30.0
const PUNCH_S := 10.0
const CLIMB_S := 30.0


## [{id, name, seconds [full, low], amps (NAN = full throttle), full: answer, low: answer, known}]. The payload row has no
## answers when nothing is fitted (`none` says so). `class_payload` is DroneClass.payload_for the design's class.
static func rows(build: Build, temp_c := NAN, class_payload: Dictionary = {}) -> Array:
	var out: Array = []
	if not build.absent.is_empty():
		return out
	if is_nan(temp_c):
		temp_c = build.pack_temp_c
	var from := starts(build, temp_c)
	var full_s := usable_as(build, temp_c)
	var hover_a := PowerFigures.hover_draw_a(build)
	var cruise_a := PackCanHold.cruise_a(build) if build.can_hover() else 0.0
	var legs := FlightLegs.legs(build, Build.AT_NOMINAL, build.field_wind_mps) if build.can_hover() else []
	for spec in [["hover", "Hover", hover_a, [full_s / maxf(hover_a, 1e-9), LANDING_S]],
			["cruise", "Cruise", cruise_a, [full_s / maxf(cruise_a, 1e-9), LANDING_S]],
			["punch", "10 s punch", NAN, [PUNCH_S, PUNCH_S]], ["climb", "30 s full climb", NAN, [CLIMB_S, CLIMB_S]]]:
		var row := {"id": spec[0], "name": spec[1], "amps": spec[2], "seconds": spec[3],
			"known": PackCanHold.fitted(build)["ok"]}
		for i in 2:
			var key: String = ["full", "low"][i]
			if not is_nan(float(spec[2])) and float(spec[2]) <= 0.0:
				row[key] = {"amps": 0.0, "start_v": 0.0, "end_v": 0.0, "power_w": 0.0, "stops": [_stopper(build)],
					"empty_s": -1.0}
				continue
			var one := answer(build, spec[2], spec[3][i], from[i], temp_c, 0.0,
				PackCanHold.air_mps(build, String(spec[0])))
			var stops: Array = one["stops"]
			if row["id"] == "cruise" and not legs.is_empty() and not legs[1]["reached"] and legs[1]["why"] == "":
				stops.append(_stopper(build))
			if row["id"] == "hover" and key == "low" and hover_lost(build, float(from[i]["slow_v"])):
				stops.append(LOW_V if not LOW_V in stops else _stopper(build))
			row[key] = one
		out.append(row)
	out.append(payload_row(build, temp_c, class_payload, from))
	return out


## The charge a flight uses at this temperature, amp seconds: the usable share of what there is.
static func usable_as(build: Build, temp_c: float) -> float:
	return Build.USABLE_CAPACITY_FRACTION * PackCold.capacity_factor(build.battery, temp_c) \
		* float(PackUnderLoad.pack_of(build)["mah"]) * 3.6


## The two starting states: a rested full pack, and the reserve as a hover from full leaves it (slow drop and warmth too).
static func starts(build: Build, temp_c := NAN) -> Array:
	if is_nan(temp_c):
		temp_c = build.pack_temp_c
	var full := {"soc": 1.0, "slow_v": 0.0, "rise": 0.0}
	var reserve := 1.0 - Build.USABLE_CAPACITY_FRACTION * PackCold.capacity_factor(build.battery, temp_c)
	var low := {"soc": reserve, "slow_v": 0.0, "rise": 0.0}
	var hover_a := PowerFigures.hover_draw_a(build)
	if hover_a > 0.0:
		var held := PackCanHold.fitted(build)
		if held["ok"]:
			var q: Dictionary = (held["inputs"] as Dictionary).duplicate()
			q["air_c"] = temp_c
			var run := PackHeat.march(q, hover_a, usable_as(build, temp_c) / hover_a, PackCanHold.air_mps(build, "hover"))
			low = {"soc": reserve, "slow_v": run["slow_v"], "rise": float(run["average"]) - temp_c}
	return [full, low]


## One load from one starting state: `amps` for `seconds`, or full throttle when `amps` is NAN, with `extra_w` drawn
## besides, the pack cooled by air at `air_mps` (NAN = the wind).
## {amps (at the start), start_v, end_v (per cell), power_w, stops, empty_s, run}.
static func answer(build: Build, amps: float, seconds: float, start: Dictionary, temp_c := NAN, extra_w := 0.0,
		air_mps := NAN) -> Dictionary:
	if is_nan(temp_c):
		temp_c = build.pack_temp_c
	var held := PackCanHold.fitted(build)
	var p := PackUnderLoad.pack_of(build)
	var draw := PackUnderLoad.steady(amps)
	if is_nan(amps):
		var motors := PackUnderLoad.at_throttle(build, build.max_throttle_fraction())
		draw = motors if extra_w <= 0.0 else func(v: float, r: float) -> float:
			var i: float = motors.call(v, r)
			return PackUnderLoad.held_a(build, i + extra_w / maxf(v - i * r, 1.0))
	var run := PackUnderLoad.run(build, start["soc"], seconds, draw, start["slow_v"], [], temp_c, start["rise"],
		build.field_wind_mps if is_nan(air_mps) else air_mps)
	var n := float(p["cells"])
	var out := {"amps": run["start_a"], "start_v": float(run["start_v"]) / n, "end_v": float(run["end_v"]) / n,
		"power_w": float(run["start_v"]) * float(run["start_a"]), "stops": [], "empty_s": run["empty_s"], "run": run}
	if float(run["start_a"]) <= 0.0:
		return out
	# Volts at or under nothing: no pack gives this current. The verdict says so and no volts or watts are shown.
	out["cannot"] = float(run["min_v"]) <= 0.0
	if float(run["empty_s"]) >= 0.0 and float(run["empty_s"]) < seconds - 1e-6:
		out["stops"].append(EMPTY)
	if float(run["min_v"]) / n < float(p["floor_v"]):
		out["stops"].append(LOW_V)
	if held["ok"]:
		if temp_c + float(run["peak_rise"]) > float(held["inputs"]["limit_c"]):
			out["stops"].append(HEAT)
		if float(run["start_a"]) > float(held["printed_a"]) * PackCanHold.CAP_SLACK:
			out["stops"].append(PRINTED)
	return out


## The full climb with the design's payload: the fitted payload part (already in the weight), else the class's own payload
## (put on for the sum and taken off again). Full throttle draws the same either way; what changes is the thrust to spare,
## `lift` = thrust at the end of the climb over the weight.
static func payload_row(build: Build, temp_c: float, class_payload: Dictionary, from: Array) -> Dictionary:
	var part_g := build.payload_part_mass_g()
	var use_class := part_g <= 0.0 and float(class_payload.get("mass_g", 0.0)) > 0.0
	var row := {"id": "payload", "name": "Climb with payload", "amps": NAN, "seconds": [CLIMB_S, CLIMB_S],
		"known": PackCanHold.fitted(build)["ok"]}
	if part_g <= 0.0 and not use_class:
		row["none"] = "No payload fitted."
		return row
	var was := {"w": build.payload_w, "mass_g": build.payload_mass_g}
	if use_class:
		build.apply_class_payload(class_payload)
	var mass_g := build.total_payload_mass_g()
	row["name"] = "30 s climb, %s %s" % [_mass_words(mass_g), "class payload" if use_class else "payload"]
	for i in 2:
		var one := answer(build, NAN, CLIMB_S, from[i], temp_c, build.payload_load_w())
		var run: Dictionary = one["run"]
		one["lift"] = _thrust_n(build, float(run["end_v"]), float(run["end_a"]), build.payload_load_w()) / build.weight_n()
		if float(one["lift"]) <= 1.0:
			one["stops"].append(NO_LIFT)
		row[["full", "low"][i]] = one
	if use_class:
		build.apply_class_payload(was)
	return row


## The thrust at the end of a full-throttle load: pack volts `volts` and current `amps`, `extra_w` of it not the motors'.
## Where the printed current holds the motors back, their thrust is what that current gives, not full throttle's.
static func _thrust_n(build: Build, volts: float, amps: float, extra_w: float) -> float:
	var top := build.max_throttle_fraction()
	var printed := build.pack_max_amps()
	if not (printed > 0.0 and amps >= printed * (1.0 - 1e-9)):
		return build.thrust_at_throttle_n(top, volts + amps * build.pack_r_ohm())
	var motor_a := amps - extra_w / maxf(volts, 1.0)
	var low := 0.0
	var high := top
	if build.draw_at_a(top, volts, 0.0) <= motor_a:
		low = top
	else:
		for _i in 40:
			var mid := (low + high) * 0.5
			if build.draw_at_a(mid, volts, 0.0) > motor_a:
				high = mid
			else:
				low = mid
	return build.with_unrated_pack(func() -> float: return build.thrust_at_throttle_n(low, volts))


static func _mass_words(g: float) -> String:
	return "%.1f kg" % (g / 1000.0) if g >= 1000.0 else "%.0f g" % g


## A hover that cannot be held with the reserve left.
static func hover_lost(build: Build, slow_v: float) -> bool:
	var open_v := PackUnderLoad.resting_v(build,
		1.0 - Build.USABLE_CAPACITY_FRACTION * PackCold.capacity_factor(build.battery, build.pack_temp_c)) - slow_v
	return build.thrust_at_throttle_n(build.max_throttle_fraction(), open_v) <= build.weight_n() and not build.can_hover(open_v)


## "motors", "ESC" or "printed rating": what holds full throttle back ("motors" when nothing does).
static func _stopper(build: Build) -> String:
	if build.max_throttle_fraction() >= 0.99:
		return "motors"
	return {"motors": "motors", "esc": "ESC", "battery": PRINTED}.get(String(build.limiting_component()["name"]), "motors")


## What caps full throttle below 100%, as a sentence; "" when nothing does.
static func cap_words(build: Build) -> String:
	var top := build.max_throttle_fraction()
	if top >= 0.99:
		return ""
	var by := _stopper(build)
	return "Full throttle here is %.0f%%: the %s holds it there%s." % [100.0 * top,
		{"motors": "motors' rating", "ESC": "ESC's rating", PRINTED: "pack's printed rating"}[by],
		" (the motors' rating, not the pack)" if by == "motors" else ""]
