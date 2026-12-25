class_name FirstBreak
extends RefCounted
## The one answer to "what breaks first" (frame work item 6): the weakest of the arms' places AND the bolted joints, for the push chosen on the Arms tab, worked
## out once per change from the stored rows (the strength map's listed places and the "Bolts and holes" rows) and stored on the strength map block. The 3D panel's
## line, the map line under the headline, the headline's own figure and its marker all read this one record; none of them re-derives it.
##
## `compute` returns `{}` when nothing is pushed or nothing could be worked out, else
## `{which: "arm"|"joint", times, word, name, tied, text, inst (the arm drawing the marker stands on, or -1), arm, s_mm, joint (id, "" for an arm), at (plan mm of a
## joint, else ZERO), tag (a joint's weakest check's tag, else ""), arm_times (the arm's own, NAN if none), joint_times (the weakest joint's, NAN if none)}`.
## A joint is first only when it is STRICTLY weaker than the arm's weakest place: a tie goes to the arm. A body plate place (item 7:
## `which` "body", with `plate` and `spot`) is first only when strictly weaker than both.

const ARM := "arm"
const JOINT := "joint"
const BODY := "body"
const HARDWARE := "hardware"


## `insts`: the map's arm drawings, `[{arm, inst, dir, name}]`; `is_pushed` takes an `inst` and says whether the push reaches it.
static func compute(map: Dictionary, insts: Array, is_pushed: Callable, joint_rows: Array, body: Dictionary = {}, hardware: Dictionary = {}) -> Dictionary:
	var arm := _arm_candidate(map, insts, is_pushed)
	var jnt := _joint_candidate(joint_rows)
	var bod := _body_candidate(body)
	var bod_t := float(bod["times"]) if not bod.is_empty() else NAN
	var arm_t := float(arm["times"]) if not arm.is_empty() else NAN
	var jnt_t := float(jnt["times"]) if not jnt.is_empty() else NAN
	var out := {}
	if not jnt.is_empty() and (arm.is_empty() or jnt_t < arm_t):
		out = jnt
	elif not arm.is_empty():
		out = arm
	# A body plate place is first only when strictly weaker than both (a tie goes to the arm, then the joint).
	if not bod.is_empty() and (out.is_empty() or bod_t < float(out["times"])):
		out = bod
	# A standoff (item 8: bending, buckling, thread stripping) is first only when strictly weaker than everything above.
	var hw := _hardware_candidate(hardware)
	if not hw.is_empty() and (out.is_empty() or float(hw["times"]) < float(out["times"])):
		out = hw
	if out.is_empty():
		return {}
	out["arm_times"] = arm_t
	out["joint_times"] = jnt_t
	out["body_times"] = bod_t
	return out


## The weakest calculated standoff check (`HardwareStrength.for_answer`), as a candidate.
## Standoff bending is IN (item 8 fix): it is the one standoff tie figure (`BodyPlates.standoff_tie`), the same the body text names, and a
## standoff that yields is a broken part whatever the plates then carry, so below 1x it is a Fail and can go first.
static func _hardware_candidate(hardware: Dictionary) -> Dictionary:
	var w := HardwareStrength.weakest(hardware)
	if w.is_empty():
		return {}
	var t := float(w["times"])
	var upper := str(hardware.get("case", "")) in JointStrength.IMPACT_CASES
	var word := PushCases.verdict(t, true, upper)
	var name := str(w["label"]).to_lower()
	# The line names the part exactly as `name` does, so the headline, legend, list and line all carry the same words.
	var text := ("Weakest place: the standoffs (%s), holds %s times over" % [name, PushCases.times_number(t)]) if word == PushCases.VERDICT_HOLDS \
		else ("Breaks first: the standoffs (%s), %s" % [name, word])
	# Item 8e: every standoff check this push has, by name, so "right at its limit" (bending) and the Hardware tab's buckling 58.5x read
	# as two checks, not one figure contradicting another.
	var named := standoff_checks_text(hardware)
	if named != "":
		# The checks list already names the worst check, so the headline drops its own copy ("standoff bending" said twice).
		text = (("Weakest place: the standoffs, holds %s times over" % PushCases.times_number(t)) if word == PushCases.VERDICT_HOLDS
			else ("Breaks first: the standoffs, %s" % word)) + " (%s)" % named
	return {"which": HARDWARE, "times": t, "word": word, "name": "standoffs (%s)" % name, "tied": 1, "inst": -1, "arm": -1, "s_mm": 0.0, "joint": "",
		"at": w.get("at", Vector2.ZERO), "tag": str(w["tag"]), "check": str(w["id"]), "text": text}


## Every calculated standoff check of one push, by name: "standoff bending 1.0025x; buckling 58.5x" ("" when none is calculated).
## Four decimals within half a percent of 1 (`PushCases.limit_number`), so a check right at its limit says which side it is on.
static func standoff_checks_text(hardware: Dictionary) -> String:
	var parts: PackedStringArray = []
	for c in hardware.get("checks", []):
		if str(c.get("state", "")) != HardwareStrength.OK or not (str(c["id"]) in HardwareStrength.STANDOFF_IDS) or not is_finite(float(c["times"])):
			continue
		var label := str(c["label"]).to_lower()
		if not parts.is_empty():
			label = label.trim_prefix("standoff ")
		parts.append("%s %sx" % [label, PushCases.limit_number(float(c["times"]))])
	return "; ".join(parts)


## The weakest calculated place of the body plates (`BodyPlates.for_answer`), as a candidate.
static func _body_candidate(body: Dictionary) -> Dictionary:
	var w := BodyPlates.weakest(body)
	if w.is_empty():
		return {}
	var t := float(w["times"])
	var word := PushCases.verdict(t, true, bool(body.get("upper", false)))
	var text := ""
	match word:
		PushCases.VERDICT_HOLDS:
			text = "Weakest place: %s, holds %s times over" % [str(w["name"]), PushCases.times_number(t)]
		PushCases.VERDICT_BREAKS, PushCases.VERDICT_COULD_BREAK, PushCases.VERDICT_LIMIT:
			text = "Breaks first: %s, %s" % [str(w["name"]), word]
			if str(w.get("fails_text", "")) != "":
				text += ": " + str(w["fails_text"])
		_:
			text = "Weakest place: %s, %s" % [str(w["name"]), word]
	return {"which": BODY, "times": t, "word": word, "name": str(w["name"]), "tied": 1, "inst": -1, "arm": -1, "s_mm": 0.0, "joint": "",
		"at": w["at"], "tag": SourceTag.ESTIMATE if str(w["spot"]) != "" else SourceTag.DERIVED, "plate": int(w["plate"]), "spot": str(w["spot"]), "text": text, "fails_text": str(w.get("fails_text", ""))}


## The same answer without a screen: for the Tests tab's "Weakest place" row, which needs no strength-map block. `answer` is `PushCases.evaluate` for the chosen push,
## `ctx` the build's context (`JointStrength.with_motor`). Arms are not told apart by their drawing here (each listed arm counts as pushed, facing the same way).
static func for_answer(document: AirframeDocument, materials: FrameMaterials, ctx: Dictionary, answer: Dictionary) -> Dictionary:
	var map := StrengthMap.of_answer(answer)
	var insts: Array = []
	for i in (map.get("arms", []) as Array).size():
		insts.append({"arm": i, "inst": i, "dir": Vector2.RIGHT, "name": ""})
	var rows: Array = []
	if document != null and materials != null and bool(answer.get("case", {}).get("known", false)):
		rows = JointStrength.for_case(document, materials, JointStrength.find(document), answer, ctx)
	var body := BodyPlates.for_answer(document, materials, answer) if document != null and materials != null else {}
	var hardware := HardwareStrength.for_answer(document, materials, answer, body) if document != null and materials != null else {}
	return compute(map, insts, func(_i: int) -> bool: return true, rows, body, hardware)


static func _arm_candidate(map: Dictionary, insts: Array, is_pushed: Callable) -> Dictionary:
	if not bool(map.get("known", false)) or (map["points"] as Array).is_empty() or insts.is_empty():
		return {}
	var pt: Dictionary = map["points"][0]
	var prof: Dictionary = map["arms"][int(pt["arm"])]["profile"]
	var word := PushCases.verdict(float(pt["times"]), bool(prof["strength_known"]), bool(map.get("upper_limit", false)))
	var name := str((map["arms"][int(pt["arm"])]["arm"] as Dictionary).get("name", "arm"))
	# Every pushed arm that is as weak as the first place, at the same distance from its grip: the first to break is one of them, and the one shown is the one
	# whose weak spot is best seen from the default camera.
	var tied: Array = []
	for a in insts:
		if is_pushed.call(int(a["inst"])) and ties(map, int(a["arm"]), pt):
			tied.append(a)
	if tied.is_empty():
		return {}
	var pick: Dictionary = StrengthColours3D.best_seen(tied, float(pt["s_mm"]))
	var pick_name := str(pick.get("name", "")) if str(pick.get("name", "")) != "" else name
	var text := StrengthColours3D.first_text(pick_name, float(pt["s_mm"]), str(pt["kind"]), word, float(pt["times"]), tied.size())
	# ONE ARM FIGURE (item 7e): the bending profile's weakest place, unless the arm's own verdict (twisting included, PushCases) is lower;
	# then that figure is the arm's, and the line says twisting decides.
	var t := float(pt["times"])
	var own := float(map["arms"][int(pt["arm"])].get("times", NAN))
	if not is_nan(own) and own < t and str(map["arms"][int(pt["arm"])].get("decided_by", "")) == "twisting":
		t = own
		word = PushCases.verdict(t, bool(prof["strength_known"]), bool(map.get("upper_limit", false)))
		text = "Weakest place: %s, twisting decides, %s%s" % [pick_name, PushCases.times_over_text(t, bool(map.get("upper_limit", false))) if word != PushCases.VERDICT_HOLDS else "holds %s" % PushCases.times_over_text(t), "; all %d arms alike" % tied.size() if tied.size() > 1 else ""]
	return {"which": ARM, "times": t, "word": word, "name": pick_name, "tied": tied.size(), "inst": int(pick["inst"]), "arm": int(pick["arm"]),
		"s_mm": float(pt["s_mm"]), "joint": "", "at": Vector2.ZERO, "tag": "", "text": text}


static func _joint_candidate(rows: Array) -> Dictionary:
	var best := INF
	for r in rows:
		if str(r["state"]) == "ok" and not is_nan(float(r["times"])):
			best = minf(best, float(r["times"]))
	if is_inf(best):
		return {}
	var tied: Array = []
	for r in rows:
		if str(r["state"]) == "ok" and absf(float(r["times"]) - best) <= 1.0e-9 * maxf(absf(best), 1.0):
			var tip: Vector2 = r.get("tip_mm", Vector2.ZERO)
			var at: Vector2 = r["position_mm"]
			tied.append({"dir": (tip - at).normalized() if tip.distance_to(at) > 0.0 else Vector2.RIGHT, "row": r})
	var pick: Dictionary = StrengthColours3D.best_seen(tied, 0.0)
	var row: Dictionary = pick["row"]
	var upper := str(row["case"]) in JointStrength.IMPACT_CASES
	var word := PushCases.verdict(best, true, upper)
	var w: Dictionary = row["worst"]
	var where := "%s, %s" % [JointRings.title_of(row), str(w["label"]).to_lower()]
	var alike := "" if tied.size() < 2 else "; all %d alike" % tied.size()
	var text := ""
	match word:
		PushCases.VERDICT_HOLDS:
			text = "Weakest place: %s, holds %s times over%s" % [where, PushCases.times_number(best), alike]
		PushCases.VERDICT_BREAKS, PushCases.VERDICT_COULD_BREAK, PushCases.VERDICT_LIMIT:
			text = "Breaks first: %s, %s%s" % [where, word, alike]
		_:
			text = "Weakest place: %s, %s%s" % [where, word, alike]
	return {"which": JOINT, "times": best, "word": word, "name": JointRings.title_of(row), "tied": tied.size(), "inst": -1, "arm": -1, "s_mm": 0.0, "joint": str(row["joint"]),
		"at": row["position_mm"], "tag": str(w["tag"]), "text": text}


## Whether arm `arm` of the map has a listed place as weak as `pt` at the same distance from its grip (its own arm always does).
static func ties(map: Dictionary, arm: int, pt: Dictionary) -> bool:
	if arm == int(pt["arm"]):
		return true
	for p in map["points"]:
		if int(p["arm"]) == arm and absf(float(p["times"]) - float(pt["times"])) <= 1.0e-9 * maxf(absf(float(pt["times"])), 1.0) \
				and absf(float(p["s_mm"]) - float(pt["s_mm"])) <= 1.0e-6:
			return true
	return false
