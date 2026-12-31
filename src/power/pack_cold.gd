class_name PackCold
extends RefCounted
## A pack against temperature, the one place: resistance, capacity, and the take-off warning levels. Pure.
##
## Resistance below 25 C: R(T) = R(25) x exp(beta x (1/T - 1/298.15)). Li-ion: 3.0 x at 0 C, SOURCED at about 1C (a fit on
## five cells; Molicel's P42B chart agrees; a pack working hard warms and sits nearer 2 x). LiPo and the rest keep
## R_BETA_K, about 3 x at 0 C, and are ESTIMATES (between 1.2 x and 3.0 x). rust/src/battery.rs holds the same law.
##
## Above 25 C only half of the resistance follows that law: 0.78 x at 40 C, 0.70 x at 50 C, 0.64 x at 60 C. ESTIMATE from
## three Li-ion cell models (Molicel P45B pulses to 55 C, P42B and Samsung 40T charts; 0.45 to 0.74 x at 60 C), borrowed for
## LiPo (0.29 to 0.74 x). The cold law alone would leave 0.29 x at 60 C and let packs hold a third more current.
##
## Capacity: the share of the rating there is at 0 C, linear from all of it at 25 C. A cell's own data sheet first
## (specs.cold_capacity_pct), else by chemistry. LiPo 85% is one maker's guaranteed least at 0.2C; Li-ion 95% is typical
## (80 to 98%); LiFePO4 96% is one cell at 1C.
##
## The cold is counted ONCE where a flight can end on volts or on charge: resistance moves the volts, the capacity share is
## a ceiling on the charge, and whichever comes first ends it. The share never speeds up the drain or lowers the volts.

const R_BETA_K := 3545.0
## ln 3 / (1/273.15 - 1/298.15): 3.0 x at 0 C.
const LIION_COLD_BETA_K := 3578.9
const WARM_SHARE := 0.5
const CAPACITY_AT_0C := {"LiPo": 0.85, "LiPo HV": 0.85, "Li-ion": 0.95, "LiFePO4": 0.96}
const REFERENCE_C := 25.0
const WARN_BELOW_C := 15.0
const STRONG_BELOW_C := 10.0
const WARN_URL := "https://www.dji.com/media-center/announcements/safety-tips-for-flying-in-cold-weather"
const STRONG_URL := "https://heliguy.com/blogs/knowledge-base/can-tb30-intelligent-flight-batteries-be-used-in-low-temperature-environments/"


static func beta_k(chemistry: String) -> float:
	return LIION_COLD_BETA_K if chemistry == "Li-ion" else R_BETA_K


static func r_factor(temp_c: float, chemistry := "") -> float:
	if temp_c == REFERENCE_C:
		return 1.0
	var inverse := 1.0 / (temp_c + 273.15) - 1.0 / 298.15
	if temp_c < REFERENCE_C:
		return exp(beta_k(chemistry) * inverse)
	return 1.0 - WARM_SHARE + WARM_SHARE * exp(R_BETA_K * inverse)


## What a cold take-off is warned: "" at WARN_BELOW_C and over.
static func warning_words(temp_c: float) -> String:
	if temp_c < STRONG_BELOW_C:
		return "Battery at %.0f °C: do not take off this cold. DJI's TB30 pack limits take-off below %.0f °C. Warm the pack first." % [
			temp_c, STRONG_BELOW_C]
	if temp_c < WARN_BELOW_C:
		return "Battery at %.0f °C: warm it before take-off. DJI says packs lose output below %.0f °C." % [temp_c, WARN_BELOW_C]
	return ""


## The share of the rated charge there is at 0 C: a pack's (or cell's) own sheet, else its chemistry's.
static func at_zero(record: Dictionary) -> float:
	var s: Dictionary = record.get("specs", {})
	if not s.has("cold_capacity_pct") and BatteryCard.is_designed(record):
		s = BatteryCard.design_cell(record).get("specs", {})
	if s.has("cold_capacity_pct"):
		return float(s["cold_capacity_pct"]) / 100.0
	var chem := String((record.get("specs", {}) as Dictionary).get("chemistry", record.get("chemistry", "")))
	return float(CAPACITY_AT_0C.get(chem, CAPACITY_AT_0C["LiPo"]))


## The share of the rated charge there is at `temp_c` (1 at 25 C and above).
static func capacity_factor(record: Dictionary, temp_c: float) -> float:
	return share(at_zero(record), temp_c)


static func share(at_zero_c: float, temp_c: float) -> float:
	return clampf(1.0 - (1.0 - at_zero_c) * maxf(REFERENCE_C - temp_c, 0.0) / REFERENCE_C, 0.2, 1.0)
