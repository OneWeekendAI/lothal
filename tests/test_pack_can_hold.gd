class_name TestPackCanHold
extends RefCounted
## What a pack can hold (PackCanHold), the battery card's two figures and sentence, the Power tab and the one warning.
## Every expected number is worked out here with this file's own arithmetic from the record's figures and typed constants.

const CP := 900.0
const RISE_C := 35.0   # 25 C to 60 C; LiFePO4 stops at 55 C
const H := 10.0        # still air, W/(m2 K)
## Resting volts per cell at 20 % and at full, and the nominal and low-limit volts, per chemistry.
const V20 := {"LiPo": 3.63, "LiPo HV": 3.68, "Li-ion": 3.4, "LiFePO4": 3.22}
const VFULL := {"LiPo": 4.2, "LiPo HV": 4.35, "Li-ion": 4.2, "LiFePO4": 3.65}
const NOMINAL := {"LiPo": 3.7, "LiPo HV": 3.85, "Li-ion": 3.6, "LiFePO4": 3.2}
const FLOOR := {"LiPo": 3.0, "LiPo HV": 3.0, "Li-ion": 2.5, "LiFePO4": 2.5}
const NAMED := [["battery_4s_1500", 48.03], ["battery_6s_1300", 39.86], ["mapper_battery_4s_10000_liion", 16.33],
	["battery_12s_32000_heavy", 480.0]]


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
	out.append_array(_simulation(catalog))
	out.append_array(_bench())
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


## The outer surface from three sizes, or a cylinder's two, in m2.
static func _own_area(s: Dictionary) -> float:
	var l := float(s["length_mm"]) / 1000.0
	if s.has("diameter_mm"):
		var d := float(s["diameter_mm"]) / 1000.0
		return PI * d * l + 2.0 * PI * d * d / 4.0
	var w := float(s["width_mm"]) / 1000.0
	var h := float(s.get("height_mm", s.get("thickness_mm", 0.0))) / 1000.0
	return 2.0 * l * w + 2.0 * l * h + 2.0 * w * h


static func _own_rise(o: Dictionary, amps: float, seconds: float) -> float:
	return amps * amps * float(o["r"]) / float(o["ha"]) * (1.0 - exp(-seconds * float(o["ha"]) / float(o["cap"])))


## This file's own figures from plain numbers.
static func _own(r: float, mah: float, amps: float, mass_g: float, cells: int, nominal_v: float, chem: String,
		area: float) -> Dictionary:
	var rise := 30.0 if chem == "LiFePO4" else RISE_C
	var charge := mah * 3.6
	var o := {"r": r, "ha": H * area, "cap": mass_g / 1000.0 * CP, "rise": rise, "charge": charge, "cells": cells,
		"base": nominal_v - cells * float(NOMINAL[chem]) - cells * float(FLOOR[chem]), "chem": chem,
		"printed_a": amps, "ah": mah / 1000.0}
	# The steady heat current: the one whose rise, when the pack is empty, is exactly the limit.
	var low := 0.0
	var high := 100000.0
	for _i in 100:
		var mid := (low + high) * 0.5
		if _own_rise(o, mid, charge / mid) < rise:
			low = mid
		else:
			high = mid
	var voltage_a: float = (o["base"] + cells * float(V20[chem])) / r
	o["heat_a"] = low
	o["voltage_a"] = voltage_a
	o["steady_a"] = minf(amps, minf(low, voltage_a))
	o["by"] = "printed rating" if amps <= minf(low, voltage_a) else ("heat" if low <= voltage_a else "low voltage")
	o["full_a"] = (o["base"] + cells * float(VFULL[chem])) / r
	return o


static func _own_pack(p: Dictionary) -> Dictionary:
	var s: Dictionary = p["specs"]
	return _own(float(s["internal_r_ohm"]), float(s["mah"]), float(s["mah"]) / 1000.0 * float(s["c_rating"]),
		float(p["mass_g"]), int(s["cells"]), float(s["nominal_v"]), String(s["chemistry"]), _own_area(s))


static func _own_cell(c: Dictionary) -> Dictionary:
	var s: Dictionary = c["specs"]
	return _own(float(s["r_mohm"]) / 1000.0, float(s["mah"]), float(s["max_cont_a"]), float(s["mass_g"]), 1,
		float(s["nominal_v"]), String(c["chemistry"]), _own_area(s))


## Seconds until the limit; INF when the rise never gets there.
static func _own_heat_s(o: Dictionary, amps: float) -> float:
	var share: float = float(o["rise"]) * float(o["ha"]) / (amps * amps * float(o["r"]))
	return INF if share >= 1.0 else -float(o["cap"]) / float(o["ha"]) * log(1.0 - share)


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
	return minf(_own_heat_s(o, amps), _own_volt_s(o, amps))


static func _check_figures(label: String, r: Dictionary, o: Dictionary) -> TestResult:
	var ok: bool = r["ok"] and _near(r["heat_a"], o["heat_a"]) and _near(r["voltage_a"], o["voltage_a"]) \
		and _near(r["steady_a"], o["steady_a"]) and r["limited_by"] == o["by"] and _near(r["printed_a"], o["printed_a"]) \
		and _near(r["printed_c"], o["printed_a"] / o["ah"]) and _near(r["steady_c"], o["steady_a"] / o["ah"]) \
		and r["steady_a"] <= r["printed_a"] \
		and r["tag"] == SourceTag.ESTIMATE
	for i in 2:
		var t: float = [10.0, 30.0][i]
		var amps: float = r["short"][i]["amps"]
		# The most for t seconds: it lasts t, and a hair more current does not.
		var capped: bool = r["short"][i]["by"] == "printed rating"
		# At the printed rating it lasts at least t; otherwise a hair more current does not last t.
		ok = ok and amps <= o["printed_a"] + 1e-9 and _own_hold_s(o, amps * 0.999) >= t * 0.999 \
			and (_near(amps, o["printed_a"]) if capped else _own_hold_s(o, amps * 1.01) < t) \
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
		var o := _own_pack(p)
		out.append(_check_figures("%s: every figure matches this file's arithmetic" % p["part_id"], r, o))
		if o["printed_a"] > o["heat_a"]:
			over.append(p["part_id"])
		out.append(_t("%s: the card's heat verdict and the steady heat figure agree" % p["part_id"],
			(r["rating"]["verdict"] == PackRatingCheck.AGREES) == (r["printed_a"] <= r["heat_a"])))
	out.append(_t("all 22 shelf packs were worked", seen == 22, seen))
	out.append(_t("two packs' printed ratings pass heat, the HV mapper pack and the 12S",
		not over.has("mapper_battery_4s_5000") and not over.has("battery_12s_32000_heavy"), over))
	# Typed figures for the named packs, worked outside the app (python, h = 10).
	for row in NAMED:
		var got: float = PackCanHold.pack(catalog.get_part(row[0]))["steady_a"]
		out.append(_t("%s can hold %.2f A" % row, absf(got - float(row[1])) < 0.05, got))
	return out


static func _cells(lib: CellLibrary) -> Array:
	var out: Array = []
	for c in lib.cells():
		out.append(_check_figures("%s: every figure matches this file's arithmetic" % c["cell_id"], PackCanHold.cell(c), _own_cell(c)))
	out.append(_t("all 14 cells were worked", lib.cells().size() == 14, lib.cells().size()))
	return out


static func _input(mass_g: float, extra := {}) -> Dictionary:
	var p := {"r": 0.2, "mah": 1000.0, "amps": 30.0, "nominal_v": 14.8, "chemistry": "LiPo", "mass_g": mass_g, "cells": 4,
		"area_m2": 0.02}
	p.merge(extra, true)
	return p


static func _hand_cases() -> Array:
	var out: Array = []
	# 4S 1000 mAh 0.2 ohm, 0.02 m2 (hA 0.2 W/K). At 100 g (C 90 J/K) the heat figure solves
	# I^2 x 0.2 / 0.2 x (1 - exp(-0.2 x 3600 / I / 90)) = 35, which is I = 7.23 A. Volts: 4 x (3.63 - 3.0) / 0.2 = 12.6 A.
	var hot := PackCanHold.calculate(_input(100.0))
	var a: float = hot["steady_a"]
	out.append(_t("hand case, light pack: heat limits", hot["limited_by"] == "heat" and _near(hot["voltage_a"], 12.6)
		and absf(a * a * (1.0 - exp(-8.0 / a)) - 35.0) < 1e-4 and absf(a - 7.2321) < 1e-3, a))
	# The same at 500 g: heat is far above, so the volts limit at 12.6 A.
	var low := PackCanHold.calculate(_input(500.0))
	out.append(_t("hand case, heavy pack: low voltage limits at 12.6 A", _near(low["steady_a"], 12.6)
		and low["limited_by"] == "low voltage", low["steady_a"]))
	# A 6 A print on the heavy pack: the print limits, and nothing shows more.
	var capped := PackCanHold.calculate(_input(500.0, {"amps": 6.0}))
	out.append(_t("hand case: a 6 A print is the ceiling, steady and short", _near(capped["steady_a"], 6.0)
		and capped["limited_by"] == "printed rating" and _near(capped["short"][0]["amps"], 6.0)
		and _near(capped["short"][1]["amps"], 6.0), capped["steady_a"]))
	var past := PackCanHold.hold(capped, 7.0)
	out.append(_t("over the print alone: not within, no time claimed", not past["within"] and past["by"] == "printed rating"
		and is_inf(past["seconds"]), past))
	out.append(_t("the print itself, as the throttle cap holds it, is within", PackCanHold.hold(capped, 6.01)["within"]))
	for row in [[hot, a, "heat"], [low, 12.6, "low voltage"]]:
		var under := PackCanHold.hold(row[0], float(row[1]) - 0.01)
		var at := PackCanHold.hold(row[0], float(row[1]))
		var over := PackCanHold.hold(row[0], float(row[1]) + 0.01)
		out.append(_t("%s limit: under and on it holds to empty, over it does not" % row[2],
			under["within"] and at["within"] and not over["within"] and over["by"] == row[2]
			and _near(at["seconds"], 3600.0 / float(row[1])), [under, at, over]))
	# 12 A on the light pack (under the 12.6 A volts figure): -90/0.2 x ln(1 - 35 x 0.2 / (144 x 0.2)) = 125.31 s.
	var h := PackCanHold.hold(hot, 12.0)
	out.append(_t("hand case: 12 A reaches 60 C in 125.31 s", h["by"] == "heat" and absf(h["seconds"] - 125.31) < 0.01, h))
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
	# LiFePO4 stops at 55 C, a 30 K rise.
	var fe: float = PackCanHold.calculate(_input(100.0, {"chemistry": "LiFePO4", "nominal_v": 13.2}))["heat_a"]
	out.append(_t("LiFePO4 heat stops at 55 C", absf(fe * fe * (1.0 - exp(-8.0 / fe)) - 30.0) < 1e-4, fe))
	out.append(_t("an estimate among the inputs stays an estimate, and so does a sourced-only set",
		PackCanHold.calculate(_input(200.0, {"tags": ["sourced", "sourced"]}))["tag"] == "estimate"))
	out.append(_t("an unsourced input weakens the result to not sourced",
		PackCanHold.calculate(_input(200.0, {"tags": ["sourced", "not sourced"]}))["tag"] == "not sourced"))
	return out


## A step-by-step run of the same one lump, with its own heat and its own loss each step.
static func _walk(o: Dictionary, amps: float, seconds: float) -> Dictionary:
	var dt := seconds / 200000.0
	var rise := 0.0
	var crossed := INF
	for i in 200000:
		rise += (amps * amps * float(o["r"]) - float(o["ha"]) * rise) / float(o["cap"]) * dt
		if rise >= float(o["rise"]) and is_inf(crossed):
			crossed = (i + 1) * dt
	return {"rise": rise, "crossed": crossed}


static func _simulation(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for id in ["battery_4s_1500", "mapper_battery_4s_10000_liion"]:
		var p := catalog.get_part(id)
		var o := _own_pack(p)
		var r := PackCanHold.pack(p)
		var heat: float = r["heat_a"]
		var end := _walk(o, heat, float(o["charge"]) / heat)
		out.append(_t("%s: step by step, the steady heat current ends exactly on the limit" % id,
			absf(end["rise"] - float(o["rise"])) < 0.01, [heat, end["rise"]]))
		var hard := heat * 1.6
		var t: float = PackCanHold.hold(r, hard)["seconds"]
		var walked: float = _walk(o, hard, t * 1.2)["crossed"]
		out.append(_t("%s: step by step, the time to the limit matches" % id, absf(walked - t) < 0.05, [t, walked]))
	return out


## The pack designer's bench cools its cells with the same surface figure, shared between the cells.
static func _bench() -> Array:
	var out: Array = []
	# 1 W into 0.04 kg x 900 = 36 J/K, hA 0.05 W/K, over 600 s: 20 x (1 - exp(-600 x 0.05 / 36)) = 11.3081 C.
	var temp := 25.0
	for i in 6000:
		temp = PackBench.cell_step(temp, 10.0, 0.01, 40.0, 0.05, 0.1)
	out.append(_t("the bench's cell step cools by the conductance it is given",
		absf(temp - 25.0 - 20.0 * (1.0 - exp(-600.0 * 0.05 / 36.0))) < 0.01, temp))
	out.append(_t("with no surface the bench does not cool",
		absf(PackBench.cell_step(25.0, 10.0, 0.01, 40.0, 0.0, 36.0) - 26.0) < 1e-3))
	out.append(_t("with no mass the bench leaves the temperature alone", PackBench.cell_step(25.0, 10.0, 0.01, 0.0, 0.05, 1.0) == 25.0))
	# A whole run of a 4S2P pack: each of the 8 cells has an eighth of the pack's surface, summed here step by step.
	var design := PackDesign.new()
	design.cell = CellLibrary.load_default().get_cell("cell_molicel_p45b").duplicate(true)
	design.series = 4
	design.parallel = 2
	var f := design.derive()
	var size: Vector3 = f["dims_mm"]
	var ha := H * 2.0 * (size.x * size.y + size.x * size.z + size.y * size.z) / 1000000.0 / 8.0
	var bench := PackBench.discharge(design, 60.0, 1.0)
	var temps: PackedFloat64Array = bench["cell_temp_c"]
	var specs: Dictionary = design.cell["specs"]
	var rise := 0.0
	for i in temps.size() - 1:
		rise += (900.0 * float(specs["r_mohm"]) / 1000.0 - ha * rise) / (float(specs["mass_g"]) / 1000.0 * CP)
	out.append(_t("a whole bench run is the plain sum, step by step, with the pack's surface shared between its cells",
		temps.size() > 100 and ha > 0.0 and absf(temps[temps.size() - 1] - 25.0 - rise) < 0.05, [temps[temps.size() - 1], 25.0 + rise]))
	return out


static func _missing() -> Array:
	var out: Array = []
	for row in [["r", "resistance"], ["mah", "capacity"], ["amps", "current rating"], ["nominal_v", "nominal voltage"],
			["mass_g", "mass"], ["area_m2", "size"], ["cells", "cell count"]]:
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
		out.append(_t("two packs in %s cool from both surfaces" % row[0],
			_near(d["pack"]["inputs"]["area_m2"], 2.0 * _own_area(catalog.get_part("battery_4s_1500")["specs"])),
			d["pack"]["inputs"]["area_m2"]))
		out.append(_t("two packs in %s: tag stays an estimate" % row[0], d["pack"]["tag"] == "estimate", d["pack"]["tag"]))
		out.append(_t("two packs in %s: the printed rating's tag is the app's own sum" % row[0],
			BatteryCard.rating_figures(d["pack"], b.battery, false)[0]["tag"] == "derived"))
		# 23.5 mOhm each, range to 27: the pair keeps the same share above its own figure.
		out.append(_t("two packs in %s keep the resistance range" % row[0],
			_near(d["pack"]["inputs"]["r_high"], float(d["pack"]["inputs"]["r"]) * 27.0 / 23.5), d["pack"]["inputs"]))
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


## The top of the printed resistance range of a shelf record, whole pack mOhm, from the typed spreads; 0 = none is printed.
## LiPo and LiPo HV only, and not the one pack with its own reading.
static func _own_top_mohm(rec: Dictionary, is_cell: bool) -> float:
	var s: Dictionary = rec["specs"]
	var chem := String(rec["chemistry"]) if is_cell else String(s["chemistry"])
	if not chem.begins_with("LiPo") or String(rec.get("part_id", "")) == "battery_4s_1300":
		return 0.0
	var mah := float(s["mah"])
	if mah >= 16000.0:
		return 18.0
	return float(roundi((16.0 if mah < 600.0 else 10.0) * 1000.0 / mah * (1 if is_cell else int(s["cells"]))))


## This file's figures again with the resistance at the top of the range; empty when there is none.
static func _own_top(rec: Dictionary, is_cell: bool) -> Dictionary:
	var top := _own_top_mohm(rec, is_cell)
	if top == 0.0:
		return {}
	var copy := rec.duplicate(true)
	if is_cell:
		copy["specs"]["r_mohm"] = top
		return _own_cell(copy)
	copy["specs"]["internal_r_ohm"] = top / 1000.0
	return _own_pack(copy)


static func _mohm(ohm: float) -> String:
	return String.num(snappedf(ohm * 1000.0, 0.1), 1).trim_suffix(".0")


static func _may(top: Dictionary) -> String:
	return "%s may be the limit: at %s mΩ it would hold %d A." % [
		"Heat" if top["by"] == "heat" else "Low voltage", _mohm(top["r"]), roundi(top["steady_a"])]


## The card's sentence for a record whose heat or printed rating is the question.
static func _sentence(rec: Dictionary, is_cell: bool) -> String:
	var o := _own_cell(rec) if is_cell else _own_pack(rec)
	var top := _own_top(rec, is_cell)
	var what := "cell" if is_cell else "pack"
	var limit := 25.0 + float(o["rise"])
	var hot: float = _own_heat_s(o, o["printed_a"])
	var empty: float = float(o["charge"]) / float(o["printed_a"])
	var start := "At its printed %s A this %s" % [_one(o["printed_a"]), what]
	var still := "Estimate: still air, no prop wind counted."
	if hot < empty:
		return "%s reaches %.0f °C in about %s, before it is empty (%s). %s" % [start, limit, _dur(hot), _dur(empty), still]
	if not top.is_empty() and o["by"] == "printed rating" and top["by"] != "printed rating":
		return "%s is empty (%s) before it reaches %.0f °C at %s mΩ. %s %s" % [
			start, _dur(empty), limit, _mohm(o["r"]), _may(top), still]
	return "%s is empty (%s) before it reaches %.0f °C. Heat is not the limit. %s" % [start, _dur(empty), limit, still]


## `top`: the figures at the top of the resistance range. Where only they are limited, "can hold" is a range.
static func _strip_words(o: Dictionary, printed_tag: String, top := {}) -> Array:
	if not top.is_empty() and o["by"] == "printed rating" and top["by"] != "printed rating":
		return ["Printed rating", _one(o["printed_a"]), "A, %s C" % _one(o["printed_a"] / o["ah"]), printed_tag,
			"Can hold", "%d to %s" % [roundi(top["steady_a"]), _one(o["printed_a"])],
			"A, %s to %s C" % [_one(top["steady_a"] / o["ah"]), _one(o["printed_a"] / o["ah"])], "estimate"]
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
		out.append(_same_words("%s card: the two figures, with units, C and labels" % row[0], strip, _strip_words(o, tag, _own_top(p, false))))
		out.append(_t("%s card: the one sentence" % row[0], card.check_label.text == _sentence(p, false), card.check_label.text))
		var flagged := card.check_label.text.contains("before it is empty (")
		out.append(_t("%s card: flagged exactly when over" % row[0], flagged == (o["printed_a"] > o["heat_a"])))
		out.append(_t("%s card: no current above the printed rating" % row[0],
			float(strip[strip.find("Can hold") + 1]) <= float(strip[strip.find("Printed rating") + 1]), strip))
		card.free()
	var c := lib.get_cell("cell_lipo_1500")
	var co := _own_cell(c)
	var cc := BatteryCard.for_cell(c)
	out.append(_same_words("cell card: the two figures", _labels(cc.rating_strip, []),
		_strip_words(co, (c["provenance"]["max_cont_a"] as Dictionary)["tag"], _own_top(c, true))))
	out.append(_t("cell card: the one sentence", cc.check_label.text == _sentence(c, true), cc.check_label.text))
	cc.free()
	# Low voltage as the tighter limit: its own sentence.
	var lv := BatteryCard.can_hold_line(PackCanHold.calculate(_input(500.0)), false)
	out.append(_t("card: low voltage is named when it is the limit under the printed rating", lv ==
		"At its printed 30 A a cell in this pack falls under 3.0 V before 80% of the pack is used. Estimate: still air, no prop wind counted.", lv))

	# Every shelf pack's sentence, and which of them say "may".
	var may: Array = []
	var tops: Array = []
	for p in catalog.list_category("battery"):
		if PartsCatalog.is_custom(String(p["part_id"])):
			continue
		var card := BatteryCard.for_pack(p)
		out.append(_t("%s card: sentence" % p["part_id"], card.check_label.text == _sentence(p, false), card.check_label.text))
		if card.check_label.text.contains("may be"):
			may.append(p["part_id"])
		card.free()
		var got: float = PackCanHold.pack(p)["inputs"]["r_high"] * 1000.0
		if absf(got - _own_top_mohm(p, false)) > 1e-6:
			tops.append([p["part_id"], got, _own_top_mohm(p, false)])
	out.append(_t("the top of each pack's range is the typed spread", tops.is_empty(), tops))
	out.append(_t("the 1S 300 and the 12S cards say may", may == ["battery_1s_300", "battery_12s_32000_heavy"], may))

	# The Power tab, every visible line, on every stock drone, and on one flying in wind.
	var seen := 0
	for class_id in DroneClass.ids():
		if PartsCatalog.is_custom(class_id):
			continue
		seen += 1
		out.append(_power_tab(catalog, class_id, DesignSession.default_for_class(class_id).build(catalog), class_id))
	out.append(_t("thirteen stock drones were read", seen == 13, seen))
	var windy := DesignSession.default_for_class("mapper").build(catalog)
	windy.field_wind_mps = 15.0
	out.append(_power_tab(catalog, "mapper", windy, "mapper in wind"))
	out.append_array(_tab_changes(catalog))
	out.append_array(_parts_off(catalog))
	out.append_array(_landing_words(catalog))
	out.append_array(_typed_empty(lib))
	return out


static func _view_lines(b: Build) -> Array:
	var view := PackPowerView.new(null)
	view.show_build(b)
	var got := _labels(view, [])
	view.free()
	return got


## Shown again, on screen or after the design changes under the open sheet, the tab reads as the new drone's does.
static func _tab_changes(catalog: PartsCatalog) -> Array:
	var view := PackPowerView.new(null)
	view.show_build(DesignSession.default_for_class("five_inch").build(catalog))
	var mapper := DesignSession.default_for_class("mapper").build(catalog)
	view.show_build(mapper)
	var again := _labels(view, [])
	view.free()
	var out: Array = [_same_words("Power tab shown twice keeps nothing of the first drone", again, _view_lines(mapper))]
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.open_part_sheet("battery", "power")
	var before := _labels(ds.part_sheet.tab("power"), [])
	ds.session.swap(catalog, "battery", "battery_4s_650")
	var after := _labels(ds.part_sheet.tab("power"), [])
	out.append(_t("open Power tab: the lines change with the pack", after != before, after))
	out.append(_same_words("open Power tab: it shows the swapped pack's lines", after, _view_lines(ds.session.build(catalog))))
	var named := func() -> bool: return ds.part_sheet.title_label.text == String(catalog.get_part(ds.session.selection["battery"])["name"])
	out.append(_t("open sheet: the title names the swapped pack", named.call(), ds.part_sheet.title_label.text))
	ds.session.undo()
	out.append(_t("open sheet: after Undo the title and the figures are the first pack's again", named.call()
		and ds.session.selection["battery"] == "battery_4s_1500" and _labels(ds.part_sheet.tab("power"), []) == before,
		ds.part_sheet.title_label.text))
	ds.free()
	return out


static func _parts_off(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for row in [["battery", ""], ["motor", "motors"], ["esc", "ESC"], ["propeller", "propellers"],
			["flight_controller", "flight controller"]]:
		var s := DesignSession.default_for_class("five_inch")
		s.selection[row[0]] = ""
		var b := s.build(catalog)
		var got := _view_lines(b)
		if row[0] == "battery":
			out.append(_t("no battery: the Power tab says only that", got == ["No battery is fitted."], got))
			continue
		var whole := _view_lines(DesignSession.default_for_class("five_inch").build(catalog))
		# The pack's own lines stay: the two figures, then everything from the first short figure on.
		var want: Array = whole.slice(0, 8)
		want.append("No %s fitted, so there is no hover, cruise or full throttle current." % row[1])
		want.append_array(whole.slice(whole.find("Most for 10 s")))
		out.append(_same_words("no %s: only the pack's own lines" % row[0], got, want))
	var two := DesignSession.default_for_class("five_inch")
	two.selection["motor"] = ""
	two.selection["esc"] = ""
	var line: Array = _view_lines(two.build(catalog)).filter(func(l: String) -> bool: return l.contains("fitted, so there is"))
	out.append(_t("two parts off: both are named", line.size() == 1 and line[0].contains("motors") and line[0].contains("ESC"), line))
	return out


## The landing temperature is called close within 5 °C of the pack's own limit, and not beyond it.
static func _landing_words(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var li := PackCanHold.pack(catalog.get_part("mapper_battery_4s_10000_liion"))
	var fe := PackCanHold.calculate(_input(100.0, {"chemistry": "LiFePO4", "nominal_v": 13.2}))
	for row in [[li, 54.9, "Warm: about 55 °C when you land with 20% left, under its 60 °C limit."],
			[li, 55.1, "Close to its 60 °C limit: about 55 °C when you land with 20% left."],
			[fe, 49.9, "Warm: about 50 °C when you land with 20% left, under its 55 °C limit."],
			[fe, 52.0, "Close to its 55 °C limit: about 52 °C when you land with 20% left."]]:
		var line := PackPowerView.against_line(row[0], {"amps": 3.0,
			"hold": {"within": false, "lands": true, "by": "heat", "land_c": row[1]}})
		out.append(_t("landing at %.1f" % row[1], line.ends_with(" of what it can hold. " + row[2]), line))
	# Lands at our resistance, not at the top of the range: both are said.
	var p := catalog.get_part("battery_4s_1500")
	var o := _own_pack(p)
	var r := PackCanHold.pack(p)
	# The highest current that still lands in time at our figure: at the higher resistance it cannot.
	var amps := float(o["heat_a"])
	while _own_state(o, amps + 0.05)[0] != "over":
		amps += 0.05
	var said := PackPowerView.against_line(r, {"amps": amps, "hold": PackCanHold.hold(r, amps)})
	out.append(_t("lands at our figure only: the landing, then may", said.contains("when you land with 20% left")
		and said.ends_with(" " + _may(_own_top(p, false))), said))
	return out


## A designed pack from a cell whose low limit was typed: that limit, not the chemistry's, and the cell's range.
static func _typed_empty(lib: CellLibrary) -> Array:
	var design := PackDesign.new()
	design.cell = lib.get_cell("cell_lipo_1500").duplicate(true)
	design.series = 4
	design.parallel = 1
	var shelf := PackCanHold.pack(design.to_record())
	var out: Array = [_t("designed pack takes its cell's range, 4 to 7 mOhm round 5.9",
		_near(shelf["inputs"]["r_high"], float(shelf["inputs"]["r"]) * 7.0 / 5.9), shelf["inputs"])]
	# A custom cell: the shelf's range holds only while its resistance is the starting value nobody changed.
	var own: Dictionary = lib.get_cell("cell_lipo_1500").duplicate(true)
	own["basis"] = "custom"
	own.erase("provenance")
	own["start"] = {"r_mohm": {"value": 5.9, "tag": "estimate"}}
	out.append(_t("custom cell, resistance untouched: the range is kept", _near(PackCanHold.cell(own)["inputs"]["r_high"], 0.007), ""))
	own["specs"]["r_mohm"] = 5.0
	out.append(_t("custom cell, resistance typed: no range is put on it", PackCanHold.cell(own)["inputs"]["r_high"] == 0.0,
		PackCanHold.cell(own)["inputs"]["r_high"]))
	design.cell["basis"] = "custom"
	design.cell["specs"]["empty_v"] = 3.6
	var rec := design.to_record()
	var r := PackCanHold.pack(rec)
	var want_a: float = 4.0 * (3.63 - 3.6) / float(rec["specs"]["internal_r_ohm"])
	out.append(_t("typed 3.6 V: that is the low limit, and the current follows", _near(r["voltage_a"], want_a)
		and _near(r["steady_a"], want_a), [r["voltage_a"], want_a]))
	var card := BatteryCard.for_pack(rec)
	var line := "At its printed %s A a cell in this pack falls under 3.6 V before 80%% of the pack is used. Estimate: still air, no prop wind counted." % _one(r["printed_a"])
	out.append(_t("typed 3.6 V: the card says it", card.check_label.text == line, card.check_label.text))
	card.free()
	return out


const STOP_WORDS := {"printed": "The printed rating limits full throttle.", "motors": "The motors limit full throttle.",
	"esc": "The ESC limits full throttle."}
const STOPS := {"tiny_whoop": "printed", "toothpick": "esc", "sub250_35": "printed", "cinewhoop_3": "motors",
	"four_inch": "esc", "five_inch": "motors", "six_inch": "printed", "seven_lr": "printed", "cinelifter": "printed",
	"mapper": "printed", "x_class": "printed", "heavy_lift_x4": "motors", "heavy_lift_x8": "printed"}


## "ok", "lands" or "over", and the word for what ends it.
static func _own_state(o: Dictionary, a: float) -> Array:
	if a > float(o["heat_a"]) or a > float(o["voltage_a"]):
		var heat_s: float = _own_heat_s(o, a) if a > float(o["heat_a"]) else INF
		var volt_s: float = _own_volt_s(o, a) if a > float(o["voltage_a"]) else INF
		if heat_s <= volt_s:
			return ["lands" if heat_s >= 0.8 * float(o["charge"]) / a else "over", "Heat", "about %s to 60 °C" % _dur(heat_s)]
		return ["over", "Low voltage", "a cell reaches %.1f V in about %s" % [FLOOR[o["chem"]], _dur(volt_s)]]
	if a > float(o["printed_a"]) * 1.005:
		return ["over", "The printed rating", "over its printed %s A" % _one(o["printed_a"])]
	return ["ok", "", ""]


static func _own_short(o: Dictionary, seconds: float) -> float:
	var low := 0.0
	var high := float(o["full_a"])
	for _i in 60:
		var mid := (low + high) * 0.5
		if _own_hold_s(o, mid) >= seconds:
			low = mid
		else:
			high = mid
	return low


static func _power_tab(catalog: PartsCatalog, class_id: String, b: Build, label: String) -> TestResult:
	var p := catalog.get_part(String(b.battery["part_id"]))
	var o := _own_pack(p)
	var top := _own_top(p, false)
	var est := " (estimate)" if top.is_empty() else ""
	var want: Array = _strip_words(o, (p["provenance"]["c_rating"] as Dictionary)["tag"], top)
	# What each row draws, from the drone's own calls.
	var cruise := b.flight_current_at_a(12.0 + b.field_wind_mps, 1.0, float(b.peak_thrust()["throttle"]))
	var amps := [["Hover", b.hover_current_a(b.hover_throttle())], ["Cruise", cruise],
		["Full throttle", b.fresh_draw_at_a(b.max_throttle_fraction())]]
	var flight_tail := ""
	var full_tail := ""
	var flips_any := false
	for row in amps:
		var a: float = row[1]
		var mine := _own_state(o, a)
		var flips: bool = not top.is_empty() and _own_state(top, a)[0] != "ok"
		flips_any = flips_any or flips
		var verdict := "The pack can hold this%s." % est
		var word := ""
		if mine[0] == "lands":
			var land_c: float = 25.0 + _own_rise(o, a, 0.8 * float(o["charge"]) / a)
			verdict = "Close to its 60 °C limit: about %.0f °C when you land with 20%% left." % land_c if 60.0 - land_c <= 5.0 \
				else "Warm: about %.0f °C when you land with 20%% left, under its 60 °C limit." % land_c
			if flips and _own_state(top, a)[0] != "lands":
				verdict += " " + _may(top)
		elif mine[0] == "over":
			word = mine[1]
			verdict = "More than it can hold: %s." % mine[2]
		elif flips:
			verdict = _may(top)
		var share := "%.0f" % (100.0 * a / o["steady_a"])
		if not top.is_empty() and o["by"] == "printed rating" and top["by"] != "printed rating":
			share += " to %.0f" % (100.0 * a / top["steady_a"])
		if word != "":
			if row[0] == "Full throttle":
				full_tail = " %s limits how long full throttle lasts." % word
			elif flight_tail == "":
				flight_tail = " %s limits normal flight." % word
		want.append_array([row[0], "%d" % roundi(a), "A", "estimate",
			"%.0f%% of the printed rating, %s%% of what it can hold. %s" % [100.0 * a / o["printed_a"], share, verdict]])
	var firm: Array = []
	var may: Array = []
	var instead: Array = []
	var words: Array = []
	for t in [10, 30]:
		var most := _own_short(o, t)
		var at_print: bool = most >= float(o["printed_a"])
		# A figure that is the printed rating reads as the rating does; the rest are whole amps.
		want.append_array(["Most for %d s" % t, _one(o["printed_a"]) if at_print else "%d" % roundi(most), "A", "estimate"])
		if not at_print:
			continue
		if top.is_empty() or _own_short(top, t) >= float(top["printed_a"]):
			firm.append("%d s" % t)
			continue
		may.append("%d s" % t)
		instead.append("%d A for %d s" % [roundi(_own_short(top, t)), t])
		var by_heat: bool = _own_heat_s(top, _own_short(top, t) * 1.01) < _own_volt_s(top, _own_short(top, t) * 1.01)
		var word := "Heat" if by_heat else ("Low voltage" if words.is_empty() else "low voltage")
		if not word in words:
			words.append(word)
	var notes: Array = []
	if not firm.is_empty():
		notes.append("For %s the most is its printed %s A; %sheat is not the limit." % [
			" and ".join(PackedStringArray(firm)), _one(o["printed_a"]), "by estimate, " if top.is_empty() else ""])
	if not may.is_empty():
		notes.append("For %s the most is its printed %s A. %s may be the limit: at %s mΩ it would hold %s." % [
			" and ".join(PackedStringArray(may)), _one(o["printed_a"]), " or ".join(PackedStringArray(words)), _mohm(top["r"]),
			" and ".join(PackedStringArray(instead))])
	if not notes.is_empty():
		want.append(" ".join(PackedStringArray(notes)))
	var tail := flight_tail if flight_tail != "" else full_tail
	if tail == "":
		tail = " " + _may(top) if flips_any else " The pack can hold all three%s." % est
	want.append(STOP_WORDS[STOPS[class_id]] + tail)
	want.append("Counted from 25 °C in still air, no prop wind counted; the temperature is the pack's average. Resistance, heat capacity, cooling and the voltage curve are estimates.")
	return _same_words("%s Power tab: every visible line" % label, _view_lines(b), want)


## The warning's words, on a drone built to be far over: the X-Class on its own pack at three times the resistance.
static func _warned_drone(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var b := DesignSession.default_for_class("x_class").build(catalog)
	b.battery = b.battery.duplicate(true)
	b.battery["specs"]["internal_r_ohm"] = float(b.battery["specs"]["internal_r_ohm"]) * 3.0
	var o := _own_pack(b.battery)
	var hover := b.hover_current_a(b.hover_throttle())
	var cruise := b.flight_current_at_a(12.0, 1.0, float(b.peak_thrust()["throttle"]))
	var mine: Array = b.warnings().filter(func(one: BuildWarning) -> bool: return one.id == &"pack_cant_hold")
	out.append(_t("test drone: hover is over the steady figure", hover > o["steady_a"] and hover >= cruise, [hover, cruise, o["steady_a"]]))
	out.append(_t("test drone: one warning", mine.size() == 1, mine.size()))
	if mine.size() != 1:
		return out
	var w: BuildWarning = mine[0]
	var want := "Hover draws about %d A, more than the %d A the %s can hold: about %s to 60 °C. Still air, no prop wind counted." % [
		roundi(hover), roundi(o["steady_a"]), b.battery["name"], _dur(_own_heat_s(o, hover))]
	out.append(_t("test drone: the warning's words", w.message == want, [w.message, want]))
	out.append(_t("test drone: it warns, on the battery, and does not block", w.severity == BuildWarning.Severity.LIMITING
		and WarningRows.item_of(w.id, w.values) == &"battery" and b.can_hover()))
	return out


## Only cruise is over, and only because of the wind: calm, nothing is warned.
static func _cruise_warned(catalog: PartsCatalog) -> Array:
	var b := DesignSession.default_for_class("mapper").build(catalog)
	var calm: int = b.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold").size()
	b.field_wind_mps = 15.0
	var o := _own_pack(b.battery)
	var hover := b.hover_current_a(b.hover_throttle())
	var cruise := b.flight_current_at_a(27.0, 1.0, float(b.peak_thrust()["throttle"]))
	var mine: Array = b.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold")
	var out: Array = [_t("mapper: nothing warned calm; in 15 m/s wind cruise is over and hover lands",
		calm == 0 and _own_state(o, cruise)[0] == "over" and _own_state(o, hover)[0] == "lands", [calm, hover, cruise]),
		_t("mapper in wind: one warning", mine.size() == 1, mine.size())]
	if mine.size() != 1:
		return out
	var want := "Cruise draws about %d A, more than the %d A the %s can hold: %s. Still air, no prop wind counted." % [
		roundi(cruise), roundi(o["steady_a"]), b.battery["name"], _own_state(o, cruise)[2]]
	out.append(_t("mapper in wind: the cruise warning's words", mine[0].message == want, [mine[0].message, want]))
	var tag := String(WarningPins.of_warning(mine[0], b)["tag"])
	out.append(_t("mapper in wind: the pin shows what is drawn, not the limit", tag == "Pack over its limit%s%d A" % [
		WarningPins.SEP, roundi(cruise)], tag))
	return out


## Either side of the landing: a draw that is on 60 °C just before, and just after, 80% of the charge is flown.
static func _landing_edge(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var p := catalog.get_part("mapper_battery_4s_10000_liion")
	var o := _own_pack(p)
	var low := float(o["heat_a"])
	var high := low * 2.0
	for _i in 60:
		var mid := (low + high) * 0.5
		if _own_heat_s(o, mid) >= 0.8 * float(o["charge"]) / mid:
			low = mid
		else:
			high = mid
	var r := PackCanHold.pack(p)
	var under := PackCanHold.hold(r, low * 0.999)
	var over := PackCanHold.hold(r, low * 1.001)
	out.append(_t("landing edge: just under it, the pack lands in time, close to 60 °C", not under["within"] and under["lands"]
		and float(under["land_c"]) < 60.0 and float(under["land_c"]) > 59.5, under))
	out.append(_t("landing edge: just over it, it does not", not over["within"] and not over["lands"] and float(over["land_c"]) > 60.0, over))
	return out


static func _warnings(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var warned: Array = []
	for class_id in DroneClass.ids():
		if PartsCatalog.is_custom(class_id):
			continue
		var b := DesignSession.default_for_class(class_id).build(catalog)
		var mine: Array = b.warnings().filter(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold")
		var o := _own_pack(b.battery)
		var hover := b.hover_current_a(b.hover_throttle())
		var cruise := b.flight_current_at_a(12.0, 1.0, float(b.peak_thrust()["throttle"]))
		# Over = heat or a cell's low voltage arrives before 80% of the charge is flown.
		var over := false
		for a in [hover, cruise]:
			if a > float(o["heat_a"]) and _own_heat_s(o, a) < 0.8 * float(o["charge"]) / a or a > float(o["voltage_a"]) \
					or a > float(o["printed_a"]) * 1.005:
				over = true
		out.append(_t("%s: warned exactly when hover or cruise is over" % class_id, (mine.size() == 1) == over and mine.size() <= 1,
			[mine.size(), hover, cruise, o["steady_a"]]))
		if mine.size() == 1:
			warned.append(class_id)
	# The mapper hovers on 17 A and its pack holds 16.3 A to empty, but it lands at 80% used, at about 59 °C.
	out.append(_t("no stock drone overheats its pack before landing", warned.is_empty(), warned))
	out.append_array(_landing_edge(catalog))
	out.append_array(_warned_drone(catalog))
	out.append_array(_cruise_warned(catalog))
	# Full throttle far over the steady figure is not a warning.
	var five := DesignSession.default_for_class("five_inch").build(catalog)
	var d := PackCanHold.drone(five)
	out.append(_t("five inch: full throttle is over, with a time, and unwarned", not d["states"]["full"]["hold"]["within"]
		and not five.warnings().any(func(w: BuildWarning) -> bool: return w.id == &"pack_cant_hold"), d["states"]["full"]))
	out.append(_t("the throttle cap still comes from the printed rating", _near(five.pack_max_amps(), 112.5)))
	return out
