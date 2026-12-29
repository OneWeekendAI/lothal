class_name TestFrameFigures
extends RefCounted
## M4 (MERGE_TRACKER): the frame sheet's reading tabs (Numbers, Arms, Hardware, Layout) carry the Setup
## pages' figures. Checked three ways: each tab's text equals what the same panel class says for the
## same document built on its own (the Setup page's text), the figures are not blank, and a frame
## edit made through the design moves them at once (the tab is live, not a snapshot).
##
## MUTATION: drop `ds.session.changed.connect(refresh)` in FrameFiguresTab and "an edit moves the
## figures" fails; render a different document than the design's and the equality checks fail.


static func run() -> Array:
	var out: Array = coaxial_frames()
	out.append_array(_tube_arm_frame_says_so())
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var doc := ds.session.frame_document()
	for tab_id in FrameFiguresTab.KINDS:
		var ok := ds.open_part_sheet("frame", tab_id)
		var tab := ds.part_sheet.tab(tab_id) as FrameFiguresTab if ok else null
		out.append(TestResult.new("the frame sheet has a %s tab" % tab_id, tab != null, ""))
		if tab == null:
			continue
		for k in tab.panels:
			var live: SpecPanel = tab.panels[k]
			var fresh: SpecPanel = _fresh(k)
			# The design's tab quotes the build's own frame mass (the Setup page has no build to read it from).
			if live is StructureDetails:
				(fresh as StructureDetails).flown_mass_g = (live as StructureDetails).flown_mass_g
			elif live is FastenersDetails:
				(fresh as FastenersDetails).flown_mass_g = (live as FastenersDetails).flown_mass_g
				# And the fitted motor's own screws, which the tab lists beside the frame's (0cb7777, item 8b): the fresh panel is told the
				# same motor, worked out here from the design, not read off the live panel. Added 2026-12-29.
				(fresh as FastenersDetails).motor_screws = HardwareStrength.motor_screw_spec(ds.session.build(catalog))
			if k == "straps":
				var build := ds.session.build(catalog)
				fresh.render_straps(doc, StrapsPads.figures(build, doc))
			else:
				# The doc the live tab reads: the design's own, except that the Arms tab of an UNEDITED design reads the
				# catalogue frame the aircraft flies (see FrameFiguresTab.document).
				fresh.render(tab.document() if k == "arms" else doc)
				if k == "arms":
					# The crash rows read the fitted build's mass (FRAME-100 C1): the fresh panel is fed the same build the live tab is.
					(fresh as ArmsDetails).render_tube(catalog.get_part(String(ds.session.selection.get("frame", ""))), ds.session.build(catalog))
			var diffs: Array = []
			var blank := 0
			for row in _rows(k):
				var key := String(row["key"])
				if live.row_text(key) != fresh.row_text(key):
					diffs.append(key)
				if live.row_text(key) in ["", "—"]:
					blank += 1
			out.append(TestResult.new("%s tab: every %s row reads the same as the Setup page's" % [tab_id, k],
				diffs.is_empty(), str(diffs)))
			out.append(TestResult.new("%s tab: the %s figures are not all blank" % [tab_id, k],
				blank < _rows(k).size(), "%d of %d blank" % [blank, _rows(k).size()]))
	# ONE ANSWER FOR ONE FRAME: the unedited design's Arms tab describes the arm the build flies, so its arm length is the
	# build's (110 mm for the catalogue 5 inch), not the shipped drawing's (86 mm), and its loaded-mode header agrees with
	# the bare-arm row's frame.
	ds.open_part_sheet("frame", "arms")
	var arms_tab := ds.part_sheet.tab("arms") as FrameFiguresTab
	var flown := ds.session.build(catalog)
	var arm_row := (arms_tab.panels["arms"] as ArmsDetails).row_text("arm_length")
	out.append(TestResult.new("an unedited design's Arms tab shows the arm the aircraft flies",
		arm_row.begins_with("%.0f mm" % (flown.arm_m * 1000.0)) and not arm_row.begins_with("86"),
		"%s vs build %.1f mm" % [arm_row, flown.arm_m * 1000.0]))
	# ONE FRAME OF TRUTH: the frame the Shape tab DRAWS (the shipped drawing the design opens on), the frame the
	# aircraft FLIES (the build) and the frame the Arms tab DESCRIBES are one arm, for an unedited build. Length is
	# centre to motor; the root width and the section are the catalogue's sourced 12 x 5 mm (UAVMODEL), which the drawing
	# was regenerated to carry (it used to be 22 mm wide at the root).
	var frame_part: Dictionary = catalog.get_part(String(ds.session.selection.get("frame", "")))
	var drawn_arm_mm := float(FittedFrame.drawn(doc)["arm_mm"])
	out.append(TestResult.new("one frame: the drawn arm, the flown arm and the Arms tab's arm are the same length",
		absf(drawn_arm_mm - flown.arm_m * 1000.0) < 0.01 and absf(drawn_arm_mm - float(frame_part["specs"]["arm_mm"])) < 0.01
		and arm_row.begins_with("%.0f mm" % drawn_arm_mm), "drawn %.3f flown %.3f row %s" % [drawn_arm_mm, flown.arm_m * 1000.0, arm_row]))
	var drawn_panel := ArmsDetails.new()
	drawn_panel.render(doc)
	var section_row := (arms_tab.panels["arms"] as ArmsDetails).row_text("section")
	# The section is read where the arm is HELD now (ArmClamp), not at its declared root, so the two arms (the catalogue's generated
	# one the Arms tab reads, and the shipped drawing's) are measured at the same point and the width there is each outline's
	# own. What they still share is the stock and that the arm is no narrower there than the catalogue's published root width.
	var tab_width := float(section_row.get_slice(" ×", 0))
	var drawn_width := float(drawn_panel.row_text("section").get_slice(" ×", 0))
	# Both read the shipped drawing now, so the section is the SAME row; it is the material the first slot leaves at the grip
	# (net width), narrower than the published 12 mm root width the outline alone gives (14.0 mm gross at the grip).
	out.append(TestResult.new("one frame: the Arms tab and the drawer read one arm: the same section at the grip (net of the slot), the same stock",
		drawn_panel.row_text("section") == section_row and section_row.contains("× 5.0 mm")
			and absf(tab_width - drawn_width) < 1.0e-9 and tab_width > 0.0 and tab_width < 14.0,
		"drawn '%s' tab '%s'" % [drawn_panel.row_text("section"), section_row]))
	# Two lengths, two names: centre to motor reads the same off either drawing, the beam's free length is its own row.
	out.append(TestResult.new("the drawing's arm reads centre to motor, and its free length is a separate row (the plate's edge on the diagonal is 35 mm out, so 110 - 35 = 75)",
		drawn_panel.row_text("arm_length").begins_with("%.0f mm" % drawn_arm_mm) and drawn_panel.row_text("free_length").begins_with("75 mm"),
		"'%s' / '%s'" % [drawn_panel.row_text("arm_length"), drawn_panel.row_text("free_length")]))
	drawn_panel.free()
	# The Shape tab's Details drawer and the Arms page are two views of one frame: every row equal while unedited, and
	# the drawer follows the canvas once it is edited.
	var page_rows := {}
	for row in ArmsDetails.SPEC_ROWS:
		page_rows[row["key"]] = (arms_tab.panels["arms"] as ArmsDetails).row_text(str(row["key"]))
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var drawer := shape.workbench.numbers
	drawer._stale = true
	drawer._render_tabs()
	var differ: Array = []
	for key in page_rows:
		if key not in ["crash_speed", "breaks_first", "arm_replaceable"] and drawer.arms.row_text(key) != page_rows[key]:
			differ.append("%s: '%s' vs '%s'" % [key, drawer.arms.row_text(key), page_rows[key]])
	out.append(TestResult.new("unedited: the Shape drawer's arm reads the same as the Arms page", differ.is_empty(), str(differ)))
	var canvas := AirframeDocument.from_dictionary(doc.to_dictionary())
	canvas.plates[0]["thickness_mm"] = AirframeDocument.plate_thickness_mm(canvas.plates[0]) + 1.0
	out.append(TestResult.new("edited: the Shape drawer's arm is the canvas's own", shape._arms_document(canvas) == canvas, ""))
	# Live: thicken a plate through the design; the mass from geometry moves.
	ds.open_part_sheet("frame", "numbers")
	var numbers := ds.part_sheet.tab("numbers") as FrameFiguresTab
	var structure := numbers.panels["structure"] as StructureDetails
	var before := structure.row_text("computed_mass")
	var verdict := ds.session.set_plate_thickness(0, 4.0 if AirframeDocument.plate_thickness_mm(doc.plates[0]) != 4.0 else 3.0)
	out.append(TestResult.new("the edit is accepted", bool(verdict.get("ok", false)), str(verdict)))
	out.append(TestResult.new("an edit moves the figures on the open tab", structure.row_text("computed_mass") != before,
		"%s -> %s" % [before, structure.row_text("computed_mass")]))
	ds.free()
	return out


## Screen test P7: the coaxial frames. An X8 has eight motors and the Layout tab said four; the published mass of an estimated
## frame was labelled "published by the vendor"; a tube-arm frame's Arms tab footnoted plate things (a 0/90 layup cut from
## the sheet, slots, an assumed arm width). Each is asserted on every coaxial frame in the catalogue, one result per frame.
static func coaxial_frames() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for id in ["frame_8in_cinelifter", "heavy_lift_frame_x8_1200", "heavy_lift_frame_x8_1200_tube"]:
		var frame := catalog.get_part(id)
		var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
		ds.size = Vector2(1280, 720)
		ds.session.set_part("frame", id)
		var want := 2 * int(MotorLayout.geometry_from_specs(frame["specs"]).count)
		var half := want >> 1
		ds.open_part_sheet("frame", "layout")
		var layout := (ds.part_sheet.tab("layout") as FrameFiguresTab).panels["layout"] as LayoutDetails
		var motors := layout.row_text("motors")
		out.append(TestResult.new("%s: the Layout tab counts all %d motors, half turning each way" % [id, want],
			motors.begins_with("%d  (%d CW, %d CCW)" % [want, half, half]), motors))
		ds.open_part_sheet("frame", "numbers")
		var structure := (ds.part_sheet.tab("numbers") as FrameFiguresTab).panels["structure"] as StructureDetails
		var published := structure.fact("published_mass")
		var card_says := PartFacts.part_confidence(frame)
		out.append(TestResult.new("%s: the vendor-mass row is not called published when the part card says %s" % [id, card_says],
			card_says == "published" or (str(published["label"]) != "Published by the vendor" and published["tag"] == SourceTag.ESTIMATE),
			"%s / %s" % [published["label"], published["tag"]]))
		if frame["specs"].has("arm_model") or frame.has("arm_model"):
			ds.open_part_sheet("frame", "arms")
			var arms := (ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails
			var notes := _all_text(arms)
			out.append(TestResult.new("%s: a tube frame's Arms tab carries no plate footnotes" % id,
				arms.tube_shown() and not notes.contains("0/90") and not notes.contains("cut from the sheet") and not notes.contains("slot"),
				notes.substr(0, 200)))
		ds.free()
	return out


static func _all_text(root: Node) -> String:
	var out := ""
	if root is Label:
		out += (root as Label).text + "\n"
	elif root is RichTextLabel:
		out += (root as RichTextLabel).get_parsed_text() + "\n"
	for c in root.get_children():
		if not (c is CanvasItem) or (c as CanvasItem).visible:
			out += _all_text(c)
	return out


static func _fresh(kind: String) -> SpecPanel:
	match kind:
		"structure": return StructureDetails.new()
		"arms": return ArmsDetails.new()
		"fasteners": return FastenersDetails.new()
		"straps": return StrapsDetails.new()
	return LayoutDetails.new()


static func _rows(kind: String) -> Array:
	match kind:
		"structure": return StructureDetails.SPEC_ROWS
		"arms": return ArmsDetails.SPEC_ROWS
		"fasteners": return FastenersDetails.SPEC_ROWS
		"straps": return StrapsDetails.SPEC_ROWS
	return LayoutDetails.SPEC_ROWS


## Screen test 2, item 4: the X8's tube arms were drawn and weighed as flat plates (3377 g of arms on Shape and Numbers, against
## about 830 g on the Sheet). The plan cannot draw a tube, so both pages say so plainly and give the tube's own figures; the mass
## shown is the one that flies. Through the real tabs.
static func _tube_arm_frame_says_so() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	var frame: Dictionary = catalog.get_part(String(ds.session.selection["frame"]))
	var flown := float(ds.session.build(catalog).frame["mass_g"])
	ds.open_part_sheet("frame", "shape")
	var drawer := (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.numbers
	var line := String(drawer._values["flies"].text)
	var mass := String(drawer._values["mass"].text)
	out.append(TestResult.new("X8 Shape: the frame mass is the one that flies, not the flat plates' (%.0f g)" % flown,
		mass == "%.0f g" % flown, mass))
	out.append(TestResult.new("X8 Shape: says the arms are tubes, with their own figures, and are drawn as flat plates here",
		line.contains("30.0 OD x 1.5 wall") and line.contains("g each") and line.contains("flat plates"), line))
	ds.open_part_sheet("frame", "numbers")
	var structure := (ds.part_sheet.tab("numbers") as FrameFiguresTab).panels["structure"] as StructureDetails
	var row := structure.row_text("computed_mass")
	out.append(TestResult.new("X8 Numbers: the plate mass is not offered as the frame's, and the tube's figures are",
		row.begins_with("—") and row.contains("tube") and row.contains("g each") and structure.row_text("flown_mass") == "%.0f g" % flown, row))
	out.append(TestResult.new("the tube arm text is the arm model's (122 g each for the carbon tube), not the plates' ~840 g",
		FittedFrame.tube_arm_text(frame).contains("122 g each"), FittedFrame.tube_arm_text(frame)))
	ds.free()
	return out
