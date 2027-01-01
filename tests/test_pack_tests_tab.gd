class_name TestPackTestsTab
extends RefCounted
## The battery test report and its tab (battery item 9). Good packs pass and planted bad packs (volts, heat, rating, one weak
## cell, a thin lead) fail or are looked at; every row agrees with the battery tab it comes from on all stock drones at 25
## and 0 °C; the target margin saves, reopens and undoes.


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new("pack tests tab: " + name, ok, str(detail))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_planted(catalog))
	out.append_array(_rules())
	out.append_array(_props(catalog))
	out.append_array(_real_margins(catalog))
	out.append_array(_heat_margins(catalog))
	for temp_c in [25.0, 0.0]:
		for cls in TestPackCells.STOCK:
			out.append_array(_agrees(catalog, cls, temp_c))
	out.append_array(_cold_day(catalog))
	out.append_array(_cannot_hover(catalog))
	out.append_array(_tight_moment(catalog))
	out.append_array(_special(catalog))
	out.append_array(_target(catalog))
	out.append_array(await _screen(tree))
	return out


static func _by_id(rows: Array, id: String) -> Dictionary:
	for r in rows:
		if r["id"] == id:
			return r
	return {}


## A 5 inch whose pack figures are changed: resistance and current rating by a factor.
static func _pack(catalog: PartsCatalog, r_by := 1.0, c_by := 1.0) -> Build:
	var build: Build = DesignSession.default_for_class("five_inch").build(catalog)
	var battery: Dictionary = build.battery.duplicate(true)
	battery["specs"]["internal_r_ohm"] = float(battery["specs"]["internal_r_ohm"]) * r_by
	battery["specs"]["c_rating"] = float(battery["specs"]["c_rating"]) * c_by
	build.battery = battery
	build.set_pack_temp_c(25.0)
	return build


static func _judged(rows: Array, id: String) -> String:
	var row := _by_id(rows, id)
	return "missing" if row.is_empty() else String(PackTestReport.judge(row, PackTestReport.DEFAULT_TARGET)) \
		if row["result"] != PackTestReport.NOT_PREDICTED else PackTestReport.NOT_PREDICTED


static func _planted(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var good := _pack(catalog, 0.25, 3.0)
	var rows := PackTestReport._load_rows(good, {})
	for id in ["load_hover_full", "load_punch_full", "load_climb_full", "load_punch_low"]:
		out.append(_t("a good pack passes %s" % id, _judged(rows, id) == PackTestReport.PASS, _by_id(rows, id).get("value", "")))

	# Heavy, so that it is the volts and not the heat that gives.
	var sagging := _pack(catalog, 5.0, 3.0)
	var heavy: Dictionary = sagging.battery.duplicate(true)
	heavy["mass_g"] = float(heavy["mass_g"]) * 20.0
	sagging.battery = heavy
	sagging.set_pack_temp_c(25.0)
	var sags := PackTestReport._load_rows(sagging, {})
	var volts := _by_id(sags, "load_climb_full")
	out.append(_t("a pack that sags to the floor fails the climb on volts", _judged(sags, "load_climb_full") == PackTestReport.FAIL
		and "low voltage" in volts["value"] and float(volts["margin"]) < 1.0, volts["value"]))

	var hot := _pack(catalog, 12.0, 3.0)
	var light: Dictionary = hot.battery.duplicate(true)
	light["mass_g"] = float(light["mass_g"]) * 0.05
	hot.battery = light
	hot.set_pack_temp_c(25.0)
	var flight := PackTestReport._flight_row(hot)
	out.append(_t("a pack that overheats in its flight fails the heat row", PackTestReport.judge(flight, 1.0) == PackTestReport.FAIL
		and "limit after" in flight["value"], flight["value"]))
	out.append(_t("a good pack passes the heat row", PackTestReport.judge(PackTestReport._flight_row(good), 1.2) == PackTestReport.PASS))

	out.append_array(_volts_margin(catalog))

	var brag := PackTestReport._rating_row(_pack(catalog, 1.0, 3.0))
	out.append(_t("a printed rating the resistance cannot carry is looked at, not failed",
		PackTestReport.judge(brag, 1.2) == PackTestReport.LOOK and "reaches" in brag["value"], brag["value"]))
	var honest := PackTestReport._rating_row(_pack(catalog, 1.0, 0.2))
	out.append(_t("a modest printed rating passes", PackTestReport.judge(honest, 1.2) == PackTestReport.PASS, honest["value"]))

	var even := PackTestReport._cell_row(good)
	out.append(_t("a good pack passes the weakest cell", PackTestReport.judge(even, 1.2) == PackTestReport.PASS, even["value"]))
	var weak: Build = _pack(catalog)
	var lay := PackCells.layout(weak)
	weak.cell_entries = {"pack": lay["id"], "cells": {PackCells.key_of(0, 0): {"mah": float(lay["mah"]) * 0.5}}}
	var cell := PackTestReport._cell_row(weak)
	out.append(_t("one cell at half capacity fails", PackTestReport.judge(cell, 1.2) == PackTestReport.FAIL
		and "Your cell figures" in cell["value"], cell["value"]))

	var thin := _pack(catalog)
	thin.harness = Harness.from_overrides({Harness.MAIN_LEAD_AWG: 26})
	var wires := PackTestReport._wire_rows(thin)
	var lead := _by_id(wires, "wire_main_lead")
	out.append(_t("a 26 AWG main lead fails: over its rating even hovering", PackTestReport.judge(lead, 1.2) == PackTestReport.FAIL, lead["value"]))
	var thick := _pack(catalog, 1.0, 0.3)
	thick.harness = Harness.from_overrides({Harness.MAIN_LEAD_AWG: 6})
	var fat := _by_id(PackTestReport._wire_rows(thick), "wire_main_lead")
	out.append(_t("a 6 AWG main lead passes", PackTestReport.judge(fat, 1.2) == PackTestReport.PASS, fat["value"]))
	var stock := _by_id(PackTestReport._wire_rows(_pack(catalog)), "wire_main_lead")
	var share := 0.0
	for part in PackMap.parts(_pack(catalog), "punch"):
		if part["id"] == "main_lead":
			share = part["share"]
	out.append(_t("the stock lead, over only in a short case, is looked at and never failed", share > 2.0
		and PackTestReport.judge(stock, 1.0) == PackTestReport.LOOK, stock["value"]))
	return out


## The volts margin, by this test's own arithmetic, on a short and a long case of three drones: at every step of the run,
## the drop under resting over the room from resting to the low limit; and a long case from full is not made to look tighter
## by the resting volts' own fall.
static func _volts_margin(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["five_inch", "mapper", "tiny_whoop"]:
		var build: Build = DesignSession.default_for_class(cls).build(catalog)
		build.set_pack_temp_c(25.0)
		var under := PackUnderLoad.pack_of(build)
		var n := float(under["cells"])
		var floor_v := float(under["floor_v"])
		var hover: Dictionary = PackLoadCases.rows(build)[0]
		var margins: Array = []
		for key in ["full", "low"]:
			var ran: Dictionary = hover[key]["run"]
			# A hover draws a steady current, so the tightest moment is the last one: the least room and the most drop.
			var rest := PackUnderLoad.resting_v(build, float(ran["soc"])) / n
			var want := (rest - floor_v) / (rest - float(ran["end_v"]) / n)
			var volts: Dictionary = PackTestReport.shares(build, hover[key])[0]
			var got := 1.0 / float(volts["share"])
			margins.append(got)
			out.append(_t("%s hover %s: the volts margin is the room over the drop at the tightest moment" % [cls, key],
				absf(got - want) < 0.02 * want, "%.3f %.3f" % [got, want]))
		out.append(_t("%s: hover from full and from 20%% left are alike, and the nearly empty start never looks safer" % cls,
			margins[1] <= margins[0] * 1.02 and margins[1] >= margins[0] * 0.75, margins))
	return out


## The pack against the prop discs, heights included. The 4 inch's pack on top reaches 0.21 mm into a disc (its 87.5 mm arm:
## motor 61.87 mm from the centre each way, pack half width 16.5 mm, half length 39.5 mm: 50.59 mm to the pack, prop 50.8);
## under the bottom plate its top is about 30 mm below the blades.
static func _props(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["four_inch", "tiny_whoop"]:
		var top := _by_id(PackTestReport.collect(DesignSession.default_for_class(cls), catalog), "fit_props")
		out.append(_t("%s: the stock pack on top is in a prop disc and fails" % cls, top.get("result") == PackTestReport.FAIL
			and ("0.2 mm" if cls == "four_inch" else "3 mm") in top.get("value", ""), top.get("value", "")))
	var under := DesignSession.default_for_class("four_inch")
	under.tweaks.set_choice("battery_mount", "strap_bottom")
	var row := _by_id(PackTestReport.collect(under, catalog), "fit_props")
	var mm := String(row.get("value", "")).get_slice(" ", 0).to_float()
	out.append(_t("a pack under the frame, well below the blades, is clear of the props", row.get("result") == PackTestReport.PASS
		and mm > 27.0 and mm < 33.0, row.get("value", "")))
	# Slid 40 mm forward the 5 inch's pack is about 3 mm inside a front disc.
	var slid := DesignSession.default_for_class("five_inch")
	slid.tweaks.set_mm(AssemblyTweaks.BATTERY_OFFSET, 40.0)
	var ahead := _by_id(PackTestReport.collect(slid, catalog), "fit_props")
	out.append(_t("the 5 inch with its pack 40 mm forward fails by about 3 mm", ahead.get("result") == PackTestReport.FAIL
		and "3 mm" in ahead.get("value", ""), ahead.get("value", "")))
	return out


## A punch from full at 0 °C is tightest at its start (the cold pack warms): the volts margin is that moment's, not the last's.
static func _tight_moment(catalog: PartsCatalog) -> Array:
	var build: Build = DesignSession.default_for_class("five_inch").build(catalog)
	build.set_pack_temp_c(0.0)
	var one: Dictionary = PackLoadCases.rows(build, 0.0)[2]["full"]
	var trace: PackedVector2Array = one["run"]["trace"]
	var p := PackUnderLoad.pack_of(build)
	var room := PackUnderLoad.resting_v(build, 1.0) - float(p["floor_v"]) * float(p["cells"])
	var at_start := (PackUnderLoad.resting_v(build, 1.0) - trace[0].y) / room
	var share := float(one["run"]["sag_share"])
	var at_end := (PackUnderLoad.resting_v(build, float(one["run"]["soc"])) - trace[-1].y) \
		/ (PackUnderLoad.resting_v(build, float(one["run"]["soc"])) - float(p["floor_v"]) * float(p["cells"]))
	return [_t("the volts margin is the tightest moment's", share >= at_start - 1e-6 and share > at_end * 1.02, [share, at_start, at_end])]


## A drone that cannot hover fails in normal flight, whether the weight or a weak motor is the reason.
static func _cannot_hover(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var heavy: Build = DesignSession.default_for_class("five_inch").build(catalog)
	heavy.apply_class_payload({"mass_g": 3000.0})
	var small := DesignSession.default_for_class("five_inch")
	small.set_part("motor", "motor_1404_3800kv")
	var weak: Build = small.build(catalog)
	# The small motor alone still lifts a bare 5 inch; with the weight on top it does not.
	weak.apply_class_payload({"mass_g": 1400.0})
	weak.set_pack_temp_c(25.0)
	for pair in [["a 3 kg payload", heavy], ["a weak motor", weak]]:
		var build: Build = pair[1]
		var rows := PackTestReport.rerate(PackTestReport._load_rows(build, {}), 1.2)
		var need := build.weight_n() / 9.81 * 1000.0
		var has := float(build.peak_thrust()["thrust_n"]) / 9.81 * 1000.0
		out.append(_t("%s: it cannot hover" % pair[0], has < need, [has, need]))
		out.append(_t("%s: the top row says it cannot lift its own weight" % pair[0], rows[0]["title"] == "Cannot lift its own weight"
			and rows[0]["result"] == PackTestReport.FAIL and ("%.0f g of thrust" % has) in rows[0]["value"]
			and ("needs %.0f g" % need) in rows[0]["value"], rows[0]))
		out.append(_t("%s: normal flight counts the fail" % pair[0], not PackTestReport.group_counts(rows, PackTestReport.NORMAL).begins_with("0 fail")))
		for id in ["load_hover_low", "load_cruise_full", "load_cruise_low", "load_punch_low", "load_climb_low"]:
			out.append(_t("%s: %s is not predicted" % [pair[0], id], _by_id(rows, id).get("result") == PackTestReport.NOT_PREDICTED,
				_by_id(rows, id).get("value", "")))
	out.append(_t("a margin over 5 reads so", FrameTestReport.margin_text({"has_margin": true, "margin": 11.7, "margin_cap": 5.0}) == "over 5 times"))
	out.append(_t("a margin of 4 reads as it is", FrameTestReport.margin_text({"has_margin": true, "margin": 4.0, "margin_cap": 5.0}) != "over 5 times"))
	var five := PackTestReport.collect(DesignSession.default_for_class("five_inch"), catalog)
	out.append(_t("the row keeps the exact figure", float(_by_id(five, "load_hover_full")["margin"]) > 5.0, _by_id(five, "load_hover_full")))
	out.append(_t("the rules say how the heat margin is worked", PackTestReport.RULES.any(func(s: String) -> bool:
		return "room from the air to the heat limit" in s)))
	return out


## The heat margins, by this test's own arithmetic: the room from the air to the pack's 60 °C limit over the rise. The air is
## the design's temperature, not 25 °C and not 0 °C. And the typical cell spread, which nobody typed, never fails a row.
static func _heat_margins(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var cold: Build = DesignSession.default_for_class("five_inch").build(catalog)
	cold.set_pack_temp_c(0.0)
	var hover: Dictionary = PackLoadCases.rows(cold, 0.0)[0]["full"]
	var want := float(hover["run"]["peak_rise"]) / (60.0 - 0.0)
	var got := NAN
	for x in PackTestReport.shares(cold, hover):
		if x["stop"] == PackLoadCases.HEAT:
			got = x["share"]
	out.append(_t("at 0 °C a case's heat margin is measured from 0 °C", want > 0.0 and absf(got - want) < 1e-9, "%f %f" % [got, want]))
	var warm: Build = DesignSession.default_for_class("five_inch").build(catalog)
	warm.set_pack_temp_c(25.0)
	var trace := PackHeat.flight(warm)
	var margin := (60.0 - 25.0) / (float(trace["peak"]) - 25.0)
	var flight := PackTestReport._flight_row(warm)
	out.append(_t("the flight's heat margin is measured from the air", absf(float(flight["margin"]) - margin) < 1e-9,
		"%f %f" % [flight["margin"], margin]))
	var spread := _by_id(PackTestReport.collect(DesignSession.default_for_class("mapper"), catalog), "weak_cell")
	out.append(_t("the typical spread, which stops the mapper's hover on heat, is looked at and never failed",
		spread.get("result") == PackTestReport.LOOK and "stops on heat" in spread.get("value", ""), spread.get("value", "")))
	return out


## The results' rule itself.
static func _rules() -> Array:
	var out: Array = []
	var row := {"has_margin": true, "margin": 1.1, "reached": false, "watch": false}
	out.append(_t("under the target with no limit reached is look", PackTestReport.judge(row, 1.2) == PackTestReport.LOOK))
	out.append(_t("at the target is pass", PackTestReport.judge(row, 1.1) == PackTestReport.PASS))
	row["reached"] = true
	out.append(_t("a limit reached is fail whatever the target", PackTestReport.judge(row, 1.0) == PackTestReport.FAIL))
	out.append(_t("the default target is 1.2", PackTestReport.DEFAULT_TARGET == 1.2))
	return out


## Every row against the tab it comes from.
static func _agrees(catalog: PartsCatalog, cls: String, temp_c: float) -> Array:
	var session := DesignSession.default_for_class(cls)
	session.set_pack_temp_c(temp_c, false)
	var build := session.build(catalog)
	var rows := PackTestReport.collect(session, catalog, 1.0)
	var wrong: PackedStringArray = []
	# Under load: the same cases, the same verdicts.
	var payload := DroneClass.payload_for(session.drone_class)
	for one in PackLoadCases.rows(build, temp_c, payload):
		if one.has("none"):
			continue
		for i in 2:
			var key: String = ["full", "low"][i]
			var answer: Dictionary = one[key]
			var mine: bool = (answer["stops"] as Array).any(func(s: String) -> bool: return s in PackTestReport.BATTERY_STOPS) \
				or answer.get("cannot", false)
			var row := _by_id(rows, "load_%s_%s" % [one["id"], key])
			var text := PackLoadView.answer_text(answer, true)
			if row.is_empty() or (row["result"] == PackTestReport.FAIL) != mine or (mine and not "No" in text):
				wrong.append("%s %s: %s against %s" % [one["id"], key, row.get("value", "missing"), text])
			elif mine and not (answer["stops"] as Array).any(func(s: String) -> bool: return s in row["value"].to_lower()) \
					and not "runs empty" in row["value"] and not "lift" in row["value"]:
				wrong.append("%s %s names another reason: %s" % [one["id"], key, row["value"]])
	# Power: the flight's heat sentence and the printed rating's verdict.
	var trace := PackHeat.flight(build)
	var heat := _by_id(rows, "flight_heat")
	if trace.is_empty() or heat["value"] != PackFlightBlock.verdict(trace) \
			or (heat["result"] == PackTestReport.FAIL) != not is_inf(float(trace["to_limit_s"])):
		wrong.append("flight heat: %s" % heat.get("value", ""))
	var rating: Dictionary = PackCanHold.fitted(build)["rating"]
	if (_by_id(rows, "rating")["result"] == PackTestReport.PASS) != (rating["verdict"] == PackRatingCheck.AGREES) \
			and not "pack_cant_hold" in str(_by_id(rows, "rating")):
		wrong.append("rating")
	# Battery map: each wire and plug's worst share.
	var worst := {}
	var lasting := {}
	for case_id in PackMap.CASES:
		for part in PackMap.parts(build, case_id):
			if not is_nan(float(part["share"])):
				worst[part["id"]] = maxf(float(part["share"]), float(worst.get(part["id"], 0.0)))
				if case_id in ["hover", "cruise"] and PackMap.is_over(part["share"]):
					lasting[part["id"]] = maxf(float(part["share"]), float(lasting.get(part["id"], 0.0)))
	worst.merge(lasting, true)
	for id in ["main_lead", "motor_lead", "plug"]:
		var row := _by_id(rows, "wire_%s" % id)
		if not worst.has(id) or not row["has_margin"] or absf(float(row["margin"]) - 1.0 / float(worst[id])) > 1e-9:
			wrong.append("wire %s: %s" % [id, row.get("value", "missing")])
	# No row is both judged and empty, and every fix names a tab its sheet has.
	for r in rows:
		var fix: Dictionary = r["fix"]
		if r["value"] == "" or (not fix.is_empty() and not PartSheetTabs.for_category(fix["category"]).any(
				func(t: Dictionary) -> bool: return t["id"] == fix["tab"])):
			wrong.append("row %s" % r["id"])
	var out: Array = [_t("%s at %.0f °C agrees with the other battery tabs" % [cls, temp_c], wrong.is_empty(), "; ".join(wrong))]
	return out


## The margin of the worse of two load rows: a failed one first, then the smaller.
static func _tighter(a: Dictionary, b: Dictionary) -> float:
	if (a["result"] == PackTestReport.FAIL) != (b["result"] == PackTestReport.FAIL):
		return a["margin"] if a["result"] == PackTestReport.FAIL else b["margin"]
	return minf(a["margin"], b["margin"])


## A stopped case shows the real figure: how much of its time the charge lasted, or the thrust over the weight, never a cap.
## The figures are this test's own, from the load cases' run.
static func _real_margins(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build: Build = DesignSession.default_for_class("tiny_whoop").build(catalog)
	build.set_pack_temp_c(0.0)
	var climb: Dictionary = PackLoadCases.rows(build, 0.0)[3]
	var low: Dictionary = climb["low"]
	var want := float(low["empty_s"]) / 30.0
	var volts := 1.0 / float(low["run"]["sag_share"])
	if volts < 1.0:
		want = minf(want, volts)
	var row := PackTestReport._judged(build, low, 30.0)
	out.append(_t("a case that runs empty shows the share of its time, or a tighter real limit", row["reached"]
		and float(low["empty_s"]) < 30.0 and absf(float(row["margin"]) - want) < 1e-9, "%s %s %s" % [row, want, low["empty_s"]]))
	var bare := PackTestReport._judged(build, {"stops": [PackLoadCases.EMPTY], "empty_s": 22.8}, 30.0)
	out.append(_t("22.8 s of 30 is 0.76", absf(float(bare["margin"]) - 0.76) < 1e-9 and "runs empty after" in bare["words"], bare))
	var heavy := PackTestReport._judged(build, {"stops": [PackLoadCases.NO_LIFT], "lift": 0.8}, 30.0)
	out.append(_t("cannot lift shows the thrust over the weight", absf(float(heavy["margin"]) - 0.8) < 1e-9, heavy))
	var held := PackTestReport._judged(build, {"stops": [PackLoadCases.LOW_V]}, 30.0)
	out.append(_t("a stop with no figure shows no margin", held["reached"] and is_nan(float(held["margin"])), held))
	# Every failed load row of the tiny whoop in the cold: no invented 0.999.
	var session := DesignSession.default_for_class("tiny_whoop")
	session.set_pack_temp_c(0.0, false)
	var rows := PackTestReport.collect(session, catalog)
	var made_up: Array = rows.filter(func(r: Dictionary) -> bool: return r["has_margin"] and absf(float(r["margin"]) - 0.999) < 1e-9)
	out.append(_t("no made-up margin", made_up.is_empty(), made_up))
	# The motor lead's words and margin: the cruise's share, not the punch's.
	var lead := _by_id(rows, "wire_motor_lead")
	var cruise := 0.0
	var punch := 0.0
	var cold: Build = session.build(catalog)
	for part in PackMap.parts(cold, "cruise"):
		if part["id"] == "motor_lead":
			cruise = part["share"]
	for part in PackMap.parts(cold, "punch"):
		if part["id"] == "motor_lead":
			punch = part["share"]
	out.append(_t("a wire failed in the cruise shows the cruise's margin", lead.get("result") == PackTestReport.FAIL
		and punch > cruise and cruise > 1.0 and "Cruise" in lead["value"] and absf(float(lead["margin"]) - 1.0 / cruise) < 1e-9,
		"%s %s cruise %f punch %f" % [lead.get("value"), lead.get("margin"), cruise, punch]))
	return out


## The cold day rows are the 0 °C design's own load rows, the worse of the two.
static func _cold_day(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["five_inch", "mapper", "x_class"]:
		var warm := PackTestReport.collect(DesignSession.default_for_class(cls), catalog, 1.0)
		var session := DesignSession.default_for_class(cls)
		session.set_pack_temp_c(0.0, false)
		var cold := PackTestReport.collect(session, catalog, 1.0)
		var wrong: PackedStringArray = []
		for id in ["hover", "cruise", "punch", "climb"]:
			var row := _by_id(warm, "cold_%s" % id)
			var full := _by_id(cold, "load_%s_full" % id)
			var low := _by_id(cold, "load_%s_low" % id)
			var fails: bool = full["result"] == PackTestReport.FAIL or low["result"] == PackTestReport.FAIL
			if row.is_empty() or (row["result"] == PackTestReport.FAIL) != fails \
					or absf(float(row["margin"]) - _tighter(full, low)) > 1e-9:
				wrong.append("%s: %s" % [id, row.get("value", "missing")])
		out.append(_t("%s: the cold day rows are the 0 °C design's" % cls, wrong.is_empty(), "; ".join(wrong)))
		out.append(_t("%s at 0 °C lists no second cold day" % cls, _by_id(cold, "cold_climb").is_empty()))
	return out


static func _special(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var bare := DesignSession.default_for_class("five_inch")
	bare.remove("battery")
	out.append(_t("no battery, no rows", PackTestReport.collect(bare, catalog).is_empty()))
	var motorless := DesignSession.default_for_class("five_inch")
	motorless.remove("motor")
	var rows := PackTestReport.collect(motorless, catalog)
	out.append(_t("with no motors the load cases are not predicted", _by_id(rows, "load_punch_full").get("result") == PackTestReport.NOT_PREDICTED,
		_by_id(rows, "load_punch_full").get("reason", "")))
	var two := DesignSession.default_for_class("five_inch")
	two.add_slot("battery#2", String(two.selection["battery"]))
	var both := PackTestReport.collect(two, catalog)
	out.append(_t("two packs: wires and the weakest cell are not predicted", two.build(catalog).battery_extras.size() == 1
		and _by_id(both, "wire_plug").get("result") == PackTestReport.NOT_PREDICTED
		and _by_id(both, "weak_cell").get("result") == PackTestReport.NOT_PREDICTED, str(two.selection.keys())))
	# A 6S pack beside the 5 inch's 4S: nothing is worked out on the pretend pack, and the mismatch is the Fail on top.
	var mixed := DesignSession.default_for_class("five_inch")
	var six := ""
	for part in catalog.list_category("battery"):
		if int((part["specs"] as Dictionary).get("cells", 0)) == 6:
			six = String(part["part_id"])
			break
	mixed.add_slot("battery#2", six)
	var bad := PackTestReport.collect(mixed, catalog)
	var passed: Array = []
	for r in bad:
		var id := String(r["id"])
		var case_row := id.begins_with("load_") or id.begins_with("cold_") or id in ["flight_heat", "rating", "weak_cell"]
		if case_row and r["result"] != PackTestReport.NOT_PREDICTED:
			passed.append(id)
	out.append(_t("mismatched packs: no case is predicted", six != "" and mixed.build(catalog).pack_cells_mismatch and passed.is_empty()
		and _by_id(bad, "load_hover_full").get("reason", "") == PackTestReport.MISMATCH, passed))
	out.append(_t("mismatched packs: the mismatch is a Fail on top", bad[0]["id"] == "warn_pack_cells_mismatch"
		and bad[0]["result"] == PackTestReport.FAIL, bad[0]))
	var np: Array = (PackTestReport.collect(DesignSession.default_for_class("five_inch"), catalog).filter(
		func(r: Dictionary) -> bool: return r["result"] == PackTestReport.NOT_PREDICTED).map(
		func(r: Dictionary) -> String: return r["id"]))
	for id in ["np_joints", "np_burst", "np_strap", "np_crash", "np_fire", "np_worn", "np_uneven_packs"]:
		out.append(_t("%s is listed as not predicted" % id, id in np, ", ".join(np)))
	return out


static func _target(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var session := DesignSession.default_for_class("five_inch")
	var rows := PackTestReport.collect(session, catalog)
	var punch := _by_id(rows, "load_punch_full")
	var at := float(punch["margin"])
	out.append(_t("a target above the punch's margin looks at it", _by_id(PackTestReport.rerate(rows, at + 0.05), "load_punch_full")["result"]
		== PackTestReport.LOOK and _by_id(PackTestReport.rerate(rows, maxf(at - 0.05, 1.0)), "load_punch_full")["result"] == PackTestReport.PASS, at))
	out.append(_t("setting a target", session.set_battery_target(2.5) and session.battery_target() == 2.5))
	var design := DesignFile.to_dict(session, "t")
	var back: Dictionary = DesignFile.from_dict(JSON.parse_string(JSON.stringify(design)), catalog)
	out.append(_t("the design file keeps the target", back["ok"] and (back["session"] as DesignSession).battery_target() == 2.5,
		design.get("battery_target", "absent")))
	var project := Project.from_dict(JSON.parse_string(JSON.stringify(session._project.to_dict())))
	out.append(_t("the project keeps the target", PackTestReport.normalise_target((project.mission.get("battery_tests", {}) as Dictionary)
		.get("target_margin")) == 2.5, project.mission))
	out.append(_t("one undo takes it back", session.undo() and session.battery_target() == PackTestReport.DEFAULT_TARGET, session.battery_target()))
	out.append(_t("and redo sets it again", session.redo() and session.battery_target() == 2.5))
	return out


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
	ds.open_part_sheet("battery", "tests")
	for i in 20:
		await tree.process_frame
	var tab := ds.part_sheet.tab("tests") as PackTestsTab
	out.append(_t("the battery sheet has a Tests tab that lists the checks", tab != null and tab.rows.size() > 20, ds.part_sheet.tab_ids()))
	if tab == null:
		shell.queue_free()
		return out
	var tally := {}
	for r in tab.rows:
		var key := "%s/%s" % [r["group"], r["result"]]
		tally[key] = int(tally.get(key, 0)) + 1
	var want := "In normal flight: %d fail, %d to look at, %d pass\nPushed hard: %d fail, %d to look at, %d pass\nNot predicted: %d" % [
		tally.get("normal/fail", 0), tally.get("normal/look", 0), tally.get("normal/pass", 0), tally.get("pushed/fail", 0),
		tally.get("pushed/look", 0), tally.get("pushed/pass", 0), tally.get("/not_predicted", 0)]
	out.append(_t("each group has its own counts on top", tab.summary_label.text == want, tab.summary_label.text))
	var order: Array = []
	for r in tab.rows:
		order.append(["normal", "pushed", ""].find(r["group"]) * 10 + FrameTestReport.ORDER.find(r["result"]))
	var sorted := order.duplicate()
	sorted.sort()
	out.append(_t("normal flight first, then pushed hard, then not predicted; worst first in each", order == sorted, order))
	var pushed := ["load_climb_full", "load_climb_low", "load_punch_low", "cold_hover", "cold_cruise", "cold_punch", "cold_climb"]
	var normal := ["load_hover_full", "load_hover_low", "load_cruise_full", "load_cruise_low", "load_punch_full", "flight_heat",
		"weak_cell", "wire_main_lead", "wire_motor_lead", "wire_plug", "fit_frame", "fit_props", "rating"]
	var wrong: Array = []
	var found := 0
	for r in tab.rows:
		if r["id"] in pushed + normal:
			found += 1
			if r["group"] != ("pushed" if r["id"] in pushed else "normal"):
				wrong.append("%s in %s" % [r["id"], r["group"]])
	out.append(_t("the hard cases are in Pushed hard and the rest in normal flight", wrong.is_empty() and found == pushed.size() + normal.size(), wrong))
	out.append(_t("the second group says what it is", "harder than most flying" in tab.rendered_text()))
	out.append(_t("ASTM is named and said unread", "ASTM F3005 covers such batteries; its text is paid and unread." in tab.rendered_text()))
	var rebuilt := [0]
	var count := func() -> void: rebuilt[0] += 1
	ds.session.changed.connect(count)
	var was := tab.computes
	tab.type_target("1,05")
	out.append(_t("a typed target re-judges without working the sums again", tab.computes == was and tab.target == 1.05
		and ds.session.battery_target() == 1.05 and _by_id(tab.rows, "load_punch_full")["result"] == PackTestReport.PASS,
		"%d %s" % [tab.computes - was, _by_id(tab.rows, "load_punch_full").get("result")]))
	ds.session.undo()
	await tree.process_frame
	out.append(_t("undo puts the shown target and result back", tab.target_input.text == "1.2"
		and _by_id(tab.rows, "load_punch_full")["result"] == PackTestReport.LOOK, tab.target_input.text))
	ds.session.redo()
	await tree.process_frame
	out.append(_t("changing the target, undoing and redoing it change no design", rebuilt[0] == 0 and tab.computes == was
		and tab.target_input.text == "1.05", "%d %d %s" % [rebuilt[0], tab.computes - was, tab.target_input.text]))
	ds.session.undo()
	ds.session.changed.disconnect(count)
	ds.session.set_pack_temp_c(0.0)
	for i in 20:
		await tree.process_frame
	out.append(_t("a colder design works the sums again", tab.computes == was + 1 and "0 °C" in tab.rendered_text()
		and _by_id(tab.rows, "cold_climb").is_empty(), tab.computes - was))
	out.append(_t("a row goes to the tab that explains it", tab.go_to_fix("wire_plug") and ds.part_sheet.current_tab == "map",
		ds.part_sheet.current_tab))
	shell.queue_free()
	for i in 4:
		await tree.process_frame
	return out
