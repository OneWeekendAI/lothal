class_name FrameCutTab
extends VBoxContainer
## The frame sheet's Cut tab, "Ready to cut" (frame item 17). The plates as the cut sheet nests them with the weave arrow, a
## cutter picker, that cutter's rules against this frame one row each (pass, fail, or grey with the reason), the weave and
## edge-finishing notes with their sources, wires that cross a carbon edge (the protection checklist's own rows), and the export
## buttons. Every figure comes from `CutSuppliers` / `data/cut_suppliers.json`; nothing here estimates a price.
##
## The export buttons write into `export_directory` (user://exports in the app) and never open a folder or a file browser.

const PREVIEW_W := 300
const PREVIEW_H := 170
const EXPORT_DIRECTORY := "user://exports"
const EXPORTS := [["svg", "Cut sheet SVG"], ["dxf", "Cut file DXF"], ["step", "Solid STEP"], ["stl", "Assembly STL"]]

var ds: DesignSpace
var sheet: PartSheet
var preview: CutPreview
var picker: OptionButton
var summary: Label
var weave_notice_box: VBoxContainer
## Item 19: a printed, moulded or unknown-material frame has nothing to cut. The grey block says what is not calculated, `cut_text_label` says
## why there are no cutting files, and `cut_page` (everything a cut frame shows) is hidden.
var printed_block: PrintedFrameBlock
var cut_text_label: Label
var cut_page: VBoxContainer
var rule_box: VBoxContainer
var finish_box: VBoxContainer
var wire_box: VBoxContainer
var export_status: Label
var export_buttons := {}
var export_directory := EXPORT_DIRECTORY
## The cutter shown when the frame is not drawn (so the choice cannot be saved on it).
var _local_supplier := ""
var rows: Array = []
## Test hook ("" in the app): a named way of being wrong, so the UI suite can prove each check catches it.
static var plant := ""


class CutPreview extends Control:
	## The plates laid out as the cut sheet nests them, scaled to fit, with the weave arrow. `arrow` keeps the drawn arrow's
	## end points (screen px) so a test can read its angle from what was drawn, not from the data.
	var document: AirframeDocument
	var arrow: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(PREVIEW_W, PREVIEW_H)
		name = "CutPreview"

	func set_document(d: AirframeDocument) -> void:
		document = d
		queue_redraw()

	func layout() -> Dictionary:
		if document == null:
			return {}
		var placed := FrameExport._placed_plates(document, FrameExport.LAYOUT_NEST)
		if placed.is_empty():
			return {}
		var b := FrameExport._bounds_of(placed)
		var span: Vector2 = (b[1] as Vector2) - (b[0] as Vector2)
		var room := size - Vector2(16, 34)
		var k := minf(room.x / maxf(span.x, 1.0), room.y / maxf(span.y, 1.0))
		return {"placed": placed, "lo": b[0], "k": k}

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), LothalTheme.PANEL_SUNKEN)
		arrow = []
		var lay := layout()
		if lay.is_empty():
			return
		var k: float = lay["k"]
		var lo: Vector2 = lay["lo"]
		var at := func(p: Vector2, off: Vector2) -> Vector2: return Vector2(8, 8) + (p + off - lo) * k
		for e in lay["placed"]:
			var off: Vector2 = e["offset"]
			var loops: Array = [AirframeDocument.plate_outline(e["plate"])]
			loops.append_array(AirframeDocument.plate_holes(e["plate"]))
			for loop in loops:
				var pts := PackedVector2Array()
				for p in loop:
					pts.append(at.call(p, off))
				if pts.size() >= 2:
					pts.append(pts[0])
					draw_polyline(pts, LothalTheme.TEXT_MAIN, 1.0)
		var ends := FrameExport.weave_arrow(document, Vector2.ZERO)
		if ends.is_empty():
			return
		var from := Vector2(12, size.y - 14)
		var dir: Vector2 = ((ends[1] as Vector2) - (ends[0] as Vector2)).normalized()
		var to := from + dir * 60.0
		arrow = [from, to]
		draw_line(from, to, LothalTheme.ACCENT, 2.0)
		for side in [0.45, -0.45]:
			draw_line(to, to + (-dir * 9.0).rotated(side), LothalTheme.ACCENT, 2.0)
		draw_string(get_theme_default_font(), to + Vector2(8, 4), "weave", HORIZONTAL_ALIGNMENT_LEFT, -1, LothalTheme.FONT_SIZE_SMALL, LothalTheme.ACCENT)

	## The drawn arrow's angle on screen, degrees (screen y is down, like the plan); NAN when none was drawn.
	func arrow_angle_deg() -> float:
		if arrow.size() != 2:
			return NAN
		var d: Vector2 = (arrow[1] as Vector2) - (arrow[0] as Vector2)
		return rad_to_deg(atan2(d.y, d.x))


func _init(p_ds: DesignSpace, p_sheet: PartSheet = null) -> void:
	ds = p_ds
	sheet = p_sheet
	name = "FrameCutTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	scroll.add_child(body)

	printed_block = PrintedFrameBlock.new(ds)
	printed_block.tab_id = "cut"
	body.add_child(printed_block)
	cut_text_label = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
	cut_text_label.name = "CutText"
	cut_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cut_text_label.custom_minimum_size = Vector2(80, 0)
	cut_text_label.visible = false
	body.add_child(cut_text_label)
	cut_page = VBoxContainer.new()
	cut_page.name = "CutPage"
	cut_page.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	body.add_child(cut_page)

	cut_page.add_child(SectionHeading.new("Ready to cut", "The plates as the cut sheet lays them out, checked against the cutter you pick.", false))
	# A flow, not a row: in a narrow window (1.5x zoom) the cutter column drops under the preview instead of forcing a sideways scroll.
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", LothalTheme.SPACE_4)
	top.add_theme_constant_override("v_separation", LothalTheme.SPACE_2)
	cut_page.add_child(top)
	preview = CutPreview.new()
	top.add_child(preview)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	top.add_child(side)
	side.add_child(Tpl.text("Cutter", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	picker = OptionButton.new()
	picker.name = "SupplierPicker"
	for id in CutSuppliers.ids():
		picker.add_item(str(CutSuppliers.supplier(id)["name"]))
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.item_selected.connect(func(i: int) -> void: choose_supplier(str(picker.get_item_metadata(i))))
	side.add_child(picker)
	summary = Tpl.text("", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	summary.name = "Summary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size = Vector2(80, 0)
	side.add_child(summary)
	weave_notice_box = VBoxContainer.new()
	weave_notice_box.name = "Weave"
	side.add_child(weave_notice_box)

	cut_page.add_child(SectionHeading.new("Cutter's rules", "Grey: the cutter's page gives no figure, so nothing is checked."))
	rule_box = VBoxContainer.new()
	rule_box.name = "Rules"
	rule_box.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	cut_page.add_child(rule_box)

	cut_page.add_child(SectionHeading.new("Edge finishing"))
	finish_box = VBoxContainer.new()
	finish_box.name = "Finishing"
	cut_page.add_child(finish_box)
	wire_box = VBoxContainer.new()
	wire_box.name = "Wires"
	cut_page.add_child(wire_box)

	cut_page.add_child(SectionHeading.new("Files", "Written to the exports folder; the folder is not opened."))
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", LothalTheme.SPACE_2)
	cut_page.add_child(buttons)
	for e in EXPORTS:
		var b := Button.new()
		b.text = str(e[1])
		b.name = "Export_%s" % str(e[0])
		var ext := str(e[0])
		b.pressed.connect(func() -> void: export_file(ext))
		buttons.add_child(b)
		export_buttons[ext] = b
	export_status = Tpl.text("", LothalTheme.FONT_SIZE_SMALL, LothalTheme.TEXT_MUTED)
	export_status.name = "ExportStatus"
	export_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	export_status.custom_minimum_size = Vector2(80, 0)
	cut_page.add_child(export_status)
	refresh()


func document() -> AirframeDocument:
	if ds == null or ds.session == null:
		return null
	return FrameTestReport.inputs_of(ds.session, ds._catalog).get("shape_doc")


## The cutter in use: the frame's saved choice, else the one picked on this tab, else the first listed.
func supplier_id() -> String:
	var d := document()
	if d != null and not d.cut_supplier_id.is_empty():
		return d.cut_supplier_id
	if not _local_supplier.is_empty():
		return _local_supplier
	return str(CutSuppliers.ids()[0]) if not CutSuppliers.ids().is_empty() else ""


## Picks the cutter. Saved on the frame (one undo step) when the frame is drawn; otherwise kept on this tab only.
func choose_supplier(id: String) -> void:
	if CutSuppliers.supplier(id).is_empty():
		return
	var d: AirframeDocument = ds.session.frame_document() if ds != null and ds.session != null else null
	_local_supplier = id
	if d != null and ds.session.frame_editable() and plant != "choice_not_saved":
		var dict: Dictionary = d.to_dictionary()
		dict["cut_supplier_id"] = id
		Ops.run("adopt_frame_document", OpCtx.for_session(ds.session, ds._catalog), {"frame": dict, "push_undo": true, "step": "choose the cutter"})
	refresh()


func refresh() -> void:
	var d := document()
	var info := PrintedFrame.of(d, AirframePanel.materials()) if d != null else {}
	var not_cut: bool = not info.is_empty() and str(info["process"]) != FrameMaterials.PROCESS_CUT and plant != "cut_files_for_printed"
	printed_block.render(d)
	cut_text_label.text = str(info["cut_text"]) if not_cut else ""
	cut_text_label.visible = not_cut and cut_text_label.text != ""
	cut_page.visible = not not_cut
	if not_cut:
		return
	preview.set_document(d)
	var sid := supplier_id()
	for i in picker.item_count:
		if str(picker.get_item_metadata(i)) == sid:
			picker.select(i)
	for box in [rule_box, weave_notice_box, finish_box, wire_box]:
		for c in (box as Node).get_children():
			c.queue_free()
			(box as Node).remove_child(c)
	rows = CutSuppliers.checks(d, sid) if d != null else []
	if d == null:
		summary.text = "No frame drawing to cut."
		return
	var n := CutSuppliers.counts(rows)
	var s := CutSuppliers.supplier(sid)
	summary.text = "%d pass, %d fail, %d not published. %s. Read %s." % [int(n[CutSuppliers.PASS]), int(n[CutSuppliers.FAIL]), int(n[CutSuppliers.GREY]),
		str(s.get("process", "")).capitalize().left(1) + str(s.get("process", "")).substr(1), str(s.get("read_on", ""))]
	for r in rows:
		rule_box.add_child(_rule_row(r))
	var wv := CutSuppliers.weave(d)
	var warn := CutSuppliers.weave_warning(d)
	if bool(wv["has_weave"]):
		weave_notice_box.add_child(Notice.new(Notice.Severity.WARNING if not warn.is_empty() else Notice.Severity.SUCCESS,
			("Arms at 45 deg to the weave" if not warn.is_empty() else "Arms run along the weave"),
			("%s %s %s Source: %s" % [warn, CutSuppliers.weave_strength_note(d), str(wv["text"]), str(wv["source_url"])]).strip_edges()))
	else:
		weave_notice_box.add_child(Notice.new(Notice.Severity.INFO, "No weave", str(wv["text"])))
	for f in CutSuppliers.finishing():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		var t := Tpl.text(str(f["text"]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size = Vector2(80, 0)
		t.tooltip_text = "%s  %s, read %s" % [str(f["quote"]), str(f["source_url"]), str(f["read_on"])]
		t.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(t)
		row.add_child(SourceTag.new(SourceTag.SOURCED))
		finish_box.add_child(row)
	_wire_rows()


func _rule_row(r: Dictionary) -> Control:
	var sev := Notice.Severity.SUCCESS
	match str(r["state"]):
		CutSuppliers.FAIL: sev = Notice.Severity.DANGER if plant != "fail_shown_as_pass" else Notice.Severity.SUCCESS
		CutSuppliers.GREY: sev = Notice.Severity.INFO
	var head := str(r["title"])
	var figs := str(r["value"])
	if not str(r["limit"]).is_empty():
		figs += " (limit %s)" % str(r["limit"])
	if not figs.strip_edges().is_empty():
		head += ": " + figs.strip_edges()
	elif str(r["state"]) == CutSuppliers.GREY:
		head += ": not published"
	var why := str(r["text"])
	if not str(r["url"]).is_empty():
		why += " Source: %s, read %s." % [str(r["url"]), str(r["read_on"])]
	var row := HBoxContainer.new()
	row.name = "Rule_%s" % str(r["id"])
	row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var n := Notice.new(sev, head, why)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	var tag := str(r["tag"])
	row.add_child(SourceTag.new({"derived": SourceTag.DERIVED, "read": SourceTag.SOURCED, "your setting": SourceTag.DERIVED}.get(tag, SourceTag.NOT_SOURCED)))
	row.set_meta("state", str(r["state"]))
	return row


## Wires that cross a carbon edge, from the protection checklist (frame item 13): the edges that most need finishing.
func _wire_rows() -> void:
	var rep := ElectronicsProtection.report(ds.session, ds._catalog) if ds != null and ds.session != null else {}
	var crossing := 0
	var checked := 0
	for r in rep.get("rows", []):
		if str(r.get("group", "")) != ElectronicsProtection.GROUP_WIRES or str(r.get("kind", "")) == ElectronicsProtection.KIND_ITEM:
			continue
		checked += 1
		if str(r["state"]) in [ElectronicsProtection.STATE_FAIL, ElectronicsProtection.STATE_LOOK]:
			crossing += 1
	var text := ("%d of %d motor leads cross a carbon edge on their way out: finish those edges first. The protection checklist beside the layout (Harness tab) shows where." % [crossing, checked]) \
		if crossing > 0 else ("No motor lead crosses a carbon edge (%d checked on the protection checklist)." % checked if checked > 0 else "No motor leads to check: the protection checklist has no drawn frame.")
	var l := Tpl.text(text, LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED)
	l.name = "WireLine"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(80, 0)
	wire_box.add_child(l)


## Writes one file and says where; never opens a folder. Returns the path written, "" on failure.
func export_file(ext: String) -> String:
	var d := document()
	if d == null:
		export_status.text = "No frame drawing to export."
		return ""
	if PrintedFrame.of(d, AirframePanel.materials())["process"] != FrameMaterials.PROCESS_CUT and plant != "cut_files_for_printed":
		export_status.text = "Nothing is cut for this frame."
		return ""
	DirAccess.make_dir_recursive_absolute(export_directory)
	var safe := d.name.validate_filename().replace(" ", "_")
	var path := "%s/%s%s.%s" % [export_directory, safe, "-cut" if ext == "svg" else "", ext]
	var layout := FrameExport.LAYOUT_ASSEMBLY if ext == "stl" else FrameExport.LAYOUT_NEST
	# Through the command layer's export_frame, the same write the agent's tool makes (no build: motor screws unpriced, as before).
	var ctx := OpCtx.for_session(null)
	ctx.frame_doc = d
	ctx.frame_persist = false
	if not Ops.run("export_frame", ctx, {"path": path, "layout": layout})["ok"]:
		export_status.text = "Could not write %s." % path
		return ""
	export_status.text = "Wrote %s" % ProjectSettings.globalize_path(path)
	return path


func on_shown() -> void:
	refresh()
