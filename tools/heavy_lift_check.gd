extends SceneTree
## Builds the Heavy Lift X8 seed at ~30 kg (no payload) and ~40 kg (10 kg generic payload) and prints the
## figures next to the research's predictions (landingpage/docs/lothal/heavy-lift-research.md section 5).
## godot --headless --script res://tools/heavy_lift_check.gd
func _row(label: String, payload_g: float, predicted_min: float) -> void:
	var catalog := PartsCatalog.load_default()
	var parts := DroneClass.parts_for("heavy_lift_x8")
	var b := Build.from_ids(catalog, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	b.apply_class_payload({"w": 0.0, "mass_g": payload_g})
	var thr := b.hover_throttle()
	var amps := b.hover_current_a(thr)
	var usable_ah: float = float(b.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0
	var hover_min := usable_ah / amps * 60.0 if amps > 0.0 else 0.0
	var v := float(b.battery["specs"]["nominal_v"])
	print("%s: motors %d  AUW %.1f kg  T:W bench %.2f  T:W air %.2f  hover thr %.1f%%  hover %.0f A (%.0f W, %.1f g/W)  hover time %.1f min (research %.0f)  profile flight_time_min %.1f  can_hover %s" % [
		label, b.motor_count(), b.all_up_weight_g() / 1000.0, b.thrust_to_weight(), b.reachable_thrust_to_weight(),
		thr * 100.0, amps, amps * v, b.all_up_weight_g() / (amps * v), hover_min, predicted_min, b.flight_time_min(), str(b.can_hover())])
	for w in b.warnings():
		print("   warn: ", w.message if "message" in w else str(w))

func _init() -> void:
	_row("30 kg class (no payload)", 0.0, 22.0)
	_row("40 kg class (10 kg payload)", 10000.0, 13.0)
	quit()
