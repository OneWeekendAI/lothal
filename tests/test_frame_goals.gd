class_name TestFrameGoals
extends RefCounted
## Frame work item 16, frame goals (FrameGoals, DesignSession.frame_targets, DesignFile "targets"): one TestResult per case on the stock 5"
## ("five_inch" as it opens), and every planted error in `FrameGoals.plant` must break at least one of the SAME cases (the count of cases
## run is asserted, so a plant that stops the file running cannot read as caught).
##
## Hand figures, stock 5" (the app's own, read off the readouts and the Crash block on 2026-12-24; a goal compares against them, it
## computes nothing new):
##   Mass readout 507.48 g (no payload). Target 500 g: 7.48 g over, short. Target 510 g: 2.52 g under, meets. Target 507.48...: on target, meets.
##   Top speed 141.59 km/h. Target 150: 8.41 km/h short.
##   Flight 9.040 min. Target 5: 4.040 min above, meets.
##   Crash, every case of the Crash block at the target speed, the default crush: the weakest is "Two arms land first", the standoffs
##   bending, at 5 m/s 0.2042x (0.796x short of 1x); at 1 m/s 1.0057x (holds, 0.0057x over 1x); at 1.5 m/s 0.675x.
##   Payload: drop hook 35 g fitted. Mass readout 542.48 g (507.48 + 35). Target payload 100 g: 65 g short; with 100 g on instead of the
##   hook: 542.48 - 35 + 100 = 607.48 g.

const CASES := 23
const PLANTS := ["distance_flipped", "auw_more_is_better", "strict_meets", "auw_tag_sourced", "auw_without_payload", "payload_not_swapped",
	"crash_against_target", "crash_meets_inverted", "crash_nose_only", "targets_not_saved", "goals_wipe_targets",
	"goal_adds_mass", "crash_two_arm_only", "payload_none_short", "no_flown_label"]
## Cinewhoop 3 at 5 m/s, default crush (read 2026-12-25): the weakest crash is "One arm lands first" at 0.5017x, two arms 0.710x;
## the stock 5"'s weakest is two arms at every speed, so only this fixture can tell "the lowest of all six" from "the two-arm case".
## 45 deg weave fix: its arms are now rated at 45 deg (weave not given: the worse), break load x 137.758 / 600 = 0.2296 and the crash push
## x sqrt(49 / 70) = 0.8367 (softer arm), so 0.50166 x 0.2296 / 0.8367 = 0.1377 by hand; the model's 0.13760 is within 0.05 % (the arm's
## stiffness sits in series with the rest, as the push cases' 0.8376 shows). Still one arm first.
# RE-PINNED 2026-12-30 (battery data): 0.13759988536817 before. The 3" cinewhoop's 4S 650 pack went 78 -> 82 g, so a 5 m/s crash loads the arm harder.
# By hand: the push goes as sqrt(mass), so 0.13760 x sqrt(246.78 / 250.78) = 0.13650.
const WHOOP_CRASH_5 := 0.13649490357757
const SCRATCH := "user://test_frame_goals"
const AUW := 507.480708465516
# Battery item 2a (2026-12-30): TOP and FLIGHT re-recorded, the reference 4S 1500 is 23.5 mOhm, not 15.
const TOP := 142.765843118727
const FLIGHT := 9.05732572874342
## 45 deg weave fix: the stock 5" arms are rated at 45 deg (137.758 MPa, E45), so the weakest crash moves from two arms (standoffs,
## 0.2042x / 1.0057x) to one arm landing first, the front left arm, at every speed. By hand on the Arms tab's drop model,
## F = m g + sqrt((m g)^2 + k m v^2), m = 0.5075 kg, k = 52102 N/m: F(5) = 818.0 N, F(1) = 167.7 N, a ratio of 4.879; the model's
## 0.30775 / 0.06317 = 4.872 (within 0.15 %: the arm's stiffness sits in series with the rest). Break load 0.06317 x 818 = 51.7 N.
const CRASH_5 := 0.06316771309789
const CRASH_1 := 0.30775389569564
const HOOK_G := 35.0


static func _near(a: float, b: float, tol: float = 1.0e-6) -> bool:
	return absf(a - b) <= tol


static func _row(rows: Array, key: String) -> Dictionary:
	for r in rows:
		if str(r["key"]) == key:
			return r
	return {}


static func _c(label: String, ok: bool, got: String) -> Dictionary:
	return {"label": label, "ok": ok, "got": got}


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")

	# 1-3: mass.
	var r := _row(FrameGoals.compare(s, catalog, {"auw_g": 500.0}), FrameGoals.AUW)
	out.append(_c("mass 500 g target: 507.48 g now, 7.48 g over, short, estimate",
		_near(float(r["current"]), AUW) and _near(float(r["distance"]), AUW - 500.0) and not bool(r["meets"]) and str(r["tag"]) == SourceTag.ESTIMATE,
		"%s %s %s %s" % [r["current"], r["distance"], r["meets"], r["tag"]]))
	r = _row(FrameGoals.compare(s, catalog, {"auw_g": 510.0}), FrameGoals.AUW)
	out.append(_c("mass 510 g target: 2.52 g under, meets", _near(float(r["distance"]), AUW - 510.0) and bool(r["meets"]),
		"%s %s" % [r["distance"], r["meets"]]))
	r = _row(FrameGoals.compare(s, catalog, {"auw_g": AUW}), FrameGoals.AUW)
	out.append(_c("mass exactly on target meets", bool(r["meets"]) and _near(float(r["distance"]), 0.0), "%s %s" % [r["distance"], r["meets"]]))

	# 4-5: speed and flight time.
	r = _row(FrameGoals.compare(s, catalog, {"top_speed_kmh": 150.0}), FrameGoals.TOP_SPEED)
	out.append(_c("top speed 150 km/h target: 142.77 now, 7.23 short, estimate",
		_near(float(r["current"]), TOP) and _near(float(r["distance"]), TOP - 150.0) and not bool(r["meets"]) and str(r["tag"]) == SourceTag.ESTIMATE,
		"%s %s %s %s" % [r["current"], r["distance"], r["meets"], r["tag"]]))
	r = _row(FrameGoals.compare(s, catalog, {"flight_time_min": 5.0}), FrameGoals.FLIGHT)
	out.append(_c("flight 5 min target: 9.057 now, 4.057 above, meets",
		_near(float(r["current"]), FLIGHT) and _near(float(r["distance"]), FLIGHT - 5.0) and bool(r["meets"]), "%s %s %s" % [r["current"], r["distance"], r["meets"]]))

	# 6-8: crash.
	r = _row(FrameGoals.compare(s, catalog, {"crash_speed_ms": 5.0}), FrameGoals.CRASH)
	out.append(_c("crash at 5 m/s: one arm lands first, the front left arm, 0.0632x, 0.937x short of 1x, does not survive",
		_near(float(r["current"]), CRASH_5) and _near(float(r["distance"]), CRASH_5 - 1.0) and not bool(r["meets"])
			and str(r.get("crash_id", "")) == PushCases.ONE_ARM and str(r.get("part", "")).begins_with("front left arm"),
		"%s %s %s %s %s" % [r["current"], r["distance"], r["meets"], r.get("crash_id", ""), r.get("part", "")]))
	r = _row(FrameGoals.compare(s, catalog, {"crash_speed_ms": 1.0}), FrameGoals.CRASH)
	out.append(_c("crash at 1 m/s: 0.3078x, does not survive", _near(float(r["current"]), CRASH_1) and not bool(r["meets"]) and _near(float(r["distance"]), CRASH_1 - 1.0),
		"%s %s %s" % [r["current"], r["distance"], r["meets"]]))
	# The figure is the weakest of EVERY crash case, worked out here case by case from the Crash block's own calls.
	var inp := FrameTestReport.inputs_of(s, catalog)
	var ctx := CrashCases.context(inp["build"])
	var arms := FrameTestReport.push_arms(inp, {})
	var low := INF
	var per := []
	for id in CrashCases.IDS:
		var rep := CrashReport.of(inp["arms_doc"], inp["materials"], ctx, CrashCases.evaluate(id, ctx, arms, inp["arms_doc"], 1.5, "front", NAN))
		var t := float(rep["rows"][0]["times"])
		per.append("%s %.3f" % [id, t])
		low = minf(low, t)
	r = _row(FrameGoals.compare(s, catalog, {"crash_speed_ms": 1.5}), FrameGoals.CRASH)
	out.append(_c("crash at 1.5 m/s is the lowest of all %d crash cases" % CrashCases.IDS.size(), _near(float(r["current"]), low) and CrashCases.IDS.size() == 6,
		"%s vs %s (%s)" % [r["current"], low, ", ".join(PackedStringArray(per))]))

	# 9-11: payload.
	var p := DesignSession.default_for_class("five_inch")
	p.set_payload({"kind": "payload_drop_hook"})
	var rows := FrameGoals.compare(p, catalog, {"payload_g": 100.0, "auw_g": 600.0})
	r = _row(rows, FrameGoals.PAYLOAD)
	out.append(_c("payload 100 g target, 35 g hook fitted: 65 g short", _near(float(r["current"]), HOOK_G) and _near(float(r["distance"]), HOOK_G - 100.0) and not bool(r["meets"]),
		"%s %s %s" % [r["current"], r["distance"], r["meets"]]))
	out.append(_c("payload: with 100 g on instead of the hook, 607.48 g", _near(float(r.get("with_target_g", NAN)), (AUW + HOOK_G) - HOOK_G + 100.0),
		str(r.get("with_target_g", NAN))))
	var ra := _row(rows, FrameGoals.AUW)
	out.append(_c("mass with the hook fitted is 542.48 g (the readout, payload included)", _near(float(ra["current"]), AUW + HOOK_G), str(ra["current"])))

	# 12: a record is the builder's own: bad entries are dropped, never turned into a figure.
	var clean := FrameGoals.normalise({"purpose": "racing", "auw_g": -3, "payload_g": 0, "top_speed_kmh": NAN, "flight_time_min": "7", "crash_speed_ms": 4})
	out.append(_c("normalise keeps a known purpose and targets above zero only", clean == {"purpose": "racing", "crash_speed_ms": 4.0}
		and FrameGoals.normalise({"purpose": "tough"}).is_empty(), str(clean)))
	# 13: no target, no comparison.
	out.append(_c("no targets: no rows", FrameGoals.compare(s, catalog, {}).is_empty() and FrameGoals.compare(s, catalog, {"purpose": "filming"}).is_empty(), ""))

	# 14-16: saved, reopened, old files.
	var rec := {"purpose": "long_flight", "auw_g": 500.0, "payload_g": 100.0, "top_speed_kmh": 150.0, "flight_time_min": 5.0, "crash_speed_ms": 5.0}
	var f := DesignSession.default_for_class("five_inch")
	f.set_frame_targets(rec)
	var saved := DesignFile.save(f, "goals drone", SCRATCH + "/goals drone." + DesignFile.EXTENSION)
	var back := DesignFile.load_file(str(saved.get("path", "")), catalog)
	var back_rec: Dictionary = (back["session"] as DesignSession).frame_targets() if bool(back.get("ok", false)) else {}
	out.append(_c("purpose and every target saved and reopened", bool(saved.get("ok", false)) and back_rec == rec, str(back_rec)))
	var old := DesignFile.to_dict(DesignSession.default_for_class("five_inch"), "old")
	var opened := DesignFile.from_dict(old, catalog)
	out.append(_c("a file without goals opens with no goals", not old.has("targets") and bool(opened["ok"]) and (opened["session"] as DesignSession).frame_targets().is_empty(),
		str(old.keys())))
	var bad := DesignFile.to_dict(f, "bad")
	bad["targets"] = {"purpose": "space", "auw_g": "heavy", "top_speed_kmh": 120}
	var opened_bad := DesignFile.from_dict(bad, catalog)
	out.append(_c("a file with a bad goal opens, the bad entries dropped", bool(opened_bad["ok"]) and (opened_bad["session"] as DesignSession).frame_targets() == {"top_speed_kmh": 120.0},
		str((opened_bad["session"] as DesignSession).frame_targets()) if bool(opened_bad["ok"]) else str(opened_bad["reason"])))

	# 17: setting goals never changes physics, the design or the undo history.
	var g := DesignSession.default_for_class("five_inch")
	var before := DesignSession.readouts_of(g.build(catalog))
	var before_doc := JSON.stringify(g.frame_document().to_dictionary())
	var before_sel := g.selection.duplicate(true)
	var undo_before := g.can_undo()
	g.set_frame_targets(rec)
	var after := DesignSession.readouts_of(g.build(catalog))
	out.append(_c("setting goals changes no readout, drawing, part or undo step", before == after and before_doc == JSON.stringify(g.frame_document().to_dictionary())
		and before_sel == g.selection and g.can_undo() == undo_before and not g.frame_targets().is_empty(), "%s / %s" % [before, after]))
	# 18: what the frame is for (MissionGoals) is set beside the targets and does not wipe them.
	g.set_goals([MissionGoals.TOUGH])
	out.append(_c("setting the mission goals keeps the targets", g.frame_targets() == rec, str(g.frame_targets())))
	# 19: a design missing a part says what to fit, never a figure.
	var m := DesignSession.default_for_class("five_inch")
	m.selection["motor"] = ""
	r = _row(FrameGoals.compare(m, catalog, {"top_speed_kmh": 150.0}), FrameGoals.TOP_SPEED)
	out.append(_c("no motor: not worked out, says to fit one", not bool(r["known"]) and str(r["reason"]).contains("a motor") and is_nan(float(r["current"])), str(r["reason"])))
	# 20: setting, then clearing, each goal in turn leaves every physics output as it was: the mass (and what is carried), the margins,
	# the speed, the flight time and every crash case's first-break figure.
	var v := DesignSession.default_for_class("five_inch")
	var base := _physics(v, catalog)
	var drift: Array = []
	for k in FrameGoals.KEYS:
		v.set_frame_targets({k: rec[k]})
		if _physics(v, catalog) != base:
			drift.append("set " + k)
		v.set_frame_targets({})
		if _physics(v, catalog) != base:
			drift.append("cleared " + k)
	v.set_frame_targets(rec)
	if _physics(v, catalog) != base:
		drift.append("all set")
	out.append(_c("setting or clearing every goal leaves mass, margins, speed, time and crash identical", drift.is_empty() and base.size() > 5,
		", ".join(PackedStringArray(drift))))
	# 21: the crash figure is the minimum over all six cases, on a fixture whose weakest case is not two arms.
	var w := DesignSession.default_for_class("cinewhoop_3")
	var winp := FrameTestReport.inputs_of(w, catalog)
	var wctx := CrashCases.context(winp["build"])
	var warms := FrameTestReport.push_arms(winp, {})
	var wlow := INF
	var wid := ""
	for id in CrashCases.IDS:
		var rep := CrashReport.of(winp["arms_doc"], winp["materials"], wctx, CrashCases.evaluate(id, wctx, warms, winp["arms_doc"], 5.0, "front", CrashCases.crush_of(w.crash_state())))
		var t := float(rep["rows"][0]["times"])
		if t < wlow:
			wlow = t
			wid = id
	r = _row(FrameGoals.compare(w, catalog, {"crash_speed_ms": 5.0}), FrameGoals.CRASH)
	out.append(_c("cinewhoop 3 crash at 5 m/s: the weakest of all six is one arm, 0.1365x (not the two-arm case)",
		wid == PushCases.ONE_ARM and _near(wlow, WHOOP_CRASH_5) and _near(float(r.get("current", NAN)), wlow) and str(r.get("crash_id", "")) == wid,
		"%s %s vs %s %s" % [r.get("crash_id", ""), r.get("current", NAN), wid, wlow]))
	# 22: no payload fitted is said plainly: neither met nor short.
	r = _row(FrameGoals.compare(s, catalog, {"payload_g": 100.0}), FrameGoals.PAYLOAD)
	var pl := FrameGoals.line(r)
	out.append(_c("no payload fitted: says so, neutral, never short", bool(r.get("neutral", false)) and pl.contains(FrameGoals.NO_PAYLOAD) and not pl.contains("short"), pl))
	# 23: speed and flight say they are the flown figure; the drawn-frame line reads the air block's span.
	var rs := _row(FrameGoals.compare(s, catalog, {"top_speed_kmh": 150.0, "flight_time_min": 5.0}), FrameGoals.TOP_SPEED)
	var air := {"ok": true, "low": {"top_kmh": 121.7, "flight_min": 6.08}, "high": {"top_kmh": 122.8, "flight_min": 6.4}}
	var dl := FrameGoals.drawn_line(rs, air)
	out.append(_c("speed goal says 'as the sim flies it'; drawn line 122-123 km/h, 27.2-28.3 km/h short",
		FrameGoals.line(rs).contains(FrameGoals.AS_FLOWN) and dl.contains("122-123 km/h") and dl.contains("27.2-28.3 km/h short")
			and FrameGoals.drawn_line(rs, {}) == "", "%s | %s" % [FrameGoals.line(rs), dl]))
	return out


## Every physics output a goal must never touch, as one comparable record.
static func _physics(sess: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var b := sess.build(catalog)
	var out := DesignSession.readouts_of(b)
	out["payload_mass_g"] = b.payload_mass_g
	out["payload_part_g"] = b.payload_part_mass_g()
	var inp := FrameTestReport.inputs_of(sess, catalog)
	var ctx := CrashCases.context(inp["build"])
	var arms := FrameTestReport.push_arms(inp, {})
	out["arms"] = var_to_str(arms)
	for id in CrashCases.IDS:
		var rep := CrashReport.of(inp["arms_doc"], inp["materials"], ctx, CrashCases.evaluate(id, ctx, arms, inp["arms_doc"], 3.0, "front", CrashCases.crush_of(sess.crash_state())))
		out[id] = var_to_str(rep.get("rows", []))
	return out


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	FrameGoals.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("frame goals: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("frame goals: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		FrameGoals.plant = p
		var got := cases(catalog)
		FrameGoals.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame goals: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	var d := DirAccess.open(SCRATCH)
	if d != null:
		for fname in d.get_files():
			d.remove(fname)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	return results
