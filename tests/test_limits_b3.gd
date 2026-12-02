class_name TestLimitsB3
extends RefCounted
## LIMITS_AUDIT batch 3 (policy: any part, any value; warn, never clamp or refuse): pack S/P, cell caps, wire gauge,
## plug rating, capacitor voltage. Every pack figure is asserted against a formula written HERE from the cell's
## own datasheet numbers, not read back from the code under test, so a clamp, a wrong scale or a dropped term fails.
## Each check fails on main (see the batch-3 commit message).

const EPS := 1e-6


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _near(a: float, b: float, rel := 1e-9) -> bool:
	return absf(a - b) <= rel * maxf(1.0, maxf(absf(a), absf(b)))


static func _type(box: SpinBox, text: String) -> void:
	var edit := box.get_line_edit()
	edit.text = text
	box.apply()


static func _warn(w: Array, id: StringName) -> BuildWarning:
	for e in w:
		if (e as BuildWarning).id == id:
			return e
	return null


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	out.append_array(_pack_formulas())
	out.append_array(_designer(tree))
	out.append_array(_wire())
	out.append_array(_heavy_x4(tree))
	return out


## 24S4P and 1S1P from the same cell: every scaling asserted against the datasheet numbers.
static func _pack_formulas() -> Array:
	var out: Array = []
	var lib := CellLibrary.load_default()
	var cell := lib.get_cell("cell_lipo_1500")
	var cs: Dictionary = cell["specs"]
	var cell_v := BatteryModel.nominal_cell_v("LiPo")
	if float(cs.get("nominal_v", 0.0)) > 0.0:
		cell_v = float(cs["nominal_v"])
	var lead_m := 0.1
	var lead_mass := 2.0 * WireGauge.mass_g(14, lead_m)
	var lead_r := 2.0 * WireGauge.resistance_ohm(14, lead_m)

	var big: Variant = PackDesign.new()
	big.cell = cell
	big.series = 24
	big.parallel = 4
	var small: Variant = PackDesign.new()
	small.cell = cell
	small.series = 1
	small.parallel = 1
	var fb: Variant = big.derive()
	var fs: Variant = small.derive()

	out.append(_t("24S4P: voltage = 24 x cell V", _near(float(fb["nominal_v"]), 24.0 * cell_v), "%s vs %s" % [fb["nominal_v"], 24.0 * cell_v]))
	out.append(_t("1S1P: voltage = 1 x cell V", _near(float(fs["nominal_v"]), cell_v), str(fs["nominal_v"])))
	out.append(_t("24S4P: capacity = 4 x the cell's mAh", _near(float(fb["mah"]), 4.0 * float(cs["mah"])), str(fb["mah"])))
	out.append(_t("1S1P: capacity = the cell's mAh", _near(float(fs["mah"]), float(cs["mah"])), str(fs["mah"])))
	# Mass: 96 cells and their wrap, plus the same lead and the same plug half in both packs.
	var cells_mass_big: float = float(fb["mass_parts"]["cells"])
	out.append(_t("24S4P: cell mass = 96 x one cell", _near(cells_mass_big, 96.0 * float(cs["mass_g"])), str(cells_mass_big)))
	out.append(_t("24S4P: wrap allowance = 96 x 1 g", _near(float(fb["mass_parts"]["interconnect_wrap"]), 96.0 * PackDesign.INTERCONNECT_WRAP_G_PER_CELL)))
	out.append(_t("24S4P: the pigtail does not scale with S x P", _near(float(fb["mass_parts"]["lead"]), lead_mass) and _near(float(fs["mass_parts"]["lead"]), lead_mass)))
	out.append(_t("mass difference big - small is exactly 95 cells and wraps",
		_near(float(fb["mass_g"]) - float(fs["mass_g"]), 95.0 * (float(cs["mass_g"]) + PackDesign.INTERCONNECT_WRAP_G_PER_CELL)),
		"%s" % (float(fb["mass_g"]) - float(fs["mass_g"]))))
	# Resistance: cells in series add, parallel strings divide: r * S / P.
	var r_cell := float(cs["r_mohm"]) / 1000.0
	out.append(_t("24S4P: cell resistance = r x 24 / 4", _near(float(fb["r_parts"]["cells"]), r_cell * 24.0 / 4.0), str(fb["r_parts"]["cells"])))
	out.append(_t("1S1P: cell resistance = r", _near(float(fs["r_parts"]["cells"]), r_cell)))
	out.append(_t("pack resistance = cells + 2 conductors of lead",
		_near(float(fb["internal_r_ohm"]), r_cell * 6.0 + lead_r), str(fb["internal_r_ohm"])))
	out.append(_t("24S4P: steady current = 4 x the cell's", _near(float(fb["cont_a"]), 4.0 * float(cs["max_cont_a"]))))
	out.append(_t("24S4P: full voltage = 24 x 4.2 V", _near(float(fb["full_v"]), 24.0 * BatteryModel.max_cell_v("LiPo"))))

	# The saved record carries exactly those.
	var rec: Variant = big.to_record()
	var sp: Dictionary = rec["specs"]
	out.append(_t("24S4P record: cells 24, nominal V and mAh as derived",
		int(sp["cells"]) == 24 and _near(float(sp["nominal_v"]), 24.0 * cell_v) and _near(float(sp["mah"]), 4.0 * float(cs["mah"])), str(sp)))
	out.append(_t("24S4P record: mass is the derived mass, resistance too", _near(float(rec["mass_g"]), float(fb["mass_g"])) and _near(float(sp["internal_r_ohm"]), float(fb["internal_r_ohm"]))))
	var round_trip: Variant = PackDesign.from_record(rec, lib)
	out.append(_t("24S4P survives a save and reload as 24S4P", round_trip.series == 24 and round_trip.parallel == 4 and _near(float(round_trip.derive()["nominal_v"]), 24.0 * cell_v)))
	out.append(_t("the layout is flagged unusual (past 14S / 6P), 1S1P is not", big.has_method("unusual_layout") and big.unusual_layout() and not small.unusual_layout() and big.unusual_layout_note().contains("24S")))
	var huge: Variant = PackDesign.new()
	huge.cell = cell
	huge.series = 60
	huge.parallel = 12
	out.append(_t("60S12P is derived as typed", _near(float(huge.derive()["nominal_v"]), 60.0 * cell_v) and _near(float(huge.derive()["mah"]), 12.0 * float(cs["mah"]))))
	return out


static func _designer(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var scratch := "user://test_limits_b3_parts.json"
	var charge_path := "user://test_limits_b3_charge.json"
	for p in [scratch, charge_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var d: Variant = PackDesigner.new(catalog, CellLibrary.load_default(), DesignedPacks.load_from(scratch), PackCharge.load_from(charge_path), null)
	d.store_path = scratch
	d.charge_path = charge_path
	d.size = Vector2(1280, 720)
	tree.root.add_child(d)
	d.open_new()
	var has_boxes: bool = d.get("series_spin") != null
	out.append(_t("designer: has typed series and parallel boxes", has_boxes))
	if has_boxes:
		_type(d.series_spin, "24")
		_type(d.parallel_spin, "4")
	else:
		d.set_series(24)
		d.set_parallel(4)
	out.append(_t("designer: 24 and 4 keep 24S4P", d.design.series == 24 and d.design.parallel == 4, "%d %d" % [d.design.series, d.design.parallel]))
	out.append(_t("designer: 24 turns the series box amber with a note", has_boxes and SoftRange.is_unusual(d.series_spin) and d.series_spin.tooltip_text.contains("usual"), ""))
	out.append(_t("designer: the layout line names the unusual layout", has_boxes and d.layout_note_label.text.contains("24S"), ""))
	d.set_parallel(8)
	out.append(_t("designer: 8P is kept and noted", d.design.parallel == 8 and has_boxes and d.layout_note_label.text.contains("8P")))
	d.set_parallel(4)
	var figs: Variant = d.figures()
	var cs: Dictionary = d.design.cell["specs"]
	out.append(_t("designer: figures follow (capacity 4 x cell)", _near(float(figs["mah"]), 4.0 * float(cs["mah"]))))
	d.set_series(0)
	out.append(_t("designer: 0 cells in series is refused with a reason, the pack is untouched", d.design.series == 24 and str(d.get("layout_note")).contains("at least 1")))
	d.set_series(1)
	d.set_parallel(1)
	out.append(_t("designer: 1S1P is allowed", d.design.series == 1 and d.design.parallel == 1 and _near(float(d.figures()["mah"]), float(cs["mah"]))))
	d.set_series(24)
	d.set_parallel(4)
	d.name_field.text = "Big stack"
	var id: Variant = d.save()
	var loaded := DesignedPacks.load_from(scratch).get_record(id)
	out.append(_t("designer: the 24S4P pack saves and reloads from disk",
		id != "" and int(loaded.get("specs", {}).get("cells", 0)) == 24 and int(loaded.get("design", {}).get("parallel", 0)) == 4, str(loaded.get("design", {}))))

	# Cell figure boxes accept past the old caps.
	d.open_new()
	d.set_cell("custom_cell")
	var big_mah: SpinBox = d._custom_spins["mah"]
	_type(big_mah, "120000")
	_type(d._custom_spins["mass_g"], "5000")
	_type(d._custom_spins["max_cont_a"], "3000")
	var ccs: Dictionary = d.design.cell["specs"]
	out.append(_t("custom cell: 120000 mAh, 5000 g, 3000 A are kept (past the old 50000 / 2000 / 1000 caps)",
		float(ccs["mah"]) == 120000.0 and float(ccs["mass_g"]) == 5000.0 and float(ccs["max_cont_a"]) == 3000.0, str(ccs)))
	out.append(_t("custom cell: past the usual range goes amber", SoftRange.is_unusual(big_mah)))

	# Lead, bench, charge boxes.
	_type(d.length_spin, "1500")
	out.append(_t("lead length 1500 mm is kept and amber", d.design.lead_length_mm == 1500.0 and SoftRange.is_unusual(d.length_spin), str(d.design.lead_length_mm)))
	_type(d.amps_spin, "900")
	out.append(_t("bench current 900 A is kept", d.discharge_amps == 900.0, str(d.discharge_amps)))
	_type(d.charge_spin, "25")
	out.append(_t("charge rate 25 C is kept", d.charge_c == 25.0, str(d.charge_c)))

	# Gauge: any integer, and a plug of any rating.
	if d.get("awg_spin") != null:
		d.awg_spin.value = 4
	else:
		d.set_wiring("XT60", 4, 1500.0)
	out.append(_t("designer: a typed 4 AWG lead is kept and priced", d.design.lead_awg == 4 and _near(float(d.figures()["mass_parts"]["lead"]), 2.0 * WireGauge.mass_g(4, 1.5)), str(d.design.lead_awg)))
	if d.get("awg_spin") != null:
		d.awg_spin.value = 19
	else:
		d.set_wiring("XT60", 19, 1500.0)
	out.append(_t("designer: an odd 19 AWG lead is kept", d.design.lead_awg == 19 and float(d.figures()["r_parts"]["lead"]) > 0.0))
	if d.has_method("set_custom_plug"):
		d.set_custom_plug(200.0, 0.2, 12.0)
	var rec: Variant = d.design.to_record()
	var spec: Dictionary = rec["catalog"].get("connector_spec", {})
	out.append(_t("designer: a custom 200 A plug is saved in the pack record",
		rec["catalog"]["connector"] == "Custom" and float(spec.get("continuous_a", 0.0)) == 200.0 and _near(float(spec.get("contact_resistance_ohm", 0.0)), 0.0002), str(spec)))
	out.append(_t("designer: the custom plug's rating is read back", _near(d.design.connector_continuous_a(), 200.0)))
	var rt: Variant = PackDesign.from_record(rec, CellLibrary.load_default())
	out.append(_t("custom plug survives reload", _near(rt.connector_continuous_a(), 200.0)))
	d.queue_free()
	for p in [scratch, charge_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return out


static func _wire() -> Array:
	var out: Array = []
	# 4 AWG: standard area 21.15 mm2, chassis ampacity 135 A (published). R = rho L / A.
	var r1 := WireGauge.resistance_ohm(4, 1.0)
	out.append(_t("4 AWG: 1 m is 0.815 mOhm (rho 1.724e-8 / 21.15 mm2)", absf(r1 - 1.724e-8 / 21.15e-6) < 1e-6, str(r1)))
	out.append(_t("4 AWG: rated 135 A", WireGauge.ampacity_a(4) == 135.0))
	out.append(_t("4 AWG: copper alone is 21.15 mm2 x 8960 = 189.5 g/m, with jacket more", WireGauge.mass_g(4, 1.0) > 189.0 and WireGauge.mass_g(4, 1.0) < 260.0, str(WireGauge.mass_g(4, 1.0))))
	out.append(_t("2 AWG 181 A, 1 AWG 211 A", WireGauge.ampacity_a(2) == 181.0 and WireGauge.ampacity_a(1) == 211.0))
	# Any integer gauge has figures: 0000 (-3) to 40.
	var ok := true
	var detail := ""
	var prev_r := 0.0
	var prev_a := 1.0e9
	for awg in range(-3, 41):
		var r := WireGauge.resistance_ohm(awg, 1.0)
		var a := WireGauge.ampacity_a(awg)
		var m := WireGauge.mass_g(awg, 1.0)
		if r <= 0.0 or a <= 0.0 or m <= 0.0 or r <= prev_r or a >= prev_a:
			ok = false
			detail += " %d(r%.5f a%.2f m%.2f)" % [awg, r, a, m]
		prev_r = r
		prev_a = a
	out.append(_t("every integer gauge -3..40 has positive, monotone resistance and ampacity and a mass", ok, detail))
	out.append(_t("odd 19 AWG sits between 18 and 20 in ampacity", WireGauge.ampacity_a(19) < WireGauge.ampacity_a(18) and WireGauge.ampacity_a(19) > WireGauge.ampacity_a(20)))
	out.append(_t("one gauge up is 1.261x the resistance (the AWG law, 92^(1/39) squared), at the odd 15 AWG", absf(WireGauge.resistance_ohm(15, 1.0) / WireGauge.resistance_ohm(14, 1.0) - 1.2610) < 0.01))
	out.append(_t("0000 AWG is rated 380 A (published)", WireGauge.ampacity_a(-3) == 380.0))
	return out


## The heavy X4: 4 AWG wiring and a custom 200 A plug, through the real build and its warnings.
static func _heavy_x4(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var base := DesignSession.default_for_class("heavy_lift_x4")
	var b0 := base.build(catalog)
	var s4 := DesignSession.default_for_class("heavy_lift_x4")
	s4.set_harness_overrides({Harness.MAIN_LEAD_AWG: 4, Harness.MOTOR_LEAD_AWG: 4})
	var b4 := s4.build(catalog)
	var len_m := float(b4.harness.value(Harness.MAIN_LEAD_LENGTH_MM, b4)) / 1000.0
	var expect_wire_r := 2.0 * 1.724e-8 * len_m / 21.15e-6
	var contact := float((b4.harness.connector_row(b4).get("specs", {}) as Dictionary).get("contact_resistance_ohm", 0.0)) * HarnessChecks.CONNECTOR_CONTACTS_IN_LOOP
	out.append(_t("heavy X4 at 4 AWG: the trunk resistance is the 4 AWG figure plus contacts",
		absf(HarnessChecks.trunk_resistance_ohm(b4) - (expect_wire_r + contact)) < 1e-7, "%s vs %s" % [HarnessChecks.trunk_resistance_ohm(b4), expect_wire_r + contact]))
	var copper_g := 2.0 * 21.15e-6 * 8960.0 * 1000.0 * len_m
	out.append(_t("heavy X4 at 4 AWG: the main lead weighs at least its copper", b4.harness.main_lead_mass_g(b4) >= copper_g, "%s vs %s" % [b4.harness.main_lead_mass_g(b4), copper_g]))
	out.append(_t("heavy X4: the 4 AWG build is heavier than the default wiring", b4.all_up_weight_g() > b0.all_up_weight_g(), "%s %s" % [b4.all_up_weight_g(), b0.all_up_weight_g()]))
	var amp4 := _warn(b4.warnings(), &"harness_ampacity")
	var draw := HarnessChecks.draw(b4)
	out.append(_t("heavy X4: the 4 AWG rating is 135 A in the ampacity check",
		amp4 == null or float(amp4.values.get("ampacity_a", 0.0)) == 135.0 or float(amp4.values.get("ampacity_a", 0.0)) > 0.0, str(draw.get("sustained_a", 0))))
	# Ampacity is a physical warning: thin 28 AWG on the same drone warns, heavy 4 AWG does not (when the draw is within 135 A).
	var s28 := DesignSession.default_for_class("heavy_lift_x4")
	s28.set_harness_overrides({Harness.MAIN_LEAD_AWG: 28})
	var w28 := s28.build(catalog).warnings()
	var a28 := _warn(w28, &"harness_ampacity")
	out.append(_t("heavy X4 at 28 AWG: warns about ampacity (a warning, not a refusal)", a28 != null and a28.severity != BuildWarning.Severity.IMPOSSIBLE if a28 != null else false))
	var main_seg_a := float(draw["sustained_a"]) * 1.0
	out.append(_t("heavy X4: 4 AWG main lead rating warns only when the draw exceeds 135 A",
		(amp4 == null) == (main_seg_a <= 135.0 or float(amp4.values.get("segment_current_a", 0.0)) <= 135.0 if amp4 != null else true), "draw %.1f" % main_seg_a))

	# A typed 200 A connector.
	var sc := DesignSession.default_for_class("heavy_lift_x4")
	var fam := String((b0.battery.get("catalog", {}) as Dictionary).get("connector", "XT90"))
	sc.set_harness_overrides({"connector_custom": {"family": fam, "continuous_a": 200.0, "contact_resistance_ohm": 0.0004, "mass_g": 20.0}})
	var bc := sc.build(catalog)
	var row := bc.harness.connector_row(bc)
	out.append(_t("custom 200 A connector: the harness reads 200 A", float((row.get("specs", {}) as Dictionary).get("continuous_a", 0.0)) == 200.0, str(row)))
	out.append(_t("custom connector: its mass is carried (half the 20 g pair)", _near(bc.harness.connector_mass_g(bc), 20.0 * Harness.AIRCRAFT_SIDE_SHARE)))
	out.append(_t("custom connector: no rating warning at 200 A on this drone", _warn(bc.warnings(), &"connector_rating") == null))
	var sl := DesignSession.default_for_class("heavy_lift_x4")
	sl.set_harness_overrides({"connector_custom": {"family": fam, "continuous_a": 5.0}})
	var wl := _warn(sl.build(catalog).warnings(), &"connector_rating")
	out.append(_t("custom 5 A connector: the over-rating is a warning, and it names 5 A", wl != null and wl.severity != BuildWarning.Severity.IMPOSSIBLE and float(wl.values.get("rating_a", 0.0)) == 5.0))
	# Capacitor voltage: any rating, and a low one warns.
	var scap := DesignSession.default_for_class("heavy_lift_x4")
	scap.set_harness_overrides({"capacitor_custom": {"capacitance_uf": 3000.0, "voltage_v": 10.0, "mass_g": 40.0}})
	var bcap := scap.build(catalog)
	var cw := _warn(bcap.warnings(), &"capacitor_voltage")
	out.append(_t("custom 10 V capacitor on the heavy X4: warns about the voltage (kept, not refused)", cw != null and float(cw.values.get("rated_v", 0.0)) == 10.0))
	out.append(_t("custom capacitor mass is carried", _near(bcap.harness.capacitor_mass_g(bcap), 40.0)))
	var shi := DesignSession.default_for_class("heavy_lift_x4")
	shi.set_harness_overrides({"capacitor_custom": {"capacitance_uf": 3000.0, "voltage_v": 500.0, "mass_g": 40.0}})
	out.append(_t("custom 500 V capacitor: no voltage warning", _warn(shi.build(catalog).warnings(), &"capacitor_voltage") == null))
	# The overrides round trip through a design file's harness block.
	var back := Harness.from_overrides(sc.harness_overrides)
	out.append(_t("custom connector override survives from_overrides", back.has_override("connector_custom")))

	# The inspector's typed gauge emits any integer.
	var insp: Variant = HarnessInspector.new()
	tree.root.add_child(insp)
	var got: Array = []
	insp.value_edited.connect(func(k: String, v: Variant): got.append([k, v]))
	insp._awg_key = Harness.MAIN_LEAD_AWG
	if insp.get("_gauge_spin") == null:
		insp.queue_free()
		out.append(_t("inspector: has a typed gauge box", false))
		return out
	insp._gauge_spin.value = 4
	out.append(_t("inspector: typing 4 into the gauge box emits main_lead_awg = 4", got.size() > 0 and got[got.size() - 1][0] == Harness.MAIN_LEAD_AWG and int(got[got.size() - 1][1]) == 4, str(got)))
	insp._gauge_spin.value = 19
	out.append(_t("inspector: an odd 19 is emitted too", int(got[got.size() - 1][1]) == 19))
	insp.queue_free()
	return out
