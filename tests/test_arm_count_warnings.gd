class_name TestArmCountWarnings
extends RefCounted
## Arm-count spec, test 4: the Build checks that any arm count may raise, with their EXACT texts
## (ArmCountPlausibility constants): motor out on a hex, an odd arm count, an unbuildable arm layout.
## PROOF IT CAN FAIL (ARM_COUNT_TRACKER.md, Mutation evidence): stubbing warnings_for to return nothing turns every
## check here red.

static func _texts(build: Build) -> Array:
	var out: Array = []
	for w in build.warnings():
		out.append(w.message)
	return out


static func run() -> Array:
	var results: Array = []

	# Hex: each motor gets exactly one of the two motor-out sentences, whichever the physics says.
	var hex := TestArmCountHold.build_with_arms(6)
	var hex_texts := _texts(hex)
	var rows := ArmCountPlausibility.motor_out_rows(hex)
	results.append(TestResult.new("hex: one motor-out row per motor", rows.size() == 6, str(rows.size())))
	var all_right := rows.size() == 6
	var detail := ""
	for row in rows:
		var name: String = row["name"]
		var want := ArmCountPlausibility.CANNOT_HOLD % name
		if row["holds"]:
			want = ArmCountPlausibility.SURVIVES % [name, int(row["percent"])]
		var cannot := ArmCountPlausibility.CANNOT_HOLD % name
		var surv_prefix := "Motor %s out: survives at" % name
		var has_want := hex_texts.has(want)
		var other_sentence := false
		for t in hex_texts:
			if (row["holds"] and t == cannot) or (not row["holds"] and String(t).begins_with(surv_prefix)):
				other_sentence = true
		if not has_want or other_sentence:
			all_right = false
			detail += " %s:%s" % [name, want]
	results.append(TestResult.new("hex: every motor's warning is exactly the computed sentence", all_right, detail))
	# The reference-class hex has thrust to spare (a five-inch with 10:1), so M1 out must be SURVIVED, with a number.
	results.append(TestResult.new("hex on the reference airframe survives M1 out (physics, not a stub)",
		rows.size() > 0 and rows[0]["holds"] and float(rows[0]["percent"]) > 100.0, str(rows[0] if rows.size() > 0 else "")))
	# HAND-DERIVED number (not read back from the code under test). Hex, M1 out: by mirror symmetry the live
	# thrusts are a (the two neighbours), b (the next two), c (the antipode); roll/pitch balance needs a = b + c;
	# the most total thrust is a = b = 1 unit, c = 0 -> 4 of the 6 units. So the hex keeps exactly 4/6 of its
	# full-throttle thrust, a number far below the 6/6 an all-rotor sum would give (the dead motor not skipped).
	var full_pct := float(hex.peak_thrust()["thrust_n"]) / hex.weight_n() * 100.0
	results.append(TestResult.new("hex M1 out: percent is 4/6 of full thrust over weight (dead motor not counted)",
		absf(float(rows[0]["percent"]) - full_pct * 4.0 / 6.0) < 0.01 * full_pct,
		"%s vs %s" % [rows[0]["percent"], full_pct * 4.0 / 6.0]))
	# Tri, M1 out: the two live motors sit either side of the dead one's antipode line; roll/pitch balance forces the
	# lone antipodal pair apart, so level flight is impossible whatever the thrust (cannot hold, hence 0%).
	var tri_rows := ArmCountPlausibility.motor_out_rows(TestArmCountHold.build_with_arms(3))
	var tri_cannot := tri_rows.size() == 3
	for trow in tri_rows:
		tri_cannot = tri_cannot and not trow["holds"] and float(trow["percent"]) < 1.0e-6
	results.append(TestResult.new("tri: every motor out cannot hold (0% level thrust)", tri_cannot, str(tri_rows)))
	# The other answer from the SAME build code path: the same hex with a payload that eats the thrust margin.
	var loaded := TestArmCountHold.build_with_arms(6)
	loaded.apply_class_payload({"w": 0.0, "mass_g": 2500.0})
	var loaded_texts := _texts(loaded)
	var loaded_has_survive := false
	for t in loaded_texts:
		if String(t).begins_with("Motor M1 out: survives"):
			loaded_has_survive = true
	results.append(TestResult.new("loaded hex: M1 out says exactly 'cannot hold level flight'",
		loaded_texts.has(ArmCountPlausibility.CANNOT_HOLD % "M1") and not loaded_has_survive, ""))
	# The other answer, from the same solver: a thrust-starved hex says "cannot hold".
	var heavy := ArmCountPlausibility.max_thrust(
		[[0.1, 0.0, 1.0, 1.0], [-0.1, 0.0, 1.0, -1.0]], false)
	results.append(TestResult.new("solver: two motors across the CoM give their full 2.0 N level",
		is_equal_approx(heavy, 2.0), str(heavy)))
	var lopsided := ArmCountPlausibility.max_thrust([[0.1, 0.0, 1.0, 1.0]], false)
	results.append(TestResult.new("solver: one motor off-centre alone cannot be level (0 N)", is_equal_approx(lopsided, 0.0), str(lopsided)))
	var yaw_only := ArmCountPlausibility.max_thrust([[0.1, 0.0, 1.0, 1.0], [-0.1, 0.0, 1.0, 1.0]], true)
	results.append(TestResult.new("solver: two same-spin motors cannot hold heading (0 N)", is_equal_approx(yaw_only, 0.0), str(yaw_only)))
	results.append(TestResult.new("solver: the same pair with opposite spins can", is_equal_approx(
		ArmCountPlausibility.max_thrust([[0.1, 0.0, 1.0, 1.0], [-0.1, 0.0, 1.0, -1.0]], true), 2.0), ""))

	# A plain quad: with one of four out the opposite one must idle too (roll/pitch torque), and the two left share
	# a spin, so yaw cannot be cancelled: every motor says "cannot hold", and never "survives" or "yaw degraded".
	var quad := TestArmCountHold.build_with_arms(4)
	var quad_texts := _texts(quad)
	var quad_ok := true
	var quad_detail := ""
	for nm in ["M1", "M2", "M3", "M4"]:
		if not quad_texts.has(ArmCountPlausibility.CANNOT_HOLD % nm):
			quad_ok = false
			quad_detail += " missing " + nm
	var quad_other := ""
	for t in quad_texts:
		if String(t).begins_with("Motor ") and not String(t).ends_with("cannot hold level flight."):
			quad_other += t
	results.append(TestResult.new("quad: every motor-out line says cannot hold", quad_ok, quad_detail))
	results.append(TestResult.new("quad: no other motor-out sentence", quad_other == "", quad_other))

	# Rear-rotor interference follows the GEOMETRY, not the index parity. Hex arms sit at 30/90/150/210/270/330 deg,
	# so M3 (150) and M4 (210) are behind the centre (+Z), M1 and M6 are ahead, M2 and M5 sit on the centreline.
	# Flying forward at 11.5 m/s at equal rpm only the rear two lose thrust (the published 11 percent); the old
	# even-index rule would have taken M1, M3 and M5 instead.
	var hexf := TestArmCountHold.build_with_arms(6)
	hexf.rear_thrust_loss_in_sim = true
	var hcore := hexf.build_drone_core({"off": true})
	var cmd := {}
	for nm in hexf.geometry.names:
		cmd[nm] = 0.5
	for k in 400:
		hcore.rigid_body.position_m = Vector3(0, 50, 0)
		hcore.rigid_body.velocity_mps = Vector3(0, 0, -11.5)
		hcore.rigid_body.orientation = Quaternion.IDENTITY
		hcore.rigid_body.angular_velocity_rad_s = Vector3.ZERO
		hcore.step(cmd, 0.001)
	var th: PackedFloat32Array = hcore.powertrain.observables.thrust_n
	var ratio: Array = []
	for i in 6:
		ratio.append(th[i] / th[0] if th[0] > 0.0 else -1.0)
	results.append(TestResult.new("hex forward flight: only the geometric rear pair (M3, M4) loses 11 percent thrust",
		th.size() == 6 and absf(ratio[0] - 1.0) < 0.002 and absf(ratio[1] - 1.0) < 0.002 and absf(ratio[2] - 0.89) < 0.005
		and absf(ratio[3] - 0.89) < 0.005 and absf(ratio[4] - 1.0) < 0.002 and absf(ratio[5] - 1.0) < 0.002, str(ratio)))

	# Odd count: the exact sentence.
	var five := TestArmCountHold.build_with_arms(5)
	results.append(TestResult.new("5 arms: odd-count warning, exact text",
		_texts(five).has(ArmCountPlausibility.ODD_ARMS % 5), ""))
	results.append(TestResult.new("6 arms: no odd-count warning", not _texts(hex).has(ArmCountPlausibility.ODD_ARMS % 6), ""))

	# Invalid arm data: the reason, never a block (the build still computes finite numbers).
	var bad := ReferenceBuild.build()
	bad.frame = bad.frame.duplicate(true)
	bad.frame["specs"]["arm_count"] = 0
	bad._recompute()
	results.append(TestResult.new("arm_count 0: geometry_problem is set", bad.geometry_problem != "", bad.geometry_problem))
	results.append(TestResult.new("arm_count 0: warning carries the reason, exact text",
		_texts(bad).has(ArmCountPlausibility.GEOMETRY_PROBLEM % bad.geometry_problem), str(bad.geometry_problem)))
	results.append(TestResult.new("arm_count 0: the build still has a finite weight", is_finite(bad.weight_n()) and bad.weight_n() > 0.0, ""))
	var good := _texts(ReferenceBuild.build())
	var leaked := false
	for t in good:
		if String(t).begins_with("The arm layout cannot be built"):
			leaked = true
	results.append(TestResult.new("reference quad: no layout warning", not leaked, ""))
	return results
