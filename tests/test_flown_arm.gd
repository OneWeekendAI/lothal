class_name TestFlownArm
extends RefCounted
## A built-in frame that ships a drawing flies the DRAWING's arm length (user decision 2026-12-22), not the maker's published one.
##
## The drawing's length is MEASURED here from the drawing's own motor positions (read straight off the JSON), never copied as a
## constant, so a catalogue edit or a changed drawing cannot leave a test agreeing with itself. Each frame's check fails if the
## catalogue value is flown: mutate PartsCatalog._fly_the_drawing to a no-op and the five "flies the drawing" rows go red.

## frame id -> [drawing path's class key is found through DesignSession], published figure, hand-worked drawing figure.
## Hand-worked: the 2.5" drawing's motors sit at 55 mm (published 60); 3.5" 77.5 (88); 4" 87.5 (96); 6" 125 (130); 7" 145 (150).
const CASES := {
	"frame_25in_whoop": [60.0, 55.0],
	"frame_35in_freestyle": [88.0, 77.5],
	"frame_4in_freestyle": [96.0, 87.5],
	"frame_6in_long_range": [130.0, 125.0],
	"frame_7in_long_range": [150.0, 145.0],
}


## The mean motor distance of the drawing's first four motors, read from the file as text, mm.
static func measured_mm(frame_id: String) -> float:
	var path := DesignSession.frame_document_path(frame_id)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var motors: Array = (parsed as Dictionary).get("motors", [])
	var total := 0.0
	var n := mini(motors.size(), 4)
	for i in n:
		var p: Array = (motors[i] as Dictionary)["position_mm"]
		total += Vector2(float(p[0]), float(p[1])).length()
	return total / n if n > 0 else 0.0


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for id in CASES:
		var published: float = CASES[id][0]
		var worked: float = CASES[id][1]
		var frame: Dictionary = catalog.get_part(id)
		var specs: Dictionary = frame["specs"]
		var measured := measured_mm(id)
		out.append(TestResult.new("%s: the drawing measures %s mm (hand-worked), not the catalogue's %s" % [id, worked, published],
			absf(measured - worked) < 1.0e-3, "%.4f" % measured))
		out.append(TestResult.new("%s: the catalogue frame's arm is the drawing's measured length" % id,
			absf(float(specs["arm_mm"]) - measured) < 0.01 and absf(float(specs["arm_mm"]) - published) > 1.0, str(specs["arm_mm"])))
		var built := Build.from_ids(catalog, id, ReferenceBuild.MOTOR_ID, ReferenceBuild.PROPELLER_ID,
			ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID, ReferenceBuild.FC_ID)
		out.append(TestResult.new("%s: the aircraft FLIES the drawing's arm (%s mm), not the catalogue's" % [id, worked],
			absf(built.arm_m * 1000.0 - measured) < 0.01 and absf(built.arm_m * 1000.0 - published) > 1.0, "%.4f" % (built.arm_m * 1000.0)))
		out.append(TestResult.new("%s: the maker's figure is kept as a note, not deleted" % id,
			float(specs.get("arm_published_mm", 0.0)) == published and FittedFrame.published_arm_note(frame).contains("The maker lists"),
			FittedFrame.published_arm_note(frame)))
	# The sentence the user asked for, worded exactly, for the 7 inch.
	out.append(TestResult.new("7 inch note reads whole",
		FittedFrame.published_arm_note(catalog.get_part("frame_7in_long_range"))
			== "The maker lists 150 mm; the drawing measures 145 mm; Lothal flies the drawing.",
		FittedFrame.published_arm_note(catalog.get_part("frame_7in_long_range"))))
	out.append(TestResult.new("3.5 inch note keeps the half millimetre",
		FittedFrame.published_arm_note(catalog.get_part("frame_35in_freestyle"))
			== "The maker lists 88 mm; the drawing measures 77.5 mm; Lothal flies the drawing.", ""))
	# A frame whose two lengths agree is unchanged: the 5 inch freestyle ships a drawing of 110 mm and the catalogue says 110.
	var five: Dictionary = catalog.get_part("frame_5in_freestyle")
	var five_built := Build.from_ids(catalog, "frame_5in_freestyle", ReferenceBuild.MOTOR_ID, ReferenceBuild.PROPELLER_ID,
		ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID, ReferenceBuild.FC_ID)
	out.append(TestResult.new("5 inch freestyle (drawing 110 = catalogue 110) is unchanged: arm 110, no note",
		absf(measured_mm("frame_5in_freestyle") - 110.0) < 1.0e-3 and float(five["specs"]["arm_mm"]) == 110.0
			and not five["specs"].has("arm_published_mm") and FittedFrame.published_arm_note(five) == ""
			and absf(five_built.arm_m * 1000.0 - 110.0) < 1.0e-9, str(five["specs"])))
	# A frame with no drawing keeps the catalogue figure.
	var toothpick: Dictionary = catalog.get_part("frame_3in_toothpick")
	out.append(TestResult.new("a frame with no drawing keeps the catalogue's 75 mm",
		float(toothpick["specs"]["arm_mm"]) == 75.0 and not toothpick["specs"].has("arm_published_mm"), ""))
	return out
