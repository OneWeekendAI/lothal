class_name TestFrameMode
extends RefCounted
## frame-100 batch A: the frame's first arm mode is COMPUTED from the arm's published section and
## checked against the motor band and the filters.
##
## Every claim has a result that fails when its fix is removed (proved by hand, see the commit):
##   - the hand-derived Rayleigh figure fails if FrameMode is pointed at any other formula or the
##     root fixity, material or section is changed;
##   - "180 Hz is not used" fails if for_build goes back to the scaling law (a frame with no
##     published width would then read a number instead of "not computed");
##   - the overlap checks have a firing and a quiet fixture each.

const REF_FRAME := "frame_5in_freestyle"
const NO_WIDTH_FRAME := "frame_5in_race"


static func _build(frame_id: String) -> Build:
	return Build.from_ids(PartsCatalog.load_default(), frame_id, ReferenceBuild.MOTOR_ID,
		ReferenceBuild.PROPELLER_ID, ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID,
		ReferenceBuild.FC_ID)


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var frame: Dictionary = catalog.get_part(REF_FRAME)
	var motor: Dictionary = catalog.get_part(ReferenceBuild.MOTOR_ID)
	var prop: Dictionary = catalog.get_part(ReferenceBuild.PROPELLER_ID)

	# --- hand-derived, from the published figures, not from ArmBeam ---------------------------
	# Section 12 x 5 mm, arm 110 mm, carbon 3K twill E = 70 GPa, rho = 1525 (materials.json);
	# I = b t^3 / 12; k = 3 E I / L^3, times the root fixity (1.0, the ideal clamp, since FRAME-100 batch A removed the unsourced 0.85); Rayleigh effective mass
	# m_tip + (33/140) m_arm; f = sqrt(k / m) / 2 pi.
	var specs: Dictionary = frame["specs"]
	var b: float = float(specs["arm_width_mm"]) / 1000.0
	var t: float = float(specs["arm_thickness_mm"]) / 1000.0
	var arm_m: float = float(specs["arm_mm"]) / 1000.0
	# The arm bends from where the centre plate holds it (ArmClamp): the shipped 5" drawing's plate is 50 mm wide (x = +-25), so
	# the arm's diagonal leaves it at (25, 25) and the free beam is the rest of the 110 mm.
	var l: float = arm_m - 0.025 * sqrt(2.0)
	var inertia := b * pow(t, 3.0) / 12.0
	var k := 3.0 * 70.0e9 * inertia / pow(l, 3.0) * 1.0
	var m_arm := l * b * t * 1525.0
	var m_tip := (float(motor["mass_g"]) + float(prop["mass_g"])) / 1000.0
	var by_hand := sqrt(k / (m_tip + 33.0 / 140.0 * m_arm)) / TAU

	# The closed form is the UNIFORM arm of a frame that ships no drawing (a twin with another id); the frame that does ship one flies
	# its drawing's own section, checked against the drawing's beam below.
	var twin: Dictionary = frame.duplicate(true)
	twin["part_id"] = "frame_5in_freestyle_undrawn"
	(twin["specs"] as Dictionary)["arm_clamp_mm"] = 25.0 * sqrt(2.0)
	var mode := FrameMode.for_frame(twin, arm_m, m_tip)
	out.append(TestResult.new("frame mode: reference 5\" arm computes", bool(mode["computed"]), str(mode)))
	out.append(TestResult.new("frame mode: matches the hand-derived Rayleigh frequency (%.2f Hz)" % by_hand,
		absf(float(mode["hz"]) - by_hand) < 1.0e-6 * by_hand, "got %.4f" % float(mode["hz"])))
	out.append(TestResult.new("frame mode: arm stiffness is the hand-derived 3EI/L^3 x root fixity",
		absf(float(mode["k_tip_n_per_m"]) - k) < 1.0e-6 * k, "got %.2f want %.2f" % [float(mode["k_tip_n_per_m"]), k]))

	# --- 180 Hz is gone from the sim path -------------------------------------------------------
	var ref := _build(REF_FRAME)
	var vib := VibrationModel.for_build(ref)
	# The sim's mode is the drawing's own beam (slots and holes taken out), the same one the Arms tab reads, loaded with the
	# build's tip mass: not a uniform stand-in.
	var drawn_beam := ArmStrength.beam_from_profile(
		ArmStrength.profile_of(FittedFrame.arm_document(ref.frame), ArmStrength.shared_materials()),
		ArmStrength.shared_materials(), vib.tip_load_kg + SoftMount.mount_mass_kg(vib.soft_mount_m, vib.soft_mount_spec))
	out.append(TestResult.new("frame mode: for_build carries the drawing's computed mode, not 180 and not a uniform arm",
		vib.mode_computed and drawn_beam != null and absf(vib.resonance_hz - drawn_beam.resonance_hz()) < 1.0e-9 * drawn_beam.resonance_hz()
			and absf(vib.resonance_hz - VibrationModel.REFERENCE_RESONANCE_HZ) > 1.0 and absf(vib.resonance_hz - by_hand) > 0.5,
		"%.2f Hz (drawing %.2f, uniform %.2f, anchor %.0f)" % [vib.resonance_hz, drawn_beam.resonance_hz() if drawn_beam != null else 0.0, by_hand, VibrationModel.REFERENCE_RESONANCE_HZ]))
	var bare := _build(NO_WIDTH_FRAME)
	var bare_vib := VibrationModel.for_build(bare)
	out.append(TestResult.new("frame mode: a frame with no published arm width is 'not computed', never 180",
		not bare_vib.mode_computed and bare_vib.resonance_hz == 0.0 and bare_vib.mode_reason == FrameMode.WHY_NO_WIDTH,
		"computed=%s hz=%.2f reason=%s" % [bare_vib.mode_computed, bare_vib.resonance_hz, bare_vib.mode_reason]))
	var ids: Array = []
	for w in bare.warnings():
		ids.append(w.id)
	out.append(TestResult.new("frame mode: the not-computed frame says so in its warnings",
		ids.has(&"frame_mode_not_computed"), str(ids)))
	var moulded := VibrationModel.for_build(_build("frame_65mm_whoop"))
	out.append(TestResult.new("frame mode: a moulded frame says why", not moulded.mode_computed
		and moulded.mode_reason == FrameMode.WHY_MOULDED, moulded.mode_reason))

	# --- overlap warnings: a firing and a quiet fixture each --------------------------------------
	var filters := [{"name": "gyro low-pass", "cutoff_hz": 150.0}]
	var in_band := FrameMode.overlap_warnings(100.0, 80.0, 300.0, 3.0, filters)
	var in_band_ids: Array = []
	for w in in_band:
		in_band_ids.append(w.id)
	out.append(TestResult.new("frame mode: a mode inside hover..max rotation warns",
		in_band_ids.has(&"frame_mode_in_motor_band"), str(in_band_ids)))
	out.append(TestResult.new("frame mode: a mode under the gyro cutoff warns it passes the filter",
		in_band_ids.has(&"frame_mode_below_filter"), str(in_band_ids)))
	var blade_pass := FrameMode.overlap_warnings(400.0, 80.0, 300.0, 3.0, filters)
	var blade_ids: Array = []
	for w in blade_pass:
		blade_ids.append(w.id)
	out.append(TestResult.new("frame mode: a mode inside the blade-passage band warns",
		blade_ids.has(&"frame_mode_in_motor_band"), str(blade_ids)))
	out.append(TestResult.new("frame mode: above the filter cutoff the filter warning stays quiet",
		not blade_ids.has(&"frame_mode_below_filter"), str(blade_ids)))
	out.append(TestResult.new("frame mode: a mode clear of every band and filter is silent",
		FrameMode.overlap_warnings(1500.0, 80.0, 300.0, 3.0, filters).is_empty(), ""))
	out.append(TestResult.new("frame mode: a PT1 passes 1/sqrt(2) at its cutoff",
		absf(FrameMode.pt1_gain(150.0, 150.0) - 1.0 / sqrt(2.0)) < 1.0e-12, ""))

	# --- through the build: the reference 5" against its own motor band ---------------------------
	var hover_hz := ref.rpm_at_throttle(ref.hover_throttle()) / 60.0
	var max_hz := ref.rpm_at_throttle(1.0) / 60.0
	var blades: float = ref.prop_geometry().blades
	var expect_band: bool = (vib.resonance_hz >= hover_hz and vib.resonance_hz <= max_hz) \
		or (vib.resonance_hz >= hover_hz * blades and vib.resonance_hz <= max_hz * blades)
	var ref_ids: Array = []
	for w in ref.warnings():
		ref_ids.append(w.id)
	out.append(TestResult.new("frame mode: the reference build's band warning matches its own rpm band (%.0f Hz vs %.0f-%.0f rotation, x%.0f blade)" % [
			vib.resonance_hz, hover_hz, max_hz, blades],
		ref_ids.has(&"frame_mode_in_motor_band") == expect_band, str(ref_ids)))
	out.append_array(_drawn_frames())
	return out


const DRAWN_CLASS_FRAMES := ["frame_25in_whoop", "frame_35in_freestyle", "frame_4in_freestyle", "frame_5in_freestyle", "frame_6in_long_range", "frame_7in_long_range"]


## One answer for a drawn frame. The six frames that ship a drawing used to be a number on the Arms tab and "not computed:
## arm width is not published" in the sim for five of them, because the sim asked the catalogue for a width the drawing makes moot.
## Both now measure the same drawn arm. Fails if the width / thickness refusals come back in front of the drawing.
static func _drawn_frames() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var materials := ArmStrength.shared_materials()
	for id in DRAWN_CLASS_FRAMES:
		var frame: Dictionary = catalog.get_part(id)
		var tip_kg := 0.045
		var mode := FrameMode.for_frame(frame, float(frame["specs"]["arm_mm"]) / 1000.0, tip_kg)
		var beam := ArmStrength.beam_from_profile(FittedFrame.arm_profile(frame), materials, tip_kg)
		var same: bool = bool(mode["computed"]) and beam != null \
			and absf(float(mode["hz"]) - beam.resonance_hz()) <= 1.0e-9 * beam.resonance_hz() \
			and absf(float(mode["k_tip_n_per_m"]) - beam.k_tip_n_per_m()) <= 1.0e-9 * beam.k_tip_n_per_m()
		out.append(TestResult.new("frame mode: %s's sim mode is the drawn arm the Arms tab measures, not 'not computed'" % id,
			same, "computed=%s hz=%.2f reason=%s" % [mode["computed"], float(mode["hz"]), mode["reason"]]))
		var panel := ArmsDetails.new()
		panel.render(FittedFrame.arm_document(frame))
		var tab_k := str(panel.fact("k_tip")["value"])
		panel.free()
		out.append(TestResult.new("frame mode: %s's sim stiffness reads the same figure as the Arms tab (%s N/m)" % [id, tab_k],
			tab_k == "%.0f" % float(mode["k_tip_n_per_m"]) or (beam != null and tab_k == "%.0f" % (beam.k_tip_n_per_m() * 1.0)),
			"tab %s sim %.1f" % [tab_k, float(mode["k_tip_n_per_m"])]))
		var vib := VibrationModel.for_build(_build(id))
		out.append(TestResult.new("frame mode: %s flies with a computed mode and says nothing of 'not computed'" % id,
			vib.mode_computed and vib.resonance_hz > 0.0 and vib.mode_reason == "", "hz=%.1f reason=%s" % [vib.resonance_hz, vib.mode_reason]))
	var ids: Array = []
	for w in _build("frame_4in_freestyle").warnings():
		ids.append(w.id)
	out.append(TestResult.new("frame mode: the 4 inch no longer warns that its mode is not computed",
		not ids.has(&"frame_mode_not_computed"), str(ids)))
	# The refusal stays for a frame with NO drawing and no published width.
	var undrawn := FrameMode.for_frame(catalog.get_part(NO_WIDTH_FRAME), 0.11, 0.045)
	out.append(TestResult.new("frame mode: a frame with no drawing and no published width is still not computed",
		not bool(undrawn["computed"]) and str(undrawn["reason"]) == FrameMode.WHY_NO_WIDTH, str(undrawn["reason"])))
	return out
