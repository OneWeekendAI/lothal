class_name TestTubeFacts
extends RefCounted
## Tube-arm T3, the inspector rows: joint, hub, mode and strength rows, each with its tier; a typed hub mass reads "yours" here
## too (not only in the mass note); a plate arm gets none of them.


static func _row(rows: Array, label: String) -> String:
	for r in rows:
		if String(r[0]).begins_with(label):
			return String(r[1])
	return ""


static func run() -> Array:
	var r: Array = []
	var b := TestTubeBeam._tube_build(620.0, [ArmJoint.make(0.0, "clamp", 40.0), ArmJoint.make(300.0, "fold_hinge", 86.0, 0.001, 60.0)])
	var frame := b.frame
	frame["arm_model"]["hub"] = {"mass_g": 300.0}
	var rows := PartFacts.tube_rows(frame, b)
	r.append(TestResult.new("tube facts: the root clamp row names kind, mass and that stiffness and rating are not given",
		_row(rows, "Joint, root").contains("clamp, 40 g (yours)") and _row(rows, "Joint, root").contains("characteristic guess") and _row(rows, "Joint, root").contains("not checked"), str(rows)))
	r.append(TestResult.new("tube facts: the hinge row carries its typed stiffness and rated moment as yours",
		_row(rows, "Joint, 300 mm").contains("0.001 rad per N.m (yours)") and _row(rows, "Joint, 300 mm").contains("60.0 N.m (yours)"), _row(rows, "Joint, 300 mm")))
	r.append(TestResult.new("tube facts: a hub mass the user typed shows as yours in the inspector", _row(rows, "Hub") == "300 g, yours (you entered it)", _row(rows, "Hub")))
	frame["arm_model"]["hub"] = {"plates": {"count": 2, "radius_mm": 80.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"}}
	var derived := _row(PartFacts.tube_rows(frame, b, "hub"), "Hub")
	r.append(TestResult.new("tube facts: a derived hub says derived and names what is missing", derived.contains("derived from") and derived.contains("not counted: standoffs, clamp_seats"), derived))
	r.append(TestResult.new("tube facts: the mode row has Hz and a tier", _row(rows, "Mode").contains("Hz first bending mode") and _row(rows, "Mode").contains("characteristic"), _row(rows, "Mode")))
	r.append(TestResult.new("tube facts: the strength row has a safety factor, its tier and says tensile-based",
		_row(rows, "Strength").contains("safety factor") and _row(rows, "Strength").contains("(yours)") and _row(rows, "Strength").contains("tensile-based"), _row(rows, "Strength")))
	r.append(TestResult.new("tube facts: a plate frame has no tube rows", PartFacts.tube_rows(PartsCatalog.load_default().get_part(String(DroneClass.parts_for("five_inch")["frame"])), b).is_empty(), ""))
	return r
