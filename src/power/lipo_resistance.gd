class_name LipoResistance
extends RefCounted
## The one rule for every shelf LiPo and LiPo HV resistance: 8.8 mOhm x Ah per cell, divided by the capacity in Ah.
## It is the median of 18 charger readings of real packs. The data files hold the worked-out figures; a test recomputes
## every one of them from here. A record with its own published reading (OWN_READING) keeps it.

const R_AH_MOHM := 8.8
## The 18 charger readings: [capacity of the pack read, mAh; its resistance per cell, mOhm x Ah]. Links in
## landingpage/docs/lothal/battery-2a-rule-check.md. R_AH_MOHM is their median. A size was "really read" only
## when its capacity is in this list.
const READINGS := [
	[450, 15.75], [550, 9.63], [550, 9.63], [650, 8.73], [850, 10.06], [1300, 7.25], [1300, 8.91], [1300, 9.75],
	[1300, 8.45], [1350, 7.97], [1350, 5.94], [1500, 9.0], [1500, 7.46], [1500, 10.13], [1500, 8.4], [1550, 10.11],
	[1550, 7.05], [5100, 7.14]]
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


static func was_read(mah: float) -> bool:
	return READINGS.any(func(r: Array) -> bool: return is_equal_approx(float(r[0]), mah))


## The sentence giving the range: whose it is, and whether the figure used is probably low.
static func range_words(mah: float, series := 1) -> String:
	var spread := spread_mohm(mah, series)
	if mah >= LARGE_FROM_MAH:
		return "Very uncertain: published large packs run from %d to %d mΩ." % spread
	var said := "Real packs of about this size" if was_read(mah) else "Range scaled from other sizes"
	# At or under the low end of its own range, as both are printed.
	var low := "Probably low. " if mohm(mah, series) <= float(spread[0]) else ""
	return "%s%s: %d to %d mΩ." % [low, said, spread[0], spread[1]]


## What the card says of the figure.
static func words(mah: float, series := 1) -> String:
	return "An estimate from chargers reading %d real packs. %s %s" % [READINGS.size(), range_words(mah, series), FLIGHT]
