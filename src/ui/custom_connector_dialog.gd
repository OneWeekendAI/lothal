class_name CustomConnectorDialog
extends CustomFormBase
## Enter a pack plug the catalogue does not stock: family name, continuous and burst rating, contact
## resistance and the mass of the mated pair. A rating below the build's current is warned about, not refused.

var family_edit := LineEdit.new()
var amps_box: SpinBox
var burst_box: SpinBox
var contact_box: SpinBox
var mass_box: SpinBox


func _init() -> void:
	super("New custom connector", "Save connector")
	family_edit.name = "Family"
	family_edit.placeholder_text = "XT60, XT90, QS8, ..."
	_row("Family (matched to the pack's plug)", family_edit)
	amps_box = _number("Continuous", "Continuous (A)", 0.0, 200.0, 1.0, 60.0, "Usual up to 200 A; any value is kept.")
	burst_box = _number("Burst", "Burst (A)", 0.0, 400.0, 1.0, 90.0, "Carried and shown, never used as a limit.")
	contact_box = _number("Contact", "Contact resistance (mOhm)", 0.0, 5.0, 0.001, 0.5, "Usual up to 5 mOhm; any value is kept.")
	mass_box = _number("Mass", "Mass of the mated pair (g)", 0.0, 60.0, 0.1, 6.0, "Usual up to 60 g; any value is kept.")


func _store() -> CustomParts:
	return CustomConnectors.load_from(path)


func _make_record() -> Dictionary:
	return CustomConnectors.make_record(name_edit.text.strip_edges(), family_edit.text.strip_edges(),
		amps_box.value, burst_box.value if burst_box.value > 0.0 else amps_box.value, contact_box.value,
		mass_box.value, source_edit.text.strip_edges())
