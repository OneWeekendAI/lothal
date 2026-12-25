class_name TestShapeFlies
extends RefCounted
## A layout picked on the Shape tab's shelf is the frame that flies, and the design's own save keeps it. Before this file a
## Quad I clicked there was a workbench copy: the sim flew the X it replaced, and only the room's Save kept the drawing.
##
## MUTATIONS: FrameShapeTab: drop `workbench.layout_picked.connect(_on_layout_picked)` -> every flies/save case fails.
##   FittedFrame.edit_of: drop the arm angles -> the arm layout cases fail.

const SCRATCH := "user://test_shape_flies"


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
	var fitted: Dictionary = catalog.get_part(String(ds.session.selection["frame"]))

	# The shelf's own chip for Quad I, pressed.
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

	var quad_i := FrameLayouts.build("quad_plus")
	var b: Build = ds.session.build(catalog)
	var angles := Array(b.geometry.angles_deg).map(func(a): return snappedf(float(a), 0.01))
	out.append(TestResult.new("the flown arm layout is Quad I's (motors at 0/90/180/270 deg from the nose; the X flew 45/135/...)",
		angles == [0.0, 90.0, 180.0, 270.0], "%s (before %s)" % [angles, Array(base.geometry.angles_deg)]))
	var want_arm := FittedFrame.arm_of(quad_i)
	out.append(TestResult.new("the flown arm is Quad I's drawn arm (%.3f mm, got %.3f)" % [want_arm, b.arm_m * 1000.0],
		absf(b.arm_m * 1000.0 - want_arm) < 0.01, ""))
	var baseline := DesignSession.frame_baseline(fitted)
	var want_g: float = float(fitted["mass_g"]) + float(FittedFrame.drawn(quad_i)["mass_g"]) - float(baseline["mass_g"])
	out.append(TestResult.new("the flown frame mass is the fitted frame's plus Quad I's drawn difference (%.3f g, got %.3f)" % [want_g, b.frame_mass_g()],
		absf(b.frame_mass_g() - want_g) < 0.01, ""))
	var ib := b.mass_properties.inertia
	var i0 := base.mass_properties.inertia
	out.append(TestResult.new("the inertia is the new frame's, not the old one's",
		absf(ib.x.x - i0.x.x) > 1.0e-9 or absf(ib.z.z - i0.z.z) > 1.0e-9, "%s vs %s" % [ib, i0]))
	# The same inertia an independent session gets adopting the same drawing through the op seam.
	var other := DesignSession.default_for_class("five_inch")
	var doc := AirframeDocument.from_dictionary(quad_i.to_dictionary())
	doc.id = other.frame_document().id
	other.adopt_frame_document(doc.to_dictionary())
	var io := other.build(catalog).mass_properties.inertia
	out.append(TestResult.new("the inertia matches Quad I adopted straight into a session", io.is_equal_approx(ib), "%s vs %s" % [io, ib]))
	out.append(TestResult.new("the header says the edits fly", wb.status_text().contains("frame on the drone"), wb.status_text()))

	# The design's own save, then a fresh Design Space opens it.
	var saved := ds.save_design("shape quad i")
	out.append(TestResult.new("the design saves", bool(saved["ok"]), str(saved)))
	var flown_g := b.frame_mass_g()
	ds.free()
	var ds2 := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds2.size = Vector2(1280, 720)
	var opened := ds2.open_design("shape quad i.lothaldesign")
	var b2: Build = ds2.session.build(catalog)
	var angles2 := Array(b2.geometry.angles_deg).map(func(a): return snappedf(float(a), 0.01))
	out.append(TestResult.new("reopened, it is still Quad I: drawing name and four motors",
		bool(opened["ok"]) and ds2.session.frame_document() != null and ds2.session.frame_document().name == quad_i.name
			and ds2.session.frame_document().motors.size() == 4, str(opened.get("reason", ""))))
	out.append(TestResult.new("reopened, the flown arm layout and mass are Quad I's",
		angles2 == [0.0, 90.0, 180.0, 270.0] and absf(b2.frame_mass_g() - flown_g) < 1.0e-6, "%s %.4f vs %.4f" % [angles2, b2.frame_mass_g(), flown_g]))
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
