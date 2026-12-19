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
	shape.flush()
	var after_plate: Build = ds.session.build(catalog)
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
	return out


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
