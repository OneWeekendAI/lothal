class_name ArmHub
extends RefCounted
## The hub a tube arm set bolts to (tube-arm spec section 4): plates, standoffs and N clamp seats. Lives in the arm model
## dictionary under "hub":
##   {"plates": {"count", "radius_mm", "thickness_mm", "material_id"},
##    "standoffs": {"count", "od_mm", "wall_mm" (0 = solid), "length_mm", "material_id"},
##    "clamp_seats": {"count", "mass_g_each"},
##    "mass_g": typed total, optional}
## The mass is DERIVED from that geometry and the material table's densities. A typed "mass_g" wins and is labelled
## "yours". A part whose size or material is missing contributes nothing and is named in `missing`, so a hub is never
## quietly lighter than it looks.

static func _plates_kg(p: Dictionary, materials: FrameMaterials) -> float:
	var rho := materials.density(String(p.get("material_id", "")))
	var r := float(p.get("radius_mm", 0.0)) * 1.0e-3
	return float(p.get("count", 0)) * PI * r * r * float(p.get("thickness_mm", 0.0)) * 1.0e-3 * rho


static func _standoffs_kg(s: Dictionary, materials: FrameMaterials) -> float:
	var rho := materials.density(String(s.get("material_id", "")))
	var od := float(s.get("od_mm", 0.0))
	var id := maxf(od - 2.0 * float(s.get("wall_mm", 0.0)), 0.0) if float(s.get("wall_mm", 0.0)) > 0.0 else 0.0
	var area := PI / 4.0 * (od * od - id * id) * 1.0e-6
	return float(s.get("count", 0)) * area * float(s.get("length_mm", 0.0)) * 1.0e-3 * rho


## {mass_g, basis ("derived" | "yours" | "unset"), missing: [..]}.
static func mass(model: Dictionary, materials: FrameMaterials) -> Dictionary:
	var hub: Variant = model.get("hub", null)
	if not (hub is Dictionary) or (hub as Dictionary).is_empty():
		return {"mass_g": 0.0, "basis": "unset", "missing": ["hub"]}
	var h: Dictionary = hub
	if h.has("mass_g") and float(h["mass_g"]) > 0.0:
		return {"mass_g": float(h["mass_g"]), "basis": "yours", "missing": []}
	var missing: Array = []
	var g := 0.0
	if h.get("plates") is Dictionary and materials.density(String(h["plates"].get("material_id", ""))) > 0.0:
		g += _plates_kg(h["plates"], materials) * 1000.0
	else:
		missing.append("plates")
	if h.get("standoffs") is Dictionary and materials.density(String(h["standoffs"].get("material_id", ""))) > 0.0:
		g += _standoffs_kg(h["standoffs"], materials) * 1000.0
	else:
		missing.append("standoffs")
	if h.get("clamp_seats") is Dictionary and float(h["clamp_seats"].get("mass_g_each", 0.0)) > 0.0:
		g += float(h["clamp_seats"].get("count", 0)) * float(h["clamp_seats"]["mass_g_each"])
	else:
		missing.append("clamp_seats")
	return {"mass_g": g, "basis": "derived", "missing": missing}
