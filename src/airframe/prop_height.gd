class_name PropHeight
extends RefCounted
## Where the propellers really are in height, and what they pass or strike (frame work item 5, the height rule).
##
## The plan view alone is not enough: a 127 mm prop reaches over a top plate drawn 5 mm above the motors, yet the prop turns on top
## of the motor, which is taller than that. So every prop gets a HEIGHT BAND and every plate, standoff and upright plate a height
## range, both measured in the drawing's own z (mm, up from the bottom plate), and the two are compared wherever they overlap in plan.
##
## ## The prop's height band
##
##   seat   the motor's `z_mm` in the drawing (the arm's top face)                              derived from the drawing
##   pad    a soft mount under the motor, from the assembly tweaks (0 when none)                 the builder's own number
##   base   the motor's mounting boss, 0.14 x stator diameter (MotorMesh)                        ESTIMATE
##   bell   the can, stator height x `bell_height_ratio` (2.6 in motors.json)                    stator height sourced, ratio ESTIMATE
##   adapter the collar under the prop, 1.1 x the shaft diameter (MotorMesh)                    ESTIMATE
##   spacer shim washers under the prop (the tweak, 0 by default)                               the builder's own number
##   hub    the prop's full thickness (`PropellerMesh.stack_height_m`: hub depth, deep enough to hold the blade roots, measured from
##          the generated blade)                                                                   ESTIMATE (the blade thickness is the app's)
##
## The prop's underside is at seat + pad + base + bell + adapter + spacer (the figure `MotorMesh.prop_mount_height_m` calls the mount)
## and its top is one hub thickness above. These are the SAME functions the 3D view uses (`MotorMesh.dimensions`, `PropellerMesh`), and a
## test holds the sum equal to the nodes `AirframeModel` builds. The 3D view stretches the plate stack to the build's plate gap; the
## drawing's own z is used here, because that is what is drawn and cut.
##
## NOT included: the blade bending (tips rise under thrust and drop at rest: no figure for it is stored, none is invented), a motor tilt,
## and a guard. Say so wherever a figure is shown.
##
## ## How sure the height is
##
## Every height above rests on an estimate, and the app stores no spread for any of them. `SPREAD` is the allowance used for it: a
## quarter of the estimated part (OUR number, not a sourced one, said on screen). The prop's underside can then be `u_lo` mm either way
## and its top `u_hi` mm. A prop that overlaps a plate in plan:
##   - passes with a gap bigger than the allowance: LOOK ("passes 5.5 mm above the top plate")
##   - overlaps in height by less than the allowance: LOOK ("may touch": the estimate could hide it either way)
##   - overlaps in height by more than the allowance: STRIKE
## Never a pass and never a strike while the estimate could cover the answer.
##
## Two props of the SAME motor and the same z share every estimate, so between those the allowance cancels: the same plane is a strike.

const SPREAD := 0.25
const NO_TOUCH := "no touching (calculated); bending not included"

const ID_STRIKE := &"prop_strikes_frame"
const ID_CLOSE := &"prop_passes_close"
const ID_PROPS := &"prop_overlap"

const KIND_PART := "part"
const KIND_PROP := "prop"

static var _stack_cache := {}
## A test seam: names one deliberately wrong calculation (see tests/test_frame_tests_tab.gd, "planted"). Always "" in the app.
static var plant := ""


## The height figures of the fitted motor and prop, each with where it comes from.
static func figures(build: Build) -> Dictionary:
	var d := MotorMesh.dimensions(build.motor)
	var spacer := clampf(float(build.assembly_value("prop_spacer_m")), 0.0, float(d["shim_reserve"])) * 1000.0
	var pad := maxf(float(build.assembly_value("soft_mount_m")), 0.0) * 1000.0
	var base := float(d["base_height"]) * 1000.0
	var bell := float(d["bell_height"]) * 1000.0
	var adapter := float(d["adapter_thickness"]) * 1000.0
	var stack := stack_mm(build.propeller)
	if plant == "adapter_dropped":
		adapter = 0.0
	if plant == "prop_thickness_dropped":
		stack = 0.0
	var estimated := base + bell + adapter
	var mount := pad + base + bell + adapter + spacer
	return {"pad": pad, "base": base, "bell": bell, "adapter": adapter, "spacer": spacer, "mount": mount, "stack": stack,
		"u_lo": SPREAD * estimated, "u_hi": SPREAD * (estimated + stack),
		"lines": [
			{"name": "motor seat", "source": "derived from the drawing (the arm's top face)"},
			{"name": "mounting boss %.1f mm" % base, "source": "estimate (0.14 x stator diameter)"},
			{"name": "bell %.1f mm" % bell, "source": "estimate (stator height, sourced, x the stored bell ratio)"},
			{"name": "prop adapter %.1f mm" % adapter, "source": "estimate (1.1 x shaft diameter)"},
			{"name": "prop thickness %.1f mm" % stack, "source": "estimate (the app's blade model; bending not included)"},
			{"name": "soft mount %.1f mm, spacer %.1f mm" % [pad, spacer], "source": "your assembly settings"}]}


## The prop's full vertical thickness in mm, from the same generated blade the 3D view draws (cached per prop).
static func stack_mm(prop: Dictionary) -> float:
	var specs: Dictionary = prop.get("specs", {})
	var key := "%s|%s|%s|%s" % [prop.get("part_id", ""), specs.get("diameter_inches", 0), specs.get("pitch_inches", 0), specs.get("blades", 0)]
	if _stack_cache.has(key):
		return float(_stack_cache[key])
	var mesh := PropellerMesh.new()
	mesh.rebuild(prop)
	var mm := mesh.stack_height_m * 1000.0
	mesh.free()
	_stack_cache[key] = mm
	return mm


## What the height rule says for this drawing and build. `{ok, reason, result, items, best, min_plan_gap_mm, unknown, figures,
## diameter_mm, band}`: `result` is "strike", "look" or "pass". `ok` is false (with `reason`) when there is nothing to measure.
static func check(doc: AirframeDocument, build: Build) -> Dictionary:
	var out := {"ok": false, "reason": "", "result": "pass", "items": [], "best": {}, "min_plan_gap_mm": INF, "unknown": [],
		"figures": {}, "diameter_mm": 0.0, "band": {}}
	if doc == null or build == null or doc.motors.is_empty():
		out["reason"] = "no motors drawn"
		return out
	var inches := float((build.propeller.get("specs", {}) as Dictionary).get("diameter_inches", 0.0))
	if inches <= 0.0:
		out["reason"] = "no prop fitted"
		return out
	var diameter := inches * 25.4
	var radius := diameter if plant == "diameter_for_radius" else diameter * 0.5
	var fig := figures(build)
	var unknown: Array = ["blade bending under thrust (tips rise in flight and drop at rest; no figure is stored)",
		"motor tilt and prop guards", "screw heads and holes", "the camera and the other fitted parts, which the Fit tab places and checks in plan only"]
	var coax := build.geometry != null and build.geometry.levels_per_position > 1
	# The props: one per motor, and a lower one under each arm for a coaxial layout.
	var props: Array = []
	for i in doc.motors.size():
		var m: Dictionary = doc.motors[i]
		var c := AirframeDocument.point_of(m["position_mm"])
		var seat := 0.0 if plant == "motor_seat_dropped" else float(m.get("z_mm", 0.0))
		var lo := seat + float(fig["mount"])
		props.append({"motor": i + 1, "level": 0, "centre": c, "lo": lo, "hi": lo + float(fig["stack"]), "seat": seat})
		if coax:
			var arm_idx := _arm_under(doc, c)
			if arm_idx < 0:
				if not unknown.has("the lower props of a coaxial layout (no arm is drawn under their motor, so their height is not known)"):
					unknown.append("the lower props of a coaxial layout (no arm is drawn under their motor, so their height is not known)")
			else:
				var under := AirframeDocument.plate_z_mm(doc.plates[arm_idx])
				var top := under - float(fig["mount"])
				props.append({"motor": i + 1, "level": 1, "centre": c, "lo": top - float(fig["stack"]), "hi": top, "seat": under})
	var obstacles := _obstacles(doc, unknown)
	var items: Array = []
	var min_plan := INF
	for p in props:
		for o in obstacles:
			if _own_mount(doc, o, p):
				continue
			var signed := _signed(o, p["centre"])
			var reach := radius + signed
			var plan_gap := -reach
			if reach <= 0.0:
				min_plan = minf(min_plan, plan_gap)
				continue
			var above := float(p["lo"]) - float(o["hi"])
			var below := float(o["lo"]) - float(p["hi"])
			var gap := maxf(above, below)
			if plant == "height_ignored":
				gap = -1.0e6
			if plant == "sign_flipped":
				gap = -gap
			var pass_above := above >= below
			var u := float(fig["u_lo"]) if pass_above else float(fig["u_hi"])
			items.append({"kind": KIND_PART, "motor": p["motor"], "level": p["level"], "part": o["name"], "reach_mm": reach,
				"gap_mm": gap, "above": pass_above, "u_mm": u, "prop_lo": p["lo"], "prop_hi": p["hi"], "part_lo": o["lo"], "part_hi": o["hi"], "is_arm": bool(o["is_arm"]), "part_index": int(o["index"]),
				"verdict": "strike" if gap < -u else "look"})
	# Props against props.
	for i in props.size():
		for j in range(i + 1, props.size()):
			var a: Dictionary = props[i]
			var b: Dictionary = props[j]
			var dist: float = (a["centre"] as Vector2).distance_to(b["centre"])
			if dist >= diameter:
				min_plan = minf(min_plan, dist - diameter)
				continue
			var gap2 := maxf(float(a["lo"]) - float(b["hi"]), float(b["lo"]) - float(a["hi"]))
			var same_kind: bool = a["level"] == b["level"]
			var u2 := 0.0 if same_kind else float(fig["u_lo"]) + float(fig["u_hi"])
			items.append({"kind": KIND_PROP, "motor": a["motor"], "motor_b": b["motor"], "level": a["level"], "level_b": b["level"],
				"reach_mm": diameter - dist, "plan_gap_mm": dist - diameter, "gap_mm": gap2, "u_mm": u2, "spacing_mm": dist,
				"verdict": "strike" if gap2 < -u2 else "look"})
	items.sort_custom(func(x, y): return _rank(x) < _rank(y))
	out["ok"] = true
	out["items"] = items
	out["unknown"] = unknown
	out["figures"] = fig
	out["diameter_mm"] = diameter
	out["min_plan_gap_mm"] = min_plan
	out["band"] = {"lo": props[0]["lo"], "hi": props[0]["hi"], "seat": props[0]["seat"]}
	out["props"] = props   # each disc {motor, level, centre, lo, hi, seat}: read by ElectronicsProtection (item 13)
	if not items.is_empty():
		out["best"] = items[0]
		out["result"] = str(items[0]["verdict"])
	return out


## The order of findings: strikes first (deepest first), then the closest passes.
static func _rank(item: Dictionary) -> float:
	var verdict_rank := 0.0 if str(item["verdict"]) == "strike" else 1.0e6
	return verdict_rank + float(item["gap_mm"])


## The warnings of one check: a strike is IMPOSSIBLE (the home screen shows these), a pass that is close or may touch is LIMITING (the
## Tests tab only). One of each kind per id: the worst of that kind (the others are counted in its values).
static func warnings(doc: AirframeDocument, build: Build, with_looks: bool = true) -> Array:
	var out: Array = []
	var res := check(doc, build)
	if not bool(res["ok"]):
		return out
	var strike_part := {}
	var strike_prop := {}
	var look := {}
	var looks := 0
	for it in res["items"]:
		if str(it["verdict"]) == "strike":
			if str(it["kind"]) == KIND_PART and strike_part.is_empty():
				strike_part = it
			elif str(it["kind"]) == KIND_PROP and strike_prop.is_empty():
				strike_prop = it
		else:
			looks += 1
			if look.is_empty():
				look = it
	var d := float(res["diameter_mm"])
	if not strike_part.is_empty():
		out.append(BuildWarning.impossible(ID_STRIKE, _strike_text(strike_part, d), _values(strike_part, d, res)))
	if not strike_prop.is_empty():
		out.append(BuildWarning.impossible(ID_PROPS, _props_text(strike_prop, d), _values(strike_prop, d, res)))
	if with_looks and not look.is_empty():
		var w := BuildWarning.limiting(ID_CLOSE, _look_text(look, d, false), _values(look, d, res))
		w.values["more_looks"] = looks - 1
		out.append(w)
	return out


## Only the strikes, for the build's own warning list (the home screen): the SAME function the Tests tab reads.
static func strikes_for(build: Build) -> Array:
	var doc: AirframeDocument = build.drawn_frame
	if doc == null or str(build.frame.get("specs", {}).get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED \
			or TubeBeam.applies(build.frame):
		return []
	return warnings(doc, build, false)


## "Closest approach" text of a clear drawing, for the passing row.
static func pass_text(res: Dictionary) -> String:
	var gap := float(res["min_plan_gap_mm"])
	if not is_finite(gap):
		return "no part or other prop within a prop's reach"
	return "every prop clears the frame and each other, closest by %s mm" % _n(gap)


## What is not known, as one sentence.
static func unknown_text(res: Dictionary) -> String:
	if (res.get("unknown", []) as Array).is_empty():
		return ""
	return "Not included: %s. The prop's height rests on estimates (%s); the %d%% allowance on them is this app's own, not a sourced figure." % [
		"; ".join(PackedStringArray(res["unknown"])), _estimate_names(res), roundi(SPREAD * 100.0)]


static func _estimate_names(_res: Dictionary) -> String:
	return "the motor's boss, bell and adapter heights and the prop's thickness"


static func _values(it: Dictionary, d: float, res: Dictionary) -> Dictionary:
	var v := it.duplicate()
	v["prop_mm"] = d
	v["prop_inches"] = d / 25.4
	v["tip_gap_mm"] = float(it.get("plan_gap_mm", -float(it["reach_mm"])))
	v["row_text"] = _look_text(it, d, true) if str(it["verdict"]) != "strike" else (_props_text(it, d) if str(it["kind"]) == KIND_PROP else _strike_text(it, d))
	v["result"] = res["result"]
	v["spacing_mm"] = it.get("spacing_mm", 0.0)
	return v


static func _strike_text(it: Dictionary, d: float) -> String:
	return "The %.0f mm prop on motor %d strikes the %s: it reaches %s mm over it, and its height (%s to %s mm) runs %s mm into the part's (%s to %s mm)." % [
		d, int(it["motor"]), str(it["part"]), _n(float(it["reach_mm"])), _n(float(it["prop_lo"])), _n(float(it["prop_hi"])),
		_n(-float(it["gap_mm"])), _n(float(it["part_lo"])), _n(float(it["part_hi"]))]


static func _props_text(it: Dictionary, d: float) -> String:
	return "Props %d and %d are %.0f mm apart on this drawing but %.0f mm across: they overlap by %.0f mm in the same plane and would hit each other." % [
		int(it["motor"]), int(it["motor_b"]), float(it["spacing_mm"]), d, float(it["reach_mm"])]


## The sentence of a close pass. `row` is the row's value (short); otherwise the full message.
static func _look_text(it: Dictionary, d: float, row: bool) -> String:
	if str(it["kind"]) == KIND_PROP:
		var gap := float(it["gap_mm"])
		var where := "props %d and %d overlap by %s mm in plan but sit at different heights" % [int(it["motor"]), int(it["motor_b"]), _n(float(it["reach_mm"]))]
		if int(it["motor"]) == int(it["motor_b"]):
			where = "the upper and lower props on motor %d share one axis but sit at different heights" % int(it["motor"])
		if gap >= 0.0:
			var text := "%s: %s mm apart in height" % [where, _n(gap)]
			return text if row else "%s. The %.0f mm props pass each other; their bending is not included." % [text, d]
		return "%s; the estimate could hide up to %s mm" % [where, _n(float(it["u_mm"]))]
	var gap2 := float(it["gap_mm"])
	var side := "above" if bool(it["above"]) else "below"
	if gap2 >= 0.0:
		var t := "passes %s mm %s the %s, reaching %s mm over it" % [_n(gap2), side, str(it["part"]), _n(float(it["reach_mm"]))]
		if gap2 <= float(it["u_mm"]):
			t += " (the estimate could hide %s mm)" % _n(float(it["u_mm"]))
		return t if row else "The %.0f mm prop on motor %d %s." % [d, int(it["motor"]), t]
	var t2 := "may touch the %s: reaches %s mm over it, heights overlap by %s mm, and the estimate could hide up to %s mm" % [
		str(it["part"]), _n(float(it["reach_mm"])), _n(-gap2), _n(float(it["u_mm"]))]
	return t2 if row else "The %.0f mm prop on motor %d %s." % [d, int(it["motor"]), t2]


static func _n(v: float) -> String:
	var r := snappedf(v, 0.1)
	return ("%d" % int(r)) if is_equal_approx(r, roundf(r)) else ("%.1f" % r)


# ---- what is in the way ------------------------------------------------------

## Every part with a known position and height: plates, upright plates and round standoffs. `outline` or (`centre`, `radius`).
static func _obstacles(doc: AirframeDocument, unknown: Array) -> Array:
	var out: Array = []
	for k in doc.plates.size():
		var plate: Dictionary = doc.plates[k]
		var outline := AirframeDocument.plate_plan_outline(plate)
		if outline.size() < 3:
			continue
		var lo := AirframeDocument.plate_z_mm(plate)
		var hi := lo if plant == "plate_thickness_dropped" else lo + AirframeDocument.plate_thickness_mm(plate)
		if AirframeDocument.is_upright(plate):
			var h_lo := INF
			var h_hi := -INF
			for pt in AirframeDocument.plate_outline(plate):
				h_lo = minf(h_lo, pt.y)
				h_hi = maxf(h_hi, pt.y)
			lo = AirframeDocument.plate_z_mm(plate) + h_lo
			hi = AirframeDocument.plate_z_mm(plate) + h_hi
		out.append({"name": FrameHardware.arm_name(doc, plate), "index": k, "outline": outline, "lo": lo, "hi": hi,
			"is_arm": str(plate.get("role", "")) == AirframeDocument.ROLE_ARM})
	for h in doc.hardware:
		if not (h as Dictionary).has("outer_d_mm") or not (h as Dictionary).has("length_mm"):
			continue
		var z := float(h.get("z_mm", 0.0))
		var half := float(h["length_mm"]) * 0.5
		out.append({"name": "standoff", "index": -1, "centre": AirframeDocument.point_of(h["position_mm"]), "radius": float(h["outer_d_mm"]) * 0.5,
			"lo": z - half, "hi": z + half, "is_arm": false})
	if doc.plates.is_empty() and not unknown.has("plates (none are drawn)"):
		unknown.append("plates (none are drawn)")
	return out


## Signed distance from a point to a part in plan, positive when the point is over the part (the prop's centre sits on it).
static func _signed(o: Dictionary, c: Vector2) -> float:
	if o.has("outline"):
		return FrameHardware.signed_edge_distance_mm(o["outline"], c)
	return float(o["radius"]) - c.distance_to(o["centre"])


## The arm a prop is bolted to is under it by design; every other arm counts.
static func _own_mount(doc: AirframeDocument, o: Dictionary, p: Dictionary) -> bool:
	return bool(o["is_arm"]) and int(o["index"]) == _arm_under(doc, p["centre"])


static func _arm_under(doc: AirframeDocument, c: Vector2) -> int:
	for k in doc.plates.size():
		var plate: Dictionary = doc.plates[k]
		if str(plate.get("role", "")) != AirframeDocument.ROLE_ARM:
			continue
		var outline := AirframeDocument.plate_plan_outline(plate)
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(c, outline):
			return k
	return -1
