class_name TestF100D3Tolerances
extends RefCounted
## FRAME-100 D3: tolerance model and cut cost. Fails without the fix when:
##   - the printed-hole band is not max(0.5 % of the size, 0.5 mm) (Protolabs FDM prototyping, data/tolerances.json);
##   - the per-side fit clearance is compared as if it were across the hole (0.20 mm per side = 0.40 across, which is short of 0.5);
##   - a CNC kerf or hole tolerance appears as a number although no supplier figure was read (must be "not sourced");
##   - the export (SVG and DXF) omits the motor-hole and stack-hole tolerance lines;
##   - the shipped cut rates hold a price again (placeholder guesses were removed), or an estimate from them reads as a price.

static func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()

	# --- Printed hole. Hand: 3.2 mm -> 0.5 % = 0.016 -> floor 0.5 mm. 200 mm -> 0.5 % = 1.0 mm (above the floor).
	r.append(TestResult.new("f100 d3 hand: a 3.2 mm printed hole is +/-0.5 mm (the floor), a 200 mm dimension +/-1.0 mm",
		_near(MakingTolerances.print_band_mm(3.2), 0.5, 1.0e-12) and _near(MakingTolerances.print_band_mm(200.0), 1.0, 1.0e-12),
		"%f %f" % [MakingTolerances.print_band_mm(3.2), MakingTolerances.print_band_mm(200.0)]))
	var tight := MakingTolerances.print_hole(3.2, {})
	var loose := MakingTolerances.print_hole(3.2, {PrintSettings.CLEARANCE: 0.30})
	r.append(TestResult.new("f100 d3: the default 0.20 mm per side (0.40 across) is short of the +/-0.5 mm band; 0.30 per side (0.60 across) covers it",
		not bool(tight["covered"]) and _near(float(tight["have_diametral_mm"]), 0.40, 1.0e-12) and str(tight["text"]).contains("less than that") \
		and bool(loose["covered"]) and not str(loose["text"]).contains("less than that"), str(tight["text"])))
	r.append(TestResult.new("f100 d3: the printed figure is a service figure and says so", str(tight["text"]).contains("print-service figure"), ""))

	# --- CNC carbon: not sourced, never a number.
	r.append(TestResult.new("f100 d3: CNC kerf and hole tolerance are not sourced (NAN, and the text says so)",
		is_nan(MakingTolerances.cnc_kerf_mm()) and is_nan(MakingTolerances.cnc_hole_tolerance_mm()) \
		and MakingTolerances.cnc_text() == "CNC cut width: not sourced; hole tolerance: not sourced", MakingTolerances.cnc_text()))
	var data := MakingTolerances.data()
	var guard_ok := true
	for key in ["print_fdm_service", "cnc_carbon"]:
		var row: Dictionary = data.get(key, {})
		var has_number := row.get("kerf_mm", null) != null or row.get("hole_tolerance_mm", null) != null or row.has("accuracy_percent")
		if has_number and (str(row.get("source_url", "")) == "" and str(row.get("tried", "")) != "" or key == "print_fdm_service" and str(row.get("read_on", "")) == ""):
			guard_ok = false
	r.append(TestResult.new("f100 d3: every figure in the data file has a source URL and a read date", guard_ok and str(data["print_fdm_service"]["source_url"]).begins_with("https://"), ""))

	# --- The export.
	var document := AirframeDocument.from_catalog_frame(catalog.get_part("frame_5in_freestyle"))
	var holes := MakingTolerances.drawn_hole_diameters(document)
	r.append(TestResult.new("f100 d3: the drawn motor holes are 3.2 mm (the 16x16 pattern) and the stack holes are found on the centre plates",
		(holes["motor"] as Array).has(3.2) and not (holes["stack"] as Array).is_empty(), str(holes)))
	var svg := FrameExport.to_svg(document, FrameExport.LAYOUT_NEST)
	var dxf := FrameExport.to_dxf(document)
	var ok_svg := svg.contains("Motor holes (diameters, per plate): M3 clearance 3.2 mm") and svg.contains("Stack holes (diameters") and svg.contains("hole tolerance: not sourced")
	var ok_dxf := dxf.contains("Motor holes (diameters, per plate): M3 clearance 3.2 mm") and dxf.contains("Stack holes (diameters") and dxf.contains("hole tolerance: not sourced")
	r.append(TestResult.new("f100 d3: the SVG and DXF cut sheets carry the motor-hole and stack-hole tolerance lines", ok_svg and ok_dxf, "svg %s dxf %s" % [ok_svg, ok_dxf]))

	# --- Reachable live: the Shape tab's Details drawer carries a Making tab with the same lines the cut sheet prints.
	var drawer := FrameNumbersDrawer.new()
	drawer.show_document(document)
	drawer._on_toggled(true)
	# The Making tab shows the hole sizes as a fact table and the tolerances as facts; the cut sheet's own lines are still what
	# `making_lines()` returns, so the screen and the sheet cannot say different things.
	var made := drawer.making_lines()
	var facts := drawer.making_facts()
	var has_motor_hole := false
	var tolerance_tags := {}
	for f in facts:
		if str(f["label"]).begins_with("M3 clearance") and str(f["value"]) == "3.2" and str(f["unit"]) == "mm":
			has_motor_hole = true
		if str(f["label"]).ends_with("tolerance") or str(f["label"]) == "CNC cut width":
			tolerance_tags[str(f["label"])] = str(f["tag"])
	r.append(TestResult.new("f100 d3: the Shape tab's Details drawer has a Making tab listing the cut sheet's tolerance lines",
		drawer.making.get_parent() == drawer._tabs and not made.is_empty() and made == MakingTolerances.sheet_lines(document, drawer.printing)
		and made[0].begins_with("Motor holes (diameters, per plate): M3 clearance 3.2 mm") and has_motor_hole
		and tolerance_tags.get("CNC cut width") == "not sourced" and tolerance_tags.get("CNC hole tolerance") == "not sourced", str(facts)))
	drawer.free()

	# --- Cut cost.
	var shipped := CutCost.load_rates()
	var est := CutCost.estimate(document)
	r.append(TestResult.new("f100 d3: the shipped cut rates hold no price and an estimate from them is 'not sourced', with no range",
		str(shipped.get("tier", "")) == "not sourced" and (shipped.get("sheet_price_per_cm2", []) as Array).is_empty() \
		and bool(est.get("not_sourced", false)) and not bool(est["ok"]) and CutCost.range_text(est) == "" and CutCost.labelled_text(est) == "not sourced", str(est.get("tier", ""))))
	var priced := CutCost.estimate(document, CutCost.load_rates("res://tests/fixtures/cut_rates_arithmetic_only.json"))
	r.append(TestResult.new("f100 d3: the same arithmetic still prices when a builder supplies rates", bool(priced["ok"]) and not bool(priced.get("not_sourced", false)) and float(priced["high"]) > float(priced["low"]), ""))
	return r
