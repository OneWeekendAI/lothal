class_name PackSag
extends RefCounted
## The slow part of a pack's voltage drop under load, and how it comes back. The instant part is the resistance the app
## already uses (current x R, BatteryModel); this is the one extra term: a voltage that creeps towards current x R x
## SLOW_SHARE with a time constant of SLOW_TAU_S, and fades the same way when the current stops.
##
## Charge level: both parts follow Chen and Rincon-Mora's fitted curves against charge (flat above 20%, climbing below).
## Temperature: both parts follow PackCold's resistance law, fitted on Li-ion cells and borrowed for LiPo; the time constant is left alone, no source gives it. The Sensors 2023 LiPo pack tests (PMC10422487)
## were at room temperature with no recovery data, so nothing here is fitted to them.
##
## Both numbers are ESTIMATES. They are the faster of the two polarisation branches Chen and Rincon-Mora measured on an
## 850 mAh polymer Li-ion cell at 0.1C to 1C (R 0.047 ohm over 0.075 ohm instant, C 704 F, above 20% charge). No
## published fit of a high-rate drone pack was found. Their slower branch (0.050 ohm, about 220 s) is the reason the range
## reaches as far as it does. A charger's resistance reading is a short test, so it holds little or none of this term.
##
## A DC reading of some seconds already holds part of it, so only DC_SHARE is added on top (the full drop is then 1.35 x
## the reading, range 1.25 to 1.55). `share_of` is the one place that decides, from the record's provenance.

const SLOW_SHARE := 0.63
const SLOW_TAU_S := 31.0
const DC_SHARE := 0.35
const SHARE_RANGE := [0.3, 1.3]
const DC_SHARE_RANGE := [0.25, 0.55]
const TAU_RANGE_S := [10.0, 220.0]
## [a, b, c] of R(charge) = a e^(-b charge) + c, ohm: the instant and the faster slow branch of the source.
const FAST_FIT := [0.1562, 24.37, 0.07446]
const SLOW_FIT := [0.3208, 29.14, 0.04669]
const SOURCE_URL := "https://rincon-mora.gatech.edu/publicat/jrnls/tec05_batt_mdl.pdf"


## The instant part's multiplier at `soc` (0 to 1) and `temp_c`; 1 for a full pack at 25 °C, as the app's resistance is.
static func fast_factor(soc: float, temp_c := 25.0, chemistry := "") -> float:
	return _charge(FAST_FIT, soc) * temp_factor(temp_c, chemistry)


static func slow_factor(soc: float, temp_c := 25.0, chemistry := "") -> float:
	return _charge(SLOW_FIT, soc) * temp_factor(temp_c, chemistry)


static func temp_factor(temp_c: float, chemistry := "") -> float:
	return PackCold.r_factor(temp_c, chemistry)


static func _charge(fit: Array, soc: float) -> float:
	return (float(fit[0]) * exp(-float(fit[1]) * soc) + float(fit[2])) / (float(fit[0]) * exp(-float(fit[1])) + float(fit[2]))


## How a record's resistance figure was read: "AC" (1 kHz), "DC" (some seconds), else "". A designed pack's is its cell's.
## A figure the builder has changed no longer has the record's reading.
static func reading_of(record: Dictionary, is_cell := false) -> String:
	if not is_cell and BatteryCard.is_designed(record):
		return reading_of(BatteryCard.design_cell(record), true)
	var key := "r_mohm" if is_cell else "internal_r_ohm"
	var figure := float((record.get("specs", {}) as Dictionary).get(key, 0.0))
	var p: Variant = CellLibrary.start_of(record, key) if is_cell else {}
	if (p as Dictionary).is_empty():
		p = (record.get("provenance", {}) as Dictionary).get(key, {})
	if not p is Dictionary or not is_equal_approx(float((p as Dictionary).get("value", NAN)), figure):
		return ""
	return String(p.get("counts_as", p.get("kind", "")))


## The share of current x resistance the slow drop settles at, for this record's reading.
static func share_of(record: Dictionary, is_cell := false) -> float:
	return DC_SHARE if reading_of(record, is_cell) == "DC" else SLOW_SHARE


## Where the slow drop settles at a steady current, volts (whole pack).
static func settled_v(amps: float, r_ohm: float, share := SLOW_SHARE) -> float:
	return amps * r_ohm * share


## The slow drop `dt` seconds on, from `start_v`, with `amps` flowing (0 = recovering). Exact for a steady current.
static func step_v(start_v: float, amps: float, r_ohm: float, dt: float, share := SLOW_SHARE) -> float:
	var target := settled_v(amps, r_ohm, share)
	return target + (start_v - target) * exp(-dt / SLOW_TAU_S)
