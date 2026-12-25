class_name StepWriter
extends RefCounted
## Frame item 17: the frame's plates as a STEP file (ISO 10303-21, AP214 "automotive_design" schema), the 3D format machine
## shops and CAD programs read. Each plate is an extruded solid: its outline and every hole (pockets included, since the weight
## saver's cuts are holes) swept through its thickness, as a faceted B-rep: planar top and bottom faces, one planar wall per
## polygon edge. Millimetres, declared in the file's unit context. The flat plates sit at their assembly heights; upright side
## plates are laid flat beside them (as the STL is), via `FrameExport.printable_parts(document, false)`.
##
## The geometry is the document's own polygons, so the solid a CAD program measures is the plate the mass was computed from.
##
## Topology, per loop of n points (outline counter-clockwise, holes clockwise, as printable_parts guarantees): n bottom and n top
## vertices; n bottom, n top and n vertical edges. Top face: every top edge forwards (the outline counter-clockwise and the holes
## clockwise seen from +z is the right sense for a face whose normal is +z). Bottom face: every bottom edge backwards. Wall i:
## bottom edge i forwards, vertical edge i+1 forwards, top edge i backwards, vertical edge i backwards, normal = the edge's
## right-hand side (the material is on the left). Every edge is used once each way, so each shell is closed.

## Test hook ("" in the app): a named way of being wrong, so the suite can prove its checks catch it.
static var plant := ""

var _lines := PackedStringArray()
var _next := 1


func _add(entity: String) -> int:
	var id := _next
	_next += 1
	_lines.append("#%d=%s;" % [id, entity])
	return id


static func _f(v: float) -> String:
	# STEP REAL needs a decimal point; "%.6f" always prints one.
	return "%.6f" % v


func _point(p: Vector3) -> int:
	return _add("CARTESIAN_POINT('',(%s,%s,%s))" % [_f(p.x), _f(p.y), _f(p.z)])


func _dir(d: Vector3) -> int:
	var n := d.normalized()
	return _add("DIRECTION('',(%s,%s,%s))" % [_f(n.x), _f(n.y), _f(n.z)])


func _axis(origin: Vector3, normal: Vector3, ref: Vector3) -> int:
	return _add("AXIS2_PLACEMENT_3D('',#%d,#%d,#%d)" % [_point(origin), _dir(normal), _dir(ref)])


func _edge(v0: int, v1: int, p0: Vector3, p1: Vector3) -> int:
	var d := p1 - p0
	var vec := _add("VECTOR('',#%d,%s)" % [_dir(d), _f(d.length())])
	var line := _add("LINE('',#%d,#%d)" % [_point(p0), vec])
	return _add("EDGE_CURVE('',#%d,#%d,#%d,.T.)" % [v0, v1, line])


func _oriented(edge: int, forward: bool) -> int:
	return _add("ORIENTED_EDGE('',*,*,#%d,%s)" % [edge, ".T." if forward else ".F."])


func _loop(oriented: Array) -> int:
	var refs := PackedStringArray()
	for o in oriented:
		refs.append("#%d" % int(o))
	return _add("EDGE_LOOP('',(%s))" % ",".join(refs))


func _face(bounds: Array, plane_axis: int) -> int:
	var plane := _add("PLANE('',#%d)" % plane_axis)
	var refs := PackedStringArray()
	for b in bounds:
		refs.append("#%d" % int(b))
	return _add("ADVANCED_FACE('',(%s),#%d,.T.)" % [",".join(refs), plane])


## One extruded solid: `outline` counter-clockwise, `holes` clockwise, from z0 to z0 + thickness. Returns the solid's entity id.
func _solid(name: String, outline: PackedVector2Array, holes: Array, z0: float, thickness: float) -> int:
	var z1 := z0 + thickness
	var loops: Array = [outline]
	loops.append_array(holes)
	var faces: Array = []
	var top_bounds: Array = []
	var bottom_bounds: Array = []
	for li in loops.size():
		var pts: PackedVector2Array = loops[li]
		var n := pts.size()
		var vb: Array = []
		var vt: Array = []
		var pb: Array = []
		var pt: Array = []
		for p in pts:
			var b := Vector3(p.x, p.y, z0)
			var t := Vector3(p.x, p.y, z1)
			pb.append(b)
			pt.append(t)
			vb.append(_add("VERTEX_POINT('',#%d)" % _point(b)))
			vt.append(_add("VERTEX_POINT('',#%d)" % _point(t)))
		var eb: Array = []
		var et: Array = []
		var ev: Array = []
		for i in n:
			var j := (i + 1) % n
			eb.append(_edge(vb[i], vb[j], pb[i], pb[j]))
			et.append(_edge(vt[i], vt[j], pt[i], pt[j]))
			ev.append(_edge(vb[i], vt[i], pb[i], pt[i]))
		# Walls.
		for i in n:
			var j := (i + 1) % n
			var along: Vector3 = (pb[j] as Vector3) - (pb[i] as Vector3)
			var normal := Vector3(along.y, -along.x, 0.0)
			if plant == "wall_normal_inward":
				normal = -normal
			var loop := _loop([_oriented(eb[i], true), _oriented(ev[j], true), _oriented(et[i], false), _oriented(ev[i], false)])
			var bound := _add("FACE_OUTER_BOUND('',#%d,.T.)" % loop)
			faces.append(_face([bound], _axis(pb[i], normal, along)))
		var top_oriented: Array = []
		for i in n:
			top_oriented.append(_oriented(et[i], true))
		var bottom_oriented: Array = []
		for k in n:
			var i := n - 1 - k
			bottom_oriented.append(_oriented(eb[i], false))
		var kind := "FACE_OUTER_BOUND" if li == 0 else "FACE_BOUND"
		top_bounds.append(_add("%s('',#%d,.T.)" % [kind, _loop(top_oriented)]))
		bottom_bounds.append(_add("%s('',#%d,.T.)" % [kind, _loop(bottom_oriented)]))
	faces.append(_face(top_bounds, _axis(Vector3(0, 0, z1), Vector3(0, 0, 1), Vector3(1, 0, 0))))
	faces.append(_face(bottom_bounds, _axis(Vector3(0, 0, z0), Vector3(0, 0, -1), Vector3(1, 0, 0))))
	var refs := PackedStringArray()
	for f in faces:
		refs.append("#%d" % int(f))
	var shell := _add("CLOSED_SHELL('',(%s))" % ",".join(refs))
	return _add("MANIFOLD_SOLID_BREP('%s',#%d)" % [_name(name), shell])


static func _name(s: String) -> String:
	# STEP strings are ISO 8859-1 between single quotes; a quote is doubled. Non-ASCII goes to '-' (as the DXF does).
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		out += ("''" if s[i] == "'" else s[i]) if c >= 32 and c < 127 else "-"
	return out


## The solids the file carries: `[{name, outline, holes, z_mm, thickness_mm, area_mm2}]`, one per outline of each printable part,
## each with the holes that lie inside it. `area_mm2` = outline area minus its holes, for the volume check.
static func solids(document: AirframeDocument) -> Array:
	var out: Array = []
	if document == null:
		return out
	var parts := FrameExport.printable_parts(document, false)
	for pi in parts.size():
		var part: Dictionary = parts[pi]
		var outlines: Array = part["outlines"]
		for oi in outlines.size():
			var outline: PackedVector2Array = outlines[oi]
			if outline.size() < 3:
				continue
			var mine: Array = []
			for h in part["holes"]:
				var hole: PackedVector2Array = h
				if hole.size() >= 3 and Geometry2D.is_point_in_polygon(hole[0], outline):
					mine.append(hole)
			var area := absf(_area(outline))
			for h in mine:
				area -= absf(_area(h))
			out.append({"name": "%s %d" % [str(part["name"]), pi + 1] + ("" if outlines.size() == 1 else "." + str(oi + 1)), "outline": outline, "holes": mine,
				"z_mm": float(part["z_mm"]), "thickness_mm": float(part["thickness_mm"]), "area_mm2": area})
	return out


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


## The total volume the file describes, mm^3: sum of area x thickness over `solids`.
static func expected_volume_mm3(document: AirframeDocument) -> float:
	var v := 0.0
	for s in solids(document):
		v += float(s["area_mm2"]) * float(s["thickness_mm"])
	return v


## The whole file as text. `file_name` goes in the header only.
static func to_step(document: AirframeDocument, file_name := "frame.step") -> String:
	var w := StepWriter.new()
	return w._build(document, file_name)


func _build(document: AirframeDocument, file_name: String) -> String:
	var title := _name(document.name if document != null else "frame")
	var app := _add("APPLICATION_CONTEXT('core data for automotive mechanical design processes')")
	_add("APPLICATION_PROTOCOL_DEFINITION('international standard','automotive_design',2000,#%d)" % app)
	var pctx := _add("PRODUCT_CONTEXT('',#%d,'mechanical')" % app)
	var pdctx := _add("PRODUCT_DEFINITION_CONTEXT('part definition',#%d,'design')" % app)
	var product := _add("PRODUCT('%s','%s','',(#%d))" % [title, title, pctx])
	_add("PRODUCT_RELATED_PRODUCT_CATEGORY('part',$,(#%d))" % product)
	var formation := _add("PRODUCT_DEFINITION_FORMATION('','',#%d)" % product)
	var pdef := _add("PRODUCT_DEFINITION('design','',#%d,#%d)" % [formation, pdctx])
	var pds := _add("PRODUCT_DEFINITION_SHAPE('','',#%d)" % pdef)
	var length_unit := _add("(LENGTH_UNIT()NAMED_UNIT(*)SI_UNIT(%s,.METRE.))" % (".MILLI." if plant != "units_metre" else "$"))
	var angle_unit := _add("(NAMED_UNIT(*)PLANE_ANGLE_UNIT()SI_UNIT($,.RADIAN.))")
	var solid_angle := _add("(NAMED_UNIT(*)SI_UNIT($,.STERADIAN.)SOLID_ANGLE_UNIT())")
	var uncertainty := _add("UNCERTAINTY_MEASURE_WITH_UNIT(LENGTH_MEASURE(1.E-05),#%d,'distance_accuracy_value','confusion accuracy')" % length_unit)
	var ctx := _add(("(GEOMETRIC_REPRESENTATION_CONTEXT(3)GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((#%d))GLOBAL_UNIT_ASSIGNED_CONTEXT((#%d,#%d,#%d))" +
		"REPRESENTATION_CONTEXT('Context3D','3D context, millimetres'))") % [uncertainty, length_unit, angle_unit, solid_angle])
	var origin := _axis(Vector3.ZERO, Vector3(0, 0, 1), Vector3(1, 0, 0))
	var items := PackedStringArray(["#%d" % origin])
	for s in solids(document):
		var holes: Array = s["holes"]
		if plant == "holes_dropped":
			holes = []
		elif plant == "hole_moved_1mm" and not holes.is_empty() and items.size() == 1:
			# Item 17's planted error: the first solid's first hole 1 mm along +x, outline untouched.
			holes = holes.duplicate()
			var moved := PackedVector2Array()
			for q in holes[0] as PackedVector2Array:
				moved.append(q + Vector2(1.0, 0.0))
			holes[0] = moved
		var thickness := float(s["thickness_mm"]) if plant != "thickness_halved" else float(s["thickness_mm"]) * 0.5
		items.append("#%d" % _solid(str(s["name"]), s["outline"], holes, float(s["z_mm"]), thickness))
	var rep := _add("ADVANCED_BREP_SHAPE_REPRESENTATION('%s',(%s),#%d)" % [title, ",".join(items), ctx])
	_add("SHAPE_DEFINITION_REPRESENTATION(#%d,#%d)" % [pds, rep])
	var head := PackedStringArray([
		"ISO-10303-21;",
		"HEADER;",
		"FILE_DESCRIPTION(('Lothal frame plates, extruded solids, millimetres'),'2;1');",
		"FILE_NAME('%s','%s',(''),(''),'Lothal','Lothal','');" % [_name(file_name), Time.get_datetime_string_from_system(true)],
		"FILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }'));",
		"ENDSEC;",
		"DATA;",
	])
	head.append_array(_lines)
	head.append_array(PackedStringArray(["ENDSEC;", "END-ISO-10303-21;"]))
	return "\n".join(head) + "\n"
