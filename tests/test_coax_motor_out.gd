class_name TestCoaxMotorOut
extends RefCounted
## One rotor of a coaxial arm out (Heavy Lift X8). One function per case.
## MOTOR-OUT cases go red with src/ put back to before the change (MotorOut is loaded by path so this file still
## parses); the healthy identity cases stay green either way, pinning figures taken on the commit before it.
##
## Expectations are by hand from ONE motor's constants: thrust k_t w^2, torque k_q w^2. With every rotor at the same
## speed w, the six rotors of the three sound arms cancel in yaw, so the whole aircraft's yaw torque is the lone
## survivor's reaction, and which level survives decides its sign.

const DT := 0.001
const RPM := 2000.0
const OUT_PATH := "res://src/sim/motor_out.gd"
const M1_SPIN := 1.0   # Betaflight M1, upper rotor

static var _b: Build


static func run() -> Array:
	_b = DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var out: Array = []
	for check: Callable in [_choices_x8, _choices_quad,
			_thrust_upper_out, _thrust_lower_out, _thrust_both_out,
			_yaw_upper_out, _yaw_lower_out, _yaw_both_out, _yaw_authored_spin,
			_current_upper_out, _current_lower_out, _current_both_out, _rpm_upper_out, _rpm_lower_out,
			_hover_upper_out, _hover_lower_out, _hover_both_out, _mixer_drops_it, _restart,
			_sim_result, _sim_refuses_unknown, _row_names, _row_survivor_share, _row_heading, _warning_lines, _scene_panel_motor,
			_healthy_x8, _hover_rpm_x8, _healthy_quad]:
		out.append(check.call())
	return out


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new("coax motor out: " + name, ok, detail)


static func _api() -> Variant:
	return load(OUT_PATH) if ResourceLoader.exists(OUT_PATH) else null


static func _fail(core: DroneCore, fc: FlightController, name: String) -> void:
	if _api() != null:
		_api().apply(core, fc, _b.geometry, name)


static func _w() -> float:
	return RPM * TAU / 60.0


## One 1 us step at rest, high up, every LIVE rotor at RPM -> {thrust_n, yaw_nm (about body +Y)} read from the body's motion.
static func _kick(motor_out: String) -> Dictionary:
	var core := _b.build_drone_core()
	core.rigid_body.position_m = Vector3(0, 100, 0)
	_fail(core, FlightController.new(), motor_out)
	var cmds := {}
	var dead: Array = core.get("stopped") if core.get("stopped") != null else []
	for i in core.geometry.count:
		core.powertrain.set_motor_rpm_at(i, 0.0 if dead.has(i) else RPM)
		cmds[core.geometry.names[i]] = 0.5
	var dt := 1.0e-6
	core.step(cmds, dt)
	var m := core.mass_properties.total_mass_kg
	var tau: Vector3 = core.mass_properties.inertia * (core.rigid_body.angular_velocity_rad_s / dt)
	return {"thrust": m * (core.rigid_body.velocity_mps.y / dt + 9.81), "yaw": tau.y}


static func _thrust_case(motor_out: String, rotors: float) -> TestResult:
	var got: float = _kick(motor_out)["thrust"]
	var want := rotors * _b.k_t * _w() * _w()
	return _t("%s: total thrust is %.2f clean rotors" % [motor_out, rotors], absf(got - want) < 0.005 * want, "%.3f vs %.3f N" % [got, want])


# Sound: 4 x (1 + 0.75) = 7.00 clean rotors. A lone rotor is clean, whichever level it is on.
static func _thrust_upper_out() -> TestResult: return _thrust_case("M1 upper", 3.0 * 1.75 + 1.0)
static func _thrust_lower_out() -> TestResult: return _thrust_case("M1 lower", 3.0 * 1.75 + 1.0)
static func _thrust_both_out() -> TestResult: return _thrust_case("M1 both", 3.0 * 1.75)


static func _yaw_case(motor_out: String, survivor_spin: float) -> TestResult:
	var got: float = _kick(motor_out)["yaw"]
	var q := _b.k_q * _w() * _w()
	var want := -survivor_spin * q   # the airframe is turned against the rotor
	# "both": nothing is left unbalanced. The sound core must show the harness reads yaw at all, so ask for a rebuild too.
	var split: bool = _api() != null
	return _t("%s: yaw torque is the survivor's alone" % motor_out, split and absf(got - want) < 0.01 * q, "%.5f vs %.5f N.m" % [got, want])


static func _yaw_upper_out() -> TestResult: return _yaw_case("M1 upper", -M1_SPIN)
static func _yaw_lower_out() -> TestResult: return _yaw_case("M1 lower", M1_SPIN)
static func _yaw_both_out() -> TestResult: return _yaw_case("M1 both", 0.0)


## The builder's own M1 direction (reversed here) reaches both rotors of the arm: the lower turns against it.
static func _yaw_authored_spin() -> TestResult:
	var was := _b.config
	_b.config = was.duplicate(true)
	_b.config["motor_spin"] = {"M1": -1.0, "M2": 1.0, "M3": 1.0, "M4": -1.0}
	var r := _yaw_case("M1 lower", -M1_SPIN)
	_b.config = was
	r.name += " (props reversed)"
	return r


## Two cores pinned in place at the same throttle for 0.6 s; the second has `motor_out`. -> [sound, failed].
static func _bench(motor_out: String) -> Array:
	var out: Array = []
	for name in ["", motor_out]:
		var core := _b.build_drone_core({"off": true})   # no avionics load: motors only
		core.prime_motors(0.5)
		if name != "":
			_fail(core, FlightController.new(), name)
		var cmds := {}
		for n in core.geometry.names:
			cmds[n] = 0.5
		for i in 1500:
			core.rigid_body = RigidBodyState.new()
			core.rigid_body.position_m = Vector3(0, 100, 0)
			core.step(cmds, DT)
		out.append(core)
	return out


## Pack current: seven (or six) rotors of the eight. One motor's current goes as its supply voltage squared (rpm as V,
## torque as V^2), and the failed aircraft's pack sags less, so the share is scaled by that.
static func _current_case(motor_out: String, live: float) -> TestResult:
	var c := _bench(motor_out)
	var a: Observables = c[0].observables
	var b: Observables = c[1].observables
	var sag := pow(b.voltage_live_v / a.voltage_live_v, 2.0)
	var want := a.current_total_a * live / 8.0 * sag
	return _t("%s: the pack feeds %d motors of 8" % [motor_out, int(live)], absf(b.current_total_a - want) < 0.01 * want,
		"%.2f vs %.2f A (sound %.2f)" % [b.current_total_a, want, a.current_total_a])


static func _current_upper_out() -> TestResult: return _current_case("M1 upper", 7.0)
static func _current_lower_out() -> TestResult: return _current_case("M1 lower", 7.0)
static func _current_both_out() -> TestResult: return _current_case("M1 both", 6.0)


static func _rpm_case(motor_out: String, dead: int, live: int) -> TestResult:
	var o: Observables = _bench(motor_out)[1].observables
	var ok := o.rpm.size() == 8 and o.rpm[dead] < 1.0 and o.current_a[dead] < 0.01 and absf(o.rpm[live] - o.rpm[1]) < 1.0 and o.rpm[1] > 500.0
	return _t("%s: that rotor stops, its partner keeps the others' speed" % motor_out, ok, str(o.rpm))


static func _rpm_upper_out() -> TestResult: return _rpm_case("M1 upper", 0, 4)
static func _rpm_lower_out() -> TestResult: return _rpm_case("M1 lower", 4, 0)


## Centred sticks and a thumb on the throttle, the motor out at 1 s, 12 s flown.
static func _hover(motor_out: String) -> Dictionary:
	var core := _b.build_drone_core()
	var fc := FlightController.new()
	fc.rate_loop.adopt_tune(PidTunes.new().tune_for(_b))
	fc.rate_loop.config = _b.config
	fc.set_geometry(_b.geometry)
	core.rigid_body.position_m = Vector3(0, 30, 0)
	var thr := _b.hover_throttle_for(core.powertrain.battery)
	core.prime_motors(thr)
	var max_tilt := 0.0
	var low := 0.0
	var heading := 0.0
	for i in 6000:
		if i == 500:
			_fail(core, fc, motor_out)
		var rc := {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": clampf(thr + 0.05 * (30.0 - core.rigid_body.position_m.y) - 0.1 * core.rigid_body.velocity_mps.y, 0.0, 1.0)}
		core.step(fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, rc, 0.002, core.vbat), 0.002)
		var up := core.rigid_body.orientation * Vector3.UP
		max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(up.y, -1.0, 1.0))))
		low = minf(low, core.rigid_body.position_m.y - 30.0)
		var nose := core.rigid_body.orientation * Vector3.FORWARD
		heading = rad_to_deg(atan2(nose.x, -nose.z))
	return {"tilt": max_tilt, "low": low, "heading": heading, "rate": core.rigid_body.angular_velocity_rad_s.length(), "core": core}


static func _hover_case(motor_out: String) -> TestResult:
	var h := _hover(motor_out)
	var core: DroneCore = h["core"]
	var dead := 0
	for r in core.observables.rpm:
		dead += 1 if r < 1.0 else 0
	var ok: bool = dead == (2 if motor_out.ends_with("both") else 1) and h["tilt"] < 20.0 and h["low"] > -6.0 and h["rate"] < 0.1
	return _t("X8 hovers on with %s out" % motor_out, ok, "dead %d tilt %.2f low %.2f heading %.1f rate %.3f" % [dead, h["tilt"], h["low"], h["heading"], h["rate"]])


static func _hover_upper_out() -> TestResult: return _hover_case("M1 upper")
static func _hover_lower_out() -> TestResult: return _hover_case("M1 lower")


## An arm with both out leaves three arms: no level flight (the four-motor argument), and the sim says so.
static func _hover_both_out() -> TestResult:
	var h := _hover("M1 both")
	return _t("X8 cannot hold level with a whole arm out", h["tilt"] > 45.0, "tilt %.1f" % h["tilt"])


## The FC re-solves its mixer: the split geometry and the dead rotor both reach it.
static func _mixer_drops_it() -> TestResult:
	var core := _b.build_drone_core()
	var fc := FlightController.new()
	fc.set_geometry(_b.geometry)
	_fail(core, fc, "M3 lower")
	var g: MotorGeometry = fc.rate_loop.geometry
	var gains := g.mixer_gains(fc.rate_loop.failed_motors)
	var k := g.index_of("M3 lower")
	var up := g.index_of("M3 upper")
	var ok := k >= 0 and gains[k] == 0.0 and gains[g.count + k] == 0.0 and gains[2 * g.count + k] == 0.0 and absf(gains[up]) > 0.1
	return _t("the mixer drops M3 lower and keeps M3 upper", ok, str(gains))


static func _restart() -> TestResult:
	var sound := _b.build_drone_core()
	var core := _b.build_drone_core()
	_fail(core, FlightController.new(), "M2 lower")
	var was := core.geometry.count
	core.repair()
	for c in [sound, core]:
		c.rigid_body.position_m = Vector3(0, 100, 0)
		c.prime_motors(0.5)
		for i in 200:
			c.step({"M1": 0.5, "M2": 0.5, "M3": 0.5, "M4": 0.5}, DT)
	return _t("a respawn is the sound aircraft again, bit for bit", was == 8 and core.geometry.count == 4
		and core.observables.rpm == sound.observables.rpm and core.observables.thrust_n == sound.observables.thrust_n
		and core.observables.current_total_a == sound.observables.current_total_a
		and core.rigid_body.velocity_mps == sound.rigid_body.velocity_mps
		and core.rigid_body.angular_velocity_rad_s == sound.rigid_body.angular_velocity_rad_s, "count %d" % was)


static func _choices_x8() -> TestResult:
	var got: Array = _api().choices(_b.geometry) if _api() != null else []
	return _t("X8 offers each level by name", got.size() == 12 and got.slice(0, 3) == ["M1 upper", "M1 lower", "M1 both"], str(got))


static func _choices_quad() -> TestResult:
	var got: Array = _api().choices(ReferenceBuild.build().geometry) if _api() != null else []
	return _t("a quad offers plain motors", got == ["M1", "M2", "M3", "M4"], str(got))


static func _sim_result() -> TestResult:
	var r := SimRun.run(_b, {"seconds": 4.0, "pilot": "hover", "motor_out": "M2 lower"}, {"site": Site.new()})
	var o: Dictionary = r.get("motor_out", {})
	var off: Array = []
	for m in o.get("motors", []):
		if not m["running"]:
			off.append(m["motor"])
	return _t("run_sim fails M2 lower, reports it, and flies on", not r.get("crashed", true) and o.get("motor", "") == "M2 lower"
		and off == ["M2 lower"] and float(o.get("max_tilt_deg", 99.0)) < 20.0, str(o))


static func _sim_refuses_unknown() -> TestResult:
	var r := SimRun.run(_b, {"seconds": 0.2, "pilot": "hover", "motor_out": "M9 upper"}, {"site": Site.new()})
	return _t("run_sim names the choices for an unknown motor", String(r.get("error", "")).contains("M1 lower"), str(r.get("error", "")))


static func _row_names() -> TestResult:
	var names: Array = []
	for row in ArmCountPlausibility.motor_out_rows(_b):
		names.append(row["name"])
	return _t("the warnings name both levels", names.slice(0, 2) == ["M1 upper", "M1 lower"] and names.size() == 8, str(names))


## Level thrust left, by hand, in clean rotors, CoM at the centre: each diagonal carries twice its weaker arm, whichever
## rotor was lost: 2 x 1.75 + 2 x 1.0 = 5.5 of 7.
static func _row_survivor_share() -> TestResult:
	var row: Dictionary = ArmCountPlausibility.motor_out_rows(_b)[0]
	var want := float(_b.peak_thrust()["thrust_n"]) / _b.weight_n() * 100.0 * 5.5 / 7.0
	return _t("M1 upper out: the warning's margin gives the lower its clean thrust", absf(float(row["percent"]) - want) < 0.005 * want, "%.1f vs %.1f" % [row["percent"], want])


## Holding heading too, by hand (clean rotors; a lower in the wake gives 0.75 thrust but a whole rotor's torque).
## M1 upper lost: M1's lower (1) against M4's upper (1) cancel, the M2-M3 diagonal is whole: 5.5 still.
## M1 lower lost: M1's upper (+1) needs -1; M4 gives 1 of thrust as 0.75 lower (-1) and 0.25 upper (+0.25), so M2 and M3
## shed 0.25 of lower torque, 0.1875 of thrust: 5.3125.
static func _row_heading() -> TestResult:
	var rows := ArmCountPlausibility.motor_out_rows(_b)
	var unit := float(_b.peak_thrust()["thrust_n"]) / _b.weight_n() * 100.0 / 7.0
	var got := [float(rows[0].get("yaw_percent", 0.0)) / unit, float(rows[1].get("yaw_percent", 0.0)) / unit]
	return _t("heading held on 5.5 clean rotors (upper out), 5.3125 (lower out)", absf(got[0] - 5.5) < 0.02 and absf(got[1] - 5.3125) < 0.02, str(got))


## Four lines, one per arm, naming both rotors with the margin by hand (as _row_survivor_share).
static func _warning_lines() -> TestResult:
	var got: Array = []
	for w in _b.warnings():
		if w.message.begins_with("Motor "):
			got.append(w.message)
	var pct := int(float(_b.peak_thrust()["thrust_n"]) / _b.weight_n() * 100.0 * 5.5 / 7.0)
	var want: Array = []
	for m in ["M1", "M2", "M3", "M4"]:
		want.append("Motor %s upper or lower out: survives at %d%% of hover thrust." % [m, pct])
	return _t("one warning line per arm, naming both rotors", got == want, "%s want %s" % [got, want])


## The Sim drawer offers the aircraft's motors and emits the one picked.
static func _scene_panel_motor() -> TestResult:
	var p := DsSimConditions.new(null)
	var got: Array = []
	if p.has_method("refresh_motors"):
		p.call("refresh_motors", _api().choices(_b.geometry), "M1 lower")
		p.connect("motor_out_chosen", func(m: String) -> void: got.append(m))
		var list: DsList = p.get("motor_list")
		got.append(list.selected)
		list._buttons[1].button_pressed = true
		list._pressed(1)
		list._buttons[0].button_pressed = true
		list._pressed(0)
	p.free()
	return _t("the Sim drawer picks a level, and all running", got == [2, "M1 upper", ""], str(got))


static func _figures(b: Build) -> Array:
	var core := b.build_drone_core()
	var fc := FlightController.new()
	fc.rate_loop.adopt_tune(PidTunes.new().tune_for(b))
	fc.set_geometry(b.geometry)
	core.rigid_body.position_m = Vector3(0, 30, 0)
	core.prime_motors(0.45)
	for i in 1500:
		core.step(fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, {"roll": 0.2, "pitch": 0.1, "yaw": 0.3, "throttle": 0.45}, 0.002, core.vbat), 0.002)
	return [core.rigid_body.position_m.x, core.rigid_body.position_m.y, core.rigid_body.position_m.z, core.observables.rpm[0], core.observables.current_total_a]


## Held to 1 part in 100 000, not bit for bit: this is one instant of a hard roll, and Linux on x86 rounds a few float
## operations differently from macOS on Apple silicon (the X8 differed in the 7th digit in the v0.6.3 release run). Any real
## change to the physics moves these figures by far more: the rpm alone swings 1160 to 4960 through the roll.
const PIN_REL_TOL := 1.0e-5


static func _healthy_case(name: String, b: Build, want: String) -> TestResult:
	var got := _figures(b)
	var pinned: Array = str_to_var(want)
	var same := got.size() == pinned.size()
	for i in mini(got.size(), pinned.size()):
		same = same and absf(float(got[i]) - float(pinned[i])) <= PIN_REL_TOL * maxf(absf(float(pinned[i])), 1.0)
	return _t("sound %s flies as before (to 1 part in 100 000)" % name, same, var_to_str(got))


## On the plate frame: the pin is one instant of a hard roll, where the rpm swings 1160 to 4960, so it can only be held against
## the airframe it was taken on (the tube frame's yaw inertia is 0.7% lower, the hinges' weight being off the frame's wide lump).
static func _healthy_x8() -> TestResult:
	return _healthy_case("X8", _x8_plate(), X8_PIN)


static func _x8_plate() -> Build:
	var s := DesignSession.default_for_class("heavy_lift_x8")
	s.set_part("frame", String(DroneClass.by_id("heavy_lift_x8")["plate_frame"]))
	return s.build(PartsCatalog.load_default())


## In steady hover the tube X8 turns its props at the plate X8's speed: same weight, same thrust.
static func _hover_rpm_x8() -> TestResult:
	var rpm: Array = []
	for b in [_b, _x8_plate()]:
		var core: DroneCore = b.build_drone_core()
		var fc := FlightController.new()
		fc.rate_loop.adopt_tune(PidTunes.new().tune_for(b))
		fc.set_geometry(b.geometry)
		core.rigid_body.position_m = Vector3(0, 30, 0)
		core.prime_motors(0.45)
		var total := 0.0
		for i in 1500:
			core.step(fc.update(core.accel.reading_mps2, core.gyro.rate_rad_s, {"roll": 0.0, "pitch": 0.0, "yaw": 0.0, "throttle": 0.45}, 0.002, core.vbat), 0.002)
			total += core.observables.rpm[0] if i >= 1000 else 0.0
		rpm.append(total / 500.0)
	return _t("tube and plate X8 hover at the same rpm", rpm[0] > 500.0 and absf(rpm[0] / rpm[1] - 1.0) < 0.001, str(rpm))


static func _healthy_quad() -> TestResult: return _healthy_case("quad", ReferenceBuild.build(), QUAD_PIN)

## Re-pinned at F10 (2026-12-09): the motors fly the prop's airspeed-unloaded torque, and every rotor of a coaxial pair carries
## its own H-force (a lumped pair is charged twice). X8 rpm 1826 -> 1697, current 311.5 -> 286.0 A, x 0.73 -> 0.70 m; quad
## rpm 14085 -> 13908, current 14.79 -> 16.40 A, position moved 1.2 m over the 3 s rolling climb.
## Re-pinned 2026-12-29: only the arm mode that rings the gyro moved. X8: the plate frame publishes no arm width, so a5ef266 gives it no mode
## where the 180 Hz guess scaled to 2.73 Hz. Quad: 180 -> 173.9 Hz, its own 45-degree arm (a5ef266, 4239d06). Put 2.73 and 180 Hz back and
## both fly the old pins to the last digit.
## Battery item 2a (2026-12-30): both pins re-recorded, the packs' resistances moved (data/parts/batteries.json).
const X8_PIN := "[0.8003912, 13.767704, 0.12013162, 1845.7256, 268.18889005203664]"
const QUAD_PIN := "[-3.4057949, 58.005802, 16.034344, 13807.358, 16.211693883572238]"
