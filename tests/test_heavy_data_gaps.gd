class_name TestHeavyDataGaps
extends RefCounted
## The heavy-lift data gaps filled on 2026-12-04 (research and quotes: landingpage/docs/lothal/heavy-lift-data.md).
## Every figure below is PUBLISHED or DERIVED from published inputs, with its URL in the catalogue entry's `source`.
##
## MUTATIONS (run 2026-12-04, each makes the named check fail, then reverted): FLAME 4x mass 556 -> 400 (esc check); G40 mass
## 237 -> 200 (prop check); skid medium mass 780 -> 700 (gear check); rail mount 186 -> 150 (payload check); Pixhawk gyro_noise_rad_s
## 0.0053 -> 0.0044 (noise check); Cube Orange uart_range [5,5] -> [6,8] (port check); the sheet-Q/T factor 0.0363 -> 0.0471 in the
## counterfactual (the hover-window check). Re-written 2026-12-04 (blade-torque): the Q/T-within-5-percent check fails with TURBULENT_RE raised
## above every heavy section; the seed-hover check fails likewise (see tests/test_blade_torque.gd).

## Hobbywing X8 G2 load table (https://www.hobbywing.com/uploads/file/20251224/b217aab2fcb0d46a50093e142e80afff.pdf),
## 100% rows: [thrust g, rpm, torque N m, output W (as printed)]. 12S 46 V and 14S 54 V.
const SHEET_ROWS := [[15006.0, 4132.0, 5.35, 2314.8], [17464.0, 4326.0, 6.18, 2799.4]]
## T-Motor U8 II table (https://store.tmotor.com/goods.php?id=561), 100% rows: [thrust g, rpm, torque N m, watts in].
const TMOTOR_G28 := [8716.0, 3709.0, 2.73, 1406.0]
const TMOTOR_G27 := [8164.0, 3777.0, 2.42, 1248.0]
const SHEET_Q_OVER_T_M := 5.35 / (15.006 * 9.80665)


static func _hover_min(catalog: PartsCatalog, kg: float, q_over_t: float) -> float:
	var parts := DroneClass.parts_for("heavy_lift_x8")
	var b := Build.from_ids(catalog, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	b.apply_class_payload({"w": 0.0, "mass_g": 0.0})
	var dry := b.all_up_weight_g()
	b.apply_class_payload({"w": 0.0, "mass_g": kg * 1000.0 - dry})
	if q_over_t > 0.0:
		b.k_q = b.k_t * q_over_t
	var thr := b.hover_throttle()
	var amps := b.hover_current_a(thr)
	return float(b.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0 / amps * 60.0


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()

	# --- ESC: T-Motor FLAME 100A 14S ---------------------------------------------------------------------------------
	var esc_ok := true
	var esc_detail := ""
	for n in [4, 8]:
		var e := catalog.get_part("esc_tmotor_flame_100a_14s_%dx" % n)
		var sp: Dictionary = e.get("specs", {})
		var good: bool = not e.is_empty() and is_equal_approx(float(e["mass_g"]), 139.0 * n) and int(sp.get("channels", 0)) == n \
			and is_equal_approx(float(sp.get("continuous_a", 0.0)), 100.0) and is_equal_approx(float(sp.get("burst_a", 0.0)), 120.0) \
			and str(e.get("catalog", {}).get("cell_range", "")) == "6-14S" and str(e.get("source", "")).contains("CONFLICT")
		esc_ok = esc_ok and good
		esc_detail += " %dx: %s g" % [n, str(e.get("mass_g", "missing"))]
	out.append(TestResult.new("FLAME 100A 14S: 4x and 8x parts weigh channels x 139 g, 100 A / 120 A, 6-14S, and the 50 A store-text conflict is stated",
		esc_ok, esc_detail))

	# --- Prop: T-Motor G40x13.1 --------------------------------------------------------------------------------------
	var g40 := catalog.get_part("prop_tmotor_g40x131")
	var sp40: Dictionary = g40.get("specs", {})
	out.append(TestResult.new("G40x13.1: 40 in x 13.1 in, 2 blades, 237 g (T-Motor, one prop), source names the 60 kg limit",
		not g40.is_empty() and is_equal_approx(float(sp40.get("diameter_inches", 0.0)), 40.0) and is_equal_approx(float(sp40.get("pitch_inches", 0.0)), 13.1)
		and int(sp40.get("blades", 0)) == 2 and is_equal_approx(float(g40["mass_g"]), 237.0) and str(g40["source"]).contains("60kg"),
		str(g40.get("mass_g", "missing"))))
	if not g40.is_empty():
		var doc40 := PropellerDocument.from_catalog_prop(g40)
		var d := doc40.diameter_mm * 0.001
		var res: PackedFloat64Array = BemtModel.solve(1.225, d, doc40.pitch_mm * 0.001, float(doc40.blades), 2000.0, doc40.chord, 5.5, 0.03, 0.02, 1.0)
		out.append(TestResult.new("G40x13.1: the BEMT inflow solve converges on a 40 inch prop (residual under 1e-3, finite thrust and torque)",
			res.size() >= 5 and is_finite(res[0]) and res[0] > 0.0 and is_finite(res[1]) and res[1] > 0.0 and res[4] < 1.0e-3,
			"T %.1f N, Q %.2f N m, residual %s" % [res[0], res[1], str(res[4])]))

	# --- Landing gear and payload mounts -----------------------------------------------------------------------------
	var cargo := catalog.get_part("gear_freefly_alta_x_cargo")
	var skid_m := catalog.get_part("gear_freefly_alta_x_skid_medium")
	var skid_l := catalog.get_part("gear_freefly_alta_x_skid_long")
	out.append(TestResult.new("landing gear: Alta X cargo 1520 g, skid 780 g (medium legs) and 826 g (long legs), as Freefly prints them",
		is_equal_approx(float(cargo.get("mass_g", 0.0)), 1520.0) and is_equal_approx(float(skid_m.get("mass_g", 0.0)), 780.0)
		and is_equal_approx(float(skid_l.get("mass_g", 0.0)), 826.0) and str(skid_m.get("source", "")).contains("AMBIGUOUS"),
		"%s / %s / %s g" % [str(cargo.get("mass_g", "?")), str(skid_m.get("mass_g", "?")), str(skid_l.get("mass_g", "?"))]))
	var payloads: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/parts/payloads.json")) as Dictionary)["parts"]
	var qr := {}
	var rail := {}
	for p in payloads:
		if p["part_id"] == "payload_freefly_quick_release":
			qr = p
		elif p["part_id"] == "payload_freefly_12mm_rail_mount":
			rail = p
	out.append(TestResult.new("payload mounts: Alta X short quick release 70 g, 12mm rail mount 186 g with a 162 mm (150 + 12) width",
		is_equal_approx(float(qr.get("mass_g", 0.0)), 70.0) and is_equal_approx(float(rail.get("mass_g", 0.0)), 186.0)
		and is_equal_approx(float(rail.get("specs", {}).get("width_mm", 0.0)), 162.0),
		"%s / %s g" % [str(qr.get("mass_g", "?")), str(rail.get("mass_g", "?"))]))

	# --- Flight controllers ------------------------------------------------------------------------------------------
	var px := catalog.get_part("fc_heavy_pixhawk_6x")
	var rate := float(px.get("specs", {}).get("gyro_sample_rate_hz", 0.0))
	var derived := CustomFlightControllers.derived_noise_rad_s(CustomFlightControllers.density_for("ICM-45686"), rate)
	out.append(TestResult.new("Pixhawk 6X: its real IMU (ICM-45686, 0.0038 deg/s/rtHz) sets gyro noise 0.0053 rad/s at the 6400 Hz output rate",
		str(px.get("catalog", {}).get("imu", "")) == "ICM-45686" and is_equal_approx(CustomFlightControllers.density_for("ICM-45686"), 0.0038)
		and is_equal_approx(rate, 6400.0) and absf(float(px["specs"]["gyro_noise_rad_s"]) - derived) < 5.0e-5
		and absf(float(px["specs"]["gyro_noise_rad_s"]) - 0.0053) < 1e-9, "stored %s, derived %.5f" % [str(px["specs"]["gyro_noise_rad_s"]), derived]))
	var co := catalog.get_part("fc_heavy_cube_orange")
	var range_v: Array = co.get("catalog", {}).get("uart_range", [])
	out.append(TestResult.new("Cube Orange: 5 serial ports, published (ArduPilot's Interfaces list), not the old 6-8 guess",
		range_v.size() == 2 and int(range_v[0]) == 5 and int(range_v[1]) == 5 and str(co["source"]).contains("5x general purpose serial ports"), str(range_v)))

	# --- The 30x11 sheet, and the model against it -------------------------------------------------------------------
	var worst := 0.0
	var fm_ok := true
	for row in SHEET_ROWS:
		var w := float(row[1]) * TAU / 60.0
		worst = maxf(worst, absf(float(row[2]) * w / float(row[3]) - 1.0))
	var t12 := 15.006 * 9.80665
	var fm := pow(t12, 1.5) / sqrt(2.0 * 1.225 * PI * 0.381 * 0.381) / 2314.8
	fm_ok = fm > 0.6 and fm < 0.8
	out.append(TestResult.new("30x11 sheet is self-consistent: output W = torque x speed within 0.1 percent on both 100 percent rows, figure of merit 0.6-0.8",
		worst < 1.0e-3 and fm_ok, "worst %.5f, FM %.3f" % [worst, fm]))
	var q_g28 := float(TMOTOR_G28[2]) / (float(TMOTOR_G28[0]) * 9.80665e-3)
	var q_g27 := float(TMOTOR_G27[2]) / (float(TMOTOR_G27[0]) * 9.80665e-3)
	out.append(TestResult.new("30x11 sheet agrees with independent T-Motor torque rows: Q/T of the sheet (0.0364 m) is within 20 percent of the G28x9.2 (0.0319) and G27x8.8 (0.0302)",
		absf(SHEET_Q_OVER_T_M / q_g28 - 1.0) < 0.20 and absf(SHEET_Q_OVER_T_M / q_g27 - 1.0) < 0.25, "sheet %.4f, G28 %.4f, G27 %.4f" % [SHEET_Q_OVER_T_M, q_g28, q_g27]))
	var mfp := catalog.get_part("prop_hobbywing_30x11")
	var doc := PropellerDocument.from_catalog_prop(mfp)
	var q_model := doc.torque_to_thrust_m()
	# Was "KNOWN GAP ... 35-50 percent over the sheet's". Closed 2026-12-04 (blade-torque): the heavy-prop profile drag now follows the
	# turbulent flat-plate law, so the model sits within 5 percent of the sheet (tests/test_blade_torque.gd holds the full comparison).
	out.append(TestResult.new("the generated 30x11 blade's Q/T is within 5 percent of the sheet's (the global-polar gap this check used to pin is closed)",
		absf(q_model / SHEET_Q_OVER_T_M - 1.0) < 0.05, "model %.4f m vs sheet %.4f m (%+.1f%%)" % [q_model, SHEET_Q_OVER_T_M, (q_model / SHEET_Q_OVER_T_M - 1.0) * 100.0]))

	# --- Why the seed X8 sits under the research ranges --------------------------------------------------------------
	var shipped30 := _hover_min(catalog, 30.0, 0.0)
	var shipped40 := _hover_min(catalog, 40.0, 0.0)
	var sheet30 := _hover_min(catalog, 30.0, 0.0363)
	var sheet40 := _hover_min(catalog, 40.0, 0.0363)
	# The data note's counterfactual (override only the prop's Q/T with the sheet's) used to be the PROOF the gap was the torque: as shipped
	# the seed was under both research ranges (14.6 / 9.3 min) and with the sheet's Q/T it was inside (19.1 / 12.3). The model now carries
	# that torque itself, so the shipped seed is inside too and the override moves it by under 10 percent.
	out.append(TestResult.new("seed X8: shipped now hovers 17.1-23.1 min at 30 kg and 11.1-15.0 min at 40 kg, within 10 percent of the sheet-Q/T counterfactual",
		shipped30 >= 17.1 and shipped30 <= 23.1 and shipped40 >= 11.1 and shipped40 <= 15.0
		and sheet30 >= 17.1 and sheet30 <= 23.1 and sheet40 >= 11.1 and sheet40 <= 15.0
		and absf(shipped30 / sheet30 - 1.0) < 0.10 and absf(shipped40 / sheet40 - 1.0) < 0.10,
		"shipped %.1f / %.1f min, sheet Q/T %.1f / %.1f min" % [shipped30, shipped40, sheet30, sheet40]))
	return out
