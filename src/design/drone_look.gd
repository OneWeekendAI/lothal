class_name DroneLook
extends RefCounted
## The one drawing of a fitted drone, used by the Design Space and by the sim (SimDroneModel): which nodes the class model
## draws, the extra instances ("battery#2"), and the mount a raised or second pack rests on. Static; the caller owns the nodes.

const EXTRA_NODE_OF := {"battery": "battery", "camera": "camera", "antenna": "antennas", "gps": "gps"}
## ESTIMATED: the tray under a pack, metres. Drawn only: its mass is not in the mass model (no catalogue part is a tray).
const TRAY_M := 0.002
const TRAY_LIP := 1.04          ## a tray over the plan of what it carries, ESTIMATED
const POST_RATIO := 0.06        ## post thickness over the pack's width, ESTIMATED
const TOUCH_M := 0.004          ## closer than this, a pack already sits on the plate and needs no posts


## {base: node name -> {xf, pivot}, nodes: node name -> MeshInstance3D} of the swappable parts under `root`, as SwapLook reads them.
static func capture(root: Node) -> Dictionary:
	var base := {}
	var nodes := {}
	for node_name in SwapLook.nodes_in(root):
		var mi := root.find_child(node_name, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.mesh.get_aabb()
		var pivot := Vector3.ZERO
		match node_name:
			"battery":
				pivot = Vector3(0, wrap_extent_y(mi.mesh).x, 0)
			"stack":
				pivot = Vector3(0, box.position.y, 0)
			"antennas":
				pivot = Vector3(0, box.position.y, box.position.z)
		base[node_name] = {"xf": mi.transform, "pivot": pivot}
		nodes[node_name] = mi
	return {"base": base, "nodes": nodes}


## The pack's cells (wrap and end shrink) alone, in mesh space: the strap loop, pad and leads reach far past them.
static func cells_box(mesh: Mesh) -> AABB:
	var out := AABB()
	var first := true
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat == null or not String(mat.resource_name).begins_with("lipo_"):
			continue
		for v in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if first:
				out = AABB(v, Vector3.ZERO)
				first = false
			else:
				out = out.expand(v)
	return mesh.get_aabb() if first else out


static func wrap_extent_y(mesh: Mesh) -> Vector2:
	var b := cells_box(mesh)
	return Vector2(b.position.y, b.end.y)


## Draws every extra instance in `selection`, and the packs' mounts. Returns the nodes made (the caller frees them on a redraw).
## A second pack stands on a tray on the pack below, its cells where the one below's end; other parts step sideways by their own
## width. The seats are ESTIMATED (meta "seat"): Lothal knows the instance and its mass, not where the builder would put it.
static func draw_extras(look: Dictionary, drawn: Dictionary, selection: Dictionary, catalog: PartsCatalog) -> Array:
	var made: Array = []
	var nodes: Dictionary = look["nodes"]
	var keys: Array = selection.keys().filter(func(k): return ProjectSchema.is_extra_slot(String(k)) and String(selection[k]) != "")
	keys.sort_custom(func(a, b): return ProjectSchema.slot_index(String(a)) < ProjectSchema.slot_index(String(b)))
	var pack := nodes.get("battery") as MeshInstance3D
	var below := AABB()
	var packs := 1
	if pack != null and pack.visible:
		below = pack.transform * cells_box(pack.mesh)
		var deck := _deck_under(pack, below)
		if deck != null:
			made.append(deck)
	for k in keys:
		var key := String(k)
		var cat := ProjectSchema.base_category(key)
		var src := nodes.get(String(EXTRA_NODE_OF.get(cat, ""))) as MeshInstance3D
		# The main pack off and battery#2 on: the drone flies on the second, drawn on the empty seat.
		if src == null or (not src.visible and cat != "battery"):
			continue
		var copy := src.duplicate() as MeshInstance3D
		for c in copy.get_children():
			copy.remove_child(c)
			c.free()
		copy.name = key
		copy.visible = true
		copy.set_meta("seat", "ESTIMATED")
		src.get_parent().add_child(copy)
		made.append(copy)
		if cat == "battery":
			var now := {"battery": String(selection[k])}
			var fit: Dictionary = SwapLook.transforms({"battery": look["base"]["battery"]}, drawn, now, catalog)["battery"]
			copy.transform = fit["xf"]
			var cells := copy.transform * cells_box(copy.mesh)
			if below.size != Vector3.ZERO:
				packs += 1
				var tray := _tray("PackTray%d" % packs, Vector3(below.get_center().x, below.end.y + TRAY_M * 0.5, below.get_center().z),
					Vector2(maxf(below.size.x, cells.size.x), maxf(below.size.z, cells.size.z)))
				src.get_parent().add_child(tray)
				made.append(tray)
				var at := below.get_center()
				var c := cells.get_center()
				copy.position += Vector3(at.x - c.x, below.end.y + TRAY_M - cells.position.y, at.z - c.z)
				cells = copy.transform * cells_box(copy.mesh)
			below = cells
		else:
			var n := ProjectSchema.slot_index(key) - 1
			copy.transform = src.transform
			copy.position += src.transform.basis * (Vector3(src.mesh.get_aabb().size.x * 1.2, 0, 0) * float(n))
	return made


## A generated frame's hub is not the base model's body, which carried the pack higher: the pack gets a deck on four posts
## standing on the hub's top plate. Null when there is no generated hub, or the pack already sits on it.
static func _deck_under(pack: MeshInstance3D, cells: AABB) -> Node3D:
	var hub: MeshInstance3D = null
	for n in ["frame_hub_top", "frame_plate_top"]:
		if hub == null and pack.get_parent().get_node_or_null(ClassModel.GEN_NAME) != null:
			hub = pack.get_parent().get_node(ClassModel.GEN_NAME).get_node_or_null(n) as MeshInstance3D
	if hub == null:
		return null
	var top := (hub.transform * hub.get_aabb()).end.y
	var under := minf(cells.position.y, _pad_bottom(pack)) - TRAY_M
	if under - top < TOUCH_M:
		return null
	# No wider than the pack (a tray is, by TRAY_LIP): its rear corners would stand in the propeller discs.
	var deck := _tray("PackDeck", Vector3(cells.get_center().x, under + TRAY_M * 0.5, cells.get_center().z), Vector2(cells.size.x, cells.size.z) / TRAY_LIP)
	var w := cells.size.x * POST_RATIO
	# A post stands on the plate: a corner of the pack past its edge gets its post at the edge, still under the tray.
	var plate := hub.transform * hub.get_aabb()
	var reach := minf(plate.size.x, plate.size.z) * 0.5 - w * 0.75
	var room := (Vector2(cells.size.x, cells.size.z) - Vector2(w, w)) * 0.5
	var deck_at := Vector2(deck.position.x, deck.position.z)
	var hub_at := Vector2(plate.get_center().x, plate.get_center().z)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := _box(Vector3(w, under - top, w))
			var at := deck_at + Vector2(sx, sz) * room - hub_at
			# Slid in along the pack, not towards the middle: the stack stands there.
			if absf(at.x) < reach:
				at.y = clampf(at.y, -sqrt(reach * reach - at.x * at.x), sqrt(reach * reach - at.x * at.x))
			at = hub_at + at.limit_length(reach) - deck_at
			at = at.clamp(-room, room)
			post.position = Vector3(at.x, (top + under) * 0.5 - deck.position.y, at.y)
			deck.add_child(post)
	pack.get_parent().add_child(deck)
	return deck


## The underside of the rubber pad a pack lies on, as drawn (INF without one): the deck goes under the pad, not through it.
static func _pad_bottom(pack: MeshInstance3D) -> float:
	var low := INF
	for i in pack.mesh.get_surface_count():
		var mat := pack.mesh.surface_get_material(i)
		if mat != null and String(mat.resource_name) == "battery_pad_rubber":
			for v in pack.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (pack.transform * v).y)
	return low


static func _tray(nm: String, at: Vector3, plan: Vector2) -> MeshInstance3D:
	var t := _box(Vector3(plan.x * TRAY_LIP, TRAY_M, plan.y * TRAY_LIP))
	t.name = nm
	t.position = at
	t.set_meta("seat", "ESTIMATED")
	return t


static func _box(size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.16, 0.17)
	mat.roughness = 0.5
	m.material = mat
	mi.mesh = m
	return mi


## The class model's drawn-only stand-ins under the belly (node -> slot): a fitted payload is drawn in their place. The pod fills
## the same space; the cine camera hangs from the pod, and a larger box cuts through it.
const PAYLOAD_HIDES := {"payload": "pod", "cine_camera": "gimbal"}


static func payload_replaces_pod(nodes: Dictionary, has_payload: bool) -> void:
	for nm in PAYLOAD_HIDES:
		var dummy := nodes.get(nm) as MeshInstance3D
		if dummy != null and has_payload:
			dummy.visible = false


## The packs as fitted: "12S 32000mAh", or "12S 64000mAh (2 packs, parallel)".
static func pack_text(battery: Dictionary) -> String:
	var s: Dictionary = battery.get("specs", {})
	var cells := int(s.get("cells", 0))
	var text := "%s%dmAh" % ["%dS " % cells if cells > 0 else "", roundi(float(s.get("mah", 0.0)))]
	var n := int(s.get("pack_instances", 1))
	return text if n < 2 else "%s (%d packs, %s)" % [text, n, String(s.get("pack_wiring", PackCombine.PARALLEL))]
