class_name TestCutReadyUi
extends RefCounted
## Frame item 17, the screen: the frame sheet's Cut tab ("Ready to cut") on the stock 5", through the real Part sheet in the tree.
## Preview with the weave arrow (its angle read from what was drawn), the cutter picker (a synthetic item_selected), one rule row
## per check with fail / pass / grey marks and tags, the weave notice, the finishing notes with sources, the wire line from the
## protection checklist, and the four export buttons. The buttons are never pressed: the files are written by calling the
## tab's export function, headless only, into a temporary folder that is removed.
## Planted errors (FrameCutTab.plant, CutSuppliers.plant) must each turn a case red.

const PLANTS := ["tab:fail_shown_as_pass", "tab:choice_not_saved", "cut:weave_45", "cut:grey_web_passes", "cut:note_claims_45"]
const CASES := 9


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 800)
	tree.root.add_child(ds)
	ds.open_part_sheet("frame", "sheet")
	var sheet := ds.part_sheet
	sheet.show_tab("cut")
	await tree.process_frame
	await tree.process_frame
	var tab := sheet._built.get("cut") as FrameCutTab
	var ids: Array = PartSheetTabs.for_category("frame").map(func(t): return t["id"])
	out.append(_r("the frame sheet has a Cut tab (after Print) that builds a FrameCutTab", tab != null and ids.find("cut") == ids.find("print") + 1, ids))
	if tab == null:
		ds.queue_free()
		return out
	tab.preview.queue_redraw()
	await tree.process_frame
	await tree.process_frame
	out.append(_r("the preview draws the weave arrow at 0 deg (read from the drawn end points)", absf(tab.preview.arrow_angle_deg()) < 0.01, tab.preview.arrow_angle_deg()))
	var rule_rows := tab.rule_box.get_children()
	var holes: Control = tab.rule_box.get_node_or_null("Rule_routed_holes")
	var hole_notice: Notice = holes.get_child(0) as Notice if holes != null else null
	out.append(_r("DragonPlate first: 7 rule rows; the 16 unroutable holes are a red fail row",
		tab.supplier_id() == "dragonplate" and rule_rows.size() == 7 and hole_notice != null and hole_notice.severity == Notice.Severity.DANGER and hole_notice.summary.contains("16 smaller"),
		hole_notice.summary if hole_notice != null else str(rule_rows.size())))
	var web: Control = tab.rule_box.get_node_or_null("Rule_web")
	var web_ok: bool = web != null and (web.get_child(0) as Notice).severity == Notice.Severity.INFO and (web.get_child(1) as SourceTag).word == SourceTag.NOT_SOURCED
	out.append(_r("the minimum-web row is grey with a 'not sourced' tag", web_ok, ""))
	# Pick Rapid Protos with a synthetic selection.
	var rp := -1
	for i in tab.picker.item_count:
		if str(tab.picker.get_item_metadata(i)) == "rapid_protos":
			rp = i
	tab.picker.select(rp)
	tab.picker.item_selected.emit(rp)
	await tree.process_frame
	var saved: String = ds.session.frame_document().cut_supplier_id if ds.session.frame_document() != null else ""
	var clear: Control = tab.rule_box.get_node_or_null("Rule_clearance")
	out.append(_r("picking Rapid Protos saves it on the frame and its tolerance row passes",
		saved == "rapid_protos" and tab.supplier_id() == "rapid_protos" and clear != null and (clear.get_child(0) as Notice).severity == Notice.Severity.SUCCESS, saved))
	var wn: Notice = tab.weave_notice_box.get_child(0) as Notice if tab.weave_notice_box.get_child_count() > 0 else null
	out.append(_r("the weave notice warns that the arms run 45 deg to the weave", wn != null and wn.severity == Notice.Severity.WARNING and wn.why.contains("4 of 4 arms")
		and wn.why.contains("The strength map does NOT use 45-deg figures for these arms"), wn.why if wn != null else ""))
	var fin := tab.finish_box.get_children()
	var fin_ok := fin.size() == 4
	for f in fin:
		fin_ok = fin_ok and (f.get_child(1) as SourceTag).word == SourceTag.SOURCED and str((f.get_child(0) as Label).tooltip_text).contains("://")
	out.append(_r("four finishing notes, each tagged sourced with its address", fin_ok and str((fin[0].get_child(0) as Label).tooltip_text).contains("oscarliang.com"), fin.size()))
	var wire: Label = tab.wire_box.get_node_or_null("WireLine") as Label
	out.append(_r("the wire line comes from the protection checklist", wire != null and (wire.text.contains("motor lead") or wire.text.contains("protection checklist")), wire.text if wire != null else ""))
	# Exports: four buttons; files written by the function, headless only, into a temp folder.
	var wrote := []
	if DisplayServer.get_name() == "headless":
		var dir := OS.get_temp_dir().path_join("lothal-cut-ui-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		tab.export_directory = dir
		for ext in ["svg", "dxf", "step", "stl"]:
			var path := tab.export_file(ext)
			if path != "" and FileAccess.file_exists(path):
				var head := FileAccess.get_file_as_string(path).left(14)
				wrote.append(ext if (ext != "step" or head.begins_with("ISO-10303-21")) else "bad step")
				DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(dir)
	out.append(_r("four export buttons; headless, each writes its file (STEP is ISO 10303-21)",
		tab.export_buttons.size() == 4 and (wrote == ["svg", "dxf", "step", "stl"] or DisplayServer.get_name() != "headless"), wrote))
	ds.queue_free()
	await tree.process_frame
	return out


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FrameCutTab.plant = ""
	CutSuppliers.plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("cut ready ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("cut ready ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		if p.begins_with("tab:"):
			FrameCutTab.plant = p.substr(4)
		else:
			CutSuppliers.plant = p.substr(4)
		var got: Array = await cases(tree, catalog)
		FrameCutTab.plant = ""
		CutSuppliers.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(50))
		results.append(TestResult.new("cut ready ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
