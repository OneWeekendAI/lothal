class_name PackHeat
extends RefCounted
## THE heat model of a pack. Every temperature in the app comes from these sums.
##
## Heat made = current x the whole drop: current x resistance (rising as the pack empties, falling as it warms) plus the
## slow drop as it builds (PackSag). Heat stored: mass x heat capacity. Heat lost: standing still, 10 W/(m2 K) over the
## whole surface; in moving air 13 v^0.6 W/(m2 K) over the share of the surface that sees it, never less than standing
## still. Hover counts only the wind: how much of the propellers' air reaches the pack cannot be worked out from the app's
## figures. The temperature is the pack's average; with three or more cells side by side the middle one runs a little
## hotter, and that hottest figure is what is held against the limit.
##
## The limit is the cell's own data sheet where the library has it (80 C at the cell's surface), else the chemistry's.
##
## ESTIMATES: the LiPo heat capacity (880 to 1200), both cooling figures, the exposed share (0.4 to 0.85), the middle
## cell's extra (0.4 to 1.2 C). SOURCED: the Li-ion heat capacity and the limits.

const CP_J_PER_KG_K := {"LiPo": 1050.0, "LiPo HV": 1050.0, "Li-ion": 910.0, "LiFePO4": 900.0}
const STILL_H := 10.0
const FLOW_H := 13.0
const FLOW_EXPONENT := 0.6
const EXPOSED_SHARE := 0.65
const MIDDLE_C := 0.8
## The average rise at which the middle cell is the full MIDDLE_C over it (a hard flight); below it, in proportion.
const MIDDLE_FULL_RISE_C := 20.0
const SIDE_BY_SIDE := 3
const MARCH_STEPS := 240
## The flight trace: one turn through the profile's legs, and its step.
const CYCLE_S := 60.0
const FLIGHT_STEP_S := 1.0


static func cp(chemistry: String) -> float:
	return float(CP_J_PER_KG_K.get(chemistry, 900.0))


## hA in W/K for an outer surface of `area_m2` in air moving past at `air_mps`.
static func conductance_w_per_k(area_m2: float, air_mps := 0.0) -> float:
	return maxf(STILL_H * area_m2, FLOW_H * pow(maxf(air_mps, 0.0), FLOW_EXPONENT) * EXPOSED_SHARE * area_m2)


static func watts(amps: float, r_now_ohm: float, slow_v: float) -> float:
	return amps * (amps * r_now_ohm + slow_v)


## The average temperature `dt` seconds on, exact for steady heat and cooling.
static func step_c(temp_c: float, air_c: float, heat_w: float, ha: float, capacity_j_per_k: float, dt: float) -> float:
	var settled := air_c + heat_w / ha
	return settled + (temp_c - settled) * exp(-dt * ha / capacity_j_per_k)


static func hottest_c(average_c: float, air_c: float, side: int) -> float:
	if side < SIDE_BY_SIDE:
		return average_c
	return average_c + MIDDLE_C * clampf((average_c - air_c) / MIDDLE_FULL_RISE_C, 0.0, 1.0)


## The cells of a pack record that lie side by side: series x parallel.
static func side_by_side(record: Dictionary) -> int:
	return int((record.get("specs", {}) as Dictionary).get("cells", 1)) \
		* maxi(int((record.get("design", {}) as Dictionary).get("parallel", 1)), 1)


## The temperature limit of a cell or pack record: its cell's data sheet first, else its chemistry's.
static func limit_c(record: Dictionary) -> float:
	var s: Dictionary = record.get("specs", {})
	if not s.has("limit_c") and BatteryCard.is_designed(record):
		s = BatteryCard.design_cell(record).get("specs", {})
	if s.has("limit_c"):
		return float(s["limit_c"])
	return BatteryModel.max_temp_c(String((record.get("specs", {}) as Dictionary).get("chemistry", record.get("chemistry", ""))))


## One steady current drawn from a full pack starting at the air's temperature, for `seconds` or until it is empty.
## This is the run that answers volts, heat and time at a steady current: the pack warms and the slow drop builds in it.
## `q`: {r (ohm at 25 C, full), mah, mass_g, area_m2, air_c, cp, limit_c, cold_share, side}, and for volts nominal_v, cells
## and floor_v (per cell).
## {peak (hottest), end (hottest at the end), average (at the end), slow_v (at the end), to_limit_s (INF if not reached),
## floor_s (when a cell is first under floor_v; INF if not, or with no floor_v)}.
static func march(q: Dictionary, amps: float, seconds: float, air_mps := 0.0) -> Dictionary:
	var r := float(q["r"])
	var charge := float(q["mah"]) * 3.6
	var air := float(q.get("air_c", 25.0))
	var limit := float(q["limit_c"])
	var side := int(q.get("side", 1))
	var share := float(q.get("slow_share", PackSag.SLOW_SHARE))
	var chem := String(q.get("chemistry", ""))
	var ha := conductance_w_per_k(float(q["area_m2"]), air_mps)
	var capacity := float(q["mass_g"]) / 1000.0 * float(q["cp"])
	var total := seconds
	if amps > 0.0:
		total = minf(seconds, charge * float(q.get("cold_share", 1.0)) / amps)
	var dt := total / float(MARCH_STEPS)
	var temp := air
	var hot := hottest_c(air, air, side)
	var peak := hot
	var to_limit := 0.0 if hot >= limit else INF
	var slow := 0.0
	var rose := 0.0
	var decay := (1.0 - exp(-dt / PackSag.SLOW_TAU_S)) * PackSag.SLOW_TAU_S / maxf(dt, 1e-12)
	var floor_pack := float(q.get("floor_v", 0.0)) * float(q.get("cells", 0))
	var model: BatteryModel = null
	var floor_s := INF
	var over := INF   # volts above the floor at the last step
	if floor_pack > 0.0 and amps > 0.0:
		model = BatteryModel.create(float(q["nominal_v"]), r, float(q["mah"]), int(q["cells"]), chem)
		over = model.resting_voltage_v() - amps * r * PackSag.fast_factor(1.0, air, chem) - floor_pack
		if over < 0.0:
			floor_s = 0.0
	for i in MARCH_STEPS:
		var soc := maxf(1.0 - amps * (float(i) + 0.5) * dt / charge, 0.0)
		# The resistance is read at the temperature half a step on, as the last step was heading.
		var middle := temp + rose * 0.5
		var slow_r := r * PackSag.slow_factor(soc, middle, chem)
		var target := PackSag.settled_v(amps, slow_r, share)
		var mean_slow := target + (slow - target) * decay
		var next := step_c(temp, air, watts(amps, r * PackSag.fast_factor(soc, middle, chem), mean_slow), ha, capacity, dt)
		rose = next - temp
		slow = PackSag.step_v(slow, amps, slow_r, dt, share)
		var next_hot := hottest_c(next, air, side)
		if next_hot > limit and is_inf(to_limit):
			to_limit = (float(i) + clampf((limit - hot) / maxf(next_hot - hot, 1e-12), 0.0, 1.0)) * dt
		temp = next
		hot = next_hot
		peak = maxf(peak, hot)
		if model != null and is_inf(floor_s):
			var left := maxf(1.0 - amps * float(i + 1) * dt / charge, 0.0)
			model.used_mah = model.capacity_mah * (1.0 - left)
			var now := model.resting_voltage_v() - slow - amps * r * PackSag.fast_factor(left, temp, chem) - floor_pack
			if now < 0.0:
				floor_s = (float(i) + clampf(over / maxf(over - now, 1e-12), 0.0, 1.0)) * dt
			over = now
	return {"peak": peak, "end": hot, "average": temp, "slow_v": slow, "to_limit_s": to_limit, "floor_s": floor_s}


## The temperature over one flight: the flight profile's legs taken in turn, each cooled by its own airspeed (hover by the
## wind alone). The heat and the charge come from the current that really flows ("flown"). It lasts exactly as long as flight
## time says, in a whole number of rounds of about CYCLE_S. {} when it cannot be worked out.
## {t, average, hottest (PackedFloat64Array), peak, limit, to_limit_s (INF), seconds, air_c}.
static func flight(build: Build) -> Dictionary:
	var held := PackCanHold.fitted(build)
	if not build.absent.is_empty() or not build.can_hover() or not held["ok"]:
		return {}
	var seconds := build.flight_time_min() * 60.0
	if not seconds > 0.0:
		return {}
	var wind := build.field_wind_mps
	return _trace(held["inputs"], FlightLegs.legs(build, Build.AT_NOMINAL, wind), wind, seconds)


## The temperature the flight's motor sums take the pack's resistance at, when the air is under 25 C: the average of the
## pack's own temperature over that flight, never over 25 C. It and the flight depend on each other, so three passes.
static func flight_r_temp(build: Build, wind_mps: float) -> float:
	# Asked outside `at_r_temp`, so the resistance in the key is the design's own.
	var key := FlightLegs.signature(build, float(build.battery["specs"]["nominal_v"]), wind_mps)
	if build.flight_temps.has(key):
		return build.flight_temps[key]
	var out := build.pack_temp_c
	var held := PackCanHold.fitted(build)
	if build.absent.is_empty() and held["ok"]:
		for _i in 3:
			var next := r_temp_pass(build, wind_mps, out)
			if is_nan(next):
				break
			out = next
	build.flight_temps[key] = out
	return out


## One pass of `flight_r_temp`: the average temperature of a flight whose legs take the resistance at `temp_c` (NAN: no
## flight). The legs stay kept on the build, so a screen can work the passes one to a frame before it asks for the answer.
static func r_temp_pass(build: Build, wind_mps: float, temp_c: float) -> float:
	var held := PackCanHold.fitted(build)
	if not build.absent.is_empty() or not held["ok"]:
		return NAN
	var legs: Array = build.at_r_temp(temp_c, func() -> Array:
		return FlightLegs.legs(build, Build.AT_NOMINAL, wind_mps))
	var trace := _trace(held["inputs"], legs, wind_mps, NAN)
	if trace.is_empty():
		return NAN
	var t: PackedFloat64Array = trace["t"]
	var average: PackedFloat64Array = trace["average"]
	var area := 0.0
	for i in range(1, t.size()):
		area += (average[i - 1] + average[i]) * 0.5 * (t[i] - t[i - 1])
	return clampf(area / maxf(float(trace["seconds"]), 1e-9), build.pack_temp_c, PackCold.REFERENCE_C)


## `legs` flown from a full pack for `seconds` (NAN: until the usable charge is counted).
static func _trace(q: Dictionary, legs: Array, wind_mps: float, seconds: float) -> Dictionary:
	var r := float(q["r"])
	var charge := float(q["mah"]) * 3.6
	var usable := charge * Build.USABLE_CAPACITY_FRACTION * float(q.get("cold_share", 1.0))
	var timed := not is_nan(seconds)
	var cycle := seconds / maxf(roundf(seconds / CYCLE_S), 1.0) if timed else CYCLE_S
	var air := float(q["air_c"])
	var side := int(q["side"])
	var chem := String(q.get("chemistry", ""))
	var capacity := float(q["mass_g"]) / 1000.0 * float(q["cp"])
	var t := PackedFloat64Array([0.0])
	var average := PackedFloat64Array([air])
	var hot := PackedFloat64Array([hottest_c(air, air, side)])
	var temp := air
	var used := 0.0
	var counted := 0.0
	var clock := 0.0
	var slow := 0.0
	var to_limit := INF
	var limit := float(q["limit_c"])
	var leg := 0
	var into := 0.0   # seconds into this round
	var upto := float(legs[0]["fraction"]) * cycle
	while (clock < seconds - 1e-6 if timed else counted < usable) and clock < 6.0 * 3600.0:
		while into >= upto - 1e-9:
			leg += 1
			if leg >= legs.size():
				leg = 0
				into = 0.0
				upto = 0.0
			upto += float(legs[leg]["fraction"]) * cycle
		var amps := float(legs[leg]["flown"])
		var needed := float(legs[leg]["amps"])
		var speed := float(Build.FREESTYLE_FLIGHT_PROFILE[leg]["airspeed_mps"]) + wind_mps
		if needed <= 0.0:
			return {}
		var dt := minf(FLIGHT_STEP_S, upto - into)
		dt = minf(dt, seconds - clock if timed else (usable - counted) / needed)
		var soc := maxf(1.0 - (used + amps * dt * 0.5) / charge, 0.0)
		var slow_r := r * PackSag.slow_factor(soc, temp, chem)
		var next_slow := PackSag.step_v(slow, amps, slow_r, dt, float(q["slow_share"]))
		temp = step_c(temp, air, watts(amps, r * PackSag.fast_factor(soc, temp, chem), (slow + next_slow) * 0.5),
			conductance_w_per_k(float(q["area_m2"]), speed), capacity, dt)
		slow = next_slow
		used += amps * dt
		counted += needed * dt
		clock += dt
		into += dt
		var h := hottest_c(temp, air, side)
		if h > limit and is_inf(to_limit):
			to_limit = clock
		t.append(clock)
		average.append(temp)
		hot.append(h)
		if dt <= 1e-9:
			break
	var peak := air
	for v in hot:
		peak = maxf(peak, v)
	return {"t": t, "average": average, "hottest": hot, "peak": peak, "limit": limit, "to_limit_s": to_limit,
		"seconds": clock, "air_c": air, "side": side}
