class_name TestDesignLabels
extends RefCounted
## Feedback F1, F2, F4 (2026-12-06): the Design Space's labels on models other than the 5". Callouts run 1..n and every drawn
## part has one; a warning's pin is always shown; a hover tag names the motor the mixer drives there; a double-click on an arm
## closes in on that arm. One function per case.

const FILE := "user://test_design_labels.json"
const SIZE := Vector2(1280, 720)
const ORBIT_ROWS := 850.0    ## it is 776; weighing the far side with no bound is more
const VIEWS := [[45.0, -1.0], [45.0, 4.0], [135.0, -1.0], [0.0, 60.0], [200.0, 18.0]]


static func custom(n: int, tube: bool) -> String:
	var a := {"name": "Labels %d %s" % [n, tube], "arm_count": n, "arm_mm": 800.0, "base_class": "heavy_lift_x4", "max_prop_inches": 30.0,
		"motor_mount": "50x50"}
	if tube:
		a["arm_section"] = {"kind": "round_tube", "od_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0, "material_id": "carbon_roll_wrapped_uni_tube"}
		a["arm_hub"] = {"plates": {"count": 2, "radius_mm": 200.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 12, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 100.0, "material_id": "carbon_3k_twill_0_90"}}
	return String(Ops.run("create_class", OpCtx.for_file("", "user://test_design_labels", FILE, null, false), a).get("class_id", ""))


static func space(class_id: String) -> DesignSpace:
	var ds := DesignSpace.new(DesignSession.default_for_class(class_id), PartsCatalog.load_with_custom(FILE))
	ds.size = SIZE
	return ds


static func view(ds: DesignSpace, v: Array) -> void:
	ds.rig.snap_home()
	ds.rig.goal_yaw = deg_to_rad(v[0])
	if v[1] >= 0.0:
		ds.rig.goal_pitch = deg_to_rad(v[1])
	ds.rig.snap()
	ds.update_callouts()


## Callouts shown at home: the parts every one of these models draws, numbered 1..n in table order.
static func _numbers(label: String, class_id: String) -> TestResult:
	var ds := space(class_id)
	view(ds, VIEWS[0])
	var got: Array = ds.callouts.shown.filter(func(s): return s["kind"] == "callout")
	got.sort_custom(func(a, b): return int(a["number"]) < int(b["number"]))
	var ids: Array = got.map(func(s): return String(s["id"]))
	var nums: Array = got.map(func(s): return int(s["number"]))
	ds.free()
	return TestResult.new("labels: %s callouts are 1..n over battery, motors, props, frame, stack" % label,
		ids.slice(0, 5) == ["battery", "motors", "props", "frame", "stack"] and nums == range(1, nums.size() + 1), "%s %s" % [ids, nums])


## A current cap set by the motors, by the pack, or a harness warning: shown at every view, on something drawn.
static func _warnings(label: String, class_id: String) -> TestResult:
	var ds := space(class_id)
	var bad: Array = []
	for item in [WarningRows.MOTORS, WarningRows.BATTERY, WarningRows.PROPELLERS, WarningRows.HARNESS, WarningRows.ARMS]:
		var w := BuildWarning.new(BuildWarning.Severity.LIMITING, &"current_limit", "cap")
		w.item = item
		ds.warning_pins = [WarningPins.of_warning(w, null)]
		for v in VIEWS:
			view(ds, v)
			if ds.callouts.item(String(ds.warning_pins[0]["id"])).is_empty():
				bad.append([item, v])
	ds.free()
	return TestResult.new("labels: %s shows a warning's pin at every view, whichever part it is about" % label, bad.is_empty(), str(bad))


## Every motor's tag, hovered from above, names the motor the sim's geometry and mixer put there.
static func _tags(label: String, class_id: String, n: int) -> TestResult:
	var ds := space(class_id)
	var b := ds.session.build(ds._catalog)
	var g := b.geometry
	var arm := float(b.frame["specs"]["arm_mm"]) / 1000.0
	var roll := MotorMixer.mix(0.5, 0.1, 0.0, 0.0, {}, 1.0, g)
	var pitch := MotorMixer.mix(0.5, 0.0, 0.1, 0.0, {}, 1.0, g)
	ds.rig.snap_home()
	ds.rig.goal_pitch = deg_to_rad(80.0)
	ds.rig.snap()
	var origin := Vector3.ZERO
	for i in n:
		origin += ds.picks.box_of("part/motor/" + g.names[i]).get_center() / n
	var bad: Array = []
	for i in n:
		var nm := String(g.names[i])
		var at := ds.picks.box_of("part/motor/" + nm).get_center()
		ds.hover_at(ds.rig.project(at))
		var tag := ds.hover_label.text
		var body := at - origin
		var want := g.position_at(i, arm)
		# The mixer by the drawn place: roll right drops the right-hand motors, pitch up lifts the front ones (nose -Z).
		var r := float(roll[nm]) - 0.5
		var p := float(pitch[nm]) - 0.5
		if not tag.ends_with(", " + nm) or Vector2(body.x - want.x, body.z - want.z).length() > 0.01 \
				or (absf(body.x) > 0.05 and signf(r) != -signf(body.x)) or (absf(body.z) > 0.05 and signf(p) != -signf(body.z)):
			bad.append([nm, tag, body, want, r, p])
	ds.free()
	return TestResult.new("labels: %s, each of the %d tags names the motor the mixer drives there" % [label, n], g.count == n and bad.is_empty(), str(bad))


## Double-click halfway along an arm (clear of its motor): the view closes in on that one arm.
static func _close_up(label: String, class_id: String, motor: String) -> TestResult:
	var ds := space(class_id)
	ds.rig.snap_home()
	ds.rig.goal_pitch = deg_to_rad(60.0)
	ds.rig.snap()
	var tip := ds.picks.box_of("part/motor/" + motor).get_center()
	var whole := ds.rig.goal_distance
	var did := false
	# Out along the arm from its root until the pointer is on an arm (a part may cover any one place).
	var seen: Array = []
	for k in range(30, 85, 2):
		var y := ds.picks.box_of("part/motor/" + motor).position.y
		var ndc := ds.rig.project(Vector3(tip.x * k / 100.0, y, tip.z * k / 100.0))
		seen.append(String(ds.pick(ndc).get("address", "")))
		if String(seen[-1]).begins_with("frame/arm"):
			did = ds.frame_at(ndc)
			break
	var t := ds.rig.goal_target
	var ok := did and ds.rig.goal_distance < 0.75 * whole and signf(t.x) == signf(tip.x) and signf(t.z) == signf(tip.z) \
		and Vector2(t.x, t.z).length() > 0.25 * Vector2(tip.x, tip.z).length()
	ds.free()
	return TestResult.new("labels: %s, double-click on arm %s closes in on that arm" % [label, motor], ok, "%s, target %s, tip %s, under the pointer %s" % [did, t, tip, seen])


static func lower_rotor_tag() -> TestResult:
	var t := PickRegistry.display_name("part/prop/FL_lo")
	return TestResult.new("labels: a coaxial lower rotor's tag is words", t == "Propeller, front left, lower", t)


static func pad_tag() -> TestResult:
	var t := PickRegistry.display_name(PickRegistry.address_of("Pad_M1"))
	return TestResult.new("labels: a drawn motor pad's tag is the motor pad", t == "Motor pad, M1", t)


## A leader takes the row that runs clear of the drone when one is near, not the nearest row across it.
static func leader_avoids_drone() -> TestResult:
	var bar := PackedVector2Array([Vector2(200, 300), Vector2(480, 300), Vector2(480, 320), Vector2(200, 320)])
	var items := [{"id": "a", "pin": Vector2(470, 290), "size": Vector2(80, 24), "priority": 1}]
	var block := PackedVector2Array([Vector2(200, 270), Vector2(460, 270), Vector2(460, 310), Vector2(200, 310)])
	var placed := Callouts.layout(items, [bar, block, PackedVector2Array([Vector2(700, 600), Vector2(900, 600), Vector2(800, 650)])], [], Vector2(1280, 720))
	var over := Callouts.covered_px(Callouts.coverage([bar, block], Vector2(1280, 720)), placed[0]["pin"], placed[0]["end"])
	return TestResult.new("labels: a leader goes round the airframe when it can", over < 40.0, "%s over %.0f px" % [placed, over])


## A warning still shows when the drone fills the screen.
static func warning_over_full_screen() -> TestResult:
	var full := PackedVector2Array([Vector2.ZERO, Vector2(1280, 0), Vector2(1280, 720), Vector2(0, 720)])
	var items := [{"id": "w", "kind": "warning", "pin": Vector2(640, 360), "size": Vector2(120, 24), "priority": -100}]
	var placed := Callouts.layout(items, [full], [], Vector2(1280, 720))
	return TestResult.new("labels: a warning shows even when the drone fills the screen", placed.size() == 1, str(placed))


## A camera that counts how often its basis is worked out.
class CountingRig extends CameraRig:
	var bases := 0
	func basis() -> Basis:
		bases += 1
		return super.basis()


## The layout runs on every frame of an orbit, so these count its work: the camera is read once for the whole drone,
static func silhouette_reads_camera_once() -> TestResult:
	var rig := CountingRig.new()
	var hulls: Array = []
	for k in 20:
		hulls.append(PackedVector3Array([Vector3(0, 0, 0), Vector3(0.1, 0, 0.01 * k), Vector3(0, 0.1, 0)]))
	var polys := Callouts.silhouette(rig, hulls, SIZE)
	var at := PickerPlace.to_px(rig.project(Vector3(0.1, 0, 0.05)), SIZE)
	var same := Array(polys[5]).any(func(p): return p.distance_to(at) < 0.01)
	return TestResult.new("labels: outlining the drone works the camera out once, and lands where it projects", rig.bases <= 3 and polys.size() == 20 and same,
		"%d bases, %d polygons, same place %s" % [rig.bases, polys.size(), same])


## the rows weighed over an orbit of the 5" stay few,
static func orbit_rows() -> TestResult:
	var ds := space("five_inch")
	var before := Callouts.tried
	for k in 24:
		view(ds, [45.0 + 15.0 * k, 20.0])
	var per := (Callouts.tried - before) / 24.0
	ds.free()
	return TestResult.new("labels: an orbit frame weighs few rows", per > 0.0 and per < ORBIT_ROWS, "%.0f a frame" % per)


## and a one-mesh arm set is read once, not once a frame.
static func orbit_arm_scans() -> TestResult:
	var ds := space("heavy_lift_x4")
	for k in 24:
		view(ds, [45.0 + 15.0 * k, 20.0])
	var n := ds.picks.arm_scans
	var one_mesh := ds.picks.addresses().has("frame/arms")
	ds.free()
	return TestResult.new("labels: an orbit reads a one-mesh arm set once", one_mesh and n == 1, "%d, one mesh %s" % [n, one_mesh])


## A label's band is read in runs of rows: the same extent as row by row, whatever its height.
static func band_runs() -> TestResult:
	var polys := [PackedVector2Array([Vector2(300, 50), Vector2(500, 200), Vector2(250, 333)]), PackedVector2Array([Vector2(700, 280), Vector2(640, 520), Vector2(90, 411)])]
	var prof := Callouts.row_profile(polys, SIZE)
	var bad: Array = []
	for h in [4, 31, 32, 34, 50, 64, 130]:
		for y in range(0, 700, 7):
			var want := Vector2(INF, -INF)
			for r in range(int(y / Callouts.ROW_PX), mini(int((y + h) / Callouts.ROW_PX), prof["lo"].size() - 1) + 1):
				want = Vector2(minf(want.x, prof["lo"][r]), maxf(want.y, prof["hi"][r]))
			if Callouts.band_extent(prof, y, y + h) != want:
				bad.append([y, h])
	return TestResult.new("labels: a band's extent is its rows'", bad.is_empty(), str(bad))


static func x4_tube_numbers() -> TestResult:
	return _numbers("x4_tube", custom(4, true))


static func x4_tube_warnings() -> TestResult:
	return _warnings("x4_tube", custom(4, true))


static func x6_tube_numbers() -> TestResult:
	return _numbers("x6_tube", custom(6, true))


static func x6_tube_warnings() -> TestResult:
	return _warnings("x6_tube", custom(6, true))


static func x8_tube_numbers() -> TestResult:
	return _numbers("x8_tube", custom(8, true))


static func x8_tube_warnings() -> TestResult:
	return _warnings("x8_tube", custom(8, true))


static func x4_plate_numbers() -> TestResult:
	return _numbers("x4_plate", custom(4, false))


static func x4_plate_warnings() -> TestResult:
	return _warnings("x4_plate", custom(4, false))


static func x6_plate_numbers() -> TestResult:
	return _numbers("x6_plate", custom(6, false))


static func x6_plate_warnings() -> TestResult:
	return _warnings("x6_plate", custom(6, false))


static func x8_plate_numbers() -> TestResult:
	return _numbers("x8_plate", custom(8, false))


static func x8_plate_warnings() -> TestResult:
	return _warnings("x8_plate", custom(8, false))


static func heavy_x4_numbers() -> TestResult:
	return _numbers("heavy_x4", "heavy_lift_x4")


static func heavy_x4_warnings() -> TestResult:
	return _warnings("heavy_x4", "heavy_lift_x4")


static func heavy_x8_numbers() -> TestResult:
	return _numbers("heavy_x8", "heavy_lift_x8")


static func heavy_x8_warnings() -> TestResult:
	return _warnings("heavy_x8", "heavy_lift_x8")


static func whoop_numbers() -> TestResult:
	return _numbers("tiny_whoop", "tiny_whoop")


static func whoop_warnings() -> TestResult:
	return _warnings("tiny_whoop", "tiny_whoop")


static func x4_tube_tags() -> TestResult:
	return _tags("x4_tube", custom(4, true), 4)


static func x6_tube_tags() -> TestResult:
	return _tags("x6_tube", custom(6, true), 6)


static func x8_tube_tags() -> TestResult:
	return _tags("x8_tube", custom(8, true), 8)


static func x4_plate_tags() -> TestResult:
	return _tags("x4_plate", custom(4, false), 4)


static func x6_plate_tags() -> TestResult:
	return _tags("x6_plate", custom(6, false), 6)


static func x8_plate_tags() -> TestResult:
	return _tags("x8_plate", custom(8, false), 8)


static func x4_tube_close_up_m1() -> TestResult:
	return _close_up("x4_tube", custom(4, true), "M1")


static func x6_tube_close_up_m1() -> TestResult:
	return _close_up("x6_tube", custom(6, true), "M1")


static func x8_tube_close_up_m1() -> TestResult:
	return _close_up("x8_tube", custom(8, true), "M1")


static func x4_plate_close_up_m1() -> TestResult:
	return _close_up("x4_plate", custom(4, false), "M1")


static func x6_plate_close_up_m1() -> TestResult:
	return _close_up("x6_plate", custom(6, false), "M1")


static func x8_plate_close_up_m1() -> TestResult:
	return _close_up("x8_plate", custom(8, false), "M1")


static func heavy_x4_close_up_fl() -> TestResult:
	return _close_up("heavy_x4", "heavy_lift_x4", "FL")


static func heavy_x4_close_up_br() -> TestResult:
	return _close_up("heavy_x4", "heavy_lift_x4", "BR")


static func heavy_x8_close_up_fl() -> TestResult:
	return _close_up("heavy_x8", "heavy_lift_x8", "FL")


static func heavy_x8_close_up_br() -> TestResult:
	return _close_up("heavy_x8", "heavy_lift_x8", "BR")


static func x_class_close_up() -> TestResult:
	return _close_up("x_class", "x_class", "FL")


static func cinelifter_close_up() -> TestResult:
	return _close_up("cinelifter", "cinelifter", "FL")


## Every arm of a generated frame answers to its own motor's name, never to a document plate's index.
static func _arm_names(label: String, class_id: String, n: int) -> TestResult:
	var ds := space(class_id)
	var bad: Array = []
	for i in n:
		var nm := "M%d" % (i + 1)
		var arm := ds.picks.box_of("frame/arm/" + nm)
		var motor := ds.picks.box_of("part/motor/" + nm).get_center()
		if arm.size == Vector3.ZERO or not arm.grow(0.03).has_point(Vector3(motor.x, arm.get_center().y, motor.z)):
			bad.append([nm, arm, motor])
	ds.free()
	return TestResult.new("labels: %s, each of the %d arms is named for the motor on it" % [label, n], bad.is_empty(), str(bad))


static func x4_plate_arm_names() -> TestResult:
	return _arm_names("x4_plate", custom(4, false), 4)


static func x6_plate_arm_names() -> TestResult:
	return _arm_names("x6_plate", custom(6, false), 6)


static func x8_plate_arm_names() -> TestResult:
	return _arm_names("x8_plate", custom(8, false), 8)


static func x4_tube_arm_names() -> TestResult:
	return _arm_names("x4_tube", custom(4, true), 4)


static func x6_tube_arm_names() -> TestResult:
	return _arm_names("x6_tube", custom(6, true), 6)


static func x8_tube_arm_names() -> TestResult:
	return _arm_names("x8_tube", custom(8, true), 8)


static func run() -> Array:
	var saved := DroneClass.custom_file()
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	DroneClass.use_file(FILE)
	var r: Array = [
		x4_tube_numbers(),
		x4_tube_warnings(),
		x6_tube_numbers(),
		x6_tube_warnings(),
		x8_tube_numbers(),
		x8_tube_warnings(),
		x4_plate_numbers(),
		x4_plate_warnings(),
		x6_plate_numbers(),
		x6_plate_warnings(),
		x8_plate_numbers(),
		x8_plate_warnings(),
		heavy_x4_numbers(),
		heavy_x4_warnings(),
		heavy_x8_numbers(),
		heavy_x8_warnings(),
		whoop_numbers(),
		whoop_warnings(),
		x4_tube_tags(),
		x6_tube_tags(),
		x8_tube_tags(),
		x4_plate_tags(),
		x6_plate_tags(),
		x8_plate_tags(),
		x4_tube_close_up_m1(),
		x6_tube_close_up_m1(),
		x8_tube_close_up_m1(),
		x4_plate_close_up_m1(),
		x6_plate_close_up_m1(),
		x8_plate_close_up_m1(),
		heavy_x4_close_up_fl(),
		heavy_x4_close_up_br(),
		heavy_x8_close_up_fl(),
		heavy_x8_close_up_br(),
		x_class_close_up(),
		cinelifter_close_up(),
		x4_plate_arm_names(),
		x6_plate_arm_names(),
		x8_plate_arm_names(),
		x4_tube_arm_names(),
		x6_tube_arm_names(),
		x8_tube_arm_names(),
		lower_rotor_tag(),
		pad_tag(),
		leader_avoids_drone(),
		warning_over_full_screen(),
		silhouette_reads_camera_once(),
		orbit_rows(),
		orbit_arm_scans(),
		band_runs(),
	]
	DroneClass.use_file(saved)
	return r
