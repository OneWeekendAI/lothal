class_name TestFrameText
extends RefCounted
## What a person reads on a frame's pages. A tube-arm frame shows its tube (outer diameter x wall) where a plate frame shows a
## flat section, and no frame page carries a maintainer's note.
##
## MUTATION: put the flat-bar branch back in PartSheetTabs._frame_strip (drop the tube_figure branch) and the tube checks fail.

const TUBE_ID := "heavy_lift_frame_x8_1200_tube"


static func run() -> Array:
	var out: Array = []
	out.append_array(_tube())
	return out


static func _session_on(frame_id: String, parts: PartsCatalog) -> DesignSpace:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), parts)
	ds.session.swap_frame(parts, frame_id)
	return ds


static func texts_of(node: Node) -> Array[String]:
	var found: Array[String] = []
	if node is CanvasItem and not (node as CanvasItem).visible:
		return found
	if node is Label and (node as Label).text != "":
		found.append((node as Label).text)
	if node is Button and (node as Button).text != "":
		found.append((node as Button).text)
	if node is Control and (node as Control).tooltip_text != "":
		found.append((node as Control).tooltip_text)
	for c in node.get_children():
		found.append_array(texts_of(c))
	return found


static func _tube() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var ds := _session_on(TUBE_ID, parts)
	var tab := PartSheetTabs.build("frame", "sheet", ds, null)
	var strip_text := "|".join(texts_of(tab.find_child("FrameStrip", true, false)))
	out.append(TestResult.new("tube frame Sheet: the arm is the tube, 30.0 x 1.5 mm outer diameter x wall, estimate-tagged, no flat 'arm section'",
		strip_text.contains("Arm tube, outer diameter × wall") and strip_text.contains("30.0 × 1.5") and strip_text.contains("estimate")
		and not strip_text.contains("Arm section") and not strip_text.contains("72.9"), strip_text))
	tab.free()
	var num := PartSheetTabs.build("frame", "numbers", ds, null)
	var num_text := "|".join(texts_of(num))
	out.append(TestResult.new("tube frame Numbers: stock row names the tube, not a 12 mm flat arm", num_text.contains("30.0 × 1.5 mm tube arm") and not num_text.contains("12.0 mm arm"), num_text.substr(0, 300)))
	num.free()
	var hw := PartSheetTabs.build("frame", "hardware", ds, null)
	var hw_text := "|".join(texts_of(hw))
	out.append(TestResult.new("tube frame Hardware: no screw-into-a-flat-arm figure", not hw_text.contains("into 12.0 mm arm") and hw_text.contains("Tube arm"), hw_text.substr(0, 300)))
	hw.free()
	ds.free()
	# A plate frame keeps its section.
	var plate := _session_on("frame_5in_freestyle", parts)
	var ptab := PartSheetTabs.build("frame", "sheet", plate, null)
	var ptext := "|".join(texts_of(ptab.find_child("FrameStrip", true, false)))
	out.append(TestResult.new("plate frame Sheet still shows the arm section at the hold", ptext.contains("Arm section at the hold") and not ptext.contains("Arm tube"), ptext))
	ptab.free()
	plate.free()
	return out
