class_name BodyRings
extends RefCounted
## The colour of a body plate and of one weak spot on it (frame work item 7), worked out in ONE place for the flat map's fill, its ring and the 3D frame's plate
## and ring, so they cannot disagree. A plate or spot is read on the same "compared with the limit" scale the bolted joints use (`JointRings`): its margin's
## share of the limit, 0 to 1, on the map's ramp; past 1 the "over the limit" pink with the white outline; a place nothing could be worked out for is the map's
## grey. A sharp corner (radius 0, Kt not bounded) has NO margin: it is never given a figure, a ramp colour or a "holds" word. Its ring is SHARP_COLOUR, a
## colour that is neither on the ramp, nor the over pink, nor the grey, and its label says why.

const SHARP_COLOUR := Color("b07cff")
const SHARP_LABEL := "sharp: Kt not bounded"


static func value_of(entry: Dictionary) -> float:
	return JointRings.value_of(entry)


static func is_over(entry: Dictionary) -> bool:
	return JointRings.is_over(entry)


static func colour_of(entry: Dictionary) -> Color:
	return JointRings.colour_of(entry)


## A spot's own ring colour. Flagged (a sharp corner) is SHARP_COLOUR, never a scale colour; else its margin on the scale.
static func spot_colour(spot: Dictionary) -> Color:
	if str(spot.get("state", "")) == BodyPlates.FLAGGED:
		return SHARP_COLOUR
	return JointRings.colour_of(spot)


static func spot_is_over(spot: Dictionary) -> bool:
	return str(spot.get("state", "")) != BodyPlates.FLAGGED and JointRings.is_over(spot)


## NAN for a flagged spot (it has no figure), else the share of its limit.
static func spot_value(spot: Dictionary) -> float:
	if str(spot.get("state", "")) == BodyPlates.FLAGGED:
		return NAN
	return JointRings.value_of(spot)


## The words beside a spot's ring on the map: its name, or the sharp-corner words for a flagged one.
static func spot_label(spot: Dictionary) -> String:
	if str(spot.get("state", "")) == BodyPlates.FLAGGED:
		return SHARP_LABEL
	return str(spot["name"])
