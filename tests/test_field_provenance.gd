class_name TestFieldProvenance
extends RefCounted
## One field, one tag. Every page that shows a named value asks SourceTag.field for its provenance, so the reference 5" build
## cannot say `sourced` on the Bench and `estimate` on the Sheet for the same arm length. The cross-page check collects what each
## page actually shows (the Sheet's figure strip, the four Airframe panels, the Print facts, the Bench table, the mass sheet)
## and compares tags for every field shown on more than one page; the named cases pin the rule itself.

const THE_END := "the field provenance checks ran to their last line"
const REFERENCE_FRAME := "frame_gep_mk5_o4_pro_wide"


## label family -> {page: tag}, as shown ("" is no tag).
static func _collect() -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var build := DesignSession.default_for_class("five_inch").build(catalog)
	var frame: Dictionary = build.frame
	var doc := AirframeDocument.from_catalog_frame(frame)
	var seen := {}
	var note := func(page: String, label: String, tag: String) -> void:
		var key := SourceTag.RECORD_FIELDS.get(label.strip_edges().to_lower(), label.strip_edges().to_lower()) as String
		if not seen.has(key):
			seen[key] = {}
		(seen[key] as Dictionary)[page] = tag

	# The Sheet's figure strip.
	var strip := PartSheetTabs._frame_strip(frame, SourceTag.truth(SourceTag.SOURCED, frame))
	for c in (strip as FigureStrip).cells():
		note.call("sheet", c["label"], c["tag"])
	strip.free()

	# The four Airframe panels (the drawer and the frame pages are the same classes over the same document).
	for panel_script in [StructureDetails, ArmsDetails, FastenersDetails, LayoutDetails]:
		var panel: AirframePanel = panel_script.new()
		panel.render(doc)
		# A panel outside the tree has no page to read back, so take each row as the page would hand it to FactTable.
		for row in panel.spec_rows:
			if panel_script == ArmsDetails and not (panel as ArmsDetails)._is_fact_key(str(row["key"])):
				continue
			var f := panel.fact(str(row["key"]))
			var shown := SourceTag.field(str(f["label"]), str(f["tag"]))
			note.call("panel", f["label"], "" if shown == SourceTag.UNTAGGED else SourceTag.normalize(str(f["tag"])))
		panel.free()

	# The Print facts, as FactTable shows them.
	for row in PrintedParts.for_build(build):
		for f in (row as Dictionary).get("facts", []):
			var shown := SourceTag.field(str(f["label"]), str(f["tag"]))
			note.call("print", f["label"], "" if shown == SourceTag.UNTAGGED else shown)

	# The Bench table.
	var bench := FrameBench.for_build(build)
	var instruments := FrameInstruments.new()
	instruments.render_build(bench, {})
	for row in FrameInstruments.ROWS:
		note.call("bench", row["label"], instruments.tag_of(row["key"]))
	instruments.free()
	return seen


static func run() -> Array:
	var out: Array = []
	var seen := _collect()

	# 1. Every field shown on more than one page wears the same tag on all of them.
	var multi := 0
	var disagree: Array[String] = []
	for key in seen:
		var pages: Dictionary = seen[key]
		if pages.size() < 2:
			continue
		multi += 1
		var first: String = pages.values()[0]
		for p in pages:
			if pages[p] != first:
				disagree.append("%s: %s" % [key, str(pages)])
				break
	out.append(TestResult.new("field provenance: the check really compared several shared fields", multi >= 1, "shared fields: %d" % multi))
	out.append(TestResult.new("field provenance: every field shown on more than one page has one tag", disagree.is_empty(), "; ".join(disagree)))

	# 2. The named cases.
	var arm := _all_tags(seen, "arm_length")
	out.append(TestResult.new("field provenance: arm length is an estimate on the Sheet, Arms and Bench (class-typical record)",
		arm.size() >= 3 and arm.all(func(t): return t == SourceTag.ESTIMATE), str(seen.get("arm_length"))))
	out.append(TestResult.new("field provenance: arm thickness is an estimate on Print, like the Sheet's arm section",
		str((seen["arm_thickness"] as Dictionary)["print"]) == SourceTag.ESTIMATE
		and str((seen["arm section at the hold"] as Dictionary)["sheet"]) == SourceTag.ESTIMATE, str(seen.get("arm_thickness"))))
	out.append(TestResult.new("field provenance: cheek thickness follows its guessed plate gap (estimate, not derived)",
		str((seen["cheek thickness, each side"] as Dictionary)["print"]) == SourceTag.ESTIMATE, str(seen.get("cheek thickness, each side"))))
	out.append(TestResult.new("field provenance: prop clearance follows the estimated arm length",
		str((seen["prop clearance"] as Dictionary)["bench"]) == SourceTag.ESTIMATE, str(seen.get("prop clearance"))))
	var untagged_ok := true
	var untagged_seen := ""
	for label in ["motors", "layout", "controllable", "plates", "plates modelled"]:
		if seen.has(label):
			for p in seen[label]:
				if str((seen[label] as Dictionary)[p]) != "":
					untagged_ok = false
					untagged_seen += "%s@%s " % [label, p]
	out.append(TestResult.new("field provenance: counts and choices of the design wear no tag", untagged_ok and seen.has("motors") and seen.has("plates"), untagged_seen))
	out.append(TestResult.new("field provenance: live readings wear no tag, before a run too",
		str((seen["rate now"] as Dictionary)["bench"]) == "" and str((seen["peak torque"] as Dictionary)["bench"]) == "", str(seen.get("rate now"))))

	# 3. The lookup itself, and FactTable honouring it whatever a caller declares.
	out.append(TestResult.new("field provenance: lookup says untagged for design facts and live readings",
		SourceTag.field("Motors", "estimate") == SourceTag.UNTAGGED and SourceTag.field("Rate now") == SourceTag.UNTAGGED
		and SourceTag.field("Pack mount", "derived") == SourceTag.UNTAGGED, ""))
	var table := FactTable.new()
	table.add_fact("Motors", "4", "", "estimate")
	table.add_fact("Peak torque", "—")
	var shown: Array = table.facts()
	out.append(TestResult.new("field provenance: a table drops a declared tag on a design fact and never calls a live reading not sourced",
		shown[0]["tag"] == "" and shown[1]["tag"] == "" and shown[1]["note"] == SourceTag.AFTER_A_RUN, str(shown)))
	table.free()

	# 4. The mass sheet's wire lines rest on class-typical gauge and an assumed jacket.
	var catalog := PartsCatalog.load_default()
	var build := DesignSession.default_for_class("five_inch").build(catalog)
	var wire_ok := true
	var wire_seen := ""
	for l in WeighSheet.model_lines(build):
		if l["id"] in ["main_lead", "motor_leads"]:
			wire_seen += "%s=%s " % [l["id"], l["source"]]
			wire_ok = wire_ok and l["source"] == SourceTag.ESTIMATE
	out.append(TestResult.new("field provenance: main lead and motor leads are estimates on the mass sheet", wire_ok and wire_seen != "", wire_seen))

	out.append(TestResult.new(THE_END, true, ""))
	return out


static func _all_tags(seen: Dictionary, key: String) -> Array:
	return (seen.get(key, {}) as Dictionary).values()
