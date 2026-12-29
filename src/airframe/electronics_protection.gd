class_name ElectronicsProtection
extends RefCounted
## Protecting electronics (frame work item 13). No UI here: `report_of` answers a list of ROWS, each either a MODELLED check (a figure off the
## layout, with its state and tag) or a CHECKLIST item (a thing to check by hand, with the source of the advice, or grey when none was found).
## Warn, never clamp: nothing here changes the design. Every figure and quote is in `data/protection_sources.json`, with its page and date.
##
## ## The layout
##
## The plates are the drawing (`AirframeDocument`, plan mm, z up). The parts are where the 3D layout draws them: `layout_of(root)` reads the
## class model the Design Space shows (the `antennas` node's heat-shrunk elements, the `stack` node's board), in the drawing's own axes. So
## moving a part on the layout moves the answer. With no layout the antenna rows are grey and the lead route starts at the frame's centre.
##
## ## 1. Wire rubbing: motor leads over carbon edges
##
## Each motor lead runs, in plan, straight from where its line leaves the drawn stack board to the edge of its motor's bell (radius = the
## motor's stator diameter x its bell ratio / 2, motors.json), along the arm. Below the top plate it rests on the HIGHEST carbon face under
## its route (the arm's top on a sandwiched frame, the bottom plate on a unibody) and is straight, so it bridges any pocket or slot in that face
## and any lower face, and it touches every edge of that face it crosses: the outline where the face ends and each pocket's two edges. Each
## touch is a place where a carbon edge sits under the wire. Sharp carbon edges cut wires that rub on them (Oscar Liang, frames guide). A touch
## is LOOK (amber): the guide's fix is to file or chamfer the edge (item 17, edge finishing; not stored yet). It says nothing of sleeves
## or grommets, so neither is advised here. Not included:
## the lead's real route (it is not drawn; a builder ties it where they like), the battery lead and the signal wires (no route is stored).
##
## ## 2. Antennas near carbon
##
## The drawn antenna elements (the heat-shrunk parts of the `antennas` node: the video and receiver antennas, drawn together) are measured
## against every carbon plate: whether any element point is over or under a plate's outline (in its "shadow", plan view), and the nearest
## 3D distance from an element point to carbon. Carbon blocks, attenuates and can detune RF (Oscar Liang, antenna positioning). A clearance
## is judged only where the maker of the fitted part gives one: DJI's O4 manual says 5 cm from carbon structural parts, so with an O4
## antenna fitted the distance under 50 mm FAILS. For every other antenna no clearance is sourced: the shadow is reported as a fact (inside:
## LOOK; clear: PASS) and the distance is shown, not judged. A ceramic receiver antenna sits on its board under the top plate: LOOK, quoting
## ExpressLRS. Where the receiver's own antennas run is not separately drawn: a checklist item.
##
## ## 3. Cooling
##
## No thermal model, efficiency or input power is published for any video transmitter in the catalogue: the VTX's heat is GREY. DJI's O4
## manual asks for the air unit within 1 cm of the propellers (for the downwash) and not enclosed: with an O4 fitted the nearest distance
## from its box (placed as the Fit checks place it: the transmitter bay, on the bottom plate) to a prop disc is checked against 10 mm. The
## prop discs' heights are PropHeight's (estimate); the distance wears the weaker tag. Motor and electronics temperature after a hard flight
## is a checklist item for the real tests (item 20).
##
## ## 4. Water and dust
##
## Checklist items only (conformal coating, what to keep clear of it, covered ports), sourced to Oscar Liang's coating guide; dust is not
## sourced and grey.

const STATE_PASS := "pass"
const STATE_LOOK := "look"
const STATE_FAIL := "fail"
const STATE_GREY := "grey"
const STATE_ITEM := "item"   ## a checklist item with a source: a tick box

const KIND_CHECK := "check"
const KIND_ITEM := "item"

const GROUP_WIRES := "wire rubbing"
const GROUP_ANTENNA := "antennas near carbon"
const GROUP_COOLING := "cooling"
const GROUP_WATER := "water and dust"
const GROUPS := [GROUP_WIRES, GROUP_ANTENNA, GROUP_COOLING, GROUP_WATER]

const SOURCES_PATH := "res://data/protection_sources.json"
const ELEMENT_MATERIAL := "heatshrink"
const BOARD_MATERIAL := "pcb_solder_mask"
const STEP_MM := 0.05

## A test seam: names one deliberately wrong calculation (tests/test_electronics_protection.gd). Always "" in the app.
static var plant := ""
static var _sources := {}


static func sources() -> Dictionary:
	if _sources.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCES_PATH))
		_sources = parsed if parsed is Dictionary else {}
	return _sources


static func _src(key: String) -> Dictionary:
	return sources().get(key, {})


static func _cite(key: String, page_key := "") -> String:
	var s := _src(key)
	var page := (", p. %s" % str(s[page_key])) if page_key != "" and s.has(page_key) else ""
	return "%s%s (%s, opened %s)" % [str(s.get("source", "")), page, str(s.get("source_url", "")), str(s.get("opened", ""))]


# ---- the layout ------------------------------------------------------------------------------------------------------------------

## What the 3D layout under `root` (the class model in the drawing's axes, metres, y up) says about the parts: `{elements, board}` with
## `elements` the drawn antenna element points (Vector3(plan x, plan y, height), mm) and `board` the stack board's plan Rect2 (mm), each
## absent when the model does not draw it.
const BASE_META := "prot_base_transform"


static func layout_of(root: Node) -> Dictionary:
	var out := {}
	if root == null:
		return out
	var ant := root.find_child("antennas", true, false) as MeshInstance3D
	if ant != null and ant.mesh != null:
		var pts := PackedVector3Array()
		var xf := PickRegistry._xform_to(ant, root)
		if ant.has_meta(BASE_META) and ant.get_parent() != null:
			# The Design Space slides the drawn antenna by the builder's offset: measure where the class model draws it, so
			# moved_layout applies the offset once.
			xf = (Transform3D() if ant.get_parent() == root else PickRegistry._xform_to(ant.get_parent(), root)) * (ant.get_meta(BASE_META) as Transform3D)
		for s in ant.mesh.get_surface_count():
			var mat := ant.mesh.surface_get_material(s)
			if mat == null or not str(mat.resource_name).contains(ELEMENT_MATERIAL):
				continue
			var v: PackedVector3Array = ant.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p in v:
				var w := xf * p * 1000.0
				pts.append(Vector3(w.x, w.z, w.y))
		if not pts.is_empty():
			out["elements"] = pts
	var stack := root.find_child("stack", true, false) as MeshInstance3D
	if stack != null and stack.mesh != null:
		var xs := PickRegistry._xform_to(stack, root)
		for s in stack.mesh.get_surface_count():
			var mat := stack.mesh.surface_get_material(s)
			if mat == null or not str(mat.resource_name).contains(BOARD_MATERIAL):
				continue
			var v: PackedVector3Array = stack.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var r := Rect2()
			for i in v.size():
				var w := xs * v[i] * 1000.0
				r = Rect2(Vector2(w.x, w.z), Vector2.ZERO) if i == 0 else r.expand(Vector2(w.x, w.z))
			out["board"] = r
			break
	return out


## The report for a session, with the layout read off `root` (null: no layout).
## Cached per design revision: the Hardware and Cut tabs ask for it on every show (~570 ms uncached). The key is the
## session and catalog OBJECTS (held weakly, so a freed one is never mistaken for a new one at the same id), the
## session's `revision`, its ticks and offsets, the layout, and the fitted parts' catalogue records. A caller gets its own deep copy, so it cannot edit the cache.
static var _cache: Array = []
## A few entries, not one: the Cut tab asks without a layout and the Design Space with one, alternately.
const CACHE_SIZE := 8


static func report(session: DesignSession, catalog: PartsCatalog, root: Node = null) -> Dictionary:
	var layout := layout_of(root)
	if session == null:
		return report_of(FrameTestReport.inputs_of(session, catalog), layout, {}, {})
	var ticks := session.protection_ticks()
	var offsets := session.protection_offsets()
	# The layout is read off the live meshes every call (cheap) and is part of the key: a root redrawn at the same
	# revision is a different layout.
	# The fitted parts' catalogue records are in it too: a record edited in place (the motor and prop benches write into
	# `by_id`) moves no session revision.
	var parts := {}
	if catalog != null:
		for slot in session.selection:
			parts[slot] = catalog.get_part(str(session.selection[slot]))
	var key := [session.revision, var_to_str(ticks), var_to_str(offsets), var_to_str(layout), var_to_str(parts)]
	for entry in _cache:
		if (entry["session"] as WeakRef).get_ref() == session and _same(entry["catalog"], catalog) and entry["key"] == key:
			return (entry["report"] as Dictionary).duplicate(true)
	var rep := report_of(FrameTestReport.inputs_of(session, catalog), layout, ticks, offsets)
	_cache.push_front({"session": weakref(session), "catalog": weakref(catalog) if catalog != null else null, "key": key,
		"report": rep.duplicate(true)})
	if _cache.size() > CACHE_SIZE:
		_cache.pop_back()
	return rep


static func _same(ref: Variant, obj: Object) -> bool:
	if obj == null:
		return ref == null
	return ref != null and (ref as WeakRef).get_ref() == obj


## The layout with the builder's moves applied (`offsets`: part -> Vector2(aft mm, up mm), DesignSession.protection_offsets): the antenna
## elements slide aft along plan y and up in height. The VTX's move is applied where its box is placed (cooling_rows).
static func moved_layout(layout: Dictionary, offsets: Dictionary) -> Dictionary:
	var out := layout.duplicate()
	var a: Vector2 = offsets.get("antenna", Vector2.ZERO)
	if out.has("elements") and a != Vector2.ZERO:
		var pts := PackedVector3Array()
		for p in (out["elements"] as PackedVector3Array):
			pts.append(p + Vector3(0.0, a.x, a.y))
		out["elements"] = pts
	return out


## Every row: `{ok, reason, rows, counts}`. Rows are `{id, group, kind, state, title, text, tag, at_mm, z_mm, values}`; `counts` how many
## modelled checks are in each state and how many checklist items are ticked.
static func report_of(inp: Dictionary, layout_in: Dictionary, ticks := {}, offsets := {}) -> Dictionary:
	var layout := moved_layout(layout_in, offsets)
	var out := {"ok": false, "reason": "", "rows": [], "counts": {}}
	var doc: AirframeDocument = inp.get("shape_doc")
	var build: Build = inp.get("build")
	if doc == null or build == null:
		out["reason"] = "no drawn frame"
		return out
	var rows: Array = []
	rows.append_array(wire_rows(doc, build, layout))
	rows.append_array(antenna_rows(doc, build, layout))
	rows.append_array(cooling_rows(doc, build, offsets.get("vtx", Vector2.ZERO)))
	rows.append_array(water_rows())
	var counts := {STATE_PASS: 0, STATE_LOOK: 0, STATE_FAIL: 0, STATE_GREY: 0, "items": 0, "ticked": 0}
	for r in rows:
		if str(r["kind"]) == KIND_ITEM:
			counts["items"] = int(counts["items"]) + 1
			r["ticked"] = bool(ticks.get(str(r["id"]), false))
			if bool(r["ticked"]):
				counts["ticked"] = int(counts["ticked"]) + 1
			continue
		var st := str(r["state"])
		if plant == "grey_counted_as_pass" and st == STATE_GREY:
			st = STATE_PASS
		counts[st] = int(counts[st]) + 1
	out["ok"] = true
	out["offsets"] = offsets
	out["rows"] = rows
	out["counts"] = counts
	return out


static func _check(id: String, group: String, state: String, title: String, text: String, tag: String, at: Vector2, z: float, values := {}) -> Dictionary:
	return {"id": id, "group": group, "kind": KIND_CHECK, "state": state, "title": title, "text": text, "tag": tag, "at_mm": at, "z_mm": z, "values": values}


## A checklist item. With no source it is grey (still a tick box).
static func _item(id: String, group: String, title: String, text: String, source_key: String, page_key := "") -> Dictionary:
	var sourced := source_key != ""
	var t := text + (" Source: %s." % _cite(source_key, page_key) if sourced else " Not sourced: no page found that says so.")
	return {"id": id, "group": group, "kind": KIND_ITEM, "state": STATE_ITEM if sourced else STATE_GREY, "title": title, "text": t,
		"tag": SourceTag.SOURCED if sourced else SourceTag.NOT_SOURCED, "at_mm": Vector2.ZERO, "z_mm": 0.0, "values": {}}


static func _n(v: float) -> String:
	return "%.1f" % v


static func _is_carbon(doc: AirframeDocument, p: Dictionary) -> bool:
	return doc.plate_material_id(p).to_lower().contains("carbon")


# ---- 1. wire rubbing --------------------------------------------------------------------------------------------------------------

## The carbon faces a lead can rest on: every flat carbon plate but the top one (the leads run under it).
static func _floor_plates(doc: AirframeDocument) -> Array:
	var out: Array = []
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP or AirframeDocument.is_upright(p) or not _is_carbon(doc, p):
			continue
		out.append(p)
	return out


## The face under plan point `q`: `{h, plate, hole}`: the highest carbon face there (h = its top, mm; -INF for none), the plate that owns
## it, and, where a higher plate's outline covers `q` but `q` is in one of its holes, that hole's name.
static func _face_at(plates: Array, q: Vector2) -> Dictionary:
	var best := {"h": -INF, "plate": {}, "hole": ""}
	for p in plates:
		var outline := AirframeDocument.plate_plan_outline(p)
		if outline.size() < 3 or not Geometry2D.is_point_in_polygon(q, outline):
			continue
		var in_hole := ""
		if plant != "holes_ignored":
			var holes := AirframeDocument.plate_holes(p)
			var names: Array = p.get("hole_names", [])
			for k in holes.size():
				var poly: PackedVector2Array = holes[k]
				if poly.size() >= 3 and Geometry2D.is_point_in_polygon(q, poly):
					in_hole = str(names[k]) if k < names.size() else "hole %d" % (k + 1)
					break
		if in_hole != "":
			continue
		var top := AirframeDocument.plate_z_mm(p) + AirframeDocument.plate_thickness_mm(p)
		if top > float(best["h"]):
			best = {"h": top, "plate": p, "hole": ""}
	return best


## Where a route from `a` toward `b` leaves `board` (plan rect), or `a` when it does not start inside it.
static func _leave_rect(a: Vector2, b: Vector2, board: Rect2) -> Vector2:
	if board.size == Vector2.ZERO or not board.has_point(a):
		return a
	var d := b - a
	var t := INF
	for axis in 2:
		if absf(d[axis]) < 1.0e-9:
			continue
		var edge: float = board.end[axis] if d[axis] > 0.0 else board.position[axis]
		t = minf(t, (edge - a[axis]) / d[axis])
	return a + d * clampf(t, 0.0, 1.0)


## The bell radius of the fitted motor, mm, or NAN when its data does not give one.
static func bell_radius_mm(build: Build) -> float:
	var specs: Dictionary = build.motor.get("specs", {})
	var d := float(specs.get("stator_diameter_mm", 0.0))
	var ratio := float(specs.get("bell_diameter_ratio", 0.0))
	if d <= 0.0 or ratio <= 0.0:
		return NAN
	return d * ratio * 0.5


## One lead's touches: `{route: [from, to], face_mm, touches: [{at, edge, plate}]}` along the straight route from the board's edge to the bell.
static func lead_touches(doc: AirframeDocument, from: Vector2, motor: Vector2, bell_r: float) -> Dictionary:
	var plates := _floor_plates(doc)
	var run := motor - from
	var length := run.length()
	var stop := length - (0.0 if plant == "route_to_motor_centre" or is_nan(bell_r) else bell_r)
	var out := {"route": [from, from + run.normalized() * maxf(stop, 0.0)], "face_mm": -INF, "touches": []}
	if length < 1.0e-6 or stop <= 0.0 or plates.is_empty():
		return out
	var dir := run / length
	var samples: Array = []
	var s := 0.0
	while s <= stop:
		samples.append([s, _face_at(plates, from + dir * s)])
		s += STEP_MM
	var top := -INF
	for sm in samples:
		top = maxf(top, float(sm[1]["h"]))
	out["face_mm"] = top
	if not is_finite(top):
		return out
	var touches: Array = []
	for i in range(1, samples.size()):
		var f0: Dictionary = samples[i - 1][1]
		var f1: Dictionary = samples[i][1]
		var on0 := is_equal_approx(float(f0["h"]), top)
		var on1 := is_equal_approx(float(f1["h"]), top)
		if plant == "bridging_ignored":
			on0 = float(f0["h"]) > -INF and not f0["plate"].is_empty()
			on1 = float(f1["h"]) > -INF and not f1["plate"].is_empty()
			if f0["plate"] != f1["plate"] and on0 and on1:
				on1 = false
		if on0 == on1:
			continue
		var at := from + dir * (float(samples[i - 1][0]) + float(samples[i][0])) * 0.5
		var owner: Dictionary = f0["plate"] if on0 else f1["plate"]
		var off_pt := from + dir * float(samples[i][0] if on0 else samples[i - 1][0])
		touches.append({"at": at, "edge": _edge_name(doc, owner, off_pt), "plate": FrameHardware.arm_name(doc, owner)})
	out["touches"] = touches
	return out


## Which edge of `p` a point just off its face is past: one of its holes by name, else its outline.
static func _edge_name(_doc: AirframeDocument, p: Dictionary, off_pt: Vector2) -> String:
	var holes := AirframeDocument.plate_holes(p)
	var names: Array = p.get("hole_names", [])
	for k in holes.size():
		var poly: PackedVector2Array = holes[k]
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(off_pt, poly):
			var nm := str(names[k]) if k < names.size() else "hole %d" % (k + 1)
			return "the edge of %s" % nm.replace("pick_pocket_", "pocket ").replace("pick_hole_", "hole ").replace("_", " ")
	return "the outline edge"


static func wire_rows(doc: AirframeDocument, build: Build, layout: Dictionary) -> Array:
	var out: Array = []
	var board: Rect2 = layout.get("board", Rect2())
	var bell := bell_radius_mm(build)
	var src := _cite("carbon_edges")
	var quote := str(_src("carbon_edges").get("quote", ""))
	var start_text := "from the drawn stack board's edge" if board.size != Vector2.ZERO else "from the frame's centre (no stack board is drawn)"
	var bell_text := ("to the motor's bell edge (%s mm out from its axis: stator %s mm x bell ratio %s, motors.json)" % [_n(bell),
		_n(float(build.motor.get("specs", {}).get("stator_diameter_mm", 0.0))), str(build.motor.get("specs", {}).get("bell_diameter_ratio", ""))]) if not is_nan(bell) else "to the motor's axis (no bell size in the motor's data)"
	# One lead per motor. A coaxial drawing (an X8, a Y6) draws one motor per arm and the build counts both (levels_per_position):
	# the lower motor's lead runs the same arm in plan, so it gets its own row on the same route, named "<motor> lower".
	var leads: Array = []
	for i in doc.motors.size():
		var m: Dictionary = doc.motors[i]
		leads.append([AirframeDocument.point_of(m["position_mm"]), str(m.get("name", "M%d" % (i + 1)))])
	var levels := build.geometry.levels_per_position if build.geometry != null else 1
	if levels > 1 and doc.motors.size() < build.motor_count():
		for i in doc.motors.size():
			for lv in range(1, levels):
				leads.append([leads[i][0], "%s lower" % leads[i][1] if levels == 2 else "%s level %d" % [leads[i][1], lv + 1]])
	for lead in leads:
		var c: Vector2 = lead[0]
		var nm: String = lead[1]
		var from := _leave_rect(Vector2.ZERO, c, board)
		var lt := lead_touches(doc, from, c, bell)
		var touches: Array = lt["touches"]
		var face := float(lt["face_mm"])
		var route: Array = lt["route"]
		var vals := {"motor": nm, "touches": touches.size(), "face_mm": face, "from": route[0], "to": route[1], "bell_mm": bell}
		var how := "The %s lead's route (a straight line in plan %s %s, resting on the highest carbon face under it, %s mm up, and bridging anything lower)" % [nm, start_text, bell_text, _n(face) if is_finite(face) else "none"]
		if touches.is_empty():
			out.append(_check("lead_%s" % nm.replace(" ", "_"), GROUP_WIRES, STATE_PASS, "%s lead: crosses no carbon edge" % nm,
				"%s crosses no carbon edge. The real route is the builder's: not drawn." % how, SourceTag.DERIVED, (route[0] as Vector2).lerp(route[1], 0.5), face if is_finite(face) else 0.0, vals))
			continue
		var places: Array[String] = []
		var more: Array = []
		for k in touches.size():
			var t: Dictionary = touches[k]
			places.append("%s of %s at %s mm from the centre" % [str(t["edge"]), str(t["plate"]), _n((t["at"] as Vector2).length())])
			if k > 0:
				more.append(t["at"])
		vals["more_at"] = more
		vals["places"] = places
		out.append(_check("lead_%s" % nm.replace(" ", "_"), GROUP_WIRES, STATE_LOOK, "%s lead: crosses %d carbon edge%s" % [nm, touches.size(), "" if touches.size() == 1 else "s"],
			"%s touches a carbon edge %d time%s: %s. \"%s\" \"%s\" (%s). The real route is the builder's: not drawn." % [
				how, touches.size(), "" if touches.size() == 1 else "s", "; ".join(PackedStringArray(places)), quote, str(_src("carbon_edges").get("fix_quote", "")), src],
			SourceTag.DERIVED, touches[0]["at"], face, vals))
	# Bare pads on carbon: the existing build check (CarbonContact), shown here as its own row.
	var cc := CarbonContact.warnings_for(build)
	if plant == "carbon_contact_ignored":
		cc = []
	if not CarbonContact.frame_is_carbon(build.frame):
		out.append(_check("bare_pads", GROUP_WIRES, STATE_PASS, "Bare boards: the frame is not carbon", "The frame's material is not carbon fibre, so bare pads cannot short on it.", SourceTag.SOURCED, Vector2.ZERO, 0.0))
	elif cc.is_empty():
		out.append(_check("bare_pads", GROUP_WIRES, STATE_PASS, "Bare boards: insulated from the carbon", "No fitted board has bare pads on carbon without an insulating layer%s." % (" (board insulation: %s)" % build.board_insulator if build.board_insulator != "" else ""), SourceTag.SOURCED, Vector2.ZERO, 0.0))
	else:
		var w: BuildWarning = cc[0]
		out.append(_check("bare_pads", GROUP_WIRES, STATE_FAIL, "Bare boards touch carbon", w.message + " (Sources: CarbonContact, https://oscarliang.com/fpv-drone-frame/ and the Flite Test forum.)", SourceTag.SOURCED, Vector2.ZERO, 0.0, w.values))
	# Id kept from the first version so saved ticks still open; the sleeve advice it once named is not on the cited page and is gone.
	out.append(_item("sleeve_leads", GROUP_WIRES, "Carbon edges under leads and straps filed or chamfered",
		"\"%s\" \"%s\" (file or chamfer the edge)." % [quote, str(_src("carbon_edges").get("fix_quote", ""))], "carbon_edges"))
	out.append(_item("signal_wires", GROUP_WIRES, "Signal wires and the battery lead clear of carbon edges",
		"Their routes are not drawn, so they are not checked: look along each one for a carbon edge it rubs on.", "carbon_edges"))
	return out


# ---- 2. antennas near carbon ------------------------------------------------------------------------------------------------------

## The nearest 3D distance from `q` (plan x, plan y, height; mm) to carbon plate `p`, and whether `q` is over or under its outline (and not
## over a hole): `{mm, shadow}`.
static func point_to_plate(p: Dictionary, q: Vector3) -> Dictionary:
	var outline := AirframeDocument.plate_plan_outline(p)
	var plan := Vector2(q.x, q.y)
	var lo := AirframeDocument.plate_z_mm(p)
	var hi := lo + AirframeDocument.plate_thickness_mm(p)
	var planar := 0.0
	var shadow := false
	var d_out := FrameHardware.signed_edge_distance_mm(outline, plan)   # + inside
	if d_out < 0.0:
		planar = -d_out
	else:
		shadow = true
		for poly in AirframeDocument.plate_holes(p):
			var hp: PackedVector2Array = poly
			if hp.size() >= 3:
				var dh := FrameHardware.signed_edge_distance_mm(hp, plan)
				if dh > 0.0:
					planar = dh
					shadow = false
					break
	var dz := maxf(0.0, maxf(q.z - hi, lo - q.z))
	if plant == "height_ignored":
		dz = 0.0
	return {"mm": sqrt(planar * planar + dz * dz), "shadow": shadow}


## Over the drawn elements: `{mm, at (Vector3 of the nearest point), plate (name), shadow, shadow_at}`.
static func elements_vs_carbon(doc: AirframeDocument, pts: PackedVector3Array) -> Dictionary:
	var best := {"mm": INF, "at": Vector3.ZERO, "plate": "", "shadow": false, "shadow_at": Vector3.ZERO, "shadow_plate": ""}
	for p in doc.plates:
		if AirframeDocument.is_upright(p) or not _is_carbon(doc, p):
			continue
		for q in pts:
			var r := point_to_plate(p, q)
			if float(r["mm"]) < float(best["mm"]):
				best["mm"] = r["mm"]
				best["at"] = q
				best["plate"] = FrameHardware.arm_name(doc, p)
			if bool(r["shadow"]) and not bool(best["shadow"]) and plant != "shadow_ignored":
				best["shadow"] = true
				best["shadow_at"] = q
				best["shadow_plate"] = FrameHardware.arm_name(doc, p)
	return best


static func _is_part(build: Build, category: String, key: String) -> bool:
	var ids: Array = (_src("dji_o4").get("parts", {}) as Dictionary).get(key, [])
	var part: Dictionary = build.components.get(category, {})
	return not part.is_empty() and str(part.get("part_id", "")) in ids


static func antenna_rows(doc: AirframeDocument, build: Build, layout: Dictionary) -> Array:
	var out: Array = []
	var rf := _src("carbon_rf")
	var pts: PackedVector3Array = layout.get("elements", PackedVector3Array())
	var ant: Dictionary = build.components.get("antenna", {})
	var o4 := _is_part(build, "antenna", "antenna") or plant == "o4_rule_on_all"
	if ant.is_empty() and not build.components.has("receiver"):
		pass
	elif pts.is_empty():
		out.append(_check("antenna_carbon", GROUP_ANTENNA, STATE_GREY, "Antenna elements: not on the layout",
			"The layout does not draw the antenna elements, so their place against the carbon is not calculated.", SourceTag.NOT_SOURCED, Vector2.ZERO, 0.0))
	else:
		var r := elements_vs_carbon(doc, pts)
		var mm := float(r["mm"])
		var near: Vector3 = r["at"]
		var vals := {"mm": mm, "plate": r["plate"], "shadow": r["shadow"], "points": pts.size()}
		var where := "The drawn antenna elements (the video and receiver antennas as the layout draws them) come %s mm from carbon at their nearest (the %s)" % [_n(mm), str(r["plate"])]
		var shadow_text := ("and part of them is over or under the %s's outline" % str(r["shadow_plate"])) if bool(r["shadow"]) else "and no part of them is over or under a carbon plate's outline"
		var why := "\"%s\" (%s)." % [str(rf.get("quote", "")), _cite("carbon_rf")]
		if o4:
			var need := float(_src("dji_o4").get("antenna_clearance_mm", NAN))
			if plant == "clearance_cm_as_mm":
				need = 5.0
			var ok := mm >= need
			vals["need_mm"] = need
			out.append(_check("antenna_carbon", GROUP_ANTENNA, STATE_PASS if ok else STATE_FAIL,
				"O4 antenna %s mm from carbon: %s" % [_n(mm), "clear of DJI's 50 mm" if ok else "inside DJI's 50 mm"],
				"%s, %s. DJI asks for at least %s mm for its O4 antennas: \"%s\" (%s). %s" % [where, shadow_text, _n(need), str(_src("dji_o4").get("antenna_quote", "")), _cite("dji_o4", "antenna_page"), why],
				SourceTag.SOURCED, Vector2(near.x, near.y), near.z, vals))
		else:
			var at: Vector3 = r["shadow_at"] if bool(r["shadow"]) else near
			out.append(_check("antenna_carbon", GROUP_ANTENNA, STATE_LOOK if bool(r["shadow"]) else STATE_PASS,
				"Antenna elements %s the carbon outline (%s mm from carbon)" % ["inside" if bool(r["shadow"]) else "clear of", _n(mm)],
				"%s, %s. %s No clearance figure is sourced for this antenna (%s), so the distance is shown and not judged." % [where, shadow_text, why, str(rf.get("clearance", ""))],
				SourceTag.DERIVED, Vector2(at.x, at.y), at.z, vals))
	var rx: Dictionary = build.components.get("receiver", {})
	if not rx.is_empty():
		var kind := str((rx.get("catalog", {}) as Dictionary).get("antenna_type", ""))
		if kind == "ceramic":
			var bay := MountLayout.by_id(build.mount_points(), "rx_bay")
			var at2 := Vector2(bay.position.x, bay.position.z) * 1000.0 if bay != null else Vector2.ZERO
			out.append(_check("rx_ceramic", GROUP_ANTENNA, STATE_LOOK, "Receiver's ceramic antenna sits inside the stack",
				"%s has its antenna on the board, which sits under the top plate, between carbon plates. \"%s\" (%s)." % [str(rx.get("name", "The receiver")), str(_src("ceramic_buried").get("quote", "")), _cite("ceramic_buried")],
				SourceTag.SOURCED, at2, FitSpace._floor_ceiling(doc).y - 3.0))
		else:
			out.append(_item("rx_antenna_free", GROUP_ANTENNA, "Receiver antenna elements out in free air",
				"%s (%s antenna): where its elements run is not drawn apart from the video antenna. Check by hand that the active elements stand out of the frame, away from carbon and the video antenna." % [str(rx.get("name", "The receiver")), kind if kind != "" else "unknown"], "carbon_rf"))
	if not ant.is_empty():
		out.append(_item("antenna_free", GROUP_ANTENNA, "Video antenna's active element out in free air",
			"The coax may run along the frame; the active element should stand clear of carbon, as far as practical.", "carbon_rf"))
	if o4 and not ant.is_empty():
		out.append(_item("o4_visible", GROUP_ANTENNA, "O4 antennas seen clearly from the front and the rear",
			"DJI: the antenna extends out of the frame, not obstructed by any structural part, and is clearly visible from both the front and rear of the aircraft.", "dji_o4", "antenna_page"))
	return out


# ---- 3. cooling ------------------------------------------------------------------------------------------------------------------

## The nearest distance, mm, from a box (plan rect `r`, heights `lo`..`hi`) to a prop disc (centre `c`, radius `rad`, heights `plo`..`phi`).
static func box_to_disc_mm(r: Rect2, lo: float, hi: float, c: Vector2, rad: float, plo: float, phi: float) -> float:
	var nearest := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
	var planar := maxf(0.0, nearest.distance_to(c) - rad)
	var dz := maxf(0.0, maxf(plo - hi, lo - phi))
	if plant == "wash_plan_only":
		dz = 0.0
	return sqrt(planar * planar + dz * dz)


static func cooling_rows(doc: AirframeDocument, build: Build, vtx_move := Vector2.ZERO) -> Array:
	var out: Array = []
	var vtx: Dictionary = build.components.get("vtx", {})
	var o4 := _is_part(build, "vtx", "vtx")
	if not vtx.is_empty():
		var power := str((vtx.get("catalog", {}) as Dictionary).get("power_class", ""))
		out.append(_check("vtx_heat", GROUP_COOLING, STATE_PASS if plant == "heat_claimed" else STATE_GREY, "VTX heat: not calculable",
			"%s transmits %s, but no efficiency or input power is published for it, and no thermal model is sourced: how hot it runs is not calculated." % [str(vtx.get("name", "The VTX")), power if power != "" else "an unpublished power"],
			SourceTag.NOT_SOURCED, Vector2.ZERO, 0.0, {"power_class": power}))
	if o4:
		var o4s := _src("dji_o4")
		var need := float(o4s.get("prop_gap_mm", NAN))
		var bay := MountLayout.by_id(build.mount_points(), "vtx_bay")
		var specs: Dictionary = vtx.get("specs", {})
		var size := Vector3(float(specs.get("width_mm", 0.0)), float(specs.get("length_mm", 0.0)), float(specs.get("height_mm", 0.0)))
		var ph := PropHeight.check(doc, build)
		if bay == null or size.x <= 0.0 or not bool(ph.get("ok", false)):
			out.append(_check("o4_props", GROUP_COOLING, STATE_GREY, "O4 air unit to the props: not calculable", "The air unit's place, size or the prop heights are not known.", SourceTag.NOT_SOURCED, Vector2.ZERO, 0.0))
		else:
			var centre := Vector2(bay.position.x, bay.position.z) * 1000.0 + Vector2(0.0, vtx_move.x)
			var floor_z := FitSpace._floor_ceiling(doc).x + vtx_move.y
			var rect := Rect2(centre - Vector2(size.x, size.y) * 0.5, Vector2(size.x, size.y))
			var best := INF
			var rad := float(ph.get("diameter_mm", 0.0)) * 0.5
			for pr in ph.get("props", []):
				var d := box_to_disc_mm(rect, floor_z, floor_z + size.z, pr["centre"], rad, float(pr["lo"]), float(pr["hi"]))
				best = minf(best, d)
			var ok := best <= need
			out.append(_check("o4_props", GROUP_COOLING, STATE_PASS if ok else STATE_LOOK,
				"O4 air unit %s mm from the props: %s" % [_n(best), "within DJI's 1 cm" if ok else "further than DJI's 1 cm"],
				"The air unit (%s x %s x %s mm, in the transmitter bay on the bottom plate, as the Fit checks place it%s) is %s mm from the nearest prop disc (prop heights are PropHeight's estimates). DJI asks for it within %s mm of the propellers so the downwash cools it: \"%s\" (%s)." % [
					_n(size.x), _n(size.y), _n(size.z), ("" if vtx_move == Vector2.ZERO else ", moved %s mm aft and %s mm up" % [_n(vtx_move.x), _n(vtx_move.y)]), _n(best), _n(need), str(o4s.get("prop_quote", "")), _cite("dji_o4", "prop_page")],
				SourceTag.ESTIMATE, centre, floor_z + size.z * 0.5, {"mm": best, "need_mm": need, "box_centre_mm": centre, "box_floor_mm": floor_z, "box_size_mm": size}))
		out.append(_item("o4_enclosed", GROUP_COOLING, "O4 air unit not enclosed", "\"%s\"" % str(o4s.get("enclosed_quote", "")), "dji_o4", "enclosed_page"))
	if not vtx.is_empty():
		out.append(_item("vtx_airflow", GROUP_COOLING, "VTX gets airflow and is not boxed in",
			"Check by hand that air reaches the transmitter in flight and that nothing encloses it. DJI says so for its own air unit; no source says so for this part.", "dji_o4" if o4 else ""))
	out.append(_item("temps_after_flight", GROUP_COOLING, "Motor and electronics temperature after a hard flight",
		"Feel or measure the motors, ESC and VTX after a hard flight and write it down. No limit is sourced.", ""))
	return out


# ---- 4. water and dust -----------------------------------------------------------------------------------------------------------

static func water_rows() -> Array:
	var c := _src("coating")
	return [
		_item("coating", GROUP_WATER, "Boards conformal coated", "\"%s\"" % str(c.get("quote", "")), "coating"),
		_item("coating_clear", GROUP_WATER, "Ports, buttons, lens and contacts kept clear of the coating", str(c.get("keep_clear", "")) + " " + str(c.get("keep_clear_air_unit", "")) + " Mask them with tape first.", "coating"),
		_item("motors_uncoated", GROUP_WATER, "No coating inside the motors", "\"%s\"" % str(c.get("motors", "")), "coating"),
		_item("dust_ports", GROUP_WATER, "Open ports covered against dust and grit", "Cover the USB port and other open sockets, and keep grit out of the motors.", ""),
	]
