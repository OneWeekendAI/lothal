extends SceneTree
## A1 probe: the native Powertrain runs N motors and FlightLaw.mix_n returns N outputs.
## Run: godot --headless --path . --script res://tools/arm_count_rust_probe.gd

func _init() -> void:
	var ok := true
	var build := ReferenceBuild.build()
	var g := build.prop_geometry()
	var pt := Powertrain.create(
		build.motor_model(), build.k_t, build.k_q, build.battery_model(),
		build.effective_max_amps, build.rated_rpm(),
		build.pole_pairs(), g.blades, g.diameter_m * 0.5, g.pitch_m,
		build.air.kgm3(), build.blade_chord())
	pt.set_motor_count(6)
	var cmds := PackedFloat64Array([0.5, 0.5, 0.5, 0.5, 0.5, 0.5])
	for i in 200:
		pt.step(cmds, 0.001)
	if pt.motor_rpm.size() != 6 or pt.motor_pack_a.size() != 6 or pt.observables.thrust_n.size() != 6 \
			or pt.observables.rpm.size() != 6:
		ok = false
		print("FAIL sizes: ", pt.motor_rpm.size(), " ", pt.observables.thrust_n.size())
	for i in 6:
		if pt.motor_rpm[i] <= 0.0:
			ok = false
			print("FAIL rpm[", i, "] not spinning")
	var gains := PackedFloat64Array()
	gains.resize(18)
	for i in 6:
		gains[i] = 1.0 if i % 2 == 0 else -1.0
		gains[6 + i] = 1.0 if i < 3 else -1.0
		gains[12 + i] = 1.0 if i % 2 == 0 else -1.0
	var out := FlightLaw.mix_n(0.5, 0.1, 0.1, 0.1, gains)
	if out.size() != 6:
		ok = false
		print("FAIL mix_n size ", out.size())
	print("ARM COUNT RUST PROBE OK" if ok else "ARM COUNT RUST PROBE FAILED")
	quit(0 if ok else 1)
