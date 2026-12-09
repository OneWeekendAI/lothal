class_name DrawnSolids
extends RefCounted
## Test aid: the solids a drawn model is made of, and how deep two of them pass through each other.
##
## A SOLID is one welded island of a node's own triangles, in model space (mm), so a battery's strap, cells and leads are three
## things and not one loose box. A propeller is the body it sweeps: its vertices turned about its own axis.
## DEPTH of a pair is the thickness of the volume they share: rays on a grid over the shared box, inside/outside of both read off
## the triangles; the longest shared run along a direction, and the smallest of those over up, across, along and both diagonals.

const GRID := 20
const SWEEP_RINGS := 14
const SWEEP_SIDES := 48
const WELD_MM := 0.02

var node := ""
var mats := ""            ## the materials it wears, sorted, "+"-joined
var tris := PackedVector3Array()
var box := AABB()
var _turned := {}         ## direction index -> [points, box]
static var _islands := {} ## mesh -> [[mats, points], ...] in mesh space; cleared by forget()


static func dirs() -> Array[Basis]:
	var d := sqrt(0.5)
	# Each basis's z row is the direction the rays run.
	var out: Array[Basis] = []
	for z in [Vector3.UP, Vector3.RIGHT, Vector3.BACK, Vector3(d, 0, d), Vector3(d, 0, -d)]:
		var x := Vector3.RIGHT if z == Vector3.UP else Vector3.UP
		out.append(Basis(x, z.cross(x), z).transposed())
	return out


static var _dirs: Array[Basis] = dirs()


static func forget() -> void:
	_islands.clear()


static func _of(n: String, m: String, pts: PackedVector3Array) -> DrawnSolids:
	var s := DrawnSolids.new()
	s.node = n
	s.mats = m
	s.tris = pts
	s.box = _box(pts)
	return s


static func _box(pts: PackedVector3Array) -> AABB:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	return AABB(lo, hi - lo)


static func xf_to(n: Node, top: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != top:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


static func shown(n: Node, top: Node) -> bool:
	while n != null and n != top:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return true


## Every solid drawn under `top`.
static func collect(top: Node) -> Array[DrawnSolids]:
	var out: Array[DrawnSolids] = []
	for nd in top.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi.mesh == null or String(mi.name).begins_with(PickRegistry.PROXY_PREFIX) or not shown(mi, top):
			continue
		var t := xf_to(mi, top)
		var nm := String(mi.name)
		if nm.begins_with("prop_"):
			out.append(_of(nm, "swept", swept(mi.mesh, t)))
			continue
		for isl in islands(mi.mesh):
			var pts: PackedVector3Array = t * (isl[1] as PackedVector3Array)
			for i in pts.size():
				pts[i] *= 1000.0
			out.append(_of(nm, isl[0], pts))
	return out


static func islands(mesh: Mesh) -> Array:
	if _islands.has(mesh):
		return _islands[mesh]
	var id_of := {}
	var parent := PackedInt32Array()
	var pts := PackedVector3Array()
	var ids := PackedInt32Array()
	var mat_of := PackedStringArray()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			ix = a[Mesh.ARRAY_INDEX]
		if ix.is_empty():
			ix.resize(v.size())
			for i in v.size():
				ix[i] = i
		var mat := mesh.surface_get_material(s)
		var mat_name := mat.resource_name if mat != null else ""
		var vid := PackedInt32Array()
		vid.resize(v.size())
		for i in v.size():
			var key := Vector3i((v[i] * 1000.0 / WELD_MM).round())
			if not id_of.has(key):
				id_of[key] = parent.size()
				parent.append(parent.size())
			vid[i] = id_of[key]
		for i in range(0, ix.size() - 2, 3):
			var r := _root(parent, vid[ix[i]])
			parent[_root(parent, vid[ix[i + 1]])] = r
			parent[_root(parent, vid[ix[i + 2]])] = r
			for k in 3:
				pts.append(v[ix[i + k]])
			ids.append(vid[ix[i]])
			mat_of.append(mat_name)
	var groups := {}
	var group_mats := {}
	for t in ids.size():
		var r := _root(parent, ids[t])
		if not groups.has(r):
			groups[r] = PackedInt32Array()
			group_mats[r] = {}
		groups[r].append(t)
		group_mats[r][mat_of[t]] = true
	var out: Array = []
	for r in groups:
		var p := PackedVector3Array()
		for t in groups[r]:
			for k in 3:
				p.append(pts[t * 3 + k])
		var names: Array = group_mats[r].keys()
		names.sort()
		out.append(["+".join(PackedStringArray(names)), p])
	_islands[mesh] = out
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


## The body a propeller sweeps about its node's own y axis: per ring of radius, the lowest and highest drawn vertex.
static func swept(mesh: Mesh, t: Transform3D) -> PackedVector3Array:
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	lo.resize(SWEEP_RINGS)
	hi.resize(SWEEP_RINGS)
	lo.fill(INF)
	hi.fill(-INF)
	var f := mesh.get_faces()
	var r_max := 0.0
	for v in f:
		r_max = maxf(r_max, Vector2(v.x, v.z).length())
	for i in range(0, f.size(), 3):
		var a := INF
		var b := 0.0
		for k in 3:
			var r := Vector2(f[i + k].x, f[i + k].z).length()
			a = minf(a, r)
			b = maxf(b, r)
		for ring in range(int(a / r_max * (SWEEP_RINGS - 0.001)), int(b / r_max * (SWEEP_RINGS - 0.001)) + 1):
			for k in 3:
				lo[ring] = minf(lo[ring], f[i + k].y)
				hi[ring] = maxf(hi[ring], f[i + k].y)
	# A stepped lathe outline: out along the top, back along the bottom.
	var line := PackedVector2Array()
	for ring in SWEEP_RINGS:
		if hi[ring] > -INF:
			line.append(Vector2(r_max * ring / SWEEP_RINGS, hi[ring]))
			line.append(Vector2(r_max * (ring + 1) / SWEEP_RINGS, hi[ring]))
	for ring in range(SWEEP_RINGS - 1, -1, -1):
		if hi[ring] > -INF:
			line.append(Vector2(r_max * (ring + 1) / SWEEP_RINGS, lo[ring]))
			line.append(Vector2(r_max * ring / SWEEP_RINGS, lo[ring]))
	var out := PackedVector3Array()
	for i in line.size():
		var p := line[i]
		var q := line[(i + 1) % line.size()]
		if p.is_equal_approx(q):
			continue
		for s in SWEEP_SIDES:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * s / SWEEP_SIDES)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (s + 1) / SWEEP_SIDES)
			var p1 := a * p.x + Vector3.UP * p.y
			var p2 := b * p.x + Vector3.UP * p.y
			var q1 := a * q.x + Vector3.UP * q.y
			var q2 := b * q.x + Vector3.UP * q.y
			for v in ([p1, q1, q2, p1, q2, p2] if p.x > 0.0 else [p1, q1, q2]):
				out.append(t * v * 1000.0)
	return out


func _turn(d: int) -> Array:
	if not _turned.has(d):
		var p := Transform3D(_dirs[d], Vector3.ZERO) * tris
		_turned[d] = [p, _box(p)]
	return _turned[d]


## mm, 0 when they share nothing thicker than `tol`.
static func depth(a: DrawnSolids, b: DrawnSolids, tol: float) -> float:
	var s := a.box.intersection(b.box).size
	if minf(s.x, minf(s.y, s.z)) <= tol:
		return 0.0
	# The shared box in each direction's own frame; then each is cut by the others, so two long tubes meeting at a corner are
	# looked at where they meet and not over a box as long as the tubes.
	var boxes: Array[AABB] = []
	for d in _dirs.size():
		var one := (a._turn(d)[1] as AABB).intersection(b._turn(d)[1])
		if minf(one.size.x, minf(one.size.y, one.size.z)) <= tol:
			return 0.0
		boxes.append(one)
	var best := INF
	for d in _dirs.size():
		var shared := boxes[d]
		for e in _dirs.size():
			if e != d:
				shared = shared.intersection(Transform3D(_dirs[d] * _dirs[e].transposed(), Vector3.ZERO) * boxes[e])
		if minf(shared.size.x, minf(shared.size.y, shared.size.z)) <= tol:
			return 0.0
		var ta := a._turn(d)
		var tb := b._turn(d)
		var ca := _crossings(ta[0], shared)
		if ca.is_empty():
			return 0.0
		var cb := _crossings(tb[0], shared)
		var run := 0.0
		for cell in ca:
			if cb.has(cell):
				run = maxf(run, _shared_run(ca[cell], cb[cell]))
		best = minf(best, run)
		if best <= tol:
			return 0.0
	return best


## grid cell -> PackedVector2Array of (height, +1/-1), where that cell's ray (along z) meets a triangle.
static func _crossings(pts: PackedVector3Array, shared: AABB) -> Dictionary:
	var out := {}
	var x0 := shared.position.x
	var y0 := shared.position.y
	var x1 := shared.end.x
	var y1 := shared.end.y
	# Off-centre, so a ray never runs along a symmetric part's own middle edge.
	var sx := shared.size.x / GRID
	var sy := shared.size.y / GRID
	var ox := x0 + sx * 0.4637
	var oy := y0 + sy * 0.5419
	for i in range(0, pts.size(), 3):
		var a := pts[i]
		var b := pts[i + 1]
		var c := pts[i + 2]
		var lx := minf(a.x, minf(b.x, c.x))
		var hx := maxf(a.x, maxf(b.x, c.x))
		if hx < x0 or lx > x1:
			continue
		var ly := minf(a.y, minf(b.y, c.y))
		var hy := maxf(a.y, maxf(b.y, c.y))
		if hy < y0 or ly > y1:
			continue
		var i0 := maxi(0, ceili((lx - ox) / sx))
		var i1 := mini(GRID - 1, floori((hx - ox) / sx))
		var j0 := maxi(0, ceili((ly - oy) / sy))
		var j1 := mini(GRID - 1, floori((hy - oy) / sy))
		if i0 > i1 or j0 > j1:
			continue
		var area := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
		if absf(area) < 1.0e-9:
			continue
		for gi in range(i0, i1 + 1):
			var x := ox + gi * sx
			for gj in range(j0, j1 + 1):
				var y := oy + gj * sy
				var u := ((x - a.x) * (c.y - a.y) - (c.x - a.x) * (y - a.y)) / area
				if u < 0.0 or u > 1.0:
					continue
				var w := ((b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y)) / area
				if w < 0.0 or u + w > 1.0:
					continue
				var cell := gi * GRID + gj
				var row: PackedVector2Array = out.get(cell, PackedVector2Array())
				row.append(Vector2(a.z + u * (b.z - a.z) + w * (c.z - a.z), signf(area)))
				out[cell] = row
	return out


## The longest run inside both. Where a ray's crossings do not balance (a pack's wrap is not a shut mesh) the solid is all
## of the ray between its first and last crossing, so an unshut part is never invisible.
static func _shared_run(ra: PackedVector2Array, rb: PackedVector2Array) -> float:
	var ev: Array = []
	var na := 0.0
	var nb := 0.0
	for e in ra:
		ev.append([e.x, e.y, 0.0])
		na += e.y
	for e in rb:
		ev.append([e.x, 0.0, e.y])
		nb += e.y
	var a_end := _span(ra)
	var b_end := _span(rb)
	ev.sort_custom(func(p, q): return p[0] < q[0])
	var wa := 0.0
	var wb := 0.0
	var best := 0.0
	for k in ev.size() - 1:
		wa += ev[k][1]
		wb += ev[k][2]
		var mid: float = (ev[k][0] + ev[k + 1][0]) * 0.5
		var in_a := wa != 0.0 if na == 0.0 else mid > a_end.x and mid < a_end.y
		var in_b := wb != 0.0 if nb == 0.0 else mid > b_end.x and mid < b_end.y
		if in_a and in_b:
			best = maxf(best, ev[k + 1][0] - ev[k][0])
	return best


static func _span(r: PackedVector2Array) -> Vector2:
	var out := Vector2(INF, -INF)
	for e in r:
		out = Vector2(minf(out.x, e.x), maxf(out.y, e.x))
	return out


## Is anything of `part` within `reach_mm` of anything of `support`: pushed that far up, down or sideways, does it run into it.
static func touches(part: Array, support: Array, reach_mm: float) -> bool:
	for p in part:
		for s in support:
			if not (p.box as AABB).grow(reach_mm).intersects(s.box):
				continue
			for push in [Vector3.ZERO, Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				if depth(p.moved(push * reach_mm), s, 0.1) > 0.0:
					return true
	return false


func moved(by: Vector3) -> DrawnSolids:
	return _of(node, mats, Transform3D(Basis.IDENTITY, by) * tris)
