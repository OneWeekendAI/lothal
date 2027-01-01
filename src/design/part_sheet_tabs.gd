class_name PartSheetTabs
extends RefCounted
## The tab registry of the Part sheet: which tabs a part category's sheet has, and the one place a
## tab id turns into the control that fills it. A category with no entry here has no sheet; the
## Parts drawer shows "Open sheet" only for a category this registry answers for.
##
## Tabs land one at a time as the old rooms are merged in (MERGE_TRACKER). Every category has the
## "sheet" tab (the fitted part's facts, the same rows the inspector shows), so no sheet is empty;
## the propeller "blade" (the blade designer's door and the blades drawn in the old Propulsion room),
## the frame also has "shape" (the plan editor, layouts, SVG/DXF import and the exports).

const SHEET := {"id": "sheet", "label": "Sheet"}
const POWER := {"id": "power", "label": "Power"}
const LOAD := {"id": "load", "label": "Under load"}
const CELLS := {"id": "cells", "label": "Cells"}
const MAP := {"id": "map", "label": "Battery map"}
const SHAPE := {"id": "shape", "label": "Shape"}
const NUMBERS := {"id": "numbers", "label": "Numbers"}
const ARMS := {"id": "arms", "label": "Arms"}
const TESTS := {"id": "tests", "label": "Tests"}
const HARDWARE := {"id": "hardware", "label": "Hardware"}
const VIBRATION := {"id": "vibration", "label": "Vibration"}
const LAYOUT := {"id": "layout", "label": "Layout"}
const BENCH := {"id": "bench", "label": "Bench"}
const HARNESS := {"id": "harness", "label": "Harness"}
const BOARD := {"id": "board", "label": "Board"}
const TUNE := {"id": "tune", "label": "Tune"}
const RATES := {"id": "rates", "label": "Rates"}
const PORTS := {"id": "ports", "label": "Ports"}
const FAILSAFE := {"id": "failsafe", "label": "Failsafe"}
const SPIN := {"id": "spin", "label": "Spin"}
const FIT := {"id": "fit", "label": "Fit"}
const UPTILT := {"id": "uptilt", "label": "Uptilt"}
const PAYLOAD := {"id": "payload", "label": "Payload"}
const LINK := {"id": "link", "label": "Link"}
const PRINT := {"id": "print", "label": "Print"}
const CONFIGSHEET := {"id": "configsheet", "label": "Config sheet"}
const BLADE := {"id": "blade", "label": "Blade"}
const CUT := {"id": "cut", "label": "Cut"}
const BUILD := {"id": "build", "label": "Build"}
const RULES := {"id": "rules", "label": "Rules"}

## Category -> tab list, in tab order. Frame is a category of the sheet though not of the shelf.
const TABS := {
	"frame": [SHEET, SHAPE, NUMBERS, ARMS, TESTS, VIBRATION, HARDWARE, LAYOUT, FIT, PRINT, CUT, BUILD, RULES, BENCH],
	"battery": [SHEET, POWER, LOAD, CELLS, MAP, TESTS, PRINT],
	"motor": [SHEET, BENCH, SPIN],
	"propeller": [SHEET, BLADE],
	"guard": [SHEET, PRINT],
	"mount": [SHEET],
	"flight_controller": [SHEET, BOARD, TUNE, RATES, PORTS, FAILSAFE, CONFIGSHEET],
	"esc": [SHEET, BENCH, HARNESS],
	"receiver": [SHEET, LINK],
	"buzzer": [SHEET, LINK],
	"gps": [SHEET, LINK, PRINT],
	"camera": [SHEET, UPTILT, PAYLOAD, PRINT],
	"vtx": [SHEET, PAYLOAD],
	"antenna": [SHEET, LINK, PRINT],
}


## The categories the Parts drawer opens a sheet for (the shelf's ten, and the frame).
const SHELF_CATEGORIES_WITH_SHEET := ["frame", "battery", "motor", "mount", "propeller", "guard", "flight_controller", "esc", "receiver", "buzzer", "gps", "camera", "vtx", "antenna"]


## The tabs of `category`'s sheet ([{id, label}]); empty for a category without one.
static func for_category(category: String) -> Array:
	return (TABS.get(category, []) as Array).duplicate()


## The categories that have a sheet.
static func categories() -> Array:
	return TABS.keys()


## The part category a picked address belongs to ("" when none): frame/... is the frame; part/<slot>/...
## is the first category of that slot.
static func category_of_address(address: String) -> String:
	var p := address.split("/")
	if p.size() < 2:
		return ""
	if p[0] == "frame":
		return "frame"
	if p[0] == "part" and PartFacts.SLOT_CATEGORIES.has(p[1]):
		return String((PartFacts.SLOT_CATEGORIES[p[1]] as Array)[0])
	return ""


## The control for one tab. `ds` is the DesignSpace the sheet is open over (its session and catalog
## are what every tab reads and edits). A tab id the category does not have returns null.
static func build(category: String, tab_id: String, ds: DesignSpace, sheet: PartSheet) -> Control:
	var has := false
	for t in for_category(category):
		if String(t["id"]) == tab_id:
			has = true
	if not has:
		return null
	match tab_id:
		"sheet":
			return _facts_tab(category, ds)
		"power":
			return PackPowerView.new(ds)
		"load":
			return PackLoadView.new(ds)
		"cells":
			return PackCellsView.new(ds)
		"map":
			return PackMapView.new(ds)
		"shape":
			return FrameShapeTab.new(ds, sheet)
		"blade":
			return PropBladeTab.new(ds, sheet)
		"bench":
			return BenchTab.new(ds, {"motor": "thrust", "esc": "esc", "frame": "frame"}[category])
		"board", "tune", "rates", "ports", "failsafe", "spin", "configsheet":
			return ConfigTab.new(ds, tab_id)
		"print":
			return PrintTab.new(ds, sheet, category)
		"fit", "uptilt", "payload", "link":
			return FitTab.new(ds, tab_id)
		"harness":
			return HarnessTab.new(ds)
		"numbers", "arms", "hardware", "layout":
			return FrameFiguresTab.new(ds, tab_id)
		"tests":
			if category == "battery":
				return PackTestsTab.new(ds, sheet)
			return FrameTestsTab.new(ds, sheet)
		"vibration":
			return FrameVibrationTab.new(ds, sheet)
		"cut":
			return FrameCutTab.new(ds, sheet)
		"build":
			return FrameBuildTab.new(ds, sheet)
		"rules":
			return FrameRulesTab.new(ds, sheet)
	return null


## The window the Sheet's "Where this comes from" column scrolls in.
const FACTS_SCROLLBAR_W := 8
const FACTS_RIGHT_W := 520 + FACTS_SCROLLBAR_W + 12 + FACTS_SCROLLBAR_W
const FACTS_RIGHT_H := 560

## A web address written without its scheme: "geprc.com/product/x/", "iflight-rc.eu/en/products/y".
static var _bare_address := _compile("^[a-z0-9-]+(?:\\.[a-z0-9-]+)*\\.[a-z]{2,}/")


static func _compile(pattern: String) -> RegEx:
	var rx := RegEx.new()
	rx.compile(pattern)
	return rx


## The fitted part's facts (T4 + T5): the name and mass as a fact table with a source tag that reflects the part record's real
## provenance, then the sourcing prose as a document with its links collapsed into a Sources list. The mount sheet's rows are
## facts too. Nothing here is a colon-string or a paragraph wider than the measure.
static func _facts_tab(category: String, ds: DesignSpace) -> Control:
	# Two columns where the sheet is wide enough (the facts left, where they come from right), one stacked column where it is not:
	# a flow container wraps the second block under the first by itself, so no width is tested here.
	var flow := HFlowContainer.new()
	flow.name = "FactsTab"
	flow.add_theme_constant_override("h_separation", LothalTheme.SPACE_8)
	flow.add_theme_constant_override("v_separation", LothalTheme.SPACE_4)
	var box := VBoxContainer.new()
	box.name = "FactsLeft"
	box.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	flow.add_child(box)
	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_4)
	box.add_child(top_gap)
	var part_id := String(ds.session.selection.get(category, ""))
	var part: Dictionary = ds._catalog.get_part(part_id)
	var tag := SourceTag.truth(SourceTag.SOURCED, part)
	# A pack's mass wears its battery card's tag, not a reading of the record's source line.
	if category == "battery" and not part.is_empty():
		var card := BatteryCard.for_pack(part)
		for f in card.table.facts():
			if String(f["label"]) == "Mass":
				tag = String(f["tag"])
		card.free()
	var table := FactTable.new()
	var mass_table: FactTable = null
	if category == "frame" and not part.is_empty():
		box.add_child(_frame_strip(part, tag, ds))
	if not part.is_empty():
		var cat: Dictionary = part.get("catalog", {})
		table.add_fact("Part", RowFacts.display_name(String(part.get("name", part_id))), "", "", "", true)
		if category == "frame" and String(cat.get("material", "")) != "":
			table.add_fact("Material", String(cat["material"]), "", "", "", true)
	if part.has("mass_g") and category != "frame":
		if category == "mount":
			# A grommet set weighs milligrams, so a one-decimal mass would read 0.0 g.
			table.add_fact("Mass per motor", "%.4f" % float(part.get("mass_g", 0.0)), "g", tag)
		elif category == "battery":
			# Its own table: the battery card states the mass too, so this row leaves while the card is open.
			mass_table = FactTable.new()
			mass_table.name = "SheetMassTable"
			mass_table.add_fact("Mass", "%.1f" % float(part.get("mass_g", 0.0)), "g", tag)
		else:
			table.add_fact("Mass", "%.1f" % float(part.get("mass_g", 0.0)), "g", tag)
	if category == "mount":
		# The Lab's own mount sheet (MotorDetails.mount_row_text): hardness, area and count are what the vibration model reads, the
		# frequency is its answer on THIS build, and damping is the labelled band (no vendor publishes one).
		var b := ds.session.build(ds._catalog)
		table.add_fact("Grommets per motor", str(int((part.get("specs", {}) as Dictionary).get("grommets_per_motor", 0))), "", tag)
		for r in MotorDetails.MOUNT_ROWS:
			var f := RowFacts.split(MotorDetails.mount_row_text(String(r["key"]), part, b))
			table.add_fact(String(r["label"]), str(f["value"]), str(f["unit"]), str(f["tag"]), str(f["note"]), str(f["value"]).length() > 11)
	box.add_child(table)
	if mass_table != null:
		box.add_child(mass_table)
	if category == "frame" and not part.is_empty():
		box.add_child(_material_card_row(part))
	if category == "battery" and not part.is_empty():
		var card_row := _battery_card_row(part, ds)
		var temp := PackTempBlock.new(ds)
		# An open card is closed and opened again, so it is worked at the temperature just picked.
		temp.picked.connect(func() -> void:
			var link := card_row.get_node("BatteryCardLink") as Button
			if card_row.get_node_or_null("BatteryWindow") != null:
				link.pressed.emit()
				link.pressed.emit())
		box.add_child(temp)
		box.add_child(card_row)
	# The plain source text when the record has one; else the original filtered of maintainer notes (PartFacts.shown_source).
	var source := PartFacts.shown_source(part)
	if source != "":
		var doc := DocSection.new("Where this comes from")
		var split := split_links(source)
		var links: Array = split["links"]
		var sentences: Array[String] = []
		for sentence in String(split["text"]).split(". "):
			var text := sentence.strip_edges()
			if text == "":
				continue
			var words: Array = []
			for w in text.split(" "):
				var bare := String(w).trim_prefix("(")
				if bare.begins_with("http") or _bare_address.search(bare) != null:
					links.append(bare.trim_suffix(",").trim_suffix(";").trim_suffix(")").trim_suffix(","))
				else:
					words.append(w)
			var clean := RowFacts.lower_caps(" ".join(words).strip_edges())
			clean = clean.substr(0, 1).to_upper() + clean.substr(1)
			if clean != "":
				sentences.append(clean if clean.ends_with(".") else clean + ".")
		if not sentences.is_empty():
			# The first three sentences say what the part is and which numbers are estimates; the rest opens on request.
			doc.add_prose(" ".join(sentences), 3)
		doc.add_sources(links)
		var right := VBoxContainer.new()
		right.name = "FactsRight"
		var right_gap := Control.new()
		right_gap.custom_minimum_size = Vector2(0, LothalTheme.SPACE_4)
		right.add_child(right_gap)
		# The scrollbar (opened text only) sits in its own strip to the right of the text, never over it.
		var text_margin := MarginContainer.new()
		text_margin.name = "FactsRightMargin"
		text_margin.add_theme_constant_override("margin_right", FACTS_SCROLLBAR_W + LothalTheme.SPACE_3)
		text_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_margin.add_child(doc)
		right.add_child(text_margin)
		# An opened text must not push its Sources list off the page: the column scrolls inside its own window.
		var right_scroll := ScrollContainer.new()
		right_scroll.name = "FactsRightScroll"
		right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		right_scroll.custom_minimum_size = Vector2(FACTS_RIGHT_W, FACTS_RIGHT_H)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_scroll.add_child(right)
		right_scroll.get_v_scroll_bar().custom_minimum_size = Vector2(float(FACTS_SCROLLBAR_W), 0.0)
		flow.add_child(right_scroll)
	return flow


## A source text's addresses, taken out of its sentences. A bracket holding an address, "(URL, opened 2026-12-30)", goes
## whole, so nothing is left hanging from it. Returns {text, links}.
static var _linked_bracket := _compile("\\s*\\([^()]*?((?:https?://|www\\.)[^\\s,;()]+|[a-z0-9-]+(?:\\.[a-z0-9-]+)*\\.[a-z]{2,}/[^\\s,;()]*)[^()]*\\)")


static func split_links(source: String) -> Dictionary:
	var links: Array = []
	for m in _linked_bracket.search_all(source):
		links.append(m.get_string(1))
	return {"text": _linked_bracket.sub(source, "", true), "links": links}


## The Material row's door: a link under the table that opens the material card (every strength, where it came from, and what
## is not sourced) in place and closes it again. The card is built on first open.
const MATERIAL_CARD_W := 620
const MATERIAL_CARD_H := 300
## Clear space kept under the card window, inside the page panel.
const MATERIAL_CARD_BOTTOM := 56
## Clear space kept under the card window when the room is measured to the clipping body, not the viewport.
const MATERIAL_CARD_PAD := 8

static func _material_card_row(part: Dictionary) -> Control:
	var material_id := FittedFrame.arm_document(part).material_id
	return _card_row("Material", "Material card", func() -> Control: return MaterialCard.new(material_id, null, part))


static func _battery_card_row(part: Dictionary, ds: DesignSpace) -> Control:
	# No name on the card: the sheet's own title already says it.
	return _card_row("Battery", "Battery card", func() -> Control: return BatteryCard.for_pack(part, false, ds.session.pack_temp_c()),
		"BatteryCard", true)


## A link that opens a card in its own scrolling window under the table, and closes it again.
## `alone` hides the sheet's right column while the card is open: the battery card carries its own sources, and the column
## wrapped under the card made the page taller than the window.
static func _card_row(prefix: String, title: String, make: Callable, link_name := "", alone := false) -> Control:
	var holder := VBoxContainer.new()
	holder.name = prefix + "Row"
	holder.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var link := Tpl.link_button(title + " ▸")
	link.name = (link_name if link_name != "" else prefix + "Card") + "Link"
	link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.add_child(link)
	# The Sheet tab does not scroll and the card is longer than the room under the table, so the card scrolls inside its own window.
	var state := {"window": null}
	link.pressed.connect(func() -> void:
		var mass := holder.get_parent().get_node_or_null("SheetMassTable") as Control if alone else null
		if mass != null:
			mass.visible = state["window"] != null
		var right: Control = holder.get_parent().get_parent().find_child("FactsRightScroll", false, false) if alone else null
		if right != null:
			right.visible = state["window"] != null
		if state["window"] == null:
			var window := ScrollContainer.new()
			window.name = prefix + "Window"
			window.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			window.custom_minimum_size = Vector2(MATERIAL_CARD_W, MATERIAL_CARD_H)
			var card: Control = make.call()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			window.add_child(card)
			holder.add_child(window)
			# The card takes the rest of the page's height, from where it starts to the bottom of the panel, and scrolls inside that.
			_fit_card_height.call_deferred(window)
			state["window"] = window
			link.text = title + " ▾"
		else:
			var old := state["window"] as Node
			holder.remove_child(old)
			old.queue_free()
			state["window"] = null
			link.text = title + " ▸")
	return holder


## The height the card window asks for: all the room from where it starts to `limit_y`, less `reserve`, never less than the floor.
## `limit_y` is the bottom of the area that clips the card (the sheet's body), or the viewport's bottom where nothing clips it.
static func card_height(limit_y: float, top_y: float, reserve := MATERIAL_CARD_BOTTOM) -> float:
	return maxf(MATERIAL_CARD_H, limit_y - top_y - reserve)


## Where the window should end so no row is cut in half at the top of the scroll: the lowest row edge that fits in `room`, or
## the whole content when it all fits (no empty space under a short card). `bottoms` are row bottom edges from the window's top.
static func snap_height(bottoms: Array, room: float, content: float) -> float:
	if content <= room:
		return content
	var best := 0.0
	for b in bottoms:
		if float(b) <= room and float(b) > best:
			best = float(b)
	return best if best > 0.0 else room


## The bottom edge (global y) of whatever clips the card: the nearest ancestor that clips its contents (the sheet's body), else the
## viewport's bottom.
static func _limit_y(w: Control) -> float:
	var n := w.get_parent()
	while n != null:
		if n is Control and (n as Control).clip_contents:
			return (n as Control).global_position.y + (n as Control).size.y
		n = n.get_parent()
	return w.get_viewport_rect().size.y


## Fits the window to the room under it, and keeps fitting: a resize of the window (the clipping body's `resized`) lays the card out
## again, so the window never ends past the page and never leaves a gap after the page grows.
static func _fit_card_height(window) -> void:
	if not is_instance_valid(window) or not (window as Node).is_inside_tree():
		return
	var w := window as ScrollContainer
	if not w.has_meta("fit_hooked"):
		w.set_meta("fit_hooked", true)
		var n := w.get_parent()
		while n != null:
			if n is Control and (n as Control).clip_contents:
				(n as Control).resized.connect(func() -> void: _refit.call_deferred(w))
				break
			n = n.get_parent()
	await _lay_out(w)


static func _refit(w) -> void:
	# Only a resize the card did not cause lays it out again: the card's own height change resizes the clipping body, and
	# answering that with another layout fed itself until the message queue ran out of memory.
	if is_instance_valid(w) and not w.get_meta("fit_busy", false) and absf(_limit_y(w) - float(w.get_meta("fit_limit_y", -1.0))) > 0.5:
		_lay_out(w)


static func _lay_out(w: ScrollContainer) -> void:
	w.set_meta("fit_busy", true)
	w.custom_minimum_size = Vector2(MATERIAL_CARD_W, card_height(_limit_y(w), w.global_position.y, MATERIAL_CARD_PAD))
	# The card's rows are laid out a frame later; then end the window on a row edge.
	await w.get_tree().process_frame
	await w.get_tree().process_frame
	if not is_instance_valid(w) or not w.is_inside_tree() or w.get_child_count() == 0:
		if is_instance_valid(w):
			w.set_meta("fit_busy", false)
		return
	var card := w.get_child(0) as Control
	var room := card_height(_limit_y(w), w.global_position.y, MATERIAL_CARD_PAD)
	var bottoms: Array = []
	for holder in card.find_children("MaterialTable", "", true, false) + card.find_children("MaterialNotes", "", true, false) \
			+ card.find_children("CardTable", "", true, false):
		for row in holder.get_children():
			if row is Control and (row as Control).visible:
				bottoms.append((row as Control).global_position.y + (row as Control).size.y - w.global_position.y)
	# The battery card's notes are long, so its window may end after any one paragraph, not only after the whole block.
	for doc in card.find_children("CardNotes", "", true, false):
		for l in (doc as DocSection).paragraphs:
			bottoms.append(l.global_position.y + l.size.y - w.global_position.y)
	if card is BatteryCard:
		for l in (card as BatteryCard).link_rows:
			bottoms.append(l.global_position.y + l.size.y - w.global_position.y)
	# Headings stand between tables: a row edge is also the bottom of each heading.
	for c in card.get_children():
		if c is SectionHeading or (c is Label and card is BatteryCard):
			bottoms.append((c as Control).global_position.y + (c as Control).size.y - w.global_position.y)
	w.custom_minimum_size = Vector2(MATERIAL_CARD_W, snap_height(bottoms, room, card.size.y))
	await w.get_tree().process_frame
	if is_instance_valid(w):
		w.set_meta("fit_limit_y", _limit_y(w))
		w.set_meta("fit_busy", false)


## The tube a frame's arm record names at the root: {label, value} ("Arm tube, outer diameter × wall", "30.0 × 1.5"), or {} when
## the record holds no tube (a plate arm, or no arm record at all).
static func tube_figure(model: Dictionary) -> Dictionary:
	if not ArmSection.is_set(model) or not ArmSection.problems(model).is_empty():
		return {}
	var sec: Dictionary = ArmSection.segments_of(model)[0]["section"]
	match String(sec.get("kind", "")):
		ArmSection.KIND_ROUND:
			return {"label": "Arm tube, outer diameter × wall", "value": "%.1f × %.1f" % [float(sec["od_mm"]), float(sec["wall_mm"])]}
		ArmSection.KIND_RECT:
			return {"label": "Arm tube, width × height × wall", "value": "%.1f × %.1f × %.1f" % [float(sec["width_mm"]), float(sec["height_mm"]), float(sec["wall_mm"])]}
	return {}


## The frame's key facts as a FigureStrip: mass, arm length, arm section, plates. The geometry is the catalogue frame's generated
## preset, so the arm figures are as good as that preset's inputs (an assumed arm width makes the section an estimate).
static func _frame_strip(part: Dictionary, mass_tag: String, ds: DesignSpace = null) -> Control:
	var doc := FittedFrame.arm_document(part)
	var beam := ArmStrength.beam_of(doc, AirframePanel.materials())
	var guessed := false
	for plate in doc.plates:
		if bool((plate as Dictionary).get(AirframeDocument.PLATE_WIDTH_ASSUMED, false)):
			guessed = true
	var arm_tag := SourceTag.field("Arm length", SourceTag.DERIVED, part)
	# The mass is the one that FLIES (the drone view's and the part card's): the catalogue figure with the design's edits on
	# it. When an edit moved it, the catalogue's own figure is shown beside it under its own name.
	var catalogue_g := float(part.get("mass_g", 0.0))
	var flown_g := catalogue_g
	if ds != null:
		var flown_build := ds.session.build(ds._catalog)
		if flown_build != null and String(flown_build.frame.get("part_id", "")) == String(part.get("part_id", "")):
			flown_g = float(flown_build.frame.get("mass_g", catalogue_g))
	var figures: Array = [{"label": "Mass", "value": "%.0f" % flown_g, "unit": "g", "tag": mass_tag}]
	if absf(flown_g - catalogue_g) >= 0.5:
		figures.append({"label": "Catalogue mass", "value": "%.0f" % catalogue_g, "unit": "g", "tag": mass_tag})
	var model: Dictionary = part.get("arm_model", {})
	var tube := tube_figure(model)
	if not tube.is_empty():
		# A tube-arm frame's arms are tubes: show the tube from the frame's record, not the flat bar its generated plates make.
		figures.append({"label": "Arm length", "value": "%.0f" % float((part.get("specs", {}) as Dictionary).get("arm_mm", ArmSection.length_mm(model))), "unit": "mm", "tag": arm_tag})
		var tier_tag := SourceTag.ESTIMATE if ArmSection.owner_tier(model) == "estimated" else SourceTag.SOURCED
		figures.append({"label": tube["label"], "value": tube["value"], "unit": "mm", "tag": SourceTag.truth(tier_tag)})
	elif beam != null:
		figures.append({"label": "Arm length", "value": "%.0f" % float((part.get("specs", {}) as Dictionary).get("arm_mm", beam.length_m * 1000.0)), "unit": "mm", "tag": arm_tag})
		figures.append({"label": "Arm section at the hold", "value": "%.1f × %.1f" % [beam.width_at(0.0) * 1000.0, beam.thickness_m * 1000.0],
			"unit": "mm", "tag": SourceTag.truth(SourceTag.DERIVED, {}, [arm_tag, SourceTag.ESTIMATE if guessed else SourceTag.DERIVED])})
	else:
		figures.append({"label": "Arm length", "value": "%.0f" % float((part.get("specs", {}) as Dictionary).get("arm_mm", 0.0)),
			"unit": "mm", "tag": arm_tag})
	figures.append({"label": "Plates", "value": str(doc.plates.size()), "unit": "", "tag": SourceTag.DERIVED})
	var strip := FigureStrip.new()
	strip.name = "FrameStrip"
	strip.set_figures(figures)
	return strip
