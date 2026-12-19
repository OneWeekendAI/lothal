class_name TestScreenFixes
extends RefCounted
## Fixes from the third window test (lothal-shots/frame22/screen-test3/REPORT.md). Each case drives the real control or page.


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_x8_arms(catalog))
	out.append_array(_lengths(catalog))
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
