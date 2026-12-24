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
## Not included: the motor tilting with the bent arm (the disc's slope at the tip) and blade bending; said on every row.
##
## ## 2. Plug, wire and tool space
##
## Plugs: no part file (flight controllers, ESCs, transmitters, cameras, receivers, connectors) publishes its plug type, the mated
## plug's size or a cable bend radius, so every plug is GREY, named at its part. Nothing is guessed.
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
const NOT_INCLUDED := "Not included: the motor tilting with the bent arm and the blade bending."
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
		counts[str(it["state"])] = int(counts[str(it["state"])]) + 1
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


# ---- 1. prop gaps with the arm bent ----------------------------------------------------------------------------------------------

## The tip movement of each motor's arm under push `id`, mm, signed (+ up): one per motor of `doc`. Empty when the push is not known.
static func tip_moves_mm(doc: AirframeDocument, build: Build, arms: Array, id: String) -> Array:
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
		for row in ans["arms"]:
			var res: Dictionary = row["result"]
			if not bool(res.get("known", false)):
				continue
			for t in (row["arm"] as Dictionary).get("tips", []):
				var d := (t as Vector2).distance_to(c)
				if d < best:
					best = d
					move = float(res["tip_m"]) * 1000.0
		if plant == "tip_in_metres":
			move *= 0.001
		out.append(dir_sign * move)
	return out


static func bent_gaps(doc: AirframeDocument, build: Build, arms: Array) -> Array:
	var out: Array = []
	var ph := PropHeight.check(doc, build)
	if not bool(ph["ok"]):
		return out
	var d := float(ph["diameter_mm"])
	var merged := {}
	for id in PUSHES:
		var moves := tip_moves_mm(doc, build, arms, str(id))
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
				for o in others:
					var rel := own - float(o)
					var c := rel if bool(it["above"]) else -rel
					if plant == "sign_flipped":
						c = -c
					change = minf(change, c)
				at = _toward_centre(AirframeDocument.point_of(doc.motors[m]["position_mm"]), d * 0.5 - float(it["reach_mm"]) * 0.5)
				z = float(it["part_hi"]) if bool(it["above"]) else float(it["part_lo"])
			else:
				var mb := int(it["motor_b"]) - 1
				var other := float(moves[mb]) if mb < moves.size() else 0.0
				part = "prop %d" % (mb + 1)
				# Two props on the same level overlap in plan by design of the check and pass or not by their height difference: the
				# same band at rest, so the bent gap is |own - other| minus one prop thickness. On two levels the upper (level 0) closes
				# on the lower when it moves down relative to it.
				if int(it["level"]) == int(it["level_b"]):
					change = absf(own - other)
				else:
					change = (own - other) if int(it["level"]) == 0 else (other - own)
				var ca := AirframeDocument.point_of(doc.motors[m]["position_mm"])
				var cb := AirframeDocument.point_of(doc.motors[mb]["position_mm"])
				at = (ca + cb) * 0.5
				z = float(ph["band"]["hi"])
			var bent := gap + change
			if plant == "move_added_twice":
				bent = gap + 2.0 * change
			var u := float(it["u_mm"])
			var state := STATE_CLASH if bent < 0.0 else (STATE_CLOSE if bent < u else STATE_CLEAR)
			if plant == "allowance_ignored" and state == STATE_CLOSE:
				state = STATE_CLEAR
			var title := "prop %d meets the %s %s" % [m + 1, part, PUSH_WORDS[id]] if state == STATE_CLASH else \
				("prop %d close to the %s %s" % [m + 1, part, PUSH_WORDS[id]] if state == STATE_CLOSE else "prop %d clears the %s %s" % [m + 1, part, PUSH_WORDS[id]])
			var text := "%s: arm bends %s mm %s, gap %s mm, %s mm unloaded%s. The gap rests on estimated heights (the estimate could hide %s mm); the bend is derived (push cases). %s" % [
				title, _n(absf(own)), "up" if own >= 0.0 else "down", _n(bent), _n(gap),
				" (another arm under it bends too; the worse end is taken, an upper bound)" if bound else "", _n(u), NOT_INCLUDED]
			# Props that read the same (same push, same part, same bent gap to 0.05 mm) are one row naming them all, with a mark at each.
			var same := "%s|%s|%s|%d" % [id, part, state, roundi(bent * 20.0)]
			if merged.has(same) and str(it["kind"]) == PropHeight.KIND_PART:
				var row: Dictionary = merged[same]
				(row["values"]["motors"] as Array).append(m + 1)
				(row["values"]["more_at"] as Array).append(at)
				continue
			var spot := _spot("bent_%s_m%d_%s" % [id, m + 1, part.replace(" ", "_")], GROUP_PROP, state, title, text, at, z, SourceTag.ESTIMATE,
				{"push": id, "move_mm": own, "gap_mm": gap, "bent_mm": bent, "u_mm": u, "upper_bound": bound, "max_move_mm": max_move, "motors": [m + 1], "more_at": []})
			merged[same] = spot
			out.append(spot)
	for spot in out:
		var ms: Array = (spot["values"] as Dictionary).get("motors", [])
		if ms.size() > 1:
			var names := "props %s" % ", ".join(PackedStringArray(ms.map(func(x: int) -> String: return str(x))))
			spot["title"] = str(spot["title"]).replace("prop %d" % int(ms[0]), names)
			spot["text"] = str(spot["text"]).replace("prop %d" % int(ms[0]), names)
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
	var floor_z := _floor_ceiling(doc)
	for key in PLUG_PARTS:
		var part: Dictionary = build.components.get(key, {}) if key in ["camera", "vtx", "receiver"] else (build.fc if key == "flight_controller" else build.esc)
		if part.is_empty():
			continue
		var bay := "camera_bay" if key == "camera" else ("vtx_bay" if key == "vtx" else ("rx_bay" if key == "receiver" else "stack"))
		var mp := MountLayout.by_id(mounts, bay)
		var at := Vector2(mp.position.x, mp.position.z) * 1000.0 if mp != null else Vector2.ZERO
		out.append(_spot("plug_%s" % key, GROUP_PLUG, STATE_GREY, "%s plugs: not sourced" % PLUG_NAMES[key].capitalize(),
			"The %s (%s) publishes no plug type, mated plug size or cable bend radius, so the space its plugs and wires need is not calculated." % [
				PLUG_NAMES[key], str(part.get("name", part.get("part_id", "")))], at, (floor_z.x + floor_z.y) * 0.5, SourceTag.NOT_SOURCED))
	var conn: Dictionary = build.harness.connector_row(build) if build.harness != null else {}
	out.append(_spot("plug_battery", GROUP_PLUG, STATE_GREY, "Battery plug: not sourced",
		"The battery connector%s has no published body or mated size in the part data, and no cable bend radius, so its space is not calculated." % (
			" (%s)" % str(conn.get("name", "")) if not conn.is_empty() else ""), Vector2.ZERO, floor_z.y + 4.0, SourceTag.NOT_SOURCED))
	return out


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
