class_name CustomStrapDialog
extends CustomFormBase
## Enter a battery strap the catalogue does not stock: width, length and mass of ONE strap (the harness
## inspector sets how many hold the pack, any count from 1).

var width_box: SpinBox
var length_box: SpinBox
var mass_box: SpinBox
var material_edit := LineEdit.new()


func _init() -> void:
	super("New custom battery strap", "Save strap")
	width_box = _number("Width", "Width (mm)", 0.0, 30.0, 0.5, 20.0, "Usual up to 30 mm; any value is kept.")
	length_box = _number("Length", "Length (mm)", 0.0, 400.0, 1.0, 250.0, "Usual up to 400 mm; any value is kept.")
	mass_box = _number("Mass", "Mass of one strap (g)", 0.0, 10.0, 0.1, 2.5, "Usual up to 10 g; any value is kept.")
	material_edit.name = "Material"
	_row("Material", material_edit)


func _store() -> CustomParts:
	return CustomStraps.load_from(path)


func _make_record() -> Dictionary:
	return CustomStraps.make_record(name_edit.text.strip_edges(), width_box.value, length_box.value,
		mass_box.value, material_edit.text.strip_edges(), source_edit.text.strip_edges())
