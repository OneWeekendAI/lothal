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
## Crash SPEED is `CrashImpact`'s and is not repeated. Strength is the material's tensile figure (materials.json), characteristic, as
## everywhere else on the tab: no flexural figure is sourced for carbon plate. No stress concentration at slot ends.

const GRAVITY := CrashImpact.STANDARD_GRAVITY

const HOVER := "hover"
const FULL := "full"
const PULL := "pull"
const LANDING := "landing"
const ONE_ARM := "one_arm"
const TWIST := "twist"
const OWN := "own"
const IDS := [HOVER, FULL, PULL, LANDING, ONE_ARM, TWIST, OWN]
const LABELS := {
	HOVER: "Hovering", FULL: "Full throttle", PULL: "Hard turn or pull-out", LANDING: "Flat landing",
	ONE_ARM: "One arm hits first", TWIST: "Twist and sideways push", OWN: "Your own push"}

const UP := "up"
const DOWN := "down"
const SIDE := "side"
const DIRECTIONS := [UP, DOWN, SIDE]

## Said beside the answer of both landing cases: the force is the most it could be, not a prediction.
const WORST_CASE_NOTE := "Worst case: hard ground, and the arms take all of it. The body, battery and motors would soak up some in a real landing, so the real push is smaller."

const NOT_BUILD := "not computed: needs a complete build (its weight and thrust)"

## What the Arms tab remembers between visits: the case chosen and every input typed. Static, so it outlives the page.
static var chosen := {}


static func default_inputs() -> Dictionary:
	return {"case": FULL, "drop_cm": 50.0, "travel_mm": 0.0, "pull_g": 0.0, "side_n": 0.0, "own_n": 10.0, "own_dir": UP, "own_all": false}


static func remembered() -> Dictionary:
	var out := default_inputs()
	for key in chosen:
		out[key] = chosen[key]
	return out


static func remember(key: String, value: Variant) -> void:
	chosen[key] = value


static func forget() -> void:
	chosen = {}


## Which inputs a case asks for, as `[{key, label, unit, min, max, step}]`.
static func inputs_of(id: String) -> Array:
	match id:
		LANDING, ONE_ARM:
			var rows: Array = [{"key": "drop_cm", "label": "Drop height", "unit": "cm", "min": 0.0, "max": 500.0, "step": 1.0}]
			rows.append({"key": "travel_mm", "label": "Landing part's travel (0 = none)", "unit": "mm", "min": 0.0, "max": 100.0, "step": 1.0})
			return rows
		PULL:
			return [{"key": "pull_g", "label": "Pull (0 = as hard as the motors can)", "unit": "g", "min": 0.0, "max": 60.0, "step": 0.5}]
		TWIST:
			return [{"key": "side_n", "label": "Sideways push at the motor (0 = one arm's share of the weight)", "unit": "N", "min": 0.0, "max": 500.0, "step": 0.5}]
		OWN:
			return [{"key": "own_n", "label": "Force", "unit": "N", "min": 0.0, "max": 2000.0, "step": 1.0}]
	return []


# ---------------------------------------------------------------------------
# What the build gives
# ---------------------------------------------------------------------------

## The numbers a build supplies: `{known, reason, mass_kg, weight_n, arms, motors_per_arm, peak_total_n, peak_per_arm_n, twr,
## torque_nm}`. `torque_nm` is the motor torque reaction on one arm at full throttle (the pair's two reactions added, as the app flies a
## coaxial pair as one thruster: `Build.lumped_k_q`).
static func context_of_build(build: Build) -> Dictionary:
	var out := {"known": false, "reason": NOT_BUILD, "mass_kg": 0.0, "weight_n": 0.0, "arms": 0, "motors_per_arm": 1,
		"peak_total_n": 0.0, "peak_per_arm_n": 0.0, "twr": 0.0, "torque_nm": 0.0}
	if build == null or not build.absent.is_empty() or build.mass_properties == null:
		return out
	var count := maxi(build.geometry.count, 1)
	var peak := float(build.peak_thrust()["thrust_n"])
	var weight := build.weight_n()
	if peak <= 0.0 or weight <= 0.0:
		return out
	out["known"] = true
	out["reason"] = ""
	out["mass_kg"] = build.mass_properties.total_mass_kg
	out["weight_n"] = weight
	out["arms"] = count
	out["motors_per_arm"] = build.motors_per_arm()
	out["peak_total_n"] = peak
	out["peak_per_arm_n"] = peak / float(count)
	out["twr"] = peak / weight
	var lumped_kt := build.lumped_k_t()
	if lumped_kt > 0.0:
		out["torque_nm"] = float(out["peak_per_arm_n"]) * build.lumped_k_q() / lumped_kt
	return out


## A context from plain numbers, for callers and tests that have no build.
static func context_of(mass_kg: float, arms: int, peak_total_n: float, torque_nm: float = 0.0, motors_per_arm: int = 1) -> Dictionary:
	var weight := mass_kg * GRAVITY
	return {"known": mass_kg > 0.0 and arms > 0, "reason": "" if mass_kg > 0.0 and arms > 0 else NOT_BUILD,
		"mass_kg": mass_kg, "weight_n": weight, "arms": arms, "motors_per_arm": motors_per_arm,
		"peak_total_n": peak_total_n, "peak_per_arm_n": peak_total_n / float(maxi(arms, 1)),
		"twr": peak_total_n / weight if weight > 0.0 else 0.0, "torque_nm": torque_nm}


# ---------------------------------------------------------------------------
# The cases
# ---------------------------------------------------------------------------

static func _record(id: String, direction: String, where: String, formula: String, tag: String) -> Dictionary:
	return {"id": id, "label": LABELS.get(id, id), "known": true, "reason": "", "forces": [], "direction": direction, "where": where,
		"formula": formula, "inputs": [], "assumptions": [], "tag": tag, "warnings": [], "torque_nm": 0.0, "upper_limit": false, "worst_case": ""}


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


## d. Flat landing: every arm meets the ground together and the aircraft stops through all of them. The force on each arm is its
## share of the total, in proportion to its stiffness.
static func flat_landing(ctx: Dictionary, arms: Array, drop_cm: float, travel_mm: float = 0.0) -> Dictionary:
	var rec := _record(LANDING, UP, "at the motor end of every arm",
		"The aircraft's fall energy (weight x drop height) is taken up by the arms bending like springs, as stiff as each arm is. The harder the arms, the harder the hit.",
		SourceTag.ESTIMATE)
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE_NOTE
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var k_total := total_stiffness(arms, int(ctx["arms"]))
	if k_total <= 0.0:
		return _fail(rec, "not computed: the arms' stiffness could not be worked out (no arm beam on this frame)")
	var total := impact_force_n(float(ctx["mass_kg"]), k_total, drop_cm * 0.01, travel_mm * 0.001)
	var forces: Array = []
	for a in arms:
		forces.append(total * float(a.get("k_up", 0.0)) / k_total)
	rec["forces"] = forces
	rec["inputs"] = [_input("Drop height", drop_cm, "cm", "your input"), _input("Landing part's travel", travel_mm, "mm", "your input"),
		_input("Aircraft mass", float(ctx["mass_kg"]), "kg", "from the build"), _input("All arms' stiffness", k_total, "N/m", "from each arm's bending"),
		_input("Total push on the ground", total, "N", "worked out")]
	rec["assumptions"] = ["All the stopping is done by the arms and the landing part: a rigid centre body and ground, no prop or battery give, no damping. This is a rough upper estimate of the force.",
		"A landing part with travel is taken to give at one steady force over that travel.",
		"Dropped from exactly 0 cm the aircraft just rests: its weight."]
	return rec


## e. One arm hits first: the same drop, the whole aircraft's fall energy through that one arm's tip.
static func one_arm_first(ctx: Dictionary, arms: Array, drop_cm: float, travel_mm: float = 0.0) -> Dictionary:
	var rec := _record(ONE_ARM, UP, "at the motor end of the arm that hits",
		"The same drop, but only one arm touches first, so all of the fall energy goes into bending that one arm.", SourceTag.ESTIMATE)
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE_NOTE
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


## f. Twist: the motor's torque reaction at full throttle turns the arm about its own length, and a sideways push at the motor end
## bends it the other way. `side_n` of 0 means one arm's share of the aircraft's weight.
static func twist(ctx: Dictionary, arms: Array, side_n: float = 0.0) -> Dictionary:
	var rec := _record(TWIST, SIDE, "at the motor end of every arm",
		"The motor's torque at full throttle twists the arm along its length. A sideways push at the motor bends it flat-wise, about its stiff direction.",
		SourceTag.ESTIMATE)
	if not bool(ctx["known"]):
		return _fail(rec, str(ctx["reason"]))
	var push := side_n if side_n > 0.0 else float(ctx["weight_n"]) / float(ctx["arms"])
	rec["torque_nm"] = float(ctx["torque_nm"])
	rec["inputs"] = [_input("Sideways push", push, "N", "your input" if side_n > 0.0 else "one arm's share of the weight"),
		_input("Motor torque at full throttle", float(ctx["torque_nm"]), "N·m", "from the build")]
	rec["assumptions"] = ["The torque and the push are taken together on the arm that carries the most.",
		"The twist angle uses the same stand-in shear stiffness as the 'Twist per N·m' row (a fraction of the material's stiffness, not a measured value), so it is an estimate. How many times over the twist holds needs a sourced shear strength; where materials.json has none, that part is not computed."]
	return _same(rec, arms, push)


## g. Your own push: a force, a direction, on one arm (each, one at a time) or all.
static func own_push(arms: Array, force_n: float, direction: String, all_arms: bool) -> Dictionary:
	var rec := _record(OWN, direction, "at the motor end of every arm" if all_arms else "at the motor end of one arm",
		"The force you typed, pushing %s at the motor end." % {UP: "up", DOWN: "down", SIDE: "sideways"}.get(direction, direction), SourceTag.DERIVED)
	rec["inputs"] = [_input("Force", force_n, "N", "your input")]
	rec["assumptions"] = ["On one arm, the others carry nothing." if not all_arms else "The same force on every arm."]
	return _same(rec, arms, force_n)


## Any case by id; `inputs` is `default_inputs()` with changes.
static func case_of(id: String, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	match id:
		HOVER: return hover(ctx, arms)
		FULL: return full_throttle(ctx, arms)
		PULL: return pull_out(ctx, arms, float(inputs.get("pull_g", 0.0)))
		LANDING: return flat_landing(ctx, arms, float(inputs.get("drop_cm", 0.0)), float(inputs.get("travel_mm", 0.0)))
		ONE_ARM: return one_arm_first(ctx, arms, float(inputs.get("drop_cm", 0.0)), float(inputs.get("travel_mm", 0.0)))
		TWIST: return twist(ctx, arms, float(inputs.get("side_n", 0.0)))
		OWN: return own_push(arms, float(inputs.get("own_n", 0.0)), str(inputs.get("own_dir", UP)), bool(inputs.get("own_all", false)))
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
			continue
		var beam: ArmBeam = a["beam"]
		var plate: Dictionary = document.plates[int(a["index"])]
		var hold := ArmClamp.hold(document, plate)
		var stations := PackedFloat64Array()
		for s in beam.profile_s_m:
			stations.append(s * 1000.0)
		var grip: Vector2 = hold["clamp"]
		var tip: Vector2 = hold["tip"]
		var side := ArmProfile.side_section_flat(plate.get("outline", PackedFloat64Array()), plate.get("holes", []),
			grip.x, grip.y, tip.x, tip.y, AirframeDocument.plate_thickness_mm(plate), stations)
		by_group[g] = out.size()
		out.append({"name": str(a["name"]), "count": 1, "kind": "plate", "beam": beam, "side": side,
			"k_up": beam.k_tip_n_per_m(), "k_side": _side_stiffness(beam, side), "weakest": false})
	var weakest_group := int(measured["arms"][int(measured["weakest"])]["group"]) if int(measured["weakest"]) >= 0 else -1
	if weakest_group >= 0 and by_group.has(weakest_group):
		out[int(by_group[weakest_group])]["weakest"] = true
	return out


## The one distinct arm of a tube frame, or [] when the frame's tube model cannot be evaluated.
static func tube_arm(frame: Dictionary, materials: FrameMaterials, tip_mass_kg: float, count: int) -> Array:
	if not TubeBeam.applies(frame):
		return []
	var model: Dictionary = frame["arm_model"]
	var side := side_model(model)
	return [{"name": "tube arm", "count": maxi(count, 1), "kind": "tube", "model": model, "side_model": side, "materials": materials,
		"tip_mass_kg": tip_mass_kg, "k_up": float(TubeBeam.analyse(model, materials, tip_mass_kg)["k_tip_n_per_m"]),
		"k_side": float(TubeBeam.analyse(side, materials, tip_mass_kg)["k_tip_n_per_m"]), "weakest": true}]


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

## `{known, reason, force_n, direction, moment_nm, stress_mpa, where, where_mm, in_cut, tip_m, strength_mpa, strength_known, times,
## breaks_first, tier}` for `force_n` on `arm` in `direction`. `times` is the breaking load over the force (INF with no force);
## 0 and `strength_known` false when the material states no strength: "not answerable", never "fine".
static func apply(arm: Dictionary, force_n: float, direction: String) -> Dictionary:
	var out := {"known": false, "reason": "", "force_n": force_n, "direction": direction, "moment_nm": 0.0, "stress_mpa": 0.0,
		"where": "", "where_mm": 0.0, "in_cut": false, "tip_m": 0.0, "strength_mpa": 0.0, "strength_known": false,
		"times": 0.0, "breaks_first": "", "tier": SourceTag.DERIVED}
	if arm.is_empty() or str(arm.get("kind", "")) == "":
		out["reason"] = "not computed: this frame has no arm beam to push on (a one-piece moulded frame has no arm of its own)"
		return out
	if str(arm["kind"]) == "plate":
		return _apply_plate(arm, out)
	return _apply_tube(arm, out)


static func _times(strength_known: bool, force_n: float, break_n: float) -> float:
	if not strength_known:
		return 0.0
	return INF if force_n <= 0.0 else break_n / force_n


static func _apply_plate(arm: Dictionary, out: Dictionary) -> Dictionary:
	var beam: ArmBeam = arm["beam"]
	var f: float = out["force_n"]
	var side := str(out["direction"]) == SIDE
	var strength_pa := beam.materials.strength_mpa(beam.material_id) * 1.0e6 if beam.materials != null else 0.0
	var per_n := 0.0
	var at := 0
	var inertia: PackedFloat64Array = (arm["side"] as Dictionary)["i_m4"]
	var far: PackedFloat64Array = (arm["side"] as Dictionary)["c_m"]
	if side and inertia.size() != beam.profile_s_m.size():
		out["reason"] = "not computed: the arm's sideways section could not be measured"
		return out
	for i in beam.profile_s_m.size():
		var s: float = beam.profile_s_m[i]
		if s >= beam.length_m:
			continue
		var v := (beam.length_m - s) * far[i] / inertia[i] if side else beam.bending_stress_pa(1.0, s)
		if v > per_n:
			per_n = v
			at = i
	if per_n <= 0.0:
		out["reason"] = "not computed: no section of this arm could be measured"
		return out
	out["known"] = true
	out["moment_nm"] = f * beam.length_m
	out["stress_mpa"] = f * per_n * 1.0e-6
	out["where_mm"] = beam.profile_s_m[at] * 1000.0
	out["where"] = "at the grip" if float(out["where_mm"]) < 0.5 else "%.0f mm beyond the grip" % float(out["where_mm"])
	if at < beam.profile_gross_b_m.size() and beam.profile_gross_b_m[at] - beam.profile_b_m[at] > 1.0e-9:
		out["in_cut"] = true
		out["where"] += ", where a slot or hole is cut"
	var k: float = arm["k_side"] if side else arm["k_up"]
	out["tip_m"] = f / k if k > 0.0 else 0.0
	out["strength_mpa"] = strength_pa * 1.0e-6
	out["strength_known"] = strength_pa > 0.0
	out["times"] = _times(strength_pa > 0.0, f, strength_pa / per_n)
	out["breaks_first"] = "the arm at its weakest section" if strength_pa > 0.0 else "not computed: no strength figure for this material"
	out["tier"] = ArmStrength.strength_tier_of(beam.materials, beam.material_id)
	return out


static func _apply_tube(arm: Dictionary, out: Dictionary) -> Dictionary:
	var model: Dictionary = arm["side_model"] if str(out["direction"]) == SIDE else arm["model"]
	var mats: FrameMaterials = arm["materials"]
	var f: float = out["force_n"]
	var rows := TubeBeam.strength(model, mats, f)
	if rows.is_empty():
		out["reason"] = "not computed: this tube arm could not be measured"
		return out
	var worst := rows[0] as Dictionary
	for r in rows:
		if float(r["stress_mpa"]) > float(worst["stress_mpa"]):
			worst = r
	out["known"] = true
	out["moment_nm"] = float(rows[0]["moment_nm"])
	out["stress_mpa"] = float(worst["stress_mpa"])
	out["where"] = "at the %s" % str(worst["where"])
	out["where_mm"] = float(worst["station_mm"])
	var k: float = arm["k_side"] if str(out["direction"]) == SIDE else arm["k_up"]
	out["tip_m"] = f / k if k > 0.0 else 0.0
	var known := bool(worst["strength_known"])
	out["strength_known"] = known
	out["strength_mpa"] = float(worst["stress_mpa"]) * float(worst["safety_factor"]) if known and float(worst["safety_factor"]) > 0.0 else 0.0
	var times := INF if f <= 0.0 else float(worst["safety_factor"])
	var first := "the tube at the %s" % str(worst["where"])
	for r in rows:
		if str(r["rated"]) == "checked" and f > 0.0 and float(r["rated_factor"]) < times:
			times = float(r["rated_factor"])
			first = "the joint at the %s (its rated moment)" % str(r["where"])
	out["times"] = times if known or str(first).begins_with("the joint") else 0.0
	out["breaks_first"] = first if known or str(first).begins_with("the joint") else "not computed: no strength figure for this material"
	out["tier"] = str(worst["tier"])
	return out


## The twist part of case f for one arm: `{known, torque_nm, shear_mpa, twist, holds}` where `twist` and `holds` are words (a figure,
## or "not sourced" when materials.json holds no shear modulus / shear strength for the material). The shear stress is closed-form
## geometry: a thin plate 3 T / (b t^2); a round tube T r / J with J = 2 I; a rectangular tube T / (2 A_m t) (Bredt).
static func twist_of(arm: Dictionary, torque_nm: float) -> Dictionary:
	var out := {"known": false, "torque_nm": torque_nm, "shear_mpa": 0.0, "twist": "not sourced", "holds": "not sourced", "twist_tag": SourceTag.NOT_SOURCED}
	if arm.is_empty() or str(arm.get("kind", "")) == "":
		return out
	var tau := 0.0
	var mat_id := ""
	var mats: FrameMaterials = null
	var length_m := 0.0
	var j_m4 := 0.0
	if str(arm["kind"]) == "plate":
		var beam: ArmBeam = arm["beam"]
		var b := beam.width_at(0.0)
		tau = 3.0 * torque_nm / (b * beam.thickness_m * beam.thickness_m) if b > 0.0 else 0.0
		j_m4 = b * pow(beam.thickness_m, 3.0) / 3.0
		mat_id = beam.material_id
		mats = beam.materials
		length_m = beam.length_m
		# The angle is the Arms tab's own "Twist per N·m" times the torque: the same shear stiffness, a stand-in fraction of the
		# material's Young's modulus (`ArmBeam.torsion_deg`, tier "characteristic"), so the same estimate tag. One answer.
		var spun: Dictionary = beam.torsion_deg(torque_nm)
		out["twist"] = "%.2f°" % float(spun["twist_deg"])
		out["twist_tag"] = SourceTag.truth(str(spun["tier"]))
	else:
		var model: Dictionary = arm["model"]
		var sec := ArmSection.section_at(model, 0.0)
		match str(sec.get("kind", "")):
			ArmSection.KIND_ROUND:
				j_m4 = 2.0 * ArmSection.second_moment_m4(sec)
				tau = torque_nm * float(sec["od_mm"]) * 0.5e-3 / j_m4 if j_m4 > 0.0 else 0.0
			ArmSection.KIND_RECT:
				var t := float(sec["wall_mm"]) * 1.0e-3
				var am := (float(sec["width_mm"]) * 1.0e-3 - t) * (float(sec["height_mm"]) * 1.0e-3 - t)
				tau = torque_nm / (2.0 * am * t) if am > 0.0 and t > 0.0 else 0.0
			ArmSection.KIND_PLATE:
				var tt := float(sec["thickness_mm"]) * 1.0e-3
				var bb := float(sec["width_mm"]) * 1.0e-3
				tau = 3.0 * torque_nm / (bb * tt * tt) if bb > 0.0 and tt > 0.0 else 0.0
				j_m4 = bb * tt * tt * tt / 3.0
		mats = arm["materials"]
		mat_id = str(model.get("material_id", ""))
		length_m = ArmSection.length_mm(model) * 1.0e-3
	out["known"] = tau > 0.0 or torque_nm <= 0.0
	out["shear_mpa"] = tau * 1.0e-6
	if mats != null and mat_id != "":
		var g := mats.shear_modulus_gpa(mat_id)
		if is_finite(g) and g > 0.0 and j_m4 > 0.0:
			out["twist"] = "%.2f°" % rad_to_deg(torque_nm * length_m / (g * 1.0e9 * j_m4))
		var ss := mats.shear_strength_mpa(mat_id)
		if is_finite(ss) and ss > 0.0 and tau > 0.0:
			out["holds"] = "%.1f times over" % (ss * 1.0e6 / tau)
	return out


## The whole answer for a case: `{case, arms: [{arm, force_n, result, twist}], worst}`. `arms` are arm models (`plate_arms`,
## `tube_arm`); an empty list (a moulded frame) still gives the case's forces.
static func evaluate(id: String, ctx: Dictionary, arms: Array, inputs: Dictionary) -> Dictionary:
	var models := arms if not arms.is_empty() else [{}]
	var rec := case_of(id, ctx, models, inputs)
	var rows: Array = []
	var worst := -1
	var worst_times := INF
	for i in models.size():
		var arm: Dictionary = models[i]
		var force := float(rec["forces"][i]) if bool(rec["known"]) else 0.0
		var direction := str(rec["direction"])
		var res := apply(arm, force, direction) if bool(rec["known"]) else {"known": false, "reason": str(rec["reason"])}
		var row := {"arm": arm, "force_n": force, "result": res, "twist": {}}
		if id == TWIST and bool(rec["known"]):
			row["twist"] = twist_of(arm, float(rec["torque_nm"]))
		rows.append(row)
		if bool(res.get("known", false)) and bool(res.get("strength_known", false)) and float(res["times"]) < worst_times:
			worst_times = float(res["times"])
			worst = i
	return {"case": rec, "arms": rows, "worst": worst}


## Plain words for "holds N times over", for a reader who has never met a safety factor.
static func times_words(times: float, strength_known: bool, upper_limit: bool = false) -> String:
	if not strength_known:
		return "not computed: no strength figure for this material"
	if is_inf(times):
		return "no push, so nothing to hold"
	if times >= 1.0:
		return "holds %.1f times over (the arm breaks at a push %.1f times bigger)" % [times, times]
	if upper_limit:
		return "could break: this worst-case push is %.1f times what the arm can take" % (1.0 / times)
	return "breaks: this push is %.1f times what the arm can take" % (1.0 / times)
