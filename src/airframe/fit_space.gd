class_name FitSpace
extends RefCounted
## Fit and space (frame work item 12). No UI here: `report` answers a list of SPOTS, each a place on the frame and what is or is not
## known there, which the 3D view marks and the list names. Warn, never clamp or block: nothing here changes the design.
##
## ## 1. The prop gap with the arm bent
##
## PropHeight's gaps (prop to plate, prop to arm, prop to prop) are measured on an unloaded frame. Under a push the arm bends and its
## motor end moves by the tip movement PushCases already works out (`apply`'s `tip_m`, F / k on the arm's own beam): up under thrust
## (full throttle, hard turn), down on a flat landing. The prop rides on the motor, so it moves by the same amount. The body plates and
## standoffs are the reference the arms bend from, so they stay. ANOTHER ARM under the prop bends too, somewhere between nothing (at
## its root) and its own tip movement (at its tip): the place the prop reaches over is not stored, so the worse end is taken and the
## figure is an upper bound on the closing, said so. Two props move by their own arms' tip movements.
##   bent gap = gap + (prop's movement - part's movement) on the side the prop passes
## A bent gap under 0 CLOSES (red), one inside PropHeight's estimate allowance is CLOSE (amber), the rest clear. The heights rest on
## PropHeight's estimates (the motor's boss, bell and adapter, the prop's thickness): the gap's tag is theirs, the bend's is derived.
## The disc tilts with the bent arm: the same beam gives the tip slope (1.5 x move / free length for the uniform end-loaded beam), and a
## blade point x mm outward along the arm from the motor's axis rises a further slope x x. Over the body the point that meets the plate is
## the inboard blade tip (x = -prop radius), so on a landing (arm end down) the tilt LIFTS that tip and on full throttle it lowers it.
## Not included: blade bending (no blade stiffness is published); said on every row. The amber allowance is PropHeight's own 25 % of its
## estimated mount height, the app's figure and not a sourced one; every row says so.
##
## ## 2. Plug, wire and tool space
##
## Plugs: a plug is checked only where the part's own data names it (`connector`); every board part in the catalogue names none, so those
## are GREY, named at their part. A named JST SH 1.0 / GH 1.25 is checked as a top-entry board plug (mated height + the wire's turn); the
## battery plug (the pack's connector, XT60 / XT30) as a plug on its lead out past the rearmost standoffs (face vs the plate gap and the
## standoff gap, then its length plus the lead's turn behind them). Sizes from the maker drawings, the turn from NASA-STD-8739.4A's 3 x OD
## minimum bend radius (`fit_sources.json`); a family with no opened drawing is grey with the reason.
## Tools: every screw the drawing stores (`hardware`, kind screw, with its head) is checked for a hex key: the key size from the head's
## standard (ISO 4762 socket, ISO 7380-1 button, `fit_sources.json`), the key's short leg l2 from ISO 2936. The key goes in along the
## screw's axis from the head; the column it needs is the short leg's length, as wide as the key's corners. A plate over that column
## (not a hole in it wide enough for the key) closer than l2 BLOCKS the key. The battery is not counted (it comes off to reach a
## screw); the props are not counted (they come off). Motor screws are not in the drawing's hardware list: grey.
##
## ## 3. The camera cage
##
## Each camera class with a published box (`fit_sources.json`) is fitted at the front of the bottom plate, the camera bay, at the
## build's uptilt: its width against the clear width between the standoffs or side plates beside it, and its standing height when
## tipped (l sin t + h cos t, the published box under `Build.camera_tilt_transform`) against the clear height between the plates
## when the top plate covers it. Which of the three published numbers is the width, height or depth is not published: every order
## is tried, and when the orders disagree the answer is grey. A class with no published box is grey. Lens to prop: a lens field of
## view is not published (P10c), so no lens clearance is claimed; the Video tab ranks what is in the picture.

const STATE_CLASH := "clash"
const STATE_CLOSE := "close"
const STATE_CLEAR := "clear"
const STATE_GREY := "grey"

const GROUP_PROP := "prop gap"
const GROUP_PLUG := "plugs and wires"
const GROUP_TOOL := "tool space"
const GROUP_CAMERA := "camera"

const PUSHES := [PushCases.FULL, PushCases.PULL, PushCases.LANDING]
const PUSH_WORDS := {PushCases.FULL: "at full throttle", PushCases.PULL: "in a hard turn", PushCases.LANDING: "on a flat landing"}
const SOURCES_PATH := "res://data/fit_sources.json"
const NOT_INCLUDED := "Not included: the blades bending (no blade stiffness is published)."
const PLUG_PARTS := ["flight_controller", "esc", "vtx", "camera", "receiver"]
const PLUG_NAMES := {"flight_controller": "flight controller", "esc": "ESC", "vtx": "video transmitter", "camera": "camera", "receiver": "receiver"}

## A test seam: names one deliberately wrong calculation (tests/test_fit_space.gd). Always "" in the app.
static var plant := ""
static var _sources := {}


static func sources() -> Dictionary:
	if _sources.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCES_PATH))
		_sources = parsed if parsed is Dictionary else {}
	return _sources


## Every spot of this design: `{ok, reason, items, counts}`. `items` are `{id, group, state, title, text, at_mm, z_mm, tag, values}`;
## `counts` how many of each state.
static func report(session: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var inp := FrameTestReport.inputs_of(session, catalog)
	return report_of(inp)


static func report_of(inp: Dictionary) -> Dictionary:
	var out := {"ok": false, "reason": "", "items": [], "counts": {}}
	var doc: AirframeDocument = inp.get("shape_doc")
	var build: Build = inp.get("build")
	if doc == null or build == null:
		out["reason"] = "no drawn frame"
		return out
	var items: Array = []
	items.append_array(bent_gaps(doc, build, _arms_of(inp)))
	items.append_array(plug_spots(doc, build))
	items.append_array(tool_access(doc))
	items.append_array(camera_fit(doc, build))
	var counts := {STATE_CLASH: 0, STATE_CLOSE: 0, STATE_CLEAR: 0, STATE_GREY: 0}
	for it in items:
		var st := str(it["state"])
		if plant == "grey_counted_as_clash" and st == STATE_GREY:
			st = STATE_CLASH
		counts[st] = int(counts[st]) + 1
	out["ok"] = true
	out["items"] = items
	out["counts"] = counts
	return out


static func _arms_of(inp: Dictionary) -> Array:
	if inp.get("arms_doc") == null or bool(inp.get("moulded", false)):
		return []
	return FrameTestReport.push_arms(inp, ArmStrength.arm_set(inp["arms_doc"], inp["materials"]) if not bool(inp.get("tube", false)) else {})


static func _spot(id: String, group: String, state: String, title: String, text: String, at: Vector2, z: float, tag: String, values := {}) -> Dictionary:
	return {"id": id, "group": group, "state": state, "title": title, "text": text, "at_mm": at, "z_mm": z, "tag": tag, "values": values}


static func _n(v: float) -> String:
	return PropHeight._n(v)


static func _n_signed(v: float) -> String:
	return ("+" if v >= 0.0 else "-") + _n2(absf(v))


static func _n2(v: float) -> String:
	return "%.2f" % v


static func _n_fine(v: float) -> String:
	return "%.4f" % v


## The amber allowance's own words: it is PropHeight's 25 % of its estimated mount height, the app's figure, not a sourced one.
static func allowance_text(u_mm: float) -> String:
	if plant == "allowance_unlabelled":
		return "The estimate could hide %s mm." % _n(u_mm)
	return "Amber inside %s mm: the app's own allowance (PropHeight's %d %% of the %s mm estimated mount height), not a sourced figure." % [
		_n2(u_mm), roundi(PropHeight.SPREAD * 100.0), _n2(u_mm / PropHeight.SPREAD)]


# ---- 1. prop gaps with the arm bent ----------------------------------------------------------------------------------------------

## The tip movement of each motor's arm under push `id`, mm, signed (+ up): one per motor of `doc`. Empty when the push is not known.
static func tip_moves_mm(doc: AirframeDocument, build: Build, arms: Array, id: String) -> Array:
	var out: Array = []
	for r in tip_bends(doc, build, arms, id):
		out.append(float(r["move_mm"]))
	return out


## Each motor's arm-end bend under push `id`: `{move_mm, slope, free_mm}` (move signed, + up; slope = the arm's tip slope, rad, + rising
## outward), one per motor of `doc`. The slope is the uniform end-loaded beam's 1.5 x move / free length (PushCases' own small-bend
## relation): the arm's section varies, so it is that beam's slope, said so. Empty when the push is not known.
static func tip_bends(doc: AirframeDocument, build: Build, arms: Array, id: String) -> Array:
	var ctx := PushCases.context_of_build(build)
	if not bool(ctx["known"]) or arms.is_empty():
		return []
	var ans := PushCases.evaluate(id, ctx, arms, PushCases.default_inputs())
	if not bool(ans["case"]["known"]):
		return []
	var dir_sign := 1.0 if str(ans["case"]["direction"]) == PushCases.UP else (-1.0 if str(ans["case"]["direction"]) == PushCases.DOWN else 0.0)
	if plant == "direction_ignored":
		dir_sign = 1.0
	var out: Array = []
	for m in doc.motors:
		var c := AirframeDocument.point_of(m["position_mm"])
		var best := INF
		var move := 0.0
		var free_mm := 0.0
		for row in ans["arms"]:
			var res: Dictionary = row["result"]
			if not bool(res.get("known", false)):
				continue
			for t in (row["arm"] as Dictionary).get("tips", []):
				var d := (t as Vector2).distance_to(c)
				if d < best:
					best = d
					move = float(res["tip_m"]) * 1000.0
					free_mm = float(res.get("free_length_m", 0.0)) * 1000.0
		if plant == "tip_in_metres":
			move *= 0.001
		var mv := dir_sign * move
		var slope := 1.5 * mv / free_mm if free_mm > 0.0 else 0.0
		if plant == "tilt_left_out":
			slope = 0.0
		out.append({"move_mm": mv, "slope": slope, "free_mm": free_mm})
	return out


## How far the blade point at `p` (mm, plan) rises when motor `c`'s arm bends by `bend`: the axis moves with the arm end, and the disc
## tilts with the arm's tip slope, so a point `x` mm outward along the arm (from the motor's axis) rises a further slope x x.
static func point_rise_mm(bend: Dictionary, c: Vector2, p: Vector2) -> float:
	var out_dir := c.normalized() if c.length() > 1.0e-6 else Vector2.ZERO
	var x := (p - c).dot(out_dir)
	if plant == "tilt_sign_flipped":
		x = -x
	return float(bend["move_mm"]) + float(bend["slope"]) * x


static func bent_gaps(doc: AirframeDocument, build: Build, arms: Array) -> Array:
	var out: Array = []
	var ph := PropHeight.check(doc, build)
	if not bool(ph["ok"]):
		return out
	var d := float(ph["diameter_mm"])
	var merged := {}
	for id in PUSHES:
		var bends := tip_bends(doc, build, arms, str(id))
		var moves: Array = bends.map(func(b: Dictionary) -> float: return float(b["move_mm"]))
		if moves.is_empty():
			out.append(_spot("bent_%s" % id, GROUP_PROP, STATE_GREY, "Prop gap %s: not calculated" % PUSH_WORDS[id],
				"The arm's bend under this push is not known (needs a complete build and an arm beam), so the bent gap is not calculated.",
				Vector2.ZERO, 0.0, SourceTag.NOT_SOURCED))
			continue
		var max_move := 0.0
		for mv in moves:
			max_move = maxf(max_move, absf(float(mv)))
		for it in ph["items"]:
			var m := int(it["motor"]) - 1
			var own := float(moves[m]) if m < moves.size() else 0.0
			var cm := AirframeDocument.point_of(doc.motors[m]["position_mm"])
			var r_blade := d * 0.5
			var tilt_mm := 0.0   # what the disc's tilt adds at the blade point nearest the part (slope x its distance along the arm)
			var gap := float(it["gap_mm"])
			var change := 0.0
			var bound := false
			var part := ""
			var at := Vector2.ZERO
			var z := 0.0
			if str(it["kind"]) == PropHeight.KIND_PART:
				part = str(it["part"])
				# The part's own movement: none for the body; between 0 and its arm's tip movement for another arm (the worse end).
				var others := [0.0]
				if bool(it.get("is_arm", false)):
					others.append(_arm_move(doc, int(it.get("part_index", -1)), moves))
					bound = true
				change = INF
				# The blade point nearest the body is the inboard tip: prop radius from the axis, toward the frame's centre.
				var own_pt := point_rise_mm(bends[m], cm, _toward_centre(cm, r_blade)) if m < bends.size() else own
				tilt_mm = own_pt - own
				for o in others:
					var rel := own_pt - float(o)
					var c := rel if bool(it["above"]) else -rel
					if plant == "sign_flipped":
						c = -c
					change = minf(change, c)
				at = _toward_centre(AirframeDocument.point_of(doc.motors[m]["position_mm"]), d * 0.5 - float(it["reach_mm"]) * 0.5)
				z = float(it["part_hi"]) if bool(it["above"]) else float(it["part_lo"])
			else:
				var mb := int(it["motor_b"]) - 1
				var ca := AirframeDocument.point_of(doc.motors[m]["position_mm"])
				var cb := AirframeDocument.point_of(doc.motors[mb]["position_mm"])
				# Each disc tilts with its own arm; the points that meet are the blade tips facing each other.
				var own_pt := point_rise_mm(bends[m], ca, ca + (cb - ca).normalized() * r_blade) if m < bends.size() else own
				var other := point_rise_mm(bends[mb], cb, cb + (ca - cb).normalized() * r_blade) if mb < bends.size() else 0.0
				tilt_mm = own_pt - own
				own = own_pt
				part = "prop %d" % (mb + 1)
				# Two props on the same level overlap in plan by design of the check and pass or not by their height difference: the
				# same band at rest, so the bent gap is |own - other| minus one prop thickness. On two levels the upper (level 0) closes
				# on the lower when it moves down relative to it.
				if int(it["level"]) == int(it["level_b"]):
					change = absf(own - other)
				else:
					change = (own - other) if int(it["level"]) == 0 else (other - own)
				at = (ca + cb) * 0.5
				z = float(ph["band"]["hi"])
			var bent := gap + change
			if plant == "move_added_twice":
				bent = gap + 2.0 * change
			var u := float(it["u_mm"])
			var state := STATE_CLASH if bent < 0.0 else (STATE_CLOSE if bent < u else STATE_CLEAR)
			if plant == "allowance_ignored" and state == STATE_CLOSE:
				state = STATE_CLEAR
			var verb := "meets" if state == STATE_CLASH else ("close to" if state == STATE_CLOSE else "clears")
			var who := "prop %d" % (m + 1)
			# A coaxial pair is one motor's two props: name them by level, never "prop 1 clears the prop 1".
			if str(it["kind"]) == PropHeight.KIND_PROP and int(it["motor_b"]) - 1 == m and int(it["level"]) != int(it["level_b"]):
				var up := int(it["level"]) == 0
				who = "%s prop %d" % ["upper" if up else "lower", m + 1]
				part = "%s prop %d" % ["lower" if up else "upper", m + 1]
			var title := "%s %s the %s %s: %s mm" % [who, verb, part, PUSH_WORDS[id], _n2(bent)]
			var move_m := float(moves[m]) if m < moves.size() else 0.0
			var text := "%s gap (%s mm unloaded). The arm end moves %s mm %s and the disc tilts with it (tip slope %s rad, uniform-beam 1.5 x move / free length), which moves the blade point nearest the part a further %s mm, so the prop there moves %s mm%s. %s %s" % [
				title, _n2(gap), _n2(absf(move_m)), "up" if move_m >= 0.0 else "down", _n_fine(float(bends[m]["slope"]) if m < bends.size() else 0.0),
				_n_signed(tilt_mm), _n_signed(move_m + tilt_mm),
				" (another arm under it bends too; the worse end is taken, an upper bound)" if bound else "", allowance_text(u), NOT_INCLUDED]
			# Props that read the same (same push, same part, same bent gap to 0.05 mm) are one row naming them all, with a mark at each.
			var same := "%s|%s|%s|%d" % [id, part, state, roundi(bent * 20.0)]
			if merged.has(same) and str(it["kind"]) == PropHeight.KIND_PART:
				var row: Dictionary = merged[same]
				(row["values"]["motors"] as Array).append(m + 1)
				(row["values"]["more_at"] as Array).append(at)
				continue
			var spot := _spot("bent_%s_m%d_%s" % [id, m + 1, part.replace(" ", "_")], GROUP_PROP, state, title, text, at, z, SourceTag.ESTIMATE,
				{"push": id, "move_mm": float(moves[m]) if m < moves.size() else 0.0, "tilt_mm": tilt_mm, "gap_mm": gap, "bent_mm": bent, "u_mm": u, "upper_bound": bound, "max_move_mm": max_move, "motors": [m + 1], "more_at": []})
			merged[same] = spot
			out.append(spot)
	for spot in out:
		var ms: Array = (spot["values"] as Dictionary).get("motors", [])
		if ms.size() > 1:
			var names := "props %s" % ", ".join(PackedStringArray(ms.map(func(x: int) -> String: return str(x))))
			for t in ["title", "text"]:
				spot[t] = str(spot[t]).replace("prop %d" % int(ms[0]), names).replace(" meets the ", " meet the ").replace(" clears the ", " clear the ")
	return out


static func _arm_move(doc: AirframeDocument, plate_index: int, moves: Array) -> float:
	if plate_index < 0 or plate_index >= doc.plates.size():
		return 0.0
	var outline := AirframeDocument.plate_plan_outline(doc.plates[plate_index])
	for i in doc.motors.size():
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(AirframeDocument.point_of(doc.motors[i]["position_mm"]), outline):
			return float(moves[i]) if i < moves.size() else 0.0
	return 0.0


static func _toward_centre(c: Vector2, by: float) -> Vector2:
	if c.length() < 1.0e-6:
		return c
	return c - c.normalized() * by


# ---- 2. plugs, wires, tools -------------------------------------------------------------------------------------------------------

static func plug_spots(doc: AirframeDocument, build: Build) -> Array:
	var out: Array = []
	var mounts := build.mount_points()
	var fc := _floor_ceiling(doc)
	for key in PLUG_PARTS:
		var part: Dictionary = build.components.get(key, {}) if key in ["camera", "vtx", "receiver"] else (build.fc if key == "flight_controller" else build.esc)
		if part.is_empty():
			continue
		var bay := "camera_bay" if key == "camera" else ("vtx_bay" if key == "vtx" else ("rx_bay" if key == "receiver" else "stack"))
		var mp := MountLayout.by_id(mounts, bay)
		var at := Vector2(mp.position.x, mp.position.z) * 1000.0 if mp != null else Vector2.ZERO
		out.append(board_plug(key, str(part.get("name", part.get("part_id", ""))), part_connector(part), at, fc))
	var conn: Dictionary = build.harness.connector_row(build) if build.harness != null else {}
	var fam := str((conn.get("catalog", {}) as Dictionary).get("family", ""))
	var awg := int(build.harness.value(Harness.MAIN_LEAD_AWG, build)) if build.harness != null else 0
	out.append(battery_plug(doc, fam, awg, fc))
	return out


## The plug family a part names in its own data (`specs.connector` or `catalog.connector`), "" when it names none.
static func part_connector(part: Dictionary) -> String:
	for block in ["specs", "catalog"]:
		var v: Variant = (part.get(block, {}) as Dictionary).get("connector", "")
		if str(v) != "":
			return str(v)
	return ""


static func _plug_row(fam: String) -> Dictionary:
	var row: Dictionary = ((sources().get("plugs", {}) as Dictionary).get("families", {}) as Dictionary).get(fam, {})
	if plant == "xt60_face_shrunk" and fam == "XT60" and row.has("face_mm"):
		row = row.duplicate(true)
		row["face_mm"][0] = float(row["face_mm"][0]) - 1.0   # the review's plant: 15.5 read as 14.5
	return row


static func _bend() -> Dictionary:
	var b: Dictionary = sources().get("bend_radius", {})
	if plant == "bend_left_out":
		b = b.duplicate()
		b["rule_x_od"] = 0.0
	return b


static func _src_text(row: Dictionary) -> String:
	return "%s (%s, page %s, opened %s)" % [str(row.get("source", "")), str(row.get("source_url", "")), str(row.get("page", "")), str(row.get("opened", ""))]


## A board plug (top entry): the mated housing stands `mated_height` on the board and the wire leaves upward, so the room it takes above the
## board is the mated height plus the wire's 90 degree turn (bend radius rule x OD, plus one OD). Checked against the clear height between
## the plates; the board's own height and the boards stacked over it are not counted (no stack heights are stored), so the free figure is
## the most there can be, said so. A part naming no connector is grey.
static func board_plug(key: String, part_name: String, fam: String, at: Vector2, fc: Vector2) -> Dictionary:
	var label := str(PLUG_NAMES[key])
	var z := (fc.x + fc.y) * 0.5
	if fam == "":
		return _spot("plug_%s" % key, GROUP_PLUG, STATE_GREY, "%s plug: part names no connector" % _cap(label),
			"The %s (%s) does not say which plug it uses, so the space its plug and wires need is not calculated." % [label, part_name], at, z, SourceTag.NOT_SOURCED)
	var row := _plug_row(fam)
	if row.is_empty() or str(row.get("kind", "")) != "board":
		return _spot("plug_%s" % key, GROUP_PLUG, STATE_GREY, "%s plug (%s): size not sourced" % [_cap(label), fam],
			"The %s names a %s plug, but no maker drawing of its mated size was opened, so its space is not calculated." % [label, fam], at, z, SourceTag.NOT_SOURCED)
	var od := float(row["wire_od_max_mm"])
	var k := float(_bend().get("rule_x_od", 0.0))
	var bend := k * od + od
	var need := float(row["mated_height_mm"]) + bend
	var gap := fc.y - fc.x
	var free := gap - need
	var state := STATE_CLASH if free < 0.0 else STATE_CLEAR
	var title := "%s plug (%s): %s mm %s" % [_cap(label), fam, _n(absf(free)), "short" if free < 0.0 else "free at most"]
	var text := "%s. The mated plug stands %s mm on the board (%s) and its wire (up to %s mm OD) turns over in %s mm (bend radius %s x OD, %s): %s mm needed in %s mm between the plates. The board's own height and any board above it are not counted, so this is the most room there can be." % [
		title, _n(float(row["mated_height_mm"])), _src_text(row), _n(od), _n(bend), _n(k), _src_text(_bend()), _n(need), _n(gap)]
	return _spot("plug_%s" % key, GROUP_PLUG, state, title, text, at, fc.x + need * 0.5, SourceTag.SOURCED, {"free_mm": free, "need_mm": need, "gap_mm": gap, "family": fam})


## The battery plug on its lead out of the back of the stack, between the plates: the mated plug's face (both ways round) against the plate
## gap and the clear width between the rearmost standoffs, then the plug's least length and the lead's turn up to the pack (bend radius rule
## x the lead's OD, plus one OD) behind them, against any plate in that run. The lead's OD is WireGauge's class-typical silicone jacket, an
## estimate, so the row is tagged an estimate.
static func battery_plug(doc: AirframeDocument, fam: String, awg: int, fc: Vector2) -> Dictionary:
	var rear := _rear_opening(doc)
	var at := Vector2(0.0, float(rear["y"]))
	var z := (fc.x + fc.y) * 0.5
	var row := _plug_row(fam)
	if fam == "" or row.is_empty():
		var why := str(((sources().get("plugs", {}) as Dictionary).get("not_sourced", {}) as Dictionary).get(fam, "no maker drawing of its mated size was opened"))
		return _spot("plug_battery", GROUP_PLUG, STATE_GREY, "Battery plug%s: not sourced" % (" (%s)" % fam if fam != "" else ""),
			"The battery plug%s: %s, so its space is not calculated." % [" (%s)" % fam if fam != "" else "", why], at, z, SourceTag.NOT_SOURCED)
	var face: Array = row["face_mm"]
	var w := float(face[0])
	var h := float(face[1]) if face.size() > 1 else float(face[0])
	var gap := fc.y - fc.x
	# Laid flat (thin side up) unless only the other way fits; with one published side it is tried both ways (a square of that side).
	var free_flat := minf(gap - minf(w, h), float(rear["width"]) - maxf(w, h))
	var free_edge := minf(gap - maxf(w, h), float(rear["width"]) - minf(w, h))
	var free := maxf(free_flat, free_edge)
	var od := float(WireGauge._row(awg)[2]) if awg > 0 else 0.0
	var k := float(_bend().get("rule_x_od", 0.0))
	var run := float(row["length_min_mm"]) + k * od + od
	var blocker := _blocker_behind(doc, rear, run, maxf(w, h), fc)
	var state := STATE_CLASH if free < 0.0 or blocker != "" else STATE_CLEAR
	var title := "Battery plug (%s): %s mm %s" % [fam, _n(absf(free)), "short" if free < 0.0 else "free"] if blocker == "" else "Battery plug (%s): blocked by the %s" % [fam, blocker]
	var text := "%s. The mated plug's face is %s mm (%s); it leaves the stack between the plates (%s mm apart) past the rearmost standoffs (%s mm clear between them): %s mm to spare. Behind them it needs %s mm of run: its least length %s mm plus the %s AWG lead's turn up to the pack, %s x %s mm OD + one OD (%s; the OD is a class-typical silicone jacket, an estimate)%s." % [
		title, " x ".join(PackedStringArray(face.map(func(x: Variant) -> String: return _n(float(x))))), _src_text(row), _n(gap), _n(float(rear["width"])), _n(free),
		_n(run), _n(float(row["length_min_mm"])), str(awg), _n(k), _n(od), _src_text(_bend()), ", and the %s is in it" % blocker if blocker != "" else ", open"]
	return _spot("plug_battery", GROUP_PLUG, state, title, text, at, z, SourceTag.ESTIMATE,
		{"free_mm": free, "gap_mm": gap, "width_mm": float(rear["width"]), "run_mm": run, "od_mm": od, "family": fam, "blocker": blocker})


static func _cap(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1) if t != "ESC" else t


## The rearmost standoff row: `{y, width}` (y the row's rear face, mm; width the clear gap between the pair, INF with nothing beside).
static func _rear_opening(doc: AirframeDocument) -> Dictionary:
	var ymax := -INF
	var pts: Array = []
	for hw in doc.hardware:
		if not str(hw.get("kind", "")).begins_with("standoff") or not (hw as Dictionary).has("position_mm"):
			continue
		var c := AirframeDocument.point_of(hw["position_mm"])
		var r := float(hw.get("across_flats_mm", hw.get("outer_d_mm", 0.0))) * (1.0 / cos(PI / 6.0) if (hw as Dictionary).has("across_flats_mm") else 1.0) * 0.5
		pts.append([c, r])
		ymax = maxf(ymax, c.y)
	var right := INF
	var left := -INF
	var y_face := 0.0
	for pr in pts:
		var c: Vector2 = pr[0]
		if absf(c.y - ymax) > 1.0:
			continue
		y_face = maxf(y_face, c.y + float(pr[1]))
		if c.x >= 0.0:
			right = minf(right, c.x - float(pr[1]))
		else:
			left = maxf(left, c.x + float(pr[1]))
	for p in doc.plates:
		if AirframeDocument.is_upright(p):
			var x := AirframeDocument.plate_x_mm(p)
			if x >= 0.0:
				right = minf(right, x - AirframeDocument.plate_thickness_mm(p) * 0.5)
			else:
				left = maxf(left, x + AirframeDocument.plate_thickness_mm(p) * 0.5)
	return {"y": y_face if is_finite(ymax) else 0.0, "width": right - left}


## A flat plate (not the top or bottom plate the plug runs between) standing in the run behind the rear opening, `width` wide on the
## centreline, at the plug's height between the plates; "" when the run is open.
static func _blocker_behind(doc: AirframeDocument, rear: Dictionary, run: float, width: float, fc: Vector2) -> String:
	var y0 := float(rear["y"])
	var box := PackedVector2Array([Vector2(-width * 0.5, y0), Vector2(width * 0.5, y0), Vector2(width * 0.5, y0 + run), Vector2(-width * 0.5, y0 + run)])
	for p in doc.plates:
		var role := str(p.get("role", ""))
		if role == AirframeDocument.ROLE_TOP or role == AirframeDocument.ROLE_BOTTOM or AirframeDocument.is_upright(p):
			continue
		var lo := AirframeDocument.plate_z_mm(p)
		var hi := lo + AirframeDocument.plate_thickness_mm(p)
		if hi <= fc.x or lo >= fc.y:
			continue
		if not Geometry2D.intersect_polygons(box, AirframeDocument.plate_plan_outline(p)).is_empty():
			return FrameHardware.arm_name(doc, p)
	return ""


## The bottom plate's upper face and the top plate's underside in the drawing, mm (x floor, y ceiling).
static func _floor_ceiling(doc: AirframeDocument) -> Vector2:
	var floor_z := -INF
	var ceiling := INF
	for p in doc.plates:
		var role := str(p.get("role", ""))
		if role == AirframeDocument.ROLE_BOTTOM:
			floor_z = maxf(floor_z, AirframeDocument.plate_z_mm(p) + AirframeDocument.plate_thickness_mm(p))
		elif role == AirframeDocument.ROLE_TOP:
			ceiling = minf(ceiling, AirframeDocument.plate_z_mm(p))
	return Vector2(floor_z if is_finite(floor_z) else 0.0, ceiling if is_finite(ceiling) else INF)


## The hex key a head takes, `{known, s, key, standard, url}` (key = the ISO 2936 row).
static func key_for(head: String, thread_mm: float) -> Dictionary:
	var src := sources()
	var heads: Dictionary = src.get("socket_sizes", {})
	if not heads.has(head):
		return {"known": false}
	var row: Dictionary = heads[head]
	var tkey := PropHeight._n(thread_mm)
	var sizes: Dictionary = row.get("s_mm", {})
	if not sizes.has(tkey):
		return {"known": false}
	var s := float(sizes[tkey])
	var keys: Dictionary = (src.get("hex_keys", {}) as Dictionary).get("sizes", {})
	var kk := PropHeight._n(s)
	if not keys.has(kk):
		return {"known": false}
	return {"known": true, "s": s, "key": keys[kk], "standard": str(row["standard"]), "url": str(row["source_url"])}


static func tool_access(doc: AirframeDocument) -> Array:
	var out: Array = []
	var holes := {}
	for h in doc.hardware:
		if (h as Dictionary).has("position_mm"):
			holes[str(h.get("name", ""))] = AirframeDocument.point_of(h["position_mm"])
	for h in doc.hardware:
		if str(h.get("kind", "")) != "screw":
			continue
		var c: Vector2 = holes.get(str(h.get("hole", "")), Vector2.INF)
		var own := _plate_of(doc, str(h.get("plate", "")))
		var name := str(h.get("name", "screw"))
		if c == Vector2.INF or own < 0:
			continue
		var plate: Dictionary = doc.plates[own]
		var up := str(plate.get("role", "")) != AirframeDocument.ROLE_BOTTOM
		var head_h := float(h.get("head_h_mm", 0.0))
		var face := AirframeDocument.plate_z_mm(plate) + AirframeDocument.plate_thickness_mm(plate) if up else AirframeDocument.plate_z_mm(plate)
		var head_z := face + head_h if up else face - head_h
		var head := str(h.get("head", ""))
		var k := key_for(head, float(h.get("thread_d_mm", 0.0)))
		var label := "%s (M%s %s head)" % [name.replace("_", " "), _n(float(h.get("thread_d_mm", 0.0))), head if head != "" else "unknown"]
		if not bool(k["known"]):
			out.append(_spot("tool_%s" % name, GROUP_TOOL, STATE_GREY, "%s: key size not sourced" % label,
				"No standard row gives the hex key for this head and thread, so the key's length and the room it needs are not known.", c, head_z, SourceTag.NOT_SOURCED))
			continue
		var key: Dictionary = k["key"]
		var l2 := float(key["l2_mm"])
		if plant == "long_leg_used":
			l2 = float(key["l1_mm"])
		var half := float(key["e_max_mm"]) * 0.5
		var free := INF
		var blocker := ""
		for i in doc.plates.size():
			if i == own:
				continue
			var p: Dictionary = doc.plates[i]
			if AirframeDocument.is_upright(p):
				continue
			var lo := AirframeDocument.plate_z_mm(p)
			var hi := lo + AirframeDocument.plate_thickness_mm(p)
			var dist := lo - head_z if up else head_z - hi
			if plant == "side_flipped":
				dist = head_z - hi if up else lo - head_z
			if dist < 0.0:
				continue
			if not _covers(p, c, half):
				continue
			if dist < free:
				free = dist
				blocker = FrameHardware.arm_name(doc, p)
		var side := "above" if up else "below"
		var key_words := "a %s mm hex key (%s; short leg %s mm, ISO 2936)" % [_n(float(k["s"])), k["standard"], _n(l2)]
		var state := STATE_CLASH if free < l2 else STATE_CLEAR
		var title := "%s: key blocked by the %s" % [label, blocker] if state == STATE_CLASH else "%s: key fits" % label
		var text := ("%s: %s needs %s mm straight %s the head; the %s is %s mm %s it." % [title, key_words, _n(l2), side, blocker, _n(free), side]) if state == STATE_CLASH \
			else ("%s: %s has %s %s the head." % [title, key_words, "open space" if not is_finite(free) else "%s mm" % _n(free), side])
		text += " The battery and props are taken off to reach it, so they are not counted; the long leg's swing is not checked."
		out.append(_spot("tool_%s" % name, GROUP_TOOL, state, title, text, c, head_z, SourceTag.SOURCED,
			{"free_mm": free, "need_mm": l2, "key_mm": float(k["s"]), "up": up}))
	out.append(_spot("tool_motor_screws", GROUP_TOOL, STATE_GREY, "Motor screws: not calculated",
		"The motor screws are not in the drawing's hardware list and no motor listing states the head type, so their key and its room are not known.",
		AirframeDocument.point_of(doc.motors[0]["position_mm"]) if not doc.motors.is_empty() else Vector2.ZERO, 0.0, SourceTag.NOT_SOURCED))
	return out


static func _plate_of(doc: AirframeDocument, plate_key: String) -> int:
	var role := plate_key.trim_prefix("plate_")
	for i in doc.plates.size():
		if str(doc.plates[i].get("id", "")) == plate_key:
			return i
	for i in doc.plates.size():
		if str(doc.plates[i].get("role", "")) == role:
			return i
	return -1


## True when plate `p` stands in a key's column at `c` (radius `half`): its outline reaches within `half` and no hole of it lets the key through.
static func _covers(p: Dictionary, c: Vector2, half: float) -> bool:
	var outline := AirframeDocument.plate_plan_outline(p)
	if outline.size() < 3 or FrameHardware.signed_edge_distance_mm(outline, c) <= -half:
		return false
	for hole in AirframeDocument.plate_holes(p):
		var poly: PackedVector2Array = hole
		if poly.size() >= 3 and FrameHardware.signed_edge_distance_mm(poly, c) >= half:
			return false
	return true


# ---- 3. camera cage ---------------------------------------------------------------------------------------------------------------

static func camera_fit(doc: AirframeDocument, build: Build) -> Array:
	var out: Array = []
	var tilt := float(build.assembly_value("camera_tilt_deg"))
	var seat := CameraCage.seat(doc)
	var front := float(seat["pivot_s"])
	var fc := _floor_ceiling(doc)
	var gap := fc.y - fc.x
	var cams: Dictionary = sources().get("cameras", {})
	for cls in ["nano", "micro", "full"]:
		var row: Dictionary = cams.get(cls, {})
		var box: Array = row.get("box_mm", [])
		var title_cls := "%s camera" % ("Full-size" if cls == "full" else cls.capitalize())
		var at := Vector2(0.0, front)
		if box.size() != 3:
			out.append(_spot("camera_%s" % cls, GROUP_CAMERA, STATE_GREY, "%s: not sourced" % title_cls,
				"%s: %s. Its fit in the cage is not calculated." % [title_cls, str(row.get("source", "not sourced"))], at, fc.x + 10.0, SourceTag.NOT_SOURCED))
			continue
		var answers := {}
		var first := {}
		for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]:
			var w := float(box[order[0]])
			var h := float(box[order[1]])
			var l := float(box[order[2]])
			var a := _fit_one(doc, w, h, l, tilt, front, gap)
			answers[str(a["state"])] = true
			if first.is_empty() or (str(a["state"]) == STATE_CLASH and str(first["state"]) != STATE_CLASH):
				first = a
		var src := "%s (%s, opened %s)" % [str(row["source"]), str(row["source_url"]), str(row["opened"])]
		if answers.size() > 1:
			out.append(_spot("camera_%s" % cls, GROUP_CAMERA, STATE_GREY, "%s: depends on which side is the depth" % title_cls,
				"%s: fits one way round and not another (%s), and the maker does not say which of %s is the depth. %s" % [title_cls, str(first["text"]), _box_text(box), src],
				at, fc.x + float(first["h"]) * 0.5, SourceTag.NOT_SOURCED, first))
			continue
		var state := str(first["state"])
		var title := "%s %s" % [title_cls, "does not fit the cage" if state == STATE_CLASH else "fits the cage"]
		out.append(_spot("camera_%s" % cls, GROUP_CAMERA, state, title, "%s at %s° uptilt: %s. Published box %s: %s. Lens to prop clearance is not claimed: no lens field of view is published." % [
			title_cls, _n(tilt), str(first["text"]), _box_text(box), src], at, fc.x + float(first["h"]) * 0.5, SourceTag.SOURCED, first))
	return out


static func _box_text(box: Array) -> String:
	return "%s x %s x %s mm" % [_n(float(box[0])), _n(float(box[1])), _n(float(box[2]))]


## One orientation of a published box at the camera bay: `{state, text, width_clear, standing, gap, h}`.
static func _fit_one(doc: AirframeDocument, w: float, h: float, l: float, tilt_deg: float, front: float, gap: float) -> Dictionary:
	var t := deg_to_rad(tilt_deg if plant != "tilt_ignored" else 0.0)
	var standing := l * sin(t) + h * cos(t)
	if plant == "tilt_cos_sin_swapped":
		standing = l * cos(t) + h * sin(t)
	var depth := l * cos(t) + h * sin(t)
	var y0 := front
	var y1 := front + depth
	# The clear width beside it: the nearest standoff or side plate either side, over the camera's own fore/aft span.
	var right := INF
	var left := -INF
	for hw in doc.hardware:
		if not str(hw.get("kind", "")).begins_with("standoff") or not (hw as Dictionary).has("position_mm"):
			continue
		var c := AirframeDocument.point_of(hw["position_mm"])
		var r := float(hw.get("across_flats_mm", hw.get("outer_d_mm", 0.0))) * (1.0 / cos(PI / 6.0) if (hw as Dictionary).has("across_flats_mm") else 1.0) * 0.5
		if c.y + r < y0 or c.y - r > y1:
			continue
		if c.x >= 0.0:
			right = minf(right, c.x - r)
		else:
			left = maxf(left, c.x + r)
	for p in doc.plates:
		if not AirframeDocument.is_upright(p):
			continue
		var x := AirframeDocument.plate_x_mm(p)
		var half_t := AirframeDocument.plate_thickness_mm(p) * 0.5
		if x >= 0.0:
			right = minf(right, x - half_t)
		else:
			left = maxf(left, x + half_t)
	var clear_w := right - left
	if plant == "width_halved":
		clear_w = (right - left) * 0.5
	var foot := PackedVector2Array([Vector2(-w * 0.5, y0), Vector2(w * 0.5, y0), Vector2(w * 0.5, y1), Vector2(-w * 0.5, y1)])
	var covered := false
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP and not Geometry2D.intersect_polygons(foot, AirframeDocument.plate_plan_outline(p)).is_empty():
			covered = true
	var bits: Array = []
	var state := STATE_CLEAR
	if is_finite(clear_w):
		bits.append("%s mm wide in %s mm between the standoffs" % [_n(w), _n(clear_w)])
		if w > clear_w + CameraCage.FIT_TOLERANCE_MM:
			state = STATE_CLASH
	else:
		bits.append("%s mm wide, nothing beside it" % _n(w))
	if covered and is_finite(gap):
		bits.append("stands %s mm tipped in %s mm between the plates" % [_n(standing), _n(gap)])
		if standing > gap + CameraCage.FIT_TOLERANCE_MM:
			state = STATE_CLASH
	else:
		bits.append("stands %s mm tipped, no top plate over it" % _n(standing))
	return {"state": state, "text": ", ".join(PackedStringArray(bits)), "width_clear": clear_w, "standing": standing, "gap": gap, "h": h, "w": w, "l": l}
