class_name CustomCapacitors
extends CustomParts
## The capacitors a builder entered themselves (LIMITS_AUDIT sec 12, batch 5): any capacitance, any voltage
## rating, any mass. A typed capacitor is read exactly like a catalogue one: HarnessChecks compares its
## voltage to the pack's full charge and warns, never refuses. Only a non-positive capacitance, voltage or
## mass is impossible (no part to model).

const CAPACITORS_KEY := "capacitors"


func array_key() -> String:
	return CAPACITORS_KEY


func category() -> String:
	return "capacitor"


static func load_from(path: String = SAVE_PATH) -> CustomCapacitors:
	var document := CustomCapacitors.new()
	document.read_from(path)
	return document


static func make_record(name: String, capacitance_uf: float, voltage_v: float, mass_g: float,
		esr_mohm: float, diameter_mm: float, height_mm: float, source: String) -> Dictionary:
	return {
		"part_id": CustomParts.id_for_name(name, "capacitor"),
		"name": name,
		"category": "capacitor",
		"mass_g": mass_g,
		"specs": {
			"capacitance_uf": capacitance_uf,
			"voltage_v": voltage_v,
			"esr_ohm": esr_mohm / 1000.0,
			"diameter_mm": diameter_mm,
			"height_mm": height_mm,
		},
		"catalog": {"cell_range": "custom", "dielectric": "typed by the builder"},
		"source": source,
	}


func _category_problems(record: Dictionary, _catalog: PartsCatalog) -> Array[String]:
	var problems: Array[String] = []
	var specs: Variant = record.get("specs", null)
	if not (specs is Dictionary):
		problems.append("specs is required: capacitance_uf and voltage_v")
		return problems
	var s := specs as Dictionary
	for key in ["capacitance_uf", "voltage_v"]:
		var v := float(s.get(key, 0.0))
		if not is_finite(v) or v <= 0.0:
			problems.append("specs.%s must be a positive number (a capacitor with none stores nothing)" % key)
	for key in ["diameter_mm", "height_mm"]:
		var v2 := float(s.get(key, 1.0))
		if not is_finite(v2) or v2 <= 0.0:
			problems.append("specs.%s must be positive" % key)
	if not is_finite(float(s.get("esr_ohm", 0.0))) or float(s.get("esr_ohm", 0.0)) < 0.0:
		problems.append("specs.esr_ohm cannot be negative")
	return problems
