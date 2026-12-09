class_name MountLayout
extends RefCounted
## Where a frame's mount points ARE, as pure arithmetic on the frame's own specs.
##
## This class exists to answer one question that had no good answer: Build needs to know where the
## pack is in order to put its mass there, and where the pack is was known only by FrameModel — a
## Node3D that Lab draws and Sim flies. Build is pure computation; it must not instantiate a scene
## node to find out where its own battery is. But a second copy of the mount arithmetic living in
## the mass model is the exact divergence airframe_model.gd was written to end, and the one this
## project has already been bitten by (a hardcoded 0.0778 arm in main.tscn against MotorLayout's
## real one).
##
## So neither: the arithmetic moves DOWN, into the layer both can see. FrameModel asks this class
## where the mounts are and draws them there; Build asks the same class and puts mass there. There
## is one table, it is a pure function of (frame specs, standoff height), and nothing has to be
## instantiated to read it.
##
## FrameModel keeps its static accessors as one-line forwarders — every caller that already asks it
## is asking a frame about its own mounts, which is a reasonable thing to ask a frame, and churning
## them would hide the actual change in this slice behind a rename.
##
## The consts below were FrameModel's and are unchanged in value. They live here now because they
## are properties of how a frame is laid out rather than of how one is drawn, which is the same
## distinction that put MountPoint next to them rather than in src/lab/.

## Centre-plate side length as a fraction of arm length. This deliberately does NOT reuse
## Build.FRAME_PLATE_TO_ARM_RATIO, and the distinction matters: Build's box (150 mm for a
## 110 mm arm) is a lumped stand-in for the mass distribution of the WHOLE airframe, arms
## included — which is why it is wider than the arms reach. Using it as the literal centre
## plate drew a slab that swallowed the arms entirely, so the one thing the frame screen exists to
## show was invisible. A real 5" frame carries roughly a 60 mm centre plate on a 110 mm arm.
const CENTRE_PLATE_TO_ARM_RATIO := 0.55

## Standoff height when nobody has chosen one: the spacing between the top and bottom centre plates'
## MID-PLANES (every position below is measured from them), not a parts.md spec field. A labelled
## TYPICAL, and a HEIGHT, not a plate: it was once 1.5 x a lumped 10 mm "plate thickness" that was
## really a body height, and the 15 mm it came to is kept as its own number so that reading a frame's
## real 2.5 mm stock does not collapse the default standoff to 3.75 mm, which no flight stack fits.
## Between 2.5 mm plates it leaves 12.5 mm of clear height between the faces.
const DEFAULT_PLATE_GAP_M := 0.015

## The tallest standoffs a frame can sensibly take, as a fraction of the centre plate's own side
## length. Past this the stack is taller than the plate is wide and the thing has stopped being a
## quadcopter — a documented rule of thumb, and the DERIVED limit behind the standoff tweak.
const MAX_PLATE_GAP_TO_PLATE_SIDE_RATIO := 0.5

## The narrowest strip of plate a battery strap slot can be cut into, either side of the centre
## bolt pattern. Below this there is no carbon left to cut, which is what decides whether a frame
## offers a bottom-plate mount at all — see for_frame().
const MIN_STRAP_SLOT_M := 0.010


## Standoff height when nobody has chosen one. The same for every frame: a standoff is a height and
## no frame in the catalogue publishes it. `frame` is accepted so callers can ask a frame the
## question; the plate stock deliberately does not enter it.
static func default_plate_gap_m(_frame: Dictionary = {}) -> float:
	return DEFAULT_PLATE_GAP_M


## The frame's centre-plate stock in metres. SOURCE ORDER: the frame as fitted (a drawn document's
## measured thickness reaches `specs` through FittedFrame), then the catalogue's `plate_thickness_mm`,
## else the frame has no plate model (a moulded frame states none by construction) and its parts sit
## on the faces of the lumped body box, Build.FRAME_BODY_HEIGHT_M.
static func plate_thickness_m(frame: Dictionary = {}) -> float:
	var stated := float(frame.get("specs", {}).get("plate_thickness_mm", 0.0))
	return stated / 1000.0 if stated > 0.0 else Build.FRAME_BODY_HEIGHT_M


## The shortest standoff that still leaves two plates: one plate thickness. Below that the gap is
## thinner than the parts either side of it and the stack reads as a single slab.
static func min_plate_gap_m(frame: Dictionary = {}) -> float:
	return plate_thickness_m(frame)


static func max_plate_gap_m(arm_m: float) -> float:
	return arm_m * CENTRE_PLATE_TO_ARM_RATIO * MAX_PLATE_GAP_TO_PLATE_SIDE_RATIO


## How far fore or aft anything mounted on a frame may be slid before it is inside a propeller
## hub: the front motors' own forward extent, from the same MotorLayout table the physics reads.
## Nothing may be positioned past it, and a component long enough to reach it at zero offset has no
## travel at all — which is how a longer pack narrows its own range (AssemblyTweaks.limits).
static func reach_m(arm_m: float, geometry: MotorGeometry = null) -> float:
	if geometry != null and not geometry.standard_quad:
		var far := 0.0   # a hexa/octo has no "M2": the furthest any hub reaches along the nose axis
		for p in geometry.positions_at(arm_m):
			far = maxf(far, absf(p.z))
		return far
	return absf(MotorLayout.motor_position("M2", arm_m).z)


## Centre plate side length in metres, for a frame of this arm length.
static func centre_plate_side_m(arm_m: float) -> float:
	return arm_m * CENTRE_PLATE_TO_ARM_RATIO


## Every place on this frame where something attaches, derived from the frame's own specs and the
## standoff height currently fitted. A negative `plate_gap_m` means "whatever this frame implies".
##
## WHICH MOUNTS A FRAME HAS IS A PROPERTY OF THAT FRAME, not a constant this file knows. Every
## frame has a centre-plate bolt pattern and a top-plate strap location — a pack goes on top of
## even a 65 mm whoop. A BOTTOM-plate strap location has to be earned: the bottom plate is the one
## the stack bolts down onto and the arms clamp against, so a pack underneath has to strap through
## slots cut BESIDE the bolt pattern, and on a small frame the pattern has already eaten the plate.
## A 3" toothpick carries a 25.5 pattern through a 41 mm plate and has 8 mm of carbon either side
## of it; a 5" freestyle has 15 mm either side of a 30.5 pattern on a 60 mm plate. That is why the
## toothpick offers two mounts and the freestyle three, and it is arithmetic rather than a policy.
static func for_frame(frame: Dictionary, plate_gap_m: float) -> Array[MountPoint]:
	var arm_m: float = float(frame.get("specs", {}).get("arm_mm", 0.0)) / 1000.0
	var side := centre_plate_side_m(arm_m)
	var thickness: float = plate_thickness_m(frame)
	var gap: float = plate_gap_m
	if gap < 0.0:
		gap = default_plate_gap_m(frame)

	var span := Vector2(side, side)
	# A REFUSED arm layout (NaN angle, wrong count) has no hub positions: the quad's reach, which is what Build flies.
	var geometry := MotorLayout.geometry_from_specs(frame.get("specs", {}))
	var reach := reach_m(arm_m, geometry if geometry.validate(arm_m) == "" else null)
	var pattern: String = String(frame.get("specs", {}).get("stack_mount", ""))
	var pattern_m := MountPoint.parse_pattern_m(pattern)

	var out: Array[MountPoint] = []

	# The standoff stack. The seat is the bottom plate's UPPER face, which is where the standoffs
	# start and where the lower board in a stack actually sits; the stack then grows upward into the
	# gap between the plates — the gap the standoff tweak sets.
	var stack := MountPoint.new()
	stack.id = "stack"
	stack.label = "the standoff stack"
	stack.attachment = MountPoint.BOLT
	stack.pattern = pattern
	stack.pattern_m = pattern_m
	stack.position = Vector3(0.0, -gap * 0.5 + thickness * 0.5, 0.0)
	stack.normal = 1
	stack.span_m = span
	stack.reach_m = 0.0
	out.append(stack)

	var top := MountPoint.new()
	top.id = "strap_top"
	top.label = "the top plate"
	top.attachment = MountPoint.STRAP
	top.position = Vector3(0.0, gap * 0.5 + thickness * 0.5, 0.0)
	top.normal = 1
	top.span_m = span
	top.reach_m = reach
	out.append(top)

	out.append_array(_component_bays(side, gap, thickness, span))

	if side - pattern_m.x >= 2.0 * MIN_STRAP_SLOT_M:
		var bottom := MountPoint.new()
		bottom.id = "strap_bottom"
		bottom.label = "the bottom plate"
		bottom.attachment = MountPoint.STRAP
		bottom.position = Vector3(0.0, -(gap * 0.5 + thickness * 0.5), 0.0)
		bottom.normal = -1
		bottom.span_m = span
		bottom.reach_m = reach
		out.append(bottom)

	return out


## Where the four components LTHL-11 unbundled out of the electronics lump actually sit.
##
## THIS IS THE PART OF THE SLICE THAT MOVES THE CENTRE OF MASS, so every term below comes from the
## frame's own geometry and none of it is authored. There are exactly two lengths in play — the
## centre plate's own side, and the standoff gap the builder set — and each bay is named for the
## face and the edge it sits on:
##
##   camera_bay      the bottom plate's upper face, at the plate's FRONT edge. A real FPV camera
##                   straddles that edge: the body is between the plates and the lens pokes out
##                   the front of them, which is why the seat is the edge itself rather than a
##                   position inset from it by a number nobody measured.
##   vtx_bay         the same face, at the REAR edge. The back of the plate stack is where a
##                   transmitter goes on every build big enough to have a back.
##   antenna_mount   the top plate's upper face, at the rear edge — an antenna stands proud of the
##                   airframe and points up and back, and this is the furthest-out mass of the
##                   four.
##   rx_bay          under the top plate, ON THE CENTRELINE. A receiver is taped wherever it fits;
##                   there is no edge it belongs to, so it is given none, and it contributes
##                   nothing fore or aft to the centre of mass whichever one is fitted.
##   gps_mount       the top plate's UPPER face, on the centreline — for rx_bay's reason: there is
##                   no edge a GPS belongs to across every frame, and rear-mounted (the commonest
##                   real placement) is an AssemblyTweaks offset later rather than a coordinate
##                   invented here. The bay is the FACE; a masted module's stalk is carried by
##                   seated_centre_m's `rise_m`, which is the fitted part's own published spec and
##                   is not a property of the frame. See that function.
##   buzzer_mount    the bottom plate's LOWER surface — underneath the aircraft, not between the
##                   plates — at the REAR edge. Underneath because that is where a buzzer is
##                   zip-tied and because inside the shell the sound is muffled; at the rear
##                   because the front of the bottom plate is the camera bay. Note the face:
##                   `lower_face` below is the bottom plate's UPPER side, where the standoffs
##                   start, and a buzzer seated on that would be inside the stack.
##
## Every frame offers all four, unconditionally, and that is the difference between these and the
## bottom strap mount above: a strap slot has to be CUT into carbon that may not be there, whereas
## a bay is space, and there is always somewhere on an aircraft to put a camera. Whether a build
## fits anything into them is the build's business — omitting all four is a whoop, and costs the
## aircraft the whole of their share of the electronics budget (Build.mass_parts).
##
## TRAY rather than BOLT or STRAP throughout; see MountPoint.TRAY for why, and for the specific
## accident — a camera bay turning up in the battery-mount dropdown — that naming them STRAP would
## have caused.
static func _component_bays(side: float, gap: float, thickness: float, span: Vector2) -> Array[MountPoint]:
	var front := -side * 0.5
	var rear := side * 0.5
	var lower_face := -gap * 0.5 + thickness * 0.5
	var upper_face := gap * 0.5 + thickness * 0.5
	# The bottom plate's other side: the outside of the aircraft. `lower_face` above is that
	# plate's UPPER side; these two differ by one plate thickness, and the buzzer is the one
	# component that belongs on the outer one.
	var under_bottom := -(gap * 0.5 + thickness * 0.5)

	return [
		_bay("camera_bay", "the camera bay", Vector3(0.0, lower_face, front), 1, span),
		_bay("vtx_bay", "the transmitter bay", Vector3(0.0, lower_face, rear), 1, span),
		_bay("antenna_mount", "the antenna mount", Vector3(0.0, upper_face, rear), 1, span),
		_bay("rx_bay", "under the top plate", Vector3(0.0, gap * 0.5 - thickness * 0.5, 0.0), -1, span),
		_bay("gps_mount", "the GPS mount", Vector3(0.0, upper_face, 0.0), 1, span),
		_bay("buzzer_mount", "under the bottom plate", Vector3(0.0, under_bottom, rear), -1, span),
	] as Array[MountPoint]


## One bay. A bay has no fore/aft travel — `reach_m` is zero — because nothing in Lothal offers to
## slide a camera, and a non-zero reach would be an offer the UI does not make.
static func _bay(id: String, label: String, position: Vector3, normal: int,
		span: Vector2) -> MountPoint:
	var mount := MountPoint.new()
	mount.id = id
	mount.label = label
	mount.attachment = MountPoint.TRAY
	mount.position = position
	mount.normal = normal
	mount.span_m = span
	mount.reach_m = 0.0
	return mount


## One mount by id from a table, or null. Here rather than in each caller because both Lab and the
## mass model need it and neither should be walking the array itself.
static func by_id(mounts: Array[MountPoint], id: String) -> MountPoint:
	for mount in mounts:
		if mount.id == id:
			return mount
	return null


## Where a component's CENTRE sits when it is mounted on `mount`, slid `offset_m` forward, given its
## own size in body axes.
##
## THE ONE PLACE THIS SUM IS WRITTEN. AirframeModel had it for the pack it draws and the mass model
## needs the same answer for the pack it weighs; two copies of it is precisely the divergence where
## the picture and the physics would drift apart while both looked right. The component is seated on
## the face the mount names and grows AWAY from it — upward on the top plate, downward under the
## bottom one — so both terms come from the parts and this stays right for a 1S stick and a 6S brick
## alike. Forward is -Z (physics.md §1), which is why a positive offset subtracts.
##
## `rise_m` IS THE MAST, and it is here rather than in the bay for a reason worth stating because
## the alternatives were weighed first. A masted GPS puts its mass on a stalk above the face it
## bolts to, and the stalk's length is published by the MODULE, not by the frame. `_component_bays`
## above is a pure function of frame geometry — that is `for_frame`'s whole contract, and it is what
## lets FrameModel list a frame's bays with no build in hand — so threading a part's spec into it
## would make `mount_points()` depend on what is fitted, a far larger claim than a mast needs.
## Summing it in the caller was the other option and the design forbids that: `COMPONENT_MOUNTS` is
## the whole of what `build.gd` knows about where a component lives, the name of a place and never
## a coordinate.
##
## So it goes where the seat is already computed FROM THE PART — beside `size_m`, which is the same
## kind of quantity, read from the same block of the same file. A component's own published
## dimension raises its own centre; the bay stays the frame's. It is applied along `mount.normal`
## rather than as +Y, so a mast on a downward-facing mount raises the part DOWNWARD, away from the
## plate — which is what a stalk does on either face.
##
## It does NOT grow the inertia box. A mast displaces the module, and the parallel-axis term that
## displacement produces is the whole of what a mast does to the aircraft; the stalk's own few
## tenths of a gram are not modelled and are not claimed to be (design §0).
static func seated_centre_m(mount: MountPoint, size_m: Vector3, offset_m: float = 0.0,
		rise_m: float = 0.0) -> Vector3:
	if mount == null:
		return Vector3.ZERO
	return mount.position + Vector3(0.0, mount.normal * (size_m.y * 0.5 + rise_m), -offset_m)
