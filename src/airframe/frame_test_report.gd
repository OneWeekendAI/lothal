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
##   - A worst-case landing depends on a height typed in, so it never fails the frame by itself: below the target it is LOOK AT THIS,
##     and its height is said beside it.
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
const TARGET_LABEL := "Your target margin (your own number, not a standard)"

const RULES := [
	"Margin is how many times over the frame holds: what it takes to break it, divided by the push.",
	"Pass: the margin is at or above your target. Look at this: between 1 and your target. Fail: below 1, or the app says it cannot work.",
	"A worst-case landing depends on the height you typed, so it never fails by itself: below your target it is Look at this.",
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

const FIX_ARMS := {"category": "frame", "tab": "arms", "label": "Arms tab"}
const FIX_SHAPE := {"category": "frame", "tab": "shape", "label": "Shape tab"}
const FIX_HARDWARE := {"category": "frame", "tab": "hardware", "label": "Hardware tab"}
const FIX_LAYOUT := {"category": "frame", "tab": "layout", "label": "Layout tab"}
const FIX_PROP := {"category": "propeller", "tab": "sheet", "label": "Propeller sheet"}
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
	{"id": "balance", "group": GROUP_SHAPE, "title": "Centre of gravity and inertia", "ids": ["frame_cg_off_axis", "frame_is_directional"],
		"pass_value": "centred and even", "limit": "within 0.5 mm, 1.15 : 1", "fix": FIX_SHAPE,
		"why": "A frame whose weight sits off the middle, or that is much longer than wide, flies differently on each axis."},
	{"id": "screws_long_enough", "group": GROUP_SHAPE, "title": "Screws are long enough", "ids": ["thread_engagement", "screw_bottoms_out"],
		"pass_value": "thread holds, none bottoms out", "limit": "one screw diameter of thread", "fix": FIX_HARDWARE,
		"why": "A screw with too little thread strips; one that is too long bottoms out and clamps nothing."},
	{"id": "hole_edge", "group": GROUP_SHAPE, "title": "Holes keep their distance from the edge", "ids": ["hole_to_edge"],
		"pass_value": "every hole is far enough in", "limit": "1.5 screw diameters", "fix": FIX_SHAPE, "margin": true,
		"why": "A bolt hole closer to the edge than 1.5 times its screw tears out."},
	{"id": "cut_ready", "group": GROUP_SHAPE, "title": "Shape can be cut", "ids": ["cut_corner_tighter_than_bit", "cut_gap_narrower_than_bit"],
		"pass_value": "corners and gaps fit the bit", "limit": "the cutting bit", "fix": FIX_SHAPE,
		"why": "A round cutting bit cannot cut an inside corner sharper than its own radius, or a gap narrower than itself."},
	{"id": "arm_vs_class", "group": GROUP_STRENGTH, "title": "Arm is not weaker than its size class", "ids": ["arm_weaker_than_class"],
		"pass_value": "as strong as its class", "limit": "the weakest catalogue frame", "fix": FIX_ARMS,
		"why": "A ranking against the catalogue's frames of the same size, not a prediction of a crash."},
	{"id": "tube_strength", "group": GROUP_STRENGTH, "title": "Tube arm holds under its safety factor",
		"ids": ["tube_arm_strength", "tube_arm_overstress"], "info": ["tube_arm_strength"], "pass_value": "holds", "limit": "safety factor", "fix": FIX_ARMS,
		"why": "The tube arm's own stress check, from its section and joints."},
	{"id": "arm_count", "group": GROUP_SHAPE, "title": "Arm count", "ids": ["arm_count_odd"],
		"pass_value": "even arm count", "limit": "an even count", "fix": FIX_SHAPE,
		"why": "An odd arm count spins in yaw."},
	{"id": "motor_out", "group": GROUP_SHAPE, "title": "Flying with one motor lost",
		"ids": ["motor_out_cannot_hold", "motor_out_survives", "motor_out_yaw_degraded"], "info": ["motor_out_survives"],
		"pass_value": "not worked out", "limit": "holds on the rest", "fix": FIX_SHAPE,
		"why": "Whether the frame can hold and yaw on the motors that remain. A quad cannot: that describes it, it is not a mistake."},
	{"id": "vib_motor", "group": GROUP_VIBRATION, "title": "First arm bend against motor and prop speeds",
		"ids": ["frame_mode_in_motor_band", "frame_resonance_range", "frame_mode_not_computed"], "reads": ["frame_resonance"], "mode": true,
		"pass_value": "outside the speeds the motors drive", "limit": "hover to full throttle", "fix": FIX_ARMS,
		"why": "If the first bend of the arms sits inside the speeds the motors and props drive, the arms ring and the gyro gets noisy."},
	{"id": "vib_hover", "group": GROUP_VIBRATION, "title": "First arm bend against hover speed", "ids": ["hover_on_resonance"], "mode": true,
		"pass_value": "clear of hover", "limit": "15% of the hover speed", "fix": FIX_ARMS,
		"why": "Hover is where the aircraft spends its life: a harmonic parked on the arm's ring shakes the gyro the whole flight."},
	{"id": "vib_filter", "group": GROUP_VIBRATION, "title": "First arm bend against the gyro filters", "ids": ["frame_mode_below_filter"], "mode": true,
		"pass_value": "above the filters' cutoffs", "limit": "filter cutoff", "fix": FIX_ARMS,
		"why": "A low-pass filter lets everything below its cutoff through, so it cannot remove ringing at or under it."},
	{"id": "straps_pad", "group": GROUP_FIT, "title": "Battery straps and pad",
		"ids": ["no_strap_slots", "strap_slot_narrow", "strap_slot_off_pack", "pad_too_soft", "pad_passes_frame_mode"],
		"pass_value": "slots under the pack", "limit": "strap slots under the pack", "fix": FIX_HARDWARE,
		"why": "The battery is held by straps through slots in the plate; a soft pad must not pass the frame's own ring."},
	{"id": "prop_clearance", "group": GROUP_FIT, "title": "Clearances between props", "ids": ["prop_clearance", "prop_overlap", "tight_prop_clearance"],
		"pass_value": "props clear the frame and each other", "limit": "no strike", "fix": FIX_PROP,
		"why": "Props that are too big strike the frame or each other; a part close to a prop disc is a risk."},
	{"id": "camera_view", "group": GROUP_FIT, "title": "Props in the camera view",
		"ids": ["camera_obstruction", "camera_tilt_into_top_plate", "camera_wider_than_cage"], "pass_value": "clear view",
		"limit": "no prop or plate in view", "fix": FIX_CAMERA,
		"why": "A prop, arm or plate in the picture's field of view, or a camera wider than its side plates."},
	{"id": "antenna_prop", "group": GROUP_FIT, "title": "Antenna and parts in the prop path", "ids": ["component_in_prop_disc", "pack_in_prop_disc"],
		"pass_value": "nothing reaches a prop disc", "limit": "no part in a prop disc", "fix": FIX_LAYOUT,
		"why": "A part reaching into a propeller disc is struck by the prop."},
	{"id": "carbon_contact", "group": GROUP_FIT, "title": "Board touching carbon", "ids": ["carbon_contact"],
		"pass_value": "boards are kept off carbon", "limit": "standoffs, grommets or tape", "fix": FIX_HARDWARE,
		"why": "Carbon conducts: bare electronics resting on it can short."},
	{"id": "parts_fit_plate", "group": GROUP_FIT, "title": "Parts fit their plates",
		"ids": ["component_larger_than_plate", "components_overlap", "pack_wider_than_plate", "mount_attachment", "mount_pattern",
			"mount_overhang", "mount_pattern_unknown", "electronics_lump"],
		"pass_value": "every part has its place", "limit": "inside the plate, on its mount", "fix": FIX_LAYOUT,
		"why": "A part larger than its plate, two parts overlapping, or a mount pattern that does not match."},
]

## The checks the app has no figure for yet, each with the plain reason. `kept_for_good` rows are never predicted by this app.
const NOT_PREDICTED_ROWS := [
	{"id": "np_twist_throttle", "title": "One-sided throttle twisting the body", "fix": FIX_ARMS,
		"reason": "No model of the body twisting under uneven motor torque yet."},
	{"id": "np_motor_screws", "title": "Motor screws tearing out", "fix": FIX_HARDWARE,
		"reason": "No bearing strength is sourced for the plate, so no load is quoted."},
	{"id": "np_arm_bolts_crush", "title": "Arm bolts crushing the hole", "fix": FIX_HARDWARE,
		"reason": "The frame data holds no arm-to-body bolt holes, and no bearing strength."},
	{"id": "np_pull_through", "title": "Bolt pulling through the edge or snapping", "fix": FIX_HARDWARE,
		"reason": "Only the edge distance is checked; the load the bolt carries is not."},
	{"id": "np_plate_cracks", "title": "Plate cracking at slots and corners", "fix": FIX_SHAPE,
		"reason": "Slots and corners are taken out of the width, with no stress-concentration factor."},
	{"id": "np_body_bend", "title": "Body bending and twisting", "fix": FIX_SHAPE,
		"reason": "Only the arms are modelled as beams; the centre body is not."},
	{"id": "np_standoffs", "title": "Standoffs bending or stripping", "fix": FIX_HARDWARE,
		"reason": "How an impact loads the standoffs depends on the clamp geometry, which is not modelled."},
	{"id": "np_camera_cage", "title": "Camera cage folding", "fix": FIX_CAMERA,
		"reason": "The cage's width is checked; its strength is not."},
	{"id": "np_battery_strap", "title": "Battery breaking its strap", "fix": FIX_HARDWARE,
		"reason": "The slots are checked; the strap's strength under a crash load is not."},
	{"id": "np_nose_hit", "title": "Nose hit", "fix": FIX_SHAPE, "reason": "Only an arm hit and a flat landing are worked out."},
	{"id": "np_side_hit", "title": "Side hit", "fix": FIX_SHAPE, "reason": "Only a sideways push on an arm is worked out."},
	{"id": "np_prop_hit", "title": "Prop hit", "fix": FIX_PROP, "reason": "No model of a prop striking an object."},
	{"id": "np_body_vibration", "title": "Body and plate vibration", "fix": FIX_ARMS,
		"reason": "Only the arms' first bend is worked out, not the plates'."},
	{"id": "np_arm_twist_split", "title": "Arm splitting in twist", "fix": FIX_ARMS, "kept_for_good": true,
		"reason": "Needs the motor's height above the arm and a sourced shear strength; this app does not predict it."},
	{"id": "np_delamination", "title": "Carbon layers peeling apart", "fix": FIX_SHAPE, "kept_for_good": true,
		"reason": "Needs the layup and a test of the real laminate; this app does not predict it."},
	{"id": "np_screws_loosen", "title": "Screws loosening", "fix": FIX_HARDWARE, "kept_for_good": true,
		"reason": "Depends on vibration over many flights and thread locker; this app does not predict it."},
	{"id": "np_crack_growth", "title": "Small cracks growing", "fix": FIX_SHAPE, "kept_for_good": true,
		"reason": "Needs fatigue data for the laminate; this app does not predict it."},
]

## The warning ids that are about the frame beyond the ones its checks list: fit warnings of the frame with its parts.
const EXTRA_FRAME_IDS := ["prop_clearance", "prop_overlap", "camera_obstruction", "camera_tilt_into_top_plate", "camera_wider_than_cage",
	"carbon_contact", "tight_prop_clearance", "arm_weaker_than_class", "tube_arm_strength", "tube_arm_overstress"]
## The Lab-list rows whose warnings are the frame's.
const FRAME_ITEMS := [WarningRows.FRAME, WarningRows.ARMS, WarningRows.HARDWARE, WarningRows.LAYOUT, WarningRows.STRAPS]

## The checks that need the plates and arms of a drawing: a moulded frame answers them "not predicted".
const MOULDED_NO_DRAWING := ["drawing_sane", "balance", "screws_long_enough", "hole_edge", "cut_ready", "arm_vs_class", "straps_pad"]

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


## The ids some row of `CHECKS` reads.
static func covered_ids() -> Array:
	var out: Array = []
	for c in CHECKS:
		out.append_array(c["ids"])
		out.append_array(c.get("reads", []))
	return out


## The frame warning ids no check covers (empty when every one has a row). `ids` is a test seam for a planted id.
static func uncovered(ids: Array = []) -> Array:
	var covered := covered_ids()
	var out: Array = []
	for id in (ids if not ids.is_empty() else frame_warning_ids()):
		if not covered.has(str(id)):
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
static func result_of_margin(times: float, target: float, upper_limit: bool = false) -> String:
	if is_inf(times):
		return PASS
	if times >= target:
		return PASS
	if times >= 1.0 and not is_nan(times):
		return LOOK
	return LOOK if upper_limit else FAIL


static func word_of(row: Dictionary) -> String:
	var word: String = WORDS[row["result"]]
	return word + " (estimate)" if bool(row.get("estimate", false)) and row["result"] != NOT_PREDICTED else word


static func margin_text(row: Dictionary) -> String:
	if not bool(row.get("has_margin", false)):
		return "–"
	var m := float(row["margin"])
	return "no push" if is_inf(m) else "%s times" % PushCases.times_number(m)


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
	return {"frame": frame, "specs": specs, "build": session.build(catalog), "arms_doc": arms_doc, "shape_doc": shape_doc,
		"materials": ArmStrength.shared_materials(), "drawn": drawn,
		"moulded": str(specs.get("construction", AirframeDocument.CONSTRUCTION_PLATE)) == AirframeDocument.CONSTRUCTION_MOULDED,
		"tube": TubeBeam.applies(frame)}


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
		"why": why, "fix": fix, "reason": ""}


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
	var pool := _warning_pool(session, catalog, inp, arm_set, serious_only)
	pool.append_array(extra_warnings)
	rows.append_array(_vibration_and_checks(pool, inp))
	rows.append_array(_hole_rows(inp, pool))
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
	for id in PushCases.IDS:
		if id == PushCases.OWN:
			continue
		var title: String = str(PushCases.LABELS[id])
		var rid := "push_" + str(id)
		var group := GROUP_STRENGTH
		if not bool(ctx["known"]):
			rows.append(_missing(rid, group, title, "Needs a complete build (motors, props, battery): its weight and thrust.", FIX_ARMS))
			continue
		var answer := PushCases.evaluate(str(id), ctx, arms, state)
		if str(id) == str(state["case"]):
			chosen = answer
		rows.append(_push_row(rid, group, title, answer, inp, target, state))
	# The weakest place of the push you chose on the Arms tab.
	if chosen.is_empty() and bool(ctx["known"]):
		chosen = PushCases.evaluate(str(state["case"]), ctx, arms, state)
	rows.append(_weakest_row(chosen, inp, target, ctx))
	rows.append(_break_load_row(inp, arm_set, arms, ctx, state))
	rows.append(_crash_row(inp, arm_set, target, state))
	return rows


static func _push_row(rid: String, group: String, title: String, answer: Dictionary, inp: Dictionary, target: float, state: Dictionary) -> Dictionary:
	var rec: Dictionary = answer["case"]
	var fix := FIX_ARMS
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
		why = "Worst case from the drop height you typed (%s cm); it does not fail the frame by itself. %s" % [_n(float(state["drop_cm"])), why]
	if bool(res.get("large_move", false)):
		why += " The arm bends past what the small-bend formula can tell, so this figure is rough."
		tag = SourceTag.ESTIMATE
	return _rated(_row(rid, group, title, result, value, limit, why, fix, tag, times), upper, bool(res.get("large_move", false)))


static func _weakest_row(answer: Dictionary, inp: Dictionary, target: float, _ctx: Dictionary) -> Dictionary:
	var title := "Weakest place along an arm"
	var rid := "weakest_place"
	if answer.is_empty():
		return _missing(rid, GROUP_STRENGTH, title, "Needs a complete build (motors, props, battery): its weight and thrust.", FIX_ARMS)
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
	var value := "%s, %s mm from the grip" % [str(p["kind"]), _n(float(p["s_mm"]))]
	var label := str(PushCases.LABELS.get(str(rec["id"]), ""))
	return _rated(_row(rid, GROUP_STRENGTH, title, result_of_margin(times, target, upper), value, "under: %s" % label.to_lower(),
		"The place that works hardest under the push you chose on the Arms tab (%s). The width of material left there is %s mm." % [label.to_lower(), _n(float(p["width_mm"]))],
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
	if not bool(ctx["known"]):
		return _missing(rid, GROUP_STRENGTH, title, "Needs a complete build (motors, props, battery): its weight and thrust.", FIX_ARMS)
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
		"your drop: %s cm (%s m/s)" % [_n(float(state["drop_cm"])), _n(v_drop)],
		"A bracket from energy conservation with the whole aircraft on one arm, set against the drop height you typed. It says roughly when an arm breaks, not that a crash is survived.",
		FIX_ARMS, tag, margin), true, false)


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
	var lists: Array = []
	if shape_doc != null:
		lists.append(FrameWarnings.of(shape_doc, AirframeProperties.compute(shape_doc, materials), {}))
		lists.append(FrameHardware.joint_warnings(shape_doc))
	if arms_doc != null and not bool(inp["moulded"]):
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
	return [build.warnings(true), build._vibration_character(), build._tube_strength(), FramePlausibility.warnings_for(build),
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
		# A check that does not apply to this kind of frame is not listed; one that needs a drawing a moulded frame has not says so.
		if str(c["id"]) == "tube_strength" and not bool(inp["tube"]):
			continue
		if str(c["id"]) == "arm_vs_class" and bool(inp["tube"]):
			continue
		if bool(inp["moulded"]) and MOULDED_NO_DRAWING.has(str(c["id"])):
			rows.append(_missing(str(c["id"]), str(c["group"]), str(c["title"]), "A one-piece moulded frame has no plates or arms drawn, so there is nothing to measure.", c["fix"]))
			continue
		var found := _pool_of(pool, c["ids"])
		if bool(c.get("mode", false)):
			rows.append(_vibration_row(c, found, pool, inp))
			continue
		# A note that only says what the frame is (a tube's safety factor, a motor-out that survives) is a value, not a problem.
		var problems: Array = []
		var notes: Array = []
		for w in found:
			(notes if (c.get("info", []) as Array).has(str(w.id)) else problems).append(w)
		var pass_value := str(c["pass_value"])
		if problems.is_empty() and not notes.is_empty():
			pass_value = (notes[0] as BuildWarning).short if (notes[0] as BuildWarning).short != "" else pass_value
		found = problems
		var row := _from_warning(str(c["id"]), str(c["group"]), str(c["title"]), found, c["fix"], pass_value, str(c["limit"]), bool(c.get("margin", false)))
		row["why"] = Tpl.user_text(str(c["why"]) if found.is_empty() else str(c["why"]) + " " + str((found[0] as BuildWarning).message))
		rows.append(row)
	return rows


## The row of a check from the warnings it reads: PASS with none, else the worst one decides (cannot work = FAIL, otherwise LOOK).
static func _from_warning(id: String, group: String, title: String, found: Array, fix: Dictionary, pass_value: String, limit: String, with_margin: bool = false) -> Dictionary:
	if found.is_empty():
		return _row(id, group, title, PASS, pass_value, limit, "", fix, SourceTag.DERIVED)
	var worst: BuildWarning = found[0]
	for w in found:
		if (w as BuildWarning).severity < worst.severity:
			worst = w
	var result := FAIL if worst.severity == BuildWarning.Severity.IMPOSSIBLE else LOOK
	var margin := NAN
	var value := worst.short if worst.short != "" else worst.message
	if with_margin and worst.values.has("edge_distance_mm") and float(worst.values.get("required_mm", 0.0)) > 0.0:
		margin = float(worst.values["edge_distance_mm"]) / float(worst.values["required_mm"])
		if margin < 1.0:
			result = FAIL
		value = "%s mm from the edge" % _n(float(worst.values["edge_distance_mm"]))
		limit = "needs %s mm" % _n(float(worst.values["required_mm"]))
	var row := _row(id, group, title, result, value, limit, worst.message, fix, SourceTag.DERIVED, margin)
	if str(worst.id) in ["frame_mode_not_computed", "frame_resonance_range"]:
		row["result"] = NOT_PREDICTED
		row["reason"] = worst.message
		row["estimate"] = false
	return row


## The three vibration rows read the one `frame_resonance` warning for the frequency and the others for the verdict.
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
	if doc == null:
		return [_missing(str(h["id"]), GROUP_SHAPE, title, "This frame has no drawing to measure.", FIX_SHAPE)]
	var worst := {}
	for w in [FrameHardware.worst_edge_hole(doc), FrameHardware.worst_mount_hole(doc)]:
		if not w.is_empty() and (worst.is_empty() or float(w["distance_mm"]) < float(worst["distance_mm"])):
			worst = w
	if worst.is_empty():
		return [_missing(str(h["id"]), GROUP_SHAPE, title, "No bolt holes are drawn, so there is nothing to measure.", FIX_SHAPE)]
	var d := float(worst["distance_mm"])
	if d < 0.0:
		return [_row(str(h["id"]), GROUP_SHAPE, title, FAIL, "a hole centre is %s mm outside" % _n(-d), "inside the outline", why, FIX_SHAPE)]
	return [_row(str(h["id"]), GROUP_SHAPE, title, PASS, "every hole centre is inside", "inside the outline", why, FIX_SHAPE)]
