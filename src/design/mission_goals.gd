class_name MissionGoals
extends RefCounted
## FRAME-100 D1: what a build is FOR. A design carries goals (light, tough, long flight, freestyle, filming); the goals only STEER
## two existing systems, they add no limit and no warning of their own.
##
##   1. WARNING ORDER. `rank` puts the warnings that matter for the goals first WITHIN their severity (impossible still comes before
##      limiting before characteristic: a goal never hides or demotes a hard fact). Each goal names existing `BuildWarning` ids.
##   2. SUGGESTIONS. `Suggestions` gets two things from a goal: (a) warnings it names count first when ranking what a swap clears;
##      (b) a MEASURE the goal cares about, which both ranks swaps and lets one be offered that the default rule would not offer
##      (a 5 g lighter motor on a "light" build, a thrust gain on a "freestyle" one).
##
## No numbers live here. A goal's measure is one of three figures the suggestion already computes for every swap (AUW, hover time,
## thrust:weight), compared as a RELATIVE change so they can be added across goals. Which warnings belong to which goal, and
## which measure, is a product decision, not a physical fact: the table below is that decision, in one place, and the only claim
## each row makes is "this is what someone with this goal wants to hear about first".
##
## Persisted in `Project.mission` (decisions block "mission", key "goals"), carried by `DesignSession.goals()` and
## `Build.goals`, saved in the design file under "goals". Absent = no goals = every list ordered exactly as before.

const LIGHT := "light"
const TOUGH := "tough"
const LONG_FLIGHT := "long_flight"
const FREESTYLE := "freestyle"
const FILMING := "filming"

## The measures a goal can steer a suggestion by.
const MEASURE_LIGHTER := "lighter"
const MEASURE_HOVER := "hover_time"
const MEASURE_THRUST := "thrust"
const MEASURE_NONE := "none"

## Smallest mass saving (g) that counts as "lighter" for offering a swap: the same 1 g `Suggestions._line` already needs before it
## prints a mass clause, so nothing is offered for a change its own line could not state.
const MIN_MASS_GAIN_G := 1.0

## id -> {label, warnings (ids of existing warnings, shown first), measure}.
const TABLE := {
	LIGHT: {"label": "Light",
		"warnings": ["electronics_lump", "fc_mass_budget", "climb_margin", "manoeuvre_headroom", "implausible_frame_mass"],
		"measure": MEASURE_LIGHTER},
	TOUGH: {"label": "Tough",
		"warnings": ["tube_arm_overstress", "tube_arm_strength", "tube_arm_short", "prop_clearance", "prop_overlap", "carbon_contact",
			"motor_out_cannot_hold", "motor_out_yaw_degraded"],
		"measure": MEASURE_NONE},
	LONG_FLIGHT: {"label": "Long flight",
		"warnings": ["cannot_hover", "current_limit", "pack_sag", "prop_unloading", "harness_voltage_drop", "harness_ampacity",
			"esc_burst_below_continuous"],
		"measure": MEASURE_HOVER},
	FREESTYLE: {"label": "Freestyle",
		"warnings": ["climb_margin", "manoeuvre_headroom", "current_limit", "motor_out_cannot_hold", "frame_mode_below_filter",
			"frame_mode_in_motor_band", "frame_resonance"],
		"measure": MEASURE_THRUST},
	FILMING: {"label": "Filming",
		"warnings": ["frame_resonance", "frame_resonance_range", "frame_mode_below_filter", "frame_mode_in_motor_band",
			"hover_on_resonance", "camera_tilt_into_top_plate", "vtx_without_antenna", "carbon_contact"],
		"measure": MEASURE_HOVER},
}
## Display order of the choices.
const ORDER := [LIGHT, TOUGH, LONG_FLIGHT, FREESTYLE, FILMING]


static func is_known(goal_id: String) -> bool:
	return TABLE.has(goal_id)


static func label(goal_id: String) -> String:
	return String((TABLE.get(goal_id, {}) as Dictionary).get("label", goal_id))


## `ids` as a clean list: strings, known goals only, no repeats, in the table's own order (so the same set always reads and saves
## the same way). Unknown ids are dropped here and reported by `unknown`.
static func normalise(ids: Variant) -> Array:
	var out: Array = []
	if not (ids is Array):
		return out
	for goal in ORDER:
		if (ids as Array).has(goal):
			out.append(goal)
	return out


## The ids in `ids` that are not goals (so a loader can say so instead of silently losing them).
static func unknown(ids: Variant) -> Array:
	var out: Array = []
	if not (ids is Array):
		return out
	for id in ids:
		if not TABLE.has(String(id)) and not out.has(String(id)):
			out.append(String(id))
	return out


## "Light, Tough" for a header; "" with no goals.
static func text(goals: Array) -> String:
	var names: PackedStringArray = []
	for goal in normalise(goals):
		names.append(label(String(goal)))
	return ", ".join(names)


## Does any of `goals` name this warning id as one to hear about first?
static func relevant(warning_id: String, goals: Array) -> bool:
	for goal in normalise(goals):
		if (TABLE[goal]["warnings"] as Array).has(warning_id):
			return true
	return false


## `list` in `BuildWarning.by_severity` order, and within each severity the goals' warnings first. STABLE: neither group is
## reordered inside itself. No goals returns exactly `by_severity(list)`.
static func rank(list: Array[BuildWarning], goals: Array) -> Array[BuildWarning]:
	var base := BuildWarning.by_severity(list)
	if normalise(goals).is_empty():
		return base
	var out: Array[BuildWarning] = []
	for level in [BuildWarning.Severity.IMPOSSIBLE, BuildWarning.Severity.LIMITING, BuildWarning.Severity.CHARACTERISTIC]:
		for entry in base:
			if entry.severity == level and relevant(String(entry.id), goals):
				out.append(entry)
		for entry in base:
			if entry.severity == level and not relevant(String(entry.id), goals):
				out.append(entry)
	return out


## The measures the goals steer by, without repeats and without "none".
static func measures(goals: Array) -> Array:
	var out: Array = []
	for goal in normalise(goals):
		var m := String(TABLE[goal]["measure"])
		if m != MEASURE_NONE and not out.has(m):
			out.append(m)
	return out


## The relative improvement of an edit on each goal measure: `{measure: fraction}`, positive = better, from the `_measure` dictionaries
## of Suggestions (`before`, `after`). Relative so lighter / longer / stronger can be added: (-d auw)/auw, (d hover)/hover, (d t:w)/t:w.
## A base of zero (a drone that cannot hover has no hover time) gives 0 for that measure, never a divide.
static func gains(goals: Array, before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}
	for m in measures(goals):
		match m:
			MEASURE_LIGHTER:
				out[m] = _rel(float(before["auw_g"]) - float(after["auw_g"]), float(before["auw_g"]))
			MEASURE_HOVER:
				out[m] = _rel(float(after["flight_time_min"]) - float(before["flight_time_min"]), float(before["flight_time_min"]))
			MEASURE_THRUST:
				out[m] = _rel(float(after["thrust_to_weight"]) - float(before["thrust_to_weight"]), float(before["thrust_to_weight"]))
	return out


static func _rel(delta: float, base: float) -> float:
	return delta / base if base > 0.0 else 0.0


## Sum of `gains`: the one number a goal-aware ranking compares.
static func gain_score(goals: Array, before: Dictionary, after: Dictionary) -> float:
	var total := 0.0
	var each := gains(goals, before, after)
	for m in each:
		total += float(each[m])
	return total


## Is this swap worth OFFERING on a goal's own terms, though the default rule (hover-time or thrust gain past its minimum) might not
## offer it? Each measure uses the minimum the suggestions already use for it: MIN_HOVER_GAIN_MIN, MIN_TWR_GAIN, MIN_MASS_GAIN_G.
static func worth_offering(goals: Array, before: Dictionary, after: Dictionary) -> bool:
	for m in measures(goals):
		match m:
			MEASURE_LIGHTER:
				if float(before["auw_g"]) - float(after["auw_g"]) >= MIN_MASS_GAIN_G:
					return true
			MEASURE_HOVER:
				if bool(before["can_hover"]) and float(after["flight_time_min"]) - float(before["flight_time_min"]) > Suggestions.MIN_HOVER_GAIN_MIN:
					return true
			MEASURE_THRUST:
				if float(after["thrust_to_weight"]) - float(before["thrust_to_weight"]) > Suggestions.MIN_TWR_GAIN:
					return true
	return false
