class_name PackLoadCases
extends RefCounted
## Five ways of loading this drone's pack, one row each: hover and cruise from full to the landing reserve, a punch and a
## climb at full throttle from full, and the landing on what is left. Volts from PackUnderLoad, heat and the printed rating
## from PackCanHold's own inputs. A row says what stops it; nothing is capped by saying so.

const LOW_V := "low voltage"
const HEAT := "heat"
const PRINTED := "printed rating"
const LANDING_S := 30.0
const PUNCH_S := 10.0
const CLIMB_S := 30.0


## [{id, name, amps, seconds, start_v, end_v (per cell), power_w, stops: [], known}].
static func rows(build: Build) -> Array:
	var out: Array = []
	if not build.absent.is_empty():
		return out
	var held := PackCanHold.pack(build.battery)
	var p := PackUnderLoad.pack_of(build)
	var reserve := 1.0 - Build.USABLE_CAPACITY_FRACTION
	var charge_as := float(p["mah"]) * 3.6
	var hovers := build.can_hover()
	var legs := FlightLegs.legs(build, Build.AT_NOMINAL, build.field_wind_mps) if hovers else []
	var hover_a := PowerFigures.hover_draw_a(build)
	var cruise_a := PackCanHold.cruise_a(build) if hovers else 0.0
	var top := build.max_throttle_fraction()
	var full := PackUnderLoad.at_throttle(build, top)
	for spec in [
			{"id": "hover", "name": "Hover", "amps": hover_a, "seconds": Build.USABLE_CAPACITY_FRACTION * charge_as / maxf(hover_a, 1e-9)},
			{"id": "cruise", "name": "Cruise", "amps": cruise_a, "seconds": Build.USABLE_CAPACITY_FRACTION * charge_as / maxf(cruise_a, 1e-9)},
			{"id": "punch", "name": "10 s punch", "seconds": PUNCH_S},
			{"id": "climb", "name": "30 s full climb", "seconds": CLIMB_S},
			{"id": "landing", "name": "Land at %.0f%% left" % (100.0 * reserve), "amps": hover_a, "seconds": LANDING_S}]:
		var row: Dictionary = spec
		row.merge({"stops": [], "known": held["ok"]})
		var at_full_throttle: bool = not row.has("amps")
		if not at_full_throttle and float(row["amps"]) <= 0.0:
			row.merge({"amps": 0.0, "start_v": 0.0, "end_v": 0.0, "power_w": 0.0, "known": true}, true)
			row["stops"].append(_stopper(build))
			out.append(row)
			continue
		var soc := reserve if row["id"] == "landing" else 1.0
		var slow := PackSag.settled_v(float(row["amps"]), float(p["r"]) * PackSag.slow_factor(soc)) if row["id"] == "landing" else 0.0
		var draw := full if at_full_throttle else PackUnderLoad.steady(float(row["amps"]))
		var run := PackUnderLoad.run(build, soc, float(row["seconds"]), draw, slow)
		if at_full_throttle:
			row["amps"] = run["start_a"]
		row["start_v"] = float(run["start_v"]) / float(p["cells"])
		row["end_v"] = float(run["end_v"]) / float(p["cells"])
		row["power_w"] = float(run["start_v"]) * float(run["start_a"])
		if float(run["min_v"]) / float(p["cells"]) < float(p["floor_v"]):
			row["stops"].append(LOW_V)
		if held["ok"]:
			if _too_hot(held, row, float(run["mean_a"]), at_full_throttle):
				row["stops"].append(HEAT)
			if float(row["amps"]) > float(held["printed_a"]) * PackCanHold.CAP_SLACK:
				row["stops"].append(PRINTED)
		if row["id"] == "cruise" and not legs.is_empty() and not legs[1]["reached"] and legs[1]["why"] == "":
			row["stops"].append(_stopper(build))
		if row["id"] == "landing":
			var open_v := PackUnderLoad.resting_v(build, reserve) - slow
			if build.thrust_at_throttle_n(top, open_v) <= build.weight_n() and not build.can_hover(open_v):
				row["stops"].append(LOW_V if not LOW_V in row["stops"] else _stopper(build))
		out.append(row)
	return out


## Heat over the whole row. A long hover or cruise that reaches the reserve under the limit is not stopped.
static func _too_hot(held: Dictionary, row: Dictionary, amps: float, short: bool) -> bool:
	if not short and row["id"] != "landing":
		var h := PackCanHold.hold(held, amps)
		return not h["within"] and h["by"] == PackCanHold.HEAT and not h.get("lands", false)
	if row["id"] == "landing":
		return false
	var q: Dictionary = held["inputs"]
	var rise := PackRatingCheck.rise_c(amps, float(q["r"]), float(q["mass_g"]), float(q["area_m2"]), float(row["seconds"]),
		float(q["cp"]))
	return PackRatingCheck.START_C + rise > BatteryModel.max_temp_c(String(q["chemistry"]))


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
