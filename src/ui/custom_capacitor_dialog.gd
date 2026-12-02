class_name CustomCapacitorDialog
extends CustomFormBase
## Enter a capacitor the catalogue does not stock: microfarads, voltage rating, mass (and the can's size and
## ESR, which are carried). Any value is kept; the build's own check warns when the rating is below the
## pack's full charge.

var uf_box: SpinBox
var volt_box: SpinBox
var mass_box: SpinBox
var esr_box: SpinBox
var diameter_box: SpinBox
var height_box: SpinBox


func _init() -> void:
	super("New custom capacitor", "Save capacitor")
	uf_box = _number("Microfarads", "Capacitance (uF)", 0.0, 2200.0, 1.0, 470.0, "Usual 1 to 2200 uF; any value is kept.")
	volt_box = _number("Voltage", "Voltage rating (V)", 0.0, 63.0, 0.5, 35.0, "Usual up to 63 V; a rating below the pack's full charge is warned about on the build.")
	mass_box = _number("Mass", "Mass (g)", 0.0, 50.0, 0.1, 3.0, "Usual up to 50 g; any value is kept.")
	esr_box = _number("Esr", "ESR (mOhm)", 0.0, 500.0, 1.0, 40.0, "Carried and shown; no ripple model reads it.")
	diameter_box = _number("Diameter", "Can diameter (mm)", 0.0, 40.0, 0.1, 10.0, "")
	height_box = _number("Height", "Can height (mm)", 0.0, 80.0, 0.1, 20.0, "")


func _store() -> CustomParts:
	return CustomCapacitors.load_from(path)


func _make_record() -> Dictionary:
	return CustomCapacitors.make_record(name_edit.text.strip_edges(), uf_box.value, volt_box.value,
		mass_box.value, esr_box.value, diameter_box.value, height_box.value, source_edit.text.strip_edges())
