class_name FlightLegs
extends RefCounted
## The legs of Build's flight profile, and which of them the pack cannot fly: the leg's current takes a cell under its low
## limit, or the thrust is out of reach with this pack and would not be with a perfect one. A leg only the motors or the
## ESC cannot give is flown flat out, as before. Flight time averages the legs the pack can fly, and the others are named.

const PACK := "pack"
const NAMES := {"hover / slow": "hover", "cruise": "cruise", "fast": "fast flight", "manoeuvre": "2 g turns",
	"punch": "3 g punches"}


## Each leg as {name, fraction, amps, reached (the thrust is there), why ("" or PACK)}.
static func legs(build: Build, open_circuit_v: float, wind_mps: float) -> Array:
	var p := PackUnderLoad.pack_of(build)
	var volts := build.resolve_open_circuit_v(open_circuit_v)
	# One peak solve for all the legs: it is 400 thrust evaluations and does not depend on airspeed.
	var ceiling: float = build.peak_thrust(open_circuit_v)["throttle"]
	var out: Array = []
	for segment in Build.FREESTYLE_FLIGHT_PROFILE:
		var airspeed := float(segment["airspeed_mps"]) + wind_mps
		var g := float(segment["load_factor"])
		var reach := {}
		var amps := build.flight_current_at_a(airspeed, g, ceiling, open_circuit_v, false, reach)
		var why := ""
		if volts - amps * float(p["r"]) < float(p["floor_v"]) * float(p["cells"]):
			why = PACK
		elif not reach["reached"] and build.with_ideal_pack(func() -> bool:
				var ideal := {}
				build.flight_current_at_a(airspeed, g, build.peak_thrust(open_circuit_v)["throttle"], open_circuit_v, false, ideal)
				return ideal["reached"]):
			why = PACK
		out.append({"name": segment["name"], "fraction": float(segment["fraction"]), "amps": amps,
			"reached": reach["reached"], "why": why})
	return out


## The names of the legs the pack cannot fly, at the voltage flight time is quoted at.
static func unflown(build: Build, wind_mps := Build.WIND_FROM_FIELD) -> PackedStringArray:
	var out := PackedStringArray()
	for leg in legs(build, Build.AT_NOMINAL, build.field_wind_mps if wind_mps < 0.0 else wind_mps):
		if leg["why"] != "":
			out.append(NAMES[leg["name"]])
	return out


## The time-weighted current of the legs the pack can fly (0 if it can fly none). Which legs those are is always decided
## at the nominal voltage, so a countdown on an emptying pack does not jump as legs drop out.
static func average_a(build: Build, open_circuit_v: float, wind_mps: float) -> float:
	var at_nominal := legs(build, Build.AT_NOMINAL, wind_mps)
	var now := at_nominal if open_circuit_v < 0.0 else legs(build, open_circuit_v, wind_mps)
	var total := 0.0
	var share := 0.0
	for i in now.size():
		if at_nominal[i]["why"] == "":
			total += float(now[i]["fraction"]) * float(now[i]["amps"])
			share += float(now[i]["fraction"])
	return total / share if share > 0.0 else 0.0
