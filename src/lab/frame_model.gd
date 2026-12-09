class_name FrameModel
extends Node3D
## Procedural frame geometry, generated from a chosen frame part's real specs rather than
## authored as a fixed asset. Picking the 7" frame over the 3" one must make the arms
## genuinely longer because arm_mm changed — a hand-modelled mesh (even one that gets
## uniformly scaled to "look right") would decouple the geometry the pilot sees from the
## arm_mm that drives the physics, and the whole point of this workbench (architecture.md:
## "Models: Godot primitives (v1)") is that picking a part changes what you see AND what you
## fly, from the same number. Motors, props and batteries are out of scope here — frame only.
##
## Node layout after rebuild():
##   Arm_M1..Arm_M4  — one BoxMesh per MotorLayout.MOTOR_NAMES, spanning centre to arm tip
##   Pad_M1..Pad_M4  — motor-mount pad at each arm tip; arm_tips[name] points at these
##   PlateTop, PlateBottom — the twin centre plates
##
## It also publishes `mount_points`: the places on this frame where something attaches. See
## mount_points_for(), and MountPoint for what a mount point is.
const INCH_M := 0.0254

## Arm cross-section for a frame the plate model cannot describe — see `_build_placeholder_body`.
##
## THESE ARE NO LONGER HOW A FRAME IS DRAWN. Every plate frame is now extruded from the polygons in
## its `AirframeDocument` (airframe.md §7.2), so an arm is as wide as it is drawn and as thick as
## its stock. What is left of the old ratios is a fallback for MOULDED frames, which have no plate
## geometry at all (§0) and which §7.3 says need a primitive that does not exist yet. It is a
## placeholder for a shape nobody has modelled, and it is named as one; nothing reads it.
const ARM_WIDTH_TO_LENGTH_RATIO := 1.0 / 8.0
const ARM_THICKNESS_TO_WIDTH_RATIO := 0.5

## How a frame is LAID OUT — plate size, standoff height, strap-slot minimum — now lives in
## MountLayout, next to the mount table it decides. These aliases keep the names readable at the
## drawing call sites below; they are the same constants, not copies of them.
const CENTRE_PLATE_TO_ARM_RATIO := MountLayout.CENTRE_PLATE_TO_ARM_RATIO

## Fallback bolt spacing (metres) when a frame's motor_mount string cannot be parsed, e.g.
## "16x16" -> 0.016. Falls back to a fraction of arm_m so an odd/missing string still
## produces a sane pad instead of a magic constant with no relation to this frame at all.
const PAD_SIZE_TO_ARM_RATIO := 0.12
const PAD_THICKNESS_M := 0.003

## dict of MotorLayout motor name -> the Node3D sitting exactly at that motor's position
## (the mount pad). Tests assert against this rather than walking get_children().
var arm_tips: Dictionary = {}
## THE ONE SOURCE for how high an arm's end stands: motor name -> Vector2(top, bottom) of the arm's surfaces at its motor, metres.
## The pads are placed from it; motors and props from motor_seat_y / lower_seat_y.
var _arm_faces: Dictionary = {}
## The arrangement the arms and pads follow (null = the quad). A non-quad one replaces the plate document
## with the stand-in body: arms radiating at geometry.angles_deg from centre plates.
var geometry: MotorGeometry = null

## The top centre plate. Named alongside arm_tips and for the same reason: it is a MOUNTING
## SURFACE, and anything bolted to it should hang off it rather than be positioned next to it, so a
## frame rebuild takes its payload with it. The battery is the first such thing.
var plate_top: MeshInstance3D
## Side length of the centre plates, in metres. What the pack's overhang is measured against, so
## the number the fit check uses is the plate that is actually on screen.
var plate_side_m := 0.0
## Every place on this frame where something attaches, in the order mount_points_for() lists them.
## Regenerated on every rebuild, because a mount is a position on a plate and the plates move.
var mount_points: Array[MountPoint] = []

## Every plate that was actually drawn, as `{name, outline_mm, y_m}` in the order they were built.
##
## THE ARMS ARE IN HERE, and that is why this exists. Frames are plates in this app (§7.2) — an arm
## is part of a plate's outline, not a separate solid — so the silhouette a camera looks past is the
## plate outline and there is nothing else to ask. `CameraView` reads this for the containment check
## plans/2026-08-26-propulsion-room-design.md §5 P10c asks for.
##
## The OUTLINE is stored at build time for the same reason `_plate_top_face_m` is: an extruded plate
## is an ArrayMesh, and recovering a polygon from its triangles would be a second, lossier
## definition of a shape the document already states exactly.
##
## The HEIGHT is not stored. It is read off the node when asked, because `_seat_top_plate_on_its_mount`
## MOVES both structural plates after `_build_plates` has run — the mount table wins over the
## drawing, see its note — so a height captured at build time would be right for every decorative
## plate and wrong for the top and bottom ones. That is the same shape of defect as the guard ring
## reading its own `position`: correct in isolation, wrong on every aircraft, and invisible to a
## test that captures the number the same way the code does.
##
## Empty for a moulded frame, and that is a real answer rather than a missing one: `_build_placeholder_body`
## draws a stand-in precisely because the plate model cannot describe that shape, so it has no
## outline to publish and the check says so instead of inventing one.
var plate_polygons: Array[Dictionary] = []

## Every UPRIGHT plate that was drawn (airframe gaps G5): `{name, node, outline_mm, seat, offset_m}`.
## Kept apart from `plate_polygons` because those are read as flat outlines at a height, and an
## upright plate's outline is in its own standing plane — `side_plate_points_m` gives its corners in
## the airframe's frame instead.
var side_plates: Array[Dictionary] = []


## Each upright plate's outline as world points in this node's frame, metres: `{name: PackedVector3Array}`.
## Read through the node's own transform, so it is where the plate is drawn, after the seating.
func side_plate_points_m() -> Dictionary:
	var out := {}
	for record in side_plates:
		var node: Node3D = record["node"]
		if not is_instance_valid(node):
			continue
		var points := PackedVector3Array()
		for point in record["outline_mm"]:
			points.append(node.transform * AirframeDocument.world_m(point, 0.0))
		out[str(record["name"])] = points
	return out


## Each drawn plate as `{name, outline_mm, y_m}`, the height read off the node as it now stands.
func plate_polygons_m() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for record in plate_polygons:
		var node: Node3D = record["node"]
		if not is_instance_valid(node):
			continue
		out.append({
			"name": record["name"],
			"outline_mm": record["outline_mm"],
			"thickness_mm": float(record.get("thickness_mm", 0.0)),
			"y_m": node.position.y,
		})
	return out

## Height of the top plate's upper face above the datum, metres. Stored rather than measured back
## off the mesh: an extruded plate is an ArrayMesh with no `size` to read, and the number was always
## a property of the document rather than of the box that happened to represent it.
var _plate_top_face_m := 0.0


## Clears any previously generated geometry and rebuilds it from `frame`. Safe to call
## repeatedly with different frames; the only state that survives a call is this node
## itself and the `arm_tips` dictionary, which is fully replaced each time.
## `plate_gap_m` is the standoff height the builder has chosen (AssemblyTweaks). A negative value
## means "whatever this frame implies", which is what every caller with no opinion passes — the
## default is derived, so a frame change moves it rather than freezing it at whatever the frame
## on screen happened to be when the file was first written.
func rebuild(frame: Dictionary, plate_gap_m: float = -1.0, p_geometry: MotorGeometry = null,
		p_arm_m: float = -1.0) -> void:
	rebuild_document(AirframeDocument.from_catalog_frame(frame), frame, plate_gap_m, p_geometry, p_arm_m)


## Draws one `AirframeDocument`. The door the Airframe room's editor uses, and the one `rebuild`
## goes through — a preset and a frame somebody drew reach the same code, which is the whole point
## of §2 making them the same object.
##
## `frame` is still taken, and only for two things the DOCUMENT does not carry: the catalog material
## name that decides how the surface looks, and the mount table, which is MountLayout's and is keyed
## off published specs. Neither is geometry.
func rebuild_document(
	document: AirframeDocument,
	frame: Dictionary,
	plate_gap_m: float = -1.0,
	p_geometry: MotorGeometry = null,
	p_arm_m: float = -1.0
) -> void:
	geometry = p_geometry
	for child in get_children():
		remove_child(child)
		child.queue_free()
	arm_tips.clear()
	_arm_faces.clear()
	plate_polygons.clear()
	side_plates.clear()
	plate_top = null
	plate_side_m = 0.0
	_plate_top_face_m = 0.0

	var arm_m: float = float(frame.get("specs", {}).get("arm_mm", 0.0)) / 1000.0
	if p_arm_m >= 0.0 and _non_quad():
		arm_m = p_arm_m
	var material := _material_for(frame)
	plate_gap_m = drawn_gap_m(frame, plate_gap_m, arm_m)

	# A drawn plate document is a four-arm X; any other arrangement is drawn procedurally from the geometry.
	if document != null and not document.plates.is_empty() and not _non_quad() and _tube_model(frame).is_empty():
		_build_plates(document, material, plate_gap_m)
	else:
		# A moulded frame, or a document with nothing drawn in it yet. §7.3: a duct or a moulded
		# body is genuinely three-dimensional and the plate model cannot describe it, so this is an
		# explicit stand-in rather than a claim about the shape.
		_build_placeholder_body(arm_m, frame, material, plate_gap_m)

	mount_points = mount_points_for(frame, plate_gap_m)
	_seat_top_plate_on_its_mount()
	_stand_side_plates()
	# Last: a pad lies on its arm, and the seating above moves the plates the arms are part of.
	_build_pads(arm_m, frame, material)


## Height of the face a motor bolts down onto (its pad's upper face), metres.
func motor_seat_y(motor_name: String) -> float:
	var pad := arm_tips.get(motor_name) as Node3D
	return pad.position.y + PAD_THICKNESS_M * 0.5 if pad != null else 0.0


## Height of the face a coaxial arm's lower motor hangs from (the arm's underside), metres.
func lower_seat_y(motor_name: String) -> float:
	return (_arm_faces.get(motor_name, Vector2.ZERO) as Vector2).y


## Vector2(top, bottom) of the arm at a motor standing at `tip`.
func _arm_faces_at(tip: Vector3, arm_m: float, tube: Dictionary) -> Vector2:
	if not tube.is_empty():
		var half := ArmSection.half_depth_m(ArmSection.section_at(tube, arm_m - ArmSection.root_m(tube, arm_m)))
		return Vector2(half, -half)
	if plate_polygons.is_empty():
		var half_box := 0.5 * arm_m * ARM_WIDTH_TO_LENGTH_RATIO * ARM_THICKNESS_TO_WIDTH_RATIO
		return Vector2(half_box, -half_box)
	# The plate under the motor (the highest one if several are); none there, the nearest plate.
	var at := Vector2(tip.x, tip.z) * 1000.0
	var best := Vector2.ZERO
	var best_gap := INF
	for record in plate_polygons_m():
		var outline: PackedVector2Array = record["outline_mm"]
		var gap := 0.0
		if not Geometry2D.is_point_in_polygon(at, outline):
			gap = INF
			for i in outline.size():
				gap = minf(gap, at.distance_to(Geometry2D.get_closest_point_to_segment(at, outline[i], outline[(i + 1) % outline.size()])))
		var half_t := float(record["thickness_mm"]) * 0.5e-3
		var faces := Vector2(float(record["y_m"]) + half_t, float(record["y_m"]) - half_t)
		if gap < best_gap or (gap == best_gap and faces.x > best.x):
			best_gap = gap
			best = faces
	return best


## Standoff height when nobody has chosen one. Forwards to MountLayout, which decides it — asking
## a frame about its own standoffs is a reasonable thing to do, and these accessors stay so that
## every existing caller keeps asking the question where it makes sense to ask it.
func _non_quad() -> bool:
	return geometry != null and not geometry.standard_quad


func _names() -> Array:
	return MotorLayout.MOTOR_NAMES if geometry == null else geometry.names


static func default_plate_gap_m(frame: Dictionary = {}) -> float:
	return MountLayout.default_plate_gap_m(frame)


## The shortest standoff that still leaves two plates: one plate thickness. Below that the gap is
## thinner than the parts either side of it and the stack reads as a single slab.
static func min_plate_gap_m(frame: Dictionary = {}) -> float:
	return MountLayout.min_plate_gap_m(frame)


## Height of the top plate's UPPER face above the airframe's origin — the surface anything strapped
## to the top of the stack rests on. Read off the generated plate rather than recomputed from the
## gap, so a standoff tweak carries whatever sits on it without the caller knowing there is a
## standoff at all. Zero before the first rebuild().
func plate_top_face_m() -> float:
	return _plate_top_face_m


## Every place on this frame where something attaches. The table itself is MountLayout's, because
## the MASS MODEL needs it too and Build must not instantiate a Node3D to find out where its own
## pack is — see MountLayout for why the arithmetic moved down rather than being copied up.
static func mount_points_for(frame: Dictionary, plate_gap_m: float) -> Array[MountPoint]:
	return MountLayout.for_frame(frame, plate_gap_m)


## How far fore or aft anything mounted on this frame may be slid before it is inside a propeller
## hub. MountLayout's, for the same reason.
static func mount_reach_m(arm_m: float) -> float:
	return MountLayout.reach_m(arm_m)


static func max_plate_gap_m(arm_m: float) -> float:
	return MountLayout.max_plate_gap_m(arm_m)


## Every plate in the document, extruded from its own outline at its own thickness and height.
##
## §7.2's whole claim in one loop: change a polygon, the mesh changes, because there is no second
## representation. The plate you see IS the polygon `AirframeProperties` integrates and `ArmProfile`
## measures — so an arm that looks 5 mm thick on screen is the 5 mm that is cubed in the bending
## stiffness, rather than a box scaled by a constant that nothing else reads.
func _build_plates(
	document: AirframeDocument,
	material: StandardMaterial3D,
	plate_gap_m: float
) -> void:
	# THE TWO VERTICAL DATUMS, RECONCILED IN ONE PLACE.
	#
	# An `AirframeDocument` measures height from the BOTTOM of the frame: the bottom plate sits at
	# z = 0 and everything else stacks above it (§2). `MountLayout` — which is where the mass model
	# and every mount position come from — measures from the MIDDLE: the bottom plate's centre is at
	# −gap/2 and the top plate's at +gap/2, so the origin sits between them.
	#
	# Both are right for what they do. A document is a thing you cut and bolt together, and its
	# natural zero is the table it lies on; the simulation's natural zero is the point it rotates
	# about. What is NOT allowed is for the picture to use one and the mount table the other, which
	# is what happened when plates first became extrusions: the pack floated 10 mm above a plate that
	# had moved out from under it.
	#
	# So the drawing is mapped onto the mount table's convention here, and only here: centre the
	# stack on the origin, and rescale it to whatever standoff the builder has chosen.
	# Upright plates (G5) are not layers of the stack and take no part in where its middle is; they
	# are stood on whichever layer they rest on, after the seating (`_stand_side_plates`).
	var centres := PackedFloat64Array()
	var lowest := INF
	var highest := -INF
	for plate in document.plates:
		var value := AirframeDocument.plate_z_mm(plate) + AirframeDocument.plate_thickness_mm(plate) * 0.5
		centres.append(value)
		if AirframeDocument.is_upright(plate):
			continue
		lowest = minf(lowest, value)
		highest = maxf(highest, value)
	if not is_finite(lowest):
		lowest = 0.0
		highest = 0.0
	var authored_gap := highest - lowest
	var middle := (lowest + highest) * 0.5
	# Centre-to-centre, matching MountLayout's meaning of "gap" exactly — see its `for_frame`, where
	# the top plate's centre is at +gap/2.
	var target_gap := plate_gap_m * 1000.0 if plate_gap_m >= 0.0 else authored_gap
	var stretch := 1.0
	if authored_gap > 0.0 and target_gap > 0.0:
		stretch = target_gap / authored_gap

	for index in document.plates.size():
		var plate: Dictionary = document.plates[index]
		var outline := AirframeDocument.plate_outline(plate)
		var thickness := AirframeDocument.plate_thickness_mm(plate)
		var role := str(plate.get("role", "plate"))
		# Its centre, on the shared datum. The mesh is centred on its own origin, so this is the
		# node's height and not part of the geometry.
		var centre := (centres[index] - middle) * stretch
		var mesh := PlateMesh.extrude(outline, thickness)
		if mesh == null:
			# A self-intersecting or degenerate outline. Skipped rather than drawn wrong, and it is
			# not silent: FrameWarnings has already told the builder in the room where they drew it.
			continue

		if AirframeDocument.is_upright(plate):
			_add_side_plate(document, plate, index, mesh, material, middle, stretch)
			continue

		var node := MeshInstance3D.new()
		# The two structural plates keep the names they have always had. Several callers and tests
		# ask this node for "PlateTop" by name, and a rename would be a change to everything that
		# has ever mounted anything on a frame in exchange for nothing.
		node.name = _node_name_for(role, index)
		node.mesh = mesh
		node.material_override = material
		node.position = Vector3(0.0, centre / 1000.0, 0.0)
		add_child(node)

		# Recorded here rather than anywhere later: this is the one place that knows both the
		# outline and the height it was seated at.
		plate_polygons.append({
			"name": node.name,
			"outline_mm": outline,
			"thickness_mm": thickness,
			"node": node,
		})

		# The top plate is a MOUNTING SURFACE, not just geometry — the pack is strapped to it and
		# hangs off this node, so a frame rebuild takes its payload with it.
		if role == AirframeDocument.ROLE_TOP or plate_top == null:
			var face := (centre + thickness * 0.5) / 1000.0
			if role == AirframeDocument.ROLE_TOP or face > _plate_top_face_m:
				plate_top = node
				_plate_top_face_m = face
				plate_side_m = _outline_side_m(outline)


## One upright plate (G5). The extruded mesh lies in its local XZ with its thickness along local Y;
## the basis turns local X (the plate's s) to world Z, local Z (its h) to world Y and local Y (its
## normal) to world X — a cyclic permutation, so a proper rotation and the faces stay outward.
##
## WHERE IT STANDS is decided after the seating moves the structural plates: it rests on the flat
## plate whose upper face is nearest below its base, at the same offset above that face the document
## gives it, so a cage drawn on the bottom plate stays on the bottom plate whatever the standoff.
func _add_side_plate(document: AirframeDocument, plate: Dictionary, index: int, mesh: ArrayMesh,
		material: StandardMaterial3D, middle: float, stretch: float) -> void:
	var node := MeshInstance3D.new()
	node.name = "SidePlate_%d" % index
	node.mesh = mesh
	node.material_override = material
	var base := AirframeDocument.plate_z_mm(plate)
	node.transform = Transform3D(
		Basis(Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)),
		Vector3(AirframeDocument.plate_x_mm(plate) / 1000.0, (base - middle) * stretch / 1000.0, 0.0))
	add_child(node)
	# The flat plate it rests on: the highest upper face at or below its base.
	var seat_index := -1
	var seat_face := -INF
	for other_index in document.plates.size():
		var other: Dictionary = document.plates[other_index]
		if AirframeDocument.is_upright(other):
			continue
		var face := AirframeDocument.plate_z_mm(other) + AirframeDocument.plate_thickness_mm(other)
		if face <= base + 1.0e-6 and face > seat_face:
			seat_face = face
			seat_index = other_index
	side_plates.append({
		"name": node.name, "node": node, "outline_mm": AirframeDocument.plate_outline(plate),
		"seat": _node_name_for(str((document.plates[seat_index] as Dictionary).get("role", "plate")),
			seat_index) if seat_index >= 0 else "",
		"seat_thickness_m": AirframeDocument.plate_thickness_mm(document.plates[seat_index]) / 1000.0
			if seat_index >= 0 else 0.0,
		"offset_m": (base - seat_face) / 1000.0 if seat_index >= 0 else 0.0,
	})


## Stands each upright plate on the plate it rests on, as that plate now sits.
func _stand_side_plates() -> void:
	for record in side_plates:
		var seat := get_node_or_null(NodePath(str(record["seat"]))) as Node3D \
			if str(record["seat"]) != "" else null
		if seat == null:
			continue
		var node: Node3D = record["node"]
		node.position.y = seat.position.y + float(record["seat_thickness_m"]) * 0.5 \
			+ float(record["offset_m"])


## Puts the top plate exactly where the mount table says its face is.
##
## THE MOUNT TABLE WINS, and it is worth being explicit about why, because the drawing has the
## better number. `MountLayout` builds the stack from one authored plate thickness for every frame;
## the document has the frame's own sourced thickness, which for the 5" freestyle is 2.5 mm rather
## than the constant. So the extruded plate's face and the strap mount sat about a millimetre apart,
## and the pack — which hangs off the mount — floated that millimetre above the plate it is strapped
## to.
##
## A millimetre is nothing to look at and everything to reason about: the mount table is what the
## MASS MODEL uses to place the pack, so the two must not be allowed to differ at all. One of them
## has to be the authority and it cannot be this file, because a picture that moved the pack's
## centre of mass would be geometry deciding physics from the wrong end. So the plate is seated on
## its mount, and the honest fix — teaching `MountLayout` each frame's real plate thickness — is a
## change to the mass model, which belongs in its own slice with its own tests rather than as a
## side effect of a drawing change.
func _seat_top_plate_on_its_mount() -> void:
	var top_mount: MountPoint = null
	var stack_mount: MountPoint = null
	for mount in mount_points:
		if mount.id == "strap_top":
			top_mount = mount
		elif mount.id == "stack":
			stack_mount = mount
	if top_mount == null or stack_mount == null:
		return

	# The two structural plates go exactly where the table puts their CENTRES: ±gap/2 about the
	# origin. Both, not just the top one — moving one of them alone changes the distance between
	# them, which is the standoff height the builder chose and the thing the tweak is named after.
	var gap := top_mount.position.y - stack_mount.position.y
	for child in get_children():
		if child.name == "PlateTop":
			(child as Node3D).position = Vector3(0.0, gap * 0.5, 0.0)
		elif child.name == "PlateBottom":
			(child as Node3D).position = Vector3(0.0, -gap * 0.5, 0.0)

	# And the seating surface is the mount's, not the mesh's. See the note above: where the table and
	# the drawing disagree about plate thickness, the table wins, because the mass model reads it.
	_plate_top_face_m = top_mount.position.y


## What a plate's node is called. `bottom` and `top` keep their historical names; everything else
## is named for its role and its index, so two side plates are tellable apart in a scene tree.
static func _node_name_for(role: String, index: int) -> String:
	match role:
		AirframeDocument.ROLE_TOP:
			return "PlateTop"
		AirframeDocument.ROLE_BOTTOM:
			return "PlateBottom"
	return "Plate_%s_%d" % [role, index]


## The side of the smallest square that covers an outline, metres. What the pack's overhang is
## measured against, so the number the fit check uses is the plate that is actually on screen.
static func _outline_side_m(outline: PackedVector2Array) -> float:
	if outline.is_empty():
		return 0.0
	var min_mm := outline[0]
	var max_mm := outline[0]
	for point in outline:
		min_mm = min_mm.min(point)
		max_mm = max_mm.max(point)
	return maxf(max_mm.x - min_mm.x, max_mm.y - min_mm.y) / 1000.0


## A stand-in body for a frame with no plate geometry (§7.3). The old ratio-drawn arms and plates,
## kept ONLY for this case: a moulded whoop has to appear on screen, and four motors floating in
## space would be a worse answer than a box that is honestly not the shape of the product.
func _build_placeholder_body(
	arm_m: float,
	frame: Dictionary,
	material: StandardMaterial3D,
	plate_gap_m: float
) -> void:
	var arm_width: float = arm_m * ARM_WIDTH_TO_LENGTH_RATIO
	var arm_thickness: float = arm_width * ARM_THICKNESS_TO_WIDTH_RATIO

	var tube := _tube_model(frame)
	for motor_name in _names():
		var tip := MotorLayout.motor_position(motor_name, arm_m, geometry)
		if not tube.is_empty():
			_add_tube_arm(motor_name, tip, tube, ArmSection.root_m(tube, arm_m), material)
			continue
		var arm := MeshInstance3D.new()
		arm.name = "Arm_%s" % motor_name
		var box := BoxMesh.new()
		box.size = Vector3(tip.length(), arm_thickness, arm_width)
		arm.mesh = box
		arm.material_override = material
		arm.position = tip * 0.5
		var forward := tip.normalized()
		var up := Vector3.UP
		if absf(forward.dot(up)) > 0.99:
			up = Vector3.FORWARD
		var new_up := forward.cross(up).cross(forward).normalized()
		arm.transform.basis = Basis(forward, new_up, new_up.cross(forward).normalized())
		add_child(arm)

	var side: float = arm_m * CENTRE_PLATE_TO_ARM_RATIO
	var thickness: float = MountLayout.plate_thickness_m(frame)
	var gap: float = plate_gap_m if plate_gap_m >= 0.0 else default_plate_gap_m(frame)
	plate_side_m = side

	var hub_plates: Dictionary = (tube.get("hub", {}) as Dictionary).get("plates", {}) if tube.get("hub") is Dictionary else {}
	var hub_round := float(hub_plates.get("radius_mm", 0.0)) > 0.0 and float(hub_plates.get("thickness_mm", 0.0)) > 0.0
	if hub_round:
		thickness = float(hub_plates["thickness_mm"]) / 1000.0
		plate_side_m = 2.0 * float(hub_plates["radius_mm"]) / 1000.0
	for entry in [["PlateTop", gap * 0.5], ["PlateBottom", -gap * 0.5]]:
		var node := MeshInstance3D.new()
		node.name = str(entry[0])
		var mesh: Mesh
		if hub_round:
			var cyl := CylinderMesh.new()
			cyl.top_radius = float(hub_plates["radius_mm"]) / 1000.0
			cyl.bottom_radius = cyl.top_radius
			cyl.height = thickness
			cyl.radial_segments = 48
			mesh = cyl
		else:
			var box_mesh := BoxMesh.new()
			box_mesh.size = Vector3(side, thickness, side)
			mesh = box_mesh
		node.mesh = mesh
		node.material_override = material
		node.position = Vector3(0.0, float(entry[1]), 0.0)
		add_child(node)
		if entry[0] == "PlateTop":
			plate_top = node
			_plate_top_face_m = float(entry[1]) + thickness * 0.5
	if not tube.is_empty():
		_add_hub_standoffs(tube, gap, material)
	# `frame` is unused here beyond what the caller already read; named in the signature so this
	# function reads the same way as the one it stands in for.
	var _unused := frame


## The motor-mount pads: one small node at each motor position, whatever drew the body.
##
## SEPARATE FROM THE PLATES, and it stays that way now that plates are extruded. A pad is not
## structure — it is the anchor a motor is parented to, so that a frame rebuild carries the motors
## with it — and the plate under it is drawn by the extrusion like every other plate.
func _build_pads(arm_m: float, frame: Dictionary, material: StandardMaterial3D) -> void:
	var pad_size := _pad_size_m(frame, arm_m)
	var tube := _tube_model(frame)
	for motor_name in _names():
		var tip := MotorLayout.motor_position(motor_name, arm_m, geometry)
		var pad := MeshInstance3D.new()
		pad.name = "Pad_%s" % motor_name
		var pad_mesh := BoxMesh.new()
		pad_mesh.size = Vector3(pad_size, PAD_THICKNESS_M, pad_size)
		pad.mesh = pad_mesh
		var faces := _arm_faces_at(tip, arm_m, tube)
		_arm_faces[motor_name] = faces
		if not tube.is_empty():
			# A tube touches a flat pad along one line, so the pad carries the block that clamps it: the arm's own depth, around its end.
			var mount := ArrayMesh.new()
			var along := _along(tip)
			var depth := faces.x - faces.y
			var sec := ArmSection.section_at(tube, arm_m - ArmSection.root_m(tube, arm_m))
			var block := BoxMesh.new()
			block.size = Vector3(pad_size, depth, float(sec.get("width_mm", depth * 1000.0)) * 1.0e-3 * 1.2)
			_add_surface(mount, pad_mesh, Transform3D(along, Vector3.ZERO), material)
			_add_surface(mount, block, Transform3D(along, Vector3(0.0, -0.5 * (PAD_THICKNESS_M + depth), 0.0)), material)
			pad.mesh = mount
		pad.material_override = material
		pad.position = Vector3(tip.x, faces.x + PAD_THICKNESS_M * 0.5, tip.z)
		add_child(pad)
		arm_tips[motor_name] = pad


## The motor-mount pad's bolt-spacing side length, parsed from the frame's motor_mount
## string (e.g. "16x16" -> 0.016 m) when possible. This is frame hardware (the plate the
## motor bolts to), not the motor itself, so it stays in scope here. Falls back to a
## fraction of arm_m for a frame dictionary that omits or malforms the field, which the
## missing-catalog-block test exercises.
func _pad_size_m(frame: Dictionary, arm_m: float) -> float:
	var mount: String = frame.get("specs", {}).get("motor_mount", "")
	var parts := mount.split("x")
	if parts.size() == 2 and parts[0].is_valid_float():
		return float(parts[0]) / 1000.0
	return arm_m * PAD_SIZE_TO_ARM_RATIO


## Reads material appearance from frame["catalog"]["material"] by substring match, with a
## safe default when the catalog block is absent (it is being added to frames.json
## concurrently with this file, so mid-edit reads must not crash) or unrecognised. Carbon
## fibre reads dark and glossy; nylon reads lighter and matte; anything else gets a neutral
## middle-ground so an unrecognised material is visibly a frame but not asserting a look
## it hasn't earned.
func _material_for(frame: Dictionary) -> StandardMaterial3D:
	var catalog: Dictionary = frame.get("catalog", {})
	var material_name: String = String(catalog.get("material", "")).to_lower()

	# Albedos are lifted well above the true reflectance of these materials on purpose. Real
	# 3K carbon is near-black, and rendering it honestly turned the airframe into an unreadable
	# smear against a dark viewport — the arms, which are the whole point of this screen,
	# disappeared. architecture.md already names this tradeoff: derive from physics, then
	# transform for perception. This is the vision layer's perceptual transform, and it is why
	# carbon here reads as dark grey with a sheen rather than as black.
	var mat := StandardMaterial3D.new()
	if material_name.contains("carbon"):
		mat.albedo_color = Color(0.14, 0.145, 0.16)
		mat.roughness = 0.35
		mat.metallic = 0.25
	elif material_name.contains("nylon"):
		mat.albedo_color = Color(0.62, 0.62, 0.58)
		mat.roughness = 0.85
		mat.metallic = 0.0
	else:
		mat.albedo_color = Color(0.36, 0.36, 0.38)
		mat.roughness = 0.6
		mat.metallic = 0.05
	return mat


# ---------------------------------------------------------------------------
# TUBE ARMS (tube-arm T3). The arm of a frame that carries an ArmSection model is drawn at its TRUE size: a round tube is a
# cylinder of radius OD/2, a rect tube a box of its width and height, a stepped or tapered arm one piece per segment, all in
# ONE mesh named Arm_<motor> (so its pick address is frame/arm/<motor>). A joint is a sleeve over the tube (a clamp), plus a
# vertical pin for a fold hinge: Joint_<motor>_root at station 0, Joint_<motor>_mid (then _mid2 ...) along the arm. The hub's
# plates are cylinders of the declared radius and thickness on the two plate nodes; its standoffs are one mesh, Hub_standoffs.
# ---------------------------------------------------------------------------

## The frame's arm model when it can be DRAWN (a section is set and evaluable), else {} (the plate or box arms as before).
static func _tube_model(frame: Dictionary) -> Dictionary:
	var model: Variant = frame.get("arm_model", {})
	if model is Dictionary and ArmSection.is_set(model) and ArmSection.problems(model).is_empty():
		return model
	return {}


## The plate gap (centre to centre) to DRAW: the one asked for, opened on a tube frame until the arms, and any joint sleeve
## between the plates, fit inside the hub. Drawing only: MountLayout, which the mass model reads, keeps the gap asked for.
static func drawn_gap_m(frame: Dictionary, plate_gap_m: float, arm_m: float) -> float:
	var tube := _tube_model(frame)
	if tube.is_empty():
		return plate_gap_m
	var thickness := MountLayout.plate_thickness_m(frame)
	var hub_r := arm_m * CENTRE_PLATE_TO_ARM_RATIO * sqrt(0.5)   # a square plate's corner
	var plates: Dictionary = (tube["hub"] as Dictionary).get("plates", {}) if tube.get("hub") is Dictionary else {}
	if float(plates.get("radius_mm", 0.0)) > 0.0 and float(plates.get("thickness_mm", 0.0)) > 0.0:
		thickness = float(plates["thickness_mm"]) * 1.0e-3
		hub_r = float(plates["radius_mm"]) * 1.0e-3
	var start := ArmSection.root_m(tube, arm_m)
	var half := 0.0
	for seg in ArmSection.segments_of(tube):
		if start < hub_r:
			for sec in [seg["section"], seg.get("section_end", seg["section"])]:
				half = maxf(half, ArmSection.half_depth_m(sec))
		start += float(seg["length_mm"]) * 1.0e-3
	for j in ArmJoint.joints_of(tube):
		if String(j["kind"]) != ArmJoint.KIND_RIGID:
			var r := _joint_radius_m(tube, j)
			var len_m := _joint_length_m(r)
			var station := float(j["station_mm"]) * 1.0e-3
			var sleeve := ArmSection.root_m(tube, arm_m) + station - (0.5 * len_m if station > 0.0 else 0.0)
			if sleeve < hub_r:
				half = maxf(half, r)
			# The fold's pin is taller than its sleeve, and stands at its middle.
			if String(j["kind"]) == ArmJoint.KIND_FOLD and sleeve + 0.5 * len_m - 0.35 * r < hub_r:
				half = maxf(half, 1.6 * r)
	return maxf(plate_gap_m if plate_gap_m >= 0.0 else default_plate_gap_m(frame), 2.0 * half + thickness)


static func _joint_radius_m(model: Dictionary, joint: Dictionary) -> float:
	var sec := ArmSection.section_at(model, float(joint["station_mm"]) * 1.0e-3)
	return maxf(_section_radius_m(sec), 0.5 * float(sec.get("height_mm", sec.get("thickness_mm", 4.0))) * 1.0e-3) * 1.35


static func _joint_length_m(r: float) -> float:
	return maxf(4.0 * r, 0.02)


## `prim` (a primitive mesh) appended to `into` as a surface, its vertices and normals moved by `xf`.
static func _add_surface(into: ArrayMesh, prim: Mesh, xf: Transform3D, material: Material) -> void:
	var arrays: Array = prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		verts[i] = xf * verts[i]
		normals[i] = (xf.basis * normals[i]).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays.resize(Mesh.ARRAY_MAX)
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	into.surface_set_material(into.get_surface_count() - 1, material)


## A cylinder along local x from x0 to x1 (metres), radius r0 at x0 and r1 at x1.
static func _x_cylinder(into: ArrayMesh, x0: float, x1: float, r0: float, r1: float, material: Material, offset_y := 0.0) -> void:
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = r0
	cyl.top_radius = r1
	cyl.height = x1 - x0
	cyl.radial_segments = 32
	cyl.rings = 1
	# The cylinder's axis is y, top at +y: a quarter turn about z lays it along +x with the top at the far end.
	var xf := Transform3D(Basis(Vector3(0, 0, 1), -PI * 0.5), Vector3(0.5 * (x0 + x1), offset_y, 0.0))
	_add_surface(into, cyl, xf, material)


## A box along local x, `len_m` long from x0, its (height, width) `a` at the near end and `b` at the far one.
static func _x_box(into: ArrayMesh, x0: float, len_m: float, a: Vector2, b: Vector2, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(len_m, a.x, a.y)
	var arrays: Array = box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var v := verts[i]
		var end := b if v.x > 0.0 else a
		verts[i] = Vector3(v.x + x0 + len_m * 0.5, signf(v.y) * end.x * 0.5, signf(v.z) * end.y * 0.5)
	arrays[Mesh.ARRAY_VERTEX] = verts
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	into.surface_set_material(into.get_surface_count() - 1, material)


static func _section_radius_m(sec: Dictionary) -> float:
	return float(sec.get("od_mm", 0.0)) * 0.5e-3


## Local x along the arm to `tip`, y up.
static func _along(tip: Vector3) -> Basis:
	var forward := Vector3(tip.x, 0.0, tip.z).normalized()
	if forward == Vector3.ZERO:
		forward = Vector3.RIGHT
	return Basis(forward, Vector3.UP, forward.cross(Vector3.UP).normalized())


## One arm of a tube frame, its root `root_m` from the centre, toward the motor at `tip`.
func _add_tube_arm(motor_name: String, tip: Vector3, model: Dictionary, root_m: float, material: Material) -> void:
	var along := _along(tip)
	var arm := MeshInstance3D.new()
	arm.name = "Arm_%s" % motor_name
	var mesh := ArrayMesh.new()
	var start := root_m
	for seg in ArmSection.segments_of(model):
		var len_m := float(seg["length_mm"]) * 1.0e-3
		var a: Dictionary = seg["section"]
		var b: Dictionary = seg.get("section_end", a)
		match String(a.get("kind", "")):
			ArmSection.KIND_ROUND:
				_x_cylinder(mesh, start, start + len_m, _section_radius_m(a), _section_radius_m(b), material)
			ArmSection.KIND_RECT:
				_x_box(mesh, start, len_m, Vector2(float(a["height_mm"]), float(a["width_mm"])) * 1.0e-3,
					Vector2(float(b["height_mm"]), float(b["width_mm"])) * 1.0e-3, material)
			_:
				_x_box(mesh, start, len_m, Vector2(float(a["thickness_mm"]), float(a["width_mm"])) * 1.0e-3,
					Vector2(float(b["thickness_mm"]), float(b["width_mm"])) * 1.0e-3, material)
		start += len_m
	arm.mesh = mesh
	arm.transform = Transform3D(along, Vector3.ZERO)
	add_child(arm)
	_add_tube_joints(motor_name, model, along, root_m, material)


## The joints of one arm: a sleeve over the tube at the joint's station, a pin through it for a fold hinge.
func _add_tube_joints(motor_name: String, model: Dictionary, along: Basis, root_m: float, material: Material) -> void:
	var mids := 0
	for j in ArmJoint.joints_of(model):
		var kind := String(j["kind"])
		if kind == ArmJoint.KIND_RIGID:
			continue
		var station := float(j["station_mm"]) * 1.0e-3
		var r := _joint_radius_m(model, j)
		var length := _joint_length_m(r)
		var node := MeshInstance3D.new()
		var suffix := "root"
		if station > 0.0:
			mids += 1
			suffix = "mid" if mids == 1 else "mid%d" % mids
		node.name = "Joint_%s_%s" % [motor_name, suffix]
		var mesh := ArrayMesh.new()
		var x0 := station if station <= 0.0 else station - length * 0.5
		_x_cylinder(mesh, x0, x0 + length, r, r, material)
		if kind == ArmJoint.KIND_FOLD:
			var pin := CylinderMesh.new()
			pin.top_radius = r * 0.35
			pin.bottom_radius = pin.top_radius
			pin.height = r * 3.2
			pin.radial_segments = 16
			_add_surface(mesh, pin, Transform3D(Basis.IDENTITY, Vector3(x0 + length * 0.5, 0.0, 0.0)), material)
		node.mesh = mesh
		node.transform = Transform3D(along, along.x * root_m)
		add_child(node)


## How far the standoff ring is turned (radians) so its posts stand between the arms and not through them: the turn, of none, a
## half, a quarter and three quarters of their spacing, that leaves the nearest post furthest from an arm.
func _standoff_turn(count: int) -> float:
	var step := TAU / float(count)
	var best := 0.0
	var best_gap := -1.0
	for part in [0.0, 0.5, 0.25, 0.75]:
		var gap := INF
		for motor_name in _names():
			var tip := MotorLayout.motor_position(motor_name, 1.0, geometry)
			var off := fposmod(atan2(tip.z, tip.x) - part * step, step)
			gap = minf(gap, minf(off, step - off))
		if gap > best_gap + 1.0e-4:
			best_gap = gap
			best = part * step
	return best


## The hub's standoffs: `count` cylinders on a ring inside the plates, as tall as the gap between the plates.
func _add_hub_standoffs(model: Dictionary, gap_m: float, material: Material) -> void:
	var hub: Variant = model.get("hub", null)
	if not (hub is Dictionary):
		return
	var plates: Dictionary = (hub as Dictionary).get("plates", {})
	var so: Dictionary = (hub as Dictionary).get("standoffs", {})
	var count := int(so.get("count", 0))
	if count < 1 or float(so.get("od_mm", 0.0)) <= 0.0:
		return
	var ring := 0.75 * float(plates.get("radius_mm", 60.0)) * 1.0e-3
	var mesh := ArrayMesh.new()
	var turn := _standoff_turn(count)
	for i in count:
		var ang := TAU * float(i) / float(count) + turn
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(so["od_mm"]) * 0.5e-3
		cyl.bottom_radius = cyl.top_radius
		cyl.height = maxf(gap_m, 0.001)
		cyl.radial_segments = 16
		_add_surface(mesh, cyl, Transform3D(Basis.IDENTITY, Vector3(cos(ang) * ring, 0.0, sin(ang) * ring)), material)
	var node := MeshInstance3D.new()
	node.name = "Hub_standoffs"
	node.mesh = mesh
	add_child(node)
