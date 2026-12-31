class_name PackRatingCheck
extends RefCounted
## Does a pack's (or cell's) printed continuous current agree with its resistance? At that current the pack is run from full
## to empty in still air (PackHeat, the one heat model). If it reaches its temperature limit first, the two printed figures
## cannot both be true in still air. This is INFORMATION: nothing here limits a build. Pure: no files, no state.

const AGREES := "agrees"
const DOES_NOT_AGREE := "does not agree"
const NOT_CALCULATED := "not calculated"


## `q` is PackHeat.march's: {r, mah, mass_g, area_m2, air_c, cp, limit_c, cold_share, side, chemistry, nominal_v, amps}.
static func check(q: Dictionary) -> Dictionary:
	var missing: Array = []
	for f in [["resistance", "r"], ["capacity", "mah"], ["current rating", "amps"], ["nominal voltage", "nominal_v"],
			["mass", "mass_g"], ["size", "area_m2"]]:
		if not (float(q.get(f[1], 0.0)) > 0.0):
			missing.append(f[0])
	if not BatteryModel.is_known_chemistry(String(q.get("chemistry", ""))):
		missing.append("chemistry")
	if not missing.is_empty():
		return {"verdict": NOT_CALCULATED, "reason": "no usable %s" % ", ".join(missing)}
	var amps := float(q["amps"])
	var limit_c := float(q["limit_c"])
	var to_empty_s := float(q["mah"]) * 3.6 * float(q.get("cold_share", 1.0)) / amps
	var run := PackHeat.march(q, amps, to_empty_s)
	var to_limit_s := float(run["to_limit_s"])
	var heat_w := amps * amps * float(q["r"]) * PackCold.r_factor(float(q["air_c"]), String(q.get("chemistry", "")))
	var ok := is_inf(to_limit_s)
	var reaches := "never reaches %.0f C" % limit_c if ok else "reaches %.0f C at %.0f s" % [limit_c, to_limit_s]
	return {
		"verdict": AGREES if ok else DOES_NOT_AGREE,
		"reason": "at %.1f A it makes %.0f W of heat at the start and %s, empty at %.0f s (still air, no prop wind)" % [
			amps, heat_w, reaches, to_empty_s],
		"current_a": amps,
		"heat_w": heat_w,
		"time_to_limit_s": to_limit_s,
		"time_to_empty_s": to_empty_s,
		"limit_c": limit_c,
		"sag_fraction": amps * float(q["r"]) / float(q["nominal_v"]),
	}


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
	return PackCanHold.pack(record)["rating"]


## A cell library record, at its printed continuous current.
static func cell(record: Dictionary) -> Dictionary:
	return PackCanHold.cell(record)["rating"]
