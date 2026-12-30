class_name TestClassLeads
extends RefCounted
## Each built-in class seeds a real-world main battery lead (DroneClass `main_lead_awg`), and a project
## saved before that keeps the gauge it was saved with.
##
## The checks that could have passed while proving nothing:
## - EXPECTED is typed here, not read from DroneClass, so a seed that vanished fails every row.
## - The saved-project rows load a fixture WRITTEN BY MAIN'S CODE (no lead override in it) and expect
##   the OLD band gauge, so a change that re-seeded on load or moved CLASS_ROWS would fail them.
## - Still-warning classes are asserted to warn: the lead was not picked to silence the check.

const EXPECTED := {"tiny_whoop": 22, "sub250_35": 18, "cinewhoop_3": 18, "four_inch": 14, "cinelifter": 10}
const OLD_BAND := {"tiny_whoop": 26, "sub250_35": 20, "cinewhoop_3": 22, "four_inch": 20, "cinelifter": 12}
const STILL_WARNS := {"tiny_whoop": false, "sub250_35": true, "cinewhoop_3": true, "four_inch": false, "cinelifter": true}
const FIXTURE := "res://tests/fixtures/class_leads_saved_by_main.json"


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	for id in EXPECTED:
		var b := DesignSession.from_project(DroneClass.starting_project(id)).build(catalog)
		var awg := int(b.harness.value(Harness.MAIN_LEAD_AWG, b))
		out.append(TestResult.new("class leads: new %s seeds %d AWG" % [id, EXPECTED[id]], awg == int(EXPECTED[id]), "got %d" % awg))
		var warns := false
		# Battery item 2a: FIXTURE RESTATED for cinewhoop_3. Its shipped 4S 650 is now 59 mOhm and draws 50 A, under the lead's
		# 51.9 A burst rating, so the default no longer warns. The gauge is still checked against the draw, on the shelf 4S 1300.
		if id == "cinewhoop_3":
			var stiff := DesignSession.from_project(DroneClass.starting_project(id))
			stiff.selection["battery"] = "battery_4s_1300"
			b = stiff.build(catalog)
		for w in HarnessChecks.warnings_for(b):
			if String(w.id) == "harness_ampacity" and String(w.values.get("segment", "")) == "main_lead":
				warns = true
		out.append(TestResult.new("class leads: %s main lead %s" % [id, "still warns (honest gauge)" if STILL_WARNS[id] else "clears its warning"],
			warns == bool(STILL_WARNS[id]), "warns=%s" % warns))
		var old := DesignSession.from_project(Project.from_dict(saved[id])).build(catalog)
		var old_awg := int(old.harness.value(Harness.MAIN_LEAD_AWG, old))
		out.append(TestResult.new("class leads: %s saved by main keeps %d AWG" % [id, OLD_BAND[id]], old_awg == int(OLD_BAND[id]), "got %d" % old_awg))
	# Switching away to a class with no seeded lead drops the seeded one.
	var p := DroneClass.starting_project("cinelifter")
	DroneClass.apply_to(p, "five_inch")
	out.append(TestResult.new("class leads: cinelifter -> 5\" drops the 10 AWG seed", not p.harness.has(Harness.MAIN_LEAD_AWG), str(p.harness)))
	return out
