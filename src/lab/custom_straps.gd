class_name CustomStraps
extends CustomParts
## The battery straps a builder entered themselves (LIMITS_AUDIT sec 12, batch 5): any width, length and
## mass. The harness weighs `count` of them (any count from 1), so a heavy pack's four-strap hold is typed
## as one strap and a count.

const STRAPS_KEY := "straps"


func array_key() -> String:
	return STRAPS_KEY


func category() -> String:
	return "strap"


static func load_from(path: String = SAVE_PATH) -> CustomStraps:
	var document := CustomStraps.new()
	document.read_from(path)
	return document


static func make_record(name: String, width_mm: float, length_mm: float, mass_g: float, material: String,
		source: String) -> Dictionary:
	return {
		"part_id": CustomParts.id_for_name(name, "strap"),
		"name": name,
		"category": "strap",
		"mass_g": mass_g,
		"specs": {"width_mm": width_mm, "length_mm": length_mm},
		"catalog": {"material": material if material != "" else "typed by the builder", "typical_use": "typed by the builder"},
		"source": source,
	}


func _category_problems(record: Dictionary, _catalog: PartsCatalog) -> Array[String]:
	var problems: Array[String] = []
	var specs: Variant = record.get("specs", null)
	if not (specs is Dictionary):
		problems.append("specs is required: width_mm and length_mm")
		return problems
	for key in ["width_mm", "length_mm"]:
		var v := float((specs as Dictionary).get(key, 0.0))
		if not is_finite(v) or v <= 0.0:
			problems.append("specs.%s must be positive" % key)
	return problems
