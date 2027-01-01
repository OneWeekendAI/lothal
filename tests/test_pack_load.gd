class_name TestPackLoad
extends RefCounted
## Sag and recovery, the load cases and the flight legs the pack cannot fly, on every stock drone. The pack is stepped here
## by this file's own loop with typed constants (resting curves, slow term, heat), and the sag current is solved here from
## the motors' current on a pack with no resistance, so none of the app's own sag sums check themselves.

const SHARE := 0.63
const TAU := 31.0
const CURVES := {
	"LiPo": [[0.0, 3.27], [0.05, 3.40], [0.10, 3.50], [0.20, 3.63], [0.30, 3.70], [0.40, 3.75], [0.50, 3.79], [0.60, 3.83],
		[0.70, 3.87], [0.80, 3.97], [0.90, 4.08], [1.00, 4.20]],
	"Li-ion": [[0.0, 2.80], [0.05, 3.05], [0.10, 3.22], [0.20, 3.40], [0.30, 3.50], [0.40, 3.57], [0.50, 3.63], [0.60, 3.70],
		[0.70, 3.78], [0.80, 3.88], [0.90, 4.03], [1.00, 4.20]]}
const NOMINAL := {"LiPo": 3.7, "Li-ion": 3.6}
const FLOOR := {"LiPo": 3.0, "Li-ion": 2.5}
## What fails, per stock drone: {class: {case: [from full, from 20% left]}}. A case not named passes both.
const E := "pack runs empty"
const L := "low voltage"
const H := "heat"
const STOPS := {
	"tiny_whoop": {"climb": [[], [L]]}, "toothpick": {"climb": [[], [E, L]]},
	"sub250_35": {"punch": [[], [L]], "climb": [[H], [E, L]]}, "cinewhoop_3": {"punch": [[], [L]], "climb": [[H], [E, L]]},
	"four_inch": {"climb": [[], [E, L]]}, "five_inch": {"punch": [[], [L]], "climb": [[], [E, L]]},
	"six_inch": {"punch": [[], [L]], "climb": [[H], [E, L]]}, "seven_lr": {"punch": [[], [L]], "climb": [[H], [E, L]]},
	"cinelifter": {"punch": [[], [L]], "climb": [[H], [E, L]]}, "mapper": {"climb": [[], [H]]},
	"x_class": {"climb": [[], [L]]}}
const UNFLOWN := {"tiny_whoop": ["2 g turns", "3 g punches"], "mapper": ["2 g turns", "3 g punches"],
	"x_class": ["3 g punches"]}
## Flight minutes. Three differ from the figures before item 4 (tiny whoop 2.65, mapper 24.50, X-Class 14.28): their legs
## past the pack's rating were flown at the pack's ceiling, and now count at the current the thrust needs.
const MINUTES := {"tiny_whoop": 1.62, "mapper": 18.60, "x_class": 13.74, "toothpick": 3.15, "sub250_35": 6.46,
	"cinewhoop_3": 5.28, "four_inch": 8.44, "five_inch": 9.06, "six_inch": 9.98, "seven_lr": 8.19, "cinelifter": 8.81,
	"heavy_lift_x4": 26.09, "heavy_lift_x8": 17.875}


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack load: " + name, ok, str(detail))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_slow_term())
	var ids: Array = DroneClass.CLASSES.map(func(e: Dictionary) -> String: return e["id"])
	out.append(_t("every stock drone has an expected flight time", ids.size() == MINUTES.size()
		and ids.all(func(i: String) -> bool: return MINUTES.has(i)), ids))
	for id in ids:
		var build: Build = DesignSession.default_for_class(id).build(catalog)
		build.set_meta("class", id)
		var ideal: Build = DesignSession.default_for_class(id).build(catalog)
		ideal.battery = ideal.battery.duplicate(true)
		ideal.battery["specs"]["internal_r_ohm"] = 1.0e-9
		out.append_array(_sag(id, build, ideal))
		out.append_array(_cases(id, build, ideal))
		out.append_array(_flight(id, build))
		out.append_array(_flown(id, build))
	out.append_array(_temperature(catalog))
	out.append_array(_weak_packs(catalog))
	out.append_array(_weaker_never_longer(catalog, ids))
	out.append_array(_payload(catalog))
	out.append_array(_typed(catalog))
	out.append_array(await _screen(tree))
	return out


static func _slow_term() -> Array:
	return [
		_t("10 A through 20 mOhm settles the slow drop at 0.126 V", absf(PackSag.settled_v(10.0, 0.02) - 0.126) < 1e-9),
		_t("after one time constant of 31 s it is 63.2% there", absf(PackSag.step_v(0.0, 10.0, 0.02, 31.0) - 0.126 * 0.632121) < 1e-6),
		_t("62 s after the current stops 13.5% is left", absf(PackSag.step_v(0.126, 0.0, 0.02, 62.0) - 0.126 * 0.135335) < 1e-6)]


static func _rest(chem: String, nominal_v: float, cells: int, soc: float) -> float:
	var curve: Array = CURVES[chem]
	var v: float = curve[-1][1]
	for i in range(1, curve.size()):
		if soc <= curve[i][0]:
			v = curve[i - 1][1] + (curve[i][1] - curve[i - 1][1]) * (soc - curve[i - 1][0]) / (curve[i][0] - curve[i - 1][0])
			break
	return nominal_v + cells * (v - float(NOMINAL[chem]))


## The current with sag: the one for which the motors, fed the sagged volts through no resistance, draw it.
static func _solve(ideal: Build, throttle: float, open_v: float, r: float) -> float:
	var low := 0.0
	var high := open_v / r
	for _i in 45:
		var mid := (low + high) * 0.5
		if ideal.draw_at_a(throttle, open_v - mid * r) > mid:
			low = mid
		else:
			high = mid
	return low


## Resistance against temperature, 1 at 25 °C: the cold law below it, half of it above (0.64 at 60 °C). Typed here.
static func _arr(t: float) -> float:
	var law := exp(3545.0 * (1.0 / (t + 273.15) - 1.0 / 298.15))
	return law if t < 25.0 else 0.5 + 0.5 * law


## Resistance against charge (the source's two curves, 1 at full) and temperature (3545 K Arrhenius), typed here.
static func _fast(soc: float, t: float) -> float:
	return (0.1562 * exp(-24.37 * soc) + 0.07446) / (0.1562 * exp(-24.37) + 0.07446) * _arr(t)


static func _slowf(soc: float, t: float) -> float:
	return (0.3208 * exp(-29.14 * soc) + 0.04669) / (0.3208 * exp(-29.14) + 0.04669) * _arr(t)


## The middle cell's extra, for three or more cells side by side.
static func _middle(s: Dictionary, rise: float) -> float:
	return 0.8 * clampf(rise / 20.0, 0.0, 1.0) if int(s["cells"]) >= 3 else 0.0


## This file's own stepping of the pack. `amps` <= 0 means full throttle at `throttle`.
## The share of the rated charge there is at `temp`: LiPo 85%, Li-ion 95% at 0 °C, a straight line from all of it at 25.
static func _cold(chem: String, temp: float) -> float:
	return clampf(1.0 - (0.15 if chem == "LiPo" else 0.05) * maxf(25.0 - temp, 0.0) / 25.0, 0.2, 1.0)


static func _own(build: Build, ideal: Build, soc: float, seconds: float, throttle: float, amps: float, slow: float,
		dt: float, temp := 25.0, rise := 0.0, speed := 0.0) -> Dictionary:
	var s: Dictionary = build.battery["specs"]
	var r := float(s["internal_r_ohm"])
	var chem := String(s["chemistry"])
	# The stock drones' Li-ion packs are DC readings: 0.35 of the slow drop on top. LiPo charger readings: SHARE.
	var share := 0.35 if chem == "Li-ion" else SHARE
	var cells := int(s["cells"])
	var mah := float(s["mah"])
	var used := 0.0
	var steps := int(round(seconds / dt))
	var fr := r * _fast(soc, temp + rise)
	# At full throttle the motors are held back so the pack never gives more than its printed mAh x C.
	var printed := mah / 1000.0 * float(s["c_rating"])
	var i_a := amps if amps > 0.0 else minf(printed, _solve(ideal, throttle, _rest(chem, s["nominal_v"], cells, soc) - slow, fr))
	var start := _rest(chem, s["nominal_v"], cells, soc) - slow - i_a * fr
	var out := {"start_v": start, "start_a": i_a, "min_v": start, "marks": {}}
	var v := start
	var ha := maxf(10.0 * _area(s), 13.0 * pow(speed, 0.6) * 0.65 * _area(s))
	var cap := float(build.battery["mass_g"]) / 1000.0 * (1050.0 if chem == "LiPo" else 910.0)
	var peak := rise + _middle(s, rise)
	var empty := false
	for k in steps:
		# Heat is current x the whole drop, instant and slow, while there is charge to give.
		if soc - used / mah > 1.0 - _cold(chem, temp):
			var settled := i_a * (slow + i_a * r * _fast(maxf(soc - used / mah, 0.0), temp + rise)) / ha
			rise = settled + (rise - settled) * exp(-dt * ha / cap)
			peak = maxf(peak, rise + _middle(s, rise))
		else:
			empty = true
		used += i_a * dt / 3.6
		var left := maxf(soc - used / mah, 0.0)
		slow += (i_a * r * _slowf(left, temp + rise) * share - slow) * (1.0 - exp(-dt / TAU))
		var rest := _rest(chem, s["nominal_v"], cells, maxf(soc - used / mah, 0.0))
		if amps <= 0.0:
			i_a = minf(printed, _solve(ideal, throttle, rest - slow, r * _fast(left, temp + rise)))
		v = rest - slow - i_a * r * _fast(left, temp + rise)
		out["min_v"] = minf(out["min_v"], v)
		if is_equal_approx((k + 1) * dt, 10.0):
			out["marks"][10] = v
	out.merge({"end_v": v, "end_a": i_a, "soc": maxf(soc - used / mah, 0.0), "slow": slow,
		"rise": rise, "peak": peak, "empty": empty or soc - used / mah <= 1.0 - _cold(chem, temp)})
	return out


static func _sag(id: String, build: Build, ideal: Build) -> Array:
	var out: Array = []
	var s: Dictionary = build.battery["specs"]
	var n := float(s["cells"])
	var chem := String(s["chemistry"])
	var top := build.max_throttle_fraction()
	var rows := PackUnderLoad.sag(build)
	out.append(_t("%s: sag is worked out full, half used and at 20%%" % id,
		rows.map(func(x: Dictionary) -> float: return x["soc"]) == [1.0, 0.5, 0.2]))
	for row in rows:
		var soc: float = row["soc"]
		var own := _own(build, ideal, soc, 30.0, top, 0.0, 0.0, 0.1)
		var rest_after := _rest(chem, s["nominal_v"], int(n), own["soc"])
		var want := {"rest_v": _rest(chem, s["nominal_v"], int(n), soc) / n, "start_v": own["start_v"] / n,
			"v10": own["marks"][10] / n, "v30": own["end_v"] / n, "off0": (rest_after - own["slow"]) / n,
			"off10": (rest_after - own["slow"] * exp(-10.0 / TAU)) / n,
			"off60": (rest_after - own["slow"] * exp(-60.0 / TAU)) / n, "rest_after_v": rest_after / n}
		var bad: Array = []
		for key in want:
			if absf(float(row[key]) - float(want[key])) > 0.006:
				bad.append("%s %.3f want %.3f" % [key, row[key], want[key]])
		if absf(float(row["start_a"]) - own["start_a"]) > 0.01 * own["start_a"] \
				or absf(float(row["end_a"]) - own["end_a"]) > 0.01 * own["end_a"]:
			bad.append("amps %s %s want %s %s" % [row["start_a"], row["end_a"], own["start_a"], own["end_a"]])
		out.append(_t("%s at %.0f%%: volts and current through 30 s and after" % [id, soc * 100.0], bad.is_empty(), bad))
		var ok_t: float = row["throttle_ok"]
		var under: float = _own(build, ideal, soc, 10.0, ok_t, 0.0, 0.0, 0.1)["min_v"] / n
		var past: bool = ok_t >= top - 1e-9 or _own(build, ideal, soc, 10.0, ok_t + 0.01, 0.0, 0.0, 0.1)["min_v"] / n < FLOOR[chem]
		out.append(_t("%s at %.0f%%: the most throttle over the low limit is that" % [id, soc * 100.0],
			under >= FLOOR[chem] - 0.003 and past and ok_t <= top + 1e-9, "%.3f gives %.3f V" % [ok_t, under]))
	return out


## The 5 inch cold, warm and nearly flat, and the chart's punch, against the same own stepping.
static func _temperature(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build: Build = DesignSession.default_for_class("five_inch").build(catalog)
	var ideal := _with_r(catalog, "five_inch", 1.0e-9)
	var n := 4.0
	for temp in [-10.0, 0.0, 40.0]:
		var rows := PackUnderLoad.sag(build, temp)
		for row in rows:
			# "20% left" is a share of the charge there is at this temperature.
			var there := _cold("LiPo", temp)
			var mine := _own(build, ideal, 1.0 - there + float(row["soc"]) * there, 30.0, build.max_throttle_fraction(), 0.0, 0.0, 0.1, temp)
			out.append(_t("5 inch at %.0f °C and %.0f%%: start and 30 s volts" % [temp, row["soc"] * 100.0],
				absf(row["start_v"] - mine["start_v"] / n) < 0.006 and absf(row["v30"] - mine["end_v"] / n) < 0.006,
				"%.3f %.3f want %.3f %.3f" % [row["start_v"], row["v30"], mine["start_v"] / n, mine["end_v"] / n]))
	out.append(_t("resistance is 1.6% up at 20%, 18% and 37% up at 10%, and about 3 times at 0 °C",
		absf(PackSag.fast_factor(0.2) - 1.0158) < 0.001 and absf(PackSag.fast_factor(0.1) - 1.183) < 0.002
		and absf(PackSag.slow_factor(0.1) - 1.374) < 0.002
		and absf(PackSag.temp_factor(0.0) - exp(3545.0 * (1.0 / 273.15 - 1.0 / 298.15))) < 1e-9,
		[PackSag.fast_factor(0.1), PackSag.slow_factor(0.1), PackSag.temp_factor(0.0)]))
	# The load cases at 0 °C and 40 °C: volts, and heat counted from that temperature.
	for temp in [0.0, 40.0]:
		var rows := PackLoadCases.rows(build, temp)
		var from := _starts(build, ideal, temp)
		for row in rows.slice(0, 4):
			for i in 2:
				var bad := _against(build, ideal, row, i, from[i], temp)
				out.append(_t("5 inch %s %s at %.0f °C" % [row["id"], ["full", "low"][i], temp], bad.is_empty(), bad))
	return out


static func _area(s: Dictionary) -> float:
	var l := float(s["length_mm"]) / 1000.0
	var w := float(s["width_mm"]) / 1000.0
	var h := float(s.get("height_mm", s.get("thickness_mm", 0.0))) / 1000.0
	return 2.0 * (l * w + l * h + w * h)


## The two starting states, stepped here: rested and full, and the reserve a hover from full leaves.
static func _starts(build: Build, ideal: Build, temp: float) -> Array:
	var s: Dictionary = build.battery["specs"]
	var amps := PowerFigures.hover_draw_a(build)
	var use := 0.8 * _cold(String(s["chemistry"]), temp)
	var seconds := use * float(s["mah"]) * 3.6 / amps
	var hover := _own(build, ideal, 1.0, seconds, 0.0, amps, 0.0, seconds / 4000.0, temp, 0.0, build.field_wind_mps)
	return [{"soc": 1.0, "slow": 0.0, "rise": 0.0}, {"soc": 1.0 - use, "slow": hover["slow"], "rise": hover["rise"]}]


## One answer of a row against this file's own stepping: current, volts, power and what stops it. [] when they agree.
static func _against(build: Build, ideal: Build, row: Dictionary, i: int, from: Dictionary, temp: float) -> Array:
	var s: Dictionary = build.battery["specs"]
	var n := float(s["cells"])
	var chem := String(s["chemistry"])
	var case := String(row["id"])
	var full := case in ["punch", "climb"]
	var amps: float = {"hover": PowerFigures.hover_draw_a(build), "cruise": PackCanHold.cruise_a(build)}.get(case, 0.0)
	var seconds: float = {"punch": 10.0, "climb": 30.0}.get(case, 30.0)
	if not full and i == 0:
		seconds = 0.8 * _cold(chem, temp) * float(s["mah"]) * 3.6 / amps
	var own := _own(build, ideal, from["soc"], seconds, build.max_throttle_fraction(), amps, from["slow"],
		0.1 if seconds <= 60.0 else seconds / 4000.0, temp, from["rise"],
		(12.0 if case == "cruise" else 0.0) + build.field_wind_mps)
	var got: Dictionary = row[["full", "low"][i]]
	var i_a: float = own["start_a"]
	var bad: Array = []
	# The hottest cell's rise, the middle one's extra in it.
	if not own["empty"] and absf(float(got["run"]["peak_rise"]) - float(own["peak"])) > 0.3:
		bad.append("hottest rise %.2f want %.2f" % [got["run"]["peak_rise"], own["peak"]])
	if absf(float(got["amps"]) - i_a) > 0.01 * i_a:
		bad.append("amps %s want %s" % [got["amps"], i_a])
	for key in ["start_v", "end_v"]:
		if not own["empty"] or key == "start_v":
			if absf(float(got[key]) - float(own[key]) / n) > 0.006:
				bad.append("%s %.3f want %.3f" % [key, got[key], float(own[key]) / n])
	if absf(float(got["power_w"]) - own["start_v"] * i_a) > 0.01 * own["start_v"] * i_a:
		bad.append("power %s" % got["power_w"])
	var want: Array = []
	if own["empty"] and float(got["empty_s"]) < seconds - 1e-6:
		want.append("pack runs empty")
	if own["min_v"] / n < FLOOR[chem]:
		want.append("low voltage")
	if temp + float(own["peak"]) > 60.0:
		want.append("heat")
	if i_a > float(s["mah"]) / 1000.0 * float(s["c_rating"]) * 1.005:
		want.append("printed rating")
	if got["stops"] != want:
		bad.append("stops %s want %s" % [got["stops"], want])
	return bad


static func _cases(id: String, build: Build, ideal: Build) -> Array:
	var out: Array = []
	var rows := PackLoadCases.rows(build)
	out.append(_t("%s: five load cases" % id, rows.map(func(x: Dictionary) -> String: return x["id"])
		== ["hover", "cruise", "punch", "climb", "payload"]))
	var from := _starts(build, ideal, 25.0)
	for row in rows.slice(0, 4):
		var case := String(row["id"])
		for i in 2:
			var bad := _against(build, ideal, row, i, from[i], 25.0)
			var pinned: Array = STOPS.get(id, {}).get(case, [[], []])[i]
			if row[["full", "low"][i]]["stops"] != pinned:
				bad.append("stops %s pinned %s" % [row[["full", "low"][i]]["stops"], pinned])
			out.append(_t("%s %s from %s: current, volts, power and what stops it (%s)" % [id, case, ["full", "20%"][i],
				pinned if not pinned.is_empty() else ["nothing"]], bad.is_empty(), bad))
	return out


static func _flight(id: String, build: Build) -> Array:
	var out: Array = []
	var s: Dictionary = build.battery["specs"]
	var named: Array = Array(FlightLegs.unflown(build))
	out.append(_t("%s: legs the pack cannot fly are %s" % [id, UNFLOWN.get(id, [])], named == UNFLOWN.get(id, []), named))
	var minutes := 0.8 * float(s["mah"]) / 1000.0 / _needed_average_a(build, Build.AT_NOMINAL) * 60.0
	out.append(_t("%s: flight time %.2f min counts every leg at what its thrust needs" % [id, MINUTES[id]],
		absf(build.flight_time_min() - minutes) < 1e-3 and absf(minutes - float(MINUTES[id])) < 0.006,
		"%.3f, here %.3f" % [build.flight_time_min(), minutes]))
	var model := build.battery_model()
	model.used_mah = 0.0
	var rest := model.resting_voltage_v()
	out.append(_t("%s: the countdown on a full pack counts them the same way" % id,
		absf(build.remaining_flight_time_min(model) - 0.8 * float(s["mah"]) / 1000.0 / _needed_average_a(build, rest) * 60.0) < 1e-6))
	out.append(_t("%s: no warning about running low before landing" % id,
		PackUnderLoad.reserve_problems(build).is_empty() and build._pack_low_at_reserve().is_empty()))
	return out


## What the drone really draws: never more than what its legs need, never more than flat out, and the wire check reads
## that. The stock tiny whoop draws 5.44 A over legs that need 8.89, so neither of its leads is over its rating.
static func _flown(id: String, build: Build) -> Array:
	var flown := build.flown_flight_current_a()
	var needed := build.average_flight_current_a()
	var total := 0.0
	for seg in Build.FREESTYLE_FLIGHT_PROFILE:
		total += float(seg["fraction"]) * build.flight_current_at_a(seg["airspeed_mps"], seg["load_factor"],
			build.peak_thrust()["throttle"])
	var ok := absf(flown - total) < 1e-6 and flown <= needed * 1.001 and flown <= build.fresh_draw_at_a(1.0) + 1e-6
	var out: Array = [_t("%s: the current it really draws is its legs' as flown" % id, ok, [flown, total, needed])]
	if id == "tiny_whoop":
		var over: Array = build.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"harness_ampacity")
		out.append(_t("tiny whoop: 5.44 A flown against 8.89 needed, and no false wire warning",
			absf(flown - 5.44) < 0.05 and absf(needed - 8.89) < 0.05 and over.is_empty(),
			[flown, needed, over.map(func(w: BuildWarning) -> String: return w.message)]))
	return out


## The profile's average, worked on copies of the build. A leg this pack reaches counts at its current. One it cannot reach
## counts at its current with no rating; if sag alone still stops it, at the most resistance that does reach it; and where
## the motors or ESC cannot give it on any pack, at a perfect pack's flat out.
static func _needed_average_a(build: Build, volts: float) -> float:
	var copy: Build = DesignSession.default_for_class(String(build.get_meta("class"))).build(PartsCatalog.load_default())
	copy.battery = copy.battery.duplicate(true)
	copy.battery["specs"]["c_rating"] = 0.0
	var own_r := float(build.battery["specs"]["internal_r_ohm"])
	var total := 0.0
	for seg in Build.FREESTYLE_FLIGHT_PROFILE:
		var at := func(b: Build, r: float) -> Array:
			b.battery["specs"]["internal_r_ohm"] = r
			b._recompute()
			var reach := {}
			var a := b.flight_current_at_a(seg["airspeed_mps"], seg["load_factor"], b.peak_thrust(volts)["throttle"], volts,
				false, reach)
			return [a, reach["reached"]]
		var reach_rated := {}
		var amps := build.flight_current_at_a(seg["airspeed_mps"], seg["load_factor"], build.peak_thrust(volts)["throttle"],
			volts, false, reach_rated)
		if not reach_rated["reached"]:
			var got: Array = at.call(copy, own_r)
			if not got[1]:
				got = at.call(copy, 1.0e-9)
				if got[1]:
					var low := 0.0
					var high := own_r
					for _i in 20:
						var mid := (low + high) * 0.5
						var trial: Array = at.call(copy, mid)
						if trial[1]:
							low = mid
							got = trial
						else:
							high = mid
			amps = got[0]
		total += float(seg["fraction"]) * amps
	return total


static func _weaker_never_longer(catalog: PartsCatalog, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		for spec in [["internal_r_ohm", [0.5, 1.0, 1.3, 1.8, 2.5, 4.0, 7.0, 12.0]], ["c_rating", [2.0, 1.0, 0.7, 0.5, 0.35, 0.2]]]:
			var last := INF
			var seen: Array = []
			var ok := true
			for factor in spec[1]:
				var b: Build = DesignSession.default_for_class(id).build(catalog)
				b.battery = b.battery.duplicate(true)
				b.battery["specs"][spec[0]] = float(b.battery["specs"][spec[0]]) * float(factor)
				b._recompute()
				var minutes := b.flight_time_min()
				seen.append(snappedf(minutes, 0.001))
				ok = ok and minutes <= last + 1e-6
				last = minutes
			out.append(_t("%s: a %s never gives more minutes" % [id,
				"higher resistance" if spec[0] == "internal_r_ohm" else "lower rating"], ok and seen[0] > 0.0, seen))
	return out


static func _payload(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var five: Build = DesignSession.default_for_class("five_inch").build(catalog)
	var bare: Dictionary = PackLoadCases.rows(five, 25.0, DroneClass.payload_for("five_inch"))[4]
	out.append(_t("with no payload the row says so and has no figures", bare["none"] == "No payload fitted."
		and not bare.has("full"), bare))
	var x8: Build = DesignSession.default_for_class("heavy_lift_x8").build(catalog)
	var weight := x8.weight_n()
	var row: Dictionary = PackLoadCases.rows(x8, 25.0, DroneClass.payload_for("heavy_lift_x8"))[4]
	out.append(_t("the X8's climb carries its class's 10 kg and names it", row["name"] == "30 s climb, 10.0 kg class payload",
		row["name"]))
	# Volts and current stepped here; the weight is the bare drone's plus 10 kg.
	var ideal := _with_r(catalog, "heavy_lift_x8", 1.0e-9)
	var from := _starts(x8, ideal, 25.0)
	var r := float(x8.battery["specs"]["internal_r_ohm"])
	for i in 2:
		var own := _own(x8, ideal, from[i]["soc"], 30.0, x8.max_throttle_fraction(), 0.0, from[i]["slow"], 0.1, 25.0, from[i]["rise"])
		var lift: float = x8.thrust_at_throttle_n(x8.max_throttle_fraction(), own["end_v"] + own["end_a"] * r) \
			/ (weight + 10.0 * 9.80665)
		var got := float(row[["full", "low"][i]]["lift"])
		out.append(_t("X8 payload climb %d: thrust over weight" % i, absf(got - lift) < 0.02, [got, lift]))
	out.append(_t("and the drone is left as it was", is_equal_approx(x8.weight_n(), weight) and x8.payload_mass_g == 0.0))
	var heavy: Dictionary = PackLoadCases.rows(five, 25.0, {"mass_g": 20000.0})[4]
	out.append(_t("20 kg on a 5 inch cannot be lifted", "cannot lift it" in heavy["full"]["stops"]
		and float(heavy["full"]["lift"]) < 1.0, heavy["full"]["stops"]))
	five.set_payload_part({"kind": "hook", "mass_g": 200.0})
	var fitted: Dictionary = PackLoadCases.rows(five, 25.0, {"mass_g": 20000.0})[4]
	out.append(_t("a fitted payload part is used, not the class's", fitted["name"] == "30 s climb, 200 g payload"
		and not "cannot lift it" in fitted["full"]["stops"], fitted["name"]))
	return out


static func _typed(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for pair in [["abc", "5", "Current is not a number."], ["5", "", "Time is not a number."],
			["1e999", "5", "Current is not a number."], ["-1", "5", "Current cannot be below zero."],
			["5", "-0.5", "Time cannot be below zero."]]:
		var got := PackCaseBlock.typed(pair[0], pair[1])
		out.append(_t("typed '%s' A, '%s' s is refused: %s" % pair, got.get("error", "") == pair[2], got))
	out.append(_t("zero and far too much are taken as typed", PackCaseBlock.typed("0", "0") == {"amps": 0.0, "seconds": 0.0}
		and PackCaseBlock.typed("5000", "100000") == {"amps": 5000.0, "seconds": 100000.0}))
	var build: Build = DesignSession.default_for_class("five_inch").build(catalog)
	var ideal := _with_r(catalog, "five_inch", 1.0e-9)
	var one := PackLoadCases.answer(build, 60.0, 45.0, PackLoadCases.starts(build)[0])
	var own := _own(build, ideal, 1.0, 45.0, 0.0, 60.0, 0.0, 0.1)
	out.append(_t("60 A for 45 s from full: volts", absf(float(one["start_v"]) - own["start_v"] / 4.0) < 0.006
		and absf(float(one["end_v"]) - own["end_v"] / 4.0) < 0.006 and float(one["amps"]) == 60.0,
		[one["start_v"], one["end_v"], own["end_v"] / 4.0]))
	var huge := PackLoadCases.answer(build, 5000.0, 10.0, PackLoadCases.starts(build)[0])
	out.append(_t("5000 A says the pack cannot give it, with no volts or watts",
		PackLoadView.answer_text(huge, true) == "No: this pack cannot give that current", PackLoadView.answer_text(huge, true)))
	var shown := PackCaseBlock.new(build, 25.0, PackLoadCases.rows(build), {}, {"id": "own", "amps": "1000000", "seconds": "10"})
	var words := _labels(shown, [])
	out.append(_t("on screen 1000000 A is that sentence twice and no chart",
		words.count("No: this pack cannot give that current") == 2 and shown.find_child("CaseChart", true, false) == null, words))
	shown.free()
	# One case, both columns: each is its own starting state, stepped here.
	var two := PackCaseBlock.new(build, 25.0, PackLoadCases.rows(build), {}, {"id": "own", "amps": "60", "seconds": "10"})
	var figures := two.find_child("CaseFigures", true, false)
	var two_from := _starts(build, ideal, 25.0)
	var columns: Array = []
	var both := true
	for i in 2:
		var mine := _own(build, ideal, two_from[i]["soc"], 10.0, 0.0, 60.0, two_from[i]["slow"], 0.1, 25.0, two_from[i]["rise"])
		var text: String = (figures.get_child(2 + i) as Label).text
		columns.append(text)
		both = both and text.contains("%.2f to %.2f V" % [mine["start_v"] / 4.0, mine["end_v"] / 4.0])
	out.append(_t("One case: the two columns are full and 20% left, not one answer twice", both and columns[0] != columns[1], columns))
	two.free()
	out.append(_t("5000 A is worked out, not clamped", float(huge["amps"]) == 5000.0 and "printed rating" in huge["stops"]
		and "low voltage" in huge["stops"], huge["stops"]))
	# The Power tab, the load cases and the warnings give one verdict on heat, on every stock drone.
	var split: Array = []
	for id in DroneClass.CLASSES.map(func(e: Dictionary) -> String: return e["id"]):
		var b: Build = DesignSession.default_for_class(id).build(catalog)
		var states: Dictionary = PackCanHold.drone(b)["states"]
		var rows := PackLoadCases.rows(b)
		var said := " ".join(b._pack_cant_hold().map(func(w: BuildWarning) -> String: return String(w.message)))
		for i in 2:
			var tab: Dictionary = states[["hover", "cruise"][i]]["hold"]
			var tab_hot: bool = not tab["within"] and tab["by"] == "heat" and float(tab["seconds"]) < 0.8 \
				* float(b.battery["specs"]["mah"]) * 3.6 / float(states[["hover", "cruise"][i]]["amps"])
			var case_hot: bool = "heat" in rows[i]["full"]["stops"]
			var warned: bool = said.contains(["Hover draws", "Cruise draws"][i]) and said.contains("to %.0f °C" % PackHeat.limit_c({}))
			if tab_hot != case_hot or (warned and not case_hot):
				split.append([id, ["hover", "cruise"][i], tab_hot, case_hot, warned])
	out.append(_t("every stock drone: the Power tab, the load cases and the warnings agree on heat", split.is_empty(), split))
	return out


static func _with_r(catalog: PartsCatalog, class_id: String, r: float) -> Build:
	var b: Build = DesignSession.default_for_class(class_id).build(catalog)
	b.battery = b.battery.duplicate(true)
	b.battery["specs"]["internal_r_ohm"] = r
	b._recompute()
	return b


static func _weak_packs(catalog: PartsCatalog) -> Array:
	var out: Array = []
	# 4.7 A through 0.34 ohm: 3.63 - 4.7 x 0.34 x 1.65 / 4 = 2.97 V at 20%, under 3.0; at the nominal datum it flies.
	# The pack sits 0.35 V a cell low as well, since a resistance alone warms the pack until it no longer dips.
	var weak := _with_r(catalog, "five_inch", 0.5)
	weak.battery["specs"]["nominal_v"] = 13.4
	weak._recompute()
	var problems := PackUnderLoad.reserve_problems(weak)
	var amps := PowerFigures.hover_draw_a(weak)
	# The pack is as warm there as the hover from full left it, and its resistance that much lower.
	var none := _with_r(catalog, "five_inch", 1.0e-9)
	var hovered: Dictionary = _starts(weak, none, 25.0)[1]
	var volts: float = _own(weak, none, 0.2, 30.0, 0.0, amps, hovered["slow"], 0.1, 25.0, hovered["rise"])["min_v"] / 4.0
	out.append(_t("a weak pack on the 5 inch: hover at 20%% left is %.2f V, under 3.0" % volts,
		not problems.is_empty() and problems[0]["name"] == "Hover" and absf(problems[0]["volts"] - volts) < 0.006, problems))
	var words: Array = weak._pack_cant_hold().map(func(w: BuildWarning) -> String: return String(w.message))
	out.append(_t("and the drone says one thing about the hover, not two",
		words.size() == 1 and words[0].begins_with("Hover draws"), words))
	out.append(_t("and its 3 g punches and 2 g turns are named",
		"3 g punches" in Array(FlightLegs.unflown(weak)) and "2 g turns" in Array(FlightLegs.unflown(weak)),
		FlightLegs.unflown(weak)))
	# In 15 m/s of wind the cruise is what dips: the warning must look at it, not at the hover alone.
	weak.field_wind_mps = 15.0
	var named: Array = PackUnderLoad.reserve_problems(weak).filter(func(x: Dictionary) -> bool: return x["name"] == "Cruise")
	var cruise := PackCanHold.cruise_a(weak)
	var from: Dictionary = _starts(weak, _with_r(catalog, "five_inch", 1.0e-9), 25.0)[1]
	var dip: float = _own(weak, _with_r(catalog, "five_inch", 1.0e-9), 0.2, 30.0, 0.0, cruise, from["slow"], 0.1, 25.0,
		from["rise"], 27.0)["min_v"] / 4.0
	out.append(_t("a weak pack in wind: cruise at 20%% left is %.2f V, and is named" % dip,
		dip < 3.0 and named.size() == 1 and absf(named[0]["volts"] - dip) < 0.006, [named, cruise]))
	weak.field_wind_mps = 0.0
	weak.flight_time_min()
	out.append(_t("asking about a perfect pack puts the real one back",
		is_equal_approx(float(weak.battery["specs"]["internal_r_ohm"]), 0.5)
		and float(weak.battery["specs"]["c_rating"]) == 75.0))
	return out


static func _labels(node: Node, into: Array) -> Array:
	if node is Label:
		into.append((node as Label).text)
	for c in node.get_children():
		if not c.is_queued_for_deletion():
			_labels(c, into)
	return into


## Every word the tab can show: labels, buttons, fields, list items and tooltips, hidden ones too.
static func _every_word(node: Node, into: Array) -> Array:
	for key in ["text", "tooltip_text", "placeholder_text"]:
		if key in node and String(node.get(key)) != "":
			into.append(String(node.get(key)))
	if node is OptionButton:
		for i in (node as OptionButton).item_count:
			into.append((node as OptionButton).get_item_text(i))
	if node is PackCharts:
		for c in (node as PackCharts).charts:
			into.append(String(c["title"]))
	for c in node.get_children():
		if not c.is_queued_for_deletion():
			_every_word(c, into)
	return into


static func _has(said: Array, words: String) -> bool:
	return said.any(func(w: String) -> bool: return w.contains(words))


static func _screen(tree: SceneTree) -> Array:
	var out: Array = []
	var shell := DesignApp.new()
	tree.root.add_child(shell)
	for i in 4:
		await tree.process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	for i in 20:
		await tree.process_frame
	var ds: DesignSpace = shell.design_space
	ds.open_part_sheet("battery", "load")
	for i in 4:
		await tree.process_frame
	var said := _labels(ds.part_sheet.tab("load"), [])
	for words in ["At rest", "Full throttle starts", "After 10 s", "After 30 s", "Fully recovered", "4.20 V", "3.61 V", "3.29 V",
			"3.16 V", "3.45 V", "10 s punch", "30 s full climb", "From full", "From 20% left", "4.17 to 3.59 V",
			"3.16 to flat", "No payload fitted.", "estimate"]:
		out.append(_t("the Under load tab says '%s'" % words, _has(said, words), said))
	out.append(_t("and links the source", said.has(PackSag.SOURCE_URL)))
	out.append(_t("30 s from 20% empties the 5 inch's pack and says flat, not a voltage", "flat" in said and "79 A to flat" in said, said))
	var tab := ds.part_sheet.tab("load")
	var every := _every_word(tab, [])
	out.append(_t("no text on the tab holds a %. code, hidden text included", not every.any(func(w: String) -> bool:
		return w.contains("%.") or w.contains("%s") or w.contains("%d"))
		and _has(every, "of 0.63 × the resistance builds and clears in about 31 s"), every))
	var basis := tab.find_child("Basis", true, false) as DocSection
	out.append(_t("the long part of the estimates paragraph waits behind Show all", not basis.prose_open()))
	var chart := tab.find_child("CaseChart", true, false) as PackCharts
	var build: Build = ds.session.build(ds._catalog)
	var ideal := _with_r(ds._catalog, "five_inch", 1.0e-9)
	var punch := _own(build, ideal, 1.0, 10.0, build.max_throttle_fraction(), 0.0, 0.0, 0.1)
	var x: PackedFloat64Array = chart.charts[0]["x"]
	var y: PackedFloat64Array = chart.charts[0]["y"]
	var after: float = (_rest("LiPo", 14.8, 4, punch["soc"]) - punch["slow"] * exp(-60.0 / TAU)) / 4.0
	out.append(_t("the chart opens on the 10 s punch: rest, the punch, then 1 min", absf(y[0] - 4.2) < 0.001
		and absf(y[1] - punch["start_v"] / 4.0) < 0.006 and is_equal_approx(x[x.size() - 1], 70.0)
		and absf(y[y.size() - 1] - after) < 0.006, [y[0], y[1], x[x.size() - 1], y[y.size() - 1]]))
	var cases := tab.find_child("CasePick", true, false) as OptionButton
	cases.select(3)
	cases.item_selected.emit(3)
	for i in 2:
		await tree.process_frame
	chart = tab.find_child("CaseChart", true, false) as PackCharts
	out.append(_t("picking the climb fills its current and time and charts it",
		(tab.find_child("Amps", true, false) as LineEdit).text == "101" and (tab.find_child("Seconds", true, false) as LineEdit).text == "30"
		and String(chart.charts[0]["title"]).begins_with("30 s full climb")
		and is_equal_approx((chart.charts[0]["x"] as PackedFloat64Array)[-1], 90.0), chart.charts[0]["title"]))
	(tab.find_child("Amps", true, false) as LineEdit).text = "60"
	(tab.find_child("Seconds", true, false) as LineEdit).text = "45"
	(tab.find_child("WorkOut", true, false) as Button).pressed.emit()
	for i in 2:
		await tree.process_frame
	said = _labels(tab.find_child("CaseResult", true, false), [])
	chart = tab.find_child("CaseChart", true, false) as PackCharts
	out.append(_t("a typed 60 A for 45 s is shown and charted", _has(said, "60 A, ") and cases.selected == cases.item_count - 1
		and is_equal_approx((chart.charts[0]["x"] as PackedFloat64Array)[-1], 105.0), said))
	(tab.find_child("Amps", true, false) as LineEdit).text = "-3"
	(tab.find_child("Amps", true, false) as LineEdit).text_submitted.emit("-3")
	for i in 2:
		await tree.process_frame
	said = _labels(tab.find_child("CaseResult", true, false), [])
	out.append(_t("a current below zero is refused in words", said == ["Current cannot be below zero."], said))
	var five: Build = ds.session.build(ds._catalog)
	var perfect := _with_r(PartsCatalog.load_default(), "five_inch", 1.0e-9)
	var cold_start: float = _own(five, perfect, 1.0, 1.0, five.max_throttle_fraction(), 0.0, 0.0, 0.1, 0.0)["start_v"] / 4.0
	var pick := ds.part_sheet.tab("load").find_child("Temperature", true, false) as OptionButton
	pick.select(3)
	pick.item_selected.emit(3)
	for i in 4:
		await tree.process_frame
	said = _labels(ds.part_sheet.tab("load"), [])
	out.append(_t("picking 0 °C lowers the volts under load", "%.2f V" % cold_start in said and "4.20 V" in said, [cold_start, said]))
	out.append(_t("and the load cases follow it", not _has(said, "4.17 to 3.58 V") and _has(said, "101 A") == false
		and _has(said, "No: "), said))
	ds.session.swap(ds._catalog, "battery", "battery_4s_650")
	for i in 6:
		await tree.process_frame
	said = _labels(ds.part_sheet.tab("load"), [])
	out.append(_t("a swapped pack redraws the open tab, and a failing case says why",
		_has(said, "No: ") and _has(said, "printed 62 A"), said))
	var mapper: Build = DesignSession.default_for_class("mapper").build(PartsCatalog.load_default())
	var line := PackLoadView.flight_time_line(mapper)
	out.append(_t("the mapper's flight time names what it leaves out",
		line == "Flight time 18.6 min (estimate). This pack cannot fly 2 g turns and 3 g punches; they are still counted, at the current the thrust needs.",
		line))
	shell.queue_free()
	await tree.process_frame
	return out
