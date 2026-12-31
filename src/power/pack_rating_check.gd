class_name PackRatingCheck
extends RefCounted
## Does a pack's (or cell's) printed continuous current agree with its resistance? At that current the whole resistance
## makes I^2 R of heat in the whole mass, from 25 C, while the outer surface loses heat to still air (no prop wind). If it
## reaches the chemistry's temperature limit before it is empty, the two printed figures cannot both be true in still air.
## This is INFORMATION: nothing here limits a build (Build.pack_max_amps still uses the printed rating). The heat sums
## here are the only ones: PackCanHold and PackBench use them too. Pure: no files, no state.
##
## One lump, constant current and resistance: rise = (I^2 R / hA) (1 - exp(-hA t / (m c))).

const AGREES := "agrees"
const DOES_NOT_AGREE := "does not agree"
const NOT_CALCULATED := "not calculated"
const START_C := 25.0
## J/(kg K), an ESTIMATE (cells.json `_specific_heat`); the same figure the thermal model in battery.rs uses.
const SPECIFIC_HEAT_J_PER_KG_K := 900.0
## h for still air, natural convection plus radiation, W/(m2 K). An ESTIMATE, worked for the 22 shelf packs at 10 to 35 K
## above 25 C: flat-plate natural convection h = C (dT / L)^0.25 (C = 1.42 vertical, 1.32 up, 0.59 down) plus radiation
## with plastic emissivity 0.90 to 0.97, about 9 to 16. 10 is at the low end. Sources:
## https://www.electronics-cooling.com/2001/08/simplified-formula-for-estimating-natural-convection-heat-transfer-coefficient-on-a-flat-plate/
## https://www.engineeringtoolbox.com/emissivity-coefficients-d_447.html
const H_STILL_AIR_W_PER_M2_K := 10.0


static func check(r_ohm: float, mah: float, amps: float, nominal_v: float, chemistry: String, mass_g: float,
		area_m2: float, cp := SPECIFIC_HEAT_J_PER_KG_K) -> Dictionary:
	var missing: Array = []
	for f in [["resistance", r_ohm], ["capacity", mah], ["current rating", amps], ["nominal voltage", nominal_v], ["mass", mass_g],
			["size", area_m2]]:
		if not (float(f[1]) > 0.0):
			missing.append(f[0])
	if not BatteryModel.is_known_chemistry(chemistry):
		missing.append("chemistry")
	if not missing.is_empty():
		return {"verdict": NOT_CALCULATED, "reason": "no usable %s" % ", ".join(missing)}
	var limit_c := BatteryModel.max_temp_c(chemistry)
	var heat_w := amps * amps * r_ohm
	var to_limit_s := time_to_limit_s(amps, r_ohm, mass_g, area_m2, chemistry, cp)
	var to_empty_s := mah * 3.6 / amps
	var ok := to_limit_s >= to_empty_s
	var reaches := "never reaches %.0f C" % limit_c if is_inf(to_limit_s) else "reaches %.0f C at %.0f s" % [limit_c, to_limit_s]
	return {
		"verdict": AGREES if ok else DOES_NOT_AGREE,
		"reason": "at %.1f A it makes %.0f W of heat and %s, empty at %.0f s (still air, no prop wind)" % [
			amps, heat_w, reaches, to_empty_s],
		"current_a": amps,
		"heat_w": heat_w,
		"time_to_limit_s": to_limit_s,
		"time_to_empty_s": to_empty_s,
		"limit_c": limit_c,
		"sag_fraction": amps * r_ohm / nominal_v,
	}


## hA, W/K.
static func cooling_w_per_k(area_m2: float) -> float:
	return H_STILL_AIR_W_PER_M2_K * area_m2


## Degrees above 25 C after `seconds` at `amps`.
static func rise_c(amps: float, r_ohm: float, mass_g: float, area_m2: float, seconds: float,
		cp := SPECIFIC_HEAT_J_PER_KG_K) -> float:
	var ha := cooling_w_per_k(area_m2)
	return amps * amps * r_ohm / ha * (1.0 - exp(-ha * seconds / (mass_g / 1000.0 * cp)))


## Seconds from 25 C to the chemistry's limit at `amps`; INF when cooling keeps it under for ever.
static func time_to_limit_s(amps: float, r_ohm: float, mass_g: float, area_m2: float, chemistry: String,
		cp := SPECIFIC_HEAT_J_PER_KG_K) -> float:
	var ha := cooling_w_per_k(area_m2)
	var share := (BatteryModel.max_temp_c(chemistry) - START_C) * ha / (amps * amps * r_ohm)
	return INF if share >= 1.0 else -(mass_g / 1000.0 * cp) / ha * log(1.0 - share)


## The current that is exactly on the limit after `seconds`.
static func amps_for_seconds(seconds: float, r_ohm: float, mass_g: float, area_m2: float, chemistry: String,
		cp := SPECIFIC_HEAT_J_PER_KG_K) -> float:
	var ha := cooling_w_per_k(area_m2)
	var rise_per_w := (1.0 - exp(-ha * seconds / (mass_g / 1000.0 * cp))) / ha
	return sqrt((BatteryModel.max_temp_c(chemistry) - START_C) / (r_ohm * rise_per_w))


## The highest steady current that is still under the limit when the pack is empty. The rise at empty only grows with the
## current, so it is found by bisection.
static func amps_until_empty(r_ohm: float, mah: float, mass_g: float, area_m2: float, chemistry: String,
		cp := SPECIFIC_HEAT_J_PER_KG_K) -> float:
	var charge := mah * 3.6
	var limit := BatteryModel.max_temp_c(chemistry) - START_C
	var high := 1.0
	while rise_c(high, r_ohm, mass_g, area_m2, charge / high, cp) < limit:
		high *= 2.0
	var low := 0.0
	for _i in 60:
		var mid := (low + high) * 0.5
		if rise_c(mid, r_ohm, mass_g, area_m2, charge / mid, cp) < limit:
			low = mid
		else:
			high = mid
	return low


## The outer surface from a record's sizes, m2: a box from three sides, a cylinder from diameter and length. 0 = a size is
## missing. PackCombine writes `outer_area_m2`, the sum over the packs fitted.
static func outer_area_m2(specs: Dictionary) -> float:
	if specs.has("outer_area_m2"):
		return float(specs["outer_area_m2"])
	var l := float(specs.get("length_mm", 0.0)) / 1000.0
	var d := float(specs.get("diameter_mm", 0.0)) / 1000.0
	if d > 0.0:
		return PI * d * l + PI * d * d / 2.0 if l > 0.0 else 0.0
	var w := float(specs.get("width_mm", 0.0)) / 1000.0
	var h := float(specs.get("height_mm", specs.get("thickness_mm", 0.0))) / 1000.0
	return 2.0 * (l * w + l * h + w * h) if l > 0.0 and w > 0.0 and h > 0.0 else 0.0


## A catalogue pack record, at mAh x C.
static func pack(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	var mah := float(s.get("mah", 0.0))
	return check(float(s.get("internal_r_ohm", 0.0)), mah, mah / 1000.0 * float(s.get("c_rating", 0.0)),
		float(s.get("nominal_v", 0.0)), String(s.get("chemistry", "")), float(record.get("mass_g", 0.0)), outer_area_m2(s))


## A cell library record, at its printed continuous current.
static func cell(record: Dictionary) -> Dictionary:
	var s: Dictionary = record.get("specs", {})
	return check(float(s.get("r_mohm", 0.0)) / 1000.0, float(s.get("mah", 0.0)), float(s.get("max_cont_a", 0.0)),
		float(s.get("nominal_v", 0.0)), String(record.get("chemistry", "")), float(s.get("mass_g", 0.0)), outer_area_m2(s))
