class_name TestTubeArmsTab
extends RefCounted
## Tube-arm T3b, the Arms tab: a tube frame shows section, segments, joints, hub, first mode with its tier, and strength
## (safety factor or "not checked") with its tier. It never prints a zero. A plate frame's tab is unchanged.


static func _value(panel: ArmsDetails, label: String) -> String:
	for line in panel.tube_rendered_text().split("\n"):
		if line.begins_with(label + ": "):
			return line.substr(label.length() + 2)
	return ""


## F3: the footer counts the class's arms, not the generated document's four plates.
static func _footer_arms(n: int) -> TestResult:
	var b := TestTubeBeam._tube_build(620.0, [])
	var frame: Dictionary = b.frame.duplicate(true)
	frame["specs"]["arm_count"] = n
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(frame))
	panel.render_tube(frame, null)
	var note := panel.footer_note_text()
	panel.free()
	return TestResult.new("arms tab: a %d-arm tube class's footer says %d tube arms" % [n, n], note.contains("· %d tube arms ·" % n), note)


static func footer_4_arms() -> TestResult:
	return _footer_arms(4)


static func footer_6_arms() -> TestResult:
	return _footer_arms(6)


static func footer_8_arms() -> TestResult:
	return _footer_arms(8)


## A plate frame's "Mass, all arms" row counts them the same way, in the row as drawn.
static func _plate_arms(n: int) -> TestResult:
	var frame: Dictionary = PartsCatalog.load_default().get_part("heavy_lift_frame_x4_1200").duplicate(true)
	frame["specs"]["arm_count"] = n
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(frame))
	panel.render_tube(frame, null)
	var text: String = str(panel.fact("arms_mass")["label"])
	panel.free()
	return TestResult.new("arms tab: a %d-arm plate class's arm mass counts %d arms" % [n, n], text.contains("all %d arms" % n), text)


static func plate_4_arms() -> TestResult:
	return _plate_arms(4)


static func plate_6_arms() -> TestResult:
	return _plate_arms(6)


static func plate_8_arms() -> TestResult:
	return _plate_arms(8)


static func run() -> Array:
	var r: Array = [footer_4_arms(), footer_6_arms(), footer_8_arms(), plate_4_arms(), plate_6_arms(), plate_8_arms()]
	var b := TestTubeBeam._tube_build(620.0, [ArmJoint.make(0.0, "clamp", 40.0), ArmJoint.make(300.0, "fold_hinge", 86.0, 0.001, 60.0)])
	b.frame["arm_model"]["hub"] = {"mass_g": 300.0}
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	r.append(TestResult.new("arms tab: a tube frame shows the tube block", panel.tube_shown(), panel.tube_rendered_text()))
	r.append(TestResult.new("arms tab: section row names the tube and its material tier",
		_value(panel, "Section").contains("round tube 30.0 OD x 1.5 wall") and _value(panel, "Section").contains("yours"), _value(panel, "Section")))
	r.append(TestResult.new("arms tab: segments row says one uniform segment", _value(panel, "Segments").contains("1 uniform"), _value(panel, "Segments")))
	r.append(TestResult.new("arms tab: joints row names both joints", _value(panel, "Joints").contains("clamp") and _value(panel, "Joints").contains("fold hinge"), _value(panel, "Joints")))
	r.append(TestResult.new("arms tab: hub row is the typed mass, yours", _value(panel, "Hub").contains("300 g") and _value(panel, "Hub").contains("yours"), _value(panel, "Hub")))
	r.append(TestResult.new("arms tab: first mode carries Hz and its tier", _value(panel, "1st mode").contains("Hz") and _value(panel, "1st mode").contains("characteristic"), _value(panel, "1st mode")))
	r.append(TestResult.new("arms tab: strength carries a safety factor and its tier", _value(panel, "Strength").contains("safety factor") and _value(panel, "Strength").contains("yours"), _value(panel, "Strength")))
	# Footnotes: a tube has no arm width to assume. They say what is assumed about the tube instead.
	var notes := "\n".join(TestFrameText.texts_of(panel))
	r.append(TestResult.new("arms tab: a tube frame's footnotes do not say 'arm width is assumed'; they say what is assumed about the tube",
		not notes.contains("arm width is assumed") and notes.contains("The tube's outer diameter, wall and stiffness figures are assumed"), notes.substr(0, 400)))
	var zeros := false
	for token in [" 0 g", " 0 Hz", "0.0 x", "0 x 0", " 0.0 mm"]:
		zeros = zeros or panel.tube_rendered_text().contains(token)
	r.append(TestResult.new("arms tab: the tube block prints no zeros", not zeros, panel.tube_rendered_text()))
	# The footer is about the tube, not a plate sheet: no catalog ranking, a section-and-material summary.
	var note: String = panel.footer_note_text()
	var warned := ""
	for w in panel.warnings_shown():
		warned += w.message + "\n"
	r.append(TestResult.new("arms tab: a tube frame carries no catalog strength ranking in its warnings",
		not warned.contains("in the catalog") and not warned.contains("breaks under a lower"), warned))
	r.append(TestResult.new("arms tab: a tube frame's summary names the tube section and material, not a plate sheet",
		note.contains("round tube 30.0 OD x 1.5 wall") and note.contains("4 tube arms") and note.contains("hub 300 g") and note.contains("test tube") and not note.contains(" plates · "), note))
	r.append(TestResult.new("arms tab: the tube summary shows nothing plate-ranking", not note.contains("catalog"), note))
	# No strength figure: "not checked", with a reason, not a made-up factor or a 0.
	var m: Dictionary = b.frame["arm_model"].duplicate(true)
	m["material_custom"] = ArmSection.custom_material("no strength", 1500.0, 100.0, 0.0)
	var frame2: Dictionary = b.frame.duplicate(true)
	frame2["arm_model"] = m
	panel.render_tube(frame2, b)
	r.append(TestResult.new("arms tab: a material with no strength shows not checked, with its tier",
		_value(panel, "Strength").begins_with("not checked") and _value(panel, "Strength").contains("(") and not _value(panel, "Strength").contains("safety factor"), _value(panel, "Strength")))
	# No build: the mode is not computed, and says so.
	panel.render_tube(b.frame, null)
	r.append(TestResult.new("arms tab: with no build the mode and strength say not computed rather than zero",
		_value(panel, "1st mode").begins_with("not computed") and _value(panel, "Strength").begins_with("not computed"), panel.tube_rendered_text()))
	# Stepped segments.
	var stepped: Dictionary = b.frame.duplicate(true)
	stepped["arm_model"]["segments"] = [ArmSection.segment(300.0, ArmSection.round_section(30.0, 1.5)), ArmSection.segment(320.0, ArmSection.round_section(24.0, 1.5))]
	panel.render_tube(stepped, b)
	r.append(TestResult.new("arms tab: stepped segments are counted and labelled", _value(panel, "Segments").contains("2 stepped"), _value(panel, "Segments")))
	# A plate frame: no tube block.
	var plate := PartsCatalog.load_default().get_part(String(DroneClass.parts_for("five_inch")["frame"]))
	panel.render(AirframeDocument.from_catalog_frame(plate))
	panel.render_tube(plate, null)
	r.append(TestResult.new("arms tab: a plate frame shows no tube block", not panel.tube_shown(), panel.tube_rendered_text()))
	panel.free()
	return r
