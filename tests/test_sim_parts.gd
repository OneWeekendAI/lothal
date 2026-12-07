class_name TestSimParts
extends RefCounted
## F7-F9: one parts list drives the Design Space, the sim's drawing and the sim's physics. Read from the flown core and from the
## nodes drawn, against the parts' own catalogue figures.

const DIR := "user://test_sim_parts"
const X6 := {"name": "Parts X6", "arm_count": 6, "arm_mm": 800.0, "max_prop_inches": 30.0, "mass_g": 5200.0, "base_class": "heavy_lift_x4"}
const PAYLOAD := {"kind": "payload_custom", "mass_g": 10000.0}


static func run() -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved := DroneClass.custom_file()
	var path := DIR + "/parts.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var x6 := String(Ops.run("create_class", OpCtx.for_file("", DIR, path, null, false), X6)["class_id"])
	var r: Array = [
		_capacity(x6, 1), _capacity(x6, 2), _capacity("five_inch", 2),
		_mass(x6, 1), _mass(x6, 2),
		_inertia(x6), _sag(x6),
		_gear(x6), _gear("heavy_lift_x4"),
		_packs(x6), _packs("heavy_lift_x4"), _packs("five_inch"),
		_payload(x6), _payload("heavy_lift_x4"), _payload("five_inch"),
		_props(x6), _props("heavy_lift_x4"), _props("five_inch"),
		_props_turn(x6), _hub(x6),
		_second_rests(x6), _second_rests("heavy_lift_x4"), _second_rests("five_inch"),
		_first_rests_on_hub(x6),
		_payload_same_place(x6), _payload_same_place("heavy_lift_x4"),
		_chip(x6, 1), _chip(x6, 2), _hud(x6),
	]
	DroneClass.use_file(saved)
	return r


static func _ds(id: String, packs: int, payload := false) -> DesignSpace:
	var s := DesignSession.default_for_class(id)
	var cat := PartsCatalog.load_with_custom(DroneClass.custom_file())
	var ds := DesignSpace.new(s, cat)
	ds.pack_charge_path = DIR + "/charge.json"
	ds.custom_parts_path = DIR + "/parts.json"
	if packs > 1:
		ds.add_part("battery", String(s.selection["battery"]))
	if payload:
		s.set_payload(PAYLOAD)
		ds.refresh_payload_model()
	ds.apply_look()
	return ds


static func _build(id: String, packs: int, payload := false) -> Build:
	var ds := _ds(id, packs, payload)
	var b := ds.session.build(ds._catalog)
	ds.free()
	return b


static func _sim(id: String) -> SimDroneModel:
	var m := SimDroneModel.new()
	m.rebuild(_build(id, 2, true), id, PartsCatalog.load_with_custom(DroneClass.custom_file()))
	return m


static func _one_pack(id: String) -> Dictionary:
	return PartsCatalog.load_with_custom(DroneClass.custom_file()).get_part(String(DesignSession.default_for_class(id).selection["battery"]))


static func _shown(root: Node, nm: String) -> MeshInstance3D:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) != nm:
			continue
		var n: Node = mi
		while n != null:
			if n is Node3D and not (n as Node3D).visible:
				return null
			n = n.get_parent()
		return mi
	return null


static func _capacity(id: String, n: int) -> TestResult:
	var core := _build(id, n).build_drone_core()
	var want := float(_one_pack(id)["specs"]["mah"]) * n
	return TestResult.new("sim %s, %d pack(s): the flown pack holds them all" % [id, n], is_equal_approx(core.powertrain.battery.capacity_mah, want),
		"%.0f of %.0f mAh" % [core.powertrain.battery.capacity_mah, want])


static func _mass(id: String, n: int) -> TestResult:
	# Independent of the Build's own total: what the second pack adds is one published pack.
	var base := _build(id, 1).build_drone_core().mass_properties.total_mass_kg
	var got := _build(id, n).build_drone_core().mass_properties.total_mass_kg
	var b := _build(id, n)
	var want := base + float(_one_pack(id)["mass_g"]) / 1000.0 * (n - 1)
	return TestResult.new("sim %s, %d pack(s): the flown mass is the build's" % [id, n],
		absf(got - want) < 0.05 and absf(got - b.weight_n() / 9.81) < 0.01, "%.3f, want %.3f kg, weight %.3f" % [got, want, b.weight_n() / 9.81])


static func _inertia(id: String) -> TestResult:
	var a := _build(id, 1).build_drone_core().mass_properties.inertia
	var b := _build(id, 2).build_drone_core().mass_properties.inertia
	return TestResult.new("sim %s: the second pack raises the inertia on every axis" % id, b.x.x > a.x.x * 1.01 and b.y.y > a.y.y and b.z.z > a.z.z * 1.01,
		"%s -> %s" % [a, b])


static func _sag(id: String) -> TestResult:
	var volts: Array = []
	for n in [1, 2]:
		var core := _build(id, n).build_drone_core()
		var cmds := PackedFloat64Array()
		cmds.resize(6)
		cmds.fill(0.6)
		for k in 1000:
			core.powertrain.step(cmds, 0.001)
		volts.append(core.powertrain.observables.voltage_live_v)
	return TestResult.new("sim %s: two packs in parallel sag less at one throttle" % id, volts[1] > volts[0] + 0.1, str(volts))


static func _gear(id: String) -> TestResult:
	var m := _sim(id)
	var ok := _shown(m, "gear") != null
	m.free()
	return TestResult.new("sim %s: the landing gear is drawn" % id, ok, "")


static func _packs(id: String) -> TestResult:
	var m := _sim(id)
	var n := 0
	for mi in m.find_children("battery*", "MeshInstance3D", true, false):
		n += 1 if (mi as MeshInstance3D).visible else 0
	m.free()
	return TestResult.new("sim %s: both packs are drawn" % id, n == 2, "%d" % n)


static func _payload(id: String) -> TestResult:
	var m := _sim(id)
	var p := m.content.get_node_or_null("Payload") as Node3D
	var ok := p != null and p.visible and p.find_children("*", "MeshInstance3D", true, false).size() > 0
	var hidden := _shown(m, "payload") == null and _shown(m, "cine_camera") == null   # the dummy pod and its camera
	m.free()
	return TestResult.new("sim %s: the payload is drawn, with no dummy pod over it" % id, ok and hidden, "box %s pod gone %s" % [ok, hidden])


static func _props(id: String) -> TestResult:
	var ds := _ds(id, 2, true)
	var m := _sim(id)
	var want: Array = []
	var miss: Array = []
	for mi in ds.model.find_children("prop_*", "MeshInstance3D", true, false):
		want.append(String(mi.name))
		var got := _shown(m, String(mi.name))
		if got == null or got.mesh != (mi as MeshInstance3D).mesh:
			miss.append(String(mi.name))
	ds.free()
	m.free()
	return TestResult.new("sim %s: every workbench prop, the same blades" % id, want.size() >= 4 and miss.is_empty(), "%s missing %s" % [want, miss])


static func _props_turn(id: String) -> TestResult:
	var m := _sim(id)
	var was := {}
	for n in m.prop_nodes:
		was[n] = (m.prop_nodes[n] as Node3D).basis
	m.set_rates_rpm(PackedFloat32Array([500, 500, 500, 500, 500, 500]))
	m.advance(0.01)
	var turned := m.prop_nodes.keys().filter(func(n): return not (was[n] as Basis).is_equal_approx((m.prop_nodes[n] as Node3D).basis)).size()
	var up := m.prop_nodes.keys().filter(func(n): return m.rate_rad_s(n) > 0.0).size()
	m.free()
	return TestResult.new("sim %s: six props turn, three each way" % id, turned == 6 and up == 3, "%d turn, %d one way" % [turned, up])


static func _hub(id: String) -> TestResult:
	var ds := _ds(id, 2, true)
	var m := _sim(id)
	var a := ds.model.find_child("ClassFrame", true, false)
	var b := m.find_child("ClassFrame", true, false)
	var ok := a != null and b != null and a.get_child_count() == b.get_child_count()
	ds.free()
	m.free()
	return TestResult.new("sim %s: the same hub and arms as the workbench" % id, ok, "")


## The pack's cells in the model's frame, off the mesh vertices.
static func _cells(mi: MeshInstance3D) -> AABB:
	var out := AABB()
	var first := true
	for i in mi.mesh.get_surface_count():
		if not String(mi.mesh.surface_get_material(i).resource_name).begins_with("lipo_"):
			continue
		for v in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = mi.transform * v
			out = AABB(p, Vector3.ZERO) if first else out.expand(p)
			first = false
	return out


static func _second_rests(id: String) -> TestResult:
	var ds := _ds(id, 2)
	var one := _cells(ds._look_nodes["battery"])
	var gap := INF
	for e in ds._extra_nodes:
		if String(e.name).begins_with("battery"):
			gap = _cells(e).position.y - one.end.y
	ds.free()
	return TestResult.new("workbench %s: the second pack rests on the first (tray at most 3 mm)" % id, gap > -0.0005 and gap < 0.003, "gap %.1f mm" % (gap * 1000.0))


static func _first_rests_on_hub(id: String) -> TestResult:
	var ds := _ds(id, 1)
	var cells := _cells(ds._look_nodes["battery"])
	var hub: MeshInstance3D = null
	for mi in ds.model.find_child("ClassFrame", true, false).get_children():
		if String(mi.name) in ["frame_hub_top", "frame_plate_top"]:
			hub = mi
	var top := (hub.transform * hub.get_aabb()).end.y
	var lo := cells.position.y
	var hi := -INF
	for e in ds._extra_nodes:
		for mi in [e] + e.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = (e.transform if mi == e else e.transform * mi.transform) * mi.get_aabb()
			lo = minf(lo, box.position.y)
			hi = maxf(hi, box.end.y)
	ds.free()
	# Either the cells themselves, or a mount reaching from them, come down to the hub.
	var ok := absf(lo - top) < 0.004 and (absf(cells.position.y - top) < 0.004 or absf(hi - cells.position.y) < 0.004)
	return TestResult.new("workbench %s: the main pack stands on the hub" % id, ok, "lowest %.1f, hub top %.1f mm" % [lo * 1000.0, top * 1000.0])


static func _payload_same_place(id: String) -> TestResult:
	var ds := _ds(id, 1, true)
	var at_ds: Vector3 = ds._payload_node.position - ds._doc_root.position
	ds.free()
	var m := _sim(id)
	var box := m.content.get_node_or_null("Payload") as Node3D
	var at_sim: Vector3 = box.position if box != null else Vector3.INF
	m.free()
	return TestResult.new("%s: the payload hangs in one place in the workbench and the sim" % id, at_ds.distance_to(at_sim) < 0.001, "%s vs %s" % [at_ds, at_sim])


static func _chip(id: String, n: int) -> TestResult:
	var ds := _ds(id, n)
	ds.refresh_charge_chip()
	var got := ds.charge_chip.pack_text
	var cap := ds.charge_chip.capacity_mah
	ds.free()
	var mah := float(_one_pack(id)["specs"]["mah"]) * n
	var ok := is_equal_approx(cap, mah) and got.contains("%dmAh" % int(mah)) and (got.contains("2 packs, parallel") == (n == 2))
	return TestResult.new("workbench chip, %d pack(s): says what is fitted" % n, ok, "%s, %.0f" % [got, cap])


static func _hud(id: String) -> TestResult:
	var b := _build(id, 2)
	var hud := DsHud.new()
	var text: String = hud.call("_full_text", b) if hud.has_method("_full_text") else ""
	hud.free()
	var want: String = Duration.clock(round(b.flight_time_min() * 60.0))
	return TestResult.new("sim HUD: names the workbench's flight time and its terms", text.contains(want) and text.contains("20 %") and text.contains("nominal"), text)
