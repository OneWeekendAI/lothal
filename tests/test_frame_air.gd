class_name TestFrameAir
extends RefCounted
## Frame work item 14, air around the frame (FrameAir): hand-worked cases on the stock 5" (default "five_inch") and on one-plate
## drawings, one TestResult per case; every planted error in `FrameAir.plant` must break at least one of the SAME cases (the count of
## cases run is asserted, so a plant that stops the file running cannot read as caught).
##
## Hand numbers, stock 5" (the Arms tab's drawing; mm):
##   Front silhouette, looking along the nose (x across, z up): bottom plate x -25..25, z -2..0 = 100; arms z 0..5, FL and BL both
##   x -91.25713..-12.72792 (one band, they hide each other), FR and BR the mirror: 2 x 78.52921 x 5 = 785.29; top plate x -25..25,
##   z 21.5..23.5 = 100; edges 985.29. Pack 35 x 37 on top of the top plate = 1295. Front 2280.29.
##   Cd·A front LOW 1.246 x 2280.29 = 2841.24 mm2; HIGH 1.98 x 985.29 + 1.246 x 1295 = 1950.88 + 1613.57 = 3564.45 mm2.
##   Drag at 20 m/s level (lean 0), rho = 1.2249781: 0.5 x 1.2249781 x 400 x 0.00284124 = 0.69609 N.
##   One-plate drawing: a 12 x 300 mm strip through a 5" disc's centre (R 63.5), the stator radius 11 cut out:
##   outer 2(6 sqrt(63.5^2-36) + 63.5^2 asin(6/63.5)) = 1521.72; inner 2(6 sqrt(121-36) + 121 asin(6/11)) = 250.28;
##   1271.44 / (pi 63.5^2 = 12667.69) = 0.100370 of the disc; thrust lost 0.8 x 0.100370 = 8.030% to 1.04 x 0.100370 = 10.438%.
##   Slope band (Fabris Sec. II-D): 45 deg = 12.5% blocked -> 90%: 10 / 12.5 = 0.8 (one point, through the origin); with 270 deg =
##   75% -> 25%: (90 - 25) / (75 - 12.5) = 65 / 62.5 = 1.04. Stock 5" 0.1027 blocked: 8.21% to 10.68%.
##   Coaxial: the same strip with a second rotor under it (z -30 < plate z 0): only the upper is charged, 0.100370 / 2 = 0.050185.

const CASES := 21
const PLANTS := ["front_along_wrong_axis", "holes_kept", "high_uses_3d", "lean_ignored", "overlap_double_counted",
	"past_data_not_grey", "slope_one", "loss_not_flown", "summed_not_union", "motor_counted", "coarse_rows", "cost_against_zero",
	"pushers_charged", "one_point_only", "limits_untagged", "tube_as_plate", "tube_flat_cd"]
## FrameControls plants the air block's figures must also catch here (cases 20-21 drive FrameControls out of the tree).
const UI_PLANTS := ["air_only_in_layout", "stale_on_width"]


static func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


static func _strip_doc(width: float, copies := 1, side := 0.0) -> AirframeDocument:
	var d := AirframeDocument.new()
	for i in copies:
		var o := FrameLayouts.square(side) if side > 0.0 else PackedVector2Array([Vector2(-width * 0.5, -150), Vector2(width * 0.5, -150), Vector2(width * 0.5, 150), Vector2(-width * 0.5, 150)])
		d.plates.append({"outline": AirframeDocument.flatten(o), "holes": [], "thickness_mm": 5.0, "z_mm": 0.0, "role": "arm", "owner": "strip_%d" % i})
	d.motors = [{"position_mm": [0.0, 0.0], "z_mm": 5.0, "spin": 1.0, "tilt_deg": 0.0, "name": "M1"}]
	return d


## Independent check of a plan area: a 0.25 mm grid of point-in-polygon tests (outline in, any hole out), inside the annulus.
static func _grid_mm2(plates: Array, centre: Vector2, r: float, r_in: float, step := 0.25) -> float:
	var n := 0
	var x := centre.x - r + step * 0.5
	while x < centre.x + r:
		var y := centre.y - r + step * 0.5
		while y < centre.y + r:
			var q := Vector2(x, y)
			var d := q.distance_to(centre)
			if d <= r and d >= r_in:
				for p in plates:
					if Geometry2D.is_point_in_polygon(q, AirframeDocument.plate_plan_outline(p)):
						var in_hole := false
						for h in AirframeDocument.plate_holes(p):
							if Geometry2D.is_point_in_polygon(q, PackedVector2Array(h)):
								in_hole = true
						if not in_hole:
							n += 1
							break
			y += step
		x += step
	return float(n) * step * step


static var _grids := {}


## The grid counts do not depend on any plant: computed once per run.
static func _grid_once(key: String, plates: Array, centre: Vector2, r: float, r_in: float, step := 0.25) -> float:
	if not _grids.has(key):
		_grids[key] = _grid_mm2(plates, centre, r, r_in, step)
	return float(_grids[key])


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	var make := func() -> Build: return s.build(catalog)
	var b: Build = make.call()
	var inp := FrameTestReport.inputs_of(s, catalog)
	var doc: AirframeDocument = inp["arms_doc"]
	var rep := FrameAir.report(s, catalog)
	var drag: Dictionary = rep.get("drag", {})
	var blk: Dictionary = rep.get("blockage", {})
	# 1-2. front silhouette and its Cd·A ends
	out.append({"label": "5\": front silhouette 2280.29 mm2 (edges 985.29, pack 1295)", "ok": _near(float(drag.get("front_mm2", 0)), 2280.29, 0.02) and _near(float(drag.get("front_edges_mm2", 0)), 985.29, 0.02), "got": str(drag.get("front_mm2"), " ", drag.get("front_edges_mm2"))})
	out.append({"label": "5\": front Cd·A low 2841.24 / high 3564.45 mm2", "ok": _near(float(drag.get("front_low_m2", 0)) * 1e6, 2841.24, 0.05) and _near(float(drag.get("front_high_m2", 0)) * 1e6, 3564.45, 0.05), "got": str(drag.get("front_low_m2"), " ", drag.get("front_high_m2"))})
	# 3. drag at one speed, level
	var d20 := 0.5 * b.air.kgm3() * 400.0 * FrameAir.cda_at_lean_m2(float(drag.get("front_low_m2", 0)), float(drag.get("top_m2", 0)), 0.0)
	out.append({"label": "5\": drag at 20 m/s level, low end, 0.6961 N", "ok": _near(d20, 0.69609, 0.0005), "got": str(d20)})
	# 4. the lean mixes front and top as the Build does: cos^2 / sin^2 at 30 degrees
	var c30 := FrameAir.cda_at_lean_m2(0.004, 0.012, deg_to_rad(30.0))
	out.append({"label": "lean 30 deg: Cd·A 0.004 x 0.75 + 0.012 x 0.25 = 0.006", "ok": _near(c30, 0.006, 1e-9), "got": str(c30)})
	# 5. plan silhouette against an independent grid (holes out, overlaps once)
	var plates: Array = doc.plates.duplicate()
	var pack := b.battery_size_m() * 1000.0
	var with_pack: Array = plates.duplicate()
	with_pack.append({"outline": AirframeDocument.flatten(PackedVector2Array([Vector2(-pack.x / 2, -pack.z / 2), Vector2(pack.x / 2, -pack.z / 2), Vector2(pack.x / 2, pack.z / 2), Vector2(-pack.x / 2, pack.z / 2)])), "holes": []})
	var grid_top := _grid_once("top", with_pack, Vector2.ZERO, 130.0, 0.0, 0.5)
	var top := float(drag.get("top_mm2", 0))
	out.append({"label": "5\": plan silhouette = grid point count (the pack covers the plate holes under it)", "ok": absf(top - grid_top) / grid_top < 0.005 and pack.x < 50.0, "got": "%.1f vs grid %.1f" % [top, grid_top]})
	# 6. one strip through the disc, hand-worked
	var one := FrameAir.blockage_of(_strip_doc(12.0), b)
	out.append({"label": "12 mm strip under a 5\" disc: 0.100370 blocked, 8.030% thrust lost", "ok": _near(float(one["fraction"]), 0.100370, 0.00005) and _near(float(one["loss"]), 0.080296, 0.00005) and _near(float(one.get("loss_high", 0)), 0.104385, 0.00005), "got": str(one["fraction"], " ", one["loss"], " ", one.get("loss_high"))})
	# 7. two stacked copies block once
	var two := FrameAir.blockage_of(_strip_doc(12.0, 2), b)
	out.append({"label": "two stacked strips block the same 0.100370", "ok": _near(float(two["fraction"]), 0.100370, 0.00005), "got": str(two["fraction"])})
	# 8. stock 5" blocked fraction against the grid
	var m: Dictionary = doc.motors[0]
	var c := AirframeDocument.point_of(m["position_mm"])
	var g := _grid_once("disc", plates, c, 63.5, 11.0) / (PI * 63.5 * 63.5)
	var f0 := float(blk["per_motor"][0]["fraction"]) if not (blk.get("per_motor", []) as Array).is_empty() else -1.0
	out.append({"label": "5\": M%s blocked fraction = grid count (0.1027)" % str(m.get("name", "")), "ok": absf(f0 - g) / g < 0.01, "got": "%.5f vs grid %.5f" % [f0, g]})
	# 9. the loss is the sourced slope, tagged
	out.append({"label": "5\": thrust lost 0.8 to 1.04 x fraction (8.21% to 10.68%), tagged estimate: static, outside the tested range",
		"ok": str(blk.get("tag")) == "estimate" and _near(float(blk.get("loss", 0)), 0.8 * float(blk.get("fraction", 0)), 1e-9) and _near(float(blk.get("loss", 0)), 0.08213, 0.0002)
			and _near(float(blk.get("loss_high", 0)), 1.04 * float(blk.get("fraction", 0)), 1e-9) and _near(float(blk.get("loss_high", 0)), 0.10681, 0.0003)
			and str(blk.get("limit", "")).contains("outside the tested range") and str(blk.get("limit", "")).contains("static"),
		"got": str(blk.get("loss"), " ", blk.get("loss_high"), " ", blk.get("tag"))})
	# 10. past the measured 75%: grey, no number
	var big := FrameAir.blockage_of(_strip_doc(0.0, 1, 200.0), b)
	out.append({"label": "a plate covering the disc: grey, no loss, reason names 75%", "ok": str(big["tag"]) == FrameAir.TAG_GREY and is_nan(float(big["loss"])) and str(big["reason"]).contains("75%"), "got": str(big["tag"], " ", big["reason"])})
	# 11. no propeller: grey, report not ok
	var bare := DesignSession.default_for_class("five_inch")
	bare.selection["propeller"] = ""
	var nr := FrameAir.report(bare, catalog)
	out.append({"label": "no propeller: thrust loss grey, no cost", "ok": not bool(nr.get("ok", true)) and str(nr.get("blockage", {}).get("tag", "")) == FrameAir.TAG_GREY, "got": str(nr.get("reason"))})
	# 12. the cost: positive, both ends, flown through the loss
	var ok_cost: bool = bool(rep.get("ok", false)) and float(rep["cost_kmh"].x) > 0.0 and float(rep["cost_kmh"].y) >= float(rep["cost_kmh"].x) \
		and float(rep["cost_min"].y) >= float(rep["cost_min"].x) and float(rep["cost_min"].x) > 0.0
	var no_loss := FrameAir.costed_build(make, float(drag.get("top_m2", 0)), float(drag.get("front_low_m2", 0)), 0.0)
	out.append({"label": "5\": cost > 0, high >= low, and the arm's loss costs flight time", "ok": ok_cost and no_loss.flight_time_min() > float(rep.get("low", {}).get("flight_min", 99.0)) + 0.01, "got": str(rep.get("cost_kmh"), " ", rep.get("cost_min"), " no-loss ", no_loss.flight_time_min())})
	# 13. wider arm => more cost
	var narrow := FrameAir.report_of(FrameLayouts.build("quad_x", {"arm_root_width_mm": 12.0, "arm_tip_width_mm": 12.0}), make)
	var wide := FrameAir.report_of(FrameLayouts.build("quad_x", {"arm_root_width_mm": 24.0, "arm_tip_width_mm": 24.0}), make)
	out.append({"label": "quad X: 24 mm arms lose more thrust and cost more speed and time than 12 mm", "ok": bool(narrow.get("ok", false)) and bool(wide.get("ok", false))
		and float(wide["blockage"]["loss"]) > float(narrow["blockage"]["loss"]) and float(wide["cost_kmh"].x) > float(narrow["cost_kmh"].x) and float(wide["cost_min"].x) > float(narrow["cost_min"].x),
		"got": "loss %s/%s min %s/%s" % [narrow.get("blockage", {}).get("loss"), wide.get("blockage", {}).get("loss"), narrow.get("cost_min"), wide.get("cost_min")]})
	# 14. the flown model is untouched; standoffs, bells and camera are grey
	var names := (drag.get("grey", []) as Array).map(func(e: Dictionary) -> String: return str(e["name"]))
	out.append({"label": "the sim still flies 0.002648 m2 frontal; standoffs, bells, camera listed grey", "ok": _near(s.build(catalog).drag_cda_m2.z, 0.002648, 1e-6) and _near(float(rep.get("flown_front_m2", 0)), 0.002648, 1e-6) and names.has("8 standoffs") and names.has("motor bells") and names.has("camera"), "got": str(names)})
	# 15. the cost is quoted against the sim's OWN flown drag (calibrated body Cd·A, full thrust), not against zero drag. Stock 5"
	#     (probe 2026-12-24): flown 142.77 km/h / 9.057 min (battery item 2a, pack 23.5 mOhm); zero drag 171.70 / 11.407; so the zero-drag cost is the larger.
	var flown_b: Build = s.build(catalog)
	var fl: Dictionary = rep.get("flown", {})
	var lo: Dictionary = rep.get("low", {})
	out.append({"label": "5\": cost against the flown model (%.2f km/h, %.3f min), condition named, zero-drag cost labelled and larger" % [float(fl.get("top_kmh", 0)), float(fl.get("flight_min", 0))],
		"ok": _near(float(fl.get("top_kmh", 0)), flown_b.top_speed_kmh(), 0.01) and _near(float(fl.get("flight_min", 0)), flown_b.flight_time_min(), 0.001)
			and _near(float(fl.get("flight_min", 0)), 9.057, 0.01) and _near(float(rep["cost_min"].x), float(fl["flight_min"]) - float(lo["flight_min"]), 1e-4)
			and _near(float(rep["cost_kmh"].x), float(fl["top_kmh"]) - float(lo["top_kmh"]), 1e-3)
			and float(rep["cost_zero_min"].x) > float(rep["cost_min"].x) + 1.0 and str(rep.get("condition", "")).contains("freestyle")
			and str(rep.get("flown_note", "")).contains("0.002648"),
		"got": "flown %s low %s cost %s zero-cost %s" % [fl, lo, rep.get("cost_min"), rep.get("cost_zero_min")]})
	# 16. coaxial: a pusher under the arm is not charged (Fabris Sec. II-D)
	var co := _strip_doc(12.0)
	co.motors.append({"position_mm": [0.0, 0.0], "z_mm": -30.0, "spin": -1.0, "tilt_deg": 0.0, "name": "M1b", "coaxial": true})
	var cb := FrameAir.blockage_of(co, b)
	var pm: Array = cb["per_motor"]
	out.append({"label": "coaxial strip: lower (pusher) rotor not charged, 0.050185 blocked mean, 4.015% lost",
		"ok": pm.size() == 2 and bool(pm[0]["charged"]) and not bool(pm[1]["charged"]) and _near(float(cb["fraction"]), 0.050185, 0.00005) and _near(float(cb["loss"]), 0.040148, 0.00005),
		"got": str(cb["fraction"], " ", pm)})
	# 17. the stock X8 (coaxial, tube arms): its four lower rotors are not charged, the four upper are
	var x8 := DesignSession.default_for_class("heavy_lift_x8")
	var xr := FrameAir.report(x8, catalog)
	var xpm: Array = xr.get("blockage", {}).get("per_motor", [])
	var up := xpm.filter(func(e: Dictionary) -> bool: return bool(e["charged"])).size()
	out.append({"label": "X8: 4 upper rotors charged, 4 lower (pushers) not", "ok": xpm.size() == 8 and up == 4, "got": "%d motors, %d charged" % [xpm.size(), up]})
	# 18. Cd 1.246 applied below its tested Re: tagged estimate, the limit said
	out.append({"label": "5\": flat-plate Cd tagged estimate, Re 3e4-6e4 tested vs arm 0.7-1.8e4 said",
		"ok": str(drag.get("tag")) == "estimate" and str(drag.get("limit", "")).contains("outside the tested range") and str(drag.get("limit", "")).contains("Re 3e4-6e4") and str(drag.get("limit", "")).contains("0.7-1.8e4"),
		"got": str(drag.get("tag"), " ", drag.get("limit"))})
	# 19. tube arms are circular cylinders (NACA TN 3038 p. 5, Fig. 5: Cd 1.0, 1.2 accepted): not flat plates, not greyed. The X8's
	# plates without the arms keep the flat-plate silhouette; the tubes add their EXPOSED front (span x 30 mm OD, less what plates hide)
	# and plan area at 1.0 (low) and 1.2 (high). By hand (probe 2026-12-24, stock X8): plates front 18310 mm2, edges 2160; tubes add
	# 27630.4 front and 150973.4 plan; front low 1.246 x 18310 + 1.0 x 27630.4 = 50444.7 mm2; high 1.98 x 2160 + 1.246 x 16150 + 1.2 x
	# 27630.4 = 4276.8 + 20122.9 + 33156.5 = 57556.2 mm2; top low 1.246 x 53200 + 150973.4 = 217260.6. Re at 22 m/s = 22 x 0.030 / 1.5e-5
	# = 44000 (inside 1.3e4-2.5e5), at 2 m/s 4000 (below): the limit says so. The drawn X8 is slower than the flown one (cost > 0).
	var xd: Dictionary = xr.get("drag", {})
	var xdoc: AirframeDocument = FrameTestReport.inputs_of(x8, catalog)["arms_doc"]
	var bare_doc := AirframeDocument.new()
	var arm_plates := 0
	for p in xdoc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_ARM:
			arm_plates += 1
		else:
			bare_doc.plates.append(p)
	var xb: Build = x8.build(catalog)
	var no_arm := FrameAir.silhouettes_mm2(bare_doc, xb)
	var xgrey := (xd.get("grey", []) as Array).map(func(e: Dictionary) -> String: return str(e["name"]))
	var nf := float(no_arm["front_mm2"])
	var ne := float(no_arm["front_edges_mm2"])
	var tf := float(xd.get("tube_front_mm2", 0.0))
	var want_lo := 1.246 * nf + 1.0 * tf
	var want_hi := 1.98 * ne + 1.246 * (nf - ne) + 1.2 * tf
	out.append({"label": "X8 tube arms: Cd 1.0-1.2 (NACA TN 3038) on the exposed tube silhouette, plates flat-plate; not grey; Re limit said; cost > 0",
		"ok": arm_plates > 0 and _near(float(xd.get("front_mm2", -1)), nf, 0.01) and _near(nf, 18310.0, 1.0) and _near(tf, 27630.4, 1.0)
			and _near(float(xd.get("tube_top_mm2", 0.0)), 150973.4, 1.0)
			and _near(float(xd.get("front_low_m2", 0.0)) * 1e6, want_lo, 0.5) and _near(want_lo, 50444.7, 1.0)
			and _near(float(xd.get("front_high_m2", 0.0)) * 1e6, want_hi, 0.5) and _near(want_hi, 57556.2, 1.0)
			and not xgrey.has("arm tubes") and str(xd.get("source", "")).contains("NACA TN 3038") and str(xd.get("limit", "")).contains("R 4000-44000")
			and float(xr["cost_kmh"].x) > 0.0 and float(xr["cost_kmh"].y) >= float(xr["cost_kmh"].x),
		"got": "front %s tube %s/%s lo %s hi %s, grey %s, cost %s" % [xd.get("front_mm2"), tf, xd.get("tube_top_mm2"), float(xd.get("front_low_m2", 0.0)) * 1e6, float(xd.get("front_high_m2", 0.0)) * 1e6, xgrey, xr.get("cost_kmh")]})
	# 20-21. the air block in FrameControls (out of the tree): on a drawn frame it sits in the drawn slot, shown; typed widths update it
	var fc := FrameControls.new()
	fc.air_build_source = make
	fc.document_changed.connect(func(d: AirframeDocument) -> void: fc.show_document(d))
	fc.show_document(doc)
	fc.refresh_air_now()
	var blk_c := fc._fields["air_block"] as Control
	var slot := fc._fields["air_slot_drawn"] as Control
	out.append({"label": "stock 5\" drawn: the air block sits in the shown drawn slot, filled",
		"ok": blk_c.get_parent() == slot and slot.visible and (fc._fields["air_table"] as FactTable).facts().size() >= 5,
		"got": "parent %s, slot shown %s" % [str(blk_c.get_parent().name) if blk_c.get_parent() else "none", slot.visible]})
	fc.show_document(FrameLayouts.build("quad_x", {"arm_root_width_mm": 12.0, "arm_tip_width_mm": 12.0}))
	fc.refresh_air_now()
	var before := str(_fact_value(fc, "Thrust lost"))
	for k in ["arm_root_width_mm", "arm_tip_width_mm"]:
		fc.set_field(k, 24.0)
		var box := fc.field_box(k)
		if box != null:
			box.value_changed.emit(box.value)
	fc.refresh_air_now()
	var r24 := FrameAir.report_of(fc.document, make)
	var want24 := FrameControls._span(float(r24["blockage"]["loss"]) * 100.0, float(r24["blockage"]["loss_high"]) * 100.0, 1)
	var after := str(_fact_value(fc, "Thrust lost"))
	out.append({"label": "typing 24 mm arm widths updates the thrust row to the 24 mm figures",
		"ok": after == want24 and after != before, "got": "%s -> %s (want %s)" % [before, after, want24]})
	fc.free()
	return out


static func names_of(drag: Dictionary) -> Array:
	return (drag.get("grey", []) as Array).map(func(e: Dictionary) -> String: return str(e["name"]))


static func _fact_value(fc: FrameControls, label: String) -> Variant:
	for f in (fc._fields["air_table"] as FactTable).facts():
		if str(f["label"]).begins_with(label):
			return f["value"]
	return null


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FrameAir.plant = ""
	_grids.clear()
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("frame air: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("frame air: all %d hand-worked cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		FrameAir.plant = p
		var got := cases(catalog)
		FrameAir.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame air: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	for p in UI_PLANTS:
		FrameControls.air_plant = p
		var got := cases(catalog)
		FrameControls.air_plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame air: planted screen error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
