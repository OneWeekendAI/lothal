class_name JointRings
extends RefCounted
## The colour of a bolted joint (frame work item 6), worked out in ONE place for the joint's row, its ring on the flat map and its ring on the 3D frame, so
## the three cannot disagree. A joint is read on the map's "compared with the limit" scale: its weakest check's force over its limit, 0 to 1, on the same
## ramp; past 1 the map's "over the limit" pink with the white outline; a joint nothing could be worked out for is the map's grey.
##
## Always the limit scale, whichever of the map's two scales is chosen: "compared with the arms' peak" has no such place for a bolt (its checks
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


## ONE SCALE FOR EVERY PART (item 7d B). On the limit scale a part shows its share of its own limit (pink past 1). On the places scale, when the frame's
## first break is known (`ref` = its share of its limit, 1 / its times over), every part (arm, joint, body plate, weak spot) shows its share over `ref`,
## so the part that goes first is the top of the ramp and nothing reads hotter; nothing is pink on that scale (it ranks, it does not judge).
static func ranks(scale: String, ref: float) -> bool:
	return scale == StrengthMap.COMPARE_PLACES and is_finite(ref) and ref > 0.0


## The value shown for a share `v` on the scale in use (see `ranks`).
static func shown(v: float, scale: String, ref: float) -> float:
	return v / ref if ranks(scale, ref) and not is_nan(v) else v


static func is_over(row: Dictionary, scale := "", ref := NAN) -> bool:
	var v := value_of(row)
	return not is_nan(v) and (v / ref > 1.0 + 1.0e-9 if ranks(scale, ref) else v > 1.0)


static func colour_of(row: Dictionary, scale := "", ref := NAN) -> Color:
	var v := value_of(row)
	if is_nan(v):
		return StrengthMapCanvas.UNCHECKED_FILL
	# A joint nothing pushes on is "not pushed" grey, as the legend says, never the blue of a lightly loaded one.
	if times_text(row) == "no push on it":
		return StrengthMapCanvas.NOT_PUSHED_FILL
	return share_colour(v, scale, ref)


## The colour of a share `v` (not NAN) on the scale in use: pink past 1 on the limit scale, else the ramp at the shown value.
static func share_colour(v: float, scale: String, ref: float) -> Color:
	if ranks(scale, ref):
		# Above the reference cannot happen when `ref` is the first break's share; if it ever does, it is shown as over, never squeezed onto the ramp.
		return StrengthMapCanvas.OVER if v / ref > 1.0 + 1.0e-9 else StrengthMapCanvas.ramp(v / ref)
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
