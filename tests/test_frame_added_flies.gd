class_name TestFrameAddedFlies
extends RefCounted
## "+ Arm" and "+ Plate" on the fitted 5" frame (Shape tab, the real buttons) fly what is true of them. Before this file an added
## arm (a fifth motor) made the whole drawing "not a quad" so the flown frame dropped EVERY edit, the added plate was never drawn,
## and the header still said "Your edits fly". Each check below fails on that code.
##
## MUTATIONS: FittedFrame.edit_of: restore `if motors != 4: return {}` -> the mass, centre-of-mass and header cases fail.
##   DesignSpace.regenerate_frame: drop `_draw_added_plates` -> "drawn" fails.  Build: drop the added_parts carve-out -> "centre of mass" fails.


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

	var extras := ds._doc_root.find_children("frame_extra_*", "MeshInstance3D", true, false)
	out.append(TestResult.new("the 3D view draws every added plate (%d of %d)" % [extras.size(), doc.plates.size() - plates_before],
		extras.size() == doc.plates.size() - plates_before and extras.size() == 2, ""))
	var status: String = ds.part_sheet.header.status_label.text
	out.append(TestResult.new("the header does not claim the fifth motor flies: " + status,
		status.contains("motor 5") and status.contains("not flown"), ""))
	_press(wb, "Undo")
	_press(wb, "Undo")
	shape.flush()
	out.append(TestResult.new("Undo takes the drawn plates away and the header is plain again",
		ds._doc_root.find_children("frame_extra_*", "MeshInstance3D", true, false).is_empty()
			and ds.part_sheet.header.status_label.text == "Your edits fly: this is the fitted frame.",
		ds.part_sheet.header.status_label.text))
	ds.free()
	out.append_array(_delete_then_add(catalog))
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
