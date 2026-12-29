class_name TestShapeDraft
extends RefCounted
## A layout picked on the Shape tab's shelf is a DRAFT (the A11 editability decision, plans/MERGE_TRACKER.md M1-M3): the drone keeps
## flying the fitted frame and the design's Save keeps the fitted frame. Item 15's tester picked Quad I, flew, found the old frame, and
## read that as a bug: the screen now says plainly what is not flown, what is, and which Save keeps the draft.
##
## MUTATIONS: FrameShapeTab._on_changed: restore the old "A different frame from the fitted one" line -> the header cases fail.
##   FrameWorkbench._on_layout_chosen: restore "your frame on the drone is not changed" -> the room-status case fails.

const SCRATCH := "user://test_shape_draft"


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var saved_dir := DesignFile.dir
	DesignFile.dir = SCRATCH
	_wipe()

	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var wb := shape.workbench
	var base: Build = ds.session.build(catalog)
	var fitted_name := RowFacts.display_name(str(catalog.get_part(String(ds.session.selection["frame"])).get("name", "")))

	var chips: Array = []
	_collect_buttons(wb.shelf, chips)
	var at := FrameLayouts.ids().find("quad_plus")
	var chip: Button = chips[at] if at >= 0 and at < chips.size() else null
	out.append(TestResult.new("the shelf has a Quad I chip", chip != null, "%d chips" % chips.size()))
	if chip == null:
		DesignFile.dir = saved_dir
		ds.free()
		return out
	chip.pressed.emit()

	var header := ds.part_sheet.header.status_label.text
	out.append(TestResult.new("the sheet header says the pick is not flown and names it", header.begins_with("Not flown:") and header.contains("Quad I"), header))
	out.append(TestResult.new("the header names the frame the drone still flies (%s)" % fitted_name,
		fitted_name != "" and header.contains("The drone still flies %s." % fitted_name), header))
	out.append(TestResult.new("the header says which Save keeps the draft", header.contains("The design's Save does not keep it") and header.contains("Your frames"), header))
	out.append(TestResult.new("the room's own status calls it a draft that is not flown", wb.status_text().contains("A draft: not flown"), wb.status_text()))

	var b: Build = ds.session.build(catalog)
	out.append(TestResult.new("as the header says: the flown frame is unchanged (layout, mass, inertia)",
		Array(b.geometry.angles_deg) == Array(base.geometry.angles_deg) and b.frame_mass_g() == base.frame_mass_g()
			and b.mass_properties.inertia.is_equal_approx(base.mass_properties.inertia), "%.3f vs %.3f g" % [b.frame_mass_g(), base.frame_mass_g()]))

	var saved := ds.save_design("shape draft")
	ds.free()
	var ds2 := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds2.size = Vector2(1280, 720)
	var opened := ds2.open_design("shape draft.lothaldesign")
	var doc := ds2.session.frame_document()
	out.append(TestResult.new("as the header says: the design's Save keeps the fitted frame, not the draft",
		bool(saved["ok"]) and bool(opened["ok"]) and doc != null and doc.name != "Quad I"
			and ds2.session.build(catalog).frame_mass_g() == base.frame_mass_g(), doc.name if doc != null else "no document"))
	ds2.free()

	DesignFile.dir = saved_dir
	_wipe()
	return out


static func _collect_buttons(node: Node, into: Array) -> void:
	if node is Button:
		into.append(node)
	for child in node.get_children():
		_collect_buttons(child, into)


static func _wipe() -> void:
	var d := DirAccess.open(SCRATCH)
	if d != null:
		for f in d.get_files():
			d.remove(f)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
