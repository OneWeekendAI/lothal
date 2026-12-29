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
	out.append_array(_display_field())
	out.append_array(_plain_sentences())
	out.append_array(_scan_every_frame())
	out.append_array(_every_other_category())
	out.append_array(_drawer_checks_count())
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
	var all_text := "|".join(texts_of(tab))
	out.append(TestResult.new("tube frame Sheet: web addresses are listed under Sources, in a column that scrolls",
		all_text.contains("Sources") and all_text.contains("freeflysystems.com/alta-x/specs") and tab.find_child("FactsRightScroll", true, false) != null, all_text.substr(all_text.length() - 120)))
	# The long source text opens on request: three sentences first, Show all for the rest, and the scrollbar has its own strip.
	var show_all := false
	for b in tab.find_children("*", "Button", true, false):
		if (b as Button).text == "Show all":
			show_all = true
	var doc_node := tab.find_child("FactsRightMargin", true, false)
	var doc_labels: Array = doc_node.find_children("*", "Label", true, false) if doc_node != null else []
	var lead_text := ""
	for l in doc_labels:
		if (l as Label).text.length() > 60:
			lead_text = (l as Label).text
			break
	out.append(TestResult.new("tube frame Sheet: 'Where this comes from' shows a short lead with Show all, the Sources list visible, scrollbar clear of the text",
		show_all and doc_node != null and lead_text.length() > 0 and lead_text.length() < 700 and "|".join(texts_of(tab)).contains("Sources")
		and (doc_node as MarginContainer).get_theme_constant("margin_right") >= PartSheetTabs.FACTS_SCROLLBAR_W, "lead %d chars, show_all %s" % [lead_text.length(), show_all]))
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


## What a person must never read on a frame page: a maintainer's note. Each pattern is a regex (case-insensitive).
const FORBIDDEN := {
	"section sign": "§",
	"not fetched": "not fetched",
	"ticket code": "\\b[A-Z]{2,6}-\\d+\\b",
	"ticket in brackets": "\\([A-Z]\\d+(?:\\.\\d+)?,|\\([A-Z]\\d\\.\\d\\)",
	"file name": "\\.(?:json|md|gd|py|tscn|uid|csv)\\b",
	"section number": "\\bsection \\d",
	"row used for data": "\\brows?\\b",
	"absent by construction": "by construction",
	"build constant": "\\bBuild\\.[a-z_]+",
	"held-out": "held[- ]out",
	"oracle": "\\boracle\\b",
	"garbled": "garbled",
	"this file": "\\b(?:this|the) file\\b",
	"unmoved": "unmoved",
	"see schema": "\\bsee _?schema",
	"promotion ticket": "\\bSR\\d\\b",
	"phase code": "\\bP\\d+[a-z]?\\b",
	"build machine": "build machine",
	"this session": "this session",
	"code quotes": "`",
}
const FRAME_TABS := ["sheet", "shape", "numbers", "arms", "hardware", "layout", "fit", "print", "bench"]


## The first forbidden thing in `text`, or "".
static func leak_in(text: String) -> String:
	if Tpl.leaks_internals(text):
		return "internal identifier"
	for name in FORBIDDEN:
		var rx := RegEx.new()
		rx.compile("(?i)" + String(FORBIDDEN[name]) if name != "ticket code" and name != "ticket in brackets" else String(FORBIDDEN[name]))
		var m := rx.search(text)
		if m != null:
			return "%s: \"%s\"" % [name, m.get_string()]
	return ""


static func _numbers(text: String) -> Array[String]:
	var rx := RegEx.new()
	rx.compile("\\d+(?:\\.\\d+)?")
	var found: Array[String] = []
	for m in rx.search_all(text):
		found.append(m.get_string())
	return found


## Two sentences that read badly: the 4" frame gave a 96 mm arm beside a 169 mm diagonal as if they agreed (two arms of 96 mm
## are 192 mm), and the X8 (and its tube version) said a retailer figure "the page itself was never read". The provenance
## field is kept as it was; only what is displayed says it plainly.
static func _plain_sentences() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var four := String(parts.get_part("frame_4in_freestyle").get("source_display", ""))
	out.append(TestResult.new("4in frame text: says the arm and diagonal figures disagree, not that 96 mm gives 169 mm",
		four.contains("disagree") and not four.contains("puts the motors on a diagonal of about 169 mm"), four.substr(0, 200)))
	var kept := String(parts.get_part("frame_4in_freestyle").get("source", "")).contains("~169 mm diagonal")
	out.append(TestResult.new("4in frame: the original provenance text is untouched", kept, ""))
	var stale: Array[String] = []
	for f in parts.list_category("frame"):
		if String(f.get("source_display", "")).contains("the page itself was never read"):
			stale.append(String(f["part_id"]))
	out.append(TestResult.new("no frame text says a page 'itself was never read'", stale.is_empty(), ", ".join(stale)))
	var x8 := String(parts.get_part("heavy_lift_frame_x8_1200").get("source_display", ""))
	out.append(TestResult.new("X8 text: says the retailer page was not opened and the number is unchecked",
		x8.contains("the retailer's page was not opened, so the number is unchecked"), x8.substr(0, 120)))
	return out


static func _display_field() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var frames: Array = parts.list_category("frame")
	var missing: Array[String] = []
	var invented: Array[String] = []
	var leaks: Array[String] = []
	var untouched := 0
	for f in frames:
		var id := String(f["part_id"])
		var shown := String(f.get("source_display", "")).strip_edges()
		if shown == "":
			missing.append(id)
			continue
		var pool := _numbers(String(f.get("source", "")) + JSON.stringify(f))
		for n in _numbers(shown):
			if not pool.has(n):
				invented.append("%s: %s" % [id, n])
		var leak := leak_in(shown)
		if leak != "":
			leaks.append("%s: %s" % [id, leak])
		if String(f.get("source", "")) != "":
			untouched += 1
	out.append(TestResult.new("every frame record has a source_display (%d frames)" % frames.size(), missing.is_empty() and frames.size() >= 24, str(missing)))
	out.append(TestResult.new("every number in a source_display also stands in that record's own provenance or fields", invented.is_empty(), "\n".join(invented)))
	out.append(TestResult.new("no source_display carries a maintainer note, and the original source is kept on every record", leaks.is_empty() and untouched == frames.size(), "\n".join(leaks)))
	# The reader's text is the display field, falling back to the filtered original.
	var sample: Dictionary = frames[0]
	var fallback := sample.duplicate()
	fallback.erase("source_display")
	out.append(TestResult.new("the page text is source_display, and the filtered original when the field is absent",
		PartFacts.shown_source(sample) == String(sample.get("source_display", "-")) and PartFacts.shown_source(fallback) == Tpl.user_text(String(sample["source"])) and PartFacts.shown_source(fallback) != "", ""))
	return out


## Every frame in the catalogue, every frame tab, and its material card: the text a person reads.
static func _scan_every_frame() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var table := FrameMaterials.load_default()
	var leaks: Array[String] = []
	var read := 0
	var frames: Array = parts.list_category("frame")
	for f in frames:
		var id := String(f["part_id"])
		var ds := _session_on(id, parts)
		for tab_id in FRAME_TABS:
			var tab := PartSheetTabs.build("frame", tab_id, ds, null)
			if tab == null:
				leaks.append("%s/%s did not build" % [id, tab_id])
				continue
			var texts := texts_of(tab)
			read += texts.size()
			for t in texts:
				var leak := leak_in(t)
				if leak != "":
					leaks.append("%s/%s: %s in \"%s\"" % [id, tab_id, leak, t.substr(0, 70)])
			tab.free()
		var card := MaterialCard.new(FittedFrame.arm_document(f).material_id, table, f)
		for t in card.shown_text().split("\n"):
			read += 1
			var leak := leak_in(t)
			if leak != "":
				leaks.append("%s/material card: %s in \"%s\"" % [id, leak, t.substr(0, 70)])
		card.free()
		ds.free()
	out.append(TestResult.new("no maintainer note on any tab or material card of %d frames (%d strings read)" % [frames.size(), read],
		leaks.is_empty() and frames.size() >= 24 and read > 2000, "\n".join(leaks.slice(0, 40))))
	return out


## Every part that is not a frame, in every category the catalogue loads: the text a person reads for its source is clean, every
## number in it also stands in the record's own provenance or fields (not counting the display text itself), and the original
## `source` is kept. A part id spelled with spaces ("esc 4in1 80a 30x30") is a leak too: the display filter turns an id into that.
static func _every_other_category() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var per_cat := {}
	var failing: Array[String] = []
	var invented: Array[String] = []
	var lost_source: Array[String] = []
	var spaced: Array[String] = []
	var ids: Array[String] = []
	for cat in PartsCatalog.CATEGORY_FILES:
		for r in parts.list_category(cat):
			ids.append(String(r["part_id"]))
	var total := 0
	for cat in PartsCatalog.CATEGORY_FILES:
		if cat == "frame":
			continue
		var bad := 0
		for r in parts.list_category(cat):
			total += 1
			var id := String(r["part_id"])
			var shown := PartFacts.shown_source(r)
			# Sensor chip names (MPU-6000, ICM-42688-P) look like ticket codes and are what a flight-controller page should say.
			var chips := RegEx.new()
			chips.compile("\\b(?:MPU|ICM|DS)-\\d+(?:-P)?")
			var leak := leak_in(chips.sub(shown, "chip", true))
			var research := RegEx.new()
			research.compile("(?i)\\bresearch\\b")
			if leak == "" and research.search(shown) != null:
				leak = "research notes"
			for other in ids:
				if other.length() > 8 and other.contains("_") and shown.contains(other.replace("_", " ")):
					spaced.append("%s: %s" % [id, other])
					leak = leak if leak != "" else "part id as words: " + other
					break
			if leak != "":
				bad += 1
				failing.append("%s/%s: %s" % [cat, id, leak])
			var plain: Dictionary = r.duplicate()
			plain.erase("source_display")
			var pool := _numbers(String(r.get("source", "")) + JSON.stringify(plain))
			for n in _numbers(String(r.get("source_display", ""))):
				if not pool.has(n):
					invented.append("%s: %s" % [id, n])
			if String(r.get("source", "")) == "":
				lost_source.append(id)
		per_cat[cat] = bad
	out.append(TestResult.new("no non-frame part shows a maintainer note as its source text (%d parts read; failing by category: %s)" % [total, str(per_cat)],
		failing.is_empty() and total >= 160, "\n".join(failing.slice(0, 40))))
	out.append(TestResult.new("every number in a part's source_display also stands in that record's own provenance or fields", invented.is_empty(), "\n".join(invented.slice(0, 40))))
	out.append(TestResult.new("every part keeps its original provenance text", lost_source.is_empty(), ", ".join(lost_source)))
	return out


## Screen test item 4: the Shape tab said "3 to look at" while the Tests tab said 5 fails. The two lists count different things, and each now says so: the
## Shape tab's number is captioned "Drawing checks" and says on hover that Tests counts the whole aircraft.
static func _drawer_checks_count() -> Array:
	var out: Array = []
	var parts := PartsCatalog.load_default()
	var ds := _session_on("frame_5in_freestyle", parts)
	ds.size = Vector2(1280, 720)
	ds.open_part_sheet("frame", "shape")
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var numbers := shape.workbench.numbers
	var caption := ""
	for key in numbers._captions:
		if str(key) == "warnings":
			caption = (numbers._captions[key] as Label).text
	var value: Label = numbers._values["warnings"]
	out.append(TestResult.new("the Shape tab's count is captioned and worded as the DRAWN SHAPE's warnings, not all checks", caption == "Shape warnings" and value.text.contains("about the drawn shape") or value.text == "all clear", caption + " / " + value.text))
	out.append(TestResult.new("and says on hover that the Tests tab counts every check on the whole aircraft", value.tooltip_text.contains("Tests tab counts every check"), value.tooltip_text))
	ds.free()
	return out
