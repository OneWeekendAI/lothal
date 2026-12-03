class_name MotorMixer
extends RefCounted
## Standard X-quad mixer: turns normalized throttle + roll/pitch/yaw correction commands
## into a per-motor throttle command. This is the inverse of motor_layout.gd's
## torque_from_motor — it must move motors in the direction that PRODUCES the requested
## sign of roll/pitch/yaw under the coordinate contract, not the direction that looks
## obvious from the motor's own position. See test_torque_signs.gd for the hand-check
## this is built from: extra right-motor thrust yields -Roll, so +roll_cmd DECREASES
## right motors; extra rear-motor thrust yields -Pitch, so +pitch_cmd DECREASES rear motors.
##
## Called from exactly one place: RateModeController, the single inner rate loop.
##
## ## Saturation, and why the naive clamp was a direction-dependent bug
##
## This used to build each motor's command and clamp it to [0, 1] independently. When a
## motor clipped, the requested attitude torque was silently NOT delivered — and how much
## was lost depended on which motors clipped, which depends on the SIGN of the command and
## on where the collective throttle happened to sit. Ask for the same roll authority at 5%
## throttle and at 95% and you got two different aircraft, neither of them the one that was
## tuned. That is a plant asymmetry manufactured by the mixer.
##
## What real firmware does about this is what Betaflight calls AIRMODE, and it is a choice
## about what to sacrifice. Attitude authority and collective throttle cannot both be
## honoured once the commands do not fit in [0, 1]. Attitude wins:
##
##   1. Build the per-motor attitude DELTAS first, with no throttle in them.
##   2. If their spread exceeds the full actuator range, scale all three axes by ONE common
##      factor. One factor rather than per-axis clipping, because that preserves the
##      DIRECTION of the requested torque vector even when its magnitude cannot be met — a
##      roll-and-yaw demand clipped per-axis becomes a DIFFERENT demand, which is how an
##      aircraft ends up doing something the pilot did not ask for at full stick.
##   3. Shift the collective throttle until the deltas fit. The attitude correction is
##      delivered in full; the collective is whatever is left.
##
## Step 2 is a guard rather than a hot path, and it is worth being explicit about why. The
## three mix rows are mutually orthogonal sign patterns, so a full-deflection demand on all
## three axes at once does NOT stack to 3 * MIX_GAIN on every motor: exactly one motor sees
## all three agree (+3) and the other three see +1 each with two cancelling, giving a spread
## of 4 * MIX_GAIN = 0.8, comfortably inside the range. Combined with PIDController clamping
## its own output to +/-1, the scale step never fires at MIX_GAIN = 0.2. It fires the moment
## anyone raises MIX_GAIN past 0.25, which is exactly when silently changing the torque
## direction would be hardest to notice.
##
## THE TRADEOFF, stated plainly: at large stick deflections the aircraft no longer holds the
## throttle it was given. Full three-axis deflection confines the collective to [0.2, 0.4].
## Hover at 29% sits inside that window and is untouched — which is why none of the
## project's oracles moved — but a pilot at 95% throttle throwing the aircraft around gets
## 40%, and drops. That is the correct sacrifice for a freestyle quad, since losing attitude
## authority mid-flip is how you meet the ground. It does mean airmode and altitude hold are
## in direct tension, and an altitude controller added later must be built knowing the mixer
## can overrule it. The alternative — honouring throttle and dropping attitude — is what the
## old code did by accident, and it is the behaviour the pilot reported as the aircraft not
## going where it was pointed.

const MIX_GAIN := 0.2   # fraction of throttle range given to attitude authority

## `config` is the build's `config` decision block. Spin direction is read through
## MotorLayout.spin_map() — the SAME accessor torque_from_motor() uses, per design §5.1: the mixer
## that commands a yaw and the model that produces its torque cannot be allowed to hold two
## different opinions about which way a motor turns.
## `geometry` / `failed` (optional, trailing): a non-quad arrangement, or a quad with motors out, goes through
## the native mix_n with the geometry's pseudo-inverse gains; a standard quad with nothing failed takes the
## unchanged native `mix` path. `failed` lists motor indices (or names) that produce no thrust.
static func mix(throttle: float, roll_cmd: float, pitch_cmd: float, yaw_cmd: float, config: Dictionary = {}, vbat_scale: float = 1.0, geometry: MotorGeometry = null, failed: Array = []) -> Dictionary:
	if geometry != null and (not geometry.standard_quad or not failed.is_empty()):
		var gk := vbat_scale
		var spins_n := MotorLayout.spin_array(config, geometry) if geometry.standard_quad == false else MotorLayout.spin_array(config)
		var gains := geometry.mixer_gains(failed, spins_n)
		var cmds_n := FlightLaw.mix_n(throttle * gk, roll_cmd * gk, pitch_cmd * gk, yaw_cmd * gk, gains)
		var named := {}
		for i in geometry.count:
			named[geometry.names[i]] = cmds_n[i]
		return named
	var spins := MotorLayout.spin_array(config)
	# Battery-voltage compensation (R1.3), computed by the FC from its MEASURED voltage (VbatSensor).
	# B2/P5: Betaflight scales the whole output range, so the scale goes on the collective AND the
	# attitude commands BEFORE the desaturation below; a full motor then lowers the collective and the
	# roll/pitch/yaw differential is kept. (Per-motor min(1, cmd * scale) after the mix clipped only the
	# high motors and ate the differential.) 1.0 is bit-identical to no compensation.
	var k := vbat_scale
	# The three steps described above run in the native core (FlightLaw.mix).
	var cmds := FlightLaw.mix(throttle * k, roll_cmd * k, pitch_cmd * k, yaw_cmd * k, spins)
	return {"M1": cmds[0], "M2": cmds[1], "M3": cmds[2], "M4": cmds[3]}
