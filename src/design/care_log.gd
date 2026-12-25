class_name CareLog
extends RefCounted
## Care and repair (frame item 21): the frame's flight and crash history, saved with the design (`DesignSession.care`), the inspection
## list, the spares list and when to replace an arm. No UI here (the screen is `CareBlock`, on the Build tab).
##
## THE HISTORY. `{flights, crashes, ticks}` in the mission block, so it rides the project file and the design file as the real tests do.
##   - a flight: {id, date, duration_min, where}; entered by hand (a real flight). The sim's own flights are listed beside them from the
##     flight logs the app records (`FlightLogLibrary`), never copied in: a log is read, not owned, here.
##   - a crash: {id, date, case, what_hit, speed_ms, damaged, action, notes, predicted_at_entry}. `speed_ms` < 0 is "not known".
##     `case` is one of `CrashCases.IDS` (nose, side, prop or arm end, flat, two-arm, one-arm landing), or "" when the direction is not
##     known. The sim does not record an impact speed in its logs (it counts respawns), so a sim crash has no speed to bring here.
##
## THE LINK TO THE CRASH MODEL. A crash with a case and a speed is worked out by `CrashCases.evaluate` + `CrashReport.of` on this design
## (the same calls the Crash screen and the crash goal make, with the design's own crush distance), so the record says which part the
## model expected to go first and at what margin. The figure is stored at entry (`predicted_at_entry`) and worked again on show, so an
## edited design reads "the prediction has changed since this crash". No speed or no direction: grey, with the reason; never a guess.
##
## THE INSPECTION LIST AND WHEN TO REPLACE AN ARM: `data/care_sources.json`, every line with its source and page (FAA AC 43-214A
## sections 9.1, 10.1.1, 10.1.2; FAA AC 43.13-1B par. 3-1, 3-2, 5-5e(2), 8-91; 14 CFR 107.15(a); NASA NTRS 19820011446). No sourced
## inspection interval in flights and no sourced fatigue life: both are grey, and an arm is replaced on visible damage.
##
## THE SPARES LIST: the frame's own parts from the build sheet (plates by role, screws by size and length, standoffs), with counts per
## frame, ranked by the crash model's margin (lowest times over first) at a stated speed: the hardest recorded crash, else the Crash
## screen's 5 m/s preset (a round number, not a measured speed). A part the model does not check is listed after, grey.

const DATA_PATH := "res://data/care_sources.json"
const ACTIONS := ["", "repaired", "replaced", "not yet"]
const ACTION_LABELS := {"": "not stated", "repaired": "repaired", "replaced": "replaced", "not yet": "not yet fixed"}
const UNKNOWN_CASE := ""
const NO_SPEED := "not calculated: the impact speed is not known, and the crash model needs one"
const NO_CASE := "not calculated: which way it hit is not known; the crash model needs the direction (nose, side, prop or a landing)"
const PRESET_NOTE := "at the Crash screen's 5 m/s preset (a round number, not a measured speed)"
const CHANGED := "the prediction has changed since this crash was recorded (the design was edited)"
const JOINT_MOTOR := "joint:motor"
const JOINT_FRAME := "joint:frame"
const NOT_MODELLED := "not calculated: the crash model does not check this part"
## Test hook ("" in the app): a named way of being wrong, so the suite can prove each check catches it.
static var plant := ""
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data


## "Name, where (URL, opened date)" for a source id of the data file.
static func source_text(id: String, where: String) -> String:
	var s: Dictionary = (data().get("sources", {}) as Dictionary).get(id, {})
	if s.is_empty():
		return ""
	return "%s, %s (%s, opened %s)" % [str(s["name"]), where, str(s["url"]), str(s["opened"])]


# ---------------------------------------------------------------------------
# Records
# ---------------------------------------------------------------------------

static func make_flight(date: String, duration_min: float, where: String, id := "") -> Dictionary:
	return {"id": id if id != "" else "flight-%d" % Time.get_ticks_usec(), "date": date, "duration_min": duration_min, "where": where}


static func make_crash(session: DesignSession, catalog: PartsCatalog, date: String, case_id: String, what_hit: String, speed_ms: float,
		damaged: Array, action: String, notes: String, id := "") -> Dictionary:
	var rec := {"id": id if id != "" else "crash-%d" % Time.get_ticks_usec(), "date": date, "case": case_id, "what_hit": what_hit,
		"speed_ms": speed_ms if is_finite(speed_ms) and speed_ms >= 0.0 else -1.0, "damaged": damaged.duplicate(), "action": action, "notes": notes}
	var p := prediction(session, catalog, case_id, float(rec["speed_ms"]))
	if bool(p["known"]):
		rec["predicted_at_entry"] = {"part": p["part"], "times": p["times"]}
	return rec


static func normalise_flight(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not RealTests.valid_date(str((raw as Dictionary).get("date", ""))):
		return {}
	var r := raw as Dictionary
	var d := float(r.get("duration_min", -1.0))
	return {"id": str(r.get("id", "")), "date": str(r["date"]), "duration_min": d if d > 0.0 else -1.0, "where": str(r.get("where", ""))}


static func normalise_crash(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not RealTests.valid_date(str((raw as Dictionary).get("date", ""))):
		return {}
	var r := raw as Dictionary
	var case_id := str(r.get("case", ""))
	if case_id != UNKNOWN_CASE and not (case_id in CrashCases.IDS):
		case_id = UNKNOWN_CASE
	var raw_v: Variant = r.get("speed_ms", -1.0)
	var v := float(raw_v) if (raw_v is float or raw_v is int) else -1.0
	var damaged: Array = []
	var dl: Variant = r.get("damaged", [])
	if dl is Array:
		for d in dl:
			if str(d).strip_edges() != "":
				damaged.append(str(d).strip_edges())
	var action := str(r.get("action", ""))
	var out := {"id": str(r.get("id", "")), "date": str(r["date"]), "case": case_id, "what_hit": str(r.get("what_hit", "")),
		"speed_ms": v if is_finite(v) and v >= 0.0 else -1.0, "damaged": damaged, "action": action if action in ACTIONS else "", "notes": str(r.get("notes", ""))}
	var then: Variant = r.get("predicted_at_entry", null)
	if then is Dictionary and (then as Dictionary).has("times"):
		out["predicted_at_entry"] = {"part": str(then.get("part", "")), "times": float(then["times"])}
	return out


## The saved care block made clean: bad dates and malformed entries are dropped; an unknown speed stays unknown (-1).
static func normalise(raw: Variant) -> Dictionary:
	var out := {"flights": [], "crashes": [], "ticks": {}}
	if not (raw is Dictionary):
		return out
	var r := raw as Dictionary
	for f in (r.get("flights", []) if r.get("flights", []) is Array else []):
		var c := normalise_flight(f)
		if not c.is_empty():
			(out["flights"] as Array).append(c)
	for f in (r.get("crashes", []) if r.get("crashes", []) is Array else []):
		var c := normalise_crash(f)
		if not c.is_empty():
			(out["crashes"] as Array).append(c)
	var ticks: Variant = r.get("ticks", {})
	if ticks is Dictionary:
		for k in ticks:
			if bool(ticks[k]):
				out["ticks"][str(k)] = true
	return out


static func is_empty(care: Dictionary) -> bool:
	return (care.get("flights", []) as Array).is_empty() and (care.get("crashes", []) as Array).is_empty() and (care.get("ticks", {}) as Dictionary).is_empty()


## Hand-entered flights: how many, and the total minutes of those with a duration.
static func flight_totals(care: Dictionary) -> Dictionary:
	var n := 0
	var minutes := 0.0
	var timed := 0
	for f in care.get("flights", []):
		n += 1
		if float(f["duration_min"]) > 0.0:
			minutes += float(f["duration_min"])
			timed += 1
	return {"count": n, "minutes": minutes, "timed": timed}


## The sim's flights of this frame, from the flight logs the app records: [{when, duration_s, respawns}]. A respawn is a crash in the sim;
## the logs carry no impact speed, so none is shown.
static func sim_flights(library: FlightLogLibrary, frame_part_id: String) -> Array:
	var out: Array = []
	if library == null or frame_part_id == "":
		return out
	for id in library.ids():
		var head := library.header(id)
		var fp := str((head.get("aircraft", {}) as Dictionary).get("fingerprint", ""))
		if fp.split("/")[0] != frame_part_id:
			continue
		out.append({"when": library.row(id)["when"], "duration_s": float(head.get("duration_s", 0.0)), "respawns": int(head.get("discontinuities", 0))})
	return out


# ---------------------------------------------------------------------------
# The crash model at a recorded crash
# ---------------------------------------------------------------------------

## What the crash model expects at this hit: {known, reason, part, times, breaks, rows [{part, times}], case, speed_ms, warnings}.
static func prediction(session: DesignSession, catalog: PartsCatalog, case_id: String, speed_ms: float) -> Dictionary:
	var out := {"known": false, "reason": "", "part": "", "times": NAN, "breaks": false, "rows": [], "case": case_id, "speed_ms": speed_ms, "warnings": []}
	if case_id == UNKNOWN_CASE:
		out["reason"] = NO_CASE
		return out
	var v := speed_ms
	if not is_finite(v) or v < 0.0:
		if plant != "unknown_speed_guessed":
			out["reason"] = NO_SPEED
			return out
		v = 5.0
	if plant == "speed_ignored":
		v = 5.0
	if plant == "speed_clamped":
		v = minf(v, CrashCases.SPEED_MAX_MS)
	var rep := _report(session, catalog, case_id, v)
	if not bool(rep["known"]):
		out["reason"] = str(rep["reason"])
		return out
	var rows: Array = rep["rows"]
	var calc := rows.filter(func(r: Dictionary) -> bool: return str(r["state"]) == "ok")
	if calc.is_empty():
		out["reason"] = "not calculated: no part could be worked out for this crash"
		return out
	var first: Dictionary = calc[calc.size() - 1] if plant == "first_by_last" else calc[0]
	out["known"] = true
	out["part"] = str(first["part"])
	out["times"] = float(first["times"])
	out["breaks"] = float(first["times"]) < 1.0
	for r in calc.slice(0, 3):
		(out["rows"] as Array).append({"part": str(r["part"]), "times": float(r["times"])})
	out["warnings"] = ((rep["case"] as Dictionary).get("warnings", []) as Array).duplicate()
	return out


## `CrashReport.of` for one case at one speed on this design (FrameGoals' calls), or {known false, reason}.
static func _report(session: DesignSession, catalog: PartsCatalog, case_id: String, v: float) -> Dictionary:
	var inp := FrameTestReport.inputs_of(session, catalog)
	var build: Build = inp["build"]
	var doc: AirframeDocument = inp["arms_doc"]
	if bool(inp["tube"]) or bool(inp["moulded"]):
		return {"known": false, "reason": "not calculated: this frame has no drawn arms for the crash model (a tube or moulded frame)"}
	if build == null or doc == null:
		return {"known": false, "reason": "not calculated: no frame drawing to work the crash out on"}
	var arms := FrameTestReport.push_arms(inp, {})
	if arms.is_empty():
		return {"known": false, "reason": "not calculated: the arms of this frame cannot be modelled"}
	var ctx := CrashCases.context(build)
	var answer := CrashCases.evaluate(case_id, ctx, arms, doc, v, "front", CrashCases.crush_of(session.crash_state()))
	return CrashReport.of(doc, inp["materials"], ctx, answer)


## A recorded crash as shown: the prediction now, and whether it moved since the crash was recorded.
static func crash_view(session: DesignSession, catalog: PartsCatalog, rec: Dictionary) -> Dictionary:
	var p := prediction(session, catalog, str(rec["case"]), float(rec["speed_ms"]))
	var then: Dictionary = rec.get("predicted_at_entry", {})
	p["changed"] = bool(p["known"]) and not then.is_empty() and (str(then["part"]) != str(p["part"]) or absf(float(then["times"]) - float(p["times"])) > 1.0e-6 * maxf(1.0, absf(float(p["times"]))))
	p["text"] = prediction_text(p)
	return p


## A recorded crash's margin as the crash report's model gives it: three decimals under 2 (1.142, so a margin near 1 is not rounded to
## "1.1"), else the app's times number.
static func times_text(t: float) -> String:
	if plant == "times_rounded":
		return PushCases.times_number(t)
	return ("%.3f" % t) if is_finite(t) and t < 2.0 else PushCases.times_number(t)


static func prediction_text(p: Dictionary) -> String:
	if not bool(p["known"]):
		return str(p["reason"])
	var t := times_text(float(p["times"]))
	if bool(p["breaks"]):
		return "The model expected %s to break first: it is at %s of this hit's push." % [p["part"], t]
	return "The model expected nothing to break; the weakest part, %s, holds %s times over." % [p["part"], t]


# ---------------------------------------------------------------------------
# Inspection list, replace rule, spares
# ---------------------------------------------------------------------------

## The checks, each {id, part, text, when (texts), source, quote, caveat}. The screw re-check only when a screw clamps carbon (the build
## guide's own re-check step, item 18).
static func inspection(session: DesignSession, catalog: PartsCatalog, guide := {}) -> Array:
	var whens: Dictionary = data().get("when", {})
	var carbon := false
	var g: Dictionary = guide if not guide.is_empty() else BuildGuide.guide(session, catalog)
	for s in g.get("steps", []):
		carbon = carbon or str(s["id"]) == "retighten"
	# The tap test is described for thin face sheet honeycomb (AC 43-214A 10.1.2), so it is listed only when the frame has a honeycomb plate.
	var honeycomb := false
	var fd := session.frame_document()
	if fd != null:
		for pl in fd.to_dictionary().get("plates", []):
			honeycomb = honeycomb or str((pl as Dictionary).get("material", "")).to_lower().contains("honeycomb")
	var out: Array = []
	for c in data().get("checks", []):
		if bool(c.get("needs_carbon", false)) and not carbon:
			continue
		if bool(c.get("honeycomb_only", false)) and not honeycomb and plant != "tap_on_solid":
			continue
		var when: Array = []
		for w in c["when"]:
			when.append(str((whens.get(w, {}) as Dictionary).get("text", w)))
		var src := source_text(str(c["source"]), str(c["where"]))
		if plant == "check_no_source" and str(c["id"]) == "screws":
			src = ""
		out.append({"id": str(c["id"]), "part": str(c["part"]), "text": str(c["text"]), "when": when, "source": src,
			"quote": str(c.get("quote", "")), "caveat": str(c.get("caveat", "")), "tag": SourceTag.SOURCED if src != "" else SourceTag.NOT_SOURCED})
	return out


## When to inspect: [{text, source, grey}]; the interval in flights is grey (none sourced).
static func schedule() -> Array:
	var out: Array = []
	var whens: Dictionary = data().get("when", {})
	for k in ["before_flight", "after_crash", "after_first_flights", "every_n_flights"]:
		var w: Dictionary = whens.get(k, {})
		var grey := str(w.get("grey", ""))
		if k == "every_n_flights" and plant == "interval_invented":
			grey = ""
			w = {"text": "Every 10 flights"}
		out.append({"id": k, "text": str(w.get("text", "")), "grey": grey, "caveat": str(w.get("caveat", "")),
			"source": "" if grey != "" or not w.has("source") else source_text(str(w["source"]), str(w["where"])), "quote": str(w.get("quote", ""))})
	return out


## The one scope line: manned-aircraft circulars and US Part 107 applied to a hobby quad, information not certification.
static func scope_note() -> String:
	return "" if plant == "scope_dropped" else str(data().get("scope", ""))


## When to replace an arm: {rule, criteria_source, no_repair (quote), no_repair_meaning (what that note does and does not say), repair
## (grey: no repair method for carbon in these sources), maker, fatigue (grey text, or a count), not_in_sources}.
static func replace_arm() -> Dictionary:
	var r: Dictionary = data().get("replace_arm", {})
	return {
		"rule": "Replace, do not repair, a damaged arm." if plant == "repair_invented" else ("Replace an arm that shows any of the visible damage AC 43-214A lists." if plant == "rule_attributed" else str(r.get("rule", ""))),
		"no_repair_meaning": str(r.get("no_repair_meaning", "")),
		"repair": str(r.get("repair_grey", "")),
		"criteria_source": source_text(str(r.get("criteria_source", "")), str(r.get("criteria_where", ""))),
		"no_repair": "\"%s\" %s" % [str(r.get("no_repair_quote", "")), source_text(str(r.get("no_repair_source", "")), str(r.get("no_repair_where", "")))],
		"maker": "\"%s\" %s" % [str(r.get("maker_quote", "")), source_text(str(r.get("no_repair_source", "")), str(r.get("maker_where", "")))],
		"fatigue": "Replace after 10 crashes." if plant == "fatigue_count" else str(r.get("fatigue_grey", "")),
		"fatigue_grey": plant != "fatigue_count",
		"not_in_sources": str(r.get("not_in_sources", "")),
	}


## The speed the spares are ranked at: the hardest recorded crash with a known speed, else the 5 m/s preset. {speed_ms, case, note}.
static func rank_speed(care: Dictionary) -> Dictionary:
	var best := {"speed_ms": float(CrashCases.PRESETS_MS[1]), "note": PRESET_NOTE}
	for c in care.get("crashes", []):
		if float(c["speed_ms"]) >= 0.0 and float(c["speed_ms"]) > float(best.get("recorded", -1.0)):
			best = {"speed_ms": float(c["speed_ms"]), "recorded": float(c["speed_ms"]),
				"note": "at the hardest recorded crash, %s m/s (%s)" % [PushCases.times_number(float(c["speed_ms"])), str(c["date"])]}
	return best


## The spares: [{part, size, count, kind, times, tag, note, case}], the crash model's lowest margin first, then the parts it does not check.
static func spares(session: DesignSession, catalog: PartsCatalog, speed_ms: float) -> Dictionary:
	var out := {"ok": false, "reason": "", "rows": [], "speed_ms": speed_ms}
	var inp := FrameTestReport.inputs_of(session, catalog)
	var doc: AirframeDocument = inp.get("shape_doc")
	if doc == null:
		out["reason"] = "No frame drawing: no parts to list."
		return out
	var build: Build = inp["build"]
	var motor: Variant = null
	if build != null:
		motor = HardwareStrength.motor_screw_spec(build)
	var sheet := BuildSheet.compose(doc, {}, motor)
	# The lowest margin of each kind of part over every crash case at this speed.
	var low := {}
	for id in CrashCases.IDS:
		var rep := _report(session, catalog, id, speed_ms)
		if not bool(rep.get("known", false)):
			continue
		for r in rep["rows"]:
			if str(r["state"]) != "ok":
				continue
			var k := margin_key(r)
			if not low.has(k) or float(r["times"]) < float(low[k]["times"]):
				low[k] = {"times": float(r["times"]), "case": str(CrashCases.LABELS.get(id, id)), "part": str(r["part"]), "tag": str(r["tag"])}
	var rows: Array = []
	for p in sheet["plates"]:
		var role := str(p["role"])
		var kind := "arm" if role.begins_with(AirframeDocument.ROLE_ARM) else "body"
		rows.append(_spare("%s plate" % role, "%s mm %s" % [PushCases.times_number(float(p["thickness_mm"])), str(p["material"])], int(p["quantity"]), kind, low))
	for s in sheet["screws"]:
		var motor_screw := bool(s.get("motor", false))
		var key := JOINT_MOTOR if motor_screw or plant == "frame_screws_motor_margin" else JOINT_FRAME
		rows.append(_spare("motor screws" if motor_screw else "screws", BuildSheet.screw_label(s), int(s["count"]), "joint", low, key))
	for s in sheet["standoffs"]:
		rows.append(_spare("standoffs", BuildSheet.standoff_label(s), int(s["count"]), "hardware", low))
	if doc.motors.size() > 0:
		rows.append(_spare("props", "", doc.motors.size(), "prop", low))
	if plant == "spares_count_one":
		for r in rows:
			r["count"] = 1
	var calc := rows.filter(func(r: Dictionary) -> bool: return is_finite(float(r["times"])))
	var grey := rows.filter(func(r: Dictionary) -> bool: return not is_finite(float(r["times"])))
	if plant != "spares_unranked":
		calc.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["times"]) < float(b["times"]))
	else:
		calc.reverse()
	out["rows"] = calc + grey
	out["ok"] = true
	return out


## Which margin a crash row sets for the spares: its kind, with a screwed joint split into the motor mount and the frame's own joints,
## so a frame screw is never shown the motor screw's margin.
static func margin_key(r: Dictionary) -> String:
	if str(r["kind"]) != "joint":
		return str(r["kind"])
	return JOINT_MOTOR if str(r.get("joint_kind", "")) == JointStrength.KIND_MOTOR else JOINT_FRAME


static func _spare(part: String, size: String, count: int, kind: String, low: Dictionary, key := "") -> Dictionary:
	var m: Dictionary = low.get(kind if key == "" else key, {})
	return {"part": part, "size": size, "count": count, "kind": kind, "times": float(m.get("times", NAN)), "case": str(m.get("case", "")),
		"weakest": str(m.get("part", "")), "tag": str(m.get("tag", SourceTag.NOT_SOURCED)),
		"note": NOT_MODELLED if m.is_empty() else ("weakest: %s, %s times over in the %s" % [m["part"], PushCases.times_number(float(m["times"])), str(m["case"]).to_lower()])}
