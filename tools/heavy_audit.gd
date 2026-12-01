extends SceneTree
## Physics audit of the heavy-lift work: X8 G2 100KV on the 30x10.5 prop at 12S, the coaxial loss, 30/40 kg hover
## and flight time on the 12S2P 22Ah pack, 3000 m air, and the heavy pack's sag and wire/connector warnings.
## Prints sim figures next to the published ones (landingpage/docs/lothal/heavy-lift-research.md).
## HOME=<scratch> godot --headless --script res://tools/heavy_audit.gd
const SCRATCH := "user://heavy_audit_parts.json"


func _make_parts() -> Dictionary:
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = "user://heavy_audit_charge.json"
	var md := TestHeavyMotor.build_x8_g2(ds)
	var motor_id := md.save()
	ds.motor_designer.free()
	ds.motor_designer = null
	ds.open_pack_designer()
	var d := ds.pack_designer
	d.open_new()
	d.set_cell("custom_cell")
	d.set_custom_field("mah", 22000.0)
	d.set_custom_field("mass_g", 500.0)
	d.set_custom_field("r_mohm", 2.5)
	d.set_custom_field("max_cont_a", 550.0)
	d.set_custom_field("max_burst_a", 1100.0)
	d.set_custom_field("length_mm", 205.0)
	d.set_custom_field("width_mm", 77.0)
	d.set_custom_field("thickness_mm", 30.0)
	d.set_series(12)
	d.set_parallel(2)
	d.set_wiring("AS150", 8, 150.0)
	d.name_field.text = "Heavy 12S2P 22Ah"
	var pack_id := d.save()
	return {"motor": motor_id, "pack": pack_id}


func _build(catalog: PartsCatalog, motor_id: String, pack_id: String, payload_g: float, elev_m: float = 0.0) -> Build:
	var parts := DroneClass.parts_for("heavy_lift_x8")
	var air := AirDensity.new(elev_m)
	var b := Build.from_ids(catalog, String(parts["frame"]), motor_id, String(parts["propeller"]),
		pack_id, String(parts["esc"]), String(parts["flight_controller"]), {}, air)
	b.apply_class_payload({"w": 0.0, "mass_g": payload_g})
	return b


func _init() -> void:
	var ids := _make_parts()
	var catalog := PartsCatalog.load_with_custom(SCRATCH)
	print("== B2: X8 G2 100KV, prop 30x10.5 (catalogue's nearest to 30x11), published: 17.5 kg, 4130 rpm, ~3.5 kW")
	var b := _build(catalog, ids["motor"], ids["pack"], 0.0)
	var a := b._dc_args()
	print("  dc args kv %.1f rm %.4f io %.2f io_v %.1f k_q %.3e  k_t %.3e" % [a[0], a[1], a[2], a[3], a[4], b.k_t])
	for v in [44.4, 46.8, 48.0, 50.4]:
		var op := MotorModel.operating_point(v, a[0], a[1], a[2], a[3], a[4])
		var thr := PropellerModel.thrust_n(b.k_t, float(op["rpm"])) / 9.81
		print("  at %.1f V flat out: %.0f rpm, %.1f A, %.2f kW elec, thrust %.2f kg, eff %.2f" % [v, op["rpm"], op["current_a"], float(op["electrical_w"]) / 1000.0, thr, op["efficiency"]])
	print("  Build bench rpm at nominal (cap by motor limit) %.0f; one upper rotor thrust %.2f kg" % [b.max_rpm_at_nominal(), PropellerModel.thrust_n(b.k_t, b.max_rpm_at_nominal()) / 9.81])
	print("== B3: coaxial")
	var x := Build.COAXIAL_LOWER_ROTOR_THRUST
	print("  lower rotor thrust factor %.2f; pair thrust %.2f of 2 ; power efficiency loss at equal thrust %.1f%% (published 16-27%%, research rule 18%%)" % [x, 1.0 + x, (1.0 - pow((1.0 + x) / 2.0, 1.5)) * 100.0])
	for payload in [0.0, 10000.0]:
		print("== B4: payload %.0f kg" % (payload / 1000.0))
		for elev in [0.0, 3000.0]:
			var bb := _build(catalog, ids["motor"], ids["pack"], payload, elev)
			var thr := bb.hover_throttle()
			var amps := bb.hover_current_a(thr)
			var usable_ah := float(bb.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0
			var vnom := float(bb.battery["specs"]["nominal_v"])
			print("  elev %4.0f m: AUW %.1f kg  rho %.3f  hover thr %.1f%%  %.0f A %.0f W (%.1f g/W)  hover time to 80%% %.1f min  profile flight_time %.1f min  can_hover %s  T:W air %.2f" % [
				elev, bb.all_up_weight_g() / 1000.0, bb.air.kgm3(), thr * 100.0, amps, amps * vnom, bb.all_up_weight_g() / (amps * vnom), usable_ah / amps * 60.0, bb.flight_time_min(), str(bb.can_hover()), bb.reachable_thrust_to_weight()])
	print("== B5: heavy pack")
	var bb2 := _build(catalog, ids["motor"], ids["pack"], 10000.0)
	var bat := bb2.battery
	print("  pack specs: cells %s mah %s c %s r_ohm %s mass %s" % [bat["specs"].get("cells"), bat["specs"].get("mah"), bat["specs"].get("c_rating", bat["specs"].get("c")), bat["specs"].get("internal_r_ohm"), bat.get("mass_g")])
	for w in bb2.warnings():
		print("   warn: ", w.message if "message" in w else str(w))
	quit()
