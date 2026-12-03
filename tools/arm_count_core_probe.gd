extends SceneTree
## A2 probe: 6- and 8-arm geometries (MotorGeometry.from_arms) run 3 s of hover through Build -> DroneCore -> FC.
## Stability tuning is not claimed: this reports max tilt and altitude drift and fails only on NaN / wrong sizes.
## Run: godot --headless --path . --script res://tools/arm_count_core_probe.gd   (sentinel: ARM COUNT CORE PROBE OK)

func _init() -> void:
	var ok := true
	for n in [4, 6, 8]:
		var build := ReferenceBuild.build()
		build.frame = build.frame.duplicate(true)
		if n != 4:
			build.frame["specs"]["arm_count"] = n
		build._recompute()
		var g := MotorGeometry.from_arms(n) if n != 4 else MotorGeometry.quad()
		if build.geometry.count != n or g.count != n or build.motor_count() != n:
			ok = false
			print("FAIL count n=", n)
		var core := build.build_drone_core()
		# Vibration model ON: it must be sized to this geometry and push a finite, non-zero shake.
		var vib_ok: bool = core.gyro.vibration is VibrationModel and core.gyro.vibration.rotor_count() == n
		if not vib_ok:
			ok = false
			print("FAIL vibration model not sized to ", n)
		var max_vib := 0.0
		var fc := FlightController.new()
		fc.rate_loop.adopt_tune(PidTunes.new().tune_for(build))
		fc.rate_loop.config = build.config
		fc.set_geometry(build.geometry)
		core.rigid_body.position_m = Vector3(0, 10, 0)
		core.prime_motors(build.hover_throttle_for(core.powertrain.battery))
		var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": build.hover_throttle_for(core.powertrain.battery)}
		var dt := 1.0 / 500.0
		var max_tilt := 0.0
		var nan := false
		for _i in 1500:
			var cmds := fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, dt, core.vbat)
			core.step(cmds, dt)
			var vib: Vector3 = core.gyro.last_vibration_rad_s
			if not vib.is_finite():
				nan = true
			max_vib = maxf(max_vib, vib.length())
			var up := core.rigid_body.orientation * Vector3.UP
			max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
			if not core.rigid_body.position_m.is_finite() or not is_finite(up.y):
				nan = true
				break
		if max_vib <= 0.0:
			ok = false
			print("FAIL no vibration signal n=", n)
		if nan or core.last_motor_cmds.size() != n or core.prop_damage.size() != n:
			ok = false
		print("n=%d  NaN=%s  max_tilt=%.2f deg  alt_drift=%.3f m  hover_thr=%.3f  gains=%d  max_vib=%.4f rad/s" % [n, nan, max_tilt,
			core.rigid_body.position_m.y - 10.0, rc["throttle"], build.geometry.mixer_gains().size(), max_vib])
	# FC told a motor failed: re-solved gains give it 0 and still sum to a finite mix.
	var hex := MotorGeometry.from_arms(6)
	var fc2 := FlightController.new()
	fc2.set_geometry(hex)
	fc2.set_motor_out("M1")
	var gm := hex.mixer_gains(fc2.rate_loop.failed_motors)
	var cm := MotorMixer.mix(0.4, 0.1, 0.1, 0.1, {}, 1.0, hex, fc2.rate_loop.failed_motors)
	if gm[0] != 0.0 or gm[6] != 0.0 or gm[12] != 0.0 or not is_finite(float(cm["M2"])) or cm.size() != 6:
		ok = false
		print("FAIL motor-out mask")
	var q := MotorGeometry.quad().mixer_gains()
	if q != PackedFloat64Array([-1, -1, 1, 1, -1, 1, -1, 1, 1, -1, -1, 1]) and q != PackedFloat64Array([-1.0, -1.0, 1.0, 1.0, 1.0, 1.0, -1.0, -1.0, 1.0, -1.0, -1.0, 1.0]):
		print("quad gains: ", q)
	print("ARM COUNT CORE PROBE OK" if ok else "ARM COUNT CORE PROBE FAILED")
	quit(0 if ok else 1)
