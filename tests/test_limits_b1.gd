class_name TestLimitsB1
extends RefCounted
## LIMITS_AUDIT batch 1 (policy: any part with any value on any drone, never refused for fit).
## - a 13" prop on the 5" frame and a 12S heavy pack on a whoop are ACCEPTED, build, and say what is wrong
## - the frame can be swapped on classes with no frame drawing (whoop, cinelifter, heavy_lift_x4), with
##   the class model kept on screen and a callout saying so
## - every catalogue part of a category is selectable on those classes (judge ok), none hidden by the shelf filter
## Each check fails on main (see the batch-1 commit message for the failing run).

const FRAME_NO_DRAWING := "frame_5in_race"
const CLASSES := ["tiny_whoop", "cinelifter", "heavy_lift_x4"]


## A catalogue copy holding a 13" prop (the catalogue's own largest consumer prop is 10").
static func _catalog_with_13in() -> PartsCatalog:
	var catalog := PartsCatalog.load_default()
	var rec := CustomPropellers.make_record("Test 13 inch", 45.0, 13.0, 5.0, 3, "carbon", "test")
	catalog.by_id[rec["part_id"]] = rec
	catalog.by_category["propeller"].append(rec)
	return catalog


static func _warning_ids(b: Build) -> Array:
	return b.warnings().map(func(w): return w.id)


static func run() -> Array:
	var out: Array = []
	var catalog := _catalog_with_13in()
	var pid := String(CustomPropellers.id_for("Test 13 inch"))

	# 13" prop on the 5" freestyle frame.
	var s := DesignSession.default_for_class("five_inch")
	var v := PartSwap.judge(s, catalog, "propeller", pid)
	out.append(TestResult.new("13in prop on the 5in frame: accepted, not refused", bool(v["ok"]), str(v.get("reason", ""))))
	var r := s.swap(catalog, "propeller", pid)
	var b := s.build(catalog)
	out.append(TestResult.new("13in prop on the 5in frame: swap applied and the build computes",
		bool(r["ok"]) and s.selection["propeller"] == pid and b != null and is_finite(b.all_up_weight_g()), str(r.get("reason", ""))))
	var ids: Array = _warning_ids(b) if b != null else []
	out.append(TestResult.new("13in prop on the 5in frame: 'props strike the frame' warning present",
		ids.has(&"prop_clearance"), str(ids)))
	var clearance_text := ""
	if b != null:
		for w in b.warnings():
			if w.id == &"prop_clearance":
				clearance_text = w.message
	out.append(TestResult.new("13in prop warning is specific (names the 13x5 prop and the frame clearance)",
		clearance_text.contains("13") and clearance_text.contains("strike"), clearance_text))

	# 12S heavy pack on a whoop.
	var w := DesignSession.default_for_class("tiny_whoop")
	var pack := "battery_12s_32000_heavy"
	var v2 := PartSwap.judge(w, catalog, "battery", pack)
	out.append(TestResult.new("12S heavy pack on a whoop: accepted, not refused", bool(v2["ok"]), str(v2.get("reason", ""))))
	var r2 := w.swap(catalog, "battery", pack)
	var b2 := w.build(catalog)
	out.append(TestResult.new("12S heavy pack on a whoop: swap applied and the build computes",
		bool(r2["ok"]) and w.selection["battery"] == pack and b2 != null and is_finite(b2.all_up_weight_g()), str(r2.get("reason", ""))))
	var text2 := " | ".join(v2.get("warnings", []))
	out.append(TestResult.new("12S heavy pack on a whoop: warns it cannot lift itself and the ESC runs out of current",
		text2.contains("cannot lift") and text2.contains("runs out of current"), text2))

	# Frame swap on classes that have no frame drawing.
	for cls in CLASSES:
		var d := DesignSession.default_for_class(cls)
		var offered := FrameSwap.offerings(d, catalog)
		var res := d.swap_frame(catalog, FRAME_NO_DRAWING)
		var db := d.build(catalog)
		out.append(TestResult.new("%s: every other catalogue frame is offered" % cls,
			offered.size() == catalog.list_category("frame").size() - 1, str(offered.size())))
		out.append(TestResult.new("%s: swapping the frame is accepted and builds" % cls,
			bool(res["ok"]) and d.selection["frame"] == FRAME_NO_DRAWING and db != null, str(res)))
		out.append(TestResult.new("%s: undo restores the frame" % cls, d.undo() and d.selection["frame"] != FRAME_NO_DRAWING, ""))
		d.swap_frame(catalog, FRAME_NO_DRAWING)
		out.append(TestResult.new("%s: no-drawing frame says so, with a callout pin, and edits explain rather than crash" % cls,
			d.frame_has_no_drawing() and WarningPins.of_no_drawing()["long"].contains("class model")
			and not bool(d.drill(0, Vector2.ZERO, 3.0)["ok"]), ""))

	# Every catalogue part of every swappable category is selectable on those classes, and the shelf hides none.
	for cls in CLASSES:
		var d2 := DesignSession.default_for_class(cls)
		var refused: Array = []
		for category in ["battery", "motor", "propeller", "flight_controller", "esc", "guard", "camera", "vtx", "antenna", "mount"]:
			for opt in PartSwap.options(d2, catalog, category):
				if not bool(opt["ok"]):
					refused.append("%s:%s" % [category, opt["id"]])
		out.append(TestResult.new("%s: no catalogue part of any category is refused" % cls, refused.is_empty(), str(refused.slice(0, 5))))
	var entries: Array = [{"part": {}, "ok": true}, {"part": {}, "ok": false}]
	var view := PartFilter.view(entries, "battery", {}, false)
	out.append(TestResult.new("the shelf filter shows misfits by default (nothing hidden)",
		view["misfits"].size() == 1 and int(view["hidden"]) == 0, str(view)))
	return out
