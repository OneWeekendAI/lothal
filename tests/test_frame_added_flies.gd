class_name TestFrameAddedFlies
extends RefCounted
## "+ Arm" and "+ Plate" on the fitted 5" frame (Shape tab, the real buttons) fly what is true of them. Before this file an added
## arm (a fifth motor) made the whole drawing "not a quad" so the flown frame dropped EVERY edit, the added plate was never drawn,
## and the header still said "Your edits fly". Each check below fails on that code.
##
## MUTATIONS: FittedFrame.edit_of: restore `if motors != 4: return {}` -> the mass, centre-of-mass and header cases fail.
##   DesignSpace.regenerate_frame: drop `_draw_added_plates` -> "drawn" fails.  Build: drop the added_parts carve-out -> "centre of mass" fails.


const SCRATCH := "user://test_frame_added_flies"


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var wb := shape.workbench
	var base: Build = ds.session.build(catalog)
	var base_mass := base.frame_mass_g()
	var base_com := base.mass_properties.com_m
	var base_roll := base.mass_properties.inertia.z.z
	var plates_before := wb.editor.document.plates.size()

	_press(wb, "+ Plate")
	FrameEdits.move_plate(wb.editor.document, plates_before, Vector2(40.0, 30.0))
	wb._on_document_edited(wb.editor.document)
	shape.flush()
	var after_plate: Build = ds.session.build(catalog)
	# Where it sits, worked out from the plate's own mass: mean of the old aircraft and the plate (the frame's lump stays put).
	var m_plate := _plate_kg(wb.editor.document.plates[plates_before], FrameMaterials.load_default().density(wb.editor.document.plate_material_id(wb.editor.document.plates[plates_before])))
	var m_all := base.mass_properties.total_mass_kg + m_plate
	out.append(TestResult.new("an added plate hangs where it was drawn: centre of mass x %.5f z %.5f (want %.5f, %.5f)" % [after_plate.mass_properties.com_m.x, after_plate.mass_properties.com_m.z, m_plate * 0.040 / m_all, (base.mass_properties.total_mass_kg * base_com.z + m_plate * 0.030) / m_all],
		absf(after_plate.mass_properties.com_m.x - m_plate * 0.040 / m_all) < 2.0e-5
			and absf(after_plate.mass_properties.com_m.z - (base.mass_properties.total_mass_kg * base_com.z + m_plate * 0.030) / m_all) < 2.0e-5, ""))
	out.append(TestResult.new("an added plate adds its mass to the flown frame (%.1f -> %.1f g)" % [base_mass, after_plate.frame_mass_g()],
		after_plate.frame_mass_g() > base_mass + 0.5 and FittedFrame.is_edited(after_plate.frame), ""))

	_press(wb, "+ Arm")
	shape.flush()
	var doc := wb.editor.document
	var after_arm: Build = ds.session.build(catalog)
	out.append(TestResult.new("five motors drawn: the earlier plate's mass is still flown, plus the arm's (%.1f -> %.1f g)" % [after_plate.frame_mass_g(), after_arm.frame_mass_g()],
		doc.motors.size() == 5 and after_arm.frame_mass_g() > after_plate.frame_mass_g() + 0.1, "motors %d" % doc.motors.size()))
	out.append(TestResult.new("the aircraft still flies four motors", after_arm.motor_count() == 4, "%d" % after_arm.motor_count()))
	out.append(TestResult.new("the added plate and arm move the centre of mass and the roll inertia",
		after_arm.mass_properties.com_m.distance_to(base_com) > 1.0e-5
			and absf(after_arm.mass_properties.inertia.z.z - base_roll) > 1.0e-8,
		"com %s -> %s" % [base_com, after_arm.mass_properties.com_m]))
	var total := 0.0
	for p in after_arm.mass_parts():
		if (p as PartMass).label == "Added to the frame":
			total += (p as PartMass).mass_kg * 1000.0
	var drawn_delta := float((after_arm.frame.get("drawn_edit", {}) as Dictionary).get("drawn_delta_g", 0.0))
	out.append(TestResult.new("the added structure is one mass part, inside the frame total (%.1f g of %.1f drawn)" % [total, drawn_delta],
		total > 0.0 and total <= drawn_delta + 0.01, ""))

	# 5da3d51: the 3D frame is redrawn when the sheet leaves the Shape tab (PartSheet.show_tab calls draw_pending_frame), not on every edit.
	ds.draw_pending_frame()
	var extras := ds._doc_root.find_children("frame_extra_*", "MeshInstance3D", true, false)
	out.append(TestResult.new("the 3D view draws every added plate (%d of %d)" % [extras.size(), doc.plates.size() - plates_before],
		extras.size() == doc.plates.size() - plates_before and extras.size() == 2, ""))
	var status: String = ds.part_sheet.header.status_label.text
	out.append(TestResult.new("the header does not claim the fifth motor flies: " + status,
		status.contains("motor 5") and status.contains("not flown"), ""))
	_press(wb, "Undo")
	_press(wb, "Undo")
	shape.flush()
	ds.draw_pending_frame()
	# fd96326: an Undo names its step on the header ("Undid: add a plate (Shape)"); what the drawing flies is then the plain line.
	out.append(TestResult.new("Undo takes the drawn plates away, the header names the step undone, and the drawing flies plain again",
		ds._doc_root.find_children("frame_extra_*", "MeshInstance3D", true, false).is_empty()
			and ds.part_sheet.header.status_label.text == "Undid: add a plate (Shape)"
			and FrameShapeTab.fly_status(wb.editor.document) == "Your edits fly: this is the fitted frame.",
		ds.part_sheet.header.status_label.text))
	ds.free()
	out.append_array(_delete_then_add(catalog))
	out.append_array(_through_the_app(catalog))
	return out


## Deleting an ORIGINAL plate and then drawing one leaves the plate count where it was, so a count-based "plates past the baseline"
## lost the new plate's position: its mass flew, at the origin. Expected figures here are worked out from the plate's own outline,
## thickness and material density, and the CoM from a weighted mean, not through Build or FittedFrame.
static func _delete_then_add(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var wb := shape.workbench
	var mats := FrameMaterials.load_default()
	var base: Build = ds.session.build(catalog)
	var m0 := base.mass_properties.total_mass_kg
	var com0 := base.mass_properties.com_m
	var doc := wb.editor.document
	var victim := -1
	for i in doc.plates.size():
		if str((doc.plates[i] as Dictionary).get("role", "")) == AirframeDocument.ROLE_TOP:
			victim = i
	var vp: Dictionary = doc.plates[victim]
	var m_del := _plate_kg(vp, mats.density(doc.plate_material_id(vp)))
	wb._select(victim)
	_press(wb, "Delete")
	shape.flush()
	_press(wb, "+ Plate")
	var added := doc.plates.size() - 1
	FrameEdits.move_plate(doc, added, Vector2(40.0, 30.0))
	wb._on_document_edited(doc)
	shape.flush()
	var m_add := _plate_kg(doc.plates[added], mats.density(doc.plate_material_id(doc.plates[added])))
	var now: Build = ds.session.build(catalog)
	var m1 := m0 + m_add - m_del
	var want_x := m_add * 0.040 / m1
	var want_z := (m0 * com0.z + m_add * 0.030) / m1
	out.append(TestResult.new("delete an original plate then add one: the plate count is back at the baseline (%d)" % doc.plates.size(),
		doc.plates.size() == ds.session.frame_baseline_plates(), ""))
	out.append(TestResult.new("delete then add: the aircraft weighs the old mass less the deleted plate plus the added one (%.5f kg, want %.5f)" % [now.mass_properties.total_mass_kg, m1],
		absf(now.mass_properties.total_mass_kg - m1) < 2.0e-5, ""))
	out.append(TestResult.new("delete then add: the centre of mass sits where the added plate is (x %.5f want %.5f, z %.5f want %.5f)" % [now.mass_properties.com_m.x, want_x, now.mass_properties.com_m.z, want_z],
		absf(now.mass_properties.com_m.x - want_x) < 2.0e-5 and absf(now.mass_properties.com_m.z - want_z) < 2.0e-5, ""))
	# Saved and reopened: the mark travels with the plate.
	var again := AirframeDocument.from_dictionary(doc.to_dictionary())
	var kept := FittedFrame.added_parts(again, ds.session.frame_baseline_plates())
	out.append(TestResult.new("delete then add: after save and reopen the added plate is still the added one", kept.size() == 1 and absf(float(kept[0]["mass_g"]) / 1000.0 - m_add) < 2.0e-5, str(kept)))
	_press(wb, "Undo")
	_press(wb, "Undo")
	_press(wb, "Undo")
	shape.flush()
	var undone: Build = ds.session.build(catalog)
	out.append(TestResult.new("delete then add: Undo puts the frame's mass back (%.5f kg)" % undone.mass_properties.total_mass_kg, absf(undone.mass_properties.total_mass_kg - m0) < 2.0e-5, ""))
	ds.free()
	return out


## kg of a plate from its outline (shoelace), holes, thickness and a density in kg/m^3.
static func _plate_kg(plate: Dictionary, density: float) -> float:
	var area := absf(_shoelace(AirframeDocument.plate_outline(plate)))
	for hole in plate.get("holes", []):
		area -= absf(_shoelace(AirframeDocument.points_of(hole)))
	return area * 1.0e-6 * AirframeDocument.plate_thickness_mm(plate) * 1.0e-3 * density


static func _shoelace(points: PackedVector2Array) -> float:
	var a := 0.0
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


static func _press(node: Node, text: String) -> void:
	var button := _find(node, text)
	assert(button != null, "no button " + text)
	button.pressed.emit()


static func _find(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found := _find(child, text)
		if found != null:
			return found
	return null


## The yaw inertia (about the vertical axis, Y) of the aircraft with one plain rectangular plate added, worked out by hand with
## the parallel-axis theorem from the bare aircraft's own figures: the new centre of mass is the mass-weighted mean; each of the
## two bodies is shifted to it by m (dx^2 + dz^2); the plate adds its own m (w^2 + d^2) / 12 about its centre.
static func _yaw_with_plate(m0: float, c0: Vector3, i0_yy: float, m: float, plate_xz: Vector2, w_m: float, d_m: float) -> float:
	var total := m0 + m
	var cx := (m0 * c0.x + m * plate_xz.x) / total
	var cz := (m0 * c0.z + m * plate_xz.y) / total
	return i0_yy + m0 * ((c0.x - cx) * (c0.x - cx) + (c0.z - cz) * (c0.z - cz)) \
		+ m * ((plate_xz.x - cx) * (plate_xz.x - cx) + (plate_xz.y - cz) * (plate_xz.y - cz)) + m * (w_m * w_m + d_m * d_m) / 12.0


static func _clean() -> void:
	for sub in ["", "/trash"]:
		var dir := ProjectSettings.globalize_path(SCRATCH + sub)
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH + "/trash"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


static func _figures(session: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var b := session.build(catalog)
	if b == null:
		return {}
	return {"mass": b.mass_properties.total_mass_kg, "com": b.mass_properties.com_m, "yaw": b.mass_properties.inertia.y.y,
		"edited": FittedFrame.is_edited(b.frame)}


static func _same(a: Dictionary, want_mass: float, want_com: Vector3, want_yaw: float) -> bool:
	return not a.is_empty() and absf(float(a["mass"]) - want_mass) < 2.0e-5 and (a["com"] as Vector3).distance_to(want_com) < 2.0e-5 \
		and absf(float(a["yaw"]) - want_yaw) < maxf(1.0e-9, want_yaw * 1.0e-4)


## One plate added to the fitted 5 inch frame, then through everything the builder does with a project: Undo and Redo, a real save
## and a reopen through the app's own path, a duplicate, and a class change and back by the kept copy. Every figure is the SAME
## hand-worked one (shoelace area x thickness x density for the mass, a weighted mean for the centre, the parallel-axis theorem
## for the yaw inertia), never read back from the code that produced it.
static func _through_the_app(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var held := RealFiles.hold([AppSettings.SAVE_PATH, AssemblyTweaks.SAVE_PATH])
	var saved_root := ProjectLibrary.root
	ProjectLibrary.root = SCRATCH
	_clean()
	ProjectLibrary.ensure_dir()
	var shell := DesignApp.new()
	shell.new_project()
	shell.class_picker.show_class("five_inch")
	shell.class_picker.choose()
	var ds := shell.design_space
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var wb := shape.workbench
	var doc := wb.editor.document
	var base := _figures(ds.session, catalog)
	var m0 := float(base["mass"])
	var c0: Vector3 = base["com"]
	var yaw0 := float(base["yaw"])
	var n0 := doc.plates.size()

	_press(wb, "+ Plate")
	FrameEdits.move_plate(doc, n0, Vector2(40.0, 30.0))
	wb._on_document_edited(doc)
	shape.flush()
	# The plate, measured here from its own outline: it must be a plain rectangle (so the 1/12 m (w^2 + d^2) figure is exact).
	var plate: Dictionary = doc.plates[n0]
	var outline := AirframeDocument.plate_outline(plate)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for pt in outline:
		lo = Vector2(minf(lo.x, pt.x), minf(lo.y, pt.y))
		hi = Vector2(maxf(hi.x, pt.x), maxf(hi.y, pt.y))
	var w_m := (hi.x - lo.x) * 0.001
	var d_m := (hi.y - lo.y) * 0.001
	var centre := (lo + hi) * 0.5 * 0.001
	var plain := outline.size() == 4 and (plate.get("holes", []) as Array).is_empty() \
		and absf(absf(_shoelace(outline)) * 1.0e-6 - w_m * d_m) < 1.0e-9
	out.append(TestResult.new("the added plate is one plain rectangle (%.1f x %.1f mm), so its inertia has a closed form" % [w_m * 1000.0, d_m * 1000.0], plain, ""))
	var m_plate := _plate_kg(plate, FrameMaterials.load_default().density(doc.plate_material_id(plate)))
	var m1 := m0 + m_plate
	var c1 := (c0 * m0 + Vector3(centre.x, 0.0, centre.y) * m_plate) / m1
	var yaw1 := _yaw_with_plate(m0, c0, yaw0, m_plate, centre, w_m, d_m)
	var added := _figures(ds.session, catalog)
	out.append(TestResult.new("yaw inertia by hand, parallel axis, one rectangular plate (%.8f, want %.8f kg m^2)" % [added.get("yaw", 0.0), yaw1],
		not added.is_empty() and absf(float(added["yaw"]) - yaw1) < yaw1 * 1.0e-4 and absf(float(added["mass"]) - m1) < 2.0e-5
			and absf((added["com"] as Vector3).x - c1.x) < 2.0e-5 and absf((added["com"] as Vector3).z - c1.z) < 2.0e-5, str(added)))

	# Undo and Redo of the add (the Shape tab's own buttons).
	_press(wb, "Undo")
	shape.flush()
	var undone := _figures(ds.session, catalog)
	out.append(TestResult.new("Undo of the add: mass, centre and yaw inertia are the bare frame's (%.5f kg)" % float(undone.get("mass", 0.0)),
		_same(undone, m0, c0, yaw0) and not bool(undone.get("edited", true)), str(undone)))
	_press(wb, "Redo")
	shape.flush()
	var redone := _figures(ds.session, catalog)
	out.append(TestResult.new("Redo of the add: the plate flies again where it was drawn, same figures as the first time (%.5f kg)" % float(redone.get("mass", 0.0)),
		_same(redone, m1, Vector3(c1.x, (redone.get("com", c1) as Vector3).y, c1.z), yaw1) and bool(redone.get("edited", false))
			and absf((redone["com"] as Vector3).x - c1.x) < 2.0e-5, str(redone)))

	# A real save to disk, then a fresh app opening the file through its own path.
	var path: String = shell.container.path
	shell._on_autosave_tick()
	var boot := DesignApp.new()
	boot.open_project(path)
	var ds2 := boot.show_design_space()
	var reopened := _figures(ds2.session, catalog) if ds2 != null else {}
	out.append(TestResult.new("save to disk and reopen: the added plate still flies, bit for bit the same figures (%.5f kg)" % float(reopened.get("mass", 0.0)),
		not reopened.is_empty() and absf(float(reopened["mass"]) - float(redone["mass"])) < 1.0e-12
			and (reopened["com"] as Vector3).distance_to(redone["com"]) < 1.0e-12 and absf(float(reopened["yaw"]) - float(redone["yaw"])) < 1.0e-12
			and bool(reopened["edited"]) and absf(float(reopened["yaw"]) - yaw1) < yaw1 * 1.0e-4, str(reopened)))
	boot.free()

	# Duplicate project: the copy is another file and flies the same.
	var files_before := DirAccess.get_files_at(ProjectSettings.globalize_path(SCRATCH)).size()
	shell._on_project_action("duplicate")
	var copy_path: String = shell.container.path
	var copied := _figures(shell.design_space.session if shell.design_space != null else DesignSession.from_project(shell.container.project), catalog)
	out.append(TestResult.new("duplicate project: a second file, and the copy flies the added plate the same (%.5f kg)" % float(copied.get("mass", 0.0)),
		copy_path != path and DirAccess.get_files_at(ProjectSettings.globalize_path(SCRATCH)).size() == files_before + 1
			and not copied.is_empty() and absf(float(copied["mass"]) - m1) < 2.0e-5 and absf(float(copied["yaw"]) - yaw1) < yaw1 * 1.0e-4, str(copied)))

	# Class change and back: the 5 inch is kept as its own project (carrying the plate); the new 6 inch has none; the kept copy opens
	# on the plate again.
	var kept_before := ProjectRows.list(null).size()
	shell.show_design_space()
	shell.back_to_class_picker()
	shell.class_picker.show_class("six_inch")
	shell.class_picker.choose()
	var six := _figures(shell.design_space.session, catalog)
	var six_seed := _figures(DesignSession.default_for_class("six_inch"), catalog)
	out.append(TestResult.new("class change: the new 6 inch carries no added plate (%.5f kg, a fresh 6 inch is %.5f)" % [float(six.get("mass", 0.0)), float(six_seed.get("mass", 0.0))],
		not six.is_empty() and absf(float(six["mass"]) - float(six_seed["mass"])) < 2.0e-5 and not bool(six["edited"]), str(six)))
	var kept_path := ""
	for row in ProjectRows.list(null):
		if String(row["name"]).ends_with("(5\")") and String(row["path"]) != shell.container.path:
			kept_path = String(row["path"])
	out.append(TestResult.new("class change: a kept copy of the 5 inch was listed", kept_path != "" and ProjectRows.list(null).size() > kept_before, kept_path))
	var back := DesignApp.new()
	var kept_ds: DesignSpace = null
	if kept_path != "":
		back.open_project(kept_path)
		kept_ds = back.show_design_space()
	var kept_figs := _figures(kept_ds.session, catalog) if kept_ds != null else {}
	out.append(TestResult.new("and back: the kept 5 inch opens flying the added plate, same figures (%.5f kg)" % float(kept_figs.get("mass", 0.0)),
		not kept_figs.is_empty() and absf(float(kept_figs["mass"]) - m1) < 2.0e-5 and absf(float(kept_figs["yaw"]) - yaw1) < yaw1 * 1.0e-4
			and bool(kept_figs["edited"]), str(kept_figs)))
	back.free()
	shell.free()
	held.restore()
	_clean()
	ProjectLibrary.root = saved_root
	return out
