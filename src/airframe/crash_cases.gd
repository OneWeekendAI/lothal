class_name CrashCases
extends RefCounted
## Crashes (frame work item 9): a hit at a chosen SPEED and direction, what it does to every part, the order parts fail in, and what to replace.
## No UI here (the screen is `CrashView`).
##
## ## The impact model (one model, every crash)
##
## A mass `m` arriving at speed `v` and stopped by a linear spring of stiffness `k` turns all its kinetic energy into the spring's strain
## energy at the deepest point: (1/2) m v^2 = (1/2) k s^2, and the spring's push there is F = k s, so
##
##     F_max = v * sqrt(k m)
##
## Source (opened 2026-12-23): https://www.engineeringtoolbox.com/impact-force-d_1780.html ("the work made by the impact force slowing down
## the moving object equals to the work done by a spring force", W = 1/2 Fmax s = 1/2 k s^2, with E = 1/2 m v^2). This is the same energy
## method as `CrashImpact` (arm break speeds), whose spring-energy source is https://en.wikipedia.org/wiki/Harmonic_oscillator.
## The springs are the parts' OWN stiffnesses, already computed for the other tabs: an arm's sideways tip stiffness (`k_side`, PushCases) and,
## along its length, E A / L integrated over the arm's net section (`axial_stiffness`). Nothing else is a spring here: a prop, a plate edge, a
## camera cage or the obstacle has no stiffness in data, and where one of those is what stops the aircraft the load is NOT CALCULATED.
##
## ## Nose and side hits (horizontal: no gravity work, so F is exactly proportional to v)
##
## The aircraft moves along `d` (nose: forward, plan -v; side: to the right, plan +u) into a flat rigid obstacle. WHAT TOUCHES FIRST is read
## from the drawing in plan: each arm end reaches tip.d plus the prop's radius (the prop disc, when the build gives the prop), each body plate
## (side plates of a camera cage included) reaches the furthest point of its plan outline along d. Ties within `BodyPlates.GAP_EPS_MM`.
##   - ARM ENDS FIRST: the arm ends that touch stop the whole aircraft (the worst case: rigid body, all the energy through those arms). An arm at
##     angle phi to d, sideways stiffness k_s and stiffness along its length k_a, is a spring along d of k = 1 / (cos^2 phi / k_a + sin^2 phi / k_s)
##     (the two directions are independent springs at its tip; its compliance along d is the sum of their compliances projected on d). The
##     touching arms act in parallel: K = sum k, F = v sqrt(K m), each arm's share F_i = F k_i / K. Its bending part F_i sin phi bends it sideways
##     (that is what the arms, joints, body and hardware are checked under, through `PushCases.evaluate_record`, so the figures agree with the
##     other tabs); its along-arm part F_i cos phi compresses it (`CrashReport` adds it to the bending stress).
##   - A BODY PLATE FIRST: the plate stops the body; the plate edge has no stiffness in data, so the body's own contact force is not calculated.
##     Each arm end (motor and prop) keeps going and bends its arm along d as its own mass on its own spring, F = v sqrt(k m_tip), until it too
##     has moved the gap g to the obstacle: no more than k g (the same contact model as the flat landing's bottom plate first, PushCases._body_first).
##
## ## Prop or arm-end hit (one arm, square on)
##
## One arm end strikes a post moving square to the arm in the plane (phi = 90 degrees, all bending): F = v sqrt(k_s m), the whole aircraft's mass
## on that one arm, the worst case (as `PushCases.one_arm_first` does for a drop). Every distinct arm is given the force it would take were it
## the one hit, so each is read at its own worst.
##
## ## Landings at a speed
##
## The flat, two-arm and one-arm landings are the existing push cases, from the drop height that free fall turns into that speed,
## h = v^2 / (2 g) (no drag; g standard, `CrashImpact.STANDARD_GRAVITY`). So a landing on this screen is the same figure as the same drop on the
## Arms tab. Gravity's work while the arm bends is kept there (F = m g + sqrt((m g)^2 + k m v^2)), so a landing load is NOT exactly proportional
## to speed; the horizontal hits are.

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
const SOURCE_TEXT := "F = v sqrt(k m): kinetic energy 1/2 m v^2 into spring energy 1/2 k s^2, F = k s (Engineering ToolBox, Impact Force, https://www.engineeringtoolbox.com/impact-force-d_1780.html, opened 2026-12-23)"
const WORST_CASE := "Worst case: a rigid obstacle and a rigid body, and the touching arm ends take all of the hit. Props, plates, the battery and the obstacle would give a little, so the real push is smaller."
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


static func _record(id: String, speed_ms: float) -> Dictionary:
	var rec := PushCases._record(id, PushCases.SIDE, "", "", SourceTag.ESTIMATE)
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
static func horizontal(id: String, ctx: Dictionary, arms: Array, document: AirframeDocument, speed_ms: float) -> Dictionary:
	var rec := _record(id, speed_ms)
	var d := direction_of(id)
	rec["formula"] = "The aircraft hits a flat wall %s. Whatever reaches furthest %s touches first. The parts that stop it bend like springs, as stiff as each part is; the faster the hit, the harder the push: F = v sqrt(k m)." % [
		"nose first" if id == NOSE else "side on (moving right)", "forward" if id == NOSE else "to the right"]
	rec["where"] = "at the motor end of the arms that touch"
	if not bool(ctx.get("known", false)):
		return PushCases._fail(rec, str(ctx.get("reason", PushCases.NOT_BUILD)))
	var inst := PushCases.instances(arms)
	if inst.is_empty():
		return PushCases._fail(rec, NO_STIFFNESS)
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
		var f_total := speed_ms * sqrt(k_total * m)
		for i in inst.size():
			var f_i := f_total * float(springs[i]["k"]) / k_total if bool(members[i]) else 0.0
			forces_inst.append(f_i * float(springs[i]["sin"]))
			axial_inst.append(f_i * float(springs[i]["cos"]))
		rec["touch"] = TOUCH_ARMS
		rec["touch_text"] = "Touches first: %s, %d of them, %s mm ahead of the body. They stop the whole aircraft: %s N in all." % [what, _count(members), PushCases._mm1(arm_reach - body_reach) if is_finite(body_reach) else "?", str(roundi(f_total))]
		rec["total_n"] = f_total
		rec["slowing_mps2"] = f_total / m
		rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Aircraft mass", m, "kg", "from the build"),
			PushCases._input("Touching arms' stiffness along the hit", k_total, "N/m", "from each arm's bending and stretching"),
			PushCases._input("Total push", f_total, "N", "worked out: v sqrt(k m)")]
		rec["assumptions"] = ["The arm ends that reach furthest touch first and stop the whole aircraft: a rigid body and a rigid wall. A rough upper estimate.",
			"Each arm is a spring at its end: sideways bending and stretching along its length, both from its own section; the prop and motor pass the push on without giving." + ("" if r_prop > 0.0 else " The prop's size is not known, so the motor end is taken as what touches."),
			"No air drag, no bounce, no spin: all of the speed is stopped by this one contact."]
	else:
		var m_tip := float(ctx.get("tip_mass_kg", 0.0))
		rec["touch"] = TOUCH_BODY
		rec["touch_text"] = "Touches first: the %s, %s mm ahead of the arm ends. Its own push on the wall is not calculated (no stiffness for a plate edge in data)." % [body_part, PushCases._mm1(body_reach - arm_reach)]
		if m_tip <= 0.0:
			return PushCases._fail(rec, "not calculated: the %s touches first and the mass at each arm end is not known" % body_part)
		var f_max := 0.0
		for i in inst.size():
			var k := float(springs[i]["k"])
			var gap := (body_reach - float(reach[i])) * 1.0e-3
			var f_i := minf(speed_ms * sqrt(k * m_tip), k * gap) if k > 0.0 else 0.0
			forces_inst.append(f_i * float(springs[i]["sin"]))
			axial_inst.append(f_i * float(springs[i]["cos"]))
			members[i] = k > 0.0
			f_max = maxf(f_max, f_i)
		rec["total_n"] = NAN
		rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Mass at each arm end", m_tip, "kg", "from the build (motor and prop)"),
			PushCases._input("Push at an arm end", f_max, "N", "worked out: v sqrt(k m), no more than k x gap")]
		rec["assumptions"] = ["The %s touches first and stops the body; how hard it pushes on the wall is not known." % body_part,
			"Each arm end (its motor and prop) keeps going and bends its arm as its own mass on its own spring, until it reaches the wall too."]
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
static func prop_hit(ctx: Dictionary, arms: Array, speed_ms: float) -> Dictionary:
	var rec := _record(PROP_HIT, speed_ms)
	rec["formula"] = "One arm's end hits a post square on, across the arm: all of the aircraft's speed is stopped by that arm bending sideways. F = v sqrt(k m)."
	rec["where"] = "at the motor end of the arm that hits"
	if not bool(ctx.get("known", false)):
		return PushCases._fail(rec, str(ctx.get("reason", PushCases.NOT_BUILD)))
	var m := float(ctx["mass_kg"])
	var forces: Array = []
	var stiff := false
	for a in arms:
		var k := float(a.get("k_side", 0.0))
		stiff = stiff or k > 0.0
		forces.append(speed_ms * sqrt(k * m) if k > 0.0 else 0.0)
		rec["axial"].append(0.0)
	if not stiff:
		return PushCases._fail(rec, NO_STIFFNESS)
	rec["forces"] = forces
	rec["total_n"] = forces.max()
	rec["slowing_mps2"] = float(forces.max()) / m
	rec["touch"] = TOUCH_ARMS
	rec["touch_text"] = "Touches first: one arm's end (its prop and motor), square on. The whole aircraft is stopped by that arm."
	rec["inputs"] = [PushCases._input("Speed", speed_ms, "m/s", "your input"), PushCases._input("Aircraft mass", m, "kg", "from the build")]
	rec["assumptions"] = ["The whole aircraft's mass comes onto that one arm end: the worst case. Rigid body and post.",
		"Each arm is read as if it were the one hit."]
	return rec


## The whole answer for a crash, as `PushCases.evaluate` gives one: `{case, arms, worst}`. `side` picks the arms for a two-arm landing.
static func evaluate(id: String, ctx: Dictionary, arms: Array, document: AirframeDocument, speed_ms: float, side: String = "front") -> Dictionary:
	# Never clamped: a speed past the box's range is worked out as given, with a warning beside it.
	var v := maxf(speed_ms, 0.0)
	var answer: Dictionary
	if id in HORIZONTAL:
		var rec := horizontal(id, ctx, arms, document, v) if id != PROP_HIT else prop_hit(ctx, arms, v)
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
		rec["source"] = SOURCE_TEXT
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
