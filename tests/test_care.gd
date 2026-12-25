class_name TestCare
extends RefCounted
## Frame item 21, the backend (`CareLog`): flight and crash history saved with the design, each crash linked to the crash model, the
## sourced inspection list, the replace rule and the spares list ranked by crash margin. On the stock 5", against the crash cases' own
## figures: a 5 m/s nose hit is F = m v^2 / d = 0.50748 x 25 / 0.021799 = 582.0 N (tests/test_crash_cases.gd), and the record's first
## part and margin must be `CrashReport.of`'s row 0 for that hit, worked here by the crash cases' calls, not CareLog's.
## A bad frame (arm plates cut to 1 mm) must read "break first" at the same hit. Planted errors must each turn a case red.

const PLANTS := ["first_by_last", "speed_ignored", "crash_not_saved", "unknown_speed_guessed", "spares_unranked", "fatigue_count",
	"interval_invented", "check_no_source", "spares_count_one", "speed_clamped", "file_drops_care"]
const CASES := 17


static func _near(a: float, b: float, rel := 1.0e-6) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b)) + 1.0e-12


## The crash cases' own report for a hit on `session` (TestCrashCases' calls, written out here).
static func _model(session: DesignSession, catalog: PartsCatalog, id: String, v: float) -> Dictionary:
	var b := session.build(catalog)
	var mats := FrameMaterials.load_default()
	var doc := FittedFrame.arm_document(b.frame) if session.frame_document() == null else session.frame_document()
	var ctx := CrashCases.context(b)
	return CrashReport.of(doc, mats, ctx, CrashCases.evaluate(id, ctx, PushCases.plate_arms(doc, mats), doc, v))


static func _thin(session: DesignSession) -> void:
	var b := session.frame_document()
	if b == null:
		b = FittedFrame.arm_document(session.build(PartsCatalog.load_default()).frame)
	var d := b.to_dictionary()
	for p in d["plates"]:
		if str(p.get("role", "")) == AirframeDocument.ROLE_ARM:
			p["thickness_mm"] = 1.0
	session.adopt_frame_document(d, false)


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	var b := s.build(catalog)
	# 1. the hit itself, by hand: 582.0 N
	var m := float(CrashCases.context(b)["mass_kg"])
	var hand := m * 25.0 / (0.410 * 3.5 * 3.5 / 230.4)
	var rep := _model(s, catalog, CrashCases.NOSE, 5.0)
	out.append({"label": "stock 5\": the 5 m/s nose hit is m v^2 / d = 582.0 N by hand, as the crash model has it",
		"ok": _near(hand, 582.0, 1.0e-4) and _near(float(rep["case"]["total_n"]), hand), "got": "%s %s" % [hand, rep["case"]["total_n"]]})
	# 2. the record names the model's first part and its margin
	var rec := CareLog.make_crash(s, catalog, "2026-12-20", CrashCases.NOSE, "a fence post", 5.0, ["front left arm"], "replaced", "")
	var row0: Dictionary = rep["rows"][0]
	var p := CareLog.prediction(s, catalog, CrashCases.NOSE, 5.0)
	out.append({"label": "5 m/s nose crash record: first part and margin are the crash report's row 0 (%s, %s x)" % [row0["part"], PushCases.times_number(float(row0["times"]))],
		"ok": bool(p["known"]) and str(p["part"]) == str(row0["part"]) and _near(float(p["times"]), float(row0["times"])) and not bool(p["breaks"])
			and str(rec.get("predicted_at_entry", {}).get("part", "")) == str(row0["part"]), "got": "%s %s %s" % [p["part"], p["times"], rec.get("predicted_at_entry")]})
	# 3. the figure pinned (read once from the crash report, 2026-12-25: the front arms at a slot 4 mm beyond the grip, 1.142 x; the
	# "about 3.6 times" in test_crash_cases' _fail_and_replace comment is stale, that test only asserts a Pass). A moved model is a changed
	# hand sheet, not a silent pass.
	out.append({"label": "the 5 m/s margin is pinned: front arms, 1.142 x, nothing breaks", "ok": absf(float(p["times"]) - 1.142) < 0.0005 and str(p["part"]).begins_with("front left and front right arms")
		and CareLog.prediction_text(p).contains("nothing to break"), "got": str(p["times"])})
	# 4. 20 m/s: 16 times the push, the first part breaks
	var p20 := CareLog.prediction(s, catalog, CrashCases.NOSE, 20.0)
	var rep20 := _model(s, catalog, CrashCases.NOSE, 20.0)
	out.append({"label": "20 m/s nose crash: the model's first part breaks, at the crash report's figure", "ok": bool(p20["breaks"]) and _near(float(p20["times"]), float(rep20["rows"][0]["times"]))
		and CareLog.prediction_text(p20).contains("to break first"), "got": "%s %s" % [p20["part"], p20["times"]]})
	# 5. unknown speed and unknown direction are grey with the reason, never a guess
	var pu := CareLog.prediction(s, catalog, CrashCases.NOSE, -1.0)
	var pc := CareLog.prediction(s, catalog, CareLog.UNKNOWN_CASE, 5.0)
	out.append({"label": "no speed or no direction: grey with its reason, no figure", "ok": not bool(pu["known"]) and str(pu["reason"]) == CareLog.NO_SPEED and is_nan(float(pu["times"]))
		and not bool(pc["known"]) and str(pc["reason"]) == CareLog.NO_CASE, "got": "%s | %s" % [pu["reason"], pc["reason"]]})
	# 6. a speed past the box is worked out as given (warned, never clamped)
	var p150 := CareLog.prediction(s, catalog, CrashCases.NOSE, 150.0)
	var p100 := CareLog.prediction(s, catalog, CrashCases.NOSE, 100.0)
	out.append({"label": "150 m/s is worked out at 150 (below the 100 m/s figure), with the range warning", "ok": bool(p150["known"]) and float(p150["times"]) < float(p100["times"])
		and str(p150["warnings"]).contains("outside"), "got": "%s %s %s" % [p150["times"], p100["times"], p150["warnings"]]})
	# 7. bad frame: 1 mm arm plates break first at the same 5 m/s hit
	var bad := DesignSession.default_for_class("five_inch")
	_thin(bad)
	var pb := CareLog.prediction(bad, catalog, CrashCases.NOSE, 5.0)
	var repb := _model(bad, catalog, CrashCases.NOSE, 5.0)
	out.append({"label": "bad frame (1 mm arms): the 5 m/s nose crash reads 'break first', at the crash report's figure", "ok": bool(pb["known"]) and bool(pb["breaks"])
		and _near(float(pb["times"]), float(repb["rows"][0]["times"])), "got": "%s %s" % [pb["part"], pb["times"]]})
	# 8. a record keeps its prediction; an edited design says it moved
	var sb := DesignSession.default_for_class("five_inch")
	sb.add_care_record("crashes", CareLog.make_crash(sb, catalog, "2026-12-20", CrashCases.NOSE, "post", 5.0, [], "", "", "c1"))
	var saved: Array = sb.care()["crashes"]
	if saved.is_empty():
		out.append({"label": "a recorded crash keeps its figure; after the arms are thinned it says the prediction changed", "ok": false, "got": "no crash kept"})
	else:
		var before := CareLog.crash_view(sb, catalog, saved[0])
		_thin(sb)
		var after := CareLog.crash_view(sb, catalog, sb.care()["crashes"][0])
		out.append({"label": "a recorded crash keeps its figure; after the arms are thinned it says the prediction changed", "ok": not bool(before["changed"]) and bool(after["changed"]),
			"got": "%s %s" % [before["changed"], after["changed"]]})
	# 9. history saved in the session and through the design file
	var sh := DesignSession.default_for_class("five_inch")
	sh.add_care_record("flights", CareLog.make_flight("2026-12-21", 4.5, "park", "f1"))
	sh.add_care_record("crashes", CareLog.make_crash(sh, catalog, "2026-12-21", CrashCases.SIDE_HIT, "tree", -1.0, ["props"], "not yet", "", "c2"))
	var dict: Dictionary = JSON.parse_string(JSON.stringify(DesignFile.to_dict(sh, "care test")))
	var back := DesignFile.from_dict(dict, catalog)
	var c: Dictionary = (back["session"] as DesignSession).care() if bool(back["ok"]) else {"flights": [], "crashes": []}
	var kept := (c["flights"] as Array).size() == 1 and (c["crashes"] as Array).size() == 1
	out.append({"label": "one flight and one crash survive the design file, the unknown speed still unknown", "ok": kept
		and float(c["crashes"][0]["speed_ms"]) < 0.0 and float(c["flights"][0]["duration_min"]) == 4.5 and str(c["crashes"][0]["damaged"]) == str(["props"]), "got": str(c)})
	# 10. malformed records are dropped
	var n := CareLog.normalise({"flights": [{"date": "yesterday"}, {"date": "2026-12-01", "duration_min": -3}], "crashes": [{"date": "2026-13-01"}, {"date": "2026-12-02", "case": "bogus", "speed_ms": "x"}]})
	out.append({"label": "a bad date is dropped; a bad case, a negative duration and a bad speed become unknown", "ok": (n["flights"] as Array).size() == 1 and float(n["flights"][0]["duration_min"]) < 0.0
		and (n["crashes"] as Array).size() == 1 and str(n["crashes"][0]["case"]) == "" and float(n["crashes"][0]["speed_ms"]) < 0.0, "got": str(n)})
	# 11. inspection list: every check sourced with a page; the screw re-check present (the stock 5" clamps carbon)
	var ins := CareLog.inspection(s, catalog)
	var unsourced := ins.filter(func(x: Dictionary) -> bool: return str(x["source"]) == "" or not str(x["source"]).contains("http") or str(x["tag"]) != SourceTag.SOURCED)
	var ids := ins.map(func(x: Dictionary) -> String: return str(x["id"]))
	out.append({"label": "inspection: %d checks, each with its source and URL; arms, tap, screws, standoffs, props, motors" % ins.size(), "ok": unsourced.is_empty()
		and ids.has("arm_visual") and ids.has("arm_tap") and ids.has("screws") and ids.has("standoffs") and ids.has("props") and ids.has("motors"), "got": str(ids)})
	# 12. schedule: before each flight (107.15) and after every crash sourced; the flight interval grey
	var sch := CareLog.schedule()
	var nflights: Dictionary = sch.filter(func(x: Dictionary) -> bool: return str(x["id"]) == "every_n_flights")[0]
	var bf: Dictionary = sch.filter(func(x: Dictionary) -> bool: return str(x["id"]) == "before_flight")[0]
	out.append({"label": "schedule: before each flight sourced to 14 CFR 107.15; no interval in flights (grey)", "ok": str(nflights["grey"]).begins_with("not calculated") and str(nflights["source"]) == ""
		and str(bf["source"]).contains("107.15") and str(bf["grey"]) == "", "got": str(sch)})
	# 13. replace rule: sourced criteria, no field repair of carbon, fatigue grey
	var ra := CareLog.replace_arm()
	out.append({"label": "replace an arm on sourced visible damage; AC 43.13-1B par. 3-2 no carbon repair; no fatigue count", "ok": str(ra["criteria_source"]).contains("10.1.1")
		and str(ra["no_repair"]).contains("carbon fiber") and str(ra["no_repair"]).contains("page 3-1") and bool(ra["fatigue_grey"]) and str(ra["fatigue"]).begins_with("not calculated")
		and not str(ra["fatigue"]).contains("10"), "got": str(ra)})
	# 14. spares: counts are the build sheet's
	var sp := CareLog.spares(s, catalog, 5.0)
	var sheet := BuildSheet.compose(s.frame_document() if s.frame_document() != null else FittedFrame.arm_document(b.frame), {}, HardwareStrength.motor_screw_spec(b))
	var want := 0
	for r in sheet["plates"]:
		want += int(r["quantity"])
	for r in sheet["screws"]:
		want += int(r["count"])
	for r in sheet["standoffs"]:
		want += int(r["count"])
	var got := 0
	var arms_count := 0
	for r in sp["rows"]:
		if str(r["part"]) != "props":
			got += int(r["count"])
		if str(r["kind"]) == "arm":
			arms_count += int(r["count"])
	out.append({"label": "spares: %d parts, the build sheet's counts (arms %d)" % [got, arms_count], "ok": bool(sp["ok"]) and got == want and arms_count == 4, "got": "%d %d %d" % [got, want, arms_count]})
	# 15. spares ranked by the crash margin: each kind's lowest figure over every case, worked here from the crash cases
	var low := {}
	for id in CrashCases.IDS:
		var rr := _model(s, catalog, id, 5.0)
		for r in rr["rows"]:
			if str(r["state"]) == "ok" and (not low.has(str(r["kind"])) or float(r["times"]) < float(low[str(r["kind"])])):
				low[str(r["kind"])] = float(r["times"])
	var wrong: Array = []
	var last := -INF
	var seen_grey := false
	for r in sp["rows"]:
		var t := float(r["times"])
		if is_nan(t):
			seen_grey = true
			if low.has(str(r["kind"])):
				wrong.append("grey but modelled: %s" % r["part"])
			continue
		if seen_grey or t < last or not _near(t, float(low.get(str(r["kind"]), NAN))):
			wrong.append("%s %s" % [r["part"], t])
		last = t
	var first_spare: Dictionary = sp["rows"][0]
	out.append({"label": "spares rank: lowest crash margin first (%s, %s x), each the lowest over every crash case; props grey" % [first_spare["part"], PushCases.times_number(float(first_spare["times"]))],
		"ok": wrong.is_empty() and seen_grey, "got": str(wrong)})
	# 16. the rank speed: the hardest recorded crash, else the preset
	var rs0 := CareLog.rank_speed({"crashes": []})
	var rs1 := CareLog.rank_speed(CareLog.normalise({"crashes": [{"date": "2026-12-01", "speed_ms": 7.0}, {"date": "2026-12-02", "speed_ms": -1}, {"date": "2026-12-03", "speed_ms": 3.0}]}))
	out.append({"label": "spares ranked at the hardest recorded crash (7 m/s), else the 5 m/s preset, said so", "ok": float(rs0["speed_ms"]) == 5.0 and str(rs0["note"]).contains("not a measured")
		and float(rs1["speed_ms"]) == 7.0, "got": "%s %s" % [rs0, rs1]})
	# 17. sim flights: a library with no logs gives none, and the frame filter reads the fingerprint's first part
	var lib := FlightLogLibrary.load_from("user://__care_no_logs__")
	out.append({"label": "sim flights: none from an empty log folder; nothing without a frame id", "ok": CareLog.sim_flights(lib, str(b.frame.get("part_id", ""))).is_empty() and CareLog.sim_flights(lib, "").is_empty(), "got": ""})
	return out


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var base := cases(catalog)
	out.append(TestResult.new("care: %d cases ran (expected %d)" % [base.size(), CASES], base.size() == CASES, ""))
	for c in base:
		out.append(TestResult.new("care: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	for plant in PLANTS:
		CareLog.plant = plant
		var broken: Array = []
		for c in cases(catalog):
			if not bool(c["ok"]):
				broken.append(str(c["label"]))
		CareLog.plant = ""
		out.append(TestResult.new("care: planted '%s' is caught (%d cases fail)" % [plant, broken.size()], not broken.is_empty(),
			" | ".join(PackedStringArray(broken.map(func(l: String) -> String: return l.left(50))))))
	var again := cases(catalog).filter(func(c: Dictionary) -> bool: return not bool(c["ok"]))
	out.append(TestResult.new("care: after the planted runs every case passes again", again.is_empty(), str(again.map(func(c: Dictionary) -> String: return str(c["label"]).left(50)))))
	return out
