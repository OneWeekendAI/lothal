class_name PackCombine
extends RefCounted
## Several battery instances flown as ONE pack (any-part, multi-instance slots "battery", "battery#2", ...).
##
## Provenance of every number: the INPUTS are PUBLISHED catalogue entries; everything this file returns is DERIVED
## from them by circuit arithmetic (no invented data). The stacking offsets used to seat extra packs live in
## `Build.mass_parts` and are ESTIMATED there.
##
## PARALLEL (default): same cell count and voltage; capacity (mAh) and mass add; internal resistance is the
##   parallel combination 1/sum(1/r); max continuous discharge ADDS (sum of mAh*C, expressed back as an
##   effective C over the summed capacity so `Build.pack_max_amps` reads it unchanged).
## SERIES (`pack_wiring` = "series" in the project's config block): cells and nominal voltage add; capacity is the
##   SMALLEST pack's (the weakest pack empties the string); resistance adds; max discharge is the smallest pack's.
##
## A cell-count mismatch in parallel is not refused: the primary's cell count and voltage stand for the pack and
## `mismatch` says so, so Build can raise a WARNING (the no-limits rule).

const WIRING_KEY := "pack_wiring"
const PARALLEL := "parallel"
const SERIES := "series"


static func wiring_of(config: Dictionary) -> String:
	return SERIES if String(config.get(WIRING_KEY, PARALLEL)) == SERIES else PARALLEL


## {pack: Dictionary (a catalogue-shaped part), mismatch: bool}. One instance returns it unchanged (same object).
static func combine(instances: Array, wiring: String) -> Dictionary:
	if instances.size() == 1:
		return {"pack": instances[0], "mismatch": false}
	var first: Dictionary = instances[0]
	var pack: Dictionary = first.duplicate(true)
	var specs: Dictionary = pack["specs"]
	var mass := 0.0
	var area := 0.0
	var sized := true
	var mah_sum := 0.0
	var mah_min := INF
	var amps_sum := 0.0
	var amps_min := INF
	var conductance := 0.0
	var r_series := 0.0
	var cells_sum := 0
	var volts_sum := 0.0
	var mismatch := false
	for inst in instances:
		var s: Dictionary = (inst as Dictionary)["specs"]
		var mah := float(s["mah"])
		var amps := mah / 1000.0 * float(s.get("c_rating", 0.0))
		mass += float((inst as Dictionary).get("mass_g", 0.0))
		var one_area := PackRatingCheck.outer_area_m2(s)
		area += one_area
		sized = sized and one_area > 0.0
		mah_sum += mah
		mah_min = minf(mah_min, mah)
		amps_sum += amps
		amps_min = minf(amps_min, amps)
		conductance += 1.0 / maxf(float(s["internal_r_ohm"]), 1e-9)
		r_series += float(s["internal_r_ohm"])
		cells_sum += int(s.get("cells", 0))
		volts_sum += float(s["nominal_v"])
		if int(s.get("cells", 0)) != int(first["specs"].get("cells", 0)):
			mismatch = true
	pack["mass_g"] = mass
	pack["name"] = "%dx %s (%s)" % [instances.size(), String(first.get("name", "pack")), wiring]
	if wiring == SERIES:
		specs["cells"] = cells_sum
		specs["nominal_v"] = volts_sum
		specs["mah"] = mah_min
		specs["internal_r_ohm"] = r_series
		specs["c_rating"] = amps_min / (mah_min / 1000.0)
		mismatch = false   # series of unequal cell counts is ordinary; only capacity mismatch is the weak link
	else:
		specs["mah"] = mah_sum
		specs["internal_r_ohm"] = 1.0 / conductance
		specs["c_rating"] = amps_sum / (mah_sum / 1000.0)
	specs["outer_area_m2"] = area if sized else 0.0
	specs["pack_instances"] = instances.size()
	specs["pack_wiring"] = wiring
	return {"pack": pack, "mismatch": mismatch}
