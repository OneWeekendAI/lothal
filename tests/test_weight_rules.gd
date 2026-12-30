class_name TestWeightRules
extends RefCounted
## Frame item 22, the backend (`WeightRules`): weight classes from official pages, worked on the whole aircraft's take-off mass.
## Hand figures: the stock 5" weighs 507.48 g on take-off (frame 110 g, pack 185 g, everything else fitted), so it is 257.48 g over
## 250 g. 0.55 lb = 0.55 x 453.59237 = 249.4758 g, so the US line sits 0.52 g BELOW 250 g. At exactly 250 g: India "less than or
## equal to 250 grams" -> Nano; US "0.55 pounds or less" -> over; EU "250 g or more" / UK "from 250g" -> the upper band.
## Planted errors must each turn a case red.

const PLANTS := ["frame_mass", "le_as_lt", "lt_as_le", "lb_as_250", "camera_ignored", "stale_ignored", "wrong_saved", "missing_ignored"]
const CASES := 15
const SETTINGS := "user://test_weight_rules_settings.json"
const OFFICIAL := ["https://egazette.gov.in/", "https://www.civilaviation.gov.in/", "http://www.civilaviation.gov.in/", "https://www.ecfr.gov/",
	"https://eur-lex.europa.eu/", "https://www.caa.co.uk/"]


static func _near(a: float, b: float, tol := 0.005) -> bool:
	return absf(a - b) <= tol


static func _ids(mass: float, cam := false) -> String:
	return ",".join(PackedStringArray(WeightRules.ORDER.map(func(j: String) -> String: return str(WeightRules.classify(j, mass, cam)["id"]))))


## The take-off mass of `session` with a payload of `payload_g` grams added (real edit, the session's own undo step).
static func _with_payload(session: DesignSession, catalog: PartsCatalog, payload_g: float) -> float:
	var kind := str((PayloadPart.kinds()[0] as Dictionary)["part_id"])
	session.set_payload({"kind": kind, "mass_g": payload_g})
	return float(WeightRules.take_off(session.build(catalog), catalog)["mass_g"])


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	var b := s.build(catalog)
	var t := WeightRules.take_off(b, catalog)
	out.append({"label": "stock 5\": take-off mass is the whole aircraft, 507.48 g, not the 110 g frame; complete", "ok": _near(float(t["mass_g"]), 507.48) and bool(t["complete"]) and _near(float(t["frame_g"]), 110.0), "got": str(t["mass_g"])})
	out.append({"label": "stock 5\" is Micro in India, over 0.55 lb in the US, A3 in the EU, 250 g to 25 kg in the UK", "ok": _ids(float(t["mass_g"])) == "micro,small_ua,a3_built,under_25kg", "got": _ids(float(t["mass_g"]))})
	var c_in := WeightRules.classify("IN", float(t["mass_g"]))
	var c_us := WeightRules.classify("US", float(t["mass_g"]))
	out.append({"label": "stock 5\": 257.48 g over 250 g in India, 258.00 g over 0.55 lb in the US; next line 2 kg, 1492.52 g to go", "ok": _near(float(c_in["over_g"]), 257.48) and _near(float(c_us["over_g"]), 258.00) and _near(float(c_in["to_go_g"]), 1492.52) and str(c_in["next_text"]).contains("over 2 kg"), "got": "%.2f %.2f %.2f" % [c_in["over_g"], c_us["over_g"], c_in["to_go_g"]]})
	out.append({"label": "exactly 250 g: Nano in India (<=), over 0.55 lb in the US, A3 in the EU and 250 g band in the UK (>= 250)", "ok": _ids(250.0) == "nano,small_ua,a3_built,under_25kg", "got": _ids(250.0)})
	out.append({"label": "249 g is the lower class everywhere; 251 g the upper", "ok": _ids(249.0) == "nano,under_055,a1_built,under_250" and _ids(251.0) == "micro,small_ua,a3_built,under_25kg", "got": _ids(249.0) + " / " + _ids(251.0)})
	out.append({"label": "US line is 0.55 lb = 249.48 g: 249.47 g is under, 249.48 g is over", "ok": str(WeightRules.classify("US", 249.47)["id"]) == "under_055" and str(WeightRules.classify("US", 249.48)["id"]) == "small_ua" and WeightRules.limit_text({"value": 0.55, "unit": "lb"}) == "0.55 lb (249.48 g)", "got": str(WeightRules.limit_g({"value": 0.55, "unit": "lb"}))})
	out.append({"label": "India's other lines: 2000 g Micro, 2000.1 g Small, 25 kg Small, 150 kg Medium, 150.001 kg Large", "ok": str(WeightRules.classify("IN", 2000.0)["id"]) == "micro" and str(WeightRules.classify("IN", 2000.1)["id"]) == "small" and str(WeightRules.classify("IN", 25000.0)["id"]) == "small" and str(WeightRules.classify("IN", 150000.0)["id"]) == "medium" and str(WeightRules.classify("IN", 150001.0)["id"]) == "large", "got": ""})
	var notes := WeightRules.ORDER.map(func(j: String) -> String: return WeightRules.crossing(j, 249.0, 251.0, false, false))
	var quiet := WeightRules.ORDER.map(func(j: String) -> String: return WeightRules.crossing(j, 248.0, 249.0, false, false))
	out.append({"label": "249 g -> 251 g gives a crossing note in every jurisdiction; 248 g -> 249 g gives none", "ok": notes.all(func(n: String) -> bool: return n.begins_with("Weight class changed")) and quiet.all(func(n: String) -> bool: return n == ""), "got": str(notes[0]).left(80)})
	var uk := WeightRules.crossing("UK", 150.0, 150.0, false, true)
	out.append({"label": "UK 150 g: fitting a camera adds the Operator ID (note), and the EU asks registration under 250 g with a camera", "ok": uk.contains("Operator ID") and WeightRules._texts(WeightRules.classify("EU", 200.0, true)["needs"]).size() == 2, "got": uk.left(80)})
	# A real 249 g build becoming 251 g: the 3.5" sub-250 plus a payload, its take-off mass worked by Build.
	var sub := DesignSession.default_for_class("sub250_35")
	var base := float(WeightRules.take_off(sub.build(catalog), catalog)["mass_g"])
	var m249 := _with_payload(sub, catalog, 249.0 - base)
	var m251 := _with_payload(sub, catalog, 251.0 - base)
	out.append({"label": "a 249 g build (3.5\" sub-250 + payload) made 251 g: the masses are real, and India's note names Micro", "ok": _near(m249, 249.0, 0.01) and _near(m251, 251.0, 0.01) and WeightRules.crossing("IN", m249, m251, true, true).contains("now Micro"), "got": "%.3f -> %.3f" % [m249, m251]})
	# A stock build just under the line, crossed by one part swap: the 3.5" sub-250 (245.90 g) with the 8 g micro camera in place of the 3 g nano one.
	# This was the 3" cinewhoop until 2026-12-30: its 4S 650 pack went from 78 g to the maker's 82 g, so its stock build is 250.78 g and already
	# over the line (asserted below, so the figure stays pinned).
	var cw := DesignSession.default_for_class("sub250_35")
	var before := float(WeightRules.take_off(cw.build(catalog), catalog)["mass_g"])
	cw.set_part("camera", "cam_micro_analog")
	var after := float(WeightRules.take_off(cw.build(catalog), catalog)["mass_g"])
	var whoop := float(WeightRules.take_off(DesignSession.default_for_class("cinewhoop_3").build(catalog), catalog)["mass_g"])
	out.append({"label": "3.5\" sub-250 245.90 g; swapping in the 8 g camera makes 250.90 g, over 250 g: Nano -> Micro; the stock 3\" cinewhoop, at 250.78 g, is already Micro", "ok": _near(before, 245.90) and _near(after, 250.90) and WeightRules.crossing("IN", before, after, true, true).contains("now Micro") and _near(whoop, 250.78) and str(WeightRules.classify("IN", whoop)["id"]) == "micro", "got": "%.2f -> %.2f, cinewhoop %.2f" % [before, after, whoop]})
	var nb := DesignSession.default_for_class("five_inch")
	nb.set_part("battery", "")
	var st := WeightRules.status("IN", nb.build(catalog), catalog, true)
	var lightest := INF
	for p in catalog.list_category("battery"):
		if float(p["mass_g"]) > 0.0:
			lightest = minf(lightest, float(p["mass_g"]))
	out.append({"label": "5\" with no battery: class uncertain, by at least the lightest catalogue pack", "ok": bool(st["uncertain"]) and _near(float(st["take_off"]["min_missing_g"]), lightest) and str(st["uncertain_text"]).contains("at least"), "got": str(st["uncertain_text"]).left(90)})
	WeightRules.today_override = "2026-12-26"
	var fresh := WeightRules.ORDER.all(func(j: String) -> bool: return WeightRules.sources(j).all(func(e: Dictionary) -> bool: return not bool(e["stale"])))
	WeightRules.today_override = "2028-01-02"
	var old := WeightRules.ORDER.all(func(j: String) -> bool: return WeightRules.sources(j).all(func(e: Dictionary) -> bool: return bool(e["stale"])))
	WeightRules.today_override = ""
	out.append({"label": "every page opened 2026-12-25 or 26: fresh on 2026-12-26, due a fresh check on 2028-01-02", "ok": fresh and old, "got": "%s %s" % [fresh, old]})
	WeightRules.settings_path = SETTINGS
	var saved_uk := WeightRules.save_jurisdiction("UK") and WeightRules.saved_jurisdiction() == "UK"
	var saved_us := WeightRules.save_jurisdiction("US") and WeightRules.saved_jurisdiction() == "US"
	WeightRules.settings_path = AppSettings.SAVE_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	out.append({"label": "the chosen jurisdiction is saved and read back (UK, then US)", "ok": saved_uk and saved_us, "got": "%s %s" % [saved_uk, saved_us]})
	var bad: Array = []
	var d := WeightRules.doc()
	for j in WeightRules.ORDER:
		var srcs: Dictionary = WeightRules.jurisdiction(j)["sources"]
		for k in srcs:
			var e: Dictionary = srcs[k]
			if not (str(e["opened"]) in ["2026-12-25", "2026-12-26"]) or str(e["opened"]) < str(d["checked"]) or not OFFICIAL.any(func(o: String) -> bool: return str(e["url"]).begins_with(o)):
				bad.append("%s/%s" % [j, k])
		for band in WeightRules.jurisdiction(j)["bands"]:
			for r in [band] + (band.get("needs", []) as Array) + (band.get("needs_if_camera", []) as Array):
				if not srcs.has(str(r.get("source", ""))) or str(r.get("where", "")) == "" or str(r.get("quote", "")) == "":
					bad.append("%s/%s" % [j, str(band["id"])])
	out.append({"label": "every band and requirement names an official source, a section and a quote; every page dated on or after the data check (2026-12-25), on the day it was really opened", "ok": bad.is_empty(), "got": str(bad)})
	return out


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	WeightRules.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("weight rules: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("weight rules: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for c in india_opened_date():
		results.append(TestResult.new("weight rules: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	for p in PLANTS:
		WeightRules.plant = p
		var got := cases(catalog)
		WeightRules.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("weight rules: planted error '%s' is caught" % p, got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results


## The India rules PDF was first tried on 2026-12-25 and failed its certificate check; it was really opened on 2026-12-26.
## The date shown must be the day it was opened, not the day the data file was written.
static func india_opened_date() -> Array:
	var e: Dictionary = WeightRules.jurisdiction("IN")["sources"]["in_rules"]
	return [{"label": "India's Drone Rules PDF shows the day it was really opened (2026-12-26)", "ok": str(e["opened"]) == "2026-12-26", "got": str(e["opened"])}]
