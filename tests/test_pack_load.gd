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
## What fails, per stock drone: {class: {case: [stops]}}. A class not named passes all five.
const STOPS := {
	"sub250_35": {"climb": ["low voltage", "heat"]}, "cinewhoop_3": {"climb": ["heat"]},
	"six_inch": {"climb": ["low voltage", "heat"]}, "seven_lr": {"climb": ["low voltage", "heat"]},
	"cinelifter": {"climb": ["low voltage", "heat"]}}
const UNFLOWN := {"tiny_whoop": ["2 g turns", "3 g punches"], "mapper": ["2 g turns", "3 g punches"],
	"x_class": ["3 g punches"]}
## Flight minutes that moved when the unflyable legs left the average: [before, after]. Every other drone is unchanged.
const MOVED := {"tiny_whoop": [2.65, 3.00], "mapper": [24.50, 30.11], "x_class": [14.28, 15.52]}
const SAME := {"toothpick": 3.15, "sub250_35": 6.46, "cinewhoop_3": 5.28, "four_inch": 8.44, "five_inch": 9.06,
	"six_inch": 9.98, "seven_lr": 8.19, "cinelifter": 8.81, "heavy_lift_x4": 26.09, "heavy_lift_x8": 17.87}


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack load: " + name, ok, str(detail))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_slow_term())
	var ids: Array = DroneClass.CLASSES.map(func(e: Dictionary) -> String: return e["id"])
	out.append(_t("every stock drone has an expected flight time", ids.size() == MOVED.size() + SAME.size()
		and ids.all(func(i: String) -> bool: return MOVED.has(i) or SAME.has(i)), ids))
	for id in ids:
		var build: Build = DesignSession.default_for_class(id).build(catalog)
		var ideal: Build = DesignSession.default_for_class(id).build(catalog)
		ideal.battery = ideal.battery.duplicate(true)
		ideal.battery["specs"]["internal_r_ohm"] = 1.0e-9
		out.append_array(_sag(id, build, ideal))
		out.append_array(_cases(id, build, ideal))
		out.append_array(_flight(id, build))
	out.append_array(_temperature(catalog))
	out.append_array(_weak_packs(catalog))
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


## Resistance against charge (the source's two curves, 1 at full) and temperature (3545 K Arrhenius), typed here.
static func _fast(soc: float, t: float) -> float:
	return (0.1562 * exp(-24.37 * soc) + 0.07446) / (0.1562 * exp(-24.37) + 0.07446) * exp(3545.0 * (1.0 / (t + 273.15) - 1.0 / 298.15))


static func _slowf(soc: float, t: float) -> float:
	return (0.3208 * exp(-29.14 * soc) + 0.04669) / (0.3208 * exp(-29.14) + 0.04669) * exp(3545.0 * (1.0 / (t + 273.15) - 1.0 / 298.15))


## This file's own stepping of the pack. `amps` <= 0 means full throttle at `throttle`.
static func _own(build: Build, ideal: Build, soc: float, seconds: float, throttle: float, amps: float, slow: float,
		dt: float, temp := 25.0) -> Dictionary:
	var s: Dictionary = build.battery["specs"]
	var r := float(s["internal_r_ohm"])
	var chem := String(s["chemistry"])
	var cells := int(s["cells"])
	var mah := float(s["mah"])
	var used := 0.0
	var steps := int(round(seconds / dt))
	var fr := r * _fast(soc, temp)
	var i_a := amps if amps > 0.0 else _solve(ideal, throttle, _rest(chem, s["nominal_v"], cells, soc) - slow, fr)
	var start := _rest(chem, s["nominal_v"], cells, soc) - slow - i_a * fr
	var out := {"start_v": start, "start_a": i_a, "min_v": start, "marks": {}}
	var v := start
	for k in steps:
		used += i_a * dt / 3.6
		var left := maxf(soc - used / mah, 0.0)
		slow += (i_a * r * _slowf(left, temp) * SHARE - slow) * (1.0 - exp(-dt / TAU))
		var rest := _rest(chem, s["nominal_v"], cells, maxf(soc - used / mah, 0.0))
		if amps <= 0.0:
			i_a = _solve(ideal, throttle, rest - slow, r * _fast(left, temp))
		v = rest - slow - i_a * r * _fast(left, temp)
		out["min_v"] = minf(out["min_v"], v)
		if is_equal_approx((k + 1) * dt, 10.0):
			out["marks"][10] = v
	out.merge({"end_v": v, "end_a": i_a, "soc": maxf(soc - used / mah, 0.0), "slow": slow,
		"mean_a": used * 3.6 / seconds})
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
			var mine := _own(build, ideal, row["soc"], 30.0, build.max_throttle_fraction(), 0.0, 0.0, 0.1, temp)
			out.append(_t("5 inch at %.0f °C and %.0f%%: start and 30 s volts" % [temp, row["soc"] * 100.0],
				absf(row["start_v"] - mine["start_v"] / n) < 0.006 and absf(row["v30"] - mine["end_v"] / n) < 0.006,
				"%.3f %.3f want %.3f %.3f" % [row["start_v"], row["v30"], mine["start_v"] / n, mine["end_v"] / n]))
	out.append(_t("resistance is 1.6% up at 20%, 18% and 37% up at 10%, and about 3 times at 0 °C",
		absf(PackSag.fast_factor(0.2) - 1.0158) < 0.001 and absf(PackSag.fast_factor(0.1) - 1.183) < 0.002
		and absf(PackSag.slow_factor(0.1) - 1.374) < 0.002
		and absf(PackSag.temp_factor(0.0) - exp(3545.0 * (1.0 / 273.15 - 1.0 / 298.15))) < 1e-9,
		[PackSag.fast_factor(0.1), PackSag.slow_factor(0.1), PackSag.temp_factor(0.0)]))
	var trace := PackUnderLoad.punch_trace(build, 1.0)
	var own := _own(build, ideal, 1.0, 10.0, build.max_throttle_fraction(), 0.0, 0.0, 0.1)
	var at_10 := 0.0
	for point in trace:
		if is_equal_approx(point.x, 10.0):
			at_10 = point.y
			break
	var after: float = (_rest("LiPo", 14.8, 4, own["soc"]) - own["slow"] * exp(-60.0 / TAU)) / n
	out.append(_t("the chart: rest, the punch to 10 s, then 1 min of recovery",
		absf(trace[0].y - 4.2) < 0.001 and absf(trace[1].y - own["start_v"] / n) < 0.006 and absf(at_10 - own["end_v"] / n) < 0.006
		and is_equal_approx(trace[trace.size() - 1].x, 70.0) and absf(trace[trace.size() - 1].y - after) < 0.006,
		[trace[0].y, at_10, trace[trace.size() - 1]]))
	return out


static func _area(s: Dictionary) -> float:
	var l := float(s["length_mm"]) / 1000.0
	var w := float(s["width_mm"]) / 1000.0
	var h := float(s.get("height_mm", s.get("thickness_mm", 0.0))) / 1000.0
	return 2.0 * (l * w + l * h + w * h)


static func _rise(build: Build, amps: float, seconds: float) -> float:
	var s: Dictionary = build.battery["specs"]
	var ha := 10.0 * _area(s)
	var cap := float(build.battery["mass_g"]) / 1000.0 * 900.0
	return amps * amps * float(s["internal_r_ohm"]) / ha * (1.0 - exp(-seconds * ha / cap))


static func _cases(id: String, build: Build, ideal: Build) -> Array:
	var out: Array = []
	var s: Dictionary = build.battery["specs"]
	var n := float(s["cells"])
	var chem := String(s["chemistry"])
	var r := float(s["internal_r_ohm"])
	var printed := float(s["mah"]) / 1000.0 * float(s["c_rating"])
	var rows := PackLoadCases.rows(build)
	out.append(_t("%s: five load cases" % id, rows.map(func(x: Dictionary) -> String: return x["id"])
		== ["hover", "cruise", "punch", "climb", "landing"]))
	var amps := {"hover": PowerFigures.hover_draw_a(build), "cruise": PackCanHold.cruise_a(build),
		"landing": PowerFigures.hover_draw_a(build)}
	for row in rows:
		var case := String(row["id"])
		var full := case in ["punch", "climb"]
		var seconds: float = {"punch": 10.0, "climb": 30.0, "landing": 30.0}.get(case, 0.0)
		if seconds == 0.0:
			seconds = 0.8 * float(s["mah"]) * 3.6 / float(amps[case])
		var soc := 0.2 if case == "landing" else 1.0
		var slow: float = amps[case] * r * _slowf(0.2, 25.0) * SHARE if case == "landing" else 0.0
		var own := _own(build, ideal, soc, seconds, build.max_throttle_fraction(), 0.0 if full else float(amps[case]), slow,
			0.1 if full else seconds / 4000.0)
		var i_a: float = own["start_a"]
		var bad: Array = []
		if absf(float(row["amps"]) - i_a) > 0.01 * i_a:
			bad.append("amps %s want %s" % [row["amps"], i_a])
		for key in ["start_v", "end_v"]:
			if absf(float(row[key]) - float(own[key]) / n) > 0.006:
				bad.append("%s %.3f want %.3f" % [key, row[key], float(own[key]) / n])
		if absf(float(row["power_w"]) - own["start_v"] * i_a) > 0.01 * own["start_v"] * i_a:
			bad.append("power %s" % row["power_w"])
		out.append(_t("%s %s: current, volts per cell and power" % [id, case], bad.is_empty(), bad))
		var want: Array = []
		if own["min_v"] / n < FLOOR[chem]:
			want.append("low voltage")
		if full and _rise(build, own["mean_a"], seconds) > 35.0:
			want.append("heat")
		if case in ["hover", "cruise"] and _rise(build, i_a, seconds) > 35.0:
			want.append("heat")
		if i_a > printed * 1.005:
			want.append("printed rating")
		var pinned: Array = STOPS.get(id, {}).get(case, [])
		out.append(_t("%s %s: what stops it is %s" % [id, case, pinned if not pinned.is_empty() else ["nothing"]],
			row["stops"] == pinned and want == pinned, "app %s, here %s" % [row["stops"], want]))
	return out


static func _flight(id: String, build: Build) -> Array:
	var out: Array = []
	var s: Dictionary = build.battery["specs"]
	var named: Array = Array(FlightLegs.unflown(build))
	out.append(_t("%s: legs the pack cannot fly are %s" % [id, UNFLOWN.get(id, [])], named == UNFLOWN.get(id, []), named))
	var ceiling: float = build.peak_thrust()["throttle"]
	var total := 0.0
	var share := 0.0
	for seg in Build.FREESTYLE_FLIGHT_PROFILE:
		var label: String = {"hover / slow": "hover", "cruise": "cruise", "fast": "fast flight", "manoeuvre": "2 g turns",
			"punch": "3 g punches"}[seg["name"]]
		if label in UNFLOWN.get(id, []):
			continue
		total += float(seg["fraction"]) * build.flight_current_at_a(seg["airspeed_mps"], seg["load_factor"], ceiling)
		share += float(seg["fraction"])
	var minutes := 0.8 * float(s["mah"]) / 1000.0 / (total / share) * 60.0
	var pinned: float = MOVED[id][1] if MOVED.has(id) else SAME[id]
	out.append(_t("%s: flight time %.2f min averages only the legs it can fly" % [id, pinned],
		absf(build.flight_time_min() - minutes) < 1e-6 and absf(minutes - pinned) < 0.006,
		"%.3f, here %.3f" % [build.flight_time_min(), minutes]))
	var model := build.battery_model()
	model.used_mah = 0.0
	var rest := model.resting_voltage_v()
	var at_rest := 0.0
	var rest_share := 0.0
	for seg in Build.FREESTYLE_FLIGHT_PROFILE:
		var label: String = FlightLegs.NAMES[seg["name"]]
		if label in UNFLOWN.get(id, []):
			continue
		at_rest += float(seg["fraction"]) * build.flight_current_at_a(seg["airspeed_mps"], seg["load_factor"],
			build.peak_thrust(rest)["throttle"], rest)
		rest_share += float(seg["fraction"])
	out.append(_t("%s: the countdown on a full pack leaves out the same legs" % id,
		absf(build.remaining_flight_time_min(model) - 0.8 * float(s["mah"]) / 1000.0 / (at_rest / rest_share) * 60.0) < 1e-6))
	out.append(_t("%s: no warning about running low before landing" % id,
		PackUnderLoad.reserve_problems(build).is_empty() and build._pack_low_at_reserve().is_empty()))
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
	var weak := _with_r(catalog, "five_inch", 0.34)
	var problems := PackUnderLoad.reserve_problems(weak)
	var amps := PowerFigures.hover_draw_a(weak)
	var volts := 3.63 - amps * 0.34 * (_fast(0.2, 25.0) + _slowf(0.2, 25.0) * SHARE) / 4.0
	out.append(_t("a weak pack on the 5 inch: hover at 20%% left is %.2f V, under 3.0" % volts,
		not problems.is_empty() and problems[0]["name"] == "Hover" and absf(problems[0]["volts"] - volts) < 0.006, problems))
	var words: Array = weak._pack_cant_hold().map(func(w: BuildWarning) -> String: return String(w.message))
	out.append(_t("and the drone warns of it once, as an estimate",
		words.size() == 1 and words[0].begins_with("With 20% left") and words[0].contains("estimate"), words))
	out.append(_t("and its 3 g punches and 2 g turns are named, not averaged",
		"3 g punches" in Array(FlightLegs.unflown(weak)) and "2 g turns" in Array(FlightLegs.unflown(weak)),
		FlightLegs.unflown(weak)))
	out.append(_t("asking about a perfect pack puts the real one back",
		is_equal_approx(float(weak.battery["specs"]["internal_r_ohm"]), 0.34)
		and float(weak.battery["specs"]["c_rating"]) == 75.0))
	return out


static func _labels(node: Node, into: Array) -> Array:
	if node is Label:
		into.append((node as Label).text)
	for c in node.get_children():
		if not c.is_queued_for_deletion():
			_labels(c, into)
	return into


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
	for words in ["At rest", "Full throttle starts", "After 10 s", "After 30 s", "Fully recovered", "4.20 V", "3.61 V", "3.37 V",
			"3.14 V", "3.80 V", "10 s punch", "30 s full climb", "Land at 20% left", "4.17 to 3.58 V", "estimate"]:
		out.append(_t("the Under load tab says '%s'" % words, words in said, said))
	out.append(_t("and links the source", said.has(PackSag.SOURCE_URL)))
	out.append(_t("30 s from 20% empties the 5 inch's pack and says flat, not a voltage", "flat" in said and "79 A to flat" in said, said))
	out.append(_t("no sentence is left with its number unfilled", not said.any(func(w: String) -> bool:
		return w.contains("%.") or w.contains("%s") or w.contains("%d"))
		and said.any(func(w: String) -> bool: return w.contains("of 0.63 × the resistance, about 31 s")), said))
	var chart := ds.part_sheet.tab("load").find_child("PunchChart", true, false) as PackCharts
	out.append(_t("the punch chart stands on the tab", chart != null and chart.charts.size() == 1
		and (chart.charts[0]["y"] as PackedFloat64Array).size() > 100))
	var pick := ds.part_sheet.tab("load").find_child("Temperature", true, false) as OptionButton
	pick.select(1)
	pick.item_selected.emit(1)
	for i in 4:
		await tree.process_frame
	said = _labels(ds.part_sheet.tab("load"), [])
	out.append(_t("picking 0 °C lowers the volts under load", not "3.61 V" in said and "4.20 V" in said, said))
	ds.session.swap(ds._catalog, "battery", "battery_4s_650")
	for i in 6:
		await tree.process_frame
	said = _labels(ds.part_sheet.tab("load"), [])
	out.append(_t("a swapped pack redraws the open tab, and a failing case says why",
		said.any(func(w: String) -> bool: return w.begins_with("No: ")) and not "3.61 V" in said, said))
	var mapper: Build = DesignSession.default_for_class("mapper").build(PartsCatalog.load_default())
	var line := PackLoadView.flight_time_line(mapper)
	out.append(_t("the mapper's flight time names what it leaves out",
		line == "Flight time 30.1 min (estimate) leaves out 2 g turns and 3 g punches: this pack cannot fly them.", line))
	shell.queue_free()
	await tree.process_frame
	return out
