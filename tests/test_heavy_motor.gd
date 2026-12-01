class_name TestHeavyMotor
extends RefCounted
## The Hobbywing X8 G2 100KV (KV 100, 750 g, stator 81 x 20 mm, 75 A, Rm 40 mohm, Io 1.5 A) can be built in the
## Motor designer, saved, and then picked for a Heavy Lift X8 project. Every step goes through the designer's own
## setters and Save, then the shelf and the project are read. Before this change the stator grid ended at 3115 (31 mm),
## KV was limited to the sizes' listed options, and mass, Rm, Io and max current came only from a small-quad formula
## (it priced an 81 x 20 mm stator at 1136 g and 9 A of idle current).

const SCRATCH := "user://test_heavy_motor_parts.json"
const CHARGE := "user://test_heavy_motor_charge.json"


static func _wipe(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _near(a: float, b: float, rel: float) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1e-12)


## The designer, opened over a Heavy Lift X8 project, with the X8 G2 100KV typed in through its own setters.
static func build_x8_g2(ds: DesignSpace) -> MotorDesigner:
	ds.open_motor_designer()
	var d := ds.motor_designer
	d.open_new()
	d.set_stator("8120")
	d.set_kv(100.0)
	d.set_mount("50 x 50 mm, M5")
	d.set_figure("mass_g", 750.0)
	d.set_figure("rm_ohm", 0.040)
	d.set_figure("io_a", 1.5)
	d.set_figure("max_current_a", 75.0)
	d.name_field.text = "Hobbywing X8 G2 100KV"
	return d


static func run() -> Array:
	var results: Array = []
	_wipe(SCRATCH)
	_wipe(CHARGE)
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = CHARGE
	var d := build_x8_g2(ds)
	var f := d.figures()
	results.append(TestResult.new("the typed figures survive the designer's own limits (stator 81x20, 100 KV, 750 g, 40 mohm, 1.5 A, 75 A)",
		d.design.size == "8120" and is_equal_approx(float(f["stator_diameter_mm"]), 81.0) and is_equal_approx(float(f["stator_height_mm"]), 20.0)
		and is_equal_approx(float(f["kv"]), 100.0) and is_equal_approx(float(f["mass_g"]), 750.0)
		and is_equal_approx(float(f["rm_ohm"]), 0.040) and is_equal_approx(float(f["io_a"]), 1.5)
		and is_equal_approx(float(f["max_current_a"]), 75.0) and d.design.mount == "50 x 50 mm, M5",
		"%s kv %s mass %s rm %s io %s imax %s mount %s" % [d.design.size, f.get("kv"), f.get("mass_g"), f.get("rm_ohm"), f.get("io_a"), f.get("max_current_a"), d.design.mount]))

	var id := d.save()
	var saved := PartsCatalog.load_with_custom(SCRATCH).get_part(id)
	var specs: Dictionary = saved.get("specs", {})
	results.append(TestResult.new("it saves as a custom motor carrying those figures and a 50x50 mount",
		id != "" and not saved.is_empty() and _near(float(saved.get("mass_g", 0.0)), 750.0, 1e-9)
		and _near(float(specs.get("rm_ohm", 0.0)), 0.040, 1e-9) and _near(float(specs.get("io_a", 0.0)), 1.5, 1e-9)
		and _near(float(specs.get("max_amps", 0.0)), 75.0, 1e-9) and _near(float(specs.get("stator_diameter_mm", 0.0)), 81.0, 1e-9)
		and str(saved.get("mount_pattern", "")) == "50x50", "id '%s' %s" % [id, str(saved.get("mount_pattern"))]))

	var fit := ClassFit.verdict("heavy_lift_x8", "motor", id, ds._catalog)
	results.append(TestResult.new("the Heavy Lift X8 motor shelf offers it as made for the class", bool(fit["fits"]), String(fit["reason"])))
	var pick := ds.choose("motor", id)
	results.append(TestResult.new("and the project can fit it", bool(pick.get("ok", false)), String(pick.get("reason", ""))))
	_wipe(SCRATCH)
	_wipe(CHARGE)
	return results
