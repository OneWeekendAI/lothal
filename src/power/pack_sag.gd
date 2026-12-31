class_name PackSag
extends RefCounted
## The slow part of a pack's voltage drop under load, and how it comes back. The instant part is the resistance the app
## already uses (current x R, BatteryModel); this is the one extra term: a voltage that creeps towards current x R x
## SLOW_SHARE with a time constant of SLOW_TAU_S, and fades the same way when the current stops.
##
## Both numbers are ESTIMATES. They are the faster of the two polarisation branches Chen and Rincon-Mora measured on an
## 850 mAh polymer Li-ion cell at 0.1C to 1C (R 0.047 ohm over 0.075 ohm instant, C 704 F, above 20% charge). No
## published fit of a high-rate drone pack was found. Their slower branch (0.050 ohm, about 220 s) is the reason the range
## reaches as far as it does. A charger's resistance reading is a short test, so it holds little or none of this term.

const SLOW_SHARE := 0.63
const SLOW_TAU_S := 31.0
const SHARE_RANGE := [0.3, 1.3]
const TAU_RANGE_S := [10.0, 220.0]
const SOURCE_URL := "https://rincon-mora.gatech.edu/publicat/jrnls/tec05_batt_mdl.pdf"


## Where the slow drop settles at a steady current, volts (whole pack).
static func settled_v(amps: float, r_ohm: float) -> float:
	return amps * r_ohm * SLOW_SHARE


## The slow drop `dt` seconds on, from `start_v`, with `amps` flowing (0 = recovering). Exact for a steady current.
static func step_v(start_v: float, amps: float, r_ohm: float, dt: float) -> float:
	var target := settled_v(amps, r_ohm)
	return target + (start_v - target) * exp(-dt / SLOW_TAU_S)
