class_name TestTubeHubPins
extends RefCounted
## Tube-arm T3b: a tube frame's hub (both plates and the standoffs) answers to the one pick address frame/hub, and a warning
## pin whose anchor was a plate (frame/plate/top) still lands on the frame, on the hub.

const FILE := "user://test_tube_hub_pins.json"


static func _near_box(ds: DesignSpace, s: Dictionary, address: String) -> bool:
	var box := ds.picks.box_of(address)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var p := PickerPlace.to_px(ds.rig.project(box.get_endpoint(i)), ds.size)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return not s.is_empty() and Rect2(lo, hi - lo).grow(DesignSpace.WARN_PIN_STEP + 1.0).has_point(s["pin"])


static func run() -> Array:
	var r: Array = []
	# Names -> address.
	r.append(TestResult.new("hub pins: a hub plate mesh and the standoffs are both frame/hub",
		PickRegistry.address_of("frame_hub_top") == "frame/hub" and PickRegistry.address_of("frame_hub_bottom") == "frame/hub"
		and PickRegistry.address_of("frame_hub_standoffs") == "frame/hub", PickRegistry.address_of("frame_hub_top")))
	# The anchor rule.
	r.append(TestResult.new("hub pins: a plate anchor falls to the hub when only the hub is drawn",
		WarningPins.resolve_anchor("frame/plate/top", ["frame/hub", "frame/arm/M1"]) == "frame/hub", WarningPins.resolve_anchor("frame/plate/top", ["frame/hub"])))
	r.append(TestResult.new("hub pins: a plate anchor stays on the plate when the plate is drawn",
		WarningPins.resolve_anchor("frame/plate/top", ["frame/plate/top", "frame/hub"]) == "frame/plate/top", ""))
	r.append(TestResult.new("hub pins: an anchor drawn nowhere resolves to nothing",
		WarningPins.resolve_anchor("frame/plate/top", ["frame/arm/M1"]) == "", ""))
	# A real tube frame in the generator: plates are the hub.
	var saved := DroneClass.custom_file()
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	DroneClass.use_file(FILE)
	var made := Ops.run("create_class", OpCtx.for_file("", "user://test_tube_hub_pins", FILE, null, false), {"name": "Hub Pins", "arm_count": 4, "base_class": "five_inch",
		"arm_section": {"kind": "round_tube", "od_mm": 20.0, "wall_mm": 1.5, "length_mm": 180.0, "material_id": "carbon_roll_wrapped_uni_tube"},
		"arm_hub": {"plates": {"count": 2, "radius_mm": 40.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 4, "od_mm": 8.0, "wall_mm": 0.0, "length_mm": 30.0, "material_id": "carbon_3k_twill_0_90"}}})
	var class_id := String(made.get("class_id", ""))
	var catalog := PartsCatalog.load_with_custom(FILE)
	var session := DesignSession.default_for_class(class_id)
	r.append(TestResult.new("hub pins: the tube class opens in the design space", made.get("ok", false) and session != null, str(made)))
	if session == null:
		DroneClass.use_file(saved)
		return r
	var ds := DesignSpace.new(session, catalog)
	ds.size = Vector2(1280, 720)
	ds.rig.aspect = 1280.0 / 720.0
	ds.go_home()
	ds.rig.snap_home()
	ds.update_callouts()
	var have := ds.picks.addresses()
	var hub_meshes := 0
	for e in ds.picks.entries:
		if String(e["address"]) == "frame/hub":
			hub_meshes += 1
	r.append(TestResult.new("hub pins: the hub is drawn as frame/hub (plates and standoffs) and no frame/plate/ address is drawn",
		have.has("frame/hub") and hub_meshes == 3 and not have.has("frame/plate/top") and not have.has("frame/plate/bottom"), "%s, %d hub meshes" % [have, hub_meshes]))
	# A pin whose anchor is a plate.
	ds.select("part/battery")
	var removed := ds.remove_selected()
	ds.update_callouts()
	var p := ds.warning_pin("w:missing:battery")
	var s := ds.callouts.item("w:missing:battery")
	r.append(TestResult.new("hub pins: no battery on a tube frame still shows its pin (anchor was frame/plate/top)", removed["ok"] and not p.is_empty() and not s.is_empty(), str(p)))
	r.append(TestResult.new("hub pins: that pin sits on the hub", _near_box(ds, s, "frame/hub"), str(s.get("pin", "-"))))
	r.append(TestResult.new("hub pins: and the blocking tint goes on the hub", ds.tinted_parts() == ["frame/hub"], str(ds.tinted_parts())))
	ds.free()
	DroneClass.use_file(saved)
	return r
