class_name CustomMountDialog
extends CustomFormBase
## Enter a motor soft mount (a grommet set) the catalogue does not stock: Shore A durometer and the mass of
## one motor's set. The grommet count, pad thickness and contact patch default to the class-typical guess
## (flagged "assumed" in the saved part); type them if you know them.

var shore_box: SpinBox
var mass_box: SpinBox
var count_box: SpinBox
var thickness_box: SpinBox
var area_box: SpinBox


func _init() -> void:
	super("New custom soft mount", "Save mount")
	shore_box = _number("Durometer", "Durometer (Shore A)", 0.0, 90.0, 1.0, 60.0, "Usual 30 to 90 A. 100 and above is off the scale and is refused.")
	mass_box = _number("Mass", "Mass of one motor's set (g)", 0.0, 5.0, 0.001, 0.2, "Usual up to 5 g; any value is kept.")
	count_box = _number("Grommets", "Grommets per motor", 1.0, 8.0, 1.0, CustomMounts.DEFAULT_GROMMETS, "Four for a four-screw motor plate.")
	thickness_box = _number("Thickness", "Pad thickness (mm)", 0.0, 6.0, 0.1, CustomMounts.DEFAULT_THICKNESS_MM, "Assumed unless typed.")
	area_box = _number("Area", "Contact patch (mm2)", 0.0, 40.0, 0.5, CustomMounts.DEFAULT_AREA_MM2, "Assumed unless typed.")


func _store() -> CustomParts:
	return CustomMounts.load_from(path)


func _make_record() -> Dictionary:
	return CustomMounts.make_record(name_edit.text.strip_edges(), shore_box.value, mass_box.value,
		int(count_box.value), thickness_box.value, area_box.value, source_edit.text.strip_edges())
