class_name ArmCountPlausibility
extends RefCounted
## Arm-count spec, D: what an aircraft with any number of arms can say about itself. Warn, never block.
##
## MOTOR OUT. For each motor, with it dead (its column removed, as FlightController.set_motor_out does),
## can the rest hold LEVEL flight? Physics, not a guess: a linear programme over per-motor thrusts
## t_i in [0, cap_i] with zero roll and zero pitch torque about the centre of mass; the largest total
## thrust it reaches over the weight is the answer. Every total between 0 and that maximum is reachable
## (all-zero is feasible and the set is convex), so hover is held exactly when the maximum is >= weight.
## YAW is asked separately: the same programme with zero net reaction torque added. Level but not heading
## counts as "survives" AND adds the "yaw degraded" line.
##
## The programme is solved through its dual, min over lambda of sum c_i * max(0, 1 - lambda . p_i), which
## is piecewise linear and convex, so its minimum sits where lines 1 - lambda . p_i = 0 meet.
## The vertices are enumerated (every subset of up to three motors), exact for the sizes an aircraft has.
##
## A plain four-motor quad IS listed, and always reads "cannot hold" (see warnings_for for the physics).

const CANNOT_HOLD := "Motor %s out: cannot hold level flight."
const SURVIVES := "Motor %s out: survives at %d%% of hover thrust."
const YAW_DEGRADED := "Motor %s out: yaw degraded."
const GEOMETRY_PROBLEM := "The arm layout cannot be built: %s."
const ODD_ARMS := "%d arms: an odd arm count cannot cancel the reaction torques with alternating spins, so equal throttles spin the aircraft about yaw."

const HOLD_EPS := 1.0e-9
## Centre-of-mass offset, as a fraction of the arm length, below which the CoM is taken to sit at the centre.
const CENTRE_SNAP := 0.02


static func warnings_for(build: Build) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var g := build.geometry
	if build.geometry_problem != "":
		out.append(BuildWarning.impossible(&"arm_layout_invalid", GEOMETRY_PROBLEM % build.geometry_problem,
			{"reason": build.geometry_problem}))
		return out
	if g.count % 2 == 1:
		out.append(BuildWarning.limiting(&"arm_count_odd", ODD_ARMS % g.count, {"arm_count": g.count}))
	# A plain four-motor quad (standard_quad, one level per position) says "cannot hold" for EVERY motor, whatever
	# its thrust margin. Physics: with one of four out, the opposite one must also idle to keep roll and pitch
	# torque zero; the two left are the diagonal pair and share a spin direction, so their yaw reaction torque
	# cannot be cancelled and the craft spins. No controlled level flight, however much thrust is left.
	var plain_quad: bool = g.standard_quad and g.levels_per_position == 1
	for row in _merged(motor_out_rows(build), g.levels_per_position):
		var name: String = row["name"]
		if plain_quad:
			# Characteristic, not limiting: every standard quad says this about all four motors, so it is what a
			# quad IS rather than a defect of this build, and it must not count as an issue or draw four pins.
			out.append(BuildWarning.characteristic(&"motor_out_cannot_hold", CANNOT_HOLD % name, row))
		elif not row["holds"]:
			out.append(BuildWarning.limiting(&"motor_out_cannot_hold", CANNOT_HOLD % name, row))
		else:
			out.append(BuildWarning.characteristic(&"motor_out_survives",
				SURVIVES % [name, int(row["percent"])], row))
			if not row["yaw_holds"]:
				out.append(BuildWarning.limiting(&"motor_out_yaw_degraded", YAW_DEGRADED % name, row))
	return out


## One row per arm where a coaxial pair says the same whichever of its rotors is lost ("M1 upper or lower"), so an X8
## has four lines and not eight; the rows as they come otherwise.
static func _merged(rows: Array, levels: int) -> Array:
	if levels != 2:
		return rows
	var out: Array = []
	for k in range(0, rows.size(), 2):
		var a: Dictionary = rows[k]
		var b: Dictionary = rows[k + 1]
		if a["holds"] == b["holds"] and a["yaw_holds"] == b["yaw_holds"] and int(a["percent"]) == int(b["percent"]):
			var both := a.duplicate()
			both["name"] = "%s or lower" % a["name"]
			out.append(both)
		else:
			out.append_array([a, b])
	return out


## One row per motor (a coaxial pair lists "<arm> upper" and "<arm> lower"): {name, holds, percent (max level thrust over weight x 100), yaw_holds,
## yaw_percent (the same holding heading too)}.
static func motor_out_rows(build: Build) -> Array:
	var g := build.geometry
	var rows: Array = []
	var weight := build.weight_n()
	var rotor_eq := build.thrust_rotor_equivalents()
	if weight <= 0.0 or rotor_eq <= 0.0:
		return rows
	var unit_n := float(build.peak_thrust()["thrust_n"]) / rotor_eq
	var lower_share: float = Build.COAXIAL_LOWER_ROTOR_THRUST
	# A centre of mass within 2% of an arm of the geometric centre counts AS the centre: a symmetric layout then holds
	# on its antipodal pairs exactly as its geometry says. Without this a 0.2 mm offset of the pack makes the
	# programme knife-edge (the pairs' torques no longer cancel at equal thrust), so M2 out cannot hold while M1 out
	# survives on the same rectangle. The controller trims an offset this small with a fraction of a degree of lean.
	var com := build.mass_properties.com_m
	if Vector2(com.x, com.z).length() < CENTRE_SNAP * build.arm_m:
		com = Vector3(0.0, com.y, 0.0)
	var spins := MotorLayout.spin_array(build.config, g)
	# Thrusters: [px, pz, cap_n, spin, position, level]
	var base: Array = []
	for i in g.count:
		var p := g.position_at(i, build.arm_m)
		base.append([p.x - com.x, p.z - com.z, float(spins[i])])
	for i in g.count:
		for lvl in g.levels_per_position:
			var thr: Array = []
			for j in g.count:
				var b: Array = base[j]
				if g.levels_per_position == 1:
					# The dead motor must NOT be listed: with one level per position it is motor i itself.
					if j != i:
						thr.append([b[0], b[1], unit_n, b[2]])
				else:
					if not (j == i and lvl == 0):
						thr.append([b[0], b[1], unit_n, b[2]])
					if not (j == i and lvl == 1):
						# With its upper out, the lower rotor is in clean air and gives its full thrust.
						var share: float = 1.0 if j == i else lower_share
						# A lower in the wake loses thrust, not torque (as the sim flies it): more torque per newton.
						thr.append([b[0], b[1], unit_n * share, -float(b[2]) / share])
			var level := max_thrust(thr, false)
			var heading := max_thrust(thr, true)
			var label := String(g.names[i])
			if g.levels_per_position > 1:
				label += " upper" if lvl == 0 else " lower"
			rows.append({"name": label, "holds": level >= weight * (1.0 - HOLD_EPS),
				"percent": level / weight * 100.0, "yaw_holds": heading >= weight * (1.0 - HOLD_EPS),
				"yaw_percent": heading / weight * 100.0})
	return rows


## Largest total thrust with zero roll and pitch torque (and zero yaw reaction when `with_yaw`), thrusters
## given as [px, pz, cap, spin].
static func max_thrust(thrusters: Array, with_yaw: bool) -> float:
	var d := 3 if with_yaw else 2
	var pts: Array = []
	var caps: Array = []
	for t in thrusters:
		pts.append([float(t[0]), float(t[1]), float(t[3])].slice(0, d))
		caps.append(float(t[2]))
	var n := pts.size()
	var best: Array = [0.0]   # boxed: a lambda captures plain floats by value
	for c in caps:
		best[0] = float(best[0]) + float(c)
	best[0] = minf(float(best[0]), _dual(pts, caps, [0.0, 0.0, 0.0].slice(0, d)))
	_subsets(n, d, 0, [], func(sub: Array) -> void:
		var lam := _min_norm(pts, sub, d)
		if not lam.is_empty():
			best[0] = minf(float(best[0]), _dual(pts, caps, lam)))
	return float(best[0])


static func _dual(pts: Array, caps: Array, lam: Array) -> float:
	var v := 0.0
	for i in pts.size():
		var dot := 0.0
		for k in lam.size():
			dot += float(lam[k]) * float(pts[i][k])
		v += float(caps[i]) * maxf(0.0, 1.0 - dot)
	return v


static func _subsets(n: int, d: int, start: int, cur: Array, fn: Callable) -> void:
	if not cur.is_empty():
		fn.call(cur.duplicate())
	if cur.size() == d:
		return
	for i in range(start, n):
		cur.append(i)
		_subsets(n, d, i + 1, cur, fn)
		cur.pop_back()


## Minimum-norm lambda with lambda . p_i = 1 for the chosen points; [] when they are dependent.
static func _min_norm(pts: Array, sub: Array, d: int) -> Array:
	var k := sub.size()
	var m: Array = []
	for a in k:
		var row: Array = []
		for b in k:
			var s := 0.0
			for c in d:
				s += float(pts[sub[a]][c]) * float(pts[sub[b]][c])
			row.append(s)
		row.append(1.0)
		m.append(row)
	# Gaussian elimination with partial pivoting on the k x (k+1) augmented system.
	for col in k:
		var piv := col
		for r in range(col + 1, k):
			if absf(float(m[r][col])) > absf(float(m[piv][col])):
				piv = r
		if absf(float(m[piv][col])) < 1.0e-12:
			return []
		var tmp: Array = m[col]
		m[col] = m[piv]
		m[piv] = tmp
		for r in range(col + 1, k):
			var f := float(m[r][col]) / float(m[col][col])
			for c in range(col, k + 1):
				m[r][c] = float(m[r][c]) - f * float(m[col][c])
	var y: Array = []
	y.resize(k)
	for r in range(k - 1, -1, -1):
		var s := float(m[r][k])
		for c in range(r + 1, k):
			s -= float(m[r][c]) * float(y[c])
		y[r] = s / float(m[r][r])
	var lam: Array = []
	for c in d:
		var s := 0.0
		for a in k:
			s += float(y[a]) * float(pts[sub[a]][c])
		lam.append(s)
	return lam
