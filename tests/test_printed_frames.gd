class_name TestPrintedFrames
extends RefCounted
## Frame item 19: printed and moulded frames. Hand figures for one printed arm (flat, on edge, upright) and one moulded arm, the
## greys, and every planted error proven caught: each plant is switched on, the checks are run again, and at least one must fail.
##
## The hand arm: a uniform plate 60 mm free length, 12 mm wide, 5 mm thick, root fixed, the push at the tip. Its bending stress
## at the root is sigma = 6 F L / (b t^2), so it breaks at F = sigma b t^2 / (6 L) = sigma * 0.012 * 0.005^2 / 0.36 = sigma * 8.333e-7.
## Bending is rated on the flexural (ISO 178) bar wherever the sheet gives one (item 19b; it was the tensile bar before):
##   PLA Basic printed flat:    X-Y bending 76 MPa (Bambu PLA Basic TDS V2.0, p.2)  -> 63.33 N (any in-plane angle, 45 deg too)
##   PLA Basic printed on edge: an arm along the standing edge, X-Y                  -> 63.33 N; at 45 deg off that edge: grey
##   PLA Basic printed upright: Z bending 68 MPa, across the layers                  -> 56.67 N; at 45 deg: grey
##   PA6-GF30 moulded:          flexural 180 MPa conditioned (BASF B3EG6, p.2)       -> 150.00 N
##   A pull (bolt splitting a plate) still reads the tensile bar: PLA X-Y 39 MPa.
## Stiffness: flat reads E X-Y 2680 MPa, upright E Z 2160 MPa, so the upright arm's first bending frequency is sqrt(2160/2680)
## = 0.8978 of the flat one's.

const L_M := 0.060
const B_M := 0.012
const T_M := 0.005
const K := B_M * T_M * T_M / (6.0 * L_M)
const PLA := "pla_bambu_basic"
const GF := "glass_filled_nylon"
const PAHT := "paht_cf_bambu"
const PLANTS := ["z_along_layers", "xy_across_layers", "unknown_as_carbon", "infill_ignored", "ribbed_rated",
	"printed_reads_strength_mpa", "z_modulus_ignored", "grey_missing", "caveat_lost", "cut_for_printed", "edge_angle_ignored",
	"flex_ignored", "annealed_grey_missing", "moisture_grey_missing", "basis_missing", "edge_90_as_0",
	"plan_angle_folded", "tolerance_10", "upright_note_lost", "arm_dir_folded", "orient_notes_swapped", "stale_profile_trusted"]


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
	FittedFrame.plant = p


static func _beam(mid: String, orientation := ArmBeam.ORIENT_FLAT, infill := 100.0, shape := ArmBeam.SHAPE_PLATE, angle := 0.0) -> ArmBeam:
	var mats := FrameMaterials.load_default()
	var beam := ArmBeam.make(L_M, PackedFloat64Array([0.0, L_M]), PackedFloat64Array([B_M, B_M]), T_M, mid, mats, 0.0)
	beam.print_orientation = orientation
	beam.print_infill_pct = infill
	beam.print_shape = shape
	beam.cut_angle_deg = angle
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
	out.append(TestResult.new("printed frames: PLA arm printed flat breaks at 76 MPa (X-Y flexural) x b t^2/6L = 63.33 N",
		_near(f_flat, 76.0e6 * K) and flat.strength_answer()["direction"] == ArmBeam.DIR_XY and flat.strength_answer()["basis"] == ArmBeam.BASIS_FLEX, "%.3f N" % f_flat))
	out.append(TestResult.new("printed frames: the same arm printed on edge, along the standing edge, reads X-Y, 63.33 N, and says why",
		_near(f_edge, 76.0e6 * K) and str(edge.strength_answer()["note"]) == ArmBeam.ON_EDGE_NOTE, "%.3f N" % f_edge))
	out.append(TestResult.new("printed frames: printed upright the arm reads Z flexural, 68 MPa, 56.67 N",
		_near(f_up, 68.0e6 * K) and up.strength_answer()["direction"] == ArmBeam.DIR_Z, "%.3f N" % f_up))
	# Item 19b: an X frame's arm at 45 deg. Flat it still lies in the bed plane (X-Y); stood on edge or upright it crosses the layers.
	var x_flat := _beam(PLA, ArmBeam.ORIENT_FLAT, 100.0, ArmBeam.SHAPE_PLATE, 45.0)
	out.append(TestResult.new("printed frames: an X arm at 45 deg printed flat lies in the bed plane: X-Y, 63.33 N",
		_near(_break_n(x_flat), 76.0e6 * K) and x_flat.strength_answer()["direction"] == ArmBeam.DIR_XY, "%.3f N" % _break_n(x_flat)))
	for o in [ArmBeam.ORIENT_ON_EDGE, ArmBeam.ORIENT_UPRIGHT]:
		var xa := _beam(PLA, o, 100.0, ArmBeam.SHAPE_PLATE, 45.0).strength_answer()
		out.append(TestResult.new("printed frames: an X arm at 45 deg printed %s crosses the layers at 45 deg: grey, with the reason" % o,
			not bool(xa["known"]) and str(xa["reason"]).contains("45 deg") and str(xa["reason"]).contains("crosses the layers"), str(xa["reason"])))
	# Item 19c: a standing plate's two plan axes are 90 deg apart, so one lies in the layers and the other runs across them.
	# PAHT-CF on edge (stands on the 0-deg axis): 0-deg arm X-Y 140 MPa -> 116.67 N; 90-deg arm Z 68 MPa -> 56.67 N, never 140.
	var pa0 := _beam(PAHT, ArmBeam.ORIENT_ON_EDGE, 100.0, ArmBeam.SHAPE_PLATE, 0.0)
	var pa90 := _beam(PAHT, ArmBeam.ORIENT_ON_EDGE, 100.0, ArmBeam.SHAPE_PLATE, 90.0)
	out.append(TestResult.new("printed frames: PAHT-CF on edge, 0-deg arm along the bed edge reads X-Y 140 MPa = 116.67 N",
		_near(_break_n(pa0), 140.0e6 * K) and pa0.strength_answer()["direction"] == ArmBeam.DIR_XY, "%.3f N" % _break_n(pa0)))
	out.append(TestResult.new("printed frames: PAHT-CF on edge, 90-deg arm runs across the layers: Z 68 MPa = 56.67 N, not 140",
		_near(_break_n(pa90), 68.0e6 * K) and pa90.strength_answer()["direction"] == ArmBeam.DIR_Z, "%.3f N" % _break_n(pa90)))
	var pu90 := _beam(PAHT, ArmBeam.ORIENT_UPRIGHT, 100.0, ArmBeam.SHAPE_PLATE, 90.0)
	out.append(TestResult.new("printed frames: PAHT-CF upright (stands on the 90-deg axis), 90-deg arm lies in the layers: X-Y 116.67 N",
		_near(_break_n(pu90), 140.0e6 * K) and pu90.strength_answer()["direction"] == ArmBeam.DIR_XY, "%.3f N" % _break_n(pu90)))
	var pull := ArmBeam.strength_at(mats, PLA, 0.0, true, {"orientation": ArmBeam.ORIENT_FLAT, "infill_pct": 100.0, "shape": ArmBeam.SHAPE_PLATE, "load": ArmBeam.LOAD_TENSION})
	out.append(TestResult.new("printed frames: a pull (plate splitting) still reads the tensile bar, X-Y 39 MPa",
		is_equal_approx(float(pull["mpa"]), 39.0) and bool(pull["known"]), str(pull["mpa"])))
	var hz_ratio := up.resonance_hz() / flat.resonance_hz()
	out.append(TestResult.new("printed frames: upright stiffness is E(Z) 2160 MPa, the frequency ratio sqrt(2160/2680) = 0.8978",
		_near(hz_ratio, sqrt(2160.0 / 2680.0), 0.001) and _near(flat.youngs_modulus_pa(), 2.68e9, 0.001), "ratio %.4f" % hz_ratio))
	var gf := _beam(GF)
	var gfa := gf.strength_answer()
	out.append(TestResult.new("printed frames: a moulded PA6-GF30 arm breaks at 180 MPa (BASF B3EG6 flexural, conditioned) = 150.00 N, with the moulding caveat",
		_near(_break_n(gf), 180.0e6 * K) and gfa["basis"] == ArmBeam.BASIS_FLEX and str(gfa["note"]).contains("weld line"), "%.3f N" % _break_n(gf)))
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
		mfigs.has(PrintedFrame.FIG_FATIGUE) and mfigs.has(PrintedFrame.FIG_WELD) and (mf["notes"] as Array).size() == 2
			and str(mf["notes"][0]).contains("weld line") and str(mf["notes"][1]).contains("flexural strength"), ", ".join(mfigs)))
	# Item 19b: annealed bars, dry nylon bars, and which bar bending is rated on, each said on the printed block.
	doc.material_id = PLA
	var pla_nc := PrintedFrame.of(doc, mats)
	var ann := ""
	var wet := false
	for n in pla_nc["not_calculated"]:
		if str(n["figure"]) == PrintedFrame.FIG_AS_PRINTED:
			ann = str(n["reason"])
		wet = wet or str(n["figure"]) == PrintedFrame.FIG_MOISTURE
	out.append(TestResult.new("printed frames: PLA's bars were annealed, so the as-printed strength is grey with the bars' anneal named",
		ann.contains("annealed and dried at 55 C for 8 h") and ann.contains("not published") and not wet, ann))
	out.append(TestResult.new("printed frames: the PLA block says bending is rated on the flexural bar",
		(pla_nc["notes"] as Array).has(PrintedFrame.basis_note(mats, PLA)) and PrintedFrame.basis_note(mats, PLA).contains("flexural strength (ISO 178"), str(pla_nc["notes"])))
	doc.material_id = "paht_cf_bambu"
	var cf := PrintedFrame.of(doc, mats)
	var cf_wet := ""
	for n in cf["not_calculated"]:
		if str(n["figure"]) == PrintedFrame.FIG_MOISTURE:
			cf_wet = str(n["reason"])
	var cf_beam := _beam("paht_cf_bambu")
	out.append(TestResult.new("printed frames: PAHT-CF (dry bars only on its sheet) shows the 140 MPa X-Y figure tagged: dry bars, moisture weakens, not sourced how much",
		cf_wet == PrintedFrame.MOISTURE_REASON and _near(_break_n(cf_beam), 140.0e6 * K), "%s | %.3f N" % [cf_wet, _break_n(cf_beam)]))
	doc.material_id = GF
	var saved := AirframeDocument.from_dictionary(doc.to_dictionary())
	doc.print_infill_pct = 60.0
	var saved60 := AirframeDocument.from_dictionary(doc.to_dictionary())
	out.append(TestResult.new("printed frames: orientation and infill are saved and read back",
		AirframeDocument.plate_print_orientation(saved.plates[0]) == ArmBeam.ORIENT_ON_EDGE and is_equal_approx(saved60.print_infill_pct, 60.0),
		"%s / %.0f" % [AirframeDocument.plate_print_orientation(saved.plates[0]), saved60.print_infill_pct]))
	out.append_array(_item_19d(mats))
	return out


## Item 19d: the choices say what touches the bed; old files keep their meaning; every arm gets a direction row, through the app's
## own path (ArmStrength.arm_set on a drawn Quad I), where a 90-deg arm used to fold onto 0 deg and share the 0-deg arm's beam.
static func _item_19d(mats: FrameMaterials) -> Array:
	var out: Array = []
	out.append(TestResult.new("printed frames 19d: the labels name the edge on the bed",
		ArmBeam.ORIENT_LABEL[ArmBeam.ORIENT_FLAT] == "Flat (face on bed)" and ArmBeam.ORIENT_LABEL[ArmBeam.ORIENT_ON_EDGE] == "Standing, left-right edge on bed"
			and ArmBeam.ORIENT_LABEL[ArmBeam.ORIENT_UPRIGHT] == "Standing, front-back edge on bed", str(ArmBeam.ORIENT_LABEL)))
	# An old file, written before 19d, as raw JSON-shaped text: "on edge" and "upright" load to the same plate on the bed.
	var old: Dictionary = JSON.parse_string('{"material_id": "paht_cf_bambu", "plates": [{"outline": [0, 0, 10, 0, 10, 10], "print_orientation": "on edge"}, {"outline": [0, 0, 10, 0, 10, 10], "print_orientation": "upright"}]}')
	var od := AirframeDocument.from_dictionary(old)
	var o0 := AirframeDocument.plate_print_orientation(od.plates[0])
	var o1 := AirframeDocument.plate_print_orientation(od.plates[1])
	out.append(TestResult.new("printed frames 19d: an old file's on edge / upright load as left-right / front-back edge on the bed",
		o0 == ArmBeam.ORIENT_ON_EDGE and o1 == ArmBeam.ORIENT_UPRIGHT and ArmBeam.edge_angle_deg(o0, 0.0) == 0.0 and ArmBeam.edge_angle_deg(o1, 90.0) == 0.0
			and str(ArmBeam.ORIENT_LABEL[o1]).contains("front-back"), "%s / %s" % [o0, o1]))
	var nf := PrintedFrame.of(od, mats)
	out.append(TestResult.new("printed frames 19d: both standing notes and the grey rule are said",
		(nf["notes"] as Array).has(ArmBeam.ON_EDGE_NOTE) and (nf["notes"] as Array).has(ArmBeam.UPRIGHT_NOTE) and (nf["notes"] as Array).has(ArmBeam.TOLERANCE_NOTE)
			and ArmBeam.UPRIGHT_NOTE.contains("front-back edge"), str(nf["notes"])))
	# The per-plate note and tooltip (ArmBeam.orient_note, the one text the block shows), per choice, against the maths: the edge it
	# names must be the label's, and the arms it says run across the layers (Z) must be the ones whose beam reads Z.
	for o in [ArmBeam.ORIENT_ON_EDGE, ArmBeam.ORIENT_UPRIGHT]:
		var note := ArmBeam.orient_note(o)
		var z_axis := "left-right" if _beam(PAHT, o, 100.0, ArmBeam.SHAPE_PLATE, 0.0).strength_answer()["direction"] == ArmBeam.DIR_Z else "front-back"
		var xy_axis := "front-back" if z_axis == "left-right" else "left-right"
		var edge := "left-right" if str(ArmBeam.ORIENT_LABEL[o]).contains("left-right") else "front-back"
		out.append(TestResult.new("printed frames 19d: the %s note names the %s edge and says %s arms run across the layers (Z)" % [o, edge, z_axis],
			note.contains("on its %s edge" % edge) and note.contains("%s arms run up across them (Z)" % z_axis)
				and note.contains("%s arms lie along the layers (X-Y)" % xy_axis), note))
	var fnote := ArmBeam.orient_note(ArmBeam.ORIENT_FLAT)
	out.append(TestResult.new("printed frames 19d: the flat note says every arm lies in the layers, none across",
		fnote.contains("every arm lies in the layers (X-Y)") and not fnote.contains("(Z)"), fnote))
	var up := _beam("paht_cf_bambu", ArmBeam.ORIENT_UPRIGHT).strength_answer()
	out.append(TestResult.new("printed frames 19d: an upright arm's answer carries the upright note", str(up["note"]) == ArmBeam.UPRIGHT_NOTE, str(up["note"])))
	var tol := _beam("paht_cf_bambu", ArmBeam.ORIENT_ON_EDGE, 100.0, ArmBeam.SHAPE_PLATE, 5.0).strength_answer()
	out.append(TestResult.new("printed frames 19d: an arm 5 deg off the standing edge is grey (only along or across is rated)",
		not bool(tol["known"]) and str(tol["direction"]) == ArmBeam.DIR_LAYER_ANGLE, str(tol["direction"])))
	# A pre-fix save: an edit whose carried arm beam has no plan angle (written before 19d) is never trusted; the reader rates the
	# drawing afresh by the current model, where the 90-deg arm of a plate on edge reads Z (68 MPa), not the folded X-Y.
	var sd := FrameLayouts.build("quad_plus", {})
	sd.material_id = PAHT
	for p in sd.plates:
		(p as Dictionary)["print_orientation"] = ArmBeam.ORIENT_ON_EDGE
	var fresh := ArmStrength.profile_of(sd, mats)
	var old_p: Dictionary = JSON.parse_string(JSON.stringify(fresh))
	old_p.erase("print_angle_deg")
	old_p["cut_angle_deg"] = 0.0
	var used := FittedFrame.carried_profile({"arm_profile": old_p})
	var rated := ArmStrength.beam_from_profile(fresh if used.is_empty() else used, mats)
	out.append(TestResult.new("printed frames: a pre-fix edit's carried beam (no plan angle) is re-rated from the drawing: the weakest arm reads Z",
		used.is_empty() and FittedFrame.carried_profile({"arm_profile": fresh}) == fresh and rated != null and rated.strength_answer()["direction"] == ArmBeam.DIR_Z,
		"stale used: %s; direction %s" % [not used.is_empty(), rated.strength_answer()["direction"] if rated != null else "-"]))
	# A drawn Quad I in PAHT-CF: arms at 0/90/180/270 deg.
	for o in [ArmBeam.ORIENT_ON_EDGE, ArmBeam.ORIENT_UPRIGHT]:
		var d := FrameLayouts.build("quad_plus", {})
		d.material_id = "paht_cf_bambu"
		for p in d.plates:
			(p as Dictionary)["print_orientation"] = o
		var rows: Array = PrintedFrame.arm_directions(d, mats)
		var xy := 0
		var z := 0
		var ok := rows.size() == 4
		for r in rows:
			var lr: bool = absf(fposmod(float(r["angle_deg"]), 180.0)) < 1.0 or absf(float(r["angle_deg"]) - 180.0) < 1.0
			var want := ArmBeam.DIR_XY if lr == (o == ArmBeam.ORIENT_ON_EDGE) else ArmBeam.DIR_Z
			ok = ok and str(r["direction"]) == want and str(r["words"]) != ""
			xy += 1 if str(r["direction"]) == ArmBeam.DIR_XY else 0
			z += 1 if str(r["direction"]) == ArmBeam.DIR_Z else 0
		var aset := ArmStrength.arm_set(d, mats)
		var loads: Array = []
		for a in aset["arms"]:
			loads.append(snappedf(float(a["break_n"]), 0.01))
		out.append(TestResult.new("printed frames 19d: Quad I %s: one direction row per arm, left-right arms %s, front-back %s (2 X-Y, 2 Z)" % [o, "X-Y" if o == ArmBeam.ORIENT_ON_EDGE else "Z", "Z" if o == ArmBeam.ORIENT_ON_EDGE else "X-Y"],
			ok and xy == 2 and z == 2, str(rows)))
		out.append(TestResult.new("printed frames 19d: Quad I %s: the Z arms break lower than the X-Y arms (not one shared beam)" % o,
			loads.size() == 4 and loads.min() < loads.max() * 0.6, str(loads)))
	return out
