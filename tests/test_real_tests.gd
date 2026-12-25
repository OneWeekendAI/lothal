class_name TestRealTests
extends RefCounted
## Frame item 20, the back end (RealTests): bench and flight records saved in the design file and compared with the prediction each
## checks. Hand figures on the stock 5" for two kinds, worked here from the inputs and NOT from RealTests:
##
## Tip stiffness, 100 g hung (1 g scale), dial gauge 0.01 mm. Prediction: the arm model's own k (FrameMode, called independently here)
##   46.432 N/mm at 45 deg to the weave, and the along-weave figure 46.432 x E(0)/E(45) = 46.432 x 70/49 = 66.332 N/mm (the weave
##   direction of the stock 5" is not given, so the prediction is that range).
##   Drop 0.030 mm: k = 0.100 x 9.80665 / 0.030 = 32.689 N/mm; band = 0.5/100 + 0.01/0.030 = 0.005 + 0.3333 = 33.83 %;
##   interval 21.63 .. 43.75 N/mm misses 46.43 .. 66.33, so DISAGREES; difference (32.689 - 46.432) / 46.432 = -29.60 %.
##   Drop 0.020 mm: k = 49.033 N/mm; band = 0.005 + 0.5 = 50.5 %; inside the range, AGREES (+5.60 %).
##   Steel rule 0.5 mm, a drop read as 0.5 mm: band = 0.005 + 1.0 = 100.5 %, so NOT COMPARABLE (cannot tell it from zero).
##   Hang needed for a ten-step drop on the 0.01 mm gauge, at the stiffest end: 10 x 0.01 x 66.332 / 9.80665 x 1000 = 676.4 g.
## Frame mass, 1 g scale. Prediction: the catalogue's 110 g (Build.frame_mass_g).
##   118 g: band 0.5/118 = 0.424 %; difference +7.27 %, DISAGREES by 7.27 %. 110 g: difference 0, AGREES.
##
## Planted errors (RealTests.plant): each must break at least one case, and the count of cases run is asserted.

const CASES := 27
const PLANTS := ["measured_overwrites", "stiffness_in_n_per_m", "deflection_as_m", "band_from_nowhere", "record_not_kept",
	"records_not_saved", "tap_links_stiffness", "units_unchecked", "verdict_ignores_band", "design_change_ignored", "coarse_gauge_judged",
	"tap_band_peak_term", "off_by_from_point",
	"stale_value_only", "revision_ignored", "unstamped_judged", "no_unit_hint"]
const DATE := "2026-12-25"


static func _near(a: float, b: float, rel := 1.0e-4) -> bool:
	return is_finite(a) and is_finite(b) and absf(a - b) <= rel * maxf(absf(b), 1.0e-12)


static func _stiff(build: Build, drop_mm: float, step_mm := 0.01, method := "dial_gauge") -> Dictionary:
	return RealTests.make(RealTests.KIND_TIP_STIFFNESS, DATE, "bench, 21 C, body plates clamped", method,
		{"hang_mass": 100.0, "mass_step": 1.0, "deflection": drop_mm, "deflection_step": step_mm}, build, "stiff-%s" % drop_mm)


static func _mass(build: Build, grams: float) -> Dictionary:
	return RealTests.make(RealTests.KIND_FRAME_MASS, DATE, "bare frame", "scale", {"mass": grams, "scale_step": 1.0}, build, "mass-%s" % grams)


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	var b := s.build(catalog)
	var mode := FrameMode.for_frame(b.frame, b.arm_m, VibrationModel.tip_mass_kg_for(b))
	var k45 := float(mode["k_tip_n_per_m"]) / 1000.0
	var hz := float(mode["hz"])
	# 1. the arm model's own figure, pinned (a moved model is a changed hand sheet, not a silent pass)
	out.append({"label": "stock 5\": the arm model's tip stiffness is 46.432 N/mm (45 deg)", "ok": _near(k45, 46.432357, 1.0e-6), "got": str(k45)})
	var p := RealTests.prediction(RealTests.KIND_TIP_STIFFNESS, b)
	out.append({"label": "tip stiffness prediction is the arm model's k in N/mm, ranged up to along the weave (x 70/49)",
		"ok": bool(p["known"]) and _near(float(p["value"]), k45) and _near(float(p["low"]), k45) and _near(float(p["high"]), k45 * 70.0 / 49.0)
			and str(p["unit"]) == "N/mm", "got": "%s %s..%s %s" % [p["value"], p["low"], p["high"], p["unit"]]})
	var pt := RealTests.prediction(RealTests.KIND_TAP_FREQUENCY, b)
	out.append({"label": "tap test is linked to the arm's bending frequency, not its stiffness",
		"ok": _near(float(pt["value"]), hz) and _near(float(pt["high"]), hz * sqrt(70.0 / 49.0)) and str(pt["unit"]) == "Hz", "got": str(pt["value"])})
	var pm := RealTests.prediction(RealTests.KIND_FRAME_MASS, b)
	out.append({"label": "frame mass prediction is the build's frame mass (110 g)", "ok": _near(float(pm["value"]), 110.0) and _near(b.frame_mass_g(), 110.0),
		"got": str(pm["value"])})
	# 5-7. tip stiffness, hand figures
	var c30 := RealTests.compare(_stiff(b, 0.030), b)
	var m30: Dictionary = c30["measured"]
	out.append({"label": "100 g, 0.030 mm drop: measured 32.689 N/mm, band 33.83 % (half the 1 g step + one 0.01 mm step)",
		"ok": _near(float(m30["value"]), 32.68883) and _near(float(c30["band"]), 0.338333) and str(m30["unit"]) == "N/mm", "got": "%s %s" % [m30["value"], c30["band"]]})
	out.append({"label": "0.030 mm: disagrees, -29.60 %, and the text shows both figures",
		"ok": str(c30["verdict"]) == RealTests.DISAGREES and _near(float(c30["diff"]), (32.68883 - 46.432357) / 46.432357)
			and str(c30["text"]).contains("32.7") and str(c30["text"]).contains("46.4") and str(c30["text"]).contains("29.6"), "got": "%s %s %s" % [c30["verdict"], c30["diff"], c30["text"]]})
	var c20 := RealTests.compare(_stiff(b, 0.020), b)
	out.append({"label": "0.020 mm: 49.033 N/mm, band 50.5 %, agrees (+5.60 %)",
		"ok": str(c20["verdict"]) == RealTests.AGREES and _near(float(c20["measured"]["value"]), 49.03325) and _near(float(c20["band"]), 0.505)
			and _near(float(c20["diff"]), 49.03325 / 46.432357 - 1.0), "got": "%s %s %s" % [c20["verdict"], c20["measured"]["value"], c20["band"]]})
	# Above the range: 100 g on a 0.0001 mm gauge, drop 0.0098066 mm, k = 0.1 x 9.80665 / 0.0098066 = 100.0 N/mm; band 0.5 % + 1.02 %;
	# 98.5..101.5 misses 46.43..66.33 from above, so it is off by (100.0 - 66.332) / 66.332 = 50.76 % from the NEARER end (the
	# along-weave top), not 115.4 % from the 45 deg figure.
	var cup := RealTests.compare(_stiff(b, 0.0098066, 0.0001), b)
	out.append({"label": "100 N/mm measured, above the range: disagrees by 50.8 % from its 66.3 N/mm top, not 115 % from 46.4",
		"ok": str(cup["verdict"]) == RealTests.DISAGREES and _near(float(cup["off_by"]), 100.0 / 66.332 - 1.0, 1.0e-3)
			and str(cup["text"]).begins_with("Disagrees by 50.8 %") and str(cup["text"]).contains("66.3"), "got": "%s %s" % [cup["off_by"], cup["text"]]})
	var crule := RealTests.compare(_stiff(b, 0.5, 0.5, "ruler"), b)
	out.append({"label": "steel rule, 0.5 mm read with a 0.5 mm step: band 100.5 %, not comparable", "ok": str(crule["verdict"]) == RealTests.NOT_COMPARABLE
		and _near(float(crule["band"]), 1.005) and str(crule["text"]).contains("finer"), "got": "%s %s" % [crule["verdict"], crule["band"]]})
	out.append({"label": "guide: 676.4 g to hang for a ten-step drop on a 0.01 mm gauge", "ok": _near(RealTests.hang_needed_g(b, 0.01), 0.1 * k45 * 70.0 / 49.0 / 9.80665 * 1000.0)
		and _near(RealTests.hang_needed_g(b, 0.01), 676.4, 1.0e-3), "got": str(RealTests.hang_needed_g(b, 0.01))})
	# 10-11. frame mass, hand figures
	var c118 := RealTests.compare(_mass(b, 118.0), b)
	out.append({"label": "118 g on a 1 g scale: band 0.424 %, disagrees by 7.27 %", "ok": str(c118["verdict"]) == RealTests.DISAGREES
		and _near(float(c118["band"]), 0.5 / 118.0) and _near(float(c118["diff"]), 8.0 / 110.0) and str(c118["text"]).contains("7.27"),
		"got": "%s %s %s" % [c118["verdict"], c118["band"], c118["diff"]]})
	var c110 := RealTests.compare(_mass(b, 110.0), b)
	out.append({"label": "110 g: agrees, difference 0", "ok": str(c110["verdict"]) == RealTests.AGREES and absf(float(c110["diff"])) < 1.0e-12, "got": str(c110["verdict"])})
	# 12. a measurement never replaces the prediction: with a 118 g record saved, the build and the prediction stay 110 g
	s.add_real_test(_mass(b, 118.0))
	var b2 := s.build(catalog)
	var c2 := RealTests.compare(s.real_tests()[0] if not s.real_tests().is_empty() else {}, b2)
	out.append({"label": "with a 118 g record saved the model still predicts 110 g, and both are shown", "ok": _near(b2.frame_mass_g(), 110.0)
		and bool(c2["predicted"]["known"]) and _near(float(c2["predicted"]["value"]), 110.0) and _near(float(c2["measured"]["value"]), 118.0), "got": "%s / %s" % [b2.frame_mass_g(), c2["predicted"]["value"]]})
	# 13. the session keeps the record
	s.add_real_test(_stiff(b, 0.030))
	out.append({"label": "the session keeps both records", "ok": s.real_tests().size() == 2, "got": str(s.real_tests().size())})
	# 14. saved and reopened through the design file's text, the records and their verdicts come back
	var text := JSON.stringify(DesignFile.to_dict(s, "item 20"))
	var back := DesignFile.from_dict(JSON.parse_string(text), catalog)
	var reopened: Array = (back["session"] as DesignSession).real_tests() if bool(back.get("ok", false)) else []
	var same := reopened.size() == 2
	if same:
		for i in 2:
			var a := RealTests.compare(s.real_tests()[i], b2)
			var z := RealTests.compare(reopened[i], (back["session"] as DesignSession).build(catalog))
			same = same and str(a["verdict"]) == str(z["verdict"]) and _near(float(a["diff"]), float(z["diff"]), 1.0e-12) and str(reopened[i]["date"]) == DATE
	out.append({"label": "save and reopen: both records, dates and verdicts come back", "ok": same, "got": str(reopened.size())})
	# 15. a file with no records opens with none (older files)
	var plain := DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(DesignSession.default_for_class("five_inch")))), catalog)
	out.append({"label": "a file without records opens with none", "ok": bool(plain["ok"]) and (plain["session"] as DesignSession).real_tests().is_empty()
		and not DesignFile.to_dict(DesignSession.default_for_class("five_inch")).has("real_tests"), "got": ""})
	# 16. a wrong unit is warned about and not converted
	var bad := _stiff(b, 0.030)
	bad["inputs"]["deflection"] = {"value": 30.0, "unit": "um"}
	var cbad := RealTests.compare(bad, b)
	out.append({"label": "a tip drop saved in um is not comparable, says the unit, and is not converted", "ok": str(cbad["verdict"]) == RealTests.NOT_COMPARABLE
		and str(cbad["text"]).contains("um") and not is_finite(float(cbad["measured"]["value"])), "got": str(cbad["text"])})
	# 16b. a kilogram slip: 0.118 typed in the g field for the 110 g frame. 110 / 0.118 = 932x, past the 500x line: a hint naming kg,
	# and the figure stays 0.118 g (never converted). 118 g itself gets no hint.
	var slip := RealTests.compare(_mass(b, 0.118), b)
	out.append({"label": "0.118 in the g field for a 110 g frame: a hint asks about kg, the figure stays 0.118 g; 118 g gets none",
		"ok": str(slip["text"]).contains("kg") and str(slip["text"]).contains("932") and _near(float(slip["measured"]["value"]), 0.118)
			and str(slip["verdict"]) != RealTests.AGREES and not str(c118["text"]).contains("kg"), "got": str(slip["text"])})
	# 17. a bad number warns, never clamps
	var neg := _mass(b, -5.0)
	var cneg := RealTests.compare(neg, b)
	out.append({"label": "a negative mass warns and gives no figure", "ok": str(cneg["verdict"]) == RealTests.NOT_COMPARABLE and not is_finite(float(cneg["measured"]["value"])),
		"got": str(cneg["text"])})
	# 18. the design changes after the test: not comparable, both predictions said
	var thin := DesignSession.default_for_class("five_inch")
	thin.add_real_test(_stiff(b, 0.030))
	var doc := thin.frame_document()
	var arm_plate := -1
	for i in doc.plates.size():
		if str(doc.plates[i].get("role", "")) == AirframeDocument.ROLE_ARM:
			arm_plate = i
			break
	if arm_plate >= 0:
		thin.set_plate_thickness(arm_plate, 4.0)
	var cthin := RealTests.compare(thin.real_tests()[0] if not thin.real_tests().is_empty() else {}, thin.build(catalog))
	out.append({"label": "arm made thinner after the test: not comparable, then and now both shown", "ok": arm_plate >= 0 and str(cthin["verdict"]) == RealTests.NOT_COMPARABLE
		and str(cthin["text"]).contains("changed") and str(cthin["text"]).contains("46.4"), "got": str(cthin["text"])})
	# 18b-f. the record keeps the design revision and the prediction; either moving flags it, and an unstamped record is never judged
	var s0 := DesignSession.default_for_class("five_inch")
	var rev0 := DesignFile.design_revision(s0)
	var rt := DesignFile.from_dict(JSON.parse_string(JSON.stringify(DesignFile.to_dict(s0, "rev"))), catalog)
	var thin_rev := DesignFile.design_revision(thin)
	out.append({"label": "the design revision survives save and reopen, and moves when the arm is made thinner",
		"ok": rev0.length() == 12 and bool(rt["ok"]) and DesignFile.design_revision(rt["session"] as DesignSession) == rev0 and thin_rev != rev0,
		"got": "%s %s" % [rev0, thin_rev]})
	var fresh := RealTests.make(RealTests.KIND_TIP_STIFFNESS, DATE, "", "dial_gauge",
		{"hang_mass": 100.0, "mass_step": 1.0, "deflection": 0.030, "deflection_step": 0.01}, b, "fresh", rev0)
	var cfresh := RealTests.compare(RealTests.normalise_record(fresh), b, rev0)
	out.append({"label": "same revision, same prediction: judged as usual (disagrees), the revision kept through normalise",
		"ok": str(cfresh["verdict"]) == RealTests.DISAGREES and str(RealTests.normalise_record(fresh).get("design_revision", "")) == rev0, "got": str(cfresh["text"])})
	var ranged := fresh.duplicate(true)
	ranged["predicted_at_entry"]["high"] = float(ranged["predicted_at_entry"]["high"]) * 1.1
	var cr := RealTests.compare(ranged, b, rev0)
	out.append({"label": "only the predicted RANGE moved (same 45 deg figure): flagged 'prediction changed since this test'",
		"ok": str(cr["verdict"]) == RealTests.NOT_COMPARABLE and str(cr["text"]).contains("prediction changed since this test") and str(cr["text"]).contains("66.3"),
		"got": str(cr["text"])})
	var edited := fresh.duplicate(true)
	edited["design_revision"] = "0123456789ab"
	var ce := RealTests.compare(edited, b, rev0)
	out.append({"label": "same prediction but a different design revision: flagged, saying the design was edited",
		"ok": str(ce["verdict"]) == RealTests.NOT_COMPARABLE and str(ce["text"]).contains("prediction changed since this test") and str(ce["text"]).contains("edited"),
		"got": str(ce["text"])})
	var bare := fresh.duplicate(true)
	bare.erase("predicted_at_entry")
	var cb := RealTests.compare(bare, b, rev0)
	out.append({"label": "a record saved with no prediction is 'not comparable: no prediction', never judged against today's",
		"ok": str(cb["verdict"]) == RealTests.NOT_COMPARABLE and str(cb["text"]).begins_with("Not comparable: no prediction"), "got": str(cb["text"])})
	# 19. tap test with the Lothal analysis: band is its stated 20 % (tools/impact_analysis.py section 1; NOT the 1.5 % peak-picking
	# term); a spectrum app's is half its step. 150 Hz x 1.2 = 180 Hz reaches the 173.9 Hz prediction, so the tool's reading agrees;
	# the spectrum's 148.5..151.5 Hz does not.
	var tap := RealTests.make(RealTests.KIND_TAP_FREQUENCY, DATE, "props on", "tap_tool", {"frequency": 150.0}, b)
	var spec := RealTests.make(RealTests.KIND_TAP_FREQUENCY, DATE, "props on", "spectrum", {"frequency": 150.0, "frequency_step": 3.0}, b)
	var ctap := RealTests.compare(tap, b)
	out.append({"label": "tap 150 Hz: tool band 20 % (its stated bound) agrees with 173.9 Hz; spectrum (3 Hz step) band 1.0 % disagrees",
		"ok": _near(float(ctap["band"]), 0.20) and _near(float(RealTests.compare(spec, b)["band"]), 0.01) and str(ctap["verdict"]) == RealTests.AGREES
			and str(RealTests.compare(spec, b)["verdict"]) == RealTests.DISAGREES and str(ctap["measured"]["band_source"]).contains("20 %"),
		"got": "%s %s" % [ctap["band"], ctap["verdict"]]})
	# 20. no internal words in any text the screen shows
	var leaks: Array = []
	for k in RealTests.KIND_ORDER:
		var pr := RealTests.prediction(k, b, {"pack_v": {"value": 16.8, "unit": "V"}})
		for t in [str(pr["source"]), str(RealTests.KINDS[k]["equipment"])]:
			if Tpl.leaks_internals(t):
				leaks.append(t)
	for t in [str(c30["text"]), str(c30["measured"]["band_source"]), str(ctap["measured"]["band_source"])]:
		if Tpl.leaks_internals(t):
			leaks.append(t)
	out.append({"label": "no file names or internal ids in the shown texts", "ok": leaks.is_empty(), "got": str(leaks)})
	return out


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var base := cases(catalog)
	out.append(TestResult.new("real tests: %d cases ran (expected %d)" % [base.size(), CASES], base.size() == CASES, ""))
	for c in base:
		out.append(TestResult.new("real tests: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	for plant in PLANTS:
		RealTests.plant = plant
		var broken: Array = []
		for c in cases(catalog):
			if not bool(c["ok"]):
				broken.append(str(c["label"]))
		RealTests.plant = ""
		out.append(TestResult.new("real tests: planted '%s' is caught (%d cases fail)" % [plant, broken.size()], not broken.is_empty(),
			" | ".join(PackedStringArray(broken.map(func(l: String) -> String: return l.left(50))))))
	# The plants leave nothing behind: with every plant off the cases pass again (so no plant is "caught" by an earlier one's state).
	var again := cases(catalog).filter(func(c: Dictionary) -> bool: return not bool(c["ok"]))
	out.append(TestResult.new("real tests: after the planted runs every case passes again", again.is_empty(), str(again.map(func(c: Dictionary) -> String: return str(c["label"]).left(50)))))
	return out
