class_name TestScreenFixes
extends RefCounted
## Fixes from the third window test (lothal-shots/frame22/screen-test3/REPORT.md). Each case drives the real control or page.


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_x8_arms(catalog))
	out.append_array(_lengths(catalog))
	out.append_array(_arm_size(catalog))
	out.append_array(_typing(catalog))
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
