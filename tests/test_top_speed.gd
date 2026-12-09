class_name TestTopSpeed
extends RefCounted
## F10: top speed is level flight at full throttle with the lean free, not W tan(62 degrees), so ballast does not buy speed.
## One function per case. With the cap restored (`top_speed_kmh` returning `drag_cal_speed_kmh`) 6 of the 15 fail. The heavy
## classes' ballast cases stay green either way: those aircraft run out of thrust before 62 degrees, so the cap never bound.
##
## Mass: heavier is slower only where more lean still buys forward force. A pitch-limited build (props near their pitch
## speed, keeping ~15-50 percent of static thrust) is forced past the lean that maximises its forward force, because a
## light aircraft must lean further to stay level and the airspeed then runs down the rotor axis and unloads the
## fixed-pitch props. There extra weight lets it lean less and it goes FASTER, and the sim agrees (`_x2_*`). Ablated, with
## the props' thrust ratio held at 1, every stock class is slower heavier. `_mass_rule_*` asserts the sign per class from
## the slope of forward force in lean at the top-speed point.

const DIR := "user://test_top_speed"
const BALLAST_KG := 0.1
const BALLAST_TOLERANCE := 0.02
## The drag calibration's own 2 percent. The residue is the sim's hot windings and ESC resistance (rpm 1 to 2 percent low)
## and its rear-rotor wake loss (about 0.6 percent).
const SIM_TOLERANCE := 0.02
## Estimate vs the flown sim for every stock class (F10 brief: 5 percent).
const CLASS_SIM_TOLERANCE := 0.05
const MASS_STEP := 1.3
## Sourced bands, km/h. five_inch: DJI FPV manual mode 140 (dji.com dji-fpv/specs). cinewhoop_3: low end DJI Avata manual 97,
## a FIRMWARE cap so a floor, not a ceiling; high end GEPRC Cinebot35 O4 Pro, 6S, 583 g AUW, measured 140-150 km/h by Oscar
## Liang (quoted at unmannedtechshop.co.uk geprc-cinebot35-o4-pro-cinewhoop-review). Was 70-100 until 2026-12-09, which read
## the Avata's cap as a physical limit; the stock 3" at 143 km/h is inside a measured ducted build's range.
## tiny_whoop: retailer figures 50-70 (weak). heavy lift: Matrice 350 83 (firmware cap), Alta X >95 (weak).
const BANDS := {"five_inch": Vector2(130, 160), "cinewhoop_3": Vector2(97, 150), "tiny_whoop": Vector2(40, 60),
	"heavy_lift_x4": Vector2(60, 80), "heavy_lift_x8": Vector2(60, 80)}
## Known misses, reported not hidden: no per-class fudge brings them in. A class entering or leaving its band fails the ledger.
## Heavy lift: both sources are firmware-capped products (M350 83 km/h), so the lean-free physics top speed may lawfully exceed them.
const BAND_MISSES := ["heavy_lift_x4", "heavy_lift_x8"]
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
			_sim_x8, _x2_5in, _x2_x4, _too_heavy_is_zero, _calibration_anchor, _basis, _ducts_cost_speed, _band_ledger]:
		out.append(check.call())
	for c in DroneClass.CLASSES:
		var b: Build = DesignSession.default_for_class(c["id"]).build(catalog)
		out.append(_mass_rule(c["id"], b))
		out.append(_class_sim(c["id"], b))
		out.append(_zero_thrust_advance(c["id"], b))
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
	# The figure's datum: pack held at its nominal rest, windings cold, so neither drain, heat nor the low-voltage
	# cutoff (a 1S whoop flat out sags onto it) moves the flight away from what the estimate states.
	pack.cutoff_enabled = false
	core.powertrain.thermal_on = false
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


## The coaxial X8: the sim charges each lumped pair both rotors' in-plane drag, so it agrees like any other class.
static func _sim_x8() -> TestResult:
	var b: Build = _builds["heavy_lift_x8"]
	var flown := _fly(b)
	var ratio := b.top_speed_kmh() / float(flown["kmh"])
	return _r("X8 coax: within 5 percent of the sim", absf(ratio - 1.0) < CLASS_SIM_TOLERANCE,
		"est %.2f, flown %.2f km/h" % [b.top_speed_kmh(), flown["kmh"]])


## Every stock class: estimate within 5 percent of the sim flown flat out and level.
static func _class_sim(id: String, b: Build) -> TestResult:
	var flown := _fly(b)
	var est := b.top_speed_kmh()
	return _r("%s: estimate within 5 percent of the sim" % id,
		est > 0.0 and absf(float(flown["climb_mps"])) < 0.3 and absf(est / float(flown["kmh"]) - 1.0) < CLASS_SIM_TOLERANCE,
		"est %.2f, flown %.2f km/h (climb %.2f)" % [est, flown["kmh"], flown["climb_mps"]])


## Mass up: slower where more lean still buys forward force at the top-speed point, faster where it does not (the
## pitch-limited exception in the header). The slope is the forward force's, at the top speed, one degree either side.
static func _mass_rule(id: String, b: Build) -> TestResult:
	var p := b.top_speed_point()
	var v: float = p["speed_mps"]
	var lean: float = p["lean_rad"]
	var ctx := b.top_speed_context(b.rpm_at_throttle(b.peak_thrust()["throttle"]), false)
	var d := deg_to_rad(1.0)
	var slope: float = b._flat_out_forces(v, lean + d, ctx).y - b._flat_out_forces(v, lean - d, ctx).y
	var heavy: float = _at_mass(b, b.mass_properties.total_mass_kg * MASS_STEP, b.top_speed_kmh)
	var base := v * 3.6
	var ok := v > 0.0 and heavy > 0.0 and absf(heavy - base) > 0.05 and signf(heavy - base) == -signf(slope)
	return _r("%s: %.1fx mass moves top speed against the forward force's slope in lean" % [id, MASS_STEP], ok,
		"%.2f -> %.2f km/h, lean %.1f deg, dF/dlean %+.3f N/2deg" % [base, heavy, rad_to_deg(lean), slope])


## The cinewhoop's rings cost speed: with only their drag taken off (mass kept) it is faster.
static func _ducts_cost_speed() -> TestResult:
	var b: Build = DesignSession.default_for_class("cinewhoop_3").build(PartsCatalog.load_default())
	var ducted := b.top_speed_kmh()
	var duct := b.duct_cda_m2()
	b.drag_axes -= duct
	b._top_speed_cache = []
	var open := b.top_speed_kmh()
	return _r("cinewhoop_3: ducted is slower than open", duct.z > 0.0 and open > ducted * 1.02,
		"ducted %.1f, open %.1f km/h, ring Cd*A front %.5f m2" % [ducted, open, duct.z])


## Pitch speed: the props' AXIAL advance at top speed, J = V sin(lean) / (n D), stays below the J where the model's own
## pure-axial thrust ratio reaches zero, and below 1.3 P/D. Real props reach zero thrust at about 1.1-1.3 x P/D (UIUC
## propeller data, Brandt & Selig 2011, as the review cites it; not re-fetched here); this BEMT reaches it at ~1.0 P/D (helix
## twist, zero-lift angle 0), so it unloads EARLY, not late. The heavy classes' V / (rpm x pitch) of ~1.6 is not past
## zero thrust: at ~33 degrees of lean most of the airspeed runs edgewise across the disc, which pitch speed does not bound.
## TO MAKE IT FAIL: in Build._flat_out_forces pass `flow.x * 0.5` to ratios.thrust_ratio (props that unload half as fast).
static func _zero_thrust_advance(id: String, b: Build) -> TestResult:
	var p := b.top_speed_point()
	var g := b.prop_geometry()
	var nd: float = float(p["rpm"]) / 60.0 * g.diameter_m
	var j_ax: float = float(p["speed_mps"]) * sin(float(p["lean_rad"])) / nd
	var j0 := 9.0
	for i in range(1, 600):
		if b.forward_ratios().thrust_ratio(p["rpm"], i * 0.005 * nd, 0.0) <= 1e-4:
			j0 = i * 0.005
			break
	var pd: float = g.pitch_m / g.diameter_m
	return _r("%s: axial advance at top speed is below zero thrust" % id, nd > 0.0 and j_ax < j0 and j_ax < 1.3 * pd,
		"J_ax %.3f, model J0 %.3f, P/D %.3f, V/(rpm x pitch) %.2f" % [j_ax, j0, pd, float(p["speed_mps"]) / (pd * nd)])


## The sourced bands as a ledger: the classes listed in BAND_MISSES are outside their band, every other one inside.
static func _band_ledger() -> TestResult:
	var ok := true
	var detail := PackedStringArray()
	var catalog := PartsCatalog.load_default()
	for id: String in BANDS:
		var kmh := DesignSession.default_for_class(id).build(catalog).top_speed_kmh()
		var band: Vector2 = BANDS[id]
		var inside := kmh >= band.x and kmh <= band.y
		ok = ok and inside != BAND_MISSES.has(id)
		detail.append("%s %.1f [%d-%d]%s" % [id, kmh, band.x, band.y, "" if inside else " MISS"])
	return _r("sourced bands: inside, or a listed miss", ok, ", ".join(detail))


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
