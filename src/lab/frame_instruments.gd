class_name FrameInstruments
extends InstrumentPanel
## The readout beside the frame bench. All the machinery is InstrumentPanel's — read its header.
##
## INERTIA IN kg*m^2 IS NOT THE HEADLINE, AND THAT IS DELIBERATE. A single build's roll inertia is
## a number no builder has an intuition for; quoted large and alone it would be the most impressive
## and least useful thing on the screen. What decides the question is what that inertia DOES —
## how hard the aircraft accelerates when the stick goes over, and how long it takes to get to a
## rate. So the two headline blocks are the felt quantities, and the three inertias are rows under
## them, present because they are the cause and readable because they are next to the effect.
##
## Quoted in g*m^2, the unit the frame's Numbers tab uses, so the same quantity is not two numbers a thousand-fold apart. The
## rows say WHICH aircraft they describe: these are the whole aircraft (frame, motors, props, pack and electronics), Numbers' are
## the frame alone, which is why the two differ.
##
## THE COMPARISON IS THE TEACHING, and it is in the top note rather than in a second column: the
## current build against the 5" reference, with the arm ratio, the leverage ratio and the
## acceleration ratio side by side. That is the arm/torque/inertia exponent argument written out for
## the exact aircraft on the bench, which no general statement about parallel axes achieves.
##
## The bottom note reads the centre of mass off the build (com_note). It used to carry a hardcoded
## caveat instead, because every centre-mounted part was pinned to the origin and the row could only
## ever say zero — a panel row occupied by a limitation of the model. The pack now sits where it is
## strapped, so the row is a measurement and the note explains what the measurement costs.

const ROWS := [
	{"key": "roll_inertia", "label": "Roll inertia, whole aircraft", "tag": SourceTag.ESTIMATE},
	{"key": "pitch_inertia", "label": "Pitch inertia, whole aircraft", "tag": SourceTag.ESTIMATE},
	{"key": "yaw_inertia", "label": "Yaw inertia, whole aircraft", "tag": SourceTag.ESTIMATE},
	{"key": "torque", "label": "Peak torque"},
	{"key": "rate", "label": "Rate now"},
	{"key": "arm", "label": "Arm (centre to motor)"},
	{"key": "weight", "label": "All-up mass", "tag": SourceTag.ESTIMATE},
	{"key": "clearance", "label": "Prop clearance"},
	{"key": "com", "label": "Centre of mass offset", "tag": SourceTag.ESTIMATE},
]

const HEADLINES := [
	{
		"key": "alpha",
		"label": "PEAK ANGULAR ACCELERATION",
		"caption": "The four real motors' torque over this airframe's inertia.",
	},
	{
		"key": "time_to_rate",
		"label": "TIME TO %.0f °/S" % FrameBench.TARGET_RATE_DEG_S,
		"caption": "How long full stick needs to get there: the number a pilot feels.",
	},
]


func _init() -> void:
	super(HEADLINES, ROWS, true)


## Inertia in the unit the whole catalog is legible in. One expression, used by every row and by
## the note, so two places on the same panel cannot quote the same quantity differently.
static func inertia_text(kg_m2: float) -> String:
	return Tpl.unit("%.2f g*m^2" % (kg_m2 * 1000.0))


## The static half: what this airframe IS, and how it compares. Called on a build change rather than
## every frame — nothing here moves during a run.
##
## `comparison` is the reference build's own measured step, or an empty dictionary when the bench is
## already sitting on the reference frame and there is nothing to compare against.
func render_build(bench: FrameBench, comparison: Dictionary) -> void:
	var reading := bench.readings()

	set_value("roll_inertia", inertia_text(reading["inertia_roll_kg_m2"]))
	set_value("pitch_inertia", inertia_text(reading["inertia_pitch_kg_m2"]))
	set_value("yaw_inertia", inertia_text(reading["inertia_yaw_kg_m2"]))
	set_value("arm", "%.0f mm" % reading["arm_mm"])
	# Provenance comes from the one lookup, judged against the fitted frame's record (the same call the Sheet and Print make).
	var arm_tag := SourceTag.field("Arm length", SourceTag.DERIVED, bench.build.frame)
	set_tag("arm", arm_tag)
	set_tag("clearance", SourceTag.field("Prop clearance", SourceTag.DERIVED, {}, [arm_tag]))
	set_value("weight", "%.0f g" % reading["all_up_weight_g"])

	var gap_mm: float = reading["prop_gap_mm"]
	set_value("clearance", "%+.1f mm" % gap_mm)

	# Zero for every build in the catalog, and the note underneath says why rather than letting a
	# reader conclude the aircraft happens to be perfectly balanced.
	set_value("com", "%.1f mm" % reading["com_offset_mm"])

	set_notes(_comparison_text(reading, comparison), com_note(bench.com_offset_m()))


## The arm/torque/inertia argument, for the aircraft actually on the bench.
##
## Three ratios in one sentence, because any one of them alone is the wrong lesson: the longer arm
## has MORE leverage (or the reader concludes long arms are simply weaker), it carries MORE than
## proportionally more inertia (which is the squared term), and it therefore accelerates LESS.
func _comparison_text(reading: Dictionary, comparison: Dictionary) -> String:
	if comparison.is_empty():
		return ("This is the reference build. Its roll inertia is the yardstick the trace compares "
			+ "every other frame against — put a longer or shorter frame under the same parts and "
			+ "watch the second line move.")

	var arm_ratio: float = reading["arm_mm"] / float(comparison["arm_mm"])
	var inertia_ratio: float = reading["inertia_roll_kg_m2"] / float(comparison["inertia_roll_kg_m2"])
	var torque_ratio: float = float(reading["peak_torque_n_m"]) / float(comparison["peak_torque_n_m"]) \
		if float(comparison["peak_torque_n_m"]) > 0.0 else 0.0
	var alpha_ratio: float = float(reading["peak_alpha_rad_s2"]) / float(comparison["peak_alpha_rad_s2"]) \
		if float(comparison["peak_alpha_rad_s2"]) > 0.0 else 0.0

	# Torque is quoted only once a run has produced one; before that the sentence would claim a 0.0x
	# leverage ratio, which is the opposite of what it is there to say.
	if torque_ratio <= 0.0:
		return ("Against the 5\" reference build: %.0f mm of arm to its %.0f (%.2fx), and %.2fx its "
			+ "roll inertia — because the arm is SQUARED in the parallel axis theorem. Run the step "
			+ "to see what that costs.") % [
			reading["arm_mm"], comparison["arm_mm"], arm_ratio, inertia_ratio]

	return ("Against the 5\" reference build: %.2fx the arm, so %.2fx the torque — and %.2fx the "
		+ "roll inertia, because the arm is squared and the leverage is not. Net: it accelerates "
		+ "%.2fx as hard. Longer arms have more leverage and still roll slower.") % [
		arm_ratio, torque_ratio, inertia_ratio, alpha_ratio]


## Said in words, because a "0.0 mm off centre" row is otherwise read as a measurement of a
## perfectly balanced aircraft rather than as a limit of the model.
## What the centre-of-mass row means, for THIS build.
##
## The sentence this replaces was hardcoded, and it was an apology: it told the reader that "the
## centre of mass is the geometric centre for every build in the catalog", because the mass model
## pinned the pack, the boards and the electronics at the origin and sliding the pack on its mount
## moved the picture and not the physics. A panel row occupied by a limitation of the model.
##
## Now it is read off the build. A centred aircraft still says zero — but it says it as a
## measurement, which is why the two branches have to say different things: "balanced" and "the
## model cannot tell you" look identical in a number and must not look identical in words.
##
## Static because it is a pure function of the reading, which is what lets the tests hold it to
## being one — a hardcoded sentence cannot fail a test that asks whether it varies.
static func com_note(com_m: Vector3) -> String:
	if com_m.length() < 1e-6:
		return ("Balanced: the mass sits on the geometric centre. Slide the pack fore or aft, or "
			+ "strap it underneath, and this row moves with it — and so does the inertia the "
			+ "trace above is measuring.")

	var fore_aft := "forward" if com_m.z < 0.0 else "aft"
	return ("%.1f mm %s and %.1f mm %s of the geometric centre. The motors have to hold that "
		+ "offset with differential thrust to hover level, which is thrust not being spent on "
		+ "flying. The camera, VTX and receiver are still lumped at the centre, so the real "
		+ "aircraft is a little further %s than this.") % [
			absf(com_m.z) * 1000.0, fore_aft,
			absf(com_m.y) * 1000.0, "up" if com_m.y > 0.0 else "down",
			fore_aft]


## The live half, once per substep-batch during a run. Everything comes from the bench's own
## readings dictionary; this panel derives nothing.
func render_live(reading: Dictionary) -> void:
	# Nothing measured yet is "—", not a real 0 (T3 pending state).
	var alpha: float = reading["peak_alpha_rad_s2"]
	set_headline("alpha", "—" if alpha <= 0.0 else Tpl.unit("%.0f rad/s^2" % alpha))

	var time_to_rate: float = reading["time_to_rate_s"]
	set_headline("time_to_rate", "—" if time_to_rate < 0.0 else "%.0f ms" % (time_to_rate * 1000.0))

	var torque: float = reading["peak_torque_n_m"]
	set_value("torque", "—" if torque <= 0.0 else Tpl.unit("%.3f N*m" % torque))
	# Empty until the bench has run: "—" (with "after a run"), never a made-up zero.
	set_value("rate", "—" if float(reading["elapsed_s"]) <= 0.0 else Tpl.unit("%.0f deg/s" % reading["rate_deg_s"]))
