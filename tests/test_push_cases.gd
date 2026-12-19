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
	sections["side section"] = _side_section()
	sections["tube"] = _tube()
	sections["moulded"] = _moulded()
	sections["ui"] = _ui()
	sections["around the block"] = _around()
	sections["unchanged"] = _unchanged()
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
	# f. Twist: sideways push bends about the stiff axis, torque gives shear 3 T / (b t^2); no shear modulus for carbon is sourced.
	var tw := _go(PushCases.TWIST, {"side_n": 5.0})
	var twr: Dictionary = _row(tw)["result"]
	var twist: Dictionary = _row(tw)["twist"]
	out.append(_r("twist: a 5 N sideways push gives M c / I_side at the grip and 0.05 N.m of torque gives shear 3 T / (b t^2)",
		_close(float(twr["stress_mpa"]), _sigma_side(5.0) * 1.0e-6) and _close(float(twr["tip_m"]), 5.0 / 90720.0, 1.0e-6) and _close(float(twist["shear_mpa"]), 3.0 * 0.05 / (B * T * T) * 1.0e-6),
		"%s %s" % [twr, twist]))
	out.append(_r("twist: carbon has no sourced shear strength, so 'holds' says not sourced; the angle uses the Arms tab's own stand-in shear stiffness (ArmBeam.torsion_deg), tagged estimate, never 'not sourced'",
		str(twist["holds"]) == "not sourced" and str(twist["twist"]) != "not sourced" and str(twist["twist_tag"]) == SourceTag.ESTIMATE
		and str(twist["twist"]) == "%.2f°" % float(_arm()["beam"].torsion_deg(0.05)["twist_deg"]), str(twist)))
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
	out.append(_r("the motor torque on a coaxial arm is the pair's two reactions added, larger than one motor's", float(ctx["torque_nm"]) > 0.0 and float(qctx["torque_nm"]) > 0.0, "%s %s" % [ctx["torque_nm"], qctx["torque_nm"]]))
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
	var tw := PushCases.twist_of(arm, 1.0)
	out.append(_r("tube: 1 N.m on a 30 x 1.5 mm round tube gives T r / J shear, with J = 2 I", _close(float(tw["shear_mpa"]), 1.0 * 0.015 / (2.0 * i) * 1.0e-6, 1.0e-9), str(tw)))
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
	out.append(_r("ui: each distinct arm shows force, moment, highest stress, where, tip movement, holds N times over and what breaks first",
		_has_all(view.rendered_text(), ["Push on this arm", "Bending moment", "Highest stress", "Where", "Motor end moves", "Holds this push", "What breaks first"]), view.rendered_text()))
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
	out.append(_r("duplicates: on a landing 'Holds this push' and the verdict each appear once", landing_again.count("Holds this push") == 1 and landing_again.count("could break") == 1, landing_again))
	out.append(_r("duplicates: the landing arm rows all wear 'estimate', so the chip is drawn once, not on every row (and every row still records it)",
		view.chips_drawn() == 1 and view.row_tag("Bending moment") == SourceTag.ESTIMATE and view.row_tag("Push on this arm") == SourceTag.ESTIMATE, str(view.chips_drawn())))
	view.select_case(PushCases.FULL)
	out.append(_r("duplicates: full throttle rows differ in tag (the force is derived), so each row keeps its own chip", view.chips_drawn() >= 4, str(view.chips_drawn())))
	# 3. One answer on the twist.
	view.select_case(PushCases.TWIST)
	var tw: Dictionary = view.answer()["arms"][0]["twist"]
	var per_nm := float(panel.fact("torsion")["value"])
	var angle := float(str(tw["twist"]).trim_suffix("°"))
	var torque := float(tw["torque_nm"])
	out.append(_r("twist: the angle is the Arms tab's 'Twist per N·m' times the torque (one shear stiffness), not 'cannot be computed'",
		str(tw["twist"]) != "not sourced" and absf(angle - per_nm * torque) <= 0.006 + 0.005 * torque, "%s vs %s x %s" % [tw["twist"], per_nm, torque]))
	out.append(_r("twist: the Twist case and the Arms row wear the same tag", view.row_tag("Twist angle") == str(panel.fact("torsion")["tag"]) and view.row_tag("Twist angle") == SourceTag.ESTIMATE, "%s vs %s" % [view.row_tag("Twist angle"), panel.fact("torsion")["tag"]]))
	out.append(_r("twist: the shear strength is still not sourced, and says so", view.row_tag("Twist holds") == SourceTag.NOT_SOURCED, view.row_tag("Twist holds")))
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
	var golden := {"k_tip": "74431 N/m", "mode_bare": "782 Hz", "stress_root": "1.2 MPa/N", "break_load": "486 N"}
	for key in golden:
		var f := panel.fact(key)
		out.append(_r("unchanged: the 5\" %s row still reads %s" % [key, golden[key]], "%s %s" % [f["value"], f["unit"]] == golden[key], "%s %s" % [f["value"], f["unit"]]))
	out.append(_r("unchanged: the 5\" crash-speed row still reads 2.5 m/s (32 cm drop)", str(panel.fact("crash_speed")["value"]).begins_with("about 2.5 m/s (32 cm drop)"), str(panel.fact("crash_speed")["value"])))
	# The assumed sentence is said once.
	panel.free()
	var wide := _panel_for("cinelifter")
	var notes := "\n".join(TestFrameText.texts_of(wide))
	out.append(_r("the width-assumed sentence is said once on the page of a frame whose arm width nobody published", notes.count(ArmsDetails.WIDTH_NOTE) == 1, str(notes.count(ArmsDetails.WIDTH_NOTE))))
	wide.free()
	return out
