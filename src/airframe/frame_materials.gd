class_name FrameMaterials
extends RefCounted
## The material table of airframe.md §6.1, loaded off disk the way PartsCatalog loads a part
## category — same JSON-in-repo reasoning (architecture.md: a binary file cannot be reviewed in a
## pull request), same strict-about-structure/silent-about-extra-fields parsing, same
## `load_errors` + `is_valid()` shape, so a caller that already knows one knows this.
##
## ## Why materials became their own file, and not one more field on a frame
##
## `material` currently lives in frames.json's `catalog` block — browsing metadata — for the honest
## reason that nothing read it. airframe.md §6.1 moves it into physics: the day the model grows a
## stiffness term is the day material becomes physics-bearing. A density and a modulus that the
## mass, resonance and stress maths all multiply by cannot be a free-text string on twelve frames;
## it has to be one table with one number per property and a citation beside it.
##
## ## The direction-dependent modulus, and the tier it is quoted at
##
## A 3K twill plate is NOT isotropic. It is stiff along the weave (0° and 90°) and roughly 30% less
## stiff at 45°, so an arm cut diagonally across a sheet is a different arm from one cut along it.
## That is modelled here as two parameters — `youngs_modulus_gpa` (the stiff axis) and
## `youngs_modulus_45_gpa` — and `modulus_at_angle_gpa()` interpolates between them. §8 puts E(θ)
## in the CHARACTERISTIC tier: it may say which of two layups is stiffer and it may never put an
## error bar on the difference, which is why the data file labels it and why anything drawing this
## must carry the label through to its legend. A quasi-isotropic layup genuinely is
## direction-independent — which is exactly what builders pay extra for, and now the app can say
## why — so it carries no 45° value and `is_anisotropic()` is false for it.
##
## Nothing here is a part. Materials have no mass and no part_id: mass is always geometry times
## `density_kg_m3` (§5.1), computed by HardwareMass and by the polygon integrals, never tabulated.

const MATERIALS_PATH := "res://data/materials.json"

## The physically sane band any density must land in, fixed before the table was read rather than
## around it. The floor is below TPU and printed nylon (930 kg/m³ is the lightest thing on an
## airframe; a foam pad is modelled as a pad, not as bulk material). The ceiling is above steel
## (7850) with room, and well below the point where a number is a units slip — a density quoted in
## g/cm³ by mistake lands near 1-8, three orders low, and one quoted in g/m³ lands absurdly high.
## This is a TYPO NET, not a claim about materials science.
const DENSITY_MIN_KG_M3 := 500.0
const DENSITY_MAX_KG_M3 := 9000.0

## The tiers a tube row may claim: a vendor datasheet for that product, or a handbook value for the alloy/layup.
const TUBE_TIERS := ["published", "estimated"]

## material_id -> Dictionary, the whole record.
var by_id: Dictionary = {}
## In file order, which is the order §6.1 tabulates them and the order any list should show.
var ordered: Array = []
var load_errors: Array[String] = []


static func load_default(path: String = MATERIALS_PATH) -> FrameMaterials:
	var table := FrameMaterials.new()
	table._load(path)
	return table


func _load(path: String) -> void:
	if not FileAccess.file_exists(path):
		load_errors.append("%s: file not found" % path)
		return

	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null or not parsed is Dictionary or not parsed.has("materials"):
		load_errors.append("%s: not a JSON object with a \"materials\" array" % path)
		return

	for entry in parsed["materials"]:
		# Structure only. A record missing an id, a density or a citation is a record the physics
		# would silently multiply by zero, so it is refused loudly here; a record carrying a field
		# this version does not read yet is fine and is kept.
		if not entry is Dictionary or not entry.has("material_id") or not entry.has("specs"):
			load_errors.append("%s: entry missing material_id or specs" % path)
			continue
		var specs: Dictionary = entry["specs"]
		if not specs.has("density_kg_m3"):
			load_errors.append("%s: %s has no density_kg_m3" % [path, entry["material_id"]])
			continue
		if str(entry.get("source", "")).strip_edges().is_empty():
			load_errors.append("%s: %s has no source" % [path, entry["material_id"]])
			continue
		# Tube rows (tube-arm spec section 2): no source_url and tier, no row. Unsourced tube data is refused, never
		# defaulted, because a tube modulus borrowed from a plate would be exactly the wrong number made to look right.
		var catalog: Dictionary = entry.get("catalog", {})
		if str(catalog.get("form", "")) == "tube":
			if not str(entry.get("source_url", "")).begins_with("https://"):
				load_errors.append("%s: tube row %s has no https source_url" % [path, entry["material_id"]])
				continue
			if not (str(catalog.get("tier", "")) in TUBE_TIERS):
				load_errors.append("%s: tube row %s needs catalog.tier of published or estimated" % [path, entry["material_id"]])
				continue
		var bad_strength := false
		for rec in entry.get("strengths", []):
			var problem := record_problem(rec) if rec is Dictionary else "not an object"
			if problem != "":
				load_errors.append("%s: %s strengths: %s" % [path, entry["material_id"], problem])
				bad_strength = true
		if bad_strength:
			continue
		by_id[str(entry["material_id"])] = entry
		ordered.append(entry)


## The `_schema` prose the file carries. Nothing in the app reads it — it exists for the next
## contributor, which is exactly why a test holds it to what it claims. Read off disk rather than
## kept as parsed state, so it cannot become one more thing to keep in step.
static func schema(path: String = MATERIALS_PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return ""
	return str((parsed as Dictionary).get("_schema", ""))


func get_material(material_id: String) -> Dictionary:
	return by_id.get(material_id, {})

func ids() -> Array:
	var out: Array = []
	for entry in ordered:
		out.append(str(entry["material_id"]))
	return out

## The ids a PLATE frame may be made of: every row that is not a tube or a reference row (a published measurement of another material). A tube row has a tube's modulus and must
## never be offered as the stock of a flat plate.
func frame_stock_ids() -> Array:
	var out: Array = []
	for entry in ordered:
		if not (str((entry.get("catalog", {}) as Dictionary).get("form", "")) in ["tube", "reference"]):
			out.append(str(entry["material_id"]))
	return out

func is_valid() -> bool:
	return load_errors.is_empty() and not ordered.is_empty()


## kg/m³. The number every mass in the airframe is geometry multiplied by, which is why it is the
## one field a record may not load without.
func density(material_id: String) -> float:
	return float(get_material(material_id).get("specs", {}).get("density_kg_m3", 0.0))

## GPa along the stiff axis (0°/90° for a weave; the only axis there is for everything else).
func modulus_gpa(material_id: String) -> float:
	return float(get_material(material_id).get("specs", {}).get("youngs_modulus_gpa", 0.0))

## MPa, or 0.0 where the material has no meaningful structural strength and the table declines to
## invent one (TPU 95A). A caller wanting a stress margin must treat 0.0 as "not answerable here"
## rather than as "fails" — §8 forbids a number where there is no source for one.
func strength_mpa(material_id: String) -> float:
	return float(get_material(material_id).get("specs", {}).get("strength_mpa", 0.0))

## How a part of this material is made (item 19): "printed" (FDM or SLS: strength by print direction), "moulded" (injection
## moulded: isotropic at the moulded-bar figure, with a caveat), "cut" (sheet, tube or bar: everything before item 19), or
## "unknown" for an id the table does not hold. An unknown material is NEVER "cut": it is not carbon, it is nothing.
const PROCESS_PRINTED := "printed"
const PROCESS_MOULDED := "moulded"
const PROCESS_CUT := "cut"
const PROCESS_UNKNOWN := "unknown"
## Mutation hook for the item 19 checks: "" in the app.
static var plant := ""

func process(material_id: String) -> String:
	var row := get_material(material_id)
	if row.is_empty():
		return PROCESS_CUT if plant == "unknown_as_carbon" else PROCESS_UNKNOWN
	var p := str((row.get("catalog", {}) as Dictionary).get("process", ""))
	return p if p in [PROCESS_PRINTED, PROCESS_MOULDED] else PROCESS_CUT

## GPa across the layers (a bar printed upright), or NAN where the table has no Z modulus for this material.
func modulus_z_gpa(material_id: String) -> float:
	var specs: Dictionary = get_material(material_id).get("specs", {})
	return float(specs["youngs_modulus_z_gpa"]) if specs.has("youngs_modulus_z_gpa") else NAN

## Why a moulded figure is the test bar's and not the part's ("" for anything not moulded).
func moulded_caveat(material_id: String) -> String:
	return str((get_material(material_id).get("catalog", {}) as Dictionary).get("moulded_caveat", ""))

## How the bars behind a printed row's figures were printed ({} where the row is not printed or does not say).
func print_specimen(material_id: String) -> Dictionary:
	return get_material(material_id).get("print_specimen", {})

## Whether this material's stiffness depends on which way the part was cut out of the sheet.
func is_anisotropic(material_id: String) -> bool:
	return get_material(material_id).get("specs", {}).has("youngs_modulus_45_gpa")


## E(θ) for a part cut at `angle_deg` to the sheet's 0° weave direction.
##
## CHARACTERISTIC (§8): ranking only, no error bar, ever, until something is measured. The shape is
## the simplest thing that has the two facts we actually have — E(0°) = E(90°) = stiff axis,
## E(45°) = the knockdown value — and nothing else: a cos(4θ) blend between them, which is periodic
## in 90° exactly as a balanced 0/90 weave is. It is not a laminate-theory solution and does not
## pretend to be one; laminate theory would need ply-by-ply data this table does not have and the
## builder does not know. For an isotropic material this returns the single modulus at every angle,
## which is the whole point of paying for a quasi-isotropic layup.
func modulus_at_angle_gpa(material_id: String, angle_deg: float) -> float:
	var stiff := modulus_gpa(material_id)
	if not is_anisotropic(material_id):
		return stiff
	var soft := float(get_material(material_id)["specs"]["youngs_modulus_45_gpa"])
	# 1 at 0° and 90°, 0 at 45°. deg_to_rad(4 * angle) has period 90° in angle.
	var blend := (cos(deg_to_rad(4.0 * angle_deg)) + 1.0) * 0.5
	return soft + (stiff - soft) * blend


## ---------------------------------------------------------------------------------------------
## Sourced strengths (frame item 2). Every record in a material's `strengths` list carries its URL,
## standard, conditions and tier. A property with no record answers NAN and a reason, never 0.0 and
## NEVER the pull strength above: a tensile figure used as a bending or bearing figure is exactly
## the wrong number made to look right.

const NOT_SOURCED_REASON := "not sourced"
## property -> {label, unit hint}. The order is the order the material card lists them.
const STRENGTH_PROPERTIES := [
	{"property": "bending_strength", "label": "Bending strength"},
	{"property": "compression_strength", "label": "Compression strength"},
	{"property": "shear_strength", "label": "In-plane shear strength"},
	{"property": "shear_strength_hot_wet", "label": "In-plane shear, hot and wet (250 F), for comparison"},
	{"property": "shear_strength_5pct_strain", "label": "In-plane shear at 5 % strain (test cut-off)"},
	{"property": "interlaminar_shear_strength", "label": "Layer-to-layer shear strength"},
	{"property": "bearing_strength_offset", "label": "Bolt-hole bearing, 2% offset"},
	{"property": "bearing_strength_ultimate", "label": "Bolt-hole bearing, ultimate"},
	{"property": "tensile_strength", "label": "Tensile strength"},
	{"property": "tensile_first_damage", "label": "Tensile, first damage (0.2 % offset)"},
	{"property": "yield_strength", "label": "Yield strength"},
	{"property": "shear_modulus", "label": "Shear modulus"},
	{"property": "fatigue_strength", "label": "Fatigue strength"},
	{"property": "weld_line_strength", "label": "Strength at a weld line (moulded)"},
	{"property": "glass_transition_c", "label": "Glass transition"},
	{"property": "hdt_1p8_c", "label": "Softens under 1.8 MPa load"},
	{"property": "hdt_0p45_c", "label": "Softens under 0.45 MPa load"},
	{"property": "vicat_c", "label": "Vicat softening"},
]
## "not stated" is a direction in its own right: a datasheet that does not say how its coupons were cut is not a "0/90" figure, and
## never falls back to or from one.
const DIRECTIONS := ["any", "0/90", "45", "not stated", "along fibres", "across fibres", "X-Y", "Z"]
## Bolt-hole bearing depends on how far the hole is from the plate edge (e/D) and how wide the plate is (w/D), so a bearing record
## carries the condition it was tested at and there is no single headline number. Read them with `bearing()`.
const BEARING_PROPERTIES := ["bearing_strength_offset", "bearing_strength_ultimate"]
const BEARING_BELOW_RANGE := "joint below the tested range"
const RECORD_TIERS := ["published", "handbook"]


## The answer for `property` at `direction`, as {value, value_high, unit, tier, source, source_url, standard, conditions, note,
## product, reason, count, records}. Where several datasheets (several records) cover the property, none is averaged and none is
## picked for looking best: `value` is the LOWEST of them (and the record fields describe that lowest one), `value_high` the
## highest, `count` how many records, `records` every one. A record may itself print a range (value_high). `value` is NAN and
## `reason` is "not sourced" when the material has no such record. Directions never fall back: asking for 45 degrees gets only
## a 45 degree record, never the 0/90 or "any" one.
func strength(material_id: String, property: String, direction := "any") -> Dictionary:
	if property in BEARING_PROPERTIES:
		# Never one headline figure: with no joint given, the lowest tested condition (see `bearing`).
		return bearing(material_id, property == "bearing_strength_ultimate")
	var matches: Array = []
	for rec in get_material(material_id).get("strengths", []):
		if str(rec.get("property", "")) == property and str(rec.get("direction", "any")) == direction:
			var one: Dictionary = (rec as Dictionary).duplicate()
			one["value"] = float(rec["value"])
			one["value_high"] = float(rec.get("value_high", rec["value"]))
			matches.append(one)
	if matches.is_empty():
		return _no_answer(property, direction, NOT_SOURCED_REASON, [])
	var lowest: Dictionary = matches[0]
	var high := -INF
	for one in matches:
		if float(one["value"]) < float(lowest["value"]):
			lowest = one
		high = maxf(high, float(one["value_high"]))
	var out: Dictionary = lowest.duplicate()
	out["value_high"] = high
	out["reason"] = ""
	out["count"] = matches.size()
	out["records"] = matches
	return out


static func _no_answer(property: String, direction: String, reason: String, records: Array) -> Dictionary:
	return {"value": NAN, "value_high": NAN, "unit": "", "tier": "", "source": "", "source_url": "", "product": "",
		"standard": "", "conditions": "", "note": "", "reason": reason, "property": property, "direction": direction,
		"count": records.size(), "records": records}


## Bolt-hole bearing for a joint `e_over_d` (edge distance over hole diameter) and `w_over_d` (plate width over hole diameter).
## Every figure a source printed is kept with the e/D and w/D it was tested at. The answer is the figure of the NEAREST LOWER tested
## condition: a record counts only if it was tested at no larger e/D and no larger w/D than the joint (a record that states no
## w/D puts no limit on it), and of those the closest one wins (ties: the lower figure). Nothing is interpolated or extrapolated.
## A joint below every tested condition answers NAN with reason "joint below the tested range". With neither e/D nor w/D given the
## answer is the lowest figure on file. A geometry given on one axis only limits that axis. `records` is every tested condition,
## `count` how many, and `e_over_d` / `w_over_d` on the answer are the conditions the figure was tested at. Offset and ultimate are
## different properties: `ultimate` picks which.
func bearing(material_id: String, ultimate := false, e_over_d := NAN, w_over_d := NAN) -> Dictionary:
	var property := "bearing_strength_ultimate" if ultimate else "bearing_strength_offset"
	var all: Array = []
	for rec in get_material(material_id).get("strengths", []):
		if str(rec.get("property", "")) == property:
			var one: Dictionary = (rec as Dictionary).duplicate()
			one["value"] = float(rec["value"])
			one["value_high"] = float(rec["value"])
			all.append(one)
	if all.is_empty():
		return _no_answer(property, "any", NOT_SOURCED_REASON, [])
	var best: Dictionary = {}
	var best_distance := INF
	var tested_e := INF
	var tested_w := INF
	var geometry_given := not is_nan(e_over_d) or not is_nan(w_over_d)
	for one in all:
		var e_t := float(one["e_over_d"])
		var w_t := float(one.get("w_over_d", NAN))
		tested_e = minf(tested_e, e_t)
		if not is_nan(w_t):
			tested_w = minf(tested_w, w_t)
		if not is_nan(e_over_d) and e_t > e_over_d + 1e-9:
			continue
		if not is_nan(w_over_d) and not is_nan(w_t) and w_t > w_over_d + 1e-9:
			continue
		var distance := 0.0
		if geometry_given:
			if not is_nan(e_over_d):
				distance += (e_over_d - e_t) / e_over_d
			if not is_nan(w_over_d) and not is_nan(w_t):
				distance += (w_over_d - w_t) / w_over_d
		if best.is_empty() or distance < best_distance - 1e-12 \
				or (absf(distance - best_distance) <= 1e-12 and float(one["value"]) < float(best["value"])):
			best = one
			best_distance = distance
	if best.is_empty():
		var floor_words := "e/D %s" % _ratio_text(tested_e)
		if tested_w < INF:
			floor_words += " and w/D %s" % _ratio_text(tested_w)
		var below := _no_answer(property, "any", "%s: tested from %s up" % [BEARING_BELOW_RANGE, floor_words], all)
		return below
	var out: Dictionary = best.duplicate()
	out["reason"] = ""
	out["count"] = all.size()
	out["records"] = all
	return out


static func _ratio_text(v: float) -> String:
	return "%d" % int(v) if absf(v - round(v)) < 0.05 else "%.1f" % v


## Just the number: the LOWEST value across every record for the property (and the low end of a printed range), NAN when not sourced.
func strength_value(material_id: String, property: String, direction := "any") -> float:
	return float(strength(material_id, property, direction)["value"])


func bending_strength_mpa(material_id: String, direction := "any") -> float:
	return strength_value(material_id, "bending_strength", direction)

func compression_strength_mpa(material_id: String, direction := "any") -> float:
	return strength_value(material_id, "compression_strength", direction)

func shear_strength_mpa(material_id: String, direction := "any") -> float:
	return strength_value(material_id, "shear_strength", direction)

func interlaminar_shear_strength_mpa(material_id: String, direction := "any") -> float:
	return strength_value(material_id, "interlaminar_shear_strength", direction)

## MPa for a joint of this geometry (see `bearing`), NAN with no record or when the joint is below the tested range.
func bearing_strength_mpa(material_id: String, ultimate := false, e_over_d := NAN, w_over_d := NAN) -> float:
	return float(bearing(material_id, ultimate, e_over_d, w_over_d)["value"])

func shear_modulus_gpa(material_id: String, direction := "any") -> float:
	return strength_value(material_id, "shear_modulus", direction)

## The sourced gaps a material records ("not_sourced": property, direction, what was searched), for a card row to say why it is blank.
func not_sourced_note(material_id: String, property: String, direction: String) -> String:
	for g in get_material(material_id).get("not_sourced", []):
		if str(g.get("property", "")) == property and str(g.get("direction", "any")) == direction:
			return str(g.get("searched", ""))
	return ""

## Every test condition a source printed for a property (CTD, RTD, ETW, ETW2), each its own entry with mean, minimum, specimen count,
## temperature, moisture, page and URL. `property` is e.g. "in_plane_shear_0p2_offset"; "" for all. These are kept for reading; the
## limits the app uses are the `strengths` records.
func test_conditions(material_id: String, property := "") -> Array:
	var out: Array = []
	for e in get_material(material_id).get("test_conditions", []):
		if property == "" or str(e.get("property", "")) == property:
			out.append(e)
	return out

## The directions a material has any record for, for a card that shows one line per direction.
func directions_of(material_id: String, property: String) -> Array:
	var out: Array = []
	for rec in get_material(material_id).get("strengths", []):
		if str(rec.get("property", "")) == property and not out.has(str(rec.get("direction", "any"))):
			out.append(str(rec.get("direction", "any")))
	return out

## Why a record is refused at load: URL, standard, conditions, tier and source are all required.
static func record_problem(rec: Dictionary) -> String:
	for key in ["property", "value", "unit", "source", "product", "standard", "conditions"]:
		if not rec.has(key) or str(rec[key]).strip_edges().is_empty():
			return "no %s" % key
	if not str(rec.get("source_url", "")).begins_with("https://"):
		return "no https source_url"
	if not (str(rec.get("tier", "")) in RECORD_TIERS):
		return "tier must be published or handbook"
	if not (str(rec.get("direction", "any")) in DIRECTIONS):
		return "unknown direction"
	if not (typeof(rec["value"]) in [TYPE_FLOAT, TYPE_INT]) or float(rec["value"]) <= 0.0:
		return "value must be a positive number"
	if rec.has("value_high") and (not (typeof(rec["value_high"]) in [TYPE_FLOAT, TYPE_INT]) or float(rec["value_high"]) < float(rec["value"])):
		return "value_high must be a number not below value"
	for key in ["e_over_d", "w_over_d"]:
		if rec.has(key) and (not (typeof(rec[key]) in [TYPE_FLOAT, TYPE_INT]) or float(rec[key]) <= 0.0):
			return "%s must be a positive number" % key
	if str(rec["property"]) in BEARING_PROPERTIES and not rec.has("e_over_d"):
		return "a bearing figure needs the e_over_d it was tested at"
	return ""
