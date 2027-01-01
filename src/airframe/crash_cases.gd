class_name CrashCases
extends RefCounted
## Crashes (frame work item 9): a hit at a chosen SPEED and direction, what it does to every part, the order parts fail in, and what to replace.
## No UI here (the screen is `CrashView`).
##
## ## The impact model (one model, every horizontal crash)
##
## THE DECIDED FORCE: the aircraft of mass `m` arriving at speed `v` is stopped over a crush (stopping) distance `d`, everything that gives
## in series (prop, motor bell, arm, clamp, the ducts or cage, the obstacle). The work the impact force does over d equals the kinetic
## energy; taking the force as rising like a spring over d, its peak at the end of the crush is
##
##     F = m v^2 / d                (1/2 F d = 1/2 m v^2, Engineering ToolBox eq. 1 and 2b)
##
## Source (opened 2026-12-23): https://www.engineeringtoolbox.com/impact-force-d_1780.html: eq. (1) E = 1/2 m v^2; eq. (2b) W = 1/2 Fmax s
## ("the work made by the impact force slowing down the moving object equals to the work done by a spring force"). Its eq. (3b), a force
## held constant over the crush, gives half of this (Favg = 1/2 m v^2 / s); the peak, the larger, is used: the parts fail at the peak.
## So speed doubling QUADRUPLES the force.
##
## THE DEFAULT d IS DERIVED, NOT MEASURED ON THIS FRAME: from the one crash measurement found, Mili et al., "From Bench to Flight: Translating
## Drone Impact Tests into Operational Safety Limits" (arXiv 2602.05922, https://arxiv.org/html/2602.05922v1, opened 2026-12-23): a DJI
## Avata, 410 g (their Table I), flown into a wall on three load cells at "a speed between 3 - 4m/s", peaked at 230.4 +- 27.3 N (Table II,
## Avata-0 deg). With the middle of the speed range, 3.5 m/s: d = m v^2 / F_peak = 0.410 x 3.5^2 / 230.4 = 21.8 mm (16.0 mm at 3 m/s,
## 28.5 mm at 4 m/s). The Avata has ducts (prop guards) and a nylon-glass frame: this is derived from a ducted DJI Avata, not a bare carbon
## frame, which may stop in less and so take more. A guess with its provenance, and the user sets their own d (`evaluate`'s `crush_mm`).
##
## THE UPPER BOUND, AND THE CAP: the rigid-contact figure, F = v sqrt(k m), where the touching arms are the only spring (everything else
## rigid: "if nothing gives but the arm"). It is shown beside the decided force as `upper_bound_n`. The arm's own bend is in series with the
## crush, so the force can never pass what the arm alone allows: the decided force is min(m v^2 / d, v sqrt(k m)). When the bound is the
## smaller (a heavy aircraft on the default d, or a very short d) the row says "capped: the arm alone stops it within d"; the user's d is
## kept as entered (never clamped), only the force is capped. `uncapped_n` keeps m v^2 / d.
##
## Spring energy for the bound: (1/2) m v^2 = (1/2) k s^2 and F = k s give F = v sqrt(k m) (the same Engineering ToolBox page, eq. 2b; the
## same energy method as `CrashImpact`, https://en.wikipedia.org/wiki/Harmonic_oscillator). The springs are the parts' OWN stiffnesses: an
## arm's sideways tip stiffness (`k_side`, PushCases) and, along its length, E A / L integrated over the arm's net section (`axial_stiffness`).
## The decided force is SHARED between the touching arms in proportion to those stiffnesses (parallel springs), so they still decide who
## carries what, but not how much there is in all.
##
## ## Nose and side hits (horizontal: no gravity work, so F is exactly proportional to v)
##
## The aircraft moves along `d` (nose: forward, plan -v; side: to the right, plan +u) into a flat rigid obstacle. WHAT TOUCHES FIRST is read
## from the drawing in plan: each arm end reaches tip.d plus the prop's radius (the prop disc, when the build gives the prop), each body plate
## (side plates of a camera cage included) reaches the furthest point of its plan outline along d. Ties within `BodyPlates.GAP_EPS_MM`.
##   - ARM ENDS FIRST: the arm ends that touch stop the whole aircraft over the crush d: F = m v^2 / d in all. An arm at
##     angle phi to d, sideways stiffness k_s and stiffness along its length k_a, is a spring along d of k = 1 / (cos^2 phi / k_a + sin^2 phi / k_s)
##     (the two directions are independent springs at its tip; its compliance along d is the sum of their compliances projected on d). The
##     touching arms act in parallel: K = sum k, each arm's share F_i = F k_i / K (the bound: v sqrt(K m)). Its bending part F_i sin phi bends it sideways
##     (that is what the arms, joints, body and hardware are checked under, through `PushCases.evaluate_record`, so the figures agree with the
##     other tabs); its along-arm part F_i cos phi compresses it (`CrashReport` adds it to the bending stress).
##   - A BODY PLATE FIRST: the plate stops the body over the crush d, F = m v^2 / d, a slowing of v^2 / d. Each arm end (motor and prop) is
##     slowed with it through its arm: m_tip v^2 / d bends the arm along d, no more than k g once the end has moved the gap g to the obstacle too
##     (the bound: its own mass on its own spring, v sqrt(k m_tip); the same contact model as the flat landing's bottom plate first).
##
## ## Prop or arm-end hit (one arm, square on)
##
## One arm end strikes a post moving square to the arm in the plane (phi = 90 degrees, all bending): F = m v^2 / d (bound v sqrt(k_s m)), the whole
## aircraft's mass on that one arm, the worst case (as `PushCases.one_arm_first` does for a drop). Every distinct arm is given the force it would take were it
## the one hit, so each is read at its own worst.
##
## ## Landings at a speed
##
## The flat, two-arm and one-arm landings are the existing push cases, from the drop height that free fall turns into that speed,
## h = v^2 / (2 g) (no drag; g standard, `CrashImpact.STANDARD_GRAVITY`). So a landing on this screen is the same figure as the same drop on the
## Arms tab, on that tab's rigid-contact model (the crush distance is NOT applied to landings: open, see the handover). Gravity's work while the arm bends is kept there (F = m g + sqrt((m g)^2 + k m v^2)), so a landing load is NOT exactly proportional
## to speed; the horizontal hits are.

## The speed the Crashes block starts on, m/s, and the one the Tests tab reads its crash rows at.
const START_MS := 5.0
const NOSE := "crash_nose"
const SIDE_HIT := "crash_side"
const PROP_HIT := "crash_prop"
const IDS := [NOSE, SIDE_HIT, PROP_HIT, PushCases.LANDING, PushCases.TWO_ARM, PushCases.ONE_ARM]
const LABELS := {NOSE: "Nose hit", SIDE_HIT: "Side hit", PROP_HIT: "Prop or arm-end hit", PushCases.LANDING: "Flat landing",
	PushCases.TWO_ARM: "Two arms land first", PushCases.ONE_ARM: "One arm lands first"}
const HORIZONTAL := [NOSE, SIDE_HIT, PROP_HIT]

## Speeds offered as buttons. PRESETS, NOT DATA: round numbers to start from, not measured crash speeds; the speed box takes any value.
const PRESETS_MS := [2.0, 5.0, 10.0, 20.0]
const PRESET_NOTE := "Presets are round numbers to start from, not measured crash speeds."
const SPEED_MIN_MS := 0.0
const SPEED_MAX_MS := 100.0

const SOURCE := "https://www.engineeringtoolbox.com/impact-force-d_1780.html"
const SOURCE_TEXT := "F = m v^2 / d: the work of the impact force over the crush d, 1/2 F d, equals the kinetic energy 1/2 m v^2 (Engineering ToolBox, Impact Force, eq. 1 and 2b, https://www.engineeringtoolbox.com/impact-force-d_1780.html, opened 2026-12-23). Upper bound v sqrt(k m): the same energy into the arm alone as the spring."
const LANDING_SOURCE_TEXT := "Landings: the Arms tab's drop model, F = m g + sqrt((m g)^2 + k m v^2), the arm the spring (the crush distance is not applied to landings)."

## THE DEFAULT CRUSH DISTANCE, DERIVED (see the header): Mili et al., arXiv 2602.05922, DJI Avata 410 g (Table I), 3 to 4 m/s, peak 230.4 N
## (Table II, Avata-0 deg). The middle of the speed range is used.
const AVATA_MASS_KG := 0.410
const AVATA_SPEED_MS := 3.5
const AVATA_PEAK_N := 230.4
const CRUSH_SOURCE := "https://arxiv.org/html/2602.05922v1"
const CRUSH_NOTE := "Default 21.8 mm, derived from a ducted DJI Avata, not a bare carbon frame: 410 g at 3 to 4 m/s (3.5 used) peaked at 230 N on a load-cell wall (Mili et al., arXiv 2602.05922, Tables I and II); d = m v^2 / F. A guess: set your own."
const UPPER_LABEL := "if nothing gives but the arm"
## Which model each crash is on (item 9c), said on the screen: the landings keep the Arms tab's ticked drop model, the hits are new.
const MODEL_LANDING := "from the landing model (items 3-8)"
const MODEL_STOPPING := "from the stopping-distance model"
const SCALING_NOTE := "Why landings and hits scale differently: a landing is the arm alone acting as the spring, so its push grows about in step with speed (F = m g + sqrt((m g)^2 + k m v^2)); a hit is stopped over a fixed crush distance, so its push grows with speed squared (F = m v^2 / d, capped by the arm's own bound)."


## The model line for crash `id`.
static func model_label(id: String) -> String:
	return MODEL_STOPPING if id in HORIZONTAL else MODEL_LANDING


const CAPPED := "capped: the arm alone stops it within d"
const NO_CRUSH := "not calculated: a crush distance of 0 mm or less gives no finite force; set one above 0"


## THE CRUSH DISTANCE THE USER TYPED rides the project file (item 9c): the mission block's "crash" entry, {"crush_mm": d}, sparse (absent
## is the derived default, so every file written before it opens on 21.8 mm). The open project's session binds the writer (`bind_store`),
## as `PushCases` does for the push case; a reopened project, and a reopened Arms sheet, come back on the d that was typed. Kept as
## entered: a finite number of any sign is restored as it is (0 or less then says it cannot be worked out); only a non-number is dropped.
static var saved_crush_mm := NAN
static var store := Callable()


static func crash_saved() -> Dictionary:
	return {} if is_nan(saved_crush_mm) else {"crush_mm": saved_crush_mm}


## The typed d (NAN: back to the derived default), written through to the bound project.
static func remember_crush(mm: float) -> void:
	saved_crush_mm = mm if is_finite(mm) else NAN
	if store.is_valid():
		store.call(crash_saved())


## What a file's "crash" entry holds, read back: the d when it is a finite number, else the default (NAN).
static func crush_of(data: Variant) -> float:
	if data is Dictionary:
		var v: Variant = (data as Dictionary).get("crush_mm", null)
		if (v is float or v is int) and is_finite(float(v)):
			return float(v)
	return NAN


static func bind_crash_store(writer: Callable, data: Dictionary) -> void:
	store = Callable()
	saved_crush_mm = crush_of(data)
	store = writer


static func forget_crash() -> void:
	saved_crush_mm = NAN


## The default crush distance, mm: d = m v^2 / F_peak from the Avata measurement (21.8 mm).
static func default_crush_mm() -> float:
	return AVATA_MASS_KG * AVATA_SPEED_MS * AVATA_SPEED_MS / AVATA_PEAK_N * 1000.0


## The decided force of a mass `m_kg` at `speed_ms` stopped over `crush_mm`: F = m v^2 / d (N).
static func crush_force(m_kg: float, speed_ms: float, crush_mm: float) -> float:
	return m_kg * speed_ms * speed_ms / (crush_mm * 1.0e-3)
const WORST_CASE := "The push is set by the crush distance: how far the aircraft travels from first touch to stopped. A shorter crush is a harder hit. The upper bound takes the arm as the only part that gives; props, motors, ducts and the obstacle all give more, so the real push is below it."
const TOUCH_ARMS := "arm ends"
const TOUCH_BODY := "body plate"

const NO_STIFFNESS := "not calculated: the arm's stiffness could not be worked out (no arm beam on this frame)"


## What a crash needs from a build: the push context (`PushCases.context_of_build` with the motor, `JointStrength.with_motor`) and the
## prop radius, camera mass and battery mass, each with where it came from (0 / -1 when the build does not give it).
static func context(build: Build) -> Dictionary:
	var ctx := JointStrength.with_motor(PushCases.context_of_build(build), build)
	ctx["prop_radius_mm"] = -1.0
	ctx["camera_mass_kg"] = 0.0
	ctx["battery_mass_kg"] = 0.0
	if build == null:
		return ctx
	var dia := float(build.propeller.get("specs", {}).get("diameter_inches", 0.0))
	if dia > 0.0:
		ctx["prop_radius_mm"] = dia * 25.4 * 0.5
	var cam: Dictionary = build.components.get("camera", {})
	if not cam.is_empty() and float(cam.get("mass_g", 0.0)) > 0.0:
		ctx["camera_mass_kg"] = float(cam["mass_g"]) / 1000.0
		ctx["camera_name"] = str(cam.get("name", cam.get("id", "camera")))
	if not build.battery.is_empty() and float(build.battery.get("mass_g", 0.0)) > 0.0:
		ctx["battery_mass_kg"] = float(build.battery["mass_g"]) / 1000.0
	# A tube-arm frame's spare arm: the tube's own mass from its section and density, and the joint on it (`FittedFrame.tube_arm_figures`).
	ctx["tube_arm"] = FittedFrame.tube_arm_figures(build.frame) if build.frame is Dictionary else {}
	if not (ctx["tube_arm"] as Dictionary).is_empty():
		var joints := ArmJoint.joints_of(build.frame.get("arm_model", {}))
		var root: Dictionary = joints[0] if not joints.is_empty() else {}
		ctx["tube_arm"]["joint_kind"] = str(root.get("kind", ""))
		ctx["tube_arm"]["joint_tier"] = str(root.get("tier", ""))
		ctx["tube_arm"]["text"] = FittedFrame.tube_arm_text(build.frame)
	return ctx


## The drop height (cm) that free fall turns into `speed_ms`.
static func drop_cm_of(speed_ms: float) -> float:
	return speed_ms * speed_ms / (2.0 * CrashImpact.STANDARD_GRAVITY) * 100.0


## The direction of travel in plan (front is plan -v, right is plan +u, as `PushCases.side_members`).
static func direction_of(id: String) -> Vector2:
	return Vector2(0.0, -1.0) if id == NOSE else Vector2(1.0, 0.0)


## The unit axis (grip to motor end, plan) of each instance of `model`, in `tips` order. A plate arm reads its own drawing (`ArmClamp.hold`);
## a tube arm runs out from the frame centre (its hub is the centre).
static func axes_of(document: AirframeDocument, model: Dictionary) -> Array:
	var out: Array = []
	var tips: Array = model.get("tips", [])
	var plates: Array = model.get("plates", [])
	for k in tips.size():
		var tip: Vector2 = tips[k]
		var root := Vector2.ZERO
		if document != null and k < plates.size():
			var hold := ArmClamp.hold(document, document.plates[int(plates[k])])
			if bool(hold.get("ok", false)) or (hold["clamp"] as Vector2) != Vector2.ZERO:
				root = hold["clamp"]
		var axis := tip - root
		out.append(axis.normalized() if axis.length() > 0.0 else Vector2.RIGHT)
	return out


## Stiffness along the arm, N/m: 1 / integral(ds / (E b(s) t)) over the free length, b the net width at each station (`ArmBeam`).
## 0 when it cannot be worked out (a tube arm: its sections are not read here).
static func axial_stiffness(model: Dictionary) -> float:
	if str(model.get("kind", "")) != "plate":
		return 0.0
	var beam: ArmBeam = model.get("beam")
	if beam == null or beam.youngs_modulus_pa() <= 0.0 or beam.thickness_m <= 0.0:
		return 0.0
	var s := beam.profile_s_m
	var b := beam.profile_b_m
	if s.size() < 2 or b.size() != s.size():
		return 0.0
	var total := 0.0
	for i in range(s.size() - 1):
		if b[i] <= 0.0 or b[i + 1] <= 0.0:
			return 0.0
		total += 0.5 * (1.0 / b[i] + 1.0 / b[i + 1]) * (s[i + 1] - s[i])
	if total <= 0.0:
		return 0.0
	return beam.youngs_modulus_pa() * beam.thickness_m / total


## The arm as a spring along `d`: `{k, sin, cos}`. k is 0 when it cannot be worked out (no sideways stiffness, or an arm pointing into the
## hit with no stiffness along its length).
static func spring_along(k_side: float, k_axial: float, axis: Vector2, d: Vector2) -> Dictionary:
	var c := absf(axis.dot(d))
	var s := absf(axis.cross(d))
	var out := {"k": 0.0, "sin": s, "cos": c}
	if k_side <= 0.0:
		return out
	var compliance := s * s / k_side
	if c > 1.0e-9:
		if k_axial <= 0.0:
			# No along-arm stiffness: taken as rigid that way (a stiffer spring, so a larger push: the worst case), unless the arm points
			# straight into the hit, where a rigid arm would give no figure at all.
			if s < 1.0e-6:
				return out
		else:
			compliance += c * c / k_axial
	out["k"] = 1.0 / compliance if compliance > 0.0 else 0.0
	return out


static func _record(id: String, speed_ms: float, crush_mm: float = NAN) -> Dictionary:
	var rec := PushCases._record(id, PushCases.SIDE, "", "", SourceTag.ESTIMATE)
	rec["crush_mm"] = crush_mm
	rec["crush_default"] = false
	rec["upper_bound_n"] = NAN
	rec["uncapped_n"] = NAN
	rec["capped"] = false
	rec["model"] = "stopping"
	rec["inplane_points"] = []
	rec["label"] = LABELS.get(id, id)
	rec["speed_ms"] = speed_ms
	rec["upper_limit"] = true
	rec["worst_case"] = WORST_CASE
	rec["crash"] = true
	rec["source"] = SOURCE_TEXT
	rec["axial"] = []
	rec["slowing_mps2"] = NAN
	return rec


## A nose or side hit at `speed_ms` (see the header): a push record `PushCases.evaluate_record` reads.
static func horizontal(id: String, ctx: Dictionary, arms: Array, document: AirframeDocument, speed_ms: float, crush_mm: float = NAN) -> Dictionary:
	var crush := default_crush_mm() if is_nan(crush_mm) else crush_mm
	var rec := _record(id, speed_ms, crush)
	rec["crush_default"] = is_nan(crush_mm)
	var d := direction_of(id)
	rec["formula"] = "The aircraft hits a flat wall %s. Whatever reaches furthest %s touches first. It is stopped over the crush distance d, so the push peaks at F = m v^2 / d: double the speed and the push is four times as hard. The touching arms share it by their stiffness." % [
		"nose first" if id == NOSE else "side on (moving right)", "forward" if id == NOSE else "to the right"]
	rec["where"] = "at the motor end of the arms that touch"
	if not bool(ctx.get("known", false)):
		return PushCases._fail(rec, str(ctx.get("reason", PushCases.NOT_BUILD)))
	var inst := PushCases.instances(arms)
	if inst.is_empty():
		return PushCases._fail(rec, NO_STIFFNESS)
	if not (crush > 0.0):
		return PushCases._fail(rec, NO_CRUSH)
	var r_prop := float(ctx.get("prop_radius_mm", -1.0))
	# Reach of every arm end along d, and the spring each is along d.
	var reach: Array = []
	var springs: Array = []
	for mi in arms.size():
		var model: Dictionary = arms[mi]
		var ax := axes_of(document, model)
		var k_a := axial_stiffness(model)
		for k in (model.get("tips", []) as Array).size():
			reach.append((model["tips"][k] as Vector2).dot(d) + maxf(r_prop, 0.0))
			springs.append(spring_along(float(model.get("k_side", 0.0)), k_a, ax[k], d))
	var arm_reach := -INF
	for r in reach:
		arm_reach = maxf(arm_reach, float(r))
	var body_reach := -INF
	var body_part := ""
	if document != null:
		for i in document.plates.size():
			var plate: Dictionary = document.plates[i]
			if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
				continue
			for q in AirframeDocument.plate_plan_outline(plate):
				if q.dot(d) > body_reach:
					body_reach = q.dot(d)
					body_part = "camera cage side plate" if AirframeDocument.is_upright(plate) else "%s plate" % str(plate.get("role", "body"))
	rec["arm_reach_mm"] = arm_reach
	rec["body_reach_mm"] = body_reach
	rec["prop_radius_mm"] = r_prop
	var eps := BodyPlates.GAP_EPS_MM
	var tips_first := not is_finite(body_reach) or arm_reach > body_reach + eps
	var members: Array = []
	for r in reach:
		members.append(tips_first and float(r) >= arm_reach - eps)
	var m := float(ctx["mass_kg"])
	var forces_inst: Array = []
	var axial_inst: Array = []
	var what := "the prop discs" if r_prop > 0.0 else "the arm ends (the prop's size is not known, so the motor end itself)"
	if tips_first:
		var k_total := 0.0
		for i in inst.size():
			if bool(members[i]):
				k_total += float(springs[i]["k"])
		if k_total <= 0.0:
			return PushCases._fail(rec, NO_STIFFNESS)
		var f_crush := crush_force(m, speed_ms, crush)
		var f_upper := speed_ms * sqrt(k_total * m)
		var f_total := minf(f_crush, f_upper)
		rec["uncapped_n"] = f_crush
		rec["capped"] = f_crush > f_upper
		for i in inst.size():
			var f_i := f_total * float(springs[i]["k"]) / k_total if bool(members[i]) else 0.0
			forces_inst.append(f_i * float(springs[i]["sin"]))
			axial_inst.append(f_i * float(springs[i]["cos"]))
			if f_i > 0.0:
				(rec["inplane_points"] as Array).append({"at": inst[i]["tip"], "f": -d * f_i})
		rec["touch"] = TOUCH_ARMS
		rec["touch_text"] = "Touches first: %s, %d of them, %s mm ahead of the body. They stop the whole aircraft over %s mm: %s N in all." % [what, _count(members), PushCases._mm1(arm_reach - body_reach) if is_finite(body_reach) else "?", PushCases._mm1(crush), str(roundi(f_total))]
		rec["total_n"] = f_total
		rec["upper_bound_n"] = f_upper
		rec["slowing_mps2"] = f_total / m
		rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Aircraft mass", m, "kg", "from the build"),
			_crush_input(crush, bool(rec["crush_default"])),
			PushCases._input("Total push", f_total, "N", CAPPED if bool(rec["capped"]) else "worked out: m v^2 / d"),
			PushCases._input("Touching arms' stiffness along the hit", k_total, "N/m", "from each arm's bending and stretching; shares the push between them"),
			PushCases._input("Upper bound %s" % UPPER_LABEL, f_upper, "N", "v sqrt(k m); the push can never pass it")]
		rec["assumptions"] = ["The arm ends that reach furthest touch first and stop the whole aircraft over the crush distance; the push peaks at its end.",
			"The touching arms share the push by their stiffness along the hit (sideways bending and stretching along the length, each from its own section)." + ("" if r_prop > 0.0 else " The prop's size is not known, so the motor end is taken as what touches."),
			"No air drag, no bounce, no spin: all of the speed is stopped by this one contact."]
		_cap_note(rec)
	else:
		var m_tip := float(ctx.get("tip_mass_kg", 0.0))
		var f_body := crush_force(m, speed_ms, crush)
		rec["touch"] = TOUCH_BODY
		rec["touch_text"] = "Touches first: the %s, %s mm ahead of the arm ends. It stops the aircraft over %s mm: %s N in all." % [body_part, PushCases._mm1(body_reach - arm_reach), PushCases._mm1(crush), str(roundi(f_body))]
		rec["total_n"] = f_body
		rec["slowing_mps2"] = f_body / m
		if m_tip <= 0.0:
			return PushCases._fail(rec, "not calculated: the %s touches first and the mass at each arm end is not known" % body_part)
		var f_max := 0.0
		var f_upper := 0.0
		for i in inst.size():
			var k := float(springs[i]["k"])
			var gap := (body_reach - float(reach[i])) * 1.0e-3
			var f_c := minf(crush_force(m_tip, speed_ms, crush), k * gap) if k > 0.0 else 0.0
			var f_b := minf(speed_ms * sqrt(k * m_tip), k * gap) if k > 0.0 else 0.0
			var f_i := minf(f_c, f_b)
			if f_c > f_b:
				rec["capped"] = true
			forces_inst.append(f_i * float(springs[i]["sin"]))
			axial_inst.append(f_i * float(springs[i]["cos"]))
			members[i] = k > 0.0
			f_max = maxf(f_max, f_i)
			if k > 0.0:
				f_upper = maxf(f_upper, minf(speed_ms * sqrt(k * m_tip), k * gap))
		rec["upper_bound_n"] = f_upper
		rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Aircraft mass", m, "kg", "from the build"),
			_crush_input(crush, bool(rec["crush_default"])), PushCases._input("Total push", f_body, "N", "worked out: m v^2 / d"),
			PushCases._input("Mass at each arm end", m_tip, "kg", "from the build (motor and prop)"),
			PushCases._input("Push at an arm end", f_max, "N", "worked out: m_tip v^2 / d, no more than k x gap or the bound"),
			PushCases._input("Upper bound at an arm end %s" % UPPER_LABEL, f_upper, "N", "v sqrt(k m_tip), no more than k x gap; the push at an arm end can never pass it")]
		rec["assumptions"] = ["The %s touches first and stops the body over the crush distance." % body_part,
			"Each arm end (its motor and prop) is slowed with the body through its arm, bending it, until it reaches the wall too."]
		# Capped here means at an arm end: say m_tip v^2 / d, the bound and the push at an arm end (the body's own push is not capped).
		rec["tip_uncapped_n"] = crush_force(m_tip, speed_ms, crush)
		rec["tip_push_n"] = f_max
		if bool(rec["capped"]):
			(rec["warnings"] as Array).append("Push at an arm end %s: m_tip v^2 / d over your %s mm would be %s N, more than the arm alone allows (%s N), so the push at an arm end is %s N. Your crush distance is kept as entered." % [
				CAPPED, PushCases._mm1(crush), str(roundi(float(rec["tip_uncapped_n"]))), str(roundi(f_upper)), str(roundi(f_max))])
	var models := PushCases.split_models(arms, members)
	var forces: Array = []
	var axial: Array = []
	# Each split model's force: the largest bending part over its instances (its arms in tips order, the pushed ones first in split order).
	var by_pushed := _instances_by_split(arms, members)
	for sm in models:
		var key: String = "%s|%s" % [str(sm.get("name", "")), str(sm["pushed"])]
		var f := 0.0
		var a := 0.0
		for i in by_pushed.get(key, []):
			f = maxf(f, float(forces_inst[int(i)]))
			a = maxf(a, float(axial_inst[int(i)]))
		forces.append(f if bool(sm["pushed"]) else 0.0)
		axial.append(a if bool(sm["pushed"]) else 0.0)
	rec["models"] = models
	rec["forces"] = forces
	rec["axial"] = axial
	rec["members"] = members
	return rec


static func _crush_input(crush_mm: float, is_default: bool) -> Dictionary:
	return PushCases._input("Crush distance", crush_mm, "mm", CRUSH_NOTE if is_default else "your input")


## The cap applied: said, with the user's d kept as entered (the force is capped, the input is not).
static func _cap_note(rec: Dictionary) -> void:
	if bool(rec["capped"]):
		(rec["warnings"] as Array).append("Push %s: m v^2 / d over your %s mm would be %s N, more than the arm alone allows (%s N), so the push is %s N. Your crush distance is kept as entered." % [
			CAPPED, PushCases._mm1(float(rec["crush_mm"])), str(roundi(float(rec["uncapped_n"]))) if is_finite(float(rec["uncapped_n"])) else "more", str(roundi(float(rec["upper_bound_n"]))), str(roundi(float(rec["total_n"]))) if is_finite(float(rec["total_n"])) else "?"])


static func _count(members: Array) -> int:
	var n := 0
	for b in members:
		n += 1 if bool(b) else 0
	return n


## Instance indices per "<model name>|<pushed>", in `instances` order.
static func _instances_by_split(arms: Array, members: Array) -> Dictionary:
	var out := {}
	var i := 0
	for m in arms:
		for _t in (m as Dictionary).get("tips", []):
			var key := "%s|%s" % [str((m as Dictionary).get("name", "")), str(bool(members[i]))]
			if not out.has(key):
				out[key] = []
			(out[key] as Array).append(i)
			i += 1
	return out


## A prop or arm-end hit: every distinct arm as the one hit, square on (see the header).
static func prop_hit(ctx: Dictionary, arms: Array, speed_ms: float, crush_mm: float = NAN) -> Dictionary:
	var crush := default_crush_mm() if is_nan(crush_mm) else crush_mm
	var rec := _record(PROP_HIT, speed_ms, crush)
	rec["crush_default"] = is_nan(crush_mm)
	rec["formula"] = "One arm's end hits a post square on, across the arm: the whole aircraft is stopped through that arm over the crush distance d, bending it sideways. F = m v^2 / d: double the speed and the push is four times as hard."
	rec["where"] = "at the motor end of the arm that hits"
	if not bool(ctx.get("known", false)):
		return PushCases._fail(rec, str(ctx.get("reason", PushCases.NOT_BUILD)))
	if not (crush > 0.0):
		return PushCases._fail(rec, NO_CRUSH)
	var m := float(ctx["mass_kg"])
	var f_crush := crush_force(m, speed_ms, crush)
	var f := 0.0
	var forces: Array = []
	var stiff := false
	var f_upper := 0.0
	for a in arms:
		var k := float(a.get("k_side", 0.0))
		stiff = stiff or k > 0.0
		# Each arm as the one hit: its own bound caps it (the arm's bend is in series with the crush).
		var f_arm := minf(f_crush, speed_ms * sqrt(k * m)) if k > 0.0 else 0.0
		if k > 0.0 and f_crush > speed_ms * sqrt(k * m):
			rec["capped"] = true
		forces.append(f_arm)
		f = maxf(f, f_arm)
		f_upper = maxf(f_upper, speed_ms * sqrt(k * m) if k > 0.0 else 0.0)
		rec["axial"].append(0.0)
		if k > 0.0:
			for tip in (a as Dictionary).get("tips", []):
				var ax := (tip as Vector2).normalized() if (tip as Vector2).length() > 0.0 else Vector2.RIGHT
				(rec["inplane_points"] as Array).append({"at": tip, "f": Vector2(-ax.y, ax.x) * f_arm})
	if not stiff:
		return PushCases._fail(rec, NO_STIFFNESS)
	rec["forces"] = forces
	rec["uncapped_n"] = f_crush
	rec["total_n"] = f
	rec["upper_bound_n"] = f_upper
	rec["slowing_mps2"] = f / m
	rec["touch"] = TOUCH_ARMS
	rec["touch_text"] = "Touches first: one arm's end (its prop and motor), square on. The whole aircraft is stopped through that arm over %s mm: %s N." % [PushCases._mm1(crush), str(roundi(f))]
	rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Aircraft mass", m, "kg", "from the build"),
		_crush_input(crush, bool(rec["crush_default"])), PushCases._input("Push", f, "N", CAPPED if bool(rec["capped"]) else "worked out: m v^2 / d"),
		PushCases._input("Upper bound %s" % UPPER_LABEL, f_upper, "N", "v sqrt(k m); the push can never pass it")]
	_cap_note(rec)
	rec["assumptions"] = ["The whole aircraft's mass comes onto that one arm end: the worst case. Rigid body and post.",
		"Each arm is read as if it were the one hit."]
	return rec


## The whole answer for a crash, as `PushCases.evaluate` gives one: `{case, arms, worst}`. `side` picks the arms for a two-arm landing.
## `crush_mm`: the crush distance for the nose, side and prop hits; NAN for the derived default (`default_crush_mm`). Landings ignore it.
static func evaluate(id: String, ctx: Dictionary, arms: Array, document: AirframeDocument, speed_ms: float, side: String = "front", crush_mm: float = NAN) -> Dictionary:
	# Never clamped: a speed past the box's range is worked out as given, with a warning beside it.
	var v := maxf(speed_ms, 0.0)
	var answer: Dictionary
	if id in HORIZONTAL:
		var rec := horizontal(id, ctx, arms, document, v, crush_mm) if id != PROP_HIT else prop_hit(ctx, arms, v, crush_mm)
		answer = PushCases.evaluate_record(rec, arms)
	else:
		var inputs := PushCases.default_inputs()
		inputs["drop_cm"] = drop_cm_of(v)
		inputs["travel_mm"] = 0.0
		inputs["pair_side"] = side
		answer = PushCases.evaluate(id, ctx, arms, inputs)
		var rec: Dictionary = answer["case"]
		rec["speed_ms"] = v
		rec["crash"] = true
		rec["model"] = "landing"
		rec["source"] = LANDING_SOURCE_TEXT
		rec["crush_mm"] = NAN
		rec["upper_bound_n"] = NAN
		# What stops the WHOLE aircraft, and so its deceleration (the battery's and camera's load): the arms, when the arm ends touch first
		# (all pushed arm ends together; one arm alone for a one-arm landing). When the bottom plate touches first the body is stopped by
		# the plate, whose stiffness is not in data: no deceleration for the body is known.
		var total := 0.0
		var models: Array = rec.get("models", arms)
		for k in (rec.get("forces", []) as Array).size():
			var f := float(rec["forces"][k])
			if id == PushCases.ONE_ARM:
				total = maxf(total, f)
			else:
				total += f * float((models[k] as Dictionary).get("count", 1)) if k < models.size() else f
		var plate_first := str(rec.get("touch", "")) == PushCases.TOUCH_PLATE
		rec["total_n"] = NAN if plate_first else total
		rec["slowing_mps2"] = NAN if plate_first or not bool(rec.get("known", false)) else total / float(ctx["mass_kg"])
		if not rec.has("axial") or (rec["axial"] as Array).size() != (rec.get("forces", []) as Array).size():
			var zeros: Array = []
			for _f in rec.get("forces", []):
				zeros.append(0.0)
			rec["axial"] = zeros
	if speed_ms > SPEED_MAX_MS or speed_ms < SPEED_MIN_MS:
		(answer["case"]["warnings"] as Array).append("The speed %s m/s is outside the box's %s to %s m/s; %s m/s is worked out as it is." % [str(speed_ms), str(SPEED_MIN_MS), str(SPEED_MAX_MS), str(v)])
	return answer
