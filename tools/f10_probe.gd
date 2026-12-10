extends SceneTree
## F10 probe: per stock class, mass, drag axes, top speed and what limits it; and the same at twice the mass.
## usage: godot --headless --script res://tools/f10_probe.gd
func _init() -> void:
	var cat := PartsCatalog.load_default()
	for c in DroneClass.CLASSES:
		var b: Build = DesignSession.default_for_class(c["id"]).build(cat)
		var p := b.top_speed_point()
		var kg := b.mass_properties.total_mass_kg
		var g := b.prop_geometry()
		b.mass_properties.total_mass_kg = kg * 2.0
		b._top_speed_cache = []
		var p2 := b.top_speed_point()
		b.mass_properties.total_mass_kg = kg
		print("%-14s %5.0f g arm %3.0f mm prop %4.1f\"x%3.1f rpm %5.0f  axes(side,top,front) %s  top %5.1f km/h lean %4.1f thr %.2f | x2 mass %5.1f lean %4.1f" % [
			c["id"], kg * 1000.0, b.arm_m * 1000.0, g.diameter_m / 0.0254, g.pitch_m / 0.0254, p["rpm"], b.drag_axes,
			p["speed_mps"] * 3.6, rad_to_deg(p["lean_rad"]), p["thrust_ratio"], p2["speed_mps"] * 3.6, rad_to_deg(p2["lean_rad"])])
	quit()
