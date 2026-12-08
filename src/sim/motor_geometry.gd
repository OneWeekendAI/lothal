class_name MotorGeometry
extends RefCounted
## The arrangement of thrusters on an aircraft: how many, where, which way each turns, and the
## mixer that follows from that. ONE of these is resolved by Build and handed to the sim, the FC,
## mass and (later) the 3D views, so none of them guesses at "four motors" on its own.
##
## A THRUSTER is one ARM POSITION. A coaxial pair is still one lumped thruster there (so an X8 is
## bit-identical to today); `levels_per_position` says how many motors sit on it, for mass and 3D.
##
## Body frame as everywhere: nose = -Z, +X right, +Y up. An arm angle is measured CLOCKWISE from the
## nose seen from above, so x = sin(a), z = -cos(a), times the arm length.
##
## The standard quad (45/135/225/315, Betaflight M1..M4) is reproduced bit for bit from MotorLayout's
## legacy constants, and its mixer gains are the exact signs the native FlightLaw.mix uses.

const MIX_EPS := 1.0e-9

var count := 4
var names: Array = ["M1", "M2", "M3", "M4"]
## Arm angle per thruster, degrees clockwise from the nose.
var angles_deg := PackedFloat64Array([135.0, 45.0, 225.0, 315.0])
var spins := PackedFloat64Array([1.0, -1.0, -1.0, 1.0])
var is_front: Array = [false, true, false, true]
var is_right: Array = [true, true, false, false]
## Motors stacked on each position (2 = coaxial). Level 0 is the upper/lead motor.
var levels_per_position := 1
## True only for the exact Betaflight X quad: that one uses the native `mix` and the legacy floats.
var standard_quad := true
## Why this arrangement cannot be built, "" when it can (see validate()).
var _invalid_reason := ""

## Non-empty only on a split coaxial geometry (`split_levels`): the arm name of each rotor, uppers first.
var arm_names: Array = []

var _cache_mask: Array = []
var _cache_spins := PackedFloat64Array()
var _cache_gains := PackedFloat64Array()
var _cache_ok := false


static func quad(p_levels_per_position: int = 1) -> MotorGeometry:
	var g := MotorGeometry.new()
	g.levels_per_position = maxi(1, p_levels_per_position)
	return g


## `arm_angles_deg` empty = evenly spaced, the first arm 180/N degrees right of the nose. A count of
## exactly four with no angles is THE quad (Betaflight order); every other arrangement is numbered
## M1..MN clockwise from the smallest angle, spin alternating from +1.
static func from_arms(arm_count: int, arm_angles_deg: Array = [], motors_per_arm: int = 1) -> MotorGeometry:
	var g := MotorGeometry.new()
	g.levels_per_position = maxi(1, motors_per_arm)
	if arm_count < 1:
		g._invalid_reason = "an aircraft needs at least one arm (got %d)" % arm_count
		g.count = 0
		g.names = []
		g.angles_deg = PackedFloat64Array()
		g.spins = PackedFloat64Array()
		g.is_front = []
		g.is_right = []
		g.standard_quad = false
		return g
	if arm_angles_deg.is_empty() and arm_count == 4:
		return quad(motors_per_arm)
	var angles: Array = []
	if arm_angles_deg.is_empty():
		for k in arm_count:
			angles.append(180.0 / arm_count + float(k) * 360.0 / arm_count)
	else:
		if arm_angles_deg.size() != arm_count:
			g._invalid_reason = "arm_angles_deg has %d entries but arm_count is %d" % [arm_angles_deg.size(), arm_count]
		for a in arm_angles_deg:
			if typeof(a) != TYPE_FLOAT and typeof(a) != TYPE_INT:
				g._invalid_reason = "arm_angles_deg holds a non-number"
				break
			if is_nan(float(a)) or is_inf(float(a)):
				g._invalid_reason = "arm_angles_deg holds NaN or infinity"
				break
			angles.append(fposmod(float(a), 360.0))
		if g._invalid_reason == "":
			angles.sort()
	g.count = angles.size() if g._invalid_reason == "" else arm_count
	g.names = []
	g.angles_deg = PackedFloat64Array()
	g.spins = PackedFloat64Array()
	g.is_front = []
	g.is_right = []
	g.standard_quad = false
	if g._invalid_reason != "":
		return g
	for k in angles.size():
		var a: float = angles[k]
		g.names.append("M%d" % (k + 1))
		g.angles_deg.append(a)
		g.spins.append(1.0 if k % 2 == 0 else -1.0)
		g.is_front.append(cos(deg_to_rad(a)) > MIX_EPS)
		g.is_right.append(sin(deg_to_rad(a)) > MIX_EPS)
	return g


## "" when this arrangement can be built, otherwise the reason. `arm_m` is checked when given (>= 0).
func validate(arm_m: float = 1.0) -> String:
	if _invalid_reason != "":
		return _invalid_reason
	if count < 1:
		return "an aircraft needs at least one arm"
	if is_nan(arm_m) or is_inf(arm_m):
		return "the arm length is not a number"
	if arm_m == 0.0:
		return "the arm length is zero"
	return ""


## This coaxial arrangement with every rotor its own thruster: the N uppers ("M1 upper".., arm order), then the N
## lowers ("M1 lower"..), each lower turning against its upper. What a core flies once ONE rotor of a pair is out;
## a healthy aircraft keeps the lumped pairs.
func split_levels() -> MotorGeometry:
	var g := MotorGeometry.new()
	g.standard_quad = false
	g.levels_per_position = 1
	g.count = count * 2
	g.names = []
	g.arm_names = names + names
	g.angles_deg = angles_deg + angles_deg
	g.is_front = is_front + is_front
	g.is_right = is_right + is_right
	g.spins = PackedFloat64Array()
	for lower in 2:
		for i in count:
			g.names.append("%s %s" % [names[i], "lower" if lower == 1 else "upper"])
			g.spins.append(-spins[i] if lower == 1 else spins[i])
	return g


## +1 for a rotor behind the centre, -1 ahead, 0 within 5 % of an arm of the centreline.
func rear_flags(arm_m: float) -> PackedInt32Array:
	var flags := PackedInt32Array()
	var dead_band := 0.05 * maxf(arm_m, 1.0e-6)
	for i in count:
		var z := position_at(i, arm_m).z
		flags.append(1 if z > dead_band else (-1 if z < -dead_band else 0))
	return flags


## Number of motors on the airframe (positions times the motors stacked on each).
func motor_total() -> int:
	return count * levels_per_position


## A motor count as a word in running prose ("four"), a numeral past eight.
static func count_word(n: int) -> String:
	const WORDS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight"]
	return WORDS[n] if n >= 0 and n < WORDS.size() else str(n)


func index_of(motor_name: String) -> int:
	return names.find(motor_name)


## Body-frame hub position of thruster `i` for an arm length, y = 0. The quad returns MotorLayout's
## legacy floats exactly (arm * cos 45 degrees).
func position_at(i: int, arm_m: float) -> Vector3:
	if standard_quad:
		var a := arm_m * cos(deg_to_rad(45.0))
		match i:
			0: return Vector3(a, 0, a)
			1: return Vector3(a, 0, -a)
			2: return Vector3(-a, 0, a)
			3: return Vector3(-a, 0, -a)
	var r := deg_to_rad(angles_deg[i])
	return Vector3(sin(r) * arm_m, 0.0, -cos(r) * arm_m)


func positions_at(arm_m: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in count:
		out.append(position_at(i, arm_m))
	return out


## Per-motor [roll, pitch, yaw] effectiveness, unit arm: the body torque one unit of thrust makes,
## in the project's axis convention (roll = -tau.z, pitch = tau.x, yaw = spin). Spins may be
## overridden (a config's motor_spin); empty = this geometry's own.
func effectiveness(spins_override: PackedFloat64Array = PackedFloat64Array()) -> Array:
	var sp := spins if spins_override.size() != count else spins_override
	var cols: Array = []
	for i in count:
		var p := position_at(i, 1.0)
		cols.append([-p.x, -p.z, sp[i]])
	return cols


## Row-major 3xN mixer gains (roll row, pitch row, yaw row): the pseudo-inverse of the effectiveness
## matrix, each axis normalised to a peak of 1. `failed` lists motor indices that no longer produce
## thrust: their columns are removed, the rest re-inverted, and they get 0 gain. An exact standard
## quad with nothing failed returns the native mixer's own signs.
func mixer_gains(failed: Array = [], spins_override: PackedFloat64Array = PackedFloat64Array()) -> PackedFloat64Array:
	var sp := spins if spins_override.size() != count else spins_override
	if _cache_ok and failed == _cache_mask and sp == _cache_spins:
		return _cache_gains
	var out := PackedFloat64Array()
	out.resize(3 * count)
	if standard_quad and failed.is_empty():
		for i in count:
			out[i] = -1.0 if is_right[i] else 1.0
			out[count + i] = 1.0 if is_front[i] else -1.0
			out[2 * count + i] = sp[i]
	else:
		var live: Array = []
		for i in count:
			if not failed.has(i) and not failed.has(names[i]):
				live.append(i)
		var cols := effectiveness(sp)
		# E E^T (3x3) over the live columns, ridge-regularised so a rank-deficient layout
		# (a single arm, a line of motors, one motor out of a tri) still returns the best it can.
		var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
		for i in live:
			var c: Array = cols[i]
			for a in 3:
				for b in 3:
					m[a][b] += float(c[a]) * float(c[b])
		var ridge := 1.0e-9 * maxf(1.0, float(live.size()))
		for a in 3:
			m[a][a] += ridge
		var inv := _inv3(m)
		for i in live:
			var c: Array = cols[i]
			for a in 3:
				var s := 0.0
				for b in 3:
					s += float(inv[a][b]) * float(c[b])
				out[a * count + i] = s
		for a in 3:
			var peak := 0.0
			for i in count:
				peak = maxf(peak, absf(out[a * count + i]))
			if peak > MIX_EPS:
				for i in count:
					out[a * count + i] /= peak
			else:
				for i in count:
					out[a * count + i] = 0.0
	_cache_mask = failed.duplicate()
	_cache_spins = sp.duplicate()
	_cache_gains = out
	_cache_ok = true
	return out


static func _inv3(m: Array) -> Array:
	var a: float = m[0][0]
	var b: float = m[0][1]
	var c: float = m[0][2]
	var d: float = m[1][0]
	var e: float = m[1][1]
	var f: float = m[1][2]
	var g: float = m[2][0]
	var h: float = m[2][1]
	var i: float = m[2][2]
	var det := a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
	if absf(det) < 1.0e-30:
		return [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	var k := 1.0 / det
	return [
		[(e * i - f * h) * k, (c * h - b * i) * k, (b * f - c * e) * k],
		[(f * g - d * i) * k, (a * i - c * g) * k, (c * d - a * f) * k],
		[(d * h - e * g) * k, (b * g - a * h) * k, (a * e - b * d) * k],
	]
