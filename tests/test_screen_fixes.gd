class_name TestScreenFixes
extends RefCounted
## Fixes from the third window test (lothal-shots/frame22/screen-test3/REPORT.md). Each case drives the real control or page.


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	out.append_array(_x8_arms(catalog))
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
