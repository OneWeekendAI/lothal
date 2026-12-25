class_name PushCases
extends RefCounted
## The ways a frame is pushed, and what each does to every distinct arm (frame work item 3). No UI here.
##
## One function per case returns a RECORD: `{id, label, known, reason, forces, direction, where, formula, inputs, assumptions,
## tag, warnings, torque_nm}`. `forces` has one force in newtons for each arm model handed in (the cases that depend on how stiff an
## arm is, the two landings, give each arm its own). `inputs` lists every number the case used, each with its plain label, its unit
## and where it came from. `formula` is the case in plain words. A case that cannot be worked out says so in `reason` ("not computed:
## ...") and has no force: never a zero that reads as "gentle".
##
## `apply` then puts a force on an arm and answers, per arm: the bending moment, the highest stress and where, how far the motor end
## moves, and how many times over the arm holds (its breaking load divided by the force: so a push of exactly `ArmStrength`'s breaking
## load is 1.0 times, by construction, since both read the same weakest section).
##
## ## The arms
##
## `plate_arms` and `tube_arm` turn what the Arms tab already measures into arm models. A plate arm is the beam `ArmStrength.arm_set`
## measured (the same beams, so the weakest arm and the names agree with every other figure on the tab); a tube arm is `TubeBeam`'s.
## Sideways bending uses the section's OTHER second moment: for a plate, t * integral of y^2 dy over the material left after slots and
## holes (`ArmProfile.side_section_flat`), exactly as vertical bending uses the net width; for a round tube it is the same figure.
## A moulded frame has no arm beam at all: its forces are worked out and the arm figures say "not computed".
##
## ## What stays out
##
## Crash SPEED is `CrashImpact`'s and is not repeated. Strength is the material's tensile (pulling) figure (materials.json), characteristic, as
## everywhere else on the tab. materials.json also holds bending strengths for carbon twill, but from other products (an estimate for
## this frame) and they are higher than the pulling figure, so the tab keeps the lower one: this item does not change which strength
## is used. No stress concentration at slot ends.
##
## ## The motor torque case
##
## A motor's torque reaction acts about its own vertical shaft. At the tip of a level arm that is a MOMENT about the vertical axis, so
## it bends the arm SIDEWAYS, the same moment at every section along the arm; it does not twist the arm along its length. It is
## added to the sideways push's moment F (L - s) (the worse sign is taken, so the two magnitudes add). Twisting along the arm needs a
## sideways push acting ABOVE the arm; the build holds no height for the motor above the arm, so it is not worked out.

const GRAVITY := CrashImpact.STANDARD_GRAVITY

const HOVER := "hover"
const FULL := "full"
const PULL := "pull"
const LANDING := "landing"
const ONE_ARM := "one_arm"
const TWIST := "twist"
const OWN := "own"
const ONE_SIDED := "one_sided"
const TWO_ARM := "two_arm"
const IDS := [HOVER, FULL, ONE_SIDED, PULL, LANDING, TWO_ARM, ONE_ARM, TWIST, OWN]
const LABELS := {
	HOVER: "Hovering", FULL: "Full throttle", ONE_SIDED: "One side at full throttle", PULL: "Hard turn or pull-out", LANDING: "Flat landing",
	TWO_ARM: "Two arms hit first", ONE_ARM: "One arm hits first", TWIST: "Motor torque and side push", OWN: "Your own push"}

## The sides an aircraft can be split along for the one-sided throttle and the two-arm landing (looking from above, front is forward).
const SIDES := ["left", "right", "front", "back"]
## An arm counts as on a side when its tip leans that way by more than this share of its distance from the middle of the frame.
const SIDE_LEAN := 0.1
## Cases that put a twisting load on an arm that this build cannot work out: each says so, whenever it is shown.
const TWISTING := [ONE_SIDED, TWIST]

const UP := "up"
const DOWN := "down"
const SIDE := "side"
const DIRECTIONS := [UP, DOWN, SIDE]

## Said beside the answer of both landing cases: the force is the most it could be, not a prediction.
## Said under a landing or a one-arm hit when the aircraft is drawn on landing legs: the legs have no published strength or stiffness (the
## class model's gear is weighed inside the frame), so they are not worked into this answer, and they are what touches first.
const GEAR_NOTE := "This aircraft has landing legs. If the legs touch first, the arms are not what takes this landing, and the figure below (the arms alone) does not describe it. The legs' own strength is not known, so it is not included."
const WORST_CASE_PLATE := "Worst case: hard ground and rigid plates. The bottom plate stops the body and each arm end bends its arm through the gap; give in the props, battery and plates would soak up some, so the real push is smaller."
const WORST_CASE_NOTE := "Worst case: hard ground, and the arms take all of it. The body, battery and motors would soak up some in a real landing, so the real push is smaller."

## The largest force a typed field accepts, N. Far above any arm's breaking load (a few hundred N; the strongest tube here breaks at
## about 3000 N), so it never silently changes an answer; it is said beside the field and in "How this is worked out".
const FORCE_CAP_N := 1000000.0
## Beyond this share of the free length the tip has moved too far for the small-bend beam formula (see `apply`).
const SMALL_BEND_LIMIT := 0.1
## The most height above the arm a typed own push takes, mm.
const MAX_HEIGHT_MM := 500.0

const NOT_BUILD := "not computed: needs a complete build (its weight and thrust)"

## What the Arms tab remembers between visits: the case chosen and every input typed. Static, so it outlives the page.
static var chosen := {}


static func default_inputs() -> Dictionary:
	return {"case": FULL, "drop_cm": 50.0, "travel_mm": 0.0, "pull_g": 0.0, "side_n": 0.0, "own_n": 10.0, "own_dir": UP, "own_all": false,
		"own_from_tip_mm": 0.0, "own_height_mm": 0.0, "one_side": "left", "pair_side": "front"}


static func remembered() -> Dictionary:
	var out := default_inputs()
	for key in chosen:
		out[key] = chosen[key]
	return out


static func remember(key: String, value: Variant) -> void:
	chosen[key] = value
	if store.is_valid() and SAVED_KEYS.has(key):
		store.call(saved())


## The choices that ride the project file (the case, its typed numbers, the scale of the map), and the hook that writes them: the open
## project's session binds it (`bind_store`), so a reopened project comes back showing the case and numbers it was left on.
const SAVED_KEYS := ["case", "drop_cm", "travel_mm", "pull_g", "side_n", "own_n", "own_dir", "own_all", "map_scale", "own_from_tip_mm", "own_height_mm", "one_side", "pair_side"]
static var store := Callable()


static func saved() -> Dictionary:
	var out := {}
	for key in SAVED_KEYS:
		if chosen.has(key):
			out[key] = chosen[key]
	return out


## Takes choices read from a file back, each one checked (an unknown case, a text where a number goes, a number past its box's range is
## dropped, so a hand-edited or older file cannot break the block). Starts from nothing chosen.
static func restore(data: Dictionary) -> void:
	chosen = {}
	for key in data:
		var value: Variant = data[key]
		match str(key):
			"case":
				if value is String and IDS.has(value):
					chosen["case"] = value
			"own_dir":
				if value is String and DIRECTIONS.has(value):
					chosen["own_dir"] = value
			"one_side", "pair_side":
				if value is String and SIDES.has(value):
					chosen[str(key)] = value
			"own_from_tip_mm":
				if (value is float or value is int) and is_finite(float(value)):
					chosen["own_from_tip_mm"] = clampf(float(value), 0.0, 2000.0)
			"own_height_mm":
				if (value is float or value is int) and is_finite(float(value)):
					chosen["own_height_mm"] = clampf(float(value), 0.0, MAX_HEIGHT_MM)
			"own_all":
				if value is bool:
					chosen["own_all"] = value
			"map_scale":
				if value is String and (value == "places" or value == "limit"):
					chosen["map_scale"] = value
			"drop_cm", "travel_mm", "pull_g", "side_n", "own_n":
				if (value is float or value is int) and is_finite(float(value)):
					var limit := 500.0 if key == "drop_cm" else 100.0 if key == "travel_mm" else 60.0 if key == "pull_g" else FORCE_CAP_N
					chosen[str(key)] = clampf(float(value), 0.0, limit)


## Binds the writer of the open project (the Design Space's session, not any session built for a figure) and loads what it holds.
static func bind_store(writer: Callable, data: Dictionary) -> void:
	store = Callable()
	restore(data)
	store = writer


static func forget() -> void:
	chosen = {}


## Which inputs a case asks for, as `[{key, label, unit, min, max, step}]`.
static func inputs_of(id: String) -> Array:
	match id:
		LANDING, ONE_ARM, TWO_ARM:
			var rows: Array = [{"key": "drop_cm", "label": "Drop height", "unit": "cm", "min": 0.0, "max": 500.0, "step": 1.0}]
			rows.append({"key": "travel_mm", "label": "Landing part's travel (0 = none)", "unit": "mm", "min": 0.0, "max": 100.0, "step": 1.0})
			return rows
		PULL:
			return [{"key": "pull_g", "label": "Pull (0 = as hard as the motors can)", "unit": "g", "min": 0.0, "max": 60.0, "step": 0.5}]
		TWIST:
			return [{"key": "side_n", "label": "Sideways push (0 = its weight share)", "unit": "N", "min": 0.0, "max": FORCE_CAP_N, "step": 0.01}]
		OWN:
			return [{"key": "own_n", "label": "Force", "unit": "N", "min": 0.0, "max": FORCE_CAP_N, "step": 0.01},
				{"key": "own_from_tip_mm", "label": "Push point, in from the motor end", "unit": "mm", "min": 0.0, "max": 2000.0, "step": 1.0},
				{"key": "own_height_mm", "label": "Height above the arm (used by a sideways push: it sets the twisting)", "unit": "mm", "min": 0.0, "max": MAX_HEIGHT_MM, "step": 0.5}]
	return []


# ---------------------------------------------------------------------------
# What the build gives
# ---------------------------------------------------------------------------

## The numbers a build supplies: `{known, reason, mass_kg, weight_n, arms, motors_per_arm, peak_total_n, peak_per_arm_n, twr,
## torque_nm}`. `torque_nm` is the NET motor torque reaction on one arm at full throttle: each motor's own torque (`torque_each_nm`) with the sign of
## the way it turns (`MotorLayout.spin_map`; a coaxial pair's lower rotor turns the other way, as `spin_map` has it), added up. A pair
## at the same speed therefore cancels to 0. (The flight model lumps a pair into one thruster and adds the reactions
## (`Build.lumped_k_q`); that is its yaw model, not how the arm is loaded.)
static func context_of_build(build: Build) -> Dictionary:
	var out := {"known": false, "reason": NOT_BUILD, "mass_kg": 0.0, "weight_n": 0.0, "arms": 0, "motors_per_arm": 1,
		"peak_total_n": 0.0, "peak_per_arm_n": 0.0, "twr": 0.0, "torque_nm": 0.0, "torque_each_nm": 0.0, "prop_height_mm": -1.0}
	if build == null or not build.absent.is_empty() or build.mass_properties == null:
		return out
	var count := maxi(build.geometry.count, 1)
	var peak := float(build.peak_thrust()["thrust_n"])
	var weight := build.weight_n()
	if peak <= 0.0 or weight <= 0.0:
		return out
	out["known"] = true
	out["reason"] = ""
	out["gear"] = SwapLook.class_draws(build.class_id, "gear")
	out["mass_kg"] = build.mass_properties.total_mass_kg
	out["weight_n"] = weight
	out["arms"] = count
	out["motors_per_arm"] = build.motors_per_arm()
	out["peak_total_n"] = peak
	out["peak_per_arm_n"] = peak / float(count)
	out["twr"] = peak / weight
	# Where a side force on the prop acts, above the arm's centre line: the middle of the prop's height band (`PropHeight`, an estimate:
	# the motor's boss, bell and adapter are the app's own figures).
	var heights := PropHeight.figures(build)
	out["prop_height_mm"] = float(heights["mount"]) + 0.5 * float(heights["stack"])
	# What stops with each arm end when the body touches first (BodyPlates.landing_contact): one motor and its prop.
	out["tip_mass_kg"] = VibrationModel.tip_mass_kg_for(build) * float(build.motors_per_arm())
	var lumped_kt := build.lumped_k_t()
	if lumped_kt > 0.0:
		var each := float(out["peak_per_arm_n"]) * build.k_q / lumped_kt
		out["torque_each_nm"] = each
		var spins := MotorLayout.spin_map(build.config, build.geometry)
		var turn := 1.0 if float(spins.get(build.geometry.names[0], 1.0)) >= 0.0 else -1.0
		var net := 0.0
		for _level in int(out["motors_per_arm"]):
			net += turn * each
			turn = -turn
		out["torque_nm"] = absf(net)
	return out


## A context from plain numbers, for callers and tests that have no build.
## `torque_nm` is the net torque on one arm; `torque_each_nm` one motor's (-1 = the same as the net, a single motor).
static func context_of(mass_kg: float, arms: int, peak_total_n: float, torque_nm: float = 0.0, motors_per_arm: int = 1, torque_each_nm: float = -1.0, prop_height_mm: float = -1.0) -> Dictionary:
	var weight := mass_kg * GRAVITY
	return {"known": mass_kg > 0.0 and arms > 0, "reason": "" if mass_kg > 0.0 and arms > 0 else NOT_BUILD,
		"mass_kg": mass_kg, "weight_n": weight, "arms": arms, "motors_per_arm": motors_per_arm,
		"peak_total_n": peak_total_n, "peak_per_arm_n": peak_total_n / float(maxi(arms, 1)),
		"twr": peak_total_n / weight if weight > 0.0 else 0.0, "torque_nm": torque_nm,
		"torque_each_nm": torque_nm if torque_each_nm < 0.0 else torque_each_nm, "prop_height_mm": prop_height_mm}


# ---------------------------------------------------------------------------
# The cases
# ---------------------------------------------------------------------------

static func _record(id: String, direction: String, where: String, formula: String, tag: String) -> Dictionary:
	return {"id": id, "label": LABELS.get(id, id), "known": true, "reason": "", "forces": [], "direction": direction, "where": where,
		"formula": formula, "inputs": [], "assumptions": [], "tag": tag, "warnings": [], "torque_nm": 0.0, "upper_limit": false, "worst_case": "", "height_mm": 0.0}


static func _input(label: String, value: float, unit: String, source: String) -> Dictionary:
	return {"label": label, "value": value, "unit": unit, "source": source}


static func _fail(rec: Dictionary, reason: String) -> Dictionary:
	rec["known"] = false
	rec["reason"] = reason
	rec["forces"] = []
	return rec


static func _same(rec: Dictionary, arms: Array, force_n: float) -> Dictionary:
	var forces: Array = []
	for _a in arms:
		forces.append(force_n)
	rec["forces"] = forces
	return rec


## a. Hovering: the aircraft's weight shared by its arms.
static func hover(ctx: Dictionary, arms: Array) -> Dictionary:
	var rec := _record(HOVER, UP, "at the motor end of every arm",
		"Weight of the whole aircraft, divided by the number of arms. Each arm lifts its share.", SourceTag.DERIVED)
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	rec["inputs"] = [_input("Aircraft weight", float(ctx["weight_n"]), "N", "from the build's mass"),
		_input("Arms", float(ctx["arms"]), "", "from the frame")]
	rec["assumptions"] = ["The arm's own weight and the motor's weight are not taken off the load: that over-states it a little, the safe way round."]
	return _same(rec, arms, float(ctx["weight_n"]) / float(ctx["arms"]))


## b. Full throttle: this build's real peak thrust on each arm, every motor on the arm counted (a coaxial pair is two).
static func full_throttle(ctx: Dictionary, arms: Array) -> Dictionary:
	var rec := _record(FULL, UP, "at the motor end of every arm",
		"The most thrust this build can make (its motors, prop and pack, with the pack sagging), divided by its arms. A coaxial pair counts both motors.",
		SourceTag.DERIVED)
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	rec["inputs"] = [_input("Peak thrust, whole aircraft", float(ctx["peak_total_n"]), "N", "from the build"),
		_input("Arms", float(ctx["arms"]), "", "from the frame"), _input("Motors on each arm", float(ctx["motors_per_arm"]), "", "from the frame")]
	rec["assumptions"] = ["The arm's own weight and the motor's weight are not taken off the load: that over-states it a little, the safe way round."]
	return _same(rec, arms, float(ctx["peak_per_arm_n"]))


## c. Hard turn or pull-out: the aircraft is pulled at `pull_g` times its weight (0 = as hard as its own thrust allows, the app's own
## limit: thrust available over weight). Asking for more than the thrust allows is warned, never refused.
static func pull_out(ctx: Dictionary, arms: Array, pull_g: float = 0.0) -> Dictionary:
	var rec := _record(PULL, UP, "at the motor end of every arm",
		"The most the thrust can pull the aircraft is its peak thrust divided by its weight. Pulling n times the weight puts n times each arm's share of the weight on it.",
		SourceTag.DERIVED)
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var limit := float(ctx["twr"])
	var n := limit if pull_g <= 0.0 else pull_g
	rec["inputs"] = [_input("Most the motors can pull", limit, "g", "thrust over weight, from the build"),
		_input("Pull used", n, "g", "the limit" if pull_g <= 0.0 else "your input"), _input("Aircraft weight", float(ctx["weight_n"]), "N", "from the build's mass")]
	rec["assumptions"] = ["The load is shared evenly; a real turn loads the outside arms more.",
		"At the limit this equals full throttle: no arm can be asked for more than its motors give."]
	if n > limit * (1.0 + 1.0e-9):
		rec["warnings"] = ["This build's motors cannot pull %.1f g (most they can: %.1f g); shown as asked." % [n, limit]]
	return _same(rec, arms, n * float(ctx["weight_n"]) / float(ctx["arms"]))


## The most a mass `mass_kg` pushes on a spring of stiffness `k` (N/m) when dropped `drop_m` onto it, with `travel_m` of a landing part
## that gives at one steady force. Energy: m g (h + travel + F/k) = F travel + F^2 / (2 k), solved for F. At no drop it rests: its
## weight. With no travel this is F = m g + sqrt((m g)^2 + 2 k m g h), the textbook impact result (gravity's work while the spring
## deflects is kept). (`CrashImpact` neglects that work, and finds a speed, not a force.)
static func impact_force_n(mass_kg: float, k_n_per_m: float, drop_m: float, travel_m: float = 0.0) -> float:
	var mg := mass_kg * GRAVITY
	if mass_kg <= 0.0 or k_n_per_m <= 0.0:
		return 0.0
	if drop_m <= 0.0:
		return mg
	var b := k_n_per_m * travel_m - mg
	return -b + sqrt(b * b + 2.0 * k_n_per_m * mg * (drop_m + travel_m))


## The stiffness of all the arms in parallel, N/m: each measured arm counts as many times as it occurs, and any the frame has beyond
## the measured ones at the mean of those.
static func total_stiffness(arms: Array, arm_total: int) -> float:
	var k := 0.0
	var n := 0
	for a in arms:
		if float(a.get("k_up", 0.0)) > 0.0:
			k += float(a["k_up"]) * float(a["count"])
			n += int(a["count"])
	if n == 0:
		return 0.0
	return k + k / float(n) * float(maxi(arm_total - n, 0))


## d. Flat landing. WHAT TOUCHES FIRST, from the drawn heights (`body_gap_mm` on the arm models, `BodyPlates.landing_gap_mm`), sets every load
## of this push: the arms, their joints and motor screws, and the body all read these forces.
##   - arm tips first (no gap): every arm meets the ground together and the aircraft stops through all of them; each arm's share of the
##     total in proportion to its stiffness.
##   - bottom plate first (gap g > 0): THE CONTACT MODEL. Rigid body plates and ground: the bottom plate stops the centre body where it touches,
##     a contact spread under the plate that bends nothing modelled here. Each arm end (motor and prop, `tip_mass_kg` from the build) keeps
##     falling and bends its arm down as its own mass on its own spring (`impact_force_n(m_tip, k, h)`), until the arm has bent through the
##     gap: its end is then on the ground too, so no arm is bent harder than k x g; the rest of that end's fall goes straight into the ground
##     through the motor, not into the arm (`body_first_force_n`). The arm end's force is the ground's push on the arm turned round: the arm
##     pushes DOWN on its end, the body holds it UP at the root. With no tip mass known this is not computed.
static func flat_landing(ctx: Dictionary, arms: Array, drop_cm: float, travel_mm: float = 0.0) -> Dictionary:
	var rec := _record(LANDING, UP, "at the motor end of every arm",
		"The aircraft's fall energy (weight x drop height) is taken up by the arms bending like springs, as stiff as each arm is. The harder the arms, the harder the hit.",
		SourceTag.ESTIMATE)
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE_NOTE
	if bool(ctx.get("gear", false)):
		rec["warnings"] = [GEAR_NOTE]
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var k_total := total_stiffness(arms, int(ctx["arms"]))
	if k_total <= 0.0:
		return _fail(rec, "not computed: the arms' stiffness could not be worked out (no arm beam on this frame)")
	rec["drop_m"] = drop_cm * 0.01
	rec["travel_m"] = travel_mm * 0.001
	rec["tip_mass_kg"] = float(ctx.get("tip_mass_kg", 0.0))
	var gap := 0.0
	var assumed := false
	for a in arms:
		gap = maxf(gap, float(a.get("body_gap_mm", 0.0)))
		assumed = assumed or bool(a.get("heights_assumed", false))
	# Generated heights (no drawing, none published): what touches first is not known, so the arm tips are taken, the worst case for the
	# arms; the body is not calculated for this push (BodyPlates.landing_contact says why).
	if assumed:
		gap = 0.0
	rec["body_gap_mm"] = gap
	rec["heights_assumed"] = assumed
	if gap > 0.0:
		return _body_first(rec, ctx, arms, gap, drop_cm, travel_mm)
	rec["touch"] = TOUCH_TIPS
	rec["touch_text"] = "Touches first: not known (this frame's plate heights are generated, not drawn or published); the arm tips are taken, the worst case for the arms." if assumed else "Touches first: arm tips (the bottom plate's underside is not below the arms')."
	var total := impact_force_n(float(ctx["mass_kg"]), k_total, drop_cm * 0.01, travel_mm * 0.001)
	var forces: Array = []
	for a in arms:
		forces.append(total * float(a.get("k_up", 0.0)) / k_total)
	rec["forces"] = forces
	rec["slowing_mps2"] = total / float(ctx["mass_kg"])
	rec["inputs"] = [_input("Drop height", drop_cm, "cm", "your input"), _input("Landing part's travel", travel_mm, "mm", "your input"),
		_input("Aircraft mass", float(ctx["mass_kg"]), "kg", "from the build"), _input("All arms' stiffness", k_total, "N/m", "from each arm's bending"),
		_input("Total push on the ground", total, "N", "worked out")]
	rec["assumptions"] = ["The arm tips touch first (the drawing's bottom plate is not below the arms). All the stopping is done by the arms and the landing part: a rigid centre body and ground, no prop or battery give, no damping. This is a rough upper estimate of the force.",
		"A landing part with travel is taken to give at one steady force over that travel.",
		"Dropped from exactly 0 cm the aircraft just rests: its weight."]
	return rec


const TOUCH_PLATE := "bottom plate"
const TOUCH_TIPS := "arm tips"


## The push on one arm's end when the body touches first (`flat_landing`): `{f, free, capped}`, N. `free` is the arm end's own mass on the
## arm's spring, dropped `drop_m`; `f` is that, but no more than the arm bent through the gap, k x gap.
static func body_first_force_n(tip_mass_kg: float, k_n_per_m: float, drop_m: float, travel_m: float, gap_mm: float) -> Dictionary:
	var free := impact_force_n(tip_mass_kg, k_n_per_m, drop_m, travel_m)
	var cap := k_n_per_m * gap_mm * 1.0e-3
	return {"f": minf(free, cap), "free": free, "capped": free > cap}


static func _body_first(rec: Dictionary, ctx: Dictionary, arms: Array, gap: float, drop_cm: float, travel_mm: float) -> Dictionary:
	var m_tip := float(ctx.get("tip_mass_kg", 0.0))
	rec["touch"] = TOUCH_PLATE
	rec["worst_case"] = WORST_CASE_PLATE
	rec["direction"] = DOWN
	rec["where"] = "at the motor end of every arm, after the bottom plate has touched"
	if m_tip <= 0.0:
		rec["touch_text"] = "Touches first: bottom plate, %s mm below the arms." % _mm1(gap)
		return _fail(rec, "not computed: the bottom plate touches first (%s mm below the arms) and the mass at each arm end is not known" % _mm1(gap))
	var forces: Array = []
	var capped := false
	var free_max := 0.0
	var f_max := 0.0
	for a in arms:
		var r := body_first_force_n(m_tip, float(a.get("k_up", 0.0)), drop_cm * 0.01, travel_mm * 0.001, gap)
		forces.append(float(r["f"]))
		capped = capped or bool(r["capped"])
		free_max = maxf(free_max, float(r["free"]))
		f_max = maxf(f_max, float(r["f"]))
	rec["forces"] = forces
	# What slows each motor and prop: its own arm's push (the body has stopped), not the whole aircraft's.
	rec["slowing_mps2"] = f_max / m_tip
	rec["formula"] = "The bottom plate touches the ground first and stops the body. Each motor end keeps falling and bends its arm down like a spring, until the arm has bent through the gap and its end reaches the ground too."
	rec["touch_text"] = "Touches first: bottom plate, %s mm below the arms. The body stops there; each arm end (%s g of motor and prop) bends its arm down, %s N at the end%s." % [
		_mm1(gap), _mm1(m_tip * 1000.0), str(roundi(f_max)), ", as far as the %s mm gap: the arm ends then reach the ground too" % _mm1(gap) if capped else ""]
	var k_first := float(arms[0].get("k_up", 0.0)) if not arms.is_empty() else 0.0
	rec["split"] = {"gap_mm": gap, "tip_mass_kg": m_tip, "free_n": free_max, "cap_n": k_first * gap * 1.0e-3, "f_n": f_max, "capped": capped,
		"body_mass_kg": maxf(float(ctx["mass_kg"]) - m_tip * float(ctx.get("arms", arms.size())), 0.0)}
	rec["inputs"] = [_input("Drop height", drop_cm, "cm", "your input"), _input("Landing part's travel", travel_mm, "mm", "your input"),
		_input("Bottom plate below the arms", gap, "mm", "from the drawing's heights"), _input("Mass at each arm end", m_tip, "kg", "from the build (motor and prop)"),
		_input("Arm end alone on its arm", free_max, "N", "worked out"), _input("Arm bent through the gap (k x gap)", k_first * gap * 1.0e-3, "N", "worked out"),
		_input("Push at each arm end", f_max, "N", "worked out: the smaller")]
	rec["assumptions"] = ["The bottom plate touches first (it is drawn %s mm below the arms). Rigid plates and ground: the bottom plate stops the body where it touches; that push is spread under the plate and bends nothing modelled here." % _mm1(gap),
		"Each arm end (its motor and prop) keeps falling and bends its arm as its own mass on its own spring; once bent through the gap its end is on the ground too, and the rest of its fall goes through the motor into the ground, not into the arm.",
		"No prop, battery or plate give, no damping: a rough upper estimate of the force."]
	return rec


static func _mm1(v: float) -> String:
	return str(snappedf(v, 0.1)).trim_suffix(".0")


## e. One arm hits first: the same drop, the whole aircraft's fall energy through that one arm's tip.
static func one_arm_first(ctx: Dictionary, arms: Array, drop_cm: float, travel_mm: float = 0.0) -> Dictionary:
	var rec := _record(ONE_ARM, UP, "at the motor end of the arm that hits",
		"The same drop, but only one arm touches first, so all of the fall energy goes into bending that one arm.", SourceTag.ESTIMATE)
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE_NOTE
	if bool(ctx.get("gear", false)):
		rec["warnings"] = [GEAR_NOTE]
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var forces: Array = []
	for a in arms:
		forces.append(impact_force_n(float(ctx["mass_kg"]), float(a.get("k_up", 0.0)), drop_cm * 0.01, travel_mm * 0.001))
	rec["forces"] = forces
	var stiff := false
	for a in arms:
		stiff = stiff or float(a.get("k_up", 0.0)) > 0.0
	if not stiff:
		return _fail(rec, "not computed: the arm's stiffness could not be worked out (no arm beam on this frame)")
	rec["inputs"] = [_input("Drop height", drop_cm, "cm", "your input"), _input("Landing part's travel", travel_mm, "mm", "your input"),
		_input("Aircraft mass", float(ctx["mass_kg"]), "kg", "from the build")]
	rec["assumptions"] = ["The whole aircraft's mass comes down on that one arm: the worst case. The centre body is rigid and the ground does not give.",
		"A landing part with travel is taken to give at one steady force over that travel."]
	return rec


## f. Motor torque and side push: the motor's torque reaction at full throttle is a moment about its vertical shaft, so at the tip of a
## level arm it bends the arm sideways, the same moment all along it; a sideways push at the motor end adds F (L - s). `side_n` of 0
## means one arm's share of the aircraft's weight. (The id stays "twist" for saved choices; nothing here twists the arm.)
static func twist(ctx: Dictionary, arms: Array, side_n: float = 0.0) -> Dictionary:
	var rec := _record(TWIST, SIDE, "at the motor end of every arm",
		"The motor's torque at full throttle turns about the motor's own upright shaft. At the end of a level arm that bends the arm sideways, the same amount all along it. A sideways push at the motor adds to that bending, more at the root. Both are taken with the worse sign, so they add.",
		SourceTag.ESTIMATE)
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var push := side_n if side_n > 0.0 else float(ctx["weight_n"]) / float(ctx["arms"])
	var net := absf(float(ctx["torque_nm"]))
	rec["torque_nm"] = net
	rec["side_moment_nm"] = net
	rec["height_mm"] = float(ctx.get("prop_height_mm", -1.0))
	rec["inputs"] = [_input("Sideways push", push, "N", "your input" if side_n > 0.0 else "one arm's share of the weight"),
		_input("Height of the prop above the arm", float(rec["height_mm"]), "mm", "the prop's height band: an estimate" if float(rec["height_mm"]) >= 0.0 else "not known"),
		_input("Motor torque at full throttle, each motor", float(ctx.get("torque_each_nm", net)), "N·m", "from the build"),
		_input("Motors on each arm", float(ctx["motors_per_arm"]), "", "from the frame"),
		_input("Net motor torque on the arm", net, "N·m", "each motor's torque with the way it turns")]
	var cancels := int(ctx["motors_per_arm"]) > 1 and net < 1.0e-12
	rec["assumptions"] = ["The torque and the push are taken together on the arm that carries the most, with the worse sign, so the two bending moments add.",
		("The two motors on this arm turn opposite ways at the same speed, so their torques cancel: only the sideways push is left." if cancels
			else "Each motor's torque is what it makes at full throttle; motors that turn opposite ways on one arm subtract.")]
	return _same(rec, arms, push)


## g. Your own push: a force, a direction, on one arm (each, one at a time) or all.
static func own_push(arms: Array, force_n: float, direction: String, all_arms: bool, from_tip_mm: float = 0.0, height_mm: float = 0.0) -> Dictionary:
	var rec := _record(OWN, direction, "at the motor end of every arm" if all_arms else "at the motor end of one arm",
		"The force you typed, pushing %s at the motor end." % {UP: "up", DOWN: "down", SIDE: "sideways"}.get(direction, direction), SourceTag.DERIVED)
	rec["inputs"] = [_input("Force", force_n, "N", "your input")]
	rec["from_tip_mm"] = maxf(from_tip_mm, 0.0)
	rec["height_mm"] = maxf(height_mm, 0.0) if direction == SIDE else 0.0
	if direction == SIDE:
		rec["inputs"].append(_input("Height above the arm", float(rec["height_mm"]), "mm", "your input"))
	# A push point beyond the end of the shortest arm is said, with the value that is used: never taken silently.
	var shortest := INF
	for a in arms:
		if str((a as Dictionary).get("kind", "")) != "":
			shortest = minf(shortest, _free_length_mm(a))
	if direction != SIDE and height_mm > 0.0:
		(rec["warnings"] as Array).append("The height above the arm, %.1f mm, is not used: only a sideways push twists the arm. An up or down push acts on the arm's own line, which has no lever. Pick Sideways to use the height." % height_mm)
	if from_tip_mm < 0.0:
		(rec["warnings"] as Array).append("The push point, %.0f mm, is below zero: that is not on the arm. 0 (the motor end itself) is used." % from_tip_mm)
	if is_finite(shortest) and from_tip_mm > shortest:
		(rec["warnings"] as Array).append("The push point, %.0f mm in from the motor end, is past the grip of an arm that is only %.0f mm free. On that arm %.0f mm is used: the push is at its grip and bends nothing there." % [from_tip_mm, shortest, shortest])
	rec["assumptions"] = ["On one arm, the others carry nothing." if not all_arms else "The same force on every arm."]
	if from_tip_mm > 0.0:
		rec["where"] = "%.0f mm in from the motor end of the arm, on its centre line" % from_tip_mm
		rec["inputs"].append(_input("Push point, from the motor end", from_tip_mm, "mm", "your input"))
		rec["assumptions"].append("The push is on the arm's centre line. A point off the line would also twist the arm, so only centre-line points are taken (a height above the arm is the separate box). The bending is the force times its distance to the push point, and nothing beyond it.")
	if direction == SIDE:
		rec["twist_note"] = twist_note(arms)
	return _same(rec, arms, force_n)


## Every arm of the frame one by one: `[{model, tip}]`, `tip` the motor end in plan mm (what `plate_arms` and `tube_arm` record in `tips`).
static func instances(arms: Array) -> Array:
	var out: Array = []
	for mi in arms.size():
		for tip in (arms[mi] as Dictionary).get("tips", []):
			out.append({"model": mi, "tip": tip})
	return out


## Which arms stand on `side` ("left", "right", "front", "back", seen from above, front forward): `{ok, reason, in, n_in, n_all, lever_mm,
## centre}`. `in` has one bool per `instances` entry; `lever_mm` is each arm's distance across the frame from its middle.
static func side_members(arms: Array, side: String) -> Dictionary:
	var out := {"ok": false, "reason": "", "in": [], "n_in": 0, "n_all": 0, "lever_mm": [], "centre": Vector2.ZERO}
	var inst := instances(arms)
	if inst.is_empty() or not SIDES.has(side):
		out["reason"] = "not computed: where each arm stands on the frame is not known"
		return out
	var centre := Vector2.ZERO
	for i in inst:
		centre += i["tip"] as Vector2
	centre /= float(inst.size())
	for i in inst:
		var d: Vector2 = (i["tip"] as Vector2) - centre
		var lean := d.length() * SIDE_LEAN
		var on := false
		match side:
			"left": on = d.x < -lean
			"right": on = d.x > lean
			"front": on = d.y < -lean
			"back": on = d.y > lean
		(out["in"] as Array).append(on)
		(out["lever_mm"] as Array).append(absf(d.x) if side == "left" or side == "right" else absf(d.y))
		out["n_in"] = int(out["n_in"]) + (1 if on else 0)
	out["n_all"] = inst.size()
	out["centre"] = centre
	if int(out["n_in"]) == 0:
		out["reason"] = "not computed: no arm of this frame stands on its %s side" % side
		return out
	out["ok"] = true
	return out


## The arm models cut in two where a side splits a model's own arms: the ones on the side (`pushed` true) and those off it (false),
## each a copy with its own `count`, `tips` and the drawing it owns (`plates` for a plate arm, `ids` for a tube's).
static func split_models(arms: Array, members: Array) -> Array:
	var out: Array = []
	var at := 0
	for m in arms:
		var model: Dictionary = m
		var tips: Array = model.get("tips", [])
		var parts := {true: [], false: []}
		for k in tips.size():
			(parts[bool(members[at + k])] as Array).append(k)
		at += tips.size()
		for pushed in [true, false]:
			var keep: Array = parts[pushed]
			if keep.is_empty():
				continue
			var sub := model.duplicate()
			sub["pushed"] = pushed
			sub["count"] = keep.size()
			for key in ["tips", "plates", "ids"]:
				if model.has(key):
					var all: Array = model[key]
					var picked: Array = []
					for k in keep:
						picked.append(all[k])
					sub[key] = picked
			out.append(sub)
	return out


## h. One side at full throttle: the motors on `side` at their real full thrust, the others off. Each arm on the side takes the build's
## full thrust for one arm; the others take nothing. What the body between the two sides carries (across the centre plate) is the total
## thrust as a force and that thrust times each arm's distance across the frame as a moment (`body`): its strength is not checked.
static func one_sided(ctx: Dictionary, arms: Array, side: String = "left") -> Dictionary:
	var rec := _record(ONE_SIDED, UP, "at the motor end of each arm on the %s side" % side,
		"The motors on the %s side run at full throttle, the others are off. Each arm on that side carries its motors' full thrust at the motor end; the arms on the other side carry none. The body between the two sides carries the total thrust as a force and that thrust times its distance across the frame as a turning moment." % side,
		SourceTag.DERIVED)
	rec["models"] = arms
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var mem := side_members(arms, side)
	if not bool(mem["ok"]):
		return _fail(rec, str(mem["reason"]))
	var models := split_models(arms, mem["in"])
	var forces: Array = []
	for m in models:
		forces.append(float(ctx["peak_per_arm_n"]) if bool(m["pushed"]) else 0.0)
	var force_sum := 0.0
	var moment := 0.0
	var inst := instances(arms)
	for i in inst.size():
		if bool(mem["in"][i]):
			force_sum += float(ctx["peak_per_arm_n"])
			moment += float(ctx["peak_per_arm_n"]) * float(mem["lever_mm"][i]) * 0.001
	rec["models"] = models
	rec["forces"] = forces
	rec["side"] = side
	rec["body"] = {"force_n": force_sum, "moment_nm": moment}
	rec["twist_note"] = twist_note(arms)
	rec["body_note"] = "The body between the two sides carries %.1f N (the pushing arms' thrust added) and a turning moment of %.2f N·m across the centre plate. Its strength needs the body plates' drawing: where there is one, the page and the Tests tab work it out with the body-plate model every push uses." % [force_sum, moment]
	rec["inputs"] = [_input("Side at full throttle", float(mem["n_in"]), "arms", "your choice: %s" % side),
		_input("Full thrust of one arm", float(ctx["peak_per_arm_n"]), "N", "from the build"),
		_input("Force the body carries", force_sum, "N", "thrust of the arms that push"),
		_input("Moment the body carries", moment, "N·m", "each arm's thrust x its distance across the frame")]
	rec["assumptions"] = ["The arms on the other side carry no push: motors off, and the arm's own weight is not taken off.",
		"The motors' torque reactions and gyroscopic effects are not added here (see the motor torque case)."]
	return rec


## i. Two arms hit first: the same drop as the flat landing, shared by the arms on `side` (two on a four-arm frame) in proportion to
## their stiffness, the others touching nothing. With k the stiffness of the arms that hit, the total push is `impact_force_n(m, k, ...)`.
static func two_arm_landing(ctx: Dictionary, arms: Array, drop_cm: float, travel_mm: float = 0.0, side: String = "front") -> Dictionary:
	var rec := _record(TWO_ARM, UP, "at the motor end of the arms on the %s side" % side,
		"The same drop as the flat landing, but only the arms on the %s side touch first: the fall energy is taken up by those arms bending, shared by how stiff each is." % side,
		SourceTag.ESTIMATE)
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE_NOTE
	rec["models"] = arms
	if bool(ctx.get("gear", false)):
		rec["warnings"] = [GEAR_NOTE]
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var mem := side_members(arms, side)
	if not bool(mem["ok"]):
		return _fail(rec, str(mem["reason"]))
	var models := split_models(arms, mem["in"])
	var k_pair := 0.0
	for m in models:
		if bool(m["pushed"]):
			k_pair += float(m.get("k_up", 0.0)) * float(m["count"])
	if k_pair <= 0.0:
		return _fail(rec, "not computed: the arms' stiffness could not be worked out (no arm beam on this frame)")
	var total := impact_force_n(float(ctx["mass_kg"]), k_pair, drop_cm * 0.01, travel_mm * 0.001)
	var forces: Array = []
	for m in models:
		forces.append(total * float(m.get("k_up", 0.0)) / k_pair if bool(m["pushed"]) else 0.0)
	rec["models"] = models
	rec["forces"] = forces
	rec["side"] = side
	rec["inputs"] = [_input("Drop height", drop_cm, "cm", "your input"), _input("Landing part's travel", travel_mm, "mm", "your input"),
		_input("Aircraft mass", float(ctx["mass_kg"]), "kg", "from the build"), _input("Arms that hit", float(mem["n_in"]), "arms", "your choice: %s" % side),
		_input("Their stiffness together", k_pair, "N/m", "from each arm's bending"), _input("Total push on the ground", total, "N", "worked out")]
	rec["assumptions"] = ["All the stopping is done by those arms: the others and the centre body are rigid and touch nothing. This is a rough upper estimate of the force.",
		"A landing part with travel is taken to give at one steady force over that travel.",
		"Dropped from exactly 0 cm the aircraft just rests: its weight."]
	return rec


## Any case by id; `inputs` is `default_inputs()` with changes.
static func case_of(id: String, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	match id:
		HOVER: return hover(ctx, arms)
		FULL: return full_throttle(ctx, arms)
		PULL: return pull_out(ctx, arms, float(inputs.get("pull_g", 0.0)))
		LANDING: return flat_landing(ctx, arms, float(inputs.get("drop_cm", 0.0)), float(inputs.get("travel_mm", 0.0)))
		ONE_ARM: return one_arm_first(ctx, arms, float(inputs.get("drop_cm", 0.0)), float(inputs.get("travel_mm", 0.0)))
		ONE_SIDED: return one_sided(ctx, arms, str(inputs.get("one_side", "left")))
		TWO_ARM: return two_arm_landing(ctx, arms, float(inputs.get("drop_cm", 0.0)), float(inputs.get("travel_mm", 0.0)), str(inputs.get("pair_side", "front")))
		TWIST: return twist(ctx, arms, float(inputs.get("side_n", 0.0)))
		OWN: return own_push(arms, float(inputs.get("own_n", 0.0)), str(inputs.get("own_dir", UP)), bool(inputs.get("own_all", false)), float(inputs.get("own_from_tip_mm", 0.0)), float(inputs.get("own_height_mm", 0.0)))
	return _fail(_record(id, UP, "", "", SourceTag.NOT_SOURCED), "not computed: unknown case")


# ---------------------------------------------------------------------------
# The arms
# ---------------------------------------------------------------------------

## One arm model per DISTINCT plate arm of a document: `{name, count, kind, beam, side, k_up, k_side, weakest}`. `arms` is
## `ArmStrength.arm_set` (hand it in when the caller has it already). `arm_total` is how many arms the frame has (0 = the drawing's).
static func plate_arms(document: AirframeDocument, materials: FrameMaterials, arms: Dictionary = {}) -> Array:
	var measured := arms if not arms.is_empty() else ArmStrength.arm_set(document, materials)
	var out: Array = []
	var by_group := {}
	for a in measured["arms"]:
		var g := int(a["group"])
		if by_group.has(g):
			out[int(by_group[g])]["count"] = int(out[int(by_group[g])]["count"]) + 1
			(out[int(by_group[g])]["plates"] as Array).append(int(a["plate_index"]))
			(out[int(by_group[g])]["tips"] as Array).append(ArmClamp.hold(document, document.plates[int(a["plate_index"])])["tip"])
			continue
		var beam: ArmBeam = a["beam"]
		var plate: Dictionary = document.plates[int(a["plate_index"])]
		var hold := ArmClamp.hold(document, plate)
		var stations := PackedFloat64Array()
		for s in beam.profile_s_m:
			stations.append(s * 1000.0)
		var grip: Vector2 = hold["clamp"]
		var tip: Vector2 = hold["tip"]
		var side := ArmProfile.side_section_flat(plate.get("outline", PackedFloat64Array()), plate.get("holes", []),
			grip.x, grip.y, tip.x, tip.y, AirframeDocument.plate_thickness_mm(plate), stations)
		by_group[g] = out.size()
		out.append({"name": str(a["name"]), "count": 1, "kind": "plate", "beam": beam, "side": side, "plates": [int(a["plate_index"])], "tips": [tip],
			"k_up": beam.k_tip_n_per_m(), "k_side": _side_stiffness(beam, side), "weakest": false})
	# What touches first in a flat landing, from this drawing's heights: every model carries it, so the case decides every load from one contact.
	var gap := BodyPlates.landing_gap_mm(document)
	var assumed := BodyPlates.heights_assumed(document)
	for m in out:
		m["body_gap_mm"] = gap
		m["heights_assumed"] = assumed
	var weakest_group := int(measured["arms"][int(measured["weakest"])]["group"]) if int(measured["weakest"]) >= 0 else -1
	if weakest_group >= 0 and by_group.has(weakest_group):
		out[int(by_group[weakest_group])]["weakest"] = true
	return out


## The one distinct arm of a tube frame, or [] when the frame's tube model cannot be evaluated.
static func tube_arm(frame: Dictionary, materials: FrameMaterials, tip_mass_kg: float, count: int) -> Array:
	if not TubeBeam.applies(frame):
		return []
	# The tube bends from where the hub lets go of it: the model every figure below reads is that free part (ArmSection.free_model).
	var model: Dictionary = ArmSection.free_of_frame(frame)
	var side := side_model(model)
	var tips: Array = []
	var ids: Array = []
	var geo := MotorLayout.geometry_from_specs(frame.get("specs", {}))
	if geo != null and geo.count == maxi(count, 1) and (frame.has("specs") and not (frame["specs"] as Dictionary).is_empty()):
		# The motor end of each arm in plan MILLIMETRES: `position_at` takes the arm in metres and gives metres, so a unit arm would hand back
		# a tip a thousand times too short (and the one-sided throttle's body moment, force x lever, 1000 times too small).
		var arm_m := float((frame.get("specs", {}) as Dictionary).get("arm_mm", 0.0)) * 0.001
		for k in geo.count:
			var p := geo.position_at(k, arm_m)
			tips.append(Vector2(p.x, p.z) * 1000.0)
			ids.append(k)
	return [{"name": "tube arm", "count": maxi(count, 1), "tips": tips, "ids": ids, "kind": "tube", "model": model, "side_model": side, "hold": ArmSection.hold_of_frame(frame), "materials": materials,
		"tip_mass_kg": tip_mass_kg, "k_up": float(TubeBeam.analyse(model, materials, tip_mass_kg)["k_tip_n_per_m"]),
		"k_side": float(TubeBeam.analyse(side, materials, tip_mass_kg)["k_tip_n_per_m"]), "weakest": true,
		"k_tier": TubeBeam.weakest([str(TubeBeam.analyse(model, materials, tip_mass_kg)["tier"]), str(TubeBeam.analyse(side, materials, tip_mass_kg)["tier"])])}]


## The tube model bent the other way: each section's two depths swapped (a round tube is unchanged).
static func side_model(model: Dictionary) -> Dictionary:
	var out := model.duplicate(true)
	var segs: Array = []
	for seg in ArmSection.segments_of(model):
		var s: Dictionary = (seg as Dictionary).duplicate(true)
		s["section"] = _turned(s["section"])
		if s.has("section_end"):
			s["section_end"] = _turned(s["section_end"])
		segs.append(s)
	out["segments"] = segs
	return out


static func _turned(sec: Dictionary) -> Dictionary:
	var out := sec.duplicate()
	match str(sec.get("kind", "")):
		ArmSection.KIND_RECT:
			out["width_mm"] = sec["height_mm"]
			out["height_mm"] = sec["width_mm"]
		ArmSection.KIND_PLATE:
			out["width_mm"] = sec["thickness_mm"]
			out["thickness_mm"] = sec["width_mm"]
	return out


## Tip stiffness of a plate arm bending sideways, N/m: E / integral((L - s)^2 / I_side(s) ds), I_side interpolated between stations.
static func _side_stiffness(beam: ArmBeam, side: Dictionary) -> float:
	var s: PackedFloat64Array = beam.profile_s_m
	var inertia: PackedFloat64Array = side["i_m4"]
	if inertia.size() != s.size() or s.size() < 2 or beam.youngs_modulus_pa() <= 0.0:
		return 0.0
	var length := beam.length_m
	var total := 0.0
	for i in range(s.size() - 1):
		var n := 16
		var h := (s[i + 1] - s[i]) / float(n)
		if h <= 0.0:
			continue
		var acc := 0.0
		for j in range(n + 1):
			var u := float(j) / float(n)
			var x: float = s[i] + u * (s[i + 1] - s[i])
			var inr: float = lerpf(inertia[i], inertia[i + 1], u)
			var f := (length - x) * (length - x) / inr
			acc += f * (1.0 if (j == 0 or j == n) else (4.0 if j % 2 == 1 else 2.0))
		total += acc * h / 3.0
	return beam.youngs_modulus_pa() / total if total > 0.0 else 0.0


# ---------------------------------------------------------------------------
# What a push does to an arm
# ---------------------------------------------------------------------------

## The joint of the model that a `TubeBeam.strength` row speaks for ({} when it is a bare station with no joint).
static func _row_joint(model: Dictionary, row: Dictionary) -> Dictionary:
	var at := float(row["station_mm"])
	if at <= 0.0:
		return ArmJoint.root_of(model)
	for j in ArmJoint.joints_of(model):
		if absf(float((j as Dictionary)["station_mm"]) - at) < 1.0e-9:
			return j
	return {}


## Tip movement per N.m of a moment constant along a tube arm, m: integral((L - s) / (E I)) ds plus each joint's rotation swinging the tip.
static func _tube_moment_flex(model: Dictionary, mats: FrameMaterials) -> float:
	var mat := ArmSection.resolve_material(model, mats)
	var e_pa := float(mat["youngs_modulus_gpa"]) * 1.0e9
	var length_m := ArmSection.length_mm(model) * 1.0e-3
	var total := TubeBeam.moment_compliance_integral(model) / e_pa
	for j in ArmJoint.joints_of(model):
		if ArmJoint.has_compliance(j):
			total += float(j["compliance"]) * (length_m - float(j["station_mm"]) * 1.0e-3)
	return total


## Tip movement per N.m of a moment constant along a plate arm bending sideways, m: integral((L - s) / (E I_side)) ds.
static func _side_moment_flex(beam: ArmBeam, side: Dictionary) -> float:
	var s: PackedFloat64Array = beam.profile_s_m
	var inertia: PackedFloat64Array = side["i_m4"]
	if inertia.size() != s.size() or s.size() < 2 or beam.youngs_modulus_pa() <= 0.0:
		return 0.0
	var total := 0.0
	for i in range(s.size() - 1):
		var n := 16
		var h := (s[i + 1] - s[i]) / float(n)
		if h <= 0.0:
			continue
		var acc := 0.0
		for j in range(n + 1):
			var u := float(j) / float(n)
			var x: float = s[i] + u * (s[i + 1] - s[i])
			acc += (beam.length_m - x) / lerpf(inertia[i], inertia[i + 1], u) * (1.0 if (j == 0 or j == n) else (4.0 if j % 2 == 1 else 2.0))
		total += acc * h / 3.0
	return total / beam.youngs_modulus_pa()


## `{known, reason, force_n, direction, moment_nm, stress_mpa, where, where_mm, in_cut, tip_m, strength_mpa, strength_known, times,
## breaks_first, tier}` for `force_n` on `arm` in `direction`. `times` is the breaking load over the force (INF with no force);
## 0 and `strength_known` false when the material states no strength: "not answerable", never "fine".
static func apply(arm: Dictionary, force_n: float, direction: String, side_moment_nm: float = 0.0, from_tip_mm: float = 0.0, height_mm: float = 0.0) -> Dictionary:
	var out := {"known": false, "reason": "", "force_n": force_n, "direction": direction, "moment_nm": 0.0, "stress_mpa": 0.0,
		"where": "", "where_mm": 0.0, "in_cut": false, "tip_m": 0.0, "strength_mpa": 0.0, "strength_known": false,
		"times": 0.0, "breaks_first": "", "tier": SourceTag.DERIVED, "stiffness_tier": "", "side_moment_nm": 0.0,
		"free_length_m": 0.0, "large_move": false, "unchecked_joints": [], "from_tip_mm": 0.0, "break_n": INF, "twist": {}}
	# A moment constant along the arm (a motor's torque) only bends it sideways; it is ignored for an up or down push.
	var extra := absf(side_moment_nm) if direction == SIDE else 0.0
	out["side_moment_nm"] = extra
	if arm.is_empty() or str(arm.get("kind", "")) == "":
		out["reason"] = "not computed: this frame has no arm beam to push on (a one-piece moulded frame has no arm of its own)"
		return out
	# A push `from_tip_mm` in from the motor end (on the centre line): the moment at a section is the force times its distance to the push
	# point and nothing beyond it. 0 is the motor end itself and takes the original path unchanged.
	var length_mm := _free_length_mm(arm)
	var d := clampf(from_tip_mm, 0.0, length_mm)
	if d > 0.0 and d >= length_mm - 1.0e-9:
		# At the grip nothing bends: the same arm with no push, said as such.
		var rest := apply(arm, 0.0, direction, 0.0, 0.0, height_mm)
		rest["force_n"] = force_n
		rest["from_tip_mm"] = d
		rest["where"] = "nothing bends: the push is at the grip"
		rest["breaks_first"] = "nothing: a push at the grip bends no part of the free arm"
		return rest
	var res := _apply_plate(arm, out, extra, d) if str(arm["kind"]) == "plate" else _apply_tube(arm, out, extra, d)
	res["from_tip_mm"] = d
	res["twist"] = ArmTwist.of_arm(arm, force_n, direction, height_mm, d)
	# The headline is the worse of bending and twisting where the twisting stress has a limit (sourced, or borrowed and said so).
	res["times_bending"] = res["times"]
	res["decided_by"] = "bending"
	var tw: Dictionary = res["twist"]
	if bool(res["known"]) and bool(res["strength_known"]) and bool(tw.get("known", false)) and bool(tw.get("limit_known", false)) and float(tw["times"]) < float(res["times"]):
		res["times"] = float(tw["times"])
		res["decided_by"] = "twisting"
		res["breaks_first"] = "the arm twisting about its own axis (shear)"
	if bool(res["known"]) and force_n > 0.0 and bool(res["strength_known"]) and not is_inf(float(res["times"])):
		res["break_n"] = float(res["times"]) * force_n
	if bool(res["known"]):
		# The beam formulas (F L^3 / 3 E I and the moment M c / I) assume a SMALL bend: the load stays square to the arm and the lever
		# stays L. At a tip movement of a tenth of the free length the arm has already turned about 0.15 rad (slope = 1.5 d / L at the
		# tip), the lever has shortened and the formula is a few percent off; further out the error grows quickly and the numbers mean
		# nothing, so past this the movement, the stress and the times-over are marked as outside what the formula can tell.
		res["large_move"] = float(res["free_length_m"]) > 0.0 and float(res["tip_m"]) > SMALL_BEND_LIMIT * float(res["free_length_m"])
	return res


static func _free_length_mm(arm: Dictionary) -> float:
	if str(arm.get("kind", "")) == "plate":
		return (arm["beam"] as ArmBeam).length_m * 1000.0
	if str(arm.get("kind", "")) == "tube":
		return ArmSection.length_mm(arm["model"])
	return 0.0


## Tip movement per newton of a push `xp_m` from the grip on an arm of free length `length_m`, m/N: integral over the arm up to the push
## of (xp - s)(L - s) / (E I(s)) ds (a unit load at the tip against the moment of the push), I interpolated between stations. At
## xp = L it is the beam's own tip compliance integral.
static func _point_flex(stations: PackedFloat64Array, inertia: PackedFloat64Array, length_m: float, xp_m: float, e_pa: float) -> float:
	if inertia.size() != stations.size() or stations.size() < 2 or e_pa <= 0.0:
		return 0.0
	var total := 0.0
	for i in range(stations.size() - 1):
		var lo := stations[i]
		var hi := minf(stations[i + 1], xp_m)
		if hi <= lo:
			continue
		var n := 16
		var h := (hi - lo) / float(n)
		var acc := 0.0
		for j in range(n + 1):
			var x := lo + h * float(j)
			var u := (x - stations[i]) / (stations[i + 1] - stations[i])
			var f := (xp_m - x) * (length_m - x) / lerpf(inertia[i], inertia[i + 1], u)
			acc += f * (1.0 if (j == 0 or j == n) else (4.0 if j % 2 == 1 else 2.0))
		total += acc * h / 3.0
	return total / e_pa


static func _times(strength_known: bool, force_n: float, break_n: float) -> float:
	if not strength_known:
		return 0.0
	return INF if force_n <= 0.0 else break_n / force_n


## The stress at every station of a plate arm under `f` newtons at the motor end (and the motor's constant moment `extra_nm` when
## bending sideways): `{stress_pa, per_n, checked, peak}`, all but `peak` one entry per station of the beam. `per_n` is the stress per
## newton (it breaks a tie when there is no push). `checked` is false for the station at the motor end, where there is no arm left
## to bend. `peak` is the index of the highest stress (-1 when none). Up/down: sigma = F (L - s) c / I from the beam's own formula;
## sideways: sigma = (F (L - s) + M0) c / I_side.
static func plate_profile(arm: Dictionary, f: float, side: bool, extra_nm: float = 0.0, from_tip_m: float = 0.0) -> Dictionary:
	var beam: ArmBeam = arm["beam"]
	var n := beam.profile_s_m.size()
	var stress := PackedFloat64Array()
	var per_n := PackedFloat64Array()
	var checked: Array = []
	stress.resize(n)
	per_n.resize(n)
	var inertia := PackedFloat64Array()
	var far := PackedFloat64Array()
	if side:
		inertia = (arm["side"] as Dictionary)["i_m4"]
		far = (arm["side"] as Dictionary)["c_m"]
		if inertia.size() != n:
			return {"stress_pa": stress, "per_n": per_n, "checked": [], "peak": -1}
	var peak := -1
	var best := 0.0
	var best_v := 0.0
	for i in n:
		var s: float = beam.profile_s_m[i]
		checked.append(s < beam.length_m)
		if s >= beam.length_m:
			continue
		var v := (beam.length_m - s) * far[i] / inertia[i] if side else beam.bending_stress_pa(1.0, s)
		if from_tip_m > 0.0:
			# The push stands `from_tip_m` in from the motor end: the lever at s is (L - d - s), and nothing is bent beyond it.
			var lever := beam.length_m - from_tip_m - s
			v = 0.0 if lever <= 0.0 else v * lever / (beam.length_m - s)
		var total := f * v + (extra_nm * far[i] / inertia[i] if side else 0.0)
		stress[i] = total
		per_n[i] = v
		if total > best or (best <= 0.0 and v > best_v):
			best = total
			best_v = v
			peak = i
	return {"stress_pa": stress, "per_n": per_n, "checked": checked, "peak": peak}


static func _apply_plate(arm: Dictionary, out: Dictionary, extra_nm: float = 0.0, from_tip_mm: float = 0.0) -> Dictionary:
	var beam: ArmBeam = arm["beam"]
	var f: float = out["force_n"]
	var side := str(out["direction"]) == SIDE
	# The limit for the arm's direction on the sheet (ArmBeam.strength_answer), the same one the strength map reads.
	var answer := beam.strength_answer()
	var strength_pa := float(answer["mpa"]) * 1.0e6
	out["strength_reason"] = str(answer["reason"])
	out["weave_direction"] = str(answer["direction"])
	var inertia: PackedFloat64Array = (arm["side"] as Dictionary)["i_m4"]
	if side and inertia.size() != beam.profile_s_m.size():
		out["reason"] = "not computed: the arm's sideways section could not be measured"
		return out
	# The ONE stress calculation: `plate_profile` gives the stress at every station and the index of the highest. The strength
	# map (`StrengthMap`) reads the same profile, so its highest value is this case's by construction, not by a second sum.
	var from_tip_m := from_tip_mm * 0.001
	var prof := plate_profile(arm, f, side, extra_nm, from_tip_m)
	var at := int(prof["peak"])
	var stress_pa := float(prof["stress_pa"][at]) if at >= 0 else 0.0
	var per_n := float(prof["per_n"][at]) if at >= 0 else 0.0
	at = maxi(at, 0)
	if stress_pa <= 0.0 and per_n <= 0.0:
		out["reason"] = "not computed: no section of this arm could be measured"
		return out
	out["known"] = true
	out["moment_nm"] = f * (beam.length_m - from_tip_m) + extra_nm
	out["stress_mpa"] = stress_pa * 1.0e-6
	out["where_mm"] = beam.profile_s_m[at] * 1000.0
	out["in_cut"] = at < beam.profile_gross_b_m.size() and beam.profile_gross_b_m[at] - beam.profile_b_m[at] > 1.0e-9
	out["where"] = ArmStrength.where_text(float(out["where_mm"]), bool(out["in_cut"]))
	var k: float = arm["k_side"] if side else arm["k_up"]
	out["tip_m"] = f / k if k > 0.0 else 0.0
	if from_tip_m > 0.0 and k > 0.0:
		var inertia_up := PackedFloat64Array()
		for sx in beam.profile_s_m:
			inertia_up.append(beam.second_moment_at(sx))
		var table: PackedFloat64Array = inertia if side else inertia_up
		var e_pa := beam.youngs_modulus_pa()
		var flex := _point_flex(beam.profile_s_m, table, beam.length_m, beam.length_m - from_tip_m, e_pa)
		# The same root-fixity factor the tip stiffness carries: the ratio of the stiffness's own deflection to the bare integral.
		var bare := _point_flex(beam.profile_s_m, table, beam.length_m, beam.length_m, e_pa)
		out["tip_m"] = f * flex * (1.0 / k) / bare if bare > 0.0 else 0.0
	if side and extra_nm > 0.0:
		# The motor's moment moves the tip by M0 * integral((L - s) / (E I)) ds, added to the push's F / k_side.
		out["tip_m"] = float(out["tip_m"]) + extra_nm * _side_moment_flex(beam, arm["side"])
	out["free_length_m"] = beam.length_m
	out["stiffness_tier"] = str((beam.materials.get_material(beam.material_id).get("catalog", {}) as Dictionary).get("modulus_tier", "")) if beam.materials != null else ""
	out["strength_mpa"] = strength_pa * 1.0e-6
	out["strength_known"] = strength_pa > 0.0
	out["times"] = INF if stress_pa <= 0.0 else (strength_pa / stress_pa if strength_pa > 0.0 else 0.0)
	# First damage at 45 deg (the 0.2 % offset record): its own figure, never the margin (ArmBeam.first_damage_mpa).
	var fd := beam.first_damage_mpa()
	out["first_damage_times"] = fd * 1.0e6 / stress_pa if is_finite(fd) and stress_pa > 0.0 else NAN
	out["breaks_first"] = "the arm at its weakest section" if strength_pa > 0.0 else "not computed: %s" % (str(answer["reason"]) if str(answer["reason"]) != "" else "no strength figure for this material")
	out["tier"] = ArmStrength.beam_strength_tier(beam, beam.materials)
	return out


## The arm cut at `xp_mm` from the root: what a push there bends (nothing beyond it carries any moment). Joints past the cut are dropped.
static func _truncated(model: Dictionary, xp_mm: float) -> Dictionary:
	var out := model.duplicate(true)
	var segs: Array = []
	var start := 0.0
	for seg in ArmSection.segments_of(model):
		var s: Dictionary = (seg as Dictionary).duplicate(true)
		var seg_len := float(s.get("length_mm", 0.0))
		if start >= xp_mm - 1.0e-9:
			break
		if start + seg_len > xp_mm:
			if s.has("section_end"):
				s["section_end"] = ArmSection.lerp_section(s["section"], s["section_end"], (xp_mm - start) / seg_len)
			s["length_mm"] = xp_mm - start
		segs.append(s)
		start += seg_len
	out["segments"] = segs
	var joints: Array = []
	for j in ArmJoint.joints_of(model):
		if float((j as Dictionary)["station_mm"]) < xp_mm - 1.0e-9:
			joints.append(j)
	out["joints"] = joints
	return out


static func _apply_tube(arm: Dictionary, out: Dictionary, extra_nm: float = 0.0, from_tip_mm: float = 0.0) -> Dictionary:
	var full: Dictionary = arm["side_model"] if str(out["direction"]) == SIDE else arm["model"]
	var model: Dictionary = full if from_tip_mm <= 0.0 else _truncated(full, ArmSection.length_mm(full) - from_tip_mm)
	var mats: FrameMaterials = arm["materials"]
	var f: float = out["force_n"]
	var rows := TubeBeam.strength(model, mats, f, extra_nm)
	if rows.is_empty():
		out["reason"] = "not computed: this tube arm could not be measured"
		return out
	var worst := rows[0] as Dictionary
	for r in rows:
		if float(r["stress_mpa"]) > float(worst["stress_mpa"]):
			worst = r
	out["known"] = true
	out["moment_nm"] = float(rows[0]["moment_nm"])
	out["free_length_m"] = ArmSection.length_mm(full) * 1.0e-3
	out["stress_mpa"] = float(worst["stress_mpa"])
	out["where"] = "at the %s" % str(worst["where"])
	out["where_mm"] = float(worst["station_mm"])
	var k: float = arm["k_side"] if str(out["direction"]) == SIDE else arm["k_up"]
	out["tip_m"] = f / k if k > 0.0 else 0.0
	if from_tip_mm > 0.0:
		# The cut arm bends like an arm of its own length under the push; what lies beyond the push stays straight along its slope.
		var cut := TubeBeam.analyse(model, mats, 0.0)
		var kc := float(cut["k_tip_n_per_m"])
		out["tip_m"] = (f / kc if kc > 0.0 else 0.0) + f * _tube_moment_flex(model, mats) * from_tip_mm * 1.0e-3
	if str(out["direction"]) == SIDE and extra_nm > 0.0:
		out["tip_m"] = float(out["tip_m"]) + extra_nm * _tube_moment_flex(model, mats)
	out["stiffness_tier"] = str(arm.get("k_tier", ""))
	var known := bool(worst["strength_known"])
	out["strength_known"] = known
	out["strength_mpa"] = float(worst["stress_mpa"]) * float(worst["safety_factor"]) if known and float(worst["safety_factor"]) > 0.0 else 0.0
	var pushed := f > 0.0 or extra_nm > 0.0
	var times := INF if not pushed else float(worst["safety_factor"])
	var first := "the tube at the %s" % str(worst["where"])
	for r in rows:
		if str(r["rated"]) == "checked" and pushed and float(r["rated_factor"]) < times:
			times = float(r["rated_factor"])
			first = "the joint at the %s (its rated moment)" % str(r["where"])
	# A joint with no rated moment is NOT checked: the tube cannot be named as the first to go while one is unchecked.
	var unchecked: Array = []
	for r in rows:
		var joint := _row_joint(model, r)
		if not joint.is_empty() and str(r["rated"]) != "checked":
			unchecked.append("the root joint (%s)" % str(joint.get("kind", "joint")) if str(r["where"]) == "root" else "the %s" % str(r["where"]))
	out["unchecked_joints"] = unchecked
	out["times"] = times if known or str(first).begins_with("the joint") else 0.0
	out["breaks_first"] = first if known or str(first).begins_with("the joint") else "not computed: no strength figure for this material"
	if not unchecked.is_empty() and known:
		out["breaks_first"] = "%s, as far as it can be told: %s not checked because its rating is unknown, so it could break sooner" % [first, " and ".join(unchecked) + (" is" if unchecked.size() == 1 else " are")]
	out["tier"] = str(worst["tier"])
	return out


## What twisting along the arm is and is not, in words, for the headline area: the figures are `ArmTwist`'s. Said whenever the case is shown.
static func twist_note(arms: Array) -> String:
	var sourced := false
	var borrowed := false
	for arm in arms:
		var mats: FrameMaterials = null
		var mat_id := ""
		if str(arm.get("kind", "")) == "plate":
			mats = (arm["beam"] as ArmBeam).materials
			mat_id = (arm["beam"] as ArmBeam).material_id
		elif str(arm.get("kind", "")) == "tube":
			mats = arm["materials"]
			mat_id = str((arm["model"] as Dictionary).get("material_id", ""))
		if mats != null and mat_id != "":
			var ss := mats.shear_strength_mpa(mat_id)
			if not is_finite(ss) and is_finite(mats.shear_strength_mpa(mat_id, "0/90")):
				borrowed = true
				ss = mats.shear_strength_mpa(mat_id, "0/90")
			sourced = sourced or (is_finite(ss) and ss > 0.0)
	var why := "A shear strength is sourced for this material, so the twisting stress is compared with it." if sourced and not borrowed else "No shear strength is sourced for this exact material; the one printed for another woven carbon laminate stands in, labelled estimate, from another material, and the twisting stress is compared with it." if sourced else "No shear strength is sourced for this material: the twisting stress is shown with its limit \"not sourced\", and nothing is predicted."
	return "Twisting along the arm: a sideways force acting above the arm turns it, torque = force x the prop's height above the arm (an estimate), and the shear stress in the section follows. A thrust, landing or weight on the arm's own centre line twists nothing. The motor's torque about its upright shaft bends the arm sideways and is counted in the bending. %s" % why


## Which of bending and twisting decides the headline, said under it: "" when the case does not twist the arm.
static func twist_decision(rows: Array, worst: int) -> String:
	if rows.is_empty():
		return ""
	var res: Dictionary = (rows[worst if worst >= 0 else 0] as Dictionary)["result"]
	var tw: Dictionary = res.get("twist", {})
	if not bool(tw.get("applies", false)) or not bool(tw.get("known", false)) or float(tw.get("torque_nm", 0.0)) <= 0.0:
		return ""
	if not bool(tw.get("limit_known", false)):
		return " Twisting not checked against a limit: the headline is bending only."
	var borrowed := (" The twisting limit is an " + str(tw["limit_label"]) + ".") if bool(tw.get("limit_borrowed", false)) else ""
	return " The headline takes the worse of bending (%s times) and twisting (%s times): %s decides.%s" % [times_number(float(res.get("times_bending", res["times"]))), times_number(float(tw["times"])), str(res.get("decided_by", "bending")), borrowed]


## The whole answer for a case: `{case, arms: [{arm, force_n, result, twist}], worst}`. `arms` are arm models (`plate_arms`,
## `tube_arm`); an empty list (a moulded frame) still gives the case's forces.
static func evaluate(id: String, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var models := arms if not arms.is_empty() else [{}]
	var answer := evaluate_record(case_of(id, ctx, models, inputs), arms)
	if weave_unknown(arms):
		# The weave direction is not given by the frame's source: the push is worked both ways (arms along the weave, and at 45 deg,
		# each with its own stiffness, so a landing's force moves too) and both kept, the WORSE first. The answer itself stays the
		# unknown-direction one (lower strength, 45-deg stiffness), which is never kinder than either.
		var both: Array = []
		for pair in [[ArmBeam.DIR_45, 45.0], [ArmBeam.DIR_ALONG, 0.0]]:
			var turned := arms_at_angle(arms, float(pair[1]))
			var r := evaluate_record(case_of(id, ctx, turned, inputs), turned)
			var w := int(r["worst"])
			var res: Dictionary = r["arms"][w]["result"] if w >= 0 else {}
			both.append({"direction": pair[0], "times": float(res.get("times", NAN)), "force_n": float(res.get("force_n", NAN)),
				"first_damage_times": float(res.get("first_damage_times", NAN)), "arm": str((r["arms"][w]["arm"] as Dictionary).get("name", "")) if w >= 0 else ""})
		both.sort_custom(func(x, y): return float(x["times"]) < float(y["times"]))
		answer["weave_both"] = both
	return answer


## true when any arm is cut from a sheet with a weave and nothing says which way it lay (ArmBeam.weave_known false).
static func weave_unknown(arms: Array) -> bool:
	for m in arms:
		var beam = (m as Dictionary).get("beam", null)
		if beam is ArmBeam and not (beam as ArmBeam).weave_known and beam.materials != null and beam.materials.is_anisotropic(beam.material_id):
			return true
	return false


## The arm models with every plate arm turned to `angle_deg` to the weave (direction known), stiffness worked again for it.
static func arms_at_angle(arms: Array, angle_deg: float) -> Array:
	var out: Array = []
	for m in arms:
		var c: Dictionary = (m as Dictionary).duplicate()
		var beam = c.get("beam", null)
		if beam is ArmBeam and str(c.get("kind", "")) == "plate":
			var b := (beam as ArmBeam).at_angle(angle_deg)
			c["beam"] = b
			c["k_up"] = b.k_tip_n_per_m()
			c["k_side"] = _side_stiffness(b, c["side"])
		out.append(c)
	return out


## `evaluate` for a case record built elsewhere (a crash, `CrashCases`): the same arm-by-arm loop, so a crash reads every arm exactly as a push does.
static func evaluate_record(rec: Dictionary, arms: Array) -> Dictionary:
	var id := str(rec.get("id", ""))
	var models := arms if not arms.is_empty() else [{}]
	# A case that splits a model's arms (the ones that push and the ones that do not) hands back the models it worked on.
	models = rec["models"] if rec.has("models") else models
	var rows: Array = []
	var worst := -1
	var worst_times := INF
	for i in models.size():
		var arm: Dictionary = models[i]
		var force := float(rec["forces"][i]) if bool(rec["known"]) else 0.0
		var direction := str(rec["direction"])
		var res := apply(arm, force, direction, float(rec.get("side_moment_nm", 0.0)), float(rec.get("from_tip_mm", 0.0)), float(rec.get("height_mm", 0.0))) if bool(rec["known"]) else {"known": false, "reason": str(rec["reason"])}
		var row := {"arm": arm, "force_n": force, "result": res, "pushed": bool(arm.get("pushed", true))}
		rows.append(row)
		if bool(res.get("known", false)) and bool(res.get("strength_known", false)) and float(res["times"]) < worst_times:
			worst_times = float(res["times"])
			worst = i
	if (id == TWIST or TWISTING.has(id) and not rec.has("twist_note")) and bool(rec["known"]):
		rec["twist_note"] = twist_note(arms)
	if rec.has("twist_note") and bool(rec["known"]):
		rec["twist_note"] = str(rec["twist_note"]) + twist_decision(rows, worst)
	return {"case": rec, "arms": rows, "worst": worst}


## THE verdict of a times-over figure, in one word or phrase, for every screen that gives one (the headline, the map's list, the line under
## the pointer, the legend): "no push", "no strength figure", "breaks", "could break" (an upper-limit case: the push is the worst the case
## can give, not the one that happens), "right at its limit" (within half a percent of 1, where a rounded "1.0" cannot say which side
## it is on) or "holds". Nothing else decides these words.
const VERDICT_NO_PUSH := "no push"
const VERDICT_NO_STRENGTH := "no strength figure"
const VERDICT_BREAKS := "breaks"
const VERDICT_COULD_BREAK := "could break"
const VERDICT_LIMIT := "right at its limit"
const VERDICT_HOLDS := "holds"


static func verdict(times: float, strength_known: bool = true, upper_limit: bool = false) -> String:
	if not strength_known:
		return VERDICT_NO_STRENGTH
	if is_inf(times):
		return VERDICT_NO_PUSH
	if absf(times - 1.0) < 0.005:
		return VERDICT_LIMIT
	if times < 1.0:
		return VERDICT_COULD_BREAK if upper_limit else VERDICT_BREAKS
	return VERDICT_HOLDS


## A times-over number as it is written: two decimals under 1.1, one under 100, none above.
static func times_number(times: float) -> String:
	return "%.2f" % times if times < 1.1 else "%.1f" % times if times < 100.0 else "%.0f" % times


## A times-over figure in words, the ONE wording for every line that says one (item 8e): "12.3 times over" when it holds, "right at its
## limit (1.0025 times)" within half a percent of 1 (four decimals, so the side it is on can be read), and below 1 the app's below-1
## words, "breaks (3.13 times too hard)" or "could break (...)" for an upper-limit case. Never "0.32 times over".
static func times_over_text(times: float, upper_limit: bool = false) -> String:
	if is_nan(times):
		return "not calculated"
	if is_inf(times):
		return "no push"
	var word := verdict(times, true, upper_limit)
	if word == VERDICT_HOLDS:
		return "%s times over" % times_number(times)
	if word == VERDICT_LIMIT:
		return "%s (%s times)" % [VERDICT_LIMIT, limit_number(times)]
	return "%s (%s times too hard)" % [word, ratio_text(1.0 / times)]


## A times figure with enough digits to say which side of 1 it is on: four decimals within half a percent of 1, else `times_number`.
static func limit_number(times: float) -> String:
	return "%.4f" % times if absf(times - 1.0) < 0.005 else times_number(times)


## How many times too hard a push is (the over-limit ratio): two decimals under 1.1, one otherwise.
static func ratio_text(r: float) -> String:
	return "%.2f" % r if r < 1.1 else "%.1f" % r


## How a times-over figure reads, `{value, unit}`: a number and its words (`verdict` decides which words).
static func times_figure(times: float, upper_limit: bool = false) -> Dictionary:
	var word := verdict(times, true, upper_limit)
	if word == VERDICT_NO_PUSH:
		return {"value": "no push", "unit": ""}
	if word == VERDICT_LIMIT:
		return {"value": VERDICT_LIMIT, "unit": ""}
	if times < 1.0:
		return {"value": word, "unit": "(%s times too hard)" % ratio_text(1.0 / times)}
	return {"value": times_number(times), "unit": "times over"}


## Plain words for "holds N times over", for a reader who has never met a safety factor.
static func times_words(times: float, strength_known: bool, upper_limit: bool = false) -> String:
	if not strength_known:
		return "not computed: no strength figure for this material"
	if is_inf(times):
		return "no push, so nothing to hold"
	var fig := times_figure(times, upper_limit)
	if str(fig["value"]) == "right at its limit":
		return "right at its limit: the arm breaks at about this push"
	if times >= 1.0:
		return "holds %s times over (the arm breaks at a push %s times bigger)" % [fig["value"], fig["value"]]
	var r := str(fig["unit"]).trim_prefix("(").trim_suffix(" times too hard)")
	if upper_limit:
		return "could break: this worst-case push is %s times what the arm can take" % r
	return "breaks: this push is %s times what the arm can take" % r


## The tag a tier word earns: the characteristic and estimated tiers are an ESTIMATE, any other is derived.
static func tier_tag(tier: String) -> String:
	return SourceTag.ESTIMATE if tier.contains("character") or tier.contains("estimat") else SourceTag.DERIVED


## The weakest of several tags (a figure is only as sound as the weakest thing it uses). Tags are in `SourceTag.STRENGTH` order.
static func weakest_tag(tags: Array) -> String:
	var out := SourceTag.MEASURED
	for t in tags:
		var tag := SourceTag.truth(str(t))
		if SourceTag.STRENGTH.find(tag) < SourceTag.STRENGTH.find(out):
			out = tag
	return out
