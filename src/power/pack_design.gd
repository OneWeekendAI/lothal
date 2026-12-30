class_name PackDesign
extends RefCounted
## A pack built from cells: a cell, an S x P layout and the pack's own pigtail. derive() turns that
## into figures and to_record() into the catalog-shaped battery record, which is the ONLY thing the
## drone ever sees (Build reads specs.{cells,nominal_v,mah,internal_r_ohm,chemistry,c_rating} and
## mass_g exactly as it does for a shelf preset).
##
## NO DOUBLE COUNT WITH THE HARNESS. Harness owns the aircraft half of the connector, the main lead
## from connector to stack, and the connector's contact resistance (HarnessChecks.trunk_resistance_ohm).
## So the figures here include only the PACK side: two conductors of pigtail, and the pack half of the
## connector's mass. Contact resistance is reported as read-only info and never enters internal_r_ohm.
##
## All figures are ideal / datasheet ("typical" for a class-typical cell): cell values come from cells.json, wiring from WireGauge. The
## interconnect/wrap allowance is a labelled guess.

const BASIS := "ideal / datasheet"
## A class-typical cell (a generic LiPo pouch class) has no single datasheet behind it.
const BASIS_TYPICAL := "typical"
## A custom cell: the figures are the builder's own, not a datasheet's.
const BASIS_OWN := "from your own cell"
const LEGACY_BASIS := "legacy (typed figures)"

## Nickel strip, solder and heat-shrink per cell. A guess, shown to the user as an estimate.
const INTERCONNECT_WRAP_G_PER_CELL := 1.0

## The USUAL layout range, not a limit: the Heavy Lift X8 class flies 12-14S (DroneClass `cells`).
## Any S >= 1 and P >= 1 is derived exactly as typed (a 24S4P pack is just 96 cells); a layout past the
## usual top is warned about (see unusual_layout()), never clamped. Only 0 or fewer cells is refused:
## a pack with no cells in a row or no row is not a pack.
const S_RANGE := Vector2i(1, 14)
const P_RANGE := Vector2i(1, 6)

const PIGTAIL_CONDUCTORS := 2

static var _catalog_cache: PartsCatalog = null

var name: String = "My pack"
## Set once the pack has been saved; empty means "derive it from the name on save".
var part_id: String = ""
var cell: Dictionary = {}
var series: int = 4
var parallel: int = 1
var connector_family: String = "XT60"
## The plug family name for a pack with its own plug rated however its builder says (any amps,
## contact resistance and mass): continuous_a, burst_a, contact_resistance_ohm, mass_g.
const CUSTOM_PLUG := "Custom"
var custom_connector: Dictionary = {}
var lead_awg: int = 14
var lead_length_mm: float = 100.0
## Non-empty only for a migrated pack: the typed specs it keeps exactly, and its typed mass.
var legacy_specs: Dictionary = {}
var legacy_mass_g: float = 0.0
## The per-figure sources of a shelf pack held as typed figures; empty for one the builder typed.
var legacy_provenance: Dictionary = {}

## The cell figures each worked-out figure rests on. A figure not listed (mass, size) also rests on the app's own allowances.
const INPUTS := {
	"nominal_v": ["nominal_v"], "mah": ["mah"], "wh": ["nominal_v", "mah"], "cont_a": ["max_cont_a"],
	"burst_a": ["max_burst_a"], "c_rating": ["max_cont_a", "mah"], "internal_r_ohm": ["r_mohm"],
}


static func default_design(lib: CellLibrary) -> PackDesign:
	var d := PackDesign.new()
	d.cell = lib.get_cell("cell_lipo_1500")
	return d


## A starting pack for a drone: the cell count of the pack it flies, and the cells (same chemistry)
## and parallel count whose total mAh come nearest that pack's. A starting point the builder
## changes, not a copy of the pack. The default design when `battery` is empty or names no cell.
static func default_for_pack(lib: CellLibrary, battery: Dictionary) -> PackDesign:
	var specs: Dictionary = battery.get("specs", {})
	var want_mah := float(specs.get("mah", 0.0))
	var cells := int(specs.get("cells", 0))
	if want_mah <= 0.0 or cells <= 0:
		return default_design(lib)
	var chem := String(specs.get("chemistry", "LiPo"))
	var pool := lib.by_chemistry(chem)
	if pool.is_empty():
		return default_design(lib)
	var best: Dictionary = {}
	var best_p := 1
	var best_err := INF
	for c in pool:
		for np in range(P_RANGE.x, P_RANGE.y + 1):
			var err := absf(float(c["specs"]["mah"]) * np - want_mah) / want_mah + 0.001 * np
			if err < best_err:
				best_err = err
				best = c
				best_p = np
	var d := PackDesign.new()
	d.cell = best
	d.series = maxi(cells, 1)
	d.parallel = best_p
	return d


## Series count as derived: at least 1 (the one true impossibility), no top.
func series_count() -> int:
	return maxi(series, 1)


func parallel_count() -> int:
	return maxi(parallel, 1)


## A layout past the usual range: the pack is kept as typed and the designer shows an amber note.
func unusual_layout() -> bool:
	return series_count() > S_RANGE.y or parallel_count() > P_RANGE.y


func unusual_layout_note() -> String:
	var parts: Array[String] = []
	if series_count() > S_RANGE.y:
		parts.append("%dS is past the usual %dS" % [series_count(), S_RANGE.y])
	if parallel_count() > P_RANGE.y:
		parts.append("%dP is past the usual %dP" % [parallel_count(), P_RANGE.y])
	return "" if parts.is_empty() else ", ".join(parts) + ". Kept as typed; check it is what you mean."


func is_legacy() -> bool:
	return not legacy_specs.is_empty()


## Back to a derived pack: figures may change from here on.
func rebuild_from_cells() -> PackDesign:
	legacy_specs = {}
	legacy_mass_g = 0.0
	legacy_provenance = {}
	return self


## What the derived figures are: "from your own cell" for a custom one, "typical" for a class-typical cell, else
## "ideal / datasheet".
func basis_label() -> String:
	if String(cell.get("basis", "")) == "custom" and not is_legacy():
		return BASIS_OWN
	return BASIS_TYPICAL if String(cell.get("basis", "")) == "class-typical" else BASIS


func chemistry() -> String:
	if is_legacy():
		return String(legacy_specs.get("chemistry", cell.get("chemistry", "LiPo")))
	return String(cell.get("chemistry", "LiPo"))


## The per-cell voltages. A typed custom chemistry (a custom cell with its own nominal / full / empty volts)
## answers with the typed figure; every other cell answers with its chemistry's table. The curve SHAPE of a
## typed chemistry is always its base chemistry's (the discharge tables are compiled into the Rust core), so a
## typed chemistry offsets that curve to its typed nominal and states the borrowing (`curve_note`).
func full_cell_v() -> float:
	var typed := float((cell.get("specs", {}) as Dictionary).get("full_v", 0.0))
	return typed if typed > 0.0 and not is_legacy() else BatteryModel.max_cell_v(chemistry())


func empty_cell_v() -> float:
	var typed := float((cell.get("specs", {}) as Dictionary).get("empty_v", 0.0))
	return typed if typed > 0.0 and not is_legacy() else BatteryModel.min_cell_v(chemistry())


func has_typed_voltages() -> bool:
	var cs: Dictionary = cell.get("specs", {})
	return not is_legacy() and (float(cs.get("full_v", 0.0)) > 0.0 or float(cs.get("empty_v", 0.0)) > 0.0)


## The label a typed chemistry carries.
func curve_note() -> String:
	return "typed voltages on the %s curve shape (the discharge table of the nearest built-in chemistry)" % chemistry() if has_typed_voltages() else ""


func derive() -> Dictionary:
	if is_legacy():
		return _derive_legacy()
	var s := series_count()
	var p := parallel_count()
	var chem := String(cell.get("chemistry", "LiPo"))
	var cs: Dictionary = cell.get("specs", {})
	var n := float(s * p)
	# The cell's own datasheet nominal when it has one (A123 LiFePO4 is 3.3 V, the chemistry default 3.2 V).
	var cell_nominal := float(cs.get("nominal_v", 0.0))
	var nominal_v := float(s) * (cell_nominal if cell_nominal > 0.0 else BatteryModel.nominal_cell_v(chem))
	var mah := float(cs.get("mah", 0.0)) * float(p)

	var length_m := lead_length_mm / 1000.0
	var mass_parts := {
		"cells": n * float(cs.get("mass_g", 0.0)),
		"interconnect_wrap": n * INTERCONNECT_WRAP_G_PER_CELL,
		"lead": PIGTAIL_CONDUCTORS * WireGauge.mass_g(lead_awg, length_m),
		"connector_half": _connector_pair_mass_g() * (1.0 - Harness.AIRCRAFT_SIDE_SHARE),
	}
	var mass := 0.0
	for k in mass_parts:
		mass += float(mass_parts[k])

	var r_parts := {
		"cells": float(cs.get("r_mohm", 0.0)) / 1000.0 * float(s) / float(p),
		"lead": PIGTAIL_CONDUCTORS * WireGauge.resistance_ohm(lead_awg, length_m),
	}
	var cont := float(cs.get("max_cont_a", 0.0)) * float(p)
	return {
		"nominal_v": nominal_v,
		"full_v": float(s) * full_cell_v(),
		"empty_v": float(s) * empty_cell_v(),
		"mah": mah,
		"wh": nominal_v * mah / 1000.0,
		"mass_g": mass,
		"mass_parts": mass_parts,
		"dims_mm": _dims_mm(cs, s, p),
		"cont_a": cont,
		"burst_a": float(cs.get("max_burst_a", 0.0)) * float(p),
		"internal_r_ohm": float(r_parts["cells"]) + float(r_parts["lead"]),
		"r_parts": r_parts,
		"connector_contact_r_ohm_info": _connector_contact_ohm(),
		"basis": basis_label(),
		"estimated": _estimated(),
		"burst_estimated": worked_out_tag(cell, "burst_a") == SourceTag.ESTIMATE,
		"resistance_estimated": worked_out_tag(cell, "internal_r_ohm") == SourceTag.ESTIMATE,
	}


## THE rule for every worked-out figure: from any estimate, it is an estimate. Else it is derived.
static func worked_out_tag(from: Dictionary, figure: String) -> String:
	if not INPUTS.has(figure):
		return SourceTag.ESTIMATE
	for key in INPUTS[figure]:
		if is_guess(from, key):
			return SourceTag.ESTIMATE
	return SourceTag.DERIVED


## A cell figure that cannot be relied on as more than a guess: tagged or based on an estimate, a starting value nobody
## changed, or any figure of a custom cell saved before its starting values were marked.
static func is_guess(from: Dictionary, key: String) -> bool:
	if saved_without_source(from) or not CellLibrary.start_of(from, key).is_empty():
		return true
	var basis := String(from.get({"r_mohm": "r_basis", "max_burst_a": "burst_basis"}.get(key, ""), ""))
	var p: Variant = (from.get("provenance", {}) as Dictionary).get(key)
	return basis == "estimate" or (p is Dictionary and String((p as Dictionary).get("tag", "")) == SourceTag.ESTIMATE)


static func saved_without_source(from: Dictionary) -> bool:
	return String(from.get("basis", "")) == "custom" and not from.has("start")


func _estimated() -> Dictionary:
	var out := {}
	for figure in INPUTS:
		out[figure] = worked_out_tag(cell, figure) == SourceTag.ESTIMATE
	# The pack's size, as the battery card tags it: the stacking is the app's own estimate.
	out["dims_mm"] = worked_out_tag(cell, "height_mm") == SourceTag.ESTIMATE
	return out


## Catalog-shaped record. Legacy designs hand back exactly the typed figures they were loaded with.
func to_record() -> Dictionary:
	var f := derive()
	var dims: Vector3 = f["dims_mm"]
	var specs: Dictionary
	var mass: float
	if is_legacy():
		specs = legacy_specs.duplicate(true)
		mass = legacy_mass_g
	else:
		var ah := float(f["mah"]) / 1000.0
		specs = {
			"cells": series_count(),
			"nominal_v": f["nominal_v"],
			"mah": f["mah"],
			"internal_r_ohm": f["internal_r_ohm"],
			"chemistry": chemistry(),
			"c_rating": float(f["cont_a"]) / ah if ah > 0.0 else 0.0,
			"length_mm": dims.x,
			"width_mm": dims.y,
			"height_mm": dims.z,
		}
		if has_typed_voltages():
			# A typed chemistry: the pack's full and empty volts travel with it (harness checks read full_v).
			specs["full_cell_v"] = full_cell_v()
			specs["empty_cell_v"] = empty_cell_v()
		mass = float(f["mass_g"])
	var design := {
		"series": series,
		"parallel": parallel,
		"lead_awg": lead_awg,
		"lead_length_mm": lead_length_mm,
		"basis": LEGACY_BASIS if is_legacy() else basis_label(),
	}
	if is_legacy():
		design["legacy"] = true
	if connector_family == CUSTOM_PLUG:
		design["custom_connector"] = custom_connector.duplicate(true)
	if String(cell.get("basis", "")) == "custom" or is_legacy():
		design["custom_cell"] = cell.duplicate(true)
	else:
		design["cell_id"] = String(cell.get("cell_id", ""))
	var cat := {"cell_class": "%dS" % int(specs.get("cells", series)), "connector": connector_family}
	if connector_family == CUSTOM_PLUG:
		cat["connector_spec"] = custom_connector.duplicate(true)
	return {
		"part_id": part_id if part_id != "" else CustomParts.id_for_name(name, "battery"),
		"name": name,
		"category": "battery",
		"mass_g": mass,
		"mounting": {"attachment": "strap"},
		"specs": specs,
		"catalog": cat,
		"source": "pack designer: %s, %s" % [String(cell.get("name", "custom cell")),
			"figures %s" % BASIS_OWN if basis_label() == BASIS_OWN else "%s figures" % basis_label()],
		"design": design,
	}


static func from_record(rec: Dictionary, lib: CellLibrary) -> PackDesign:
	var d := PackDesign.new()
	d.name = String(rec.get("name", ""))
	d.part_id = String(rec.get("part_id", ""))
	d.connector_family = String((rec.get("catalog", {}) as Dictionary).get("connector", "XT60"))
	var block: Dictionary = rec.get("design", {})
	d.series = int(block.get("series", (rec.get("specs", {}) as Dictionary).get("cells", 1)))
	d.parallel = int(block.get("parallel", 1))
	d.lead_awg = int(block.get("lead_awg", 14))
	d.lead_length_mm = float(block.get("lead_length_mm", 100.0))
	if block.get("custom_connector", null) is Dictionary:
		d.custom_connector = (block["custom_connector"] as Dictionary).duplicate(true)
	if block.has("custom_cell"):
		d.cell = (block["custom_cell"] as Dictionary).duplicate(true)
	else:
		d.cell = lib.get_cell(String(block.get("cell_id", "")))
	if bool(block.get("legacy", false)):
		d.legacy_specs = (rec.get("specs", {}) as Dictionary).duplicate(true)
		d.legacy_mass_g = float(rec.get("mass_g", 0.0))
		if rec.get("provenance") is Dictionary:
			d.legacy_provenance = (rec["provenance"] as Dictionary).duplicate(true)
	return d


func _derive_legacy() -> Dictionary:
	var chem := chemistry()
	var s := int(legacy_specs.get("cells", series))
	var mah := float(legacy_specs.get("mah", 0.0))
	var nominal_v := float(legacy_specs.get("nominal_v", 0.0))
	var cont := float(legacy_specs.get("c_rating", 0.0)) * mah / 1000.0
	# A shelf pack's figures are listed, not worked out, except the current (C x capacity) and the energy.
	var guess := func(keys: Array) -> bool:
		return keys.any(func(k: String) -> bool:
			return String((legacy_provenance.get(k, {}) as Dictionary).get("tag", "")) == SourceTag.ESTIMATE)
	var estimated := {"nominal_v": guess.call(["nominal_v"]), "mah": guess.call(["mah"]), "wh": guess.call(["nominal_v", "mah"]),
		"cont_a": guess.call(["c_rating", "mah"]), "burst_a": guess.call(["c_rating", "mah"]),
		"internal_r_ohm": guess.call(["internal_r_ohm"]), "mass_g": guess.call(["mass_g"]),
		"dims_mm": guess.call(["length_mm", "width_mm", "height_mm"])}
	return {
		"estimated": estimated,
		"nominal_v": nominal_v,
		"full_v": float(s) * BatteryModel.max_cell_v(chem),
		"empty_v": float(s) * BatteryModel.min_cell_v(chem),
		"mah": mah,
		"wh": nominal_v * mah / 1000.0,
		"mass_g": legacy_mass_g,
		"mass_parts": {"cells": legacy_mass_g},
		"dims_mm": Vector3(float(legacy_specs.get("length_mm", 0.0)),
			float(legacy_specs.get("width_mm", 0.0)), float(legacy_specs.get("height_mm", 0.0))),
		"cont_a": cont,
		"burst_a": cont,
		"internal_r_ohm": float(legacy_specs.get("internal_r_ohm", 0.0)),
		"r_parts": {"pack": float(legacy_specs.get("internal_r_ohm", 0.0))},
		"connector_contact_r_ohm_info": _connector_contact_ohm(),
		"basis": LEGACY_BASIS,
		"burst_estimated": estimated["burst_a"],
		"resistance_estimated": estimated["internal_r_ohm"],
	}


## Cells lie along the aircraft's forward axis; the series string runs across, parallel groups stack.
## Pouch cells keep their own footprint and stack by thickness.
func _dims_mm(cs: Dictionary, s: int, p: int) -> Vector3:
	if String(cell.get("form", "pouch")) == "cylindrical":
		var d := float(cs.get("diameter_mm", 0.0))
		return Vector3(float(cs.get("length_mm", 0.0)), d * float(s), d * float(p))
	return Vector3(float(cs.get("length_mm", 0.0)), float(cs.get("width_mm", 0.0)),
		float(cs.get("thickness_mm", 0.0)) * float(s * p))


func _connector_row() -> Dictionary:
	if connector_family == CUSTOM_PLUG:
		return Harness.custom_row(custom_connector, "connector")
	if _catalog_cache == null:
		_catalog_cache = PartsCatalog.load_default()
	for row in _catalog_cache.list_category("connector"):
		if String((row.get("catalog", {}) as Dictionary).get("family", "")) == connector_family:
			return row
	return {}


func _connector_pair_mass_g() -> float:
	return float(_connector_row().get("mass_g", 0.0))


## The connector family's continuous rating in amps (0.0 when the family is unknown).
func connector_continuous_a() -> float:
	return float((_connector_row().get("specs", {}) as Dictionary).get("continuous_a", 0.0))


## Read-only: the harness counts this, the designer only displays it.
func _connector_contact_ohm() -> float:
	return float((_connector_row().get("specs", {}) as Dictionary).get("contact_resistance_ohm", 0.0)) \
		* HarnessChecks.CONNECTOR_CONTACTS_IN_LOOP
