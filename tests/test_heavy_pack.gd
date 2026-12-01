class_name TestHeavyPack
extends RefCounted
## The 12S2P 22 Ah heavy-lift pack (24 x 22000 mAh / ~500 g / 2.5 mOhm / 25C cells, a 150 A-class
## plug, 8 AWG, 150 mm lead) can be typed into the Pack designer, saved, and then picked for a Heavy
## Lift X8 project. Every step goes through the designer's own setters and Save, then the Design Space
## shelf is read with no manual refresh. Before the range/gauge/connector fixes, series clamped to 8,
## the typed figures clamped to the spin boxes' old maxima and 8 AWG / AS150 did not exist.

const SCRATCH := "user://test_heavy_pack_parts.json"
const CHARGE := "user://test_heavy_pack_charge.json"


static func _wipe(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func run() -> Array:
	var results: Array = []
	_wipe(SCRATCH)
	_wipe(CHARGE)
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = CHARGE
	ds.open_pack_designer()
	var d := ds.pack_designer
	d.open_new()
	d.set_cell("custom_cell")
	d.set_custom_field("mah", 22000.0)
	d.set_custom_field("mass_g", 500.0)
	d.set_custom_field("r_mohm", 2.5)
	d.set_custom_field("max_cont_a", 550.0)
	d.set_custom_field("max_burst_a", 1100.0)
	d.set_custom_field("length_mm", 205.0)
	d.set_custom_field("width_mm", 77.0)
	d.set_custom_field("thickness_mm", 30.0)
	d.set_series(12)
	d.set_parallel(2)
	d.set_wiring("AS150", 8, 150.0)
	d.name_field.text = "Heavy 12S2P 22Ah"
	var f := d.design.derive()
	results.append(TestResult.new("the typed figures survive the designer's own limits",
		d.design.series == 12 and d.design.parallel == 2 and d.design.lead_awg == 8
		and d.design.connector_family == "AS150" and is_equal_approx(float(f["mah"]), 44000.0)
		and absf(float(f["nominal_v"]) - 44.4) < 0.01 and float(f["mass_g"]) > 12000.0,
		"S%d P%d awg %d %s mah %s v %s mass %s" % [d.design.series, d.design.parallel, d.design.lead_awg,
			d.design.connector_family, f["mah"], f["nominal_v"], f["mass_g"]]))

	var id := d.save()
	var saved := PartsCatalog.load_with_custom(SCRATCH).get_part(id)
	var specs: Dictionary = saved.get("specs", {})
	results.append(TestResult.new("it saves, as a 12-cell 44 Ah record",
		id != "" and not saved.is_empty() and int(specs.get("cells", 0)) == 12
		and is_equal_approx(float(specs.get("mah", 0.0)), 44000.0), "id '%s'" % id))

	var fit := ClassFit.verdict("heavy_lift_x8", "battery", id, ds._catalog)
	results.append(TestResult.new("the Heavy Lift X8 battery shelf offers it as made for the class",
		bool(fit["fits"]), String(fit["reason"])))
	var pick := ds.choose("battery", id)
	results.append(TestResult.new("and the project can fit it",
		bool(pick.get("ok", false)), String(pick.get("reason", ""))))
	_wipe(SCRATCH)
	_wipe(CHARGE)
	return results
