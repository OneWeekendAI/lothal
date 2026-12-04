class_name TestBladeTorque
extends RefCounted
## The heavy-prop blade torque (rust/src/bemt.rs TURBULENT_RE, 2026-12-04). The global section polar (C_d0 0.03, fitted to 5 inch props)
## made a 30 inch prop's torque 44 percent high; sections above a switch Reynolds number now carry the textbook turbulent flat-plate
## profile drag (2 x 0.074 Re^-0.2, NO fitted coefficient). The only chosen constant is the switch, 2.5e5, which sits in the empty gap
## between the largest light-prop section (1.9e5, the 10x5) and the smallest heavy-lift section (2.7e5). Data and sources:
## landingpage/docs/lothal/heavy-lift-data.md section 7 (Hobbywing X8 G2 and MFP 30x11 sheets, T-Motor U8 II table).
##
## MUTATIONS (run 2026-12-04, each makes the named checks fail, then reverted): TURBULENT_RE 250000 -> 1e9 (the old global polar everywhere:
## the sheet, T-Motor and figure-of-merit checks); TURBULENT_RE -> 5e4 (the light-prop identity check and the Reynolds check);
## TURBULENT_CF_COEFF 0.074 -> 0.10 (sheet and T-Motor bands); the `c_d0 / POLAR_C_D0` factor removed (the polar-scaling check).

const SHEET_12S_Q_OVER_T := 5.35 / (15.006 * 9.80665)
const SHEET_14S_Q_OVER_T := 6.18 / (17.464 * 9.80665)
const MFP_SHEET_Q_OVER_T := 5.1 / (15.0 * 9.80665)
const G28_Q_OVER_T := 2.73 / (8.716 * 9.80665)
const G27_Q_OVER_T := 2.42 / (8.164 * 9.80665)

## Q/T (m) of every light prop on the shelf BEFORE this change (main 1ddf2f8, printed to 6 places). All must be unmoved.
const LIGHT_BEFORE := {
	"prop_16x12x4": 0.005219,
	"prop_25x25x4": 0.007256,
	"prop_3x3x3": 0.007869,
	"prop_35x28x3": 0.008894,
	"prop_5x43x2": 0.010991,
	"prop_5x43x3": 0.011962,
	"prop_5x45x3": 0.011980,
	"prop_5x46x3": 0.011981,
	"prop_5x48x3": 0.011984,
	"prop_5x5x2": 0.011006,
	"prop_nazgul_f5_51x35x3": 0.012023,
	"prop_hq_ethix_s5_5x4x3": 0.011910,
	"prop_gemfan_vannystyle_5136x3": 0.012122,
	"prop_6x4x2": 0.012553,
	"prop_6x45x3": 0.013794,
	"prop_7x35x2": 0.014291,
	"prop_7x4x3": 0.015558,
	"prop_8x45x3": 0.017312,
	"prop_10x5x2": 0.018910,
	"prop_4x25x3": 0.009964,
	"mapper_prop_94x53": 0.017981
}


static func _q_over_t(catalog: PartsCatalog, id: String) -> float:
	return PropellerDocument.from_catalog_prop(catalog.get_part(id)).torque_to_thrust_m()


## A T-Motor G-series prop that is not in the catalogue: the 30x10.5 record with another diameter and pitch, so it gets the same
## generated blade the catalogue's heavy props do.
static func _generated(catalog: PartsCatalog, d_in: float, pitch_in: float) -> float:
	var base: Dictionary = catalog.get_part("prop_30x105x2").duplicate(true)
	base["specs"]["diameter_inches"] = d_in
	base["specs"]["pitch_inches"] = pitch_in
	return PropellerDocument.from_catalog_prop(base).torque_to_thrust_m()


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()

	# --- light props unchanged ---------------------------------------------------------------------------------------
	var worst := 0.0
	var worst_id := ""
	for id in LIGHT_BEFORE:
		var d := absf(_q_over_t(catalog, id) - float(LIGHT_BEFORE[id]))
		if d > worst:
			worst = d
			worst_id = id
	out.append(TestResult.new("blade torque: all %d shelf props of 10 inch and under keep their Q/T to 1e-6 m (the pin holds them bit-exact)" % LIGHT_BEFORE.size(),
		worst < 1.0e-6 and LIGHT_BEFORE.size() == 21, "worst %s off by %.2e m" % [worst_id, worst]))

	# --- heavy props against PUBLISHED torque -------------------------------------------------------------------------
	var q30 := _q_over_t(catalog, "prop_hobbywing_30x11")
	out.append(TestResult.new("blade torque: the 30x11's Q/T is within 5 percent of the Hobbywing X8 G2 sheet (12S 0.0364 m, 14S 0.0361 m)",
		absf(q30 / SHEET_12S_Q_OVER_T - 1.0) < 0.05 and absf(q30 / SHEET_14S_Q_OVER_T - 1.0) < 0.05,
		"model %.4f m, sheet 12S %.4f 14S %.4f" % [q30, SHEET_12S_Q_OVER_T, SHEET_14S_Q_OVER_T]))
	out.append(TestResult.new("blade torque: and within 8 percent of the MFP sheet's own torque (0.0347 m, a different measurement of the same prop)",
		absf(q30 / MFP_SHEET_Q_OVER_T - 1.0) < 0.08, "model %.4f m, MFP sheet %.4f" % [q30, MFP_SHEET_Q_OVER_T]))
	var q28 := _generated(catalog, 28.0, 9.2)
	var q27 := _generated(catalog, 27.0, 8.8)
	out.append(TestResult.new("blade torque: HELD-OUT props the fix never saw: a generated G28x9.2 and G27x8.8 are within 5 percent of T-Motor's published torque (0.0319, 0.0302 m)",
		absf(q28 / G28_Q_OVER_T - 1.0) < 0.05 and absf(q27 / G27_Q_OVER_T - 1.0) < 0.05,
		"G28 model %.4f vs %.4f (%+.1f%%), G27 model %.4f vs %.4f (%+.1f%%)" % [q28, G28_Q_OVER_T, (q28 / G28_Q_OVER_T - 1.0) * 100.0, q27, G27_Q_OVER_T, (q27 / G27_Q_OVER_T - 1.0) * 100.0]))
	var fm := PropellerDocument.from_catalog_prop(catalog.get_part("prop_hobbywing_30x11")).static_figure_of_merit()
	out.append(TestResult.new("blade torque: the 30x11's hover figure of merit is 0.65-0.78 (the sheet's momentum-theory figure is 0.73; it was 0.51)",
		fm > 0.65 and fm < 0.78, "FM %.3f" % fm))
	var all_heavy := true
	var detail := ""
	for id in ["prop_30x105x2", "prop_tmotor_g32x11", "prop_tmotor_hepl_36x12", "prop_tmotor_g40x131"]:
		var q := _q_over_t(catalog, id)
		detail += " %s %.4f" % [id, q]
		all_heavy = all_heavy and q > 0.030 and q < 0.046
	out.append(TestResult.new("blade torque: every other heavy prop (30x10.5, 32x11, 36x12, 40x13.1) sits in the published 0.030-0.046 m band, not the old 0.047-0.062",
		all_heavy, detail))

	# --- it is a Reynolds-number law, not a size class ----------------------------------------------------------------
	# The 30x11's blade with its chord scaled to a 5 inch prop's (Re about 1e5) is in the laminar-separation regime and must keep the
	# light props' high profile drag, so a torque excess comes back even though a fifth of the chord is a fifth of the profile area. A size-class table could not tell the two apart.
	var doc := PropellerDocument.from_catalog_prop(catalog.get_part("prop_hobbywing_30x11"))
	var narrow := PackedFloat64Array()
	for i in doc.chord.size():
		narrow.append(doc.chord[i] if i % 2 == 0 else doc.chord[i] * 0.2)
	var q_narrow := BemtModel.static_torque_to_thrust_m(doc.diameter_mm * 0.001, doc.pitch_mm * 0.001, float(doc.blades), narrow, doc.flown_twist())
	out.append(TestResult.new("blade torque: the same 30 inch blade at a fifth of the chord (Re under 1.7e5) keeps the light-prop drag: Q/T at least 10 percent ABOVE the wide blade's, although it has a fifth of the profile area (a size-class rule would put it below)",
		q_narrow > q30 * 1.10, "narrow %.4f m vs wide %.4f m" % [q_narrow, q30]))

	# --- the caller's C_d0 still scales the new regime -------------------------------------------------------------
	var t1 := BemtModel.solve(1.225, 0.762, 0.2794, 2.0, 3000.0, doc.chord, 5.5, 0.03, 0.02, 1.0)
	var t2 := BemtModel.solve(1.225, 0.762, 0.2794, 2.0, 3000.0, doc.chord, 5.5, 0.06, 0.02, 1.0)
	out.append(TestResult.new("blade torque: doubling the caller's C_d0 raises the 30 inch blade's torque by more than 12 percent (the polar sweep still reaches the heavy regime)",
		t1[1] > 0.0 and t2[1] > t1[1] * 1.12, "%.1f -> %.1f N m" % [t1[1], t2[1]]))
	return out
