class_name CustomMounts
extends CustomParts
## The motor soft mounts (grommet sets) a builder entered themselves (LIMITS_AUDIT sec 9/12, batch 5). One
## record is ONE MOTOR'S set. The builder types the durometer and the set's mass; the density is derived so
## SoftMount's own mass law (density x area x thickness x grommets) gives exactly the typed mass at the
## part's own thickness. Any durometer on the Shore A scale is kept (past the usual 40-90 it is a warning);
## Shore A ends at 100 and the Gent law has no answer there, so 100 and above are refused with that reason.

const MOUNTS_KEY := "mounts"
const SHORE_A_MAX := 100.0
const DEFAULT_GROMMETS := 4
const DEFAULT_THICKNESS_MM := 1.0
const DEFAULT_AREA_MM2 := 4.0


func array_key() -> String:
	return MOUNTS_KEY


func category() -> String:
	return "mount"


static func load_from(path: String = SAVE_PATH) -> CustomMounts:
	var document := CustomMounts.new()
	document.read_from(path)
	return document


## `mass_g` is the whole set for one motor, at `thickness_mm`.
static func make_record(name: String, shore_a: float, mass_g: float, grommets: int, thickness_mm: float,
		area_mm2: float, source: String) -> Dictionary:
	var volume_m3 := area_mm2 * 1.0e-6 * thickness_mm * 1.0e-3 * float(grommets)
	var density := (mass_g / 1000.0) / volume_m3 if volume_m3 > 0.0 else 0.0
	return {
		"part_id": CustomParts.id_for_name(name, "mount"),
		"name": name,
		"category": "mount",
		"mass_g": mass_g,
		"specs": {
			"shore_a": shore_a,
			"contact_area_mm2": area_mm2,
			"grommets_per_motor": grommets,
			"thickness_mm": thickness_mm,
			"density_kg_m3": density,
		},
		"assumed": ["contact_area_mm2", "thickness_mm"],
		"catalog": {"shore_class": "%dA" % int(roundf(shore_a)), "material": "typed by the builder"},
		"source": source,
	}


func _category_problems(record: Dictionary, _catalog: PartsCatalog) -> Array[String]:
	var problems: Array[String] = []
	var specs: Variant = record.get("specs", null)
	if not (specs is Dictionary):
		problems.append("specs is required: shore_a and the grommet geometry")
		return problems
	var s := specs as Dictionary
	var shore := float(s.get("shore_a", 0.0))
	if not is_finite(shore) or shore <= 0.0 or shore >= SHORE_A_MAX:
		problems.append("specs.shore_a must be above 0 and below 100: the Shore A scale ends at 100 and the stiffness law has no answer there (use the Shore A figure of a softer pad)")
	if int(s.get("grommets_per_motor", 0)) < 1:
		problems.append("specs.grommets_per_motor must be at least 1")
	for key in ["contact_area_mm2", "thickness_mm", "density_kg_m3"]:
		var v := float(s.get(key, 0.0))
		if not is_finite(v) or v <= 0.0:
			problems.append("specs.%s must be positive" % key)
	return problems
