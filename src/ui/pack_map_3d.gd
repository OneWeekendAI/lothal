class_name PackMap3D
extends Control
## The battery map's drawing: the pack in 3D, each series group, lead and plug in the colour of its share (`StrengthMapCanvas`'
## ramp, its over-the-limit pink and its "not calculated" grey), joints always grey, a white dot on the first part to give up.
## It works nothing out: PackMap has the figures. Colours are unshaded so they match the legend.
##
## A designed pack is drawn cell by cell in its own wiring. How a shelf pack is laid out is not published: its groups stand in
## a plain row. Leads and plug are not to scale.

const LOOK := Vector3(-24.0, 15.0, 0.0)
const PAD_PX := 28.0
const MOTORS_DRAWN := 4
const EDGE := Color(0.05, 0.06, 0.08)

var viewport: SubViewport
var camera: Camera3D
var parts: Array = []
## What is drawn: [{part (PackMap id), kind (box, cell, wire, joint), at, size, to (wires)}].
var pieces: Array = []
var _root: Node3D
var _names: Control
var _marks: Array = []
var _dot: Variant = null
var _box := AABB()


func _init() -> void:
	name = "PackMap3D"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 280)
	clip_contents = true
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(viewport)
	_root = Node3D.new()
	viewport.add_child(_root)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	viewport.add_child(camera)
	_names = Control.new()
	_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_names.set_anchors_preset(Control.PRESET_FULL_RECT)
	_names.draw.connect(_draw_names)
	add_child(_names)
	resized.connect(_aim)


static func colour_of(share: float) -> Color:
	if is_nan(share):
		return StrengthMapCanvas.UNCHECKED_FILL
	return StrengthMapCanvas.OVER if PackMap.is_over(share) else StrengthMapCanvas.ramp(share)


## The entry of `rows` that series group `s` (or a lead, plug or joint by `id`) belongs to; {} when there is none.
static func part_of(rows: Array, id: String, s := -1) -> Dictionary:
	for row in rows:
		if (s >= 0 and s in row["group"]) or (s < 0 and row["id"] == id):
			return row
	return {}


func show_map(build: Build, rows: Array) -> void:
	parts = rows
	pieces = layout(build)
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	_marks = []
	_dot = null
	_box = AABB(pieces[0]["at"], Vector3.ZERO)
	# No dot when several reach their limit together.
	var first := String(PackMap.first_of(rows).get("id", "")) if PackMap.tied_first(rows).size() == 1 else ""
	var tops := {}
	for piece in pieces:
		var row := part_of(rows, piece["part"], piece.get("s", -1))
		if row.is_empty():
			continue
		var node := MeshInstance3D.new()
		node.mesh = _mesh_of(piece)
		node.material_override = _paint(colour_of(row["share"]))
		node.position = piece["at"]
		if piece["kind"] == "wire":
			node.quaternion = Quaternion(Vector3.UP, (piece["to"] as Vector3).normalized())
		elif piece["kind"] == "cell":
			node.rotation.x = PI / 2.0
		_root.add_child(node)
		if piece["kind"] in ["box", "cell"]:
			var line := MeshInstance3D.new()
			line.mesh = _edges_of(piece)
			line.material_override = _paint(EDGE)
			line.position = piece["at"]
			_root.add_child(line)
		var half: Vector3 = piece["size"] * 0.5 if piece["kind"] != "wire" else (piece["to"] as Vector3).abs() * 0.5
		_box = _box.merge(AABB(piece["at"] - half, half * 2.0))
		var top: Vector3 = piece["at"] + Vector3(0.0, half.y, 0.0)
		if piece["kind"] in ["box", "cell"] and piece["part"] == "group":
			top = piece["at"] + Vector3(0.0, 0.0, half.z)   # a group's number stands on its front, clear of the joints
		var under: Vector3 = piece["at"] + Vector3(0.0, -half.y, half.z)
		var key := "%s%d" % [piece["part"], piece.get("s", -1)]
		if not tops.has(key) or (under.z > tops[key]["under"].z if piece.get("low", false) else top.y > tops[key]["at"].y):
			tops[key] = {"at": top, "under": under, "text": piece.get("label", ""), "low": piece.get("low", false),
				"on": piece["part"] == "group"}
		if row["id"] == first and _dot == null and not is_nan(row["share"]):
			_dot = piece["at"] + (Vector3(0.0, -half.y * 0.55, half.z) if piece["kind"] != "wire" else Vector3.ZERO)
	_marks = tops.values().filter(func(m: Dictionary) -> bool: return m["text"] != "")
	_aim()


## The pieces of this build's pack, its leads and its plug, in metres of the pack; X runs along the series groups.
static func layout(build: Build) -> Array:
	var out: Array = []
	var record := build.battery
	var lay := PackCells.layout(build)
	var series: int = lay["series"]
	var side: int = lay["parallel"]
	var pitch := 0.0
	var tall := 0.0
	var deep := 0.0
	if BatteryCard.is_designed(record):
		var cell := BatteryCard.design_cell(record)
		var s: Dictionary = cell.get("specs", {})
		var round_cell := String(cell.get("form", "pouch")) == "cylindrical"
		var one := Vector3(float(s.get("diameter_mm", 0.0)), float(s.get("diameter_mm", 0.0)), float(s.get("length_mm", 0.0))) if round_cell \
			else Vector3(float(s.get("thickness_mm", 0.0)), float(s.get("width_mm", 0.0)), float(s.get("length_mm", 0.0)))
		one = one.max(Vector3(1.0, 1.0, 1.0)) / 1000.0
		# Round cells: groups side by side, their parallel cells one above another. Pouches: one stack, a group's cells together.
		pitch = one.x if round_cell else one.x * side
		tall = one.y * side if round_cell else one.y
		deep = one.z
		for g in series:
			for c in side:
				var at := Vector3(pitch * g, one.y * (c - (side - 1) * 0.5), 0.0) if round_cell \
					else Vector3(pitch * g + one.x * (c - (side - 1) * 0.5), 0.0, 0.0)
				out.append({"part": "group", "s": g, "kind": "cell" if round_cell else "box", "at": at, "size": one * 0.96, "label": str(g + 1)})
	else:
		var dims := Build.battery_size_of(record)
		var sides := [dims.x, dims.y, dims.z]
		sides.sort()
		pitch = maxf(sides[2] / series, sides[0] * 0.12)
		tall = sides[0]
		deep = sides[1]
		for g in series:
			out.append({"part": "group", "s": g, "kind": "box", "at": Vector3(pitch * g, 0.0, 0.0),
				"size": Vector3(pitch * 0.92, tall, deep), "label": str(g + 1)})
	for g in series - 1:
		out.append({"part": "joints", "kind": "joint", "at": Vector3(pitch * (g + 0.5), tall * 0.5, 0.0),
			"size": Vector3(pitch * 0.5, tall * 0.06, deep * 0.3)})
	var length := pitch * series
	var x := pitch * (series - 0.5)
	# A short, tall pack still gets leads long enough to name one by one.
	var unit := maxf(length, 1.6 * maxf(tall, deep))
	var thick := unit * 0.014
	var gap := unit * 0.045
	var reach := unit * 0.34
	for z in [-gap, gap]:
		out.append(_wire("pack_lead", Vector3(x, 0.0, z), Vector3(reach, 0.0, 0.0), thick, "Pack leads", false))
	x += reach
	var plug := Vector3(unit * 0.1, unit * 0.07, gap * 2.0 + thick * 4.0)
	out.append({"part": "plug", "kind": "box", "at": Vector3(x + plug.x * 0.5, 0.0, 0.0), "size": plug, "label": "Plug", "low": true})
	x += plug.x
	for z in [-gap, gap]:
		out.append(_wire("main_lead", Vector3(x, 0.0, z), Vector3(reach, 0.0, 0.0), thick, "Main lead", false))
	x += reach
	for i in MOTORS_DRAWN:
		out.append(_wire("motor_lead", Vector3(x, 0.0, 0.0),
			Vector3(reach, 0.0, (i - (MOTORS_DRAWN - 1) * 0.5) * gap * 1.5), thick * 0.55, "Motor leads", true))
	return out


static func _wire(part: String, from: Vector3, along: Vector3, radius: float, label: String, low: bool) -> Dictionary:
	return {"part": part, "kind": "wire", "at": from + along * 0.5, "to": along, "size": Vector3(radius, along.length(), radius),
		"label": label, "low": low}


static func _mesh_of(piece: Dictionary) -> Mesh:
	var full: Vector3 = piece["size"]
	if piece["kind"] in ["box", "joint"]:
		var box := BoxMesh.new()
		box.size = full
		return box
	var rod := CylinderMesh.new()
	rod.radial_segments = 20
	rod.rings = 1
	rod.top_radius = full.x if piece["kind"] == "wire" else full.x * 0.5
	rod.bottom_radius = rod.top_radius
	rod.height = full.y if piece["kind"] == "wire" else full.z
	return rod


## Dark lines round a box or a round cell's two ends, so neighbours of one colour still read apart.
static func _edges_of(piece: Dictionary) -> Mesh:
	var h: Vector3 = piece["size"] * 0.502
	var points := PackedVector3Array()
	if piece["kind"] == "box":
		for a in 8:
			for bit in [1, 2, 4]:
				if a & bit == 0:
					for i in [a, a | bit]:
						points.append(Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	else:
		for z in [-h.z, h.z]:
			for i in 24:
				for k in [i, i + 1]:
					points.append(Vector3(cos(TAU * k / 24.0) * h.x, sin(TAU * k / 24.0) * h.y, z))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


static func _paint(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	return m


## Puts the camera where every piece, and the names round it, are inside the picture.
func _aim() -> void:
	if pieces.is_empty() or size.x < 1.0 or size.y < 1.0:
		return
	var turn := Basis.from_euler(Vector3(deg_to_rad(LOOK.x), deg_to_rad(LOOK.y), 0.0))
	var centre := _box.get_center()
	var half := Vector3.ZERO
	for i in 8:
		half = half.max(((_box.get_endpoint(i) - centre) * turn).abs())
	# Metres from top to bottom of the picture (the camera's size); the width follows.
	camera.size = 2.0 * maxf(half.y * size.y / maxf(size.y - 2.0 * PAD_PX, 20.0), half.x * size.y / maxf(size.x - 2.0 * PAD_PX, 20.0))
	camera.transform = Transform3D(turn, centre + turn.z * half.z * 2.0)
	camera.near = half.z * 0.5
	camera.far = half.z * 4.0
	_names.queue_redraw()


## Where a point of the pack is in this control.
func screen_of(at: Vector3) -> Vector2:
	var p := camera.transform.affine_inverse() * at
	return size * 0.5 + Vector2(p.x, -p.y) * size.y / camera.size


func _draw_names() -> void:
	if pieces.is_empty():
		return
	var font := get_theme_default_font()
	var px := LothalTheme.FONT_SIZE_SMALL
	for m in _marks:
		var wide := font.get_string_size(m["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := screen_of(m["under"] if m["low"] else m["at"]) \
			+ Vector2(-wide * 0.5, px * 0.4 if m["on"] else px + 6.0 if m["low"] else -10.0)
		at.x = clampf(at.x, 2.0, maxf(size.x - wide - 2.0, 2.0))
		_names.draw_string_outline(font, at, m["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, EDGE)
		_names.draw_string(font, at, m["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px, LothalTheme.TEXT_MAIN)
	if _dot != null:
		_names.draw_circle(screen_of(_dot), 6.0, EDGE)
		_names.draw_circle(screen_of(_dot), 4.5, Color.WHITE)
