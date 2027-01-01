class_name FlightLegs
extends RefCounted
## The legs of Build's flight profile, and which of them the pack cannot fly: the leg's current takes a cell under its low
## limit, or the thrust is out of reach with this pack and would not be with a perfect one. Every leg counts in the flight
## time. Where the thrust is out of reach, the leg counts at the current that thrust needs (`_needed_a`), never at the
## ceiling of a weak pack, so a weaker pack cannot read as flying longer.

const PACK := "pack"
const NAMES := {"hover / slow": "hover", "cruise": "cruise", "fast": "fast flight", "manoeuvre": "2 g turns",
	"punch": "3 g punches"}


## Each leg as {name, fraction, amps (what flight time counts), reached (the thrust is there), why ("" or PACK)}.
## Under 25 C the pack's resistance is taken at its average temperature over the flight (PackHeat.flight_r_temp).
static func legs(build: Build, open_circuit_v: float, wind_mps: float) -> Array:
	if build.pack_temp_c < PackCold.REFERENCE_C and is_nan(build.r_temp_c):
		return build.at_r_temp(PackHeat.flight_r_temp(build, wind_mps), func() -> Array:
			return legs(build, open_circuit_v, wind_mps))
	var known := signature(build, build.resolve_open_circuit_v(open_circuit_v), wind_mps)
	if build.flight_legs.has(known):
		return (build.flight_legs[known] as Array).duplicate(true)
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
		if volts - amps * build.pack_r_ohm() < float(p["floor_v"]) * float(p["cells"]):
			why = PACK
		elif not reach["reached"] and build.with_unrated_pack(func() -> bool:
				var ideal := {}
				build.flight_current_at_a(airspeed, g, build.peak_thrust(open_circuit_v)["throttle"], open_circuit_v, false, ideal,
					true)
				return ideal["reached"]):
			why = PACK
		var flown := amps
		if not reach["reached"]:
			amps = _needed_a(build, airspeed, g, open_circuit_v)
		out.append({"name": segment["name"], "fraction": float(segment["fraction"]), "amps": amps, "flown": flown,
			"reached": reach["reached"], "why": why})
	build.flight_legs[known] = out.duplicate(true)
	return out


## Everything a leg is worked from, as it stands now. `_recompute` empties the kept legs besides; this also catches a figure
## set on the build without one (the pack's own record, the temperature, k_t behind a lower deck).
static func signature(build: Build, volts: float, wind_mps: float) -> Array:
	return [volts, wind_mps, build.pack_temp_c, build.pack_r_ohm(), build.battery.hash(), build.motor.hash(),
		build.propeller.hash(), build.esc.hash(), build.k_t, build.k_q, build.drag_axes, build.weight_n(),
		build.air.kgm3(), build.absent.size()]


## The current an out-of-reach leg's thrust needs, with the pack's rating set aside: on this pack's own resistance if that
## gets there; if not, at the highest resistance that still does (so it never falls as resistance rises). A thrust the
## motors or ESC cannot give on any pack is their flat-out current on a perfect
## one: the flat-out current on a real pack rises and falls with its resistance.
static func _needed_a(build: Build, airspeed: float, g: float, open_circuit_v: float) -> float:
	# The search asks only whether the thrust is there; the current is solved once, for the answer.
	var at := func(r: float, reach_only: bool) -> Dictionary:
		return build.with_unrated_pack(func() -> Dictionary:
			var reach := {}
			var amps := build.flight_current_at_a(airspeed, g, build.peak_thrust(open_circuit_v)["throttle"], open_circuit_v,
				false, reach, reach_only)
			return {"amps": amps, "reached": reach["reached"]}, r)
	var own := float(build.battery["specs"]["internal_r_ohm"])
	if at.call(own, true)["reached"]:
		return at.call(own, false)["amps"]
	var low := 1.0e-6
	if not at.call(low, true)["reached"]:
		return at.call(low, false)["amps"]
	var high := own
	for _i in 16:
		var mid := (low + high) * 0.5
		if at.call(mid, true)["reached"]:
			low = mid
		else:
			high = mid
	return at.call(low, false)["amps"]


## The names of the legs the pack cannot fly, at the voltage flight time is quoted at.
static func unflown(build: Build, wind_mps := Build.WIND_FROM_FIELD) -> PackedStringArray:
	var out := PackedStringArray()
	for leg in legs(build, Build.AT_NOMINAL, build.field_wind_mps if wind_mps < 0.0 else wind_mps):
		if leg["why"] != "":
			out.append(NAMES[leg["name"]])
	return out


## The time-weighted current of the whole profile: "amps", what the legs' thrust needs (flight time), or "flown", what
## the drone really draws over them (the wires, and what a screen calls its current).
static func average_a(build: Build, open_circuit_v: float, wind_mps: float, key := "amps") -> float:
	var total := 0.0
	for leg in legs(build, open_circuit_v, wind_mps):
		total += float(leg["fraction"]) * float(leg[key])
	return total
