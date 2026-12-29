class_name TestF100BatchA
extends RefCounted
## FRAME-100 batch A cleanup. Each result fails when its fix is removed:
##   - a bare VibrationModel.new() reading 180 Hz again (the unsourced anchor as a default);
##   - the bolted-root factor coming back as the unsourced 0.85 (in GDScript or in the Rust law);
##   - the 400 mm warning text claiming an unsourced stiffness limit again.

static func run() -> Array:
	var r: Array = []
	var v := VibrationModel.new()
	r.append(TestResult.new("f100 a: a model with no build has no frame mode (not computed, not 180 Hz)",
		v.resonance_hz == 0.0 and not v.mode_computed and v.mode_reason != "", "hz %s computed %s reason '%s'" % [v.resonance_hz, v.mode_computed, v.mode_reason]))
	r.append(TestResult.new("f100 a: with no mode the modal gain is exactly 1 at the old anchor frequency (no ringing is invented)",
		is_equal_approx(VibrationModel.modal_gain(180.0, v.resonance_hz, v.damping_ratio), 1.0), "gain %s" % VibrationModel.modal_gain(180.0, v.resonance_hz, v.damping_ratio)))
	r.append(TestResult.new("f100 a: the bolted-root fixity is the ideal clamp 1.0 in GDScript and in the Rust law",
		ArmBeam.ROOT_FIXITY_BOLTED == 1.0 and FrameLaw.beam_root_fixity(false) == 1.0 and FrameLaw.beam_root_fixity(true) == 1.0,
		"gd %s rust bolted %s unibody %s" % [ArmBeam.ROOT_FIXITY_BOLTED, FrameLaw.beam_root_fixity(false), FrameLaw.beam_root_fixity(true)]))
	var mats := ArmStrength.shared_materials()
	var mid := AirframeDocument.material_id_for_catalog("carbon fibre")
	var beam := ArmBeam.uniform(0.11, 0.016, 0.004, mid, mats, 0.0365)
	var k := beam.k_tip_n_per_m()
	var hand := 3.0 * mats.modulus_gpa(mid) * 1.0e9 * (0.016 * pow(0.004, 3) / 12.0) / pow(0.11, 3)
	r.append(TestResult.new("f100 a: a bolted arm's stiffness is the hand-worked textbook clamp 3EI/L^3 (no unsourced softening)",
		not beam.unibody and k > 0.0 and absf(k - hand) < 1.0e-6 * hand, "k %s hand %s" % [k, hand]))
	var tier := str(FrameMode.for_frame({}, 0.0, 0.0).get("tier", ""))
	var mode_src := FileAccess.get_file_as_string("res://src/airframe/frame_mode.gd")
	r.append(TestResult.new("f100 a: the mode tier names the ideal-clamp assumption, not a 'guess' of 0.85",
		mode_src.contains("root assumed an ideal clamp") and not mode_src.contains("0.85"), tier))
	var plaus := FileAccess.get_file_as_string("res://src/assembly/frame_plausibility.gd")
	r.append(TestResult.new("f100 a: the 400 mm warning no longer asserts an unsourced stiffness limit; the edge is labelled not sourced",
		not plaus.contains("stops holding a motor still, which") and plaus.contains("NOT SOURCED"), ""))
	return r
