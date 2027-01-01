class_name PackMap
extends RefCounted
## The battery map's figures (battery item 8): for each series group, lead and plug, how close it is to its limit in one load
## case from a full pack, as a share of that limit (1 = at it). Groups come from PackCells, leads and plug from HarnessChecks'
## own segments and ratings. What has no figure is NAN and says why; nothing is filled in.

const CASES := ["hover", "cruise", "punch", "climb"]
const CASE_NAMES := {"hover": "Hover", "cruise": "Cruise", "punch": "10 s punch", "climb": "30 s full climb"}
const JOINTS_WHY := "not calculated (the joints inside the pack are not modelled yet)"


## [{id, name, group ([series indices] or []), share (NAN = not calculated), reason, all_time, seconds}]. `all_time`: a short
## case (`seconds` long) held against a rating for all the time, the only one there is; that limit does not apply to the case,
## so such a part is never "first to give up" (`first_of`). Order: those over that rating first, as the thing to look at,
## then the closest to its limit, the ones not calculated last.
static func parts(build: Build, case_id: String) -> Array:
	var out: Array = []
	if not build.absent.is_empty() or not build.can_hover() or not build.battery_extras.is_empty():
		return out
	var ctx := PackCells.context(build)
	var lay: Dictionary = ctx["lay"]
	var packs := PackCells.groups(lay, PackCells.entries(build))
	var long := case_id in ["hover", "cruise"]
	var r: Dictionary
	if long:
		var amps := PowerFigures.hover_draw_a(build) if case_id == "hover" else PackCanHold.cruise_a(build)
		r = PackCells.steady(ctx, packs, amps, PackCanHold.air_mps(build, case_id), true, true)
	else:
		r = PackCells.run(ctx, packs, PackUnderLoad.at_throttle(build, build.max_throttle_fraction()),
			PackLoadCases.PUNCH_S if case_id == "punch" else PackLoadCases.CLIMB_S, 0.0, build.field_wind_mps, false, true)
	var held := PackCanHold.fitted(build)
	# A rating is so many amps for each Ah (its C figure), so a cell short of capacity is due less current than the others.
	var printed_c := float(held["printed_a"]) / (float(lay["mah"]) / 1000.0 * int(lay["parallel"])) if held["ok"] else 0.0
	var worst_a := 0.0
	for g in r["groups"]:
		worst_a = maxf(worst_a, g["draw_a"])
		var shares := {"voltage": float(g["share_v"])}
		if ctx["thermal"]:
			shares["heat"] = float(g["share_h"])
		if printed_c > 0.0:
			shares["current"] = float(g["peak_c"]) / printed_c
		var top := "voltage"
		for k in shares:
			if float(shares[k]) > float(shares[top]):
				top = k
		var words := {"voltage": "voltage drop takes %s of the room to the %.1f V low limit" % [percent(shares[top]), lay["floor_v"]],
			"heat": "temperature rise takes %s of the room to %.0f °C" % [percent(shares[top]), ctx["limit"]],
			"current": "a cell gives %s of the printed current for its capacity" % percent(shares[top])}
		out.append({"id": "group%d" % int(g["members"][0]), "name": group_name(g["members"]), "group": g["members"], "all_time": false,
			"share": float(shares[top]), "reason": words[top]})
	# A short case is held against the all-the-time rating too, unless it is as short as the wire's own punch figure.
	var held_s := INF if long else PackLoadCases.PUNCH_S if case_id == "punch" else PackLoadCases.CLIMB_S
	if BatteryCard.is_designed(build.battery):
		out.append(_wire("pack_lead", "Pack's own leads", int(build.battery["design"].get("lead_awg", 0)), worst_a, held_s))
	else:
		out.append(_part("pack_lead", "Pack's own leads", worst_a, 0.0, "", "not calculated (their wire size is not known)"))
	for segment in HarnessChecks.segments(build):
		var label := String(segment["label"]).trim_prefix("The ")
		out.append(_wire(String(segment["id"]), label.left(1).to_upper() + label.substr(1), int(segment["awg"]),
			worst_a * float(segment["current_share"]), held_s))
	var row := HarnessChecks.connector_row(build)
	var rating_a := float((row.get("specs", {}) as Dictionary).get("continuous_a", 0.0))
	var plug := "Plug" if row.is_empty() else "%s plug" % String(row.get("name", "Battery")).get_slice(" pair", 0)
	out.append(_part("plug", plug, worst_a, rating_a, _carries(worst_a, rating_a, held_s),
		"not calculated (no plug, or no current rating for it)", not long))
	out.append({"id": "joints", "name": "Joints inside the pack", "group": [], "all_time": false, "share": NAN, "reason": JOINTS_WHY})
	for part in out:
		part["seconds"] = held_s
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_look(a) != is_look(b):
			return is_look(a)
		if is_nan(a["share"]) or is_nan(b["share"]):
			return not is_nan(a["share"])
		return a["share"] > b["share"])
	return out


## Over a rating for all the time in a case shorter than that.
static func is_look(row: Dictionary) -> bool:
	return row["all_time"] and is_over(row["share"])


## The first to give up: the highest share of a limit that applies to this case. {} when none is known.
static func first_of(rows: Array) -> Dictionary:
	for row in rows:
		if not row["all_time"] and not is_nan(row["share"]):
			return row
	return {}


## The parts that reach their limit with the first, as on the Cells tab: within PackCells.TIE_SHARE of its share. More than
## one, and none is first.
static func tied_first(rows: Array) -> Array:
	var first := first_of(rows)
	if first.is_empty():
		return []
	var least := float(first["share"]) * (1.0 - PackCells.TIE_SHARE) - 1e-9
	return rows.filter(func(r: Dictionary) -> bool: return not r["all_time"] and not is_nan(r["share"]) and float(r["share"]) >= least)


static func _wire(id: String, label: String, awg: int, amps: float, held_s: float) -> Dictionary:
	var burst := held_s <= WireGauge.BURST_S
	var rating := WireGauge.burst_a(awg) if burst else WireGauge.ampacity_a(awg)
	if burst:
		held_s = INF
	return _part(id, "%s, %d AWG" % [label, awg], amps, rating, _carries(amps, rating, held_s), "not calculated (no rating for this wire)",
		not is_inf(held_s))


static func _carries(amps: float, rating: float, held_s: float) -> String:
	return "carries %s A, rated %s A%s" % [PowerFigures.amps_text(amps), PowerFigures.amps_text(rating),
		"" if is_inf(held_s) else " for all the time; what it takes for %.0f s is not known" % held_s]


static func _part(id: String, name: String, amps: float, rating: float, why: String, unknown: String, all_time := false) -> Dictionary:
	var known := rating > 0.0
	return {"id": id, "name": name, "group": [], "all_time": all_time, "share": amps / rating if known else NAN, "reason": why if known else unknown}


## Past its limit. The app's own current cap may hold a part exactly at it, which is not past it.
static func is_over(share: float) -> bool:
	return share > PackCanHold.CAP_SLACK


static func percent(share: float) -> String:
	return "%.0f%%" % (100.0 * share)


## "Cell group 2", "Cell groups 1, 3 and 4", "All 12 cell groups".
static func group_name(members: Array) -> String:
	if members.size() == 1:
		return "Cell group %d" % (int(members[0]) + 1)
	if members.size() > 4:
		return "%d cell groups alike" % members.size()
	var words := PackedStringArray(members.map(func(s: int) -> String: return str(s + 1)))
	return "Cell groups %s and %s" % [", ".join(words.slice(0, -1)), words[-1]]
