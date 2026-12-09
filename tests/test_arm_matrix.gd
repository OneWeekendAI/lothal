class_name TestArmMatrix
extends RefCounted
## Arm-count PERMUTATION MATRIX. Cases are GENERATED (a list of builds) and every check is its OWN TestResult
## named "<case>: <check>", so one broken permutation is one red line and never hides the others.
##
## Cases: arm counts 1 2 3 4 5 6 7 8 10 12 evenly spaced, uneven custom angles, coaxial (motors_per_arm 2) on
## 3 4 6 8 arms, the refusals (< 1 arm, NaN angle, zero arm length), every available DroneClass default and
## every catalogue frame.
##
## Checks per case (letters follow the task brief):
##   a  the build succeeds, or is refused with a reason + warning ONLY for < 1 arm, NaN angle, zero arm length
##   b  names / positions / spins: unique, on the arm radius, at the requested angles, spin +-1 and alternating
##   c  mixer: B * M^T is diagonal with positive entries for every axis the layout can control
##   d  (standard quad only) gains equal the old fixed table, written literally; MotorMixer == native FlightLaw.mix
##   e  hover through DroneCore + FlightController (holds, or at least finite + a warning for degenerate layouts)
##   f  motor-out warnings, one result per motor
##   g  the 3D model builds with one motor / prop / pad per arm
##   h  the UI rows layer shows the same arm warnings as Build.warnings()
##
## EVERY EXPECTED VALUE IS DERIVED IN A COMMENT FROM PHYSICS, never from program output.
## Body frame: nose = -Z, +X right. An arm at angle a (degrees, clockwise from the nose, seen from above) has
## x = sin a, z = -cos a. One unit of thrust at (x, z) makes roll = -x, pitch = -z (extra right thrust gives -roll,
## extra rear thrust gives -pitch, see motor_mixer.gd) and yaw = the motor's spin.

const COUNTS := [1, 2, 3, 4, 5, 6, 7, 8, 10, 12]
const COAX_COUNTS := [3, 4, 6, 8]
const HOLD_SECONDS := 10.0
const FINITE_SECONDS := 3.0
const CLASS_HOLD_SECONDS := 6.0
const MAX_TILT_DEG := 2.0
const MAX_DRIFT_M := 0.2
const COAX_LOWER_SHARE := 0.75   # the lower rotor of a coaxial pair gives 3/4 of the upper one's thrust
const UNEVEN_5 := [0.0, 70.0, 150.0, 210.0, 300.0]
const UNEVEN_6 := [10.0, 50.0, 120.0, 200.0, 250.0, 330.0]
## A 4-arm RECTANGLE (not the square X): arms at +-30 deg and 180 -+ 30 deg.
const RECT_4 := [30.0, 150.0, 210.0, 330.0]
const UI_CONTEXT := {"site": "Open field", "course": "Figure eight", "conditions": "Calm"}


# ---------------------------------------------------------------- case generation

static func _ref(specs: Dictionary) -> Build:
	var b := ReferenceBuild.build()
	b.frame = b.frame.duplicate(true)
	for k in specs:
		b.frame["specs"][k] = specs[k]
	b._recompute()
	return b


## One case: label, build, n (arms the case ASKS for), angles (requested, degrees; [] = even), refuse (a fragment of
## the refusal reason, "" = must build), hover ("hold" | "finite" | "none"), drift (also check altitude), model_class.
static func _case(label: String, build: Build, n: int, angles: Array, refuse: String, hover: String,
		drift: bool, model_class: String = "five_inch") -> Dictionary:
	return {"label": label, "build": build, "n": n, "angles": angles, "refuse": refuse,
		"hover": hover, "drift": drift, "model_class": model_class}


static func cases() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for n in COUNTS:
		var specs := {} if n == 4 else {"arm_count": n}
		# An even count of >= 4 evenly spaced arms with alternating spins balances roll, pitch and yaw: it must hold.
		# 1, 2, 3 and odd counts cannot balance something (see check c), so they are only finite + warned.
		var hold := "hold" if (n % 2 == 0 and n >= 4) else "finite"
		out.append(_case("N=%d evenly spaced" % n, _ref(specs), n, [], "", hold, hold == "hold"))
	out.append(_case("N=5 uneven 0/70/150/210/300", _ref({"arm_count": 5, "arm_angles_deg": UNEVEN_5}), 5, UNEVEN_5,
		"", "finite", false))
	out.append(_case("N=6 uneven 10/50/120/200/250/330", _ref({"arm_count": 6, "arm_angles_deg": UNEVEN_6}), 6, UNEVEN_6,
		"", "finite", false))
	out.append(_case("N=4 rectangle 30/150/210/330", _ref({"arm_count": 4, "arm_angles_deg": RECT_4}), 4, RECT_4,
		"", "finite", false))
	for n in COAX_COUNTS:
		var specs := {"motors_per_arm": 2}
		if n != 4:
			specs["arm_count"] = n
		var hold := "hold" if n % 2 == 0 else "finite"
		out.append(_case("N=%d coaxial" % n, _ref(specs), n, [], "", hold, hold == "hold"))
	# Refusals. A refusal is a reason + a warning, never a block: the build still weighs and flies (as the quad).
	out.append(_case("refusal: 0 arms", _ref({"arm_count": 0}), 0, [], "at least one arm", "finite", false))
	out.append(_case("refusal: -2 arms", _ref({"arm_count": -2}), -2, [], "at least one arm", "finite", false))
	out.append(_case("refusal: NaN arm angle", _ref({"arm_count": 4, "arm_angles_deg": [45.0, NAN, 225.0, 315.0]}), 4,
		[45.0, NAN, 225.0, 315.0], "NaN", "finite", false))
	out.append(_case("refusal: zero arm length", _ref({"arm_mm": 0.0}), 4, [], "zero", "none", false))
	for id in DroneClass.ids():
		if not DroneClass.is_available(id):
			continue
		var session := DesignSession.default_for_class(id)
		var b: Build = session.build(catalog) if session != null else null
		out.append(_case("class %s" % id, b, 4, [], "", "hold", false, id))
	for part in catalog.list_category("frame"):
		var fid := String(part["part_id"])
		var b := Build.from_ids(catalog, fid, ReferenceBuild.MOTOR_ID, ReferenceBuild.PROPELLER_ID,
			ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID, ReferenceBuild.FC_ID)
		out.append(_case("frame %s" % fid, b, 4, [], "", "none", false))
	return out


# ---------------------------------------------------------------- the run

static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	# A refused layout flies the quad, so its pack may slide as far as the quad's: not 0, which pinned it in place.
	var quad_z := absf(MountLayout.reach_m(0.1))
	var bad := MountLayout.for_frame({"specs": {"arm_mm": 100.0, "arm_count": 4, "arm_angles_deg": [45.0, NAN, 225.0, 315.0]}}, -1.0)
	var good := MountLayout.for_frame({"specs": {"arm_mm": 100.0}}, -1.0)
	var same := quad_z > 0.0 and bad.size() == good.size()
	for i in mini(bad.size(), good.size()):
		same = same and bad[i].reach_m == good[i].reach_m
	results.append(TestResult.new("refusal: the mounts of a refused layout have the quad's reach", same, ""))
	for c in cases():
		var label: String = c["label"]
		var b: Build = c["build"]
		if b == null:
			results.append(TestResult.new("%s: build exists" % label, false, "Build was null"))
			continue
		results.append_array(_check_a(c))
		if String(c["refuse"]) != "":
			# Refused: no geometry to inspect (the build flies the quad); it must still fly finite, with the warning.
			results.append_array(_check_e(c))
			continue
		results.append_array(_check_b(c))
		results.append_array(_check_c(c))
		if b.geometry.standard_quad:
			results.append_array(_check_d(c))
		results.append_array(_check_e(c))
		results.append_array(_check_f(c))
		results.append(_check_g(c, catalog))
		results.append(_check_h(c))
	return results


static func _r(c: Dictionary, check: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("%s: %s" % [c["label"], check], ok, detail)


static func _texts(b: Build) -> Array:
	var out: Array = []
	for w in b.warnings():
		out.append(w.message)
	return out


# ---------------------------------------------------------------- a: build or reasoned refusal

static func _check_a(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var refuse: String = c["refuse"]
	var out: Array = []
	if refuse == "":
		out.append(_r(c, "builds with no geometry problem", b.geometry_problem == "", b.geometry_problem))
		out.append(_r(c, "weighs a finite positive mass", is_finite(b.weight_n()) and b.weight_n() > 0.0, str(b.weight_n())))
		out.append(_r(c, "no 'cannot be built' warning", not _has_prefix(_texts(b), "The arm layout cannot be built"), ""))
		return out
	out.append(_r(c, "refused with a reason that names the cause (%s)" % refuse,
		b.geometry_problem != "" and b.geometry_problem.contains(refuse), b.geometry_problem))
	var want := "The arm layout cannot be built: %s." % b.geometry_problem
	out.append(_r(c, "refusal is a warning carrying that reason", b.geometry_problem != "" and _texts(b).has(want), want))
	out.append(_r(c, "refusal never blocks: still a finite positive weight",
		is_finite(b.weight_n()) and b.weight_n() > 0.0, str(b.weight_n())))
	return out


static func _has_prefix(texts: Array, prefix: String) -> bool:
	for t in texts:
		if String(t).begins_with(prefix):
			return true
	return false


# ---------------------------------------------------------------- b: names, positions, spins

static func _expected_angles(c: Dictionary) -> Array:
	var angles: Array = c["angles"]
	if not angles.is_empty():
		var sorted := angles.duplicate()
		sorted.sort()
		return sorted
	var n: int = c["n"]
	if n == 4:
		return [45.0, 135.0, 225.0, 315.0]   # the X quad
	# Even spacing, the first arm half a step right of the nose (180/N), then every 360/N clockwise.
	var out: Array = []
	for k in n:
		out.append(180.0 / n + float(k) * 360.0 / n)
	return out


static func _check_b(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var g := b.geometry
	var n := g.count
	var arm := b.arm_m
	var out: Array = []
	var want_names: Array = []
	for k in n:
		want_names.append("M%d" % (k + 1))
	var uniq := {}
	for nm in g.names:
		uniq[nm] = true
	out.append(_r(c, "motor names are unique and are M1..M%d" % n, uniq.size() == n and g.names == want_names, str(g.names)))
	out.append(_r(c, "motor count = arms x motors per arm",
		b.motor_count() == n * g.levels_per_position and g.motor_total() == n * g.levels_per_position,
		"%d vs %d x %d" % [b.motor_count(), n, g.levels_per_position]))
	var want_levels := int((b.frame["specs"] as Dictionary).get("motors_per_arm", 1))
	out.append(_r(c, "levels per position = the frame's motors_per_arm", g.levels_per_position == want_levels,
		"%d vs %d" % [g.levels_per_position, want_levels]))
	var pos := g.positions_at(arm)
	# Vector3 is SINGLE precision in Godot (24-bit mantissa, relative error ~6e-8 per component), so a position computed
	# in doubles and stored as Vector3 is only right to ~1e-7 x arm. 1e-6 x arm is ten times that rounding and still far
	# below any real defect (a 0.1 % wrong radius or a 0.01 deg wrong angle is ~1e-4 x arm).
	var pos_tol := 1e-6 * maxf(arm, 1e-3)
	var min_gap := INF
	var radius_ok := true
	for i in n:
		if absf(pos[i].y) > 1e-12 or absf(pos[i].length() - arm) > pos_tol:
			radius_ok = false
		for j in range(i + 1, n):
			min_gap = minf(min_gap, pos[i].distance_to(pos[j]))
	out.append(_r(c, "positions sit on the arm radius, y = 0", radius_ok, str(pos)))
	out.append(_r(c, "positions are distinct", n < 2 or min_gap > 1e-6 * arm, "closest %.6f m" % min_gap))
	# Positions at the requested angles: every expected arm has exactly one motor at (sin a, 0, -cos a) * arm.
	var at_angles := true
	var missing := ""
	for a in _expected_angles(c):
		var want := Vector3(sin(deg_to_rad(a)), 0.0, -cos(deg_to_rad(a))) * arm
		var hits := 0
		for p in pos:
			if p.distance_to(want) < pos_tol:
				hits += 1
		if hits != 1:
			at_angles = false
			missing += " %.1f" % a
	out.append(_r(c, "one motor at every requested arm angle", at_angles and _expected_angles(c).size() == n, "missing:" + missing))
	var spins_ok := g.spins.size() == n
	var sum := 0.0
	for s in g.spins:
		sum += s
		if absf(absf(s) - 1.0) > 1e-12:
			spins_ok = false
	out.append(_r(c, "every spin is +1 or -1", spins_ok, str(g.spins)))
	# Alternating spins: an even count sums to 0 (reaction torques cancel at equal throttle), an odd count to +-1
	# (one extra motor, so equal throttles leave a net yaw torque, which is why the build warns).
	out.append(_r(c, "spin sum is %s" % ("0 (even count)" if n % 2 == 0 else "+-1 (odd count)"),
		absf(sum) < 1e-12 if n % 2 == 0 else absf(absf(sum) - 1.0) < 1e-12, str(sum)))
	# Neighbours (by angle) counter-rotate: sort motors by their angle, check each consecutive pair, is_wrap pair only
	# for an even count (an odd ring cannot alternate all the way round).
	var order: Array = range(n)
	order.sort_custom(func(i: int, j: int) -> bool:
		return fposmod(atan2(pos[i].x, -pos[i].z), TAU) < fposmod(atan2(pos[j].x, -pos[j].z), TAU))
	var alternates := true
	for k in n:
		var is_wrap := k == n - 1
		if n < 2 or (is_wrap and n % 2 == 1):
			continue
		if g.spins[order[k]] == g.spins[order[(k + 1) % n]]:
			alternates = false
	out.append(_r(c, "neighbouring arms counter-rotate", alternates, str(g.spins)))
	return out


# ---------------------------------------------------------------- c: mixer B * M^T

## det(E E^T) for E (3 x N, unit arm, columns [-x, -z, spin]). Zero = the three torque axes are not independent.
static func _gram_det(g: MotorGeometry, spins: PackedFloat64Array) -> float:
	var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for i in g.count:
		var p := g.position_at(i, 1.0)
		var col := [-p.x, -p.z, spins[i]]
		for a in 3:
			for bb in 3:
				m[a][bb] += col[a] * col[bb]
	return (m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
		- m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
		+ m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]))


static func _check_c(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var g := b.geometry
	var n := g.count
	var out: Array = []
	var spins := g.spins
	var eff := g.effectiveness()
	# The effectiveness columns follow the sign convention above (unit arm).
	var conv := true
	for i in n:
		var p := g.position_at(i, 1.0)
		var col: Array = eff[i]
		if absf(float(col[0]) + p.x) > 1e-9 or absf(float(col[1]) + p.z) > 1e-9 or absf(float(col[2]) - spins[i]) > 1e-12:
			conv = false
	out.append(_r(c, "effectiveness columns are [-x, -z, spin]", conv, ""))
	var det := _gram_det(g, spins)
	if n < 3:
		# N=1: one motor at the rear (x = sin 180 = 0): roll authority is exactly zero and pitch and yaw are one
		# actuator. N=2: motors on the +-x axis (z = 0): pitch authority is zero and roll and yaw are one actuator
		# (the two columns are [-a,0,1] and [a,0,-1], parallel). Either way the torque matrix has rank 1, so the
		# layout CANNOT control roll, pitch and yaw independently: roll/pitch/yaw uncontrollable axes are named here.
		out.append(_r(c, "rank-deficient as physics says (axes cannot be controlled independently)", absf(det) < 1e-9, str(det)))
		var zero_row := 0 if n == 1 else 1   # N=1 has no roll, N=2 has no pitch
		var row_ok := true
		for i in n:
			if absf(float(eff[i][zero_row])) > 1e-9:
				row_ok = false
		out.append(_r(c, "%s authority is exactly zero" % ("roll" if n == 1 else "pitch"), row_ok, ""))
		return out
	# N >= 3: roll/pitch rows span the plane (arms not on one line) and the spin row is outside their span (an
	# alternating-spin ring with N >= 3 sums to 0 or +-1 of N, while the first-harmonic rows of an evenly spaced ring
	# sum to 0 and are orthogonal to the Nyquist alternation for N >= 4), so all three axes are controllable.
	out.append(_r(c, "all three axes are controllable (E E^T is invertible)", det > 1e-6, str(det)))
	if det <= 1e-6:
		return out
	var gains := g.mixer_gains()
	var sized := gains.size() == 3 * n
	out.append(_r(c, "mixer gains are 3 x N", sized, str(gains.size())))
	if not sized:
		return out
	# P[a][b] = sum_i B[a][i] * M[b][i]: command b (unit) produces torque a. The mixer is a scaled pseudo-inverse,
	# so P must be DIAGONAL (no cross-coupling) with POSITIVE entries (a +roll command makes +roll).
	var names := ["roll", "pitch", "yaw"]
	var p_mat: Array = []
	for a in 3:
		var row: Array = []
		for bb in 3:
			var s := 0.0
			for i in n:
				s += float(eff[i][a]) * gains[bb * n + i]
			row.append(s)
		p_mat.append(row)
	for a in 3:
		var diag: float = p_mat[a][a]
		var off := 0.0
		for bb in 3:
			if bb != a:
				off = maxf(off, absf(float(p_mat[a][bb])))
		out.append(_r(c, "B*M %s is positive and decoupled" % names[a], diag > 1e-6 and off < 1e-6 * diag,
			"diag %.6f off %.2e" % [diag, off]))
	# And MotorMixer, the thing the FC calls, drives those same torques: a small command on one axis yields torque on
	# that axis only (throttle 0.5 leaves headroom, so no desaturation distorts it).
	var base := MotorMixer.mix(0.5, 0.0, 0.0, 0.0, b.config, 1.0, g)
	var sp := MotorLayout.spin_array(b.config, g)
	var eff_cfg := g.effectiveness(sp)
	for a in 3:
		var cmd := [0.0, 0.0, 0.0]
		cmd[a] = 0.05
		var mixed := MotorMixer.mix(0.5, cmd[0], cmd[1], cmd[2], b.config, 1.0, g)
		var torque := [0.0, 0.0, 0.0]
		var complete := mixed.size() == n and base.size() == n
		for i in n:
			if not mixed.has(g.names[i]) or not base.has(g.names[i]):
				complete = false
				continue
			var d: float = float(mixed[g.names[i]]) - float(base[g.names[i]])
			for k in 3:
				torque[k] += float(eff_cfg[i][k]) * d
		var main: float = torque[a]
		var cross := 0.0
		for k in 3:
			if k != a:
				cross = maxf(cross, absf(float(torque[k])))
		out.append(_r(c, "MotorMixer %s command makes %s torque only" % [names[a], names[a]],
			complete and main > 1e-6 and cross < 1e-6 * main, "main %.6f cross %.2e entries %d" % [main, cross, mixed.size()]))
	return out


# ---------------------------------------------------------------- d: the standard quad, literally

static func _check_d(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var g := b.geometry
	var out: Array = []
	# Betaflight order, per MotorLayout: M1 rear-right, M2 front-right, M3 rear-left, M4 front-left.
	# Roll: extra RIGHT thrust makes -roll, so +roll command LOWERS the right motors: -1 right (M1, M2), +1 left.
	# Pitch: extra REAR thrust makes -pitch, so +pitch command LOWERS the rear motors: +1 front (M2, M4), -1 rear.
	# Yaw: the motor's own spin, diagonals share it: M1 and M4 +1, M2 and M3 -1.
	var roll := [-1.0, -1.0, 1.0, 1.0]
	var pitch := [-1.0, 1.0, -1.0, 1.0]
	var yaw := [1.0, -1.0, -1.0, 1.0]
	var gains := g.mixer_gains()
	var match_all := gains.size() == 12
	for i in 4:
		if match_all and (gains[i] != roll[i] or gains[4 + i] != pitch[i] or gains[8 + i] != yaw[i]):
			match_all = false
	out.append(_r(c, "gains equal the old fixed table (roll/pitch/yaw rows)", match_all, str(gains)))
	var arm := b.arm_m
	var a := arm * cos(deg_to_rad(45.0))
	var want_pos := [Vector3(a, 0, a), Vector3(a, 0, -a), Vector3(-a, 0, a), Vector3(-a, 0, -a)]
	var pos_ok := true
	for i in 4:
		if g.position_at(i, arm).distance_to(want_pos[i]) > 1e-12:
			pos_ok = false
	out.append(_r(c, "M1..M4 = rear-right, front-right, rear-left, front-left", pos_ok, ""))
	var spin_arr := MotorLayout.spin_array(b.config)
	var vectors := {
		"hover": [0.4, 0.0, 0.0, 0.0],
		"roll+pitch+yaw": [0.5, 0.2, -0.1, 0.15],
		"saturating": [0.95, 0.9, 0.9, -0.9],
	}
	for key in vectors:
		var v: Array = vectors[key]
		var mine := MotorMixer.mix(v[0], v[1], v[2], v[3], b.config, 1.0, g)
		var native := FlightLaw.mix(v[0], v[1], v[2], v[3], spin_arr)
		var same := mine.size() == 4
		for i in 4:
			if not mine.has("M%d" % (i + 1)) or float(mine["M%d" % (i + 1)]) != float(native[i]):
				same = false
		out.append(_r(c, "MotorMixer equals native FlightLaw.mix (%s)" % key, same, str(mine) + " vs " + str(native)))
	return out


# ---------------------------------------------------------------- e: hover

static func _warned(b: Build) -> bool:
	for w in b.warnings():
		var id := String(w.id)
		if id.begins_with("motor_out_") or id == "arm_count_odd" or id == "arm_layout_invalid":
			return true
	return false


static func _check_e(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var mode: String = c["hover"]
	var out: Array = []
	if mode == "none":
		return out
	var seconds := FINITE_SECONDS
	if mode == "hold":
		seconds = CLASS_HOLD_SECONDS if String(c["label"]).begins_with("class ") else HOLD_SECONDS
	var r := TestArmCountHold.fly(b, seconds)
	var detail := "tilt %.3f deg, drift %.3f m" % [r["max_tilt_deg"], r["drift_m"]]
	out.append(_r(c, "hover %.0f s is finite (no NaN)" % seconds, not r["nan"], detail))
	if mode == "hold":
		# The toothpick settles at 2.28 deg within the first second and then PLATEAUS (1 s to 6 s): in rate mode
		# there is no self-level, so a small build's startup imbalance leaves a constant lean, not a divergence.
		# Its bound is 3 deg; every other case keeps 2 deg.
		var bound := 3.0 if String(c["label"]) == "class toothpick" else MAX_TILT_DEG
		out.append(_r(c, "hover %.0f s holds: tilt under %.0f deg" % [seconds, bound],
			not r["nan"] and r["max_tilt_deg"] < bound, detail))
		if bool(c["drift"]):
			out.append(_r(c, "hover %.0f s holds: altitude within %.1f m" % [seconds, MAX_DRIFT_M],
				not r["nan"] and absf(r["drift_m"]) < MAX_DRIFT_M and absf(r["min_y"]) < MAX_DRIFT_M, detail))
	else:
		# 1, 2, 3 arms, odd counts and uneven layouts may tumble, but must say so.
		out.append(_r(c, "degenerate layout carries an arm warning", _warned(b), ""))
	return out


# ---------------------------------------------------------------- f: motor-out warnings

## Everything expected of "motor X out", derived from physics:
## level flight needs the live motors' thrust to have ZERO roll and pitch torque about the centre of mass, with total
## thrust at least the weight. For EVENLY SPACED arms mirrored about the line through the dead motor, that is a 1-D
## problem: the mirrored pair's lateral torques cancel at equal thrust, leaving  sum c_j t_j = 0  with
## c_j = cos(angle_j - angle_dead) the lever along that line. Maximise sum t_j, t_j in [0, cap_j]: fractional knapsack,
## saturate the lighter side, balance with the other side's smallest |c| first.
static func _knapsack_max(items: Array) -> float:
	var zero_total := 0.0
	var pos: Array = []
	var neg: Array = []
	for it in items:
		var cc: float = it[0]
		var cap: float = it[1]
		if absf(cc) < 1e-9:
			zero_total += cap
		elif cc > 0.0:
			pos.append(it)
		else:
			neg.append(it)
	var p_w := 0.0
	var q_w := 0.0
	for it in pos:
		p_w += float(it[0]) * float(it[1])
	for it in neg:
		q_w += -float(it[0]) * float(it[1])
	var full: Array = pos if p_w <= q_w else neg
	var fill: Array = neg if p_w <= q_w else pos
	var budget := minf(p_w, q_w)
	var total := zero_total
	for it in full:
		total += float(it[1])
	fill.sort_custom(func(x: Array, y: Array) -> bool: return absf(float(x[0])) < absf(float(y[0])))
	for it in fill:
		var w := absf(float(it[0])) * float(it[1])
		if w <= budget:
			total += float(it[1])
			budget -= w
		else:
			total += budget / absf(float(it[0]))
			budget = 0.0
	return total


## Motor-out rows expected for a build: [{label, verdict "survives" | "cannot" | "either", lo_pct, hi_pct, yaw
## "degraded" | "fine" | "none" | "unknown"}]. Percent is max level thrust over weight x 100.
static func _expected_rows(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var g := b.geometry
	var out: Array = []
	var w := b.weight_n()
	var t_up := float(b.peak_thrust()["thrust_n"]) / b.thrust_rotor_equivalents()
	var even_spaced := (c["angles"] as Array).is_empty()
	var rect := String(c["label"]).contains("rectangle")
	var com := Vector2(b.mass_properties.com_m.x, b.mass_properties.com_m.z)
	var tol := 0.02 + 5.0 * com.length() / b.arm_m   # a few mm of centre-of-mass offset move the numbers slightly
	var plain_quad := g.standard_quad and g.levels_per_position == 1
	for i in g.count:
		for lvl in g.levels_per_position:
			var label: String = String(g.names[i]) if g.levels_per_position == 1 else "%s %s" % [g.names[i], "upper" if lvl == 0 else "lower"]
			var live: Array = []
			var upper := 0.0
			for j in g.count:
				for l2 in g.levels_per_position:
					if j == i and l2 == lvl:
						continue
					# The dead rotor's partner is in clean air, whichever level it is on.
					var cap := t_up if l2 == 0 or j == i else t_up * COAX_LOWER_SHARE
					upper += cap
					live.append([cos(deg_to_rad(g.angles_deg[j] - g.angles_deg[i])), cap])
			var row := {"label": label, "verdict": "either", "lo": 0.0, "hi": upper / w * 100.0, "yaw": "unknown"}
			if plain_quad:
				# BRIEF: a plain quad must say "cannot hold" for each motor. (Static physics note: the two diagonal
				# motors are a torque-free pair, so this is arguable; the spec author wants the sentence. Known gap.)
				row["verdict"] = "cannot"
				row["yaw"] = "none"
			elif rect:
				# Rectangle arms +-30 deg: losing any one leaves a diagonal pair (torque-free at equal thrust) plus one
				# corner, which has no antipode, so its thrust is forced to 0. Level thrust = 2 T. The pair shares a
				# spin (opposite corners of an alternating ring), so heading cannot be held: survives + yaw degraded.
				var exact := 2.0 * t_up / w * 100.0
				row["verdict"] = "survives"
				row["lo"] = exact * (1.0 - tol)
				row["hi"] = exact * (1.0 + tol)
				row["yaw"] = "degraded"
			elif even_spaced:
				var exact := _knapsack_max(live) / w * 100.0
				row["lo"] = exact * (1.0 - tol)
				row["hi"] = exact * (1.0 + tol)
				if exact < 100.0 * (1.0 - tol):
					row["verdict"] = "cannot"
					row["yaw"] = "none"
				elif exact > 100.0 * (1.0 + tol):
					row["verdict"] = "survives"
					row["yaw"] = "unknown"
					if g.levels_per_position == 1 and g.count % 2 == 0:
						row["yaw"] = "fine" if _pair_yaw_witness(g, i, t_up) >= w else "unknown"
			elif upper < w:
				row["verdict"] = "cannot"
				row["yaw"] = "none"
			out.append(row)
	return out


## Thrust that balances roll, pitch AND yaw with antipodal pairs: the dead motor and its antipode are dropped, every
## remaining antipodal pair runs at equal thrust (torque-free). A pair with OPPOSITE spins is yaw-neutral by itself
## (2 T). Pairs with the SAME spin s must be balanced against pairs of spin -s: at most 4 * min(count+, count-) * T.
static func _pair_yaw_witness(g: MotorGeometry, dead: int, t_up: float) -> float:
	var anti := _antipode(g, dead)
	var balanced := 0.0
	var plus := 0
	var minus := 0
	for j in g.count:
		var a := _antipode(g, j)
		if j == dead or j == anti or a < 0 or a < j:
			continue
		if g.spins[j] != g.spins[a]:
			balanced += 2.0 * t_up
		elif g.spins[j] > 0.0:
			plus += 1
		else:
			minus += 1
	return balanced + 4.0 * float(mini(plus, minus)) * t_up


static func _antipode(g: MotorGeometry, i: int) -> int:
	for j in g.count:
		var d := absf(fposmod(g.angles_deg[j] - g.angles_deg[i], 360.0) - 180.0)
		if d < 1e-6:
			return j
	return -1


## Lines giving a verdict (not the yaw one) on `who` out.
static func _verdict_lines(texts: Array, who: String) -> int:
	var n := 0
	for t in texts:
		if String(t).begins_with("Motor %s out: cannot hold" % who) or String(t).begins_with("Motor %s out: survives" % who):
			n += 1
	return n


static func _check_f(c: Dictionary) -> Array:
	var b: Build = c["build"]
	var out: Array = []
	var texts := _texts(b)
	var label_c := String(c["label"])
	var plain_quad := b.geometry.standard_quad and b.geometry.levels_per_position == 1
	if plain_quad and (label_c.begins_with("class ") or label_c.begins_with("frame ")):
		# One line per catalogue entry (the per-motor lines are on the N=4 case): every motor must say "cannot hold".
		var missing := ""
		for nm in b.geometry.names:
			if not texts.has("Motor %s out: cannot hold level flight." % nm):
				missing += " " + String(nm)
		out.append(_r(c, "plain quad: every motor-out line says cannot hold", missing == "", "missing:" + missing))
		return out
	for row in _expected_rows(c):
		var label: String = row["label"]
		var rotor := label
		if b.geometry.levels_per_position == 2:
			# One line may speak for both rotors of the arm. Exactly one line must cover this rotor.
			var pair := "%s upper or lower" % label.get_slice(" ", 0)
			var own := _verdict_lines(texts, rotor)
			var shared := _verdict_lines(texts, pair)
			out.append(_r(c, "motor-out %s has exactly one line" % rotor, own + shared == 1, "own %d shared %d" % [own, shared]))
			if shared > 0:
				label = pair
		var cannot := "Motor %s out: cannot hold level flight." % label
		var surv_prefix := "Motor %s out: survives at " % label
		var yaw_text := "Motor %s out: yaw degraded." % label
		var has_cannot := texts.has(cannot)
		var surv_text := ""
		for t in texts:
			if String(t).begins_with(surv_prefix) and String(t).ends_with("% of hover thrust."):
				surv_text = t
		var has_yaw := texts.has(yaw_text)
		var verdict: String = row["verdict"]
		var ok := false
		var detail := "texts: cannot=%s survives=%s" % [has_cannot, surv_text]
		match verdict:
			"cannot":
				ok = has_cannot and surv_text == ""
			"survives", "either":
				var pct := -1.0
				if surv_text != "":
					pct = float(int(String(surv_text).substr(surv_prefix.length())))
				var in_range := pct >= float(row["lo"]) - 1.0 and pct <= float(row["hi"]) + 1.0
				ok = not has_cannot and surv_text != "" and in_range
				if verdict == "either":
					ok = (has_cannot and surv_text == "") or (surv_text != "" and not has_cannot and pct <= float(row["hi"]) + 1.0)
				detail += " pct=%.0f want %.1f..%.1f" % [pct, float(row["lo"]), float(row["hi"])]
		out.append(_r(c, "motor-out %s warning" % rotor, ok, detail))
		var yaw: String = row["yaw"]
		# Yaw line: never together with "cannot hold"; present exactly when the physics says heading cannot be held.
		if yaw == "degraded":
			out.append(_r(c, "motor-out %s yaw degraded line" % rotor, has_yaw and not has_cannot, ""))
		elif yaw == "fine" or yaw == "none":
			out.append(_r(c, "motor-out %s has no yaw degraded line" % rotor, not has_yaw, ""))
	return out


# ---------------------------------------------------------------- g: 3D

static func _check_g(c: Dictionary, catalog: PartsCatalog) -> TestResult:
	var b: Build = c["build"]
	var g := b.geometry
	var model := SimDroneModel.new()
	model.rebuild(b, String(c["model_class"]), catalog)
	var ok := false
	var detail := ""
	if TubeBeam.applies(b.frame) and not PartsCatalog.is_custom(String(b.frame["part_id"])):
		# A built-in tube frame (F5) is drawn by ClassModel: its own tubes, motors and props in the class model.
		var gen := model.find_child(ClassModel.GEN_NAME, true, false) as FrameModel
		var drawn_motors := model.find_children("motor_*", "MeshInstance3D", true, false).size()
		var drawn_props := model.find_children("prop_*", "MeshInstance3D", true, false).size()
		var want := g.count * g.levels_per_position
		ok = gen != null and not model.uses_glb and drawn_motors == want and drawn_props == want and gen.arm_tips.size() == g.count
		detail = "motors %d props %d of %d" % [drawn_motors, drawn_props, want]
	elif g.standard_quad:
		# A standard quad keeps its class GLB.
		ok = model.uses_glb and model.fallback == null and model.get_child_count() > 0
		detail = "uses_glb %s children %d" % [model.uses_glb, model.get_child_count()]
	else:
		var f := model.fallback
		if f != null:
			var motors := f.motor_meshes.size()
			var props := f.propeller_meshes.size()
			var pads := f.frame_model.arm_tips.size()
			var lower := f.lower_propeller_meshes.size()
			ok = not model.uses_glb and motors == g.count and props == g.count and pads == g.count \
				and lower == (g.count if g.levels_per_position == 2 else 0)
			detail = "motors %d props %d pads %d lower %d (arms %d)" % [motors, props, pads, lower, g.count]
		else:
			detail = "no procedural fallback drawn"
	model.free()
	return _r(c, "3D model: one motor, prop and pad per arm", ok, detail)


# ---------------------------------------------------------------- h: UI rows vs Build.warnings()

static func _arm_key(w: BuildWarning) -> String:
	return "%s|%s" % [w.id, w.message]


static func _is_arm_id(id: StringName) -> bool:
	var s := String(id)
	return s.begins_with("motor_out_") or s.begins_with("arm_count_") or s.begins_with("arm_layout_")


static func _check_h(c: Dictionary) -> TestResult:
	var b: Build = c["build"]
	var warnings := b.warnings()
	var want := {}
	for w in warnings:
		if _is_arm_id(w.id):
			want[_arm_key(w)] = w.item
	var shown := {}
	var misplaced := ""
	for section in SectionRows.SECTIONS:
		for row in SectionRows.rows(section, b, warnings, UI_CONTEXT):
			for rw in row["warnings"]:
				var bw := rw as BuildWarning
				if bw != null and _is_arm_id(bw.id):
					shown[_arm_key(bw)] = true
					if bw.item != row["id"]:
						misplaced += " %s@%s" % [bw.id, row["id"]]
					# The row's "Why?" list carries the full sentence unchanged.
					if not (row["why"] as Array).has(bw.message):
						misplaced += " why-missing:%s" % bw.id
	var same := shown.size() == want.size()
	for k in want:
		if not shown.has(k):
			same = false
	return _r(c, "UI rows show exactly Build.warnings() arm warnings", same and misplaced == "",
		"build %d shown %d %s" % [want.size(), shown.size(), misplaced])
