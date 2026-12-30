class_name TestAnyMotorCount
extends RefCounted
## Audio, the flight recorder, the benches and the figures on six arms, eight arms and a coaxial X8; a quad is
## pinned to what it was. One function per case. Fail-without-fix: put the old src file back and the cases named
## for it go red (rotor_synth: AUDIO; flight_recorder / flight_analysis: LOG; bench_screen, bench_instruments,
## esc_bench_screen, esc_instruments: BENCH; propulsion_figures: FIGURES; custom_guard_dialog: GUARD;
## config_sheet: SHEET). The QUAD cases stay green either way: they pin numbers taken before the change.

const DIR := "user://test_any_motor_count"
const BLOCK := 4096
const RATE := 44100.0

static var _builds := {}
static var _sessions := {}
static var _catalog: PartsCatalog


static func run() -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved := DroneClass.custom_file()
	var path := DIR + "/parts.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var six := _make_class(6)
	var eight := _make_class(8)
	# default_for_class saves the class's scaled ESC, so it goes before the catalog is read.
	var s6 := DesignSession.default_for_class(six)
	var s8 := DesignSession.default_for_class(eight)
	_catalog = PartsCatalog.load_with_custom(DroneClass.custom_file())
	_sessions = {"x6": s6, "octo": s8, "coax": DesignSession.default_for_class("heavy_lift_x8")}
	_builds = {"x6": s6.build(_catalog),
		"octo": s8.build(_catalog),
		"coax": DesignSession.default_for_class("heavy_lift_x8").build(_catalog),
		"quad": ReferenceBuild.build()}
	var out: Array = []
	for check: Callable in [_counts,
			_audio_voice_x6, _audio_voice_octo, _audio_band_x6, _audio_band_octo, _audio_band_coax, _audio_whine_coax,
			_audio_core_coax, _audio_swap, _audio_quad,
			_log_x6, _log_octo, _log_coax, _log_names_x6, _log_header_coax, _log_old, _log_smear_x6, _log_quad,
			_stand_x6, _stand_octo, _stand_coax, _tab_x6, _tab_octo, _tab_coax, _stand_quad,
			_esc_x6, _esc_octo, _esc_coax, _esc_title_x6, _esc_title_octo, _esc_title_coax, _esc_verdict_x6, _esc_quad,
			_peak_x6, _peak_octo, _peak_coax, _curve_x6, _curve_octo, _curve_coax, _hover_x6, _hover_octo, _hover_coax, _figures_quad,
			_guard_x6, _guard_octo, _guard_coax, _guard_quad,
			_sheet_x6, _sheet_octo, _sheet_coax, _sheet_spin_x6, _sheet_quad]:
		out.append(check.call())
	DroneClass.use_file(saved)
	_builds = {}
	_sessions = {}
	_catalog = null
	return out


static func _make_class(n: int) -> String:
	return String(Ops.run("create_class", OpCtx.for_file("", DIR, DIR + "/parts.json", null, false), {"name": "Any X%d" % n,
		"arm_count": n, "arm_mm": 800.0 if n == 6 else 1100.0, "max_prop_inches": 30.0,
		"base_class": "heavy_lift_x4", "motor_mount": "50x50", "mass_g": 5200.0}).get("class_id", ""))


static func _r(what: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("ANY MOTOR COUNT " + what, ok, detail)


static func _b(key: String) -> Build:
	return _builds[key]


static func _counts() -> TestResult:
	var got := []
	for k in ["x6", "octo", "coax", "quad"]:
		got.append([_b(k).geometry.count, _b(k).motor_count()])
	return _r("the four aircraft are 6, 8, 4x2 and 4", got == [[6, 6], [8, 8], [4, 8], [4, 4]], str(got))


# --- audio -----------------------------------------------------------------

static func _obs(n: int) -> Observables:
	var o := Observables.new()
	o.weight_n = 5.0
	o.prop_radius_m = 0.0635
	for f in ["rpm", "thrust_n", "blade_pass_hz", "electrical_hz", "tip_speed_mps", "reaction_torque_n_m", "current_a"]:
		var a: Variant = o.get(f)
		a.resize(n)
		o.set(f, a)
	for i in n:
		o.rpm[i] = 12000.0 + 170.0 * i
		o.thrust_n[i] = 1.2 + 0.05 * i
		o.blade_pass_hz[i] = o.rpm[i] / 20.0
		o.electrical_hz[i] = o.rpm[i] * 7.0 / 60.0
		o.tip_speed_mps[i] = 80.0 + i
		o.reaction_torque_n_m[i] = 0.01 + 0.001 * i
		o.current_a[i] = 3.0 + i
	return o


## Only the LAST motor turns: it must be heard at its own blade-pass frequency.
static func _voice(key: String) -> TestResult:
	var n := _b(key).geometry.count
	var o := _obs(n)
	for i in n:
		o.tip_speed_mps[i] = 0.0
		if i < n - 1:
			o.blade_pass_hz[i] = 0.0
			o.electrical_hz[i] = 0.0
	var s := RotorSynth.new().render_block(o, 1.0, BLOCK)
	var peak := 0.0
	for x in s:
		peak = maxf(peak, absf(x))
	var at := RotorSynth.goertzel_energy(s, o.blade_pass_hz[n - 1], RATE)
	var off := RotorSynth.goertzel_energy(s, o.blade_pass_hz[n - 1] * 1.5, RATE)
	return _r("AUDIO %s: motor %d is heard" % [key, n], peak > 0.05 and at > 20.0 * off, "peak %.4f, at %.1f, off %.1f" % [peak, at, off])


static func _audio_voice_x6() -> TestResult:
	return _voice("x6")


static func _audio_voice_octo() -> TestResult:
	return _voice("octo")


static func _rms(o: Observables) -> float:
	var sum := 0.0
	for x in RotorSynth.new().render_block(o, 1.0, BLOCK):
		sum += x * x
	return sqrt(sum / BLOCK)


## Rotor rush alone, every tip at one speed: N rotors are sqrt(N/4) of a quad.
static func _band(key: String) -> TestResult:
	var level := {}
	for k in [key, "quad"]:
		var o := _obs(_b(k).geometry.count)
		if "motors_per_thruster" in o:
			o.set("motors_per_thruster", _b(k).motors_per_arm())
		for i in o.rpm.size():
			o.blade_pass_hz[i] = 0.0
			o.electrical_hz[i] = 0.0
			o.tip_speed_mps[i] = 80.0
		level[k] = _rms(o)
	var want := sqrt(_b(key).motor_count() / 4.0)
	var got: float = level[key] / level["quad"]
	return _r("AUDIO %s: the rotor rush is %d rotors' worth" % [key, _b(key).motor_count()], absf(got - want) < 0.01, "%.4f, want %.4f" % [got, want])


static func _audio_band_x6() -> TestResult:
	return _band("x6")


static func _audio_band_octo() -> TestResult:
	return _band("octo")


static func _audio_band_coax() -> TestResult:
	return _band("coax")


static func _audio_whine_coax() -> TestResult:
	var rms := []
	for per in [1, 2]:
		var o := _obs(4)
		if "motors_per_thruster" in o:
			o.set("motors_per_thruster", per)
		for i in 4:
			o.blade_pass_hz[i] = 0.0
			o.tip_speed_mps[i] = 0.0
		rms.append(_rms(o))
	return _r("AUDIO coax: two motors whine on each arm", absf(rms[1] / rms[0] - sqrt(2.0)) < 0.01, str(rms))


static func _audio_core_coax() -> TestResult:
	var got := []
	for k in ["coax", "x6", "quad"]:
		got.append(_b(k).build_drone_core().observables.get("motors_per_thruster"))
	return _r("AUDIO coax: the flown core publishes two motors a thruster, one elsewhere", got == [2, 1, 1], str(got))


static func _audio_swap() -> TestResult:
	var synth := RotorSynth.new()
	var ok := true
	for n in [4, 8, 6, 4]:
		for x in synth.render_block(_obs(n), 1.0, 256):
			ok = ok and is_finite(x) and absf(x) <= 1.0
	return _r("AUDIO one synth survives 4, 8, 6 then 4 motors", ok and (synth.get("_blade_phase") as PackedFloat32Array).size() == 4)


static func _audio_quad() -> TestResult:
	var s := RotorSynth.new().render_block(_obs(4), 1.0, 512)
	var ok := absf(s[0] - 0.134561747) < 1.0e-7 and absf(s[100] - 0.178857893) < 1.0e-7 and absf(s[511] - 0.267810971) < 1.0e-7
	return _r("QUAD audio is sample for sample what it was", ok, "%.9f %.9f %.9f" % [s[0], s[100], s[511]])


# --- recorder --------------------------------------------------------------

## Saves three rows and returns {header, names, rows}.
static func _log(key: String) -> Dictionary:
	var rec := FlightRecorder.new(_b(key))
	var o := _obs(_b(key).geometry.count)
	for k in 3:
		o.elapsed_s = 0.001 * k
		rec.capture(o)
	var path := "%s/%s.csv" % [DIR, key]
	rec.save(path)
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	return {"path": path, "header": FlightRecorder.read_header(path), "names": lines[1].split(","), "last": lines[lines.size() - 1].split(","),
		"rows": rec.row_count(), "body": "\n".join(lines.slice(1)), "obs": o}


## Every motor's seven columns are there, once, and hold that motor's number.
static func _columns(key: String) -> TestResult:
	var g := _log(key)
	var names: PackedStringArray = g["names"]
	var o: Observables = g["obs"]
	var wrong := []
	var fields := {"rpm": o.rpm, "thrust_n": o.thrust_n, "torque_n_m": o.reaction_torque_n_m, "current_a": o.current_a,
		"blade_pass_hz": o.blade_pass_hz, "electrical_hz": o.electrical_hz, "tip_speed_mps": o.tip_speed_mps}
	for i in o.rpm.size():
		for f in fields:
			var name := "m%d_%s" % [i + 1, f]
			var at := names.find(name)
			if at < 0 or names.count(name) != 1 or not is_equal_approx(float(g["last"][at]), fields[f][i]) or not (g["header"]["units"] as Dictionary).has(name):
				wrong.append(name)
	var quad_first := names.slice(0, FlightRecorder.COLUMNS.size()) == PackedStringArray(FlightRecorder.COLUMNS)
	return _r("LOG %s: every motor has its columns, after a quad's" % key, wrong.is_empty() and quad_first and g["rows"] == 3
		and names.size() == g["last"].size() and not names.has("m%d_rpm" % (o.rpm.size() + 1)), "%d columns, rows %d, wrong %s" % [names.size(), g["rows"], str(wrong)])


static func _log_x6() -> TestResult:
	return _columns("x6")


static func _log_octo() -> TestResult:
	return _columns("octo")


static func _log_coax() -> TestResult:
	return _columns("coax")


static func _log_names_x6() -> TestResult:
	var g := _log("x6")
	return _r("LOG x6: the header lists the columns the rows have", PackedStringArray(g["header"]["columns"]) == g["names"] and g["names"].has("m6_rpm"))


static func _log_header_coax() -> TestResult:
	var a: Dictionary = _log("coax")["header"]["aircraft"]
	return _r("LOG coax: the header says eight motors, two to a column group", int(a.get("motors", 0)) == 8 and int(a.get("motors_per_column_group", 0)) == 2, str(a))


## An old log's header (no columns listed, or a quad's) still analyses on its four motors.
static func _log_old() -> TestResult:
	var g := _log("quad")
	var bare := FlightAnalysis.of(g["path"], {})
	var full := FlightAnalysis.of(g["path"], g["header"])
	return _r("LOG an existing four-motor recording still loads", bare.rows == 3 and full.rows == 3 and (g["header"]["columns"] as Array).size() == FlightRecorder.COLUMNS.size(), "%s / %s" % [bare.reason, full.reason])


## The motors' mean line the Studio marks counts all six.
static func _log_smear_x6() -> TestResult:
	var g := _log("x6")
	var a := FlightAnalysis.new()
	a.bin_hz = 1.0
	a.mags.resize(1000)
	var cols := {}
	for i in 6:
		cols["m%d_rpm" % (i + 1)] = PackedFloat64Array([6000.0 if i < 4 else 12000.0, 6000.0 if i < 4 else 12000.0])
	var marks: Array = a._mean_harmonics(cols, g["header"])
	return _r("LOG x6: the Studio's motor line averages all six", not marks.is_empty() and str(marks[0]).contains("133.3"), str(marks))


static func _log_quad() -> TestResult:
	var g := _log("quad")
	return _r("QUAD log rows are byte for byte what they were, and its header keys", String(g["body"] + "\n").md5_text() == "932dd5d5730ed4fc0089b4c0bf102332"
		and (g["header"]["aircraft"] as Dictionary).keys() == ["arm_m", "blades", "fingerprint", "mass_kg", "prop_diameter_m"]
		and (g["header"]["units"] as Dictionary).size() == FlightRecorder.UNITS.size(), String(g["body"] + "\n").md5_text() + str(g["header"]["aircraft"].keys()))


# --- benches ---------------------------------------------------------------

static func _ids(b: Build) -> Array:
	return [String(b.motor["part_id"]), String(b.propeller["part_id"]), String(b.battery["part_id"]), String(b.esc["part_id"]), String(b.frame["part_id"])]


## The thrust stand through the Bench tab's own call, at a steady 60%: the pack is sagged by every motor.
static func _stand(key: String) -> TestResult:
	var id := _ids(_b(key))
	var tab: Array = []
	for frame in [id[4], ""]:
		var s := BenchScreen.new(_catalog, id[0], id[1], id[2], null, frame, id[3])
		s.set_throttle(0.5)
		for k in 120:
			s.advance(1.0 / 60.0)
		tab.append([s.readings(), s.powertrain.motor_rpm.size(), s.powertrain.observables.current_total_a, s.powertrain.observables.current_a])
		s.free()
	var r: Dictionary = tab[0][0]
	var each: float = tab[0][3][0]
	return _r("BENCH %s: the thrust stand loads the pack with %d motors and reads one" % [key, _b(key).motor_count()],
		tab[0][1] == _b(key).motor_count() and is_equal_approx(r["current_a"], tab[0][2] / _b(key).motor_count()) and absf(r["current_a"] - each) < 0.02 * each
		and r["voltage_v"] < tab[1][0]["voltage_v"], "%d motors, %.2f A each (published %.2f), %.2f V against a quad's %.2f" % [tab[0][1], r["current_a"], each, r["voltage_v"], tab[1][0]["voltage_v"]])


static func _stand_x6() -> TestResult:
	return _stand("x6")


static func _stand_octo() -> TestResult:
	return _stand("octo")


static func _stand_coax() -> TestResult:
	return _stand("coax")


## The Motor sheet's Bench tab hands the stand the design's frame and ESC.
static func _tab(key: String) -> TestResult:
	var ds := DesignSpace.new(_sessions[key], _catalog)
	ds.pack_charge_path = DIR + "/charge.json"
	var tab := BenchTab.new(ds, "thrust")
	tab._raise()
	var n := (tab.screen as BenchScreen).powertrain.motor_rpm.size()
	tab._release()
	tab.free()
	ds.free()
	return _r("BENCH %s: the Motor sheet's Bench tab runs %d motors" % [key, _b(key).motor_count()], n == _b(key).motor_count(), str(n))


static func _tab_x6() -> TestResult:
	return _tab("x6")


static func _tab_octo() -> TestResult:
	return _tab("octo")


static func _tab_coax() -> TestResult:
	return _tab("coax")


## F10 (2026-12-09): 480.367357 -> 480.367941 g, 7.549629 -> 7.549638 A (1e-6 relative): one second of spin-up read before
## the damped (Newton) pack-sag update has fully settled; the fixed point is unchanged.
static func _stand_quad() -> TestResult:
	var b := _b("quad")
	var rs := []
	for extra in [["", ""], [String(b.frame["part_id"]), String(b.esc["part_id"])]]:
		var s := BenchScreen.new(_catalog, "", "", "", null, extra[0], extra[1])
		s.set_throttle(0.6)
		for k in 60:
			s.advance(1.0 / 60.0)
		rs.append(s.readings())
		s.free()
	## Battery item 2a (2026-12-30): the reference 4S 1500 pack is 23.5 mOhm, not 15 (measured readings, data/parts/batteries.json), so more sag and more throttle to hover.
	return _r("QUAD thrust stand reads what it did", rs[0] == rs[1] and absf(rs[0]["thrust_g"] - 467.346203071991) < 1.0e-6 and absf(rs[0]["current_a"] - 7.35324941472691) < 1.0e-6, str(rs[0]))


static func _esc_screen(key: String) -> EscBenchScreen:
	var id := _ids(_b(key))
	return EscBenchScreen.new(_catalog, id[0], id[1], id[2], id[3], null, id[4])


static func _esc(key: String) -> TestResult:
	var s := _esc_screen(key)
	s.start_sweep()
	for k in 60:
		s.advance(1.0 / 60.0)
	var n := _b(key).motor_count()
	var r := s.readings()
	var each: float = s.powertrain.observables.current_a[0]
	var motors := s.powertrain.motor_rpm.size()
	var even: bool = absf(s.powertrain.motor_rpm[motors - 1] - s.powertrain.motor_rpm[0]) < 1.0
	s.free()
	return _r("BENCH %s: the ESC bench sweeps %d motors and reads one channel" % [key, n], motors == n and even and r["draw_per_channel_a"] > 0.0
		and is_equal_approx(r["draw_per_channel_a"], r["draw_total_a"] / n) and absf(each - r["draw_per_channel_a"]) < 0.02 * each, "%d motors, %.3f A a channel, published %.3f" % [motors, r["draw_per_channel_a"], each])


static func _esc_x6() -> TestResult:
	return _esc("x6")


static func _esc_octo() -> TestResult:
	return _esc("octo")


static func _esc_coax() -> TestResult:
	return _esc("coax")


static func _esc_title(key: String, word: String) -> TestResult:
	var s := _esc_screen(key)
	var t: String = s._title.text
	s.free()
	return _r("BENCH %s: the ESC bench's title says %s" % [key, word], t.contains(" under %s " % word), t)


static func _esc_title_x6() -> TestResult:
	return _esc_title("x6", "six")


static func _esc_title_octo() -> TestResult:
	return _esc_title("octo", "eight")


static func _esc_title_coax() -> TestResult:
	return _esc_title("coax", "eight")


static func _esc_verdict_x6() -> TestResult:
	var p := EscInstruments.new()
	var t := p._verdict(_b("x6"), -1.0, false)
	p.free()
	return _r("BENCH x6: the ESC verdict says six", t.contains("undersized for six "), t)


static func _esc_quad() -> TestResult:
	var s := EscBenchScreen.new(_catalog)
	var t: String = s._title.text + "|" + s.instruments._verdict(s.current_build(), 1.0, true) + s.instruments._verdict(s.current_build(), -1.0, false)
	var n := s.powertrain.motor_rpm.size()
	s.free()
	return _r("QUAD ESC bench words are what they were", n == 4 and t.begins_with("45A 4-in-1 (30.5x30.5) under four 2207 1960KV — 5x4.3x3|The 45A 4-in-1 (30.5x30.5) has 1 A a channel spare behind four 2207 1960KV.") and t.contains("undersized for four 2207 1960KV"), t)


# --- figures ---------------------------------------------------------------

static func _peak(key: String) -> TestResult:
	var b := _b(key)
	var got := PropulsionFigures.peak_each_g(b) * b.motor_count()
	var want := float(b.peak_thrust()["thrust_n"]) / Build.GRAVITY_MPS2 * 1000.0
	return _r("FIGURES %s: every motor's peak adds up to the aircraft's" % key, absf(got - want) < 0.001 * want, "%.0f of %.0f g" % [got, want])


static func _peak_x6() -> TestResult:
	return _peak("x6")


static func _peak_octo() -> TestResult:
	return _peak("octo")


static func _peak_coax() -> TestResult:
	return _peak("coax")


static func _curve(key: String) -> TestResult:
	var b := _b(key)
	var p: Vector2 = PropulsionFigures.thrust_curve_each_g(b, 4)[2]
	var want := b.thrust_at_throttle_n(p.x) / Build.GRAVITY_MPS2 * 1000.0
	return _r("FIGURES %s: the thrust curve is one motor's" % key, absf(p.y * b.motor_count() - want) < 0.001 * want, "%.0f x %d of %.0f g" % [p.y, b.motor_count(), want])


static func _curve_x6() -> TestResult:
	return _curve("x6")


static func _curve_octo() -> TestResult:
	return _curve("octo")


static func _curve_coax() -> TestResult:
	return _curve("coax")


static func _hover(key: String) -> TestResult:
	var b := _b(key)
	var got := PropulsionFigures.hover_each_g(b) * b.motor_count()
	return _r("FIGURES %s: the hover shares add up to the weight" % key, absf(got - b.all_up_weight_g()) < 0.01, "%.0f of %.0f g" % [got, b.all_up_weight_g()])


static func _hover_x6() -> TestResult:
	return _hover("x6")


static func _hover_octo() -> TestResult:
	return _hover("octo")


static func _hover_coax() -> TestResult:
	return _hover("coax")


static func _figures_quad() -> TestResult:
	var b := _b("quad")
	return _r("QUAD figures are exactly a quarter", PropulsionFigures.hover_each_g(b) == b.all_up_weight_g() / 4.0
		and PropulsionFigures.peak_each_g(b) == float(b.peak_thrust()["thrust_n"]) / 4.0 / Build.GRAVITY_MPS2 * 1000.0)


static func _guard(key: String, word: String) -> TestResult:
	var d := CustomGuardDialog.new(_b(key))
	var t := d.preview_text()
	d.free()
	var nums := RegEx.create_from_string("([0-9.]+) g").search_all(t)
	var ratio := float(nums[1].get_string(1)) / float(nums[0].get_string(1))
	return _r("%s %s: the ring total is for the %s" % ["QUAD" if key == "quad" else "GUARD", key, word], t.contains("for the %s)" % word) and absf(ratio - _b(key).geometry.count) < 0.01, t)


static func _guard_x6() -> TestResult:
	return _guard("x6", "six")


static func _guard_octo() -> TestResult:
	return _guard("octo", "eight")


## One ring an arm, as Build weighs them: a coaxial pair shares it.
static func _guard_coax() -> TestResult:
	return _guard("coax", "four")


static func _guard_quad() -> TestResult:
	return _guard("quad", "four")


# --- config sheet ----------------------------------------------------------

static func _motors_of(b: Build) -> PackedStringArray:
	var out := PackedStringArray()
	ConfigSheet._motors(b, out)
	return out


static func _sheet(key: String) -> TestResult:
	var b := _b(key)
	var seen := {}
	for line in _motors_of(b):
		if line.begins_with("- M"):
			seen[line.get_slice("—", 1)] = line
	return _r("SHEET %s: one line an arm, each in its own place" % key, seen.size() == b.geometry.count and str(seen).contains("90° clockwise") == (key == "x6"), str(seen.values()))


static func _sheet_x6() -> TestResult:
	return _sheet("x6")


static func _sheet_octo() -> TestResult:
	return _sheet("octo")


static func _sheet_coax() -> TestResult:
	var t := "\n".join(_motors_of(_b("coax")))
	return _r("SHEET coax: says eight motors, two to an arm", t.contains("8 motors, two to an arm"), t)


static func _sheet_spin_x6() -> TestResult:
	var b := _b("x6")
	var spin := MotorLayout.spin_map(b.config, b.geometry)
	var missing := []
	for line in b.geometry.names:
		if not "\n".join(_motors_of(b)).contains("- %s %s —" % [line, MotorLayout.direction_name(spin[line])]):
			missing.append(line)
	return _r("SHEET x6: the directions are the ones it flies", missing.is_empty(), str(missing))


static func _sheet_quad() -> TestResult:
	var t := "|".join(_motors_of(_b("quad")))
	# Re-pinned 2026-12-29: a352f14 reworded the last sentence ("in the Motors tab of your Configurator" -> "in your Configurator's
	# Motors tab"); with the old words put back the text still hashes to the old pin, 318ee716ac046ae3d4f4a7e7510cf8ce.
	return _r("QUAD sheet motors are word for word what they were", t.md5_text() == "cfc7d66d8452311b64c7c581fa5c87ca", t)
