class_name TestPackCanHold
extends RefCounted
## What a pack can hold (PackCanHold), the battery card's two figures and sentence, the Power tab and the one warning.
## Every expected number is worked out here with this file's own arithmetic from the record's figures and typed constants.

const CP := 900.0
const RISE_C := 35.0   # 25 C to 60 C; LiFePO4 stops at 55 C
## Resting volts per cell at 20 % and at full, and the nominal and low-limit volts, per chemistry.
const V20 := {"LiPo": 3.63, "LiPo HV": 3.68, "Li-ion": 3.4, "LiFePO4": 3.22}
const VFULL := {"LiPo": 4.2, "LiPo HV": 4.35, "Li-ion": 4.2, "LiFePO4": 3.65}
const NOMINAL := {"LiPo": 3.7, "LiPo HV": 3.85, "Li-ion": 3.6, "LiFePO4": 3.2}
const FLOOR := {"LiPo": 3.0, "LiPo HV": 3.0, "Li-ion": 2.5, "LiFePO4": 2.5}


static func _t(name: String, ok: bool, detail: Variant = "") -> TestResult:
	return TestResult.new(name, ok, str(detail))


static func _near(a: float, b: float, tol := 1e-6) -> bool:
	return absf(a - b) <= tol * maxf(1.0, absf(b))


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var lib := CellLibrary.load_default()
	out.append_array(_curve_points())
	out.append_array(_shelf(catalog))
	out.append_array(_cells(lib))
	out.append_array(_hand_cases())
	out.append_array(_missing())
	out.append_array(_two_packs(catalog))
	out.append_array(_screens(catalog, lib))
	out.append_array(_warnings(catalog))
	return out


static func _curve_points() -> Array:
	var out: Array = []
	for c in V20:
		out.append(_t("the app's %s curve rests at the typed volts at 20 %% and full" % c,
			_near(BatteryModel.cell_open_circuit_v(0.2, c), V20[c]) and _near(BatteryModel.cell_open_circuit_v(1.0, c), VFULL[c])))
	return out


## This file's own figures from plain numbers.
static func _own(r: float, mah: float, amps: float, mass_g: float, cells: int, nominal_v: float, chem: String) -> Dictionary:
	var rise := 30.0 if chem == "LiFePO4" else RISE_C
	var heat_j := mass_g / 1000.0 * CP * rise
	var charge := mah * 3.6
	var base := nominal_v - cells * float(NOMINAL[chem]) - cells * float(FLOOR[chem])
	var heat_a := heat_j / (r * charge)
	var voltage_a := (base + cells * float(V20[chem])) / r
	return {"heat_a": heat_a, "voltage_a": voltage_a, "steady_a": minf(heat_a, voltage_a),
		"by": "heat" if heat_a <= voltage_a else "low voltage", "printed_a": amps, "ah": mah / 1000.0,
		"heat_j": heat_j, "r": r, "charge": charge, "cells": cells, "base": base, "chem": chem,
		"full_a": (base + cells * float(VFULL[chem])) / r}


static func _own_pack(p: Dictionary) -> Dictionary:
	var s: Dictionary = p["specs"]
	return _own(float(s["internal_r_ohm"]), float(s["mah"]), float(s["mah"]) / 1000.0 * float(s["c_rating"]),
		float(p["mass_g"]), int(s["cells"]), float(s["nominal_v"]), String(s["chemistry"]))


## Seconds until a cell is on its low limit at `amps`, by this file's own bisection of the charge used.
static func _own_volt_s(o: Dictionary, amps: float) -> float:
	var low := 0.0
	var high := 1.0
	for _i in 60:
		var used := (low + high) * 0.5
		var v: float = o["base"] + o["cells"] * BatteryModel.cell_open_circuit_v(1.0 - used, o["chem"]) - amps * o["r"]
		if v > 0.0:
			low = used
		else:
			high = used
	return low * float(o["charge"]) / amps


## The longest `amps` can be held: heat, or a cell on its limit (which covers running empty).
static func _own_hold_s(o: Dictionary, amps: float) -> float:
	return minf(float(o["heat_j"]) / (amps * amps * float(o["r"])), _own_volt_s(o, amps))


static func _check_figures(label: String, r: Dictionary, o: Dictionary) -> TestResult:
	var ok: bool = r["ok"] and _near(r["heat_a"], o["heat_a"]) and _near(r["voltage_a"], o["voltage_a"]) \
		and _near(r["steady_a"], o["steady_a"]) and r["limited_by"] == o["by"] and _near(r["printed_a"], o["printed_a"]) \
		and _near(r["printed_c"], o["printed_a"] / o["ah"]) and _near(r["steady_c"], o["steady_a"] / o["ah"]) \
		and r["tag"] == SourceTag.ESTIMATE
	for i in 2:
		var t: float = [10.0, 30.0][i]
		var amps: float = r["short"][i]["amps"]
		# The most for t seconds: it lasts t, and a hair more current does not.
		ok = ok and _own_hold_s(o, amps * 0.999) >= t * 0.999 and _own_hold_s(o, amps * 1.01) < t \
			and r["short"][i]["seconds"] == t
	return _t(label, ok, [r["heat_a"], o["heat_a"], r["voltage_a"], o["voltage_a"], r["short"]])


static func _shelf(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var seen := 0
	var over: Array = []
	for p in catalog.list_category("battery"):
		if PartsCatalog.is_custom(String(p["part_id"])):
			continue
		seen += 1
		var r := PackCanHold.pack(p)
		out.append(_check_figures("%s: every figure matches this file's arithmetic" % p["part_id"], r, _own_pack(p)))
		if r["printed_a"] > r["steady_a"]:
			over.append(p["part_id"])
		out.append(_t("%s: the card's heat verdict and the steady heat figure agree" % p["part_id"],
			(r["rating"]["verdict"] == PackRatingCheck.AGREES) == (r["printed_a"] <= r["heat_a"])))
	out.append(_t("all 22 shelf packs were worked", seen == 22, seen))
	out.append(_t("only the two packs with honest printed ratings are not over what they hold",
		seen - over.size() == 2 and not over.has("mapper_battery_4s_5000") and not over.has("battery_12s_32000_heavy"), over))
	# Typed figures for the named packs, worked by hand: A = kg x 900 x 35 / (ohm x Ah x 3600).
	for row in [["battery_4s_1500", 45.95], ["battery_6s_1300", 38.11], ["mapper_battery_4s_10000_liion", 9.575],
			["battery_12s_32000_heavy", 704.3]]:
		var got: float = PackCanHold.pack(catalog.get_part(row[0]))["steady_a"]
		out.append(_t("%s can hold %.1f A" % row, absf(got - float(row[1])) < 0.05, got))
	return out


static func _cells(lib: CellLibrary) -> Array:
	var out: Array = []
	for c in lib.cells():
		var s: Dictionary = c["specs"]
		var o := _own(float(s["r_mohm"]) / 1000.0, float(s["mah"]), float(s["max_cont_a"]), float(s["mass_g"]), 1,
			float(s["nominal_v"]), String(c["chemistry"]))
		out.append(_check_figures("%s: every figure matches this file's arithmetic" % c["cell_id"], PackCanHold.cell(c), o))
	out.append(_t("all 14 cells were worked", lib.cells().size() == 14, lib.cells().size()))
	return out


static func _input(mass_g: float, extra := {}) -> Dictionary:
	var p := {"r": 0.2, "mah": 1000.0, "amps": 30.0, "nominal_v": 14.8, "chemistry": "LiPo", "mass_g": mass_g, "cells": 4}
	p.merge(extra, true)
	return p


static func _hand_cases() -> Array:
	var out: Array = []
	# 4S 1000 mAh 0.2 ohm. Heat: 0.2 kg x 900 x 35 / (0.2 x 3600) = 8.75 A. Volts: 4 x (3.63 - 3.0) / 0.2 = 12.6 A.
	var hot := PackCanHold.calculate(_input(200.0))
	out.append(_t("hand case, light pack: heat limits at 8.75 A", _near(hot["steady_a"], 8.75) and hot["limited_by"] == "heat"
		and _near(hot["voltage_a"], 12.6), hot["steady_a"]))
	# The same at 500 g: heat 21.875 A, so the volts limit at 12.6 A.
	var low := PackCanHold.calculate(_input(500.0))
	out.append(_t("hand case, heavy pack: low voltage limits at 12.6 A", _near(low["steady_a"], 12.6)
		and low["limited_by"] == "low voltage" and _near(low["heat_a"], 21.875), low["steady_a"]))
	for row in [[hot, 8.75, "heat"], [low, 12.6, "low voltage"]]:
		var under := PackCanHold.hold(row[0], float(row[1]) - 0.01)
		var at := PackCanHold.hold(row[0], float(row[1]))
		var over := PackCanHold.hold(row[0], float(row[1]) + 0.01)
		out.append(_t("%s limit: under and on it holds to empty, over it does not" % row[2],
			under["within"] and at["within"] and not over["within"] and over["by"] == row[2]
			and _near(at["seconds"], 3600.0 / float(row[1])), [under, at, over]))
	# 12 A on the light pack (under the 12.6 A volts figure): 0.2 kg x 900 x 35 / (12^2 x 0.2) = 218.75 s to 60 C.
	var h := PackCanHold.hold(hot, 12.0)
	out.append(_t("hand case: 12 A reaches 60 C in 218.75 s", h["by"] == "heat" and absf(h["seconds"] - 218.75) < 0.01, h))
	# 16 A on the heavy pack: a cell is at 3.0 V when it rests at 3.0 + 16 x 0.05 = 3.8 V.
	var v := PackCanHold.hold(low, 16.0)
	var soc_left: float = 1.0 - float(v["seconds"]) * 16.0 / 3600.0
	out.append(_t("hand case: 16 A stops where the cell rests at 3.8 V", v["by"] == "low voltage"
		and absf(BatteryModel.cell_open_circuit_v(soc_left, "LiPo") - 3.8) < 1e-4, v))
	# Above what a full pack can give at all (4 x 1.2 / 0.2 = 24 A): no time.
	out.append(_t("a current no full pack can give lasts 0 s", PackCanHold.hold(low, 25.0)["seconds"] == 0.0))
	# The cell's own low limit, when typed, replaces the chemistry's: 4 x (3.63 - 3.3) / 0.2 = 6.6 A.
	var typed := PackCanHold.calculate(_input(500.0, {"floor_v": 3.3}))
	out.append(_t("a typed low limit is used", _near(typed["steady_a"], 6.6), typed["steady_a"]))
	# LiFePO4 stops at 55 C: 0.2 x 900 x 30 / 720 = 7.5 A.
	var fe := PackCanHold.calculate(_input(200.0, {"chemistry": "LiFePO4", "nominal_v": 13.2}))
	out.append(_t("LiFePO4 heat stops at 55 C", _near(fe["heat_a"], 7.5), fe["heat_a"]))
	out.append(_t("an estimate among the inputs stays an estimate, and so does a sourced-only set",
		PackCanHold.calculate(_input(200.0, {"tags": ["sourced", "sourced"]}))["tag"] == "estimate"))
	out.append(_t("an unsourced input weakens the result to not sourced",
		PackCanHold.calculate(_input(200.0, {"tags": ["sourced", "not sourced"]}))["tag"] == "not sourced"))
	return out


static func _missing() -> Array:
	var out: Array = []
	for row in [["r", "resistance"], ["mah", "capacity"], ["amps", "current rating"], ["nominal_v", "nominal voltage"],
			["mass_g", "mass"], ["cells", "cell count"]]:
		var r := PackCanHold.calculate(_input(200.0, {row[0]: 0}))
		out.append(_t("no %s: not calculated, no figure" % row[1], not r["ok"] and r["missing"] == [row[1]]
			and not r.has("steady_a") and not r.has("short"), r["missing"]))
		var words := BatteryCard.can_hold_line(r, false)
		out.append(_t("no %s: the card says so" % row[1], words.contains("not calculated") and words.contains(row[1]), words))
		var strip := BatteryCard.rating_figures(r, {}, false)
		out.append(_t("no %s: the card shows no figure" % row[1], strip[1]["value"] == "not calculated" and strip[0]["value"] == "—"))
	var odd := PackCanHold.calculate(_input(200.0, {"chemistry": "NiMH"}))
	out.append(_t("unknown chemistry: not calculated", not odd["ok"] and odd["missing"] == ["chemistry"]))
	return out


static func _flown(catalog: PartsCatalog, pack_id: String, extras := {}) -> Build:
	return Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID, ReferenceBuild.PROPELLER_ID, pack_id) \
		if extras.is_empty() else _with_config(catalog, pack_id, extras)


static func _with_config(catalog: PartsCatalog, pack_id: String, extras: Dictionary) -> Build:
	var s := DesignSession.default_for_class("five_inch")
	s.selection["battery"] = pack_id
	s.selection["battery#2"] = pack_id
	s.set_config({PackCombine.WIRING_KEY: extras["wiring"]}, false)
	return s.build(catalog)


static func _two_packs(catalog: PartsCatalog) -> Array:
	var one: float = PackCanHold.pack(catalog.get_part("battery_4s_1500"))["steady_a"]
	var out: Array = []
	for row in [["parallel", 2.0], ["series", 1.0]]:
		var b := _flown(catalog, "battery_4s_1500", {"wiring": row[0]})
		var d := PackCanHold.drone(b)
		out.append(_t("two packs in %s hold %.0f x one pack's current" % row,
			b.battery_extras.size() == 1 and _near(d["pack"]["steady_a"], one * float(row[1])), d["pack"].get("steady_a")))
		out.append(_t("two packs in %s: tag stays an estimate" % row[0], d["pack"]["tag"] == "estimate", d["pack"]["tag"]))
		out.append(_t("two packs in %s: the printed rating's tag is the app's own sum" % row[0],
			BatteryCard.rating_figures(d["pack"], b.battery, false)[0]["tag"] == "derived"))
	return out


static func _labels(n: Node, out: Array) -> Array:
	if n is Label and (n as Label).text != "" and (n as Label).text != "●":
		out.append((n as Label).text)
	for c in n.get_children():
		_labels(c, out)
	return out


static func _one(v: float) -> String:
	var s := "%.1f" % v
	return s.trim_suffix(".0")


static func _dur(s: float) -> String:
	return "%.0f\u00a0s" % s if s < 120.0 else "%.0f\u00a0min" % (s / 60.0)


static func _sentence(o: Dictionary, what: String) -> String:
	var hot: float = float(o["heat_j"]) / (float(o["printed_a"]) * float(o["printed_a"]) * float(o["r"]))
	var empty: float = float(o["charge"]) / float(o["printed_a"])
	var start := "At its rated %s A this %s" % [_one(o["printed_a"]), what]
	if hot < empty:
		return "%s would reach 60 °C in about %s, before it is empty (%s). Estimate, no cooling air counted." % [start, _dur(hot), _dur(empty)]
	return "%s would be empty (%s) before it reached 60 °C (about %s). Estimate, no cooling air counted." % [start, _dur(empty), _dur(hot)]


static func _strip_words(o: Dictionary, printed_tag: String) -> Array:
	return ["Printed rating", _one(o["printed_a"]), "A, %s C" % _one(o["printed_a"] / o["ah"]), printed_tag,
		"Can hold", _one(o["steady_a"]), "A, %s C" % _one(o["steady_a"] / o["ah"]), "estimate"]


static func _same_words(label: String, got: Array, want: Array) -> TestResult:
	var missing: Array = want.filter(func(w: String) -> bool: return not got.any(func(g: String) -> bool: return g == w))
	return _t(label, missing.is_empty() and got.size() == want.size(), "missing %s; got %s" % [missing, got])


static func _screens(catalog: PartsCatalog, lib: CellLibrary) -> Array:
	var out: Array = []
	# The card: an over-rated pack is flagged, an honest one is not.
	for row in [["battery_4s_1500", "estimate"], ["battery_12s_32000_heavy", "sourced"], ["battery_6s_1300", "sourced"],
			["mapper_battery_4s_10000_liion", "estimate"]]:
		var p := catalog.get_part(row[0])
		var o := _own_pack(p)
		var card := BatteryCard.for_pack(p)
		var strip := _labels(card.rating_strip, [])
		var tag: String = (p["provenance"]["c_rating"] as Dictionary)["tag"]
		out.append(_same_words("%s card: the two figures, with units, C and labels" % row[0], strip, _strip_words(o, tag)))
		out.append(_t("%s card: the one sentence" % row[0], card.check_label.text == _sentence(o, "pack"), card.check_label.text))
		var flagged := card.check_label.text.contains("before it is empty (")
		out.append(_t("%s card: flagged exactly when over" % row[0], flagged == (o["printed_a"] > o["heat_a"])))
		card.free()
	var c := lib.get_cell("cell_lipo_1500")
	var s: Dictionary = c["specs"]
	var co := _own(float(s["r_mohm"]) / 1000.0, float(s["mah"]), float(s["max_cont_a"]), float(s["mass_g"]), 1, 3.7, "LiPo")
	var cc := BatteryCard.for_cell(c)
	out.append(_same_words("cell card: the two figures", _labels(cc.rating_strip, []),
		_strip_words(co, (c["provenance"]["max_cont_a"] as Dictionary)["tag"])))
	out.append(_t("cell card: the one sentence", cc.check_label.text == _sentence(co, "cell"), cc.check_label.text))
	cc.free()
	# Low voltage as the tighter limit: its own sentence.
	var lv := BatteryCard.can_hold_line(PackCanHold.calculate(_input(500.0)), false)
	out.append(_t("card: low voltage is named when it is the limit under the printed rating", lv ==
		"At its rated 30 A a cell in this pack would fall under 3.0 V before 80% of the pack is used. Estimate, no cooling air counted.", lv))

	# The Power tab, every visible line, on drones that differ in what limits them.
	for class_id in ["five_inch", "mapper", "six_inch", "heavy_lift_x4", "toothpick"]:
		var b := DesignSession.default_for_class(class_id).build(catalog)
		out.append(_power_tab(catalog, class_id, b))
	return out


static func _power_tab(catalog: PartsCatalog, class_id: String, b: Build) -> TestResult:
	var p := catalog.get_part(String(b.battery["part_id"]))
	var o := _own_pack(p)
	var view := PackPowerView.new(null)
	view.show_build(b)
	var got := _labels(view, [])
	view.free()
	var want: Array = _strip_words(o, (p["provenance"]["c_rating"] as Dictionary)["tag"])
	# What each row draws, from the drone's own calls.
	var cruise := b.flight_current_at_a(12.0, 1.0, float(b.peak_thrust()["throttle"]))
	var amps := [["Hover", b.hover_current_a(b.hover_throttle())], ["Cruise", cruise],
		["Full throttle", b.fresh_draw_at_a(b.max_throttle_fraction())]]
	var over_flight := false
	var over_full := false
	for row in amps:
		var a: float = row[1]
		var verdict := "The pack can hold this."
		if a > float(o["steady_a"]):
			var heat_s: float = float(o["heat_j"]) / (a * a * float(o["r"])) if a > float(o["heat_a"]) else INF
			var volt_s: float = _own_volt_s(o, a) if a > float(o["voltage_a"]) else INF
			var words := "about %s to 60 °C" % _dur(heat_s) if heat_s <= volt_s else "a cell reaches %.1f V in about %s" % [FLOOR[o["chem"]], _dur(volt_s)]
			verdict = "More than it can hold: %s." % words
			if row[0] == "Full throttle":
				over_full = true
			else:
				over_flight = true
		want.append_array([row[0], "%d" % roundi(a), "A", "estimate",
			"%.0f%% of the printed rating, %.0f%% of what it can hold. %s" % [100.0 * a / o["printed_a"], 100.0 * a / o["steady_a"], verdict]])
	for t in [10, 30]:
		var low := 0.0
		var high := float(o["full_a"])
		for _i in 60:
			var mid := (low + high) * 0.5
			if _own_hold_s(o, mid) >= float(t):
				low = mid
			else:
				high = mid
		want.append_array(["Most for %d s" % t, "%d" % roundi(low), "A", "estimate"])
	var stop := {"five_inch": "Nothing caps full throttle: the motors take all they can.",
		"mapper": "The printed rating caps full throttle.", "six_inch": "The printed rating caps full throttle.",
		"heavy_lift_x4": "The motors limit full throttle before the printed rating does.",
		"toothpick": "The ESC limits full throttle before the printed rating does."}[class_id] as String
	var tail := " The pack can hold all three."
	if over_flight:
		tail = " Heat limits normal flight."
	elif over_full:
		tail = " Heat limits how long full throttle lasts."
	want.append(stop + tail)
	want.append("Counted from 25 °C with no cooling air. Heat capacity and the voltage curve are estimates.")
	return _same_words("%s Power tab: every visible line" % class_id, got, want)


static func _warnings(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var warned: Array = []
	for class_id in DroneClass.ids():
		if PartsCatalog.is_custom(class_id):
			continue
		var b := DesignSession.default_for_class(class_id).build(catalog)
		var mine: Array = b.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold")
		var o := _own_pack(b.battery)
		var over: bool = b.hover_current_a(b.hover_throttle()) > o["steady_a"] \
			or b.flight_current_at_a(12.0, 1.0, float(b.peak_thrust()["throttle"])) > o["steady_a"]
		out.append(_t("%s: warned exactly when hover or cruise is over" % class_id, (mine.size() == 1) == over and mine.size() <= 1, mine.size()))
		if mine.size() == 1:
			warned.append(class_id)
			var w: BuildWarning = mine[0]
			var hover := b.hover_current_a(b.hover_throttle())
			var hot: float = float(o["heat_j"]) / (hover * hover * float(o["r"]))
			var want := "Hover draws about %d A, more than the %d A the %s can hold: about %s to 60 °C. No cooling air counted." % [
				roundi(hover), roundi(o["steady_a"]), b.battery["name"], _dur(hot)]
			out.append(_t("%s: the warning's words" % class_id, w.message == want, w.message))
			out.append(_t("%s: it warns, on the battery, and does not block" % class_id, w.severity == BuildWarning.Severity.LIMITING
				and WarningRows.item_of(w.id, w.values) == &"battery" and b.can_hover()))
	out.append(_t("only the two long-range Li-ion stock drones get the new warning", warned == ["mapper", "x_class"], warned))
	# Full throttle far over the steady figure is not a warning.
	var five := DesignSession.default_for_class("five_inch").build(catalog)
	var d := PackCanHold.drone(five)
	out.append(_t("five inch: full throttle is over, with a time, and unwarned", not d["states"]["full"]["hold"]["within"]
		and not five.warnings().any(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold"), d["states"]["full"]))
	out.append(_t("the throttle cap still comes from the printed rating", _near(five.pack_max_amps(), 112.5)))
	return out
