class_name TestTube3d
extends RefCounted
## Tube-arm T3, the 3D: a round tube is a cylinder at radius OD/2, a rect tube a box, a clamp a sleeve, a hinge a sleeve plus a
## pin, the hub plates and standoffs; and the pick addresses arm/Mn, joint/Mn/root|mid, hub.


static func _near(a: float, b: float, tol: float = 1.0e-6) -> bool:
	return absf(a - b) <= tol


static func _frame(section: Dictionary, joints: Array, hub: Dictionary) -> Dictionary:
	var model := ArmSection.uniform(600.0, section, "")
	model["material_custom"] = ArmSection.custom_material("t", 1500.0, 100.0, 800.0)
	if not joints.is_empty():
		model["joints"] = joints
	if not hub.is_empty():
		model["hub"] = hub
	var spec := CustomClasses.spec_from({"name": "Draw", "arm_count": 6, "arm_section": model})
	return CustomClasses.frame_record(spec, "custom_draw_frame")


static func _gen(frame: Dictionary) -> FrameModel:
	var gen := FrameModel.new()
	gen.rebuild(frame, -1.0, ClassModel.geometry_of(frame), float(frame["specs"]["arm_mm"]) / 1000.0)
	return gen


static func _mi(gen: Node, n: String) -> MeshInstance3D:
	return gen.get_node_or_null(n) as MeshInstance3D


static func run() -> Array:
	var r: Array = []
	var round_frame := _frame(ArmSection.round_section(30.0, 1.5), [ArmJoint.make(0.0, "clamp", 40.0), ArmJoint.make(300.0, "fold_hinge", 86.0)],
		{"plates": {"count": 2, "radius_mm": 90.0, "thickness_mm": 4.0, "material_id": "carbon_3k_twill_0_90"},
			"standoffs": {"count": 4, "od_mm": 10.0, "wall_mm": 0.0, "length_mm": 40.0, "material_id": "carbon_3k_twill_0_90"}})
	var g := _gen(round_frame)
	var arm := _mi(g, "Arm_M1")
	var box := arm.mesh.get_aabb() if arm != null else AABB()
	r.append(TestResult.new("tube 3d: a round 30 mm tube is a cylinder 0.030 across and 0.600 long (radius OD/2)",
		arm != null and _near(box.size.y, 0.030) and _near(box.size.z, 0.030) and _near(box.size.x, 0.600), str(box)))
	var max_r := 0.0
	if arm != null:
		for v in (arm.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			max_r = maxf(max_r, Vector2(v.y, v.z).length())
	r.append(TestResult.new("tube 3d: no vertex of the tube is farther than OD/2 = 0.015 from its axis, and one reaches it", _near(max_r, 0.015, 1.0e-6), str(max_r)))
	var root := _mi(g, "Joint_M1_root")
	var mid := _mi(g, "Joint_M1_mid")
	r.append(TestResult.new("tube 3d: a clamp is one sleeve wider than the tube at the root",
		root != null and root.mesh.get_surface_count() == 1 and root.mesh.get_aabb().size.y > 0.030, "root"))
	r.append(TestResult.new("tube 3d: a fold hinge is a sleeve plus a pin (2 surfaces) centred at its 300 mm station",
		mid != null and mid.mesh.get_surface_count() == 2 and _near(mid.mesh.get_aabb().get_center().x, 0.3, 1.0e-4), "mid"))
	var top := _mi(g, "PlateTop")
	r.append(TestResult.new("tube 3d: the hub plates are cylinders of the declared radius and thickness",
		top != null and top.mesh is CylinderMesh and _near((top.mesh as CylinderMesh).top_radius, 0.09) and _near((top.mesh as CylinderMesh).height, 0.004), "top"))
	var so := _mi(g, "Hub_standoffs")
	r.append(TestResult.new("tube 3d: the hub has 4 standoffs", so != null and so.mesh.get_surface_count() == 4, ""))
	# rect
	var rect := _gen(_frame(ArmSection.rect_section(30.0, 20.0, 2.0), [], {}))
	var rb := _mi(rect, "Arm_M1").mesh.get_aabb()
	r.append(TestResult.new("tube 3d: a rect tube is a box of its width and height", _near(rb.size.y, 0.020) and _near(rb.size.z, 0.030) and _near(rb.size.x, 0.600), str(rb)))
	# plate golden: no tube, no joints, the box arms as before
	var plate_frame := PartsCatalog.load_default().get_part(String(DroneClass.parts_for("five_inch")["frame"]))
	var pg := FrameModel.new()
	pg.rebuild(plate_frame, -1.0, null, -1.0)
	var any_tube := pg.find_children("Joint_*", "MeshInstance3D", true, false).size() + (1 if _mi(pg, "Hub_standoffs") != null else 0)
	r.append(TestResult.new("tube 3d: a plate frame draws no joints or hub (the box arms stay)", any_tube == 0 and not (_mi(pg, "Arm_M1") != null and _mi(pg, "Arm_M1").mesh is ArrayMesh), ""))
	# addresses, through the same renaming the Design Space applies and a real registry
	ClassModel.pick_names(g)
	var holder := Node3D.new()
	holder.add_child(g)
	var reg := PickRegistry.new()
	reg.rebuild(holder, holder)
	var addrs := reg.addresses()
	r.append(TestResult.new("tube 3d: pick addresses frame/arm/M1, frame/joint/M1/root, frame/joint/M1/mid, frame/hub",
		addrs.has("frame/arm/M1") and addrs.has("frame/joint/M1/root") and addrs.has("frame/joint/M1/mid") and addrs.has("frame/hub"), str(addrs)))
	r.append(TestResult.new("tube 3d: a second mid joint is mid2", PickRegistry.address_of("frame_joint_M1_mid2") == "frame/joint/M1/mid2", PickRegistry.address_of("frame_joint_M1_mid2")))
	holder.free()
	rect.free()
	pg.free()
	return r
