class_name TestPrintedFrames
extends RefCounted
## Frame item 19: printed and moulded frames. Hand figures for one printed arm (flat, on edge, upright) and one moulded arm, the
## greys, and every planted error proven caught: each plant is switched on, the checks are run again, and at least one must fail.
##
## The hand arm: a uniform plate 60 mm free length, 12 mm wide, 5 mm thick, root fixed, the push at the tip. Its bending stress
## at the root is sigma = 6 F L / (b t^2), so it breaks at F = sigma b t^2 / (6 L) = sigma * 0.012 * 0.005^2 / 0.36 = sigma * 8.333e-7.
##   PLA Basic printed flat:    X-Y tensile 39 MPa (Bambu PLA Basic TDS V2.0, p.2)  -> 32.50 N
##   PLA Basic printed on edge: the stress still runs along the layers, X-Y          -> 32.50 N
##   PLA Basic printed upright: Z tensile 35 MPa, across the layers                  -> 29.17 N
##   PA6-GF30 moulded:          115 MPa conditioned (BASF B3EG6, p.1)                 -> 95.83 N
## Stiffness: flat reads E X-Y 2680 MPa, upright E Z 2160 MPa, so the upright arm's first bending frequency is sqrt(2160/2680)
## = 0.8978 of the flat one's.

const L_M := 0.060
const B_M := 0.012
const T_M := 0.005
const K := B_M * T_M * T_M / (6.0 * L_M)
const PLA := "pla_bambu_basic"
const GF := "glass_filled_nylon"
const PLANTS := ["z_along_layers", "xy_across_layers", "unknown_as_carbon", "infill_ignored", "ribbed_rated",
	"printed_reads_strength_mpa", "z_modulus_ignored", "grey_missing", "caveat_lost", "cut_for_printed"]


static func run() -> Array:
	var out: Array = _checks()
	for p in PLANTS:
		_set_plant(p)
		var failed := 0
		for r in _checks():
			if not (r as TestResult).passed:
				failed += 1
		_set_plant("")
		out.append(TestResult.new("printed frames: the planted error '%s' is caught" % p, failed > 0, "%d checks failed with it" % failed))
	return out


static func _set_plant(p: String) -> void:
	FrameMaterials.plant = p
	PrintedFrame.plant = p


static func _beam(mid: String, orientation := ArmBeam.ORIENT_FLAT, infill := 100.0, shape := ArmBeam.SHAPE_PLATE) -> ArmBeam:
	var mats := FrameMaterials.load_default()
	var beam := ArmBeam.make(L_M, PackedFloat64Array([0.0, L_M]), PackedFloat64Array([B_M, B_M]), T_M, mid, mats, 0.0)
	beam.print_orientation = orientation
	beam.print_infill_pct = infill
	beam.print_shape = shape
	return beam


static func _break_n(beam: ArmBeam) -> float:
	var cap := ArmStrength.capacity(beam, beam.materials)
	return float(cap["break_load_n"]) if bool(cap["known"]) else NAN


static func _near(a: float, b: float, tol := 0.005) -> bool:
	return is_finite(a) and absf(a - b) <= tol * absf(b)


static func _checks() -> Array:
	var out: Array = []
	var mats := FrameMaterials.load_default()
	var flat := _beam(PLA)
	var edge := _beam(PLA, ArmBeam.ORIENT_ON_EDGE)
	var up := _beam(PLA, ArmBeam.ORIENT_UPRIGHT)
	var f_flat := _break_n(flat)
	var f_edge := _break_n(edge)
	var f_up := _break_n(up)
	out.append(TestResult.new("printed frames: PLA arm printed flat breaks at 39 MPa x b t^2/6L = 32.50 N (X-Y record)",
		_near(f_flat, 39.0e6 * K) and flat.strength_answer()["direction"] == ArmBeam.DIR_XY, "%.3f N" % f_flat))
	out.append(TestResult.new("printed frames: the same arm printed on edge still reads X-Y, 32.50 N, and says why",
		_near(f_edge, 39.0e6 * K) and str(edge.strength_answer()["note"]) == ArmBeam.ON_EDGE_NOTE, "%.3f N" % f_edge))
	out.append(TestResult.new("printed frames: printed upright the arm reads Z, 35 MPa, 29.17 N",
		_near(f_up, 35.0e6 * K) and up.strength_answer()["direction"] == ArmBeam.DIR_Z, "%.3f N" % f_up))
	var hz_ratio := up.resonance_hz() / flat.resonance_hz()
	out.append(TestResult.new("printed frames: upright stiffness is E(Z) 2160 MPa, the frequency ratio sqrt(2160/2680) = 0.8978",
		_near(hz_ratio, sqrt(2160.0 / 2680.0), 0.001) and _near(flat.youngs_modulus_pa(), 2.68e9, 0.001), "ratio %.4f" % hz_ratio))
	var gf := _beam(GF)
	var gfa := gf.strength_answer()
	out.append(TestResult.new("printed frames: a moulded PA6-GF30 arm breaks at 115 MPa (BASF B3EG6 conditioned) = 95.83 N, with the moulding caveat",
		_near(_break_n(gf), 115.0e6 * K) and str(gfa["note"]).contains("weld line"), "%.3f N" % _break_n(gf)))
	var low := _beam(PLA, ArmBeam.ORIENT_FLAT, 40.0).strength_answer()
	out.append(TestResult.new("printed frames: printed at 40 % infill is grey (the bars were 100 %), never a scaled figure",
		not bool(low["known"]) and str(low["reason"]).contains("40 % infill"), str(low["reason"])))
	var rib := _beam(PLA, ArmBeam.ORIENT_FLAT, 100.0, ArmBeam.SHAPE_RIBBED).strength_answer()
	out.append(TestResult.new("printed frames: a ribbed or solid printed part is grey: the plate model cannot draw it",
		not bool(rib["known"]) and str(rib["reason"]) == ArmBeam.RIBBED_REASON, str(rib["reason"])))
	var unk := ArmBeam.strength_at(mats, "mystery_resin", 0.0, true)
	out.append(TestResult.new("printed frames: a material not in the table is unknown, grey, never read as carbon",
		mats.process("mystery_resin") == FrameMaterials.PROCESS_UNKNOWN and not bool(unk["known"]) and str(unk["reason"]).contains("never read as carbon"),
		"%s / %s" % [mats.process("mystery_resin"), unk["reason"]]))
	var pa12 := _beam("pa12_sls").strength_answer()
	out.append(TestResult.new("printed frames: PA12 (SLS) has no print-direction record, so it is grey, not its direction-less 48 MPa",
		not bool(pa12["known"]) and str(pa12["reason"]).contains("not sourced"), str(pa12["reason"])))
	# Every tab's not-calculated list.
	var doc := AirframeDocument.new()
	doc.material_id = PLA
	doc.plates.append({"outline": PackedFloat64Array([0, 0, 10, 0, 10, 10]), "print_orientation": ArmBeam.ORIENT_ON_EDGE})
	var pf := PrintedFrame.of(doc, mats)
	var figs: Array = []
	for n in pf["not_calculated"]:
		figs.append(str(n["figure"]))
	out.append(TestResult.new("printed frames: a printed frame greys fatigue, layer splitting and on-edge bolt splitting, each with a reason",
		figs.has(PrintedFrame.FIG_FATIGUE) and figs.has(PrintedFrame.FIG_LAYERS) and figs.has(PrintedFrame.FIG_SPLIT_EDGE)
			and str(pf["cut_text"]).contains("printed, so nothing is cut"), ", ".join(figs)))
	doc.material_id = GF
	var mf := PrintedFrame.of(doc, mats)
	var mfigs: Array = []
	for n in mf["not_calculated"]:
		mfigs.append(str(n["figure"]))
	out.append(TestResult.new("printed frames: a moulded frame greys fatigue and weld lines and carries the moulding caveat",
		mfigs.has(PrintedFrame.FIG_FATIGUE) and mfigs.has(PrintedFrame.FIG_WELD) and (mf["notes"] as Array).size() == 1, ", ".join(mfigs)))
	var saved := AirframeDocument.from_dictionary(doc.to_dictionary())
	doc.print_infill_pct = 60.0
	var saved60 := AirframeDocument.from_dictionary(doc.to_dictionary())
	out.append(TestResult.new("printed frames: orientation and infill are saved and read back",
		AirframeDocument.plate_print_orientation(saved.plates[0]) == ArmBeam.ORIENT_ON_EDGE and is_equal_approx(saved60.print_infill_pct, 60.0),
		"%s / %.0f" % [AirframeDocument.plate_print_orientation(saved.plates[0]), saved60.print_infill_pct]))
	return out
