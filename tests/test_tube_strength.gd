class_name TestTubeStrength
extends RefCounted
## Tube-arm phase T3, strength: TubeBeam.strength turned into build warnings and pins. Safety factor and its tier; a clamp or
## hinge with no rated moment is "not checked" and never "fine"; warn, never block; labelled tensile-based.


static func _near(a: float, b: float, rel: float = 1.0e-9) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-30)


static func _warning(b: Build, id: String) -> BuildWarning:
	for w in b.warnings():
		if String(w.id) == id:
			return w
	return null


static func run() -> Array:
	var r: Array = []
	var b := TestTubeBeam._tube_build(620.0, [ArmJoint.make(0.0, "clamp", 40.0), ArmJoint.make(300.0, "fold_hinge", 86.0, null, 80.0)])
	var w := _warning(b, "tube_arm_strength")
	r.append(TestResult.new("strength: a tube build carries a tube_arm_strength note", w != null, "missing"))
	if w == null:
		return r
	# The load is one arm's share of peak thrust; the safety factor is sigma_allow / (F (L - x) c / I) by hand.
	var f := float(b.peak_thrust()["thrust_n"]) / float(b.geometry.count)
	var i_m4 := PI / 64.0 * (pow(30.0, 4.0) - pow(27.0, 4.0)) * 1.0e-12
	var sigma_root := f * 0.62 * 0.015 / i_m4
	var rows: Array = w.values["rows"]
	r.append(TestResult.new("strength: root safety factor = strength / (F L c / I) by hand (%.2f)" % (800.0e6 / sigma_root),
		rows.size() == 2 and _near(float(rows[0]["safety_factor"]), 800.0e6 / sigma_root, 1.0e-6),
		str(rows[0])))
	r.append(TestResult.new("strength: the tier of the factor is the material's (yours, custom row)", String(rows[0]["tier"]) == "yours", str(rows[0])))
	var clamp_text := String(w.message)
	r.append(TestResult.new("strength: a clamp with no rated moment reads 'not checked', never fine",
		clamp_text.contains("clamp") and clamp_text.contains("not checked") and not clamp_text.to_lower().contains("fine"), clamp_text))
	var hinge: Dictionary = rows[rows.size() - 1]
	r.append(TestResult.new("strength: a hinge with a rated moment gets rated / M by hand",
		String(hinge["rated"]) == "checked" and _near(float(hinge["rated_factor"]), 80.0 / (f * (0.62 - 0.30)), 1.0e-6), str(hinge)))
	r.append(TestResult.new("strength: labelled tensile-based (no flexural data exists)", clamp_text.to_lower().contains("tensile"), clamp_text))
	r.append(TestResult.new("strength: a comfortable factor is a note only, no limiting warning and no pin",
		_warning(b, "tube_arm_overstress") == null and w.severity == BuildWarning.Severity.CHARACTERISTIC, str(w.severity)))
	# A tube too weak for its thrust: LIMITING (warn, never block), with a pin on the arm; the build still stands.
	var weak := TestTubeBeam._tube_build(620.0, [])
	var model: Dictionary = weak.frame["arm_model"]
	model["material_custom"]["specs"]["strength_mpa"] = 5.0
	var wo := _warning(weak, "tube_arm_overstress")
	r.append(TestResult.new("strength: a safety factor under 1 warns (limiting), never blocks",
		wo != null and wo.severity == BuildWarning.Severity.LIMITING and weak.absent.is_empty(), "no overstress warning"))
	if wo != null:
		var pin := WarningPins.of_warning(wo, weak)
		r.append(TestResult.new("strength: the overstress warning has a pin on an arm", String(pin["anchor"]).begins_with("frame/arm/") and String(pin["tag"]).length() > 0, str(pin)))
		r.append(TestResult.new("strength: the row short fits", wo.short != "" and wo.short.length() <= WarningRows.SHORT_MAX, wo.short))
	# A plate build never gets a tube strength note.
	var ref := Build.from_ids(PartsCatalog.load_default(), String(DroneClass.parts_for("five_inch")["frame"]), String(DroneClass.parts_for("five_inch")["motor"]),
		String(DroneClass.parts_for("five_inch")["propeller"]), String(DroneClass.parts_for("five_inch")["battery"]))
	r.append(TestResult.new("strength: a plate build has no tube strength note", _warning(ref, "tube_arm_strength") == null, ""))
	return r
