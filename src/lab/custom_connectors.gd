class_name CustomConnectors
extends CustomParts
## The pack plugs a builder entered themselves (LIMITS_AUDIT sec 12, batch 5): any family name, any rating,
## any contact resistance, any pair mass. HarnessChecks warns when the rating is below the build's current or
## the family does not mate with the pack's plug; nothing here refuses a figure for being large or small.
## Only a non-positive rating is impossible (a plug that carries nothing).

const CONNECTORS_KEY := "connectors"


func array_key() -> String:
	return CONNECTORS_KEY


func category() -> String:
	return "connector"


static func load_from(path: String = SAVE_PATH) -> CustomConnectors:
	var document := CustomConnectors.new()
	document.read_from(path)
	return document


static func make_record(name: String, family: String, continuous_a: float, burst_a: float,
		contact_mohm: float, pair_mass_g: float, source: String) -> Dictionary:
	return {
		"part_id": CustomParts.id_for_name(name, "connector"),
		"name": name,
		"category": "connector",
		"mass_g": pair_mass_g,
		"specs": {
			"continuous_a": continuous_a,
			"burst_a": burst_a,
			"contact_resistance_ohm": contact_mohm / 1000.0,
			"pigtail_mass_g": 0.0,
		},
		"catalog": {"family": family, "shipped_on_packs": false, "typical_use": "typed by the builder"},
		"source": source,
	}


func _category_problems(record: Dictionary, _catalog: PartsCatalog) -> Array[String]:
	var problems: Array[String] = []
	var specs: Variant = record.get("specs", null)
	if not (specs is Dictionary):
		problems.append("specs is required: continuous_a")
		return problems
	var s := specs as Dictionary
	var amps := float(s.get("continuous_a", 0.0))
	if not is_finite(amps) or amps <= 0.0:
		problems.append("specs.continuous_a must be positive (a plug that carries nothing is no plug)")
	var r := float(s.get("contact_resistance_ohm", 0.0))
	if not is_finite(r) or r < 0.0:
		problems.append("specs.contact_resistance_ohm cannot be negative")
	if str((record.get("catalog", {}) as Dictionary).get("family", "")).strip_edges() == "":
		problems.append("catalog.family is required: the plug's name, which the pack's plug is matched against")
	return problems
