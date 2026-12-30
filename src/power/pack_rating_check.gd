class_name PackRatingCheck
extends RefCounted
## Does a pack's (or cell's) printed continuous current agree with its resistance? At that current the whole resistance
## makes I^2 R of heat in the whole mass, with NO cooling and a fixed resistance, from 25 C. If it reaches the chemistry's
## temperature limit before it is empty, the two printed figures cannot both be true in still air. This is INFORMATION:
## nothing here limits a build (Build.pack_max_amps still uses the printed rating). Pure: no files, no state.

const AGREES := "agrees"
const DOES_NOT_AGREE := "does not agree"
const NOT_CALCULATED := "not calculated"
const START_C := 25.0
## J/(kg K), an ESTIMATE (cells.json `_specific_heat`); the same figure the thermal model in battery.rs uses.
const SPECIFIC_HEAT_J_PER_KG_K := 900.0


static func check(r_ohm: float, mah: float, amps: float, nominal_v: float, chemistry: String, mass_g: float,
		cp := SPECIFIC_HEAT_J_PER_KG_K) -> Dictionary:
	var missing: Array = []
	for f in [["resistance", r_ohm], ["capacity", mah], ["current rating", amps], ["nominal voltage", nominal_v], ["mass", mass_g]]:
		if not (float(f[1]) > 0.0):
			missing.append(f[0])
	if not BatteryModel.is_known_chemistry(chemistry):
		missing.append("chemistry")
	if not missing.is_empty():
		return {"verdict": NOT_CALCULATED, "reason": "no usable %s" % ", ".join(missing)}
	var limit_c := BatteryModel.max_temp_c(chemistry)
	var heat_w := amps * amps * r_ohm
	var to_limit_s := heat_budget_j(mass_g, chemistry, cp) / heat_w
	var to_empty_s := mah * 3.6 / amps
	var ok := to_limit_s >= to_empty_s
	return {
		"verdict": AGREES if ok else DOES_NOT_AGREE,
		"reason": "at %.1f A it makes %.0f W of heat and %s %.0f C %s (%.0f s against %.0f s to empty, no cooling)" % [
			amps, heat_w, "would reach" if ok else "reaches", limit_c, "only after it is empty" if ok else "before it is empty",
			to_limit_s, to_empty_s],
		"current_a": amps,
		"heat_w": heat_w,
		"time_to_limit_s": to_limit_s,
		"time_to_empty_s": to_empty_s,
		"limit_c": limit_c,
		"sag_fraction": amps * r_ohm / nominal_v,
	}


## The heat the whole mass takes from 25 C to the chemistry's temperature limit, joules. No cooling.
static func heat_budget_j(mass_g: float, chemistry: String, cp := SPECIFIC_HEAT_J_PER_KG_K) -> float:
	return mass_g / 1000.0 * cp * (BatteryModel.max_temp_c(chemistry) - START_C)


## A catalogue pack record, at mAh x C.
static func pack(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	var mah := float(s.get("mah", 0.0))
	return check(float(s.get("internal_r_ohm", 0.0)), mah, mah / 1000.0 * float(s.get("c_rating", 0.0)),
		float(s.get("nominal_v", 0.0)), String(s.get("chemistry", "")), float(record.get("mass_g", 0.0)))


## A cell library record, at its printed continuous current.
static func cell(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	return check(float(s.get("r_mohm", 0.0)) / 1000.0, float(s.get("mah", 0.0)), float(s.get("max_cont_a", 0.0)),
		float(s.get("nominal_v", 0.0)), String(record.get("chemistry", "")), float(s.get("mass_g", 0.0)))
