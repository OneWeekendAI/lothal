extends SceneTree
## F10 pitch probe: top speed vs rpm x pitch, axial advance at top speed, and the model's own zero-thrust J (pure axial).
func _init() -> void:
	var cat := PartsCatalog.load_default()
	print("class          Vps  Vtop  V/Vps  Vax/Vps  Jax   P/D   J0   J0/(P/D) J0surf")
	for c in DroneClass.CLASSES:
		var b: Build = DesignSession.default_for_class(c["id"]).build(cat)
		var p := b.top_speed_point()
		var g := b.prop_geometry()
		var n: float = p["rpm"] / 60.0
		var vps: float = g.pitch_m * n
		var v: float = p["speed_mps"]
		var vax := v * sin(p["lean_rad"])
		var pd: float = g.pitch_m / g.diameter_m
		var j0 := -1.0
		var j0s := -1.0
		var rat := b.forward_ratios()
		for i in range(1, 400):
			var va: float = i * 0.005 * n * g.diameter_m
			if j0 < 0.0 and BemtModel.thrust_ratio_forward(1.225, g.diameter_m, g.pitch_m, g.blades, p["rpm"], b.blade_chord(), va, 0.0) <= 1e-4:
				j0 = i * 0.005
			if j0s < 0.0 and rat.thrust_ratio(p["rpm"], va, 0.0) <= 1e-4:
				j0s = i * 0.005
		print("%-13s %5.1f %5.1f %5.2f %6.2f %6.3f %5.3f %5.3f %5.2f %5.3f" % [c["id"], vps, v, v / vps, vax / vps, vax / (n * g.diameter_m), pd, j0, j0 / pd, j0s])
	quit()
