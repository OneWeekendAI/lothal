class_name LipoResistance
extends RefCounted
## The one rule for every shelf LiPo and LiPo HV resistance: 8.8 mOhm x Ah per cell, divided by the capacity in Ah.
## It is the median of 18 charger readings of real packs. The data files hold the worked-out figures; a test recomputes
## every one of them from here. A record with its own published reading (OWN_READING) keeps it.

const R_AH_MOHM := 8.8
## Where the readings fell, mOhm x Ah: from 650 mAh, and below SMALL_BELOW_MAH (fewer readings).
const SPREAD_AH_MOHM := [6.0, 10.0]
const SMALL_SPREAD_AH_MOHM := [9.0, 16.0]
const SMALL_BELOW_MAH := 600.0
## Nothing this large was read. Published large packs, whole pack, mOhm.
const LARGE_FROM_MAH := 16000.0
const LARGE_SPREAD_MOHM := [3.0, 18.0]
const OWN_READING := ["battery_4s_1300"]
const FLIGHT := "A charger reading may differ from what the pack does in flight."


static func covers(chemistry: String) -> bool:
	return chemistry == "LiPo" or chemistry == "LiPo HV"


## `mah` is the whole pack's, so cells in parallel are already counted: 8.8 / Ah x series.
static func mohm(mah: float, series := 1) -> float:
	return snappedf(R_AH_MOHM * 1000.0 / mah * series, 0.1)


static func spread_mohm(mah: float, series := 1) -> Array:
	if mah >= LARGE_FROM_MAH:
		return LARGE_SPREAD_MOHM
	var per_ah: Array = SMALL_SPREAD_AH_MOHM if mah < SMALL_BELOW_MAH else SPREAD_AH_MOHM
	return [roundi(per_ah[0] * 1000.0 / mah * series), roundi(per_ah[1] * 1000.0 / mah * series)]


## What the card says of the figure.
static func words(mah: float, series := 1) -> String:
	var spread := spread_mohm(mah, series)
	var said := "Very uncertain: published large packs run from %d to %d mΩ." if mah >= LARGE_FROM_MAH \
		else "Spread for this size: %d to %d mΩ."
	return "An estimate from chargers reading 18 real packs. %s %s" % [said % [spread[0], spread[1]], FLIGHT]
