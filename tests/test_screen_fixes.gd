class_name TestScreenFixes
extends RefCounted
## Fixes from the third window test (lothal-shots/frame22/screen-test3/REPORT.md). Each case drives the real control or page.


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_x8_arms(catalog))
	out.append_array(_x8_tube_figures(catalog))
	out.append_array(_lengths(catalog))
	out.append_array(_arm_size(catalog))
	out.append_array(_typing(catalog))
	out.append_array(_wheel(catalog))
	out.append_array(_weakest(catalog))
	out.append_array(_save_says_where(catalog))
	out.append_array(_source_text_scan())
	return out


## X8: the Numbers tab named four flat plates of 3377 g (85%) as the largest part. The arms are tubes: 4 x (122 + 86) = 832 g.
static func _x8_arms(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "numbers")
	var tab := ds.part_sheet.tab("numbers") as FrameFiguresTab
	var panel := tab.panels["structure"] as StructureDetails
	var text := panel.row_text("heaviest")
	var figures := FittedFrame.tube_arm_figures(catalog.get_part(String(ds.session.selection.get("frame", ""))))
	out.append(TestResult.new("X8: the tube arms weigh 832 g from the frame's record (%.0f)" % float(figures.get("total_g", 0.0)),
		not figures.is_empty() and int(figures["count"]) == 4 and roundi(float(figures["total_g"])) == 832, str(figures)))
	out.append(TestResult.new("X8 Numbers: the largest contributor is not four flat plates (%s)" % text,
		not text.contains("3377") and not text.contains("85%") and not text.contains("4 arms"), text))
	ds.free()
	return out


## X8 (tube arms): the stack height was 15 mm on the Fit tab and 35 mm on the Hardware tab, and the Numbers tab gave the frame's
## inertias from flat plates standing in for the tube arms. Flight numbers stay: the Fit gap IS what flies, so the Hardware tab
## reads the same figure, and the inertia rows say they are not computed for tube arms.
static func _x8_tube_figures(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	var build := ds.session.build(catalog)
	var flown_gap := FrameModel.default_plate_gap_m(build.frame) * 1000.0
	var tweak: Dictionary = AssemblyTweaks.limits(build)[AssemblyTweaks.PLATE_GAP]
	ds.open_part_sheet("frame", "hardware")
	var hardware := (ds.part_sheet.tab("hardware") as FrameFiguresTab)
	var standoffs := ""
	for k in hardware.panels:
		if hardware.panels[k] is FastenersDetails:
			standoffs = (hardware.panels[k] as FastenersDetails).row_text("standoffs")
	out.append(TestResult.new("X8: the Fit tab's stack height (%.0f mm) and the Hardware tab's standoffs say one length: '%s'" % [float(tweak["default"]), standoffs],
		is_equal_approx(float(tweak["default"]), flown_gap) and standoffs.contains("× %.0f mm" % flown_gap), standoffs))
	ds.open_part_sheet("frame", "numbers")
	var panel := (ds.part_sheet.tab("numbers") as FrameFiguresTab).panels["structure"] as StructureDetails
	for key in ["roll_inertia", "pitch_inertia", "yaw_inertia", "agility", "cg"]:
		var text := panel.row_text(key)
		out.append(TestResult.new("X8 Numbers: %s is not read from flat-plate arms ('%s')" % [key, text], text.contains("not computed for tube arms"), text))
	# A plate frame keeps its figures.
	var five := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	five.size = Vector2(1280, 720)
	five.open_part_sheet("frame", "numbers")
	var five_panel := (five.part_sheet.tab("numbers") as FrameFiguresTab).panels["structure"] as StructureDetails
	out.append(TestResult.new("5\" Numbers: the inertia rows are still figures", not five_panel.row_text("roll_inertia").contains("not computed")
		and not five_panel.row_text("roll_inertia").begins_with("—"), five_panel.row_text("roll_inertia")))
	five.free()
	ds.free()
	return out


## 4" and 7": the arm is quoted once per page and the pieces add up. Layout said 87 for an 87.5 mm arm where Arms said 88, and the
## part held by the centre plate was never a number.
static func _lengths(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["four_inch", "seven_lr", "five_inch"]:
		var ds := DesignSpace.new(DesignSession.default_for_class(cls), catalog)
		ds.size = Vector2(1280, 720)
		ds.open_part_sheet("frame", "arms")
		var arms := (ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails
		ds.open_part_sheet("frame", "layout")
		var layout := (ds.part_sheet.tab("layout") as FrameFiguresTab).panels["layout"] as LayoutDetails
		var arm := int(arms.row_text("arm_length").get_slice(" ", 0))
		var held := int(arms.row_text("held_length").get_slice(" ", 0))
		var free := int(arms.row_text("free_length").get_slice(" ", 0))
		var radius := layout.row_text("geometry")
		out.append(TestResult.new("%s: Layout's radius says the Arms tab's arm length (%d): %s" % [cls, arm, radius],
			radius.contains("(%d mm radius)" % arm), radius))
		out.append(TestResult.new("%s: held %d + free %d adds up to the arm %d (within a millimetre of rounding)" % [cls, held, free, arm],
			held > 0 and absi(held + free - arm) <= 1, ""))
		ds.free()
	return out


## The printed arm guard is cut to the drawn arm, and a page that quotes the catalogue's arm size says so.
static func _arm_size(catalog: PartsCatalog) -> Array:
	var out: Array = []
	for cls in ["four_inch", "seven_lr"]:
		var frame := catalog.get_part(String(DroneClass.starting_project(cls, "x").parts["frame"]))
		var drawn := FittedFrame.drawn_arm_section(frame)
		var dims := ArmGuard.dimensions(frame, {})
		out.append(TestResult.new("%s: the guard's bore is the drawn arm (%.1f x %.1f mm), not the catalogue's" % [cls, float(drawn.get("tip_width_mm", 0.0)), float(drawn.get("thickness_mm", 0.0))],
			not drawn.is_empty() and is_equal_approx(float(dims["tip_width_mm"]), float(drawn["tip_width_mm"]))
				and is_equal_approx(float(dims["arm_thickness_mm"]), float(drawn["thickness_mm"])), str(dims)))
		var card := str(PartFacts.arm_rows(frame))
		out.append(TestResult.new("%s: the part card calls the catalogue's arm size the catalogue's" % cls,
			card.contains("catalogue"), card))
	return out


## Typing in the frame's Name field one letter at a time (insert at the caret, then text_changed, as a key does) keeps
## the letters in order: each keystroke's refresh used to rewrite the field and send the caret back to the start ("abc" -> "cba").
static func _typing(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var wb := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench
	var field := wb.controls.get("_fields")["name"] as LineEdit
	field.text = ""
	field.caret_column = 0
	for letter in ["a", "b", "c", " ", "f"]:
		field.insert_text_at_caret(letter)
		# A key press does both; outside the tree the engine does not announce the insert, so the announcement is made here.
		field.text_changed.emit(field.text)
	out.append(TestResult.new("the frame Name field keeps typed letters in order (%s)" % field.text,
		field.text == "abc f" and wb.editor.document.name == "abc f", "%s same %s ctrl %s" % [wb.editor.document.name, wb.controls.document == wb.editor.document, wb.controls.document.name]))
	ds.free()
	return out


## A wheel turn over the part sheet or the Parts list must not zoom the 3D view behind it; over the bare picture it still does.
## Nothing is laid out outside the tree, so the Parts list's scroll area and the sheet are given the rects a window gives them.
static func _wheel(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var lists := ds.shelf.find_children("*", "ScrollContainer", true, false)
	var shelf_point := Vector2(-1.0, -1.0)
	if not lists.is_empty():
		var list := lists[0] as ScrollContainer
		ds.shelf.visible = true
		list.visible = true
		list.position = Vector2(20.0, 80.0)
		list.size = Vector2(300.0, 500.0)
		shelf_point = Vector2(170.0, 330.0)
	var bare := Vector2(900.0, 360.0)
	var before := ds.rig.goal_distance
	if shelf_point.x >= 0.0:
		wheel.position = shelf_point
		ds._gui_input(wheel)
	out.append(TestResult.new("a wheel turn over the Parts list does not zoom the 3D view",
		shelf_point.x >= 0.0 and ds.rig.goal_distance == before, "list point %s" % shelf_point))
	ds.open_part_sheet("frame", "sheet")
	ds.part_sheet.size = ds.size
	wheel.position = bare
	ds._gui_input(wheel)
	out.append(TestResult.new("a wheel turn over an open part sheet does not zoom the 3D view",
		ds.rig.goal_distance == before, "%s -> %s" % [before, ds.rig.goal_distance]))
	ds.part_sheet.close()
	ds.shelf.visible = false
	wheel.position = bare
	ds._gui_input(wheel)
	out.append(TestResult.new("the same turn over the bare picture still zooms it", ds.rig.goal_distance < before, ""))
	ds.free()
	return out


## A hole through the front right arm changes its first mode but not its breaking load, which stays equal on all four arms:
## no arm may be named the weakest. The first mode still names the arm that moved.
static func _weakest(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	var doc := AirframeDocument.from_dictionary(ds.session.frame_document().to_dictionary())
	var mats := ArmStrength.shared_materials()
	var untouched := ArmStrength.arm_set(doc, mats)
	out.append(TestResult.new("untouched arms: nothing is named weakest or lowest mode",
		str(untouched["weakest_label"]) == "" and str(untouched["modal_label"]) == "", ""))
	var fr := ds.session.plate_of_mesh("frame_arm_FR")
	var at := AirframeDocument.point_of(doc.plates[fr]["tip_point"]).normalized() * 60.0
	FrameEdits.add_hole(doc, fr, at, 5.0)
	var tied := ArmStrength.arm_set(doc, mats)
	out.append(TestResult.new("equal breaking loads name no arm (an untouched front left was named)", str(tied["weakest_label"]) == "", str(tied["weakest_label"])))
	out.append(TestResult.new("the first mode names the arm that changed", str(tied["modal_label"]) == "front right", str(tied["modal_label"])))
	ds.free()
	return out


## Saving a frame says where it went and how to open it. The save goes to the scratch user:// the runner provides.
static func _save_says_where(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var wb := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench
	wb.controls.get("_fields")["name"].text = "screen fix test frame"
	wb.editor.document.name = "screen fix test frame"
	wb._on_save()
	var said: String = (wb.get("_status") as Label).text
	out.append(TestResult.new("the save line says where the frame went and how to open it: " + said,
		said.contains("Saved") and said.contains("Open") and said.contains("Your frames"), said))
	ds.free()
	return out


## The words a newcomer reads must not leak the workshop: a private docs path, "weighed by Build", or a bracket that opens a quote and never
## closes a sentence. Scans the catalogue's text and the part card's source lines, and counts what it read (a missing file reads as "").
const LEAKS := ["landingpage/", "weighed by Build", "in no weight source", "weighed by the Build"]


static func _source_text_scan() -> Array:
	var out: Array = []
	var paths: Array = []
	for f in DirAccess.get_files_at("res://data/parts"):
		if f.ends_with(".json"):
			paths.append("res://data/parts/" + f)
	paths.append("res://src/design/part_facts.gd")
	var read := 0
	var hits: Array = []
	for path in paths:
		var text := FileAccess.get_file_as_string(path)
		if text != "":
			read += 1
		for leak in LEAKS:
			if text.contains(leak):
				hits.append("%s: %s" % [path.get_file(), leak])
	out.append(TestResult.new("catalogue and part-card text carry no private path, no 'weighed by Build', no broken quote (%d files read)" % read,
		read == paths.size() and paths.size() > 5 and hits.is_empty(), str(hits)))
	return out
