class_name FrameTestReport
extends RefCounted
## The frame test report (frame work item 5), the back end: ONE list of every check the frame has, each with its result, margin and
## source. No UI here.
##
## ## Collect, never recalculate
##
## A row reads what another tab already works out: the push cases (`PushCases.evaluate`), the weakest place (`StrengthMap`), the
## breaking load (`ArmStrength.rate`), the crash speed (`CrashImpact`), and the warnings every frame source raises (`FrameWarnings`,
## `FrameHardware`, `StrapsPads`, `Build.warnings`, and the fit lists of `AirframeModel`). The Tests tab therefore cannot disagree with
## another tab: a test holds the equal figures side by side.
##
## ## A row
##
## `{id, group, title, result, value, limit, margin, has_margin, source, estimate, why, fix, reason}`. `result` is one of `PASS`,
## `LOOK`, `FAIL`, `NOT_PREDICTED`. `source` is one of `SourceTag.VOCAB`. `fix` is `{category, tab, label}`: where to go to change it.
## `reason` is the short honest sentence of a row that is not predicted (and "" for every other). A row is replaced by a later
## item by giving `NOT_PREDICTED_ROWS` one entry fewer and `collect` a row of the same id.
##
## ## The rules, said once (`RULES`, shown on the tab)
##
##   - A strength margin is how many times over the frame holds: its breaking load divided by the push.
##   - PASS needs the margin at or above YOUR target (default 2 times; yours, not a standard: none was found for hobby frames).
##   - LOOK AT THIS is between 1 and the target. FAIL is below 1, or a check that says it cannot work.
##   - Under 1 times is FAIL on every calculated row, a worst-case landing or the crash speed included, and an estimate is not an excuse: the
##     row says "(estimate)" beside Fail. Above 1 and under the target stays LOOK AT THIS. The landing height is said beside the row.
##   - A check with no margin (a drawing rule) is PASS when it raises nothing, FAIL when the app says it cannot work, otherwise LOOK.
##   - A result resting on an estimate says so ("estimate"); nothing then reads as certain.
##   - NOT PREDICTED means the app has no check for it yet (or cannot work it out for this frame): never a pass.

const PASS := "pass"
const LOOK := "look"
const FAIL := "fail"
const NOT_PREDICTED := "not_predicted"
## Problems first.
const ORDER := [FAIL, LOOK, PASS, NOT_PREDICTED]
const WORDS := {PASS: "Pass", LOOK: "Look at this", FAIL: "Fail", NOT_PREDICTED: "Not predicted"}
const ICONS := {PASS: "✓", LOOK: "!", FAIL: "✕", NOT_PREDICTED: "–"}

const DEFAULT_TARGET := 2.0
const MIN_TARGET := 1.0
const MAX_TARGET := 50.0
const TARGET_NOTE := "The target is used by the strength rows only (the pushes, the weakest place and the crash speed). Every other row is judged by its own limit."
const TARGET_LABEL := "Your target margin (your own number, not a standard)"

const RULES := [
	"Margin is how many times over the frame holds: what it takes to break it, divided by the push.",
	"Pass: the margin is at or above your target. Look at this: above 1 and under your target. Fail: under 1 times on any calculated row, estimate or not (the row then says \"estimate\"), or the app says it cannot work.",
	"A worst-case landing depends on the height you typed, so its height is said beside it; under 1 times over it is still Fail.",
	"A drawing check with no margin passes when it raises nothing. A result on an estimate says so.",
	"Not predicted means the app has no check for it yet. It is never a pass.",
]

const GROUP_STRENGTH := "Strength"
const GROUP_VIBRATION := "Vibration"
const GROUP_SHAPE := "Shape"
const GROUP_FIT := "Fit with other parts"
const GROUP_OTHER := "Other warnings"
const GROUP_MISSING := "Not predicted yet"
const GROUPS := [GROUP_STRENGTH, GROUP_VIBRATION, GROUP_SHAPE, GROUP_FIT, GROUP_OTHER, GROUP_MISSING]

const TUBE_NOT_MODELLED := "A tube-armed frame: the motor joint, its screws, the slots and the plates are not modelled."
const FIX_ARMS := {"category": "frame", "tab": "arms", "label": "Arms tab"}
const FIX_SHAPE := {"category": "frame", "tab": "shape", "label": "Shape tab"}
## The two joint rows' place: the Arms tab's "Bolts and holes" rows (one per joint, each opening to every check), under the push and the map.
const FIX_JOINTS := {"category": "frame", "tab": "arms", "label": "Arms tab, bolts and holes"}
const FIX_HARDWARE := {"category": "frame", "tab": "hardware", "label": "Hardware tab"}
const FIX_LAYOUT := {"category": "frame", "tab": "layout", "label": "Layout tab"}
const FIX_PROP := {"category": "propeller", "tab": "sheet", "label": "Propeller sheet"}
const FIX_FIT := {"category": "frame", "tab": "fit", "label": "Fit tab"}
## A row whose subject is shown on no tab has no button.
const FIX_NONE := {}
const FIX_CAMERA := {"category": "camera", "tab": "uptilt", "label": "Camera sheet"}
const FIX_BATTERY := {"category": "battery", "tab": "sheet", "label": "Battery sheet"}

## The warning checks: one row each, from the warnings that carry these ids. `pass_value` is said when none is raised.
const CHECKS := [
	{"id": "layout_control", "group": GROUP_SHAPE, "title": "Motor layout can be controlled", "ids": ["layout_not_controllable"],
		"pass_value": "can roll, pitch and yaw", "limit": "needs all three", "fix": FIX_SHAPE,
		"why": "The motors must be able to turn the frame about all three axes. A layout that cannot yaw cannot be flown."},
	{"id": "drawing_sane", "group": GROUP_SHAPE, "title": "The drawing has plates, arms and motors",
		"ids": ["frame_has_no_plates", "frame_has_no_arms", "frame_has_no_motors", "arm_has_no_centreline", "arm_centreline_leaves_plate",
			"tube_arm_short", "drawn_frame_not_flown", "arm_layout_invalid", "class_missing", "custom_frame",
			"implausible_frame_mass", "implausible_arm"],
		"pass_value": "complete", "limit": "plates, arms, motors", "fix": FIX_SHAPE,
		"why": "The checks below need a drawing with plates, arms with a centreline inside their plate, and motors."},
	{"id": "balance", "group": GROUP_SHAPE, "title": "Centre of gravity and inertia", "ids": ["frame_cg_off_axis", "frame_is_directional", "arms_uneven"],
		"pass_value": "centred and even", "limit": "within 0.5 mm, 1.15 : 1, arms of one length", "fix": FIX_SHAPE,
		"why": "A frame whose weight sits off the middle, or that is much longer than wide, flies differently on each axis."},
	{"id": "screws_long_enough", "group": GROUP_SHAPE, "title": "Screws are long enough", "ids": ["thread_engagement", "screw_bottoms_out"],
		"pass_value": "thread holds, none bottoms out", "limit": "one screw diameter of thread", "fix": FIX_HARDWARE,
		"why": "A screw with too little thread strips; one that is too long bottoms out and clamps nothing."},
	{"id": "hole_edge", "group": GROUP_SHAPE, "title": "Holes keep their distance from the edge", "ids": ["hole_to_edge"],
		"pass_value": "every hole is far enough in", "limit": "1.5 screw diameters", "fix": FIX_SHAPE, "margin": true,
		"why": "A bolt hole closer to the edge than 1.5 times its screw tears out. 1.5 is the lowest of the metals' range, so the app flags there and no lower; it is a guideline, and the calculated tear-out is on the motor screw and arm bolt rows. " + JointStrength.EDGE_RULE_TEXT},
	{"id": "cut_ready", "group": GROUP_SHAPE, "title": "Shape can be cut", "ids": ["cut_corner_tighter_than_bit", "cut_gap_narrower_than_bit"],
		"pass_value": "corners and gaps fit the bit", "limit": "the cutting bit", "fix": FIX_SHAPE,
		"why": "A round cutting bit cannot cut an inside corner sharper than its own radius, or a gap narrower than itself."},
	{"id": "arm_vs_class", "group": GROUP_STRENGTH, "title": "Arm is not weaker than its size class", "ids": ["arm_weaker_than_class"],
		"pass_value": "as strong as its class", "limit": "the weakest catalogue frame", "fix": FIX_ARMS,
		"why": "A ranking against the catalogue's frames of the same size, not a prediction of a crash."},
	{"id": "tube_strength", "group": GROUP_STRENGTH, "title": "Tube arm holds with room to spare",
		"ids": ["tube_arm_strength", "tube_arm_overstress"], "info": ["tube_arm_strength"], "pass_value": "holds", "limit": "safety factor", "fix": FIX_ARMS,
		"why": "The tube arm's own stress check, from its section and joints."},
	{"id": "arm_count", "group": GROUP_SHAPE, "title": "Arm count", "ids": ["arm_count_odd"],
		"pass_value": "even arm count", "limit": "an even count", "fix": FIX_LAYOUT,
		"why": "An odd arm count spins in yaw."},
	{"id": "motor_out", "group": GROUP_SHAPE, "title": "Flying with one motor lost",
		"ids": ["motor_out_cannot_hold", "motor_out_survives", "motor_out_yaw_degraded"], "info": ["motor_out_survives"],
		"pass_value": "not worked out", "limit": "holds on the rest", "fix": FIX_NONE,
		"why": "Whether the frame can hold and yaw on the motors that remain. A quad cannot: that describes it, it is not a mistake."},
	{"id": "vib_motor", "group": GROUP_VIBRATION, "title": "Arm shake speed against motor and prop speeds",
		"ids": ["frame_mode_in_motor_band", "frame_resonance_range", "frame_mode_not_computed"], "reads": ["frame_resonance"], "mode": true,
		"pass_value": "outside the speeds the motors drive", "limit": "hover to full throttle", "fix": FIX_ARMS,
		"why": "If the first bend of the arms sits inside the speeds the motors and props drive, the arms ring and the gyro gets noisy."},
	{"id": "vib_hover", "group": GROUP_VIBRATION, "title": "Arm shake speed against hover speed", "ids": ["hover_on_resonance"], "mode": true,
		"pass_value": "clear of hover", "limit": "15% of the hover speed", "fix": FIX_ARMS,
		"why": "Hover is where the aircraft spends its life: a harmonic parked on the arm's ring shakes the gyro the whole flight."},
	{"id": "vib_filter", "group": GROUP_VIBRATION, "title": "Arm shake speed against the gyro filters", "ids": ["frame_mode_below_filter"], "mode": true,
		"pass_value": "above the filters' cutoffs", "limit": "the filters' cutoff speed", "fix": FIX_ARMS,
		"why": "A low-pass filter lets everything below its cutoff through, so it cannot remove ringing at or under it."},
	{"id": "straps_pad", "group": GROUP_FIT, "title": "Battery straps and pad",
		"ids": ["no_strap_slots", "strap_slot_narrow", "strap_slot_off_pack", "pad_too_soft", "pad_passes_frame_mode"],
		"pass_value": "slots under the pack", "limit": "strap slots under the pack", "fix": FIX_HARDWARE,
		"why": "The battery is held by straps through slots in the plate; a soft pad must not pass the frame's own ring."},
	{"id": "prop_clearance", "group": GROUP_FIT, "title": "Clearances between props", "ids": ["prop_strikes_frame", "prop_clearance", "prop_overlap", "prop_passes_close", "tight_prop_clearance"],
		"pass_value": "props clear the frame and each other", "limit": PropHeight.NO_TOUCH, "fix": FIX_NONE,
		"why": "A prop strikes a plate or standoff only where it overlaps it in plan AND in height, so both are compared (the prop's height from the motor's and prop's own sizes); props that are too big also strike each other."},
	{"id": "camera_view", "group": GROUP_FIT, "title": "Props in the camera view",
		"ids": ["camera_obstruction", "camera_tilt_into_top_plate", "camera_wider_than_cage"], "pass_value": "clear view",
		"limit": "no prop or plate in view", "fix": FIX_FIT,
		"why": "A prop, arm or plate in the picture's field of view, or a camera wider than its side plates."},
	{"id": "antenna_prop", "group": GROUP_FIT, "title": "Antenna and parts in the prop path", "ids": ["component_in_prop_disc", "pack_in_prop_disc"],
		"pass_value": "nothing reaches a prop disc", "limit": "no part in a prop disc", "fix": FIX_FIT,
		"why": "A part reaching into a propeller disc is struck by the prop."},
	{"id": "carbon_contact", "group": GROUP_FIT, "title": "Board touching carbon", "ids": ["carbon_contact"],
		"pass_value": "boards are kept off carbon", "limit": "standoffs, grommets or tape", "fix": FIX_NONE,
		"why": "Carbon conducts: bare electronics resting on it can short."},
	{"id": "mounts_match", "group": GROUP_FIT, "title": "Motor and board mounts match the frame", "ids": ["motor_mount", "stack_mount", "fc_stack_mount"],
		"pass_value": "bolt patterns match", "limit": "the frame's drilled pattern", "fix": FIX_NONE,
		"why": "The motor, the speed controller and the flight controller each bolt on in a pattern; the frame must be drilled the same."},
	{"id": "parts_fit_plate", "group": GROUP_FIT, "title": "Parts fit their plates",
		"ids": ["component_larger_than_plate", "components_overlap", "pack_wider_than_plate", "mount_attachment", "mount_pattern",
			"mount_overhang", "mount_pattern_unknown", "electronics_lump"],
		"pass_value": "every part has its place", "limit": "inside the plate, on its mount", "fix": FIX_FIT,
		"why": "A part larger than its plate, two parts overlapping, or a mount pattern that does not match."},
]

## Where a limit comes from, said on every row: worked out by the app, from a published source, a rule of thumb, or yours.
const BASIS_CALCULATED := "calculated"
const BASIS_SOURCED := "sourced"
const BASIS_THUMB := "rule of thumb"
const BASIS_YOURS := "yours"

## What each check needs and how it judges. `needs`: parts that must be fitted or the row is "not predicted: fit a ...".
## `basis`: where its limit comes from. `fail`: warning ids that mean it cannot fly or collide (always Fail); every other warning is
## Fail only when it is IMPOSSIBLE and the limit is not a rule of thumb. `tag`: the source tag, matching the Hardware tab.
## `tube_np`: not modelled on a tube-armed frame (the Hardware tab says the same).
const META := {
	"layout_control": {"basis": BASIS_CALCULATED, "fail": ["layout_not_controllable"]},
	"drawing_sane": {"basis": BASIS_CALCULATED},
	"balance": {"basis": BASIS_THUMB},
	"screws_long_enough": {"basis": BASIS_THUMB, "tag": SourceTag.ESTIMATE, "tube_np": true},
	"hole_edge": {"basis": BASIS_THUMB, "tag": SourceTag.ESTIMATE, "tube_np": true},
	"cut_ready": {"basis": BASIS_CALCULATED, "tube_np": true},
	"arm_vs_class": {"basis": BASIS_SOURCED},
	"tube_strength": {"basis": BASIS_CALCULATED, "tag": SourceTag.ESTIMATE},
	"arm_count": {"basis": BASIS_CALCULATED},
	"motor_out": {"basis": BASIS_CALCULATED},
	"vib_motor": {"basis": BASIS_CALCULATED, "needs": ["motor", "propeller", "battery"]},
	"vib_hover": {"basis": BASIS_THUMB, "needs": ["motor", "propeller", "battery"]},
	"vib_filter": {"basis": BASIS_CALCULATED, "needs": ["motor", "propeller", "battery"]},
	"straps_pad": {"basis": BASIS_CALCULATED, "tag": SourceTag.ESTIMATE, "needs": ["battery"], "tube_np": true},
	"prop_clearance": {"basis": BASIS_CALCULATED, "needs": ["propeller"], "fail": ["prop_strikes_frame", "prop_overlap"]},
	"camera_view": {"basis": BASIS_CALCULATED, "needs": ["propeller"]},
	"antenna_prop": {"basis": BASIS_CALCULATED, "needs": ["propeller", "battery"], "fail": ["component_in_prop_disc", "pack_in_prop_disc"]},
	"carbon_contact": {"basis": BASIS_THUMB},
	"parts_fit_plate": {"basis": BASIS_CALCULATED},
	"mounts_match": {"basis": BASIS_SOURCED, "needs": ["motor"], "no_fail": true},
}

## Warning ids that are not about the frame, each with the reason. Together with `EXCLUDED_ITEMS` this is the ONLY way an id the app
## can raise goes without a row: the coverage test fails on any other id with no row.
const EXCLUDED_ITEMS := {
	WarningRows.COURSE: "about the course flown, not the frame", WarningRows.CONDITIONS: "about the weather, not the frame",
	WarningRows.RECEIVER: "about the receiver's link", WarningRows.TUNE: "about the flight tune", WarningRows.FAILSAFE: "about failsafe settings",
	WarningRows.PORTS: "about the flight controller's ports", WarningRows.VTX: "about the video transmitter",
	WarningRows.HARNESS: "about the wiring", WarningRows.RATES: "about stick rates", WarningRows.MOTOR_DIRECTION: "about motor spin direction",
	WarningRows.PRINTED: "about printed parts, not the drawing", WarningRows.SHEET: "about the config sheet", WarningRows.BATTERY: "about the pack's own figures",
}
const EXCLUDED_IDS := {
	"cannot_hover": "needs thrust and weight, not the frame", "climb_margin": "thrust against weight", "custom_motor": "about a custom motor",
	"implausible_kv_for_stator": "about the motor's own figures", "implausible_test_voltage": "about the motor's own figures",
	"implausible_thrust_coefficient": "about the motor's own figures", "implausible_thrust_density": "about the motor's own figures",
	"current_limit": "about the power system", "prop_unloading": "about the prop at speed", "manoeuvre_headroom": "about throttle headroom",
	"prop_extrapolation": "about the prop's data", "custom_propeller": "about a custom prop", "implausible_blade_count": "about the prop's own figures",
	"implausible_prop_mass": "about the prop's own figures", "unreadable_blade": "about the prop's blade file",
	"custom_esc": "about a custom ESC", "esc_burst_below_continuous": "about the ESC's own figures", "esc_whole_board_rating": "about the ESC's rating",
	"esc_channels_short": "about the ESC's channel count", "fc_mass_budget": "about the flight controller's weight",
	"custom_flight_controller": "about a custom flight controller", "absent_motor": "a missing part: each row says which part to fit",
	"absent_propeller": "a missing part: each row says which part to fit", "absent_battery": "a missing part: each row says which part to fit",
	"absent_esc": "a missing part: each row says which part to fit", "absent_flight_controller": "a missing part: each row says which part to fit",
}

## The checks the app has no figure for yet, each with the plain reason. `kept_for_good` rows are never predicted by this app.
const NOT_PREDICTED_ROWS := [
	{"id": "np_twist_throttle", "title": "One-sided throttle twisting the body", "fix": FIX_NONE,
		"reason": "The body twisted by uneven thrust is worked out (one side at full throttle, in the body rows); twisting by the motors' uneven yaw torque, which turns the body in its own plane, has no model yet."},
	{"id": "np_pull_through", "title": "Bolt head pulling through the plate", "fix": FIX_NONE,
		"reason": "No source was found for the pull-through strength of a screw head in a plate this thin."},
	{"id": "np_camera_cage", "title": "Camera cage folding", "fix": FIX_NONE,
		"reason": "The cage's width is checked; its strength is not."},
	{"id": "np_battery_strap", "title": "Battery breaking its strap", "fix": FIX_NONE,
		"reason": "The slots are checked; the strap's strength under a crash load is not."},
	{"id": "np_arm_twist_split", "title": "Arm splitting in twist", "fix": FIX_NONE, "kept_for_good": true,
		"reason": "The twisting stress is worked out from the prop's height above the arm and checked on the Arms tab; splitting between the layers along the arm needs a layer-to-layer test of the real laminate, which this app does not predict."},
	{"id": "np_delamination", "title": "Carbon layers peeling apart", "fix": FIX_NONE, "kept_for_good": true,
		"reason": "Needs the layup and a test of the real laminate; this app does not predict it."},
	{"id": "np_screws_loosen", "title": "Screws loosening", "fix": FIX_NONE, "kept_for_good": true,
		"reason": "Depends on vibration over many flights and thread locker; this app does not predict it."},
	{"id": "np_crack_growth", "title": "Small cracks growing", "fix": FIX_NONE, "kept_for_good": true,
		"reason": "Needs fatigue data for the laminate; this app does not predict it."},
]

## The warning ids that are about the frame beyond the ones its checks list: fit warnings of the frame with its parts.
const EXTRA_FRAME_IDS := ["prop_clearance", "prop_overlap", "prop_strikes_frame", "prop_passes_close", "camera_obstruction", "camera_tilt_into_top_plate", "camera_wider_than_cage",
	"carbon_contact", "tight_prop_clearance", "arm_weaker_than_class", "tube_arm_strength", "tube_arm_overstress"]
## The Lab-list rows whose warnings are the frame's.
const FRAME_ITEMS := [WarningRows.FRAME, WarningRows.ARMS, WarningRows.HARDWARE, WarningRows.LAYOUT, WarningRows.STRAPS]

## The checks that need the plates and arms of a drawing: a moulded frame answers them "not predicted".
const MOULDED_NO_DRAWING := ["drawing_sane", "balance", "screws_long_enough", "hole_edge", "cut_ready", "arm_vs_class", "straps_pad"]

## Arms that differ by more than this (mm), beyond how the frame was catalogued, are uneven.
const UNEVEN_ARM_MM := 1.0
const HOLE_INSIDE := {"id": "holes_inside", "group": GROUP_SHAPE, "title": "Holes lie inside the plate"}


# ---------------------------------------------------------------------------
# What counts as a frame warning, and whether a row covers it
# ---------------------------------------------------------------------------

## Every warning id the frame can raise: the Lab-list rows that are the frame's (`WarningRows.TABLE`), plus its fit with other parts.
static func frame_warning_ids() -> Array:
	var out: Array = []
	for id in WarningRows.TABLE:
		var item: StringName = (WarningRows.TABLE[id] as Array)[0]
		if item in FRAME_ITEMS or str(id) in EXTRA_FRAME_IDS:
			out.append(str(id))
	return out


## Every warning id the app can raise at all.
static func all_warning_ids() -> Array:
	var out: Array = []
	for id in WarningRows.TABLE:
		out.append(str(id))
	return out


## The ids some row of `CHECKS` reads.
static func covered_ids() -> Array:
	var out: Array = []
	for c in CHECKS:
		out.append_array(c["ids"])
		out.append_array(c.get("reads", []))
	return out


## True when the id is on the exclusion lists (`EXCLUDED_ITEMS`, `EXCLUDED_IDS`), each with a reason.
static func is_excluded(id: String) -> bool:
	if EXCLUDED_IDS.has(id):
		return true
	var row: Variant = WarningRows.TABLE.get(StringName(id))
	return row != null and EXCLUDED_ITEMS.has((row as Array)[0])


## The warning ids the app can raise that no check covers and no exclusion names (empty when every one has a row). `ids` is a test
## seam for a planted id (one that is not in the table counts as about a frame).
static func uncovered(ids: Array = []) -> Array:
	var covered := covered_ids()
	var out: Array = []
	for id in (ids if not ids.is_empty() else all_warning_ids()):
		if not covered.has(str(id)) and not is_excluded(str(id)):
			out.append(str(id))
	return out


# ---------------------------------------------------------------------------
# The target margin and the rules
# ---------------------------------------------------------------------------

## A typed target made safe: a number between `MIN_TARGET` and `MAX_TARGET`, else the default.
static func normalise_target(value: Variant) -> float:
	if not (value is float or value is int) or not is_finite(float(value)):
		return DEFAULT_TARGET
	return clampf(float(value), MIN_TARGET, MAX_TARGET)


## THE rule for a strength margin (`times` over), and the only place it is written.
## Under 1 times is FAIL on every calculated row, an estimate or not (a worst-case landing and the crash speed too: the row says "estimate", it is not
## softened). Between 1 and the target is LOOK. `_upper_limit` is kept only so the callers' signature does not change.
static func result_of_margin(times: float, target: float, _upper_limit: bool = false) -> String:
	if is_inf(times):
		return PASS
	if times >= target:
		return PASS
	if times >= 1.0 and not is_nan(times):
		return LOOK
	return FAIL


static func word_of(row: Dictionary) -> String:
	var word: String = WORDS[row["result"]]
	return word + " (estimate)" if bool(row.get("estimate", false)) and row["result"] != NOT_PREDICTED else word


static func margin_text(row: Dictionary) -> String:
	if not bool(row.get("has_margin", false)):
		return "–"
	var m := float(row["margin"])
	if str(row.get("id", "")) == "hole_edge":
		return "%s of needed" % PushCases.times_number(m)
	if is_inf(m):
		return "no push"
	var cap := float(row.get("margin_cap", INF))
	return "over %.0f times" % cap if m > cap else "%s times" % margin_number(row)


## The margin's number, with enough digits to explain the result: 1.96 against a target of 2 reads "1.96" (look at this), never "2.0".
static func margin_number(row: Dictionary) -> String:
	var m := float(row["margin"])
	var text := PushCases.times_number(m)
	if not row.has("target") or is_inf(m) or is_nan(m):
		return text
	var t := float(row["target"])
	var shown := float(text)
	var res := str(row["result"])
	var hides := (res == LOOK or res == FAIL) and shown >= t and m < t
	hides = hides or (res == PASS and shown < t and m >= t)
	hides = hides or (res == FAIL and shown >= 1.0 and m < 1.0)
	if not hides:
		return text
	# Cut, not rounded, so the figure never reaches the line it is below.
	return "%.3f" % (floorf(m * 1000.0) / 1000.0) if res != PASS else "%.3f" % (ceilf(m * 1000.0) / 1000.0)


static func counts(rows: Array) -> Dictionary:
	var out := {PASS: 0, LOOK: 0, FAIL: 0, NOT_PREDICTED: 0}
	for r in rows:
		out[r["result"]] = int(out[r["result"]]) + 1
	return out


## "12 pass, 3 to look at, 0 fail, 14 not predicted".
static func summary_text(rows: Array) -> String:
	var c := counts(rows)
	return "%d pass, %d to look at, %d fail, %d not predicted" % [c[PASS], c[LOOK], c[FAIL], c[NOT_PREDICTED]]


## The rows with the problems first (fail, look, pass, not predicted), keeping list order inside each.
static func sorted(rows: Array) -> Array:
	var out: Array = []
	for result in ORDER:
		for r in rows:
			if r["result"] == result:
				out.append(r)
	return out


# ---------------------------------------------------------------------------
# What a frame page reads (the same pieces the frame tabs read)
# ---------------------------------------------------------------------------

## The documents and parts the tabs read: `{frame, specs, build, arms_doc, shape_doc, materials, moulded, tube}`.
static func inputs_of(session: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var frame: Dictionary = catalog.get_part(str(session.selection.get("frame", "")))
	var specs: Dictionary = frame.get("specs", {})
	var drawn := not session.frame_edit(catalog).is_empty()
	var own := session.frame_document()
	var shape_doc: AirframeDocument = own if own != null and session.frame_editable() else (AirframeDocument.from_catalog_frame(frame) if not frame.is_empty() else null)
	# The Arms tab reads the catalogue frame the aircraft flies until the design is edited (FrameFiguresTab.document).
	var arms_doc: AirframeDocument = own if own != null and session.frame_editable() and drawn else (FittedFrame.arm_document(frame) if not frame.is_empty() else null)
	var build := session.build(catalog)
	return {"frame": frame, "specs": specs, "build": build, "arms_doc": arms_doc, "shape_doc": shape_doc,
		"missing": missing_parts(session, build),
		"materials": ArmStrength.shared_materials(), "drawn": drawn,
		"moulded": str(specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED,
		"tube": TubeBeam.applies(frame)}


## The parts a prediction needs that are not fitted: some of "motor", "propeller", "battery", in that order.
static func missing_parts(session: DesignSession, build: Build) -> Array:
	var out: Array = []
	for cat in ["motor", "propeller", "battery"]:
		if str(session.selection.get(cat, "")) == "" or (build != null and build.absent.has(cat)):
			out.append(cat)
	return out


## "Fit a motor and a battery: this needs them." for the parts of `needs` that are missing, "" when none is.
static func needs_text(inp: Dictionary, needs: Array) -> String:
	var named: Array = []
	for cat in needs:
		if (inp["missing"] as Array).has(cat):
			named.append("a " + str(cat))
	if named.is_empty():
		return ""
	return "Fit %s: this needs %s." % [" and ".join(named), "it" if named.size() == 1 else "them"]


## How many arms the frame has: a drawn frame's arm plates, else the catalogue's published count.
static func arm_count_of(inp: Dictionary) -> int:
	var specs: Dictionary = inp["specs"]
	if bool(inp["tube"]) or inp["shape_doc"] == null:
		if specs.has("arm_count") or specs.has("arm_angles_deg"):
			return MotorLayout.geometry_from_specs(specs).count
	var drawn: AirframeDocument = inp["shape_doc"]
	if drawn != null:
		return FrameHardware.arm_plates(drawn).size()
	return _arm_count(inp)


static func _arm_count(inp: Dictionary) -> int:
	var specs: Dictionary = inp["specs"]
	if specs.has("arm_count") or specs.has("arm_angles_deg"):
		return MotorLayout.geometry_from_specs(specs).count
	var doc: AirframeDocument = inp["arms_doc"]
	var n := 0
	if doc != null:
		for p in doc.plates:
			if str(p.get("role", "")) == AirframeDocument.ROLE_ARM:
				n += 1
	return n


## The arm models of the frame, as the Arms tab hands them to the push block.
static func push_arms(inp: Dictionary, arm_set: Dictionary) -> Array:
	var materials: FrameMaterials = inp["materials"]
	var build: Build = inp["build"]
	if bool(inp["tube"]):
		return PushCases.tube_arm(inp["frame"], materials, VibrationModel.tube_tip_mass_kg(build) if build != null else 0.0, _arm_count(inp))
	if inp["arms_doc"] != null and not bool(inp["moulded"]):
		return PushCases.plate_arms(inp["arms_doc"], materials, arm_set)
	return []


# ---------------------------------------------------------------------------
# The list
# ---------------------------------------------------------------------------

static func _row(id: String, group: String, title: String, result: String, value: String, limit: String, why: String, fix: Dictionary,
		source: String = SourceTag.DERIVED, margin: float = NAN) -> Dictionary:
	var has := not is_nan(margin)
	why = Tpl.user_text(why)
	value = Tpl.user_text(value)
	return {"id": id, "group": group, "title": title, "result": result, "value": value, "limit": limit,
		"margin": margin if has else 0.0, "has_margin": has, "source": source, "estimate": source == SourceTag.ESTIMATE or source == SourceTag.NOT_SOURCED and result != NOT_PREDICTED,
		"why": why, "fix": fix, "reason": "", "basis": BASIS_CALCULATED, "more": 0, "others": []}


## Marks a row as one a strength margin decides (`rerate` re-decides it for another target without working anything out again).
static func _rated(row: Dictionary, upper: bool, rough: bool) -> Dictionary:
	row["rated"] = true
	row["upper"] = upper
	row["rough"] = rough
	return row


## The rows again for another target margin: only the rows a strength margin decides change, and nothing is recalculated.
static func rerate(rows: Array, target: float) -> Array:
	target = normalise_target(target)
	var out: Array = []
	for r in rows:
		var row: Dictionary = (r as Dictionary).duplicate()
		if bool(row.get("rated", false)):
			var res := result_of_margin(float(row["margin"]), target, bool(row["upper"]))
			row["result"] = LOOK if bool(row["rough"]) and res == PASS else res
			row["target"] = target
		out.append(row)
	return out


static func _missing(id: String, group: String, title: String, reason: String, fix: Dictionary, source: String = SourceTag.NOT_SOURCED) -> Dictionary:
	var r := _row(id, group, title, NOT_PREDICTED, "not predicted", "–", reason, fix, source)
	r["reason"] = reason
	r["estimate"] = false
	return r


## The whole list for a design: `{rows, target, seconds}`. `catalog` is the parts the session builds from; `target` is the user's own
## strength margin; `extra_warnings` is a test seam for a warning planted into the pool.
static func collect(session: DesignSession, catalog: PartsCatalog, target: float = DEFAULT_TARGET, extra_warnings: Array = [], serious_only: bool = true) -> Array:
	target = normalise_target(target)
	var inp := inputs_of(session, catalog)
	var rows: Array = []
	var materials: FrameMaterials = inp["materials"]
	var arms_doc: AirframeDocument = inp["arms_doc"]
	var arm_set: Dictionary = ArmStrength.arm_set(arms_doc, materials) if arms_doc != null and not bool(inp["moulded"]) else {}
	rows.append_array(_strength_rows(inp, arm_set, target))
	rows.append_array(_joint_rows(inp, arm_set, target))
	rows.append_array(_body_rows(inp, arm_set, target))
	rows.append_array(_hardware_rows(inp, arm_set, target))
	var pool := _warning_pool(session, catalog, inp, arm_set, serious_only)
	pool.append_array(extra_warnings)
	rows.append_array(_vibration_and_checks(pool, inp))
	rows.append_array(_hole_rows(inp, pool))
	rows.append_array(_hit_rows(session, inp, target))
	rows.append(_body_vibration_row(session, inp))
	var known := covered_ids()
	for w in pool:
		if not known.has(str(w.id)) and frame_warning_ids().has(str(w.id)):
			rows.append(_from_warning("other_" + str(w.id), GROUP_OTHER, _plain(str(w.id)), [w], FIX_SHAPE, "no warning", "–"))
	for np in NOT_PREDICTED_ROWS:
		rows.append(_missing(str(np["id"]), GROUP_MISSING, str(np["title"]), str(np["reason"]), np["fix"]))
	return rerate(rows, target)


static func _plain(id: String) -> String:
	return id.replace("_", " ").capitalize()


# ---- strength --------------------------------------------------------------

static func _case_tag(rec: Dictionary, res: Dictionary, inp: Dictionary) -> String:
	var tag := PushCases.weakest_tag([str(rec.get("tag", SourceTag.DERIVED)), PushCases.tier_tag(str(res.get("tier", "")))])
	var doc: AirframeDocument = inp["arms_doc"]
	if doc != null:
		for p in doc.plates:
			if str(p.get("role", "")) == AirframeDocument.ROLE_ARM and bool(p.get(AirframeDocument.PLATE_WIDTH_ASSUMED, false)):
				tag = SourceTag.ESTIMATE
		if bool(ArmClamp.hold_of(doc).get("assumed", false)) and not bool(inp["drawn"]):
			tag = SourceTag.ESTIMATE
	return tag


static func _strength_rows(inp: Dictionary, arm_set: Dictionary, target: float) -> Array:
	var rows: Array = []
	var build: Build = inp["build"]
	var ctx := PushCases.context_of_build(build)
	var arms := push_arms(inp, arm_set)
	var state := PushCases.remembered()
	var chosen: Dictionary = {}
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	for id in PushCases.IDS:
		if id == PushCases.OWN:
			continue
		var title: String = str(PushCases.LABELS[id])
		var rid := "push_" + str(id)
		var group := GROUP_STRENGTH
		if lack != "" or not bool(ctx["known"]):
			rows.append(_missing(rid, group, title, lack if lack != "" else "Needs a complete build (motors, props, battery): its weight and thrust.", fix_for_push(str(id))))
			continue
		var answer := PushCases.evaluate(str(id), ctx, arms, state)
		if str(id) == str(state["case"]):
			chosen = answer
		rows.append(_push_row(rid, group, title, answer, inp, target, state))
	# THE WEAKEST PLACE ALONG AN ARM OVER EVERY PUSH (item 7e): never the push picked on the Arms tab, so the Tests list does not change with
	# that picker. Each push's own first break (a body place or a joint included) is on its push row.
	chosen = {}
	if bool(ctx["known"]) and lack == "":
		var best_t := INF
		for id in PushCases.IDS:
			if id == PushCases.OWN:
				continue
			var a := PushCases.evaluate(str(id), ctx, arms, state)
			var m := StrengthMap.of_answer(a)
			if bool(m.get("known", false)) and not (m["points"] as Array).is_empty() and (chosen.is_empty() or float(m["points"][0]["times"]) < best_t):
				best_t = float(m["points"][0]["times"])
				chosen = a
	rows.append(_weakest_row(chosen, inp, target, ctx))
	rows.append(_break_load_row(inp, arm_set, arms, ctx, state))
	rows.append(_crash_row(inp, arm_set, target, state))
	return rows


## The nose, side and prop hits, from the Arms tab's Crashes block (`CrashCases` and `CrashReport`) at its starting speed and the
## design's crush distance: the weakest part of each. Their ids keep the "np_" of the days they were not predicted.
const HIT_ROWS := [["np_nose_hit", "Nose hit", CrashCases.NOSE], ["np_side_hit", "Side hit", CrashCases.SIDE_HIT],
	["np_prop_hit", "Prop or arm-end hit (the prop itself is not calculated)", CrashCases.PROP_HIT]]
const FIX_CRASHES := {"category": "frame", "tab": "arms", "label": "Arms tab, Crashes"}
const BODY_VIB_LIMIT := "clear of the speeds the motors drive"
const FIX_VIBRATION := {"category": "frame", "tab": "vibration", "label": "Vibration tab"}


static func _hit_rows(session: DesignSession, inp: Dictionary, target: float) -> Array:
	var rows: Array = []
	var build: Build = inp["build"]
	var doc: AirframeDocument = inp["arms_doc"]
	var why_not := needs_text(inp, ["motor", "propeller", "battery"])
	if bool(inp["tube"]) or bool(inp["moulded"]) or doc == null:
		why_not = "This frame has no drawn arms for the crash model."
	var arms: Array = push_arms(inp, {}) if why_not == "" else []
	if why_not == "" and (build == null or arms.is_empty()):
		why_not = "The arms of this frame cannot be modelled."
	var ctx: Dictionary = CrashCases.context(build) if why_not == "" else {}
	for hit in HIT_ROWS:
		if why_not != "":
			rows.append(_missing(str(hit[0]), GROUP_STRENGTH, str(hit[1]), why_not, FIX_CRASHES))
			continue
		var answer := CrashCases.evaluate(str(hit[2]), ctx, arms, doc, CrashCases.START_MS, "front", CrashCases.crush_of(session.crash_state()))
		var rep := CrashReport.of(doc, inp["materials"], ctx, answer)
		var found: Array = rep.get("rows", [])
		if not bool(rep.get("known", false)) or found.is_empty() or str(found[0]["state"]) != "ok":
			rows.append(_missing(str(hit[0]), GROUP_STRENGTH, str(hit[1]), _sentence(str(rep.get("reason", "")) if not bool(rep.get("known", false)) else str(rep.get("after_text", ""))), FIX_CRASHES))
			continue
		var t := float(found[0]["times"])
		var why := "At %s m/s, the speed the Crashes block starts on. %s Props, the strap and other parts it cannot work out are listed there." % [
			_n(CrashCases.START_MS), str(rep["after_text"])]
		rows.append(_rated(_row(str(hit[0]), GROUP_STRENGTH, str(hit[1]), result_of_margin(t, target, true),
			"At %s m/s the weakest part is %s" % [_n(CrashCases.START_MS), str(found[0]["part"])], "breaks at 1 times over", why,
			FIX_CRASHES, SourceTag.ESTIMATE, t), true, false))
	return rows


## The body plates' shake speeds against the motor and prop speeds, from the Vibration tab's own map and band.
static func _body_vibration_row(session: DesignSession, inp: Dictionary) -> Dictionary:
	var id := "np_body_vibration"
	var title := "Body and plate vibration"
	var build: Build = inp["build"]
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	if build == null or lack != "":
		return _missing(id, GROUP_VIBRATION, title, lack if lack != "" else "Needs a complete build to know the speeds.", FIX_VIBRATION)
	var map := VibrationMap.for_build(build, session.frame_document(), session.vibration_band())
	if not bool(map.get("known", false)):
		return _missing(id, GROUP_VIBRATION, title, _sentence(str(map.get("reason", ""))), FIX_VIBRATION)
	var plates: Array = (map["modes"] as Array).filter(func(m: Dictionary) -> bool: return str(m["id"]).begins_with("plate"))
	var done: Array = plates.filter(func(m: Dictionary) -> bool: return bool(m.get("computed", false)))
	if done.is_empty():
		var reason := str(plates[0]["reason"]) if not plates.is_empty() else "the frame has no body plates"
		return _missing(id, GROUP_VIBRATION, title, _sentence(reason), FIX_VIBRATION)
	var lines: Array = FrameVibrationTab.crossing_lines(map).filter(func(l: String) -> bool: return l.contains("plate"))
	var why := "The Vibration tab's plate modes, plates bare and held at their standoffs, against motor and prop speeds from hover to full throttle."
	if done.size() < plates.size():
		why += " %d of %d plates could not be worked out." % [plates.size() - done.size(), plates.size()]
	if lines.is_empty():
		return _row(id, GROUP_VIBRATION, title, PASS, "no motor or prop speed comes near a plate's", BODY_VIB_LIMIT, why, FIX_VIBRATION, SourceTag.ESTIMATE)
	return _row(id, GROUP_VIBRATION, title, LOOK, _sentence(str(lines[0])) + (" And %d more." % (lines.size() - 1) if lines.size() > 1 else ""),
		BODY_VIB_LIMIT, why + " " + " ".join(lines.map(func(l: String) -> String: return _sentence(l))), FIX_VIBRATION, SourceTag.ESTIMATE)


## The two joint rows (item 6): the motor screws and the arm bolts, each the weakest check of the weakest joint over every push case (not your
## own). "Not predicted" says why, and a check that could not be worked out is named in `why`, never dropped.
static func _joint_rows(inp: Dictionary, arm_set: Dictionary, target: float) -> Array:
	var specs := [["joint_motor_screws", "Motor screws and their holes", JointStrength.KIND_MOTOR], ["joint_arm_bolts", "Arm bolts and their holes", JointStrength.KIND_ARM]]
	var rows: Array = []
	var doc: AirframeDocument = inp["shape_doc"]
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	var ctx := JointStrength.with_motor(PushCases.context_of_build(inp["build"]), inp["build"])
	var why_not := ""
	if bool(inp["tube"]) or bool(inp["moulded"]) or doc == null:
		why_not = TUBE_NOT_MODELLED if bool(inp["tube"]) else "This frame has no plates drawn, so its bolts are not modelled."
	elif lack != "":
		why_not = lack
	elif not bool(ctx["known"]):
		why_not = "Needs a complete build (motors, props, battery): its weight and thrust."
	if why_not != "":
		for s in specs:
			rows.append(_missing(str(s[0]), GROUP_STRENGTH, str(s[1]), why_not, FIX_JOINTS))
		return rows
	var res := JointStrength.over_cases(doc, inp["materials"], ctx, push_arms(inp, arm_set), PushCases.remembered())
	for s in specs:
		var best := {}
		var any := false
		for j in res["joints"]:
			if str(j["kind"]) != str(s[2]):
				continue
			any = true
			if str(j["state"]) == "ok" and (best.is_empty() or float(j["times"]) < float(best["times"])):
				best = j
		if best.is_empty():
			var reason := str(res["note"]) if str(s[2]) == JointStrength.KIND_ARM and not any else "No check could be worked out for these bolts."
			if str(s[2]) == JointStrength.KIND_ARM and any:
				reason = "No check could be worked out for these bolts."
			rows.append(_missing(str(s[0]), GROUP_STRENGTH, str(s[1]), _sentence(reason), FIX_JOINTS))
			continue
		var w: Dictionary = best["worst"]
		var upper := str(best["case"]) in [PushCases.LANDING, PushCases.ONE_ARM, PushCases.TWO_ARM]
		var why := "Worst of all pushes: %s. %s, the weakest of %d check%s: %s. The Arms tab shows only the push chosen there, so its figure can be higher. The screw class is assumed (%s)." % [str(best["case_label"]).to_lower(),
			str(w["label"]), (best["checks"] as Array).size(), "" if (best["checks"] as Array).size() == 1 else "s", str(w["source"]), str(best["screw_class"])]
		if int((res["found"] as Dictionary).get("read_from_screw_list", 0)) > 0:
			why += " Some holes are not a standard clearance size, so their screw is read from the drawing's screw list or the nearest size under the hole."
		if not (best["missing"] as Array).is_empty():
			var names: Array = []
			for m in best["missing"]:
				names.append("%s (%s)" % [str(m["label"]).to_lower(), str(m["reason"])])
			why += " Not calculated: " + "; ".join(names) + "."
		var value := "%s on the %s: %s" % [str(w["label"]), str(best["arm_name"]), PushCases.times_over_text(float(w["times"]), upper)] if not is_inf(float(w["times"])) else "no load"
		rows.append(_rated(_row(str(s[0]), GROUP_STRENGTH, str(s[1]), result_of_margin(float(w["times"]), target, upper), value,
			"breaks at 1 times over", why, FIX_JOINTS, str(w["tag"]), float(w["times"])), upper, false))
	return rows


## Item 8: screws and standoffs. One row per check, each the worst over every push (your own left out): the standoffs' bending (the
## item 7 tie loads, clamped ends deciding), buckling in the landing and thread stripping, and the motor screws' bending across the
## soft-mount gap and thread stripping. A check that cannot be worked out is "not predicted" with its reason, never a pass.
const HARDWARE_ROWS := [
	["hw_standoff_bending", HardwareStrength.ID_BEND], ["hw_standoff_buckling", HardwareStrength.ID_BUCKLE],
	["hw_standoff_thread_stripping", HardwareStrength.ID_STRIP_STANDOFF], ["hw_standoff_screw_stripping", HardwareStrength.ID_STRIP_SCREW],
	["hw_screw_bending", HardwareStrength.ID_MOTOR_BEND], ["hw_screw_thread_stripping", HardwareStrength.ID_MOTOR_STRIP],
	["hw_motor_thread_stripping", HardwareStrength.ID_MOTOR_STRIP_MOTOR],
]
const MOTOR_SCREW_IDS := [HardwareStrength.ID_MOTOR_BEND, HardwareStrength.ID_MOTOR_STRIP, HardwareStrength.ID_MOTOR_STRIP_MOTOR]


## The item 8 checks over every push: `{check id: check}` (the worst push of each), standoffs and motor screws together.
static func hardware_checks(inp: Dictionary, arm_set: Dictionary) -> Dictionary:
	var doc: AirframeDocument = inp["shape_doc"]
	var ctx := JointStrength.with_motor(PushCases.context_of_build(inp["build"]), inp["build"])
	var arms := push_arms(inp, arm_set)
	var out := {}
	for c in HardwareStrength.over_cases(doc, inp["materials"], ctx, arms, PushCases.remembered())["checks"]:
		out[str(c["id"])] = c
	var res := JointStrength.over_cases(doc, inp["materials"], ctx, arms, PushCases.remembered())
	for j in res["joints"]:
		if str(j["kind"]) != JointStrength.KIND_MOTOR:
			continue
		for case_id in (j.get("by_case", {}) as Dictionary):
			var row: Dictionary = j["by_case"][case_id]
			for c in (row["checks"] as Array) + (row["missing"] as Array):
				var id := str(c["id"])
				if not id in MOTOR_SCREW_IDS:
					continue
				var cc: Dictionary = (c as Dictionary).duplicate()
				cc["case"] = str(case_id)
				cc["case_label"] = str(PushCases.LABELS.get(str(case_id), case_id))
				cc["arm_name"] = str(j["arm_name"])
				if not out.has(id) or _hw_worse(cc, out[id]):
					out[id] = cc
	return out


static func _hw_worse(a: Dictionary, b: Dictionary) -> bool:
	if str(b["state"]) != "ok":
		return str(a["state"]) == "ok"
	if str(a["state"]) != "ok":
		return false
	return float(a["times"]) < float(b["times"])


## The item 8 rows alone, for the Hardware tab: the SAME rows the Tests tab lists (one computation, so the two cannot disagree).
static func hardware_rows(session: DesignSession, catalog: PartsCatalog, target: float = DEFAULT_TARGET) -> Array:
	target = normalise_target(target)
	var inp := inputs_of(session, catalog)
	var materials: FrameMaterials = inp["materials"]
	var arms_doc: AirframeDocument = inp["arms_doc"]
	var arm_set: Dictionary = ArmStrength.arm_set(arms_doc, materials) if arms_doc != null and not bool(inp["moulded"]) else {}
	return rerate(_hardware_rows(inp, arm_set, target), target)


static func _hardware_rows(inp: Dictionary, arm_set: Dictionary, target: float) -> Array:
	var rows: Array = []
	var doc: AirframeDocument = inp["shape_doc"]
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	var ctx := PushCases.context_of_build(inp["build"])
	var why_not := ""
	if bool(inp["tube"]) or bool(inp["moulded"]) or doc == null:
		why_not = TUBE_NOT_MODELLED if bool(inp["tube"]) else "This frame has no plates drawn, so its screws and standoffs are not modelled."
	elif lack != "":
		why_not = lack
	elif not bool(ctx["known"]):
		why_not = "Needs a complete build (motors, props, battery): its weight and thrust."
	var checks := {} if why_not != "" else hardware_checks(inp, arm_set)
	for spec in HARDWARE_ROWS:
		var id := str(spec[0])
		var title := str(HardwareStrength.LABELS[spec[1]])
		if why_not != "":
			rows.append(_missing(id, GROUP_STRENGTH, title, why_not, FIX_HARDWARE))
			continue
		var c: Dictionary = checks.get(str(spec[1]), {})
		if c.is_empty():
			rows.append(_missing(id, GROUP_STRENGTH, title, "Not calculated: no push loads it on this frame.", FIX_HARDWARE))
			continue
		if str(c["state"]) != "ok":
			var miss := _missing(id, GROUP_STRENGTH, title, _sentence(str(c["reason"])), FIX_HARDWARE)
			if bool(c.get("no_gap", false)):
				miss["value"] = HardwareStrength.NOT_APPLICABLE_NO_GAP
				miss["not_applicable"] = true
			rows.append(miss)
			continue
		var t := float(c["times"])
		var upper := str(c.get("case", "")) in JointStrength.IMPACT_CASES
		var where := " on the %s" % str(c["arm_name"]) if c.has("arm_name") else ""
		# Item 8e: the value names its check ("standoff buckling, flat landing: 58.5 times over"), as the map's line names each check.
		var value := "%s, %s%s: %s" % [title.to_lower(), str(c.get("case_label", "")).to_lower(), where, PushCases.times_over_text(t, upper)] if not is_inf(t) else "no load (%s)" % str(c.get("case_label", ""))
		var why := "Worst of all pushes: %s. %s %s %s." % [str(c.get("case_label", "")).to_lower(), "%s %s against %s %s." % [_n(float(c["force"])), str(c["unit"]), _n(float(c["limit"])), str(c["unit"])] if not is_inf(t) else "",
			str(c["source"]), "; " + str(c["worst_text"]) if str(c.get("worst_text", "")) != "" else ""]
		rows.append(_rated(_row(id, GROUP_STRENGTH, title, result_of_margin(t, target, upper), value, "breaks at 1 times over", why, FIX_HARDWARE,
			str(c["tag"]), t), upper, false))
	return rows


## Item 7: the body plates. One row for the body's bending (the worst cut over every push), one grey row for its twisting (tied twist is
## not modelled: the separate-strip figure is shown as a lower limit, never a pass or a Fail) and one row per weak spot (hole,
## slot, pocket, inside corner), each the worst over every push (your own push left out). A sharp corner is LOOK AT THIS, never a pass.
const BODY_TITLE := "Body bending"
const TWIST_TITLE := "Body twisting"
const SPOTS_TITLE := "Plate cracking at slots and corners"


## The body row's figure: the push, the cut, the margin used and which bound it is, and the other bound beside it.
static func body_value_text(sec: Dictionary) -> String:
	var used := str(sec.get("basis", BodyPlates.SEPARATE))
	var other := BodyPlates.TIED if used == BodyPlates.SEPARATE else BodyPlates.SEPARATE
	var other_t := float(sec.get("tied_times" if other == BodyPlates.TIED else "sep_times", NAN))
	var other_txt := "%s %s" % [BodyPlates.BASIS_TEXT[other], PushCases.times_over_text(other_t)] if not is_nan(other_t) else "%s not calculated" % BodyPlates.BASIS_TEXT[other]
	return "%s: %s: %s (%s%s); %s" % [str(sec.get("case_label", "")), str(sec["name"]), PushCases.times_over_text(float(sec.get("bend_times", sec["times"]))), BodyPlates.BASIS_TEXT[used],
		"" if used == BodyPlates.TIED else _tie_word(sec), other_txt]


static func _tie_word(sec: Dictionary) -> String:
	match str((sec.get("tie", {}) as Dictionary).get("state", "")):
		BodyPlates.TIE_FAILS: return ": the standoff tie fails"
		BodyPlates.TIE_NONE: return ": no standoff ties this cut"
	return ": the tie is not calculated"


## The body under the same push as an arm row (the same forces, the same contact): its weakest cut with both bounds, or "" when the body
## is not worked out for this push.
static func push_body_text(inp: Dictionary, answer: Dictionary) -> String:
	var doc: AirframeDocument = inp.get("shape_doc")
	if doc == null or bool(inp.get("tube", false)) or BodyPlates.body_indices(doc).is_empty():
		return ""
	var res := BodyPlates.for_answer(doc, inp["materials"], answer)
	var worst := {}
	for sec in res["sections"]:
		if str(sec["state"]) == BodyPlates.OK and (worst.is_empty() or float(sec["times"]) < float(worst["times"])):
			worst = sec
	if worst.is_empty():
		return ""
	var gt := BodyPlates.governing_tie(res)
	var gt_txt := " The weakest standoff tie under this push is %s: it %s at %s times." % [str(gt["name"]).trim_prefix("Body ").get_slice(" (", 0),
		"holds" if float(gt["times"]) >= 1.0 else "gives way", PushCases.times_number(float(gt["times"]))] if not gt.is_empty() else ""
	return " The body under this same push: %s, %s; %s. %s%s" % [str(worst["name"]), PushCases.times_over_text(float(worst["times"])), str(worst.get("fails_text", "")), body_bounds_text(worst), gt_txt]


## Both bounds in words, with the standoff tie check that decides between them.
static func body_bounds_text(sec: Dictionary) -> String:
	var best_sep := NAN
	var best_tied := NAN
	for pr in sec.get("plates", []):
		if bool(pr.get("arm", false)):
			continue
		best_sep = maxf(best_sep, float(pr["sigma_sep_mpa"])) if not is_nan(best_sep) else float(pr["sigma_sep_mpa"])
		if not is_nan(float(pr["sigma_tied_mpa"])):
			best_tied = maxf(best_tied, float(pr["sigma_tied_mpa"])) if not is_nan(best_tied) else float(pr["sigma_tied_mpa"])
	return "Plates tied by standoffs (one beam): %s MPa, %s. Plates separate (each about its own middle, the pessimistic limit): %s MPa, %s. %s The margin above is the %s figure." % [
		_n(best_tied) if not is_nan(best_tied) else "not calculated", PushCases.times_over_text(float(sec.get("tied_times", NAN))),
		_n(best_sep), PushCases.times_over_text(float(sec.get("sep_times", NAN))), str((sec.get("tie", {}) as Dictionary).get("text", "")), BodyPlates.BASIS_TEXT[str(sec.get("basis", BodyPlates.SEPARATE))]]


static func _body_rows(inp: Dictionary, arm_set: Dictionary, target: float) -> Array:
	var rows: Array = []
	var doc: AirframeDocument = inp["shape_doc"]
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	var ctx := PushCases.context_of_build(inp["build"])
	var why_not := ""
	if bool(inp["tube"]) or bool(inp["moulded"]) or doc == null:
		why_not = TUBE_NOT_MODELLED if bool(inp["tube"]) else "This frame has no plates drawn, so its body is not modelled."
	elif BodyPlates.body_indices(doc).is_empty():
		why_not = "No body plates (top, bottom or mid) are drawn."
	elif lack != "":
		why_not = lack
	elif not bool(ctx["known"]):
		why_not = "Needs a complete build (motors, props, battery): its weight and thrust."
	if why_not != "":
		rows.append(_missing("body_bend", GROUP_STRENGTH, BODY_TITLE, why_not, FIX_SHAPE))
		rows.append(_missing("body_twist", GROUP_STRENGTH, TWIST_TITLE, why_not, FIX_SHAPE))
		rows.append(_missing("body_spots", GROUP_STRENGTH, SPOTS_TITLE, why_not, FIX_SHAPE))
		return rows
	var res := BodyPlates.over_cases(doc, inp["materials"], ctx, push_arms(inp, arm_set), PushCases.remembered())
	var worst := {}
	for sec in res.get("bends", []):
		if worst.is_empty() or float(sec["bend_times"]) < float(worst["bend_times"]):
			worst = sec
	if worst.is_empty():
		rows.append(_missing("body_bend", GROUP_STRENGTH, BODY_TITLE, "No cut across the body could be worked out: a sideways push is not modelled, and no up or down push reached the plates.", FIX_SHAPE))
	else:
		var upper := bool(worst.get("upper", false))
		var bend_plate := int(worst["decided_plate"]) if str(worst["decided_by"]) == "bending" else _bend_plate(worst)
		var plate_name := ReadyToCut.plate_label(doc, bend_plate).to_lower()
		var why := "Worst of all pushes: %s. %s, bending of %s (%s N.m at the cut). %s %s %s %s." % [str(worst["case_label"]).to_lower(),
			str(worst["name"]), plate_name, _n(float(worst["m_nm"])), body_bounds_text(worst),
			str(worst.get("touch_text", "")), BodyPlates.MODEL_TEXT, BodyPlates.SRC_BEND] + body_row_root_text(worst)
		rows.append(_rated(_row("body_bend", GROUP_STRENGTH, BODY_TITLE, result_of_margin(float(worst["bend_times"]), target, upper),
			body_value_text(worst), "breaks at 1 times over", why, FIX_SHAPE, str(worst["tag"]), float(worst["bend_times"])), upper, false))
	rows.append(body_twist_row(res.get("twists", []), target))
	var spots: Array = res["spots"]
	if spots.is_empty():
		rows.append(_missing("body_spots", GROUP_STRENGTH, SPOTS_TITLE, "The body plates have no holes, slots, pockets or inside corners.", FIX_SHAPE, SourceTag.DERIVED))
	# ONE ROW PER SPOT PER PUSH: mirrored spots (same name, same push, same figure) are one row that says how many alike, not repeats.
	var alike := {}
	var shown: Array = []
	for sp in spots:
		var key := "%s|%s|%s|%s" % [str(sp["name"]), str(sp.get("case", "")), str(sp["state"]), PushCases.times_number(float(sp["times"])) if not is_nan(float(sp["times"])) else "-"]
		if alike.has(key):
			alike[key] += 1
			continue
		alike[key] = 1
		sp["_key"] = key
		shown.append(sp)
	# Item 7d G: rows that still share a name (same hole size on the same plate, different figures) are told apart by where each is on the plate.
	var name_count := {}
	for sp in shown:
		name_count[str(sp["name"])] = int(name_count.get(str(sp["name"]), 0)) + 1
	for sp in shown:
		var rid := "body_spot_" + str(sp["id"])
		var n_alike := int(alike[sp["_key"]])
		var where := ", %s" % spot_where(sp["at"]) if int(name_count[str(sp["name"])]) > 1 else ""
		var title := "Weak spot: %s%s%s" % [str(sp["name"]), where, ", %d alike (mirrored)" % n_alike if n_alike > 1 else ""]
		match str(sp["state"]):
			BodyPlates.FLAGGED:
				var r := _row(rid, GROUP_STRENGTH, title, LOOK, BodyPlates.SHARP, "no margin: round it", BodyPlates.SHARP_WHY + " Source: " + BodyPlates.KT_SOURCE + ".", FIX_SHAPE, SourceTag.NOT_SOURCED)
				r["spot"] = str(sp["id"])
				rows.append(r)
			BodyPlates.OK, BodyPlates.NO_LOAD:
				var up := bool(sp.get("upper", false))
				var t := float(sp["times"])
				var value := "%s: Kt %s on %s MPa gross: %s (%s)" % [str(sp["case_label"]), _n(float(sp["kt"])), _n(float(sp["nominal_mpa"])), PushCases.times_over_text(t, up),
					BodyPlates.BASIS_TEXT.get(str(sp["basis"]), "")] if not is_inf(t) else "%s: no load" % str(sp["case_label"])
				var why2 := "Worst of all pushes: %s. %s; peak %s MPa against the plate's %s MPa pulling strength. %s; bending by %s. %s %s Source: %s." % [str(sp["case_label"]).to_lower(),
					str(sp["formula"]), _n(float(sp["peak_mpa"])), _n(float(sp["strength_mpa"])), str(sp["convention"]), BodyPlates.BASIS_TEXT.get(str(sp["basis"]), "?"),
					str(sp.get("touch_text", "")), BodyPlates.KT_CAVEAT, BodyPlates.KT_SOURCE]
				var r2 := _rated(_row(rid, GROUP_STRENGTH, title, result_of_margin(t, target, up), value, "breaks at 1 times over", why2, FIX_SHAPE, SourceTag.ESTIMATE, t), up, false)
				r2["spot"] = str(sp["id"])
				rows.append(r2)
			_:
				rows.append(_missing(rid, GROUP_STRENGTH, title, _sentence(str(sp["reason"])), FIX_SHAPE))
	return rows


## Where a weak spot is, in the words a builder uses for a quad seen from above (nose up), with its drawn position: "front left, at -12, -20 mm";
## within 1 mm of the centre, "at the centre".
static func spot_where(at: Vector2) -> String:
	if at.length() < 1.0:
		return "at the centre"
	return "%s, at %s, %s mm" % [ArmStrength._arm_name(at), _n0s(at.x), _n0s(at.y)]


static func _n0s(v: float) -> String:
	var r := snappedf(v, 1.0)
	return "%d" % int(r) if r != 0.0 else "0"


## The sharp inside corners (radius 0) of the body plates: the ones the weak-spot rows flag.
static func sharp_count(doc: AirframeDocument) -> int:
	return BodyPlates.features(doc).filter(func(f): return bool(f["sharp"])).size()


static func cut_sharp_text(n: int) -> String:
	return "can be cut, but %d sharp corner%s need%s rounding" % [n, "" if n == 1 else "s", "s" if n == 1 else ""]


## The body plate that decides a cut's bending (its lowest bending figure on the basis used).
static func _bend_plate(sec: Dictionary) -> int:
	var best := -1
	var low := INF
	for pr in sec.get("plates", []):
		if not is_nan(float(pr["times_bend"])) and float(pr["times_bend"]) < low:
			low = float(pr["times_bend"])
			best = int(pr["plate"])
	return best


## ON A BODY ROW ONLY (item 7f): the arm root held between the plates at this cut, and that it never decides the row. The words "this Body row"
## belong to the Tests tab; the Arms tab and the 3D panel name the root as its own place without them.
static func body_row_root_text(sec: Dictionary) -> String:
	var ar: Dictionary = sec.get("arm_root", {})
	if ar.is_empty():
		return ""
	return " %s reads %s times (%s): %s." % [str(ar["name"]), PushCases.times_number(float(ar["times"])), str(ar["by"]), BodyPlates.ROOT_NOT_BODY_ROW]


## The body's twisting (item 7d): the worst calculated twist over every push and cut, rated like bending (the tied figure where the standoff tie
## holds, else the separate one, BodyPlates._twist_verdict), both bounds named. With no calculated twist, the lowest lower bound is shown grey.
static func body_twist_row(sections: Array, target := 1.0) -> Dictionary:
	var low := {}
	for sec in sections:
		if low.is_empty() or BodyPlates._twist_rank(sec) < BodyPlates._twist_rank(low):
			low = sec
	if low.is_empty():
		return _missing("body_twist", GROUP_STRENGTH, TWIST_TITLE, "Not calculated: no push twists the body. " + BodyPlates.TWIST_MODEL, FIX_SHAPE)
	var tw2: Dictionary = low["twist"]
	var value := "%s: %s: %s" % [str(low.get("case_label", "")), str(low["name"]), str(tw2["text"])]
	var td: Dictionary = tw2.get("tied", {})
	var tied_txt := ""
	if bool(td.get("ok", false)):
		var pp := {}
		for x in td["per_plate"]:
			if int(x["plate"]) == int(td["plate"]):
				pp = x
		tied_txt = " Tied: span %s mm between the arm-root rows, lambda %s per m, torque %s N.m at one root row and %s at the other; at this cut %s N.m of which %s St Venant; worst plate: warping %s MPa on bending %s MPa, shear %s MPa (warping %s + St Venant %s)." % [
			_n(float(td["l_mm"])), _n(float(td["lambda_per_m"])), _n(float(td["t0_nm"])), _n(float(td["t1_nm"])), _n(float(td["t_nm"])), _n(float(td["t_sv_nm"])),
			_n(float(pp.get("sigma_w_mpa", NAN))), _n(float(pp.get("sigma_bend_mpa", NAN))), _n(float(pp.get("tau_w_mpa", NAN)) + float(pp.get("tau_sv_mpa", NAN))),
			_n(float(pp.get("tau_w_mpa", NAN))), _n(float(pp.get("tau_sv_mpa", NAN)))]
	var why := "%s %s N.m of twist at the cut. Separate: %s MPa shear against %s MPa.%s %s %s Sources: %s; separate strips: %s." % [value.substr(0, 1).to_upper() + value.substr(1) + ".",
		_n(float(tw2["t_nm"])), _n(float(tw2["tau_mpa"])), _n(float(tw2["shear_mpa"])), tied_txt, str((tw2.get("tie", {}) as Dictionary).get("text", "")), BodyPlates.TWIST_MODEL,
		BodyPlates.TWIST_SRC, ArmTwist.SRC_RECT] + body_row_root_text(low)
	var tag := SourceTag.ESTIMATE if bool(tw2.get("borrowed", false)) else SourceTag.DERIVED
	if str(tw2["state"]) != BodyPlates.OK:
		var r := _row("body_twist", GROUP_STRENGTH, TWIST_TITLE, NOT_PREDICTED, value, "–", why, FIX_SHAPE, tag)
		r["reason"] = why
		r["estimate"] = false
		r["twist_sep_times"] = float(tw2["sep_times"])
		return r
	var upper := bool(low.get("upper", false))
	var r2 := _rated(_row("body_twist", GROUP_STRENGTH, TWIST_TITLE, result_of_margin(float(tw2["times"]), target, upper), value, "breaks at 1 times over", why, FIX_SHAPE,
		tag, float(tw2["times"])), upper, false)
	r2["twist_sep_times"] = float(tw2["sep_times"])
	r2["twist_tied_times"] = float(tw2.get("tied_times", NAN))
	return r2


## The Arms tab with ONE push chosen: a push row's "Go to" opens the page showing that row's own push, not whichever was chosen last.
static func fix_for_push(push_id: String) -> Dictionary:
	var fix := FIX_ARMS.duplicate()
	fix["push"] = push_id
	return fix


static func _push_row(rid: String, group: String, title: String, answer: Dictionary, inp: Dictionary, target: float, state: Dictionary) -> Dictionary:
	var rec: Dictionary = answer["case"]
	var fix := fix_for_push(str(rec.get("id", rid.trim_prefix("push_"))))
	if not bool(rec.get("known", false)):
		return _missing(rid, group, title, _sentence(str(rec.get("reason", "not computed"))), fix)
	if inp["arms_doc"] == null or (answer["arms"] as Array).is_empty() or (answer["arms"][0]["arm"] as Dictionary).is_empty():
		return _missing(rid, group, title, "This frame has no arm of its own (a one-piece moulded frame), so the push is worked out but what it does to an arm is not.", fix)
	var worst: int = int(answer["worst"])
	if worst < 0:
		return _missing(rid, group, title, "No strength figure is sourced for this arm's material.", fix)
	var res: Dictionary = answer["arms"][worst]["result"]
	if not bool(res.get("known", false)):
		return _missing(rid, group, title, _sentence(str(res.get("reason", "not computed"))), fix)
	var times := float(res["times"])
	var force := float(res["force_n"])
	var upper := bool(rec.get("upper_limit", false))
	var tag := _case_tag(rec, res, inp)
	var result := result_of_margin(times, target, upper)
	var value := "%s N push" % _n(force)
	var limit := "breaks at %s N" % _n(force * times) if not is_inf(times) else "no push"
	var why := str(rec.get("formula", ""))
	if str(rec["id"]) in [PushCases.LANDING, PushCases.ONE_ARM]:
		value += ", from %s cm" % _n(float(state["drop_cm"]))
		why = "Worst case from %s (%s cm); it depends on that height. %s" % [_drop_words(), _n(float(state["drop_cm"])), why]
	if str(rec.get("touch", "")) == PushCases.TOUCH_PLATE:
		value += ", bottom plate touches first"
		why += " " + str(rec.get("touch_text", ""))
	why += push_body_text(inp, answer)
	why += weave_text(answer, res)
	var rough := bool(res.get("large_move", false))
	if rough:
		why += " The arm bends past what the small-bend formula can tell, so this figure is rough."
		tag = SourceTag.ESTIMATE
	# ONE VERDICT PER PUSH (item 7e): the row carries the same first break the Arms tab's headline, its map line and the 3D panel name
	# (FirstBreak.for_answer, the one record). Where a bolted joint or a body place goes before the arm, the row is that place, at its figure.
	var fb := FirstBreak.for_answer(inp["shape_doc"], inp["materials"], JointStrength.with_motor(PushCases.context_of_build(inp["build"]), inp["build"]), answer)
	if str(fb.get("which", "")) in [FirstBreak.BODY, FirstBreak.JOINT, FirstBreak.HARDWARE] and is_finite(float(fb.get("times", NAN))):
		var arm_txt := PushCases.times_over_text(times, upper)
		times = float(fb["times"])
		result = result_of_margin(times, target, upper)
		limit = "first to break: %s" % str(fb["name"])
		why = "First to break under this push: %s, %s (the place the Arms tab, its map and the 3D frame name). The arm itself: %s. %s" % [
			str(fb["name"]), PushCases.times_over_text(times, upper), arm_txt, why]
		tag = PushCases.weakest_tag([tag, str(fb["tag"])])
		rough = false
	var row := _rated(_row(rid, group, title, result, value, limit, why, fix, tag, times), upper, rough)
	row["weave_unknown"] = answer.has("weave_both")
	return row


## The one-line reason a screen gives when an arm's weave direction is not known and so two figures are worked (item 22): shown on the
## Strength map and the Tests tab whenever the frame's source does not say which way its arms lay on the sheet.
const WEAVE_UNKNOWN_NOTE := "Weave direction not given: worst of along and 45 deg shown."


## True when any row was worked both ways because the weave direction is not given.
static func weave_unknown_rows(rows: Array) -> bool:
	return rows.any(func(r): return bool((r as Dictionary).get("weave_unknown", false)))


## The weave lines under a push (item 22): where the frame's source does not give the weave direction, both directions' arm figures,
## the worse first; and the 45-degree FIRST DAMAGE figure (0.2 % offset) as its own line, which decides nothing.
static func weave_text(answer: Dictionary, res: Dictionary) -> String:
	var out := ""
	var fd := float(res.get("first_damage_times", NAN))
	if answer.has("weave_both"):
		var parts: PackedStringArray = []
		for w in answer["weave_both"]:
			var label := "at 45 deg to the weave" if str(w["direction"]) == ArmBeam.DIR_45 else "along the weave (0/90)"
			parts.append("arm %s: %s" % [label, PushCases.times_over_text(float(w["times"]), false)])
			if str(w["direction"]) == ArmBeam.DIR_45:
				fd = float(w.get("first_damage_times", fd))
		out += " Weave direction not given by the maker, so both are shown, the worse first: %s." % "; ".join(parts)
	if is_finite(fd):
		out += " First damage at 45 deg: %s times (the resin starts to yield; not a break)." % PushCases.times_number(fd)
	return out


static func _weakest_row(answer: Dictionary, inp: Dictionary, target: float, _ctx: Dictionary) -> Dictionary:
	var title := "Weakest place along an arm"
	var rid := "weakest_place"
	if answer.is_empty():
		var lack := needs_text(inp, ["motor", "propeller", "battery"])
		return _missing(rid, GROUP_STRENGTH, title, lack if lack != "" else "Needs a complete build (motors, props, battery): its weight and thrust.", FIX_ARMS)
	var map := StrengthMap.of_answer(answer)
	if not bool(map["known"]) or (map["points"] as Array).is_empty():
		var why := _sentence(str(map.get("reason", ""))) if str(map.get("reason", "")) != "" else "No arm can be measured on this frame."
		return _missing(rid, GROUP_STRENGTH, title, why, FIX_ARMS)
	var p: Dictionary = map["points"][0]
	var rec: Dictionary = answer["case"]
	var arm_prof: Dictionary = map["arms"][int(p["arm"])]["profile"]
	var times := float(p["times"])
	if not bool(arm_prof.get("strength_known", false)):
		return _missing(rid, GROUP_STRENGTH, title, "No strength figure is sourced for this arm's material.", FIX_ARMS)
	var upper := bool(map.get("upper_limit", false))
	var res: Dictionary = answer["arms"][int(p["arm"])]["result"]
	var tag := _case_tag(rec, res, inp)
	var value := "%s, %s mm from where the arm is held" % [str(p["kind"]), _n(float(p["s_mm"]))]
	var label := str(PushCases.LABELS.get(str(rec["id"]), ""))
	return _rated(_row(rid, GROUP_STRENGTH, title, result_of_margin(times, target, upper), value, "under: %s" % label.to_lower(),
		"The place along an arm that works hardest over every push (the worst is %s). The width of material left there is %s mm. Each push's own first break, a body place or a joint included, is on that push's row." % [label.to_lower(), _n(float(p["width_mm"]))],
		FIX_ARMS, tag, times), upper, false)


static func _break_load_row(inp: Dictionary, arm_set: Dictionary, arms: Array, ctx: Dictionary, state: Dictionary) -> Dictionary:
	var title := "Breaking load at the motor"
	var rid := "break_load"
	var materials: FrameMaterials = inp["materials"]
	if bool(inp["moulded"]) or arms.is_empty():
		return _missing(rid, GROUP_STRENGTH, title, "This frame has no arm of its own (a one-piece moulded frame).", FIX_ARMS)
	if not bool(inp["tube"]) and not arm_set.is_empty() and arm_set["weakest_beam"] != null:
		var beam: ArmBeam = arm_set["weakest_beam"]
		var doc: AirframeDocument = inp["arms_doc"]
		var arm_mm := _drawn_arm_mm(doc)
		var rating := ArmStrength.rate(beam, materials, ArmStrength.default_references(materials), arm_mm)
		if not bool(rating["known"]):
			return _missing(rid, GROUP_STRENGTH, title, "No strength figure is sourced for this arm's material.", FIX_ARMS)
		var tag := SourceTag.ESTIMATE if str(rating.get("strength_tier", "")).contains("character") or str(rating.get("strength_tier", "")).contains("estimat") else SourceTag.DERIVED
		for p in doc.plates:
			if str(p.get("role", "")) == AirframeDocument.ROLE_ARM and bool(p.get(AirframeDocument.PLATE_WIDTH_ASSUMED, false)):
				tag = SourceTag.ESTIMATE
		var weaker := bool(rating.get("weaker_than_class", false))
		return _row(rid, GROUP_STRENGTH, title, LOOK if weaker else PASS, "%s N" % _n(float(rating["break_load_n"])),
			"weakest of its size class" if weaker else str(rating.get("phrase", "")),
			"A steady load at the motor that brings the arm's weakest section to the material's strength. A static load, not an impact.", FIX_ARMS, tag)
	if not bool(ctx["known"]) or needs_text(inp, ["motor", "propeller", "battery"]) != "":
		var lack := needs_text(inp, ["motor", "propeller", "battery"])
		return _missing(rid, GROUP_STRENGTH, title, lack if lack != "" else "Needs a complete build (motors, props, battery): its weight and thrust.", FIX_ARMS)
	var hover := PushCases.evaluate(PushCases.HOVER, ctx, arms, state)
	var w: int = int(hover["worst"])
	if w < 0 or not bool(hover["arms"][w]["result"].get("known", false)):
		return _missing(rid, GROUP_STRENGTH, title, "No strength figure is available for this arm.", FIX_ARMS)
	var res: Dictionary = hover["arms"][w]["result"]
	return _row(rid, GROUP_STRENGTH, title, PASS, "%s N" % _n(float(res["force_n"]) * float(res["times"])), "the tube's weakest joint or section",
		"The steady load at the motor that brings the tube arm to its limit.", FIX_ARMS, _case_tag(hover["case"], res, inp))


static func _drawn_arm_mm(doc: AirframeDocument) -> float:
	return float(FittedFrame.drawn(doc)["arm_mm"]) if doc != null else -1.0


static func _crash_row(inp: Dictionary, arm_set: Dictionary, target: float, state: Dictionary) -> Dictionary:
	var title := "Crash speed that breaks an arm"
	var rid := "crash_speed"
	var build: Build = inp["build"]
	var doc: AirframeDocument = inp["arms_doc"]
	if doc == null or bool(inp["moulded"]):
		return _missing(rid, GROUP_STRENGTH, title, "This frame has no arm of its own (a one-piece moulded frame).", FIX_ARMS)
	var lack := needs_text(inp, ["motor", "propeller", "battery"])
	if lack != "":
		return _missing(rid, GROUP_STRENGTH, title, lack, FIX_ARMS)
	var whole := build.mass_properties.total_mass_kg if build != null and build.mass_properties != null else 0.0
	if whole <= 0.0:
		return _missing(rid, GROUP_STRENGTH, title, "Needs a complete build (motors, props, battery): its weight.", FIX_ARMS)
	var tip := VibrationModel.tip_mass_kg_for(build)
	var beam: ArmBeam = arm_set["weakest_beam"] if not arm_set.is_empty() else null
	var result := CrashImpact.for_document(doc, inp["materials"], whole, tip, beam, arm_set)
	if not bool(result["known"]):
		return _missing(rid, GROUP_STRENGTH, title, _sentence(CrashImpact.phrase(result).trim_prefix("not computed: ")), FIX_ARMS)
	var v := float(result["v_break_whole_ms"])
	var drop_m := float(state["drop_cm"]) / 100.0
	var v_drop := sqrt(2.0 * CrashImpact.STANDARD_GRAVITY * drop_m)
	var margin := INF if v_drop <= 0.0 else v / v_drop
	var tag := SourceTag.ESTIMATE
	return _rated(_row(rid, GROUP_STRENGTH, title, result_of_margin(margin, target, true), "%s m/s (%s cm drop)" % [_n(v), _n(float(result["drop_whole_m"]) * 100.0)],
		"%s: %s cm (%s m/s)" % ["your drop" if PushCases.chosen.has("drop_cm") else "the app's starting drop", _n(float(state["drop_cm"])), _n(v_drop)],
		"A rough range worked out from the energy of the fall, with the whole aircraft landing on one arm, set against %s. It says roughly when an arm breaks, not that a crash is survived." % _drop_words(),
		FIX_ARMS, tag, margin), true, false)


## "the drop height you typed" only when one was typed; otherwise the app's own starting height.
static func _drop_words() -> String:
	return "the drop height you typed" if PushCases.chosen.has("drop_cm") else "the app's starting drop height"


static func _sentence(text: String) -> String:
	var t := text.trim_prefix("not computed: ").strip_edges()
	if t == "":
		return "Not computed."
	return t.substr(0, 1).to_upper() + t.substr(1) + ("" if t.ends_with(".") else ".")


static func _n(v: float) -> String:
	if is_inf(v):
		return "no limit"
	return "%.0f" % v if absf(v) >= 100.0 else "%.1f" % v


# ---- the warning pool ------------------------------------------------------

## Every warning the frame raises, as the frame tabs and the Lab list raise them, one per id.
static func _warning_pool(session: DesignSession, _catalog: PartsCatalog, inp: Dictionary, arm_set: Dictionary, serious_only: bool = true) -> Array:
	var out: Array = []
	var seen := {}
	var materials: FrameMaterials = inp["materials"]
	var build: Build = inp["build"]
	var shape_doc: AirframeDocument = inp["shape_doc"]
	var arms_doc: AirframeDocument = inp["arms_doc"]
	var lists: Array = [geometry_warnings(inp)]
	if shape_doc != null:
		lists.append(FrameWarnings.of(shape_doc, AirframeProperties.compute(shape_doc, materials), {}))
		lists.append(FrameHardware.joint_warnings(shape_doc))
	# A tube frame throws every one of these away (below), and working them out cost 200 ms on the X8's 600 mm arms.
	if arms_doc != null and not bool(inp["moulded"]) and not bool(inp["tube"]):
		var plate_only := [&"arm_has_no_centreline", &"arm_centreline_leaves_plate", &"frame_has_no_arms", &"arm_weaker_than_class"]
		for w in FrameWarnings.of(arms_doc, AirframeProperties.compute(arms_doc, materials), arm_set):
			if w.id in plate_only and not bool(inp["tube"]):
				out.append(w)
	if build != null:
		lists.append_array(build_lists(build, serious_only))
		if shape_doc != null:
			lists.append(StrapsPads.warnings(build, shape_doc))
		var airframe := AirframeModel.new()
		airframe.rebuild(build, session.tweaks, session.frame_document())
		lists.append(airframe.mount_warnings())
		lists.append(airframe.battery_fit_warnings())
		lists.append(airframe.component_fit_warnings())
		lists.append(airframe.camera_view_warnings())
		airframe.free()
	for list in lists:
		for w in list:
			out.append(w)
	var pool: Array = []
	for w in out:
		var key := str(w.id)
		if bool(inp["tube"]) and w.id in [&"arm_weaker_than_class", &"arm_has_no_centreline", &"arm_centreline_leaves_plate", &"frame_has_no_arms"]:
			continue
		if seen.has(key):
			continue
		seen[key] = true
		pool.append(w)
	return pool


## The warnings of a build that are the frame's. `serious_only` is the quick way (the build's impossible and limiting ones, which skips
## the throttle solves of the prop-unloading check, then the frame's own descriptive sources asked directly): the same ids as the full
## `Build.warnings()` (a test holds that), in about a third of the time.
static func build_lists(build: Build, serious_only: bool = true) -> Array:
	if not serious_only:
		return [build.warnings()]
	return [build.warnings(true, true), build._vibration_character(), build._tube_strength(), FramePlausibility.warnings_for(build),
		CarbonContact.warnings_for(build), VideoPlausibility.warnings_for(build), ArmCountPlausibility.warnings_for(build),
		ClassPlausibility.warnings_for(build)]


static func _pool_of(pool: Array, ids: Array) -> Array:
	var out: Array = []
	for w in pool:
		if ids.has(str(w.id)):
			out.append(w)
	return out


static func _vibration_and_checks(pool: Array, inp: Dictionary) -> Array:
	var rows: Array = []
	for c in CHECKS:
		var meta: Dictionary = META.get(str(c["id"]), {})
		# A check that does not apply to this kind of frame is not listed; one that needs a drawing a moulded frame has not says so.
		if str(c["id"]) == "tube_strength" and not bool(inp["tube"]):
			continue
		if str(c["id"]) == "arm_vs_class" and bool(inp["tube"]):
			continue
		if bool(inp["moulded"]) and MOULDED_NO_DRAWING.has(str(c["id"])):
			rows.append(_missing(str(c["id"]), str(c["group"]), str(c["title"]), "A one-piece moulded frame has no plates or arms drawn, so there is nothing to measure.", c["fix"]))
			continue
		if bool(inp["tube"]) and bool(meta.get("tube_np", false)):
			rows.append(_missing(str(c["id"]), str(c["group"]), str(c["title"]), TUBE_NOT_MODELLED, c["fix"]))
			continue
		var lack := needs_text(inp, meta.get("needs", []))
		if lack != "":
			rows.append(_missing(str(c["id"]), str(c["group"]), str(c["title"]), lack, c["fix"]))
			continue
		var found := _pool_of(pool, c["ids"])
		if bool(c.get("mode", false)):
			var vr := _vibration_row(c, found, pool, inp)
			vr["basis"] = str(meta.get("basis", BASIS_CALCULATED))
			rows.append(vr)
			continue
		# A note that only says what the frame is (a tube's safety factor, a motor-out that survives) is a value, not a problem.
		var problems: Array = []
		var notes: Array = []
		for w in found:
			(notes if (c.get("info", []) as Array).has(str(w.id)) else problems).append(w)
		var pass_value := str(c["pass_value"])
		if problems.is_empty() and not notes.is_empty():
			pass_value = (notes[0] as BuildWarning).short if (notes[0] as BuildWarning).short != "" else pass_value
		if str(c["id"]) == "arm_count" and problems.is_empty():
			pass_value = "%d arms, an even count" % arm_count_of(inp)
		var meta_now := meta.duplicate()
		meta_now["drawn"] = bool(inp["drawn"])
		if str(c["id"]) == "prop_clearance" and inp.has("prop_check") and bool((inp["prop_check"] as Dictionary).get("ok", false)):
			pass_value = PropHeight.pass_text(inp["prop_check"])
		elif str(c["id"]) == "prop_clearance" and (bool(inp["moulded"]) or bool(inp["tube"])):
			pass_value = "within the frame's declared prop size (no plates drawn to measure against)"
		var made := _from_warning(str(c["id"]), str(c["group"]), str(c["title"]), problems, c["fix"], pass_value, str(c["limit"]), c, meta_now)
		if str(c["id"]) == "prop_clearance" and inp.has("prop_check") and bool((inp["prop_check"] as Dictionary).get("ok", false)):
			made["why"] = (str(made["why"]) + " " + Tpl.user_text(PropHeight.unknown_text(inp["prop_check"]))).strip_edges()
			# A verdict that rests on the prop's height rests on estimates; a clear plan view does not.
			# (two props in one plane need no height estimate: the estimates cancel, so that strike is plain geometry)
			if str(made["result"]) != PASS and float(((inp["prop_check"] as Dictionary).get("best", {}) as Dictionary).get("u_mm", 0.0)) > 0.0:
				made["source"] = SourceTag.ESTIMATE
				made["estimate"] = true
		# Item 7d D: "can be cut" never passes beside a flagged sharp inside corner (radius 0, Kt not bounded) on the same tab: the shape cuts, but those
		# corners are the ones the body rows ask to round.
		if str(c["id"]) == "cut_ready" and problems.is_empty() and inp.get("shape_doc", null) != null:
			var n_sharp := sharp_count(inp["shape_doc"])
			if n_sharp > 0:
				made["result"] = LOOK
				made["value"] = cut_sharp_text(n_sharp)
				made["why"] = (str(made["why"]) + " " + BodyPlates.SHARP_WHY).strip_edges()
		if str(c["id"]) == "arm_count" and problems.is_empty() and arm_count_of(inp) == 0:
			made = _missing("arm_count", str(c["group"]), str(c["title"]), "No arms are drawn on this frame (it is one moulded piece), so there is no arm count to check.", c["fix"])
		rows.append(made)
	return rows


## The row of a check from the warnings it reads: PASS with none, else the WORST one decides and supplies the value, the reason and the
## tag together; the others are counted and listed (`more`, `others`). Cannot work or collide = FAIL; a rule of thumb is never red.
static func _from_warning(id: String, group: String, title: String, found: Array, fix: Dictionary, pass_value: String, limit: String, c: Dictionary = {}, meta: Dictionary = {}) -> Dictionary:
	var basis: String = str(meta.get("basis", BASIS_CALCULATED))
	var tag: String = str(meta.get("tag", SourceTag.DERIVED))
	if found.is_empty():
		var ok := _row(id, group, title, PASS, pass_value, limit, str(c.get("why", "")), fix, tag)
		ok["basis"] = basis
		return ok
	var ordered: Array = found.duplicate()
	ordered.sort_custom(func(a, b): return (a as BuildWarning).severity < (b as BuildWarning).severity)
	var worst: BuildWarning = ordered[0]
	var fails: Array = meta.get("fail", [])
	var result := LOOK
	if fails.has(str(worst.id)) or (worst.severity == BuildWarning.Severity.IMPOSSIBLE and basis != BASIS_THUMB and not bool(meta.get("no_fail", false))):
		result = FAIL
	# A rule of thumb is red only where plain geometry says it cannot work (a screw too short to reach the thread at all) AND the screw
	# is the user's own: a screw the app assumed is never the reason for a red row.
	if str(worst.id) == "thread_engagement" and float(worst.values.get("engagement_mm", 1.0)) <= 0.0 and bool(meta.get("drawn", false)):
		result = FAIL
	var margin := NAN
	var value := worst.short if worst.short != "" else worst.message
	if worst.values.has("row_text"):
		value = str(worst.values["row_text"])
	if bool(c.get("margin", false)) and worst.values.has("edge_distance_mm") and float(worst.values.get("required_mm", 0.0)) > 0.0:
		margin = float(worst.values["edge_distance_mm"]) / float(worst.values["required_mm"])
		value = "%s mm from the edge" % _n(float(worst.values["edge_distance_mm"]))
		limit = "needs %s mm" % _n(float(worst.values["required_mm"]))
	var row := _row(id, group, title, result, value, limit, str(c.get("why", "")) + " " + worst.message, fix, tag, margin)
	row["basis"] = basis
	row["more"] = ordered.size() - 1
	var others: Array = []
	for i in range(1, ordered.size()):
		others.append(Tpl.user_text(str((ordered[i] as BuildWarning).message)))
	row["others"] = others
	if str(worst.id) in ["frame_mode_not_computed", "frame_resonance_range"]:
		row["result"] = NOT_PREDICTED
		row["reason"] = worst.message
		row["estimate"] = false
	return row


## The three vibration rows read the one `frame_resonance` warning for the frequency and the others for the verdict.
## The gyro and D-term low-pass cutoffs this build runs, as the row's limit: the flight controller's own gyro cutoff (150 Hz where it states none)
## and the two fixed D-term filters of the simulated Betaflight loop (75 and 150 Hz). The same numbers the warning is worked against.
static func filter_limit_text(build: Build) -> String:
	var gyro_hz := float((build.fc.get("specs", {}) as Dictionary).get("gyro_cutoff_hz", Gyro.DEFAULT_CUTOFF_HZ))
	return "filters cut off at %.0f Hz (gyro), %.0f and %.0f Hz (D term)" % [gyro_hz, BetaflightPid.DTERM_LPF1_HZ, BetaflightPid.DTERM_LPF2_HZ]


static func _vibration_row(c: Dictionary, found: Array, pool: Array, inp: Dictionary) -> Dictionary:
	var title := str(c["title"])
	var rid := str(c["id"])
	var build: Build = inp["build"]
	if build == null:
		return _missing(rid, GROUP_VIBRATION, title, "Needs a complete build (motors and props) to know the speeds.", c["fix"])
	var blocked := _pool_of(pool, ["frame_mode_not_computed", "frame_resonance_range"])
	if not blocked.is_empty():
		return _missing(rid, GROUP_VIBRATION, title, _sentence((blocked[0] as BuildWarning).message.get_slice(":", 1) if str((blocked[0] as BuildWarning).id) == "frame_mode_not_computed" else "the arm is outside what the first-bend model covers"), c["fix"])
	var res := _pool_of(pool, ["frame_resonance"])
	if res.is_empty():
		return _missing(rid, GROUP_VIBRATION, title, "The first arm bend is not computed for this frame.", c["fix"])
	var vals: Dictionary = (res[0] as BuildWarning).values
	var hz := float(vals.get("resonance_hz", 0.0))
	var value := "arm bends at %s Hz" % _n(hz)
	var limit := str(c["limit"])
	if rid == "vib_motor":
		limit = "motors turn %s to %s Hz" % [_n(float(vals.get("hover_hz", 0.0))), _n(float(vals.get("max_hz", 0.0)))]
	elif rid == "vib_hover":
		limit = "hover turns %s Hz" % _n(float(vals.get("hover_hz", 0.0)))
	elif rid == "vib_filter":
		limit = filter_limit_text(build)
	var source := SourceTag.ESTIMATE
	if found.is_empty():
		return _row(rid, GROUP_VIBRATION, title, PASS, value, limit, str(c["why"]), c["fix"], source)
	return _row(rid, GROUP_VIBRATION, title, LOOK, value, limit, str(c["why"]) + " " + str((found[0] as BuildWarning).message), c["fix"], source)


# ---- holes inside the plate --------------------------------------------------

static func _hole_rows(inp: Dictionary, _pool: Array) -> Array:
	var doc: AirframeDocument = inp["shape_doc"]
	var h: Dictionary = HOLE_INSIDE
	var title := str(h["title"])
	var why := "A hole whose centre lies outside the plate has no material behind it, so the screw it is for holds nothing."
	if bool(inp["tube"]):
		return [_missing(str(h["id"]), GROUP_SHAPE, title, TUBE_NOT_MODELLED, FIX_SHAPE)]
	if doc == null:
		return [_missing(str(h["id"]), GROUP_SHAPE, title, "This frame has no drawing to measure.", FIX_SHAPE)]
	var worst := FrameHardware.worst_hole_any(doc)
	var mount := FrameHardware.worst_mount_hole(doc)
	if not mount.is_empty():
		mount["part"] = FrameHardware.arm_name(doc, doc.plates[int(mount["plate_index"])])
		if worst.is_empty() or float(mount["distance_mm"]) < float(worst["distance_mm"]):
			worst = mount
	if worst.is_empty():
		return [_missing(str(h["id"]), GROUP_SHAPE, title, "No bolt holes are drawn, so there is nothing to measure.", FIX_SHAPE)]
	var d := float(worst["distance_mm"])
	if d < 0.0:
		return [_row(str(h["id"]), GROUP_SHAPE, title, FAIL, "a hole centre is %s mm outside the %s" % [_n(-d), worst["part"]], "inside the outline", why, FIX_SHAPE)]
	return [_row(str(h["id"]), GROUP_SHAPE, title, PASS, "every hole centre is inside its plate (closest: %s mm in, on the %s)" % [_n(d), worst["part"]], "inside the outline", why, FIX_SHAPE)]


# ---- geometry the drawing gives (the motors where they really are) -----------

## What the drawing's own geometry says that no catalogue figure can: an odd arm count, arms that are no longer one length, props that
## hit each other or a plate drawn above the motors. Read from the real motor positions and the fitted prop's diameter.
static func geometry_warnings(inp: Dictionary) -> Array:
	var out: Array = []
	var doc: AirframeDocument = inp["shape_doc"]
	if doc == null or bool(inp["moulded"]) or bool(inp["tube"]):
		return out
	var n := arm_count_of(inp)
	if n % 2 == 1:
		out.append(BuildWarning.limiting(&"arm_count_odd", "The drawing has %d arms, an odd number: an odd count cannot balance its yaw torque, so it spins." % n, {"arm_count": n}))
	var uneven := _uneven_arms(doc, inp)
	if not uneven.is_empty():
		out.append(BuildWarning.limiting(&"arms_uneven", "The motors sit %.0f to %.0f mm from the middle of the motors, so the arms are not one length. The sim flies an even frame; an uneven one pulls to one side." % [uneven["min"], uneven["max"]], uneven))
	var build: Build = inp["build"]
	if build != null and not (inp["missing"] as Array).has("propeller"):
		var inches := float((build.propeller.get("specs", {}) as Dictionary).get("diameter_inches", 0.0))
		if inches > 0.0:
			inp["prop_check"] = PropHeight.check(doc, build)
			out.append_array(PropHeight.warnings(doc, build, true))
	return out


## Arms of different lengths: `{min, max, spread}` mm (motor to the motors' middle), or {} when they are as even as the frame was
## catalogued (a deadcat is uneven by design) or the drawing was not edited.
static func _uneven_arms(doc: AirframeDocument, inp: Dictionary) -> Dictionary:
	if not bool(inp["drawn"]) or doc.motors.size() < 2:
		return {}
	var now := _arm_spread(doc)
	var base_doc: AirframeDocument = FittedFrame.arm_document(inp["frame"])
	var was := _arm_spread(base_doc) if base_doc != null else {"spread": 0.0}
	if float(now["spread"]) > float(was["spread"]) + UNEVEN_ARM_MM:
		return now
	return {}


static func _arm_spread(doc: AirframeDocument) -> Dictionary:
	var centre := Vector2.ZERO
	for m in doc.motors:
		centre += AirframeDocument.point_of(m["position_mm"])
	centre /= maxf(1.0, float(doc.motors.size()))
	var lo := INF
	var hi := 0.0
	for m in doc.motors:
		var d := AirframeDocument.point_of(m["position_mm"]).distance_to(centre)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return {"min": lo if lo != INF else 0.0, "max": hi, "spread": hi - lo if lo != INF else 0.0}
