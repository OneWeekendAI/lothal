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
static func rows(build: Build, temp_c := 25.0, class_payload: Dictionary = {}) -> Array:
	var out: Array = []
	if not build.absent.is_empty():
		return out
	var from := starts(build, temp_c)
	var full_s := Build.USABLE_CAPACITY_FRACTION * float(PackUnderLoad.pack_of(build)["mah"]) * 3.6
	var hover_a := PowerFigures.hover_draw_a(build)
	var cruise_a := PackCanHold.cruise_a(build) if build.can_hover() else 0.0
	var legs := FlightLegs.legs(build, Build.AT_NOMINAL, build.field_wind_mps) if build.can_hover() else []
	for spec in [["hover", "Hover", hover_a, [full_s / maxf(hover_a, 1e-9), LANDING_S]],
			["cruise", "Cruise", cruise_a, [full_s / maxf(cruise_a, 1e-9), LANDING_S]],
			["punch", "10 s punch", NAN, [PUNCH_S, PUNCH_S]], ["climb", "30 s full climb", NAN, [CLIMB_S, CLIMB_S]]]:
		var row := {"id": spec[0], "name": spec[1], "amps": spec[2], "seconds": spec[3],
			"known": PackCanHold.pack(build.battery)["ok"]}
		for i in 2:
			var key: String = ["full", "low"][i]
			if not is_nan(float(spec[2])) and float(spec[2]) <= 0.0:
				row[key] = {"amps": 0.0, "start_v": 0.0, "end_v": 0.0, "power_w": 0.0, "stops": [_stopper(build)],
					"empty_s": -1.0}
				continue
			var one := answer(build, spec[2], spec[3][i], from[i], temp_c)
			var stops: Array = one["stops"]
			if row["id"] == "cruise" and not legs.is_empty() and not legs[1]["reached"] and legs[1]["why"] == "":
				stops.append(_stopper(build))
			if row["id"] == "hover" and key == "low" and _hover_lost(build, float(from[i]["slow_v"])):
				stops.append(LOW_V if not LOW_V in stops else _stopper(build))
			row[key] = one
		out.append(row)
	out.append(payload_row(build, temp_c, class_payload, from))
	return out


## The two starting states: a rested full pack, and the reserve as a hover from full leaves it (slow drop and warmth too).
static func starts(build: Build, temp_c := 25.0) -> Array:
	var full := {"soc": 1.0, "slow_v": 0.0, "rise": 0.0}
	var reserve := 1.0 - Build.USABLE_CAPACITY_FRACTION
	var low := {"soc": reserve, "slow_v": 0.0, "rise": 0.0}
	var hover_a := PowerFigures.hover_draw_a(build)
	if hover_a > 0.0:
		var seconds := Build.USABLE_CAPACITY_FRACTION * float(PackUnderLoad.pack_of(build)["mah"]) * 3.6 / hover_a
		var run := PackUnderLoad.run(build, 1.0, seconds, PackUnderLoad.steady(hover_a), 0.0, [], temp_c, _thermal(build, 0.0))
		low = {"soc": reserve, "slow_v": run["slow_v"], "rise": run["rise"]}
	return [full, low]


## One load from one starting state: `amps` for `seconds`, or full throttle when `amps` is NAN, with `extra_w` drawn besides.
## {amps (at the start), start_v, end_v (per cell), power_w, stops, empty_s, run}.
static func answer(build: Build, amps: float, seconds: float, start: Dictionary, temp_c := 25.0, extra_w := 0.0) -> Dictionary:
	var held := PackCanHold.pack(build.battery)
	var p := PackUnderLoad.pack_of(build)
	var draw := PackUnderLoad.steady(amps)
	if is_nan(amps):
		var motors := PackUnderLoad.at_throttle(build, build.max_throttle_fraction())
		draw = motors if extra_w <= 0.0 else func(v: float, r: float) -> float:
			var i: float = motors.call(v, r)
			return i + extra_w / maxf(v - i * r, 1.0)
	var run := PackUnderLoad.run(build, start["soc"], seconds, draw, start["slow_v"], [], temp_c,
		_thermal(build, start["rise"]))
	var n := float(p["cells"])
	var out := {"amps": run["start_a"], "start_v": float(run["start_v"]) / n, "end_v": float(run["end_v"]) / n,
		"power_w": float(run["start_v"]) * float(run["start_a"]), "stops": [], "empty_s": run["empty_s"], "run": run}
	if float(run["start_a"]) <= 0.0:
		return out
	if float(run["empty_s"]) >= 0.0 and float(run["empty_s"]) < seconds - 1e-6:
		out["stops"].append(EMPTY)
	if float(run["min_v"]) / n < float(p["floor_v"]):
		out["stops"].append(LOW_V)
	if held["ok"]:
		if temp_c + float(run["peak_rise"]) > BatteryModel.max_temp_c(String(held["inputs"]["chemistry"])):
			out["stops"].append(HEAT)
		if float(run["start_a"]) > float(held["printed_a"]) * PackCanHold.CAP_SLACK:
			out["stops"].append(PRINTED)
	return out


## The pack's heat sink and heat capacity for PackUnderLoad.run ({} when they cannot be worked out).
static func _thermal(build: Build, rise: float) -> Dictionary:
	var held := PackCanHold.pack(build.battery)
	if not held["ok"]:
		return {}
	var q: Dictionary = held["inputs"]
	return {"ha": PackRatingCheck.cooling_w_per_k(float(q["area_m2"])),
		"capacity": float(q["mass_g"]) / 1000.0 * float(q["cp"]), "rise": rise}


## The full climb with the design's payload: the fitted payload part (already in the weight), else the class's own payload
## (put on for the sum and taken off again). Full throttle draws the same either way; what changes is the thrust to spare,
## `lift` = thrust at the end of the climb over the weight.
static func payload_row(build: Build, temp_c: float, class_payload: Dictionary, from: Array) -> Dictionary:
	var part_g := build.payload_part_mass_g()
	var use_class := part_g <= 0.0 and float(class_payload.get("mass_g", 0.0)) > 0.0
	var row := {"id": "payload", "name": "Climb with payload", "amps": NAN, "seconds": [CLIMB_S, CLIMB_S],
		"known": PackCanHold.pack(build.battery)["ok"]}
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
		var open_v := float(run["end_v"]) + float(run["end_a"]) * float(PackUnderLoad.pack_of(build)["r"])
		one["lift"] = build.thrust_at_throttle_n(build.max_throttle_fraction(), open_v) / build.weight_n()
		if float(one["lift"]) <= 1.0:
			one["stops"].append(NO_LIFT)
		row[["full", "low"][i]] = one
	if use_class:
		build.apply_class_payload(was)
	return row


static func _mass_words(g: float) -> String:
	return "%.1f kg" % (g / 1000.0) if g >= 1000.0 else "%.0f g" % g


## A hover that cannot be held with the reserve left.
static func _hover_lost(build: Build, slow_v: float) -> bool:
	var open_v := PackUnderLoad.resting_v(build, 1.0 - Build.USABLE_CAPACITY_FRACTION) - slow_v
	return build.thrust_at_throttle_n(build.max_throttle_fraction(), open_v) <= build.weight_n() and not build.can_hover(open_v)


## A short line where these cases and the Power tab's "can hold" give different answers about heat, and why; "" when they
## agree. The Power tab holds one current, leaves the slow drop's heat out and starts at 25 °C.
static func power_tab_note(build: Build, rows_now: Array, temp_c := 25.0) -> String:
	var held := PackCanHold.pack(build.battery)
	if not held["ok"] or rows_now.is_empty():
		return ""
	var hotter: Array = []
	var cooler: Array = []
	for pair in [["hover", PowerFigures.hover_draw_a(build), "hover"],
			["cruise", PackCanHold.cruise_a(build) if build.can_hover() else 0.0, "cruise"],
			["climb", PowerFigures.worst_draw_a(build), "the 30 s climb"]]:
		if float(pair[1]) <= 0.0:
			continue
		var h := PackCanHold.hold(held, float(pair[1]))
		var tab_hot: bool = not h["within"] and h["by"] == PackCanHold.HEAT and not h.get("lands", false)
		if pair[0] == "climb":
			tab_hot = tab_hot and float(h["seconds"]) < CLIMB_S
		for row in rows_now:
			if row["id"] != pair[0]:
				continue
			var here: bool = HEAT in (row["full"]["stops"] as Array)
			if here != tab_hot:
				(hotter if here else cooler).append(pair[2])
	var out: Array = []
	var cold := not is_equal_approx(temp_c, 25.0)
	if not hotter.is_empty():
		out.append("Hotter here than on the Power tab (%s): the slow drop's heat is counted%s." % [", ".join(PackedStringArray(hotter)),
			", from %.0f °C" % temp_c if cold else ""])
	if not cooler.is_empty():
		out.append("Cooler here than on the Power tab (%s): the current falls as the pack sags%s." % [
			", ".join(PackedStringArray(cooler)), ", from %.0f °C" % temp_c if cold else ""])
	return " ".join(PackedStringArray(out))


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
