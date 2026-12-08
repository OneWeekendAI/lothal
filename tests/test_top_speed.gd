class_name TestTopSpeed
extends RefCounted
## F10: top speed is level flight at full throttle with the lean free, not W tan(62 degrees), so ballast does not buy speed.
## One function per case. With the cap restored (`top_speed_kmh` returning `drag_cal_speed_kmh`) 6 of the 15 fail. The heavy
## classes' ballast cases stay green either way: those aircraft run out of thrust before 62 degrees, so the cap never bound.
##
## Heavier is NOT asserted slower: in this model a heavier aircraft leans less at full throttle, so less of the airspeed runs
## down the rotor axis and the fixed-pitch props keep more thrust. `_x2_*` hold that to the flown sim.

const DIR := "user://test_top_speed"
const BALLAST_KG := 0.1
const BALLAST_TOLERANCE := 0.02
## The drag calibration's own 2 percent. The residue is the sim's hot windings and ESC resistance (rpm 1 to 2 percent low)
## and its rear-rotor wake loss (about 0.6 percent).
const SIM_TOLERANCE := 0.02
const FLIGHT_S := 30.0

static var _builds := {}


static func run() -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved := DroneClass.custom_file()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + "/parts.json"))
	DroneClass.use_file(DIR + "/parts.json")
	var six := _make_class(6)
	var eight := _make_class(8)
	var s6 := DesignSession.default_for_class(six)
	var s8 := DesignSession.default_for_class(eight)
	var catalog := PartsCatalog.load_with_custom(DroneClass.custom_file())
	_builds = {"5in": ReferenceBuild.build(), "x6": s6.build(catalog), "flat8": s8.build(catalog)}
	for id in ["heavy_lift_x4", "heavy_lift_x8"]:
		_builds[id] = DesignSession.default_for_class(id).build(catalog)
	var out: Array = []
	for check: Callable in [_ballast_5in, _ballast_x4, _ballast_x6, _ballast_x8, _ballast_30in, _sim_5in, _sim_x4, _sim_x6,
			_sim_x8, _x8_gap_is_the_rotor_drag, _x2_5in, _x2_x4, _too_heavy_is_zero, _calibration_anchor, _basis]:
		out.append(check.call())
	DroneClass.use_file(saved)
	_builds = {}
	return out


static func _make_class(n: int) -> String:
	return String(Ops.run("create_class", OpCtx.for_file("", DIR, DIR + "/parts.json", null, false), {"name": "Fast X%d" % n,
		"arm_count": n, "arm_mm": 800.0 if n == 6 else 1100.0, "max_prop_inches": 30.0,
		"base_class": "heavy_lift_x4", "motor_mount": "50x50", "mass_g": 5200.0}).get("class_id", ""))


static func _r(what: String, ok: bool, detail: String) -> TestResult:
	return TestResult.new("F10 TOP SPEED " + what, ok, detail)


## `what` run with the build's mass changed to `kg`, then put back.
static func _at_mass(b: Build, kg: float, what: Callable) -> Variant:
	var was := b.mass_properties.total_mass_kg
	b.mass_properties.total_mass_kg = kg
	var got: Variant = what.call()
	b.mass_properties.total_mass_kg = was
	return got


static func _ballast(key: String) -> TestResult:
	var b: Build = _builds[key]
	var base := b.top_speed_kmh()
	var heavy: float = _at_mass(b, b.mass_properties.total_mass_kg + BALLAST_KG, b.top_speed_kmh)
	return _r("%s: 100 g of ballast moves it under 2 percent" % key, base > 0.0 and absf(heavy / base - 1.0) < BALLAST_TOLERANCE,
		"%.2f -> %.2f km/h" % [base, heavy])


## The sim flat out and level, the pack held at its nominal resting voltage (the figure's own datum): attitude pinned, lean
## walked until the climb rate is zero. {kmh, rpm, climb_mps}.
static func _fly(b: Build, rotor_drag: bool = true) -> Dictionary:
	var core: DroneCore = b.build_drone_core(SimRun.FREE_FLIGHT_PHYSICS)
	core.rotor_h_force_enabled = rotor_drag
	var pack := core.powertrain.battery
	pack.set_to_nominal_datum()
	var used := pack.used_mah
	core.prime_motors(1.0)
	core.rigid_body.position_m = Vector3(0.0, 1000.0, 0.0)
	core.rigid_body.velocity_mps = Vector3(0.0, 0.0, -20.0)
	var cmds := {}
	for n in b.geometry.names:
		cmds[n] = 1.0
	var lean := 0.9
	var dt := 1.0 / 500.0
	for _i in int(FLIGHT_S / dt):
		pack.used_mah = used
		core.rigid_body.orientation = Basis(Vector3.RIGHT, -lean)
		core.rigid_body.angular_velocity_rad_s = Vector3.ZERO
		lean = clampf(lean + 0.15 * core.rigid_body.velocity_mps.y * dt, 0.0, 1.55)
		core.step(cmds, dt)
	var v := core.rigid_body.velocity_mps
	var rpm := 0.0
	for x in core.powertrain.motor_rpm:
		rpm += x / float(core.powertrain.motor_rpm.size())
	return {"kmh": Vector2(v.x, v.z).length() * 3.6, "rpm": rpm, "climb_mps": v.y}


static func _sim(key: String) -> TestResult:
	var b: Build = _builds[key]
	var flown := _fly(b)
	var est := b.top_speed_kmh()
	return _r("%s: within 2 percent of the sim flown flat out" % key,
		absf(float(flown["climb_mps"])) < 0.2 and absf(est / float(flown["kmh"]) - 1.0) < SIM_TOLERANCE,
		"est %.2f, flown %.2f km/h (climb %.2f)" % [est, flown["kmh"], flown["climb_mps"]])


## Twice the weight: the estimate and the sim move the same way and land together (at the flown rpm).
static func _x2(key: String) -> TestResult:
	var b: Build = _builds[key]
	var base := b.top_speed_kmh()
	var flown_base := _fly(b)
	var kg := b.mass_properties.total_mass_kg * 2.0
	var flown: Dictionary = _at_mass(b, kg, _fly.bind(b))
	var heavy: float = _at_mass(b, kg, b.top_speed_kmh)
	var at_rpm: float = _at_mass(b, kg, func(): return float(b.top_speed_point(float(flown["rpm"]))["speed_mps"]) * 3.6)
	return _r("%s at twice the weight moves as the sim does" % key,
		signf(heavy - base) == signf(float(flown["kmh"]) - float(flown_base["kmh"]))
			and absf(at_rpm / float(flown["kmh"]) - 1.0) < SIM_TOLERANCE and absf(heavy / base - 1.0) < 0.25,
		"est %.1f -> %.1f (%.1f at the flown rpm), flown %.1f -> %.1f km/h" % [base, heavy, at_rpm, flown_base["kmh"], flown["kmh"]])


static func _ballast_5in() -> TestResult: return _ballast("5in")
static func _ballast_x4() -> TestResult: return _ballast("heavy_lift_x4")
static func _ballast_x6() -> TestResult: return _ballast("x6")
static func _ballast_x8() -> TestResult: return _ballast("heavy_lift_x8")
static func _ballast_30in() -> TestResult: return _ballast("flat8")
static func _sim_5in() -> TestResult: return _sim("5in")
static func _sim_x4() -> TestResult: return _sim("heavy_lift_x4")
static func _sim_x6() -> TestResult: return _sim("x6")
static func _x2_5in() -> TestResult: return _x2("5in")
static func _x2_x4() -> TestResult: return _x2("heavy_lift_x4")


## The coaxial X8 flies FASTER in the sim: DroneCore lumps each pair into one rotor, so it charges four rotors' in-plane drag
## where the estimate charges every rotor's. A known simplification of the sim, so a band, not the 2 percent.
static func _sim_x8() -> TestResult:
	var b: Build = _builds["heavy_lift_x8"]
	var flown := _fly(b)
	var ratio := b.top_speed_kmh() / float(flown["kmh"])
	return _r("X8: 8 to 14 percent under the sim, which charges a coaxial pair one rotor's drag", ratio > 0.86 and ratio < 0.92,
		"est %.2f, flown %.2f km/h" % [b.top_speed_kmh(), flown["kmh"]])


## With the rotor drag out of both, the X8 gap closes: that drag is all of it.
static func _x8_gap_is_the_rotor_drag() -> TestResult:
	var b: Build = DesignSession.default_for_class("heavy_lift_x8").build(PartsCatalog.load_default())
	var flown := _fly(b, false)
	b._h_coeffs_cache = [Vector2.ZERO]
	var est := b.top_speed_kmh()
	return _r("X8: without rotor drag the estimate and the sim agree to 2 percent", absf(est / float(flown["kmh"]) - 1.0) < SIM_TOLERANCE,
		"est %.2f, flown %.2f km/h" % [est, flown["kmh"]])


static func _too_heavy_is_zero() -> TestResult:
	var b: Build = _builds["heavy_lift_x4"]
	var kg := float(b.peak_thrust()["thrust_n"]) * 1.02 / Build.GRAVITY_MPS2
	var got: float = _at_mass(b, kg, b.top_speed_kmh)
	return _r("an aircraft too heavy to hold height has none", got == 0.0, "%.2f km/h" % got)


## The drag calibration keeps its own anchor, and it is not the top speed.
static func _calibration_anchor() -> TestResult:
	var b: Build = _builds["5in"]
	return _r("the 62 degree drag anchor still reads 108.2 km/h and is not the top speed",
		absf(b.drag_cal_speed_kmh() - 108.2) < 1.0 and b.top_speed_kmh() > b.drag_cal_speed_kmh() * 1.1,
		"anchor %.2f, top %.2f km/h" % [b.drag_cal_speed_kmh(), b.top_speed_kmh()])


static func _basis() -> TestResult:
	var b: Build = _builds["5in"]
	var lean := rad_to_deg(float(b.top_speed_point()["lean_rad"]))
	return _r("its explanation names the lean and the voltage", b.top_speed_basis().contains("%.0f°" % lean)
		and b.top_speed_basis().contains("14.8 V"), b.top_speed_basis())
