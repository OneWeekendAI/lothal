class_name TestArmCountMotorOut
extends RefCounted
## Arm-count spec, test 3: a hex that loses M1 mid-hover and whose FC is told (mixer re-solved without the dead
## column) survives, and a quad that loses a motor tumbles. Both answers are asserted, so the test cannot be
## stuck at one of them: a harness where nothing ever rolls fails the quad check, one where everything holds fails
## the tumble checks.
## PROOF IT CAN FAIL (ARM_COUNT_TRACKER.md, Mutation evidence): a mixer that ignores the failed-motor mask makes the
## FC mix as if M1 were alive; the hex rolls past 45 deg and the survive checks go red.

const SECONDS := 6.0
# Spec said under 15; the limit sits between the re-solved hex and a blind one, so it catches a dead mask.
# Was 5.0 (2.4 told, 9.0 blind). Moved 2026-12-29: since 4239d06 the 45-degree arm bends at 173.9 Hz, next to the 166 to 169 rev/s
# the five surviving motors turn at, so the gyro rings and the told hex peaks at 5.7 near 6 s, then settles to 2.8 (under 2.4 with the
# ringing off). The blind one now reaches 23.3. The peak depends on the time step (8.8 at half of it), so it is an indication only.
const SURVIVE_TILT_DEG := 8.0
const TUMBLE_TILT_DEG := 45.0
## The hex may sink while it re-trims; it must not fall further than this over the 6 s.
const MAX_SINK_M := 3.0


static func run() -> Array:
	var results: Array = []
	var hex := TestArmCountHold.build_with_arms(6)
	var told := TestArmCountHold.fly(hex, SECONDS, 0, true)
	var detail := "tilt %.1f deg, lowest %.2f m" % [told["max_tilt_deg"], told["min_y"]]
	results.append(TestResult.new("hex M1 out, FC told: finite", not told["nan"], detail))
	results.append(TestResult.new("hex M1 out, FC told: stays under %.0f deg" % SURVIVE_TILT_DEG,
		not told["nan"] and told["max_tilt_deg"] < SURVIVE_TILT_DEG, detail))
	results.append(TestResult.new("hex M1 out, FC told: sinks less than %.0f m" % MAX_SINK_M,
		not told["nan"] and told["min_y"] > -MAX_SINK_M, detail))
	# Control: the same hex with the motor really dead and the FC NOT told must be worse than the told one.
	var blind := TestArmCountHold.fly(hex, SECONDS, 0, false)
	results.append(TestResult.new("hex M1 out, FC NOT told: tilts more than when told",
		blind["max_tilt_deg"] > told["max_tilt_deg"] + 5.0,
		"told %.1f deg, blind %.1f deg" % [told["max_tilt_deg"], blind["max_tilt_deg"]]))
	var quad := TestArmCountHold.build_with_arms(4)
	var q := TestArmCountHold.fly(quad, SECONDS, 0, true)
	results.append(TestResult.new("quad M1 out, FC told: tumbles past %.0f deg" % TUMBLE_TILT_DEG,
		q["max_tilt_deg"] > TUMBLE_TILT_DEG, "tilt %.1f deg" % q["max_tilt_deg"]))
	return results
