class_name PackMap
extends RefCounted
## The battery map's figures (battery item 8): for each series group, lead and plug, how close it is to its limit in one load
## case from a full pack, as a share of that limit (1 = at it). Groups come from PackCells, leads and plug from HarnessChecks'
## own segments and ratings. What has no figure is NAN and says why; nothing is filled in.

const CASES := ["hover", "cruise", "punch", "climb"]
const CASE_NAMES := {"hover": "Hover", "cruise": "Cruise", "punch": "10 s punch", "climb": "30 s full climb"}
const JOINTS_WHY := "not calculated (the joints inside the pack are not modelled yet)"


## [{id, name, group ([series indices] or []), share (NAN = not calculated), reason}], the closest to its limit first,
## the ones not calculated last.
static func parts(build: Build, case_id: String) -> Array:
	var out: Array = []
	if not build.absent.is_empty() or not build.can_hover():
		return out
	var ctx := PackCells.context(build)
	var lay: Dictionary = ctx["lay"]
	var packs := PackCells.groups(lay, PackCells.entries(build))
	var long := case_id in ["hover", "cruise"]
	var r: Dictionary
	if long:
		var amps := PowerFigures.hover_draw_a(build) if case_id == "hover" else PackCanHold.cruise_a(build)
		r = PackCells.steady(ctx, packs, amps, PackCanHold.air_mps(build, case_id), true)
	else:
		r = PackCells.run(ctx, packs, PackUnderLoad.at_throttle(build, build.max_throttle_fraction()),
			PackLoadCases.PUNCH_S if case_id == "punch" else PackLoadCases.CLIMB_S, 0.0, build.field_wind_mps)
	var held := PackCanHold.fitted(build)
	var cell_a := float(held["printed_a"]) / int(lay["parallel"]) if held["ok"] else 0.0
	var worst_a := 0.0
	for g in r["groups"]:
		worst_a = maxf(worst_a, g["draw_a"])
		var shares := {"voltage": float(g["share_v"])}
		if ctx["thermal"]:
			shares["heat"] = float(g["share_h"])
		if cell_a > 0.0:
			shares["current"] = float(g["peak_a"]) / cell_a
		var top := "voltage"
		for k in shares:
			if float(shares[k]) > float(shares[top]):
				top = k
		var words := {"voltage": "voltage drop takes %s of the room to the %.1f V low limit" % [percent(shares[top]), lay["floor_v"]],
			"heat": "temperature rise takes %s of the room to %.0f °C" % [percent(shares[top]), ctx["limit"]],
			"current": "a cell gives %s of its printed current" % percent(shares[top])}
		out.append({"id": "group%d" % int(g["members"][0]), "name": group_name(g["members"]), "group": g["members"],
			"share": float(shares[top]), "reason": words[top]})
	for segment in HarnessChecks.segments(build):
		var amps := worst_a * float(segment["current_share"])
		var awg := int(segment["awg"])
		var burst: bool = case_id == "punch" and PackLoadCases.PUNCH_S <= WireGauge.BURST_S
		var rating := WireGauge.burst_a(awg) if burst else WireGauge.ampacity_a(awg)
		out.append(_part(String(segment["id"]), "%s, %d AWG" % [segment["label"], awg], amps, rating,
			"carries %s A of the %s A it is rated for (estimate)" % [PowerFigures.amps_text(amps), PowerFigures.amps_text(rating)],
			"not calculated (no rating for this wire)"))
	var row := HarnessChecks.connector_row(build)
	var rating_a := float((row.get("specs", {}) as Dictionary).get("continuous_a", 0.0))
	var plug := "Plug" if row.is_empty() else "%s plug" % String(row.get("name", "Battery")).replace(" plug", "")
	out.append(_part("plug", plug, worst_a, rating_a,
		"carries %s A of its %s A continuous rating" % [PowerFigures.amps_text(worst_a), PowerFigures.amps_text(rating_a)],
		"not calculated (no plug, or no current rating for it)"))
	out.append({"id": "joints", "name": "Joints inside the pack", "group": [], "share": NAN, "reason": JOINTS_WHY})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_nan(a["share"]) or is_nan(b["share"]):
			return not is_nan(a["share"])
		return a["share"] > b["share"])
	return out


static func _part(id: String, name: String, amps: float, rating: float, why: String, unknown: String) -> Dictionary:
	var known := rating > 0.0
	return {"id": id, "name": name, "group": [], "share": amps / rating if known else NAN, "reason": why if known else unknown}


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
