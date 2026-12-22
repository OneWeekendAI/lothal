class_name JointRings
extends RefCounted
## The colour of a bolted joint (frame work item 6), worked out in ONE place for the joint's row, its ring on the flat map and its ring on the 3D frame, so
## the three cannot disagree. A joint is read on the map's "compared with the limit" scale: its weakest check's force over its limit, 0 to 1, on the same
## ramp; past 1 the map's "over the limit" pink with the white outline; a joint nothing could be worked out for is the map's grey.
##
## Always the limit scale, whichever of the map's two scales is chosen: "compared with this frame's worst place" has no worst place for a bolt (its checks
## are not stresses along the arm), so the honest scale for a joint is its own limit.


## 0 to above 1: the share of its weakest limit the push uses (1 / times over). NAN for a joint not calculated; 0 for no push.
static func value_of(row: Dictionary) -> float:
	if str(row.get("state", "")) == "not_calculated":
		return NAN
	var t := float(row.get("times", NAN))
	if is_nan(t):
		return NAN
	if is_inf(t) or t <= 0.0 and str(row.get("state", "")) == "no_load":
		return 0.0
	return 1.0 / t


static func is_over(row: Dictionary) -> bool:
	var v := value_of(row)
	return not is_nan(v) and v > 1.0


static func colour_of(row: Dictionary) -> Color:
	var v := value_of(row)
	if is_nan(v):
		return StrengthMapCanvas.UNCHECKED_FILL
	# A joint nothing pushes on is "not pushed" grey, as the legend says, never the blue of a lightly loaded one.
	if times_text(row) == "no push on it":
		return StrengthMapCanvas.NOT_PUSHED_FILL
	if v > 1.0:
		return StrengthMapCanvas.OVER
	return StrengthMapCanvas.ramp(v)


## "front left arm to body, 2 x M3" or "motor front left, 4 x M3": which joint, in the words a builder uses for a quad seen from above (nose up).
static func title_of(row: Dictionary) -> String:
	var name := ArmStrength._arm_name(row["tip_mm"]) if row.has("tip_mm") else str(row.get("arm_name", "arm"))
	var size := "%d x M%s" % [int(row.get("bolts", 0)), FrameHardware._trim(float(row.get("thread_d_mm", 0.0)))]
	if str(row.get("kind", "")) == JointStrength.KIND_ARM:
		return "%s arm to body, %s" % [name, size]
	return "motor %s, %s" % [name, size]


## "holds 12.3 times over", or what a joint over its limit reads as, the same words the map's rows use.
static func times_text(row: Dictionary, upper_limit: bool = false) -> String:
	match str(row.get("state", "")):
		"not_calculated":
			return "not calculated"
		"no_load":
			return "no push on it"
	var t := float(row["times"])
	var word := PushCases.verdict(t, true, upper_limit)
	if word == PushCases.VERDICT_NO_PUSH:
		return "no push on it"
	if word == PushCases.VERDICT_HOLDS:
		return "holds %s times over" % PushCases.times_number(t)
	if word == PushCases.VERDICT_LIMIT:
		return word
	return "%s (%s times too hard)" % [word, PushCases.ratio_text(1.0 / t)]
