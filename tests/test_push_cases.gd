class_name TestPushCases
extends RefCounted
## Push cases (frame work item 3): the seven ways a frame is pushed, and what each does to every distinct arm.
##
## One test per case, each against NUMBERS WORKED BY HAND for a simple uniform arm (a 100 x 12 x 3 mm carbon plate, E = 70 GPa, strength
## 600 MPa, written out below and not read back from the code under test). Every check was shown to fail with its formula broken (see the
## commit message: which line was broken for which test).
##
## The hand numbers, for the uniform arm:
##   I_up   = b t^3 / 12        = 2.7e-11 m^4        k_up   = 3 E I / L^3 = 5670 N/m        F_break_up   = S b t^2 / (6 L)  = 108 N
##   I_side = t b^3 / 12        = 4.32e-10 m^4       k_side = 3 E I / L^3 = 90720 N/m       F_break_side = S I_side / (c L) = 432 N  (c = b/2)

const L := 0.1
const B := 0.012
const T := 0.003
const E := 70.0e9
const S := 600.0e6
const I_UP := B * T * T * T / 12.0
const I_SIDE := T * B * B * B / 12.0
const G := 9.80665
const T3K := "carbon_3k_twill_0_90"


static func _close(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(a), absf(b)) + 1.0e-300


static func _r(name: String, ok: bool, detail: String = "") -> TestResult:
	return TestResult.new("push cases: " + name, ok, detail)


## The uniform arm as an arm model, with the sideways section written in by hand.
static func _arm(count: int = 4) -> Dictionary:
	var beam := ArmBeam.uniform(L, B, T, T3K, FrameMaterials.load_default())
	var side := {"i_m4": PackedFloat64Array([I_SIDE, I_SIDE]), "c_m": PackedFloat64Array([B / 2.0, B / 2.0])}
	return {"name": "test arm", "count": count, "kind": "plate", "beam": beam, "side": side, "k_up": beam.k_tip_n_per_m(),
		"k_side": PushCases._side_stiffness(beam, side), "weakest": true}


static func _ctx() -> Dictionary:
	# 0.6 kg, four arms, 40 N of peak thrust in all, 0.05 N.m of motor torque.
	return PushCases.context_of(0.6, 4, 40.0, 0.05)


static func _go(id: String, inputs: Dictionary = {}, ctx: Dictionary = {}) -> Dictionary:
	var state := PushCases.default_inputs()
	for k in inputs:
		state[k] = inputs[k]
	return PushCases.evaluate(id, ctx if not ctx.is_empty() else _ctx(), [_arm()], state)


static func _row(answer: Dictionary) -> Dictionary:
	return answer["arms"][0]


## By hand: the stress at the grip of the uniform arm for force F (up or down), as M c / I.
static func _sigma_up(f: float) -> float:
	return f * L * (T / 2.0) / I_UP


static func _sigma_side(f: float) -> float:
	return f * L * (B / 2.0) / I_SIDE


static func run() -> Array:
	var sections := {}
	sections["hand arm"] = _hand_arm()
	sections["cases"] = _cases()
	sections["limits"] = _limits()
	sections["energy"] = _energy()
	sections["coaxial"] = _coaxial()
	sections["plate"] = _plate()
	sections["plate order"] = _plate_order()
	sections["side section"] = _side_section()
	sections["tube"] = _tube()
	sections["moulded"] = _moulded()
	sections["ui"] = _ui()
	sections["8e below 1 wording"] = _below_one_wording()
	sections["around the block"] = _around()
	sections["landing exact"] = _landing_exact()
	sections["one place named"] = _one_place_named()
	sections["input rows fit"] = _input_rows_fit()
	sections["unchanged"] = _unchanged()
	sections["worst arm"] = _worst_arm()
	sections["one arm is one arm"] = _one_arm_is_one()
	sections["planted: physics"] = _planted_physics()
	sections["planted: screen"] = _planted_screen()
	var out: Array = []
	for name in sections:
		var list: Array = sections[name]
		if list.is_empty():
			out.append(_r("section '%s' produced results" % name, false, "empty: it aborted"))
		out.append_array(list)
	return out


static func _hand_arm() -> Array:
	var arm := _arm()
	return [
		_r("hand arm: vertical stiffness is 3EI/L^3 = 5670 N/m", _close(float(arm["k_up"]), 3.0 * E * I_UP / (L * L * L), 1.0e-9) and _close(float(arm["k_up"]), 5670.0, 1.0e-9), str(arm["k_up"])),
		_r("hand arm: sideways stiffness is 3EI/L^3 = 90720 N/m", _close(float(arm["k_side"]), 90720.0, 1.0e-6), str(arm["k_side"])),
		_r("hand arm: vertical breaking load is 108 N, sideways 432 N (a push of each gives 1.0 times)",
			_close(float(PushCases.apply(arm, 108.0, PushCases.UP)["times"]), 1.0, 1.0e-9) and _close(float(PushCases.apply(arm, 432.0, PushCases.SIDE)["times"]), 1.0, 1.0e-9),
			"%s %s" % [PushCases.apply(arm, 108.0, PushCases.UP)["times"], PushCases.apply(arm, 432.0, PushCases.SIDE)["times"]]),
	]


## A long input label once pushed the Arms tab past its right edge: every case's input rows stay inside the block's column.
static func _input_rows_fit() -> Array:
	var out: Array = []
	for id in PushCases.IDS:
		for spec in PushCases.inputs_of(id):
			var row := FormRow.new(str(spec["label"]), SpinBox.new(), "", 260)
			var w := row.get_combined_minimum_size().x
			out.append(_r("%s: the '%s' row fits the column" % [id, spec["key"]], w > 0.0 and w <= 420.0, "%.0f px" % w))
			row.free()
	return out


static func _cases() -> Array:
	var out: Array = []
	var mg := 0.6 * G
	# a. Hover: weight over arms.
	var hover := _go(PushCases.HOVER)
	var f_hover := mg / 4.0
	var h := _row(hover)
	var res: Dictionary = h["result"]
	out.append(_r("hover: each arm lifts a quarter of the weight, with its moment, stress, droop and times over",
		_close(float(h["force_n"]), f_hover) and _close(float(res["moment_nm"]), f_hover * L) and _close(float(res["stress_mpa"]), _sigma_up(f_hover) * 1.0e-6)
		and _close(float(res["tip_m"]), f_hover * L * L * L / (3.0 * E * I_UP)) and _close(float(res["times"]), 108.0 / f_hover, 1.0e-9),
		str(res)))
	# b. Full throttle: peak thrust per arm.
	var full := _row(_go(PushCases.FULL))
	out.append(_r("full throttle: the peak thrust over the arms, 40 / 4 = 10 N, at 108 / 10 = 10.8 times over",
		_close(float(full["force_n"]), 10.0) and _close(float(full["result"]["times"]), 10.8, 1.0e-9), str(full["force_n"])))
	# c. Pull-out: the app's own limit, thrust over weight; the force at the limit is the peak per arm.
	var pull := _go(PushCases.PULL)
	var limit := 40.0 / mg
	out.append(_r("pull-out at the limit is the thrust available against weight (40 N / weight = %.2f g), and the force per arm is n x weight / 4 = 10 N" % limit,
		_close(float(pull["case"]["inputs"][0]["value"]), limit) and _close(float(_row(pull)["force_n"]), limit * mg / 4.0) and _close(float(_row(pull)["force_n"]), 10.0), str(_row(pull)["force_n"])))
	var pull2 := _go(PushCases.PULL, {"pull_g": 2.0})
	var pull_over := _go(PushCases.PULL, {"pull_g": 30.0})
	out.append(_r("pull-out: 2 g is twice each arm's share of the weight; more than the motors can pull is warned and still worked out",
		_close(float(_row(pull2)["force_n"]), 2.0 * mg / 4.0) and pull2["case"]["warnings"].is_empty()
		and not (pull_over["case"]["warnings"] as Array).is_empty() and _close(float(_row(pull_over)["force_n"]), 30.0 * mg / 4.0), str(pull_over["case"]["warnings"])))
	# d. Flat landing: total force from energy, shared by stiffness.
	var drop := 0.3
	var k_total := 4.0 * 5670.0
	var f_total := mg + sqrt(mg * mg + 2.0 * k_total * mg * drop)
	var land := _go(PushCases.LANDING, {"drop_cm": 30.0})
	out.append(_r("flat landing: total force is m g + sqrt((m g)^2 + 2 K m g h) over all four arms' stiffness, a quarter on each",
		_close(float(_row(land)["force_n"]), f_total / 4.0, 1.0e-9), "%s vs %s" % [_row(land)["force_n"], f_total / 4.0]))
	# e. One arm first: the same drop through one arm's stiffness.
	var f_one := mg + sqrt(mg * mg + 2.0 * 5670.0 * mg * drop)
	var one := _go(PushCases.ONE_ARM, {"drop_cm": 30.0})
	out.append(_r("one arm first: the same drop through ONE arm's stiffness, a bigger force than the four-arm landing",
		_close(float(_row(one)["force_n"]), f_one, 1.0e-9) and float(_row(one)["force_n"]) > float(_row(land)["force_n"]), str(_row(one)["force_n"])))
	# f. Motor torque and side push: the torque is a moment about the motor's upright shaft, so it BENDS the arm sideways. By hand for
	# the uniform arm with 5 N sideways and 0.05 N.m: M at the grip = 5 x 0.1 + 0.05 = 0.55 N.m, sigma = M c / I_side = 7.6389 MPa,
	# tip = F L^3 / 3 E I + M0 L^2 / 2 E I = 5 / 90720 + 0.05 x 0.01 / (2 x 70e9 x 4.32e-10).
	var tw := _go(PushCases.TWIST, {"side_n": 5.0})
	var twr: Dictionary = _row(tw)["result"]
	var sigma_tw := (5.0 * L + 0.05) * (B / 2.0) / I_SIDE
	var tip_tw := 5.0 / 90720.0 + 0.05 * L * L / (2.0 * E * I_SIDE)
	out.append(_r("torque case: a 5 N sideways push and 0.05 N.m of motor torque bend the arm with M = 0.55 N.m at the grip (7.639 MPa), and the tip moves F/k plus M0 L^2 / 2EI",
		_close(float(twr["moment_nm"]), 0.55) and _close(float(twr["stress_mpa"]), sigma_tw * 1.0e-6) and _close(float(twr["tip_m"]), tip_tw, 1.0e-6)
		and _close(float(twr["times"]), S / sigma_tw, 1.0e-9) and _close(sigma_tw * 1.0e-6, 7.6389, 1.0e-4), str(twr)))
	var tw_neg := _row(_go(PushCases.TWIST, {"side_n": 5.0}, PushCases.context_of(0.6, 4, 40.0, -0.05)))["result"] as Dictionary
	out.append(_r("torque case: the worse sign is taken, so a torque of -0.05 N.m bends the arm as much as +0.05", _close(float(tw_neg["stress_mpa"]), float(twr["stress_mpa"])), str(tw_neg["stress_mpa"])))
	var tw_default := _row(_go(PushCases.TWIST))
	out.append(_r("torque case: with no push typed the sideways push is one arm's share of the weight (m g / 4)", _close(float(tw_default["force_n"]), 0.6 * G / 4.0), str(tw_default["force_n"])))
	var up_only := PushCases.apply(_arm(), 5.0, PushCases.UP, 0.05)
	out.append(_r("torque case: a motor's torque never bends the arm up or down, so an upward push ignores it", _close(float(up_only["moment_nm"]), 5.0 * L) and _close(float(up_only["stress_mpa"]), _sigma_up(5.0) * 1.0e-6), str(up_only)))
	var note: String = str(tw["case"]["twist_note"])
	out.append(_r("torque case: says the twisting is worked out and that no shear strength is sourced for carbon",
		note.contains("Twisting along the arm") and note.contains("height above the arm") and note.contains("No shear strength is sourced"), note))
	out.append(_r("torque case: is called 'Motor torque and side push', not a twist", str(tw["case"]["label"]) == "Motor torque and side push", str(tw["case"]["label"])))
	# g. Own push.
	var own_up := _row(_go(PushCases.OWN, {"own_n": 54.0, "own_dir": PushCases.UP}))["result"] as Dictionary
	var own_side := _row(_go(PushCases.OWN, {"own_n": 216.0, "own_dir": PushCases.SIDE}))["result"] as Dictionary
	out.append(_r("own push: 54 N up is half the vertical breaking load (2.0 times over); 216 N sideways is half the sideways one (2.0 times over)",
		_close(float(own_up["times"]), 2.0, 1.0e-9) and _close(float(own_side["times"]), 2.0, 1.0e-9), "%s %s" % [own_up["times"], own_side["times"]]))
	var own_down := _row(_go(PushCases.OWN, {"own_n": 54.0, "own_dir": PushCases.DOWN}))["result"] as Dictionary
	out.append(_r("own push: down is the same bending as up on a plate", _close(float(own_down["stress_mpa"]), float(own_up["stress_mpa"])), str(own_down["stress_mpa"])))
	return out


static func _limits() -> Array:
	var out: Array = []
	var mg := 0.6 * G
	var rest := _row(_go(PushCases.LANDING, {"drop_cm": 0.0}))
	out.append(_r("limit: dropped from 0 cm the aircraft just rests, so each arm has a quarter of its weight (not a made-up impact)", _close(float(rest["force_n"]), mg / 4.0), str(rest["force_n"])))
	var zero := _row(_go(PushCases.OWN, {"own_n": 0.0}))["result"] as Dictionary
	out.append(_r("limit: zero force gives zero stress and 'no push', never a division by zero",
		float(zero["stress_mpa"]) == 0.0 and is_inf(float(zero["times"])) and PushCases.times_words(float(zero["times"]), true).contains("no push"), str(zero)))
	var no_arms := PushCases.evaluate(PushCases.HOVER, PushCases.context_of(0.6, 0, 40.0), [_arm()], PushCases.default_inputs())
	out.append(_r("limit: zero arms is not computed, with a reason, and no force", not bool(no_arms["case"]["known"]) and str(no_arms["case"]["reason"]).begins_with("not computed"), str(no_arms["case"]["reason"])))
	var no_build := PushCases.evaluate(PushCases.FULL, PushCases.context_of_build(null), [_arm()], PushCases.default_inputs())
	out.append(_r("limit: no build says not computed rather than a zero force", not bool(no_build["case"]["known"]) and str(no_build["case"]["reason"]).contains("build"), str(no_build["case"]["reason"])))
	var deeper := _row(_go(PushCases.LANDING, {"drop_cm": 60.0}))
	var shallow := _row(_go(PushCases.LANDING, {"drop_cm": 10.0}))
	out.append(_r("limit: a higher drop is a bigger force", float(deeper["force_n"]) > float(shallow["force_n"]) and float(shallow["force_n"]) > mg / 4.0, "%s %s" % [shallow["force_n"], deeper["force_n"]]))
	var no_strength := PushCases.apply(_arm_no_strength(), 10.0, PushCases.UP)
	out.append(_r("limit: a material with no strength figure is 'not computed', not 'fine'", not bool(no_strength["strength_known"]) and float(no_strength["times"]) == 0.0
		and PushCases.times_words(float(no_strength["times"]), false).begins_with("not computed"), str(no_strength)))
	return out


static func _arm_no_strength() -> Dictionary:
	var beam := ArmBeam.uniform(L, B, T, "tpu_95a", FrameMaterials.load_default())
	var arm := _arm()
	arm["beam"] = beam
	return arm


static func _energy() -> Array:
	var out: Array = []
	var m := 0.6
	var mg := m * G
	for case in [[22680.0, 0.3, 0.0], [22680.0, 0.3, 0.01], [5670.0, 0.5, 0.005], [90720.0, 0.05, 0.02]]:
		var k: float = case[0]
		var h: float = case[1]
		var d: float = case[2]
		var f := PushCases.impact_force_n(m, k, h, d)
		# Work done by gravity over the whole fall and stop = the strain energy in the arms + the landing part's work.
		var gravity_work := mg * (h + d + f / k)
		var absorbed := 0.5 * f * f / k + f * d
		out.append(_r("energy balance k=%.0f h=%.2f travel=%.3f: m g (h + stop) = strain energy + landing part" % [k, h, d], _close(gravity_work, absorbed, 1.0e-9), "%s vs %s" % [gravity_work, absorbed]))
	# The CrashImpact limit: gravity's work neglected, F = sqrt(2 K m g h) is the speed method's force; ours is a little larger, never smaller.
	var f0 := PushCases.impact_force_n(m, 5670.0, 0.3)
	out.append(_r("landing agrees with the crash-speed energy method to within the weight term: F >= v sqrt(k m)", f0 >= sqrt(2.0 * G * 0.3) * sqrt(5670.0 * m) and f0 <= sqrt(2.0 * G * 0.3) * sqrt(5670.0 * m) + 2.0 * mg, str(f0)))
	var one := _row(_go(PushCases.ONE_ARM, {"drop_cm": 30.0, "travel_mm": 10.0}))
	out.append(_r("one-arm landing with 10 mm of landing part obeys the same balance", _close(float(one["force_n"]), PushCases.impact_force_n(m, 5670.0, 0.3, 0.01)) and float(one["force_n"]) < PushCases.impact_force_n(m, 5670.0, 0.3), str(one["force_n"])))
	return out


static func _coaxial() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var coax := DesignSession.default_for_class("cinelifter").build(catalog)
	var quad := DesignSession.default_for_class("five_inch").build(catalog)
	var ctx := PushCases.context_of_build(coax)
	var peak := float(coax.peak_thrust()["thrust_n"])
	out.append(_r("coaxial: full throttle per arm is the whole aircraft's peak thrust over its 4 arms, both motors on each arm counted (%.1f N)" % (peak / 4.0),
		coax.motors_per_arm() == 2 and _close(float(ctx["peak_per_arm_n"]), peak / 4.0), str(ctx["peak_per_arm_n"])))
	out.append(_r("coaxial: more than one motor's share of that thrust (the pair makes %.2fx one rotor, not 1x)" % coax.thrust_rotor_equivalents(),
		float(ctx["peak_per_arm_n"]) > peak / float(coax.thrust_rotor_equivalents()) * 1.5 and ctx["peak_per_arm_n"] < peak / float(coax.thrust_rotor_equivalents()) * 2.0 * 1.0000001, "%s of %s" % [ctx["peak_per_arm_n"], peak]))
	var arms := [_arm()]
	var full := _row(PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.default_inputs()))
	out.append(_r("coaxial: the full-throttle case pushes each arm with that figure", _close(float(full["force_n"]), peak / 4.0), str(full["force_n"])))
	var qctx := PushCases.context_of_build(quad)
	out.append(_r("a quad's per-arm force is its peak thrust over 4 and its context says one motor per arm", quad.motors_per_arm() == 1 and _close(float(qctx["peak_per_arm_n"]), float(quad.peak_thrust()["thrust_n"]) / 4.0), str(qctx["peak_per_arm_n"])))
	out.append(_r("the motor torque on a coaxial arm is the pair's two reactions with their signs, which cancel (they turn opposite ways); a quad's single motor does not", float(ctx["torque_each_nm"]) > 0.0 and absf(float(ctx["torque_nm"])) < 1.0e-9 * float(ctx["torque_each_nm"]) and float(qctx["torque_nm"]) > 0.0, "%s %s %s" % [ctx["torque_each_nm"], ctx["torque_nm"], qctx["torque_nm"]]))
	return out


static func _plate() -> Array:
	var out: Array = []
	var m := FrameMaterials.load_default()
	var doc := TestArmAll._doc(2)
	var aset := ArmStrength.arm_set(doc, m)
	var arms := PushCases.plate_arms(doc, m, aset)
	var break_n := float(ArmStrength.capacity(aset["weakest_beam"], m)["break_load_n"])
	var weakest: Dictionary = {}
	for a in arms:
		if bool(a["weakest"]):
			weakest = a
	out.append(_r("plate: a slot in the third arm makes two distinct arms, and the weakest is the slotted one the Arms tab names", arms.size() == 2 and str(weakest.get("name", "")) == str(aset["weakest_name"]), str(arms.size())))
	var own := PushCases.apply(weakest, break_n, PushCases.UP)
	out.append(_r("plate: your own push of exactly the breaking load gives 1.0 times over, on the weakest arm", _close(float(own["times"]), 1.0, 1.0e-9), str(own["times"])))
	out.append(_r("plate: the highest stress is where the breaking-load figure puts it (the weakest section)", own["where"] != "", str(own["where"])))
	var ok := true
	for a in arms:
		var other_break := float(ArmStrength.capacity(a["beam"], m)["break_load_n"])
		ok = ok and _close(float(PushCases.apply(a, other_break, PushCases.UP)["times"]), 1.0, 1.0e-9)
	out.append(_r("plate: every distinct arm's own breaking load is 1.0 times over", ok))
	var side := PushCases.apply(weakest, break_n, PushCases.SIDE)
	out.append(_r("plate: sideways the arm holds many times more than up (a 10 x 4 mm arm is far stiffer flat-wise)", float(side["times"]) > 2.0, str(side["times"])))
	out.append(_r("plate: the sideways tip movement is smaller than the vertical one for the same push", float(side["tip_m"]) < float(own["tip_m"]), "%s %s" % [side["tip_m"], own["tip_m"]]))
	return out


## A drawn frame whose centre plate comes BEFORE its arms (any frame after Delete arm then + Arm, or one drawn plates first): the
## arm model must point at the arm's own plate in `document.plates`, not at the plate whose position equals the arm's ordinal.
static func _plate_order() -> Array:
	var out: Array = []
	var m := FrameMaterials.load_default()
	var doc := TestArmStrength._drawn(12.0, 5.0)
	# Delete the second arm, then + Arm: the new arm lands at the END, after a top plate added meanwhile.
	doc.plates.remove_at(2)
	doc.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(-15, -15), Vector2(15, -15), Vector2(15, 15), Vector2(-15, 15)]),
		[], 2.0, 3.0, AirframeDocument.ROLE_BOTTOM))
	var along := Vector2(0.0, -1.0)
	var across := Vector2(1.0, 0.0)
	doc.plates.append(AirframeDocument.make_arm_plate(PackedVector2Array([-across * 6.0, along * 60.0 - across * 6.0, along * 60.0 + across * 6.0, across * 6.0]),
		[], 5.0, 0.0, Vector2.ZERO, along * 60.0))
	var arms := PushCases.plate_arms(doc, m)
	var plates: Array = []
	for a in arms:
		plates.append_array(a["plates"])
	var all_arms := true
	for pi in plates:
		all_arms = all_arms and str((doc.plates[int(pi)] as Dictionary).get("role", "")) == AirframeDocument.ROLE_ARM
	plates.sort()
	# MUTATION: reading the arm's ordinal (0..3) as the plate index lists the centre plate and an arm twice and never the last plate.
	out.append(_r("plate order: the four arms are plates 1, 2, 3 and 5 (not their ordinals 0-3), each one an arm plate", plates == [1, 2, 3, 5] and all_arms, str(plates)))
	var map := StrengthMap.of_answer(PushCases.evaluate(PushCases.FULL, _ctx(), arms, PushCases.default_inputs()))
	var stations: Array = []
	for a in map["arms"]:
		stations.append(a["profile"]["s_mm"])
	var drawn := StrengthMapShapes.build(doc, arms, stations)
	out.append(_r("plate order: every arm is drawn coloured, the arm added last too (four arms, four instances)", (drawn["insts"] as Array).size() == 4, str((drawn["insts"] as Array).size())))
	var an := PushCases.evaluate(PushCases.TWIST, _ctx(), arms, PushCases.default_inputs())
	var all_known := true
	for row in an["arms"]:
		all_known = all_known and bool(row["result"].get("known", false))
	out.append(_r("plate order: the motor-torque case is computed on every arm (none says its sideways section could not be measured)", all_known, str(an["arms"].map(func(r): return r["result"].get("reason", "ok")))))
	return out


static func _side_section() -> Array:
	var out: Array = []
	var rect := PackedFloat64Array([0, -5, 50, -5, 50, 5, 0, 5])
	var centred := PackedFloat64Array([20, -2, 30, -2, 30, 2, 20, 2])
	var offset := PackedFloat64Array([20, 0, 30, 0, 30, 4, 20, 4])
	var stations := PackedFloat64Array([10.0, 25.0])
	var plain := ArmProfile.side_section_flat(rect, [], 0, 0, 50, 0, 4.0, stations)
	out.append(_r("side section: a plain 10 x 4 mm strip is t b^3 / 12 = 333.3 mm^4 with c = 5 mm", _close(float(plain["i_m4"][0]), 4.0 * 1000.0 / 12.0 * 1.0e-12, 1.0e-9) and _close(float(plain["c_m"][0]), 5.0e-3, 1.0e-9), str(plain)))
	var hole := ArmProfile.side_section_flat(rect, [centred], 0, 0, 50, 0, 4.0, stations)
	out.append(_r("side section: a 4 mm hole in the middle takes t (b^3 - h^3) / 12 = 312 mm^4 at the hole and nothing off a section clear of it",
		_close(float(hole["i_m4"][1]), 4.0 * (1000.0 - 64.0) / 12.0 * 1.0e-12, 1.0e-9) and _close(float(hole["i_m4"][0]), float(plain["i_m4"][0]), 1.0e-9), str(hole)))
	var off := ArmProfile.side_section_flat(rect, [offset], 0, 0, 50, 0, 4.0, stations)
	# Material left at the hole: y from -5 to 0 and 4 to 5. Worked by hand: area 6, first moment -8 / 6 -> centroid -1.3333, second moment 62.
	out.append(_r("side section: a hole off-centre moves the centroid (second moment 205.33 mm^4 about it, farthest fibre 6.333 mm)",
		_close(float(off["i_m4"][1]), 4.0 * (62.0 - 6.0 * (8.0 / 6.0) * (8.0 / 6.0)) * 1.0e-12, 1.0e-9) and _close(float(off["c_m"][1]), (5.0 + 8.0 / 6.0) * 1.0e-3, 1.0e-9), str(off)))
	return out


static func _tube() -> Array:
	var out: Array = []
	var b := TestTubeBeam._tube_build(620.0, [])
	var m := FrameMaterials.load_default()
	var arms := PushCases.tube_arm(b.frame, m, VibrationModel.tube_tip_mass_kg(b), 4)
	out.append(_r("tube: a tube frame gives one tube arm model", arms.size() == 1 and str(arms[0]["kind"]) == "tube"))
	var arm: Dictionary = arms[0]
	var id_mm := 27.0
	var i := PI / 64.0 * (pow(30.0, 4.0) - pow(id_mm, 4.0)) * 1.0e-12
	var arm_len := 0.62
	var f := 100.0
	var up := PushCases.apply(arm, f, PushCases.UP)
	out.append(_r("tube: 100 N at the end of a 620 mm, 30 x 1.5 mm round tube gives M c / I at the root, F L^3 / 3 E I of droop, and 800 MPa / stress times over",
		_close(float(up["moment_nm"]), f * arm_len) and _close(float(up["stress_mpa"]), f * arm_len * 0.015 / i * 1.0e-6, 1.0e-6)
		and _close(float(up["tip_m"]), f * arm_len * arm_len * arm_len / (3.0 * 100.0e9 * i), 1.0e-6) and _close(float(up["times"]), 800.0 / (f * arm_len * 0.015 / i * 1.0e-6), 1.0e-6), str(up)))
	var side := PushCases.apply(arm, f, PushCases.SIDE)
	out.append(_r("tube: a round tube bends the same sideways as up", _close(float(side["stress_mpa"]), float(up["stress_mpa"]), 1.0e-9) and _close(float(side["tip_m"]), float(up["tip_m"]), 1.0e-9), str(side)))
	# A rectangular tube turned: the two depths swap. 30 x 20 x 2 mm: up uses height, side uses the width as the depth.
	var rect := ArmSection.uniform(300.0, ArmSection.rect_section(30.0, 20.0, 2.0), "carbon_roll_wrapped_uni_tube")
	var turned := PushCases.side_model(rect)
	var sec := ArmSection.section_at(turned, 0.0)
	out.append(_r("tube: a 30 x 20 x 2 mm rectangular tube turned sideways has the other second moment, (20 x 30^3 - 16 x 26^3) / 12 = 21565 mm^4 against 11125 mm^4 the other way",
		_close(ArmSection.second_moment_m4(sec), (20.0 * 27000.0 - 16.0 * 17576.0) / 12.0 * 1.0e-12, 1.0e-9) and _close(ArmSection.second_moment_m4(ArmSection.section_at(rect, 0.0)), (30.0 * 8000.0 - 26.0 * 4096.0) / 12.0 * 1.0e-12, 1.0e-9), str(sec)))
	var flat := ArmSection.uniform(300.0, ArmSection.plate_section(20.0, 3.0), "carbon_3k_twill_0_90")
	var flat_turned := ArmSection.section_at(PushCases.side_model(flat), 0.0)
	out.append(_r("tube: a 20 x 3 mm plate section turned sideways has 3 x 20^3 / 12 = 2000 mm^4, not the 45 mm^4 it bends with up",
		_close(ArmSection.second_moment_m4(flat_turned), 2000.0e-12, 1.0e-9) and _close(ArmSection.second_moment_m4(ArmSection.section_at(flat, 0.0)), 45.0e-12, 1.0e-9), str(flat_turned)))
	# Motor torque on the tube: 100 N and 0.5 N.m sideways, by hand: M = 100 x 0.62 + 0.5 = 62.5 N.m, sigma = M c / I, tip = F L^3 / 3EI + M0 L^2 / 2EI.
	var tq := PushCases.apply(arm, f, PushCases.SIDE, 0.5)
	out.append(_r("tube: 100 N sideways with 0.5 N.m of motor torque gives M = 62.5 N.m at the root, M c / I of stress, and F L^3 / 3EI + M0 L^2 / 2EI of movement",
		_close(float(tq["moment_nm"]), 62.5) and _close(float(tq["stress_mpa"]), 62.5 * 0.015 / i * 1.0e-6, 1.0e-6)
		and _close(float(tq["tip_m"]), f * pow(arm_len, 3.0) / (3.0 * 100.0e9 * i) + 0.5 * arm_len * arm_len / (2.0 * 100.0e9 * i), 1.0e-6), str(tq)))
	var panel_rows := PartFacts.tube_panel_rows(b.frame, b)
	var strength := ""
	for r in panel_rows:
		if str(r[0]) == "Strength":
			strength = str(r[1])
	var per_arm := float(b.peak_thrust()["thrust_n"]) / float(b.geometry.count)
	out.append(_r("tube: the Strength row states its load, this drone's full throttle per arm", strength.begins_with("at this drone's full throttle, %.0f N per arm" % per_arm), strength))
	return out


static func _moulded() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("tiny_whoop").build(catalog)
	var ctx := PushCases.context_of_build(b)
	var answer := PushCases.evaluate(PushCases.FULL, ctx, [], PushCases.default_inputs())
	var row := _row(answer)
	out.append(_r("moulded: the force is still worked out (peak thrust over the arms)", bool(answer["case"]["known"]) and _close(float(row["force_n"]), float(ctx["peak_per_arm_n"])), str(row["force_n"])))
	out.append(_r("moulded: the arm figures say what cannot be computed, and why (no arm beam)", not bool(row["result"]["known"]) and str(row["result"]["reason"]).contains("moulded"), str(row["result"])))
	var landing := PushCases.evaluate(PushCases.LANDING, ctx, [], PushCases.default_inputs())
	out.append(_r("moulded: a landing needs the arms' stiffness, so it says not computed rather than guessing one", not bool(landing["case"]["known"]) and str(landing["case"]["reason"]).contains("stiffness"), str(landing["case"]["reason"])))
	return out


static func _panel_for(class_id: String) -> ArmsDetails:
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class(class_id).build(catalog)
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	return panel


static func _ui() -> Array:
	var out: Array = []
	PushCases.forget()
	var panel := _panel_for("five_inch")
	var view := panel.push_view()
	out.append(_r("ui: the block is on the Arms tab and starts on full throttle", view != null and view.case_id() == PushCases.FULL and view.rendered_text().contains("Full throttle"), view.rendered_text().substr(0, 200)))
	# The chooser, through its own signal.
	var at := PushCases.IDS.find(PushCases.LANDING)
	view.picker.select(at)
	view.picker.item_selected.emit(at)
	out.append(_r("ui: choosing flat landing through the picker shows the drop-height input", view.case_id() == PushCases.LANDING and view.spins.has("drop_cm"), str(view.spins.keys())))
	var spin: SpinBox = view.spins["drop_cm"]
	spin.value = 80.0
	spin.value_changed.emit(80.0)
	var ctx := PushCases.context_of_build(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()))
	var forces: Array = view.answer()["case"]["forces"]
	var want := PushCases.impact_force_n(float(ctx["mass_kg"]), PushCases.total_stiffness(PushCases.plate_arms(AirframeDocument.from_catalog_frame(DesignSession.default_for_class("five_inch").build(PartsCatalog.load_default()).frame), FrameMaterials.load_default()), 4), 0.8) / 4.0
	out.append(_r("ui: typing 80 cm in the drop spin box changes the push on the arm to the energy-method force", _close(float(forces[0]), want, 1.0e-6), "%s vs %s" % [forces[0], want]))
	# 45 deg weave fix: at 80 cm the 45-deg arm breaks, so the headline may read "This push, weakest place" instead of "Holds this push".
	out.append(_r("ui: each distinct arm shows force, moment, highest stress, where, tip movement, holds N times over and what breaks first",
		_has_all(view.rendered_text(), ["Push on this arm", "Bending moment", "Highest stress", "Where", "Motor end moves", "What breaks first"])
			and (view.rendered_text().contains("Holds this push") or view.rendered_text().contains("This push, weakest place")), view.rendered_text()))
	# The fold.
	var closed := not view.is_folded_open()
	view.fold_button.pressed.emit()
	out.append(_r("ui: 'How this is worked out' is folded until opened, then open", closed and view.is_folded_open() and view.fold_button.text.begins_with("How this is worked out"), view.fold_button.text))
	# Own push through every control.
	view.select_case(PushCases.OWN)
	view.direction_picker.select(2)
	view.direction_picker.item_selected.emit(2)
	view.all_arms_check.button_pressed = true
	view.all_arms_check.toggled.emit(true)
	var own_spin: SpinBox = view.spins["own_n"]
	own_spin.value = 25.0
	own_spin.value_changed.emit(25.0)
	var oc: Dictionary = view.answer()["case"]
	out.append(_r("ui: own push 25 N sideways on every arm reaches the case", str(oc["direction"]) == PushCases.SIDE and _close(float(oc["forces"][0]), 25.0) and str(oc["where"]).contains("every arm"), str(oc)))
	# Leaving the tab and coming back: a new page remembers the case and every input.
	panel.free()
	var again := _panel_for("five_inch")
	var back := again.push_view()
	out.append(_r("ui: the choice and inputs survive leaving and returning to the tab", back.case_id() == PushCases.OWN and _close((back.spins["own_n"] as SpinBox).value, 25.0) and back.direction_picker.selected == 2 and back.all_arms_check.button_pressed,
		"%s %s" % [back.case_id(), PushCases.remembered()]))
	again.free()
	# Tube and moulded pages.
	PushCases.forget()
	var tube_b := TestTubeBeam._tube_build(620.0, [])
	var tube_panel := ArmsDetails.new()
	tube_panel.render(AirframeDocument.from_catalog_frame(tube_b.frame))
	tube_panel.render_tube(tube_b.frame, tube_b)
	var per_arm := float(tube_b.peak_thrust()["thrust_n"]) / float(tube_b.geometry.count)
	var tube_text := tube_panel.push_view().rendered_text()
	out.append(_r("ui: a tube page pushes the tube arm with this drone's per-arm thrust", tube_text.contains("%.0f N" % per_arm) and tube_text.to_lower().contains("tube arm") and tube_text.contains("Holds this push"), tube_text.substr(0, 300)))
	var all_text := "\n".join(TestFrameText.texts_of(tube_panel))
	out.append(_r("ui: a tube page never says 0/90 layup (a roll-wrapped unidirectional tube has no weave)", not all_text.contains("0/90 layup"), ""))
	tube_panel.free()
	var whoop := _panel_for("tiny_whoop")
	var whoop_text := whoop.push_view().rendered_text()
	out.append(_r("ui: a moulded frame's page shows the force and says the arm figures are not computed", whoop_text.contains("Push on this arm") and whoop_text.contains("not computed"), whoop_text.substr(0, 300)))
	whoop.free()
	PushCases.forget()
	return out


## Item 3b: where the block sits, how a worst case is worded, one answer for twist, no repeated lines, the opening case.
static func _around() -> Array:
	var out: Array = []
	PushCases.forget()
	var panel := _panel_for("five_inch")
	var view := panel.push_view()
	# 5. Opens on full throttle; the 50 cm is only the starting value of the drop input.
	var opening := view.rendered_text()
	out.append(_r("open: a fresh block opens on full throttle and shows no drop height", view.case_id() == PushCases.FULL and opening.contains("Full throttle") and not opening.contains("Drop height") and not opening.contains("50 cm") and view.spins.is_empty(), opening.substr(0, 160)))
	view.select_case(PushCases.LANDING)
	out.append(_r("open: choosing flat landing shows the drop input starting at 50 cm", view.spins.has("drop_cm") and _close((view.spins["drop_cm"] as SpinBox).value, 50.0), str(view.spins.keys())))
	# 2. Worst-case wording on both landing cases, figures kept.
	var spin: SpinBox = view.spins["drop_cm"]
	spin.value = 150.0
	spin.value_changed.emit(150.0)
	var landing_text := view.rendered_text()
	var push_n := PushCasesView._n(float(view.answer()["arms"][0]["force_n"]))
	out.append(_r("worst case: a 150 cm flat landing says 'could break' and why, and keeps its figures (the push in newtons, how many times too hard)",
		landing_text.contains("could break") and landing_text.contains("Worst case: hard ground, and the arms take all of it") and landing_text.contains(push_n + " N") and landing_text.contains("times too hard"), landing_text))
	out.append(_r("worst case: the headline never says a bare 'breaks' for a landing", not landing_text.contains("breaks\n") and not landing_text.contains("breaks (") and not landing_text.contains("breaks:"), landing_text))
	view.select_case(PushCases.ONE_ARM)
	view.set_input("drop_cm", 150.0)
	var one_text := view.rendered_text()
	out.append(_r("worst case: one arm hits first says the same", one_text.contains("could break") and one_text.contains("Worst case: hard ground, and the arms take all of it"), one_text))
	view.select_case(PushCases.OWN)
	view.set_input("own_n", 2000.0)
	var own_text := view.rendered_text()
	out.append(_r("worst case: a real force that breaks the arm (your own 2000 N) still says 'breaks', not 'could break'", own_text.contains("breaks") and not own_text.contains("could break"), own_text))
	view.select_case(PushCases.FULL)
	out.append(_r("worst case: full throttle carries no worst-case line (its force is the real one)", not view.rendered_text().contains("Worst case"), view.rendered_text()))
	# 4. One headline answer; one tag for a group sharing it.
	out.append(_r("duplicates: 'Holds this push' appears once on full throttle (headline only, one arm shown)", view.rendered_text().count("Holds this push") == 1, view.rendered_text()))
	view.select_case(PushCases.LANDING)
	view.set_input("drop_cm", 150.0)
	var landing_again := view.rendered_text()
	# 150 cm on the catalogue 5in (generated heights: the arm tips taken): the arm breaks, so the ONE headline names that arm and carries the one
	# verdict; never "holds" beside it, never a body place (its exact figure is hand-worked in _landing_exact).
	var first150: Dictionary = view.map_block.first_break()
	# 45 deg weave fix: the weaker 45-deg arm puts "- outside the beam formula's range" between the name and the verdict, so the name is counted alone.
	out.append(_r("duplicates: on a 150 cm landing the headline names the arm once ('This push, weakest place (%s)') with one 'could break' and no 'Holds this push'" % str(first150.get("name", "?")),
		str(first150.get("which", "")) == "arm" and landing_again.count("This push, weakest place (%s)" % str(first150.get("name", "?"))) == 1 and landing_again.count("could break") == 1
		and not landing_again.contains("Holds this push"), landing_again))
	out.append(_r("duplicates: the landing arm rows all wear 'estimate', so the chip is drawn once, not on every row (and every row still records it)",
		view.chips_drawn() == 1 and view.row_tag("Bending moment") == SourceTag.ESTIMATE and view.row_tag("Push on this arm") == SourceTag.ESTIMATE, str(view.chips_drawn())))
	view.select_case(PushCases.FULL)
	out.append(_r("duplicates: full throttle rows differ in tag (the force is derived), so each row keeps its own chip", view.chips_drawn() >= 4, str(view.chips_drawn())))
	# 3. The torque case: nothing is called a twist stress or angle, and the headline area says what is not checked.
	view.select_case(PushCases.TWIST)
	var tq_text := view.rendered_text()
	out.append(_r("torque case: no twist stress, angle or 'holds' row is drawn (nothing twists the arm along its length here)", not tq_text.contains("Twist stress") and not tq_text.contains("Twist angle") and not tq_text.contains("Twist holds"), tq_text))
	out.append(_r("torque case: the headline area says how twisting is worked out and why no limit is shown", tq_text.contains("Twisting along the arm") and tq_text.contains("No shear strength is sourced"), tq_text))
	view.select_case(PushCases.FULL)
	out.append(_r("torque case: no other case carries the twist sentence", not view.rendered_text().contains("Twist strength"), view.rendered_text()))
	# 6. The thrust sentence.
	view.select_case(PushCases.FULL)
	var how := view.how_text()
	out.append(_r("how: says the thrust is what this battery can really deliver, so it can be lower than the bench thrust-to-weight", how.contains("what this battery can really deliver") and how.contains("lower than the bench thrust-to-weight"), how))
	# 1. Placement, through the host's own call.
	panel.apply_width(1300.0)
	out.append(_r("place: a wide page puts the block at the top of the right column, ahead of the notes", panel.push_column() == "right" and view.get_index() == 0 and view.get_parent() == panel._right, panel.push_column()))
	panel.apply_width(1000.0)
	out.append(_r("place: a narrow page stacks it first, before the arm geometry", panel.push_column() == "left" and view.get_index() == 0 and view.get_parent() == panel._left and panel._plate_box.get_index() > view.get_index(), panel.push_column()))
	panel.apply_width(1280.0)
	out.append(_r("place: and back to the right column when the page widens again", panel.push_column() == "right", panel.push_column()))
	panel.free()
	PushCases.forget()
	return out


## Item 7d E: the headline and the line under it name ONE place. "" when they agree (or the line names none), else what each says.
static func one_place_problem(text: String) -> String:
	var lead := "The answer above is for the "
	var at := text.find(lead)
	if at < 0:
		return ""
	if text.find(lead, at + 1) >= 0:
		return "the line is said twice"
	var rest := text.substr(at + lead.length())
	var cut := rest.length()
	for stop in [". ", ".\n"]:
		if rest.find(stop) >= 0:
			cut = mini(cut, rest.find(stop))
	if cut == rest.length() and rest.ends_with("."):
		cut = rest.length() - 1
	var under := rest.substr(0, cut)
	for head in ["Holds this push (", "This push, weakest place ("]:
		var h := text.find(head)
		if h >= 0:
			return "" if text.substr(h + head.length()).begins_with(under + ")") else "headline '%s' vs line '%s'" % [text.substr(h, head.length() + under.length() + 12), under]
	return "no headline place for line '%s'" % under


## Every push on the stock 5in (catalogue document and shipped drawing): the headline's place and the line's place are the same words.
static func _one_place_named() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	for drawn in [false, true]:
		PushCases.forget()
		var doc: AirframeDocument = FittedFrame.arm_document(b.frame) if drawn else AirframeDocument.from_catalog_frame(b.frame)
		var panel := ArmsDetails.new()
		panel.render(doc)
		panel.render_tube(b.frame, b)
		var view := panel.push_view()
		var bad: Array = []
		var said := 0
		for id in PushCases.IDS:
			view.select_case(str(id))
			var text := view.rendered_text()
			said += 1 if text.contains("The answer above is for the ") else 0
			var why := one_place_problem(text)
			if why != "":
				bad.append("%s: %s" % [id, why])
		out.append(_r("one place (%s): on every push the headline and the line under it name the same place (%d pushes carry the line)" % ["drawing" if drawn else "catalogue", said],
			bad.is_empty() and said >= 5, str(bad)))
		panel.free()
	PushCases.forget()
	return out


static func _has_all(text: String, needles: Array) -> bool:
	for n in needles:
		if not text.contains(str(n)):
			return false
	return true


## Nothing that shipped before moves: the plate Arms rows of the 5" class, as the code before this item printed them.
static func _unchanged() -> Array:
	var out: Array = []
	PushCases.forget()
	var panel := _panel_for("five_inch")
	# 45 deg weave fix: the stock X arms run 45 deg to the drawing's x and the maker does not give the weave, so the worse direction (45) is
	# shown: E(45) 49 GPa and the 45-deg ultimate 137.758 MPa (2 x tau12 at 5 % strain) replace 70 GPa and 600 MPa:
	# k 74431 x 49/70 = 52102 N/m, mode 782 x sqrt(49/70) = 654 Hz, break 486.4 x 137.758/600 = 112 N; stress per newton does not move.
	var golden := {"k_tip": "52102 N/m", "mode_bare": "654 Hz", "stress_root": "1.2 MPa/N", "break_load": "112 N"}
	for key in golden:
		var f := panel.fact(key)
		out.append(_r("unchanged: the 5\" %s row still reads %s" % [key, golden[key]], "%s %s" % [f["value"], f["unit"]] == golden[key], "%s %s" % [f["value"], f["unit"]]))
	# 45 deg weave fix: the 45-deg arm breaks at 112 N, not 486, so the whole-aircraft crash speed (linear in the break load) falls from 2.5 m/s
	# (32 cm) to 2.5 x 112/486 = 0.7 m/s (2 cm).
	out.append(_r("unchanged: the 5\" crash-speed row reads 0.7 m/s (2 cm drop) at the 45-deg figures", str(panel.fact("crash_speed")["value"]).begins_with("about 0.7 m/s (2 cm drop)"), str(panel.fact("crash_speed")["value"])))
	# The assumed sentence is said once.
	panel.free()
	var wide := _panel_for("cinelifter")
	var notes := "\n".join(TestFrameText.texts_of(wide))
	out.append(_r("the width-assumed sentence is said once on the page of a frame whose arm width nobody published", notes.count(ArmsDetails.WIDTH_NOTE) == 1, str(notes.count(ArmsDetails.WIDTH_NOTE))))
	wide.free()
	return out


# ---------------------------------------------------------------------------
# Item 3c: the twelve planted errors the first suite missed, and the new rules. Every number is worked by hand from the constants at the top.
# ---------------------------------------------------------------------------

## A uniform plate arm of another thickness (the second kind of arm), with its sideways section written in by hand.
static func _arm_t(count: int, thickness: float, arm_name: String) -> Dictionary:
	var beam := ArmBeam.uniform(L, B, thickness, T3K, FrameMaterials.load_default())
	var i_side := thickness * B * B * B / 12.0
	var side := {"i_m4": PackedFloat64Array([i_side, i_side]), "c_m": PackedFloat64Array([B / 2.0, B / 2.0])}
	return {"name": arm_name, "count": count, "kind": "plate", "beam": beam, "side": side, "k_up": beam.k_tip_n_per_m(),
		"k_side": PushCases._side_stiffness(beam, side), "weakest": false}


static func _view_for(arms: Array, ctx: Dictionary = {}) -> PushCasesView:
	PushCases.forget()
	var v := PushCasesView.new()
	var c := ctx if not ctx.is_empty() else _ctx()
	v.show_for(func() -> Dictionary: return c, func() -> Array: return arms)
	return v


static func _tube_frame(section: Dictionary, length_mm: float, joints: Array = []) -> Dictionary:
	var m := ArmSection.uniform(length_mm, section, "")
	m["material_custom"] = ArmSection.custom_material("test tube", 1500.0, 100.0, 800.0)
	if not joints.is_empty():
		m["joints"] = joints
	return {"arm_model": m}


static func _planted_physics() -> Array:
	var out: Array = []
	var mg := 0.6 * G
	var mats := FrameMaterials.load_default()
	# Where the highest stress is: a 12 mm strip that narrows to 3 mm at 60 mm. sigma = 6 F (L - s) / (b t^2): 8.3, 5.0, then 13.3 at 60 mm.
	var stepped := ArmBeam.make(L, PackedFloat64Array([0.0, 0.04, 0.06, 0.1]), PackedFloat64Array([B, B, 0.003, 0.003]), T, T3K, mats)
	var i_step := PackedFloat64Array()
	var c_step := PackedFloat64Array()
	for b_m in [B, B, 0.003, 0.003]:
		i_step.append(T * b_m * b_m * b_m / 12.0)
		c_step.append(b_m / 2.0)
	var arm_step := {"name": "stepped", "count": 1, "kind": "plate", "beam": stepped, "side": {"i_m4": i_step, "c_m": c_step}, "k_up": stepped.k_tip_n_per_m(), "k_side": 1.0, "weakest": true}
	var at := PushCases.apply(arm_step, 10.0, PushCases.UP)
	out.append(_r("where: the highest stress of a narrowing arm is 60 mm beyond the grip (not the grip), 6 x 10 x 0.04 / (0.003 x 0.003^2) = 88.89 MPa",
		_close(float(at["where_mm"]), 60.0) and str(at["where"]).begins_with("60 mm beyond the grip") and _close(float(at["stress_mpa"]), 88.889, 1.0e-4), str(at)))
	# A landing shared by stiffness: two arms of 5670 and 1680 N/m, two of each.
	var thick := _arm_t(2, T, "thick arm")
	var thin := _arm_t(2, 0.002, "thin arm")
	out.append(_r("shared landing: the thin arm's stiffness is 3 E I / L^3 = 3 x 70e9 x 8e-12 / 0.001 = 1680 N/m", _close(float(thin["k_up"]), 1680.0, 1.0e-9) and _close(float(thick["k_up"]), 5670.0, 1.0e-9), str(thin["k_up"])))
	var k_all := 2.0 * 5670.0 + 2.0 * 1680.0
	var f_all := mg + sqrt(mg * mg + 2.0 * k_all * mg * 0.3)
	var land := PushCases.evaluate(PushCases.LANDING, _ctx(), [thick, thin], PushCases.default_inputs().merged({"drop_cm": 30.0}, true))
	out.append(_r("shared landing: a drop of 30 cm puts the total m g + sqrt((m g)^2 + 2 K m g h) on four arms in proportion to their stiffness, 5670 : 1680",
		_close(float(land["arms"][0]["force_n"]), f_all * 5670.0 / k_all, 1.0e-9) and _close(float(land["arms"][1]["force_n"]), f_all * 1680.0 / k_all, 1.0e-9)
		and float(land["arms"][0]["force_n"]) > 3.0 * float(land["arms"][1]["force_n"]), "%s %s" % [land["arms"][0]["force_n"], land["arms"][1]["force_n"]]))
	# Arms the frame has beyond the measured ones count at the mean.
	out.append(_r("unmeasured arms: two measured arms of a four-arm frame stand for the other two, so K = 4 x 5670 = 22680 N/m",
		_close(PushCases.total_stiffness([_arm(2)], 4), 22680.0, 1.0e-9) and _close(PushCases.total_stiffness([_arm(4)], 4), 22680.0, 1.0e-9), str(PushCases.total_stiffness([_arm(2)], 4))))
	var part := PushCases.evaluate(PushCases.LANDING, _ctx(), [_arm(2)], PushCases.default_inputs().merged({"drop_cm": 30.0}, true))
	var f_part := mg + sqrt(mg * mg + 2.0 * 22680.0 * mg * 0.3)
	out.append(_r("unmeasured arms: and the landing force on a measured arm is its share of that total, a quarter", _close(float(part["arms"][0]["force_n"]), f_part / 4.0, 1.0e-9), str(part["arms"][0]["force_n"])))
	# The pull warning is given as soon as the pull is over what the motors can do, not a margin later.
	var limit := 40.0 / mg
	var just_over := PushCases.pull_out(_ctx(), [_arm()], limit * 1.02)
	var just_under := PushCases.pull_out(_ctx(), [_arm()], limit * 0.99)
	out.append(_r("pull warning: 2% over the most the motors can pull (%.2f g) is warned, 1%% under is not" % limit, not (just_over["warnings"] as Array).is_empty() and (just_under["warnings"] as Array).is_empty(), str(just_over["warnings"])))
	# The build's torque on one arm: one motor's torque, not one per arm; and a coaxial pair cancels.
	var catalog := PartsCatalog.load_default()
	var five := DesignSession.default_for_class("five_inch").build(catalog)
	var fctx := PushCases.context_of_build(five)
	var each_hand := float(five.peak_thrust()["thrust_n"]) / 4.0 * five.k_q / five.k_t
	# Battery item 2a (2026-12-30): the 5" reference 4S 1500 is 23.5 mOhm, not 15, so full-throttle torque is 0.0937 N.m, not 0.0993 (x 0.922); same hand formula, lower peak thrust.
	out.append(_r("build torque: a 5\" motor's torque at full throttle is (peak thrust / 4) x k_q / k_t = %.4f N.m on its own arm, about 0.094, not times the arms" % each_hand,
		_close(float(fctx["torque_nm"]), each_hand, 1.0e-9) and absf(float(fctx["torque_nm"]) - 0.0937) < 0.0005, str(fctx["torque_nm"])))
	var coax := DesignSession.default_for_class("cinelifter").build(catalog)
	var cctx := PushCases.context_of_build(coax)
	var each_coax := float(coax.peak_thrust()["thrust_n"]) * coax.k_q / (coax.k_t * coax.thrust_rotor_equivalents())
	out.append(_r("coaxial torque: the pair turn opposite ways at one speed, so each motor's %.3f N.m cancels to nothing on the arm (the flight model's added 0.857 is its yaw model, not the arm's load)" % each_coax,
		_close(float(cctx["torque_each_nm"]), each_coax, 1.0e-9) and absf(float(cctx["torque_nm"])) < 1.0e-9 * each_coax, "%s %s" % [cctx["torque_each_nm"], cctx["torque_nm"]]))
	var coax_case := PushCases.evaluate(PushCases.TWIST, cctx, [_arm()], PushCases.default_inputs().merged({"side_n": 5.0}, true))
	out.append(_r("coaxial torque: so the torque case on a pair is the sideways push alone (M = F L)", _close(float(coax_case["arms"][0]["result"]["moment_nm"]), 5.0 * L, 1.0e-9), str(coax_case["arms"][0]["result"]["moment_nm"])))
	# A rectangular tube bends about the other axis sideways: 30 x 20 x 2 mm, 300 mm, E = 100 GPa.
	var rect := _tube_frame(ArmSection.rect_section(30.0, 20.0, 2.0), 300.0)
	var rarm: Dictionary = PushCases.tube_arm(rect, mats, 0.0, 4)[0]
	var i_up := (30.0 * 8000.0 - 26.0 * 4096.0) / 12.0 * 1.0e-12
	var i_sd := (20.0 * 27000.0 - 16.0 * 17576.0) / 12.0 * 1.0e-12
	out.append(_r("rectangular tube: it is stiffer sideways, 3 E I / L^3 = 123 615 N/m up and 239 614 N/m sideways",
		_close(float(rarm["k_up"]), 3.0 * 100.0e9 * i_up / 0.027, 1.0e-6) and _close(float(rarm["k_side"]), 3.0 * 100.0e9 * i_sd / 0.027, 1.0e-6) and float(rarm["k_side"]) > 1.9 * float(rarm["k_up"]), "%s %s" % [rarm["k_up"], rarm["k_side"]]))
	var rside := PushCases.apply(rarm, 100.0, PushCases.SIDE)
	out.append(_r("rectangular tube: 100 N sideways moves the end F / k_side = 0.417 mm and stresses the root M c / I with c = 15 mm",
		_close(float(rside["tip_m"]), 100.0 / (3.0 * 100.0e9 * i_sd / 0.027), 1.0e-6) and _close(float(rside["stress_mpa"]), 30.0 * 0.015 / i_sd * 1.0e-6, 1.0e-6), str(rside)))
	# A joint's rated moment: a fold hinge at 300 mm of a 620 mm round tube, rated 2 N.m: 20 N puts 20 x 0.32 = 6.4 N.m on it.
	var rated := _tube_frame(ArmSection.round_section(30.0, 1.5), 620.0, [ArmJoint.make(300.0, "fold_hinge", 5.0, null, 2.0)])
	var rated_arm: Dictionary = PushCases.tube_arm(rated, mats, 0.0, 4)[0]
	var rr := PushCases.apply(rated_arm, 20.0, PushCases.UP)
	out.append(_r("joint rating: a hinge rated 2 N.m under 6.4 N.m holds 0.3125 times over, and it, not the tube (59 times), is what breaks first",
		_close(float(rr["times"]), 2.0 / 6.4, 1.0e-6) and str(rr["breaks_first"]).begins_with("the joint"), str(rr)))
	# A joint with no rating is not checked, and the answer must not name the tube root as what breaks first without saying so.
	var unrated := _tube_frame(ArmSection.round_section(30.0, 1.5), 620.0, [ArmJoint.make(300.0, "fold_hinge", 5.0)])
	var ur := PushCases.apply(PushCases.tube_arm(unrated, mats, 0.0, 4)[0], 20.0, PushCases.UP)
	out.append(_r("what breaks first: a hinge with no rating is said to be not checked because its rating is unknown",
		str(ur["breaks_first"]).contains("not checked because its rating is unknown") and str(ur["breaks_first"]).contains("fold_hinge at 300 mm") and (ur["unchecked_joints"] as Array).size() == 1, str(ur["breaks_first"])))
	var plain := PushCases.apply(PushCases.tube_arm(_tube_frame(ArmSection.round_section(30.0, 1.5), 620.0), mats, 0.0, 4)[0], 20.0, PushCases.UP)
	out.append(_r("what breaks first: a tube with no joints at all still says the tube at the root, with nothing unchecked", str(plain["breaks_first"]) == "the tube at the root" and (plain["unchecked_joints"] as Array).is_empty(), str(plain["breaks_first"])))
	# The beam formula is only for small bends: 56 N moves the hand arm's end 9.88 mm (under a tenth of 100 mm), 58 N moves it 10.23 mm.
	out.append(_r("large bend: 56 N (9.88 mm of 100 mm) is inside the formula, 58 N (10.23 mm) is outside it",
		not bool(PushCases.apply(_arm(), 56.0, PushCases.UP)["large_move"]) and bool(PushCases.apply(_arm(), 58.0, PushCases.UP)["large_move"]), "%s %s" % [56.0 / 5670.0, 58.0 / 5670.0]))
	# Weakest tag.
	out.append(_r("tags: the weakest of derived and estimate is estimate; a characteristic tier is an estimate and an engineering one is derived",
		PushCases.weakest_tag([SourceTag.DERIVED, SourceTag.ESTIMATE]) == SourceTag.ESTIMATE and PushCases.weakest_tag([SourceTag.DERIVED, SourceTag.DERIVED]) == SourceTag.DERIVED
		and PushCases.tier_tag("characteristic") == SourceTag.ESTIMATE and PushCases.tier_tag("engineering") == SourceTag.DERIVED, ""))
	# The cap.
	var own_spec: Dictionary = PushCases.inputs_of(PushCases.OWN)[0]
	var side_spec: Dictionary = PushCases.inputs_of(PushCases.TWIST)[0]
	out.append(_r("force cap: the own-push and side-push boxes take at least 100 000 N, far over ten times the strongest arm's 2881 N breaking load",
		float(own_spec["max"]) >= 1.0e5 and float(side_spec["max"]) >= 1.0e5, "%s %s" % [own_spec["max"], side_spec["max"]]))
	var big := PushCases.apply(_arm(), 1000.0, PushCases.UP)
	out.append(_r("force cap: 1000 N on the hand arm is worked out whole, M = 100 N.m, 5556 MPa, not cut to a lower force",
		_close(float(big["moment_nm"]), 100.0) and _close(float(big["stress_mpa"]), 1000.0 * L * (T / 2.0) / I_UP * 1.0e-6, 1.0e-9), str(big)))
	var own_big := PushCases.evaluate(PushCases.OWN, _ctx(), [_arm()], PushCases.default_inputs().merged({"own_n": 5000.0}, true))
	out.append(_r("force cap: an own push of 5000 N reaches the arm as 5000 N", _close(float(own_big["arms"][0]["force_n"]), 5000.0), str(own_big["arms"][0]["force_n"])))
	return out


static func _planted_screen() -> Array:
	var out: Array = []
	var mg := 0.6 * G
	var thick := _arm_t(2, T, "thick arm")
	var thin := _arm_t(2, 0.002, "thin arm")
	# Rounding of small numbers keeps two decimals, mid numbers one, large none.
	out.append(_r("rounding: 0.123 reads 0.12, 5.678 reads 5.68, 12.34 reads 12.3, 123.4 reads 123",
		PushCasesView._n(0.123) == "0.12" and PushCasesView._n(5.678) == "5.68" and PushCasesView._n(12.34) == "12.3" and PushCasesView._n(123.4) == "123", "%s %s %s %s" % [PushCasesView._n(0.123), PushCasesView._n(5.678), PushCasesView._n(12.34), PushCasesView._n(123.4)]))
	# The motor end's movement as printed: 10 N / 5670 N/m = 1.76 mm.
	var v := _view_for([_arm()])
	v.select_case(PushCases.OWN)
	v.set_input("own_n", 10.0)
	var text := v.rendered_text()
	out.append(_r("movement on screen: 10 N on the hand arm moves the end 1.76 mm, printed as 1.76", text.contains("Motor end moves: 1.76 mm"), text))
	# A warning must reach the screen.
	v.select_case(PushCases.PULL)
	v.set_input("pull_g", 30.0)
	text = v.rendered_text()
	out.append(_r("pull warning on screen: asking 30 g of a build that can pull 6.8 g is said in words", text.contains("cannot pull 30.0 g"), text))
	# The at-limit digits: a stout 12 x 8 mm arm breaks at S b t^2 / 6 L = 768 N up, and at that push it moves 7.1 mm (inside the formula).
	var sv := _view_for([_arm_t(1, 0.008, "stout")])
	sv.select_case(PushCases.OWN)
	sv.set_input("own_n", 768.0)
	var cell: Dictionary = sv._strip.cells()[0]
	sv.set_input("own_n", 770.0)
	var cell2: Dictionary = sv._strip.cells()[0]
	out.append(_r("at the limit: 768 N (exactly the breaking load) reads 'right at its limit', and so does 770 N",
		str(cell["value"]) == "right at its limit" and str(cell2["value"]) == "right at its limit", "%s %s" % [cell, cell2]))
	sv.set_input("own_n", 800.0)
	var over := sv._strip.cells()[0] as Dictionary
	sv.set_input("own_n", 730.0)
	var under := sv._strip.cells()[0] as Dictionary
	out.append(_r("at the limit: 800 N says breaks, 1.04 times too hard; 730 N says holds 1.05 times over; never '1.0 times too hard'",
		str(over["value"]) == "breaks" and str(over["unit"]) == "(1.04 times too hard)" and str(under["value"]) == "1.05" and str(under["unit"]) == "times over", "%s %s" % [over, under]))
	sv.free()
	# Large bend on screen.
	v.set_input("own_n", 58.0)
	text = v.rendered_text()
	out.append(_r("large bend on screen: 58 N says the figure is outside what the formula can tell, in the headline, the row and a notice",
		str(v._strip.cells()[0]["label"]).contains("outside the beam formula's range") and text.contains("outside what the formula can tell (it says 10 mm)") and text.contains("only valid for small bends"), text))
	# The headline's tag: the weakest of the case (derived) and the carbon's characteristic strength.
	v.select_case(PushCases.HOVER)
	out.append(_r("headline tag: hovering rests on a derived force and a characteristic breaking load, so the headline says estimate; the moment, which uses neither, stays derived",
		str(v._strip.cells()[0]["tag"]) == SourceTag.ESTIMATE and v.row_tag("Bending moment") == SourceTag.DERIVED and v.row_tag("Highest stress") == SourceTag.DERIVED, "%s %s" % [v._strip.cells()[0]["tag"], v.row_tag("Bending moment")]))
	out.append(_r("movement tag: the tip movement leans on the carbon's modulus tier, so it is no stronger than that", v.row_tag("Motor end moves") == PushCases.tier_tag(str((FrameMaterials.load_default().get_material(T3K).get("catalog", {}) as Dictionary).get("modulus_tier", ""))), v.row_tag("Motor end moves")))
	# How it is worked out: the true statement about bending strength.
	var how := v.how_text()
	out.append(_r("how: does not say no bending strength is sourced; says the table holds bending strengths for carbon twill from other products and that the lower pulling strength is used",
		not how.contains("no bending strength is sourced") and how.contains("bending strengths for carbon twill") and how.contains("lower of the two") and how.contains("1000000 N"), how))
	# Arms that differ: each arm's own push; the headline names the weakest.
	var two := _view_for([thick, thin])
	two.select_case(PushCases.FULL)
	var head: Dictionary = two._strip.cells()[0]
	out.append(_r("headline arm: with a 3 mm and a 2 mm arm the headline is the thin arm, 48 N / 10 N = 4.8 times over, and says so",
		str(head["label"]) == "Holds this push (thin arm)" and str(head["value"]) == "4.8" and str(head["unit"]) == "times over", str(head)))
	two.select_case(PushCases.LANDING)
	two.set_input("drop_cm", 30.0)
	var k_all := 2.0 * 5670.0 + 2.0 * 1680.0
	var f_all := mg + sqrt(mg * mg + 2.0 * k_all * mg * 0.3)
	var says := two.rendered_text()
	out.append(_r("each arm's own push: the sentence gives the thick arm %.1f N and the thin arm %.1f N, not one figure for every arm" % [f_all * 5670.0 / k_all, f_all * 1680.0 / k_all],
		says.contains("thick arm %.1f N" % (f_all * 5670.0 / k_all)) and says.contains("thin arm %.1f N" % (f_all * 1680.0 / k_all)) and not says.contains("of every arm"), says))
	two.free()
	# Typing counts without Enter.
	v.select_case(PushCases.LANDING)
	v.set_input("drop_cm", 50.0)
	var spin: SpinBox = v.spins["drop_cm"]
	var le := spin.get_line_edit()
	le.text = "90"
	le.text_changed.emit("90")
	var before := float(v.answer()["arms"][0]["force_n"])
	v.settle_typing()
	var f90 := mg + sqrt(mg * mg + 2.0 * 22680.0 * mg * 0.9)
	out.append(_r("typing: 90 typed and not entered is not counted until typing pauses, then the field shows 90 and the push is the 90 cm force (%.1f N)" % (f90 / 4.0),
		_close(before, (mg + sqrt(mg * mg + 2.0 * 22680.0 * mg * 0.5)) / 4.0, 1.0e-9) and _close(spin.value, 90.0) and _close(float(v.answer()["arms"][0]["force_n"]), f90 / 4.0, 1.0e-9), "%s %s" % [before, v.answer()["arms"][0]["force_n"]]))
	le.text = "70"
	le.text_changed.emit("70")
	le.focus_exited.emit()
	var f70 := mg + sqrt(mg * mg + 2.0 * 22680.0 * mg * 0.7)
	out.append(_r("typing: losing focus counts it too", _close(spin.value, 70.0) and _close(float(v.answer()["arms"][0]["force_n"]), f70 / 4.0, 1.0e-9), str(v.answer()["arms"][0]["force_n"])))
	out.append(_r("typing: a pause timer is wired (one shot, a second or less)", v._typing != null and v._typing.one_shot and v._typing.wait_time <= 1.0 and v._typing.timeout.is_connected(v.settle_typing), ""))
	v.select_case(PushCases.OWN)
	var own_spin: SpinBox = v.spins["own_n"]
	own_spin.get_line_edit().text = "5000000"
	own_spin.get_line_edit().text_changed.emit("5000000")
	v.settle_typing()
	text = v.rendered_text()
	out.append(_r("typing: a number over the box's limit is cut to it and says so, and the field and the answer agree",
		_close(own_spin.value, PushCases.FORCE_CAP_N) and text.contains("1000000 N was used, not what was typed") and _close(float(v.answer()["arms"][0]["force_n"]), PushCases.FORCE_CAP_N), text))
	v.free()
	# The torque case is a bend, on screen: 5" build, and a pair.
	var panel := _panel_for("five_inch")
	var fv := panel.push_view()
	fv.select_case(PushCases.TWIST)
	var ft := fv.rendered_text()
	out.append(_r("torque case on screen: says 'Motor torque and side push', the net torque bends the arm sideways, and there is no twist figure", ft.contains("Motor torque and side push") and ft.contains("bends the arm sideways as well") and not ft.contains("Twist stress"), ft))
	panel.free()
	var whoop := _panel_for("tiny_whoop")
	var wv := whoop.push_view()
	wv.select_case(PushCases.TWIST)
	var wt := wv.rendered_text()
	out.append(_r("whoop: the torque case says the arm figures are not computed and why, and shows no 0.00 stress", wt.contains("Arm figures: not computed") and wt.contains("moulded") and not wt.contains("Twist stress"), wt))
	whoop.free()
	PushCases.forget()
	return out


## Flat landing and one-arm-first: the answer is the arm that holds the push the fewest times over FOR THAT CASE, which is not always the
## arm with the lowest breaking load (a softer arm takes less of a flat landing, and breaks at a higher speed). Worked out here per arm.
static func _worst_arm() -> Array:
	var out: Array = []
	PushCases.forget()
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var doc := TestF100CCrash._weak_doc(catalog, 0.25, 0)
	var m := FrameMaterials.load_default()
	var aset := ArmStrength.arm_set(doc, m)
	var ctx := PushCases.context_of_build(b)
	var mass := float(ctx["mass_kg"])
	var drop_m := 0.8
	var arms: Array = aset["arms"]
	var k_total := 0.0
	for a in arms:
		k_total += (a["beam"] as ArmBeam).k_tip_n_per_m()
	var total := PushCases.impact_force_n(mass, k_total, drop_m)
	var lowest_load := 0
	for i in arms.size():
		if float(arms[i]["break_n"]) < float(arms[lowest_load]["break_n"]) * 0.999:
			lowest_load = i
	var want := {}
	for id in [PushCases.LANDING, PushCases.ONE_ARM]:
		var best := -1
		var best_times := INF
		for i in arms.size():
			var k := (arms[i]["beam"] as ArmBeam).k_tip_n_per_m()
			var force := total * k / k_total if id == PushCases.LANDING else PushCases.impact_force_n(mass, k, drop_m)
			var times := float(arms[i]["break_n"]) / force
			if times < best_times * 0.9999:
				best_times = times
				best = i
		want[id] = str(arms[best]["name"])
	for id in [PushCases.LANDING, PushCases.ONE_ARM]:
		var panel := ArmsDetails.new()
		panel.render(doc)
		panel.render_tube(b.frame, b)
		var view := panel.push_view()
		view.select_case(id)
		view.picker.item_selected.emit(PushCases.IDS.find(id))
		(view.spins["drop_cm"] as SpinBox).value = 80.0
		(view.spins["drop_cm"] as SpinBox).value_changed.emit(80.0)
		var worst_row: Dictionary = view.answer()["arms"][int(view.answer()["worst"])]
		var said := str((worst_row["arm"] as Dictionary).get("name", ""))
		out.append(_r("worst arm: %s names the arm that holds the push the fewest times over (%s)" % [id, want[id]], said == str(want[id]), "said %s want %s" % [said, want[id]]))
		panel.free()
	out.append(_r("worst arm: the narrowed arm is the FIRST arm row, so picking the first or the lowest-load arm cannot pass by luck",
		int(aset["weakest"]) == 0 and str(want[PushCases.ONE_ARM]) != str(arms[0]["name"]) and str(want[PushCases.LANDING]) != str(arms[0]["name"]),
		"weakest %d, first %s, landing %s, one arm %s" % [int(aset["weakest"]), arms[0]["name"], want[PushCases.LANDING], want[PushCases.ONE_ARM]]))
	out.append(_r("worst arm: the premise holds, for one-arm-first the answer is NOT the lowest-load arm", str(want[PushCases.ONE_ARM]) != "" and str(want[PushCases.ONE_ARM]) != str(arms[lowest_load]["name"]) or str(want[PushCases.LANDING]) != str(arms[lowest_load]["name"]),
		"lowest load %s, landing %s, one arm %s" % [arms[lowest_load]["name"], want[PushCases.LANDING], want[PushCases.ONE_ARM]]))
	PushCases.forget()
	return out


# ITEM 7f (review, "after a plate corner drag the one-arm push loaded three arms"): arms drawn unlike (here one narrowed, as a dragged corner changes
# an arm's held length) each get their own force, 1 per distinct arm, because each is "if THIS arm hits". The sentence under the headline listed
# every one as pushed ("front left 577 N, front right 460 N, back right 467 N"). One arm hits first: it names ONE arm and ONE force, the hit row's.
static func _one_arm_is_one() -> Array:
	var out: Array = []
	PushCases.forget()
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var doc := TestF100CCrash._weak_doc(catalog, 0.25, 0)
	var panel := ArmsDetails.new()
	panel.render(doc)
	panel.render_tube(b.frame, b)
	var view := panel.push_view()
	view.select_case(PushCases.ONE_ARM)
	view.picker.item_selected.emit(PushCases.IDS.find(PushCases.ONE_ARM))
	var rows: Array = view.answer()["arms"]
	var forces := {}
	for r in rows:
		forces[snappedf(float(r["force_n"]), 0.5)] = true
	var said := view._says.text
	var n_figures := 0
	for r in rows:
		if said.contains("%s N" % PushCasesView._n(float(r["force_n"]))):
			n_figures += 1
	var hr: Dictionary = rows[view.hit_row(rows)]
	out.append(_r("one arm: arms drawn unlike (%d distinct forces) still push ONE arm: the sentence names one force, the hit arm's (%s N), and says 'the arm that hits'" % [forces.size(), PushCasesView._n(float(hr["force_n"]))],
		forces.size() >= 2 and n_figures == 1 and said.contains("%s N pushing up at the motor end of the arm that hits" % PushCasesView._n(float(hr["force_n"]))) and not said.contains("each arm that is pushed"), said))
	panel.free()
	PushCases.forget()
	return out


# Item 7c: EVERY LANDING ON THE STOCK 5in NAMES ITS EXACT PART AND FIGURE, hand-worked, on both documents the app can show:
#   the catalogue document (generated heights: what touches first is not known, so the arm tips are taken, the worst case for the arms;
#     the body is not calculated): total = m g + sqrt((m g)^2 + 2 (4 k) m g h), each arm end total / 4;
#   the shipped drawing (bottom plate 2 mm below the arms: plate first): each arm end min(m_t g + sqrt((m_t g)^2 + 2 k m_t g h), k x 2 mm),
#     132.66 N at every drop from 50 cm up (154.45 N free at 50 cm already exceeds the cap).
# The arm's breaking load is its own (the hovering push times its hovering margin), so the landing figure is break load / push. The first
# break is THE ARM in all six, and the headline names it with that figure: "Holds this push (<arm>)" at or above 1, else "This push, weakest
# place (<arm>)". A body place or a twist named there instead fails it (the reviewer's contradiction: the pocket in the headline, the arm under it).
static func _landing_exact() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var ctx := PushCases.context_of_build(b)
	var g := PushCases.GRAVITY
	for drawn in [false, true]:
		PushCases.forget()
		var doc: AirframeDocument = FittedFrame.arm_document(b.frame) if drawn else AirframeDocument.from_catalog_frame(b.frame)
		var panel := ArmsDetails.new()
		panel.render(doc)
		panel.render_tube(b.frame, b)
		var view := panel.push_view()
		var arms := PushCases.plate_arms(doc, FrameMaterials.load_default())
		var k := float(arms[0]["k_up"])
		var hov := PushCases.evaluate(PushCases.HOVER, ctx, arms, PushCases.default_inputs())
		var f_break := float(hov["arms"][0]["result"]["times"]) * float(hov["arms"][0]["force_n"])
		var which := "drawing" if drawn else "catalogue"
		for h_cm in [50.0, 80.0, 150.0]:
			view.select_case(PushCases.LANDING)
			view.set_input("drop_cm", h_cm)
			var h: float = h_cm * 0.01
			var f_hand := 0.0
			if drawn:
				var mt := float(ctx["tip_mass_kg"])
				f_hand = minf(mt * g + sqrt(pow(mt * g, 2.0) + 2.0 * k * mt * g * h), k * 0.002)
			else:
				var m := float(ctx["mass_kg"])
				f_hand = (m * g + sqrt(pow(m * g, 2.0) + 2.0 * 4.0 * k * m * g * h)) / 4.0
			var f := float(view.answer()["arms"][0]["force_n"])
			out.append(_r("landing exact (%s, %d cm): each arm end takes the hand-worked %.2f N%s" % [which, int(h_cm), f_hand, " (k x 2 mm)" if drawn else " (tips taken: heights generated)"],
				_close(f, f_hand, 1.0e-6) and (not drawn or _close(f, 92.86, 1.0e-3)), "%s vs %s" % [f, f_hand]))
			var first: Dictionary = view.map_block.first_break()
			var t_hand := f_break / f_hand
			var text := view.rendered_text()
			# 45 deg weave fix: the drawn arms are 45 deg to the weave (E 49 GPa: k x 2 mm = 92.86 N, was 132.66 = x 70/49; arm 0.297x), so the drawn
			# landing's first break is now the arm itself, below the standoffs' bending tie. History of the old pin:
			# The arm's own figure is break load / push; with the standoffs clamped at both ends (user decision 2026-12-23) the drawn 5in's bending
			# tie holds at 1.0025x (313.5 N a post, 275.3 MPa against 276; see TestBodyPlates), and since item 8's fix that one standoff figure joins
			# the first break: on the drawing it is below the arm's 1.602x, so the standoffs are named, at 1.0025x.
			var arm_t := float(view.answer()["arms"][0]["result"]["times"])
			var ft := float(first.get("times", NAN))
			# The label follows the first break's own word: 1.0025x is within 0.5 % of 1, "at its limit", so it is "This push, weakest place".
			var flabel := ("Holds this push (%s)" if str(first.get("word", "")) == PushCases.VERDICT_HOLDS else "This push, weakest place (%s)") % str(first.get("name", "?"))
			out.append(_r("landing exact (%s, %d cm): the arm is at break load / push = %.3fx; the headline names the first break (%s) with its figure" % [which, int(h_cm), t_hand, str(first.get("name", ""))],
				_close(arm_t, t_hand, 1.0e-4) and (str(first.get("which", "")) == "arm" or ft < arm_t) and (not drawn or (str(first.get("which", "")) == FirstBreak.ARM and _close(ft, arm_t, 1.0e-4)))
				and text.contains(flabel) and text.contains(str(PushCases.times_figure(ft, true)["value"])) and not text.contains("pocket"),
				"%s %s | %s" % [first.get("which"), first.get("times"), text.substr(0, 300)]))
			# Item 7d C: on the catalogue document what touches first is not known (generated heights), and the page SAYS so beside the worst case.
			if not drawn:
				out.append(_r("landing touch (catalogue, %d cm): the page says 'Touches first: not known'" % int(h_cm), text.contains("Touches first: not known"), text.substr(0, 400)))
			else:
				out.append(_r("landing touch (drawing, %d cm): the page names the bottom plate as what touches first, never 'not known'" % int(h_cm), text.contains("Touches first: bottom plate") and not text.contains("Touches first: not known"), text.substr(0, 400)))
			# The worst-case line matches what touched: never "the arms take all of it" after the bottom plate touched first.
			out.append(_r("landing exact (%s, %d cm): the worst-case line matches the contact (%s)" % [which, int(h_cm), "plate first" if drawn else "tips taken"],
				text.contains(PushCases.WORST_CASE_PLATE) != text.contains(PushCases.WORST_CASE_NOTE) and text.contains(PushCases.WORST_CASE_PLATE) == drawn, text.substr(0, 400)))
		panel.free()
	return out


# Item 8e: below 1 a figure is never "0.32 times over": it reads in the app's below-1 words, "breaks (3.1 times too hard)", everywhere
# the Tests tab and the Hardware tab say one (the stock 5" has a standoff bending Fail at 0.3254x on the two-arms push).
static func _below_one_wording() -> Array:
	var out: Array = []
	var cases := [[0.3254, false, "breaks (3.1 times too hard)"], [0.5, true, "could break (2.0 times too hard)"], [1.0025, false, "right at its limit (1.0025 times)"],
		[58.5, false, "58.5 times over"], [INF, false, "no push"]]
	for c in cases:
		var got := PushCases.times_over_text(float(c[0]), bool(c[1]))
		out.append(TestResult.new("8e wording: %s%s reads '%s'" % [str(c[0]), " (upper limit)" if c[1] else "", c[2]], got == str(c[2]), got))
	PushCases.forget()
	var rows := FrameTestReport.collect(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
	var re := RegEx.create_from_string("(?<![0-9.])0\\.[0-9]+ times over")
	var bad: Array = []
	var fails := 0
	for r in rows:
		if str(r.get("result", "")) == FrameTestReport.FAIL:
			fails += 1
		for k in ["value", "why"]:
			var m := re.search(str(r.get(k, "")))
			if m != null:
				bad.append("%s.%s: ...%s..." % [str(r.get("id", "")), k, str(r[k]).substr(maxi(0, m.get_start() - 80), 120)])
	out.append(TestResult.new("8e wording: no Tests/Hardware row of the stock 5\" says 'N times over' with N below 1 (%d Fail rows read)" % fails, fails > 0 and bad.is_empty(), str(bad)))
	PushCases.forget()
	return out
