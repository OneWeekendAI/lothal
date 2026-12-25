class_name TestCutReady
extends RefCounted
## Frame item 17, the back end: supplier rules (CutSuppliers), the weave on the cut sheet, edge-finishing notes, and the STEP
## file (StepWriter). Hand-worked on the stock 5" (DesignSession.default_for_class("five_inch")):
##   - DragonPlate's 1/8 in (3.175 mm) bit cannot route the 2.4 mm motor holes: 4 per arm x 4 arms = 16 holes, FAIL; the M3 holes
##     (drawn 3.18 mm across, as the polygon samples 3.2) are routable;
##   - Rapid Protos' +/-0.10 mm routing tolerance: a 3.18 mm M3 hole can come out 3.08 mm, 0.08 mm over its 3.0 mm screw, PASS;
##     a 3.08 mm hole (still an M3 clearance by size) comes out 2.98 mm, FAIL;
##   - weave at 0 deg (3K twill 0/90 is the only woven stock); the four X arms point at +-45 / +-135 deg, so all four run 45 deg to
##     the weave, E(45) = 49 GPa against 70 along it (data/materials.json); an arm along x runs 0 deg off and does not warn, one at
##     30 deg does;
##   - STEP volume = sum of plate area x thickness = 4 x 1694.98 mm2 x 5 mm + 6266.16 x 2 + 6143.13 x 2 = 58 718 mm3.
## The STEP file is read back by FreeCAD (OpenCascade) when it is installed: six valid solids, volume within 0.5 %. Without it the
## structural checks still run and the suite says the CAD read was skipped.
## Each planted error (CutSuppliers.plant, StepWriter.plant) must turn at least one case red.

const FREECAD := "/Applications/FreeCAD.app/Contents/Resources/bin/freecadcmd"
const HAND_VOLUME_MM3 := 58718.1
const CUT_PLANTS := ["corners_use_frame_bit", "hole_limit_radius", "tolerance_added", "grey_web_passes", "weave_45", "weave_warn_at_45_only", "note_claims_45"]
const STEP_PLANTS := ["hole_moved_1mm", "holes_dropped", "thickness_halved", "units_metre", "wall_normal_inward"]

static var cad_note := ""


static func run() -> Array:
	var out: Array = []
	CutSuppliers.plant = ""
	StepWriter.plant = ""
	var base := _cases()
	for c in base:
		out.append(TestResult.new("cut ready: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	var n := base.size()
	for p in CUT_PLANTS + STEP_PLANTS:
		if p in CUT_PLANTS:
			CutSuppliers.plant = p
		else:
			StepWriter.plant = p
		var res := _cases()
		CutSuppliers.plant = ""
		StepWriter.plant = ""
		var broken: Array = []
		for c in res:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(60))
		out.append(TestResult.new("cut ready: planted error '%s' is caught (all %d cases ran)" % [p, n], not broken.is_empty() and res.size() == n, str(broken)))
	out.append(TestResult.new("cut ready: STEP read back by a CAD reader: " + cad_note, true, cad_note))
	return out


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _row(rows: Array, id: String) -> Dictionary:
	for r in rows:
		if str(r["id"]) == id:
			return r
	return {}


static func _stock() -> AirframeDocument:
	return DesignSession.default_for_class("five_inch").frame_document()


static func _copy(d: AirframeDocument) -> AirframeDocument:
	return AirframeDocument.from_dictionary(d.to_dictionary())


## An L-shaped plate with its one inside corner filleted at `r` mm (eight arc points), and nothing else inside.
static func _l_plate(r: float) -> AirframeDocument:
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 10)])
	# Inside corner at (10, 10): the edge comes in along -x at y = 10 and leaves along +y at x = 10.
	var c := Vector2(10 + r, 10 + r)
	for i in 9:
		var a := deg_to_rad(270.0 - 90.0 * float(i) / 8.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	pts.append_array(PackedVector2Array([Vector2(10, 40), Vector2(0, 40)]))
	var d := AirframeDocument.new()
	d.name = "L"
	d.plates = [{"outline": AirframeDocument.flatten(pts), "holes": [], "thickness_mm": 2.0, "z_mm": 0.0, "role": AirframeDocument.ROLE_BOTTOM}]
	return d


static func _point_like(old: Variant, v: Vector2) -> Variant:
	if old is Vector2:
		return v
	if old is PackedFloat64Array:
		return PackedFloat64Array([v.x, v.y])
	return [v.x, v.y]


static func _cases() -> Array:
	var out: Array = []
	var stock := _stock()
	var mats := FrameMaterials.load_default()

	# --- Supplier data: every supplier has a read date; SendCutSend is honestly not read; no price anywhere.
	var all_dated := true
	var any_price := false
	for id in CutSuppliers.ids():
		all_dated = all_dated and str(CutSuppliers.supplier(id).get("read_on", "")) == "2026-12-25"
		any_price = any_price or CutSuppliers.supplier(id).get("price", null) != null
	out.append(_r("four suppliers, each with its read date, none with a price", CutSuppliers.ids().size() == 4 and all_dated and not any_price, CutSuppliers.ids()))

	# --- Hand: DragonPlate on the stock 5".
	var dp := CutSuppliers.checks(stock, "dragonplate")
	var holes: Dictionary = _row(dp, "routed_holes")
	out.append(_r("stock 5\" DragonPlate: 16 holes of 2.4 mm (4 per arm x 4 arms) cannot be routed by the 3.175 mm bit -> FAIL",
		str(holes.get("state", "")) == CutSuppliers.FAIL and int(holes.get("count", -1)) == 16 and str(holes.get("text", "")).contains("2.4"), holes))
	var m3_routable := true
	for h in CutSuppliers.hole_list(stock):
		if absf(float(h["d"]) - 3.2) < 0.1:
			m3_routable = m3_routable and float(h["d"]) >= 3.175
	out.append(_r("stock 5\" DragonPlate: every M3 hole (3.2 mm) is at least the bit, so none of them is in the 16", m3_routable, ""))
	out.append(_r("stock 5\" DragonPlate: no hole tolerance published -> clearance row GREY, never pass",
		str(_row(dp, "clearance").get("state", "")) == CutSuppliers.GREY, _row(dp, "clearance")))
	var quoted := true
	for id in CutSuppliers.ids():
		var pr := _row(CutSuppliers.checks(stock, id), "price")
		quoted = quoted and str(pr.get("state", "")) == CutSuppliers.GREY and (str(pr.get("value", "")).contains("quote") or str(pr.get("value", "")).contains("no shop price"))
	out.append(_r("price is a quote for every supplier (grey, no figure)", quoted, ""))
	var web_grey := true
	for id in CutSuppliers.ids():
		web_grey = web_grey and str(_row(CutSuppliers.checks(stock, id), "web").get("state", "")) == CutSuppliers.GREY
	out.append(_r("minimum web is grey for every supplier (no page publishes one)", web_grey, ""))
	var scs := CutSuppliers.counts(CutSuppliers.checks(stock, "sendcutsend"))
	out.append(_r("SendCutSend (page refused): every row grey", int(scs[CutSuppliers.GREY]) == 7 and int(scs[CutSuppliers.PASS]) == 0, scs))

	# --- Hand: Rapid Protos tolerance on M3 holes.
	var rp: Dictionary = _row(CutSuppliers.checks(stock, "rapid_protos"), "clearance")
	out.append(_r("stock 5\" Rapid Protos: 3.18 - 0.10 - 3.00 = 0.08 mm spare -> PASS",
		str(rp.get("state", "")) == CutSuppliers.PASS and absf(float(rp.get("spare_mm", -1.0)) - 0.08) < 0.015, rp.get("spare_mm", "")))
	var tight := _copy(stock)
	var hole := PackedVector2Array()
	for i in 24:
		hole.append(Vector2(0, 0) + Vector2(cos(-TAU * i / 24.0), sin(-TAU * i / 24.0)) * 1.54)
	var p4: Dictionary = tight.plates[4]
	var hs: Array = (p4["holes"] as Array).duplicate()
	hs.append(AirframeDocument.flatten(hole))
	p4["holes"] = hs
	var rp2: Dictionary = _row(CutSuppliers.checks(tight, "rapid_protos"), "clearance")
	out.append(_r("a 3.08 mm M3 hole at +/-0.10 comes out 2.98 mm, under its 3.0 mm screw -> FAIL",
		str(rp2.get("state", "")) == CutSuppliers.FAIL and absf(float(rp2.get("spare_mm", 1.0)) + 0.02) < 0.005, rp2.get("spare_mm", "")))

	# --- Inside corners with the supplier's bit, not the frame's.
	var l1 := _l_plate(1.0)
	var c_dp: Dictionary = _row(CutSuppliers.checks(l1, "dragonplate"), "corners")
	var c_own: Dictionary = _row(CutSuppliers.checks(l1, "own_router"), "corners")
	out.append(_r("a 1.0 mm fillet: tighter than DragonPlate's R 1.59 (FAIL), fine for the frame's 1/16 in bit R 0.79 (PASS)",
		str(c_dp.get("state", "")) == CutSuppliers.FAIL and int(c_dp.get("count", 0)) >= 1 and str(c_own.get("state", "")) == CutSuppliers.PASS, [c_dp.get("value"), c_own.get("value")]))

	# --- Weave.
	var wv := CutSuppliers.weave(stock, mats)
	out.append(_r("3K twill 0/90 has a weave at 0 deg", bool(wv["has_weave"]) and float(wv["angle_deg"]) == 0.0, wv))
	var arms := CutSuppliers.arm_weave(stock, mats)
	var all45 := arms.size() == 4
	for a in arms:
		all45 = all45 and absf(float(a["off_deg"]) - 45.0) < 0.01 and bool(a["warn"]) and absf(float(a["modulus_gpa"]) - 49.0) < 0.01
	out.append(_r("stock 5\": all four X arms run 45 deg to the weave, E 49 GPa vs 70, each warns", all45, arms))
	# Item 22 (the note was pinned to "does NOT use 45-deg figures"; the map now does): 3K twill 0/90 carries a 45-deg tensile record of
	# 137.758 MPa (2 x 9.99 ksi at 5 % strain, NCAMP p35; item 22 session 2 moved the margin limit from the 77.911 offset to this ultimate) and
	# E(45) 49 GPa, against 600 MPa and 70 GPa along it, so the note quotes 138 MPa and 49 GPa.
	var note := CutSuppliers.weave_strength_note(stock, mats)
	out.append(_r("stock 5\": the weave note says the strength map rates the 45-deg arms at the 45-deg figures (138 MPa, 49 GPa vs 600, 70)",
		note == "The strength map rates these arms at the 45-deg figures: 138 MPa (a +-45 coupon pulled along its length) and 49 GPa, against 600 MPa and 70 GPa along it."
			and is_nan(mats.strength_value(stock.material_id, "bending_strength", "45")), note))
	var turned := _copy(stock)
	var a0: Dictionary = turned.plates[0]
	var root := AirframeDocument.point_of(a0["root_point"])
	var along := 0.0
	var at30 := false
	for ang in [0.0, 30.0]:
		a0["tip_point"] = _point_like(a0["tip_point"], root + Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * 50.0)
		var first: Dictionary = CutSuppliers.arm_weave(turned, mats)[0]
		if ang == 0.0:
			along = float(first["off_deg"]) + (1.0 if bool(first["warn"]) else 0.0)
		else:
			at30 = absf(float(first["off_deg"]) - 30.0) < 0.01 and bool(first["warn"])
	out.append(_r("an arm along the weave is 0 deg off and quiet; one at 30 deg warns", absf(along) < 0.01 and at30, [along, at30]))
	var steel := _copy(stock)
	steel.material_id = "aluminium_6061"
	out.append(_r("an isotropic stock has no weave and no arrow", not bool(CutSuppliers.weave(steel, mats)["has_weave"]) and FrameExport.weave_arrow(steel, Vector2.ZERO).is_empty(), steel.material_id))

	# --- The cut sheet: arrow angle drawn, warning and finishing lines with sources.
	var svg := FrameExport.to_svg(stock, FrameExport.LAYOUT_NEST)
	var svg_ang := _svg_arrow_angle(svg)
	out.append(_r("SVG cut sheet: the weave arrow is drawn at 0 deg, 30 mm long", absf(svg_ang.x) < 0.01 and absf(svg_ang.y - 30.0) < 0.01, svg_ang))
	var dxf := FrameExport.to_dxf(stock)
	var dxf_ang := _dxf_arrow_angle(dxf)
	out.append(_r("DXF: the weave arrow is a LINE on NOTES at 0 deg, 30 mm long", absf(dxf_ang.x) < 0.01 and absf(dxf_ang.y - 30.0) < 0.01, dxf_ang))
	out.append(_r("both sheets say 4 of 4 arms run 45 deg to the weave", svg.contains("WEAVE WARNING: 4 of 4 arms run 45 deg") and dxf.contains("WEAVE WARNING: 4 of 4 arms run 45 deg"), ""))
	out.append(_r("both sheets carry the edge finishing notes with the Oscar Liang source", svg.count("Edge finish:") == 4 and dxf.count("Edge finish:") == 4 and dxf.contains("oscarliang.com/fpv-drone-frames"), svg.count("Edge finish:")))
	var chosen := _copy(stock)
	chosen.cut_supplier_id = "dragonplate"
	var dxf2 := FrameExport.to_dxf(chosen)
	out.append(_r("with DragonPlate chosen the sheet carries its cut width and the broken rule; without, 'not sourced' as before",
		dxf2.contains("DragonPlate CNC cut width: 3.175 mm; hole tolerance: not published") and dxf2.contains("Breaks a DragonPlate rule: 16 holes") \
		and dxf.contains("CNC cut width: not sourced") and not dxf.contains("Breaks a"), ""))
	var reread := AirframeDocument.from_dictionary(chosen.to_dictionary())
	out.append(_r("the chosen cutter survives save and load; an unchosen frame saves no key", reread.cut_supplier_id == "dragonplate" and not stock.to_dictionary().has("cut_supplier_id"), reread.cut_supplier_id))

	# --- STEP.
	var step := StepWriter.to_step(stock, "stock.step")
	var expected := StepWriter.expected_volume_mm3(stock)
	var plate_v := 0.0
	for p in stock.plates:
		plate_v += absf(float(PolygonProps.region_properties(AirframeDocument.plate_outline(p), AirframeDocument.plate_holes(p)).get("area", 0.0))) * AirframeDocument.plate_thickness_mm(p)
	out.append(_r("STEP expected volume = plates' area x thickness = 58 718 mm3 (hand), within 0.5 %",
		absf(expected - HAND_VOLUME_MM3) <= 0.005 * HAND_VOLUME_MM3 and absf(plate_v - HAND_VOLUME_MM3) <= 0.005 * HAND_VOLUME_MM3, [expected, plate_v]))
	var st := _structure(step)
	out.append(_r("STEP structure: AP214 header, millimetres, 6 solids, every #ref defined", bool(st["header"]) and bool(st["mm"]) and int(st["solids"]) == 6 and int(st["dangling"]) == 0, st))
	out.append(_r("STEP structure: every edge used exactly twice, once each way (closed shells)", int(st["edges"]) > 0 and int(st["bad_edges"]) == 0, [st["edges"], st["bad_edges"]]))
	out.append(_r("STEP structure: every wall's plane normal points out of the material", int(st["walls"]) > 0 and int(st["inward_walls"]) == 0, [st["walls"], st["inward_walls"]]))
	var hc := _hole_check(stock, step)
	out.append(_r("STEP holes: every drilled hole of the drawing is in the file at its centre and diameter (top and bottom face, 0.01 mm), none extra",
		int(hc["want"]) > 0 and int(hc["missing"]) == 0 and int(hc["got"]) == int(hc["want"]), hc))
	var cad := _cad_read(step)
	if cad.is_empty():
		cad_note = "skipped: no FreeCAD at %s (structural checks only, not verified by a CAD reader)" % FREECAD
	else:
		cad_note = "FreeCAD %d solids, volume %.1f mm3 vs %.1f expected, valid %s" % [int(cad["solids"]), float(cad["volume"]), plate_v, str(cad["valid"])]
		out.append(_r("FreeCAD reads the STEP: 6 valid closed solids, volume within 0.5 % of the plates' area x thickness",
			int(cad["solids"]) == 6 and bool(cad["valid"]) and bool(cad["closed"]) and absf(float(cad["volume"]) - plate_v) <= 0.005 * plate_v, cad))
	return out


static func _svg_arrow_angle(svg: String) -> Vector2:
	var i := svg.find('<g id="weave"')
	if i < 0:
		return Vector2(NAN, NAN)
	var rx := RegEx.new()
	rx.compile('<line x1="([-0-9.]+)" y1="([-0-9.]+)" x2="([-0-9.]+)" y2="([-0-9.]+)"')
	var m := rx.search(svg, i)
	if m == null:
		return Vector2(NAN, NAN)
	var d := Vector2(float(m.get_string(3)) - float(m.get_string(1)), float(m.get_string(4)) - float(m.get_string(2)))
	return Vector2(rad_to_deg(atan2(d.y, d.x)), d.length())


static func _dxf_arrow_angle(dxf: String) -> Vector2:
	var lines := dxf.split("\n")
	for i in lines.size() - 14:
		if lines[i] == "0" and lines[i + 1] == "LINE" and lines[i + 3] == FrameExport.DXF_NOTES_LAYER:
			var d := Vector2(float(lines[i + 11]) - float(lines[i + 5]), float(lines[i + 13]) - float(lines[i + 7]))
			return Vector2(rad_to_deg(atan2(d.y, d.x)), d.length())
	return Vector2(NAN, NAN)


## Item 17: the hole centres and diameters the STEP file carries, read back from its entities (every inner FACE_BOUND loop's
## vertices: centroid, and twice the mean radius), against the drawing's own holes (each solid plate's hole polygons, at the plate's
## bottom and top z). A hole moved 1 mm used to pass the whole suite: volume, validity and structure do not see where a hole is.
static func _hole_check(document: AirframeDocument, step: String) -> Dictionary:
	var ents := {}
	var rx := RegEx.new()
	rx.compile("^#(\\d+)=(.*);$")
	for line in step.substr(step.find("DATA;")).split("\n"):
		var m := rx.search(line)
		if m != null:
			ents[int(m.get_string(1))] = m.get_string(2)
	var ref := RegEx.new()
	ref.compile("#(\\d+)")
	var num := RegEx.new()
	num.compile("[-0-9.eE+]+")
	var got: Array = []
	for id in ents:
		var body: String = ents[id]
		if not body.begins_with("FACE_BOUND("):
			continue
		var loop: String = ents[int(ref.search(body).get_string(1))]
		var pts: Array = []
		for o in ref.search_all(loop):
			var edge: String = ents[int(ents[int(o.get_string(1))].split("#")[1].to_int())]
			var vertex: String = ents[int(ref.search(edge).get_string(1))]
			var point: String = ents[int(ref.search(vertex).get_string(1))]
			var xyz: Array = num.search_all(point.substr(point.find("(", point.find(",")))).map(func(mm): return float(mm.get_string()))
			pts.append(Vector3(xyz[0], xyz[1], xyz[2]))
		got.append(_circle_of(pts))
	var want: Array = []
	for plate in document.plates:
		if not PlateLayers.solid_plate(plate):
			continue
		var z0 := AirframeDocument.plate_z_mm(plate)
		for h in AirframeDocument.plate_holes(plate):
			var hole: PackedVector2Array = h
			if hole.size() < 3:
				continue
			for z in [z0, z0 + AirframeDocument.plate_thickness_mm(plate)]:
				var pts: Array = []
				for q in hole:
					pts.append(Vector3(q.x, q.y, z))
				want.append(_circle_of(pts))
	var left := got.duplicate()
	var missing := 0
	var worst := ""
	for w in want:
		var hit := -1
		for i in left.size():
			if (left[i]["c"] as Vector3).distance_to(w["c"]) <= 0.01 and absf(float(left[i]["d"]) - float(w["d"])) <= 0.01:
				hit = i
				break
		if hit < 0:
			missing += 1
			if worst == "":
				worst = "no hole at %s d %.3f" % [w["c"], w["d"]]
		else:
			left.remove_at(hit)
	return {"want": want.size(), "got": got.size(), "missing": missing, "first_missing": worst}


static func _circle_of(pts: Array) -> Dictionary:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= maxf(1.0, pts.size())
	var r := 0.0
	for p in pts:
		r += Vector2(p.x - c.x, p.y - c.y).length()
	return {"c": c, "d": 2.0 * r / maxf(1.0, pts.size())}


## A small ISO 10303-21 reader: entities by id, then the checks a reader would trip on.
static func _structure(step: String) -> Dictionary:
	var ents := {}
	var rx := RegEx.new()
	rx.compile("^#(\\d+)=(.*);$")
	var data_at := step.find("DATA;")
	for line in step.substr(data_at).split("\n"):
		var m := rx.search(line)
		if m != null:
			ents[int(m.get_string(1))] = m.get_string(2)
	var refs := RegEx.new()
	refs.compile("#(\\d+)")
	var dangling := 0
	var solids := 0
	var uses := {}
	for id in ents:
		var body: String = ents[id]
		for m in refs.search_all(body):
			if not ents.has(int(m.get_string(1))):
				dangling += 1
		if body.begins_with("MANIFOLD_SOLID_BREP("):
			solids += 1
		if body.begins_with("ORIENTED_EDGE("):
			var e := int(refs.search(body).get_string(1))
			var fwd := body.ends_with(".T.)")
			var u: Array = uses.get(e, [0, 0])
			u[0 if fwd else 1] += 1
			uses[e] = u
	var edges := 0
	var bad := 0
	for id in ents:
		if str(ents[id]).begins_with("EDGE_CURVE("):
			edges += 1
			var u: Array = uses.get(id, [0, 0])
			if u[0] != 1 or u[1] != 1:
				bad += 1
	# Walls: plane normal against the right-hand side of the face's first edge, as walked.
	var walls := 0
	var inward := 0
	for id in ents:
		var body: String = ents[id]
		if not body.begins_with("ADVANCED_FACE("):
			continue
		var ids := refs.search_all(body)
		var plane: String = ents[int(ids[ids.size() - 1].get_string(1))]
		var axis: String = ents[int(refs.search(plane).get_string(1))]
		var ax_ids := refs.search_all(axis)
		var normal := _vec(ents[int(ax_ids[1].get_string(1))])
		if absf(normal.z) > 1.0e-6:
			continue
		walls += 1
		var bound: String = ents[int(ids[0].get_string(1))]
		var loop: String = ents[int(refs.search(bound).get_string(1))]
		var oe: String = ents[int(refs.search(loop).get_string(1))]
		var ec: String = ents[int(refs.search(oe).get_string(1))]
		var ec_ids := refs.search_all(ec)
		var p0 := _vec(ents[int(refs.search(ents[int(ec_ids[0].get_string(1))]).get_string(1))])
		var p1 := _vec(ents[int(refs.search(ents[int(ec_ids[1].get_string(1))]).get_string(1))])
		if not oe.ends_with(".T.)"):
			var t := p0
			p0 = p1
			p1 = t
		var dd := p1 - p0
		if Vector3(dd.y, -dd.x, 0.0).dot(normal) <= 0.0:
			inward += 1
	return {"header": step.begins_with("ISO-10303-21;") and step.contains("AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }"),
		"mm": step.contains("(LENGTH_UNIT()NAMED_UNIT(*)SI_UNIT(.MILLI.,.METRE.))"), "solids": solids, "dangling": dangling,
		"edges": edges, "bad_edges": bad, "walls": walls, "inward_walls": inward, "entities": ents.size()}


static func _vec(body: String) -> Vector3:
	var rx := RegEx.new()
	rx.compile("\\(([-0-9.E+]+),([-0-9.E+]+),([-0-9.E+]+)\\)")
	var m := rx.search(body)
	return Vector3(float(m.get_string(1)), float(m.get_string(2)), float(m.get_string(3))) if m != null else Vector3.ZERO


## FreeCAD's own reader (OpenCascade) on the file: `{solids, volume, valid, closed}`, or {} when FreeCAD is not installed.
static func _cad_read(step: String) -> Dictionary:
	if not FileAccess.file_exists(FREECAD):
		return {}
	var dir := OS.get_temp_dir().path_join("lothal-step-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("frame.step")
	var py := dir.path_join("read.py")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(step)
	f.close()
	var g := FileAccess.open(py, FileAccess.WRITE)
	g.store_string("import Part\ns = Part.read(%s)\nprint('RESULT %%d %%.6f %%s %%s' %% (len(s.Solids), s.Volume, s.isValid(), all(x.Shells[0].isClosed() for x in s.Solids)))\n" % JSON.stringify(path))
	g.close()
	var output: Array = []
	OS.execute(FREECAD, ["-c", "exec(open('%s').read())" % py], output, true)
	for p in [path, py]:
		DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(dir)
	var rx := RegEx.new()
	rx.compile("RESULT (\\d+) ([-0-9.e+]+) (True|False) (True|False)")
	var m := rx.search("\n".join(PackedStringArray(output)))
	if m == null:
		return {"solids": 0, "volume": 0.0, "valid": false, "closed": false, "raw": "\n".join(PackedStringArray(output)).right(300)}
	return {"solids": int(m.get_string(1)), "volume": float(m.get_string(2)), "valid": m.get_string(3) == "True", "closed": m.get_string(4) == "True"}
